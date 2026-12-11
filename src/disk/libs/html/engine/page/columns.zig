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
const flex = @import("flex.zig");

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
};

/// A break taken.
const Cut = struct { end: i32, start: i32 };

/// What the breaks inside a box are under: whether a box around it, or
/// it, avoids a break in it, and the room the boxes around it that
/// clone their decorations want below one (`Break.reserve`).
const Under = struct { avoid: bool = false, reserve: i32 = 0, within: i32 = std.math.maxInt(i32) };

/// What the breaks inside `c`, its border box `cy` down the container's,
/// are under, inside a box whose are `u`.
fn under(u: Under, c: *const Box, cy: i32) Under {
    var v = u;
    if (avoidsInside(c.style.columns.break_inside)) v.avoid = true;
    if (c.style.columns.decoration_clone) {
        v.reserve +|= c.border[bottom] +| c.padding[bottom];
        v.within = @min(v.within, cy +| c.height);
    }
    return v;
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
    var floors: List(i32) = .{};
    defer floors.deinit(l.memory);
    const floats_mark = l.bfc.mark();
    const waiting_mark = l.waiting.len;
    const clamp_was = l.webkit_clamp;
    var tries: u32 = 0;
    while (true) : (tries += 1) {
        var again = false;
        const made = try layOnce(l, box, inner, known, most, &floors, if (tries < most_tries) &again else null);
        if (!again) return made;
        l.bfc.reset(floats_mark);
        l.waiting.len = waiting_mark;
        l.webkit_clamp = clamp_was;
    }
}

/// How often a multi-column container is laid out again at most for a
/// set that came out in too many columns (`layout`).
const most_tries = 8;

/// The container laid out once (`layout`): its sets balanced no lower
/// than `floors` has them, by their order; `again` set where one comes
/// out in more columns than it has, its floor raised.
fn layOnce(l: *Layout, box: *Box, inner: flow.Containing, known: ?i32, most: ?i32, floors: *List(i32), again: ?*bool) Error!Made {
    box.multicol = null;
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
    var flow_end = y0 +| laid.height;
    // Where what it holds ends, the margins at its end left out.
    var held_end = flow_end -| laid.trailing;
    if (l.bfc.lowest()) |low| {
        flow_end = @max(flow_end, low);
        held_end = @max(held_end, low);
    }
    // What overflows the blocks in it is in the columns too.
    const lowest = lowestIn(box, 0);
    flow_end = @max(flow_end, lowest);
    held_end = @max(held_end, lowest);
    if (laid.empty and flow_end <= y0) return .{};

    // Where it may break, as it is laid out first: what its column sets
    // are balanced by.
    var breaks: List(Break) = .{};
    defer breaks.deinit(l.memory);
    _ = try gather(l, &breaks, box);
    var spanners: List(*Box) = .{};
    defer spanners.deinit(l.memory);
    try spannersIn(l, &spanners, box);

    var pieces: List(box_mod.Piece) = .{};
    defer pieces.deinit(l.memory);
    var rules: List(box_mod.Rule) = .{};
    defer rules.deinit(l.memory);
    var gaps: List(box_mod.Gap) = .{};
    defer gaps.deinit(l.memory);
    var set = Set{
        .l = l,
        .box = box,
        .pieces = &pieces,
        .rules = &rules,
        .gaps = &gaps,
        .breaks = breaks.items(),
        .shape = shape,
        .x0 = x0,
        .room = room,
        .rtl = st.text.direction == .rtl,
        .flow_end = flow_end,
        .trail = flow_end -| held_end,
        .floors = floors,
        .again = again,
    };
    // Column set by column set, a spanner between two.
    var from = y0;
    var shown = y0;
    // Where the last set begins, and whether it is filled to the height
    // given.
    var last_shown = shown;
    var last_given = false;
    var next: usize = 0;
    while (true) {
        const spanner: ?*Box = if (next < spanners.len) spanners.items()[next] else null;
        const to = set.endOf(spanner);
        const left_room: ?i32 = if (known) |k| @max(0, y0 +| k -| shown) else if (most) |m| @max(0, y0 +| m -| shown) else null;
        // Filled where the height or the most it may be is given: as
        // high as the columns' content then where only the most is.
        const fill: Fill = if (spanner != null or st.columns.fill != .auto or left_room == null) .balance else if (known != null) .given else .most;
        // The last row reaches to the content box's end where its height
        // is given: its rules do (Multi-column Layout 1's 4.2).
        const stretch = spanner == null and known != null;
        last_shown = shown;
        last_given = fill == .given;
        shown +|= try set.lay(from, @max(from, to), spanner, shown, left_room, fill, stretch);
        set.index +|= 1;
        const sp = spanner orelse break;
        // Where the set's struts have pushed it.
        const sp_top = @max(from, downIn(box, sp) -| sp.margin[top]);
        const sp_bottom = @max(sp_top, downIn(box, sp) +| sp.height +| sp.margin[bottom]);
        try pieces.append(l.memory, .{ .top = sp_top, .bottom = sp_bottom, .dx = 0, .dy = shown -| sp_top, .left = x0, .width = room });
        shown +|= sp_bottom -| sp_top;
        from = sp_bottom;
        next +|= 1;
    }

    const kept = l.pool.create(box_mod.Multicol) orelse return error.OutOfMemory;
    kept.* = .{};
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
    kept.overflows = set.overflows;
    box.multicol = kept;
    // Its last line's baseline where it is shown.
    if (box.last_baseline) |b| box.last_baseline = b +| box_mod.shiftOf(kept, 0, b)[1];
    const held = if (last_given) last_shown +| set.used -| y0 else shown -| y0;
    return .{ .height = shown -| y0, .empty = false, .held = held };
}

/// The places the flow of a multi-column container `box` may break, as
/// it is laid out now, sorted by where they end: its own (`collect`) -
/// those in what overflows a box where no box the flow is not broken in
/// is (`Seen.spill`) -, and where the floats in it may break - those
/// the flow beside them does not cover (`floatsIn`).
fn gather(l: *Layout, list: *List(Break), box: *const Box) Error!bool {
    var seen: Seen = .{};
    defer seen.deinit(l);
    try collect(l, list, box, 0, .{}, &seen);
    // What overflows a box, where no box in the flow it overflows into
    // is that may not break there (since 1.56).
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
    var floats: List(Floated) = .{};
    defer floats.deinit(l.memory);
    try floatsIn(l, &floats, box, 0, .{});
    const stretches = try joinStretches(l, seen.covered.items());
    for (floats.items()) |f| {
        if (f.from >= f.end) continue;
        try uncovered(l, list, stretches, f.from, f.end);
    }
    try sortStable(Break, l, list.items(), endsBefore);
    const all = list.items();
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
    // Whether the flow is one of blocks and lines alone: nothing floated
    // in it, nothing overflowing a box.
    if (seen.spill.len > 0 or floats.len > 0) return false;
    for (all) |b| {
        if (b.reach > b.end) return false;
    }
    return true;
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
        if (breakable(c)) low = @max(low, lowestIn(c, oy +| c.y));
    }
    return low;
}

/// A float in a multi-column container's flow: from where down the
/// container's border box it may break (`from`) to where its border box
/// ends (`end`; `from` there where it may not break).
const Floated = struct { from: i32, end: i32 };

/// The floats in the flow of `box`, its border box `oy` down the
/// container's: in it, in the blocks in it not monolithic, in the items
/// of the boxes in it that lay theirs side by side, and in the inline
/// boxes of its lines - placed in the block's border box. `u` what the
/// breaks in `box` are under.
fn floatsIn(l: *Layout, list: *List(Floated), box: *const Box, oy: i32, u: Under) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            .@"inline" => {
                try floatsIn(l, list, c, oy, u);
                continue;
            },
            else => {},
        }
        if (c.out.floats()) {
            const cy = oy +| c.y;
            const end = cy +| c.height;
            const from = if (u.avoid) end else try firstBreakOf(l, c, cy, under(u, c, cy));
            try list.append(l.memory, .{ .from = from, .end = end });
            continue;
        }
        if (breakable(c)) try floatsIn(l, list, c, oy +| c.y, under(u, c, oy +| c.y));
    }
}

/// The spanners in the flow of `box`, in its order: its children's,
/// and those of the blocks in it that begin no formatting context.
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

/// The column sets of a container, laid out one after another.
const Set = struct {
    l: *Layout,
    box: *Box,
    pieces: *List(box_mod.Piece),
    rules: *List(box_mod.Rule),
    gaps: *List(box_mod.Gap),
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
    /// Whether a column is higher than the columns are: what cannot
    /// break in it is shown past it (`box.Multicol.overflows`).
    overflows: bool = false,
    /// The least height each set is balanced at, by their order, the
    /// set laid out now `index`; where it comes out in more columns
    /// than it has, its floor raised and `again` set (`layout`).
    floors: *List(i32),
    index: usize = 0,
    again: ?*bool = null,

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
    /// the columns (since 1.57).
    fn endsOf(s: *const Set, spanner: ?*Box) [2]i32 {
        if (spanner) |sp| {
            const at = downIn(s.box, sp) -| sp.margin[top];
            return .{ at, at };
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
    fn lay(s: *Set, from: i32, to_in: i32, spanner: ?*Box, shown: i32, left_room: ?i32, fill: Fill, stretch: bool) Error!i32 {
        s.used = 0;
        if (to_in <= from) return 0;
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
            h = try balance(own, os, oe, fit -| s.shift, s.shape.count);
            if (s.index < s.floors.len) h = @max(h, s.floors.items()[s.index]);
            if (left_room) |r| h = @min(h, r);
        }
        h = @max(h, 1);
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
        while (columns_left > 0) : (columns_left -= 1) {
            if (fresh) {
                breaks.clear();
                simple = try gather(l, &breaks, s.box);
                lift = 0;
                first = 0;
            }
            const all = breaks.items();
            const ot = t -| lift;
            const oto = to -| lift;
            while (first < all.len and all[first].end +| all[first].slack <= ot) first += 1;
            const mine = all[first..endingBefore(all, first, oto)];
            const at = switch (nextCut(mine, 0, ot, fit -| lift, h, false, &short)) {
                .cut => |x| x.cut,
                else => break,
            };
            const c = Cut{ .end = at.end +| lift, .start = at.start +| lift };
            if (check_lifted and !fresh) try s.checkLifted(t, to, fit, h, c, spanner);
            used = @max(used, @min(h, c.end -| t));
            const next = @max(t +| h, c.end);
            var pusher = Pusher{ .l = l, .top = t, .over = next -| (t +| h), .gaps = s.gaps };
            const moved = try pusher.inside(s.box, 0, c.start, next, t +| h);
            short = @min(short, pusher.short);
            s.shift +|= moved.after;
            try s.column(k_col, t, next, next, shown, h);
            t = next;
            k_col +|= 1;
            const pushed = next -| c.start;
            if (simple and pusher.plain and moved.after == pushed and c.start >= c.end) {
                lift +|= pushed;
                to = @max(t, to +| pushed);
                fit = @max(t, fit +| pushed);
                fresh = false;
            } else {
                const ends = s.endsOf(spanner);
                to = @max(t, ends[0]);
                fit = @max(t, ends[1]);
                fresh = true;
            }
        }
        try s.column(k_col, t, to, fit, shown, h);
        used = @max(used, @min(h, to -| t));
        s.used = used;
        // Balanced, but in more columns than it has: to be laid out again
        // as much higher as a column lacked the least.
        if (fill == .balance and short != std.math.maxInt(i32) and (left_room == null or h < left_room.?)) {
            if (s.again) |again| {
                const goal: u32 = @max(s.shape.count, cutsOf(own, os, oe, oe -| os, null));
                if (k_col +| 1 > goal) {
                    while (s.floors.len <= s.index) try s.floors.append(l.memory, 0);
                    s.floors.items()[s.index] = h +| @max(1, short);
                    again.* = true;
                }
            }
        }
        if (fill == .most) h = @max(1, used);
        // The rules between two columns.
        const st = s.box.style.columns;
        if (st.rule_style != .none and st.rule_style != .hidden and st.rule_width > 0) {
            const w = seam.fromPx(st.rule_width);
            const rule_h = if (stretch and left_room != null) @max(h, left_room.?) else h;
            var k: u32 = 0;
            while (k < k_col) : (k +|= 1) {
                const middle = s.columnLeft(k) +| if (s.rtl) -@divTrunc(s.shape.gap, 2) else s.shape.width +| @divTrunc(s.shape.gap, 2);
                try s.rules.append(l.memory, .{ .x = middle -| @divTrunc(w, 2), .y = shown, .width = w, .height = rule_h });
            }
        }
        return h;
    }

    /// That the breaks lifted (`lay`) cut the column from `t` the flow
    /// ending at `to` at `c`, as they would gathered again, and end it
    /// where it ends then - in a build that checks it (`check_lifted`).
    fn checkLifted(s: *Set, t: i32, to: i32, fit: i32, h: i32, c: Cut, spanner: ?*Box) Error!void {
        var again: List(Break) = .{};
        defer again.deinit(s.l.memory);
        _ = try gather(s.l, &again, s.box);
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
fn balance(breaks: []const Break, from: i32, to: i32, fit: i32, count: u32) Error!i32 {
    const total = to -| from;
    if (total <= 0) return 0;
    const held = @min(total, fit -| from);
    const forced = cutsOf(breaks, from, fit, held, null);
    const goal: u32 = @max(count, forced);
    var h = @max(sharedOf(breaks, from, to, goal), tallestOf(breaks, from, fit));
    var pass: u32 = 0;
    while (pass < most_passes and h < held) : (pass +|= 1) {
        var short: i32 = std.math.maxInt(i32);
        if (cutsOf(breaks, from, fit, h, &short) <= goal) return h;
        if (short == std.math.maxInt(i32)) break;
        h +|= @max(1, short);
    }
    if (h >= held) return @min(h, total);
    // Where it has not yet: the least height it fits at from there.
    var lo = h;
    var hi = held;
    while (lo < hi) {
        const mid = lo +| @divTrunc(hi -| lo, 2);
        if (cutsOf(breaks, from, fit, mid, null) <= goal) hi = mid else lo = mid +| 1;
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
fn tallestOf(breaks: []const Break, from: i32, to: i32) i32 {
    var most: i32 = 0;
    var start = from;
    for (breaks) |b| {
        if (b.avoid) continue;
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
fn cutsOf(breaks: []const Break, from: i32, to: i32, h: i32, short: ?*i32) u32 {
    const never = std.math.maxInt(u32);
    var s = from;
    var n: u32 = 1;
    var i: usize = 0;
    while (true) {
        switch (nextCut(breaks, i, s, to, h, true, short)) {
            .fits => return n,
            .never => return never,
            .cut => |c| {
                s = c.cut.start;
                i = c.i;
                n +|= 1;
                if (n >= never -| 1) return never;
            },
        }
    }
}

/// What the next column of a flow holds (`nextCut`): all that is left,
/// or so much as fits it, the next column beginning at a break - the
/// breaks from `i` on still to be looked at -, or, as the columns are
/// balanced, nothing it may be cut at.
const Next = union(enum) { fits, never, cut: struct { cut: Cut, i: usize } };

/// Where a column `h` high from `s` down a flow that ends at `to` ends,
/// the breaks from `i` on of those sorted by where they end: at the
/// break the furthest down that is forced or fits it - not one avoided
/// where another does, nor a last resort (`Break.last`) where another
/// does, one a box that clones its decorations keeps room below where
/// it is (`Break.reserve`) -, past it where none fits. Where `strict` -
/// as the columns are balanced - a column a monolithic box overflows
/// does not fit, and no break avoided nor last resort is taken; `short`
/// the least the column lacks to hold what it breaks.
fn nextCut(breaks: []const Break, from_i: usize, s: i32, to: i32, h: i32, strict: bool, short: ?*i32) Next {
    var i = from_i;
    while (i < breaks.len and breaks[i].end +| breaks[i].slack <= s) i +|= 1;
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
    // The end of the room the column ends in.
    var inside: ?i32 = null;
    var j = i;
    while (j < breaks.len) : (j +|= 1) {
        const b = breaks[j];
        // Where the column ends for it: above the block-end borders and
        // paddings of the boxes around it that clone theirs.
        const lim = if (s +| h >= b.within) s +| h else s +| h -| b.reserve;
        if (b.slack > 0) {
            // Inside the room only: at its edges the breaks before
            // and after it are, with what they avoid.
            if (b.end +| b.slack <= s) continue;
            const room_end = b.end +| b.slack;
            if (b.end < lim and (lim < room_end or (b.open_end and lim == room_end))) {
                inside = room_end;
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
        const at = if (b.slack > 0) lim else b.end;
        if (b.last) {
            if (!strict) last = j;
        } else if (!b.avoid) {
            if (best == null or at >= best_at) {
                best = j;
                best_at = at;
            }
        } else if (!strict and (avoided == null or at >= avoided_at)) {
            avoided = j;
            avoided_at = at;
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
    else if (avoided) |a|
        a
    else if (last) |a|
        a
    else if (over) |o|
        (if (strict) return .never else o)
    else
        return if (strict) .never else .fits;
    const b = breaks[take];
    var cut = Cut{ .end = b.end, .start = b.start };
    if (b.slack > 0) {
        const at = if (take == best) best_at else if (take == avoided) avoided_at else b.end;
        cut = .{ .end = at, .start = at };
    }
    // A block's room may hold a break again further down.
    return .{ .cut = .{ .cut = cut, .i = if (b.slack > 0) take else take +| 1 } };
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
            .column, .column_reverse => .stack,
        };
    }
    return .flow;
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

/// The row of `items` that begins with the one at `first`: it and those
/// after it that begin above where the row reaches.
fn rowAt(items: []const *Box, first: usize) Row {
    const a = items[first];
    var r = Row{ .first = first, .end = first +| 1, .top = a.y, .bottom = a.y +| a.height };
    while (r.end < items.len and items[r.end].y < r.bottom) : (r.end +|= 1) {
        const c = items[r.end];
        r.bottom = @max(r.bottom, c.y +| c.height);
    }
    return r;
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
        const c = box.style.columns;
        // A table cell's content aligned down it: the room aligning
        // leaves above its first line no room to break in, as Chrome 158
        // breaks no row there (since 1.57).
        const aligned = if (box.part == .cell) box.cell.aligned else 0;
        var prev: ?box_mod.Line = null;
        var index: u32 = 0;
        for (shown) |ln| {
            if (ln.height <= 0) continue;
            if (seen) |sn| try sn.covered.append(l.memory, .{ cy +| ln.top, cy +| ln.top +| ln.height });
            // Above a line floats push down, room the break may be
            // anywhere in, as Chrome 158 breaks it (since 1.56).
            const above = if (prev) |p| cy +| p.top +| p.height else cy +| aligned;
            const avoid = u.avoid or (prev != null and (index < c.orphans or real -| index < c.widows));
            if (cy +| ln.top > above) try list.append(l.memory, .{ .end = above, .start = above, .slack = cy +| ln.top -| above, .avoid = avoid, .reserve = u.reserve, .within = u.within });
            if (prev) |p| try list.append(l.memory, .{
                .end = cy +| p.top +| p.height,
                .start = cy +| ln.top,
                .avoid = avoid,
                .reserve = u.reserve,
                .within = u.within,
            });
            prev = ln;
            index +|= 1;
        }
        // Its room below its last line, or all of it where its lines
        // take no height.
        if (!box.flags.multicol) {
            try roomOf(l, list, box, oy, if (prev) |p| cy +| p.top +| p.height else begins, u);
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
            const r = rowAt(all, i);
            // A grid's room above its first row - where its items are
            // aligned down their area -, a break anywhere in it.
            if (prev == null and box_mod.isGridContainer(box) and oy +| r.top > begins) {
                try list.append(l.memory, .{ .end = begins, .start = begins, .avoid = u.avoid, .slack = oy +| r.top -| begins, .reserve = u.reserve, .within = u.within });
            }
            if (prev) |p| {
                var forced = false;
                var avoid = u.avoid;
                for (all[p.first..p.end]) |a| {
                    forced = forced or forces(a.style.columns.break_after);
                    avoid = avoid or avoids(a.style.columns.break_after);
                }
                for (all[r.first..r.end]) |c| {
                    forced = forced or forces(c.style.columns.break_before);
                    avoid = avoid or avoids(c.style.columns.break_before);
                }
                var reach = oy +| p.bottom;
                for (all[p.first..p.end]) |a| {
                    if (breakable(a)) reach = @max(reach, lowestIn(a, oy +| a.y));
                }
                try list.append(l.memory, .{ .end = oy +| p.bottom, .start = oy +| r.top, .forced = forced, .avoid = avoid, .reserve = u.reserve, .within = u.within, .reach = reach });
            }
            // Inside it, below where each of its boxes may break first:
            // in a grid, before an item that begins below the row's top
            // - one spanning rows is beside it -, pushed whole then, as
            // Chrome 158 breaks it (since 1.56).
            const grid = box_mod.isGridContainer(box);
            var lo = oy +| r.top;
            for (all[r.first..r.end]) |c| {
                const cy = oy +| c.y;
                var first = if (grid and c.y > r.top and !u.avoid) cy else if (u.avoid) cy +| c.height else try firstBreakOf(l, c, cy, under(u, c, cy));
                // A table cell's content where the row breaks at its top,
                // not aligned down it (`Pusher.rows`; since 1.57).
                if (box.part == .row and c.part == .cell and c.cell.aligned > 0 and first < cy +| c.height) first = @max(cy, first -| c.cell.aligned);
                lo = @max(lo, first);
            }
            if (seen) |sn| try sn.covered.append(l.memory, .{ oy +| r.top, @min(lo, oy +| r.bottom) });
            // In a table row, its cells as high as it, a break in a
            // cell's block-end padding and border - or right before them
            // - a last resort, as Blink has it (`FinishFragmentation`),
            // the row pushed whole where another break is (since 1.57).
            var whole = oy +| r.bottom;
            if (box.part == .row) {
                for (all[r.first..r.end]) |c| whole = @min(whole, oy +| c.y +| c.height -| c.border[bottom] -| c.padding[bottom]);
            }
            if (lo < whole) try list.append(l.memory, .{ .end = lo, .start = lo, .slack = whole -| lo, .avoid = u.avoid, .reserve = u.reserve, .within = u.within });
            const resort = @max(lo, whole);
            if (resort < oy +| r.bottom) try list.append(l.memory, .{ .end = resort, .start = resort, .avoid = u.avoid, .reserve = u.reserve, .within = u.within, .last = true });
            end = @max(end, oy +| r.bottom);
            prev = r;
            i = r.end;
        }
    } else {
        var prev: ?*const Box = null;
        for (all) |c| {
            end = @max(end, oy +| c.y +| c.height);
            if (c.flags.spanner) {
                prev = null;
                continue;
            }
            if (prev) |a| {
                const forced = forcesAfter(a) or forcesBefore(c);
                try list.append(l.memory, .{
                    .end = oy +| a.y +| a.height,
                    .start = oy +| c.y -| if (forced) c.margin[top] else 0,
                    .forced = forced,
                    .avoid = u.avoid or avoids(a.style.columns.break_after) or avoids(c.style.columns.break_before),
                    .reserve = u.reserve,
                    .within = u.within,
                    .reach = if (a.part == .row) try rowReach(l, a, oy +| a.y) else if (breakable(a)) lowestIn(a, oy +| a.y) else std.math.minInt(i32),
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
                // What overflows the box, past its end, apart: the flow
                // goes on below it there. The multi-column container's
                // own end is not yet known.
                if (seen) |sn| {
                    if (!box.flags.multicol) try spillOver(l, list, first, oy +| box.height, &sn.spill);
                }
            } else if (seen) |sn| {
                try sn.covered.append(l.memory, .{ cy, cy +| c.height });
                try sn.blocked.append(l.memory, .{ cy, cy +| c.height });
            }
            prev = c;
        }
    }
    // The multi-column container's own height is not yet known.
    if (box.flags.multicol) return;
    try roomOf(l, list, box, oy, end, u);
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
    if (content_end > end) try list.append(l.memory, .{ .end = end, .start = end, .avoid = u.avoid, .slack = content_end -| end, .reserve = u.reserve, .within = u.within });
    if (after > 0 and !box.style.columns.decoration_clone) try list.append(l.memory, .{ .end = content_end, .start = content_end, .avoid = u.avoid, .reserve = u.reserve, .within = u.within, .last = true });
}

/// Where a box `c` - an item, a cell, a float -, its border box `cy`
/// down the container's, may break first, down the container's border
/// box: its bottom where it may not, or where what it holds may not
/// break before (since 1.56).
fn firstBreakOf(l: *Layout, c: *const Box, cy: i32, u: Under) Error!i32 {
    const end = cy +| c.height;
    if (u.avoid or !breaksInside(c)) return end;
    var list: List(Break) = .{};
    defer list.deinit(l.memory);
    try collect(l, &list, c, cy, u, null);
    var first = end;
    for (list.items()) |b| {
        if (!b.avoid) first = @min(first, b.end);
    }
    return first;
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
    if (f.replaced or f.scrolls or f.skipped or f.multicol or f.spanner or f.clamps or f.legend) return false;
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
    // A column of flex items in more lines than one: not yet.
    if (box_mod.isFlexContainer(c) and lieOf(c) == .stack and c.style.layout.flex_wrap != .nowrap) return false;
    return box_mod.containOf(c) & css.CSSCN_SIZE == 0;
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

/// A break forced before a box: by its own `break-before`, or its first
/// child's in the flow (CSS Fragmentation 3's 3.1) - any of a row's of
/// boxes side by side, the first row's, as Chrome 158 has a flex
/// container's and a grid's (since 1.56).
fn forcesBefore(c: *const Box) bool {
    if (forces(c.style.columns.break_before)) return true;
    if (!breakable(c) or c.lines != null) return false;
    if (lieOf(c) == .flow) {
        var child = c.first;
        while (child) |g| : (child = g.next) {
            if (inFlow(g)) return forcesBefore(g);
        }
        return false;
    }
    const r = edgeRow(c, true) orelse return false;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (inFlow(g) and g.y < r[1] and forcesBefore(g)) return true;
    }
    return false;
}

/// A break forced after a box: by its own `break-after`, or its last
/// child's in the flow - any of the last row's.
fn forcesAfter(c: *const Box) bool {
    if (forces(c.style.columns.break_after)) return true;
    if (!breakable(c) or c.lines != null) return false;
    if (lieOf(c) == .flow) {
        var last: ?*const Box = null;
        var child = c.first;
        while (child) |g| : (child = g.next) {
            if (inFlow(g)) last = g;
        }
        return if (last) |g| forcesAfter(g) else false;
    }
    const r = edgeRow(c, false) orelse return false;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (inFlow(g) and g.y +| g.height > r[0] and forcesAfter(g)) return true;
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

/// How high a box's style makes it whatever it holds: its `height` a
/// length - not one of a table's parts, whose rows make theirs.
fn heightGiven(b: *const Box) bool {
    if (b.part != .none) return false;
    const hgt = b.style.box.height;
    if (hgt.kind != .length_percentage) return false;
    if (hgt.value.kind == .length) return true;
    // A percentage of a height that is known.
    const p = b.parent orelse return false;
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
    const m = b.style.box.max_height;
    if (m.kind != .length_percentage or m.value.kind != .length) return null;
    const v = seam.fromPx(m.value.px);
    return if (b.style.box.box_sizing == .border_box) v else v +| b.border[top] +| b.padding[top] +| b.border[bottom] +| b.padding[bottom];
}

/// What pushing what is in a box down did (`Pusher.inside`): where its
/// content ended down the container before and after, and how far what
/// follows the break in it was moved.
const Moved = struct { end_old: i32, end_new: i32, after: i32 };

/// A grid item stretched past what it holds, broken (`Pusher.rows`):
/// its height kept and as what it holds grew it.
const Held = struct { box: *Box, height: i32, grown: i32 };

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
    /// Whether all that is at and after the break was moved by as much,
    /// what it breaks grown by that - nothing side by side broken, no
    /// room nor height given taking the push (`Set.lay`).
    plain: bool = true,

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
        const old = b.height;
        const after = b.border[bottom] +| b.padding[bottom];
        const content_end = oy +| old -| after;
        if (at >= content_end) {
            p.plain = false;
            b.height = @max(old, to -| oy +| after);
            if (b.height > old) try p.gaps.append(p.l.memory, .{ .box = b, .top = content_end, .bottom = content_end +| (b.height -| old) });
            return b.height -| old;
        }
        const clone = b.style.columns.decoration_clone;
        // A break in the margin below what it holds - its last box's,
        // an item's -: the rest of it cut off at the break, what is
        // below it moved to the next column's top, as Chrome 158
        // truncates a margin at a break (CSS Fragmentation 3's 5.2).
        if (!clone and !heightGiven(b) and b.part == .none) {
            const margin_end = endIn(b, oy);
            if (at >= reachIn(b, oy, false) and at < margin_end) {
                p.plain = false;
                b.height = old +| to -| margin_end;
                return b.height -| old;
            }
        }
        const before = b.border[top] +| b.padding[top];
        const outer_decor = p.decor;
        if (clone) p.plain = false;
        if (clone) p.decor = .{ limit -| after, to +| before };
        const m = try p.inside(b, oy, at, if (clone) to +| before else to, if (clone) limit -| after else limit);
        p.decor = outer_decor;
        var new = old;
        if (heightGiven(b) or rowsGiven(b) or m.end_old > content_end) {
            p.plain = false;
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
        if (new -| old != to -| at) p.plain = false;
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
            try p.lined(b, oy, at, to, limit);
            return m;
        }
        if (lieOf(b) == .rows) {
            p.plain = false;
            return p.rows(b, oy, at, to, limit);
        }
        // The box in the flow the break is inside, broken.
        var straddler: ?*Box = null;
        var child = b.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or c.out != .none or c.flags.clamped) continue;
            const cy = oy +| c.y;
            if (cy < at and cy +| c.height > at and breakable(c)) {
                straddler = c;
                break;
            }
        }
        const end_old = endIn(b, oy);
        var after = to -| at;
        var past: i32 = std.math.maxInt(i32);
        if (straddler) |s| {
            const sy = oy +| s.y;
            past = sy +| s.height;
            after = try p.box(s, sy, at, to, limit);
        }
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
            if (c == straddler) continue;
            const cy = oy +| c.y;
            // One the break is in that is not broken: left as it is.
            if (cy < at and cy +| c.height > at) p.plain = false;
            const shift = if (cy >= past) after else to -| at;
            if (c.out.floats()) {
                try p.float(c, oy, at, to, limit, shift);
            } else if (cy >= at) {
                c.y +|= shift;
            }
        }
        if (b.part == .row_group or b.part == .table) try p.spanning(b, oy, at, to, limit);
        if (b.part == .table) try regrid(p.l, b, at -| oy);
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = after };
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
                p.plain = false;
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
                c.y +|= to -| at;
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
            return;
        }
        if (fy +| f.height > at) p.plain = false;
        if (fy +| f.height <= limit) return;
        if (try p.cutIn(f, fy, limit)) |c| {
            _ = try p.box(f, fy, c.start, to, limit);
        } else if (fy > p.top and f.height +| f.margin[top] +| f.margin[bottom] <= limit -| p.top) {
            f.y +|= to -| fy;
        }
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
        try collect(p.l, &list, c, cy, u, null);
        try sortStable(Break, p.l, list.items(), endsBefore);
        const all = list.items();
        for (all, 0..) |*b, i| {
            if (b.slack == 0) continue;
            const room_end = b.end +| b.slack;
            b.open_end = true;
            for (all[i +| 1..]) |o| {
                if (o.end > room_end) break;
                if (o.end == room_end and o.slack == 0) b.open_end = false;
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
        var held: List(Held) = .{};
        defer held.deinit(p.l.memory);
        var i: usize = 0;
        while (i < all.len) {
            const r = rowAt(all, i);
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
            held.clear();
            for (row) |c| {
                // A table row broken: what its cells hold at their tops,
                // as Chrome 158 aligns it (Blink's
                // `FinalizeTableCellLayout`; since 1.57).
                if (b.part == .row and c.part == .cell and c.cell.aligned > 0) {
                    changed(c);
                    flow.shiftContent(c, -c.cell.aligned);
                    c.cell.aligned = 0;
                }
                const cy = oy +| c.y;
                if (cy +| c.height <= limit) continue;
                if (try p.cutIn(c, cy, limit)) |cut| {
                    const old = c.height;
                    const c_end = cy +| old -| c.border[bottom] -| c.padding[bottom];
                    const filled = grid and !heightGiven(c) and !c.style.columns.decoration_clone and heldEnd(c, cy) < c_end;
                    _ = try p.box(c, cy, cut.start, to, limit);
                    const ends = limit +| p.over;
                    if (filled) try held.append(p.l.memory, .{ .box = c, .grown = c.height, .height = old +| if (ends < c_end) @max(0, to -| ends) else 0 });
                } else if (cy > p.top) {
                    p.short = @min(p.short, @max(1, cy +| c.height -| limit));
                    c.y +|= to -| cy;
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
            var bottom_ = r.bottom;
            for (row) |c| bottom_ = @max(bottom_, c.y +| c.height);
            if (b.part == .row) {
                for (row) |c| c.height = @max(c.height, bottom_ -| c.y);
            }
            after = bottom_ -| r.bottom;
            past = rb;
        }
        return .{ .end_old = end_old, .end_new = endIn(b, oy), .after = after };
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
        end = @max(end, oy +| c.y +| c.height +| m);
    }
    return end;
}
