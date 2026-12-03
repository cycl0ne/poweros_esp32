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
const position = @import("position.zig");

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
    /// What follows, to the `unclip` that ends it, is drawn within
    /// `width` by `height` from (`x`, `y`) and nowhere else - and within
    /// the clips it is in already. Clips are in each other as deep as
    /// a page's boxes are.
    clip,
    /// The last `clip` not ended ends.
    unclip,
    /// What follows, to the `unshift` that ends it, is drawn moved: up
    /// and to the left by as far as `box`, a scroll container, is
    /// scrolled (its `scroll`), read as it is drawn.
    scroll,
    /// Moved by as far as the viewport is scrolled: a box `fixed` to it
    /// stays where it is in it.
    fixed,
    /// Moved as `box`, positioned `sticky`, is held in its scroll
    /// container as that is scrolled (`position.stickyOffset`).
    sticky,
    /// The last `scroll`, `fixed` or `sticky` not ended ends.
    unshift,
    /// A scroll bar's thumb, in `colour`: `x`, `y`, `width` and `height`
    /// its track, `box` its scroll container, `vertical` which of its
    /// bars; put in the track as far along as the box is scrolled, as
    /// long as its scrollport is of its content (`thumbOf`).
    thumb,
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
    /// A run of a page's text: the lines it is on, and the fragment of
    /// them it draws - what a mark (`MarkPage`) is found in. Null for a
    /// marker's.
    lines: ?*const box_mod.Lines = null,
    fragment: u32 = 0,
    /// A thumb's bar is the vertical one.
    vertical: bool = false,
    /// A text read from right to left: drawn so, from its right end,
    /// and its places counted from there.
    rtl: bool = false,
};

/// How deep the shifts of a page's boxes are kept in each other.
pub const most_shifts = 64;

/// How far what a display list draws is moved as it is drawn, by the
/// `scroll`, `fixed` and `sticky` items open: in 64ths, down and to the
/// right. `viewport` is how far the viewport is scrolled, and how wide
/// and high it is.
pub const Shifts = struct {
    stack: [most_shifts][2]i32 = undefined,
    depth: usize = 0,
    beyond: usize = 0,
    x: i32 = 0,
    y: i32 = 0,
    viewport: [4]i32 = .{ 0, 0, 0, 0 },

    /// An item taken: true where it opens or ends a shift.
    pub fn take(s: *Shifts, item: *const Item) bool {
        switch (item.kind) {
            .scroll, .fixed, .sticky => {
                if (s.depth == most_shifts) {
                    s.beyond += 1;
                    return true;
                }
                s.stack[s.depth] = .{ s.x, s.y };
                s.depth += 1;
                const d = shiftOf(item.kind, item.box, s.viewport);
                s.x += d[0];
                s.y += d[1];
                return true;
            },
            .unshift => {
                if (s.beyond > 0) {
                    s.beyond -= 1;
                } else if (s.depth > 0) {
                    s.depth -= 1;
                    s.x = s.stack[s.depth][0];
                    s.y = s.stack[s.depth][1];
                }
                return true;
            },
            else => return false,
        }
    }
};

/// How far a shift moves what it holds as the page is now scrolled.
pub fn shiftOf(kind: Kind, box: *const Box, viewport: [4]i32) [2]i32 {
    return switch (kind) {
        .scroll => if (box.scroll) |s| .{ -s.x, -s.y } else .{ 0, 0 },
        .fixed => .{ viewport[0], viewport[1] },
        .sticky => position.stickyOffset(box, viewport),
        else => .{ 0, 0 },
    };
}

/// Where a scroll bar's thumb is in its track, `item` a `thumb`: as
/// long as the track is, by the scrollport over the content, but no
/// less than a little; as far along it as the box is scrolled of the
/// most it may be. Null where the content fits: no thumb.
pub fn thumbOf(item: *const Item) ?Area {
    const box = item.box;
    const s = box.scroll orelse return null;
    const port = box.scrollport();
    const track = if (item.vertical) item.height else item.width;
    const seen = if (item.vertical) port[3] else port[2];
    const whole = if (item.vertical) s.height else s.width;
    const at = if (item.vertical) s.y else s.x;
    const most = whole - seen;
    if (most <= 0 or whole <= 0 or track <= 0) return null;
    const least = @min(track, 18 * seam.unit);
    const length = @max(least, @as(i32, @intCast(@divTrunc(@as(i64, track) * seen, whole))));
    const moved = @as(i32, @intCast(@divTrunc(@as(i64, track - length) * std.math.clamp(at, 0, most), most)));
    if (item.vertical) return .{ .x = item.x, .y = item.y + moved, .width = item.width, .height = length };
    return .{ .x = item.x + moved, .y = item.y, .width = length, .height = item.height };
}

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

/// One of what a layer is painted within, outermost first: a box's
/// clip, a scroll container's scroll, the viewport's scroll a box
/// `fixed` keeps to, the offset of a box `sticky`.
pub const Link = struct {
    box: *const Box,
    kind: enum(u8) { clip, scroll, fixed, sticky },
    area: Area = .{ .x = 0, .y = 0, .width = 0, .height = 0 },
};

/// The most links a layer is painted within; past them, it is painted
/// as if there were no more.
const most_links = 64;

/// A box painted in its stacking context's order, not where the flow
/// has it: one that makes a stacking context of its own, one
/// positioned, a float.
const Layer = struct {
    box: *const Box,
    /// Where its border box is on the page; for an inline box, where
    /// that of the block whose lines hold it is (`lines_of`).
    x: i32,
    y: i32,
    lines_of: ?*const Box = null,
    /// Its links: from where, how many, in the painter's `links`.
    chain: [2]usize,
    z: i32 = 0,
    /// Its place in the tree's order among its context's layers.
    order: usize = 0,

    fn before(_: void, a: Layer, b: Layer) bool {
        return a.z < b.z;
    }
};

/// A part of the page painted as one, for what is at a point to be
/// found in the order it is painted (`page.hit`): the root, or a layer -
/// a box, or an inline box's part of its block's lines - within its
/// links (`chain`, in the page's `unit_links`), where its border box is
/// on the page.
pub const Unit = struct {
    box: *const Box,
    x: i32,
    y: i32,
    lines_of: ?*const Box = null,
    chain: [2]usize = .{ 0, 0 },
};

/// A flex container's item, whose `z-index` counts as a positioned
/// box's does (CSS Flexbox 1's 4.3).
fn isFlexItem(b: *const Box) bool {
    const parent = b.parent orelse return false;
    return b.out == .none and box_mod.isFlexContainer(parent);
}

/// A box painted as a layer of its stacking context: positioned, or
/// making one of its own.
pub fn isLayer(b: *const Box) bool {
    return b.flags.positioned or b.flags.stacking;
}

fn isAncestorOrSelf(a: *const Box, b: *const Box) bool {
    var at: ?*const Box = b;
    while (at) |x| : (at = x.parent) {
        if (x == a) return true;
    }
    return false;
}

/// What a box cuts what it holds off at, its border box at (`x`, `y`):
/// its scrollport - its padding box less its scroll bars -, or the box
/// `overflow-clip-margin` names, grown by it, along a side it is `clip`;
/// along a side it lets show, nothing.
pub fn clipArea(box: *const Box, x: i32, y: i32) Area {
    const st = box.style;
    const o = box_mod.usedOverflow(st.box.overflow_x, st.box.overflow_y);
    const port = box.scrollport();
    var a = Area{ .x = x + port[0], .y = y + port[1], .width = port[2], .height = port[3] };
    if (o[0] == .clip or o[1] == .clip) {
        const lay = st.layout;
        var from = Area{ .x = x + box.border[left], .y = y + box.border[top], .width = box.width - box.border[left] - box.border[right], .height = box.height - box.border[top] - box.border[bottom] };
        switch (lay.overflow_clip_margin_box) {
            .border_box => from = .{ .x = x, .y = y, .width = box.width, .height = box.height },
            .content_box => {
                from.x += box.padding[left];
                from.y += box.padding[top];
                from.width -= box.padding[left] + box.padding[right];
                from.height -= box.padding[top] + box.padding[bottom];
            },
            else => {},
        }
        const grow = seam.fromPx(lay.overflow_clip_margin);
        from.x -= grow;
        from.y -= grow;
        from.width += 2 * grow;
        from.height += 2 * grow;
        if (o[0] == .clip) {
            a.x = from.x;
            a.width = from.width;
        }
        if (o[1] == .clip) {
            a.y = from.y;
            a.height = from.height;
        }
    }
    const far = std.math.maxInt(i32) / 4;
    if (o[0] == .visible) {
        a.x = -far;
        a.width = 2 * far;
    }
    if (o[1] == .visible) {
        a.y = -far;
        a.height = 2 * far;
    }
    return a;
}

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
    /// The layers' chains, end to end (`Layer.chain`), and the chain to
    /// where a walk has come.
    links: List(Link) = .{},
    walk: List(Link) = .{},
    /// The parts painted as one, in order, and their links, for finding
    /// what is at a point; none kept where these are null.
    units: ?*List(Unit) = null,
    unit_links: ?*List(Link) = null,

    pub fn deinit(p: *Painter) void {
        p.links.deinit(p.memory);
        p.walk.deinit(p.memory);
    }

    fn add(p: *Painter, item: Item) Error!void {
        try p.list.append(p.memory, item);
    }

    fn rect(p: *Painter, box: *const Box, x: i32, y: i32, w: i32, h: i32, colour: u32) Error!void {
        if (colour >> 24 == 0 or w <= 0 or h <= 0) return;
        try p.add(.{ .kind = .rect, .box = box, .x = x, .y = y, .width = w, .height = h, .colour = colour });
    }

    /// A box's background and borders in `st`, its style, its border box
    /// at (`x`, `y`) - a part of it, for an inline box, with the sides
    /// `sides` -, its pictures placed in `whole`, the border box its parts
    /// make put end to end, where it is given.
    fn decorate(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: ?Area) Error!void {
        if (box.flags.anonymous or box.flags.hidden) return;
        // A table's wrapper draws nothing of the table's style; its parts
        // are drawn by the table (`table`).
        if (box.part != .none and box.part != .caption) return;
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
        try p.unit(root, root.x, root.y, null, &.{});
        try p.context(root, root.x, root.y, null);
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
        var at = layers;
        while (at > 0) {
            at -= 1;
            try p.picture(box, style, pictures, at, own, sides, whole, canvas);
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

    /// A stacking context (CSS 2's appendix E): its box's background and
    /// borders; the stacking contexts in it of negative `z-index`, the
    /// most negative first; the backgrounds and borders of its blocks in
    /// the flow; its floats, each painted whole; its lines; the boxes
    /// positioned in it of `z-index` `auto` or 0 - each painted whole,
    /// those that make no stacking context with what is positioned in
    /// them painted with this one - in the order of the tree; the
    /// stacking contexts of positive `z-index`, the least first. An
    /// inline box's is its part of its block's lines.
    fn context(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box) Error!void {
        const mark = p.links.len;
        var layers: List(Layer) = .{};
        defer layers.deinit(p.memory);
        // What is in it, its own clip over it where it has one.
        const base = p.walk.len;
        defer p.walk.len = base;
        if (lines_of == null) try p.pushLinksOf(box, x, y);
        const container = if (lines_of) |b| b else box;
        try p.collect(&layers, box, container, x, y);
        p.walk.len = base;
        // In the order of their `z-index`, those alike in the order of
        // the tree.
        std.sort.insertion(Layer, layers.items(), {}, Layer.before);
        const all = layers.items();
        if (lines_of) |block| {
            for (all) |l| if (l.z < 0) try p.paintLayer(l);
            try p.inlineLayer(block, box, x, y);
        } else {
            if (box.part == .table) {
                try p.table(box, x, y);
            } else {
                try p.decorate(box, box.style, x, y, box.width, box.height, all_sides, null);
            }
            for (all) |l| if (l.z < 0) try p.paintLayer(l);
            if (box.part != .table) try p.content(box, x, y);
        }
        for (all) |l| if (l.z == 0) try p.paintLayer(l);
        for (all) |l| if (l.z > 0) try p.paintLayer(l);
        if (lines_of == null) try p.bars(box, x, y);
        p.links.len = mark;
    }

    /// A box painted whole, as if it made a stacking context, but for
    /// what is positioned in it: its background and borders, then its
    /// blocks, floats and lines (`content`), then its scroll bars. A
    /// float, an inline block, a block that begins a formatting context,
    /// a box positioned that makes no stacking context.
    fn atomically(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.part == .table) return p.table(box, x, y);
        try p.decorate(box, box.style, x, y, box.width, box.height, all_sides, null);
        try p.content(box, x, y);
        try p.bars(box, x, y);
    }

    /// What a box holds, within its clip and scrolled where it is cut
    /// off: the backgrounds and borders of its blocks in the flow, its
    /// floats, then its lines - or its picture.
    fn content(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const opened = try p.openLinksOf(box, x, y);
        try p.blocks(box, x, y);
        try p.floatsOf(box, x, y);
        try p.inlines(box, x, y);
        try p.closeLinks(opened);
    }

    /// The backgrounds and borders of the blocks in the flow inside
    /// `box`: not those painted whole - floats, those positioned, those
    /// that begin a formatting context of their own.
    fn blocks(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.flags.lines) return;
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or isLayer(c) or c.out.floats() or c.flags.flow_root or c.flags.clamped) continue;
            const cx = x + c.x;
            const cy = y + c.y;
            try p.decorate(c, c.style, cx, cy, c.width, c.height, all_sides, null);
            const opened = try p.openLinksOf(c, cx, cy);
            try p.blocks(c, cx, cy);
            try p.closeLinks(opened);
        }
    }

    /// The floats inside `box` that are not inside another float, a box
    /// positioned or one painted whole, each painted whole in the order
    /// of the tree, within the clips between.
    fn floatsOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        var floats: List(Layer) = .{};
        defer floats.deinit(p.memory);
        const mark = p.links.len;
        const base = p.walk.len;
        try p.collectFloats(&floats, box, x, y);
        p.walk.len = base;
        for (floats.items()) |l| try p.paintLayer(l);
        p.links.len = mark;
    }

    fn collectFloats(p: *Painter, out: *List(Layer), box: *const Box, ox: i32, oy: i32) Error!void {
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .text or c.kind == .line_break or isLayer(c) or c.flags.clamped) continue;
            const inline_ = c.kind == .@"inline";
            const cx = if (inline_) ox else ox + c.x;
            const cy = if (inline_) oy else oy + c.y;
            if (c.out.floats()) {
                const start = p.links.len;
                try p.links.appendSlice(p.memory, p.walk.items());
                try out.append(p.memory, .{ .box = c, .x = cx, .y = cy, .chain = .{ start, p.links.len - start } });
                continue;
            }
            if (c.kind == .inline_block or (c.kind == .block and c.flags.flow_root)) continue;
            const base = p.walk.len;
            if (!inline_) try p.pushLinksOf(c, cx, cy);
            try p.collectFloats(out, c, cx, cy);
            p.walk.len = base;
        }
    }

    /// Its lines, its marker, its picture; the boxes in it that begin
    /// formatting contexts of their own painted whole, where they stand.
    fn inlines(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (box.marker) |marker| {
            if (box.flags.marker_outside) try p.markerOf(box, marker, x, y);
        }
        if (box.flags.replaced) return p.replacedContent(box, x, y);
        if (box.flags.lines) return p.lines(box, x, y, null);
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind != .block or isLayer(c) or c.out.floats() or c.flags.clamped) continue;
            const cx = x + c.x;
            const cy = y + c.y;
            if (c.flags.flow_root) {
                try p.atomically(c, cx, cy);
            } else {
                const opened = try p.openLinksOf(c, cx, cy);
                try p.inlines(c, cx, cy);
                try p.closeLinks(opened);
            }
        }
    }

    /// The layers of a stacking context: the boxes inside `box` that
    /// make stacking contexts of their own - not looked into -, and
    /// those positioned that make none - looked into -, each with the
    /// clips between, but for those a box positioned absolutely escapes:
    /// those not around its containing block. `container` is the block
    /// whose border box `box`'s children are placed in, at (`ox`, `oy`).
    fn collect(p: *Painter, out: *List(Layer), box: *const Box, container: *const Box, ox: i32, oy: i32) Error!void {
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .text or c.kind == .line_break or c.flags.clamped) continue;
            const inline_ = c.kind == .@"inline";
            const cx = if (inline_) ox else ox + c.x;
            const cy = if (inline_) oy else oy + c.y;
            const base = p.walk.len;
            defer p.walk.len = base;
            if (isLayer(c)) {
                // Its chain: the walk's, less what it escapes, and the
                // viewport's scroll, or the sticky offset, it keeps to.
                const start = p.links.len;
                if (c.out.absolutely()) {
                    const cb = position.containingBlockOf(c);
                    if (c.out == .fixed and cb == null) {
                        try p.links.append(p.memory, .{ .box = c, .kind = .fixed });
                    } else {
                        for (p.walk.items()) |link| {
                            if (cb != null and isAncestorOrSelf(link.box, cb.?)) try p.links.append(p.memory, link);
                        }
                    }
                } else {
                    try p.links.appendSlice(p.memory, p.walk.items());
                }
                if (c.style.layout.position == .sticky and c.sticky != null) try p.links.append(p.memory, .{ .box = c, .kind = .sticky });
                const chain = [2]usize{ start, p.links.len - start };
                try out.append(p.memory, .{
                    .box = c,
                    .x = cx,
                    .y = cy,
                    .lines_of = if (inline_) container else null,
                    .chain = chain,
                    .z = if (c.flags.stacking and !c.style.layout.z_index_auto and (c.flags.positioned or isFlexItem(c))) c.style.layout.z_index else 0,
                    .order = out.len,
                });
                if (c.flags.stacking) continue;
                // What is positioned inside one that makes no stacking
                // context: within its chain, and its clip.
                p.walk.len = 0;
                try p.walk.appendSlice(p.memory, p.links.items()[chain[0]..][0..chain[1]]);
                if (!inline_) try p.pushLinksOf(c, cx, cy);
                try p.collect(out, c, if (inline_) container else c, cx, cy);
                continue;
            }
            if (!inline_) try p.pushLinksOf(c, cx, cy);
            try p.collect(out, c, if (inline_) container else c, cx, cy);
        }
    }

    /// A layer, within its chain: a stacking context, an inline box
    /// positioned, or a box painted whole.
    fn paintLayer(p: *Painter, l: Layer) Error!void {
        const chain = p.links.items()[l.chain[0]..][0..l.chain[1]];
        // The chain may be taken from as it is painted: kept here.
        var kept: [most_links]Link = undefined;
        const n = @min(chain.len, most_links);
        @memcpy(kept[0..n], chain[0..n]);
        for (kept[0..n]) |link| try p.openLink(link);
        try p.unit(l.box, l.x, l.y, l.lines_of, kept[0..n]);
        if (l.box.flags.stacking) {
            try p.context(l.box, l.x, l.y, l.lines_of);
        } else if (l.lines_of) |block| {
            try p.inlineLayer(block, l.box, l.x, l.y);
        } else {
            try p.atomically(l.box, l.x, l.y);
        }
        var i = n;
        while (i > 0) {
            i -= 1;
            try p.closeLink(kept[i]);
        }
    }

    /// A part painted as one, kept for finding what is at a point.
    fn unit(p: *Painter, box: *const Box, x: i32, y: i32, lines_of: ?*const Box, chain: []const Link) Error!void {
        const units = p.units orelse return;
        const links = p.unit_links.?;
        const start = links.len;
        try links.appendSlice(p.memory, chain);
        try units.append(p.memory, .{ .box = box, .x = x, .y = y, .lines_of = lines_of, .chain = .{ start, chain.len } });
    }

    /// An inline box positioned or making a stacking context: its parts
    /// of its block's lines - the block's border box at (`x`, `y`) - and
    /// what is on them inside it.
    fn inlineLayer(p: *Painter, block: *const Box, box: *const Box, x: i32, y: i32) Error!void {
        const ls = block.lines orelse return;
        for (ls.items, 0..) |item, index| {
            if (item.kind == .open and item.box == box) return p.lines(block, x, y, @intCast(index));
        }
    }

    /// The links a box puts on what is inside it, onto the walk: its
    /// clip, and its scroll where it is a scroll container.
    fn pushLinksOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        if (!box.flags.clips) return;
        try p.walk.append(p.memory, .{ .box = box, .kind = .clip, .area = clipArea(box, x, y) });
        if (box.flags.scrolls and box.scroll != null) try p.walk.append(p.memory, .{ .box = box, .kind = .scroll });
    }

    /// The links a box puts on what is inside it, opened in the list;
    /// how many.
    fn openLinksOf(p: *Painter, box: *const Box, x: i32, y: i32) Error!u8 {
        if (!box.flags.clips) return 0;
        try p.openLink(.{ .box = box, .kind = .clip, .area = clipArea(box, x, y) });
        if (box.flags.scrolls and box.scroll != null) {
            try p.openLink(.{ .box = box, .kind = .scroll });
            return 2;
        }
        return 1;
    }

    fn closeLinks(p: *Painter, opened: u8) Error!void {
        if (opened >= 2) try p.add(.{ .kind = .unshift, .box = undefined, .x = 0, .y = 0 });
        if (opened >= 1) try p.add(.{ .kind = .unclip, .box = undefined, .x = 0, .y = 0 });
    }

    fn openLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.pushClip(link.box, link.area),
            .scroll => try p.add(.{ .kind = .scroll, .box = link.box, .x = 0, .y = 0 }),
            .fixed => try p.add(.{ .kind = .fixed, .box = link.box, .x = 0, .y = 0 }),
            .sticky => try p.add(.{ .kind = .sticky, .box = link.box, .x = 0, .y = 0 }),
        }
    }

    fn closeLink(p: *Painter, link: Link) Error!void {
        switch (link.kind) {
            .clip => try p.popClip(link.box),
            .scroll, .fixed, .sticky => try p.add(.{ .kind = .unshift, .box = link.box, .x = 0, .y = 0 }),
        }
    }

    /// A scroll container's bars, where it shows them: each its track
    /// and its thumb, in `scrollbar-color`'s or the system's colours,
    /// and the corner where the two meet.
    fn bars(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const s = box.scroll orelse return;
        if (box.flags.hidden) return;
        if (s.bar_v == 0 and s.bar_h == 0) return;
        const st = box.style.layout;
        const track: u32 = if (st.scrollbar_color_auto) 0xFFF1F1F1 else colourOf(box.style, st.scrollbar_track);
        const thumb: u32 = if (st.scrollbar_color_auto) 0xFFC1C1C1 else colourOf(box.style, st.scrollbar_thumb);
        const port = box.scrollport();
        const px = x + port[0];
        const py = y + port[1];
        if (s.bar_v > 0) {
            const bx = if (s.bar_left) px - s.bar_v else px + port[2];
            try p.rect(box, bx, py, s.bar_v, port[3], track);
            try p.add(.{ .kind = .thumb, .box = box, .x = bx, .y = py, .width = s.bar_v, .height = port[3], .colour = thumb, .vertical = true });
        }
        if (s.bar_h > 0) {
            try p.rect(box, px, py + port[3], port[2], s.bar_h, track);
            try p.add(.{ .kind = .thumb, .box = box, .x = px, .y = py + port[3], .width = port[2], .height = s.bar_h, .colour = thumb });
        }
        if (s.bar_v > 0 and s.bar_h > 0) {
            const bx = if (s.bar_left) px - s.bar_v else px + port[2];
            try p.rect(box, bx, py + port[3], s.bar_v, s.bar_h, track);
        }
    }

    /// What follows drawn within `area`, to `popClip`.
    fn pushClip(p: *Painter, box: *const Box, area: Area) Error!void {
        try p.list.append(p.memory, .{ .kind = .clip, .box = box, .x = area.x, .y = area.y, .width = area.width, .height = area.height });
    }

    fn popClip(p: *Painter, box: *const Box) Error!void {
        try p.list.append(p.memory, .{ .kind = .unclip, .box = box, .x = 0, .y = 0 });
    }

    /// A table box (CSS 2's 17.5.1): its background and borders; then,
    /// cell by cell, the backgrounds of its column group, its column,
    /// its row group and its row behind it, and its own background and
    /// borders; the backgrounds and borders of the blocks in the cells;
    /// the collapsed borders over them all; then the rest of the cells'
    /// content (Blink's order).
    fn table(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
        const g = box.grid orelse return;
        if (!box.flags.anonymous and !box.flags.hidden) {
            const own = Area{ .x = x, .y = y, .width = box.width, .height = box.height };
            if (g.collapsed) {
                try p.background(box, box.style, own, all_sides, own, null);
            } else {
                try p.borders(box, box.style, x, y, box.width, box.height, all_sides, own);
            }
        }
        var group = box.first;
        while (group) |gb| : (group = gb.next) {
            if (gb.part != .row_group) continue;
            const ga = Area{ .x = x + gb.x, .y = y + gb.y, .width = gb.width, .height = gb.height };
            var row = gb.first;
            while (row) |rb| : (row = rb.next) {
                const ra = Area{ .x = ga.x + rb.x, .y = ga.y + rb.y, .width = rb.width, .height = rb.height };
                var cell = rb.first;
                while (cell) |cb| : (cell = cb.next) {
                    if (cb.cell.gone) continue;
                    const ca = Area{ .x = ra.x + cb.x, .y = ra.y + cb.y, .width = cb.width, .height = cb.height };
                    try p.cellBackgrounds(box, g, x, y, gb, ga, rb, ra, cb, ca);
                }
            }
        }
        try p.cellContent(box, x, y, .blocks);
        // A table not shown shows none of its collapsed borders.
        if (g.collapsed and !box.flags.hidden) try p.collapsedBorders(box, g, x, y);
        try p.cellContent(box, x, y, .inlines);
    }

    /// The backgrounds and borders of the blocks in a table's cells, or
    /// the rest of what is in them; a cell over collapsed rows or columns
    /// cut to what is left of it.
    fn cellContent(p: *Painter, box: *const Box, x: i32, y: i32, phase: enum { blocks, inlines }) Error!void {
        var group = box.first;
        while (group) |gb| : (group = gb.next) {
            if (gb.part != .row_group) continue;
            var row = gb.first;
            while (row) |rb| : (row = rb.next) {
                var cell = rb.first;
                while (cell) |cb| : (cell = cb.next) {
                    // One positioned paints what is in it as a layer of
                    // its own.
                    if (cb.cell.gone or isLayer(cb)) continue;
                    const cx = x + gb.x + rb.x + cb.x;
                    const cy = y + gb.y + rb.y + cb.y;
                    if (cb.cell.clipped) try p.pushClip(cb, .{ .x = cx, .y = cy, .width = cb.width, .height = cb.height });
                    // Within its clip, scrolled where it scrolls.
                    const opened = try p.openLinksOf(cb, cx, cy);
                    switch (phase) {
                        .blocks => try p.blocks(cb, cx, cy),
                        .inlines => {
                            try p.floatsOf(cb, cx, cy);
                            try p.inlines(cb, cx, cy);
                        },
                    }
                    try p.closeLinks(opened);
                    if (phase == .inlines) try p.bars(cb, cx, cy);
                    if (cb.cell.clipped) try p.popClip(cb);
                }
            }
        }
    }

    /// What is drawn behind a cell's content: the backgrounds of its
    /// column group, column, row group and row within it, then its own
    /// background and borders. Nothing for an empty cell whose
    /// `empty-cells` hides it, borders separated.
    fn cellBackgrounds(p: *Painter, table_box: *const Box, g: *const box_mod.Grid, tx: i32, ty: i32, gb: *const Box, ga: Area, rb: *const Box, ra: Area, cell: *const Box, ca: Area) Error!void {
        _ = table_box;
        if (!g.collapsed and cell.style.layout.empty_cells == .hide and emptyCell(cell)) return;
        const c = cell.cell.column;
        if (c < g.columns) {
            if (g.column_group[c]) |cg| {
                const area = Area{ .x = tx + cg.x, .y = ty + cg.y, .width = cg.width, .height = cg.height };
                try p.behind(cg, area, ca);
                if (g.column_box[c]) |col| {
                    if (col.parent == cg) try p.behind(col, .{ .x = area.x + col.x, .y = area.y + col.y, .width = col.width, .height = col.height }, ca);
                }
            } else if (g.column_box[c]) |col| {
                try p.behind(col, .{ .x = tx + col.x, .y = ty + col.y, .width = col.width, .height = col.height }, ca);
            }
        }
        try p.behind(gb, ga, ca);
        try p.behind(rb, ra, ca);
        if (cell.flags.anonymous or cell.flags.hidden) return;
        if (g.collapsed) {
            if (p.canvas_from != cell) try p.background(cell, cell.style, ca, all_sides, ca, null);
        } else {
            try p.borders(cell, cell.style, ca.x, ca.y, ca.width, ca.height, all_sides, ca);
        }
    }

    /// The background of a part of a table, `whole` its own area, drawn
    /// within a cell's.
    fn behind(p: *Painter, part: *const Box, whole: Area, cell: Area) Error!void {
        if (part.flags.anonymous or part.flags.hidden) return;
        if (!hasBackground(part.style)) return;
        try p.background(part, part.style, cell, all_sides, whole, null);
    }

    /// A box's background and its borders, as `decorate` draws them, for
    /// the parts of a table it passes over.
    fn borders(p: *Painter, box: *const Box, st: *const css.Style, x: i32, y: i32, w: i32, h: i32, sides: [4]bool, whole: Area) Error!void {
        const own = Area{ .x = x, .y = y, .width = w, .height = h };
        if (p.canvas_from != box) try p.background(box, st, own, sides, whole, null);
        const b = box.border;
        const e = st.edges;
        if (sides[top]) try p.rect(box, x, y, w, b[top], colourOf(st, e.border_color[top]));
        if (sides[bottom]) try p.rect(box, x, y + h - b[bottom], w, b[bottom], colourOf(st, e.border_color[bottom]));
        if (sides[left]) try p.rect(box, x, y + b[top], b[left], h - b[top] - b[bottom], colourOf(st, e.border_color[left]));
        if (sides[right]) try p.rect(box, x + w - b[right], y + b[top], b[right], h - b[top] - b[bottom], colourOf(st, e.border_color[right]));
    }

    /// A table's collapsed borders, each on its line of the grid, the
    /// ones down first, those across over them, each across reaching
    /// over the corners at its ends.
    fn collapsedBorders(p: *Painter, box: *const Box, g: *const box_mod.Grid, x: i32, y: i32) Error!void {
        const cols = g.columns;
        const rows = g.rows;
        if (cols == 0 or rows == 0) return;
        for (0..rows) |r| {
            for (0..cols + 1) |c| {
                const e = g.down[r * (cols + 1) + c];
                if (e.width == 0) continue;
                const lx = lineX(g, @intCast(c));
                try p.rect(box, x + lx - (e.width - @divTrunc(e.width, 2)), y + g.row_y[r], e.width, g.row_height[r], e.colour);
            }
        }
        for (0..rows + 1) |r| {
            const ly = if (r < rows) g.row_y[r] else g.row_y[rows - 1] + g.row_height[rows - 1];
            for (0..cols) |c| {
                const e = g.across[r * cols + c];
                if (e.width == 0) continue;
                // The corners: as far as the borders down there reach.
                var before: i32 = 0;
                var after: i32 = 0;
                for ([_]usize{ r -| 1, @min(r, rows - 1) }) |row| {
                    before = @max(before, g.down[row * (cols + 1) + c].width);
                    after = @max(after, g.down[row * (cols + 1) + c + 1].width);
                }
                const x0 = g.column_x[c] - (before - @divTrunc(before, 2));
                const x1 = g.column_x[c] + g.column_width[c] + @divTrunc(after, 2);
                try p.rect(box, x + x0, y + ly - (e.width - @divTrunc(e.width, 2)), x1 - x0, e.width, e.colour);
            }
        }
    }

    /// A replaced box's content: its picture, in its content box.
    fn replacedContent(p: *Painter, box: *const Box, x: i32, y: i32) Error!void {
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
    /// blocks, in order - but what is inside an inline box painted as a
    /// layer of its own; with `only`, the `open` item of such a box,
    /// what is inside it alone (`ownersOf`).
    fn lines(p: *Painter, block: *const Box, x: i32, y: i32, only: ?u32) Error!void {
        const ls = block.lines orelse return;
        const cx = x + block.border[left] + block.padding[left];
        const cy = y + block.border[top] + block.padding[top];
        const owners = try ownersOf(p.memory, ls);
        defer if (owners) |o| p.memory.free(u32, o);
        if (only == null) {
            if (block.line) |line_style| {
                if (hasBackground(line_style)) try p.firstLineBox(block, line_style, ls, cx, cy);
            }
        }
        const want: u32 = only orelse no_owner;
        // A `line-clamp` shows its first lines only, an ellipsis ending
        // the last; `text-overflow` one where a line reaches past the
        // block's end edge.
        const shown = @min(ls.lines.len, @as(usize, block.clamp_lines));
        const overflow_mark = textOverflowOf(block);
        for (ls.lines[0..shown], 0..) |ln, line_index| {
            const ly = cy + ln.top;
            const frags = ls.fragments[ln.first..][0..ln.count];
            var cut: ?Cut = null;
            // The mark in the line's style: `::first-line`'s on the first.
            const line_style = if (line_index == 0 and frags.len > 0 and frags[0].first_line) block.line orelse block.style else block.style;
            if (line_index + 1 == shown and block.clamp_lines != std.math.maxInt(u32)) {
                if (block.clamp_ellipsis) |mark| cut = try p.cutLine(block, line_style, ls, frags, mark, false, ln.rtl);
            } else if (overflow_mark) |mark| {
                cut = try p.cutLine(block, line_style, ls, frags, mark, true, ln.rtl);
            }
            for (frags, ln.first..) |f, index| {
                const own = if (owners) |o| o[f.item] else no_owner;
                if (own != want) continue;
                const item = ls.items[f.item];
                const b = item.box;
                // What the ellipsis takes the place of is not shown: on
                // the line's end side of where it cuts, its right where
                // the line reads from left to right, its left where from
                // right to left.
                var fx = f.x;
                var width = f.width;
                var start = f.start;
                var end = f.end;
                if (cut) |c| {
                    if (f.kind != .out) {
                        const gone = if (c.rtl) f.x + f.width <= c.at else f.x >= c.at;
                        if (gone) continue;
                        const across = if (c.rtl) f.x < c.at else f.x + f.width > c.at;
                        if (across) {
                            const room = if (c.rtl) f.x + f.width - c.at else c.at - f.x;
                            switch (f.kind) {
                                .atomic => continue,
                                .box => width = room,
                                .text => {
                                    const kept = p.keptOf(ls, f, room, false, c.rtl) orelse continue;
                                    start = kept.start;
                                    end = kept.end;
                                    width = kept.width;
                                },
                                .out => {},
                            }
                            if (c.rtl) fx = f.x + f.width - width;
                        }
                    }
                }
                switch (f.kind) {
                    .box => try p.decorate(b, fragmentStyle(b, f), cx + fx, ly + f.y, width, f.height, .{ true, f.right_edge and fx + width == f.x + f.width, true, f.left_edge and fx == f.x }, wholeOf(ls, index, cx + f.x, ly + f.y)),
                    .atomic => if (!isLayer(b)) try p.atomically(b, x + b.x, y + b.y),
                    .out => {},
                    .text => {
                        const st = item.style;
                        if (b.flags.hidden or textHidden(st)) continue;
                        const face = item.face.?;
                        const colour = colourOf(st, st.text.color);
                        var spacing = spacingOf(p.layout, st);
                        spacing.word += f.word_spacing;
                        // A tab is room, with the text's lines across it.
                        if (!f.tab) try p.add(.{
                            .kind = .text,
                            .box = b,
                            .x = cx + fx,
                            .y = ly + f.y - face.metrics.ascent,
                            .width = width,
                            .height = face.metrics.ascent + face.metrics.descent,
                            .colour = colour,
                            .font = face.font,
                            .text = ls.text[start..end],
                            .baseline = ly + f.y,
                            .spacing = spacing,
                            .lines = ls,
                            .fragment = @intCast(index),
                            .rtl = f.rtl(),
                        });
                        try p.decorations(b, face, cx + fx, ly + f.y, width, f.first_line);
                    },
                }
            }
            if (want != no_owner) continue;
            if (cut) |c| {
                // In the block's font and colour, on the line's baseline.
                if (block.flags.hidden or textHidden(line_style)) continue;
                try p.addMark(c, block, line_style, cx + c.x, ly + ln.baseline);
            }
        }
    }

    /// Where a line is cut for `mark` - `block-ellipsis` or
    /// `text-overflow`'s - at the block's end edge: where what is shown
    /// of it ends and the mark goes. For `text-overflow` (`overflows`),
    /// only a line that reaches past the edge is; a clamp's last line
    /// has the mark after its content where that leaves room for it.
    /// Characters and atomic boxes go whole, as many as the mark needs
    /// (CSS Overflow 3's 3.1). The end is the line's: its left where it
    /// reads from right to left (`rtl`), as Blink's `NGLineTruncator`
    /// takes it - each paragraph's own under `unicode-bidi: plaintext`.
    fn cutLine(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, frags: []const box_mod.Fragment, mark: []const u8, overflows: bool, rtl: bool) Error!?Cut {
        const face = try p.layout.face(st.font);
        const spacing = spacingOf(p.layout, st);
        const mark_width = p.layout.fonts.width(face.font, mark, spacing);
        const edge = block.contentWidth();
        const far = std.math.maxInt(i32) / 4;
        const cut = Cut{ .at = 0, .x = 0, .text = mark, .face = face, .width = mark_width, .rtl = rtl };
        // Each fragment measured from the line's start side's edge - the
        // left, or the right where the line reads from right to left -:
        // how far the content reaches.
        var reach: i32 = 0;
        for (frags) |f| {
            if (f.kind == .out) continue;
            reach = @max(reach, if (rtl) edge - f.x else f.x + f.width);
        }
        if (overflows and reach <= edge) return null;
        const limit = edge - mark_width;
        if (!overflows and reach <= limit) return cut.place(far, reach, edge);
        // What fits before the mark.
        var shown: i32 = 0;
        for (frags) |f| {
            const near = if (rtl) edge - (f.x + f.width) else f.x;
            const far_end = near + f.width;
            switch (f.kind) {
                .out, .box => {},
                .atomic => if (far_end <= limit) {
                    shown = @max(shown, far_end);
                },
                .text => {
                    if (near >= limit) continue;
                    if (far_end <= limit) {
                        shown = @max(shown, far_end);
                        continue;
                    }
                    const kept = p.keptOf(ls, f, limit - near, false, rtl) orelse continue;
                    shown = @max(shown, near + kept.width);
                },
            }
        }
        if (shown > 0) return cut.place(limit, shown, edge);
        // The first character or atomic box of a line is cut off, not
        // taken away: the mark after it. The first is the one nearest
        // the line's start side.
        var first: ?box_mod.Fragment = null;
        var first_near: i32 = far;
        for (frags) |f| {
            switch (f.kind) {
                .out, .box => {},
                .atomic, .text => {
                    if (f.kind == .text and f.end == f.start) continue;
                    const near = if (rtl) edge - (f.x + f.width) else f.x;
                    if (near < first_near) {
                        first = f;
                        first_near = near;
                    }
                },
            }
        }
        if (first) |f| {
            const wide = if (f.kind == .atomic) f.width else if (p.keptOf(ls, f, far, true, rtl)) |kept| kept.width else 0;
            return cut.place(first_near + wide, first_near + wide, edge);
        }
        return cut.place(limit, 0, edge);
    }

    /// The mark a line is cut for (`cutLine`) from `x` on the baseline
    /// at `baseline`: in runs of one level each, as the bidirectional
    /// algorithm finds them in it with the line's direction its
    /// paragraph's, put in the order they are drawn in (L2), each read
    /// in its direction - as Blink shapes a line's ellipsis in the
    /// line's direction.
    fn addMark(p: *Painter, c: Cut, block: *const Box, st: *const css.Style, x: i32, baseline: i32) Error!void {
        const fonts = p.layout.fonts;
        const spacing = spacingOf(p.layout, st);
        var one = Item{
            .kind = .text,
            .box = block,
            .x = x,
            .y = baseline - c.face.metrics.ascent,
            .width = c.width,
            .height = c.face.metrics.ascent + c.face.metrics.descent,
            .colour = colourOf(st, st.text.color),
            .font = c.face.font,
            .text = c.text,
            .baseline = baseline,
            .spacing = spacing,
            .rtl = c.rtl,
        };
        // Only a mark with a letter that may read from right to left, or
        // in a line that does, has levels to find.
        var bidi = c.rtl;
        for (c.text) |byte| bidi = bidi or byte >= 0xD6;
        if (!bidi or c.text.len == 0) {
            one.rtl = false;
            return p.add(one);
        }
        const levels = p.memory.alloc(u8, c.text.len) orelse return error.OutOfMemory;
        defer p.memory.free(u8, levels);
        if (!fonts.levels(c.text, if (c.rtl) .right_to_left else .left_to_right, levels)) @memset(levels, @intFromBool(c.rtl));
        // Its runs, in the order of the text.
        var runs: List(struct { start: u32, end: u32, level: u8 }) = .{};
        defer runs.deinit(p.memory);
        var start: u32 = 0;
        for (1..c.text.len + 1) |at| {
            if (at < c.text.len and levels[at] == levels[start]) continue;
            try runs.append(p.memory, .{ .start = start, .end = @intCast(at), .level = levels[start] });
            start = @intCast(at);
        }
        // L2: from the highest level down to the lowest odd one, each
        // stretch at that level or above reversed.
        const rs = runs.items();
        var highest: u8 = 0;
        var least: u8 = 0xFF;
        for (rs) |r| {
            highest = @max(highest, r.level);
            least = @min(least, r.level);
        }
        var level = highest;
        while (level >= (least | 1)) : (level -= 1) {
            var k: usize = 0;
            while (k < rs.len) {
                if (rs[k].level < level) {
                    k += 1;
                    continue;
                }
                var e = k;
                while (e < rs.len and rs[e].level >= level) e += 1;
                mem.reverse(@TypeOf(rs[0]), rs[k..e]);
                k = e;
            }
        }
        var at = x;
        for (rs) |r| {
            one.x = at;
            one.text = c.text[r.start..r.end];
            one.rtl = r.level & 1 != 0;
            one.width = fonts.widthRead(c.face.font, one.text, spacing, one.rtl);
            try p.add(one);
            at += one.width;
        }
    }

    /// The part of text fragment `f` that shows in `room` from the side
    /// of the line a mark leaves - its left where the line reads from
    /// left to right (`rtl` false), its right where from right to left:
    /// the start of its text where it reads as the line does, its end
    /// where it reads the other way; whole characters, the first alone
    /// where `one`. Null for none.
    fn keptOf(p: *Painter, ls: *const box_mod.Lines, f: box_mod.Fragment, room: i32, one: bool, rtl: bool) ?Kept {
        const item = ls.items[f.item];
        const face = item.face orelse return null;
        var spacing = spacingOf(p.layout, item.style);
        spacing.word += f.word_spacing;
        const text = ls.text[f.start..f.end];
        if (f.rtl() == rtl) {
            const fit = fitText(p.layout.fonts, face.font, text, spacing, room, one, f.rtl());
            if (fit.len == 0) return null;
            return .{ .start = f.start, .end = f.start + @as(u32, @intCast(fit.len)), .width = fit.width };
        }
        const tail = fitTail(p.layout.fonts, face.font, text, spacing, room, one, f.rtl());
        if (tail.start == text.len) return null;
        return .{ .start = f.start + @as(u32, @intCast(tail.start)), .end = f.end, .width = tail.width };
    }

    /// A block's first formatted line's own box (`::first-line`): its
    /// background behind the line's content, as high as its font.
    fn firstLineBox(p: *Painter, block: *const Box, st: *const css.Style, ls: *const box_mod.Lines, cx: i32, cy: i32) Error!void {
        if (ls.lines.len == 0) return;
        const ln = ls.lines[0];
        const frags = ls.fragments[ln.first..][0..ln.count];
        if (frags.len == 0 or !frags[0].first_line) return;
        var from: i32 = std.math.maxInt(i32);
        var to: i32 = std.math.minInt(i32);
        for (frags) |f| {
            from = @min(from, f.x);
            to = @max(to, f.x + f.width);
        }
        const m = (try p.layout.face(st.font)).metrics;
        const area = Area{ .x = cx + from, .y = cy + ln.top + ln.baseline - m.ascent, .width = to - from, .height = m.ascent + m.descent };
        try p.background(block, st, area, all_sides, area, null);
    }

    /// The lines its decorating boxes draw on a piece of text: each of
    /// its ancestors' `text-decoration-line` up to the flow root it is
    /// in, in that box's colour, at the place the text's font gives. On
    /// a block's first formatted line (`first`), as Blink has it: its
    /// inline boxes in their styles there; the blocks whose first line
    /// it is with the lines of their `::first-line` rules, all in the
    /// colour of the line's own box - the innermost block's `line` -
    /// where theirs is `currentcolor`.
    fn decorations(p: *Painter, text_box: *const Box, face: *const box_mod.Face, x: i32, baseline: i32, w: i32, first: bool) Error!void {
        var at: ?*const Box = text_box.parent;
        // The blocks walked are those whose first line this is.
        var chain = first;
        var line_style: ?*const css.Style = null;
        while (at) |b| : (at = b.parent) {
            if (b.kind == .@"inline") {
                if (!b.flags.anonymous) {
                    const st = if (first) b.line orelse b.style else b.style;
                    try p.decorationLines(b, st.box.text_decoration_line, colourOf(st, st.box.text_decoration_color), face, x, baseline, w);
                }
            } else {
                if (chain and line_style == null) line_style = b.line;
                const colours = if (chain) line_style orelse b.style else b.style;
                if (!b.flags.anonymous) try p.decorationLines(b, b.style.box.text_decoration_line, colourOf(colours, b.style.box.text_decoration_color), face, x, baseline, w);
                if (chain and b.flags.first_line_rules) {
                    if (b.line) |ln| try p.decorationLines(b, ln.box.text_decoration_line, colourOf(colours, ln.box.text_decoration_color), face, x, baseline, w);
                }
                chain = chain and (b.flags.continues_line or (b.flags.anonymous and b.line != null));
            }
            if (b.kind == .inline_block or b.flags.flow_root) break;
        }
    }

    /// The lines `lines_` names on a piece of text, in `colour`.
    fn decorationLines(p: *Painter, b: *const Box, lines_: css.DecorationLine, colour: u32, face: *const box_mod.Face, x: i32, baseline: i32, w: i32) Error!void {
        if (!(lines_.underline or lines_.overline or lines_.line_through)) return;
        const m = face.metrics;
        const thickness = @max(seam.unit, seam.roundPixels(m.underline_thickness));
        if (lines_.underline) try p.rect(b, x, baseline + seam.roundPixels(m.underline_offset), w, thickness, colour);
        if (lines_.overline) try p.rect(b, x, baseline - m.ascent, w, thickness, colour);
        if (lines_.line_through) try p.rect(b, x, baseline - seam.roundPixels(m.strikeout_offset) - thickness, w, thickness, colour);
    }
};

/// A line cut for an ellipsis (`Painter.cutLine`): what starts at or
/// past `at` across the block's content box is not shown, what crosses
/// it shown as far as whole characters fit; `text` drawn from `x` in
/// `face`, `width` wide.
/// Where a line is cut for a mark (`Painter.cutLine`): what is on its
/// end side of `at` is not shown, and the mark is at `x`, from the left
/// of the block's content box. The end side is the right, or the left
/// where the line reads from right to left (`rtl`).
const Cut = struct {
    at: i32,
    x: i32,
    text: []const u8,
    face: *const box_mod.Face,
    width: i32,
    rtl: bool = false,

    /// The cut at `at` with the mark from `x`, both measured from the
    /// line's start side's edge of a content box `edge` wide, put from
    /// its left.
    fn place(c: Cut, at: i32, x: i32, edge: i32) Cut {
        var placed = c;
        placed.at = if (c.rtl) edge - at else at;
        placed.x = if (c.rtl) edge - x - c.width else x;
        return placed;
    }
};

/// What shows of a text fragment a mark cuts into: `start` to `end` of
/// the text, `width` wide.
const Kept = struct { start: u32, end: u32, width: i32 };

/// Whether `char` joins the character before it where a mark cuts a
/// text: a combining mark or the zero-width joiner.
fn joinsBefore(char: u21) bool {
    return (char >= 0x300 and char < 0x370) or (char >= 0x1AB0 and char < 0x1B00) or (char >= 0x20D0 and char < 0x2100) or char == 0x200D;
}

/// As much of `text` as fits in `room`, whole characters - a character
/// and the marks that join it -: how many bytes, and how wide, read
/// from right to left where `rtl`.
fn fitText(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool) struct { len: usize, width: i32 } {
    var best: usize = 0;
    var best_width: i32 = 0;
    var at: usize = 0;
    while (at < text.len) {
        var next = at + (std.unicode.utf8ByteSequenceLength(text[at]) catch 1);
        // Combining marks go with the character before them.
        while (next < text.len) {
            const n = std.unicode.utf8ByteSequenceLength(text[next]) catch 1;
            if (next + n > text.len) break;
            const cp = std.unicode.utf8Decode(text[next..][0..n]) catch break;
            if (!joinsBefore(cp)) break;
            next += n;
        }
        next = @min(next, text.len);
        const w = fonts.widthRead(font, text[0..next], spacing, rtl);
        if (w > room) break;
        best = next;
        best_width = w;
        at = next;
        if (one) break;
    }
    return .{ .len = best, .width = best_width };
}

/// As much of the end of `text` as fits in `room`, whole characters -
/// `fitText` from the other end: where it begins, and how wide it is.
fn fitTail(fonts: seam.Fonts, font: *anyopaque, text: []const u8, spacing: seam.Spacing, room: i32, one: bool, rtl: bool) struct { start: usize, width: i32 } {
    var best: usize = text.len;
    var best_width: i32 = 0;
    var at: usize = text.len;
    while (at > 0) {
        // The character before `at`, with the marks that join it.
        var from = at;
        while (from > 0) {
            var back = from - 1;
            while (back > 0 and text[back] & 0xC0 == 0x80) back -= 1;
            const cp = std.unicode.utf8Decode(text[back..from]) catch {
                from = back;
                break;
            };
            from = back;
            if (!joinsBefore(cp)) break;
        }
        const w = fonts.widthRead(font, text[from..], spacing, rtl);
        if (w > room) break;
        best = from;
        best_width = w;
        at = from;
        if (one) break;
    }
    return .{ .start = best, .width = best_width };
}

/// The mark `text-overflow` ends a line that reaches past the end edge
/// of `block` with: its own where it cuts off what it holds along its
/// lines, or its parent's for an anonymous block (as Blink has it);
/// null for none - `clip`.
fn textOverflowOf(block: *const Box) ?[]const u8 {
    const owner = if (block.flags.anonymous) (block.parent orelse return null) else block;
    // A block container's: not a flex or a grid container's, whose
    // anonymous items are blocks of their own.
    const inside = owner.style.box.display.inside;
    if (inside != .flow and inside != .flow_root) return null;
    if (!owner.flags.clips) return null;
    const o = box_mod.usedOverflow(owner.style.box.overflow_x, owner.style.box.overflow_y);
    if (o[0] == .visible) return null;
    const lay = owner.style.layout;
    // One value is the end edge's; two the left's and the right's.
    const end = if (lay.text_overflow_pair) lay.text_overflow[if (owner.style.text.direction == .rtl) 0 else 1] else lay.text_overflow[0];
    return switch (end.kind) {
        .clip => null,
        .ellipsis => flow.ellipsis,
        .string => if (end.string) |s| std.mem.span(s) else null,
    };
}

fn textHidden(st: *const css.Style) bool {
    return st.text.visibility != .visible;
}

const no_owner = std.math.maxInt(u32);

/// For each item of a block's lines, the `open` item of the innermost
/// inline box around it that is painted as a layer of its own - its
/// own `open` and `close` its own -, or `no_owner`; null where there is
/// none.
fn ownersOf(memory: Memory, ls: *const box_mod.Lines) Error!?[]u32 {
    var any = false;
    for (ls.items) |item| {
        if (item.kind == .open and isLayer(item.box)) any = true;
    }
    if (!any) return null;
    const owners = memory.alloc(u32, ls.items.len) orelse return error.OutOfMemory;
    var stack: [64]u32 = undefined;
    var depth: usize = 0;
    for (ls.items, 0..) |item, i| {
        if (item.kind == .open and isLayer(item.box) and depth < stack.len) {
            stack[depth] = @intCast(i);
            depth += 1;
        }
        owners[i] = if (depth > 0) stack[depth - 1] else no_owner;
        if (item.kind == .close and depth > 0 and ls.items[stack[depth - 1]].box == item.box) depth -= 1;
    }
    return owners;
}

/// The style an inline box's part is drawn in: its first line's on
/// that line.
fn fragmentStyle(b: *const Box, f: box_mod.Fragment) *const css.Style {
    if (f.first_line) {
        if (b.line) |ln| return ln;
    }
    return b.style;
}

/// The border box an inline box's parts make put end to end, the part
/// `index` of a block's fragments at (`x`, `y`): what its background's
/// pictures are placed in. Null for a box with no picture.
fn wholeOf(ls: *const box_mod.Lines, index: usize, x: i32, y: i32) ?Area {
    const f = ls.fragments[index];
    const b = ls.items[f.item].box;
    if (fragmentStyle(b, f).background.image_count == 0) return null;
    var before: i32 = 0;
    var length: i32 = 0;
    for (ls.fragments, 0..) |g, at| {
        if (g.kind != .box or ls.items[g.item].box != b) continue;
        if (at < index) before += g.width;
        length += g.width;
    }
    return .{ .x = x - before, .y = y, .width = length, .height = f.height };
}

/// Where the grid's line left of column `c` is across the table box.
fn lineX(g: *const box_mod.Grid, c: u32) i32 {
    if (c < g.columns) return g.column_x[c];
    return g.column_x[g.columns - 1] + g.column_width[g.columns - 1];
}

/// A cell with nothing in it that shows: no children, or lines of
/// nothing.
fn emptyCell(cell: *const Box) bool {
    if (cell.first == null) return true;
    if (!cell.flags.lines) return false;
    const ls = cell.lines orelse return true;
    for (ls.lines) |ln| {
        if (ln.height > 0) return false;
    }
    return true;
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
