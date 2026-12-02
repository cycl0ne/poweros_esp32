// SPDX-License-Identifier: MIT
//! What a laid-out page draws, in the order CSS paints it (CSS 2's
//! appendix E, the plan's §3.5 step 4): the display list.
//!
//! **The canvas** first: the root's background - the `body`'s, where
//! the root's is transparent and has no picture, which the body then
//! does not draw itself -, over the `Canvas` colour of the root's colour
//! scheme. **Then each flow root's content** in the order
//! of appendix E: the backgrounds and borders of its blocks, in the
//! order of the tree; then its lines, line by line - the backgrounds
//! and borders of the inline boxes' parts, the text, the lines its
//! decorations draw under, over and through it -, an inline block
//! painted whole where it stands, as if it were a flow root of its own.
//! A list item's marker is drawn beside its first line. A replaced
//! box's picture is drawn where a block's lines would be (appendix E's
//! 7.2.1), over its background and borders, scaled to its content box.
//!
//! **A background** (CSS Backgrounds 3) is its colour, clipped as its
//! bottom layer is, then its pictures from the bottom layer up, then the
//! borders over them. Each picture is sized by `background-size` in the
//! box `background-origin` names - the viewport for one `fixed` to it -,
//! placed there by `background-position`, repeated as
//! `background-repeat` says, and drawn only within the box
//! `background-clip` names; the canvas's within the whole canvas, placed
//! as the root's would be. An inline box's parts are painted as if they
//! were one box cut up (`box-decoration-break: slice`): its pictures
//! run on from one part into the next. A picture is found as its box is
//! painted, so one that no box shows is never fetched.
//!
//! Each item is at its place on the page, in 64ths of a pixel; what
//! draws it is html.library's `DrawPage` through graphics, or a host
//! tool. Positioned boxes, stacking by `z-index`, shadows, gradients and
//! clips come with the rows of the plan that lay them out; a background
//! `fixed` to the viewport is placed in it as the page is at its top,
//! one `local` to a box as `scroll`, until row 6 scrolls boxes.

const std = @import("std");
const mem = std.mem;
const css = @import("sdk").css;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const pictures_mod = @import("pictures.zig");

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
    /// A background's picture: `picture` scaled to `tile`'s size, one
    /// copy at `tile`'s place and the others every `tile.step_x` across
    /// and `tile.step_y` down - none more that way where a step is 0 -,
    /// drawn within `width` by `height` from (`x`, `y`) and nowhere
    /// else; mixed as it is scaled where it is `smooth`.
    tiles,
};

/// A background picture's copies, in 64ths of a pixel.
pub const Tile = struct {
    x: i32 = 0,
    y: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    step_x: i32 = 0,
    step_y: i32 = 0,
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
    tile: Tile = .{},
};

/// A rectangle on the page, in 64ths.
pub const Area = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,

    /// The box `which` names, `a` being `box`'s border box, or a part of
    /// it that has the sides `sides`: less the borders there, and less
    /// the padding too for the content box.
    fn inner(a: Area, box: *const Box, sides: [4]bool, which: css.VisualBox) Area {
        if (which == .border_box) return a;
        var cut: [4]i32 = box.border;
        if (which == .content_box) {
            for (&cut, box.padding) |*c, pad| c.* += pad;
        }
        for (&cut, sides) |*c, has| {
            if (!has) c.* = 0;
        }
        return .{
            .x = a.x + cut[left],
            .y = a.y + cut[top],
            .width = a.width - cut[left] - cut[right],
            .height = a.height - cut[top] - cut[bottom],
        };
    }
};

const all_sides = [4]bool{ true, true, true, true };

pub const List_ = List(Item);

/// What paints a page into a list.
pub const Painter = struct {
    memory: Memory,
    layout: *flow.Layout,
    list: *List(Item),
    /// The page's pictures: a background's found as it is painted. None,
    /// and no background has a picture.
    pictures: ?*pictures_mod.Pictures = null,
    /// The viewport, in 64ths: what a background `fixed` to it is placed
    /// in.
    viewport_width: i32 = 0,
    viewport_height: i32 = 0,
    /// The box whose background the canvas took: it draws none itself.
    canvas_from: ?*const Box = null,

    fn add(p: *Painter, item: Item) Error!void {
        try p.list.append(p.memory, item);
    }

    fn rect(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32) Error!void {
        if (colour >> 24 == 0 or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour });
    }

    /// A box's background and borders, its border box at (`x`, `y`) - a
    /// part of it, for an inline box, with the sides `sides` -, its
    /// pictures placed in `whole`, the border box its parts make put end
    /// to end, where it is given.
    fn decorate(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
        if (box.flags.anonymous or box.flags.hidden) return;
        const st = box.style;
        const own = Area{ .x = x, .y = y, .width = w, .height = h };
        if (p.canvas_from != box) try p.background(box, st, own, sides, whole orelse own, null);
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
        // The body's background, where the root's is transparent and has
        // no picture (CSS Backgrounds 3 §2.11.2), as if it were the
        // root's.
        var from = root;
        if (!hasBackground(root.style)) {
            if (bodyOf(root)) |body| from = body;
        }
        p.canvas_from = from;
        try p.rect(root, 0, 0, width, height, ground);
        const own = Area{ .x = root.x, .y = root.y, .width = root.width, .height = root.height };
        try p.background(root, from.style, own, all_sides, own, .{ .x = 0, .y = 0, .width = width, .height = height });
        try p.flowRoot(root, root.x, root.y);
    }

    /// A background: its colour within the box its bottom layer's
    /// `background-clip` names, of `own`, then its pictures from the
    /// bottom layer up, each placed in the box its `background-origin`
    /// names, of `whole`. The canvas's - `box` the root, `style` the one
    /// it took - covers all of `canvas`.
    fn background(p: *Painter, box: *const Box, style: *const css.Style, own: Area, sides: [4]bool, whole: Area, canvas: ?Area) Error!void {
        const bg = style.background;
        const layers = @max(1, bg.image_count);
        const colour = colourOf(style, bg.color);
        const under = canvas orelse own.inner(box, sides, itemOf(css.VisualBox, bg.clips, bg.clip_count, layers - 1, .border_box));
        try p.rect(box, under.x, under.y, under.width, under.height, colour);
        if (bg.image_count == 0) return;
        const pictures = p.pictures orelse return;
        var layer = layers;
        while (layer > 0) {
            layer -= 1;
            try p.picture(box, style, pictures, layer, own, sides, whole, canvas);
        }
    }

    /// The picture of a background's layer `i`, where it is had.
    fn picture(p: *Painter, box: *const Box, style: *const css.Style, pictures: *pictures_mod.Pictures, i: u32, own: Area, sides: [4]bool, whole: Area, canvas: ?Area) Error!void {
        const bg = style.background;
        const image = bg.images.?[i];
        const address = mem.span(image.url orelse return);
        if (address.len == 0) return;
        const sheet: ?[]const u8 = if (image.base) |b| mem.span(b) else null;
        const had = try pictures.find(address, sheet) orelse return;
        // Drawn within its clip; placed in its origin's box, or in the
        // viewport where it is fixed to it.
        const clip = canvas orelse own.inner(box, sides, itemOf(css.VisualBox, bg.clips, bg.clip_count, i, .border_box));
        if (clip.width <= 0 or clip.height <= 0) return;
        const room = if (itemOf(css.Attachment, bg.attachments, bg.attachment_count, i, .scroll) == .fixed)
            Area{ .x = 0, .y = 0, .width = p.viewport_width, .height = p.viewport_height }
        else
            whole.inner(box, all_sides, itemOf(css.VisualBox, bg.origins, bg.origin_count, i, .padding_box));
        const repeat = itemOf(css.BackgroundRepeat, bg.repeats, bg.repeat_count, i, .{});
        const size = p.tileSize(itemOf(css.BackgroundSize, bg.sizes, bg.size_count, i, .{}), had, room, repeat);
        if (size[0] <= 0 or size[1] <= 0) return;
        const initial = css.LengthPercentage{ .kind = .percentage };
        const x = p.layout.length(itemOf(css.LengthPercentage, bg.positions_x, bg.position_x_count, i, initial), room.width - size[0]);
        const y = p.layout.length(itemOf(css.LengthPercentage, bg.positions_y, bg.position_y_count, i, initial), room.height - size[1]);
        const across = along(repeat.x, room.x, room.width, size[0], x);
        const down = along(repeat.y, room.y, room.height, size[1], y);
        try p.add(.{
            .kind = .tiles,
            .box = box,
            .x = clip.x,
            .y = clip.y,
            .width = clip.width,
            .height = clip.height,
            .picture = had.handle,
            .smooth = smoothOf(style),
            .tile = .{ .x = across[0], .y = down[0], .width = size[0], .height = size[1], .step_x = across[1], .step_y = down[1] },
        });
    }

    /// A picture's size, in 64ths, as `background-size` gives it in
    /// `room`, and as `round` then makes a whole number of it fit.
    fn tileSize(p: *Painter, size: css.BackgroundSize, had: *const pictures_mod.Picture, room: Area, repeat: css.BackgroundRepeat) [2]i32 {
        const nw = had.width;
        const nh = had.height;
        var w: i32 = room.width;
        var h: i32 = room.height;
        // A side given a length, the other `auto`: its share by the
        // picture's ratio.
        var width_auto = true;
        var height_auto = true;
        switch (size.kind) {
            .cover, .contain => if (nw > 0 and nh > 0) {
                // The side whose scale is taken fills the room exactly.
                const sx = @as(f64, @floatFromInt(room.width)) / @as(f64, @floatFromInt(nw));
                const sy = @as(f64, @floatFromInt(room.height)) / @as(f64, @floatFromInt(nh));
                if ((size.kind == .contain) == (sx < sy)) {
                    h = scaled(nh, sx);
                } else {
                    w = scaled(nw, sy);
                }
            },
            .size => {
                width_auto = size.width.kind == .auto;
                height_auto = size.height.kind == .auto;
                if (!width_auto) w = @max(0, p.layout.length(size.width.value, room.width));
                if (!height_auto) h = @max(0, p.layout.length(size.height.value, room.height));
                if (width_auto and height_auto) {
                    if (nw > 0 and nh > 0) {
                        w = nw;
                        h = nh;
                    }
                } else if (width_auto) {
                    if (nh > 0) w = byRatio(nw, h, nh);
                } else if (height_auto) {
                    if (nw > 0) h = byRatio(nh, w, nw);
                }
            },
        }
        // Within a 64th of the room: the room (Blink's heuristic).
        if (@abs(w - room.width) <= 1) w = room.width;
        if (@abs(h - room.height) <= 1) h = room.height;
        if (w <= 0 or h <= 0) return .{ 0, 0 };
        if (repeat.x == .round and room.width > 0) {
            const n: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(room.width)) / @as(f64, @floatFromInt(w))))));
            const fitted = @divTrunc(room.width, n);
            if (height_auto and repeat.y != .round) h = byRatio(h, fitted, w);
            w = fitted;
        }
        if (repeat.y == .round and room.height > 0) {
            const n: i32 = @max(1, @as(i32, @intFromFloat(@round(@as(f64, @floatFromInt(room.height)) / @as(f64, @floatFromInt(h))))));
            const fitted = @divTrunc(room.height, n);
            if (width_auto and repeat.x != .round) w = byRatio(w, fitted, h);
            h = fitted;
        }
        return .{ w, h };
    }

    /// A flow root's content in the order of appendix E: the blocks'
    /// backgrounds and borders, then the lines.
    fn flowRoot(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        try p.decorate(box, x, y, box.width, box.height, all_sides, null);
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
                try p.decorate(c, cx, cy, c.width, c.height, all_sides, null);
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
        const shown = box.picture orelse return;
        const w = box.contentWidth();
        const h = box.contentHeight();
        if (w <= 0 or h <= 0) return;
        try p.add(.{
            .kind = .picture,
            .box = box,
            .x = x + box.border[left] + box.padding[left],
            .y = y + box.border[top] + box.padding[top],
            .width = w,
            .height = h,
            .picture = shown.handle,
            .smooth = smoothOf(box.style),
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
            for (ls.fragments[ln.first..][0..ln.count], ln.first..) |f, index| {
                const item = ls.items[f.item];
                const b = item.box;
                switch (f.kind) {
                    .box => try p.decorate(b, cx + f.x, ly + f.y, f.width, f.height, .{ true, f.has_end, true, f.has_start }, wholeOf(ls, index, cx + f.x, ly + f.y)),
                    .atomic => try p.flowRoot(b, x + b.x, y + b.y),
                    .text => {
                        if (b.flags.hidden or textHidden(b)) continue;
                        const face = item.face.?;
                        const st = b.style;
                        const colour = colourOf(st, st.text.color);
                        var spacing = spacingOf(p.layout, st);
                        spacing.word += f.word_spacing;
                        // A tab is room, with the text's lines across it.
                        if (!f.tab) try p.add(.{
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

/// The border box an inline box's parts make put end to end, the part
/// `index` of a block's fragments at (`x`, `y`): what its background's
/// pictures are placed in. Null for a box with no picture.
fn wholeOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    if (b.style.background.image_count == 0) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.width;
        length += g.width;
    }
    return .{ .x = x - before, .y = y, .width = length, .height = f.height };
}

/// Item `i` of a background's list, the list taken again from its first
/// where it has fewer; `initial` for a list of none.
fn itemOf(comptime T: type, list: ?[*]const T, count: u32, i: u32, initial: T) T {
    const items = list orelse return initial;
    if (count == 0) return initial;
    return items[i % count];
}

/// Whether a style has a background to draw: a colour that shows, or a
/// picture named.
fn hasBackground(style: *const css.Style) bool {
    const bg = style.background;
    if (colourOf(style, bg.color) >> 24 != 0) return true;
    const images = bg.images orelse return false;
    for (images[0..bg.image_count]) |image| {
        if (image.url != null) return true;
    }
    return false;
}

/// Whether a picture is mixed as it is scaled, or each pixel kept whole
/// (`image-rendering`).
fn smoothOf(style: *const css.Style) bool {
    return switch (style.painting.image_rendering) {
        .pixelated, .crisp_edges, .optimizespeed => false,
        else => true,
    };
}

/// `side` scaled by `scale`, to the nearest 64th.
fn scaled(side: i32, scale: f64) i32 {
    const v = @round(@as(f64, @floatFromInt(side)) * scale);
    return @intFromFloat(@max(0, @min(v, std.math.maxInt(i32) / 2)));
}

/// `side` scaled as `to` is to `from`: a side by the picture's ratio;
/// no less than a pixel where the side was a pixel or more (Blink's).
fn byRatio(side: i32, to: i32, from: i32) i32 {
    if (from <= 0) return side;
    const v: i32 = @intCast(@divTrunc(@as(i64, side) * to, from));
    return if (side >= seam.unit and v < seam.unit) seam.unit else v;
}

/// Where the copies of a background's picture go along one side, the
/// room from `start` `length` long and the picture `tile` long: the
/// place of one and the step to the next, 0 where there is no other.
/// `offset` is where `background-position` puts it in the room.
fn along(repeat: css.Repeat, start: i32, length: i32, tile: i32, offset: i32) [2]i32 {
    switch (repeat) {
        .repeat, .round => return .{ start + offset, tile },
        .no_repeat => return .{ start + offset, 0 },
        .space => {
            // As many as fit whole, the first at the start and the last
            // at the end, the gaps between them alike; one, placed by its
            // position, where two do not fit.
            const fit = @divTrunc(length, tile);
            if (fit < 2) return .{ start + offset, 0 };
            return .{ start, tile + @divTrunc(length - fit * tile, fit - 1) };
        },
    }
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
