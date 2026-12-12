// SPDX-License-Identifier: MIT
//! Scrolling as a user does it (html.library 1.6, E46): what a wheel or
//! a key scrolls at a point - the box that scrolls there, or up its
//! chain as `overscroll-behavior` lets the scroll go on where it is at
//! its end, to the viewport -, and where to (`target`); where to scroll
//! to show an element (`reveal`), with its `scroll-margin` and its
//! scrollers' `scroll-padding`. Each to the place its scroller's
//! `scroll-snap-type` snaps to (CSS Scroll Snap 1): the snap areas its
//! `scroll-snap-align` makes, `mandatory` or by `proximity`, none passed
//! that says `scroll-snap-stop: always`; smoothly where its
//! `scroll-behavior` says so - which the program does, moving it there
//! a little at a time.
//!
//! In 64ths, the page's layout's coordinates, as `Page` has them. A snap
//! area's `scroll-snap-align` and a scroller's `scroll-snap-type` read
//! their block and inline axes as the scroller's writing mode has them,
//! its start where its direction begins.

const std = @import("std");
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const memory_mod = @import("../memory.zig");
const page_mod = @import("page.zig");
const box_mod = @import("box.zig");
const seam = @import("seam.zig");

const Page = page_mod.Page;
const Node = tree.Node;
const Box = box_mod.Box;
const List = memory_mod.List;

pub const Error = memory_mod.PageError;

/// Where to scroll: the element whose box scrolls - null for the
/// viewport -, to where, and whether smoothly; for `reveal`, where the
/// boxes it scrolled already changed what is drawn.
pub const Target = struct {
    node: ?*const Node,
    x: i32,
    y: i32,
    smooth: bool,
    damage: ?page_mod.Rect = null,
};

/// A box that scrolls, or the viewport, as scrolling reads it.
pub const Scroller = struct {
    node: ?*const Node,
    box: ?*Box,
    /// Its style: the root's for the viewport.
    style: *const css.Style,
    /// Where it is scrolled to, and the most it may be.
    at: [2]i32,
    most: [2]i32,
    /// Its scrollport's size, and where its scroll origin - its padding
    /// box's top left - is in the page's layout.
    port: [2]i32,
    origin: [2]i32,
    /// The user may scroll it along x and y: `scroll` or `auto` there,
    /// not `hidden`.
    user: [2]bool,
};

pub fn scrollerOf(page: *Page, node: ?*const Node) ?Scroller {
    const root = page.root orelse return null;
    const n = node orelse {
        const v = page.viewportRect();
        const o = box_mod.usedOverflow(root.style.box.overflow_x, root.style.box.overflow_y);
        return .{
            .node = null,
            .box = null,
            .style = root.style,
            .at = page.view,
            .most = .{ @max(0, page.width - v[2]), @max(0, page.height - v[3]) },
            .port = .{ v[2], v[3] },
            .origin = .{ 0, 0 },
            .user = .{ o[0] != .hidden and o[0] != .clip, o[1] != .hidden and o[1] != .clip },
        };
    };
    const box = page_mod.scrollerOf(root, n) orelse return null;
    const s = box.scroll.?;
    const port = box.scrollport();
    const most = s.most(port[2], port[3]);
    const r = page.nodeBox(n) orelse return null;
    const o = box_mod.usedOverflow(box.style.box.overflow_x, box.style.box.overflow_y);
    return .{
        .node = n,
        .box = box,
        .style = box.style,
        .at = .{ s.x, s.y },
        .most = .{ if (s.along_x) most[0] else 0, if (s.along_y) most[1] else 0 },
        .port = .{ port[2], port[3] },
        .origin = .{ r.x + port[0], r.y + port[1] },
        .user = .{ s.along_x and (o[0] == .scroll or o[0] == .auto), s.along_y and (o[1] == .scroll or o[1] == .auto) },
    };
}

/// The element of the box that scrolls `node` is in, above it; null for
/// the viewport.
fn outerScroller(page: *Page, node: *const Node) ?*const Node {
    const root = page.root orelse return null;
    var at = flat.parentOf(node);
    while (at) |a| : (at = flat.parentOf(a)) {
        if (a.kind != tree.ELEMENT) continue;
        if (page_mod.scrollerOf(root, a) != null) return a;
    }
    return null;
}

/// What a wheel or a key scrolling by (`dx`, `dy`) at (`x`, `y`) on the
/// page scrolls, and where to; none where nothing may be scrolled that
/// way.
pub fn target(page: *Page, x: i32, y: i32, dx: i32, dy: i32) Error!?Target {
    if (dx == 0 and dy == 0) return null;
    const hit = page.hit(x, y);
    var node: ?*const Node = if (hit) |h| h.scroller else null;
    while (true) {
        const s = scrollerOf(page, node) orelse return null;
        var to = s.at;
        var moves = false;
        for ([2]i32{ dx, dy }, 0..) |d, axis| {
            if (d == 0 or !s.user[axis]) continue;
            const dest = std.math.clamp(s.at[axis] +| d, 0, s.most[axis]);
            if (dest == s.at[axis]) continue;
            to[axis] = try snap(page, &s, axis, s.at[axis], dest, std.math.sign(d));
            if (to[axis] != s.at[axis]) moves = true;
        }
        if (moves) return .{ .node = s.node, .x = to[0], .y = to[1], .smooth = s.style.ui.scroll_behavior == .smooth };
        // At its end: on up the chain, unless its `overscroll-behavior`
        // keeps the scroll to it.
        const axis: usize = if (dy != 0) 1 else 0;
        const behaviour = s.style.ui.overscroll_behavior[axis];
        if (behaviour == .contain or behaviour == .none) return null;
        const n = node orelse return null;
        node = outerScroller(page, n);
    }
}

/// Where to scroll to show `node`'s box: each box that scrolls it is in
/// scrolled there now, from the innermost out - its start at their
/// start, less its `scroll-margin` and their `scroll-padding`, as its
/// `scroll-snap-align` says where it says one, at most to their end -,
/// and the viewport's place given back; none where it makes no box.
///
/// Since 1.61 as Chrome 158's `scrollIntoView` and focus scroll: its box
/// where it is drawn - through the transforms of the boxes it is in and
/// its own, a drawn `<foreignObject>`'s place in its `<svg>` among them,
/// the box round its corners (`Page.nodeSeenBox`) -, taken into each box
/// that scrolls it as that lays out what it holds - back through that
/// box's transforms, the box round it again -, and once that box is
/// scrolled, cut to its scrollport and put back where it is drawn, for
/// the next (Blink's `PaintLayerScrollableArea::ScrollIntoView`): a
/// foreignObject's own box, `overflow: hidden` as SVG's sheet has it, is
/// one such box.
pub fn reveal(page: *Page, node: *const Node) Error!?Target {
    const r = page.nodeSeenBox(node) orelse return null;
    const style = styleOf(page, node);
    const margin: [4]i32 = if (style) |st| .{ px(st.ui.scroll_margin[0]), px(st.ui.scroll_margin[1]), px(st.ui.scroll_margin[2]), px(st.ui.scroll_margin[3]) } else .{ 0, 0, 0, 0 };
    // Its box with its margin, where it is drawn, as the boxes that
    // scroll it inside the one at hand are scrolled now.
    var drawn = [4]i32{ r.x - margin[3], r.y - margin[0], r.width + margin[1] + margin[3], r.height + margin[0] + margin[2] };
    var at: ?*const Node = outerScroller(page, node);
    var damage: ?page_mod.Rect = null;
    while (true) {
        const s = scrollerOf(page, at) orelse return null;
        // Where it is as the scroller lays out what it holds: the page's
        // layout less how far the boxes that scroll it inside the one at
        // hand are scrolled.
        const turn: ?vector.Projective = if (s.node) |n| (if (page.nodePlaced(n, false)) |p| p.turn else null) else null;
        var area = if (turn) |t| boxThrough(t.invert() orelse return null, drawn) else drawn;
        var to = s.at;
        for (0..2) |axis| {
            if (s.most[axis] == 0) continue;
            const pad = padding(&s, axis);
            const start = area[axis] - s.origin[axis];
            const size = area[axis + 2];
            const view = s.port[axis] - pad[0] - pad[1];
            const axes = axesOf(s.style);
            const a: css.SnapAlign = if (style) |st| alignAlong(st, axes, axis) else .none;
            // None said: its start at the start, where the axis runs
            // from its end at its end.
            const along: css.SnapAlign = if (a == .none and axes.flipped[axis]) .end else a;
            const want = switch (along) {
                .end => start + size - pad[0] - view,
                .center => start + @divTrunc(size, 2) - pad[0] - @divTrunc(view, 2),
                // Its start at the start, as a fragment or a focus is
                // gone to; along x only as far as shows it.
                else => if (axis == 1 or start -| pad[0] < s.at[0] or start +| size > s.at[0] +| view) start -| pad[0] else s.at[0],
            };
            const dest = std.math.clamp(want, 0, s.most[axis]);
            to[axis] = try snap(page, &s, axis, s.at[axis], dest, 0);
        }
        if (s.node) |n| {
            if (to[0] != s.at[0] or to[1] != s.at[1]) {
                if (try page.scrollNode(n, to[0], to[1])) |d| damage = if (damage) |e| join(e, d) else d;
            }
            area[0] -= to[0];
            area[1] -= to[1];
            // What of it its scrollport shows, where that is drawn: what
            // the boxes that scroll that show (since 1.61).
            area = cut(area, .{ s.origin[0], s.origin[1], s.port[0], s.port[1] });
            drawn = if (turn) |t| boxThrough(t, area) else area;
            at = outerScroller(page, n);
            continue;
        }
        return .{ .node = null, .x = to[0], .y = to[1], .smooth = s.style.ui.scroll_behavior == .smooth, .damage = damage };
    }
}

/// Each box that scrolls, and the viewport, snapped where it is as its
/// `scroll-snap-type` says, after the page is laid out (CSS Scroll Snap
/// 1's re-snapping): one `mandatory` to the snap position nearest, one
/// by `proximity` where one is near.
pub fn resnap(page: *Page) Error!void {
    const root = page.root orelse return;
    try resnapIn(page, root);
    if (root.style.ui.scroll_snap_type != .none) try resnapOne(page, null);
}

fn resnapIn(page: *Page, box: *Box) Error!void {
    if (box.scroll != null and box.flags.scrolls and box.style.ui.scroll_snap_type != .none) {
        if (box.node) |n| {
            if (box.pseudo == .none and n.kind == tree.ELEMENT) try resnapOne(page, n);
        }
    }
    var child = box.first;
    while (child) |c| : (child = c.next) try resnapIn(page, c);
}

fn resnapOne(page: *Page, node: ?*const Node) Error!void {
    const s = scrollerOf(page, node) orelse return;
    var to = s.at;
    for (0..2) |axis| {
        if (s.most[axis] == 0) continue;
        to[axis] = try snap(page, &s, axis, s.at[axis], s.at[axis], 0);
    }
    if (to[0] != s.at[0] or to[1] != s.at[1]) _ = try page.scrollNode(node, to[0], to[1]);
}

/// The box round a rectangle - x, y, width, height, in 64ths - put
/// through `turn`, which works in pixels: round its corners - those in
/// front of the eye; the rectangle itself where none is (since 1.61).
fn boxThrough(turn: vector.Projective, r: [4]i32) [4]i32 {
    var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
    var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
    for ([2]i32{ r[0], r[0] +| r[2] }) |x| for ([2]i32{ r[1], r[1] +| r[3] }) |y| {
        const at = turn.apply(.{ .x = toPx(x), .y = toPx(y) }) orelse continue;
        lo = .{ @min(lo[0], at.x), @min(lo[1], at.y) };
        hi = .{ @max(hi[0], at.x), @max(hi[1], at.y) };
    };
    if (!(lo[0] <= hi[0]) or !(lo[1] <= hi[1])) return r;
    const x0 = toUnits(lo[0]);
    const y0 = toUnits(lo[1]);
    return .{ x0, y0, toUnits(hi[0]) -| x0, toUnits(hi[1]) -| y0 };
}

/// What of a rectangle - x, y, width, height - is in `port`: where none
/// is, nothing at the edge of `port` nearest it (since 1.61).
fn cut(r: [4]i32, port: [4]i32) [4]i32 {
    var out: [4]i32 = undefined;
    for (0..2) |axis| {
        const lo = std.math.clamp(r[axis], port[axis], port[axis] +| port[axis + 2]);
        const hi = std.math.clamp(r[axis] +| r[axis + 2], port[axis], port[axis] +| port[axis + 2]);
        out[axis] = lo;
        out[axis + 2] = hi - lo;
    }
    return out;
}

/// 64ths in pixels.
fn toPx(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / seam.unit;
}

/// Pixels in 64ths, the nearest, held within 32 bits.
fn toUnits(v: f32) i32 {
    return seam.clampUnits(@round(@as(f64, v) * seam.unit));
}

fn join(a: page_mod.Rect, b: page_mod.Rect) page_mod.Rect {
    const x = @min(a.x, b.x);
    const y = @min(a.y, b.y);
    return .{ .x = x, .y = y, .width = @max(a.x + a.width, b.x + b.width) - x, .height = @max(a.y + a.height, b.y + b.height) - y };
}

fn px(v: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(v * seam.unit), -(1 << 28), 1 << 28));
}

/// A scroller's `scroll-padding` along an axis: its start and its end,
/// in 64ths; `auto` none.
pub fn padding(s: *const Scroller, axis: usize) [2]i32 {
    const ui = s.style.ui;
    const basis: f32 = @as(f32, @floatFromInt(s.port[axis])) / seam.unit;
    // Top and bottom along y, left and right along x.
    const sides: [2]usize = if (axis == 1) .{ 0, 2 } else .{ 3, 1 };
    var out: [2]i32 = .{ 0, 0 };
    for (sides, 0..) |side, i| {
        if (ui.scroll_padding_auto[side]) continue;
        out[i] = px(@max(0, ui.scroll_padding[side].of(basis)));
    }
    return out;
}

/// The style of `node`'s own box; none.
pub fn styleOf(page: *Page, node: *const Node) ?*const css.Style {
    const root = page.root orelse return null;
    return findStyle(root, node);
}

fn findStyle(box: *const Box, node: *const Node) ?*const css.Style {
    if (box.node == node and box.pseudo == .none and !box.flags.anonymous) return box.style;
    var child = box.first;
    while (child) |c| : (child = c.next) {
        if (findStyle(c, node)) |s| return s;
    }
    return null;
}

/// A scroller's axes as its writing mode has them: which physical axis
/// (0 x, 1 y) is its block axis, and whether each runs from its end -
/// right to left, bottom to top.
pub const Axes = struct { block: usize, flipped: [2]bool };

pub fn axesOf(style: *const css.Style) Axes {
    const rtl = style.text.direction == .rtl;
    return switch (style.text.writing_mode) {
        .horizontal_tb => .{ .block = 1, .flipped = .{ rtl, false } },
        .vertical_rl, .sideways_rl => .{ .block = 0, .flipped = .{ true, rtl } },
        .vertical_lr => .{ .block = 0, .flipped = .{ false, rtl } },
        .sideways_lr => .{ .block = 0, .flipped = .{ false, !rtl } },
    };
}

/// A snap area's `scroll-snap-align` along a physical axis of its
/// scroller, made physical: `start` its left or top.
fn alignAlong(area: *const css.Style, axes: Axes, axis: usize) css.SnapAlign {
    const a = area.ui.scroll_snap_align[if (axis == axes.block) 0 else 1];
    if (!axes.flipped[axis]) return a;
    return switch (a) {
        .start => .end,
        .end => .start,
        else => a,
    };
}

/// A place a scroller may snap to along an axis, and whether a scroll
/// may not pass it (`scroll-snap-stop: always`).
const Place = struct { at: i32, stop: bool };

/// `dest` along `axis` snapped as the scroller's `scroll-snap-type`
/// says, scrolling from `from` in `direction` (0 for none): to the
/// snap position nearest `dest` past `from` that way - the first that
/// says `always` where it comes before -, where `mandatory` asks it or
/// it is within a third of the scrollport (`proximity`).
fn snap(page: *Page, s: *const Scroller, axis: usize, from: i32, dest: i32, direction: i32) Error!i32 {
    const t = s.style.ui.scroll_snap_type;
    const along = switch (t) {
        .none => false,
        .both => true,
        .x => axis == 0,
        .y => axis == 1,
        .block => axis == axesOf(s.style).block,
        .@"inline" => axis != axesOf(s.style).block,
    };
    if (!along) return dest;
    var places: List(Place) = .{};
    defer places.deinit(page.memory);
    try snapPlaces(page, s, axis, &places);
    var best: ?Place = null;
    var stop: ?Place = null;
    for (places.items()) |p| {
        if (direction > 0 and p.at <= from) continue;
        if (direction < 0 and p.at >= from) continue;
        if (best == null or @abs(p.at - dest) < @abs(best.?.at - dest)) best = p;
        // A stop between where it was and where it would go.
        if (p.stop and direction != 0) {
            const between = if (direction > 0) p.at < dest else p.at > dest;
            if (between and (stop == null or @abs(p.at - from) < @abs(stop.?.at - from))) stop = p;
        }
    }
    if (stop) |p| return p.at;
    const p = best orelse return dest;
    if (!s.style.ui.scroll_snap_mandatory and @abs(p.at - dest) > @divTrunc(s.port[axis], 3)) return dest;
    return p.at;
}

/// The places a scroller's snap areas snap it to along an axis: those
/// of the boxes it holds - not those in a box that scrolls inside it -
/// that say a `scroll-snap-align` there, each held to how far it may be
/// scrolled.
fn snapPlaces(page: *Page, s: *const Scroller, axis: usize, out: *List(Place)) Error!void {
    const root = page.root orelse return;
    var w = Walker{ .page = page, .s = s, .axis = axis, .out = out, .pad = padding(s, axis) };
    if (s.box) |b| {
        const r = page.nodeBox(s.node.?) orelse return;
        try w.inside(b, r.x, r.y);
    } else {
        try w.visit(root, root.x, root.y);
    }
}

const Walker = struct {
    page: *Page,
    s: *const Scroller,
    axis: usize,
    out: *List(Place),
    pad: [2]i32,

    fn visit(w: *Walker, box: *const Box, x: i32, y: i32) Error!void {
        const ui = box.style.ui;
        const a = alignAlong(box.style, axesOf(w.s.style), w.axis);
        if (a != .none and box.pseudo == .none and !box.flags.anonymous and box.node != null and box.kind != .text) {
            const m = ui.scroll_margin;
            const start = (if (w.axis == 1) y - px(m[0]) else x - px(m[3])) - w.s.origin[w.axis];
            const size = if (w.axis == 1) box.height + px(m[0]) + px(m[2]) else box.width + px(m[1]) + px(m[3]);
            const view = w.s.port[w.axis] - w.pad[0] - w.pad[1];
            const at = switch (a) {
                .start, .none => start - w.pad[0],
                .end => start + size - w.pad[0] - view,
                .center => start + @divTrunc(size, 2) - w.pad[0] - @divTrunc(view, 2),
            };
            try w.out.append(w.page.memory, .{ .at = std.math.clamp(at, 0, w.s.most[w.axis]), .stop = ui.scroll_snap_stop_always });
        }
        // What a box that scrolls holds snaps it, not this one.
        if (box.scroll != null and box.flags.scrolls) return;
        try w.inside(box, x, y);
    }

    /// What `box` holds, its border box at (`x`, `y`).
    fn inside(w: *Walker, box: *const Box, x: i32, y: i32) Error!void {
        if (box.lines) |ls| {
            for (ls.lines) |ln| {
                for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                    const b = ls.items[frag.item].box;
                    switch (frag.kind) {
                        .atomic, .out => try w.visit(b, x + b.x, y + b.y),
                        else => {},
                    }
                }
            }
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) try w.visit(c, x + c.x, y + c.y);
        }
    }
};
