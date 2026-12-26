// SPDX-License-Identifier: MIT
//! Anchor positioning (CSS Anchor Positioning 1, since 1.72): a box
//! positioned absolutely placed by the boxes it names, as Chrome 159
//! places it.
//!
//! **Anchors.** A box with an `anchor-name` is an anchor of each of its
//! names. Those of a layout are found once, the first time a box asks
//! for one, and kept sorted by name and tree order (`Map`): a name is
//! looked up without a walk of the tree. Of the boxes of a name, a
//! positioned box takes the last in tree order it may use (CSS Anchor
//! Positioning 1's 2.4, `acceptable`): not itself nor one inside it;
//! inside its containing block - any for the initial one -; laid out
//! before it is: in that block's flow, or positioned in a block inside
//! it, or positioned in the same block and before it in the tree;
//! within the `anchor-scope` that holds the name, where one does. A
//! box `display: none` or `contents` makes no box, and is none.
//!
//! **anchor() and anchor-size().** The insets, sizes and margins that
//! hold them (`css.Position.anchored`) are worked out by css.library
//! (`CalcValueWith`), which asks `answer` for each: the place of an
//! anchor's border box along an axis, from the containing block's
//! padding box's left or top edge, or its width or height - in the
//! columns that show it, its scroll containers' offsets taken off, the
//! fragments of an inline box put together, transforms left out. A
//! value whose function finds no anchor and has no fallback is
//! invalid: an inset `auto`, a size its initial value, a margin 0. The
//! box is laid out with those values (`resolve`), its style given back
//! after (`position.layOut`).
//!
//! **position-area.** With a default anchor (`position-anchor`), the
//! containing block is cut by the anchor's edges into three tracks each
//! way, and the area the keywords name is the box's containing block,
//! its `auto` insets 0; `normal` self-alignment puts it toward the
//! anchor - at the end of a start track or of one with the centre, at
//! the start of an end track or one with the centre, in the middle of
//! the centre track, about the anchor's centre over all three.
//!
//! **anchor-center.** Centred over its default anchor's centre: the
//! room its insets leave - `auto` ones 0 - cut alike on both sides of
//! that centre.
//!
//! **Fallbacks.** Where its margin box overflows the room its insets
//! leave (the inset-modified containing block), the options of its
//! `position-try-fallbacks` are tried in turn, each a style css.library
//! made (`Box.try_styles`), or in the order `position-try-order` gives -
//! the most room first, the box's own style among them -; the first that
//! fits is kept, the box's own where none does.
//!
//! **position-visibility.** `no-overflow` hides a box that overflows that
//! room still; `anchors-visible` one whose default anchor is clipped away
//! by the boxes between them that clip (`Box.anchor_hidden`);
//! `anchor-valid` one whose default anchor is not found where its values
//! ask for it, as Chrome 159 has it - an `anchor()` or `anchor-size()`
//! naming no anchor, an area, anchor-centring; not one naming another.

const std = @import("std");
const css = @import("sdk").css;
const box_mod = @import("box.zig");
const frame_mod = @import("frame.zig");
const flow = @import("flow.zig");
const position = @import("position.zig");
const seam = @import("seam.zig");
const paint = @import("paint.zig");
const space = @import("space.zig");

const Box = box_mod.Box;
const Layout = flow.Layout;
const Error = @import("../memory.zig").PageError;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// An anchor of a name: its box, and where it is in the tree; and the
/// boxes that may use it by the nearest `anchor-scope` holding the name
/// at it or above it - those in that box, numbered from `scope[0]` to
/// `scope[1]` in tree order (`Box.order`) -, all where none does.
pub const Entry = struct {
    name: []const u8,
    box: *Box,
    scope: [2]u32 = .{ 0, std.math.maxInt(u32) },
};

/// A layout's anchors, sorted by name, each name's in tree order.
pub const Map = struct {
    entries: []Entry,
    /// Whether any box has an `anchor-scope`.
    scoped: bool,

    /// The entries of a name.
    fn named(m: *const Map, name: []const u8) []Entry {
        var lo: usize = 0;
        var hi: usize = m.entries.len;
        while (lo < hi) {
            const mid = lo + (hi - lo) / 2;
            if (std.mem.order(u8, m.entries[mid].name, name) == .lt) lo = mid + 1 else hi = mid;
        }
        var end = lo;
        while (end < m.entries.len and std.mem.eql(u8, m.entries[end].name, name)) end += 1;
        return m.entries[lo..end];
    }
};

/// Whether anchor positioning has a say in where a box goes: anchor
/// functions in its values, an area, anchor-centring, fallbacks, or a
/// `position-visibility` but `always`'s.
pub fn involved(l: *const Layout, box: *const Box) bool {
    if (!l.anchors) return false;
    const p = box.style.position;
    const lay = box.style.layout;
    return p.anchored != 0 or p.position_area.first != .none or box.try_styles.len > 0 or
        lay.justify_self.kind == .anchor_center or lay.align_self.kind == .anchor_center or
        p.position_visibility.no_overflow or p.position_anchor.kind == .name or
        (p.position_anchor.kind == .auto and box.pseudo != .none);
}

/// The layout's anchors, found the first time they are asked for.
fn mapOf(l: *Layout) Error!*const Map {
    if (l.anchor_map) |m| return m;
    const root = l.root orelse return error.OutOfMemory;
    var count: usize = 0;
    var scoped = false;
    var order: u32 = 0;
    // Counted and numbered, then listed.
    var at: ?*Box = root;
    while (at) |b| : (at = nextOf(b, root)) {
        order += 1;
        b.order = order;
        if (!named(b)) continue;
        count += b.style.position.anchor_name.count;
        _ = &scoped;
    }
    at = root;
    while (at) |b| : (at = nextOf(b, root)) {
        const s = b.style.position.anchor_scope;
        if (b.kind != .text and (s.all or s.names.count > 0)) scoped = true;
    }
    const entries = l.pool.alloc(Entry, count) orelse return error.OutOfMemory;
    var n: usize = 0;
    at = root;
    while (at) |b| : (at = nextOf(b, root)) {
        if (!named(b)) continue;
        const names = b.style.position.anchor_name;
        for (names.names.?[0..names.count]) |name| {
            entries[n] = .{ .name = std.mem.span(name), .box = b };
            n += 1;
        }
    }
    // Each anchor's scope, once: a page of thousands of anchors of one
    // name, each scoped, finds each in a scan of numbers.
    if (scoped) for (entries) |*e| {
        var up: ?*const Box = e.box;
        while (up) |b| : (up = b.parent) {
            if (b.kind == .text) continue;
            const sc = b.style.position.anchor_scope;
            if (!(sc.all or holds(sc.names, e.name))) continue;
            var end: *const Box = b;
            while (end.last) |child| end = child;
            e.scope = .{ b.order, end.order };
            break;
        }
    };
    std.sort.pdq(Entry, entries, {}, struct {
        fn less(_: void, a: Entry, b: Entry) bool {
            return switch (std.mem.order(u8, a.name, b.name)) {
                .lt => true,
                .gt => false,
                .eq => a.box.order < b.box.order,
            };
        }
    }.less);
    const m = l.pool.create(Map) orelse return error.OutOfMemory;
    m.* = .{ .entries = entries, .scoped = scoped };
    l.anchor_map = m;
    return m;
}

/// Whether a box is an element's own that names anchors: not text, not
/// the table box inside its wrapper, nor an anonymous one.
fn named(b: *const Box) bool {
    if (b.kind == .text or b.node == null or b.flags.anonymous) return false;
    if (b.style.position.anchor_name.count == 0) return false;
    if (b.parent) |p| if (p.node == b.node and p.style == b.style) return false;
    return true;
}

/// The next box after `b` in tree order, within `root`.
fn nextOf(b: *Box, root: *Box) ?*Box {
    if (b.first) |f| return f;
    var at: *Box = b;
    while (at != root) {
        if (at.next) |n| return n;
        at = at.parent orelse return null;
    }
    return null;
}

/// Whether `inner` is `outer` or inside it; anything is inside the
/// initial containing block (null).
fn within(inner: ?*const Box, outer: ?*const Box) bool {
    const o = outer orelse return true;
    var at = inner;
    while (at) |a| : (at = a.parent) {
        if (a == o) return true;
    }
    // An inline box a block put out of it split into parts: what that
    // block holds is in its element, though in no part of it
    // (css-anchor-position's anchor-position-inline-007; since 1.78:
    // in none).
    if (o.kind == .@"inline" and (o.flags.split_start or o.flags.split_end)) if (o.node) |on| {
        var b = inner;
        const n = while (b) |x| : (b = x.parent) {
            if (x.node) |xn| break xn;
        } else return false;
        var up: ?*const box_mod.Node = n;
        while (up) |u| : (up = u.parent) {
            if (u == on) return true;
        }
    };
    return false;
}

/// Whether the positioned box `p`, whose containing block is `cb`, may
/// use the anchor `a` (CSS Anchor Positioning 1's 2.4).
fn acceptable(p: *const Box, cb: ?*const Box, e: *const Entry) bool {
    // The nearest `anchor-scope` that holds the name, at the anchor or
    // above it: `p` inside it.
    if (p.order < e.scope[0] or p.order > e.scope[1]) return false;
    const a = e.box;
    if (a == p or within(a, p)) return false;
    if (!within(a, cb)) return false;
    // Laid out before it: each box positioned on the way up from the
    // anchor positioned in a block inside `cb`, or in `cb` and before
    // `p` in the tree.
    var at: ?*const Box = a;
    while (at) |b| : (at = b.parent) {
        if (cb != null and b == cb.?) break;
        if (b.out == .absolute or b.out == .fixed) {
            const bc = position.containingBlockOf(b);
            if (bc == cb) {
                if (b.order >= p.order) return false;
                break;
            }
            if (!within(bc, cb) or bc == null) return false;
        }
    }
    return true;
}

fn holds(names: css.AnchorNames, name: []const u8) bool {
    const list = names.names orelse return false;
    for (list[0..names.count]) |n| if (std.mem.eql(u8, std.mem.span(n), name)) return true;
    return false;
}

/// The anchor a positioned box takes for a name: the last in tree
/// order it may use.
pub fn find(l: *Layout, p: *const Box, cb: ?*const Box, name: []const u8) Error!?*Box {
    const map = try mapOf(l);
    const list = map.named(name);
    var i = list.len;
    while (i > 0) {
        i -= 1;
        if (acceptable(p, cb, &list[i])) return list[i].box;
    }
    return null;
}

/// A box's default anchor (`position-anchor`): the box of its name; none
/// for `none`, `normal` and `auto`, which name an implicit anchor html
/// gives none.
pub fn defaultOf(l: *Layout, p: *const Box, cb: ?*const Box) Error!?*Box {
    return defaultOfStyle(l, p, p.style, cb);
}

/// The implicit anchor of a box: for a pseudo-element's its originating
/// element's box - not its containing block -, else none.
fn implicitOf(p: *const Box, cb: ?*const Box) ?*Box {
    if (p.pseudo == .none) return null;
    var at = p.parent;
    while (at) |b| : (at = b.parent) {
        if (b.node == p.node and b.pseudo == .none and !b.flags.anonymous) {
            if (cb != null and b == cb.?) return null;
            return b;
        }
    }
    return null;
}

/// The frame of a box with a default anchor whose containing block
/// `cb` scrolls: its scrollable containing block, the padding box grown
/// to hold what is in its flow as it was laid out - its children's
/// margin boxes - no margin less than none - without their relative
/// shifts or transforms -, as
/// Chrome 159 has it (CSS Position 4's scrollable containing block).
pub fn scrollableFrame(l: *Layout, cb: *const Box, frame: position.Frame) position.Frame {
    var reach = [2]i32{ 0, 0 };
    // How far before the padding box's start it reaches (a reversed
    // flex flow, right to left).
    var least = [2]i32{ cb.border[left], cb.border[top] };
    const inner_w = cb.width -| cb.border[left] -| cb.border[right] -| cb.padding[left] -| cb.padding[right];
    const inner_h = cb.height -| cb.border[top] -| cb.border[bottom] -| cb.padding[top] -| cb.padding[bottom];
    const rtl = cb.style.text.direction == .rtl;
    var child = cb.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == .text or c.kind == .line_break or c.kind == .@"inline") continue;
        if (c.out != .none) continue;
        const rel: [2]i32 = if (c.flags.positioned and c.style.layout.position == .relative) position.relative(l, c, inner_w, inner_h, rtl) else .{ 0, 0 };
        reach[0] = @max(reach[0], c.x -| rel[0] +| c.width +| @max(0, c.margin[right]));
        reach[1] = @max(reach[1], c.y -| rel[1] +| c.height +| c.margin[bottom]);
        least[0] = @min(least[0], c.x -| rel[0] -| @max(0, c.margin[left]));
        least[1] = @min(least[1], c.y -| rel[1] -| @max(0, c.margin[top]));
    }
    if (cb.lines) |ls| {
        const cx = cb.border[left] +| cb.padding[left];
        const cy = cb.border[top] +| cb.padding[top];
        for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind == .out) continue;
                reach[0] = @max(reach[0], cx +| f.x +| f.width);
                reach[1] = @max(reach[1], cy +| ln.top +| ln.height);
            }
        }
    }
    var out = frame;
    out.width = @max(frame.width, reach[0] -| cb.border[left] +| cb.padding[right]);
    out.height = @max(frame.height, reach[1] -| cb.border[top] +| cb.padding[bottom]);
    const before = [2]i32{ cb.border[left] -| least[0] +| cb.padding[left], cb.border[top] -| least[1] +| cb.padding[top] };
    if (least[0] < cb.border[left]) {
        out.x -|= before[0];
        out.width +|= before[0];
    }
    if (least[1] < cb.border[top]) {
        out.y -|= before[1];
        out.height +|= before[1];
    }
    return out;
}

/// `m` with its depth dropped: what it puts in a box that draws flat
/// (CSS Transforms 2's flattening).
fn flattened(m: space.Mat4) space.Mat4 {
    var out = m;
    for (0..4) |c| out.m[c * 4 + 2] = 0;
    out.m[10] = 1;
    return out;
}

/// An anchor's border box in the frame `frame` a box is positioned in:
/// x, y, width and height from its top left, in 64ths - through its
/// transform and those of the boxes between it and the frame's box, the
/// box that bounds what they make of it, as Chrome 159 takes it.
pub fn rectOf(l: *Layout, a: *const Box, frame: position.Frame) [4]i32 {
    const r = laidRectOf(l, a, frame);
    var turned = false;
    var at: ?*const Box = a;
    while (at) |b| : (at = b.parent) {
        if (frame.anchor != null and b == frame.anchor.?) break;
        if (b.kind == .text) continue;
        const e = b.style.effects;
        if (b.style.box.transform_count > 0 or !e.translate.none or !e.rotate.none or !e.scale.none) {
            turned = true;
            break;
        }
    }
    if (!turned) return r;
    // The corners, in pixels in the frame, through each transform on the
    // way up - as 4 by 4 matrices multiplied while the boxes keep depth,
    // flattened into the plane of one that does not, then seen as drawn
    // (css-anchor-position's transform-004 and -005; since 1.78: flat
    // transforms alone).
    const to_px = 1.0 / @as(f64, seam.unit);
    const placer = paint.Placer{ .layout = l, .viewport_width = l.viewport_width, .viewport_height = l.viewport_height };
    var all = space.Mat4{};
    at = a;
    while (at) |b| : (at = b.parent) {
        if (frame.anchor != null and b == frame.anchor.?) break;
        if (b.kind == .text or b.kind == .@"inline") continue;
        if (!paint.keepsDepth(b)) all = flattened(all);
        const m = placer.depthOf(b, false) orelse if (placer.transformOf(b)) |f| space.Mat4.fromAffine(f) else continue;
        const o = laidRectOf(l, b, frame);
        const ox = @as(f64, @floatFromInt(o[0])) * to_px;
        const oy = @as(f64, @floatFromInt(o[1])) * to_px;
        all = space.Mat4.translate(ox, oy, 0).then(m).then(space.Mat4.translate(-ox, -oy, 0)).then(all);
    }
    var pts: [4][2]f32 = undefined;
    for (&pts, 0..) |*p, i| {
        const x = @as(f64, @floatFromInt(if (i & 1 == 0) r[0] else r[0] +| r[2])) * to_px;
        const y = @as(f64, @floatFromInt(if (i < 2) r[1] else r[1] +| r[3])) * to_px;
        const q = all.see(x, y) orelse [3]f64{ x, y, 0 };
        p.* = .{ @floatCast(q[0]), @floatCast(q[1]) };
    }
    var x0: f32 = pts[0][0];
    var y0: f32 = pts[0][1];
    var x1: f32 = x0;
    var y1: f32 = y0;
    for (pts[1..]) |p| {
        x0 = @min(x0, p[0]);
        y0 = @min(y0, p[1]);
        x1 = @max(x1, p[0]);
        y1 = @max(y1, p[1]);
    }
    const u: f32 = seam.unit;
    const ix0: i32 = @intFromFloat(@round(x0 * u));
    const iy0: i32 = @intFromFloat(@round(y0 * u));
    return .{ ix0, iy0, @as(i32, @intFromFloat(@round(x1 * u))) -| ix0, @as(i32, @intFromFloat(@round(y1 * u))) -| iy0 };
}

/// An anchor's border box in the frame as it is laid out, its transforms
/// left out. What a scroll moves it by in the frame noted
/// (`Layout.anchored_scrolls`, `anchored_view`).
fn laidRectOf(l: *Layout, a: *const Box, frame: position.Frame) [4]i32 {
    const frame_fixed = frame.fixed or (if (frame.anchor) |f| inFixed(f) else false);
    if (inFixed(a) != frame_fixed) l.anchored_view = true;
    if (!l.anchored_scrolls) {
        var up = a.parent;
        while (up) |b| : (up = b.parent) {
            if (frame.anchor != null and b == frame.anchor.?) break;
            if (b.flags.scrolls) {
                l.anchored_scrolls = true;
                break;
            }
        }
    }
    if (a.kind == .@"inline") if (position.splitHolder(a)) |holder| {
        if (splitRectOf(a, holder)) |r| {
            const at = position.shownIn(holder, frame.anchor, r[0], r[1], null);
            var s = scrolledBetween(l, holder, frame.anchor);
            if (frame.fixed and !inFixed(holder)) s = .{ s[0] +| l.kept_view[0], s[1] +| l.kept_view[1] };
            return .{ at[0] -| s[0] -| frame.x, at[1] -| s[1] -| frame.y, r[2] -| r[0], r[3] -| r[1] };
        }
    };
    if (a.kind == .@"inline") {
        if (position.containerOf(a)) |block| if (block.lines) |ls| {
            var all: ?[4]i32 = null;
            const cx = block.border[left] +| block.padding[left];
            const cy = block.border[top] +| block.padding[top];
            // Its parts on each line, which columns may show apart - past
            // `max_pieces`, each further line's united with the last
            // (`unite`) -, and the line boxes they are on, which say the
            // column each is in.
            var parts: [max_pieces][4]i32 = undefined;
            var on_lines: [max_pieces][4]i32 = undefined;
            var n: usize = 0;
            for (ls.lines) |ln| {
                var on: ?[4]i32 = null;
                for (ls.fragments[ln.first..][0..ln.count]) |f| {
                    if (f.kind != .box or ls.items[f.item].box != a) continue;
                    const r = fragmentRect(block, ls, ln, f, cx, cy);
                    on = if (on) |w| uniteShown(w, r) else r;
                    all = if (all) |w| uniteShown(w, r) else r;
                }
                if (on) |r| {
                    // Across the block where its lines are put back from
                    // a vertical frame (`Line`).
                    const box_of_line: [4]i32 = if (ls.frame.vertical())
                        .{ cx +| ln.x, r[1], cx +| ln.x +| ln.width, r[3] }
                    else
                        .{ r[0], cy +| ln.top, r[2], cy +| ln.top +| ln.height };
                    n = unite(&parts, &on_lines, n, r, box_of_line);
                }
            }
            if (n > 1) if (brokenOf(l, block, &parts, &on_lines, n, true, frame.anchor)) |r| {
                var s = scrolledBetween(l, block, frame.anchor);
                if (frame.fixed and !inFixed(block)) s = .{ s[0] +| l.kept_view[0], s[1] +| l.kept_view[1] };
                return .{ r[0] -| s[0] -| frame.x, r[1] -| s[1] -| frame.y, r[2], r[3] };
            };
            if (all) |u| {
                const at = position.shownIn(block, frame.anchor, u[0], u[1], null);
                var s = scrolledBetween(l, block, frame.anchor);
                if (frame.fixed and !inFixed(block)) s = .{ s[0] +| l.kept_view[0], s[1] +| l.kept_view[1] };
                return .{ at[0] -| s[0] -| frame.x, at[1] -| s[1] -| frame.y, u[2] -| u[0], u[3] -| u[1] };
            }
        };
    }
    var s = scrolledBetween(l, a, frame.anchor);
    if (frame.fixed and !inFixed(a)) s = .{ s[0] +| l.kept_view[0], s[1] +| l.kept_view[1] };
    if (brokenRectOf(l, a, frame.anchor)) |r| return .{ r[0] -| s[0] -| frame.x, r[1] -| s[1] -| frame.y, r[2], r[3] };
    const at = position.shownIn(a, frame.anchor, 0, 0, null);
    return .{ at[0] -| s[0] -| frame.x, at[1] -| s[1] -| frame.y, a.width, a.height };
}

/// The border box of an anchor broken across the columns of the
/// multi-column containers its frame's box is no box in - each such
/// container, and one above them -: the box that bounds its fragments
/// in their columns, from the top left of `ancestor`'s border box,
/// through the frames between, as Chrome 159 unites them
/// (css-anchor-position's anchor-position-multicol-002, -007,
/// -nested-001); null for one in a single column (since 1.78: its first
/// fragment's place, its length along the flow).
fn brokenRectOf(l: *const Layout, a: *const Box, ancestor: ?*const Box) ?[4]i32 {
    var rects: [max_pieces][4]i32 = undefined;
    rects[0] = .{ 0, 0, a.width, a.height };
    return brokenOf(l, a, &rects, &rects, 1, false, ancestor);
}

/// The most fragments `brokenOf` follows an anchor in apart: more are
/// united with the last (`unite`).
const max_pieces = 32;

/// `r` put after the `n` rectangles in `list` - left, top, right and
/// bottom -, and `line`, the line box it is on (or `r` itself), after
/// those in `lines`; or where they are full, united with the last of
/// them (`uniteShown`), which a column above clips again into its
/// pieces (`brokenOf`): an anchor in more fragments than there is room
/// for bounded a little wider across its columns, never as one in none
/// (since 1.78). How many there are now.
fn unite(list: *[max_pieces][4]i32, lines: *[max_pieces][4]i32, n: usize, r: [4]i32, line: [4]i32) usize {
    if (n < list.len) {
        list[n] = r;
        lines[n] = line;
        return n + 1;
    }
    const w = &list[n - 1];
    const o = &lines[n - 1];
    if (emptyRect(w.*)) {
        w.* = r;
        o.* = line;
    } else if (!emptyRect(r)) {
        w.* = bound(w.*, r);
        o.* = bound(o.*, line);
    }
    return n;
}

/// Where an inline box's fragment `f` on the line `ln` of `block`'s
/// lines `ls` is as an anchor - left, top, right and bottom, from (`cx`,
/// `cy`), the top left of the block's content box -: where it is laid
/// out, but in a `vertical-lr` block, whose lines are turned over
/// (`placing.flipLine`), turned back across its line box, as Chrome 159
/// measures it there: its rectangle as laid out with the line's over
/// side at the block-start side, before it paints it at the line's
/// right (`getBoundingClientRect` says the same; what it paints and what
/// it holds positioned do not; since 1.78).
fn fragmentRect(block: *const Box, ls: *const box_mod.Lines, ln: box_mod.Line, f: box_mod.Fragment, cx: i32, cy: i32) [4]i32 {
    const r = [4]i32{ cx +| f.x, cy +| ln.top +| f.y, cx +| f.x +| f.width, cy +| ln.top +| f.y +| f.height };
    if (ls.frame == .lr) {
        // Put back: across, along x.
        const lo = cx +| ln.x;
        const hi = lo +| ln.width;
        return .{ lo +| hi -| r[2], r[1], lo +| hi -| r[0], r[3] };
    }
    if (block.frame != .lr or ls.frame != .horizontal) return r;
    const lo = cy +| ln.top;
    const hi = lo +| ln.height;
    return .{ r[0], lo +| hi -| r[3], r[2], lo +| hi -| r[1] };
}

/// Whether a rectangle - left, top, right and bottom - is empty: no
/// width or no height.
fn emptyRect(r: [4]i32) bool {
    return r[2] <= r[0] or r[3] <= r[1];
}

/// The box that bounds two rectangles - left, top, right and bottom.
fn bound(a: [4]i32, b: [4]i32) [4]i32 {
    return .{ @min(a[0], b[0]), @min(a[1], b[1]), @max(a[2], b[2]), @max(a[3], b[3]) };
}

/// `r` united with the fragments of an anchor bounded so far, `w`, as
/// Blink's `PhysicalRect::Unite` unites them: an empty one adds nothing,
/// and replaces what is empty so far - one of `font-size: 0` its last
/// fragment alone (css-anchor-position's anchor-position-multicol;
/// since 1.78).
fn uniteShown(w: [4]i32, r: [4]i32) [4]i32 {
    if (emptyRect(w)) return r;
    if (emptyRect(r)) return w;
    return bound(w, r);
}

/// The box that bounds the rectangles `start[0..len]` in the border
/// box of `a` - left, top, right and bottom - shown in the columns of
/// the multi-column containers above it, as `lines[0..len]` are: the
/// line box each is on, whose column it is shown in whole, past the
/// column's top or bottom as far as it reaches past its line box - as
/// Chrome 159 shows an inline box's content area - (`start` itself for
/// a box's border box; since 1.78), through the frames between,
/// from the top left of `ancestor`'s border box (`brokenRectOf`); null
/// where no column breaks any of them. `inside`: they are what `a`
/// holds - its lines -, which its own columns and frame show too, as
/// Chrome 159 unites an inline box's parts in the columns of the
/// multi-column container whose lines they are on (since 1.78: in
/// those above it alone).
fn brokenOf(l: *const Layout, a: *const Box, start: *const [max_pieces][4]i32, lines: *const [max_pieces][4]i32, len: usize, inside: bool, ancestor: ?*const Box) ?[4]i32 {
    // Its fragments: left, top, right and bottom, from the top left of
    // the border box of the box last passed; and the line boxes they
    // are on, so.
    var rects = start.*;
    var on = lines.*;
    var n: usize = len;
    var broken = false;
    var from: *const Box = a;
    var at: ?*const Box = a;
    while (at) |b| : (at = b.parent) {
        if (b.kind == .@"inline" or b.kind == .text) continue;
        if (b != a or inside) if (b.multicol) |m| {
            if (m.pieces.len > 1) {
                // Along the flow: down it, or across it where it runs
                // across.
                const k: usize = if (m.across) 0 else 1;
                const down = box_mod.relDown(m, b, from);
                var next: [max_pieces][4]i32 = undefined;
                var next_on: [max_pieces][4]i32 = undefined;
                var count: usize = 0;
                // The piece the first is shown in: one in another breaks
                // them apart.
                var seen: ?usize = null;
                for (rects[0..n], on[0..n]) |r, e| {
                    var q = r;
                    q[1] -|= down;
                    q[3] -|= down;
                    var lq = e;
                    lq[1] -|= down;
                    lq[3] -|= down;
                    var found = false;
                    for (m.pieces, 0..) |pc, i| {
                        if ((!m.across and pc.height == 0) or pc.bottom <= lq[k] or pc.top >= lq[k + 2]) continue;
                        if (seen != null and seen.? != i) broken = true;
                        seen = seen orelse i;
                        found = true;
                        // Clipped where its line boxes go on in another
                        // piece alone.
                        var c = q;
                        var cl = lq;
                        if (lq[k] < pc.top) {
                            c[k] = @max(q[k], pc.top);
                            cl[k] = pc.top;
                        }
                        if (lq[k + 2] > pc.bottom) {
                            c[k + 2] = @min(q[k + 2], pc.bottom);
                            cl[k + 2] = pc.bottom;
                        }
                        c[k + 2] = @max(c[k + 2], c[k]);
                        count = unite(&next, &next_on, count, .{ c[0] +| pc.dx, c[1] +| down +| pc.dy, c[2] +| pc.dx, c[3] +| down +| pc.dy }, .{ cl[0] +| pc.dx, cl[1] +| down +| pc.dy, cl[2] +| pc.dx, cl[3] +| down +| pc.dy });
                    }
                    if (!found) {
                        const d = box_mod.shiftOf(m, q[0], q[1]);
                        count = unite(&next, &next_on, count, .{ r[0] +| d[0], r[1] +| d[1], r[2] +| d[0], r[3] +| d[1] }, .{ e[0] +| d[0], e[1] +| d[1], e[2] +| d[0], e[3] +| d[1] });
                    }
                }
                rects = next;
                on = next_on;
                n = count;
            }
            from = b;
        };
        if (ancestor != null and b == ancestor.?) break;
        // Its own box is as its container laid it out; what a box above
        // holds, in the frame that box lays it out in.
        const o = frame_mod.outerOf(l, b);
        if ((b != a or inside) and b.frame != o) {
            const w, const h = if (o.vertical()) .{ b.height, b.width } else .{ b.width, b.height };
            for (rects[0..n], on[0..n]) |*r, *e| {
                const t = frame_mod.into(o, frame_mod.back(b.frame, .{ .x = r[0], .y = r[1], .width = r[2] -| r[0], .height = r[3] -| r[1] }, w, h), w, h);
                r.* = .{ t.x, t.y, t.x +| t.width, t.y +| t.height };
                const te = frame_mod.into(o, frame_mod.back(b.frame, .{ .x = e[0], .y = e[1], .width = e[2] -| e[0], .height = e[3] -| e[1] }, w, h), w, h);
                e.* = .{ te.x, te.y, te.x +| te.width, te.y +| te.height };
            }
        }
        for (rects[0..n], on[0..n]) |*r, *e| {
            r.* = .{ r[0] +| b.x, r[1] +| b.y, r[2] +| b.x, r[3] +| b.y };
            e.* = .{ e[0] +| b.x, e[1] +| b.y, e[2] +| b.x, e[3] +| b.y };
        }
    }
    if (!broken) return null;
    var u = rects[0];
    for (rects[1..n]) |r| u = uniteShown(u, r);
    return .{ u[0], u[1], u[2] -| u[0], u[3] -| u[1] };
}

/// The box that bounds an inline box a block put out of it split into
/// parts (CSS 2's 9.2.1.1) - its fragments on the lines of the blocks
/// around, and the blocks between as wide as the content of `holder`,
/// the block that holds them all, as Chrome 159 lays a block in an
/// inline box out on a line of its own (css-anchor-position's
/// anchor-position-inline-008; since 1.78: its parts in the block it
/// ends in alone): left, top, right and bottom from the top left of
/// `holder`'s border box; null where none of it is on a line.
fn splitRectOf(a: *const Box, holder: *const Box) ?[4]i32 {
    var u: ?[4]i32 = null;
    // The blocks passed since its last part on a line.
    var between: ?[4]i32 = null;
    const x0 = holder.border[left] +| holder.padding[left];
    const x1 = holder.width -| holder.border[right] -| holder.padding[right];
    var ch = holder.first;
    while (ch) |b| : (ch = b.next) {
        if (b.kind == .text or b.kind == .@"inline" or b.out != .none) continue;
        const cx = b.x +| b.border[left] +| b.padding[left];
        const cy = b.y +| b.border[top] +| b.padding[top];
        var found: ?[4]i32 = null;
        if (b.lines) |ls| for (ls.lines) |ln| {
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                if (f.kind != .box) continue;
                const fb = ls.items[f.item].box;
                if (fb != a and (a.node == null or fb.node != a.node or fb.pseudo != a.pseudo or fb.kind != .@"inline")) continue;
                const r = fragmentRect(b, ls, ln, f, cx, cy);
                found = if (found) |w| .{ @min(w[0], r[0]), @min(w[1], r[1]), @max(w[2], r[2]), @max(w[3], r[3]) } else r;
            }
        };
        const r = found orelse {
            if (u != null) {
                const m = [4]i32{ x0, b.y, x1, b.y +| b.height };
                between = if (between) |w| .{ w[0], @min(w[1], m[1]), w[2], @max(w[3], m[3]) } else m;
            }
            continue;
        };
        var w = if (u) |v| [4]i32{ @min(v[0], r[0]), @min(v[1], r[1]), @max(v[2], r[2]), @max(v[3], r[3]) } else r;
        if (between) |m| w = .{ @min(w[0], m[0]), @min(w[1], m[1]), @max(w[2], m[2]), @max(w[3], m[3]) };
        between = null;
        u = w;
    }
    return u;
}

/// Whether a box is `fixed` or in a box that is: placed in the viewport,
/// which a scroll of the page moves not.
fn inFixed(b: *const Box) bool {
    var at: ?*const Box = b;
    while (at) |x| : (at = x.parent) {
        if (x.out == .fixed) return true;
    }
    return false;
}

/// How far the scroll containers between `b` and `ancestor` are
/// scrolled, all told: as the page kept them before this layout
/// (`Layout.kept_scrolls`), as far as each may be now.
fn scrolledBetween(l: *const Layout, b: *const Box, ancestor: ?*const Box) [2]i32 {
    var out = [2]i32{ 0, 0 };
    var at = b.parent;
    while (at) |a| : (at = a.parent) {
        if (ancestor != null and a == ancestor.?) break;
        const s = scrolledOf(l, a);
        out[0] +|= s[0];
        out[1] +|= s[1];
    }
    return out;
}

/// How far a box that scrolls is scrolled, as the page kept it before
/// this layout; none for any other.
pub fn scrolledOf(l: *const Layout, a: *const Box) [2]i32 {
    const s = a.scroll orelse return .{ 0, 0 };
    if (!a.flags.scrolls) return .{ 0, 0 };
    if (a.flags.anonymous or a.pseudo != .none) return .{ s.x, s.y };
    const n = a.node orelse return .{ s.x, s.y };
    for (l.kept_scrolls) |k| {
        if (k.node != n) continue;
        const port = a.scrollport();
        const most = s.most(port[2], port[3]);
        return .{
            if (s.along_x) std.math.clamp(k.x +| s.lead, 0, most[0]) else 0,
            if (s.along_y) std.math.clamp(k.y +| s.lead_down, 0, most[1]) else 0,
        };
    }
    return .{ s.x, s.y };
}

/// What css.library's `CalcValueWith` asks the layout: `answer`'s
/// context.
const Asker = struct {
    l: *Layout,
    box: *const Box,
    cb: ?*const Box,
    frame: position.Frame,
    default: ?*const Box,
    /// The frame the box is laid out in, `frame` seen there: its anchors
    /// answered physically (`rectIn`).
    turn: box_mod.Frame = .horizontal,
    axis: u8 = 0,
    answered: f32 = 0,
    failed: bool = false,
    /// Whether an anchor function naming no anchor asked for the default.
    asked_default: bool = false,

    /// The frame's physical width and height.
    fn size(q: *const Asker) [2]i32 {
        return if (q.turn.vertical()) .{ q.frame.height, q.frame.width } else .{ q.frame.width, q.frame.height };
    }

    /// An anchor's border box in the frame, physically: x, y, width and
    /// height from its physical top left.
    fn rectIn(q: *const Asker, a: *const Box) [4]i32 {
        const r = rectOf(q.l, a, q.frame);
        if (!q.turn.vertical()) return r;
        const sz = q.size();
        const b = frame_mod.back(q.turn, .{ .x = r[0], .y = r[1], .width = r[2], .height = r[3] }, sz[0], sz[1]);
        return .{ b.x, b.y, b.width, b.height };
    }

    fn answer(context: ?*anyopaque, name: ?[*:0]const u8, ask: *const css.AnchorAsk) callconv(.c) ?*const f32 {
        const q: *Asker = @ptrCast(@alignCast(context.?));
        if (name == null) q.asked_default = true;
        const a = if (name) |n| (find(q.l, q.box, q.cb, std.mem.span(n)) catch {
            q.failed = true;
            return null;
        }) else q.default;
        const found = a orelse return null;
        const r = q.rectIn(found);
        const v: i32 = switch (ask.kind) {
            .side => if (q.axis == 0) r[0] +| along(r[2], ask.percent) else r[1] +| along(r[3], ask.percent),
            .size => if (ask.vertical) r[3] else r[2],
        };
        q.answered = @as(f32, @floatFromInt(v)) / seam.unit;
        return &q.answered;
    }
};

fn along(length: i32, percent: f32) i32 {
    return @intFromFloat(@round(@as(f32, @floatFromInt(length)) * percent / 100));
}

/// A box's style with its anchor functions worked out, its area and
/// anchor-centring put into insets and its frame (`frame`, cut to the
/// area): the style it is laid out with. In the layout's pool.
///
/// In a vertical frame (`frame.zig`) - the box's style seen there - its
/// insets, margins and sizes are worked out physically, as its anchors'
/// places, and seen in the frame again after: its area cut and its
/// self-alignment `normal` put through the frame's turn.
pub fn resolve(l: *Layout, box: *Box, given: *const css.Style, cb: ?*Box, frame: *position.Frame, mid: *[2]?i32) Error!*const css.Style {
    mid.* = .{ null, null };
    const vt = l.styler.vtable;
    const turn = frame_mod.outerOf(l, box);
    // The style seen in the frame - a fallback's turned there too -, and
    // its own.
    const st = if (turn.vertical()) try l.frames.turn(l.memory, given, turn) else given;
    const own = l.frames.ownOf(given);
    var q = Asker{ .l = l, .box = box, .cb = cb, .frame = frame.*, .turn = turn, .default = try defaultOfStyle(l, box, own, cb) };
    var query = css.AnchorQuery{ .function = &Asker.answer, .context = &q };
    const s = l.pool.create(css.Style) orelse return error.OutOfMemory;
    s.* = st.*;
    const pos = l.pool.create(css.Position) orelse return error.OutOfMemory;
    pos.* = st.position.*;
    pos.inset = own.position.inset;
    s.position = pos;
    const sizes = l.pool.create(css.Box) orelse return error.OutOfMemory;
    sizes.* = st.box.*;
    sizes.width = own.box.width;
    sizes.height = own.box.height;
    sizes.min_width = own.box.min_width;
    sizes.min_height = own.box.min_height;
    sizes.max_width = own.box.max_width;
    sizes.max_height = own.box.max_height;
    s.box = sizes;
    const edges = l.pool.create(css.Edges) orelse return error.OutOfMemory;
    edges.* = st.edges.*;
    edges.margin = own.edges.margin;
    s.edges = edges;
    const lay = l.pool.create(css.Layout) orelse return error.OutOfMemory;
    lay.* = st.layout.*;
    s.layout = lay;
    // Self-alignment `normal` put physically: low, centre or high across
    // and down, or about the anchor's centre.
    var share: [2]?Share = .{ null, null };

    // An area: the frame cut to it, its auto insets 0, `normal` put
    // toward the anchor.
    if (pos.position_area.first != .none) if (q.default) |a| {
        if (spansOf(pos.position_area, modeOf(st))) |spans| {
            const r = q.rectIn(a);
            const sz = q.size();
            const xs = [4]i32{ 0, r[0], r[0] +| r[2], sz[0] };
            const ys = [4]i32{ 0, r[1], r[1] +| r[3], sz[1] };
            const x0 = @min(xs[spans[0][0]], xs[@as(usize, spans[0][1]) + 1]);
            const x1 = @max(xs[spans[0][0]], xs[@as(usize, spans[0][1]) + 1]);
            const y0 = @min(ys[spans[1][0]], ys[@as(usize, spans[1][1]) + 1]);
            const y1 = @max(ys[spans[1][0]], ys[@as(usize, spans[1][1]) + 1]);
            const cut = frame_mod.into(turn, .{ .x = x0, .y = y0, .width = x1 -| x0, .height = y1 -| y0 }, sz[0], sz[1]);
            frame.bounds = .{ -cut.x, frame.width -| cut.x, -cut.y, frame.height -| cut.y };
            frame.x +|= cut.x;
            frame.y +|= cut.y;
            frame.width = cut.width;
            frame.height = cut.height;
            q.frame = frame.*;
            // `normal` toward the inset given where one alone is, as
            // Chrome 159 aligns it; else toward the anchor (`areaAlign`).
            const auto_in = [4]bool{ pos.inset[top].kind == .auto, pos.inset[right].kind == .auto, pos.inset[bottom].kind == .auto, pos.inset[left].kind == .auto };
            const across: ?Share = if (auto_in[left] and !auto_in[right]) .high else if (auto_in[right] and !auto_in[left]) .low else null;
            const down: ?Share = if (auto_in[top] and !auto_in[bottom]) .high else if (auto_in[bottom] and !auto_in[top]) .low else null;
            for (&pos.inset) |*i| if (i.kind == .auto) {
                i.* = px(0);
            };
            // Its auto margins none, as Chrome 159 has them in an area.
            for (&edges.margin) |*m| if (m.kind == .auto) {
                m.* = px(0);
            };
            // An area turned inside out - the anchor past the frame's
            // edge it runs to -: from that edge to the anchor's, `normal`
            // still toward the anchor, now on the other side, as Chrome
            // 159 puts it (since 1.78).
            const inverted = [2]bool{ xs[spans[0][0]] > xs[@as(usize, spans[0][1]) + 1], ys[spans[1][0]] > ys[@as(usize, spans[1][1]) + 1] };
            share = .{ across orelse turnedArea(areaAlign(spans[0]), inverted[0]), down orelse turnedArea(areaAlign(spans[1]), inverted[1]) };
            // The axes of the frame's alignment: `normal` there put as the
            // physical one along it.
            for (0..2) |i| {
                const al = if (i == 0) &lay.justify_self else &lay.align_self;
                if (al.kind != .auto and al.kind != .normal) continue;
                const lie = frame_mod.axisFrom(.horizontal, turn, i);
                var sh = share[lie.axis].?;
                if (lie.flipped) sh = switch (sh) {
                    .low => .high,
                    .high => .low,
                    else => sh,
                };
                al.kind = switch (sh) {
                    .low => if (i == 0) .left else .start,
                    .high => if (i == 0) .right else .end,
                    .centre => .center,
                    .anchor_centre => .anchor_center,
                };
            }
        }
    };
    const W = q.size()[0];
    const H = q.size()[1];
    // anchor() and anchor-size() worked out.
    if (pos.anchored != 0) {
        const calc_with = vt.calcWith;
        for (&pos.inset, 0..) |*v, i| {
            if (pos.anchored & (@as(u8, 1) << @intCast(i)) == 0) continue;
            const across = i == left or i == right;
            q.axis = if (across) 0 else 1;
            query.axis = q.axis;
            query.side = @intCast(i);
            v.* = worked(calc_with, l, v.*, if (across) W else H, &query) orelse .{};
        }
        if (pos.anchored & css.CSS_ANCHORED_SIZE != 0) {
            query.side = 4;
            const fields = [6]*css.Size{ &sizes.width, &sizes.height, &sizes.min_width, &sizes.min_height, &sizes.max_width, &sizes.max_height };
            const initial = [6]css.Size{ .{}, .{}, .{}, .{}, .{ .kind = .none }, .{ .kind = .none } };
            for (fields, initial, 0..) |f, init, i| {
                if (!anchoredSize(f.*)) continue;
                q.axis = @intCast(i % 2);
                query.axis = q.axis;
                f.* = worked(calc_with, l, f.*, if (i % 2 == 0) W else H, &query) orelse init;
            }
        }
        if (pos.anchored & css.CSS_ANCHORED_MARGIN != 0) {
            query.side = 4;
            for (&edges.margin, 0..) |*v, i| {
                if (!anchoredSize(v.*)) continue;
                q.axis = if (i == left or i == right) 0 else 1;
                query.axis = q.axis;
                v.* = worked(calc_with, l, v.*, W, &query) orelse px(0);
            }
        }
    }
    // Seen in the frame again.
    if (turn.vertical()) {
        pos.inset = frame_mod.turned(css.Size, pos.inset, turn);
        edges.margin = frame_mod.turned(css.Size, edges.margin, turn);
        std.mem.swap(css.Size, &sizes.width, &sizes.height);
        std.mem.swap(css.Size, &sizes.min_width, &sizes.min_height);
        std.mem.swap(css.Size, &sizes.max_width, &sizes.max_height);
    }
    // anchor-center: its auto insets and margins 0, centred on the
    // anchor's centre (`mid`, in the frame) and moved in to stay in the
    // room its insets leave, as Chrome 159 has it (`position.zig`).
    if (q.default) |a| {
        const r = rectOf(l, a, q.frame);
        if (lay.justify_self.kind == .anchor_center) {
            for ([2]usize{ left, right }) |i| {
                if (pos.inset[i].kind == .auto) pos.inset[i] = px(0);
                if (edges.margin[i].kind == .auto) edges.margin[i] = px(0);
            }
            mid[0] = r[0] +| @divTrunc(r[2], 2);
        }
        if (lay.align_self.kind == .anchor_center) {
            for ([2]usize{ top, bottom }) |i| {
                if (pos.inset[i].kind == .auto) pos.inset[i] = px(0);
                if (edges.margin[i].kind == .auto) edges.margin[i] = px(0);
            }
            mid[1] = r[1] +| @divTrunc(r[3], 2);
        }
    }
    l.default_asked = q.asked_default or st.position.position_area.first != .none or
        st.layout.justify_self.kind == .anchor_center or st.layout.align_self.kind == .anchor_center;
    return s;
}

/// Where self-alignment puts a box along a physical axis.
const Share = enum { low, centre, high, anchor_centre };

/// A box's default anchor by the style `st`: the anchor `position-anchor`
/// names; its implicit anchor for `auto`, and for `normal` where it has
/// an area (`position-area`).
fn defaultOfStyle(l: *Layout, box: *const Box, st: *const css.Style, cb: ?*const Box) Error!?*Box {
    const a = st.position.position_anchor;
    return switch (a.kind) {
        .name => find(l, box, cb, std.mem.span(a.name.?)),
        .auto => implicitOf(box, cb),
        .normal => if (st.position.position_area.first != .none) implicitOf(box, cb) else null,
        else => null,
    };
}

fn insetPx(l: *Layout, size: css.Size, basis: i32) ?i32 {
    if (size.kind != .length_percentage) return null;
    return l.length(size.value, basis);
}

fn px(v: f32) css.Size {
    return .{ .kind = .length_percentage, .value = .{ .kind = .length, .px = v } };
}

fn anchoredSize(s: css.Size) bool {
    return (s.kind == .length_percentage or s.kind == .fit_content_of) and s.value.kind == .expression;
}

/// A value with anchor functions worked out, in pixels; null where it
/// is invalid.
fn worked(calc_with: anytype, l: *Layout, v: css.Size, basis: i32, query: *const css.AnchorQuery) ?css.Size {
    if (!anchoredSize(v)) return v;
    const f = calc_with orelse return null;
    const result = f(l.styler.context, v.value.expression.?, @as(f32, @floatFromInt(basis)) / seam.unit, query);
    if (std.math.isNan(result)) return null;
    var out = v;
    out.value = .{ .kind = .length, .px = result };
    return out;
}

/// Where the self-alignment `normal` puts a box in an area of the tracks
/// `span` along a physical axis: toward the anchor, about its centre
/// over all three.
/// `sh` as an area turned inside out (`inverted`) has it: its low and
/// high sides changed over.
fn turnedArea(sh: Share, inverted: bool) Share {
    if (!inverted) return sh;
    return switch (sh) {
        .low => .high,
        .high => .low,
        else => sh,
    };
}

fn areaAlign(span: [2]u2) Share {
    if (span[0] == 0 and span[1] == 2) return .anchor_centre;
    if (span[0] == 1 and span[1] == 1) return .centre;
    if (span[1] <= 1) return .high;
    return .low;
}

// --- areas: as css.library reads them (style/anchors.zig) --------------------------

const Kw = css.AreaKeyword;
const x_high: u8 = 1;
const y_high: u8 = 2;
const vertical_bit: u8 = 4;

fn modeOf(st: *const css.Style) u8 {
    const rtl = st.text.direction == .rtl;
    return switch (st.text.writing_mode) {
        .horizontal_tb => if (rtl) x_high else 0,
        .vertical_rl, .sideways_rl => x_high | vertical_bit | (if (rtl) y_high else 0),
        .vertical_lr => vertical_bit | (if (rtl) y_high else 0),
        .sideways_lr => vertical_bit | (if (rtl) 0 else y_high),
    };
}

const Rel = enum { start, end, span_start, span_end, center, all };
const Axis = enum { x, y, block, @"inline", free };
const Word = struct { axis: Axis, rel: Rel, physical: bool = false };

fn wordOf(k: Kw) Word {
    const i = @intFromEnum(k);
    const rels = [4]Rel{ .start, .end, .span_start, .span_end };
    const groups = [_]struct { Kw, Axis, bool }{
        .{ .left, .x, true },                       .{ .x_start, .x, false },              .{ .self_x_start, .x, false },
        .{ .top, .y, true },                        .{ .y_start, .y, false },              .{ .self_y_start, .y, false },
        .{ .block_start, .block, false },           .{ .self_block_start, .block, false }, .{ .inline_start, .@"inline", false },
        .{ .self_inline_start, .@"inline", false }, .{ .start, .free, false },             .{ .self_start, .free, false },
    };
    if (k == .center or k == .none) return .{ .axis = .free, .rel = .center };
    if (k == .span_all) return .{ .axis = .free, .rel = .all };
    for (groups) |g| {
        const first = @intFromEnum(g[0]);
        if (i >= first and i < first + 4) return .{ .axis = g[1], .rel = rels[i - first], .physical = g[2] };
    }
    return .{ .axis = .free, .rel = .center };
}

fn spanOf(rel: Rel, high: bool) [2]u2 {
    return switch (rel) {
        .start => if (high) .{ 2, 2 } else .{ 0, 0 },
        .end => if (high) .{ 0, 0 } else .{ 2, 2 },
        .span_start => if (high) .{ 1, 2 } else .{ 0, 1 },
        .span_end => if (high) .{ 0, 1 } else .{ 1, 2 },
        .center => .{ 1, 1 },
        .all => .{ 0, 2 },
    };
}

fn axisOf(axis: Axis, mode: u8) u1 {
    const vertical = mode & vertical_bit != 0;
    return switch (axis) {
        .x => 0,
        .y => 1,
        .block => if (vertical) 0 else 1,
        else => if (vertical) 1 else 0,
    };
}

fn place(out: *[2][2]u2, w: Word, axis: u1, mode: u8) void {
    const high = !w.physical and (if (axis == 0) mode & x_high != 0 else mode & y_high != 0);
    out[axis] = spanOf(w.rel, high);
}

/// An area's tracks across and down, as css.library's `spansOf` reads
/// them.
fn spansOf(area: css.PositionArea, mode: u8) ?[2][2]u2 {
    if (area.first == .none) return null;
    var out: [2][2]u2 = .{ .{ 0, 2 }, .{ 0, 2 } };
    const a = wordOf(area.first);
    const block = axisOf(.block, mode);
    if (area.second == .none) {
        if (a.axis == .free) {
            place(&out, a, 0, mode);
            place(&out, a, 1, mode);
        } else place(&out, a, axisOf(a.axis, mode), mode);
        return out;
    }
    const b = wordOf(area.second);
    if (a.axis == .free and b.axis == .free) {
        place(&out, a, block, mode);
        place(&out, b, 1 - block, mode);
    } else if (a.axis == .free) {
        const bx = axisOf(b.axis, mode);
        place(&out, b, bx, mode);
        place(&out, a, 1 - bx, mode);
    } else {
        const ax = axisOf(a.axis, mode);
        place(&out, a, ax, mode);
        place(&out, b, if (b.axis == .free) 1 - ax else axisOf(b.axis, mode), mode);
    }
    return out;
}

// --- fallbacks -----------------------------------------------------------------------

/// The styles a box is tried with, in turn: its own, then its
/// fallbacks' - in `position-try-order`'s order of the room their insets
/// leave, the most first, where it gives one.
pub fn candidates(l: *Layout, box: *Box, cb: ?*Box, frame: position.Frame, out: []*const css.Style) Error![]*const css.Style {
    var n: usize = 0;
    out[n] = box.style;
    n += 1;
    for (box.try_styles) |st| {
        if (n == out.len) break;
        out[n] = st;
        n += 1;
    }
    const order = box.style.position.try_order;
    if (order == .normal or n < 2) return out[0..n];
    var room: [position.max_candidates]i32 = undefined;
    for (out[0..n], 0..) |st, i| {
        var f = frame;
        var mid: [2]?i32 = undefined;
        const r = try resolve(l, box, st, cb, &f, &mid);
        const vertical = box.style.text.writing_mode != .horizontal_tb;
        const across = switch (order) {
            .most_width => true,
            .most_height => false,
            .most_inline_size => !vertical,
            else => vertical,
        };
        const lo = insetPx(l, r.position.inset[if (across) left else top], if (across) f.width else f.height) orelse 0;
        const hi = insetPx(l, r.position.inset[if (across) right else bottom], if (across) f.width else f.height) orelse 0;
        room[i] = (if (across) f.width else f.height) -| lo -| hi;
    }
    // Stable: the most room first.
    var i: usize = 1;
    while (i < n) : (i += 1) {
        var j = i;
        while (j > 0 and room[j] > room[j - 1]) : (j -= 1) {
            std.mem.swap(i32, &room[j], &room[j - 1]);
            std.mem.swap(*const css.Style, &out[j], &out[j - 1]);
        }
    }
    return out[0..n];
}

/// Whether a margin box `outer` fits in the room `room` (x0, y0, x1,
/// y1).
pub fn fits(outer: [4]i32, room: [4]i32) bool {
    return outer[0] >= room[0] and outer[1] >= room[1] and outer[2] <= room[2] and outer[3] <= room[3];
}

/// Whether a box's default anchor is out of sight: clipped away whole
/// by a box between it and the box's containing block that clips, or
/// not visible (`visibility`), as Chrome 159 hides the box then
/// (css-anchor-position's position-visibility-anchor-visible-css-
/// visibility; since 1.78: clipped alone).
pub fn anchorHidden(l: *Layout, a: *const Box, cb: ?*const Box) bool {
    if (a.style.text.visibility != .visible) return true;
    var at = a.parent;
    while (at) |c| : (at = c.parent) {
        if (cb != null and c == cb.?) break;
        if (c.kind == .text or c.kind == .@"inline") continue;
        if (!c.flags.clips and !c.flags.scrolls) continue;
        if (c.flags.scrolls) l.anchored_scrolls = true;
        // The anchor's border box from the clipping box's, as what is
        // between and the box itself are scrolled.
        const r = rectOf(l, a, .{ .anchor = c, .x = 0, .y = 0, .width = c.width, .height = c.height, .rtl = false });
        const own = scrolledOf(l, c);
        const ax = r[0] -| own[0];
        const ay = r[1] -| own[1];
        const x1 = c.width -| c.border[right];
        const y1 = c.height -| c.border[bottom];
        if (ax +| r[2] <= c.border[left] or ax >= x1 or ay +| r[3] <= c.border[top] or ay >= y1) return true;
    }
    return false;
}
