// SPDX-License-Identifier: MIT
//! What a laid-out page draws, in the order CSS paints it (CSS 2's
//! appendix E, the plan's §3.5 step 4): the display list.
//!
//! **The canvas** first: the root's background - the `body`'s, where
//! the root has none, which the body then does not draw itself -, over
//! the `Canvas` colour of the root's colour scheme. **Then each flow
//! root's content** in the order
//! of appendix E: the backgrounds and borders of its blocks, in the
//! order of the tree; then its lines, line by line - the backgrounds
//! and borders of the inline boxes' parts, the text, the lines its
//! decorations draw under, over and through it -, an inline block
//! painted whole where it stands, as if it were a flow root of its own.
//! A list item's marker is drawn beside its first line. A replaced
//! box's picture is drawn where a block's lines would be (appendix E's
//! 7.2.1), over its background and borders, scaled to its content box.
//!
//! Each item is at its place on the page, in 64ths of a pixel; what
//! draws it is html.library's `DrawPage` through graphics, or a host
//! tool. Positioned boxes, stacking by `z-index`, shadows, backgrounds'
//! pictures and clips come with the rows of the plan that lay them out.

const std = @import("std");
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");

const Box = box_mod.Box;
const Error = memory_mod.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

pub const Kind = enum(u8) {
    /// A rectangle filled with `colour`.
    rect,
    /// A run of text: `text` in `font` from (`x`, `baseline`).
    text,
    /// A picture, the picture seam's `picture`, scaled to fill `width`
    /// by `height` from (`x`, `y`); mixed as it is scaled where it is
    /// `smooth`, else each pixel the nearest of its own
    /// (`image-rendering: pixelated`).
    picture,
};

pub const Item = struct {
    kind: Kind,
    /// The box it is of.
    box: *const Box,
    x: i32,
    y: i32,
    width: i32 = 0,
    height: i32 = 0,
    /// 0xAARRGGBB.
    colour: u32 = 0,
    font: ?*anyopaque = null,
    text: []const u8 = "",
    baseline: i32 = 0,
    spacing: seam.Spacing = .{},
    picture: ?*anyopaque = null,
    smooth: bool = true,
};

pub const List_ = List(Item);

/// What paints a page into a list.
pub const Painter = struct {
    memory: Memory,
    layout: *flow.Layout,
    list: *List(Item),
    /// The box whose background the canvas took: it draws none itself.
    canvas_from: ?*const Box = null,

    fn add(p: *Painter, item: Item) Error!void {
        try p.list.append(p.memory, item);
    }

    fn rect(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32) Error!void {
        if (colour >> 24 == 0 or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour });
    }

    /// A box's background and borders, its border box at (`x`, `y`).
    fn decorate(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, sides: [4]bool) Error!void {
        if (box.flags.anonymous or box.flags.hidden) return;
        const st = box.style;
        if (p.canvas_from != box) try p.rect(box, x, y, w, h, colourOf(st, st.background.color));
        const b = box.border;
        const e = st.edges;
        if (sides[top]) try p.rect(box, x, y, w, b[top], colourOf(st, e.border_color[top]));
        if (sides[bottom]) try p.rect(box, x, y + h - b[bottom], w, b[bottom], colourOf(st, e.border_color[bottom]));
        if (sides[left]) try p.rect(box, x, y + b[top], b[left], h - b[top] - b[bottom], colourOf(st, e.border_color[left]));
        if (sides[right]) try p.rect(box, x + w - b[right], y + b[top], b[right], h - b[top] - b[bottom], colourOf(st, e.border_color[right]));
    }

    /// The page: the canvas `width` by `height` - `ground` under the
    /// root's background, the `Canvas` of its scheme -, then the root's
    /// content.
    pub fn page(p: *Painter, root: *const Box, width: i32, height: i32, ground: u32) Error!void {
        var canvas = colourOf(root.style, root.style.background.color);
        p.canvas_from = root;
        if (canvas >> 24 == 0) {
            if (bodyOf(root)) |body| {
                const c = colourOf(body.style, body.style.background.color);
                if (c >> 24 != 0) {
                    canvas = c;
                    p.canvas_from = body;
                }
            }
        }
        try p.rect(root, 0, 0, width, height, ground);
        try p.rect(root, 0, 0, width, height, canvas);
        try p.flowRoot(root, root.x, root.y);
    }

    /// A flow root's content in the order of appendix E: the blocks'
    /// backgrounds and borders, then the lines.
    fn flowRoot(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        try p.decorate(box, x, y, box.width, box.height, .{ true, true, true, true });
        try p.blocks(box, x, y);
        try p.inlines(box, x, y);
    }

    fn blocks(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.lines) return;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block) continue;
            const cx = x + c.x;
            const cy = y + c.y;
            if (!c.flags.flow_root) {
                try p.decorate(c, cx, cy, c.width, c.height, .{ true, true, true, true });
                try p.blocks(c, cx, cy);
            }
        }
    }

    fn inlines(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.marker) |marker| {
            if (box.flags.marker_outside) try p.markerOf(box, marker, x, y);
        }
        if (box.flags.replaced) return p.content(box, x, y);
        if (box.flags.lines) return p.lines(box, x, y);
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block) continue;
            if (c.flags.flow_root) {
                try p.flowRoot(c, x + c.x, y + c.y);
            } else {
                try p.inlines(c, x + c.x, y + c.y);
            }
        }
    }

    /// A replaced box's content: its picture, in its content box.
    fn content(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.hidden) return;
        const picture = box.picture orelse return;
        const w = box.contentWidth();
        const h = box.contentHeight();
        if (w <= 0 or h <= 0) return;
        const rendering = box.style.painting.image_rendering;
        try p.add(.{
            .kind = .picture,
            .box = box,
            .x = x + box.border[left] + box.padding[left],
            .y = y + box.border[top] + box.padding[top],
            .width = w,
            .height = h,
            .picture = picture.handle,
            .smooth = switch (rendering) {
                .pixelated, .crisp_edges, .optimizespeed => false,
                else => true,
            },
        });
    }

    fn markerOf(p: *Painter, item: *const Box, marker: *const Box, x: i32, y: i32) Error!void {
        if (item.flags.hidden) return;
        const run = marker.first orelse return;
        const f = try p.layout.face(marker.style.font);
        try p.add(.{
            .kind = .text,
            .box = marker,
            .x = x + marker.x,
            .y = y + marker.y,
            .width = marker.width,
            .height = marker.height,
            .colour = colourOf(marker.style, marker.style.text.color),
            .font = f.font,
            .text = run.text,
            .baseline = y + marker.y + (marker.first_baseline orelse 0),
        });
    }

    /// A block's lines: each line's inline boxes, text and inline
    /// blocks, in order.
    fn lines(p: *Painter, block: *const Box, x: i32, y: i32) Error!void {
        const ls = block.lines orelse return;
        const cx = x + block.border[left] + block.padding[left];
        const cy = y + block.border[top] + block.padding[top];
        for (ls.lines) |ln| {
            const ly = cy + ln.top;
            for (ls.fragments[ln.first..][0..ln.count]) |f| {
                const item = ls.items[f.item];
                const b = item.box;
                switch (f.kind) {
                    .box => try p.decorate(b, cx + f.x, ly + f.y, f.width, f.height, .{ true, f.has_end, true, f.has_start }),
                    .atomic => try p.flowRoot(b, x + b.x, y + b.y),
                    .text => {
                        if (b.flags.hidden or textHidden(b)) continue;
                        const face = item.face.?;
                        const st = b.style;
                        const colour = colourOf(st, st.text.color);
                        var spacing = spacingOf(p.layout, st);
                        spacing.word += f.word_spacing;
                        try p.add(.{
                            .kind = .text,
                            .box = b,
                            .x = cx + f.x,
                            .y = ly + f.y - face.metrics.ascent,
                            .width = f.width,
                            .height = face.metrics.ascent + face.metrics.descent,
                            .colour = colour,
                            .font = face.font,
                            .text = ls.text[f.start..f.end],
                            .baseline = ly + f.y,
                            .spacing = spacing,
                        });
                        try p.decorations(b, face, cx + f.x, ly + f.y, f.width);
                    },
                }
            }
        }
    }

    /// The lines its decorating boxes draw on a piece of text: each of
    /// its ancestors' `text-decoration-line` up to the flow root it is
    /// in, in that box's colour, at the place the text's font gives.
    fn decorations(p: *Painter, text_box: *const Box, face: *const box_mod.Face, x: i32, baseline: i32, w: i32) Error!void {
        var at: ?*const Box = text_box.parent;
        while (at) |b| : (at = b.parent) {
            if (!b.flags.anonymous) {
                const st = b.style;
                const lines_ = st.box.text_decoration_line;
                if (lines_.underline or lines_.overline or lines_.line_through) {
                    const colour = colourOf(st, st.box.text_decoration_color);
                    const m = face.metrics;
                    const thickness = @max(seam.unit, seam.roundPixels(m.underline_thickness));
                    if (lines_.underline) try p.rect(b, x, baseline + seam.roundPixels(m.underline_offset), w, thickness, colour);
                    if (lines_.overline) try p.rect(b, x, baseline - m.ascent, w, thickness, colour);
                    if (lines_.line_through) try p.rect(b, x, baseline - seam.roundPixels(m.strikeout_offset) - thickness, w, thickness, colour);
                }
            }
            if (b.kind == .inline_block or b.flags.flow_root) break;
        }
    }
};

fn textHidden(b: *const Box) bool {
    return b.style.text.visibility != .visible;
}

pub fn spacingOf(l: *flow.Layout, style: *const css.Style) seam.Spacing {
    const t = style.text;
    const size = seam.fromPx(style.font.size);
    return .{
        .letter = if (t.letter_spacing.normal) 0 else l.length(t.letter_spacing.value, size),
        .word = l.length(t.word_spacing, size),
    };
}

/// A colour as drawn: `currentcolor` the element's own.
pub fn colourOf(style: *const css.Style, c: css.Colour) u32 {
    return if (c.current) style.text.color.argb else c.argb;
}

/// The root's `body` box, if it is the HTML one.
fn bodyOf(root: *const Box) ?*const Box {
    const n = root.node orelse return null;
    if (!tree.isHtml(n, .html)) return null;
    var child = root.first;
    while (child) |c| : (child = c.next) {
        const cn = c.node orelse continue;
        if (c.pseudo == .none and tree.isHtml(cn, .body)) return c;
    }
    return null;
}
