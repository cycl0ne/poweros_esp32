// SPDX-License-Identifier: MIT
//! Multi-column layout (CSS Multi-column Layout 1, CSS Fragmentation 3;
//! the html and css plan's row 14, E51): a multi-column container's
//! content laid out as one flow as wide as a column - WebKit's flow
//! thread -, then cut into columns.
//!
//! **The columns**: how many and how wide from the container's width,
//! `column-count`, `column-width` and `column-gap` (`normal` is 1em),
//! as Multi-column Layout 1's pseudo-algorithm (3.4) has them; from
//! right to left where the container's direction runs so.
//!
//! **Where the flow breaks** (CSS Fragmentation 3's 4): between two
//! blocks in the flow (class A), between two lines (class B) - inside a
//! block that begins a formatting context too, a fieldset, one that
//! cuts what it holds off without scrolling it (`overflow: clip`) -,
//! between the rows of a flex container's items, a grid's, a table's
//! and inside them, each box in a row - an item, a cell - and each
//! float broken where it may at the column's end, pushed whole to the
//! next column where it may not (since 1.56); never in a box that is
//! monolithic - a picture, a box that scrolls, a column of flex items
//! in more lines than one, an inline block, a box of size containment,
//! an orthogonal flow, a fieldset's rendered legend - (as Chrome 158
//! breaks them; since 1.55). A break that `break-before` or
//! `break-after` forces (`column`, `always`, `all`; from a first
//! child's before and a last child's after too, any of a first or last
//! row's) is taken; one that they, `break-inside`, `orphans` or
//! `widows` avoid - and one between a fieldset's rendered legend and
//! the content below it - only where there is no other; one before a
//! box's block-end border and padding (class C) only where there is no
//! other either, and not as the columns are balanced. Each column holds
//! as much of the flow as fits its height; a monolithic box higher than
//! that overflows it - and a break after it is not taken while it does.
//!
//! A block's room below what it holds - where its height is more than
//! its content's -, and the room floats push a line down by, break
//! anywhere inside it.
//!
//! **Their height**: balanced - as Blink balances them, from a first
//! guess grown by the least a column lacks until the flow fits the
//! columns, a monolithic box whole in one - where the container's height
//! is not given and before a spanner; the container's content's where
//! it is given and `column-fill` is `auto`; held in by the height and
//! `max-height` it is given, with more columns past its end where the
//! flow does not fit then (overflow columns).
//!
//! **Struts**: the flow is then pushed down at each break, what follows
//! it to the top of the next column, and the boxes broken there grow
//! with it - a box broken reaches to its column's end (CSS Fragmentation
//! 3's 5.3) -, so that each column is a piece of the flow as high as
//! the columns are. Margins at a break are cut off, but for those after
//! a forced one - a box's last box's too, the box no higher for it
//! (since 1.56). Column by column, the breaks found again in the flow
//! as the struts so far have pushed it (since 1.56), as Chrome 158
//! breaks a box: one whose height is given keeps it, the rest of it in
//! the next column, what overflows it too; one whose `max-height` is
//! given no higher; one broken before its block-end border and padding
//! as high in its column as what it holds there, the rest of it none of
//! it (`box_mod.Gap`); one that clones its decorations
//! (`box-decoration-break: clone`) has them in each column, room kept
//! for them; a row of boxes side by side as high as the highest of
//! them, a table row's cells as high as it.
//!
//! **`column-span: all`**: a block in the container's flow that spans
//! it is laid out as wide as its content box (`flow.zig`), below the
//! floats before it, and parts the flow into column sets, each balanced
//! alone; it is shown between them.
//!
//! What is laid out is kept on the box (`box_mod.Multicol`): the pieces
//! of the flow - each column's, each spanner's - and where each is
//! shown, and the rules. Painting draws each piece moved there within
//! its band (`paint.zig`); finding what is at a point and where a node
//! is go through them (`page.zig`).

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const List = memory_mod.List;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const tree = @import("../tree.zig");
const flow = @import("flow.zig");
const gaps_mod = @import("gaps.zig");
const flex = @import("flex.zig");
const position = @import("position.zig");
const float_mod = @import("float.zig");
const text_box = @import("text_box.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// How many columns a container has, how wide each is, and the gap
/// between two, in 64ths.
pub const Shape = struct { count: u32, width: i32, gap: i32 };

/// The most columns a container has, as Blink holds them in.
const most_columns = 1000;

/// A container's columns in `room` across its content box (Multi-column
/// Layout 1's 3.4).
pub fn shapeOf(l: *Layout, st: *const css.Style, room: i32) Shape {
    const c = st.columns;
    const gap: i64 = gapOf(l, st, room);
    const avail: i64 = @max(0, room);
    var n: i64 = 1;
    var w: i64 = avail;
    if (c.width_auto) {
        n = @min(most_columns, @max(1, c.count));
        w = @divTrunc(avail -| (n -| 1) *| gap, n);
    } else {
        const cw: i64 = @max(1, seam.fromPx(c.width));
        n = @min(most_columns, @max(1, @divFloor(avail +| gap, cw +| gap)));
        if (c.count != 0) n = @min(n, c.count);
        w = @divTrunc(avail +| gap, n) -| gap;
    }
    return .{ .count = @intCast(n), .width = @intCast(@max(0, w)), .gap = @intCast(gap) };
}

/// `column-gap` between columns: `normal` is 1em.
pub fn gapOf(l: *Layout, st: *const css.Style, basis: i32) i32 {
    const g = st.layout.column_gap;
    if (g.normal) return seam.fromPx(st.font.size);
    return @max(0, l.length(g.value, basis));
}

/// A container's least and greatest content widths from its content's,
/// `s`, a column's: as many columns as `column-count` says and the gaps
/// between - but one column at least where `column-width` is given,
/// which is as wide as that at least (Blink's).
pub fn sizesOf(l: *Layout, st: *const css.Style, s: flow.Sizes) flow.Sizes {
    const c = st.columns;
    const n: i32 = if (c.count == 0) 1 else @intCast(@min(c.count, most_columns));
    const gaps = (n -| 1) *| gapOf(l, st, 0);
    if (!c.width_auto) {
        const least = @max(s.min, seam.fromPx(c.width));
        return .{ .min = least, .max = @max(s.max, least) *| n +| gaps };
    }
    return .{ .min = s.min *| n +| gaps, .max = s.max *| n +| gaps };
}

/// What laying out a container's columns makes: its content's height,
/// and whether it holds nothing; and as high as what its columns hold
/// is, for its `align-content` (html.library 1.54): where its last
/// columns are filled to the height it is given (`column-fill: auto`),
/// the content of the highest of them, as Chrome 158 has it, else its
/// content's height.
pub const Made = struct { height: i32 = 0, empty: bool = true, held: i32 = 0 };

/// A place the flow may break: where the column before it ends and where
/// the one after begins, down the container's border box as the flow
/// is laid out so far.
const Break = struct {
    end: i32,
    start: i32,
    forced: bool = false,
    avoid: bool = false,
    /// A block's room below what it holds, or a row of boxes side by
    /// side each of which may break there: the break may be anywhere
    /// between `end` and `slack` further down, the next column starting
    /// where it is (as Blink breaks a block's block size).
    slack: i32 = 0,
    /// At the room's end too, where no other break is - or where the
    /// room goes on past the end of the box it is in, in what overflows
    /// it (`split`, since 1.56).
    open_end: bool = false,
    split: bool = false,
    /// What more is known of it (`Mark`; since 1.70), in a byte: a
    /// break is copied and sorted often.
    mark: Mark = .none,
    /// How much room the boxes it is in that clone their decorations at
    /// a break (`box-decoration-break: clone`) want below it in its
    /// column: their block-end borders and paddings (since 1.56) - in
    /// a column that ends above where the first of them ends, `within`:
    /// what overflows it is broken without.
    reserve: i32 = 0,
    within: i32 = std.math.maxInt(i32),
    /// Taken only where no other is, not as the columns are balanced: a
    /// break before a box's block-end border and padding, as Chrome 158
    /// takes it (since 1.56).
    last: bool = false,
    /// How far down what is before it in the flow reaches: past `end`
    /// where a box broken there overflows - what overflows it is broken
    /// too, a break past it not taken while it does not fit (since
    /// 1.56).
    reach: i32 = std.math.minInt(i32),
    /// Between two boxes in a flow, the one after it where it begins
    /// above where the one before it ends - a margin below zero between
    /// them -: what the break moves is that box and those after it in the
    /// flow's order, not what is below where it begins (since 1.61).
    from: ?*Box = null,
    /// Between two lines: the top of the line `orphans` lines above it.
    /// In a column beginning below that, fewer than so many of its
    /// block's lines are above it there, which `orphans` avoids too, as
    /// Chrome 159 counts them in each fragment of the block - but as the
    /// columns are balanced (`strict`), where Chrome takes the last of
    /// the breaks they avoid alike (since 1.63); the least there is for
    /// none.
    orphan_top: i32 = std.math.minInt(i32),
    /// Between two lines, avoided by `orphans` or `widows` alone (`ow`),
    /// and with fewer than `orphans` lines of its block above it at all
    /// (`few`): where no break that is not avoided fits a column, the
    /// first of those that keep `orphans` lines in it is taken - as many
    /// lines moved on as `widows` wants, but no more than `orphans`
    /// lets -, as Chrome 159 breaks them (widows-orphans-018; since
    /// 1.69).
    ow: bool = false,
    few: bool = false,
    /// After a monolithic box of no height that ends where the box after
    /// it begins (`from`): how far down what it holds overflows it - left
    /// in the column with it, the next column beginning no higher -, as
    /// Blink places what ends no lower than its fragmentainer's end in it
    /// and paints a monolithic box's overflow there (monolithic-with-
    /// overflow; since 1.69); the least there is for none.
    keep: i32 = std.math.minInt(i32),
};

/// What more is known of a break (`Break.mark`; since 1.70). A room
/// above a line that floats push down (`lined`, `collect`): one a column
/// may end at the end of - before the line -, as Chrome 159 breaks it
/// (`nextCut`). A room in a float the flow beside does not cover
/// (`in_float`, `gather`), or in a row of boxes side by side from where
/// one of them may break first, breaks avoided in them taken (`row`,
/// `rowInside`): a column may end at its top - in a row, as Chrome 159
/// breaks between an item's lines rather than where a break between
/// rows is avoided (grid-item-fragmentation-035). After the first
/// `orphans` lines of a block that has no more lines than `widows` wants
/// (`widowed`, a room above a line `lined_widowed`) - not avoided, as
/// Chrome 159 pushes lines on for `widows` no further than `orphans`
/// lets (`collect`) -: as the columns are balanced, not taken in a
/// column that begins at a break with the block's first line, as Chrome
/// makes them higher for it there.
const Mark = enum(u8) {
    none,
    lined,
    in_float,
    widowed,
    lined_widowed,
    row,
    /// Between two boxes in a flow, the one before it ending at its last
    /// line trimmed (`text_box.endCut`), which it is made to where the
    /// column ends at it (`text_box.trimAtEnd`; 1.71's review).
    trimmed,

    fn aboveLine(m: Mark) bool {
        return m == .lined or m == .lined_widowed;
    }

    fn widowsGivenUp(m: Mark) bool {
        return m == .widowed or m == .lined_widowed;
    }
};

comptime {
    // Not one byte more than before 1.70.
    std.debug.assert(@sizeOf(Break) <= 48);
}

/// A break taken: where its column ends, where what follows it begins -
/// the box that does, where it begins above the end (`Break.from`) -,
/// and how far down what is left in the column overflows (`Break.keep`).
const Cut = struct { end: i32, start: i32, from: ?*Box = null, keep: i32 = std.math.minInt(i32), trims: bool = false };

/// What the breaks inside a box are under: whether a box around it, or
/// it, avoids a break in it, and the room the boxes around it that
/// clone their decorations want below one (`Break.reserve`).
const Under = struct { avoid: bool = false, reserve: i32 = 0, within: i32 = std.math.maxInt(i32) };

/// What the breaks inside `c`, its border box `cy` down the container's,
/// are under, inside a box whose are `u` - none of an anonymous block's
/// own (`ownStyle`).
fn under(u: Under, c: *const Box, cy: i32) Under {
    var v = u;
    // A table's footer shown again at the end of each column it is
    // broken at (`Repeated`): room for it below a break above it.
    if (c.part == .table) {
        const r = repeatedOf(c);
        if (r.footer) |f| v.reserve +|= f.height +| r.spacing;
    }
    if (!ownStyle(c)) return v;
    if (avoidsInside(c.style.columns.break_inside)) v.avoid = true;
    if (c.style.columns.decoration_clone) {
        v.reserve +|= c.border[bottom] +| c.padding[bottom];
        v.within = @min(v.within, cy +| c.height);
    }
    return v;
}

/// A table's header and footer row groups shown again in each column
/// that breaks it (`box.Repeat`), and the border spacing down it -
/// between one and the rows next to it -, as Chrome 159 repeats them:
/// its first `table-header-group` and first `table-footer-group`, each
/// where it avoids breaks inside (`break-inside: avoid`; css-break's
/// table/repeated-section/*; since 1.74).
const Repeated = struct { header: ?*Box = null, footer: ?*Box = null, spacing: i32 = 0 };

/// Where the rows of a table but its header and footer end, down its
/// border box.
fn rowsEnd(t: *const Box, header: *const Box, footer: ?*Box) i32 {
    var end: i32 = 0;
    var c = t.first;
    while (c) |x| : (c = x.next) {
        if (x.part != .row_group or x == header or x == footer) continue;
        end = @max(end, x.y +| x.height);
    }
    return end;
}

/// Whether a row of a table is broken `y` down its border box.
fn rowBrokenAt(t: *const Box, y: i32) bool {
    var g = t.first;
    while (g) |group| : (g = group.next) {
        if (group.part != .row_group) continue;
        var r = group.first;
        while (r) |row| : (r = row.next) {
            const ry = group.y +| row.y;
            if (ry < y and ry +| row.height > y) return true;
        }
    }
    return false;
}

/// The place of a table's header or footer that is not shown again
/// (`Pusher.repeatsPart`): above every piece, painted in none.
const no_repeat = std.math.minInt(i32);

fn repeatedOf(t: *const Box) Repeated {
    var r = Repeated{};
    if (t.part != .table) return r;
    var header_met = false;
    var footer_met = false;
    var c = t.first;
    while (c) |x| : (c = x.next) {
        if (x.part != .row_group or x.flags.anonymous) continue;
        const internal = x.style.box.display.internal;
        if (internal == .table_header_group and !header_met) {
            header_met = true;
            if (avoidsInside(x.style.columns.break_inside)) r.header = x;
        }
        if (internal == .table_footer_group and !footer_met) {
            footer_met = true;
            if (avoidsInside(x.style.columns.break_inside)) r.footer = x;
        }
    }
    if (t.style.layout.border_collapse != .collapse) r.spacing = seam.fromPx(t.style.layout.border_spacing[1]);
    return r;
}

/// Where down a multi-column container's flow a break shows a table's
/// header again at the next column's top (`Repeated`), as `Pusher.box`
/// shows it - from the header's end to the table's last row's -, and
/// the room it takes there with the border spacing below it: taken from
/// that column as the columns are balanced (`cutsOf`), so that they are
/// balanced at once, not grown a little each time they are laid out
/// again - which nested containers multiply (since 1.74's review). A
/// multi-column container in the flow that holds such tables, broken
/// across the columns (`relay`): its columns in the next one each begin
/// with a header and end with a footer as before, the rest of it as
/// much higher.
const Ahead = struct { from: i32, end: i32, room: i32 };

/// The tables in the flow of `b`, its border box `by` down the
/// container's, that show their headers again (`Ahead`) into `list`;
/// the most a column of it loses to a header and a footer shown again
/// the answer.
fn aheadsIn(l: *Layout, list: *List(Ahead), b: *const Box, by: i32) Error!i32 {
    var most: i32 = 0;
    var child = b.first;
    while (child) |c| : (child = c.next) {
        const cy = by +| c.y;
        if (c.kind == .block and c.out == .none and c.flags.multicol and fragmentable(c)) {
            const mark = list.len;
            const inner = try aheadsIn(l, list, c, cy);
            list.len = mark;
            if (inner > 0) {
                try list.append(l.memory, .{ .from = cy +| c.border[top] +| c.padding[top], .end = cy +| c.height -| c.border[bottom] -| c.padding[bottom], .room = inner });
                most = @max(most, inner);
            }
            continue;
        }
        if (!breakable(c)) continue;
        if (c.part == .table) {
            const r = repeatedOf(c);
            if (r.header) |hd| {
                try list.append(l.memory, .{ .from = cy +| hd.y +| hd.height, .end = cy +| rowsEnd(c, hd, r.footer), .room = hd.height +| r.spacing });
                most = @max(most, hd.height +| r.spacing +| if (r.footer) |ft| ft.height +| r.spacing else 0);
            }
        }
        most = @max(most, try aheadsIn(l, list, c, cy));
    }
    return most;
}

/// The room the tables' headers shown again take at the top of a
/// column that begins at `at` (`Ahead`).
fn aheadAt(aheads: []const Ahead, at: i32) i32 {
    var room: i32 = 0;
    for (aheads) |a| {
        if (at >= a.from and at < a.end) room +|= a.room;
    }
    return room;
}

/// A multi-column container's content laid out in its columns, `inner`
/// its content box; `known` its content's height where it is given,
/// `most` the most it may be. The pieces and the rules are kept on it
/// (`Box.multicol`); the height its content takes is the answer.
///
/// A set balanced that comes out in more columns than it has - boxes
/// side by side that each break where they may grow more than its
/// breaks as they were laid out first tell - laid out again with its
/// columns the higher by the least one of them lacked, as Blink
/// stretches them by the least space short (`most_tries` times at
/// most; since 1.56's review).
pub fn layout(l: *Layout, box: *Box, inner: flow.Containing, known: ?i32, most: ?i32) Error!Made {
    return layIn(l, box, inner, known, most, null);
}

/// The rows a multi-column container's columns are laid out in where a
/// multi-column container it is in breaks it (`relay`): the first no
/// higher than `first`, the rest than `each` - the columns of that
/// container from its own on.
const Rows = struct {
    first: i32,
    each: i32,
    /// What its first row may not hold without a break avoided begins
    /// the next (`Set.row_soft`) - but in the first row's first column
    /// not where the break before it is avoided as well, which Blink
    /// takes no sooner than one inside it (`avoidedBefore`; multicol-
    /// nested-019/020; since 1.69).
    soft: bool = true,
    /// The rows after the first not `each` high, in order: as high as
    /// the columns of that container they were laid out in, where it
    /// is broken in another's in turn and its columns are of another
    /// height later - its last row balanced -, each of the rows of the
    /// innermost in the column of the one around it that shows it (a
    /// third container nested; since 1.74's review).
    between: []const i32 = &.{},

    /// How high its row `n` is, the first `0`.
    fn heightOf(r: Rows, n: usize) i32 {
        if (n == 0) return r.first;
        if (n - 1 < r.between.len) return r.between[n - 1];
        return r.each;
    }

    fn eql(a: Rows, b: Rows) bool {
        return a.first == b.first and a.each == b.each and a.soft == b.soft and std.mem.eql(i32, a.between, b.between);
    }
};

/// The most rows of columns a multi-column container is laid out in.
const most_rows = 256;

/// What a multi-column container was laid out in, kept with what laying
/// it out made (`Box.multicol`, its `m`): for it to be laid out again in
/// rows, where a multi-column container it is in breaks it (`relay`;
/// since 1.62).
const Kept = struct {
    m: box_mod.Multicol = .{},
    inner: flow.Containing,
    known: ?i32,
    most: ?i32,
    rows: ?Rows = null,
    /// How much of its flow its first column holds at the least, from
    /// its content box's top (`firstNeed`); null till asked.
    need: ?[2]i32 = null,
    /// Laid out in rows (`relay`): the least the last column of a row
    /// that leaves some of its flow to the next lacked (`Set.least`),
    /// and whether its last row came out in more columns than it has
    /// (`Set.overfull`).
    short: i32 = std.math.maxInt(i32),
    overfull: bool = false,
};

/// How much of a multi-column container's flow the first column of its
/// first row must hold, from its content box's top (`fragmentable`):
/// to its first break not avoided, all of it where it has none - less,
/// and it is pushed whole, as Chrome 159 breaks it -; and to its first
/// break at all, avoided or not, which it is broken at where nothing
/// else lets it be (multicol-nested-030/031; since 1.69).
fn firstNeed(l: *Layout, c: *const Box) Error![2]i32 {
    const kept = keptOf(c.multicol.?);
    if (kept.need) |n| return n;
    var list: List(Break) = .{};
    defer list.deinit(l.memory);
    try collect(l, &list, c, 0, .{}, null);
    const top_ = c.border[top] +| c.padding[top];
    const none = std.math.maxInt(i32);
    var first = [2]i32{ none, none };
    for (list.items()) |b| {
        // A break anywhere in a room (`Break.slack`): right below its top.
        const at: i32 = if (b.slack > 0 and b.end +| b.slack > top_) @max(b.end, top_ +| 1) else if (b.end > top_) b.end else continue;
        first[1] = @min(first[1], at);
        if (!b.avoid or b.forced) first[0] = @min(first[0], at);
    }
    // Its first spanner's top: a break before it, and in it - the room
    // a spanner holds breaks anywhere -, which the sets and spanners
    // are laid out in rows round (`relay`; since 1.74).
    if (firstSpannerIn(c)) |sp| {
        const at = @max(top_, downIn(c, sp) -| sp.margin[top]);
        first[0] = @min(first[0], at);
        first[1] = @min(first[1], at);
    }
    var n: [2]i32 = undefined;
    for (first, 0..) |f, i| n[i] = if (f == none) none else f -| top_;
    kept.need = n;
    return n;
}

/// What a multi-column container's columns (`Box.multicol`) are kept
/// with: each is made in a `Kept` (`layOnce`).
fn keptOf(m: *box_mod.Multicol) *Kept {
    return @fieldParentPtr("m", m);
}

/// Whether a multi-column container in another's flow is broken across
/// that one's columns, its own laid out in rows (`relay`), as Chrome 159
/// breaks it: one in the flow, not monolithic for any other reason, with
/// no spanner in it - laid out whole and pushed or shown overflowing
/// else, as before 1.62 - unless its columns are in rows of a
/// `column-height` (`layRows`, since 1.63).
fn fragmentable(c: *const Box) bool {
    if (c.kind != .block or c.out != .none or !c.flags.multicol) return false;
    const m = c.multicol orelse return false;
    if (m.across) return false;
    const cs = c.style.columns;
    const rows = !cs.height_auto and cs.wrap != .nowrap;
    // Its spanners' pieces are of no column height: broken across that
    // one's columns too (since 1.74).
    for (m.pieces) |p| {
        if (p.height <= 0 and !rows and !hasSpanners(c)) return false;
    }
    const f = c.flags;
    if (f.replaced or f.scrolls or f.skipped or f.spanner or f.clamps or f.legend) return false;
    if (c.parent) |p| {
        if (c.frame.vertical() != p.frame.vertical()) return false;
    }
    if (c.field != .none or c.part != .none) return false;
    return box_mod.containOf(c) & css.CSSCN_SIZE == 0;
}

/// Whether a multi-column container may be broken across the columns of
/// one it is in, laid out again in rows there (`relay`): in the flow of
/// one, through blocks the flow breaks in, not monolithic for any other
/// reason (`fragmentable`).
fn mayRelay(box: *const Box) bool {
    if (box.kind != .block or box.out != .none) return false;
    const f = box.flags;
    if (f.replaced or f.scrolls or f.skipped or f.spanner or f.clamps or f.legend) return false;
    if (box.field != .none or box.part != .none) return false;
    if (box_mod.containOf(box) & css.CSSCN_SIZE != 0) return false;
    var c = box;
    while (c.parent) |p| : (c = p) {
        if (c.frame.vertical() != p.frame.vertical()) return false;
        if (p.flags.multicol) return true;
        if (!breakable(p)) return false;
    }
    return false;
}

/// Whether a multi-column container is broken across the columns of one
/// it is in (`relay`): painted as the blocks in that one's flow are, in
/// each piece of it, not whole in the first (since 1.62).
pub fn brokenAcross(b: *const Box) bool {
    const m = b.multicol orelse return false;
    return keptOf(m).rows != null;
}

/// A multi-column container `b` in another's flow laid out again in
/// `rows` of columns, each in a column of that one (`Rows`), as Chrome
/// 159 breaks it there: its height - where it is not given - as high as
/// they are; how much higher it is now the answer. Nothing where it was
/// laid out in those rows already.
fn relay(l: *Layout, b: *Box, rows: Rows) Error!i32 {
    const m = b.multicol orelse return 0;
    const kept = keptOf(m);
    if (kept.rows) |was| {
        if (was.eql(rows)) return 0;
    }
    const inner = kept.inner;
    const known = kept.known;
    const most = kept.most;
    // In a formatting context of its own, as it was laid out.
    var own_floats = float_mod.Context{};
    const outer_floats = l.bfc;
    l.bfc = &own_floats;
    defer {
        own_floats.deinit(l.memory);
        l.bfc = outer_floats;
    }
    const clamp_was = l.webkit_clamp;
    l.webkit_clamp = .{};
    defer l.webkit_clamp = clamp_was;
    // What is positioned in it laid out again with it - what waits for a
    // block around it in the flow of the container it is broken in, laid
    // out already, placed again against it; what waits for one further
    // out, as it was put aside first.
    const waiting_mark = l.waiting.len;
    const made = try layIn(l, b, inner, known, most, rows);
    try position.layOutWaiting(l, b, waiting_mark, false);
    var outer = b.parent;
    while (outer) |o| : (outer = o.parent) {
        if (o.flags.multicol) break;
    }
    if (outer) |o| {
        var i = l.waiting.len;
        while (i > waiting_mark) {
            i -= 1;
            if (i >= l.waiting.len) continue;
            const cb = l.waiting.items()[i].cb orelse continue;
            if (cb == o or !isInside(cb, o)) continue;
            try position.layOutWaiting(l, cb, waiting_mark, false);
        }
    }
    l.waiting.len = waiting_mark;
    if (b.multicol) |now| keptOf(now).rows = rows;
    const old = b.height;
    if (known == null) {
        const edges = b.border[top] +| b.padding[top] +| b.border[bottom] +| b.padding[bottom];
        var h = made.height;
        if (most) |mo| h = @min(h, mo);
        // Lower too, where its rows hold it in shorter columns than
        // balancing it alone gave it - the room left in the column it
        // begins in holding all of it, as Blink balances it there
        // (multicol-nested-019/020; since 1.69).
        b.height = if (b.style.box.min_height.kind == .auto) edges +| h else @max(old, edges +| h);
    }
    return b.height -| old;
}

/// A multi-column container laid out (`layout`), in `rows` where another
/// it is in breaks it (`relay`).
fn layIn(l: *Layout, box: *Box, inner: flow.Containing, known: ?i32, most: ?i32, rows: ?Rows) Error!Made {
    var floors: List(i32) = .{};
    defer floors.deinit(l.memory);
    // The floats its columns pushed whole (`Box.pushed`): laid out
    // further down as it is laid out again, none once it is.
    var pushed: List(*Box) = .{};
    defer {
        for (pushed.items()) |f| f.pushed = 0;
        pushed.deinit(l.memory);
    }
    const floats_mark = l.bfc.mark();
    const waiting_mark = l.waiting.len;
    const clamp_was = l.webkit_clamp;
    // The grids in its flow, for their rules where it breaks them
    // (`breakGapRules`; since 1.72).
    var plans: gaps_mod.Plans = .{};
    const plans_was = l.gap_grids;
    if (l.gaps) l.gap_grids = &plans;
    defer {
        l.gap_grids = plans_was;
        plans.deinit(l.memory);
    }
    // How often it was laid out again for a container in its flow shown
    // past its columns alone (`Set.nested_tries`).
    var nested_tries: u32 = 0;
    var tries: u32 = 0;
    while (true) : (tries += 1) {
        var again = false;
        const made = try layOnce(l, box, inner, known, most, rows, &floors, &pushed, if (tries < most_tries and rows == null) &again else null, &nested_tries);
        if (!again) return made;
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
        l.webkit_clamp = clamp_was;
    }
}

/// How often a multi-column container is laid out again at most for a
/// set that came out in too many columns (`layout`).
const most_tries = 8;

/// How often at most for a multi-column container in its flow shown
/// past its columns alone (`Set.nested_tries`).
const most_nested_tries = 1;

/// The container laid out once (`layout`): its sets balanced no lower
/// than `floors` has them, by their order; `again` set where one comes
/// out in more columns than it has, its floor raised.
fn layOnce(l: *Layout, box: *Box, inner: flow.Containing, known: ?i32, most: ?i32, rows: ?Rows, floors: *List(i32), pushed: *List(*Box), again: ?*bool, nested_tries: *u32) Error!Made {
    box.multicol = null;
    box.gap_rules = &.{};
    // Where what its flow puts aside to be positioned absolutely begins.
    const waiting_from = l.waiting.len;
    const st = box.style;
    const room = inner.width;
    const shape = shapeOf(l, st, room);
    const x0 = box.border[left] +| box.padding[left];
    const y0 = box.border[top] +| box.padding[top];
    // The flow, as wide as a column; the spanners as its content box.
    var cb = inner;
    cb.width = shape.width;
    cb.span_width = room;
    cb.span_x = inner.bfc_x;
    const laid = try flow.layoutFlow(l, box, cb);
    // Its flow broken where what is positioned relatively in it is
    // without its offset, each offset again after (`unshift`).
    var rel: List(box_mod.Rel) = .{};
    defer rel.deinit(l.memory);
    if (!box.frame.vertical()) try unshift(l, &rel, box);
    var reshifted = false;
    defer if (!reshifted) reshift(rel.items());
    var spanners: List(*Box) = .{};
    defer spanners.deinit(l.memory);
    try spannersIn(l, &spanners, box);
    // Its flow in its order across its spanners (`Order`).
    var ordered: i32 = 0;
    if (spanners.len > 0) {
        var o = Order{};
        ordered = orderSpanners(l, box, 0, &o);
    }
    var flow_end = y0 +| laid.height +| ordered;
    // Where what it holds ends, the margins at its end left out.
    var held_end = flow_end -| laid.trailing;
    if (l.bfc.lowest()) |low| {
        flow_end = @max(flow_end, low);
        held_end = @max(held_end, low);
    }
    // What overflows the blocks in it is in the columns too - the
    // floats of the flow roots the columns break (`floatsLowIn`).
    const lowest = @max(lowestIn(box, 0), floatsLowIn(box, 0, true));
    flow_end = @max(flow_end, lowest);
    held_end = @max(held_end, lowest);
    // What is positioned absolutely in it, broken across its columns
    // (`Spread`): in them where it holds nothing else too.
    var positioned: List(*Box) = .{};
    defer positioned.deinit(l.memory);
    try positionedIn(l, &positioned, box, box);
    if (laid.empty and flow_end <= y0 and positioned.len == 0) return .{};

    // Where it may break, as it is laid out first: what its column sets
    // are balanced by.
    var breaks: List(Break) = .{};
    defer breaks.deinit(l.memory);
    _ = try gather(l, &breaks, box, null);
    var aheads: List(Ahead) = .{};
    defer aheads.deinit(l.memory);
    _ = try aheadsIn(l, &aheads, box, 0);

    var pieces: List(box_mod.Piece) = .{};
    defer pieces.deinit(l.memory);
    var rules: List(box_mod.Rule) = .{};
    defer rules.deinit(l.memory);
    var gaps: List(box_mod.Gap) = .{};
    defer gaps.deinit(l.memory);
    // Its rows, where its gaps' rules take what came with 1.42.
    var gap_rows: List(box_mod.ColumnRow) = .{};
    defer gap_rows.deinit(l.memory);
    var repeats: List(box_mod.Repeat) = .{};
    defer repeats.deinit(l.memory);
    const new_rules = l.gaps and gaps_mod.newInColumns(st);
    var set = Set{
        .l = l,
        .box = box,
        .pieces = &pieces,
        .rules = &rules,
        .gaps = &gaps,
        .gap_rows = if (new_rules) &gap_rows else null,
        .breaks = breaks.items(),
        .aheads = aheads.items(),
        .shape = shape,
        .x0 = x0,
        .room = room,
        .rtl = st.text.direction == .rtl,
        .flow_end = flow_end,
        .trail = flow_end -| held_end,
        .floors = floors,
        .again = again,
        .pushed = if (again != null) pushed else null,
        .positioned = positioned.items(),
        .repeats = &repeats,
        // Not where a container around it may break it, which lays it
        // out again in rows then (`relay`).
        .nested_tries = if (spanners.len == 0 and mayRelay(box)) null else nested_tries,
    };
    defer set.waits.deinit(l);
    // Column set by column set, a spanner between two.
    var from = y0;
    var shown = y0;
    // Where the last set begins, and whether it is filled to the height
    // given.
    var last_shown = shown;
    var last_given = false;
    var next: usize = 0;
    // In rows, each in a column of a multi-column container it is in
    // (`relay`): as many columns as it has in each, as high as there is
    // room for them there - its height given less what the rows before
    // took -, and the last, where what is left fits it, balanced or
    // filled as its `column-fill` says, as Chrome 159 lays it out.
    // Multi-column Layout 2's columns of a height given, or that wrap, in
    // rows of their own (`layRows`; since 1.63) - in a container that
    // breaks it, where they have a height.
    const wrapped: ?Wrap = if (wrapOf(l, st, known, most)) |w| (if (rows == null or w.definite) w else null) else null;
    if (rows) |rw| if (spanners.len == 0 and wrapped == null) {
        var t = y0;
        var row: u32 = 0;
        while (row < most_rows) : (row += 1) {
            var avail = rw.heightOf(row);
            if (known) |k| avail = @min(avail, y0 +| k -| shown);
            if (most) |mo| avail = @min(avail, y0 +| mo -| shown);
            avail = @max(avail, 1);
            const to = set.endOf(null);
            last_shown = shown;
            if (row + 1 == most_rows or set.fitsIn(t, to, avail)) {
                const fill: Fill = if (st.columns.fill != .auto) .balance else if (known != null) .given else .most;
                last_given = fill == .given;
                shown +|= try set.lay(t, @max(t, to), null, shown, avail, fill, known != null, null);
                break;
            }
            set.row_soft = row == 0 and rw.first < rw.each;
            set.row_keep = !rw.soft;
            _ = try set.lay(t, @max(t, to), null, shown, avail, .given, false, set.shape.count);
            set.row_soft = false;
            set.row_keep = false;
            shown +|= avail;
            t = set.row_end orelse break;
        }
        next = spanners.len;
    };
    // In rows where it holds spanners too (since 1.74): each set in the
    // room left in the column of the container around it, in rows past
    // it where it does not fit there, each spanner after the set before
    // it - broken where that one's column ends -, as Blink lays out a
    // nested multi-column container's spanners in the fragmentainers
    // around it (css-multicol's spanner-fragmentation-*).
    if (rows) |rw| if (spanners.len > 0 and wrapped == null) {
        var left_in = rw.first;
        var first_row = true;
        // The row of the container around it that the set is in.
        var nth: usize = 0;
        while (true) {
            const spanner: ?*Box = if (next < spanners.len) spanners.items()[next] else null;
            const to = set.endOf(spanner);
            last_shown = shown;
            last_given = false;
            const set_pieces = pieces.len;
            var t = from;
            var row: u32 = 0;
            while (row < most_rows) : (row += 1) {
                var avail = @max(left_in, 1);
                if (known) |k| avail = @min(avail, @max(1, y0 +| k -| shown));
                if (most) |mo| avail = @min(avail, @max(1, y0 +| mo -| shown));
                if (row + 1 == most_rows or set.fitsIn(t, to, avail)) {
                    const used = try set.lay(t, @max(t, to), spanner, shown, avail, .balance, false, null);
                    shown +|= used;
                    left_in -|= used;
                    break;
                }
                set.row_soft = left_in < rw.each;
                set.row_keep = first_row and !rw.soft;
                _ = try set.lay(t, @max(t, to), null, shown, avail, .given, false, set.shape.count);
                set.row_soft = false;
                set.row_keep = false;
                shown +|= avail;
                nth +|= 1;
                left_in = rw.heightOf(nth);
                first_row = false;
                t = set.row_end orelse break;
            }
            if (left_in <= 0) {
                nth +|= 1;
                left_in = rw.heightOf(nth);
            }
            set.index +|= 1;
            const sp = spanner orelse break;
            const sp_border = downIn(box, sp);
            const sp_top = @max(from, sp_border -| sp.margin[top]);
            const sp_bottom = @max(sp_top, sp_border +| sp.height +| sp.margin[bottom]);
            if (pieces.len > set_pieces) pinAtSpanner(l, box, sp, sp_top, pieces.items()[pieces.len - 1].top, waiting_from);
            // A break forced before it, not at the top of a column of the
            // container around it, nor before all of it - the container's
            // own then (`spannerAsks`): in the next (`spannerBreaks`).
            const own_style = ownStyle(sp);
            if (own_style and forces(sp.style.columns.break_before) and shown > y0 and left_in < rw.heightOf(nth)) {
                shown +|= left_in;
                nth +|= 1;
                left_in = rw.heightOf(nth);
            }
            try pieces.append(l.memory, .{ .top = sp_top, .bottom = sp_bottom, .dx = 0, .dy = shown -| sp_top, .left = x0, .width = room });
            const high = sp_bottom -| sp_top;
            shown +|= high;
            // Where it ends in the columns of the one around it.
            if (high >= left_in) {
                var past = high -| left_in;
                nth +|= 1;
                while (past >= rw.heightOf(nth) and nth < most_rows) : (nth +|= 1) past -|= rw.heightOf(nth);
                left_in = rw.heightOf(nth) -| past;
            } else left_in -|= high;
            if (left_in <= 0) {
                nth +|= 1;
                left_in = rw.heightOf(nth);
            }
            // One forced after it: what follows in the next column.
            if (own_style and forces(sp.style.columns.break_after) and sp.next != null and left_in < rw.heightOf(nth)) {
                shown +|= left_in;
                nth +|= 1;
                left_in = rw.heightOf(nth);
            }
            first_row = false;
            from = sp_bottom;
            next +|= 1;
        }
        next = spanners.len;
    };
    var wrapped_held: i32 = 0;
    if (wrapped) |w| {
        const r = try set.layRows(w, spanners.items(), y0, rows);
        shown = y0 +| r[0];
        wrapped_held = r[1];
        next = spanners.len;
    }
    while (wrapped == null and rows == null) {
        const spanner: ?*Box = if (next < spanners.len) spanners.items()[next] else null;
        const to = set.endOf(spanner);
        var left_room: ?i32 = if (known) |k| @max(0, y0 +| k -| shown) else if (most) |m| @max(0, y0 +| m -| shown) else null;
        // `column-fill: auto` where nothing holds the columns in - no
        // height, no most, no container around breaking it -: not
        // balanced, its columns as high as they need be, the first holding
        // all but what a forced break moves on, as Chrome 159 fills them
        // (Blink balances only where `column-fill` is `balance` or the
        // height is constrained; css-break/widows-orphans-017; since 1.69).
        const unbound = spanner == null and st.columns.fill == .auto and left_room == null and rows == null and !inColumns(box);
        if (unbound) left_room = set.forcedRun(from, @max(from, to));
        // Filled where the height or the most it may be is given: as
        // high as the columns' content then where only the most is.
        const fill: Fill = if (unbound) .given else if (spanner != null or st.columns.fill != .auto or left_room == null) .balance else if (known != null) .given else .most;
        // The last row reaches to the content box's end where its height
        // is given: its rules do (Multi-column Layout 1's 4.2).
        const stretch = spanner == null and known != null;
        last_shown = shown;
        last_given = fill == .given;
        const set_pieces = pieces.len;
        shown +|= try set.lay(from, @max(from, to), spanner, shown, left_room, fill, stretch, null);
        set.index +|= 1;
        const sp = spanner orelse break;
        // Where the set's struts have pushed it.
        const sp_border = downIn(box, sp);
        const sp_top = @max(from, sp_border -| sp.margin[top]);
        const sp_bottom = @max(sp_top, sp_border +| sp.height +| sp.margin[bottom]);
        if (pieces.len > set_pieces) pinAtSpanner(l, box, sp, sp_top, pieces.items()[pieces.len - 1].top, waiting_from);
        // A top margin below zero: its piece from its border box's top -
        // not above where what the set holds ends (`Box.trailing`) -, the
        // set's last column ending there, as Chrome 159 shows it over the
        // end of the columns (since 1.70's review).
        var piece_top = sp_top;
        if (sp_border < sp_top) {
            piece_top = @max(from, @max(sp_border, sp_top -| @max(0, sp.trailing)));
            if (pieces.len > set_pieces) {
                const last = &pieces.items()[pieces.len - 1];
                last.bottom = @max(last.top, @min(last.bottom, piece_top));
            }
        }
        try pieces.append(l.memory, .{ .top = piece_top, .bottom = sp_bottom, .dx = 0, .dy = shown -| sp_top, .left = x0, .width = room });
        shown +|= sp_bottom -| sp_top;
        from = sp_bottom;
        next +|= 1;
    }

    if (positioned.len > 0) try breakPositioned(l, box, &box_mod.Multicol{ .pieces = pieces.items() }, positioned.items(), &gaps);
    const keeps = l.pool.create(Kept) orelse return error.OutOfMemory;
    keeps.* = .{ .inner = inner, .known = known, .most = most, .short = set.least, .overfull = set.overfull };
    const kept = &keeps.m;
    if (pieces.len > 0) {
        kept.pieces = l.pool.alloc(box_mod.Piece, pieces.len) orelse return error.OutOfMemory;
        @memcpy(kept.pieces, pieces.items());
    }
    if (rules.len > 0) {
        kept.rules = l.pool.alloc(box_mod.Rule, rules.len) orelse return error.OutOfMemory;
        @memcpy(kept.rules, rules.items());
    }
    if (gaps.len > 0) {
        kept.gaps = l.pool.alloc(box_mod.Gap, gaps.len) orelse return error.OutOfMemory;
        @memcpy(kept.gaps, gaps.items());
    }
    if (repeats.len > 0) {
        kept.repeats = l.pool.alloc(box_mod.Repeat, repeats.len) orelse return error.OutOfMemory;
        @memcpy(kept.repeats, repeats.items());
    }
    kept.overflows = set.overflows;
    if (new_rules) try gaps_mod.ofMulticol(l, box, gap_rows.items(), if (rows) |r| .{ y0 +| r.first, r.each } else null);
    if (l.gaps and pieces.len > 1 and box.style.text.writing_mode == .horizontal_tb) {
        var child = box.first;
        while (child) |c| : (child = c.next) try breakGapRules(l, box, c, pieces.items());
    }
    reshift(rel.items());
    reshifted = true;
    if (rel.len > 0) {
        std.sort.heap(box_mod.Rel, rel.items(), {}, relBefore);
        kept.rel = l.pool.alloc(box_mod.Rel, rel.len) orelse return error.OutOfMemory;
        @memcpy(kept.rel, rel.items());
    }
    box.multicol = kept;
    // Its baselines where its lines are shown - where the breaks moved
    // them in the flow (since 1.71: not where they were before them): its
    // first the highest of its columns' first, its last the lowest of
    // their last (`shownBaselines`, since 1.73).
    if (box.last_baseline != null) {
        const b = flow.lastBaselineIn(box) orelse box.last_baseline.?;
        box.last_baseline = b +| box_mod.shiftOf(kept, 0, b)[1];
    }
    // Its first once its marker is set by it (`showFirstBaseline`).
    var shown_baselines: [2]?i32 = .{ null, null };
    shownBaselines(kept, box, 0, &shown_baselines);
    if (box.last_baseline != null) box.last_baseline = shown_baselines[1] orelse box.last_baseline;
    const held = if (wrapped != null) wrapped_held else if (last_given) last_shown +| set.used -| y0 else shown -| y0;
    return .{ .height = shown -| y0, .empty = false, .held = held };
}

/// A multi-column container's first baseline where it is shown
/// (`shownBaselines`), once a list item's marker outside it is set by
/// its first line in the flow (`line.placeMarker`), which is shown
/// moved as its lines are.
pub fn showFirstBaseline(box: *Box) void {
    const m = box.multicol orelse return;
    if (box.first_baseline == null) return;
    var shown_baselines: [2]?i32 = .{ null, null };
    shownBaselines(m, box, 0, &shown_baselines);
    box.first_baseline = shown_baselines[0] orelse box.first_baseline;
}

/// The highest and the lowest of the baselines in the flow of a
/// multi-column container where they are shown (`box.shiftOf`), of `c`,
/// a block in it whose border box is `y0` down the container's: Chrome
/// 159's first baseline of a row of columns the highest of theirs, its
/// last the lowest - not the first column's and the last's -, rows and
/// spanners below one another (flex-align-baseline-multicol-001). Each
/// line's in a block of lines; a formatting context's own first and last
/// (`flow.lastBaselineIn`'s, a scroll container's its bottom margin
/// edge).
fn shownBaselines(m: *const box_mod.Multicol, c: *const Box, y0: i32, found: *[2]?i32) void {
    if (c.lines) |ls| {
        const inner = y0 +| c.border[top] +| c.padding[top];
        for (ls.lines) |ln| {
            if (ln.height > 0 and ln.count > 0) noteShown(m, inner +| ln.top, inner +| ln.top +| ln.baseline, found);
        }
        return;
    }
    var child = c.first;
    while (child) |ch| : (child = ch.next) {
        if (ch.kind != .block or ch.out != .none) continue;
        const at = y0 +| ch.y;
        if (ch.field == .none and !ch.flags.replaced and ch.frame.vertical() == c.frame.vertical() and (box_mod.scrollsAlong(ch.style.box.overflow_x) or box_mod.scrollsAlong(ch.style.box.overflow_y))) {
            if (ch.first_baseline) |b| noteShown(m, at +| b -| 1, at +| b, found);
            noteShown(m, at +| ch.height -| 1, at +| ch.height +| ch.margin[bottom], found);
        } else if (ch.flags.flow_root or ch.part != .none or box_mod.holdsItems(ch)) {
            if (ch.first_baseline) |b| noteShown(m, at +| b -| 1, at +| b, found);
            if (ch.last_baseline) |b| noteShown(m, at +| b -| 1, at +| b, found);
        } else shownBaselines(m, ch, at, found);
    }
}

/// A baseline `y` down the flow noted where it is shown: in the piece
/// that holds `in` - a line's top, as one on a column's end is in it.
fn noteShown(m: *const box_mod.Multicol, in: i32, y: i32, found: *[2]?i32) void {
    const b = y +| box_mod.shiftOf(m, 0, in)[1];
    found[0] = if (found[0]) |f| @min(f, b) else b;
    found[1] = if (found[1]) |f| @max(f, b) else b;
}

/// What waits to be positioned absolutely - put aside as the flow of the
/// multi-column container `box` was laid out, from `waiting_from` on -
/// at the end of a set, `sp_top` down the flow, before the spanner `sp`
/// that ends it: shown in the set's last column, which begins at
/// `last_top` (`position.Waiting.column`), at that column's end, as
/// Chrome 159 places it - not at the spanner's top (since 1.69's
/// review; column-balancing-with-span-and-oof-002's boxes whose
/// containing block is not in the flow).
fn pinAtSpanner(l: *Layout, box: *const Box, sp: *const Box, sp_top: i32, last_top: i32, waiting_from: usize) void {
    if (waiting_from >= l.waiting.len) return;
    for (l.waiting.items()[waiting_from..]) |*w| {
        if (w.column != null or !w.box.out.absolutely()) continue;
        // In its own flow, not another's in it.
        var at: ?*const Box = w.container;
        while (at) |a| : (at = a.parent) {
            if (a == box or a.flags.multicol) break;
        }
        if (at != box) continue;
        if (downIn(box, w.container) +| w.y != sp_top or !precedes(box, w.box, sp)) continue;
        w.column = .{ .multicol = box, .y = last_top };
    }
}

/// Whether a multi-column container is in the flow of another, whose
/// columns hold it in: its own `column-fill: auto` filling them as high
/// as that one's let it, not as high as it needs (`layOnce`), as Blink
/// has one constrained by an outer fragmentation context.
fn inColumns(box: *const Box) bool {
    var at = box.parent;
    while (at) |a| : (at = a.parent) {
        if (a.flags.multicol) return true;
    }
    return false;
}

/// The boxes in the flow of the multi-column container `box` positioned
/// relatively - or put out of an inline box positioned so -, not those in
/// a multi-column container in it, nor what is positioned absolutely:
/// each moved back to where the flow put it, and into `list` with how far
/// (`box.Rel`) - its flow broken so, as Blink fragments a flow before it
/// offsets what is in it, each shown in the column the flow puts it in,
/// moved from there as far (`reshift`, `box.relDown`): a block after a
/// break that begins a column below its top - above it, for an offset
/// up -, where it would be at the top (text-box-trim-multicol-004/009-
/// ref), and the line after one moved down to below the column's end
/// pushed to the next (text-box-trim-multicol-007-ref; since 1.71's
/// review).
fn unshift(l: *Layout, list: *List(box_mod.Rel), box: *Box) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out.absolutely()) continue;
        const dy = offsetDown(l, c, box);
        if (dy != 0) {
            c.y -|= dy;
            try list.append(l.memory, .{ .box = c, .dy = dy });
        }
        if (!c.flags.multicol) try unshift(l, list, c);
    }
}

/// What `unshift` moved, moved where it is positioned again.
fn reshift(list: []const box_mod.Rel) void {
    for (list) |r| @constCast(r.box).y +|= r.dy;
}

fn relBefore(_: void, a: box_mod.Rel, b: box_mod.Rel) bool {
    return @intFromPtr(a.box) < @intFromPtr(b.box);
}

/// How far down a box in a flow - `cb` the block whose flow it is in -
/// is from where the flow put it: positioned relatively, or put out of
/// an inline box positioned so (`flow.flowTop`).
fn offsetDown(l: *Layout, c: *const Box, cb: *const Box) i32 {
    var dy: i32 = 0;
    if (c.flags.positioned and c.style.layout.position == .relative) dy +|= offsetOf(l, c, cb);
    var split = c.split_from;
    while (split) |ib| : (split = ib.parent) {
        if (ib.kind != .@"inline") break;
        if (ib.flags.positioned and ib.style.layout.position == .relative) dy +|= offsetOf(l, ib, cb);
    }
    return dy;
}

/// How far down a box positioned relatively is moved in `cb`, the block
/// its offsets are of: a percentage of its height where that is given.
fn offsetOf(l: *Layout, b: *const Box, cb: *const Box) i32 {
    const across = cb.border[left] +| cb.padding[left] +| cb.border[box_mod.right] +| cb.padding[box_mod.right];
    const down = cb.border[top] +| cb.padding[top] +| cb.border[bottom] +| cb.padding[bottom];
    const height: ?i32 = if (heightGiven(cb)) cb.height -| down else null;
    return position.relative(l, b, cb.width -| across, height, cb.style.text.direction == .rtl)[1];
}

/// The places the flow of a multi-column container `box` may break, as
/// it is laid out now, sorted by where they end: its own (`collect`) -
/// those in what overflows a box where no box the flow is not broken in
/// is (`Seen.spill`) -, and where the floats in it may break - those
/// the flow beside them does not cover (`floatsIn`).
fn gather(l: *Layout, list: *List(Break), box: *const Box, floated: ?*bool) Error!bool {
    var seen: Seen = .{};
    defer seen.deinit(l);
    try collect(l, list, box, 0, .{}, &seen);
    try spilled(l, list, &seen);
    var floats: List(Floated) = .{};
    defer floats.deinit(l.memory);
    var scratch: List(Break) = .{};
    defer scratch.deinit(l.memory);
    try floatsIn(l, &floats, &scratch, box, 0, .{});
    if (floated) |fl| fl.* = floats.len > 0;
    const stretches = try joinStretches(l, seen.covered.items());
    var tops: List(i32) = .{};
    defer tops.deinit(l.memory);
    for (floats.items()) |f| {
        if (f.pushed) {
            // A break whose next column would begin below it - past the
            // clearance of the box after it -: that column begins with
            // it, the box below where it clears it (tall-float-pushed-to-
            // next-fragmentainer-002).
            for (list.items()) |*b| {
                if (b.slack == 0 and b.end <= f.top and f.top < b.start) b.start = f.top;
            }
        }
        if (f.from >= f.end or f.pushed) {
            if (!strictlyIn(stretches, f.top)) try tops.append(l.memory, f.top);
            if (f.from >= f.end) continue;
        }
        const first = list.len;
        try uncovered(l, list, stretches, f.from, f.end);
        for (list.items()[first..]) |*k| k.mark = .in_float;
    }
    try sortStable(Break, l, list.items(), endsBefore);
    var all = list.items();
    for (all, 0..) |*b, i| {
        if (b.slack == 0) continue;
        const room_end = b.end +| b.slack;
        b.open_end = true;
        if (b.split) continue;
        for (all[i +| 1..]) |o| {
            if (o.end > room_end) break;
            if (o.end == room_end and o.slack == 0) b.open_end = false;
        }
    }
    // A float that may not break, the flow beside it not over its top:
    // a break before it where no other is - none there yet -, the float
    // pushed whole to the next column, as Chrome 158 breaks before it
    // (since 1.61); a room that ends there open at its end still.
    if (tops.len > 0) {
        const n = list.len;
        for (tops.items()) |at| {
            if (!endsAt(list.items()[0..n], at)) try list.append(l.memory, .{ .end = at, .start = at, .last = true });
        }
        if (list.len > n) try sortStable(Break, l, list.items(), endsBefore);
        all = list.items();
    }
    // Whether the flow is one of blocks and lines alone: nothing floated
    // in it, nothing overflowing a box.
    if (seen.spill.len > 0 or floats.len > 0) return false;
    for (all) |b| {
        if (b.reach > b.end) return false;
    }
    return true;
}

/// What overflows a box (`Seen.spill`) into `list`, where no box in the
/// flow it overflows into is that may not break there (since 1.56).
fn spilled(l: *Layout, list: *List(Break), seen: *Seen) Error!void {
    // Nothing overflows: the stretches blocked not sorted for nothing,
    // for each item a column's breaks are looked for in (1.71's review).
    if (seen.spill.len == 0) return;
    for (seen.spill.items()) |b| {
        if (b.slack == 0 and !strictlyIn(seen.blocked.items(), b.end)) try list.append(l.memory, b);
    }
    const blocked = try joinStretches(l, seen.blocked.items());
    for (seen.spill.items()) |b| {
        if (b.slack == 0) continue;
        const first = list.len;
        try uncovered(l, list, blocked, b.end, b.end +| b.slack);
        for (list.items()[first..]) |*k| {
            const at = k.end;
            const slack = k.slack;
            k.* = b;
            k.end = at;
            k.start = at;
            k.slack = slack;
        }
    }
}

/// The places the flow in a box side by side with others - an item, a
/// cell, a float -, its border box `cy` down, may break (`collect`), what
/// overflows a box in it breaking it only where no box in the flow it
/// overflows into may not break, as the container's flow is broken
/// (`gather`): a break in a box that overflows its block above one that
/// avoids breaks is no break there (single-line-row-flex-fragmentation-
/// 039; since 1.71).
fn collectIn(l: *Layout, list: *List(Break), c: *const Box, cy: i32, u: Under) Error!void {
    var seen: Seen = .{ .cover = false };
    defer seen.deinit(l);
    try collect(l, list, c, cy, u, &seen);
    try emptyRoom(l, list, c, cy, u);
    try spilled(l, list, &seen);
}

/// What collecting the breaks of a multi-column container's flow sees
/// (`collect`): the stretches lines and boxes that do not break take
/// (`covered`); those of the boxes in the flow it may not break inside -
/// monolithic, avoiding a break inside (`blocked`) -; the breaks inside
/// what overflows a box, past its end (`spill`), which the flow below
/// the box is broken by only where no blocked box is (since 1.56).
const Seen = struct {
    covered: List([2]i32) = .{},
    blocked: List([2]i32) = .{},
    spill: List(Break) = .{},
    /// Whether `covered` is kept: not where what overflows alone is
    /// looked for (`collectIn`), a stretch for each line - 2,000 flex
    /// containers in 60 columns laid out 14 % slower for them (1.71's
    /// review).
    cover: bool = true,

    fn deinit(s: *Seen, l: *Layout) void {
        s.covered.deinit(l.memory);
        s.blocked.deinit(l.memory);
        s.spill.deinit(l.memory);
    }
};

/// Whether `at` is strictly inside one of `stretches`.
fn strictlyIn(stretches: []const [2]i32, at: i32) bool {
    for (stretches) |st| {
        if (st[0] < at and at < st[1]) return true;
    }
    return false;
}

/// Whether one of `breaks`, sorted by where they end, that is no room
/// ends at `at`.
fn endsAt(breaks: []const Break, at: i32) bool {
    var lo: usize = 0;
    var hi: usize = breaks.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (breaks[mid].end < at) lo = mid + 1 else hi = mid;
    }
    while (lo < breaks.len and breaks[lo].end == at) : (lo += 1) {
        if (breaks[lo].slack == 0) return true;
    }
    return false;
}

/// Breaks anywhere from `from` to `to` down the container but where the
/// flow beside covers it (`covered`: the stretches lines and boxes that
/// do not break take, sorted and joined).
fn uncovered(l: *Layout, list: *List(Break), covered: []const [2]i32, from: i32, to: i32) Error!void {
    // The first stretch that ends past `from`.
    var lo: usize = 0;
    var hi: usize = covered.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (covered[mid][1] <= from) lo = mid + 1 else hi = mid;
    }
    var at = from;
    var i = lo;
    while (at < to) {
        if (i < covered.len and covered[i][0] <= at) {
            at = @max(at, covered[i][1]);
            i += 1;
            continue;
        }
        const stop = if (i < covered.len) @min(to, covered[i][0]) else to;
        if (stop > at) try list.append(l.memory, .{ .end = at, .start = at, .slack = stop -| at });
        at = stop;
    }
}

/// Stretches sorted by where they begin, those that overlap or touch
/// joined, in place: what is left of them the answer.
fn joinStretches(l: *Layout, all: [][2]i32) Error![][2]i32 {
    try sortStable([2]i32, l, all, beginsBefore);
    var n: usize = 0;
    for (all) |c| {
        if (c[1] <= c[0]) continue;
        if (n > 0 and c[0] <= all[n - 1][1]) {
            all[n - 1][1] = @max(all[n - 1][1], c[1]);
        } else {
            all[n] = c;
            n += 1;
        }
    }
    return all[0..n];
}

fn beginsBefore(_: void, a: [2]i32, b: [2]i32) bool {
    return a[0] < b[0];
}

/// `items` sorted by `less`, those alike kept in their order
/// (`memory.sortStable`, the engine's since 1.57).
fn sortStable(comptime T: type, l: *Layout, items: []T, comptime less: fn (void, T, T) bool) Error!void {
    return memory_mod.sortStable(T, l.memory, items, {}, less);
}

fn endsBefore(_: void, a: Break, b: Break) bool {
    return a.end < b.end;
}

/// How far down the border box of `box`, its border box `oy` down the
/// container's, the blocks and lines in its flow reach - past those they
/// are in too: where what a flow root the columns break holds overflows
/// it, painted in the pieces it reaches into (`paint.zig`, since 1.55).
pub fn lowestIn(box: *const Box, oy: i32) i32 {
    var low: i32 = std.math.minInt(i32);
    if (box.lines) |ls| {
        const cy = oy +| box.border[top] +| box.padding[top];
        for (ls.lines) |ln| low = @max(low, cy +| ln.top +| ln.height);
        return low;
    }
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none or c.flags.clamped) continue;
        low = @max(low, oy +| c.y +| c.height);
        if (breakable(c) and !clipsDown(c)) low = @max(low, lowestIn(c, oy +| c.y));
    }
    return low;
}

/// Whether a box cuts what overflows it down off (`overflow-y` `clip`;
/// `hidden` scrolls, monolithic): what does, not broken past its end.
fn clipsDown(c: *const Box) bool {
    return c.flags.clips and c.style.box.overflow_y != .visible;
}

/// How far down the border box of `box`, its border box `oy` down the
/// container's, the floats in the flow roots in its flow that the
/// columns break reach - not those of the container's own formatting
/// context (`own`), which its floats' lowest has (`Bfc.lowest`) -: a
/// float that overflows a flex item in a column of them broken across
/// the columns as one in the flow, and painted in each, as Chrome 159
/// breaks it (`paint.inlineChild`; since 1.70).
pub fn floatsLowIn(box: *const Box, oy: i32, own: bool) i32 {
    var low: i32 = std.math.minInt(i32);
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            .@"inline" => {
                low = @max(low, floatsLowIn(c, oy, own));
                continue;
            },
            else => {},
        }
        if (c.kind != .block or c.flags.clamped) continue;
        if (c.out.floats()) {
            if (!own) low = @max(low, oy +| c.y +| c.height);
            continue;
        }
        if (c.first == null or c.out != .none or !breakable(c)) continue;
        low = @max(low, floatsLowIn(c, oy +| c.y, own and !c.flags.flow_root and !isItem(c)));
    }
    return low;
}

/// Whether `c` is a flex or grid item: a formatting context of its own.
fn isItem(c: *const Box) bool {
    const p = c.parent orelse return false;
    return box_mod.isFlexContainer(p) or box_mod.isGridContainer(p);
}

/// The columns what is positioned absolutely in a multi-column
/// container's flow - its containing block in the flow - is broken
/// across, as Chrome 159 breaks what is out of the flow: by its
/// fragmentainers' height alone, from the column its top is in on, in
/// the columns of that set after it, then in more columns past the
/// set's last - made for it in that set's row, as high and as far
/// apart -, whatever the flow does (since 1.62; where a column was
/// higher than the columns alone before, `Multicol.overflows`). `next`
/// gives them one after another, each along the flow as long as its
/// column is high from where the one before ends, shown where its
/// column is.
pub const Spread = struct {
    pieces: []const box_mod.Piece,
    /// The column now, how many columns past the set's last, and where
    /// along the flow the next piece begins.
    i: usize,
    extra: i32 = 0,
    at: i32,

    pub fn next(s: *Spread) box_mod.Piece {
        const c = s.pieces[s.i];
        const h = @max(1, c.height);
        const across = s.extra *| c.step;
        const p = box_mod.Piece{
            .top = s.at,
            .bottom = s.at +| h,
            .dx = c.dx +| across,
            .dy = c.top +| c.dy -| s.at,
            .left = c.left +| across,
            .width = c.width,
            .height = h,
            .step = c.step,
        };
        s.at = p.bottom;
        // The next column of the set - a spanner's piece is none -, or
        // one past its last.
        if (s.extra == 0 and s.i + 1 < s.pieces.len and s.pieces[s.i + 1].height > 0) s.i += 1 else s.extra +|= 1;
        return p;
    }
};

/// Where what is positioned absolutely from `y` down the flow of a
/// multi-column container is broken (`Spread`): from the piece `y` is
/// in, as the flow is shown (`box.shiftOf`); null where that is a
/// spanner's, or where the flow runs across. `first` the index of that
/// piece.
pub fn spread(m: *const box_mod.Multicol, y: i32) ?Spread {
    if (m.across or m.pieces.len == 0) return null;
    var k: usize = m.pieces.len - 1;
    for (m.pieces, 0..) |p, i| {
        if (y < p.bottom) {
            k = i;
            break;
        }
    }
    const c = m.pieces[k];
    if (c.height <= 0) return null;
    return .{ .pieces = m.pieces, .i = k, .at = c.top };
}

/// How far down the flow what a box positioned absolutely, its border
/// box `y` down, holds reaches: its border box, and what overflows it
/// where it does not cut that off - in the columns it is broken across
/// too (`Spread`), as Chrome 159 breaks it.
pub fn reachOf(b: *const Box, y: i32) i32 {
    var end = y +| b.height;
    if (!b.flags.clips) end = @max(end, lowestIn(b, y));
    return end;
}

/// How far down the flow of the multi-column container `container` what
/// a box positioned absolutely in it, `a` - its border box `ay` down -,
/// is broken across its columns (`Spread`): as far as it reaches
/// (`reachOf`), but not past the end of a box around it in the flow that
/// cuts what it holds off down it, which Chrome 159 makes no fragment of
/// past its own last.
pub fn spreadEnd(container: *const Box, a: *const Box, ay: i32) i32 {
    var end = reachOf(a, ay);
    var at = a.parent;
    while (at) |x| : (at = x.parent) {
        if (x == container) break;
        if (x.kind == .block and x.flags.clips and x.style.box.overflow_y != .visible) end = @min(end, downIn(container, x) +| x.height);
    }
    return end;
}

/// Where what is positioned absolutely inside `c` - a box in the flow
/// of the multi-column container `container`, its border box `cy` down
/// it -, its containing block in that flow (`cbInFlow`), begins and
/// ends down that flow (`spreadEnd`): what a stacking context `c` makes
/// paints in the columns it is broken across, as Blink paints the
/// fragments of what is out of the flow in it (css-break's abspos-in-
/// opacity-002/003, out-of-flow-in-multicolumn-030, -075; since 1.74).
/// Null where there is none - not in a multi-column container inside
/// `c`, which breaks its own.
pub fn positionedHeld(container: *const Box, c: *const Box, cy: i32) ?[2]i32 {
    var held: ?[2]i32 = null;
    heldIn(container, c, c, cy, &held);
    return held;
}

fn heldIn(container: *const Box, c: *const Box, b: *const Box, by: i32, held: *?[2]i32) void {
    var child = b.first;
    while (child) |d| : (child = d.next) {
        switch (d.kind) {
            .text, .line_break => continue,
            else => {},
        }
        if (d.flags.clamped or d.flags.skipped) continue;
        const dy = if (d.kind == .@"inline") by else by +| d.y;
        if (d.out.absolutely() and cbInFlow(container, d)) {
            const end = spreadEnd(container, d, dy);
            held.* = if (held.*) |h| .{ @min(h[0], dy), @max(h[1], end) } else .{ dy, end };
        }
        if (d.flags.multicol) continue;
        heldIn(container, c, d, dy, held);
    }
}

/// The boxes positioned absolutely in the flow of `b` - inside the
/// multi-column container `container` - whose containing block is in
/// that flow (`Spread`), in its order - those in another such box after
/// it, broken each on its own as Chrome 159 breaks them: not those in a
/// spanner, nor in a multi-column container in it, which breaks its own.
fn positionedIn(l: *Layout, list: *List(*Box), container: *const Box, b: *const Box) Error!void {
    var child = b.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            else => {},
        }
        if (c.out.absolutely() and cbInFlow(container, c)) try list.append(l.memory, c);
        if (c.flags.spanner or c.flags.multicol or c.flags.clamped or c.flags.skipped) continue;
        try positionedIn(l, list, container, c);
    }
}

/// Whether a box positioned absolutely in a multi-column container's
/// flow is broken across its columns: its containing block is in the
/// flow - one that is the container, or outside it, is not -, and it may
/// break inside, as Chrome 159 lays it out (since 1.62).
pub fn brokenBy(container: *const Box, a: *const Box) bool {
    return cbInFlow(container, a) and breaksInside(a);
}

/// Whether the containing block of a box positioned absolutely in a
/// multi-column container is in its flow (`brokenBy`): what may not
/// break in it - monolithic - shown whole, its columns as high as it;
/// one whose containing block is not shown where it is placed, as
/// Chrome 159 lays it out, not in a column (since 1.62).
pub fn cbInFlow(container: *const Box, a: *const Box) bool {
    const cb = position.containingBlockOf(a) orelse return false;
    return cb != container and isInside(cb, container);
}

/// Whether `a` comes before `b` in the tree, both inside `container`.
fn precedes(container: *const Box, a: *const Box, b: *const Box) bool {
    var at: ?*const Box = a;
    while (at) |x| : (at = x.parent) {
        if (x == container) return false;
        var next = x.next;
        while (next) |n| : (next = n.next) {
            if (n == b or isInside(b, n)) return true;
        }
    }
    return false;
}

/// Whether `b` is inside `container`.
fn isInside(b: *const Box, container: *const Box) bool {
    var at = b.parent;
    while (at) |a| : (at = a.parent) {
        if (a == container) return true;
    }
    return false;
}

/// What the boxes positioned absolutely in the flow of `box`, broken
/// across its columns (`Spread`), hold pushed down at the end of each
/// column they are broken at where it may not break there - as the flow
/// is (`Pusher`), a box broken reaching to its column's end -, each
/// grown with it where its height is not given, as Chrome 159 lays out
/// what is out of the flow in its fragmentainers (since 1.62).
fn breakPositioned(l: *Layout, box: *Box, m: *const box_mod.Multicol, boxes: []const *Box, gaps: *List(box_mod.Gap)) Error!void {
    var list: List(Break) = .{};
    defer list.deinit(l.memory);
    for (boxes) |a| {
        const u = under(.{}, a, 0);
        if (u.avoid or !breaksInside(a)) continue;
        const ay = downIn(box, a);
        var sp = spread(m, ay) orelse continue;
        var columns_left: u32 = most_spread;
        while (columns_left > 0) : (columns_left -= 1) {
            const w = sp.next();
            const end = spreadEnd(box, a, ay);
            if (w.bottom >= end) break;
            if (w.bottom <= ay) continue;
            list.clear();
            try collect(l, &list, a, ay, under(.{}, a, ay), null);
            try emptyRoom(l, &list, a, ay, under(.{}, a, ay));
            try sortStable(Break, l, list.items(), endsBefore);
            openEnds(list.items());
            const s = @max(ay, w.top);
            const cut = switch (nextCut(list.items(), 0, s, end, w.bottom -| s, false, null)) {
                .cut => |x| x.cut,
                else => continue,
            };
            // What may not break higher than the column: shown sliced.
            if (cut.end > w.bottom or cut.start >= w.bottom) continue;
            var pusher = Pusher{ .l = l, .top = s, .over = 0, .gaps = gaps, .from = cut.from, .multicol = box };
            const content_end = ay +| a.height -| a.border[bottom] -| a.padding[bottom];
            if (cut.start >= content_end) {
                _ = try pusher.inside(a, ay, cut.start, w.bottom, w.bottom);
            } else {
                _ = try pusher.box(a, ay, cut.start, w.bottom, w.bottom);
            }
        }
    }
}

/// How many columns at most what is positioned absolutely is broken
/// across (`Spread`), the last reaching on without end - as it is
/// painted.
pub const most_spread = 512;

/// Of breaks sorted by where they end, each room - a break anywhere in
/// it (`Break.slack`) - open at its end where no other break is there.
fn openEnds(all: []Break) void {
    for (all, 0..) |*b, i| {
        if (b.slack == 0) continue;
        const room_end = b.end +| b.slack;
        b.open_end = true;
        for (all[i +| 1..]) |o| {
            if (o.end > room_end) break;
            if (o.end == room_end and o.slack == 0) b.open_end = false;
        }
    }
}

/// A float in a multi-column container's flow: from where down the
/// container's border box it may break (`from`) to where its border box
/// ends (`end`; `from` there where it may not break); where its border
/// box begins (`top`).
const Floated = struct {
    from: i32,
    end: i32,
    top: i32,
    /// Pushed to the next column as the container was laid out before
    /// (`Box.pushed`): a break before it as before one that may not
    /// break (`gather`).
    pushed: bool = false,
};

/// The floats in the flow of `box`, its border box `oy` down the
/// container's: in it, in the blocks in it not monolithic, in the items
/// of the boxes in it that lay theirs side by side, and in the inline
/// boxes of its lines - placed in the block's border box. `u` what the
/// breaks in `box` are under; `scratch` the list each float's breaks are
/// collected in, one for them all.
fn floatsIn(l: *Layout, list: *List(Floated), scratch: *List(Break), box: *const Box, oy: i32, u: Under) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            .@"inline" => {
                try floatsIn(l, list, scratch, c, oy, u);
                continue;
            },
            else => {},
        }
        if (c.out.floats()) {
            const cy = oy +| c.y;
            const end = cy +| c.height;
            const from = if (u.avoid) end else (try firstBreaksIn(l, scratch, c, cy, under(u, c, cy)))[0];
            try list.append(l.memory, .{ .from = from, .end = end, .top = cy, .pushed = c.pushed > 0 });
            continue;
        }
        if (breakable(c)) try floatsIn(l, list, scratch, c, oy +| c.y, under(u, c, oy +| c.y));
    }
}

/// The spanners in the flow of `box`, in its order: its children's,
/// and those of the blocks in it that begin no formatting context.
/// Whether a multi-column container's flow holds a spanner
/// (`spannersIn`).
fn hasSpanners(box: *const Box) bool {
    return firstSpannerIn(box) != null;
}

/// The first spanner in a multi-column container's flow
/// (`spannersIn`).
fn firstSpannerIn(box: *const Box) ?*const Box {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none) continue;
        if (c.flags.spanner) return c;
        if (!c.flags.flow_root and c.part == .none and !c.flags.replaced) {
            if (firstSpannerIn(c)) |sp| return sp;
        }
    }
    return null;
}

fn spannersIn(l: *Layout, list: *List(*Box), box: *Box) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none) continue;
        if (c.flags.spanner) {
            try list.append(l.memory, c);
        } else if (!c.flags.flow_root and c.part == .none and !c.flags.replaced) {
            try spannersIn(l, list, c);
        }
    }
}

/// How high the spanners in the flow of `box` - a block in a
/// multi-column container's flow, `given` the height its content box is
/// given - are with their margins, which that height leaves out as
/// Chrome 158 breaks the block at them: none where one begins past what
/// the block's pieces before it are given, its height spent before it
/// (`flow.zig`; since 1.61).
pub fn spannedIn(box: *const Box, given: i32) i32 {
    var sum: i32 = 0;
    const edge = box.border[top] +| box.padding[top];
    if (!spannersFit(box, -edge, given, &sum)) return 0;
    return sum;
}

/// Adds to `sum` the spanners in the flow of `b`, its border box `dy`
/// down from the content box of the block `spannedIn` measures; false
/// where one begins past `given` and the spanners above it.
fn spannersFit(b: *const Box, dy: i32, given: i32, sum: *i32) bool {
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none) continue;
        if (c.flags.spanner) {
            if (dy +| c.y -| c.margin[top] > given +| sum.*) return false;
            sum.* +|= c.margin[top] +| c.height +| c.margin[bottom];
        } else if (!c.flags.flow_root and c.part == .none and !c.flags.replaced) {
            if (!spannersFit(c, dy +| c.y, given, sum)) return false;
        }
    }
    return true;
}

/// The flow of a multi-column container that holds spanners, in its
/// order across them as Chrome 159 lays it out (since 1.63): what comes
/// before a spanner - what overflows the blocks before it too - in the
/// column set above it, the spanner moved down below what reaches past
/// its top; what comes after a block whose height ends above a spanner
/// in it - one its height did not count (`spannedIn`) - moved below the
/// spanner, as far as it was below the block's content; what follows
/// either moved with it, a block not given a height growing with what
/// it holds (multicol-span-all-children-height-012, 013).
const Order = struct {
    /// How far down the flow what came since the last spanner reaches.
    low: i32 = std.math.minInt(i32),
    /// Where the last spanner's border box ends, and how many were met.
    spanner_end: i32 = 0,
    seen: u32 = 0,
};

/// `Order` for the children of `b`, its border box `oy` down the flow;
/// how far the last of them were moved the answer.
fn orderSpanners(l: *Layout, b: *Box, oy: i32, o: *Order) i32 {
    var add: i32 = 0;
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block) continue;
        if (add != 0) moveBy(l, c, add);
        if (c.out != .none or c.flags.clamped or c.flags.legend) continue;
        const cy = oy +| c.y;
        if (c.flags.spanner) {
            const at = cy -| c.margin[top];
            if (o.low > at) {
                const d = o.low -| at;
                moveBy(l, c, d);
                add +|= d;
            }
            // Its border box's end: its margins collapse with those of
            // a spanner after it.
            o.spanner_end = oy +| c.y +| c.height;
            o.low = o.spanner_end;
            o.seen += 1;
            continue;
        }
        if (!c.flags.flow_root and c.part == .none and !c.flags.replaced and c.lines == null) {
            const seen = o.seen;
            const grow = orderSpanners(l, c, cy, o);
            const was = c.height;
            const st = c.style.box;
            if (grow > 0 and st.height.kind == .auto and st.max_height.kind == .none and !c.flags.anonymous) {
                const need = reachIn(c, 0, true) +| c.padding[bottom] +| c.border[bottom];
                c.height = @max(c.height, need);
            }
            add +|= c.height -| was;
            if (o.seen > seen) {
                const content_end = oy +| c.y +| c.height -| c.padding[bottom] -| c.border[bottom];
                if (o.spanner_end > content_end) add +|= o.spanner_end -| content_end;
            }
            o.low = @max(o.low, oy +| c.y +| c.height);
            continue;
        }
        o.low = @max(o.low, cy +| c.height);
        if (breakable(c)) o.low = @max(o.low, lowestIn(c, cy));
    }
    return add;
}

/// A box in a multi-column container's flow moved down `dy` (`Order`,
/// `Pusher`), what waits to be positioned in it statically with it.
fn moveBy(l: *Layout, c: *Box, dy: i32) void {
    c.y +|= dy;
    if (!c.out.absolutely()) return;
    for (l.waiting.items()) |*w| {
        if (w.box != c) continue;
        w.y +|= dy;
    }
}

/// What waits to be positioned absolutely (`Layout.waiting`), found by
/// box as a multi-column container's flow is pushed (`Pusher.move`,
/// `Pusher.pin`): where each box waits - 0 for one that waits more than
/// once, looked for in all -, made as a box is first looked for and
/// again where more or fewer wait since (html.library 1.69's review:
/// each box positioned absolutely below a break was looked for in all
/// that wait - 3,000 of them in 60 columns laid out 28 % slower).
const Waits = struct {
    /// One past where each box waits.
    at: memory_mod.PointerMap(usize) = .{},
    /// How many waited as `at` was made; null before.
    len: ?usize = null,

    const Found = union(enum) { none, at: usize, scan };

    fn deinit(w: *Waits, l: *Layout) void {
        w.at.deinit(l.memory);
    }

    /// Where `c` waits: nowhere, at that place, or to be looked for
    /// in all - where it waits more than once, or memory ran out.
    fn find(w: *Waits, l: *Layout, c: *const Box) Found {
        if (w.len != l.waiting.len) {
            w.at.clear();
            w.len = null;
            for (l.waiting.items(), 0..) |x, i| {
                if (w.at.get(x.box)) |v| {
                    v.* = 0;
                } else w.at.put(l.memory, x.box, i + 1) catch return .scan;
            }
            w.len = l.waiting.len;
        }
        const v = (w.at.get(c) orelse return .none).*;
        if (v == 0 or v - 1 >= l.waiting.len or l.waiting.items()[v - 1].box != c) return .scan;
        return .{ .at = v - 1 };
    }
};

/// How far down a multi-column container's border box the border box
/// of `b`, in its flow, is - as it is laid out, along its flow.
pub fn flowTop(container: *const Box, b: *const Box) i32 {
    return downIn(container, b);
}

/// How far down a container's border box the border box of `b`, in its
/// flow, is.
fn downIn(container: *const Box, b: *const Box) i32 {
    var y: i32 = 0;
    var at: ?*const Box = b;
    while (at) |x| : (at = x.parent) {
        if (x == container) break;
        if (x.kind != .@"inline") y +|= x.y;
    }
    return y;
}

/// How a column set's height is had: balanced, or filled to the height
/// given or to the most it may be.
const Fill = enum { balance, given, most };

/// Multi-column Layout 2's rows of columns (`column-height`,
/// `column-wrap`), as Chrome 159 lays them out (since 1.63): a
/// container's content in rows of columns each `frag` high at most,
/// `gap` apart (`row-gap`; `normal` is 1em) - in one row alone where
/// they do not wrap, more columns than fit beside its last.
const Wrap = struct {
    /// More columns than a row has are put in a row below (`column-wrap:
    /// wrap`, or `auto` with a `column-height`).
    rows: bool,
    /// `column-height`, where it is given.
    column: ?i32,
    /// How high a row's columns are at most: `column-height` - no higher
    /// than the height or `max-height` given -, else the height given, or
    /// the most it may be; null where nothing holds them in.
    frag: ?i32,
    /// Where a height is had - `column-height`, else the height given -
    /// the rows are a grid, each `stride` below the one before and as
    /// high as `frag`: a set begins in the row it is in, or the next
    /// where it is past its end; a spanner that does not fit the rest of
    /// its row - and is not at its top - in the next. Where not, a row is
    /// as high as what it holds; a spanner after it is put where the
    /// next row would begin if the rows were the gap less a pixel apart,
    /// as Chrome 159 puts it (Blink's indefinite column height, -1).
    definite: bool,
    stride: i32,
    gap: i32,
};

/// Where the rows of a container's columns are as they are laid out
/// (`Set.layRows`), where they have a height (`Wrap.definite`): the row
/// now, which begins `top` down its content box, and - where a
/// multi-column container it is in breaks it (`relay`) - the pieces of
/// its content box that one's columns show (`Rows`), as Chrome 159
/// breaks them: a row that does not fit the rest of the piece it begins
/// in, and is not at its top, begins the next; the gap below a row cut
/// off at the end of the piece it ends in; a row higher than a piece
/// broken across it and the next (since 1.63).
const Grid = struct {
    w: Wrap,
    outer: ?Rows = null,
    top: i32 = 0,

    /// Where the row now ends.
    fn end(g: *const Grid) i32 {
        return if (g.w.rows) g.top +| g.w.frag.? else g.w.frag.?;
    }

    /// The piece of the content box an outer container's column shows
    /// that `p` is in: where it begins and ends.
    fn piece(g: *const Grid, p: i32) [2]i32 {
        const far = std.math.maxInt(i32) / 4;
        const o = g.outer orelse return .{ -far, far };
        if (p < o.first) return .{ -far, o.first };
        const each = @max(one_px, o.each);
        const a = o.first +| @divFloor(p -| o.first, each) *| each;
        return .{ a, a +| each };
    }

    /// Where the room from `p` ends: at the row's end, or the piece's.
    fn roomEnd(g: *const Grid, p: i32) i32 {
        return @min(g.end(), g.piece(p)[1]);
    }

    /// On to the next row.
    fn advance(g: *Grid) void {
        var t = g.top +| g.w.stride;
        if (g.outer != null) {
            const ends_in = g.piece(g.end() -| 1);
            if (t > ends_in[1]) t = ends_in[1];
            const in = g.piece(t);
            if (t > in[0] and t +| g.w.frag.? > in[1]) t = in[1];
        }
        g.top = t;
    }

    /// `p` moved into the row it is in - the next where it is past the
    /// end of the one now.
    fn settle(g: *Grid, p: *i32) void {
        if (!g.w.rows) return;
        if (g.outer == null) {
            const e = g.end();
            const stride = @max(1, g.w.stride);
            if (p.* >= e) g.top +|= (@divFloor(p.* -| e, stride) +| 1) *| stride;
        } else {
            var n: u32 = 0;
            while (p.* >= g.end() and n < most_rows * 4) : (n += 1) g.advance();
        }
        if (p.* < g.top) p.* = g.top;
    }

    /// Where the last row that begins above `p` begins.
    fn lastAbove(g: *const Grid, p: i32) i32 {
        if (!g.w.rows or p <= 0) return 0;
        if (g.outer == null) return @divFloor(p -| 1, @max(1, g.w.stride)) *| g.w.stride;
        var r = Grid{ .w = g.w, .outer = g.outer };
        var n: u32 = 0;
        while (n < most_rows * 4) : (n += 1) {
            var next = r;
            next.advance();
            if (next.top >= p or next.top <= r.top) break;
            r = next;
        }
        return r.top;
    }
};

/// A pixel, in 64ths.
const one_px: i32 = 64;

/// The rows of columns of a container (`Wrap`), `known` its content's
/// height where it is given, `most` the most it may be; null where it
/// has neither a `column-height` nor columns that wrap - Multi-column
/// Layout 1's.
fn wrapOf(l: *Layout, st: *const css.Style, known: ?i32, most: ?i32) ?Wrap {
    const c = st.columns;
    const column: ?i32 = if (c.height_auto) null else @max(0, seam.fromPx(c.height));
    const rows = switch (c.wrap) {
        .wrap => true,
        .nowrap => false,
        .auto => column != null,
    };
    if (column == null and !rows) return null;
    const g = st.layout.row_gap;
    const gap: i32 = if (g.normal) seam.fromPx(st.font.size) else @max(0, l.length(g.value, known orelse 0));
    // A pixel at the least, as Blink makes a column (`LayoutUnit(1)`).
    var frag: ?i32 = known orelse most;
    if (column) |h| frag = if (frag) |f| @min(h, f) else h;
    if (frag) |f| frag = @max(one_px, f);
    const slot: ?i32 = column orelse known;
    return .{ .rows = rows, .column = column, .frag = frag, .definite = slot != null, .stride = (slot orelse -one_px) +| gap, .gap = gap };
}

/// The column sets of a container, laid out one after another.
const Set = struct {
    l: *Layout,
    box: *Box,
    pieces: *List(box_mod.Piece),
    rules: *List(box_mod.Rule),
    /// The tables' headers shown again its breaks would show (`Ahead`).
    aheads: []const Ahead = &.{},
    gaps: *List(box_mod.Gap),
    /// Its rows of columns, for the rules in its gaps where its style
    /// asks for what came with 1.42 (`gaps.newInColumns`); null else, the
    /// rules between its columns in `rules`.
    gap_rows: ?*List(box_mod.ColumnRow) = null,
    /// Where the flow may break as it was laid out first.
    breaks: []const Break,
    shape: Shape,
    x0: i32,
    room: i32,
    rtl: bool,
    /// Where the flow ended as it was laid out first, and how much of
    /// it the margins at its end are: those the columns need not hold
    /// (`heldEndOf`).
    flow_end: i32,
    trail: i32 = 0,
    /// How far what follows the sets laid out so far has been pushed
    /// down by their struts.
    shift: i32 = 0,
    /// How high the content of the highest column of the set laid out
    /// last is.
    used: i32 = 0,
    /// Where the set laid out now begins along the flow (`lay`).
    from: i32 = 0,
    /// Whether a column is higher than the columns are: what cannot
    /// break in it is shown past it (`box.Multicol.overflows`).
    overflows: bool = false,
    /// The least height each set is balanced at, by their order, the
    /// set laid out now `index`; where it comes out in more columns
    /// than it has, its floor raised and `again` set (`layout`).
    floors: *List(i32),
    index: usize = 0,
    again: ?*bool = null,
    /// The floats pushed whole to the next column (`Box.pushed`), where
    /// it may be laid out again: `again` set where one is.
    pushed: ?*List(*Box) = null,
    /// What waits to be positioned absolutely, by box, for its pushes
    /// (`Pusher.waits`).
    waits: Waits = .{},
    /// The boxes positioned absolutely in its flow that its columns
    /// break (`Spread`): a set balanced high enough for those whose top
    /// is in it to fit its columns, as Chrome 159 balances it (since
    /// 1.62).
    positioned: []const *Box = &.{},
    /// Where the row of columns laid out last ends along the flow, what
    /// is left of it to the next row (`lay`'s `cap`); null where all of
    /// it was in that row.
    row_end: ?i32 = null,
    /// The tables' header and footer row groups its breaks show again
    /// (`box.Repeat`, `Pusher.repeats`).
    repeats: ?*List(box_mod.Repeat) = null,
    /// The row is below the top of the column of the multi-column
    /// container it is in: what may not break and is higher than the
    /// row begins the next row, not shown overflowing it, as Chrome 159
    /// pushes it (`lay`'s `cap`).
    row_soft: bool = false,
    /// Its first column not left without what it may hold there, where
    /// the break before the container is avoided (`Rows.soft`).
    row_keep: bool = false,
    /// Whether anything is floated in the flow (`gather`,
    /// `Pusher.floats`).
    floated: bool = true,
    /// The least the last column of a row of so many columns (`lay`'s
    /// `cap`) lacked to hold what it breaks - what moves on to the next
    /// row, in the next column of a container around it -: that one's
    /// columns balanced higher by it, as Blink propagates the space
    /// short there to the fragmentainer outside, not that of a break
    /// between two columns of a row (since 1.70).
    least: i32 = std.math.maxInt(i32),
    /// A set came out in more columns than it has - or a multi-column
    /// container in its flow did (`Kept.overfull`) -: where a container
    /// around it breaks it, what is left is for that one's next column,
    /// which that one's columns are balanced higher for (since 1.70).
    overfull: bool = false,
    /// How often the container was laid out again for a multi-column
    /// container in its flow shown past its columns alone, its set
    /// balanced higher (`most_nested_tries`); null where it is not laid
    /// out again for that: where a container around it may break it,
    /// which lays it out again in rows (`relay`). Containers in
    /// containers each laid out again for it would lay out the innermost
    /// as many times over as they are deep - six deep 27 times as long
    /// as by 1.69 -, and a set grown each time by the least an inner one
    /// lacked comes out no closer to Chrome 159's after the first (since
    /// 1.70's review).
    nested_tries: ?*u32 = null,

    /// Whether the flow from `from` to `to` fits the set's columns `h`
    /// high, as it was laid out first: what may not break in a column.
    fn fitsIn(s: *const Set, from: i32, to: i32, h: i32) bool {
        const os = from -| s.shift;
        const oe = to -| s.shift;
        if (oe <= os) return true;
        const own = within(s.breaks, os, oe);
        return cutsOf(own, os, oe -| s.trail, h, null, brokenAt(own, os), s.aheads) <= s.shape.count;
    }

    /// How high the columns of the set of the flow from `from` to `to`
    /// - up to `spanner`, or the last - must be for each box
    /// positioned absolutely whose top is in it to fit them, all of it
    /// from where it is on (`Spread`) - one that may not break whole in a
    /// column, as high as it reaches from the set's top where it begins
    /// above its own height, else as high as it -, as Chrome 159 balances
    /// them; 0 where none is.
    fn positionedNeed(s: *const Set, from: i32, to: i32, spanner: ?*const Box) i32 {
        var need: i32 = 0;
        const n: i32 = @intCast(@max(1, s.shape.count));
        for (s.positioned) |a| {
            const ay = downIn(s.box, a);
            if (ay < from) continue;
            // One right at the spanner the set ends at: the set's where
            // it comes before it, as Blink balances the columns with the
            // out-of-flow boxes laid out in them (column-balancing-with-
            // span-and-oof-002; since 1.69).
            if (spanner) |sp| {
                if (ay > to or (ay == to and !precedes(s.box, a, sp))) continue;
            }
            const reach = reachOf(a, ay) -| from;
            if (!breaksInside(a)) {
                need = @max(need, if (ay -| from < a.height) reach else a.height);
                continue;
            }
            if (reach > 0) need = @max(need, std.math.divCeil(i32, reach, n) catch 0);
        }
        return need;
    }

    /// What is positioned absolutely in the set of the flow from `from`
    /// to `to` before `spanner` - its containing block in the flow - that
    /// reaches past the set's last column, which begins at `last`: in
    /// columns of the set after that one (`k`), as high as its columns
    /// (`h`), the spanner and all after it moved down the flow past them,
    /// as Blink lays out what is out of the flow of a row of columns in
    /// fragmentainers of that row added after its last (column-balancing-
    /// with-span-and-oof-002; since 1.69). How many columns that adds.
    fn positionedColumns(s: *Set, spanner: *const Box, from: i32, to: i32, last: i32, shown: i32, h: i32, k: u32) Error!u32 {
        var reach: i32 = to;
        for (s.positioned) |a| {
            const ay = downIn(s.box, a);
            if (ay < from or ay > to or (ay == to and !precedes(s.box, a, spanner))) continue;
            reach = @max(reach, spreadEnd(s.box, a, ay));
        }
        const room_end = @max(to, last +| h);
        if (reach <= room_end) return 0;
        const n: u32 = @intCast(@min(most_spread, std.math.divCeil(i32, reach -| room_end, h) catch 0));
        if (n == 0) return 0;
        // The last column's room below what it holds, then the columns
        // added, along the flow.
        const added = (room_end -| to) +| @as(i32, @intCast(n)) *| h;
        var pusher = Pusher{ .l = s.l, .top = to, .over = 0, .gaps = s.gaps, .waits = &s.waits };
        const moved = try pusher.inside(s.box, 0, to, to +| added, to +| added);
        s.shift +|= moved.after;
        // The last column's piece reaching to its end.
        s.pieces.items()[s.pieces.len - 1].bottom = room_end;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            const top_at = room_end +| @as(i32, @intCast(i)) *| h;
            try s.column(k +| 1 +| i, top_at, top_at +| h, top_at +| h, shown, h);
        }
        return n;
    }

    /// How high the tallest run of the flow from `from` to `to` between
    /// the breaks forced in it is, as it was laid out first: the height
    /// of columns `column-fill: auto` fills where nothing holds them in
    /// (`layOnce`), each run in a column of its own.
    fn forcedRun(s: *const Set, from: i32, to: i32) i32 {
        const os = from -| s.shift;
        const oe = to -| s.shift;
        if (oe <= os) return 0;
        const fit = @max(os, @min(oe, s.endsOf(null)[1] -| s.shift));
        var most: i32 = 0;
        var start = os;
        for (within(s.breaks, os, oe)) |b| {
            if (!b.forced or b.end < start) continue;
            most = @max(most, b.end -| start);
            start = b.start;
        }
        return @max(most, fit -| start);
    }

    /// Where the set before `spanner` ends, as the struts so far left
    /// the flow: at its top; where the flow ends after the last.
    fn endOf(s: *const Set, spanner: ?*Box) i32 {
        return s.endsOf(spanner)[0];
    }

    /// Where the set before `spanner` ends (`endOf`), and where what the
    /// columns are to hold of it ends: the last set without the margins
    /// at the end of the flow, which Blink truncates at the end of a
    /// column, its first guess alone making room for them
    /// (`ResolveColumnAutoBlockSizeInternal`), as Chrome 158 balances
    /// the columns (since 1.57) - a set before a spanner without the
    /// margins at its end too, which collapse with none of the spanner's
    /// (`Box.trailing`), as Chrome 159 truncates them (since 1.70).
    fn endsOf(s: *const Set, spanner: ?*Box) [2]i32 {
        if (spanner) |sp| {
            const at = downIn(s.box, sp) -| sp.margin[top];
            // Before one in a block of the flow, a set that holds
            // nothing above them keeps them (since 1.70's review).
            const held = at -| @max(0, sp.trailing);
            return .{ at, if (held <= s.from and sp.parent != s.box) at else held };
        }
        const flowed = s.flow_end +| s.shift;
        const low = lowestIn(s.box, 0);
        const end = @max(@max(flowed, low), endIn(s.box, 0));
        if (s.trail <= 0) return .{ end, end };
        return .{ end, @min(end, @max(flowed -| s.trail, low)) };
    }

    /// The set of the flow from `from` to `to`, as it is now - up to
    /// `spanner`, or to the end -, shown from `shown` down the
    /// container's border box, in `left_room` at most where that is
    /// known - all of it where it is filled (`fill`): its columns'
    /// pieces and rules kept, its height the answer.
    fn lay(s: *Set, from: i32, to_in: i32, spanner: ?*Box, shown: i32, left_room: ?i32, fill: Fill, stretch: bool, cap: ?u32) Error!i32 {
        s.used = 0;
        s.row_end = null;
        s.from = from;
        const need = s.positionedNeed(from, to_in, spanner);
        // Of no height: none, or a column for what it holds, the set
        // no higher for it.
        const empty = to_in <= from and need == 0;
        if (empty and !s.holdsAt(from)) return 0;
        const l = s.l;
        // Where what the columns are to hold ends (`endsOf`).
        var fit = @max(from, @min(to_in, s.endsOf(spanner)[1]));
        // As the flow was laid out first.
        const os = from -| s.shift;
        const oe = to_in -| s.shift;
        const own = within(s.breaks, os, oe);
        var h: i32 = undefined;
        if (fill != .balance) {
            h = left_room.?;
        } else {
            // Before a spanner in a block of the flow, the margins at the
            // set's end in no guess either, as Blink breaks the block
            // before it, its fragment ending where what it holds does
            // (since 1.70's review).
            const nested = if (spanner) |sp| sp.parent != s.box else false;
            const guess_end = if (nested) @max(os, fit -| s.shift) else oe;
            h = @max(try balance(own, os, guess_end, fit -| s.shift, s.shape.count, s.aheads), need);
            if (s.index < s.floors.len) h = @max(h, s.floors.items()[s.index]);
            if (left_room) |r| h = @min(h, r);
        }
        // A pixel high at the least, as Blink has a column (since 1.69:
        // multicol-zero-height-001/003).
        h = @max(h, one_px);
        // The least a column lacks to hold what it breaks.
        var short: i32 = std.math.maxInt(i32);
        // Column by column: where the flow breaks taken from it as the
        // struts so far have left it - what is broken grows, and boxes
        // side by side each break where they may (since 1.56) -, what
        // follows the break pushed to the top of the next column.
        var breaks: List(Break) = .{};
        defer breaks.deinit(l.memory);
        var t = from;
        var to = to_in;
        var k_col: u32 = 0;
        // As high as the columns' content is, where filled to the most.
        var used: i32 = 0;
        // The breaks as gathered last, `lift` above where they are now:
        // gathered again only where a push left the flow other than all
        // of it after the break pushed down alike (`Pusher.plain`) - in
        // a flow of blocks and lines, nothing floated nor overflowing
        // (`gather`'s answer) -, else for each column the flow would be
        // gone through again (html.library 1.56's review: 5,000
        // paragraphs in 600 columns laid out 7 times slower than by
        // 1.55). `first` the first of them not above the column.
        var fresh = true;
        var simple = false;
        var lift: i32 = 0;
        var first: usize = 0;
        // No more columns than so many: what is left is in the last.
        var columns_left: u32 = most_columns * 4;
        // A row of so many columns (`cap`) laid out: the rest of the flow
        // to the next row. What its last column lacked (`least`).
        var capped = false;
        var leave: i32 = std.math.maxInt(i32);
        // A multi-column container in its flow shown past its columns.
        var nested = false;
        // A column of the row broken where a break is avoided, or
        // overflowed (`row_soft`).
        var row_violated = false;
        while (columns_left > 0) : (columns_left -= 1) {
            if (cap) |most| {
                if (k_col >= most) {
                    capped = true;
                    break;
                }
            }
            if (fresh) {
                breaks.clear();
                simple = try gather(l, &breaks, s.box, &s.floated);
                lift = 0;
                first = 0;
            }
            const all = breaks.items();
            const ot = t -| lift;
            const oto = to -| lift;
            while (first < all.len and all[first].end +| all[first].slack <= ot) first += 1;
            const mine = all[first..endingBefore(all, first, oto)];
            var col_short: i32 = std.math.maxInt(i32);
            const next_cut = nextCut(mine, 0, ot, fit -| lift, h, false, &col_short);
            // What is left overflowing the column, no break after it: to
            // the next row too where the row may begin it, as below
            // (inline-skipping-fragmentainer-001; since html.library 1.77).
            if (next_cut != .cut and !(s.row_soft and !row_violated and fit -| lift > ot +| h)) break;
            if (next_cut == .cut) short = @min(short, col_short);
            // In a row below the top of the column it is in, what does not
            // fit a column but overflowing it or broken where a break is
            // avoided begins the next row - not after a column of the row
            // broken so already, nor in its first where the break before
            // the container is avoided (`row_keep`), as Blink keeps a
            // break no better than those it has taken (multicol-nested-
            // 015/016/019; since 1.69).
            if (s.row_soft and !row_violated and nextCut(mine, 0, ot, fit -| lift, h, true, null) == .never) {
                if (!(s.row_keep and k_col == 0)) {
                    // The row's columns left, after one that holds
                    // some of it: empty, what the break is in broken
                    // at the top of each, as Blink leaves them (multicol-
                    // nested-016).
                    if (cap) |most| {
                        while (k_col > 0 and k_col < most) : (k_col += 1) {
                            var pusher = Pusher{ .l = l, .top = t, .over = 0, .gaps = s.gaps, .multicol = s.box, .waits = &s.waits, .repeats = s.repeats };
                            const moved = try pusher.inside(s.box, 0, t, t +| h, t +| h);
                            s.shift +|= moved.after;
                            try s.column(k_col, t, t +| h, t +| h, shown, h);
                            t +|= h;
                        }
                    }
                    capped = true;
                    break;
                }
                row_violated = true;
            }
            const at = switch (next_cut) {
                .cut => |x| x.cut,
                else => break,
            };
            const c = Cut{ .end = at.end +| lift, .start = at.start +| lift, .from = at.from, .keep = at.keep +| lift, .trims = at.trims };
            if (check_lifted and !fresh) try s.checkLifted(t, to, fit, h, c, spanner, all[first..], lift);
            used = @max(used, @min(h, c.end -| t));
            const held = @max(@max(t +| h, c.end), c.keep);
            // The line the next column begins with trimmed at its start
            // (`text-box-trim`, since 1.71): what follows higher by as
            // much, the column beginning at its trimmed top
            // (`text_box.zig`).
            const trim_cut = text_box.startCut(l, s.box, c.start);
            const next = text_box.columnStart(held, c.start, trim_cut);
            const dest = next -| trim_cut;
            var pusher = Pusher{ .l = l, .top = t, .over = next -| (t +| h), .gaps = s.gaps, .from = c.from, .end = if (spanner != null) to else std.math.maxInt(i32), .multicol = s.box, .pushed = s.pushed, .floats = s.floated, .fresh = s.shift, .waits = &s.waits, .repeats = s.repeats };
            const moved = try pusher.inside(s.box, 0, c.start, dest, t +| h);
            text_box.trimMoved(s.box, dest, trim_cut);
            // The block before it ending at its last line trimmed.
            if (c.trims) text_box.trimAtEnd(l, s.box, c.end, t +| h);
            // Or one it begins with after a break before a block, trimmed
            // where it is, what follows it higher (1.71's review).
            const pulled = if (trim_cut == 0) text_box.trimAtStart(l, s.box, next) else 0;
            if (pusher.pushed_any) {
                if (s.again) |again| again.* = true;
            }
            short = @min(short, pusher.short);
            col_short = @min(col_short, pusher.short);
            if (pusher.overfull) {
                s.overfull = true;
                nested = true;
            }
            if (k_col +| 1 == (cap orelse s.shape.count)) leave = col_short;
            s.shift +|= moved.after -| pulled;
            try s.column(k_col, t, next, held, shown, h);
            t = next;
            k_col +|= 1;
            // With the tables' headers shown again below the break
            // (`Pusher.extra`).
            const pushed = dest -| c.start +| pusher.extra;
            if (pulled == 0 and simple and pusher.plain and moved.after == pushed and c.start >= c.end) {
                lift +|= pushed;
                to = @max(t, to +| pushed);
                fit = @max(t, fit +| pushed);
                fresh = false;
            } else if (pulled == 0 and simple and pusher.uniform and c.start >= c.end and pusher.dirty != null and
                try s.mend(&breaks, &first, lift +| moved.after, pusher.dirty.?))
            {
                // A row of boxes side by side broken, all else after the
                // break moved alike: its breaks gathered again alone.
                lift +|= moved.after;
                const ends = s.endsOf(spanner);
                to = @max(t, ends[0]);
                fit = @max(t, ends[1]);
                fresh = false;
            } else {
                const ends = s.endsOf(spanner);
                to = @max(t, ends[0]);
                fit = @max(t, ends[1]);
                fresh = true;
            }
        }
        if (capped) {
            s.row_end = t;
        } else {
            try s.column(k_col, t, to, fit, shown, h);
            used = @max(used, @min(h, to -| t));
            if (spanner) |sp| k_col +|= try s.positionedColumns(sp, from, to, t, shown, h, k_col);
        }
        if (capped or k_col +| 1 > s.shape.count) s.least = @min(s.least, leave);
        if (!capped and k_col +| 1 > s.shape.count) s.overfull = true;
        s.used = used;
        // Balanced, but in more columns than it has: to be laid out again
        // as much higher as a column lacked the least.
        if (fill == .balance and short != std.math.maxInt(i32) and (left_room == null or h < left_room.?)) {
            if (s.again) |again| {
                const goal: u32 = @max(s.shape.count, cutsOf(own, os, oe, oe -| os, null, false, s.aheads));
                // Or a multi-column container in it shown past its
                // columns (`overfull`), so often at most
                // (`nested_tries`).
                const more = k_col +| 1 > goal;
                const inner_short = !more and nested and if (s.nested_tries) |n| n.* < most_nested_tries else false;
                if (inner_short) s.nested_tries.?.* += 1;
                if (more or inner_short) {
                    while (s.floors.len <= s.index) try s.floors.append(l.memory, 0);
                    s.floors.items()[s.index] = h +| @max(1, short);
                    again.* = true;
                }
            }
        }
        if (fill == .most) h = @max(1, used);
        // The rules between two columns: in the gaps' rows where
        // `gap_rows` takes them (since 1.72).
        const st = s.box.style.columns;
        if (s.gap_rows) |rows| {
            const ruled = if (capped) k_col -| 1 else k_col;
            try rows.append(l.memory, .{
                .y = shown,
                .height = if (stretch and left_room != null) @max(h, left_room.?) else h,
                .set = @intCast(s.index),
                .used = ruled +| 1,
                .count = s.shape.count,
                .given = s.box.style.columns.count != 0,
                .x0 = s.x0,
                .room = s.room,
                .width = s.shape.width,
                .gap = s.shape.gap,
                .rtl = s.rtl,
            });
        } else if (st.rule_style != .none and st.rule_style != .hidden and st.rule_width > 0) {
            const w = seam.fromPx(st.rule_width);
            const rule_h = if (stretch and left_room != null) @max(h, left_room.?) else h;
            var k: u32 = 0;
            const ruled = if (capped) k_col -| 1 else k_col;
            while (k < ruled) : (k +|= 1) {
                const middle = s.columnLeft(k) +| if (s.rtl) -@divTrunc(s.shape.gap, 2) else s.shape.width +| @divTrunc(s.shape.gap, 2);
                try s.rules.append(l.memory, .{ .x = middle -| @divTrunc(w, 2), .y = shown, .width = w, .height = rule_h });
            }
        }
        return if (empty) 0 else h;
    }

    /// The column sets and spanners of a container whose columns have a
    /// height or wrap (`Wrap`), its content box `y0` down its border box,
    /// as Chrome 159 lays them out (since 1.63): each set in rows - as
    /// many columns as it has in each, filled to the row's end, or as
    /// high as the runs between the forced breaks that end the row are
    /// where they are balanced and fit it -, its last row balanced, or
    /// filled where `column-fill` is `auto` and a height is had; a
    /// spanner where it fits. How high its content is - where a
    /// `column-height` is given, to the end of the last row it reaches
    /// into - and how far what it shows reaches are the answer.
    fn layRows(s: *Set, w: Wrap, spanners: []const *Box, y0: i32, outer: ?Rows) Error![2]i32 {
        const l = s.l;
        const fill_auto = s.box.style.columns.fill == .auto;
        const big: i32 = std.math.maxInt(i32) / 4;
        var g = Grid{ .w = w, .outer = outer };
        var from = y0;
        var p: i32 = 0;
        var next: usize = 0;
        // Where the spanner before the set begins, where it was moved to
        // the top of the next row.
        var rules_from: ?i32 = null;
        while (true) {
            const spanner: ?*Box = if (next < spanners.len) spanners[next] else null;
            // Where the set would begin: its first row's rules from there,
            // where it begins in the next row - after a spanner moved to
            // the top of its row, from that top -, as Chrome 159 rules
            // them.
            const begun = rules_from orelse p;
            rules_from = null;
            if (w.definite) g.settle(&p);
            var t = from;
            var row: u32 = 0;
            const rules_mark = s.rules.len;
            const rows_mark = if (s.gap_rows) |gr| gr.len else 0;
            const first_shown = p;
            var row_shown = p;
            while (true) : (row += 1) {
                // Where the set ends, as the struts so far have pushed it.
                const to = s.endOf(spanner);
                const room = if (w.definite) g.roomEnd(p) -| p else w.frag orelse big;
                const avail: i32 = @max(one_px, room);
                row_shown = p;
                const more = w.rows or (outer != null and p +| avail < g.end());
                if (!more or row + 1 >= most_rows or s.fitsIn(t, to, avail)) {
                    const fill: Fill = if (spanner != null or !fill_auto or w.frag == null) .balance else if (w.definite) .given else .most;
                    p +|= try s.lay(t, @max(t, to), spanner, y0 +| p, avail, fill, spanner == null and w.definite and p +| avail >= g.end(), null);
                    break;
                }
                // A row the runs between its forced breaks end, balanced.
                var h: i32 = avail;
                if (spanner != null or !fill_auto) {
                    if (try s.rowBalanced(t, to, avail)) |b| h = b;
                }
                _ = try s.lay(t, @max(t, to), spanner, y0 +| p, h, .given, false, s.shape.count);
                t = s.row_end orelse {
                    p +|= h;
                    break;
                };
                if (w.definite) {
                    // The row on in the next piece where it reaches past
                    // the end of this one.
                    const piece_end = g.piece(p)[1];
                    if (h == avail and g.end() > piece_end) {
                        if (s.gap_rows) |gr| {
                            if (gr.len > rows_mark) gr.items()[gr.len - 1].continues = true;
                        }
                        p = piece_end;
                    } else {
                        g.advance();
                        p = g.top;
                    }
                } else p +|= (w.column orelse h) +| w.gap;
            }
            if (first_shown > begun) {
                for (s.rules.items()[rules_mark..]) |*r| {
                    if (r.y != y0 +| first_shown) continue;
                    r.y = y0 +| begun;
                    r.height +|= first_shown -| begun;
                }
                if (s.gap_rows) |gr| for (gr.items()[rows_mark..]) |*r| {
                    if (r.y != y0 +| first_shown) continue;
                    r.y = y0 +| begun;
                    r.height +|= first_shown -| begun;
                };
            }
            s.index +|= 1;
            const sp = spanner orelse break;
            // Where the set's struts have pushed it.
            const sp_top = @max(from, downIn(s.box, sp) -| sp.margin[top]);
            const sp_bottom = @max(sp_top, downIn(s.box, sp) +| sp.height +| sp.margin[bottom]);
            const tall = sp_bottom -| sp_top;
            if (w.rows and w.definite) {
                g.settle(&p);
                if (p > g.top and p +| tall > g.end()) {
                    // The rules of the row before to its end.
                    const row_end = g.end();
                    for (s.rules.items()[rules_mark..]) |*r| {
                        if (r.y == y0 +| row_shown) r.height = @max(r.height, row_end -| row_shown);
                    }
                    if (s.gap_rows) |gr| for (gr.items()[rows_mark..]) |*r| {
                        if (r.y == y0 +| row_shown) r.height = @max(r.height, row_end -| row_shown);
                    };
                    g.advance();
                    p = g.top;
                    rules_from = p;
                }
            } else if (w.rows and w.gap > one_px) {
                const step = w.gap - one_px;
                const q = (std.math.divCeil(i32, @max(0, p), step) catch 0) *| step;
                if (q != p) {
                    // The row before reaching there, the gap above it, as
                    // Chrome 159 rules it.
                    for (s.rules.items()[rules_mark..]) |*r| {
                        if (r.y == y0 +| row_shown) r.height = @max(0, q -| w.gap -| row_shown);
                    }
                    if (s.gap_rows) |gr| for (gr.items()[rows_mark..]) |*r| {
                        if (r.y == y0 +| row_shown) r.height = @max(0, q -| w.gap -| row_shown);
                    };
                    p = q;
                }
            }
            try s.pieces.append(l.memory, .{ .top = sp_top, .bottom = sp_bottom, .dx = 0, .dy = y0 +| p -| sp_top, .left = s.x0, .width = s.room });
            p +|= tall;
            from = sp_bottom;
            next += 1;
        }
        var height = p;
        if (w.column) |c| if (p > 0) {
            height = g.lastAbove(p) +| c;
        };
        return .{ height, p };
    }

    /// How high a row of the set from `t` to `to` down the flow is that
    /// the runs between its forced breaks end - as many as it has columns
    /// - where they fit its columns `avail` high: balanced, as Chrome 159
    /// balances each row; null where they do not.
    fn rowBalanced(s: *const Set, t: i32, to: i32, avail: i32) Error!?i32 {
        const os = t -| s.shift;
        const oe = to -| s.shift;
        const own = within(s.breaks, os, oe);
        var k: u32 = 0;
        const end: i32 = for (own) |b| {
            if (!b.forced or b.end <= os) continue;
            k += 1;
            if (k >= s.shape.count) break b.end;
        } else return null;
        const runs = within(s.breaks, os, end);
        if (cutsOf(runs, os, end, avail, null, false, s.aheads) > s.shape.count) return null;
        return @min(avail, try balance(runs, os, end, end, s.shape.count, s.aheads));
    }

    /// That the breaks lifted (`lay`) cut the column from `t` the flow
    /// ending at `to` at `c`, as they would gathered again, and end it
    /// where it ends then - in a build that checks it (`check_lifted`).
    fn checkLifted(s: *Set, t: i32, to: i32, fit: i32, h: i32, c: Cut, spanner: ?*Box, lifted: []const Break, lift: i32) Error!void {
        var again: List(Break) = .{};
        defer again.deinit(s.l.memory);
        _ = try gather(s.l, &again, s.box, null);
        // The breaks a column from `t` on may take, alike.
        var a: usize = 0;
        var b: usize = 0;
        const fresh = again.items();
        while (true) {
            while (a < lifted.len and !liveAt(lifted[a], t -| lift)) a += 1;
            while (b < fresh.len and !liveAt(fresh[b], t)) b += 1;
            if (a >= lifted.len or b >= fresh.len) {
                if (a < lifted.len or b < fresh.len) std.debug.panic("columns: {d} breaks lifted and {d} gathered again past {d}", .{ lifted.len -| a, fresh.len -| b, t });
                break;
            }
            var x = lifted[a];
            x.end +|= lift;
            x.start +|= lift;
            if (x.reach != std.math.minInt(i32)) x.reach +|= lift;
            if (x.within != std.math.maxInt(i32)) x.within +|= lift;
            if (x.orphan_top != std.math.minInt(i32)) x.orphan_top +|= lift;
            var y = fresh[b];
            // How far what is before it reaches matters past its end alone.
            if (x.reach <= x.end and y.reach <= y.end) {
                x.reach = 0;
                y.reach = 0;
            }
            // Where the line `orphans` above it is matters below where the
            // column begins alone: a line above the break left there.
            const none = std.math.minInt(i32);
            if (x.orphan_top != none and y.orphan_top != none and x.orphan_top < t and y.orphan_top < t) x.orphan_top = y.orphan_top;
            if (!std.meta.eql(x, y)) std.debug.panic("columns: a break lifted {any}, gathered again {any}", .{ x, y });
            a += 1;
            b += 1;
        }
        const ends = s.endsOf(spanner);
        const want_to = @max(t, ends[0]);
        const want_fit = @max(t, ends[1]);
        const want = switch (nextCut(within(again.items(), t, want_to), 0, t, want_fit, h, false, null)) {
            .cut => |x| x.cut,
            else => Cut{ .end = std.math.minInt(i32), .start = std.math.minInt(i32) },
        };
        if (want_to != to or want_fit != fit or want.end != c.end or want.start != c.start) {
            std.debug.panic("columns: the breaks lifted cut at {d}..{d} of a flow to {d}, gathered again at {d}..{d} of one to {d}", .{ c.end, c.start, to, want.end, want.start, want_to });
        }
    }

    /// The breaks lifted (`lay`), `lift` above where they are now, mended
    /// after a push that broke a row of boxes side by side, `d`, and moved
    /// all else after the break alike (`Pusher.uniform`): those of the
    /// row - and those above it, which no column holds now - left out, and
    /// the row's gathered again from where its boxes are now, in their
    /// place; `first` the first of them. False where that cannot be - a
    /// box of the row reaching past it, a cell spanning rows -: the flow
    /// is to be gathered again (since 1.61's review: 2,000 flex items in
    /// 78 columns laid out 6 times slower than without them).
    fn mend(s: *Set, breaks: *List(Break), first: *usize, lift: i32, d: Dirty) Error!bool {
        const l = s.l;
        // What the breaks in the row are under, as `collect` has it.
        var path: List(*Box) = .{};
        defer path.deinit(l.memory);
        var up: ?*Box = d.box;
        while (up) |b| : (up = b.parent) {
            if (b == s.box) break;
            try path.append(l.memory, b);
        } else return false;
        var u: Under = .{};
        var y: i32 = 0;
        var k = path.len;
        while (k > 0) {
            k -= 1;
            const b = path.items()[k];
            y +|= b.y;
            u = under(u, b, y);
        }
        if (y != d.oy) return false;
        var kids: List(*Box) = .{};
        defer kids.deinit(l.memory);
        try inFlowOf(l, d.box, &kids);
        const all = kids.items();
        var i: usize = 0;
        {
            var hi = all.len;
            while (i < hi) {
                const mid = i + (hi - i) / 2;
                if (d.oy +| all[mid].y < d.top) i = mid + 1 else hi = mid;
            }
        }
        var again: List(Break) = .{};
        defer again.deinit(l.memory);
        var prev: ?Row = null;
        while (i < all.len and d.oy +| all[i].y < d.bottom) {
            const r = rowAt(d.box, all, i);
            for (all[r.first..r.end]) |c| {
                const cy = d.oy +| c.y;
                if (c.part == .cell and c.cell.rows > 1) return false;
                if (cy +| c.height > d.bottom) return false;
                if (breakable(c) and lowestIn(c, cy) > d.bottom) return false;
            }
            if (prev) |p| try rowsBetween(l, &again, all, p, r, d.oy, u, box_mod.isGridContainer(d.box));
            try rowInside(l, &again, d.box, all, r, d.oy, u, null);
            prev = r;
            i = r.end;
        }
        const p = prev orelse return false;
        if (i < all.len) {
            const n = d.next orelse return false;
            if (d.oy +| all[i].y != n) return false;
            try rowsBetween(l, &again, all, p, rowAt(d.box, all, i), d.oy, u, box_mod.isGridContainer(d.box));
        } else if (d.next != null) return false;
        for (again.items()) |*b| {
            if (b.reach > b.end) return false;
            b.end -|= lift;
            b.start -|= lift;
            if (b.reach != std.math.minInt(i32)) b.reach -|= lift;
            if (b.within != std.math.maxInt(i32)) b.within -|= lift;
            if (b.orphan_top != std.math.minInt(i32)) b.orphan_top -|= lift;
        }
        try sortStable(Break, l, again.items(), endsBefore);
        // In place of those above the row's end - those of the row, and
        // those of the columns before -, and of the break below the row.
        const list = breaks.items();
        const e = d.bottom -| lift;
        var at = endingBefore(list, first.*, e);
        for (list[first.*..at]) |b| {
            if (b.slack > 0 and b.end +| b.slack > e) return false;
        }
        if (d.next) |n| {
            var j = at;
            while (j < list.len and list[j].end == e) : (j += 1) {
                const b = list[j];
                if (b.slack == 0 and !b.last and b.start == n -| lift) break;
            } else return false;
            if (j >= list.len or list[j].end != e) return false;
            std.mem.copyBackwards(Break, list[at +| 1..j +| 1], list[at..j]);
            at +|= 1;
        }
        const m = again.len;
        if (m > at) return false;
        const from = at - m;
        @memcpy(list[from..at], again.items());
        for (list[from..at], from..) |*b, x| {
            if (b.slack == 0) continue;
            const room_end = b.end +| b.slack;
            b.open_end = true;
            for (list[x +| 1..]) |o| {
                if (o.end > room_end) break;
                if (o.end == room_end and o.slack == 0) b.open_end = false;
            }
        }
        first.* = from;
        return true;
    }

    /// Where column `k` begins across the container's border box: as
    /// Chrome 158 places it, the room and a gap shared out among the
    /// columns `k` times, on the nearest 64th of a pixel - each column
    /// as wide as the share less the gap, rounded down (`Shape.width`;
    /// since 1.57).
    fn columnLeft(s: *const Set, k: u32) i32 {
        const n: i64 = @max(1, s.shape.count);
        const share: i64 = @as(i64, @max(0, s.room)) +| s.shape.gap;
        const along: i64 = if (s.shape.width > 0)
            @divFloor(2 *| share *| k +| n, 2 *| n)
        else
            (@as(i64, s.shape.width) +| s.shape.gap) *| k;
        const x: i64 = if (s.rtl) @as(i64, s.x0) +| s.room -| s.shape.width -| along else @as(i64, s.x0) +| along;
        return @intCast(std.math.clamp(x, std.math.minInt(i32) / 4, std.math.maxInt(i32) / 4));
    }

    /// Column `k`'s piece: the flow from `from` to `to` shown from
    /// `shown` down, the columns `h` high; what it holds ending at
    /// `held` - above `to` by the margins at the flow's end.
    /// Whether a box of no height is in the flow at `from`, not a
    /// spanner: a set of no height that holds one is laid out in a
    /// column, what overflows it shown there, as Chrome 159 paints a
    /// column set's overflow (since 1.70).
    fn holdsAt(s: *const Set, from: i32) bool {
        var child = s.box.first;
        while (child) |c| : (child = c.next) {
            if (c.flags.spanner or !inFlow(c)) continue;
            if ((c.y == from or c.y == from -| s.shift) and c.height == 0) return true;
        }
        return false;
    }

    fn column(s: *Set, k: u32, from: i32, to: i32, held: i32, shown: i32, h: i32) Error!void {
        const x = s.columnLeft(k);
        const half = @divTrunc(s.shape.gap, 2);
        if (held -| from > h) s.overflows = true;
        try s.pieces.append(s.l.memory, .{
            .top = from,
            .bottom = @max(from, to),
            .dx = x -| s.x0,
            .dy = shown -| from,
            .left = x -| half,
            .width = s.shape.width +| 2 *| half,
            .height = h,
            .step = s.columnLeft(k +| 1) -| x,
        });
    }
};

/// Whether a break may be taken by a column from `s` on (`nextCut`).
fn liveAt(b: Break, s: i32) bool {
    return if (b.slack > 0) b.end +| b.slack > s else b.start > s;
}

/// Whether the breaks lifted (`Set.lay`) are checked against those
/// gathered again: in a debug build.
const check_lifted = @import("builtin").mode == .Debug;

/// Of `breaks`, sorted by where they end, the index of the first from
/// `first` on that ends at `to` or below.
fn endingBefore(breaks: []const Break, first: usize, to: i32) usize {
    var lo = first;
    var hi = breaks.len;
    while (lo < hi) {
        const mid = lo + (hi - lo) / 2;
        if (breaks[mid].end < to) lo = mid + 1 else hi = mid;
    }
    return lo;
}

/// The breaks between `from` and `to`, of those sorted by where they end.
fn within(breaks: []const Break, from: i32, to: i32) []const Break {
    var a: usize = 0;
    while (a < breaks.len and breaks[a].end +| breaks[a].slack <= from) a +|= 1;
    var b = a;
    while (b < breaks.len and breaks[b].end < to) b +|= 1;
    return breaks[a..b];
}

/// The height the flow from `from` to `to` is balanced at in `count`
/// columns, or in as many as its forced breaks make - as Blink balances
/// them: first as high as the tallest run between forced breaks is when
/// the columns are shared out among the runs, no less than the tallest
/// piece that may not break; then grown by the least a column lacks for
/// what it breaks, until the flow fits them. What they are to hold ends
/// at `fit`: the margins at the flow's end, below it, are in the first
/// guess alone, as Blink has them (since 1.57).
fn balance(breaks: []const Break, from: i32, to: i32, fit: i32, count: u32, aheads: []const Ahead) Error!i32 {
    const total = to -| from;
    if (total <= 0) return 0;
    const held = @min(total, fit -| from);
    const broken = brokenAt(breaks, from);
    const forced = cutsOf(breaks, from, fit, held, null, broken, aheads);
    const goal: u32 = @max(count, forced);
    var h = @max(sharedOf(breaks, from, to, goal), tallestOf(breaks, from, fit, broken));
    var pass: u32 = 0;
    while (pass < most_passes and h < held) : (pass +|= 1) {
        var short: i32 = std.math.maxInt(i32);
        if (cutsOf(breaks, from, fit, h, &short, broken, aheads) <= goal) return h;
        if (short == std.math.maxInt(i32)) break;
        // Where a header shown again takes room from the columns after
        // a break (`Ahead`), what the last lacks shared out among them:
        // the least height between that fits (since 1.74's review).
        if (aheads.len > 0 and short > 1) {
            var lo = h +| 1;
            var hi = h +| short;
            while (lo < hi) {
                const mid = lo +| @divTrunc(hi -| lo, 2);
                if (cutsOf(breaks, from, fit, mid, null, broken, aheads) <= goal) hi = mid else lo = mid +| 1;
            }
            if (cutsOf(breaks, from, fit, hi, null, broken, aheads) <= goal) return hi;
        }
        h +|= @max(1, short);
    }
    if (h >= held) return @min(h, total);
    // Where it has not yet: the least height it fits at from there.
    var lo = h;
    var hi = held;
    while (lo < hi) {
        const mid = lo +| @divTrunc(hi -| lo, 2);
        if (cutsOf(breaks, from, fit, mid, null, broken, aheads) <= goal) hi = mid else lo = mid +| 1;
    }
    return hi;
}

/// How often balancing grows the columns before it searches.
const most_passes = 32;

/// The least height at which the runs of the flow between its forced
/// breaks fit `goal` columns together, each run in its own (Blink's
/// `ContentRuns`).
fn sharedOf(breaks: []const Break, from: i32, to: i32, goal: u32) i32 {
    var lo: i32 = 1;
    var hi: i32 = @max(1, to -| from);
    while (lo < hi) {
        const mid = lo +| @divTrunc(hi -| lo, 2);
        if (runsIn(breaks, from, to, mid) <= goal) hi = mid else lo = mid +| 1;
    }
    return hi;
}

/// How many columns `h` high the runs between the forced breaks take,
/// each broken anywhere.
fn runsIn(breaks: []const Break, from: i32, to: i32, h: i32) u64 {
    var n: u64 = 0;
    var start = from;
    for (breaks) |b| {
        if (!b.forced or b.end < start) continue;
        n +|= @intCast(@max(1, std.math.divCeil(i32, b.end -| start, h) catch 1));
        start = b.start;
    }
    n +|= @intCast(@max(1, std.math.divCeil(i32, @max(0, to -| start), h) catch 1));
    return n;
}

/// The tallest piece of the flow from `from` to `to` that may not break:
/// between two breaks not avoided, a block's room breaking anywhere.
fn tallestOf(breaks: []const Break, from: i32, to: i32, broken_from: bool) i32 {
    var most: i32 = 0;
    var start = from;
    // Begun in a box broken already where all it breaks at is avoided
    // (`brokenAt`): what is left of it no piece that may not break, as
    // Blink's balancer counts no box broken before among the tallest it
    // may not break (since 1.69).
    var broken = broken_from;
    for (breaks) |b| {
        if (b.avoid and !(broken and b.end +| b.slack >= from)) continue;
        if (!b.avoid and b.end >= from) broken = false;
        most = @max(most, b.end -| start);
        start = @max(start, b.start +| b.slack);
    }
    return @max(most, to -| start);
}

/// How many columns `h` high the flow from `from` to `to` takes, each
/// as much as fits it, as the columns are balanced: a column a
/// monolithic box overflows does not fit (the most there is), and no
/// break avoided is taken; `short` the least a column broken lacks to
/// hold what it breaks.
fn cutsOf(breaks: []const Break, from: i32, to: i32, h: i32, short: ?*i32, broken_from: bool, aheads: []const Ahead) u32 {
    const never = std.math.maxInt(u32);
    var s = from;
    var n: u32 = 1;
    var i: usize = 0;
    // Whether the column begins in a box broken already where all it
    // breaks at is avoided (`brokenAt`): `broken_from` for the first,
    // then whether the break the one before ended at was avoided.
    var broken = broken_from;
    // The room a table's header shown again takes at the column's top
    // (`Ahead`): where it is no higher than a quarter of the column, as
    // `Pusher.repeatsPart` shows it.
    var ahead: i32 = 0;
    while (true) {
        const ch = @max(1, h -| ahead);
        var next = nextCut(breaks, i, s, to, ch, true, short);
        // Such a column broken in that box again where it must be, as
        // Blink lays the columns out at the height it tries, the box's
        // `break-inside: avoid` no longer kept (a nested multi-column
        // container's last row; since 1.69).
        if (next == .never and broken) next = nextCut(breaks, i, s, to, ch, false, null);
        switch (next) {
            .fits => return n,
            .never => return never,
            .cut => |c| {
                broken = c.avoided;
                s = c.cut.start;
                if (aheads.len > 0) {
                    const room = aheadAt(aheads, s);
                    ahead = if (room *| 4 <= h) room else 0;
                }
                i = c.i;
                n +|= 1;
                if (n >= never -| 1) return never;
            },
        }
    }
}

/// Whether the flow from `at` on begins in a box broken already where
/// all it may break at is avoided: inside a room avoided, or at a break
/// avoided past a margin, and none there that is not.
fn brokenAt(breaks: []const Break, at: i32) bool {
    var avoided = false;
    for (breaks) |b| {
        const here = if (b.slack > 0) b.end < at and at < b.end +| b.slack else b.start == at and b.end < at;
        if (!here) continue;
        if (!b.avoid) return false;
        avoided = true;
    }
    return avoided;
}

/// Whether a break avoided is at `at` of those in `breaks`: a column
/// ending there would end where it does (`nextCut`).
fn avoidedAt(breaks: []const Break, at: i32) bool {
    for (breaks) |b| {
        if (!b.avoid) continue;
        if (b.end < at and at <= @max(b.start, b.end +| b.slack)) return true;
    }
    return false;
}

/// What the next column of a flow holds (`nextCut`): all that is left,
/// or so much as fits it, the next column beginning at a break - the
/// breaks from `i` on still to be looked at -, or, as the columns are
/// balanced, nothing it may be cut at.
const Next = union(enum) { fits, never, cut: struct { cut: Cut, i: usize, avoided: bool = false } };

/// Where a column `h` high from `s` down a flow that ends at `to` ends,
/// the breaks from `i` on of those sorted by where they end: at the
/// break the furthest down that is forced or fits it - not one avoided
/// where another does, nor a last resort (`Break.last`) where another
/// does, one a box that clones its decorations keeps room below where
/// it is (`Break.reserve`) -, past it where none fits; of those `orphans`
/// and `widows` alone avoid, the first that keeps `orphans` lines in the
/// column (`Break.ow`). Where `strict` -
/// as the columns are balanced - a column a monolithic box overflows
/// does not fit, and no break avoided nor last resort is taken; `short`
/// the least the column lacks to hold what it breaks.
fn nextCut(breaks: []const Break, from_i: usize, s: i32, to: i32, h: i32, strict: bool, short: ?*i32) Next {
    var i = from_i;
    while (i < breaks.len and breaks[i].end +| breaks[i].slack <= s) i +|= 1;
    // The column begins at a break taken before it, not where its flow
    // does (`Mark.widowsGivenUp`).
    const began = from_i > 0 and from_i <= breaks.len and breaks[from_i - 1].slack == 0 and breaks[from_i - 1].start == s;
    var forced: ?usize = null;
    var best: ?usize = null;
    var avoided: ?usize = null;
    var last: ?usize = null;
    var over: ?usize = null;
    // How much higher the column would have to be for the first break
    // past it.
    var over_need: i32 = 0;
    // Where the breaks so chosen are: in its room, as far down as the
    // column goes.
    var best_at: i32 = 0;
    var avoided_at: i32 = 0;
    // The first break avoided by `orphans` or `widows` alone that keeps
    // `orphans` lines of its block in the column (`Break.ow`).
    var kept: ?usize = null;
    var kept_at: i32 = 0;
    // The end of the room the column ends in.
    var inside: ?i32 = null;
    var j = i;
    while (j < breaks.len) : (j +|= 1) {
        const b = breaks[j];
        // Where the column ends for it: above the block-end borders and
        // paddings of the boxes around it that clone theirs.
        const lim = if (s +| h >= b.within) s +| h else s +| h -| b.reserve;
        // Where in a room the column would end.
        var room_at = lim;
        if (b.slack > 0) {
            // Inside the room only: at its edges the breaks before
            // and after it are, with what they avoid.
            if (b.end +| b.slack <= s) continue;
            const room_end = b.end +| b.slack;
            if (b.end < lim and (lim < room_end or (b.open_end and lim == room_end))) {
                inside = room_end;
            } else if (b.open_end and room_end < lim and b.end > s and (b.mark.aboveLine() or !avoidedAt(breaks[i..j], room_end))) {
                // At its end, where no other break is: before what floats
                // push down - a line, a block that does not fit beside
                // them -, as Chrome 159 breaks before it (CSS
                // Fragmentation 3's class C), the block's first piece
                // beside them - not where the room begins in a column
                // before, nothing in the flow above it in this one; nor
                // where a break avoided between lines is (since 1.70).
                room_at = room_end;
            } else if ((b.mark == .in_float or b.mark == .row) and b.end == lim and b.end > s and lim < room_end) {
                // A float's, at its top where the column ends: the float
                // broken there - one that overflows a flex item too -, as
                // Chrome 159 breaks it (since 1.70).
                room_at = lim;
            } else if (b.end > s +| h) {
                if (over == null) over_need = b.end -| (s +| h);
                over = j;
                break;
            } else continue;
        } else if (b.start <= s) continue;
        if (b.end > s +| h) {
            if (over == null) over_need = b.end -| (s +| h);
            over = j;
            break;
        }
        // Beyond the room it keeps: not where it would cut a clone, nor
        // after what overflows the column.
        if (b.end > lim or b.reach > s +| h) {
            if (over == null) {
                over = j;
                over_need = @max(b.end -| lim, b.reach -| (s +| h));
            }
            continue;
        }
        if (b.forced) {
            forced = j;
            break;
        }
        const at = if (b.slack > 0) room_at else b.end;
        if (b.last) {
            if (!strict) last = j;
        } else if (!b.avoid and !(strict and b.mark.widowsGivenUp() and began and b.orphan_top <= s) and (strict or b.orphan_top == std.math.minInt(i32) or b.orphan_top >= s)) {
            if (best == null or at >= best_at) {
                best = j;
                best_at = at;
            }
        } else if (!strict) {
            if (avoided == null or at >= avoided_at) {
                avoided = j;
                avoided_at = at;
            }
            if (kept == null and b.ow and !b.few and (b.orphan_top == std.math.minInt(i32) or b.orphan_top >= s)) {
                kept = j;
                kept_at = at;
            }
        }
    }
    if (short) |sh| {
        if (forced == null and to > s +| h) {
            const limit = s +| h;
            const need = if (inside) |e| e -| limit else if (over != null) over_need else to -| limit;
            if (need > 0) sh.* = @min(sh.*, need);
        }
    }
    const take: usize = if (forced) |f|
        f
    else if (to <= s +| h)
        return .fits
    else if (best) |b|
        b
    else if (kept) |a|
        a
    else if (avoided) |a|
        a
    else if (last) |a|
        a
    else if (over) |o|
        (if (strict) return .never else o)
    else
        return if (strict) .never else .fits;
    const b = breaks[take];
    var cut = Cut{ .end = b.end, .start = b.start, .from = b.from, .keep = b.keep, .trims = b.mark == .trimmed };
    if (b.slack > 0) {
        const at = if (take == best) best_at else if (take == kept) kept_at else if (take == avoided) avoided_at else b.end;
        cut = .{ .end = at, .start = at };
    }
    // A block's room may hold a break again further down.
    return .{ .cut = .{ .cut = cut, .i = if (b.slack > 0) take else take +| 1, .avoided = b.avoid } };
}

/// How the boxes in a box's flow lie (since 1.56): one below another -
/// a block's, a column of flex items' (by where they are) -, or side by
/// side in rows that each break across (`rows`): a row of flex items, a
/// grid's items, a table row's cells.
const Lie = enum { flow, stack, rows };

fn lieOf(box: *const Box) Lie {
    if (box.part == .row) return .rows;
    if (box_mod.isGridContainer(box)) return .rows;
    if (box_mod.isFlexContainer(box)) {
        return switch (flex.direction(box.style.layout)) {
            .row, .row_reverse => .rows,
            // In more lines than one: its lines side by side, each broken
            // as a flow of its own (`multiLineColumn`).
            .column, .column_reverse => if (multiLineColumn(box)) .rows else .stack,
        };
    }
    return .flow;
}

/// Whether a box is a column of flex items that may be in more lines
/// than one (`flex-wrap` not `nowrap`), not a `-webkit-box`: broken as
/// Chrome 159 breaks one, each line a flow of its own beside the others
/// (Blink's parallel flows, `Pusher.lines`; since 1.72).
fn multiLineColumn(box: *const Box) bool {
    if (!box_mod.isFlexContainer(box) or box.style.layout.webkit_box or box.style.layout.flex_wrap == .nowrap) return false;
    return switch (flex.direction(box.style.layout)) {
        .column, .column_reverse => true,
        .row, .row_reverse => false,
    };
}

/// The boxes in the flow of `box` that the columns break between, in
/// the order they are down it: blocks, items, rows, cells - a table's
/// row groups too, its foot last wherever it is in the document (since
/// 1.57) -, not a fieldset's rendered legend, nor what a `line-clamp`
/// keeps out.
fn inFlowOf(l: *Layout, box: *const Box, out: *List(*Box)) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (inFlow(c)) try out.append(l.memory, c);
    }
    if (lieOf(box) != .flow or box.part == .table) try sortStable(*Box, l, out.items(), higher);
}

fn higher(_: void, a: *Box, b: *Box) bool {
    return a.y < b.y or (a.y == b.y and a.y +| a.height < b.y +| b.height);
}

/// A row of boxes side by side (`Lie.rows`): those from `first` to
/// `end` of them in the order they are down their box, from `top` to
/// `bottom` down it.
const Row = struct { first: usize, end: usize, top: i32, bottom: i32 };

/// The row of `items` of `box` that begins with the one at `first`: it
/// and those after it that begin above where the row reaches. A flex
/// container's: a flex line - all its items where it is single-line -,
/// from the top of its items' margin boxes to their bottom, as Chrome 159
/// breaks a flex line, an item's margins kept with it (since 1.71).
fn rowAt(box: *const Box, items: []const *Box, first: usize) Row {
    const line = flexLine(box);
    const a = items[first];
    var r = Row{ .first = first, .end = first +| 1, .top = rowTop(a, line), .bottom = rowBottom(a, line) };
    const single = line and (box.style.layout.flex_wrap == .nowrap or box.style.layout.webkit_box or multiLineColumn(box));
    while (r.end < items.len and (single or rowTop(items[r.end], line) < r.bottom)) : (r.end +|= 1) {
        const c = items[r.end];
        r.top = @min(r.top, rowTop(c, line));
        r.bottom = @max(r.bottom, rowBottom(c, line));
    }
    return r;
}

/// The rules in the gaps of the grids and flex containers in
/// `container`'s flow - `b` and what it holds - as Chrome 159 breaks
/// them (since 1.72): one across the flow whose gap a break splits, or
/// comes right after or before, taken away, the gap suppressed there
/// (csswg-drafts#11520); one down it a break goes through ended before
/// it and begun again after it, each end set in by its cap inset. Not
/// into a multi-column container, nor what is positioned absolutely,
/// which break by their own.
fn breakGapRules(l: *Layout, container: *const Box, b: *Box, pieces: []const box_mod.Piece) Error!void {
    if (b.kind == .text or b.kind == .line_break or b.multicol != null or b.out.absolutely()) return;
    // A grid's or a flex container's worked out again as Chrome 159
    // breaks its rows, its lines and items (`gaps.ofBroken`).
    if (b.gap_rules.len > 0 and b.style.text.writing_mode == .horizontal_tb) planned: {
        const plans = l.gap_grids orelse break :planned;
        const pl = gaps_mod.planOf(plans, b) orelse break :planned;
        const stretches = l.memory.alloc(gaps_mod.Stretch, pieces.len) orelse return error.OutOfMemory;
        defer l.memory.free(gaps_mod.Stretch, stretches);
        for (pieces, stretches) |pc, *s| s.* = .{ .top = pc.top, .bottom = pc.bottom };
        if (try gaps_mod.ofBroken(l, pl, flowTop(container, b), stretches)) |rules| {
            b.gap_rules = rules;
            var child = b.first;
            while (child) |c| : (child = c.next) try breakGapRules(l, container, c, pieces);
            return;
        }
    }
    if (b.gap_rules.len > 0) {
        const fy = flowTop(container, b);
        var broken = false;
        for (b.gap_rules) |r| {
            if (brokenGap(r, fy, pieces) or crossesBreak(r, fy, pieces)) broken = true;
        }
        if (broken) {
            var out: List(box_mod.GapRule) = .{};
            defer out.deinit(l.memory);
            const cap_end = gaps_mod.breakInset(l, b.style, true);
            const cap_start = gaps_mod.breakInset(l, b.style, false);
            for (b.gap_rules) |r| {
                if (brokenGap(r, fy, pieces)) continue;
                if (!r.down) {
                    try out.append(l.memory, r);
                    continue;
                }
                var from = fy +| r.y;
                const to = fy +| r.y +| r.height;
                for (pieces[0 .. pieces.len - 1], pieces[1..]) |pc, next| {
                    if (from >= pc.bottom or to <= next.top) continue;
                    var piece = r;
                    piece.y = from -| fy;
                    piece.height = pc.bottom -| cap_end -| from;
                    if (piece.height > 0) try out.append(l.memory, piece);
                    from = next.top +| cap_start;
                }
                if (to > from) {
                    var piece = r;
                    piece.y = from -| fy;
                    piece.height = to -| from;
                    try out.append(l.memory, piece);
                }
            }
            const kept: []box_mod.GapRule = if (out.len == 0) &.{} else l.pool.alloc(box_mod.GapRule, out.len) orelse return error.OutOfMemory;
            @memcpy(kept, out.items());
            b.gap_rules = kept;
        }
    }
    var child = b.first;
    while (child) |c| : (child = c.next) try breakGapRules(l, container, c, pieces);
}

/// Whether a rule down the flow (`breakGapRules`), its box's border box
/// `fy` down the flow, goes through a break between `pieces`.
fn crossesBreak(r: box_mod.GapRule, fy: i32, pieces: []const box_mod.Piece) bool {
    if (!r.down) return false;
    const from = fy +| r.y;
    const to = from +| r.height;
    for (pieces[0 .. pieces.len - 1], pieces[1..]) |pc, next| {
        if (from < pc.bottom and to > next.top) return true;
    }
    return false;
}

/// Whether a rule across the flow (`breakGapRules`), its box's border
/// box `fy` down the flow, is in a gap a break between `pieces` is in or
/// at the edge of.
fn brokenGap(r: box_mod.GapRule, fy: i32, pieces: []const box_mod.Piece) bool {
    if (r.down) return false;
    const lo = fy +| r.y -| r.gap_before;
    const hi = fy +| r.y +| r.height +| r.gap_after;
    for (pieces[0 .. pieces.len - 1]) |pc| {
        if (lo <= pc.bottom and hi >= pc.bottom) return true;
    }
    return false;
}

/// Whether the rows of the boxes side by side in `box` are flex lines
/// (`rowAt`): a row of flex items.
fn flexLine(box: *const Box) bool {
    return box_mod.isFlexContainer(box) and lieOf(box) == .rows;
}

/// Where a flex item's margin box is across its container: from its
/// left to its right (`Pusher.lines`).
fn acrossOf(c: *const Box) [2]i32 {
    return .{ c.x -| @max(0, c.margin[left]), c.x +| c.width +| @max(0, c.margin[box_mod.right]) };
}

/// Where a box in a row begins and ends down its box (`rowAt`): its
/// margin box in a flex line, else its border box.
fn rowTop(c: *const Box, line: bool) i32 {
    return if (line) c.y -| @max(0, c.margin[top]) else c.y;
}

/// Where a flex item a break is forced before begins down its line:
/// its margin box's top, a margin below zero too, kept at the next
/// column's top (`Pusher.lines`).
fn forcedTop(c: *const Box) i32 {
    return c.y -| c.margin[top];
}

fn rowBottom(c: *const Box, line: bool) i32 {
    return if (line) c.y +| c.height +| @max(0, c.margin[bottom]) else c.y +| c.height;
}

/// How many lines of the inline formatting context an anonymous block
/// of lines is a part of come before its own and after them, where
/// blocks were put out of inline boxes in it (`Box.split_from`): those
/// of the anonymous blocks beside it, and each such block between them
/// one, as Chrome 159 lays a block in an inline box out on a line of
/// that context of its own - `orphans` and `widows` counting them all
/// (css-position's position-absolute-in-inline-007b; since 1.78).
fn ifcAround(box: *const Box) [2]u32 {
    var n = [2]u32{ 0, 0 };
    if (!box.flags.anonymous) return n;
    const parent = box.parent orelse return n;
    // The first box of the run of such blocks it is in: walked past, the
    // lines of those before counted only once it is met.
    var run: ?*const Box = null;
    var at: ?*const Box = parent.first;
    while (at) |s| : (at = s.next) {
        if (s == box) break;
        run = if (inIfcRun(s)) run orelse s else null;
    }
    var split = false;
    var met = false;
    at = run orelse box;
    while (at) |s| : (at = s.next) {
        if (s == box) {
            met = true;
            continue;
        }
        if (!inIfcRun(s)) break;
        var count: u32 = 1;
        if (s.split_from != null and s.out == .none) split = true else {
            count = 0;
            for (s.lines.?.lines) |ln| {
                if (ln.height > 0) count +|= 1;
            }
        }
        if (met) n[1] +|= count else n[0] +|= count;
    }
    // Lines beside no block put out of an inline box: its own alone.
    return if (split) n else .{ 0, 0 };
}

/// Whether a box is one of a run `ifcAround` counts the lines of: a
/// block put out of inline boxes, or an anonymous block of lines.
fn inIfcRun(s: *const Box) bool {
    return (s.split_from != null and s.out == .none) or (s.flags.anonymous and s.lines != null);
}

/// The places the flow in `box` may break, its border box `oy` down the
/// container's: between its lines, or between its blocks in the flow -
/// its items, its rows - and in those that are not monolithic, not next
/// to a spanner, which parts the column sets; inside a row of boxes side
/// by side where each may break (since 1.56); and before its block-end
/// border and padding. `u` what they are under; the stretches of the
/// flow that cannot break - lines, monolithic boxes - and more into
/// `seen` (`Seen`).
fn collect(l: *Layout, list: *List(Break), box: *const Box, oy: i32, u: Under, seen: ?*Seen) Error!void {
    // A fieldset's rendered legend, monolithic, at its top: a break
    // between it and the anonymous box of its content below it avoided,
    // taken where no other is - one higher than a column shown whole
    // past it, the next column beginning below it -, as Chrome 158 has
    // it (since 1.55). Its room below it (`roomOf`); what is positioned
    // in it is broken by the columns' height alone (`Piece.height`).
    const begins = oy +| box.border[top] +| flow.legendPush(box) +| box.padding[top];
    if (flow.legendOf(box) != null) {
        const at = oy +| box.border[top] +| flow.legendPush(box);
        try list.append(l.memory, .{ .end = at, .start = at, .avoid = true, .reserve = u.reserve, .within = u.within });
    }
    if (box.lines) |ls| {
        const cy = oy +| box.border[top] +| box.padding[top];
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
        var real: u32 = 0;
        for (shown) |ln| {
            if (ln.height > 0) real +|= 1;
        }
        // The lines of the inline formatting context it is a part of
        // where a block was put out of inline boxes in it (`ifcAround`).
        const ifc = ifcAround(box);
        real +|= ifc[0] +| ifc[1];
        const c = box.style.columns;
        // A table cell's content aligned down it: the room aligning
        // leaves above its first line no room to break in, as Chrome 158
        // breaks no row there (since 1.57).
        const aligned = if (box.part == .cell) box.cell.aligned else 0;
        // Where its lines end trimmed at a column's end (`text-box-trim`).
        const end_edge = text_box.endEdgeOf(l, box);
        var prev: ?box_mod.Line = null;
        var index: u32 = ifc[0];
        for (shown, 0..) |ln, k| {
            if (ln.height <= 0) continue;
            if (seen) |sn| {
                if (sn.cover) try sn.covered.append(l.memory, .{ cy +| ln.top, cy +| ln.top +| ln.height });
            }
            // Above a line floats push down, room the break may be
            // anywhere in, as Chrome 158 breaks it (since 1.56).
            const above = if (prev) |p| cy +| p.top +| p.height else cy +| aligned;
            const few = prev != null and index < c.orphans;
            // `widows` given up where it cannot be had without breaking
            // `orphans`: the break after the first `orphans` lines taken
            // as any other, as Chrome 159 pushes lines on for widows no
            // further than orphans lets (since 1.70).
            const dropped = !few and index == c.orphans and real -| c.widows < c.orphans;
            const ow = prev != null and !dropped and (few or real -| index < c.widows);
            const widowed = dropped and real <= c.widows;
            const avoid = u.avoid or ow;
            // The top of the line `orphans` lines above (`orphan_top`).
            var orphan_top: i32 = std.math.minInt(i32);
            if (prev != null and !u.avoid and !few and (c.orphans > 1 or dropped)) {
                var n: u32 = 0;
                var back = k;
                while (back > 0) {
                    back -= 1;
                    if (shown[back].height <= 0) continue;
                    n += 1;
                    if (n == c.orphans) {
                        orphan_top = cy +| shown[back].top;
                        break;
                    }
                }
            }
            const ow_alone = ow and !u.avoid;
            const room: ?Break = if (cy +| ln.top > above) .{ .end = above, .start = above, .slack = cy +| ln.top -| above, .mark = if (widowed) .lined_widowed else .lined, .avoid = avoid, .reserve = u.reserve, .within = u.within, .orphan_top = orphan_top, .ow = ow_alone, .few = few } else null;
            const pair: ?Break = if (prev) |p| .{
                // Its line before trimmed at a column's end
                // (`text-box-trim`, since 1.71).
                .end = cy +| p.top +| p.height -| text_box.cutAt(p, end_edge),
                .start = cy +| ln.top,
                .avoid = avoid,
                .reserve = u.reserve,
                .within = u.within,
                .orphan_top = orphan_top,
                .ow = ow_alone,
                .few = few,
                .mark = if (widowed) .widowed else .none,
            } else null;
            // Where the line before ends trimmed above the room, the
            // break there first: the breaks as `gather` sorts them, not
            // sorted again for each column - 60 columns of paragraphs
            // trimmed laid out 20 % slower for that (1.71's review).
            if (pair != null and room != null and pair.?.end < room.?.end) {
                try list.append(l.memory, pair.?);
                try list.append(l.memory, room.?);
            } else {
                if (room) |r| try list.append(l.memory, r);
                if (pair) |q| try list.append(l.memory, q);
            }
            prev = ln;
            index +|= 1;
        }
        // Its room below its last line, or all of it where its lines
        // take no height.
        if (!box.flags.multicol) {
            // One whose height is given from its last line trimmed at a
            // column's end, as Chrome 159 breaks it below that line
            // trimmed, not shrunk (`text_box.lastLineOf`; 1.71's review).
            const end_cut = if (prev) |p| if (text_box.heightGiven(box)) @max(0, text_box.cutAt(p, end_edge)) else 0 else 0;
            try roomOf(l, list, box, oy, if (prev) |p| cy +| p.top +| p.height -| end_cut else begins, u);
        }
        return;
    }
    var kids: List(*Box) = .{};
    defer kids.deinit(l.memory);
    try inFlowOf(l, box, &kids);
    const all = kids.items();
    var end = begins;
    if (lieOf(box) == .rows) {
        var prev: ?Row = null;
        var i: usize = 0;
        while (i < all.len) {
            const r = rowAt(box, all, i);
            // A grid's room above its first row - where its items are
            // aligned down their area -, a break anywhere in it; a flex
            // container's above its first line - its items aligned down
            // it, the line below the start (since 1.71).
            if (prev == null and (box_mod.isGridContainer(box) or flexLine(box)) and oy +| r.top > begins) {
                try list.append(l.memory, .{ .end = begins, .start = begins, .avoid = u.avoid, .slack = oy +| r.top -| begins, .reserve = u.reserve, .within = u.within });
            } else if (prev == null and (box_mod.isGridContainer(box) or box_mod.isFlexContainer(box)) and !box.flags.multicol and !box.style.columns.decoration_clone and begins > oy) {
                // Its first row right below its block-start border and
                // padding: a break before it as a last resort, as before
                // a block's first child (`collect`'s flow).
                var asks = Asks.nothing;
                for (all[r.first..r.end]) |c| asks = asks.join(asksBefore(c));
                if (asks != .forced) try list.append(l.memory, .{ .end = begins, .start = oy +| r.top, .avoid = true, .reserve = u.reserve, .within = u.within });
            }
            if (prev) |p| try rowsBetween(l, list, all, p, r, oy, u, box_mod.isGridContainer(box));
            try rowInside(l, list, box, all, r, oy, u, seen);
            end = @max(end, oy +| r.bottom);
            prev = r;
            i = r.end;
        }
    } else {
        const stack = lieOf(box) == .stack;
        var prev: ?*Box = null;
        var first_in = true;
        for (all) |c| {
            end = @max(end, oy +| c.y +| c.height);
            if (c.flags.spanner) {
                prev = null;
                first_in = false;
                continue;
            }
            // Before the first, below the box's block-start border and
            // padding - not at the top of a column then -: a break, its
            // margin cut off, the item pushed whole to the next column
            // where it does not fit - as a last resort, as Blink breaks
            // before a first child with no container separation
            // (`kBreakAppealLastResort`; balanced columns not shortened
            // by it, multicol-fill-balance-008). Not a multi-column
            // container's own flow, which begins its columns, nor one
            // that clones its decorations, which begin each of its pieces
            // alike (box-decoration-break-clone-011).
            if (first_in and !box.flags.multicol and !box.style.columns.decoration_clone and begins > oy and !(stack and oy +| c.y > @min(begins, oy +| c.y))) {
                try list.append(l.memory, .{ .end = begins, .start = oy +| c.y, .avoid = true, .reserve = u.reserve, .within = u.within });
            }
            first_in = false;
            // A column of flex items: an item's margin above it room a
            // break may be anywhere in, the item below where it is in the
            // next column - not cut off, as Chrome 159 breaks a column of
            // flex items, what is between the item before and its margin
            // - that one's margin, a gap - cut off at the break before it
            // (single-line-column-flex-fragmentation-033/034; since 1.71).
            // Above the first, all the room down to it - where the items
            // are aligned down the container (`justify-content`), the
            // first by where it is for `column-reverse` - alike, as
            // Chrome 159 breaks it; not what is between two items, which
            // is cut off (1.71's review).
            if (stack) {
                const from = if (prev == null) @min(begins, oy +| c.y) else oy +| c.y -| c.margin[top];
                if (oy +| c.y > from) {
                    const asks = if (prev) |a| asksAfter(a).join(asksBefore(c)) else Asks.nothing;
                    try list.append(l.memory, .{ .end = from, .start = from, .slack = oy +| c.y -| from, .avoid = u.avoid or asks == .avoid, .reserve = u.reserve, .within = u.within });
                    // Right above the first, where the room begins in a
                    // column before: the item pushed whole to the next
                    // column where it does not fit, as Chrome 159 breaks
                    // it (single-line-column-flex-fragmentation-063).
                    if (prev == null) try list.append(l.memory, .{ .end = oy +| c.y, .start = oy +| c.y, .avoid = u.avoid, .reserve = u.reserve, .within = u.within });
                }
            }
            if (prev) |a| {
                const asks = asksAfter(a).join(asksBefore(c));
                const forced = asks == .forced;
                const a_end = oy +| a.y +| a.height;
                // Its margin kept after a forced break - a flex item's after
                // any, what is above it cut off (`stack`).
                const c_start = oy +| c.y -| if (forced or stack) c.margin[top] else 0;
                const zero = a.height == 0 and c_start == a_end;
                // Its last line trimmed at its end (`text-box-trim`): the
                // column ending there, what it holds reaching no lower
                // where nothing overflows it - the break taken where that
                // line trimmed fits, as Chrome 159 breaks it, and the
                // flow one of blocks and lines still (`gather`), its
                // breaks not gathered again for each column: 60 columns
                // of paragraphs trimmed laid out 1.7 times slower for it
                // (1.71's review).
                const a_cut = text_box.endCut(l, a);
                const a_reach = if (a.part == .row) try rowReach(l, a, oy +| a.y) else if (breakable(a)) lowestIn(a, oy +| a.y) else std.math.minInt(i32);
                try list.append(l.memory, .{
                    .end = a_end -| a_cut,
                    .start = c_start,
                    // Where the flow put them, not moved where they are
                    // positioned relatively (since 1.61; `unshift` since
                    // 1.71's review). After a box of no height right
                    // above it: that box left in the column, as Blink
                    // places what ends no lower than the fragmentainer's
                    // end in it (monolithic-with-overflow; since 1.69).
                    .from = if (c_start < a_end or zero) c else null,
                    .keep = if (zero and !breakable(a)) lowestIn(a, oy +| a.y) else std.math.minInt(i32),
                    .forced = forced,
                    .avoid = u.avoid or asks == .avoid,
                    .reserve = u.reserve,
                    .within = u.within,
                    .reach = if (a_cut > 0 and a_reach <= a_end) @min(a_reach, a_end -| a_cut) else a_reach,
                    .mark = if (a_cut > 0) .trimmed else .none,
                });
            }
            const cy = oy +| c.y;
            if (breakable(c)) {
                const first = list.len;
                const cu = under(u, c, cy);
                if (seen) |sn| {
                    if (cu.avoid and !u.avoid) try sn.blocked.append(l.memory, .{ cy, cy +| c.height });
                }
                try collect(l, list, c, cy, cu, seen);
                try emptyRoom(l, list, c, cy, cu);
                if (!stack) try overflowEnd(l, list, first, c, cy, u, seen);
                // What overflows a box that clips it down not broken: in
                // its last column, as Chrome 159 lays it out (single-
                // line-column-flex-fragmentation-024; since 1.71).
                if (clipsDown(c)) {
                    const e = cy +| c.height;
                    var n = first;
                    for (list.items()[first..]) |b| {
                        if (b.end > e) continue;
                        list.items()[n] = b;
                        n += 1;
                    }
                    list.len = n;
                }
                // What overflows the box, past its end, apart: the flow
                // goes on below it there. The multi-column container's
                // own end is not yet known.
                // Past the end of a box whose height is given, alike: no
                // break there where a box after it may not break, as
                // Chrome 159 breaks before the box (break-between-avoid-
                // 011).
                if (seen) |sn| {
                    const c_end: i32 = if (heightGiven(c)) cy +| c.height else std.math.maxInt(i32);
                    const spill_at = if (box.flags.multicol) c_end else @min(oy +| box.height, c_end);
                    if (spill_at != std.math.maxInt(i32)) try spillOver(l, list, first, spill_at, &sn.spill);
                }
            } else if (fragmentable(c)) {
                // A multi-column container: broken anywhere in its content
                // box, its columns laid out again in rows there (`relay`).
                const a = cy +| c.border[top] +| c.padding[top];
                const e = cy +| c.height -| c.border[bottom] -| c.padding[bottom];
                const need = try firstNeed(l, c);
                // None it may break at not avoided: broken where one is
                // avoided, as a last resort, as Blink breaks what avoids
                // breaks where no other break is (multicol-nested-030).
                const resort = need[0] == std.math.maxInt(i32);
                const avoid = u.avoid or resort or avoidsInside(c.style.columns.break_inside);
                const from = a +| if (resort) need[1] else need[0];
                // Above its first break not avoided, broken where one is
                // avoided, as a last resort alike - its columns there as
                // high as its first break not avoided is not reached in
                // them (multicol-nested-015; since 1.70).
                const lo = a +| need[1];
                if (!resort and lo < @min(from, e)) {
                    try list.append(l.memory, .{ .end = lo, .start = lo, .avoid = true, .reserve = u.reserve, .within = u.within });
                    try list.append(l.memory, .{ .end = lo, .start = lo, .slack = @min(from, e) -| lo, .avoid = true, .reserve = u.reserve, .within = u.within });
                }
                if (e > from) {
                    try list.append(l.memory, .{ .end = from, .start = from, .avoid = avoid, .reserve = u.reserve, .within = u.within });
                    try list.append(l.memory, .{ .end = from, .start = from, .slack = e -| from, .avoid = avoid, .reserve = u.reserve, .within = u.within });
                }
                if (seen) |sn| {
                    if (avoid and !u.avoid) try sn.blocked.append(l.memory, .{ cy, cy +| c.height });
                }
                try spannerBreaks(l, list, c, cy, u);
            } else if (seen) |sn| {
                if (sn.cover) try sn.covered.append(l.memory, .{ cy, cy +| c.height });
                try sn.blocked.append(l.memory, .{ cy, cy +| c.height });
            }
            prev = c;
        }
    }
    // The multi-column container's own height is not yet known.
    if (box.flags.multicol) return;
    try roomOf(l, list, box, oy, end, u);
}

/// A box `c` of a height given, last in its flow, its border box `cy`
/// down the container's, whose content overflows it from where it may
/// first break inside - from its top, a monolithic box first in it -:
/// a break at its end, the next column beginning where what overflows
/// it may break first, its first box left overflowing the column, as
/// Chrome 159 breaks it where it fits - not before it
/// (tall-content-inside-constrained-block-000). `first` where its
/// breaks begin in `list`.
fn overflowEnd(l: *Layout, list: *List(Break), first: usize, c: *const Box, cy: i32, u: Under, seen: ?*Seen) Error!void {
    if (u.avoid or c.lines != null or !heightGiven(c) or lieOf(c) != .flow) return;
    var next = c.next;
    while (next) |n| : (next = n.next) {
        if (inFlow(n)) return;
    }
    const e = cy +| c.height;
    var start: i32 = std.math.maxInt(i32);
    for (list.items()[first..]) |b| {
        if (b.end > cy and b.end <= e) return;
        if (b.slack > 0 and b.end < e) return;
        if (b.end >= e and b.slack == 0 and !b.forced) start = @min(start, b.start);
    }
    // Those of a box in it set apart as what overflows that (`spillOver`).
    if (seen) |sn| {
        const low = lowestIn(c, cy);
        for (sn.spill.items()) |b| {
            if (b.end >= e and b.start <= low and b.slack == 0 and !b.forced) start = @min(start, b.start);
        }
    }
    if (start == std.math.maxInt(i32) or start <= e) return;
    try list.append(l.memory, .{ .end = e, .start = start, .keep = start, .reserve = u.reserve, .within = u.within });
}

/// The breaks a nested multi-column container `c`, its border box `cy`
/// down the container's, forces where its spanners force one before or
/// after them - not at its own edges (`spannerAsks`) -: breaks in the
/// flow around it, where it shows them, as Blink lays a nested
/// container's spanners out in the fragmentainers around it (css-
/// multicol's spanner-fragmentation-010; since 1.74's review).
fn spannerBreaks(l: *Layout, list: *List(Break), c: *const Box, cy: i32, u: Under) Error!void {
    const m = c.multicol orelse return;
    var child = c.first;
    var first = true;
    while (child) |sp| : (child = sp.next) {
        if (!inFlow(sp)) continue;
        defer first = false;
        if (!sp.flags.spanner or !ownStyle(sp)) continue;
        const before = !first and forces(sp.style.columns.break_before);
        const after = sp.next != null and forces(sp.style.columns.break_after);
        if (!before and !after) continue;
        const sp_top = downIn(c, sp) -| sp.margin[top];
        for (m.pieces) |piece| {
            if (piece.top != sp_top or piece.height != 0) continue;
            if (before) try list.append(l.memory, .{ .end = cy +| piece.top +| piece.dy, .start = cy +| piece.top +| piece.dy, .forced = true, .reserve = u.reserve, .within = u.within });
            if (after) try list.append(l.memory, .{ .end = cy +| piece.bottom +| piece.dy, .start = cy +| piece.bottom +| piece.dy, .forced = true, .reserve = u.reserve, .within = u.within });
            break;
        }
    }
}

/// The break between two rows of boxes side by side in a box
/// (`Lie.rows`), `p` above `r` of its boxes `all`, its border box `oy`
/// down the container's: forced or avoided by any box of either, what
/// the boxes of `p` that break hold reaching as far as it does.
fn rowsBetween(l: *Layout, list: *List(Break), all: []const *Box, p: Row, r: Row, oy: i32, u: Under, grid: bool) Error!void {
    var asks: Asks = .nothing;
    for (all[p.first..p.end]) |a| asks = asks.join(asksAfter(a));
    for (all[r.first..r.end]) |c| asks = asks.join(asksBefore(c));
    const forced = asks == .forced;
    const avoid = u.avoid or asks == .avoid;
    var reach = oy +| p.bottom;
    for (all[p.first..p.end]) |a| {
        if (breakable(a)) reach = @max(reach, lowestIn(a, oy +| a.y));
    }
    // A grid's next row from its items' margin boxes: in the next
    // column with them, as Chrome 159 pushes a grid's row
    // (grid-gap-decorations-fragmentation-017; since 1.72).
    var start = r.top;
    if (grid) {
        for (all[r.first..r.end]) |c| start = @min(start, rowTop(c, true));
        start = @max(start, p.bottom);
    }
    try list.append(l.memory, .{ .end = oy +| p.bottom, .start = oy +| start, .forced = forced, .avoid = avoid, .reserve = u.reserve, .within = u.within, .reach = reach });
}

/// The breaks inside row `r` of the boxes side by side in `box`, `all`,
/// its border box `oy` down the container's (`collect`): below where
/// each of its boxes at the row's top may break first - one below it,
/// in a grid's row below by one spanning rows beside it, where the
/// column ends above it in a later column as it is, where in it broken
/// or pushed whole (`Pusher.rows`, `Pusher.below`), as Chrome 159
/// breaks the rows above it (since 1.56; 1.71's review) -, anywhere
/// down to its end; a table row's cells as high as it, a break in a cell's
/// block-end padding and border - or right before them - a last resort,
/// as Blink has it (`FinishFragmentation`), the row pushed whole where
/// another break is (since 1.57). The stretch above them into `seen`.
fn rowInside(l: *Layout, list: *List(Break), box: *const Box, all: []const *Box, r: Row, oy: i32, u: Under, seen: ?*Seen) Error!void {
    const grid = box_mod.isGridContainer(box);
    const line = flexLine(box);
    var lo = oy +| r.top;
    // Where it may break taking breaks avoided in its boxes too.
    var lo_any = lo;
    for (all[r.first..r.end]) |c| {
        const cy = oy +| c.y;
        // A flex item below its line's top - by its margin, aligned down
        // it -: where the column ends above it, in a later column as it
        // is; where in it and it may not break there, pushed whole to the
        // next, as Chrome 159 breaks a flex line (since 1.71). A grid's
        // item below the row's top - in a row further down, an item
        // spanning rows beside it - alike, as Chrome 159 breaks the rows
        // above it, not the grid pushed whole (1.71's review).
        var first: [2]i32 = if ((grid or line) and c.y > r.top and !u.avoid) .{ lo, lo_any } else if (u.avoid) .{ cy +| c.height, cy +| c.height } else try firstBreaksOf(l, c, cy, under(u, c, cy));
        // A table cell's content where the row breaks at its top, not
        // aligned down it (`Pusher.rows`; since 1.57).
        for (&first) |*f| {
            if (box.part == .row and c.part == .cell and c.cell.aligned > 0 and f.* < cy +| c.height) f.* = @max(cy, f.* -| c.cell.aligned);
        }
        lo = @max(lo, first[0]);
        lo_any = @max(lo_any, first[1]);
        try forcedIn(l, list, c, cy, under(u, c, cy));
    }
    // A column of flex items in more lines than one: a break forced
    // between two items of a line there (`Pusher.lines`; since 1.72).
    if (multiLineColumn(box)) {
        for (all[r.first..r.end], r.first..) |c, k| {
            const x = acrossOf(c);
            var prev: ?*const Box = null;
            for (all[r.first..k]) |a| {
                const ax = acrossOf(a);
                if (ax[0] >= x[1] or ax[1] <= x[0]) continue;
                if (prev == null or a.y >= prev.?.y) prev = a;
            }
            const a = prev orelse continue;
            if (asksAfter(a).join(asksBefore(c)) != .forced) continue;
            try list.append(l.memory, .{ .end = oy +| a.y +| a.height, .start = oy +| forcedTop(c), .forced = true, .reserve = u.reserve, .within = u.within });
        }
    }
    if (seen) |sn| {
        if (sn.cover) try sn.covered.append(l.memory, .{ oy +| r.top, @min(lo, oy +| r.bottom) });
    }
    var whole = oy +| r.bottom;
    if (box.part == .row) {
        for (all[r.first..r.end]) |c| whole = @min(whole, oy +| c.y +| c.height -| c.border[bottom] -| c.padding[bottom]);
    }
    // In a grid a column may end at its top too: each item broken where
    // it may first, as Chrome 159 breaks a grid's row right below its
    // items' first lines - not a flex line (since 1.71).
    if (lo < whole) try list.append(l.memory, .{ .end = lo, .start = lo, .slack = whole -| lo, .avoid = u.avoid, .reserve = u.reserve, .within = u.within, .mark = if (box_mod.isGridContainer(box)) .row else .none });
    if (lo_any < @min(lo, whole)) try list.append(l.memory, .{ .end = lo_any, .start = lo_any, .slack = @min(lo, whole) -| lo_any, .avoid = true, .reserve = u.reserve, .within = u.within, .mark = .row });
    const resort = @max(lo, whole);
    if (resort < oy +| r.bottom) try list.append(l.memory, .{ .end = resort, .start = resort, .avoid = u.avoid, .reserve = u.reserve, .within = u.within, .last = true });
}

/// The breaks forced in the flow of `c` - an item, a cell -, its border
/// box `cy` down the container's: between two of its blocks, or two of
/// a block's in its flow, where one of them asks for one (`asksAfter`,
/// `asksBefore`) - the row broken there, the box pushed on from it and
/// those beside it broken where they may at the column's end
/// (`Pusher.rows`), as Chrome 158 breaks it (since 1.61).
fn forcedIn(l: *Layout, list: *List(Break), c: *const Box, cy: i32, u: Under) Error!void {
    if (c.lines != null or !breakable(c) or lieOf(c) != .flow) return;
    var prev: ?*const Box = null;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (!inFlow(g)) continue;
        if (prev) |a| {
            if (asksAfter(a).join(asksBefore(g)) == .forced) try list.append(l.memory, .{
                .end = cy +| a.y +| a.height,
                .start = cy +| g.y -| g.margin[top],
                .forced = true,
                .reserve = u.reserve,
                .within = u.within,
            });
        }
        try forcedIn(l, list, g, cy +| g.y, under(u, g, cy +| g.y));
        prev = g;
    }
}

/// The breaks of `list` from `first` on that are past `end` moved to
/// `spill`; of a room that reaches past it, the part past it.
fn spillOver(l: *Layout, list: *List(Break), first: usize, end: i32, spill: *List(Break)) Error!void {
    var kept = first;
    var i = first;
    while (i < list.len) : (i += 1) {
        var k = list.items()[i];
        if (k.end >= end and !(k.end == end and k.slack == 0)) {
            try spill.append(l.memory, k);
            continue;
        }
        if (k.slack > 0 and k.end +| k.slack > end) {
            var past = k;
            past.end = end;
            past.start = end;
            past.slack = k.end +| k.slack -| end;
            try spill.append(l.memory, past);
            k.slack = end -| k.end;
            k.split = true;
        }
        list.items()[kept] = k;
        kept += 1;
    }
    list.len = kept;
}

/// The room in `box`, its border box `oy` down, from what it holds -
/// which ends at `end` - to its content box's end: a break may be
/// anywhere in it, and at its end, before the block-end border and
/// padding (CSS Fragmentation 3's class C), which then begin the next
/// column, as Chrome 158 breaks a box - not one that clones them,
/// which each of its pieces has (since 1.56).
fn roomOf(l: *Layout, list: *List(Break), box: *const Box, oy: i32, end: i32, u: Under) Error!void {
    const after = box.border[bottom] +| box.padding[bottom];
    const content_end = oy +| box.height -| after;
    if (content_end < end) return;
    if (content_end > end) {
        // At its top too, where what it holds ends right at the
        // column's end: no break of what it holds is there (`nextCut`
        // takes a room's inside alone), as Chrome 159 ends the column
        // there - not in a box that holds nothing, whose top is the
        // break before it, with what that avoids (1.75's review).
        if (end > oy +| box.border[top] +| box.padding[top]) try list.append(l.memory, .{ .end = end, .start = end, .avoid = u.avoid, .reserve = u.reserve, .within = u.within });
        try list.append(l.memory, .{ .end = end, .start = end, .avoid = u.avoid, .slack = content_end -| end, .reserve = u.reserve, .within = u.within });
    }
    if (after > 0 and !box.style.columns.decoration_clone) try list.append(l.memory, .{ .end = content_end, .start = content_end, .avoid = u.avoid, .reserve = u.reserve, .within = u.within, .last = true });
}

/// Where a box `c` - an item, a cell, a float -, its border box `cy`
/// down the container's, may break first, down the container's border
/// box: its bottom where it may not, or where what it holds may not
/// break before (since 1.56).
fn firstBreakOf(l: *Layout, c: *const Box, cy: i32, u: Under) Error!i32 {
    return (try firstBreaksOf(l, c, cy, u))[0];
}

/// Where a box may break first (`firstBreakOf`), and where it may if
/// a break avoided is taken too - one `orphans` or `widows` avoid, as
/// Chrome 158 takes it in a grid's item, a flex item, a cell, where no
/// other is (since 1.61).
fn firstBreaksOf(l: *Layout, c: *const Box, cy: i32, u: Under) Error![2]i32 {
    var list: List(Break) = .{};
    defer list.deinit(l.memory);
    return firstBreaksIn(l, &list, c, cy, u);
}

/// Where a box may break first (`firstBreaksOf`), its breaks collected
/// in `scratch`, emptied first.
fn firstBreaksIn(l: *Layout, scratch: *List(Break), c: *const Box, cy: i32, u: Under) Error![2]i32 {
    const end = cy +| c.height;
    if (u.avoid or !breaksInside(c)) return .{ end, end };
    scratch.clear();
    try collectIn(l, scratch, c, cy, u);
    var first = end;
    var any = end;
    for (scratch.items()) |b| {
        if (!b.avoid) first = @min(first, b.end);
        any = @min(any, b.end);
    }
    return .{ first, any };
}

/// How far down what a table row `r` - its border box `ry` down - holds
/// must fit in the column a break below it ends (`Break.reach`): its
/// cells' content, but of a cell spanning rows below it only what is
/// above the first break in it - the rest broken with the rows it spans
/// (`Pusher.spanning`), as Chrome 158 breaks between the rows then
/// (since 1.57).
fn rowReach(l: *Layout, r: *const Box, ry: i32) Error!i32 {
    var low: i32 = std.math.minInt(i32);
    var child = r.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none) continue;
        const cy = ry +| c.y;
        if (c.part == .cell and c.cell.rows > 1) {
            const first = try firstBreakOf(l, c, cy, under(.{}, c, cy));
            low = @max(low, @min(cy +| c.height, first -| c.cell.aligned));
            continue;
        }
        low = @max(low, cy +| c.height);
        if (breakable(c)) low = @max(low, lowestIn(c, cy));
    }
    return low;
}

/// A box in the flow the flow may break inside: a block not monolithic
/// (CSS Fragmentation 3's 4.1) - one that begins a formatting context
/// too, which is painted broken (`paint.zig`), and one that cuts what it
/// holds off but scrolls nothing (`overflow: clip`, `contain: paint`),
/// as Chrome 158 breaks them; not a fieldset's rendered legend (since
/// 1.55); a flex container but a column that wraps, a grid, a table
/// and its parts (since 1.56).
pub fn breakable(c: *const Box) bool {
    if (c.kind != .block or c.out != .none) return false;
    return breaksInside(c);
}

/// Whether the flow may break inside a block in the flow or floated, as
/// Chrome 158 breaks it (`breakable`).
fn breaksInside(c: *const Box) bool {
    if (c.kind != .block) return false;
    const f = c.flags;
    if (f.replaced or f.scrolls or f.skipped or f.spanner or f.clamps or f.legend) return false;
    // A multi-column container is broken across its own columns
    // (`fragmentable`); one that holds nothing (`layOnce`, no columns
    // kept) as an empty block, as Chrome 159 breaks it.
    if (f.multicol and !emptyMulticol(c)) return false;
    // An orthogonal flow, monolithic as Blink has it.
    if (c.parent) |p| {
        if (c.frame.vertical() != p.frame.vertical()) return false;
    }
    if (c.field != .none) return false;
    // An `<img>` shown by its fallback content, monolithic as Blink has
    // a replaced element whatever it shows
    // (`IsReplacedElementRespectingCSSOverflow`; since 1.56).
    if (c.pseudo == .none) {
        if (c.node) |n| {
            if (n.space == tree.NS_HTML and tree.tagIn(n) == .img) return false;
        }
    }
    switch (c.part) {
        .none, .wrapper, .table, .row_group, .row, .cell, .caption => {},
        else => return false,
    }
    return box_mod.containOf(c) & css.CSSCN_SIZE == 0;
}

/// A multi-column container in the flow of one that holds nothing of
/// any height, laid out in no columns (`layOnce`): broken as an empty
/// block (`breaksInside`), its room (`roomOf`), as Chrome 159 breaks it
/// - not monolithic (multicol-nested-*). Not the container whose flow
/// is laid out, of no columns yet: none calls this of it.
fn emptyMulticol(c: *const Box) bool {
    return c.flags.multicol and c.multicol == null;
}

/// The room of a multi-column container `c` that holds nothing
/// (`emptyMulticol`), its border box `cy` down: broken anywhere in it as
/// an empty block (`roomOf`) - its breaks gathered (`collect`) none.
fn emptyRoom(l: *Layout, list: *List(Break), c: *const Box, cy: i32, u: Under) Error!void {
    if (emptyMulticol(c)) try roomOf(l, list, c, cy, cy +| c.border[top] +| c.padding[top], u);
}

fn forces(v: css.BreakBetween) bool {
    return v == .column or v == .always or v == .all;
}

fn avoids(v: css.BreakBetween) bool {
    return v == .avoid or v == .avoid_column;
}

fn avoidsInside(v: css.BreakInside) bool {
    return v == .avoid or v == .avoid_column;
}

/// What a box's `break-before` or `break-after` asks of the break there:
/// nothing, that it be avoided, or that it be taken; the strongest of
/// two (Blink's `JoinFragmentainerBreakValues`).
const Asks = enum(u2) {
    nothing,
    avoid,
    forced,

    fn of(v: css.BreakBetween) Asks {
        return if (forces(v)) .forced else if (avoids(v)) .avoid else .nothing;
    }

    fn join(a: Asks, b: Asks) Asks {
        return @enumFromInt(@max(@intFromEnum(a), @intFromEnum(b)));
    }
};

/// Whether the break right before `b` in the flow it is in is avoided:
/// by its `break-before`, or that of a box it begins, the `break-after`
/// of the box before it, or a box around it that avoids breaks inside.
fn avoidedBefore(b: *const Box) bool {
    var asks: Asks = .nothing;
    var at: *const Box = b;
    while (true) {
        if (ownStyle(at)) asks = asks.join(Asks.of(at.style.columns.break_before));
        const parent = at.parent orelse return asks == .avoid;
        var prev: ?*const Box = null;
        var child = parent.first;
        while (child) |c| : (child = c.next) {
            if (c == at) break;
            if (inFlow(c)) prev = c;
        }
        if (prev) |a| return asks.join(asksAfter(a)) == .avoid;
        if (parent.flags.multicol) return asks == .avoid;
        if (ownStyle(parent) and avoidsInside(parent.style.columns.break_inside)) return true;
        at = parent;
    }
}

/// What is asked of a break before a box: by its own `break-before`, and
/// its first child's in the flow (CSS Fragmentation 3's 3.1) - any of a
/// row's of boxes side by side, the first row's, as Chrome 158 has a
/// flex container's and a grid's (since 1.56) -, a break forced over
/// one avoided; avoided too since 1.61, as Blink joins them - a cell's
/// `break-before: avoid` keeping its row with the one above it.
fn asksBefore(c: *const Box) Asks {
    const own = if (ownStyle(c)) Asks.of(c.style.columns.break_before) else Asks.nothing;
    if (own != .forced and c.flags.multicol) return own.join(spannerAsks(c, true));
    if (own == .forced or !breakable(c) or c.lines != null) return own;
    if (lieOf(c) == .flow) {
        var child = c.first;
        while (child) |g| : (child = g.next) {
            if (inFlow(g)) return own.join(asksBefore(g));
        }
        return own;
    }
    const r = edgeRow(c, true) orelse return own;
    var v = own;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (inFlow(g) and g.y < r[1]) v = v.join(asksBefore(g));
    }
    return v;
}

/// What a multi-column container's first - or last - box in its flow
/// asks of the break before - or after - it, where that is a spanner: a
/// break in the flow around the container, as Blink propagates a
/// spanner's `break-before` and `break-after` out of a nested one, its
/// borders whatever (css-multicol's spanner-fragmentation-009/011;
/// since 1.74's review). Nothing where it is another box, whose breaks
/// are between its columns.
fn spannerAsks(c: *const Box, first: bool) Asks {
    var edge: ?*const Box = null;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (!inFlow(g)) continue;
        edge = g;
        if (first) break;
    }
    const g = edge orelse return .nothing;
    if (!g.flags.spanner or !ownStyle(g)) return .nothing;
    return Asks.of(if (first) g.style.columns.break_before else g.style.columns.break_after);
}

/// What is asked of a break after a box: by its own `break-after`, and
/// its last child's in the flow - any of the last row's (`asksBefore`).
fn asksAfter(c: *const Box) Asks {
    const own = if (ownStyle(c)) Asks.of(c.style.columns.break_after) else Asks.nothing;
    if (own != .forced and c.flags.multicol) return own.join(spannerAsks(c, false));
    if (own == .forced or !breakable(c) or c.lines != null) return own;
    if (lieOf(c) == .flow) {
        var last: ?*const Box = null;
        var child = c.first;
        while (child) |g| : (child = g.next) {
            if (inFlow(g)) last = g;
        }
        return if (last) |g| own.join(asksAfter(g)) else own;
    }
    const r = edgeRow(c, false) orelse return own;
    var v = own;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (inFlow(g) and g.y +| g.height > r[0]) v = v.join(asksAfter(g));
    }
    return v;
}

/// Where a box of no height where a column of a multi-column container's
/// flow ends is shown (`page.shownStart`, `paint.columns`), as Chrome 159
/// places it: in a spanner, the spanner's piece; at the top of the next
/// column, not at the end of that one, after a break forced before it
/// - its own `break-before` or the box before it's `break-after`, or
/// those of a box it begins (since 1.70) -; past the column where
/// the break cut off a margin above it, the box before it ending no
/// lower than the margins between them put it; where the break after it
/// is avoided, its `break-after` or the next box's `break-before`; or
/// where blocks it holds go on below it - not lines, which Chrome leaves
/// overflowing it in the column - (since 1.70's review).
pub fn emptyShown(c: *const Box) box_mod.EmptyAt {
    // In a spanner of the innermost container.
    var up: ?*const Box = c;
    while (up) |u| : (up = u.parent) {
        if (u.flags.spanner) return .in;
        if (u.flags.multicol and u != c) break;
    }
    return if (afterBreak(c)) .next else .end;
}

/// Whether a box of no height is shown at the top of the column after a
/// break (`emptyShown`).
fn afterBreak(c: *const Box) bool {
    // A break before it, as before a box it begins - the margins at its
    // top collapsed with those of the boxes it begins (`most`, `least`).
    var at = c;
    var most = @max(0, c.margin[top]);
    var least = @min(0, c.margin[top]);
    while (true) {
        if (asksBefore(at) == .forced) return true;
        const p = at.parent orelse break;
        var prev: ?*const Box = null;
        var child = p.first;
        while (child) |g| : (child = g.next) {
            if (g == at) break;
            if (inFlow(g)) prev = g;
        }
        if (prev) |a| {
            if (asksAfter(a) == .forced) return true;
            const mb = a.margin[bottom];
            if (a.y +| a.height +| @max(most, mb) +| @min(least, mb) > at.y) return true;
            break;
        }
        if (p.flags.multicol) break;
        const edge = p.border[top] +| p.padding[top];
        if (edge > 0 or p.flags.flow_root) {
            if (edge +| most +| least > at.y) return true;
            break;
        }
        most = @max(most, p.margin[top]);
        least = @min(least, p.margin[top]);
        at = p;
    }
    // The break after it avoided.
    if (asksAfter(c) == .avoid) return true;
    if (c.parent) |p| {
        var after = false;
        var child = p.first;
        while (child) |g| : (child = g.next) {
            if (g == c) {
                after = true;
                continue;
            }
            if (!after or !inFlow(g)) continue;
            if (asksBefore(g) == .avoid) return true;
            break;
        }
    }
    // Blocks in it below its top.
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (inFlow(g) and g.height > 0) return true;
    }
    return false;
}

/// A box in the flow of its parent the columns break between
/// (`inFlowOf`).
fn inFlow(g: *const Box) bool {
    if (g.kind != .block or g.out != .none or g.flags.clamped or g.flags.legend) return false;
    return g.part != .column and g.part != .column_group;
}

/// Where the first row of the boxes in the flow of `c` - or its last,
/// unless `first` - lies down it, from its top to its bottom: the boxes
/// that overlap the highest - the lowest -, and those that overlap them
/// (`rowAt`).
fn edgeRow(c: *const Box, first: bool) ?[2]i32 {
    var r: ?[2]i32 = null;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (!inFlow(g)) continue;
        const e = [2]i32{ g.y, g.y +| g.height };
        if (r) |x| {
            if (if (first) e[0] < x[0] else e[1] > x[1]) r = e;
        } else r = e;
    }
    var row = r orelse return null;
    var grew = true;
    while (grew) {
        grew = false;
        child = c.first;
        while (child) |g| : (child = g.next) {
            if (!inFlow(g)) continue;
            if (first and g.y < row[1] and g.y +| g.height > row[1]) {
                row[1] = g.y +| g.height;
                grew = true;
            } else if (!first and g.y +| g.height > row[0] and g.y < row[0]) {
                row[0] = g.y;
                grew = true;
            }
        }
    }
    return row;
}

/// Whether the properties of `b`'s style that are not inherited are its
/// own: not for an anonymous block, which has its parent's style
/// (`build.zig`) but none of its height, `max-height`, `clear`, breaks or
/// `box-decoration-break` - whose blocks after it were not moved by the
/// lines it pushed to the next column, as it grew none where its parent's
/// height was given (text-box-trim-multicol-001/003-ref; 1.71's review).
fn ownStyle(b: *const Box) bool {
    return !b.flags.anonymous;
}

/// How high a box's style makes it whatever it holds: its `height` a
/// length - not one of a table's parts, whose rows make theirs.
fn heightGiven(b: *const Box) bool {
    if (b.part != .none or !ownStyle(b)) return false;
    const hgt = b.style.box.height;
    if (hgt.kind != .length_percentage) return false;
    const p = b.parent orelse return hgt.value.kind == .length;
    // A column's flex item whose `flex-basis` is its content's, the
    // container's height not given: as high as what it holds, grown as
    // that is broken, as Chrome 159 lets it (single-line-column-flex-
    // fragmentation-050).
    if (box_mod.isFlexContainer(p)) {
        const basis = b.style.layout.flex_basis.kind;
        const column = switch (flex.direction(p.style.layout)) {
            .column, .column_reverse => true,
            .row, .row_reverse => false,
        };
        if (column and !p.style.layout.webkit_box and basis != .auto and basis != .length_percentage and p.style.box.height.kind != .length_percentage) return false;
    }
    if (hgt.value.kind == .length) return true;
    // A percentage of a height that is known.
    return p.style.box.height.kind == .length_percentage and p.style.box.height.value.kind == .length;
}

/// Whether a grid's rows are as high as its style makes them whatever
/// its items hold: each a length (`grid-template-rows`), and no row
/// past them - its content as high as they are with their gaps -, as
/// Chrome 158 keeps them where an item broken across columns grows
/// (since 1.56).
fn rowsGiven(b: *const Box) bool {
    if (!box_mod.isGridContainer(b)) return false;
    const rows = b.style.grid.template_rows;
    if (rows.kind != .tracks or rows.count == 0) return false;
    const items = rows.items orelse return false;
    var sum: f32 = 0;
    var n: u32 = 0;
    for (items[0..rows.count]) |it| {
        switch (it.kind) {
            .names => continue,
            .size => {},
            else => return false,
        }
        const min = it.size.min;
        const max = it.size.max;
        if (min.kind != .length_percentage or max.kind != .length_percentage) return false;
        if (min.value.kind != .length or max.value.kind != .length or min.value.expression != null or max.value.expression != null) return false;
        if (min.value.px != max.value.px) return false;
        sum += min.value.px;
        n += 1;
    }
    const gap = b.style.layout.row_gap;
    if (n > 1 and !gap.normal) {
        if (gap.value.kind != .length or gap.value.expression != null) return false;
        sum += gap.value.px * @as(f32, @floatFromInt(n - 1));
    }
    const content = b.height -| b.border[top] -| b.padding[top] -| b.border[bottom] -| b.padding[bottom];
    return seam.fromPx(sum) == content;
}

/// The most a box's border box may be high, where its `max-height` is
/// a length.
fn mostHeightOf(b: *const Box) ?i32 {
    if (!ownStyle(b)) return null;
    const m = b.style.box.max_height;
    if (m.kind != .length_percentage or m.value.kind != .length) return null;
    const v = seam.fromPx(m.value.px);
    return if (b.style.box.box_sizing == .border_box) v else v +| b.border[top] +| b.padding[top] +| b.border[bottom] +| b.padding[bottom];
}

/// What pushing what is in a box down did (`Pusher.inside`): where its
/// content ended down the container before and after, and how far what
/// follows the break in it was moved.
const Moved = struct { end_old: i32, end_new: i32, after: i32 };

/// The outermost row of boxes side by side a push broke (`Pusher.rows`):
/// the box they are in, its border box `oy` down the container's, and
/// where the row begins and - after the push - ends down it, and where
/// the row after it begins, if one does.
const Dirty = struct { box: *Box, oy: i32, top: i32, bottom: i32, next: ?i32 };

/// A grid item stretched past what it holds, broken (`Pusher.rows`):
/// its height kept and as what it holds grew it.
const Held = struct { box: *Box, height: i32, grown: i32 };

/// Whether a grid item is stretched down its area as `grid.zig` lays it
/// out (its `stretchesDown`): its `align-self` - its grid's `align-items`
/// for `auto` - `stretch`, or `normal` for one without a ratio, its
/// height and its margins down not `auto`.
fn stretchedDown(g: *const Box, c: *const Box) bool {
    if (c.flags.anonymous) return true;
    var al = c.style.layout.align_self;
    if (al.kind == .auto) {
        al = g.style.layout.align_items;
        if (al.kind == .legacy) al = .{ .kind = .normal };
    }
    const ratio = (c.flags.replaced and (c.field == .none or flow.naturalRatio(c) != null)) or flow.ratioOf(c) != null;
    const stretches = switch (al.kind) {
        .normal => !ratio,
        .stretch => true,
        else => false,
    };
    if (!stretches) return false;
    const st = c.style;
    if (st.box.height.kind != .auto) return false;
    return st.edges.margin[top].kind != .auto and st.edges.margin[bottom].kind != .auto;
}

/// Where what `b`, its border box `oy` down, holds ends: its lines' or
/// its boxes' (`endIn`).
fn heldEnd(b: *const Box, oy: i32) i32 {
    if (b.lines) |ls| {
        const cy = oy +| b.border[top] +| b.padding[top];
        var end = cy;
        for (ls.lines) |ln| end = @max(end, cy +| ln.top +| ln.height);
        return end;
    }
    return endIn(b, oy);
}

/// A break taken, the flow at and after it pushed down to the top of the
/// next column - a strut -, and what it breaks grown with it: a box
/// broken reaches to its column's end (CSS Fragmentation 3's 5.3), one
/// whose height is given keeping it. Positions are down the container's
/// border box. Boxes side by side - in a row, a float - each break where
/// they may at the column's end, as Chrome 158 breaks them (since 1.56).
const Pusher = struct {
    l: *Layout,
    /// Where the column the flow is broken at the end of begins, and
    /// how far past its end what does not break overflows it: the next
    /// begins there.
    top: i32,
    over: i32,
    /// Where the boxes broken before their block-end borders and
    /// paddings are none of them (`box.Gap`).
    gaps: *List(box_mod.Gap),
    /// Inside a box that clones its decorations at the break: where its
    /// block-end ones begin in this column and its block-start ones end
    /// in the next - none of what it holds that is broken there, which
    /// Chrome 158 shows above and below them (since 1.56).
    decor: ?[2]i32 = null,
    /// The least a box side by side with others broken or pushed whole
    /// lacked to hold what it breaks in the column (`Set.lay`).
    short: i32 = std.math.maxInt(i32),
    /// A multi-column container broken came out in more columns than it
    /// has (`Kept.overfull`).
    overfull: bool = false,
    /// Whether all that is at and after the break was moved by as much,
    /// what it breaks grown by that - nothing side by side broken, no
    /// room nor height given taking the push (`Set.lay`).
    plain: bool = true,
    /// How much more than to the next column's top all after the break
    /// was moved, by the tables' headers shown again there (`Repeated`):
    /// alike still.
    extra: i32 = 0,
    /// Whether all that is at and after the break but the row of boxes
    /// side by side broken (`dirty`) was moved by as much, what holds
    /// it grown by that: the breaks gathered of all but that row lifted
    /// by it, that row's gathered again (`Set.mend`; since 1.61).
    uniform: bool = true,
    /// The outermost row of boxes side by side the break is in, broken,
    /// and how deep in such a row the push is now: what is pushed in it
    /// is that row's alone.
    dirty: ?Dirty = null,
    in_row: u32 = 0,
    /// The box the break is before, where it begins above the end of
    /// the one before it (`Break.from`): it and those after it in the
    /// flow's order moved, those before it not.
    from: ?*Box = null,
    /// Where the set the column is in ends along the flow: what begins
    /// there or below - after a spanner (`Order`) - not a box whose
    /// margin is cut off at the break.
    end: i32 = std.math.maxInt(i32),
    /// Where the piece of a table broken between its captions ends in
    /// the column, short of its end, and with it the pieces of the boxes
    /// it is in that are broken with it: the rest to the next column none
    /// of them (`box.Gap`), as Chrome 159 ends a table's fragment
    /// (caption-margin-005; since 1.63).
    tail: ?i32 = null,
    /// The box the break is in ended in the column, its margin cut off
    /// at the break (`box`): what is positioned absolutely right after it
    /// shown in that column (`inside`).
    ended: bool = false,
    /// The multi-column container whose flow is broken: what is
    /// positioned absolutely at the break shown in the column before it
    /// (`pin`).
    multicol: ?*const Box = null,
    /// Where the container may be laid out again: the floats pushed
    /// whole to the next column (`Box.pushed`), and whether one was.
    pushed: ?*List(*Box) = null,
    pushed_any: bool = false,
    /// How far the struts before the column moved the flow (`Set.shift`).
    fresh: i32 = 0,
    /// Whether anything is floated in the flow (`gather`): the boxes
    /// above the break looked through for floats that reach past it
    /// (`overflowing`).
    floats: bool = true,
    /// What waits to be positioned absolutely, by box (`move`, `pin`);
    /// looked for in all where null.
    waits: ?*Waits = null,
    /// Where the tables' header and footer row groups are shown again
    /// (`Repeated`); none kept where null.
    repeats: ?*List(box_mod.Repeat) = null,

    /// `c` moved down `dy` with the flow, what waits to be positioned
    /// statically with it (`moveBy`), found by box (`waits`).
    fn move(p: *Pusher, c: *Box, dy: i32) void {
        const w = p.waits orelse return moveBy(p.l, c, dy);
        if (!c.out.absolutely()) {
            c.y +|= dy;
            return;
        }
        switch (w.find(p.l, c)) {
            .none => c.y +|= dy,
            .at => |i| {
                c.y +|= dy;
                p.l.waiting.items()[i].y +|= dy;
            },
            .scan => moveBy(p.l, c, dy),
        }
    }

    /// The floats in `b` - its border box `oy` down, above the break -
    /// that reach past the break, below the end of the box they are in:
    /// each pushed whole or broken as one in the flow is (`float`), as
    /// Blink lays out a float in the fragmentainers it reaches into
    /// (tall-float-pushed-to-next-fragmentainer-000; since 1.69).
    /// Whether one was: `b` laid out otherwise then (`changed`), not
    /// given again as it was laid out before as the container is laid
    /// out again.
    fn overflowing(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!bool {
        var any = false;
        var child = b.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or c.flags.clamped) continue;
            const cy = oy +| c.y;
            if (c.out.floats()) {
                if (cy < at and cy +| c.height > at) {
                    try p.float(c, oy, at, to, limit, to -| at);
                    any = true;
                }
            } else if (c.out == .none and breakable(c)) {
                if (try p.overflowing(c, cy, at, to, limit)) any = true;
            }
        }
        if (any) changed(b);
        return any;
    }

    /// A float pushed whole `dy` down to the next column: there as the
    /// container is laid out again (`Set.pushed`), the flow beside it in
    /// the column before not shunning it, as Blink lays it out in the
    /// next fragmentainer (tall-float-pushed-to-next-fragmentainer-*,
    /// float-010; since 1.69).
    fn pushFloat(p: *Pusher, f: *Box, dy: i32) Error!void {
        f.y +|= dy;
        const list = p.pushed orelse return;
        const m = p.multicol orelse return;
        if (dy <= 0) return;
        var own = true;
        var at = f.parent;
        while (at) |a| : (at = a.parent) {
            if (a == m) break;
            if (a.flags.flow_root) own = false;
        }
        // In the container's own formatting context: where it is now,
        // as the flow is laid out before the struts; in another, as much
        // further down (`Box.pushed`).
        const was = f.pushed;
        if (own) {
            const target = downIn(m, f) -| p.fresh;
            if (target <= was) return;
            f.pushed = target;
        } else {
            if (was > 0) return;
            f.pushed = was -| dy;
        }
        if (was == 0) try list.append(p.l.memory, f);
        p.pushed_any = true;
    }

    /// What waits to be positioned absolutely - `c`, met in the flow
    /// before the box the break is before - shown in the column the
    /// break ends, where it was met, as Blink lays out the out-of-flow
    /// boxes it meets with the fragment before the break: its static
    /// position not moved, the column it is in named (`position.Waiting.
    /// column`; widows-orphans-023, single-line-row-flex-fragmentation-
    /// 014/040; since 1.69).
    fn pin(p: *Pusher, c: *Box, shift: i32) void {
        c.y +|= shift;
        const m = p.multicol orelse return;
        const column = position.Column{ .multicol = m, .y = p.top };
        if (p.waits) |ws| switch (ws.find(p.l, c)) {
            .none => return,
            .at => |i| {
                p.l.waiting.items()[i].column = column;
                return;
            },
            .scan => {},
        };
        for (p.l.waiting.items()) |*w| {
            if (w.box == c) w.column = column;
        }
    }

    /// Whether `c` is positioned absolutely from the top of a containing
    /// block in the flow (`top` given), laid out already - not waiting
    /// (`Waits`): where it is is where that block's top and its `top` put
    /// it as the block is broken, not moved with the flow - but by as
    /// much as the next column begins past the column's end where it is
    /// below that end -, as Blink places it in its containing block's
    /// fragments (single-line-row-flex-fragmentation-011; since 1.71).
    fn anchored(p: *Pusher, c: *Box) bool {
        if (!c.out.absolutely() or c.style.position.inset[top].kind != .length_percentage) return false;
        if (p.waits) |w| return w.find(p.l, c) == .none;
        for (p.l.waiting.items()) |x| {
            if (x.box == c) return false;
        }
        return true;
    }

    /// What is pushed moved other than all after the break alike.
    /// Whether a table's header or footer row group `part` is shown
    /// again where the table is broken (`Repeated`): where it is no
    /// higher than a quarter of the column `h` high the table is first
    /// broken in, as Chrome 159 decides it there for all its fragments
    /// (variable-fragmentainer-size-001/002) - kept in `repeats`, a no as
    /// a place of none.
    fn repeatsPart(p: *Pusher, part: *const Box, h: i32) Error!bool {
        const list = p.repeats orelse return false;
        for (list.items()) |r| {
            if (r.box == part) return r.y != no_repeat;
        }
        if (part.height <= @divTrunc(h, 4)) return true;
        try list.append(p.l.memory, .{ .box = part, .y = no_repeat });
        return false;
    }

    /// The row groups, rows and cells of a table, its border box `oy`
    /// down, that a header or footer shown again from `top` to `bottom`
    /// is over: that none of them (`box.Gap`), as Chrome 159's fragments
    /// of them begin below a header and end above a footer.
    fn underRepeated(p: *Pusher, t: *const Box, oy: i32, top_: i32, bottom_: i32) Error!void {
        var g = t.first;
        while (g) |group| : (g = group.next) {
            if (group.part != .row_group) continue;
            const gy = oy +| group.y;
            if (gy >= bottom_ or gy +| group.height <= top_) continue;
            try p.gaps.append(p.l.memory, .{ .box = group, .top = @max(top_, gy), .bottom = bottom_ });
            var r = group.first;
            while (r) |row| : (r = row.next) {
                const ry = gy +| row.y;
                if (ry >= bottom_ or ry +| row.height <= top_) continue;
                try p.gaps.append(p.l.memory, .{ .box = row, .top = @max(top_, ry), .bottom = bottom_ });
                var c = row.first;
                while (c) |cell| : (c = cell.next) {
                    const cy = ry +| cell.y;
                    if (cy >= bottom_ or cy +| cell.height <= top_) continue;
                    try p.gaps.append(p.l.memory, .{ .box = cell, .top = @max(top_, cy), .bottom = bottom_ });
                }
            }
        }
    }

    /// Whether a table's header is shown again where it is broken at
    /// `at`, the column ending at `limit`: not where it was shown last
    /// at this column's top, `room` high with the spacing below it, and
    /// less than a quarter of the rest of the column holds more of the
    /// table - a row that does not fit below it pushed on to the next
    /// column and the header with it, in each column again.
    fn repeatsOn(p: *const Pusher, part: *const Box, at: i32, room: i32, limit: i32) bool {
        const list = p.repeats orelse return true;
        var k = list.len;
        while (k > 0) {
            k -= 1;
            const r = list.items()[k];
            if (r.box != part or r.y == no_repeat) continue;
            if (r.y < p.top) return true;
            // A break past the column's end: what follows the header
            // does not fit below it (pushed on as it grows).
            if (at > limit) return false;
            const rest = limit -| r.y -| room;
            return (at -| r.y -| room) *| 4 > rest;
        }
        return true;
    }

    /// The heights of the rows after the first of a multi-column
    /// container broken across the columns (`Rows.between`), its rows
    /// as it was laid out last `was`, its content box `content_top` down:
    /// those above the column now broken, from `p.top` on, as they were;
    /// that column and those after it `each` high.
    fn rowsBefore(p: *const Pusher, was: Rows, content_top: i32, each: i32) Error![]const i32 {
        var at = content_top +| was.first;
        var n: usize = 1;
        while (at < p.top and n < most_rows) : (n += 1) at +|= @max(one_px, was.heightOf(n));
        const count = n - 1;
        // As high as `each` all: none to keep.
        var alike = true;
        for (0..count) |k| {
            if (was.heightOf(k + 1) != each) alike = false;
        }
        if (alike) return &.{};
        if (count == was.between.len and (count == 0 or std.mem.eql(i32, was.between, was.between[0..count]))) {
            if (was.each == each) return was.between;
        }
        const list = p.l.pool.alloc(i32, count) orelse return error.OutOfMemory;
        for (list, 0..) |*h, k| h.* = was.heightOf(k + 1);
        return list;
    }

    fn bend(p: *Pusher) void {
        p.plain = false;
        if (p.in_row == 0) p.uniform = false;
    }

    /// What `b`, its border box `oy` down, holds at and after `at` moved
    /// to `to`, the column ending at `limit`; `b` grown as it grows,
    /// which is the answer: as what it holds where its height is not
    /// given - not past its `max-height`, nor where its room below what
    /// it holds takes it -, by the rest of it moved to the next column
    /// where it is given; by its block-start and block-end borders and
    /// paddings again where it clones them (`box-decoration-break`). A
    /// break before its block-end border and padding moves those alone.
    fn box(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!i32 {
        changed(b);
        // A multi-column container: its columns in rows, the first to the
        // column's end, each after it in a column after it (`relay`).
        // One begun in a column before: its first row as it was.
        if (fragmentable(b)) {
            p.bend();
            const content_top = oy +| b.border[top] +| b.padding[top];
            const each = limit -| p.top;
            const was = keptOf(b.multicol.?).rows;
            const first = if (content_top >= p.top) limit -| content_top else if (was) |r| r.first else return 0;
            if (first <= 0 or each <= 0) return 0;
            const between = if (content_top >= p.top) &.{} else try p.rowsBefore(was.?, content_top, each);
            const grown = try relay(p.l, b, .{ .first = first, .each = each, .soft = !avoidedBefore(b), .between = between });
            // What its rows lacked where they leave its flow to the next
            // column (`Kept.short`): what this one lacks too.
            if (b.multicol) |m| {
                p.short = @min(p.short, keptOf(m).short);
                if (keptOf(m).overfull) p.overfull = true;
            }
            return grown;
        }
        const old = b.height;
        const after = b.border[bottom] +| b.padding[bottom];
        const content_end = oy +| old -| after;
        if (at >= content_end) {
            p.bend();
            b.height = @max(old, to -| oy +| after);
            if (b.height > old) try p.gaps.append(p.l.memory, .{ .box = b, .top = content_end, .bottom = content_end +| (b.height -| old) });
            return b.height -| old;
        }
        const clone = ownStyle(b) and b.style.columns.decoration_clone;
        // A break in the margin below what it holds - its last box's,
        // an item's -: the rest of it cut off at the break, what is
        // below it moved to the next column's top, as Chrome 158
        // truncates a margin at a break (CSS Fragmentation 3's 5.2).
        if (!clone and !heightGiven(b) and b.part == .none) {
            const margin_end = endIn(b, oy);
            if (at >= reachIn(b, oy, false) and at < margin_end) {
                p.bend();
                p.ended = true;
                b.height = old +| to -| margin_end;
                return b.height -| old;
            }
        }
        const before = b.border[top] +| b.padding[top];
        const outer_decor = p.decor;
        if (clone) p.bend();
        if (clone) p.decor = .{ limit -| after, to +| before };
        var in_to = if (clone) to +| before else to;
        var in_limit = if (clone) limit -| after else limit;
        var header_room: i32 = 0;
        var footer_at: ?i32 = null;
        // A table broken: its header shown again at the next column's
        // top, what follows the break below it and the border spacing;
        // its footer at the end of this one, above the border spacing
        // there, what the break leaves above it (`Repeated`).
        if (b.part == .table) {
            const r = repeatedOf(b);
            if (r.header) |hd| {
                // Not where only the border spacing below its last row
                // follows the break (repeated-header-border-spacing).
                // Nor where it would fill the column, nor again where the
                // column it was shown in last held little more of the
                // table: each column the header and no row else.
                const room = hd.height +| r.spacing;
                if (at >= oy +| hd.y +| hd.height and at < oy +| rowsEnd(b, hd, r.footer) and room < limit -| p.top and
                    p.repeatsOn(hd, at, room, limit) and try p.repeatsPart(hd, limit -| p.top))
                {
                    p.extra +|= room;
                    in_to +|= room;
                    header_room = room;
                    try p.repeats.?.append(p.l.memory, .{ .box = hd, .y = to });
                }
            }
            if (r.footer) |ft| {
                if (at > oy and at < oy +| ft.y and try p.repeatsPart(ft, limit -| p.top)) {
                    const room = ft.height +| r.spacing;
                    in_limit -|= room;
                    // Right below the last row before the break, as far
                    // down as there is room for it - at the end of the
                    // column below a row broken, which fills it (Chrome
                    // 159).
                    const end = limit -| room;
                    const broken = rowBrokenAt(b, at -| oy);
                    try p.repeats.?.append(p.l.memory, .{ .box = ft, .y = if (broken) end else @min(at, end) });
                    if (broken) footer_at = end;
                }
            }
        }
        const m = try p.inside(b, oy, at, in_to, in_limit);
        if (header_room > 0) try p.underRepeated(b, oy, to, to +| header_room);
        if (footer_at) |y| try p.underRepeated(b, oy, y, limit);
        p.decor = outer_decor;
        if (p.tail) |a| {
            if (to > a and !clone) try p.gaps.append(p.l.memory, .{ .box = b, .top = a, .bottom = to });
        }
        var new = old;
        if (heightGiven(b) or rowsGiven(b) or m.end_old > content_end) {
            p.bend();
            // The rest of it from where the next column begins - its
            // decorations again, but where they are within the height
            // given (`box-sizing: border-box`).
            const ends = limit +| p.over;
            if (ends < content_end) new +|= @max(0, to -| ends);
            if (clone and b.style.box.box_sizing != .border_box) new +|= before +| after;
        } else {
            // Its room below what it holds: none in a table's parts but a
            // cell, whose border spacing is not.
            const room = if (b.part != .none and b.part != .cell) 0 else content_end -| m.end_old;
            // Less where a margin at the break is cut off.
            const grown = m.end_new -| m.end_old;
            new = old +| if (room > 0) @max(0, grown -| room) else grown;
            if (mostHeightOf(b)) |most| new = @min(new, @max(old, most));
        }
        b.height = new;
        // A table's row group broken between its rows: its piece ends
        // with the last row above the break, as Chrome 158's fragment of
        // a table section does - the strut none of it (since 1.61).
        if (b.part == .row_group and new > old) {
            var above: ?i32 = null;
            var row = b.first;
            while (row) |r| : (row = r.next) {
                if (r.part != .row) continue;
                const ry = oy +| r.y;
                if (ry < at and ry +| r.height > at) {
                    above = null;
                    break;
                }
                if (ry +| r.height <= at) above = @max(above orelse ry +| r.height, ry +| r.height);
            }
            if (above) |a| {
                if (to > a) try p.gaps.append(p.l.memory, .{ .box = b, .top = a, .bottom = to });
            }
        }
        if (new -| old != to -| at) p.plain = false;
        if (new -| old != m.after and p.in_row == 0) p.uniform = false;
        // Broken where a box around it clones its decorations: those none
        // of it.
        if (!clone) {
            if (p.decor) |d| {
                if (d[1] > d[0] and oy < d[0] and oy +| new > d[0]) try p.gaps.append(p.l.memory, .{ .box = b, .top = d[0], .bottom = @min(d[1], oy +| new) });
            }
        }
        return new -| old;
    }

    /// What is in `b`, its border box `oy` down, at and after `at` moved
    /// to `to` (`box`).
    fn inside(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!Moved {
        changed(b);
        if (b.lines) |ls| {
            const cy = oy +| b.border[top] +| b.padding[top];
            var m = Moved{ .end_old = cy, .end_new = cy, .after = to -| at };
            for (ls.lines) |ln| m.end_old = @max(m.end_old, cy +| ln.top +| ln.height);
            for (ls.lines) |*ln| {
                if (cy +| ln.top >= at) ln.top +|= to -| at;
            }
            for (ls.lines) |ln| m.end_new = @max(m.end_new, cy +| ln.top +| ln.height);
            // A formatting context of its own holds its floats: where a
            // float in it broken grew, it grows too, as Chrome 159 breaks
            // it (single-line-column-flex-fragmentation-013; since 1.71).
            const holds = b.flags.flow_root or isItem(b);
            if (holds) m.end_old = @max(m.end_old, reachIn(b, oy, true));
            try p.lined(b, oy, at, to, limit);
            if (holds) m.end_new = @max(m.end_new, reachIn(b, oy, true));
            return m;
        }
        if (lieOf(b) == .rows) return if (multiLineColumn(b)) p.lines(b, oy, at, to, limit) else p.rows(b, oy, at, to, limit);
        // A break before a box that begins above where the box before it
        // ends: it and those after it in the flow's order moved, those
        // before it left where they are, as Chrome 158 breaks between
        // them - a margin below zero cut off at the break (CSS
        // Fragmentation 3's 5.2; since 1.61).
        if (p.from) |f| {
            if (f.parent == b) return p.flowOn(b, oy, f, at, to, limit);
        }
        // The box in the flow the break is inside, broken - the one that
        // holds the box the break is before, where that begins above the
        // end of the one before it.
        var straddler: ?*Box = null;
        var child = b.first;
        if (p.from) |f| {
            var up: *Box = f;
            while (up.parent) |par| : (up = par) {
                if (par == b) {
                    if (breakable(up)) straddler = up;
                    break;
                }
            }
        }
        // Or one held in by the height its style gives it, whose content
        // the break is in, past its end (`Seen.spill`): what follows the
        // break in that moved, as Chrome 159 breaks what overflows a box
        // (single-line-column-flex-fragmentation-039; since 1.71).
        var spilling: ?*Box = null;
        const holds_items = box_mod.isFlexContainer(b) or box_mod.isGridContainer(b);
        while (straddler == null and child != null) : (child = child.?.next) {
            const c = child.?;
            if (c.kind != .block or c.out != .none or c.flags.clamped) continue;
            const cy = oy +| c.y;
            if (cy < at and cy +| c.height > at and (breakable(c) or fragmentable(c))) {
                straddler = c;
                break;
            }
            if (spilling == null and cy +| c.height <= at and c.first != null and ownStyle(c) and
                (holds_items or c.style.box.height.kind == .length_percentage or c.style.box.max_height.kind == .length_percentage) and
                (holds_items or heightGiven(c) or mostHeightOf(c) != null) and breakable(c) and lowestIn(c, cy) > at) spilling = c;
        }
        const end_old = endIn(b, oy);
        // A table broken between its captions, or a caption and the
        // table: its piece ends with what is above the break (`tail`).
        var tail: ?i32 = null;
        if (b.part == .wrapper and straddler == null and p.decor == null) {
            var kid = b.first;
            while (kid) |c| : (kid = c.next) {
                if (c.kind != .block or c.out != .none) continue;
                const cy = oy +| c.y;
                if (cy < at and cy +| c.height > at) {
                    tail = null;
                    break;
                }
                if (cy +| c.height <= at) tail = @max(tail orelse cy +| c.height, cy +| c.height);
            }
            if (tail) |a| {
                if (a >= to) tail = null;
            }
        }
        var after = to -| at;
        var past: i32 = std.math.maxInt(i32);
        // The box broken ended in the column (`ended`): what waits to be
        // positioned absolutely after it, before the next box in the flow,
        // shown in that column (`pin`).
        var ended = false;
        var past_straddler = false;
        if (straddler) |s| {
            const sy = oy +| s.y;
            past = sy +| s.height;
            p.ended = false;
            after = try p.box(s, sy, at, to, limit);
            ended = p.ended;
            p.ended = false;
        } else if (spilling) |s| {
            // As high as it was: what it holds moved alone, the flow
            // after it as where none is broken.
            p.bend();
            _ = try p.inside(s, oy +| s.y, at, to, limit);
        }
        // A box in a block's flow beginning past the column's end, not
        // clearing floats, the one before it in the flow ending in the
        // column above the break and not moved - the break is in a flow
        // beside it, what overflows a box -: broken
        // before, its margin cut off, the next column beginning with it
        // and what follows it in the flow moved as much, as Chrome 159
        // breaks each flow at the column's end (CSS Fragmentation 3's
        // 5.2; since 1.62). How far that moves them, from it on.
        var cut_off: ?i32 = null;
        var before_ends = false;
        const block_flow = b.part == .none and lieOf(b) == .flow;
        child = b.first;
        while (child) |c| : (child = c.next) {
            switch (c.kind) {
                .text, .line_break => continue,
                .@"inline" => {
                    try p.lined(c, oy, at, to, limit);
                    continue;
                },
                else => {},
            }
            const in_flow = c.kind == .block and c.out == .none and !c.flags.clamped;
            if (c == straddler) {
                before_ends = false;
                past_straddler = true;
                continue;
            }
            if (in_flow and past_straddler) ended = false;
            const cy = oy +| c.y;
            if (in_flow and block_flow and cut_off == null and before_ends and cy >= at and cy > limit and to < cy and
                p.from == null and !c.flags.spanner and (!ownStyle(c) or c.style.layout.clear == .none) and cy < p.end)
            {
                p.bend();
                cut_off = to -| cy;
            }
            if (in_flow) before_ends = cy < at and cy +| c.height <= limit and cy +| c.height < at;
            if (p.floats and in_flow and cy < at and cy +| c.height <= at and cy +| c.height > p.top and breakable(c)) _ = try p.overflowing(c, cy, at, to, limit);
            // One the break is in that is not broken: left as it is.
            if (cy < at and cy +| c.height > at) p.bend();
            // One beside the box broken - a margin below zero -, moved
            // as the break alone moves it.
            if (straddler != null and c.kind == .block and c.out == .none and cy < past and (cy >= at or cy +| c.height > at) and p.in_row == 0) p.uniform = false;
            // One after the box broken in the flow - above its end by a
            // margin below zero, where the flow put it (`unshift`) -:
            // below that end as much as before, as Chrome 159 puts it
            // after the box's last fragment (single-line-row-flex-
            // fragmentation-039; since 1.71).
            const shift = if (cut_off) |o| o else if (cy >= past or (in_flow and past_straddler and cy >= at)) after else to -| at;
            if (c.out.floats()) {
                try p.float(c, oy, at, to, limit, shift);
            } else if (p.anchored(c)) {
                if (cy >= limit) c.y +|= to -| limit;
            } else if (c.out.absolutely() and (cy == at or (ended and past_straddler))) {
                p.pin(c, shift);
            } else if (cy >= at) {
                p.move(c, shift);
            }
        }
        if (cut_off) |o| after = o;
        if (tail) |a| {
            p.bend();
            p.tail = a;
        }
        if (b.part == .row_group or b.part == .table) try p.spanning(b, oy, at, to, limit);
        if (b.part == .table) try regrid(p.l, b, at -| oy);
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = after };
    }

    /// What is in `b`, its border box `oy` down, from its box `f` on in
    /// the flow's order moved by as much as `f` is from `at` to `to`
    /// (`inside`): what is before it left as it is - a float it holds
    /// that reaches past the break broken or pushed as there, and what
    /// is positioned absolutely at or below the break shown in the
    /// column before (`pin`), as Blink lays out what it meets before the
    /// break with the fragment before it (since 1.69's review).
    fn flowOn(p: *Pusher, b: *Box, oy: i32, f: *Box, at: i32, to: i32, limit: i32) Error!Moved {
        const end_old = endIn(b, oy);
        var moving = false;
        // Nothing left below the break but empty boxes of no height at it
        // (`Break.keep`): all else after it moved alike, what is gathered
        // lifted as it is (`plain`; html.library 1.69's review: 5,000
        // paragraphs each after an empty block in 60 columns laid out 9 %
        // slower).
        var alike = true;
        var child = b.first;
        while (child) |c| : (child = c.next) {
            if (c == f) moving = true;
            if (!moving) {
                if (c.kind != .block or c.flags.clamped) continue;
                const cy = oy +| c.y;
                if (c.out.floats()) {
                    if (cy +| c.height > at) alike = false;
                    // One pushed to the next column (`pushFloat`): there
                    // with what begins it.
                    if ((cy < at and cy +| c.height > at) or (cy >= at and c.pushed != 0)) try p.float(c, oy, at, to, limit, to -| at);
                } else if (c.out.absolutely()) {
                    if (cy >= at) p.pin(c, 0);
                } else {
                    if (cy +| c.height > at or (cy == at and c.first != null)) alike = false;
                    if (p.floats and cy < at and cy +| c.height <= at and cy +| c.height > p.top and breakable(c)) _ = try p.overflowing(c, cy, at, to, limit);
                }
                continue;
            }
            switch (c.kind) {
                .text, .line_break => continue,
                .@"inline" => {
                    try p.lined(c, oy, at, to, limit);
                    continue;
                },
                else => {},
            }
            p.move(c, to -| at);
        }
        if (!alike) p.bend();
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = to -| at };
    }

    /// The cells of the rows of `b` above the break that span rows
    /// below it (`rowspan`), its border box `oy` down: each broken where
    /// it may at the column's end - what it holds at its top -, as high
    /// as the rows it spans, as Chrome 158 breaks them (since 1.57).
    fn spanning(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!void {
        var row = b.first;
        while (row) |r| : (row = r.next) {
            if (r.part != .row) continue;
            const ry = oy +| r.y;
            if (ry +| r.height > at) continue;
            var cell = r.first;
            while (cell) |c| : (cell = c.next) {
                if (c.part != .cell or c.cell.rows < 2) continue;
                const cy = ry +| c.y;
                if (cy +| c.height <= at) continue;
                p.bend();
                changed(c);
                if (c.cell.aligned > 0) {
                    flow.shiftContent(c, -c.cell.aligned);
                    c.cell.aligned = 0;
                }
                if (cy +| c.height > limit) {
                    if (try p.cutIn(c, cy, limit)) |cut| _ = try p.box(c, cy, cut.start, to, limit);
                }
                // Down to the last row it spans.
                var last = r;
                var spans = c.cell.rows - 1;
                var next = r.next;
                while (next) |n| : (next = n.next) {
                    if (spans == 0) break;
                    if (n.part != .row) continue;
                    last = n;
                    spans -= 1;
                }
                c.height = @max(c.height, last.y +| last.height -| r.y -| c.y);
            }
        }
    }

    /// What is placed in the border box of the block whose lines hold
    /// it - the children of `b`, that block or an inline box in it -:
    /// its atomic boxes moved with their lines, its floats each broken
    /// where it may.
    fn lined(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!void {
        var child = b.first;
        while (child) |c| : (child = c.next) {
            switch (c.kind) {
                .text, .line_break => continue,
                .@"inline" => {
                    try p.lined(c, oy, at, to, limit);
                    continue;
                },
                else => {},
            }
            if (c.out.floats()) {
                try p.float(c, oy, at, to, limit, to -| at);
            } else if (oy +| c.y >= at) {
                // What waits to be positioned statically moved with its
                // line (widows-orphans-023; since 1.69).
                p.move(c, to -| at);
            }
        }
    }

    /// A float `f` in a box whose border box is `oy` down: moved by
    /// `shift` with the flow where it is below the break, else, where it
    /// reaches past the column's end, broken where it may there - pushed
    /// whole to the next column where it may not, unless it is at the
    /// top of this one or the next could not hold it either -, as Chrome
    /// 158 breaks a float.
    fn float(p: *Pusher, f: *Box, oy: i32, at: i32, to: i32, limit: i32, shift: i32) Error!void {
        const fy = oy +| f.y;
        if (fy >= at) {
            f.y +|= shift;
            // One pushed to this column (`pushFloat`) put below where what
            // begins it is before the break's strut: laid out again that
            // much higher, the strut moving it to the column's top, so what
            // follows it there is beside it or below it as there (since
            // 1.69's review: lines after a forced break below such a float
            // were as far further down as the strut pushed them).
            if (f.pushed > 0 and fy > at and fy -| p.fresh == f.pushed and p.pushed != null) {
                f.pushed -|= fy -| at;
                p.pushed_any = true;
            }
            return;
        }
        if (fy +| f.height > at) p.bend();
        if (fy +| f.height <= limit) {
            // Its border box in the column but not its block-end margin:
            // pushed whole to the next column, as Chrome 158 pushes it
            // (since 1.61).
            if (fy +| f.height +| f.margin[bottom] > limit and fy > p.top and
                f.height +| f.margin[top] +| f.margin[bottom] <= limit -| p.top)
            {
                p.bend();
                try p.pushFloat(f, to -| fy);
            }
            return;
        }
        const whole = fy > p.top and f.height +| f.margin[top] +| f.margin[bottom] <= limit -| p.top;
        if (try p.cutIn(f, fy, limit)) |c| {
            // Broken above all it holds - its first line not in the
            // column -: pushed whole, as Blink breaks before it.
            if (whole and p.pushed != null and c.end <= fy +| f.border[top] +| f.padding[top]) {
                p.bend();
                return p.pushFloat(f, to -| fy);
            }
            _ = try p.box(f, fy, c.start, to, limit);
        } else if (whole) {
            try p.pushFloat(f, to -| fy);
        }
    }

    /// Whether a box side by side with others - an item, a cell -, its
    /// border box `cy` down, holds a break forced in this column, above
    /// `limit` (`forcedIn`): broken there though it fits the column, as
    /// Chrome 158 breaks it (since 1.61).
    fn forcesIn(p: *Pusher, c: *const Box, cy: i32, limit: i32) Error!bool {
        var list: List(Break) = .{};
        defer list.deinit(p.l.memory);
        try forcedIn(p.l, &list, c, cy, .{});
        const s = @max(cy, p.top);
        for (list.items()) |b| {
            if (b.start > s and b.end <= limit) return true;
        }
        return false;
    }

    /// Where a box side by side with others - an item, a cell, a float
    /// -, its border box `cy` down, breaks in a column ending at `limit`:
    /// at the break in it the furthest down that fits; null where none
    /// does.
    fn cutIn(p: *Pusher, c: *const Box, cy: i32, limit: i32) Error!?Cut {
        const u = under(.{}, c, cy);
        if (u.avoid or !breaksInside(c)) return null;
        var list: List(Break) = .{};
        defer list.deinit(p.l.memory);
        try collectIn(p.l, &list, c, cy, u);
        try sortStable(Break, p.l, list.items(), endsBefore);
        const all = list.items();
        openEnds(all);
        // A grid item's room below what it holds: broken at its top
        // where the column ends there, as its row is (`rowInside`).
        if (c.parent) |g| {
            if (box_mod.isGridContainer(g)) {
                for (all) |*b| {
                    if (b.slack > 0 and b.mark == .none) b.mark = .row;
                }
            }
        }
        const s = @max(cy, p.top);
        if (limit <= s) return null;
        return switch (nextCut(all, 0, s, cy +| c.height, limit -| s, false, &p.short)) {
            .cut => |x| if (x.cut.end > limit) null else x.cut,
            else => null,
        };
    }

    /// The rows of boxes side by side in `b` (`Lie.rows`), its border
    /// box `oy` down: those below the break moved down; in the one the
    /// break is in, each box broken where it may at the column's end -
    /// pushed whole where it may not -, the row as high as the highest
    /// of them then; a table row's cells as high as it.
    fn rows(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!Moved {
        var kids: List(*Box) = .{};
        defer kids.deinit(p.l.memory);
        try inFlowOf(p.l, b, &kids);
        const all = kids.items();
        const end_old = endIn(b, oy);
        var after = to -| at;
        var past: i32 = std.math.maxInt(i32);
        const grid = box_mod.isGridContainer(b);
        const line = flexLine(b);
        var held: List(Held) = .{};
        defer held.deinit(p.l.memory);
        var i: usize = 0;
        while (i < all.len) {
            const r = rowAt(b, all, i);
            i = r.end;
            const rt = oy +| r.top;
            const rb = oy +| r.bottom;
            const row = all[r.first..r.end];
            if (rt >= at) {
                const shift = if (rt >= past) after else to -| at;
                for (row) |c| c.y +|= shift;
                continue;
            }
            if (rb <= at) continue;
            // A row broken: what is pushed in it is its own (`dirty`).
            p.plain = false;
            const outermost = p.in_row == 0;
            p.in_row +|= 1;
            defer p.in_row -|= 1;
            held.clear();
            // The grid items stretched down their area to the row's end
            // (`stretchedDown`), the flex items down their line.
            var stretched: List(*Box) = .{};
            defer stretched.deinit(p.l.memory);
            if (grid or line) {
                for (row) |c| {
                    if (c.y +| c.height +| c.margin[bottom] >= r.bottom and stretchedDown(b, c)) try stretched.append(p.l.memory, c);
                }
            }
            // A grid's items in a row below the one the break is in - in
            // one run of boxes side by side with them for an item that
            // spans both -: where each began and ended (`below`).
            var was: List([2]i32) = .{};
            defer was.deinit(p.l.memory);
            if (grid) {
                for (row) |c| try was.append(p.l.memory, .{ c.y, c.y +| c.height });
            }
            for (row) |c| {
                if (grid and oy +| c.y >= at and c.y > r.top) continue;
                // A table row broken: what its cells hold at their tops,
                // as Chrome 158 aligns it (Blink's
                // `FinalizeTableCellLayout`; since 1.57).
                if (b.part == .row and c.part == .cell and c.cell.aligned > 0) {
                    changed(c);
                    flow.shiftContent(c, -c.cell.aligned);
                    c.cell.aligned = 0;
                }
                const cy = oy +| c.y;
                // A flex item below the column's end, by its margin or
                // aligned down its line: in the next column as it is -
                // at its top where it is above where that begins, past
                // what overflows the column (single-line-row-flex-
                // fragmentation-044) - (`rowInside`).
                if (line and cy >= limit) {
                    c.y +|= @max(0, to -| cy);
                    continue;
                }
                if (cy +| c.height <= limit and !try p.forcesIn(c, cy, limit)) continue;
                if (try p.cutIn(c, cy, limit)) |cut| {
                    const old = c.height;
                    const c_end = cy +| old -| c.border[bottom] -| c.padding[bottom];
                    const filled = grid and !heightGiven(c) and !c.style.columns.decoration_clone and heldEnd(c, cy) < c_end;
                    _ = try p.box(c, cy, cut.start, to, limit);
                    const ends = limit +| p.over;
                    if (filled) try held.append(p.l.memory, .{ .box = c, .grown = c.height, .height = old +| if (ends < c_end) @max(0, to -| ends) else 0 });
                } else if (cy > p.top) {
                    p.short = @min(p.short, @max(1, cy +| c.height -| limit));
                    // A grid's item with its margin above it, as its row.
                    c.y +|= to -| if (grid) oy +| rowTop(c, true) else cy;
                }
            }
            // A grid item stretched over its area past what it holds
            // keeps the height it was given, as Chrome 158 lays it out
            // at its area's: what it holds overflows it but where it
            // reaches past the rest of its row, which grows to hold it
            // (since 1.56).
            for (held.items()) |h| h.box.height = h.height;
            var reach: i32 = r.bottom;
            for (row) |c| reach = @max(reach, c.y +| c.height);
            for (held.items()) |h| {
                if (h.box.y +| h.grown > reach) h.box.height = @max(h.height, h.grown);
            }
            if (grid) try p.below(row, was.items(), oy, at, to, limit, r.top);
            var bottom_ = r.bottom;
            for (row) |c| bottom_ = @max(bottom_, rowBottom(c, line));
            if (b.part == .row) {
                for (row) |c| c.height = @max(c.height, bottom_ -| c.y);
            }
            // A grid item stretched down its area, to the row grown by
            // what is pushed in it, as Chrome 159 stretches it again
            // (since 1.62) - a flex item down its line (since 1.71).
            for (stretched.items()) |c| {
                if (bottom_ <= r.bottom) break;
                changed(c);
                c.height = @max(c.height, bottom_ -| c.y -| c.margin[bottom]);
            }
            after = bottom_ -| r.bottom;
            past = rb;
            if (outermost) {
                if (p.dirty != null) p.uniform = false;
                p.dirty = .{ .box = b, .oy = oy, .top = rt, .bottom = oy +| bottom_, .next = if (i < all.len) oy +| all[i].y +| after else null };
            }
        }
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = after };
    }

    /// A column of flex items in more lines than one (`multiLineColumn`),
    /// its border box `oy` down: each line broken as a flow of its own,
    /// as Chrome 159 breaks it - an item that reaches past the column's
    /// end broken where it may, else pushed whole to the next column, those
    /// after it in its line moved as far; the rest of the line below the
    /// break moved to the next column. Each line at the column's end, but
    /// one whose item the break is forced before, broken there (since
    /// 1.72). Since 1.75 as Chrome 159 lays out the next fragment: the
    /// first item after the break at its top, the gap and the room
    /// `justify-content` spread above it dropped; one pushed whole its
    /// margin cut off; one a break is forced before its margin kept; a
    /// break `break-before`/`break-after` avoid taken before the item
    /// above; a line but the first whose first item a break is forced
    /// before begun in the next column.
    fn lines(p: *Pusher, b: *Box, oy: i32, at: i32, to: i32, limit: i32) Error!Moved {
        const memory = p.l.memory;
        var kids: List(*Box) = .{};
        defer kids.deinit(memory);
        try inFlowOf(p.l, b, &kids);
        const all = kids.items();
        const end_old = endIn(b, oy);
        p.bend();
        p.plain = false;
        var after = to -| at;
        const done = memory.alloc(bool, all.len) orelse return error.OutOfMemory;
        defer memory.free(bool, done);
        @memset(done, false);
        var line: List(*Box) = .{};
        defer line.deinit(memory);
        // Its first item in the flow, in its first line.
        var first_kid: ?*Box = b.first;
        while (first_kid) |c| : (first_kid = c.next) {
            if (inFlow(c)) break;
        }
        for (all, 0..) |first, i| {
            if (done[i]) continue;
            // Its line: the items across it as far as it reaches.
            line.clear();
            var span = acrossOf(first);
            var grew = true;
            while (grew) {
                grew = false;
                for (all, 0..) |c, j| {
                    if (done[j]) continue;
                    const x = acrossOf(c);
                    if (x[0] >= span[1] or x[1] <= span[0]) {
                        // One no wider than nothing at the line's end edge is in the
                        // next line (multi-line-column-flex-fragmentation-051).
                        if (!(x[0] == x[1] and x[0] >= span[0] and (x[0] < span[1] or x[0] == span[0]))) continue;
                    }
                    done[j] = true;
                    span = .{ @min(span[0], x[0]), @max(span[1], x[1]) };
                    grew = true;
                }
            }
            for (all, 0..) |c, j| {
                if (j < i) continue;
                const x = acrossOf(c);
                if (x[0] >= span[0] and x[1] <= span[1] and !(x[0] == x[1] and x[0] == span[1] and span[0] != span[1])) try line.append(memory, c);
            }
            // Where it breaks: before an item the break is forced before
            // there, else at the column's end.
            var cut_at = limit;
            var forced_at: ?usize = null;
            // A line but the first whose first item a break is forced
            // before, below its margin: begun in the next column, the
            // margin kept, as Chrome 159 breaks it where it meets that item
            // first - not one with no margin above it, as at the line's
            // start (multi-line-column-flex-fragmentation-039, 029).
            const lead = line.items()[0];
            if ((first_kid == null or lead != first_kid.?) and lead.margin[top] > 0 and asksBefore(lead) == .forced) {
                const ft = oy +| forcedTop(lead);
                if (ft > p.top or (ft == p.top and oy +| b.border[top] +| b.padding[top] >= p.top)) forced_at = 0;
            }
            for (line.items(), 0..) |c, k| {
                if (k == 0 or forced_at == 0) continue;
                if (oy +| forcedTop(c) == at and asksAfter(line.items()[k - 1]).join(asksBefore(c)) == .forced) {
                    cut_at = at;
                    forced_at = k;
                }
            }
            // A break at the column's end between two items that
            // `break-after` and `break-before` avoid there - the one after
            // it pushed whole - taken before the last item above it that
            // one may break before, as Chrome 159 breaks a line - the
            // items as they are down it, in a `column-reverse` too
            // (multi-line-column-flex-fragmentation-018, 044).
            var push_from: ?usize = null;
            if (cut_at == limit) {
                const items = line.items();
                for (items, 0..) |c, j| {
                    if (oy +| rowBottom(c, true) <= limit) continue;
                    if (j == 0) break;
                    const whole = oy +| rowTop(c, true) >= limit or try p.cutIn(c, oy +| c.y, limit) == null;
                    if (!whole or asksAfter(items[j - 1]).join(asksBefore(c)) != .avoid) break;
                    var k = j - 1;
                    while (k > 0 and oy +| rowTop(items[k], true) > p.top) : (k -= 1) {
                        if (asksAfter(items[k - 1]).join(asksBefore(items[k])) == .avoid) continue;
                        push_from = k;
                        p.short = @min(p.short, @max(1, oy +| rowBottom(c, true) -| limit));
                        break;
                    }
                    break;
                }
            }
            var d = to -| cut_at;
            var moved = false;
            for (line.items(), 0..) |c, k| {
                // The item a break is forced before: its margin kept at
                // the next column's top, one below zero too, as Chrome 159
                // places it (multi-line-column-flex-fragmentation-032).
                if (forced_at == k and !moved) {
                    d = to -| (oy +| forcedTop(c));
                    p.move(c, d);
                    moved = true;
                    continue;
                }
                if (push_from == k) {
                    d = to -| (oy +| c.y);
                    p.move(c, d);
                    moved = true;
                    continue;
                }
                if (moved or oy +| rowTop(c, true) >= cut_at) {
                    // The first item after the break, the one before it
                    // ended above it: at the next column's top, the gap
                    // and the room `justify-content` spread above it past
                    // the break dropped, as Chrome 159 lays out the next
                    // fragment (multi-line-column-flex-fragmentation-055,
                    // 060); a margin it has kept.
                    if (!moved and k > 0 and oy +| rowBottom(line.items()[k - 1], true) <= cut_at) d = to -| (oy +| rowTop(c, true));
                    p.move(c, d);
                    moved = true;
                    continue;
                }
                const cy = oy +| c.y;
                if (cy +| c.height <= limit and !try p.forcesIn(c, cy, limit)) continue;
                if (try p.cutIn(c, cy, limit)) |cut| {
                    d = @max(d, try p.box(c, cy, cut.start, to, limit));
                    moved = true;
                } else if (cy > p.top) {
                    // Pushed whole to the next column: at its top, its
                    // margin cut off at the break; one that begins below
                    // the column's end by its margin there as far below
                    // the next one's top, as Chrome 159 breaks a line
                    // (multi-line-column-flex-fragmentation-016, 037).
                    if (cy < limit) p.short = @min(p.short, @max(1, cy +| c.height -| limit));
                    const s = to -| @min(cy, limit);
                    p.move(c, s);
                    d = @max(d, s);
                    moved = true;
                }
            }
            after = @max(after, d);
        }
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = after };
    }

    /// The items of a grid's `row` of boxes side by side (`rows`) that
    /// begin below the break - in a grid row below the one it is in, an
    /// item spanning both - each moved down as far as the items that
    /// ended above it, where they `were`, grew, then broken where it may
    /// at the column's end or pushed to the next column as any other, as
    /// Chrome 159 places them; an item stretched over the rows it spans
    /// stretched again to them (`rows`; since 1.63).
    fn below(p: *Pusher, row: []const *Box, were: []const [2]i32, oy: i32, at: i32, to: i32, limit: i32, top_: i32) Error!void {
        for (row, were, 0..) |c, w, k| {
            if (!(oy +| w[0] >= at and w[0] > top_)) continue;
            var shift: i32 = 0;
            for (row, were, 0..) |x, xw, j| {
                if (j == k or xw[1] > w[0]) continue;
                shift = @max(shift, (x.y +| x.height) -| xw[1]);
            }
            if (shift <= 0) continue;
            changed(c);
            c.y +|= shift;
            const cy = oy +| c.y;
            if (cy >= limit or cy +| c.height <= limit) continue;
            if (try p.cutIn(c, cy, limit)) |cut| {
                _ = try p.box(c, cy, cut.start, to, limit);
            } else if (cy > p.top) {
                c.y +|= to -| cy;
            }
        }
    }
};

/// A table's grid (`Box.grid`) as a push at `at` down the table box
/// left its rows: where each is down it and how high, and the line
/// between two rows the break is on parted - its collapsed borders
/// painted along them, each piece of it alone (`paint.zig`; since
/// 1.57).
fn regrid(l: *Layout, t: *Box, at: i32) Error!void {
    const g = t.grid orelse return;
    const n = g.rows;
    if (g.row_box.len != n or g.row_y.len != n or g.row_height.len != n) return;
    for (g.row_box, g.row_y, g.row_height) |found, *y, *h| {
        const row = found orelse continue;
        const group_y = if (row.parent) |group| (if (group != t) group.y else 0) else 0;
        y.* = group_y +| row.y;
        h.* = row.height;
    }
    var r: u32 = 1;
    while (r < n) : (r += 1) {
        if (g.row_y[r - 1] +| g.row_height[r - 1] > at or g.row_y[r] < at) continue;
        if (g.parted.len != n) {
            g.parted = l.pool.alloc(box_mod.Parted, n) orelse return error.OutOfMemory;
            @memset(g.parted, .no);
        }
        g.parted[r] = if (spannedAcross(g, r)) .spanned else .yes;
    }
}

/// Whether a cell in a row above line `r` of the grid `g` spans rows
/// below it.
fn spannedAcross(g: *const box_mod.Grid, r: u32) bool {
    for (g.row_box[0..r]) |found| {
        const row = found orelse continue;
        var cell = row.first;
        while (cell) |c| : (cell = c.next) {
            if (c.part == .cell and c.cell.rows > 1 and c.cell.row +| c.cell.rows > r) return true;
        }
    }
    return false;
}

/// A box the flow is broken in, or what it holds moved: its last layout
/// (`Box.laid`) not given again - its lines and what it holds are no
/// longer as that left them, and laid out again within what it was, a
/// flex item would come out with its lines pushed down twice and its
/// height as before the first push (html.library 1.56's review).
fn changed(b: *Box) void {
    if (b.laid) |was| was.valid = false;
}

/// Where what `b`, its border box `oy` down, holds in its flow ends
/// down the container: its last box's bottom - with its margin where
/// that does not go through `b` -, floats too in a flow root; its
/// content box's top where it holds none.
fn endIn(b: *const Box, oy: i32) i32 {
    return reachIn(b, oy, true);
}

/// Where what `b` holds ends (`endIn`), with the margins it holds below
/// its boxes or without them.
fn reachIn(b: *const Box, oy: i32, margins: bool) i32 {
    var end = oy +| b.border[top] +| b.padding[top];
    const holds_margin = b.border[bottom] +| b.padding[bottom] > 0 or b.flags.flow_root or b.part != .none;
    var child = b.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.flags.clamped or c.flags.legend) continue;
        if (c.out.absolutely()) continue;
        if (c.out.floats() and !b.flags.flow_root) continue;
        const m = if (margins and (holds_margin or c.out.floats())) c.margin[bottom] else 0;
        // Past a spanner, what is before it is not (since 1.70): a
        // margin there is truncated at the end of its column set.
        if (c.flags.spanner) {
            end = oy +| c.y +| c.height +| m;
            continue;
        }
        end = @max(end, oy +| c.y +| c.height +| m);
    }
    return end;
}
