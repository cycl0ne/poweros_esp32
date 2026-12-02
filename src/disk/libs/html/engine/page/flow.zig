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
    if (box.flags.replaced and width == null) width = 0;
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
    try resolveWidth(l, box, cb);
    const st = box.style;
    const anonymous = box.flags.anonymous;
    const bp_block = borderPadding(box, top, bottom);
    const content_width = box.contentWidth();
    var height: ?i32 = if (anonymous or box.flags.replaced and st.box.height.kind == .auto) null else specified(l, box, st.box.height, cb.height, bp_block, null, 0);
    if (box.flags.replaced and height == null) height = 0;
    const least: i32 = if (anonymous) 0 else specified(l, box, st.box.min_height, cb.height, bp_block, null, 0) orelse 0;
    const most: ?i32 = if (anonymous or st.box.max_height.kind == .none) null else specified(l, box, st.box.max_height, cb.height, bp_block, null, 0);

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
    if (empty and top_collapses and bottom_collapses and used == 0 and !box.flags.replaced) {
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
        const w: i32 = if (box.style.box.width.kind == .length_percentage and box.style.box.width.value.kind == .length) seam.fromPx(box.style.box.width.value.px) else 0;
        return .{ .min = w, .max = w };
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
