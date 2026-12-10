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
//! neither inset gives at its static position; between two insets, its
//! own `justify-self` puts it across, as Chrome 158 has it. It begins a
//! formatting context of its own. Its place is kept, as every box's, in
//! the border box of the box it is in in the tree.
//!
//! **Sticky**, a box is laid out as one that is not positioned; how far
//! it is moved is a matter of how far its scroll container is scrolled
//! when it is drawn (`paint.zig`).

const std = @import("std");
const css = @import("sdk").css;
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const frame_mod = @import("frame.zig");
const memory_mod = @import("../memory.zig");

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
    return b.flags.positioned or holdsFixed(b) or b.style.layout.will_change.absolute_container;
}

/// Whether a box is the containing block of those positioned `fixed`
/// inside it: a transform - `translate`, `rotate`, `scale` and an
/// offset path too -, a `perspective` or `transform-style: preserve-3d`
/// (CSS Transforms 2's 9, 10), a filter, `will-change` naming one, layout
/// or paint containment (CSS Contain 2's 3.2, 3.4).
pub fn holdsFixed(b: *const Box) bool {
    const e = b.style.effects;
    return b.style.box.transform_count > 0 or !e.translate.none or !e.rotate.none or !e.scale.none or
        b.kind != .@"inline" and (!e.perspective.none or e.transform_style == .preserve_3d) or
        e.offset_path.kind != .none or b.style.box.filter_count > 0 or b.style.layout.will_change.fixed_container or
        box_mod.layoutContained(b);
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
        .end, .flex_end, .last_baseline => .end,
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
        .end, .flex_end, .right, .last_baseline => .end,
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

/// The box whose padding box is the containing block of a box
/// positioned absolutely or `fixed`: null for the initial containing
/// block, or the viewport.
pub fn containingBlockOf(box: *const Box) ?*Box {
    var at = box.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind == .text) continue;
        const holds = if (box.out == .fixed) holdsFixed(a) else holdsAbsolute(a);
        if (holds) return a;
    }
    return null;
}

/// The boxes put aside from `mark` on that wait for `cb`, laid out now
/// that it is: those whose containing block it is, and those whose
/// containing block is an inline box on its lines (`lines`). The last
/// put aside of a box laid out twice is the one taken.
pub fn layOutWaiting(l: *Layout, cb: *Box, mark: usize, lines: bool) Error!void {
    var i = l.waiting.len;
    while (i > mark) {
        i -|= 1;
        const w = l.waiting.items()[i];
        const mine = if (w.cb) |c| c == cb or (lines and c.kind == .@"inline" and containerOf(c) == cb) else false;
        if (!mine) continue;
        l.waiting.orderedRemove(i);
        // A box put aside again later was taken already.
        var seen = false;
        for (l.waiting.items()[mark..]) |other| {
            if (other.box == w.box and other.cb == w.cb) seen = true;
        }
        if (seen) continue;
        try layOut(l, w);
    }
}

/// Those whose containing block is the initial one or the viewport, or
/// the root: laid out after the root, which is placed.
pub fn layOutAtRoot(l: *Layout, root: *Box) Error!void {
    var i = l.waiting.len;
    while (i > 0) {
        i -|= 1;
        const w = l.waiting.items()[i];
        if (w.cb != null and w.cb != root) continue;
        l.waiting.orderedRemove(i);
        var seen = false;
        for (l.waiting.items()) |other| {
            if (other.box == w.box) seen = true;
        }
        if (seen) continue;
        try layOut(l, w);
    }
    l.waiting.clear();
}

/// The nearest box above `b` that is not an inline box: the one whose
/// border box its place is kept in.
pub fn containerOf(b: *const Box) ?*Box {
    var at = b.parent;
    while (at) |a| : (at = a.parent) {
        if (a.kind != .@"inline" and a.kind != .text) return a;
    }
    return null;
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
const Frame = struct {
    anchor: ?*const Box,
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    rtl: bool,
};

fn frameOf(l: *Layout, cb: ?*Box) Frame {
    const c = cb orelse return .{ .anchor = null, .x = 0, .y = 0, .width = l.viewport_width, .height = l.viewport_height, .rtl = if (l.root) |r| r.style.text.direction == .rtl else false };
    const rtl = c.style.text.direction == .rtl;
    if (c.kind == .@"inline") {
        // The parts of the inline box on its lines, put end to end: from
        // the padding box of the first to that of the last.
        const block = containerOf(c) orelse return .{ .anchor = null, .x = 0, .y = 0, .width = 0, .height = 0, .rtl = rtl };
        const ls = block.lines orelse return .{ .anchor = block, .x = 0, .y = 0, .width = 0, .height = 0, .rtl = rtl };
        var x0: i32 = std.math.maxInt(i32);
        var y0: i32 = std.math.maxInt(i32);
        var x1: i32 = std.math.minInt(i32);
        var y1: i32 = std.math.minInt(i32);
        const cx = block.border[left] +| block.padding[left];
        const cy = block.border[top] +| block.padding[top];
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind != .box or ls.items[f.item].box != c) continue;
                const fx = cx +| f.x +| (if (f.left_edge) c.border[left] else 0);
                const fy = cy +| ln.top +| f.y +| c.border[top];
                const fr = cx +| f.x +| f.width -| (if (f.right_edge) c.border[right] else 0);
                const fb = cy +| ln.top +| f.y +| f.height -| c.border[bottom];
                x0 = @min(x0, fx);
                y0 = @min(y0, fy);
                x1 = @max(x1, fr);
                y1 = @max(y1, fb);
            }
        }
        if (x0 > x1) return .{ .anchor = block, .x = cx, .y = cy, .width = 0, .height = 0, .rtl = rtl };
        return .{ .anchor = block, .x = x0, .y = y0, .width = x1 -| x0, .height = y1 -| y0, .rtl = rtl };
    }
    return .{
        .anchor = c,
        .x = c.border[left],
        .y = c.border[top],
        .width = @max(0, c.width -| c.border[left] -| c.border[right]),
        .height = @max(0, c.height -| c.border[top] -| c.border[bottom]),
        .rtl = rtl,
    };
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

/// A box positioned absolutely, laid out in its containing block and
/// placed in its container.
fn layOut(l: *Layout, w: Waiting) Error!void {
    const box = w.box;
    var frame = frameOf(l, w.cb);
    if (w.grid_frame) |gf| frame = gf.within(frame);
    const st = box.style;
    const inset = st.position.inset;
    const W = frame.width;
    const H = frame.height;
    flow.resolveEdges(l, box, W);
    const bp_x = box.border[left] +| box.border[right] +| box.padding[left] +| box.padding[right];
    const bp_y = box.border[top] +| box.border[bottom] +| box.padding[top] +| box.padding[bottom];
    // The static position, in the frame.
    const container_at = originIn(w.container, frame.anchor);
    var static_x = container_at[0] +| w.x -| frame.x;
    var static_y = container_at[1] +| w.y -| frame.y;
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
    const l_in = insetOf(l, inset[left], W);
    const r_in = insetOf(l, inset[right], W);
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
    const b_in = insetOf(l, inset[bottom], H);
    // An orthogonal flow: as wide as its content makes it laid out down
    // the room its insets leave it (CSS Writing Modes 3's 7.3), its
    // margins in that room.
    const crossing_kept = l.crossing;
    defer l.crossing = crossing_kept;
    if (frame_mod.crossing(l, box)) l.crossing = .{ .box = box, .room = @max(0, H -| (t_in orelse 0) -| (b_in orelse 0)) };

    // --- across (10.3.7, 10.3.8) ---
    // Its `justify-self` between two insets (`justifyOf`).
    const justify: ?css.Alignment = if (l_in != null and r_in != null and !box.flags.placed_across) justifyOf(box) else null;
    const stretches = if (justify) |j| j.kind == .stretch else false;
    var replaced_size: ?[2]i32 = null;
    // A picture stretched so: laid out that high.
    var stretched_picture = false;
    if (box.flags.replaced) {
        replaced_size = flow.replacedSize(l, box, W, H, bp_x, bp_y);
        if (stretches and st.box.width.kind == .auto) {
            stretched_picture = true;
            const ml: i32 = if (ml_auto) 0 else box.margin[left];
            const mr: i32 = if (mr_auto) 0 else box.margin[right];
            replaced_size = flow.stretchedSize(l, box, W -| l_in.? -| r_in.? -| ml -| mr -| bp_x, W, H, replaced_size.?, bp_x, bp_y);
        }
    }
    var given_w: ?i32 = if (replaced_size) |s| s[0] else flow.specifiedSize(l, box, st.box.width, W, bp_x);
    if (replaced_size == null and given_w == null) {
        // A width of what it holds, and a table's: as wide as that, its
        // margins then as if it were given (CSS Position 3's 4.4).
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        const room = if (area != null and l_in == null and r_in == null) fit_frame.width -| fit_x -| ml -| mr -| bp_x else W -| (l_in orelse 0) -| (r_in orelse 0) -| ml -| mr -| bp_x;
        if (flow.needsSizes(st.box.width)) {
            given_w = flow.specified(l, box, st.box.width, W, bp_x, try flow.intrinsic(l, box), room +| bp_x);
        } else if (box.part == .wrapper and l_in != null and r_in != null and !stretches) {
            const sizes = try flow.intrinsic(l, box);
            given_w = @min(@max(sizes.min, room), sizes.max);
        }
    }
    // A ratio's width of its height: a height given, or one its insets
    // stretch it to where its width is not stretched between its own
    // (CSS Position 3's 4.4, CSS Sizing 4's 5.1) - no narrower than its
    // content where its least width is `auto`.
    const ratio = if (replaced_size == null) flow.ratioOf(box) else null;
    var stretched_h: ?i32 = null;
    if (ratio) |ra| {
        if (given_w == null and st.box.width.kind == .auto) {
            var from = flow.specifiedSize(l, box, st.box.height, H, bp_y);
            if (from == null and st.box.height.kind == .auto and t_in != null and b_in != null and (l_in == null or r_in == null)) {
                const mt: i32 = if (mt_auto) 0 else box.margin[top];
                const mb: i32 = if (mb_auto) 0 else box.margin[bottom];
                from = @max(0, H -| t_in.? -| b_in.? -| mt -| mb -| bp_y);
                stretched_h = from;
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
    // An `auto` width its `justify-self` puts somewhere: as wide as its
    // content asks within the room its insets leave (fit-content).
    if (justify != null and !stretches and given_w == null and st.box.width.kind == .auto) {
        const sizes = try flow.intrinsic(l, box);
        const ml: i32 = if (ml_auto) 0 else box.margin[left];
        const mr: i32 = if (mr_auto) 0 else box.margin[right];
        given_w = @min(@max(sizes.min, W -| l_in.? -| r_in.? -| ml -| mr -| bp_x), sizes.max);
    }
    var across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x);
    if (replaced_size == null) {
        var most: ?i32 = if (st.box.max_width.kind != .none) flow.specifiedSize(l, box, st.box.max_width, W, bp_x) else null;
        var least = flow.specifiedSize(l, box, st.box.min_width, W, bp_x);
        if (flow.transferredWidths(l, box, H)) |t| flow.withTransferred(&least, &most, t);
        if (most) |m| {
            if (across.width > m) {
                given_w = m;
                across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x);
            }
        }
        if (least) |m| {
            if (across.width < m) {
                given_w = m;
                across = try solveAcross(l, box, fit_frame, given_w, l_in, r_in, ml_auto, mr_auto, fit_x, fit_rtl, bp_x);
            }
        }
    }

    // Put between its insets by its `justify-self`, where no `auto`
    // margin takes what is left.
    if (justify) |j| {
        if (!ml_auto and !mr_auto) across.x = justified(j, box, frame, l_in.?, r_in.?, across.margin_left +| across.width +| bp_x +| across.margin_right);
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
    // A height of what it holds is not stretched between its insets; a
    // ratio's only where its width was made of that: else its ratio makes
    // it of its width.
    if (given_h == null and t_in != null and b_in != null and replaced_size == null and !flow.needsSizes(st.box.height)) {
        const mt: i32 = if (mt_auto) 0 else box.margin[top];
        const mb: i32 = if (mb_auto) 0 else box.margin[bottom];
        if (ratio == null) forced = @max(0, H -| t_in.? -| b_in.? -| mt -| mb -| bp_y) else forced = stretched_h;
    }
    if (stretched_picture) forced = given_h;
    const saved_margin = box.margin;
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
            const left_over = H -| t_in.? -| b_in.? -| h;
            if (mt_auto and mb_auto) {
                mt = @divTrunc(left_over, 2);
                mb = left_over -| mt;
            } else if (mt_auto) {
                mt = left_over -| mb;
            } else {
                mb = left_over -| mt;
            }
        }
    }
    box.margin[top] = mt;
    box.margin[bottom] = mb;
    if (box.flags.placed_across) {
        // Kept from its containing block's border box, in that block's
        // frame, till the page is put onto the physical frame
        // (`frame.placeBack`).
        box.x = frame.x +| across.x +| across.margin_left;
        box.y = frame.y +| y +| mt;
        return;
    }
    // Placed in its container - the box its place is kept in -: the
    // frame's place there, and its own in the frame.
    const container_in_anchor = originIn(w.container, frame.anchor);
    box.x = frame.x -| container_in_anchor[0] +| across.x +| across.margin_left;
    box.y = frame.y -| container_in_anchor[1] +| y +| mt;
}

/// A box positioned absolutely's `justify-self` between two insets, as
/// Chrome 158 has it (CSS Align 3's 6.1, CSS Position 3's 4.4): its own
/// - `auto` is `normal` here, whatever its parent's `justify-items` -,
/// `last baseline` its end; null for `normal`, which leaves it where
/// CSS 2 puts it.
fn justifyOf(box: *const Box) ?css.Alignment {
    var al = box.style.layout.justify_self;
    switch (al.kind) {
        .auto, .normal, .legacy => return null,
        .last_baseline => al.kind = .end,
        else => {},
    }
    return al;
}

/// Where its `justify-self` `j` puts a box positioned absolutely whose
/// margin box is `outer` across, between its insets `l_in` and `r_in`
/// in its frame - the inset-modified containing block -: its margin
/// box's left edge. Where it is the wider, it sticks out at the side it
/// is put at where `unsafe`, starts at the block's start where `safe`;
/// else is moved in to stay in its containing block and that block
/// together - at their start where it is wider than both (Blink's
/// default overflow alignment).
fn justified(j: css.Alignment, box: *const Box, frame: Frame, l_in: i32, r_in: i32, outer: i32) i32 {
    const W = frame.width;
    const free = W -| l_in -| r_in -| outer;
    const offset = flow.justifyOffset(j, box, frame.rtl, free);
    var x = if (frame.rtl) l_in +| free -| offset else l_in +| offset;
    if (j.overflow == .none and free < 0) {
        const lo = @min(0, l_in);
        const hi = @max(W, W -| r_in);
        x = if (outer > hi -| lo) (if (frame.rtl) hi -| outer else lo) else std.math.clamp(x, lo, @max(lo, hi -| outer));
    }
    return x;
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

fn solveAcross(l: *Layout, box: *Box, frame: Frame, width_in: ?i32, l_in: ?i32, r_in: ?i32, ml_auto: bool, mr_auto: bool, static_x: i32, static_rtl: bool, bp: i32) Error!Across {
    const W = frame.width;
    var ml: i32 = if (ml_auto) 0 else box.margin[left];
    var mr: i32 = if (mr_auto) 0 else box.margin[right];
    var left_v = l_in;
    var right_v = r_in;
    var width = width_in;
    if (left_v == null and right_v == null and width == null) {
        // Its static position on the side it starts at.
        if (static_rtl) right_v = W -| static_x else left_v = static_x;
    } else if (left_v != null and right_v != null and width != null) {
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
        const sizes = try flow.intrinsic(l, box);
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
    // Its scroll container: the nearest box above it that scrolls.
    var scroller: ?*Box = null;
    var at = box.parent;
    while (at) |a| : (at = a.parent) {
        if (a.flags.scrolls and a.scroll != null) {
            scroller = a;
            break;
        }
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
