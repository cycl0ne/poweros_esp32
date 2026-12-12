// SPDX-License-Identifier: MIT
//! Scroll and view timelines (CSS Scroll-driven Animations 1): where an
//! animation whose `animation-timeline` is `scroll()`, `view()` or a
//! timeline's name is, as the page is laid out and scrolled now
//! (html.library 1.14).
//!
//! **A scroll timeline** runs from a scroller's start to the most it may
//! be scrolled along its axis: `scroll()`'s nearest box that scrolls
//! around the element, the viewport for `root`, the element's own box for
//! `self`; the box of the element whose `scroll-timeline-name` names it
//! (the viewport's for the root element). A scroller that cannot be
//! scrolled along the axis makes it inactive.
//!
//! **A view timeline** follows its subject - the element of `view()`, or
//! the one whose `view-timeline-name` names it - through the scrollport
//! of the nearest box that scrolls around it: from where its border box's
//! start comes in at the scrollport's end to where its end goes out at
//! its start (`cover`), the scrollport made smaller by the timeline's
//! insets - `auto` the scroller's `scroll-padding`. Its named ranges are
//! placed as §4.4 has them: `contain`, `entry`, `exit`, `entry-crossing`,
//! `exit-crossing`; `scroll` is the scroller's whole range. As Chrome 158
//! has it (since 1.61): a scroller that cannot be scrolled along the axis
//! leaves it active, and the subject's border box is where it is laid out
//! but in a drawn `<foreignObject>`, which places its corner through its
//! svg's `viewBox` and the SVG transforms - no CSS transform moves it,
//! nor does any change its size.
//!
//! **A name** is found on the element or the nearest element above it
//! that declares it - a scroll timeline before a view timeline of the
//! same name, a name later in its list before one earlier -, or, where an
//! element above it puts the name in its `timeline-scope`, on the one
//! element below that declares it (none where more than one does).
//!
//! **An animation's range** (`animation-range-start` and `-end`) is a
//! named range's start or end, moved by its offset - a percentage of the
//! named range, a length from its start -, `normal` the timeline's own.
//! The cascade is told the animation's progress through it: 0 at its
//! start, 1 at its end, below and above outside it, NaN where the
//! timeline is inactive (`css.Element.animation_times`).
//!
//! **When.** The progress is taken after each layout and each scroll
//! (`follow`); an animation whose progress changed the effect of is
//! styled again at the next frame. A page laid out once styles it again
//! at once, as a browser does after the layout that makes a timeline.
//! Along physical axes as the page lays boxes out: a scroller laid out
//! right to left or bottom to top is followed as if it were not.

const std = @import("std");
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const flat = @import("../flat.zig");
const page_mod = @import("page.zig");
const scrolling = @import("scrolling.zig");
const seam = @import("seam.zig");

const Page = page_mod.Page;
const Node = tree.Node;

/// A timeline as the page is now, in 64ths along the scroller's axis:
/// where the scroller is scrolled to and the most it may be; for a view
/// timeline the edges its ranges are made of.
const Geometry = struct {
    at: f64,
    most: f64,
    view: ?View = null,
};

/// A view timeline's edges, as scroll positions: `cover`'s start and end,
/// where the subject's end comes in at the scrollport's end (the end of
/// `entry-crossing`), and where its start goes out at its start (the
/// start of `exit-crossing`).
const View = struct {
    cover: [2]f64,
    end_in: f64,
    start_out: f64,
};

/// Each element's animations on a scroll or view timeline given their
/// progress as the page is laid out and scrolled now; an element one of
/// whose animations changed its effect marked to be styled again at the
/// next frame (`Motion.live`). Whether any was.
pub fn follow(page: *Page) bool {
    if (!page.laid or page.root == null) return false;
    var moved = false;
    for (page.motions.list.items()) |motion| {
        if (!motion.driven) continue;
        const rec = page.records.get(motion.node) orelse continue;
        const a = rec.style.animations;
        for (motion.runs.items(), 0..) |*r, k| {
            if (r.timed or r.name.len == 0) continue;
            const p = progressOf(page, motion.node, a, k);
            if (same(p, r.progress)) continue;
            r.progress = p;
            motion.live = true;
            moved = true;
        }
    }
    return moved;
}

/// Whether two progresses show the same: both before the range, both
/// after it, or equal.
fn same(a: f64, b: f64) bool {
    if (std.math.isNan(a) or std.math.isNan(b)) return std.math.isNan(a) and std.math.isNan(b);
    if (a < 0 and b < 0) return true;
    if (a > 1 and b > 1) return true;
    return a == b;
}

fn itemOf(comptime T: type, count: u32, items: ?[*]const T, k: usize, initial: T) T {
    if (count == 0) return initial;
    return items.?[k % count];
}

/// The progress of the element's `k`th animation through its range; NaN
/// where its timeline is inactive.
pub fn progressOf(page: *Page, node: *const Node, a: *const css.Animations, k: usize) f64 {
    const nan = std.math.nan(f64);
    const timeline = itemOf(css.Timeline, a.timeline_count, a.timelines, k, .{});
    const g = switch (timeline.kind) {
        .auto, .none => return nan,
        .scroll => scrollGeometry(page, switch (timeline.scroller) {
            .nearest => .{ .of = outerScroller(page, node) },
            .root => .viewport,
            .self => .{ .of = node },
        }, timeline.axis),
        .view => viewGeometry(page, node, timeline.axis, timeline.inset),
        .named => namedGeometry(page, node, std.mem.span(timeline.name orelse return nan)),
    } orelse return nan;
    const from = edgeOf(g, itemOf(css.RangeEdge, a.range_start_count, a.range_starts, k, .{}), 0);
    const to = edgeOf(g, itemOf(css.RangeEdge, a.range_end_count, a.range_ends, k, .{}), 1);
    // A range of nothing: ended where it begins.
    if (to <= from) return if (g.at < from) -1 else 2;
    return (g.at - from) / (to - from);
}

/// An edge of an animation's range as a scroll position: its named
/// range's start (`end` 0) or end (1), or the place its offset gives in
/// it.
fn edgeOf(g: Geometry, edge: css.RangeEdge, end: usize) f64 {
    const range = rangeOf(g, edge.name);
    if (!edge.given) return range[end];
    // A length from the range's start, a percentage of it.
    const size: f32 = @floatCast((range[1] - range[0]) / seam.unit);
    return range[0] + @as(f64, edge.offset.of(size)) * seam.unit;
}

/// A named range of the timeline as scroll positions; the timeline's
/// whole range for one it does not have.
fn rangeOf(g: Geometry, name: css.RangeName) [2]f64 {
    const whole = [2]f64{ 0, g.most };
    const v = g.view orelse return whole;
    // `contain`: from where it is wholly in the scrollport - or covers
    // it - to where it is no longer.
    const contain = [2]f64{ @min(v.end_in, v.start_out), @max(v.end_in, v.start_out) };
    return switch (name) {
        .normal, .cover => v.cover,
        .contain => contain,
        .entry => .{ v.cover[0], contain[0] },
        .exit => .{ contain[1], v.cover[1] },
        .entry_crossing => .{ v.cover[0], v.end_in },
        .exit_crossing => .{ v.start_out, v.cover[1] },
        .scroll => whole,
    };
}

/// A scroller: the viewport, or the box of an element - none where the
/// element makes no box that scrolls.
const Source = union(enum) { viewport, of: ?*const Node };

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

/// The scroller `source` names: the viewport for null, and for the root
/// element where its box does not scroll itself.
fn scrollerOf(page: *Page, source: Source) ?scrolling.Scroller {
    switch (source) {
        .viewport => return scrolling.scrollerOf(page, null),
        .of => |n| {
            const node = n orelse return scrolling.scrollerOf(page, null);
            if (scrolling.scrollerOf(page, node)) |s| return s;
            if (isRoot(node)) return scrolling.scrollerOf(page, null);
            return null;
        },
    }
}

fn isRoot(node: *const Node) bool {
    const parent = node.parent orelse return false;
    return parent.kind == tree.DOCUMENT;
}

/// The physical axis (0 x, 1 y) `axis` is of a scroller.
fn physical(s: *const scrolling.Scroller, axis: css.TimelineAxis) usize {
    const block = scrolling.axesOf(s.style).block;
    return switch (axis) {
        .x => 0,
        .y => 1,
        .block => block,
        .@"inline" => 1 - block,
    };
}

fn scrollGeometry(page: *Page, source: Source, axis: css.TimelineAxis) ?Geometry {
    const s = scrollerOf(page, source) orelse return null;
    const i = physical(&s, axis);
    // Nothing to scroll along the axis: inactive.
    if (s.most[i] <= 0) return null;
    return .{ .at = @floatFromInt(s.at[i]), .most = @floatFromInt(s.most[i]) };
}

fn viewGeometry(page: *Page, subject: *const Node, axis: css.TimelineAxis, inset: css.ViewInset) ?Geometry {
    const s = scrollerOf(page, .{ .of = outerScroller(page, subject) }) orelse return null;
    const i = physical(&s, axis);
    // One that cannot be scrolled along the axis follows its subject
    // all the same - a foreignObject's own box, `overflow: hidden`, the
    // one round what it holds (since 1.61).
    const placed = page.nodePlaced(subject, true) orelse return null;
    const r = placed.box;
    const corner = cornerIn(page, &s, placed) orelse return null;
    const start: f64 = @floatFromInt(corner[i] - s.origin[i]);
    const size: f64 = @floatFromInt(if (i == 0) r.width else r.height);
    const port: f64 = @floatFromInt(s.port[i]);
    const pad = scrolling.padding(&s, i);
    const basis: f32 = @as(f32, @floatFromInt(s.port[i])) / seam.unit;
    const in_start: f64 = if (inset.start.auto) @floatFromInt(pad[0]) else @as(f64, inset.start.length.of(basis)) * seam.unit;
    const in_end: f64 = if (inset.end.auto) @floatFromInt(pad[1]) else @as(f64, inset.end.length.of(basis)) * seam.unit;
    return .{
        .at = @floatFromInt(s.at[i]),
        .most = @floatFromInt(s.most[i]),
        .view = .{
            .cover = .{ start - (port - in_end), start + size - in_start },
            .end_in = start + size - (port - in_end),
            .start_out = start - in_start,
        },
    };
}

/// Where a view timeline's subject, `placed` as it is laid out and in
/// the drawn foreignObjects it is in (`Page.nodePlaced`), has the top
/// left corner of its border box in the page's layout as its scroller
/// `s` lays out what it holds, as Chrome 158 maps it (Blink's
/// `ViewTimeline::SubjectPosition`): through the places of the drawn
/// `<foreignObject>`s between them - their `<svg>`s' `viewBox`es, the
/// transforms of the SVG elements -, CSS transforms left out; null where
/// that is not seen (since 1.61).
fn cornerIn(page: *Page, s: *const scrolling.Scroller, placed: page_mod.Placed) ?[2]i32 {
    const t = placed.turn orelse return .{ placed.box.x, placed.box.y };
    const unit: f32 = seam.unit;
    var at = t.apply(.{ .x = @as(f32, @floatFromInt(placed.box.x)) / unit, .y = @as(f32, @floatFromInt(placed.box.y)) / unit }) orelse return null;
    // Those the scroller is in as well taken out again.
    if (s.node) |n| if (page.nodePlaced(n, true)) |p| if (p.turn) |own| {
        at = (own.invert() orelse return null).apply(at) orelse return null;
    };
    return .{ seam.clampUnits(@round(@as(f64, at.x) * unit)), seam.clampUnits(@round(@as(f64, at.y) * unit)) };
}

/// A timeline an element declares: its kind and its place in the
/// naming property's list.
const Declared = struct { node: *const Node, view: bool, k: usize };

/// The timeline named `name` as `node` finds it.
fn namedGeometry(page: *Page, node: *const Node, name: []const u8) ?Geometry {
    var at: ?*const Node = node;
    while (at) |a| : (at = flat.parentOf(a)) {
        if (a.kind != tree.ELEMENT) continue;
        const rec = page.records.get(a) orelse continue;
        if (declaredBy(a, rec.style.animations, name)) |d| return geometryOf(page, d);
        if (scopes(rec.style.animations, name)) {
            const d = declaredBelow(page, a, name) orelse return null;
            return geometryOf(page, d);
        }
    }
    return null;
}

/// The timeline `name` an element declares: a scroll timeline before a
/// view timeline, a name later in the list before one earlier.
fn declaredBy(node: *const Node, a: *const css.Animations, name: []const u8) ?Declared {
    if (lastIndexOf(a.scroll_timeline_name_count, a.scroll_timeline_names, name)) |k| return .{ .node = node, .view = false, .k = k };
    if (lastIndexOf(a.view_timeline_name_count, a.view_timeline_names, name)) |k| return .{ .node = node, .view = true, .k = k };
    return null;
}

fn lastIndexOf(count: u32, names: ?[*]const ?[*:0]const u8, name: []const u8) ?usize {
    var k = count;
    while (k > 0) {
        k -= 1;
        const n = names.?[k] orelse continue;
        if (std.mem.eql(u8, std.mem.span(n), name)) return k;
    }
    return null;
}

/// Whether an element's `timeline-scope` takes the name.
fn scopes(a: *const css.Animations, name: []const u8) bool {
    if (a.timeline_scope_all) return true;
    for (0..a.timeline_scope_count) |k| {
        if (std.mem.eql(u8, std.mem.span(a.timeline_scope.?[k]), name)) return true;
    }
    return false;
}

/// The one element below `top` that declares `name`; none where none
/// does or more than one.
fn declaredBelow(page: *Page, top: *const Node, name: []const u8) ?Declared {
    var found: ?Declared = null;
    var at = nextIn(top, top);
    while (at) |n| : (at = nextIn(n, top)) {
        if (n.kind != tree.ELEMENT) continue;
        const rec = page.records.get(n) orelse continue;
        const d = declaredBy(n, rec.style.animations, name) orelse continue;
        if (found != null) return null;
        found = d;
    }
    return found;
}

/// The node after `n` in a walk of `top`'s descendants.
fn nextIn(n: *const Node, top: *const Node) ?*const Node {
    if (n.first) |f| return f;
    var at = n;
    while (at != top) {
        if (at.next) |next| return next;
        at = at.parent orelse return null;
    }
    return null;
}

fn geometryOf(page: *Page, d: Declared) ?Geometry {
    const rec = page.records.get(d.node) orelse return null;
    const a = rec.style.animations;
    if (!d.view) return scrollGeometry(page, .{ .of = d.node }, itemOf(css.TimelineAxis, a.scroll_timeline_axis_count, a.scroll_timeline_axes, d.k, .block));
    return viewGeometry(page, d.node, itemOf(css.TimelineAxis, a.view_timeline_axis_count, a.view_timeline_axes, d.k, .block), itemOf(css.ViewInset, a.view_timeline_inset_count, a.view_timeline_insets, d.k, .{}));
}
