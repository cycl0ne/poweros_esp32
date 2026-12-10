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
//! cuts what it holds off without scrolling it (`overflow: clip`) -;
//! never in a box that is monolithic - a picture, a box that scrolls, a
//! table, a flex or grid container, an inline block, a float, a box of
//! size containment, an orthogonal flow, a fieldset's rendered legend -
//! nor where a float reaches across (as Chrome 158 breaks them; since
//! 1.55). A break that `break-before` or `break-after` forces
//! (`column`, `always`, `all`; from a first child's before and a last
//! child's after too) is taken; one that they, `break-inside`,
//! `orphans` or `widows` avoid - and one between a fieldset's rendered
//! legend and the content below it - only where there is no other.
//! Each column holds as much of the flow as fits its height; a
//! monolithic box higher than that overflows it.
//!
//! A block's room below what it holds - where its height is more than
//! its content's - breaks anywhere inside it.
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
//! a forced one.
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
const flow = @import("flow.zig");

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
/// is laid out first.
const Break = struct {
    end: i32,
    start: i32,
    forced: bool = false,
    avoid: bool = false,
    /// A block's room below what it holds: the break may be anywhere
    /// between `end` and `slack` further down, the next column starting
    /// where it is (as Blink breaks a block's block size).
    slack: i32 = 0,
    /// At the room's end too, where no other break is.
    open_end: bool = false,
};

/// A break taken.
const Cut = struct { end: i32, start: i32 };

/// A multi-column container's content laid out in its columns, `inner`
/// its content box; `known` its content's height where it is given,
/// `most` the most it may be. The pieces and the rules are kept on it
/// (`Box.multicol`); the height its content takes is the answer.
pub fn layout(l: *Layout, box: *Box, inner: flow.Containing, known: ?i32, most: ?i32) Error!Made {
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
    if (l.bfc.lowest()) |low| flow_end = @max(flow_end, low);
    // What overflows the blocks in it is in the columns too.
    flow_end = @max(flow_end, lowestIn(box, 0));
    if (laid.empty and flow_end <= y0) return .{};

    // Where it may break, and the spanners that part it.
    var breaks: List(Break) = .{};
    defer breaks.deinit(l.memory);
    try collect(l, &breaks, box, 0, false);
    var spanners: List(*Box) = .{};
    defer spanners.deinit(l.memory);
    try spannersIn(l, &spanners, box);
    // The floats in it: one that holds nothing breaks anywhere, as a
    // block's room does; a break no other reaches across.
    var floats: List(Floated) = .{};
    defer floats.deinit(l.memory);
    try floatsIn(l, &floats, box, 0, false);
    for (floats.items()) |f| {
        if (f.room > 0) try breaks.append(l.memory, .{ .end = f.content, .start = f.content, .slack = f.room });
    }
    std.sort.insertion(Break, breaks.items(), {}, endsBefore);
    const all = breaks.items();
    for (all, 0..) |*b, i| {
        if (b.slack == 0) continue;
        const room_end = b.end +| b.slack;
        b.open_end = true;
        for (all[i +| 1 ..]) |o| {
            if (o.end > room_end) break;
            if (o.end == room_end and o.slack == 0) b.open_end = false;
        }
    }
    for (breaks.items()) |*b| {
        if (b.slack > 0) continue;
        for (floats.items()) |f| {
            if (f.room == 0 and f.top < b.end and f.bottom > b.end) {
                b.avoid = true;
                break;
            }
        }
    }

    var pieces: List(box_mod.Piece) = .{};
    defer pieces.deinit(l.memory);
    var rules: List(box_mod.Rule) = .{};
    defer rules.deinit(l.memory);
    var set = Set{
        .l = l,
        .box = box,
        .pieces = &pieces,
        .rules = &rules,
        .breaks = breaks.items(),
        .shape = shape,
        .x0 = x0,
        .room = room,
        .rtl = st.text.direction == .rtl,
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
        // Where it is as the struts so far left it.
        const sp_y = if (spanner) |sp| downIn(box, sp) else 0;
        const to = if (spanner) |sp| sp_y -| sp.margin[top] else flow_end +| set.shift;
        const left_room: ?i32 = if (known) |k| @max(0, y0 +| k -| shown) else if (most) |m| @max(0, y0 +| m -| shown) else null;
        // Filled where the height or the most it may be is given: as
        // high as the columns' content then where only the most is.
        const fill: Fill = if (spanner != null or st.columns.fill != .auto or left_room == null) .balance else if (known != null) .given else .most;
        // The last row reaches to the content box's end where its height
        // is given: its rules do (Multi-column Layout 1's 4.2).
        const stretch = spanner == null and known != null;
        last_shown = shown;
        last_given = fill == .given;
        shown +|= try set.lay(from, @max(from, to), shown, left_room, fill, stretch);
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
    kept.overflows = set.overflows;
    box.multicol = kept;
    // Its last line's baseline where it is shown.
    if (box.last_baseline) |b| box.last_baseline = b +| box_mod.shiftOf(kept, 0, b)[1];
    const held = if (last_given) last_shown +| set.used -| y0 else shown -| y0;
    return .{ .height = shown -| y0, .empty = false, .held = held };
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

/// A float in a multi-column container's flow: its margin box from
/// `top` to `bottom` down the container's border box; where it holds
/// nothing, its content box from `content` on, `room` high.
const Floated = struct { top: i32, bottom: i32, content: i32 = 0, room: i32 = 0 };

/// The floats in the flow of `box`, its border box `oy` down the
/// container's: in it, in the blocks in it not monolithic, and in the
/// inline boxes of its lines - placed in the block's border box. `avoid`
/// where a box it is in avoids a break in it.
fn floatsIn(l: *Layout, list: *List(Floated), box: *const Box, oy: i32, avoid: bool) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            .@"inline" => {
                try floatsIn(l, list, c, oy, avoid);
                continue;
            },
            else => {},
        }
        if (c.out.floats()) {
            var f = Floated{ .top = oy +| c.y -| c.margin[top], .bottom = oy +| c.y +| c.height +| c.margin[bottom] };
            const whole = avoid or avoidsInside(c.style.columns.break_inside);
            const monolithic = c.flags.replaced or c.flags.scrolls or c.flags.multicol or c.part != .none or c.field != .none or
                box_mod.holdsItems(c) or box_mod.containOf(c) & css.CSSCN_SIZE != 0;
            if (!whole and !monolithic and c.first == null and c.lines == null) {
                f.content = oy +| c.y +| c.border[top] +| c.padding[top];
                f.room = @max(0, c.height -| c.border[top] -| c.padding[top] -| c.border[bottom] -| c.padding[bottom]);
            }
            try list.append(l.memory, f);
            continue;
        }
        if (breakable(c)) try floatsIn(l, list, c, oy +| c.y, avoid or avoidsInside(c.style.columns.break_inside));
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

/// The column sets of a container, laid out one after another.
/// How a column set's height is had: balanced, or filled to the height
/// given or to the most it may be.
const Fill = enum { balance, given, most };

const Set = struct {
    l: *Layout,
    box: *Box,
    pieces: *List(box_mod.Piece),
    rules: *List(box_mod.Rule),
    breaks: []const Break,
    shape: Shape,
    x0: i32,
    room: i32,
    rtl: bool,
    /// How far what follows the sets laid out so far has been pushed
    /// down by their struts.
    shift: i32 = 0,
    /// How high the content of the highest column of the set laid out
    /// last is.
    used: i32 = 0,
    /// Whether a column is higher than the columns are: what cannot
    /// break in it is shown past it (`box.Multicol.overflows`).
    overflows: bool = false,

    /// The set of the flow from `from` to `to`, as it is now, shown from
    /// `shown` down the container's border box, in `left_room` at most
    /// where that is known - all of it where it is filled (`fill`): its
    /// columns' pieces and rules kept, its height the answer.
    fn lay(s: *Set, from: i32, to: i32, shown: i32, left_room: ?i32, fill: Fill, stretch: bool) Error!i32 {
        s.used = 0;
        if (to <= from) return 0;
        const l = s.l;
        // As the flow was laid out first.
        const os = from -| s.shift;
        const oe = to -| s.shift;
        const own = within(s.breaks, os, oe);
        var h: i32 = undefined;
        if (fill != .balance) {
            h = left_room.?;
        } else {
            h = try balance(own, os, oe, s.shape.count);
            if (left_room) |r| h = @min(h, r);
        }
        h = @max(h, 1);
        var cuts: List(Cut) = .{};
        defer cuts.deinit(l.memory);
        _ = try cutsOf(own, os, oe, h, &cuts, l.memory, false, null);
        // The struts: what follows each break to the top of its column.
        var t = from;
        var k_col: u32 = 0;
        // As high as the columns' content is, where filled to the most.
        var used: i32 = 0;
        for (cuts.items()) |c| {
            const end_now = c.end +| s.shift;
            const start_now = c.start +| s.shift;
            used = @max(used, @min(h, end_now -| t));
            const next = @max(t +| h, end_now);
            const d = next -| start_now;
            if (d != 0) {
                push(s.box, start_now, d);
                s.shift +|= d;
            }
            try s.column(k_col, t, next, shown, h);
            t = next;
            k_col +|= 1;
        }
        try s.column(k_col, t, oe +| s.shift, shown, h);
        used = @max(used, @min(h, oe +| s.shift -| t));
        s.used = used;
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

    /// Where column `k` begins across the container's border box.
    fn columnLeft(s: *const Set, k: u32) i32 {
        const step: i64 = @as(i64, s.shape.width) +| s.shape.gap;
        const along: i64 = step *| k;
        const x: i64 = if (s.rtl) @as(i64, s.x0) +| s.room -| s.shape.width -| along else @as(i64, s.x0) +| along;
        return @intCast(std.math.clamp(x, std.math.minInt(i32) / 4, std.math.maxInt(i32) / 4));
    }

    /// Column `k`'s piece: the flow from `from` to `to` shown from
    /// `shown` down, the columns `h` high.
    fn column(s: *Set, k: u32, from: i32, to: i32, shown: i32, h: i32) Error!void {
        const x = s.columnLeft(k);
        const half = @divTrunc(s.shape.gap, 2);
        if (to -| from > h) s.overflows = true;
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
/// what it breaks, until the flow fits them.
fn balance(breaks: []const Break, from: i32, to: i32, count: u32) Error!i32 {
    const total = to -| from;
    if (total <= 0) return 0;
    const forced = try cutsOf(breaks, from, to, total, null, undefined, true, null);
    const goal: u32 = @max(count, forced);
    var h = @max(sharedOf(breaks, from, to, goal), tallestOf(breaks, from, to));
    var pass: u32 = 0;
    while (pass < most_passes and h < total) : (pass +|= 1) {
        var short: i32 = std.math.maxInt(i32);
        if (try cutsOf(breaks, from, to, h, null, undefined, true, &short) <= goal) return h;
        if (short == std.math.maxInt(i32)) break;
        h +|= @max(1, short);
    }
    if (h >= total) return total;
    // Where it has not yet: the least height it fits at from there.
    var lo = h;
    var hi = total;
    while (lo < hi) {
        const mid = lo +| @divTrunc(hi -| lo, 2);
        if (try cutsOf(breaks, from, to, mid, null, undefined, true, null) <= goal) hi = mid else lo = mid +| 1;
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
/// as much as fits it: the breaks taken into `out`. Where `strict` - as
/// the columns are balanced - a column a monolithic box overflows does
/// not fit (the most there is), and no break avoided is taken; `short`
/// the least a column broken lacks to hold what it breaks.
fn cutsOf(breaks: []const Break, from: i32, to: i32, h: i32, out: ?*List(Cut), memory: memory_mod.Memory, strict: bool, short: ?*i32) Error!u32 {
    const never = std.math.maxInt(u32);
    var s = from;
    var n: u32 = 1;
    var i: usize = 0;
    while (true) {
        while (i < breaks.len and breaks[i].end +| breaks[i].slack <= s) i +|= 1;
        var forced: ?usize = null;
        var best: ?usize = null;
        var avoided: ?usize = null;
        var over: ?usize = null;
        // Where the breaks so chosen are: in its room, as far down as
        // the column goes.
        var best_at: i32 = 0;
        var avoided_at: i32 = 0;
        // The end of the room the column ends in.
        var inside: ?i32 = null;
        var j = i;
        while (j < breaks.len) : (j +|= 1) {
            const b = breaks[j];
            if (b.slack > 0) {
                // Inside the room only: at its edges the breaks before
                // and after it are, with what they avoid.
                if (b.end +| b.slack <= s) continue;
                const room_end = b.end +| b.slack;
                if (b.end < s +| h and (s +| h < room_end or (b.open_end and s +| h == room_end))) {
                    inside = room_end;
                } else if (b.end > s +| h) {
                    over = j;
                    break;
                } else continue;
            } else if (b.start <= s) continue;
            if (b.end > s +| h) {
                over = j;
                break;
            }
            if (b.forced) {
                forced = j;
                break;
            }
            const at = if (b.slack > 0) s +| h else b.end;
            if (!b.avoid) {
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
                const need = if (inside) |e| e -| limit else if (over) |o| breaks[o].end -| limit else to -| limit;
                if (need > 0) sh.* = @min(sh.*, need);
            }
        }
        const take: usize = if (forced) |f|
            f
        else if (to <= s +| h)
            return n
        else if (best) |b|
            b
        else if (avoided) |a|
            a
        else if (over) |o|
            (if (strict) return never else o)
        else
            return if (strict) never else n;
        const b = breaks[take];
        var cut = Cut{ .end = b.end, .start = b.start };
        if (b.slack > 0) {
            const at = if (take == best) best_at else if (take == avoided) avoided_at else b.end;
            cut = .{ .end = at, .start = at };
        }
        if (out) |list| try list.append(memory, cut);
        s = cut.start;
        n +|= 1;
        // A block's room may hold a break again further down.
        i = if (b.slack > 0) take else take +| 1;
        if (n >= never -| 1) return never;
    }
}

/// The places the flow in `box` may break, its border box `oy` down the
/// container's: between its lines, or between its blocks in the flow
/// and in those that are not monolithic - not next to a spanner, which
/// parts the column sets. `avoid` where a box it is in avoids a break
/// in it.
fn collect(l: *Layout, list: *List(Break), box: *const Box, oy: i32, avoid: bool) Error!void {
    // A fieldset's rendered legend, monolithic, at its top: a break
    // between it and the anonymous box of its content below it avoided,
    // taken where no other is - one higher than a column shown whole
    // past it, the next column beginning below it -, as Chrome 158 has
    // it (since 1.55). Its room below it (`roomOf`); what is positioned
    // in it is broken by the columns' height alone (`Piece.height`).
    const begins = oy +| box.border[top] +| flow.legendPush(box) +| box.padding[top];
    if (flow.legendOf(box) != null) {
        const at = oy +| box.border[top] +| flow.legendPush(box);
        try list.append(l.memory, .{ .end = at, .start = at, .avoid = true });
    }
    if (box.lines) |ls| {
        const cy = oy +| box.border[top] +| box.padding[top];
        const shown = ls.lines[0..@min(ls.lines.len, @as(usize, box.clamp_lines))];
        var real: u32 = 0;
        for (shown) |ln| {
            if (ln.height > 0) real +|= 1;
        }
        const c = box.style.columns;
        var prev: ?box_mod.Line = null;
        var index: u32 = 0;
        for (shown) |ln| {
            if (ln.height <= 0) continue;
            if (prev) |p| try list.append(l.memory, .{
                .end = cy +| p.top +| p.height,
                .start = cy +| ln.top,
                .avoid = avoid or index < c.orphans or real -| index < c.widows,
            });
            prev = ln;
            index +|= 1;
        }
        // Its room below its last line, or all of it where its lines
        // take no height.
        if (!box.flags.multicol) try roomOf(l, list, box, oy, if (prev) |p| cy +| p.top +| p.height else begins, avoid);
        return;
    }
    var prev: ?*const Box = null;
    var last: ?*const Box = null;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != .block or c.out != .none or c.flags.clamped) continue;
        // A fieldset's rendered legend, monolithic, at its top: the
        // break below it avoided (above); a break before the content
        // below it one before the fieldset (since 1.55).
        if (c.flags.legend) continue;
        last = c;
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
                .avoid = avoid or avoids(a.style.columns.break_after) or avoids(c.style.columns.break_before),
            });
        }
        if (breakable(c)) try collect(l, list, c, oy +| c.y, avoid or avoidsInside(c.style.columns.break_inside));
        prev = c;
    }
    // The multi-column container's own height is not yet known.
    if (box.flags.multicol) return;
    const end = if (last) |a| oy +| a.y +| a.height else begins;
    try roomOf(l, list, box, oy, end, avoid);
}

/// The room in `box`, its border box `oy` down, from what it holds -
/// which ends at `end` - to its content box's end: a break may be
/// anywhere in it.
fn roomOf(l: *Layout, list: *List(Break), box: *const Box, oy: i32, end: i32, avoid: bool) Error!void {
    const content_end = oy +| box.height -| box.border[bottom] -| box.padding[bottom];
    if (content_end <= end) return;
    try list.append(l.memory, .{ .end = end, .start = end, .avoid = avoid, .slack = content_end -| end });
}

/// A box in the flow the flow may break inside: a block not monolithic
/// (CSS Fragmentation 3's 4.1) - one that begins a formatting context
/// too, which is painted broken (`paint.zig`), and one that cuts what it
/// holds off but scrolls nothing (`overflow: clip`, `contain: paint`),
/// as Chrome 158 breaks them; not a fieldset's rendered legend (since
/// 1.55).
pub fn breakable(c: *const Box) bool {
    if (c.kind != .block or c.out != .none) return false;
    const f = c.flags;
    if (f.replaced or f.scrolls or f.skipped or f.multicol or f.spanner or f.clamps or f.legend) return false;
    // An orthogonal flow, monolithic as Blink has it.
    if (c.parent) |p| {
        if (c.frame.vertical() != p.frame.vertical()) return false;
    }
    if (c.part != .none or c.field != .none or box_mod.holdsItems(c)) return false;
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
/// child's in the flow (CSS Fragmentation 3's 3.1).
fn forcesBefore(c: *const Box) bool {
    if (forces(c.style.columns.break_before)) return true;
    if (!breakable(c) or c.lines != null) return false;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (g.kind == .block and g.out == .none and !g.flags.legend) return forcesBefore(g);
    }
    return false;
}

/// A break forced after a box: by its own `break-after`, or its last
/// child's in the flow.
fn forcesAfter(c: *const Box) bool {
    if (forces(c.style.columns.break_after)) return true;
    if (!breakable(c) or c.lines != null) return false;
    var last: ?*const Box = null;
    var child = c.first;
    while (child) |g| : (child = g.next) {
        if (g.kind == .block and g.out == .none and !g.flags.legend) last = g;
    }
    return if (last) |g| forcesAfter(g) else false;
}

/// Everything in `box` from `at` down its border box moved down by `d`,
/// and the boxes `at` is inside grown by it: a strut.
fn push(box: *Box, at: i32, d: i32) void {
    if (box.lines) |ls| {
        const cy = box.border[top] +| box.padding[top];
        for (ls.lines) |*ln| {
            if (cy +| ln.top >= at) ln.top +|= d;
        }
    }
    pushIn(box, at, d);
}

/// What is in `parent`, placed in its border box - an inline box's
/// atomic boxes and floats in that of the block whose lines hold them.
fn pushIn(parent: *Box, at: i32, d: i32) void {
    var child = parent.first;
    while (child) |c| : (child = c.next) {
        switch (c.kind) {
            .text, .line_break => continue,
            .@"inline" => {
                pushIn(c, at, d);
                continue;
            },
            else => {},
        }
        if (c.y >= at) {
            c.y +|= d;
        } else if (c.y +| c.height > at and breakable(c)) {
            push(c, at -| c.y, d);
            c.height +|= d;
        }
    }
}
