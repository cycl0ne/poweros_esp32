// SPDX-License-Identifier: MIT
//! Blocks laid out in normal flow (CSS 2's 10.3, 10.6 and 8.3.1, CSS
//! Box Sizing 3): each block's width from its containing block's, its
//! children stacked down it, their margins collapsing where they adjoin,
//! and its height from what they take; the lines of a block of inline
//! content are `line.zig`'s.
//!
//! **Margins collapse** as Blink's LayoutNG collapses them, by struts: a
//! strut is the margins that adjoin so far - the largest positive and
//! the most negative -, and a block hands its caller the strut that
//! collapses through its top edge (its own top margin, and its first
//! child's where nothing parts them), the one at its bottom edge, and
//! whether the two meet (a block of no height through which margins
//! collapse). The caller places it below what came before by the strut
//! that ends there. A flow root - the root, an inline block, a block
//! whose overflow is not visible, a table, flex or grid laid out as a
//! block for now - keeps its children's margins inside.
//!
//! **Widths** solve CSS 2's equation of the margins, borders, paddings
//! and width with the containing block's, `auto` margins taking what is
//! left over, `min-width` and `max-width` then holding it in, and
//! `box-sizing` saying whether a width given is the content's or the
//! border box's. An inline block is as wide as its content asks, within
//! the room there is (shrink to fit), from its content's least and
//! greatest widths (`intrinsic`). The HTML `align` of an element puts
//! its block-level descendants of a set width at the side it names.
//!
//! **A replaced box** - a picture - is as large as CSS 2's 10.3.2 and
//! 10.6.2 say: a size its style gives, the other side from it by its
//! ratio, else its natural size; held in by its least and greatest
//! sizes, by the table of 10.4 where both sides are its own; 300 by 150
//! pixels where it has no natural size. Its `aspect-ratio`, where not
//! `auto`, is its ratio in place of its own.
//!
//! In the flow's own directions: a box's start side is the left one
//! where its containing block runs left to right, the right one where
//! it runs right to left; the block direction is down, until row 17
//! sets text vertically.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const Pool = memory_mod.Pool;
const PointerMap = memory_mod.PointerMap;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const line = @import("line.zig");
const hints = @import("hints.zig");
const tree = @import("../tree.zig");

const Box = box_mod.Box;
const Face = box_mod.Face;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Error = memory_mod.Error;

/// What a page is laid out with: its fonts, and memory for what layout
/// leaves.
pub const Layout = struct {
    memory: Memory,
    /// The lines' arrays: given back whole before the page is laid out
    /// again.
    pool: *Pool,
    fonts: seam.Fonts,
    styler: seam.Styler,
    /// The fonts opened, one for each font group the cascade made.
    faces: PointerMap(*Face) = .{},
    face_list: memory_mod.List(*Face) = .{},
    quirks: bool = false,

    pub fn deinit(l: *Layout) void {
        for (l.face_list.items()) |f| {
            l.fonts.close(f.font);
            l.memory.destroy(Face, f);
        }
        l.face_list.deinit(l.memory);
        l.faces.deinit(l.memory);
    }

    /// The font of a font group, opened once.
    pub fn face(l: *Layout, font: *const css.Font) Error!*const Face {
        if (l.faces.get(font)) |f| return f.*;
        const f = l.memory.create(Face) orelse return error.OutOfMemory;
        errdefer l.memory.destroy(Face, f);
        var metrics: seam.Metrics = undefined;
        const opened = l.fonts.open(font, &metrics) orelse return error.OutOfMemory;
        errdefer l.fonts.close(opened);
        f.* = .{ .font = opened, .metrics = metrics, .size = seam.fromPx(font.size) };
        try l.face_list.append(l.memory, f);
        errdefer l.face_list.len -= 1;
        try l.faces.put(l.memory, font, f);
        return f;
    }

    /// A length-percentage in 64ths, its percentage of `basis`.
    pub fn length(l: *Layout, value: css.LengthPercentage, basis: i32) i32 {
        if (value.kind == .expression) {
            const e = value.expression orelse return 0;
            return seam.fromPx(l.styler.vtable.calc(l.styler.context, e, toPx(basis)));
        }
        if (value.kind == .length) return seam.fromPx(value.px);
        return seam.fromPx(value.px) + percentOf(value.percent, basis);
    }
};

fn toPx(value: i32) f32 {
    return @as(f32, @floatFromInt(value)) / seam.unit;
}

/// `percent` of `basis`, as Blink takes a percentage of a length: the
/// product in floating point, the fraction below a 64th dropped.
pub fn percentOf(percent: f32, basis: i32) i32 {
    return seam.fromPx(percent * toPx(basis) / 100);
}

/// The margins that adjoin: the largest positive and the most negative.
pub const Strut = struct {
    positive: i32 = 0,
    negative: i32 = 0,

    pub fn add(s: *Strut, margin: i32) void {
        if (margin > 0) s.positive = @max(s.positive, margin) else s.negative = @min(s.negative, margin);
    }

    pub fn merge(s: *Strut, other: Strut) void {
        s.positive = @max(s.positive, other.positive);
        s.negative = @min(s.negative, other.negative);
    }

    pub fn sum(s: Strut) i32 {
        return s.positive + s.negative;
    }
};

/// What a block is laid out in.
pub const Containing = struct {
    /// The containing block's content width, and its height where it is
    /// known (percentages of it are worked out against it).
    width: i32,
    height: ?i32 = null,
    /// It runs right to left.
    rtl: bool = false,
    /// The side an HTML `align` above puts blocks of a set width at.
    align_blocks: ?hints.Alignment = null,
    /// The box is as wide as its content asks, within `width`: an inline
    /// block.
    shrink: bool = false,
};

/// What laying out a block hands its caller about its margins.
pub const Outcome = struct {
    /// The margins that collapse through its top edge, and at its bottom
    /// edge.
    top: Strut = .{},
    bottom: Strut = .{},
    /// The two meet: nothing parts its top margin from its bottom one.
    through: bool = false,
};

/// A box's least and greatest content widths: the widest thing that
/// cannot break, and the whole of it on lines that break only where
/// they must.
pub const Sizes = struct { min: i32 = 0, max: i32 = 0 };

/// The paddings, borders and margins that do not depend on the box's
/// width: all but the `auto` margins, percentages of the containing
/// block's width.
pub fn resolveEdges(l: *Layout, box: *Box, cb_width: i32) void {
    if (box.flags.anonymous) {
        box.margin = .{ 0, 0, 0, 0 };
        box.border = .{ 0, 0, 0, 0 };
        box.padding = .{ 0, 0, 0, 0 };
        return;
    }
    const e = box.style.edges;
    for (0..4) |side| {
        box.padding[side] = @max(0, l.length(e.padding[side], cb_width));
        box.border[side] = if (e.border_style[side] == .none or e.border_style[side] == .hidden) 0 else seam.fromPx(e.border_width[side]);
        const m = e.margin[side];
        box.margin[side] = if (m.kind == .length_percentage) l.length(m.value, cb_width) else 0;
    }
    if (box.flags.split_start) {
        box.margin[left] = 0;
        box.border[left] = 0;
        box.padding[left] = 0;
    }
    if (box.flags.split_end) {
        box.margin[right] = 0;
        box.border[right] = 0;
        box.padding[right] = 0;
    }
}

fn borderPadding(box: *const Box, a: usize, b: usize) i32 {
    return box.border[a] + box.border[b] + box.padding[a] + box.padding[b];
}

/// A width or height as a content-box size: null for `auto`, for a
/// percentage of a size not known, and for what only the content can
/// say (`sizes` then says it).
fn specified(l: *Layout, box: *Box, size: css.Size, basis: ?i32, bp: i32, sizes: ?Sizes, available: i32) ?i32 {
    const v: i32 = switch (size.kind) {
        .auto, .none, .stretch => return null,
        .length_percentage => blk: {
            if (size.value.kind != .length and basis == null) return null;
            break :blk l.length(size.value, basis orelse 0);
        },
        .min_content => return if (sizes) |s| s.min else null,
        .max_content => return if (sizes) |s| s.max else null,
        .fit_content => return if (sizes) |s| @min(s.max, @max(s.min, available - bp)) else null,
        .fit_content_of => blk: {
            const s = sizes orelse return null;
            const limit = l.length(size.value, basis orelse 0);
            break :blk @min(s.max, @max(s.min, limit)) + if (box.style.box.box_sizing == .border_box) bp else 0;
        },
    };
    return if (box.style.box.box_sizing == .border_box) @max(0, v - bp) else @max(0, v);
}

fn needsSizes(size: css.Size) bool {
    return switch (size.kind) {
        .min_content, .max_content, .fit_content, .fit_content_of => true,
        else => false,
    };
}

/// A block's width and its `auto` margins, as CSS 2's 10.3.3 solves
/// them, held in by `min-width` and `max-width` (10.4).
fn resolveWidth(l: *Layout, box: *Box, cb: Containing) Error!void {
    if (box.flags.anonymous) {
        box.width = cb.width;
        return;
    }
    const st = box.style;
    const bp = borderPadding(box, left, right);
    var sizes: ?Sizes = null;
    if (cb.shrink or needsSizes(st.box.width) or needsSizes(st.box.min_width) or needsSizes(st.box.max_width)) {
        sizes = try intrinsic(l, box);
    }
    const margins = st.edges.margin;
    const start_auto = margins[left].kind == .auto;
    const end_auto = margins[right].kind == .auto;
    var width = specified(l, box, st.box.width, cb.width, bp, sizes, cb.width);
    if (width == null and cb.shrink) {
        const s = sizes.?;
        const room = cb.width - box.margin[left] - box.margin[right] - bp;
        width = @min(@max(s.min, room), s.max);
    }
    var used = solve(box, cb, width, start_auto, end_auto, bp);
    if (st.box.max_width.kind != .none) {
        if (specified(l, box, st.box.max_width, cb.width, bp, sizes, cb.width)) |most| {
            if (used > most) used = solve(box, cb, most, start_auto, end_auto, bp);
        }
    }
    if (specified(l, box, st.box.min_width, cb.width, bp, sizes, cb.width)) |least| {
        if (used < least) used = solve(box, cb, least, start_auto, end_auto, bp);
    }
    box.width = used + bp;
}

/// CSS 2's equation solved for a content width `width` (null for
/// `auto`): the margins it leaves are put in the box; the content width
/// is answered.
fn solve(box: *Box, cb: Containing, width: ?i32, start_auto_in: bool, end_auto_in: bool, bp: i32) i32 {
    const start: usize = if (cb.rtl) right else left;
    const end: usize = if (cb.rtl) left else right;
    var start_auto = start_auto_in;
    var end_auto = end_auto_in;
    if (cb.rtl) std.mem.swap(bool, &start_auto, &end_auto);
    if (cb.shrink) {
        // An inline block's auto margins are none.
        if (start_auto) box.margin[start] = 0;
        if (end_auto) box.margin[end] = 0;
        return width.?;
    }
    if (start_auto) box.margin[start] = 0;
    if (end_auto) box.margin[end] = 0;
    const w = width orelse {
        return @max(0, cb.width - box.margin[left] - box.margin[right] - bp);
    };
    const left_over = cb.width - box.margin[left] - box.margin[right] - bp - w;
    if (start_auto and end_auto) {
        if (left_over > 0) {
            box.margin[start] = @divTrunc(left_over, 2);
            box.margin[end] = left_over - box.margin[start];
        }
    } else if (start_auto) {
        box.margin[start] = cb.width - box.margin[end] - bp - w;
    } else if (end_auto) {
        box.margin[end] = cb.width - box.margin[start] - bp - w;
    } else if (cb.align_blocks) |a| {
        // HTML's `align`: the margin box put at its side.
        const room = @max(0, left_over);
        switch (a) {
            .center => {
                const shift = @divTrunc(room, 2);
                box.margin[left] += shift;
                box.margin[right] = cb.width - bp - w - box.margin[left];
            },
            .left => box.margin[right] = cb.width - bp - w - box.margin[left],
            .right => {
                box.margin[left] += room;
                box.margin[right] = cb.width - bp - w - box.margin[left];
            },
        }
    } else {
        // Over-constrained: the end margin gives way.
        box.margin[end] = cb.width - box.margin[start] - bp - w;
    }
    return w;
}

// --- replaced boxes --------------------------------------------------

/// What CSS 2 makes a box of no natural size: 300 by 150 pixels.
const default_width: i32 = 300 * seam.unit;
const default_height: i32 = 150 * seam.unit;
const no_limit: i32 = std.math.maxInt(i32) / 2;

/// A replaced box's natural size and ratio, in 64ths.
const Natural = struct {
    width: ?i32 = null,
    height: ?i32 = null,
    /// A width and a height.
    ratio: ?[2]i64 = null,
    /// Without a natural size it is 300 by 150 (a picture, a canvas, a
    /// video, a frame); the others - form controls, whose content makes
    /// their size, a later row's - are as large as their style says.
    defaults: bool = false,
};

/// A picture's natural size; a `<canvas>`'s, its `width` and `height`
/// (300 and 150 unless given). Its ratio its own, or its
/// `aspect-ratio`'s where that is not `auto`, or where it has none of
/// its own.
fn naturalOf(box: *const Box) Natural {
    var n = Natural{};
    if (box.picture) |p| {
        n.defaults = true;
        if (p.width > 0) n.width = p.width;
        if (p.height > 0) n.height = p.height;
    } else if (box.node) |node| {
        switch (tree.tagIn(node)) {
            .canvas => {
                n.defaults = true;
                const w = if (tree.attributeValue(node, "width")) |v| hints.nonNegative(v) orelse 300 else 300;
                const h = if (tree.attributeValue(node, "height")) |v| hints.nonNegative(v) orelse 150 else 150;
                n.width = @as(i32, @intCast(@min(w, 1 << 20))) * seam.unit;
                n.height = @as(i32, @intCast(@min(h, 1 << 20))) * seam.unit;
            },
            .img, .video, .iframe => n.defaults = true,
            else => {},
        }
    }
    if (n.width) |w| {
        if (n.height) |h| {
            if (w > 0 and h > 0) n.ratio = .{ w, h };
        }
    }
    const ar = box.style.box.aspect_ratio;
    const ar_w = seam.fromPx(ar.width);
    const ar_h = seam.fromPx(ar.height);
    if (ar_w > 0 and ar_h > 0 and (!ar.auto or n.ratio == null)) n.ratio = .{ ar_w, ar_h };
    return n;
}

/// `v` taken through a ratio, `v` times `to` over `from`, the 64th
/// below dropped as Blink's `LayoutUnit::MulDiv` drops it.
fn through(v: i32, to: i64, from: i64) i32 {
    if (from == 0) return 0;
    const q = @divTrunc(@as(i64, v) * to, from);
    return @intCast(std.math.clamp(q, -@as(i64, no_limit), @as(i64, no_limit)));
}

fn clampSize(v: i32, least: i32, most: i32) i32 {
    return @max(least, @min(v, most));
}

/// A replaced box's content box, across and down (CSS 2's 10.3.2,
/// 10.6.2 and 10.4): a side its style gives, the other from it by the
/// box's ratio, else from its natural size; each held in by its least
/// and greatest. `cb_width` is null for its size alone, an intrinsic
/// width: a percentage of it is then none. `bp_w` and `bp_h` are its
/// borders and paddings across and down.
pub fn replacedSize(l: *Layout, box: *Box, cb_width: ?i32, cb_height: ?i32, bp_w: i32, bp_h: i32) [2]i32 {
    const st = box.style.box;
    const n = naturalOf(box);
    const default_w: i32 = if (n.defaults) default_width else 0;
    const default_h: i32 = if (n.defaults) default_height else 0;
    const least_w = specified(l, box, st.min_width, cb_width, bp_w, null, 0) orelse 0;
    const most_w = @max(least_w, specified(l, box, st.max_width, cb_width, bp_w, null, 0) orelse no_limit);
    const least_h = specified(l, box, st.min_height, cb_height, bp_h, null, 0) orelse 0;
    const most_h = @max(least_h, specified(l, box, st.max_height, cb_height, bp_h, null, 0) orelse no_limit);
    const given_w = specified(l, box, st.width, cb_width, bp_w, null, 0);
    const given_h = specified(l, box, st.height, cb_height, bp_h, null, 0);
    if (given_w) |gw| {
        const w = clampSize(gw, least_w, most_w);
        const h = given_h orelse if (n.ratio) |r| through(w, r[1], r[0]) else n.height orelse default_h;
        return .{ w, clampSize(h, least_h, most_h) };
    }
    if (given_h) |gh| {
        const h = clampSize(gh, least_h, most_h);
        const w = if (n.ratio) |r| through(h, r[0], r[1]) else n.width orelse default_w;
        return .{ clampSize(w, least_w, most_w), h };
    }
    const r = n.ratio orelse return .{
        clampSize(n.width orelse default_w, least_w, most_w),
        clampSize(n.height orelse default_h, least_h, most_h),
    };
    // Both sides its own, by its ratio; with a ratio and no size, as wide
    // as the room there is (CSS 2's suggestion).
    const w = n.width orelse if (n.height) |nh| through(nh, r[0], r[1]) else if (cb_width) |cw| @max(0, cw - box.margin[left] - box.margin[right] - bp_w) else default_w;
    const h = if (n.width == null and n.height != null) n.height.? else through(w, r[1], r[0]);
    return heldIn(w, h, r, least_w, most_w, least_h, most_h);
}

/// CSS 2's table of 10.4: a size `w` by `h` of ratio `r` held in by its
/// least and greatest widths and heights, the ratio kept as far as they
/// let it be.
fn heldIn(w: i32, h: i32, r: [2]i64, least_w: i32, most_w: i32, least_h: i32, most_h: i32) [2]i32 {
    if (w <= 0 or h <= 0) return .{ clampSize(w, least_w, most_w), clampSize(h, least_h, most_h) };
    const wide = @as(i64, w);
    const high = @as(i64, h);
    if (w > most_w and h > most_h) {
        if (@as(i64, most_w) * high <= @as(i64, most_h) * wide) return .{ most_w, @max(least_h, through(most_w, r[1], r[0])) };
        return .{ @max(least_w, through(most_h, r[0], r[1])), most_h };
    }
    if (w < least_w and h < least_h) {
        if (@as(i64, least_w) * high <= @as(i64, least_h) * wide) return .{ @min(most_w, through(least_h, r[0], r[1])), least_h };
        return .{ least_w, @min(most_h, through(least_w, r[1], r[0])) };
    }
    if (w < least_w and h > most_h) return .{ least_w, most_h };
    if (w > most_w and h < least_h) return .{ most_w, least_h };
    if (w > most_w) return .{ most_w, @max(through(most_w, r[1], r[0]), least_h) };
    if (w < least_w) return .{ least_w, @min(through(least_w, r[1], r[0]), most_h) };
    if (h > most_h) return .{ @max(through(most_h, r[0], r[1]), least_w), most_h };
    if (h < least_h) return .{ @min(through(least_h, r[0], r[1]), most_w), least_h };
    return .{ w, h };
}

/// The borders and fixed paddings of two sides, from the style alone,
/// before the box's edges are resolved.
fn fixedBorderPadding(st: *const css.Style, a: usize, b: usize) i32 {
    var v: i32 = 0;
    const e = st.edges;
    for ([_]usize{ a, b }) |side| {
        if (e.padding[side].kind == .length) v += seam.fromPx(e.padding[side].px);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) v += seam.fromPx(e.border_width[side]);
    }
    return v;
}

/// A size taken of the containing block's: a percentage, or a
/// calculation that may hold one.
fn isPercentage(size: css.Size) bool {
    return size.kind == .length_percentage and size.value.kind != .length;
}

/// The root element's box laid out for a viewport `width` by `height`,
/// in 64ths.
pub fn layoutRoot(l: *Layout, root: *Box, width: i32, height: i32) Error!void {
    const cb = Containing{ .width = width, .height = height, .rtl = root.style.text.direction == .rtl };
    _ = try layoutBlock(l, root, cb);
    root.x = root.margin[left];
    root.y = root.margin[top];
}

/// A block laid out in `cb`: its edges, width, children and height. Its
/// place is the caller's to set.
pub fn layoutBlock(l: *Layout, box: *Box, cb: Containing) Error!Outcome {
    resolveEdges(l, box, cb.width);
    const st = box.style;
    const anonymous = box.flags.anonymous;
    const replaced = box.flags.replaced;
    const bp_block = borderPadding(box, top, bottom);
    var height: ?i32 = null;
    if (replaced) {
        const bp = borderPadding(box, left, right);
        const size = replacedSize(l, box, cb.width, cb.height, bp, bp_block);
        _ = solve(box, cb, size[0], st.edges.margin[left].kind == .auto, st.edges.margin[right].kind == .auto, bp);
        box.width = size[0] + bp;
        height = size[1];
    } else {
        try resolveWidth(l, box, cb);
        if (!anonymous) height = specified(l, box, st.box.height, cb.height, bp_block, null, 0);
    }
    const content_width = box.contentWidth();
    // A replaced box's size is held in already.
    const least: i32 = if (anonymous or replaced) 0 else specified(l, box, st.box.min_height, cb.height, bp_block, null, 0) orelse 0;
    const most: ?i32 = if (anonymous or replaced or st.box.max_height.kind == .none) null else specified(l, box, st.box.max_height, cb.height, bp_block, null, 0);

    const flow_root = box.flags.flow_root;
    const top_collapses = !flow_root and box.border[top] == 0 and box.padding[top] == 0;
    const bottom_collapses = !flow_root and box.border[bottom] == 0 and box.padding[bottom] == 0 and height == null and least == 0;
    var out = Outcome{};
    out.top.add(box.margin[top]);
    var content: i32 = 0;
    var empty = true;
    var inner_bottom = Strut{};
    box.first_baseline = null;
    box.last_baseline = null;
    const inner = Containing{
        .width = content_width,
        .height = height,
        .rtl = st.text.direction == .rtl,
        .align_blocks = if (box.node) |n| (hints.alignsDescendants(n) orelse cb.align_blocks) else cb.align_blocks,
    };
    if (box.flags.replaced) {
        empty = false;
    } else if (box.flags.lines) {
        const r = try line.layout(l, box, content_width, inner);
        if (r.nonempty) {
            empty = false;
            content = r.height;
            box.first_baseline = r.first_baseline + box.border[top] + box.padding[top];
            box.last_baseline = r.last_baseline + box.border[top] + box.padding[top];
        }
    } else if (box.first != null) {
        const r = try layoutChildren(l, box, inner, top_collapses);
        if (top_collapses) out.top.merge(r.top);
        empty = r.through;
        if (bottom_collapses) {
            inner_bottom = r.bottom;
            content = r.height;
        } else {
            content = r.height + r.bottom.sum();
        }
    }
    var used = height orelse content;
    if (most) |m| used = @min(used, m);
    used = @max(used, least);
    box.height = used + bp_block;
    if (box.flags.list_item) try line.placeMarker(l, box);

    out.bottom.add(box.margin[bottom]);
    if (bottom_collapses and !empty) out.bottom.merge(inner_bottom);
    if (empty and top_collapses and bottom_collapses and used == 0 and !replaced) {
        out.through = true;
        out.bottom.merge(inner_bottom);
    } else if (empty and !top_collapses and bottom_collapses) {
        out.bottom.merge(inner_bottom);
    }
    if (flow_root) {
        // Nothing inside collapses with its own margins.
        out.top = .{};
        out.top.add(box.margin[top]);
        out.bottom = .{};
        out.bottom.add(box.margin[bottom]);
        out.through = false;
    }
    return out;
}

const Children = struct {
    height: i32 = 0,
    top: Strut = .{},
    bottom: Strut = .{},
    through: bool = true,
};

/// A block's block children stacked down its content box, each placed
/// in the block's border box.
fn layoutChildren(l: *Layout, parent: *Box, inner: Containing, top_collapses: bool) Error!Children {
    var r = Children{};
    var y: i32 = 0;
    var pending = Strut{};
    var at_top = top_collapses;
    const x0 = parent.border[left] + parent.padding[left];
    const y0 = parent.border[top] + parent.padding[top];
    var child = parent.first;
    while (child) |c| : (child = c.next) {
        const o = try layoutBlock(l, c, inner);
        c.x = x0 + c.margin[left];
        if (o.through) {
            if (at_top) {
                r.top.merge(o.top);
                r.top.merge(o.bottom);
                c.y = y0;
            } else {
                var before = pending;
                before.merge(o.top);
                c.y = y0 + y + before.sum();
                pending.merge(o.top);
                pending.merge(o.bottom);
            }
            continue;
        }
        r.through = false;
        if (at_top) {
            r.top.merge(o.top);
            c.y = y0;
            at_top = false;
        } else {
            pending.merge(o.top);
            c.y = y0 + y + pending.sum();
        }
        y = c.y - y0 + c.height;
        pending = o.bottom;
        if (parent.first_baseline == null) {
            if (c.first_baseline) |b| parent.first_baseline = c.y + b;
        }
        if (c.last_baseline) |b| parent.last_baseline = c.y + b;
    }
    r.height = y;
    r.bottom = pending;
    return r;
}

/// An atomic inline - an inline block - laid out in the room `cb`
/// leaves it: as wide as its content asks unless its width is set.
pub fn layoutAtomic(l: *Layout, box: *Box, cb: Containing) Error!void {
    var shrink = cb;
    shrink.shrink = true;
    shrink.align_blocks = null;
    _ = try layoutBlock(l, box, shrink);
}

/// A box's least and greatest content widths (CSS Sizing 3's min- and
/// max-content), its own paddings and borders not counted.
pub fn intrinsic(l: *Layout, box: *Box) Error!Sizes {
    if (box.flags.replaced) {
        const st = box.style;
        const w = replacedSize(l, box, null, null, fixedBorderPadding(st, left, right), fixedBorderPadding(st, top, bottom))[0];
        // A percentage width lets it be as narrow as its container
        // (CSS Sizing 3's compressible replaced elements).
        const compressible = isPercentage(st.box.width) or isPercentage(st.box.max_width);
        return .{ .min = if (compressible) 0 else w, .max = w };
    }
    if (box.flags.lines) return line.intrinsic(l, box);
    var s = Sizes{};
    var child = box.first;
    while (child) |c| : (child = c.next) {
        const contribution = try contributionOf(l, c);
        s.min = @max(s.min, contribution.min);
        s.max = @max(s.max, contribution.max);
    }
    return s;
}

/// What a box adds to its container's least and greatest widths: its
/// margin box at each, a width of its own set in length.
pub fn contributionOf(l: *Layout, box: *Box) Error!Sizes {
    if (box.flags.anonymous and box.kind == .block) return intrinsic(l, box);
    const st = box.style;
    var outer: i32 = 0;
    const e = st.edges;
    for ([_]usize{ left, right }) |side| {
        if (e.padding[side].kind == .length) outer += seam.fromPx(e.padding[side].px);
        if (e.border_style[side] != .none and e.border_style[side] != .hidden) outer += seam.fromPx(e.border_width[side]);
        if (e.margin[side].kind == .length_percentage and e.margin[side].value.kind == .length) outer += seam.fromPx(e.margin[side].value.px);
    }
    const bp_inner = outer - marginsOf(st);
    var s: Sizes = undefined;
    const w = st.box.width;
    if (w.kind == .length_percentage and w.value.kind == .length) {
        var v = seam.fromPx(w.value.px);
        if (st.box.box_sizing == .border_box) v = @max(0, v - bp_inner);
        s = .{ .min = v, .max = v };
    } else {
        s = try intrinsic(l, box);
    }
    if (st.box.max_width.kind == .length_percentage and st.box.max_width.value.kind == .length) {
        var most = seam.fromPx(st.box.max_width.value.px);
        if (st.box.box_sizing == .border_box) most = @max(0, most - bp_inner);
        s.min = @min(s.min, most);
        s.max = @min(s.max, most);
    }
    if (st.box.min_width.kind == .length_percentage and st.box.min_width.value.kind == .length) {
        var least = seam.fromPx(st.box.min_width.value.px);
        if (st.box.box_sizing == .border_box) least = @max(0, least - bp_inner);
        s.min = @max(s.min, least);
        s.max = @max(s.max, least);
    }
    return .{ .min = s.min + outer, .max = s.max + outer };
}

fn marginsOf(st: *const css.Style) i32 {
    var m: i32 = 0;
    for ([_]usize{ left, right }) |side| {
        const margin = st.edges.margin[side];
        if (margin.kind == .length_percentage and margin.value.kind == .length) m += seam.fromPx(margin.value.px);
    }
    return m;
}
