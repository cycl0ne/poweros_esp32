// SPDX-License-Identifier: MIT
//! Positioned boxes (CSS 2's 9.3.1, 9.4.3 and 10.1; 10.3.7, 10.3.8,
//! 10.6.4 and 10.6.5; CSS Position 3).
//!
//! **Relatively**, a box is laid out where the flow puts it and moved by
//! its insets: `left` over `right`, `top` over `bottom` - `right` over
//! `left` where its containing block runs right to left -, a percentage
//! of its containing block's width across and of its height down, where
//! that is known (`relative`).
//!
//! **Absolutely**, a box is taken out of the flow. Where it is met as
//! its container is laid out - the block it is in, at the place it
//! would have had: its static position - it is put aside (`wait`), and
//! it is laid out once its containing block is: the padding box of its
//! nearest positioned ancestor, of the parts of an inline one put end
//! to end, or the initial containing block - the viewport at the top of
//! the page; one `fixed`, the viewport, which it keeps to as the page is
//! scrolled (`paint.zig`). Its width and its place across come from
//! CSS 2's 10.3.7 - 10.3.8 for a picture -, its height and its place
//! down from 10.6.4 and 10.6.5: what its insets, width and margins
//! leave, an `auto` width as wide as its content asks within the room
//! (shrink to fit), an `auto` height as high as its content, a side
//! neither inset gives at its static position. Between two insets its
//! own `justify-self` puts it across and its own `align-self` down (CSS
//! Align 3's 6.1, CSS Position 3's 4.4), along its containing block's
//! lines and blocks, as Chrome 158 has them (since html.library 1.54
//! down): `normal` - `auto` - as CSS 2 has it, any other value but
//! `stretch` makes an `auto` size as its content asks, and puts it in
//! the room its insets leave; where it does not fit there, it is moved
//! back into that room and its containing block - but past the sides
//! one that scrolls lets what it holds run past (`openSides`) - unless
//! `unsafe`, put at that block's start where `safe` (`between`). It
//! begins a formatting context of its own. Its place is kept, as every
//! box's, in the border box of the box it is in in the tree.
//!
//! **Sticky**, a box is laid out as one that is not positioned; how far
//! it is moved is a matter of how far its scroll container is scrolled
//! when it is drawn (`paint.zig`).

const std = @import("std");
const css = @import("sdk").css;
const box_mod = @import("box.zig");
const build = @import("build.zig");
const flex = @import("flex.zig");
const flow = @import("flow.zig");
const frame_mod = @import("frame.zig");
const memory_mod = @import("../memory.zig");
const table_mod = @import("table.zig");
const anchor = @import("anchor.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const Error = memory_mod.PageError;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// A box positioned absolutely, put aside until its containing block is
/// laid out.
pub const Waiting = struct {
    box: *Box,
    /// The box its static position is in: the block it was met in.
    container: *Box,
    /// Its static position: where the top left of its margin box would
    /// have been in the flow, from the top left of the container's
    /// border box; for a containing block that runs right to left, `x`
    /// is where its right edge would have been.
    x: i32,
    y: i32,
    /// Its containing block's box: its nearest positioned ancestor, or
    /// one that holds what is positioned inside it; null for the initial
    /// containing block, or the viewport.
    cb: ?*Box,
    /// Where its static position is an area rather than a point (`x`,
    /// `y` its top left): a flex or grid container's content box.
    area: ?Area = null,
    /// The grid area a grid container that is its containing block
    /// gives it for one (`grid.zig`).
    grid_frame: ?GridFrame = null,
    /// Its static position is that grid area, `area`'s alignment in it:
    /// a child of the grid.
    in_frame: bool = false,
    /// Where the multi-column container whose flow its static position
    /// is in breaks right before the next box in the flow after it: the
    /// column before the break, which shows it - past its end, where the
    /// box before it overflows it -, as Blink lays out what is out of the
    /// flow with the fragment it is met in (`columns.Pusher`, `shownIn`;
    /// since 1.69).
    column: ?Column = null,
};

/// A column of a multi-column container (`Waiting.column`): the
/// container, and a place down its flow the column shows.
pub const Column = struct {
    multicol: *const Box,
    y: i32,
};

/// The containing block a grid container gives a box positioned in it
/// (CSS Grid 2's 9.1): the edges of its grid area from the top left of
/// the container's border box, null where an edge is the container's
/// padding edge - an `auto` line, or one not in the grid.
pub const GridFrame = struct {
    left: ?i32 = null,
    top: ?i32 = null,
    right: ?i32 = null,
    bottom: ?i32 = null,

    /// The frame it makes of its container's padding box `padding`.
    fn within(g: GridFrame, padding: Frame) Frame {
        const x0 = g.left orelse padding.x;
        const y0 = g.top orelse padding.y;
        const x1 = g.right orelse padding.x +| padding.width;
        const y1 = g.bottom orelse padding.y +| padding.height;
        return .{ .anchor = padding.anchor, .x = x0, .y = y0, .width = @max(0, x1 -| x0), .height = @max(0, y1 -| y0), .rtl = padding.rtl };
    }
};

/// Where a box goes along one side of an area: at its start - its left
/// or top -, in its middle, or at its end.
pub const Share = enum { start, center, end };

/// The area a box positioned absolutely is put in at its static
/// position: a flex container's content box, where the container's only
/// item would go (CSS Flexbox 1's 4.1) - its margin box `across` and
/// `down` in it; a block's content box across, where a box met in block
/// layout goes by its `justify-self`, or a point on a line it is put
/// about (`waitInBlock`, `waitOnLine`). What it may take is the room
/// from the area's start to its containing block's end, from the
/// block's start to the area's end, or about the area's middle as far
/// as the block lets it reach each way alike (`span`: the
/// inset-modified containing block, CSS Position 3's 4.1): an `auto`
/// width as wide as its content asks within that. Where its alignment
/// is `safe`, `safe_across` and `safe_down` say where it goes when it
/// is larger than that room: at its start, or its end (Blink's static
/// positions).
pub const Area = struct {
    width: i32,
    height: i32,
    across: Share = .start,
    down: Share = .start,
    safe_across: ?Share = null,
    safe_down: ?Share = null,

    /// The room a box at the area - at `at`, `size` long - put at its
    /// side `share` may take in a frame `frame` long: from where, to
    /// where.
    fn span(share: Share, at: i32, size: i32, frame: i32) [2]i32 {
        return switch (share) {
            .start => .{ at, frame },
            .end => .{ 0, at +| size },
            .center => blk: {
                const mid = at +| @divTrunc(size, 2);
                const half = @max(0, @min(mid, frame -| mid));
                break :blk .{ mid -| half, mid +| half };
            },
        };
    }

    /// Where a margin box `outer` long goes along one side: the area at
    /// `at`, `size` long, in a frame `frame` long.
    fn place(share: Share, safe: ?Share, at: i32, size: i32, frame: i32, outer: i32) i32 {
        if (safe) |fallback| {
            const room = span(share, at, size, frame);
            if (outer > room[1] -| room[0]) return if (fallback == .end) room[1] -| outer else room[0];
        }
        return switch (share) {
            .start => at,
            .center => at +| @divTrunc(size -| outer, 2),
            .end => at +| size -| outer,
        };
    }
};

/// Whether a box is the containing block of the boxes positioned
/// absolutely inside it (CSS Position 3's 2.1, CSS Transforms 1).
fn holdsAbsolute(b: *const Box) bool {
    if (b.flags.positioned or holdsFixed(b)) return true;
    // `will-change` naming what makes one of a box that takes it: not
    // an inline box's naming a transform (Chrome 159, 1.72).
    const w = b.style.layout.will_change;
    return w.absolute_container and (b.kind != .@"inline" or !w.fixed_container or build.willChangeNames(b.style, "position"));
}

/// Whether a box is the containing block of those positioned `fixed`
/// inside it: a transform - `translate`, `rotate`, `scale` and an
/// offset path too -, a `perspective` or `transform-style: preserve-3d`
/// (CSS Transforms 2's 9, 10), a filter or a backdrop filter (Filter
/// Effects 2's 3.1, since 1.74), `will-change` naming one, layout
/// or paint containment (CSS Contain 2's 3.2, 3.4); a drawn
/// `<foreignObject>`, as Chrome 158 has it (since 1.59) - of those
/// positioned absolutely too, though it is not positioned. An inline
/// box, which no transform moves (CSS Transforms 1's transformable
/// element), by none of the transform's, as Chrome 159 has it (since
/// 1.78: by all but `perspective` and `preserve-3d`).
pub fn holdsFixed(b: *const Box) bool {
    if (b.foreign != null) return true;
    const e = b.style.effects;
    return b.kind != .@"inline" and (b.style.box.transform_count > 0 or !e.translate.none or !e.rotate.none or !e.scale.none or
        !e.perspective.none or e.transform_style == .preserve_3d or e.offset_path.kind != .none) or
        b.style.box.filter_count > 0 or e.backdrop_filter_count > 0 or willChangeHoldsFixed(b) or
        box_mod.layoutContained(b);
}

/// Whether `will-change` makes a box the containing block of those
/// positioned `fixed` in it (`css.WillChange.fixed_container`): not an
/// inline box's naming a transform, which it would not take, but only
/// one naming a filter (Chrome 159, 1.72).
fn willChangeHoldsFixed(b: *const Box) bool {
    if (!b.style.layout.will_change.fixed_container) return false;
    if (b.kind != .@"inline") return true;
    return build.willChangeNames(b.style, "filter") or build.willChangeNames(b.style, "backdrop-filter");
}

/// A box positioned absolutely, met as `container` is laid out, its
/// static position (`x`, `y`) there: put aside for its containing block.
pub fn wait(l: *Layout, box: *Box, container: *Box, x: i32, y: i32) Error!void {
    box.x = x;
    box.y = y;
    try l.waiting.append(l.memory, .{ .box = box, .container = container, .x = x, .y = y, .cb = containingBlockOf(box) });
}

/// A box positioned absolutely met in block layout that was block-level,
/// `container` the block it is met in: its static position that block's
/// content box, `width` across from `x`, at `y` - its start side there,
/// `rtl` the block's direction -, or where its `justify-self` puts it
/// in that box (`staticSide`), as Chrome 158 has it (Blink's
/// `InlineStaticPositionEdge`): `auto` the block's `justify-items`.
/// Down, about the point `y` by its own `align-self` (`blockSide`).
pub fn waitInBlock(l: *Layout, box: *Box, container: *Box, x: i32, y: i32, width: i32, rtl: bool) Error!void {
    try wait(l, box, container, if (rtl) x +| width else x, y);
    var al = box.style.layout.justify_self;
    if (al.kind == .auto) {
        // Only its own is safe or not.
        al = if (container.flags.anonymous) css.Alignment{} else container.style.layout.justify_items;
        al.overflow = .none;
    }
    putStatic(l, box, staticSide(al, box, rtl), rtl, x, width, aligned(box, container, y, 0));
}

/// One met on a line - inline-level, or block-level where the next line
/// would begin -, at (`x`, `y`): put about that point by its own
/// `justify-self`, as Chrome 158 puts it (`staticSide`) - its start
/// side to the right where `rtl`, the direction it is met in, and
/// `self-start` and `self-end` as the box runs against a line read
/// from left to right. `across` false for one alone on its line: at
/// the point, as Chrome puts it then. Down, by its own `align-self`
/// in the `high` its line is from `y` (`blockSide`) - null where
/// Chrome puts it at `y` whatever that says.
pub fn waitOnLine(l: *Layout, box: *Box, container: *Box, x: i32, y: i32, rtl: bool, across: bool, high: ?i32) Error!void {
    try wait(l, box, container, x, y);
    const al: css.Alignment = if (across) box.style.layout.justify_self else .{};
    const down: Down = if (high) |h| aligned(box, container, y, h) else .{ .y = y };
    putStatic(l, box, staticSide(al, box, false), rtl, x, 0, down);
}

/// Where a box goes down at its static position: about the room `high`
/// from `y`, at its side `side` there; at its containing block's start
/// where `safe` and it is larger than the room that leaves it.
const Down = struct { y: i32, high: i32 = 0, side: Share = .start, safe: bool = false };

/// A box's own `align-self` down `high` from `y` in `container`, as
/// Chrome 158 puts a box positioned absolutely with neither inset down
/// at its static position - the block's `align-items` counting for
/// nothing there, `stretch` its start, its height as its content asks.
fn aligned(box: *const Box, container: *const Box, y: i32, high: i32) Down {
    const al = box.style.layout.align_self;
    return .{ .y = y, .high = high, .side = blockSide(al, box, container), .safe = al.overflow == .safe };
}

/// The side down `container`'s lines - its block axis - `align-self`
/// `al` puts a box at: its end for `end`, `flex-end` and a last
/// baseline, the middle for `center`, else its start; `self-start` and
/// `self-end` as the box's own sides lie along that axis - its block's
/// start and end, or across an orthogonal box its line's, by its
/// direction.
fn blockSide(al: css.Alignment, box: *const Box, container: *const Box) Share {
    const own = box_mod.Frame.of(box.style.text.writing_mode);
    const lie = frame_mod.axisFrom(own, container.frame, 1);
    const turned = lie.flipped != (lie.axis == 0 and box.style.text.direction == .rtl);
    return switch (al.kind) {
        .center, .anchor_center => .center,
        .end, .flex_end, .flow_end, .last_baseline => .end,
        .self_start => if (turned) .end else .start,
        .self_end => if (turned) .start else .end,
        else => .start,
    };
}

/// The side of its static position a box positioned absolutely with
/// neither inset across goes at by its `justify-self` `al`, in the
/// direction it is met in: its start for `normal`, `stretch`, `start`,
/// a first baseline - and `left` -, its end for `end`, a last baseline
/// - and `right`, which Chrome 158 takes for the end there whichever
/// way the block runs -, the middle for `center`; `self-start` and
/// `self-end` as the box runs against `rtl`.
fn staticSide(al: css.Alignment, box: *const Box, rtl: bool) Share {
    const turned = (box.style.text.direction == .rtl) != rtl;
    return switch (al.kind) {
        .center, .anchor_center => .center,
        .end, .flex_end, .flow_end, .right, .last_baseline => .end,
        .self_start => if (turned) .end else .start,
        .self_end => if (turned) .start else .end,
        else => .start,
    };
}

/// The box put aside last given its static position's area where its
/// side `side` there - in the direction `rtl` - is not the start side
/// of the block it was met in, its side `down` not the top, or either
/// is `safe`: `width` across from `x`, at its side; where it is larger
/// than the room that leaves it, at its containing block's start where
/// `safe`.
fn putStatic(l: *Layout, box: *Box, side: Share, rtl: bool, x: i32, width: i32, down: Down) void {
    const w = &l.waiting.items()[l.waiting.len -| 1];
    const across = if (rtl) flipShare(side) else side;
    const safe: ?Share = if (box.style.layout.justify_self.overflow == .safe) blk: {
        const cb_rtl = if (w.cb) |c| c.style.text.direction == .rtl else if (l.root) |r| r.style.text.direction == .rtl else false;
        break :blk if (cb_rtl) .end else .start;
    } else null;
    const safe_down: ?Share = if (down.safe) .start else null;
    const start: Share = if (w.container.style.text.direction == .rtl) .end else .start;
    if (across == start and safe == null and down.side == .start and safe_down == null) return;
    w.x = x;
    box.x = x;
    w.y = down.y;
    box.y = down.y;
    w.area = .{ .width = width, .height = down.high, .across = across, .safe_across = safe, .down = down.side, .safe_down = safe_down };
}

/// The boxes a layout given again put aside (`flow.Laid`): put aside
/// again as it left them, their static positions in the boxes they were
/// met in.
pub fn waitAgain(l: *Layout, kept: []const Waiting) Error!void {
    for (kept) |w| {
        w.box.x = w.x;
        w.box.y = w.y;
        try l.waiting.append(l.memory, w);
    }
}

/// Whether the containing block `cb` (null the initial one) is `outer`
/// or within it.
pub fn withinOf(cb: ?*const Box, outer: *const Box) bool {
    var at = cb;
    while (at) |a| : (at = a.parent) {
        if (a == outer) return true;
    }
    return false;
}

/// The box whose padding box is the containing block of a box
/// positioned absolutely or `fixed`: null for the initial containing
/// block, or the viewport. Past a block put out of inline boxes
/// (`Box.split_from`), those inline boxes, then the block they are in,
/// as Chrome 159 has it (css-break's out-of-flow-in-multicolumn-086;
/// since 1.78: past them before).
pub fn containingBlockOf(box: *const Box) ?*Box {
    var at = box.parent;
    while (at) |a| : (at = a.split_from orelse a.parent) {
        if (a.kind == .text) continue;
        const holds = if (box.out == .fixed) holdsFixed(a) else holdsAbsolute(a);
        if (holds) return a;
    }
    return null;
}

/// Whether the boxes positioned in the inline box `c` wait for the
/// block `cb` laid out: the one whose lines it is on (`lines`), or, for
/// one a block split, the one that holds its parts' blocks
/// (`splitHolder`), all of them placed then.
fn inlineWaitsFor(c: *const Box, cb: *const Box, lines: bool) bool {
    if (c.kind != .@"inline") return false;
    if (splitHolder(c)) |h| return h == cb;
    return lines and containerOf(c) == cb;
}

/// The boxes put aside from `mark` on that wait for `cb`, laid out now
/// that it is: those whose containing block it is, and those whose
/// containing block is an inline box on its lines (`lines`). The last
/// put aside of a box laid out twice is the one taken - and those they
/// put aside in turn for `cb`, a box `fixed` in one whose containing
/// block is `cb` too (css-break's out-of-flow-in-multicolumn-034; since
/// 1.74: left unlaid before) - or an inline box on its lines (out-of-
/// flow-in-multicolumn-086; since 1.78) -, a round each as
/// `layOutAtRoot` takes them.
pub fn layOutWaiting(l: *Layout, cb: *Box, mark: usize, lines: bool) Error!void {
    var anchored = false;
    var rounds: u32 = 0;
    while (rounds < max_root_rounds) : (rounds += 1) {
        var laid = false;
        var i = l.waiting.len;
        while (i > mark) {
            i -|= 1;
            if (i >= l.waiting.len) continue;
            const w = l.waiting.items()[i];
            const mine = if (w.cb) |c| c == cb or inlineWaitsFor(c, cb, lines) else false;
            if (!mine) continue;
            // Placed by anchors: after the rest, in tree order (below).
            if (anchor.involved(l, w.box)) {
                anchored = true;
                continue;
            }
            l.waiting.orderedRemove(i);
            // A box put aside again later was taken already.
            var seen = false;
            for (l.waiting.items()[mark..]) |other| {
                if (other.box == w.box and other.cb == w.cb) seen = true;
            }
            if (seen) continue;
            // What it puts aside goes on the end: taken in the next round.
            const before = l.waiting.len;
            try layOut(l, w);
            if (l.waiting.len > before) {
                for (l.waiting.items()[before..]) |added| {
                    const c = added.cb orelse continue;
                    if (c == cb or inlineWaitsFor(c, cb, lines)) laid = true;
                }
            }
        }
        if (!laid) break;
    }
    if (anchored) try layOutAnchoredWaiting(l, mark, cb, lines);
}

/// The boxes placed by anchors put aside from `mark` on that wait for
/// `cb` (for the initial containing block, null, those of the root
/// too): in tree order, as Chrome lays them out - one may be another's
/// anchor -, each once, its last put aside taken.
fn layOutAnchoredWaiting(l: *Layout, mark: usize, cb: ?*Box, lines: bool) Error!void {
    while (true) {
        var first: ?usize = null;
        var k = mark;
        while (k < l.waiting.len) : (k += 1) {
            const w = l.waiting.items()[k];
            const mine = if (cb) |c| (if (w.cb) |wc| wc == c or inlineWaitsFor(wc, c, lines) else false) else (w.cb == null or w.cb == l.root);
            if (!mine or !anchor.involved(l, w.box)) continue;
            if (first == null) first = k;
        }
        const at = first orelse return;
        const w = l.waiting.items()[at];
        // The last put aside of the box is the one taken.
        var last = at;
        k = at + 1;
        while (k < l.waiting.len) : (k += 1) {
            if (l.waiting.items()[k].box == w.box and l.waiting.items()[k].cb == w.cb) last = k;
        }
        const taken = l.waiting.items()[last];
        k = l.waiting.len;
        while (k > mark) {
            k -= 1;
            if (l.waiting.items()[k].box == w.box and l.waiting.items()[k].cb == w.cb) l.waiting.orderedRemove(k);
        }
        try layOut(l, taken);
    }
}

/// Those whose containing block is the initial one or the viewport, or
/// the root: laid out after the root, which is placed - and those they
/// put aside in turn, a box `fixed` in one (since 1.72; laid out at
/// none before).
pub fn layOutAtRoot(l: *Layout, root: *Box) Error!void {
    var rounds: u32 = 0;
    while (rounds < max_root_rounds) : (rounds += 1) {
        var anchored = false;
        var laid = false;
        var i = l.waiting.len;
        while (i > 0) {
            i -|= 1;
            const w = l.waiting.items()[i];
            if (w.cb != null and w.cb != root) continue;
            if (anchor.involved(l, w.box)) {
                anchored = true;
                continue;
            }
            l.waiting.orderedRemove(i);
            var seen = false;
            for (l.waiting.items()) |other| {
                if (other.box == w.box) seen = true;
            }
            if (seen) continue;
            laid = true;
            try layOut(l, w);
        }
        // Those placed by anchors once the rest are: their anchors may be
        // in boxes laid out in a round to come.
        if (laid) continue;
        if (!anchored) break;
        try layOutAnchoredWaiting(l, 0, null, false);
    }
    l.waiting.clear();
}

/// How many times at most the boxes put aside for the root are taken
/// in turn (`layOutAtRoot`): boxes `fixed` in boxes `fixed` that deep -
/// a round each, which Chrome 159 lays out however deep they go; only a
/// bound that no page reaches, each round taking at least one box.
const max_root_rounds = 1 << 20;

/// The nearest box above `b` that is not an inline box: the one whose
/// border box its place is kept in.
pub fn containerOf(b: *const Box) ?*Box {
    var at = b.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != .@"inline" and a.kind != .text) return a;
    }
    return null;
}

/// Where (`x`, `y`) in the border box of `b` is in that of `ancestor`
/// (`originIn`), moved where the multi-column containers on the way -
/// `ancestor` too - show it: by the piece of each one's flow it is in
/// (`box.shiftOf`). A static position in a column, of a box positioned
/// absolutely in a containing block outside those containers' flows,
/// in that column, as Chrome 159 places it (Blink's static position in
/// its fragment; widows-orphans-023, abspos-autopos-contained-by-
/// viewport-*; since 1.69) - in the column `column` names of the one it
/// names (`Waiting.column`).
pub fn shownIn(b: *const Box, ancestor: ?*const Box, x: i32, y: i32, column: ?Column) [2]i32 {
    var p = [2]i32{ x, y };
    var at: ?*const Box = b;
    // The box the place is in, or the container last passed: by where its
    // flow put it in the next, past what is positioned relatively in
    // that one's flow (`box.relDown`; since 1.71's review).
    var from: *const Box = b;
    while (at) |a| : (at = a.parent) {
        if (a.kind == .@"inline" or a.kind == .text) continue;
        if (a.multicol) |m| {
            const pinned = column != null and column.?.multicol == a;
            const d = box_mod.shiftOf(m, p[0], if (pinned) column.?.y else p[1] -| box_mod.relDown(m, a, from));
            p[0] +|= d[0];
            p[1] +|= d[1];
            from = a;
        }
        if (ancestor != null and a == ancestor.?) break;
        p[0] +|= a.x;
        p[1] +|= a.y;
    }
    return p;
}

/// Where the border box of `b` is in that of `ancestor`, a box above it
/// that is not inline: its place and those of the boxes between; in the
/// page, with the root's place, for no ancestor.
pub fn originIn(b: *const Box, ancestor: ?*const Box) [2]i32 {
    var x: i32 = 0;
    var y: i32 = 0;
    var at: ?*const Box = b;
    while (at) |a| : (at = a.parent) {
        if (ancestor != null and a == ancestor.?) break;
        if (a.kind == .@"inline" or a.kind == .text) continue;
        x +|= a.x;
        y +|= a.y;
    }
    return .{ x, y };
}

/// The rectangle a box positioned in `cb` is placed in, and the box it
/// is kept in: x, y, width and height, from the top left of `anchor`'s
/// border box - the page's for none.
pub const Frame = struct {
    anchor: ?*const Box,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    rtl: bool,
    /// A frame cut to an area (`position-area`): its containing block's
    /// sides in it, across then down - low, high -, which a box larger
    /// than the room its insets leave is held in (since 1.72).
    bounds: ?[4]i32 = null,
    /// The viewport, a box `fixed` is placed in: what is on the page is
    /// seen in it as the page is scrolled (`anchor.zig`, since 1.72).
    fixed: bool = false,
};

pub fn frameOf(l: *Layout, cb: ?*Box, box: *const Box) Frame {
    const c = cb orelse return .{ .anchor = null, .x = 0, .y = 0, .width = l.viewport_width, .height = l.viewport_height, .rtl = if (l.root) |r| r.style.text.direction == .rtl else false, .fixed = box.out == .fixed };
    const rtl = c.style.text.direction == .rtl;
    if (c.kind == .@"inline") {
        // The parts of the inline box on its lines - of every part of it
        // a block put out of it split it into (CSS 2's 9.2.1.1), in the
        // blocks around that one -: from the start of the padding box of
        // the first to the end of that of the last, as Blink makes it
        // (`ComputeInlineContainingBlocks`; since html.library 1.75: the
        // parts in the block it ends in alone, all of them bounded).
        const block = containerOf(c) orelse return .{ .anchor = null, .x = 0, .y = 0, .width = 0, .height = 0, .rtl = rtl };
        const holder = splitHolder(c);
        const kept_in: *Box = holder orelse block;
        var ends = InlineEnds{};
        if (holder) |h| {
            var ch = h.first;
            while (ch) |b| : (ch = b.next) {
                if (b.kind == .block and b.lines != null) ends.take(c, b, b.x, b.y);
            }
        } else ends.take(c, block, 0, 0);
        const first = ends.first orelse return .{ .anchor = kept_in, .x = block.border[left] +| block.padding[left], .y = block.border[top] +| block.padding[top], .width = 0, .height = 0, .rtl = rtl };
        const last = ends.last.?;
        // Its start and its end in the direction of the block its lines
        // are in, not its own, as Blink takes them (css-position's
        // multicol/vrl-ltr-rtl-in-multicols; since 1.78: its own).
        const back = block.style.text.direction == .rtl;
        const sx = if (back) first[2] else first[0];
        const ex = if (back) last[0] else last[2];
        // An end before the start: none wide, at the start.
        const x0 = if (back) @min(sx, ex) else sx;
        const x1 = if (back) sx else @max(sx, ex);
        const y0 = @min(first[1], last[1]);
        const y1 = @max(first[3], last[3]);
        return .{ .anchor = kept_in, .x = x0, .y = y0, .width = x1 -| x0, .height = y1 -| y0, .rtl = rtl };
    }
    // A fieldset's padding box below its rendered legend, where that
    // reaches below its block-start border: that of the anonymous box
    // its content is in, as Chrome 158 has it (HTML's rendering,
    // 15.3.13; since 1.54) - the fieldset's own for what is in the
    // legend.
    const below = if (inLegend(c, box)) 0 else flow.legendPush(c);
    return .{
        .anchor = c,
        .x = c.border[left],
        .y = c.border[top] +| below,
        .width = @max(0, c.width -| c.border[left] -| c.border[right]),
        .height = @max(0, c.height -| c.border[top] -| c.border[bottom] -| below),
        .rtl = rtl,
    };
}

/// The block that holds the parts a block put out of an inline box split
/// it into - the anonymous blocks they are in -, for one so split; null
/// for one not.
pub fn splitHolder(c: *const Box) ?*Box {
    if (c.kind != .@"inline" or !(c.flags.split_start or c.flags.split_end)) return null;
    const block = containerOf(c) orelse return null;
    if (!block.flags.anonymous) return null;
    return containerOf(block);
}

/// The padding boxes of the first and the last part of an inline box on
/// the lines of the blocks `take` is given: left, top, right, bottom,
/// from the top left of the border box of the box those are placed in.
const InlineEnds = struct {
    first: ?[4]i32 = null,
    last: ?[4]i32 = null,

    /// Those of `c` - of the element it is the box of - on the lines of
    /// `block`, whose border box is at (`bx`, `by`): the union of its
    /// parts on the first line it is on and that of those on the last,
    /// which the text of another direction in it may part a line of it
    /// into, as Blink's `ComputeInlineContainingBlocks` unites them
    /// (css-position's multicol/vrl-rtl-rtl-in-multicols; since 1.78:
    /// its first part and its last alone).
    fn take(e: *InlineEnds, c: *const Box, block: *const Box, bx: i32, by: i32) void {
        const ls = block.lines orelse return;
        const cx = bx +| block.border[left] +| block.padding[left];
        const cy = by +| block.border[top] +| block.padding[top];
        for (ls.lines) |ln| {
            var line: ?[4]i32 = null;
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind != .box) continue;
                const fb = ls.items[f.item].box;
                if (fb != c and (c.node == null or fb.node != c.node or fb.pseudo != c.pseudo or fb.kind != .@"inline")) continue;
                const r = [4]i32{
                    cx +| f.x +| (if (f.left_edge) fb.border[left] else 0),
                    cy +| ln.top +| f.y +| fb.border[top],
                    cx +| f.x +| f.width -| (if (f.right_edge) fb.border[right] else 0),
                    cy +| ln.top +| f.y +| f.height -| fb.border[bottom],
                };
                line = if (line) |u| .{ @min(u[0], r[0]), @min(u[1], r[1]), @max(u[2], r[2]), @max(u[3], r[3]) } else r;
            }
            if (line) |u| {
                if (e.first == null) e.first = u;
                e.last = u;
            }
        }
    }
};

/// Whether `box` is in the rendered legend (`Box.Flags.legend`) of its
/// containing block `cb`.
fn inLegend(cb: *const Box, box: *const Box) bool {
    var at = box;
    while (at.parent) |p| : (at = p) {
        if (p == cb) return at.flags.legend;
    }
    return false;
}

/// An inset - `top`, `right`, `bottom` or `left` - of `basis`; null for
/// `auto`.
fn insetOf(l: *Layout, size: css.Size, basis: ?i32) ?i32 {
    if (size.kind != .length_percentage) return null;
    if (size.value.kind != .length and basis == null) return null;
    return l.length(size.value, basis orelse 0);
}

/// How far a box positioned relatively is moved, its containing block
/// `width` across and `height` down where that is known.
pub fn relative(l: *Layout, box: *const Box, width: i32, height: ?i32, rtl: bool) [2]i32 {
    const inset = box.style.position.inset;
    const lx = insetOf(l, inset[left], width);
    const rx = insetOf(l, inset[right], width);
    const ty = insetOf(l, inset[top], height);
    const by = insetOf(l, inset[bottom], height);
    var dx: i32 = 0;
    if (rtl) {
        if (rx) |r| dx = -r else if (lx) |v| dx = v;
    } else {
        if (lx) |v| dx = v else if (rx) |r| dx = -r;
    }
    const dy: i32 = if (ty) |t| t else if (by) |b| -b else 0;
    return .{ dx, dy };
}

/// The styles a box placed by anchors is tried with at most: its own
/// and its fallbacks'.
pub const max_candidates = 1 + build.max_tries;

/// A box positioned absolutely, laid out in its containing block and
/// placed in its container: where anchors place it, with the style that
/// fits of its own and its fallbacks', its values worked out by them
/// (`anchor.zig`) - its style given back after.
fn layOut(l: *Layout, w: Waiting) Error!void {
    const box = w.box;
    var base = frameOf(l, w.cb, box);
    if (w.grid_frame) |gf| base = gf.within(base);
    if (!anchor.involved(l, box)) {
        _ = try layOutIn(l, w, base, .{ null, null });
        return;
    }
    l.anchored_any = true;
    if (w.cb) |c| if (c.flags.scrolls) {
        if (try anchor.defaultOf(l, box, c) != null) base = anchor.scrollableFrame(l, c, base);
    };
    const own = box.style;
    defer box.style = own;
    var list: [max_candidates]*const css.Style = undefined;
    const tries = try anchor.candidates(l, box, w.cb, base, &list);
    const mark = l.waiting.len;
    var placed: Placed = undefined;
    var found = false;
    var mid: [2]?i32 = .{ null, null };
    for (tries, 0..) |st, i| {
        var frame = base;
        box.style = try anchor.resolve(l, box, st, w.cb, &frame, &mid);
        placed = try layOutIn(l, w, frame, mid);
        if (tries.len == 1 or anchor.fits(placed.outer, placed.room)) {
            found = true;
            break;
        }
        if (i + 1 < tries.len) l.waiting.len = mark;
    }
    if (!found) {
        // None fits: its own style.
        l.waiting.len = mark;
        var frame = base;
        box.style = try anchor.resolve(l, box, own, w.cb, &frame, &mid);
        placed = try layOutIn(l, w, frame, mid);
    }
    const vis = own.position.position_visibility;
    box.anchor_hidden = vis.no_overflow and !anchor.fits(placed.outer, placed.room);
    // `anchor-valid` (1.72): hidden where what it was laid out by asked
    // for a default anchor there is none of.
    const valid_asked = vis.anchor_valid and l.default_asked;
    if (vis.anchors_visible or valid_asked) {
        if (try anchor.defaultOf(l, box, w.cb)) |a| {
            if (vis.anchors_visible and anchor.anchorHidden(l, a, w.cb)) box.anchor_hidden = true;
        } else if (valid_asked) box.anchor_hidden = true;
    }
}

/// Where a box was put in its frame (`layOutIn`): its margin box, and the
/// room its insets leave it (the inset-modified containing block) - x0,
/// y0, x1, y1.
const Placed = struct { outer: [4]i32, room: [4]i32 };

/// A box positioned absolutely laid out in the frame `frame` and placed
/// in its container; centred on `mid` across and down where it is set
/// (`anchor-center`).
fn layOutIn(l: *Layout, w: Waiting, frame_given: Frame, mid: [2]?i32) Error!Placed {
    const box = w.box;
    const frame = frame_given;
    const st = box.style;
    const inset = st.position.inset;
    const W = frame.width;
    const H = frame.height;
    flow.resolveEdges(l, box, W);
    const bp_x = box.border[left] +| box.border[right] +| box.padding[left] +| box.padding[right];
    const bp_y = box.border[top] +| box.border[bottom] +| box.padding[top] +| box.padding[bottom];
    // The static position, in the frame: where the columns of the
    // multi-column containers it passes show it (`shownIn`).
    const static_at = shownIn(w.container, frame.anchor, w.x, w.y, w.column);
    var static_x = static_at[0] -| frame.x;
    var static_y = static_at[1] -| frame.y;
    // A grid's child: its grid area.
    var area = w.area;
    if (w.in_frame) {
        static_x = 0;
        static_y = 0;
        if (area) |*a| {
            a.width = W;
            a.height = H;
        }
    }
    // The side it is at there: the start of the block it was met in
    // (CSS 2's 10.3.7) - the left of an area it is put in.
    var static_rtl = area == null and w.container.style.text.direction == .rtl;
    if (box.flags.placed_across) {
        const s = staticAcross(l, w, frame);
        static_x = s.x;
        static_y = s.y;
        area = s.area;
        static_rtl = s.rtl;
    }

    const margins = st.edges.margin;
    const ml_auto = margins[left].kind == .auto;
    const mr_auto = margins[right].kind == .auto;
    const mt_auto = margins[top].kind == .auto;
    const mb_auto = margins[bottom].kind == .auto;
    var l_in = insetOf(l, inset[left], W);
    var r_in = insetOf(l, inset[right], W);
    // Insets that leave less than no room: none, the one at the
    // containing block's end side giving way (CSS Position 3's 4.1, as
    // Blink has it; since 1.75).
    if (l_in != null and r_in != null and W -| l_in.? -| r_in.? < 0) {
        if (frame.rtl) l_in = W -| r_in.? else r_in = W -| l_in.?;
    }
    // Where no inset puts it across and its static position is an area:
    // its width solved in the room the area leaves it (`Area.span`), as
    // between insets at the room's sides - its place in the area after.
    var fit_frame = frame;
    var fit_x = static_x;
    var fit_rtl = static_rtl;
    if (area) |a| {
        if (l_in == null and r_in == null) {
            const room = Area.span(a.across, static_x, a.width, W);
            fit_frame.width = room[1];
            fit_x = room[0];
            fit_rtl = false;
        }
    }
    const t_in = insetOf(l, inset[top], H);
    var b_in = insetOf(l, inset[bottom], H);
    if (t_in != null and b_in != null and H -| t_in.? -| b_in.? < 0) b_in = H -| t_in.?;
    // An orthogonal flow: as wide as its content makes it laid out down
    // the room its insets leave it (CSS Writing Modes 3's 7.3), its
    // margins in that room.
    const crossing_kept = l.crossing;
    defer l.crossing = crossing_kept;
    if (frame_mod.crossing(l, box)) {
        var room = @max(0, H -| (t_in orelse 0) -| (b_in orelse 0));
        // No inset down, its static position an area: the room the area
        // leaves as it aligns it - centred, twice the way from its middle
        // to the nearer edge (CSS Align 3's 2.4 for boxes positioned
        // absolutely, as Blink has it; since 1.75).
        if (t_in == null and b_in == null) {
            if (area) |a| {
                const span = Area.span(a.down, static_y, a.height, H);
                room = @max(0, span[1] -| span[0]);
            }
        }
        // Stretched down between its insets - `normal` or `stretch`
        // there, its height `auto` and its greatest none -: as wide along
        // its lines as that room, measured so, as Chrome 159 measures it
        // (css-align's stretch-intrinsic-size-htb-vrl; since 1.76).
        const down: ?css.Alignment = if (t_in != null and b_in != null) alignOf(st.layout.align_self) else null;
        const exact = t_in != null and b_in != null and st.box.height.kind == .auto and st.box.max_height.kind == .none and
            (if (down) |a| a.kind == .stretch else true);
        l.crossing = .{ .box = box, .room = room, .exact = exact };
    }

    // --- across (10.3.7, 10.3.8) ---
    // Its `justify-self` between two insets, its `align-self` between
    // two down (`alignOf`): `stretch` sizes it, `normal` leaves it to
    // CSS 2, any other makes an `auto` size as its content asks.
    const justify: ?css.Alignment = if (l_in != null and r_in != null) alignOf(box.style.layout.justify_self) else null;
    const stretches = if (justify) |j| j.kind == .stretch else false;
    const al: ?css.Alignment = if (t_in != null and b_in != null) alignOf(box.style.layout.align_self) else null;
    const stretches_down = if (al) |a| a.kind == .stretch else false;
    const fits_down = al != null and !stretches_down;
    var replaced_size: ?[2]i32 = null;
    // A picture stretched so, across or down: laid out that high.
    var stretched_picture = false;
    // A colour well, a slider, a progress bar or a meter drawn whole is
    // no replaced element in Blink: between two insets `normal`
    // stretches it as any box (since 1.75).
    const semi = box.field == .color or box.field == .range or box.field == .progress or box.field == .meter;
    const semi_across = semi and l_in != null and r_in != null and justify == null;
    const semi_down = semi and t_in != null and b_in != null and al == null;
    if (box.flags.replaced) {
        replaced_size = flow.replacedSize(l, box, W, H, bp_x, bp_y);
        if ((stretches or semi_across) and st.box.width.kind == .auto) {
            stretched_picture = true;
            const ml: i32 = if (ml_auto) 0 else box.margin[left];
            const mr: i32 = if (mr_auto) 0 else box.margin[right];
            replaced_size = flow.stretchedSize(l, box, W -| l_in.? -| r_in.? -| ml -| mr -| bp_x, W, H, replaced_size.?, bp_x, bp_y);
        }
        if ((stretches_down or semi_down) and st.box.height.kind == .auto) {
            replaced_size = stretchedDown(l, box, H -| t_in.? -| b_in.?, W, H, replaced_size.?, !stretched_picture, bp_x, bp_y);
            stretched_picture = true;
        }
        // `stretch` given: the room its insets leave, its static
        // position for one `auto` (`stretchRoom`).
        if (area == null and st.box.width.kind == .stretch) {
            const ml: i32 = if (ml_auto) 0 else box.margin[left];
            const mr: i32 = if (mr_auto) 0 else box.margin[right];
            replaced_size = flow.stretchedSize(l, box, stretchRoom(W, l_in, r_in, static_x, static_rtl) -| ml -| mr -| bp_x, W, H, replaced_size.?, bp_x, bp_y);
            stretched_picture = true;
        }
        if (area == null and st.box.height.kind == .stretch) {
            replaced_size = stretchedDown(l, box, stretchRoom(H, t_in, b_in, static_y, false), W, H, replaced_size.?, !stretched_picture, bp_x, bp_y);
            stretched_picture = true;
        }
    }
    var given_w: ?i32 = if (replaced_size) |s| s[0] else flow.specifiedSize(l, box, st.box.width, W, bp_x);
    // `width: stretch`: as wide as the room its insets leave, its static
    // position for an `auto` one (`stretchRoom`), its `auto` margins
    // none.
    if (replaced_size == null and area == null and st.box.width.kind == .stretch) {
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        given_w = @max(0, stretchRoom(W, l_in, r_in, static_x, static_rtl) -| ml -| mr -| bp_x);
    } else if (replaced_size == null and area != null and l_in == null and r_in == null and st.box.width.kind == .stretch) {
        // Its static position an area, no inset across: the room that
        // area leaves as it aligns it (`Area.span`), as Chrome 159
        // stretches a box of `justify-self: center` 300 wide about a
        // parent 100 wide 100 from its containing block's start
        // (css-align's justify-self-static-position-auto-width; since
        // html.library 1.76).
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        given_w = @max(0, fit_frame.width -| fit_x -| ml -| mr -| bp_x);
    }
    if (replaced_size == null and given_w == null) {
        // A width of what it holds, and a table's: as wide as that, its
        // margins then as if it were given (CSS Position 3's 4.4).
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        const room = if (area != null and l_in == null and r_in == null) fit_frame.width -| fit_x -| ml -| mr -| bp_x else W -| (l_in orelse 0) -| (r_in orelse 0) -| ml -| mr -| bp_x;
        if (flow.needsSizes(st.box.width)) {
            given_w = flow.specified(l, box, st.box.width, W, bp_x, try flow.intrinsic(l, box), room +| bp_x);
        } else if (box.part == .wrapper and area == null and !stretches) {
            // A table's room no more than its containing block's width
            // - nor more than its insets, or its static position, leave
            // it -, a negative inset giving it no more, as Chrome 159
            // sizes it (Blink's out-of-flow table, css-tables'
            // absolute-tables-008 to -011; since html.library 1.75).
            const from: i32 = l_in orelse (if (r_in == null and !static_rtl) static_x else 0);
            const to: i32 = r_in orelse (if (l_in == null and static_rtl) W -| static_x else 0);
            const held = @min(W -| from -| to, W) -| ml -| mr -| bp_x;
            const sizes = try flow.intrinsic(l, box);
            given_w = @min(@max(sizes.min, held), sizes.max);
        } else if (box.part == .wrapper and area == null) {
            // A table stretched by its `justify-self`: as wide as the
            // room its insets leave, no narrower than its content can be
            // (below), as Chrome 159 stretches it (css-align's
            // table-justify-self-stretch; since html.library 1.76).
            given_w = @max(0, room);
        }
    }
    // A table no narrower than its content can be, whatever width it is
    // given - placed between its insets as that wide, as Chrome 159
    // places it (css-tables' absolute-tables-002; since html.library
    // 1.75).
    if (box.part == .wrapper and replaced_size == null) {
        if (given_w) |gw| given_w = @max(gw, (try flow.intrinsic(l, box)).min);
    }
    // A ratio's width of its height: a height given, or one its insets
    // stretch it to - by `normal` or `stretch` down - where its width is
    // not stretched between its own: by `normal` across where its
    // height is stretched by `stretch` (CSS Position 3's 4.4, CSS Sizing
    // 4's 5.1, Blink's `kStretchImplicit`) - no narrower than its
    // content where its least width is `auto`.
    const ratio = if (replaced_size == null) flow.ratioOf(box) else null;
    if (ratio) |ra| {
        if (given_w == null and st.box.width.kind == .auto) {
            var from = flow.specifiedSize(l, box, st.box.height, H, bp_y);
            if (from == null and st.box.height.kind == .auto and t_in != null and b_in != null and !fits_down and !stretches and
                (l_in == null or r_in == null or justify != null or stretches_down))
            {
                const mt: i32 = if (mt_auto) 0 else box.margin[top];
                const mb: i32 = if (mb_auto) 0 else box.margin[bottom];
                from = @max(0, H -| t_in.? -| b_in.? -| mt -| mb -| bp_y);
            }
            if (from) |h| {
                const least_h = flow.specifiedSize(l, box, st.box.min_height, H, bp_y) orelse 0;
                const most_h: ?i32 = if (st.box.max_height.kind != .none) flow.specifiedSize(l, box, st.box.max_height, H, bp_y) else null;
                var held = h;
                if (most_h) |m| held = @min(held, m);
                held = @max(held, least_h);
                var wide = ra.widthOf(held, bp_x, bp_y);
                if (flow.ratioHoldsContent(box, st.box.min_width)) wide = @max(wide, (try flow.intrinsic(l, box)).min);
                given_w = wide;
            }
        }
    }
    // Shrunk to fit, its content measured within its height where that
    // is known (`flow.intrinsicIn`): the one it is given, or the one its
    // insets stretch it to, as Blink measures it.
    const measure_in: [2]?i32 = .{ H, if (st.box.height.kind == .auto and t_in != null and b_in != null and !fits_down)
        @max(0, H -| t_in.? -| b_in.? -| (if (mt_auto) 0 else box.margin[top]) -| (if (mb_auto) 0 else box.margin[bottom]))
    else
        null };
    // An `auto` width its `justify-self` puts somewhere: as wide as its
    // content asks within the room its insets leave (fit-content) -
    // measured within the height its insets stretch it to, as Chrome 159
    // measures it (css-align's stretch-intrinsic-size-*; since
    // html.library 1.76).
    if (justify != null and !stretches and given_w == null and st.box.width.kind == .auto) {
        const sizes = try flow.intrinsicIn(l, box, measure_in[0], measure_in[1]);
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        given_w = @min(@max(sizes.min, W -| l_in.? -| r_in.? -| ml -| mr -| bp_x), sizes.max);
    }
    var across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x, measure_in);
    if (replaced_size == null) {
        // A least or greatest width of a keyword: what its content asks,
        // fit-content's in the room its insets leave, `stretch`'s that
        // room, as Chrome 159 holds it in (keyword-sizes-on-abspos;
        // since html.library 1.76).
        var limit_sizes: ?flow.Sizes = null;
        if (flow.needsSizes(st.box.min_width) or flow.needsSizes(st.box.max_width)) limit_sizes = try flow.intrinsicIn(l, box, measure_in[0], measure_in[1]);
        const limit_ml: i32 = if (ml_auto) 0 else box.margin[left];
        const limit_mr: i32 = if (mr_auto) 0 else box.margin[right];
        const limit_room = stretchRoom(W, l_in, r_in, static_x, static_rtl) -| limit_ml -| limit_mr;
        const fill_w: i32 = @max(0, limit_room -| bp_x);
        var most: ?i32 = if (st.box.max_width.kind == .stretch) fill_w else if (st.box.max_width.kind != .none) flow.specified(l, box, st.box.max_width, W, bp_x, limit_sizes, limit_room) else null;
        var least = if (st.box.min_width.kind == .stretch) fill_w else flow.specified(l, box, st.box.min_width, W, bp_x, limit_sizes, limit_room);
        if (flow.transferredWidths(l, box, H)) |t| flow.withTransferred(&least, &most, t);
        if (most) |m| {
            if (across.width > m) {
                given_w = m;
                across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x, measure_in);
            }
        }
        if (least) |m| {
            if (across.width < m) {
                given_w = m;
                across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x, measure_in);
            }
        }
    }

    // Put between its insets by its `justify-self`, where no `auto`
    // margin takes what is left.
    const outer_frame = frame_mod.outerOf(l, box);
    const open = openSides(l, w, frame);
    if (justify) |j| {
        if (!ml_auto and !mr_auto) {
            const start: Share = if (frame.rtl) .end else .start;
            const outer = across.margin_left +| across.width +| bp_x +| across.margin_right;
            const held: [2]i32 = if (frame.bounds) |b| .{ b[0], b[1] } else .{ 0, W };
            across.x = if (mid[0]) |m| centredOn(m, j.overflow, start, open[0], W, l_in.?, r_in.?, outer, held) else between(sideOf(j, box, outer_frame, 0, frame.rtl), j.overflow, start, open[0], W, l_in.?, r_in.?, outer, held);
        }
    }

    // Put in its area where no inset puts it.
    if (area) |a| {
        if (l_in == null and r_in == null) {
            const outer = across.margin_left +| across.width +| bp_x +| across.margin_right;
            across.x = Area.place(a.across, a.safe_across, static_x, a.width, W, outer);
        }
    }

    // --- its content, at that width; down (10.6.4, 10.6.5) ---
    var forced: ?i32 = null;
    const given_h: ?i32 = if (replaced_size) |s| s[1] else flow.specifiedSize(l, box, st.box.height, H, bp_y);
    // An `auto` height stretched between its insets by `normal` or
    // `stretch` down - a ratio's by `stretch` alone, else its ratio makes
    // it of its width; a table's by `stretch` alone, as Chrome 158 has
    // them (Blink's `kStretchImplicit`) -, not by what else puts it
    // there; `height: stretch` whatever puts it there; not a height of
    // what it holds.
    const table = box.part == .wrapper;
    const stretched = st.box.height.kind == .stretch or (!fits_down and (stretches_down or (ratio == null and !table)));
    if (given_h == null and replaced_size == null and area == null and st.box.height.kind == .stretch and (t_in == null or b_in == null)) {
        // `height: stretch` with an `auto` inset: down to its static
        // position for it (`stretchRoom`).
        const mt: i32 = if (mt_auto) 0 else box.margin[top];
        const mb: i32 = if (mb_auto) 0 else box.margin[bottom];
        forced = @max(0, stretchRoom(H, t_in, b_in, static_y, false) -| mt -| mb -| bp_y);
    }
    if (given_h == null and t_in != null and b_in != null and replaced_size == null and !flow.needsSizes(st.box.height) and stretched) {
        const mt: i32 = if (mt_auto) 0 else box.margin[top];
        const mb: i32 = if (mb_auto) 0 else box.margin[bottom];
        forced = @max(0, H -| t_in.? -| b_in.? -| mt -| mb -| bp_y);
        // A table's less its table box's borders and paddings, which its
        // wrapper's hold (`.item` below).
        if (table) forced = @max(0, forced.? -| (try table_mod.edgesOf(l, box, W))[1]);
    }
    if (stretched_picture) forced = given_h;
    const saved_margin = box.margin;
    // A least or greatest height of `stretch`: the room its insets leave,
    // its static position for an `auto` one (`stretchRoom`), less its
    // margins - its height held in by that, laid out first where what it
    // holds makes it (`flow.layoutBlock` leaves them to this), as Chrome
    // 159 holds it in (keyword-sizes-on-abspos; since html.library 1.76).
    if (replaced_size == null and area == null and (st.box.min_height.kind == .stretch or st.box.max_height.kind == .stretch)) {
        const fill_mt: i32 = if (mt_auto) 0 else box.margin[top];
        const fill_mb: i32 = if (mb_auto) 0 else box.margin[bottom];
        const fill_h: i32 = @max(0, stretchRoom(H, t_in, b_in, static_y, false) -| fill_mt -| fill_mb -| bp_y);
        var held = forced orelse given_h;
        if (held == null) {
            const waiting_mark = l.waiting.len;
            _ = try flow.layoutBlock(l, box, .{ .width = across.width +| bp_x, .exact = true, .percent_basis = W, .height = H, .rtl = st.text.direction == .rtl });
            l.waiting.len = waiting_mark;
            box.margin = saved_margin;
            held = box.height -| bp_y;
        }
        // Held in by both, the least winning (CSS 2's 10.7): a length
        // beside a `stretch` too, which `flow.layoutBlock` then leaves
        // as it is - Chrome 159 makes a box of `min-height: stretch` 100
        // and `max-height: 50px` 100 high.
        const lo: i32 = if (st.box.min_height.kind == .stretch) fill_h else flow.specified(l, box, st.box.min_height, H, bp_y, null, 0) orelse 0;
        const hi: ?i32 = if (st.box.max_height.kind == .stretch) fill_h else if (st.box.max_height.kind == .none) null else flow.specified(l, box, st.box.max_height, H, bp_y, null, 0);
        var h = held.?;
        if (hi) |m| h = @min(h, m);
        forced = @max(h, lo);
    }
    if (forced != null and flow.needsSizes(st.box.max_height)) {
        // At most as high as what it holds.
        const waiting_mark = l.waiting.len;
        _ = try flow.layoutBlock(l, box, .{ .width = across.width +| bp_x, .exact = true, .percent_basis = W, .height = H, .rtl = st.text.direction == .rtl });
        l.waiting.len = waiting_mark;
        forced = @min(forced.?, box.height -| bp_y);
        box.margin = saved_margin;
    }
    _ = try flow.layoutBlock(l, box, .{
        .width = across.width +| bp_x,
        .exact = true,
        .percent_basis = W,
        .height = H,
        .forced_height = forced,
        .rtl = st.text.direction == .rtl,
        // A table stretched down: as high as that, as a flex item's is.
        .item = table and forced != null,
    });
    box.margin = saved_margin;
    box.margin[left] = across.margin_left;
    box.margin[right] = across.margin_right;
    const h = box.height;
    var mt: i32 = if (mt_auto) 0 else saved_margin[top];
    var mb: i32 = if (mb_auto) 0 else saved_margin[bottom];
    var y: i32 = 0;
    if (t_in == null and b_in == null) {
        y = static_y;
        if (area) |a| y = Area.place(a.down, a.safe_down, static_y, a.height, H, mt +| h +| mb);
    } else if (t_in == null) {
        y = H -| b_in.? -| mb -| h -| mt;
    } else {
        y = t_in.?;
        if (b_in != null and (mt_auto or mb_auto)) {
            // Shared in the room its insets leave, none where they leave
            // less (`between`).
            const left_over = @max(0, H -| t_in.? -| b_in.?) -| h;
            if (mt_auto and mb_auto) {
                mt = @divTrunc(left_over, 2);
                mb = left_over -| mt;
            } else if (mt_auto) {
                mt = left_over -| mb;
            } else {
                mb = left_over -| mt;
            }
        } else if (al) |a| {
            // Put between its insets by its `align-self`, where no `auto`
            // margin takes what is left.
            const held: [2]i32 = if (frame.bounds) |b| .{ b[2], b[3] } else .{ 0, H };
            y = if (mid[1]) |m| centredOn(m, a.overflow, .start, open[1], H, t_in.?, b_in.?, mt +| h +| mb, held) else between(sideOf(a, box, outer_frame, 1, false), a.overflow, .start, open[1], H, t_in.?, b_in.?, mt +| h +| mb, held);
        }
    }
    box.margin[top] = mt;
    box.margin[bottom] = mb;
    const placed = Placed{
        .outer = .{ across.x, y, across.x +| across.margin_left +| across.width +| bp_x +| across.margin_right, y +| mt +| h +| mb },
        .room = .{ l_in orelse 0, t_in orelse 0, W -| (r_in orelse 0), H -| (b_in orelse 0) },
    };
    if (box.flags.placed_across) {
        // Kept from its containing block's border box, in that block's
        // frame, till the page is put onto the physical frame
        // (`frame.placeBack`).
        box.x = frame.x +| across.x +| across.margin_left;
        box.y = frame.y +| y +| mt;
        return placed;
    }
    // Placed in its container - the box its place is kept in -: the
    // frame's place there, and its own in the frame.
    const container_in_anchor = originIn(w.container, frame.anchor);
    box.x = frame.x -| container_in_anchor[0] +| across.x +| across.margin_left;
    box.y = frame.y -| container_in_anchor[1] +| y +| mt;
    return placed;
}

/// A box positioned absolutely's `justify-self` or `align-self` `al`
/// between two insets, as Chrome 158 has it (CSS Align 3's 6.1, CSS
/// Position 3's 4.4): its own - `auto` is `normal` here, whatever its
/// parent's `justify-items` or `align-items`, in a flex container and a
/// grid too -; null for `normal`, which leaves it where CSS 2 puts it.
fn alignOf(al: css.Alignment) ?css.Alignment {
    return switch (al.kind) {
        .auto, .normal, .legacy => null,
        else => al,
    };
}

/// The side along axis `axis` of the frame `outer` it is laid out in -
/// x across (0), y down (1) - that alignment `al` puts a box at, `start`
/// the low one: its containing block's start - the right of x where
/// `rtl` -, for `start`, `flex-start`, `flow-start`, `stretch` and a
/// first baseline; its end for `end`, `flex-end`, `flow-end` and a last
/// baseline; the middle for `center` and `anchor-center` (no anchor);
/// `left` and `right` of the line, whichever way it runs; `self-start`
/// and `self-end` by the box's own sides along it (`selfTurned`).
fn sideOf(al: css.Alignment, box: *const Box, outer: box_mod.Frame, axis: usize, rtl: bool) Share {
    const start: Share = if (axis == 0 and rtl) .end else .start;
    return switch (al.kind) {
        .center, .anchor_center => .center,
        .end, .flex_end, .flow_end, .last_baseline => flipShare(start),
        .left => .start,
        .right => .end,
        .self_start => if (selfTurned(box, outer, axis)) .end else .start,
        .self_end => if (selfTurned(box, outer, axis)) .start else .end,
        else => start,
    };
}

/// Whether a box's own start side along axis `axis` of the frame `outer`
/// it is laid out in is at that axis's high end: its block's start
/// where its blocks run along it - the right in `vertical-rl` -, its
/// lines' start by its direction where they do - an orthogonal box's.
fn selfTurned(box: *const Box, outer: box_mod.Frame, axis: usize) bool {
    const own = box_mod.Frame.of(box.style.text.writing_mode);
    const lie = frame_mod.axisFrom(own, outer, axis);
    return lie.flipped != (lie.axis == 0 and box.style.text.direction == .rtl);
}

/// The sides of its frame - across, then down; each its low side, then
/// its high one - past which a box between two insets may stick out,
/// its default overflow alignment moving it back past none (`between`),
/// as Chrome 158 has them (Blink's scroll directions): those its
/// containing block's scrollable overflow runs past where it scrolls -
/// its end sides by its writing mode and direction, but a flex
/// container's start side along its main axis where that is reversed,
/// and across it where its lines wrap in reverse (Blink's
/// `GetOverflowConverter`) -; the initial containing block's end sides;
/// none of the viewport's, nor of a block that does not scroll - one
/// that clips alone.
fn openSides(l: *const Layout, w: Waiting, frame: Frame) [2][2]bool {
    var inline_start = false;
    var inline_end = true;
    var block_start = false;
    var block_end = true;
    if (w.cb) |c| {
        if (c.kind == .@"inline" or !c.flags.scrolls) return .{ .{ false, false }, .{ false, false } };
        if (box_mod.isFlexContainer(c)) {
            // Its axes as `flex.zig` takes them, `-webkit-box`'s too -
            // reversed by `-webkit-box-direction` (1.55).
            const lay = c.style.layout;
            const dir = flex.direction(lay);
            const reversed = dir == .row_reverse or dir == .column_reverse;
            const wrap_reverse = lay.flex_wrap == .wrap_reverse and !lay.webkit_box;
            const column = dir == .column or dir == .column_reverse;
            if (if (column) reversed else wrap_reverse) {
                block_start = true;
                block_end = false;
            }
            if (if (column) wrap_reverse else reversed) {
                inline_start = true;
                inline_end = false;
            }
        }
    } else if (w.box.out == .fixed) {
        // In an area (`position-area`), the viewport's end sides where
        // the page reaches past it, which scrolls then, as Chrome 159
        // has them; else none.
        const root = l.root orelse return .{ .{ false, false }, .{ false, false } };
        if (frame.bounds == null) return .{ .{ false, false }, .{ false, false } };
        var reach = [2]i32{ root.x +| root.width +| root.margin[right], root.y +| root.height +| root.margin[bottom] };
        var at = root.first;
        while (at) |c| : (at = c.next) {
            if (c.kind == .text or c.out != .none) continue;
            reach[0] = @max(reach[0], root.x +| c.x +| c.width +| c.margin[right]);
            reach[1] = @max(reach[1], root.y +| c.y +| c.height +| c.margin[bottom]);
        }
        const wide = reach[0] > l.viewport_width;
        const high = reach[1] > l.viewport_height;
        return .{ if (frame.rtl) .{ wide, false } else .{ false, wide }, .{ false, high } };
    }
    const across: [2]bool = if (frame.rtl) .{ inline_end, inline_start } else .{ inline_start, inline_end };
    return .{ across, .{ block_start, block_end } };
}

/// Where `anchor-center` puts a box's margin box, `outer` long, between
/// its insets: centred on `mid` (the anchor's centre), moved in to stay
/// in the room they leave where it fits there but for `unsafe`; where it
/// does not, held in that room and its containing block together as
/// `between` holds it (Chrome 159).
fn centredOn(mid: i32, overflow: css.OverflowPosition, start: Share, open: [2]bool, length: i32, lo_in: i32, hi_in: i32, outer: i32, held: [2]i32) i32 {
    const free = length -| lo_in -| hi_in -| outer;
    const at = mid -| @divTrunc(outer, 2);
    if (overflow == .unsafe) return at;
    if (free >= 0) return std.math.clamp(at, lo_in, lo_in +| free);
    if (overflow == .safe) return between(.center, overflow, start, open, length, lo_in, hi_in, outer, held);
    return holdIn(at, start, open, length, lo_in, hi_in, outer, held);
}

/// A margin box `outer` long at `at`, longer than the room its insets
/// leave, moved in to stay in that room and its containing block
/// together - at the block's start where it is longer than both -, but
/// for the sides `open` (`between`).
fn holdIn(at_given: i32, start: Share, open: [2]bool, length: i32, lo_in: i32, hi_in: i32, outer: i32, held: [2]i32) i32 {
    var at = at_given;
    const lo: ?i32 = if (open[0]) null else @min(held[0], lo_in);
    const hi: ?i32 = if (open[1]) null else @max(held[1], length -| hi_in);
    if (start == .end) {
        if (lo) |v| at = @max(at, v);
        if (hi) |v| at = @min(at, v -| outer);
    } else {
        if (hi) |v| at = @min(at, v -| outer);
        if (lo) |v| at = @max(at, v);
    }
    return at;
}

/// Where alignment puts a box positioned absolutely between two insets
/// along one side of its frame, `length` long: its margin box, `outer`
/// long, at the side `side` - `start` the low one - of the room its
/// insets `lo_in_given` and `hi_in_given` leave it (the inset-modified
/// containing block) - none where they leave less, the inset at its
/// containing block's end side giving way -; its margin box's low edge.
/// Where it is the longer: it sticks out at the side it is put at where
/// `unsafe`; goes at its containing block's start side `start` where
/// `safe`; else - the default - is moved in to stay in that room and
/// its containing block together, at the block's start where it is
/// longer than both, but for the sides `open` (`openSides`, low then
/// high), which hold it in nowhere (Blink's `ComputeInsets`). `held`:
/// the containing block's low and high sides in the frame - other than
/// 0 and `length` in a frame cut to an area (`Frame.bounds`).
fn between(side: Share, overflow: css.OverflowPosition, start: Share, open: [2]bool, length: i32, lo_in_given: i32, hi_in_given: i32, outer: i32, held: [2]i32) i32 {
    // A room of less than none: none, its end side's inset giving way.
    var lo_in = lo_in_given;
    var hi_in = hi_in_given;
    if (length -| lo_in -| hi_in < 0) {
        if (start == .end) lo_in = length -| hi_in else hi_in = length -| lo_in;
    }
    const free = length -| lo_in -| hi_in -| outer;
    if (free < 0 and overflow == .safe) return if (start == .end) lo_in +| free else lo_in;
    var at = switch (side) {
        .start => lo_in,
        .center => lo_in +| @divTrunc(free, 2),
        .end => lo_in +| free,
    };
    if (free < 0 and overflow == .none) {
        const lo: ?i32 = if (open[0]) null else @min(held[0], lo_in);
        const hi: ?i32 = if (open[1]) null else @max(held[1], length -| hi_in);
        // The block's start side last, which keeps it then.
        if (start == .end) {
            if (lo) |v| at = @max(at, v);
            if (hi) |v| at = @min(at, v -| outer);
        } else {
            if (hi) |v| at = @min(at, v -| outer);
            if (lo) |v| at = @max(at, v);
        }
    }
    return at;
}

/// A picture of the size `size` stretched down between its insets by
/// its `align-self`, as Chrome 158 stretches it: its content height the
/// room `room` they leave less its margins - an `auto` one none -,
/// borders and paddings, held in by its least and greatest heights (of
/// `H`); where `through` - its width `auto` and not stretched across -
/// as wide as its ratio makes that, held in by its least and greatest
/// widths (of `W`) alone.
fn stretchedDown(l: *Layout, box: *Box, room: i32, W: i32, H: i32, size: [2]i32, through: bool, bp_x: i32, bp_y: i32) [2]i32 {
    const st = box.style;
    const margins = st.edges.margin;
    const mt: i32 = if (margins[top].kind == .auto) 0 else box.margin[top];
    const mb: i32 = if (margins[bottom].kind == .auto) 0 else box.margin[bottom];
    var h: i32 = @max(0, room -| mt -| mb -| bp_y);
    if (st.box.max_height.kind != .none) {
        if (flow.specifiedSize(l, box, st.box.max_height, H, bp_y)) |m| h = @min(h, m);
    }
    if (flow.specifiedSize(l, box, st.box.min_height, H, bp_y)) |m| h = @max(h, m);
    var w = size[0];
    if (through and st.box.width.kind == .auto) {
        if (flow.throughRatio(l, box, h, true)) |wide| {
            w = wide;
            if (st.box.max_width.kind != .none) {
                if (flow.specifiedSize(l, box, st.box.max_width, W, bp_x)) |m| w = @min(w, m);
            }
            if (flow.specifiedSize(l, box, st.box.min_width, W, bp_x)) |m| w = @max(w, m);
        }
    }
    return .{ w, h };
}

/// The room along an axis `size` long that a box sized `stretch` fills
/// between its insets `start` and `end`: an `auto` one at its static
/// position `static` where that is on its side - the start, or the end
/// where `from_end` -, at the containing block's edge on the other (CSS
/// Position 3's 4.1 inset-modified containing block, as Chrome 159 has
/// it).
fn stretchRoom(size: i32, start: ?i32, end: ?i32, static: i32, from_end: bool) i32 {
    const lo = start orelse if (from_end) 0 else static;
    const hi = end orelse if (from_end) size -| static else 0;
    return @max(0, size -| lo -| hi);
}

/// The static position of a box placed across frames (`frame.zig`) in
/// its containing block's `frame`: the area it has in the block it was
/// met in - a point where none, at its start sides there -, put into
/// that block's frame, the sides it goes at turned with it (as Blink
/// turns them, CSS Position 3's 4.1). `rtl`: a point it is put at the
/// left of.
fn staticAcross(l: *Layout, w: Waiting, frame: Frame) struct { x: i32, y: i32, area: Area, rtl: bool } {
    const met: Area = w.area orelse .{ .width = 0, .height = 0, .across = if (w.container.style.text.direction == .rtl) .end else .start };
    const r = frame_mod.toAnchor(l, w.container, .{ .x = w.x, .y = w.y, .width = met.width, .height = met.height }, frame.anchor);
    const from = w.container.frame;
    const to = if (frame.anchor) |a| a.frame else l.principal;
    const shares = [2]Share{ met.across, met.down };
    const safe = [2]?Share{ met.safe_across, met.safe_down };
    var a = Area{ .width = r.width, .height = r.height };
    inline for (.{ 0, 1 }) |axis| {
        const m = frame_mod.axisFrom(from, to, axis);
        const share = if (m.flipped) flipShare(shares[m.axis]) else shares[m.axis];
        const fallback: ?Share = if (safe[m.axis]) |s| (if (m.flipped) flipShare(s) else s) else null;
        if (axis == 0) {
            a.across = share;
            a.safe_across = fallback;
        } else {
            a.down = share;
            a.safe_down = fallback;
        }
    }
    const x = r.x -| frame.x;
    const rtl = a.width == 0 and a.across == .end;
    return .{ .x = x, .y = r.y -| frame.y, .area = a, .rtl = rtl };
}

fn flipShare(s: Share) Share {
    return switch (s) {
        .start => .end,
        .center => .center,
        .end => .start,
    };
}

/// What CSS 2's 10.3.7 makes of a box positioned absolutely across its
/// frame: its margin box's left edge from the frame's, its content width
/// and its margins.
const Across = struct { x: i32, width: i32, margin_left: i32, margin_right: i32 };

fn solveAcross(l: *Layout, box: *Box, frame: Frame, width_in: ?i32, l_in: ?i32, r_in: ?i32, ml_auto: bool, mr_auto: bool, static_x: i32, static_rtl: bool, bp: i32, measure_in: [2]?i32) Error!Across {
    const W = frame.width;
    var ml: i32 = if (ml_auto) 0 else box.margin[left];
    var mr: i32 = if (mr_auto) 0 else box.margin[right];
    var left_v = l_in;
    var right_v = r_in;
    var width = width_in;
    if (left_v == null and right_v == null and width == null) {
        // Its static position on the side it starts at.
        if (static_rtl) right_v = W -| static_x else left_v = static_x;
    } else if (left_v != null and right_v != null and width == null and (ml_auto or mr_auto)) {
        // Between its insets, its `auto` margins none; then as if that
        // width were given - wider than the room, they go below none
        // (since 1.75).
        width = @max(0, W -| left_v.? -| right_v.? -| ml -| mr -| bp);
    }
    if (left_v != null and right_v != null and width != null) {
        const left_over = W -| left_v.? -| right_v.? -| width.? -| bp;
        if (ml_auto and mr_auto) {
            if (left_over >= 0) {
                ml = @divTrunc(left_over, 2);
                mr = left_over -| ml;
            } else if (frame.rtl) {
                ml = left_over;
                mr = 0;
            } else {
                ml = 0;
                mr = left_over;
            }
        } else if (ml_auto) {
            ml = left_over -| mr;
        } else if (mr_auto) {
            mr = left_over -| ml;
        }
        // Over-constrained: the end inset gives way.
        const x = if (frame.rtl) W -| right_v.? -| mr -| (width.? +| bp) -| ml else left_v.?;
        return .{ .x = x, .width = width.?, .margin_left = ml, .margin_right = mr };
    } else if (left_v == null and right_v == null) {
        // A width given: its static position on its start side.
        if (static_rtl) right_v = W -| static_x else left_v = static_x;
    }
    if (width == null and left_v != null and right_v != null) {
        // Between its insets.
        width = @max(0, W -| left_v.? -| right_v.? -| ml -| mr -| bp);
    } else if (width == null) {
        // Shrink to fit, in the room the inset given leaves.
        const sizes = try flow.intrinsicIn(l, box, measure_in[0], measure_in[1]);
        const room = W -| (left_v orelse 0) -| (right_v orelse 0) -| ml -| mr -| bp;
        width = @min(@max(sizes.min, room), sizes.max);
    }
    const w = width.?;
    const x = if (left_v) |v| v else W -| right_v.? -| mr -| (w +| bp) -| ml;
    return .{ .x = x, .width = w, .margin_left = ml, .margin_right = mr };
}

// --- sticky ---------------------------------------------------------------

/// The boxes positioned `sticky` inside `box`, each told how it is held
/// as its scroll container is scrolled (`Sticky`): where it is and
/// where its containing block's content box is in the container's
/// content, from the top left of its scrollport with nothing scrolled,
/// and its insets, of its scrollport's size. The viewport is the scroll
/// container of those in none (`viewport` wide and high).
pub fn settleSticky(l: *Layout, box: *Box) Error!void {
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .text or c.kind == .line_break) continue;
        if (c.style.layout.position == .sticky and c.out == .none and c.kind != .@"inline") try settleOne(l, c);
        try settleSticky(l, c);
    }
}

fn settleOne(l: *Layout, box: *Box) Error!void {
    // Its scroll container: the nearest box above it that scrolls, up
    // its containing blocks - from one positioned absolutely or `fixed`
    // on at its containing block, the viewport for none (Blink's
    // `ContainingScrollContainer`; since 1.75).
    var scroller: ?*Box = null;
    var in_fixed = false;
    var at = box.parent;
    while (at) |a| {
        if (a.flags.scrolls and a.scroll != null) {
            scroller = a;
            break;
        }
        if (a.out.absolutely()) {
            const up = containingBlockOf(a);
            if (a.out == .fixed and up == null) in_fixed = true;
            at = up;
        } else at = a.parent;
    }
    var port = [4]i32{ 0, 0, l.viewport_width, l.viewport_height };
    if (scroller) |s| {
        const sp = s.scrollport();
        const o = originIn(s, null);
        port = .{ o[0] +| sp[0], o[1] +| sp[1], sp[2], sp[3] };
    }
    const own = originIn(box, null);
    const cb = containerOf(box) orelse return;
    const cbo = originIn(cb, null);
    const s = l.pool.create(box_mod.Sticky) orelse return error.OutOfMemory;
    s.* = .{
        .scroller = scroller,
        .fixed = scroller == null and in_fixed,
        .x = own[0] -| port[0],
        .y = own[1] -| port[1],
        .width = box.width,
        .height = box.height,
        .cb_x = cbo[0] +| cb.border[left] +| cb.padding[left] -| port[0],
        .cb_y = cbo[1] +| cb.border[top] +| cb.padding[top] -| port[1],
        .cb_width = cb.contentWidth(),
        .cb_height = cb.contentHeight(),
    };
    // Its containing block its scroll container: what that holds as far
    // as it scrolls, less its padding, as Chrome has it (since 1.49).
    if (scroller != null and scroller.? == cb) {
        if (cb.scroll) |sc| {
            const sp = cb.scrollport();
            s.cb_width = @max(s.cb_width, sc.width -| (sp[2] -| s.cb_width));
            s.cb_height = @max(s.cb_height, sc.height -| (sp[3] -| s.cb_height));
        }
    }
    const inset = box.style.position.inset;
    s.inset[top] = insetOf(l, inset[top], port[3]);
    s.inset[bottom] = insetOf(l, inset[bottom], port[3]);
    s.inset[left] = insetOf(l, inset[left], port[2]);
    s.inset[right] = insetOf(l, inset[right], port[2]);
    box.sticky = s;
}

/// How far a box positioned `sticky` is moved as its scroll container
/// is scrolled now (CSS Position 3's 3.4): no nearer its scrollport's
/// edges than its insets, as far as its containing block lets it go -
/// the start side's inset over the end side's. The viewport, scrolled
/// and as large as `viewport` says, is the container of one in none.
pub fn stickyOffset(box: *const Box, viewport: [4]i32) [2]i32 {
    const s = box.sticky orelse return .{ 0, 0 };
    var scroll = [2]i32{ viewport[0], viewport[1] };
    var port = [2]i32{ viewport[2], viewport[3] };
    if (s.fixed) scroll = .{ 0, 0 };
    if (s.scroller) |sc| {
        const st = sc.scroll orelse return .{ 0, 0 };
        scroll = .{ st.x, st.y };
        const sp = sc.scrollport();
        port = .{ sp[2], sp[3] };
    }
    return .{
        along(s.x, s.width, s.cb_x, s.cb_x +| s.cb_width, scroll[0], port[0], s.inset[left], s.inset[right]),
        along(s.y, s.height, s.cb_y, s.cb_y +| s.cb_height, scroll[1], port[1], s.inset[top], s.inset[bottom]),
    };
}

/// A sticky box's move along one side: its place `at` and length, its
/// containing block from `from` to `to`, the scrollport `port` long and
/// scrolled `scroll`, the insets at its start and end.
fn along(at: i32, length: i32, from: i32, to: i32, scroll: i32, port: i32, start: ?i32, end: ?i32) i32 {
    var d: i32 = 0;
    if (end) |e| {
        const limit = scroll +| port -| e;
        if (at +| length > limit) d = @min(0, @max(limit -| (at +| length), from -| at));
    }
    if (start) |s| {
        const limit = scroll +| s;
        if (at +| d < limit) d = @max(d, @min(limit -| at, to -| (at +| length)));
    }
    return d;
}
