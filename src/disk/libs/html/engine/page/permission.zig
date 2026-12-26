// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

//! The permission elements - `<geolocation>`, `<usermedia>`,
//! `<microphone>`, `<camera>`, `<install>` - as Chrome 159 shows them
//! (since 1.77): known by their names, as the parser makes them elements
//! of no tag of their own.
//!
//! One is a box of its own style (the UA sheet's rules in `look.zig`)
//! that lays out an icon and a label beside it, centred both ways, as a
//! flex container does, whatever it holds: what is in it, its
//! `::before`, `::after` and `::marker` make no box. Its `display` may
//! say `block`; inline it is an inline block. Where its height is given,
//! its padding above and below is none, as Chrome has it.
//!
//! Its label is in a sans-serif font, in the system's language
//! (English), without the text effects it inherits - shadows, emphasis
//! marks, `-webkit-text-stroke`, `-webkit-text-fill-color`,
//! `-webkit-text-security` - nor the lines of a `text-decoration`, its
//! own or its ancestors'. Its font is at least 200 heavy, upright or
//! italic (an oblique one upright); its `word-spacing` from 0 to half
//! its font's size, its `letter-spacing` from -0.05 to 0.2 of it.
//!
//! Its icon, the `::permission-icon` (css.library 1.47, where the page
//! has that - `Builder.permission_icon`), is a square as high as its
//! style says - 1.3em, at most 1.5em, `min-height` and `max-height`
//! taken -, `margin-inline-end` from it (5px, at most 3em), drawn with
//! its `fill`, `fill-rule` and `stroke` - `stroke-width` wide in a box
//! 960 to its side, as Chrome's icons are -; the rest of what its style
//! says is not taken, nor is it shown where its `display` is `none`. The icons' paths are our own, in a 24 by 24 box:
//! a pin for a location, a crosshair for a precise one, a camera, a
//! microphone, a screen with an arrow down for installing.

const std = @import("std");
const css = @import("sdk").css;
const tree = @import("../tree.zig");
const box_mod = @import("box.zig");
const build = @import("build.zig");
const paint = @import("paint.zig");
const paint_widgets = @import("paint/widgets.zig");
const seam = @import("seam.zig");
const memory_mod = @import("../memory.zig");

const Error = build.Error;
const Box = box_mod.Box;
const Node = tree.Node;
const Builder = build.Builder;
const Painter = paint.Painter;

pub const Kind = enum { location, precise_location, usermedia, microphone, camera, install };

/// A permission element's kind; null for any other element.
pub fn kindOf(node: *const Node) ?Kind {
    if (node.space != tree.NS_HTML) return null;
    if (tree.isNamed(node, tree.NS_HTML, "geolocation")) {
        const mode = tree.attributeValue(node, "accuracymode") orelse return .location;
        return if (std.ascii.eqlIgnoreCase(mode, "precise")) .precise_location else .location;
    }
    if (tree.isNamed(node, tree.NS_HTML, "usermedia")) return .usermedia;
    if (tree.isNamed(node, tree.NS_HTML, "microphone")) return .microphone;
    if (tree.isNamed(node, tree.NS_HTML, "camera")) return .camera;
    if (tree.isNamed(node, tree.NS_HTML, "install")) return .install;
    return null;
}

/// Whether a box is a permission element's own.
pub fn isElementBox(box: *const Box) bool {
    if (box.pseudo != .none or box.flags.anonymous) return false;
    const node = box.node orelse return false;
    return kindOf(node) != null;
}

/// Its label, as Chrome words it in English: a `<usermedia>` asks for
/// both, whatever its `type`.
pub fn labelOf(kind: Kind) []const u8 {
    return switch (kind) {
        .location => "Use location",
        .precise_location => "Use precise location",
        .usermedia => "Use microphone and camera",
        .microphone => "Use microphone",
        .camera => "Use camera",
        .install => "Install",
    };
}

/// The icons, in a 24 by 24 box: each the same by either fill rule - the
/// microphone's base over its stand, which the even-odd rule leaves out
/// where they meet.
pub const icons = struct {
    pub const pin = "M12 2C8.13 2 5 5.13 5 9c0 5.25 7 13 7 13s7-7.75 7-13c0-3.87-3.13-7-7-7zM12 6.5a2.5 2.5 0 0 1 0 5a2.5 2.5 0 0 1 0-5z";
    pub const crosshair = "M12 5a7 7 0 1 1 0 14a7 7 0 1 1 0-14zM12 6.5a5.5 5.5 0 1 0 0 11a5.5 5.5 0 1 0 0-11zM12 9a3 3 0 1 1 0 6a3 3 0 1 1 0-6zM11 2h2v3h-2zM11 19h2v3h-2zM2 11h3v2H2zM19 11h3v2h-3z";
    pub const camera = "M3 6h12a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1zM17 10.5l5-3.5v10l-5-3.5z";
    pub const microphone = "M12 2a3 3 0 0 1 3 3v6a3 3 0 0 1-6 0V5a3 3 0 0 1 3-3zM5 11h2a5 5 0 0 0 10 0h2a7 7 0 0 1-6 6.93V22h-2v-4.07A7 7 0 0 1 5 11zM8 20h8v2H8z";
    pub const install = "M2 4h20v13H2zM4 6v9h16V6zM8 19h8v2H8zM11 7h2v4h2l-3 3-3-3h2z";
};

pub fn iconOf(kind: Kind) []const u8 {
    return switch (kind) {
        .location => icons.pin,
        .precise_location => icons.crosshair,
        .usermedia, .camera => icons.camera,
        .microphone => icons.microphone,
        .install => icons.install,
    };
}

const sans = [_]css.Family{.{ .name = "sans-serif", .generic = .sans_serif }};

/// What its icon is drawn in where no `::permission-icon` style is had.
const icon_painting = css.Painting{ .fill = .{ .kind = .colour, .colour = .{ .current = true } }, .fill_rule = .evenodd };

fn px(v: f32) css.Size {
    return .{ .kind = .length_percentage, .value = .{ .px = v } };
}

/// A length a size gives in pixels; null for any other.
fn lengthOf(s: css.Size) ?f32 {
    if (s.kind != .length_percentage or s.value.expression != null or s.value.percent != 0) return null;
    return s.value.px;
}

/// The style its box is laid out in: its own, a flex container's that
/// centres what it holds, without a marker or lines of its own, without
/// its padding above and below where its height is given.
pub fn boxStyle(b: *Builder, style: *const css.Style) Error!*const css.Style {
    const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
    own.* = style.*;
    const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
    sizes.* = style.box.*;
    sizes.display.inside = .flex;
    sizes.display.list_item = false;
    sizes.text_decoration_line = .{};
    own.box = sizes;
    const layout = b.pool.create(css.Layout) orelse return error.OutOfMemory;
    layout.* = style.layout.*;
    layout.flex_direction = .row;
    layout.flex_wrap = .nowrap;
    layout.justify_content = .{ .kind = .center };
    layout.align_items = .{ .kind = .center };
    own.layout = layout;
    if (style.box.height.kind != .auto) {
        const edges = b.pool.create(css.Edges) orelse return error.OutOfMemory;
        edges.* = style.edges.*;
        edges.padding[box_mod.top] = .{};
        edges.padding[box_mod.bottom] = .{};
        own.edges = edges;
    }
    return own;
}

/// Its label's style: what it inherits of the element's, in its bounds.
fn labelStyle(b: *Builder, style: *const css.Style) Error!*const css.Style {
    const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
    own.* = (try b.plainStyle(style, 0)).*;
    const size = style.font.size;
    const font = b.pool.create(css.Font) orelse return error.OutOfMemory;
    font.* = style.font.*;
    font.families = &sans;
    font.family_count = sans.len;
    font.weight = @max(font.weight, 200);
    if (font.style.kind == .oblique) font.style = .{};
    own.font = font;
    const text = b.pool.create(css.Text) orelse return error.OutOfMemory;
    text.* = style.text.*;
    text.text_emphasis_style = .{};
    text.text_security = .none;
    text.text_wrap_mode = .nowrap;
    if (!text.letter_spacing.normal and text.letter_spacing.value.expression == null) {
        text.letter_spacing.value.px = std.math.clamp(text.letter_spacing.value.px, -0.05 * size, 0.2 * size);
    }
    if (text.word_spacing.expression == null) text.word_spacing.px = std.math.clamp(text.word_spacing.px, 0, 0.5 * size);
    own.text = text;
    return own;
}

/// Its icon's box, in the style its `::permission-icon` is styled in,
/// while it is the element the cascade entered last; null where that
/// shows none.
fn iconBox(b: *Builder, node: *const Node, style: *const css.Style) Error!?*Box {
    const s = b.styler;
    const pseudo: ?*const css.Style = if (b.permission_icon) s.vtable.stylePseudo(s.context, b.cascade, .permission_icon) else null;
    const em = style.font.size;
    var high = 1.3 * em;
    var end: f32 = 5;
    if (pseudo) |p| {
        if (p.box.display.box == .none) return null;
        if (lengthOf(p.box.height)) |h| high = h;
        if (lengthOf(p.box.min_height)) |h| high = @max(high, h);
        if (lengthOf(p.box.max_height)) |h| high = @min(high, h);
        const side: usize = if (style.text.direction == .rtl) box_mod.left else box_mod.right;
        end = lengthOf(p.edges.margin[side]) orelse 0;
    }
    high = std.math.clamp(high, 0, 1.5 * em);
    end = @min(end, 3 * em);
    const own = b.pool.create(css.Style) orelse return error.OutOfMemory;
    own.* = (try b.plainStyle(style, end)).*;
    const sizes = b.pool.create(css.Box) orelse return error.OutOfMemory;
    sizes.* = own.box.*;
    sizes.display = .{ .outside = .block, .inside = .flow_root };
    sizes.width = px(high);
    sizes.height = px(high);
    own.box = sizes;
    const layout = b.pool.create(css.Layout) orelse return error.OutOfMemory;
    layout.* = own.layout.*;
    layout.flex_shrink = 0;
    own.layout = layout;
    if (pseudo) |p| {
        own.painting = p.painting;
        own.text = p.text;
    } else own.painting = &icon_painting;
    const icon = try b.newBox(.block, node, own);
    icon.flags.flow_root = true;
    icon.pseudo = .permission_icon;
    return icon;
}

/// What it shows - its icon and its label -, into its box.
pub fn content(b: *Builder, box: *Box, node: *const Node, kind: Kind) Error!void {
    const style = box.style;
    if (try iconBox(b, node, style)) |icon| box.append(icon);
    const words = try labelStyle(b, style);
    const label = try b.newBox(.block, node, words);
    label.flags.anonymous = true;
    label.flags.flow_root = true;
    const run = try b.newBox(.text, node, words);
    run.flags.anonymous = true;
    run.pseudo = .value;
    run.text = labelOf(kind);
    label.append(run);
    try b.finish(label);
    box.append(label);
    try b.finish(box);
}

/// Its icon drawn, in its box at (`x`, `y`) on the page.
pub fn paintIcon(p: *Painter, box: *const Box, x: i32, y: i32) memory_mod.Error!void {
    const store = p.fx orelse return;
    const node = box.node orelse return;
    const kind = kindOf(node) orelse return;
    const st = box.style;
    const painting = st.painting;
    const pen: u32 = if (painting.fill.kind == .colour) paint_widgets.colourOf(st, painting.fill.colour) else 0;
    const stroke: u32 = if (painting.stroke.kind == .colour) paint_widgets.colourOf(st, painting.stroke.colour) else 0;
    const size = paint.toPx(@min(box.contentWidth(), box.contentHeight()));
    if (size <= 0) return;
    // `stroke-width` in the units of Chrome 159's icons, 960 to their
    // side: a hairline at the usual sizes.
    const wide = if (stroke >> 24 != 0) @max(painting.stroke_width.px, 0) * size / 960 else 0;
    if (pen >> 24 == 0 and (stroke >> 24 == 0 or wide == 0)) return;
    const cx = paint.toPx(x +| box.border[box_mod.left] +| box.padding[box_mod.left]);
    const cy = paint.toPx(y +| box.border[box_mod.top] +| box.padding[box_mod.top]);
    const out = wide / 2;
    const l: i32 = @intFromFloat(@floor(cx - out));
    const t: i32 = @intFromFloat(@floor(cy - out));
    const r: i32 = @intFromFloat(@ceil(cx + size + out));
    const btm: i32 = @intFromFloat(@ceil(cy + size + out));
    const index = try store.add(p.memory, .{ .icon = .{
        .data = iconOf(kind),
        .x = cx - @as(f32, @floatFromInt(l)),
        .y = cy - @as(f32, @floatFromInt(t)),
        .size = size,
        .pen = pen,
        .evenodd = painting.fill_rule == .evenodd,
        .stroke = stroke,
        .stroke_width = wide,
    } });
    try p.add(.{ .kind = .effect, .box = box, .x = l * seam.unit, .y = t * seam.unit, .width = (r - l) * seam.unit, .height = (btm - t) * seam.unit, .effect = index });
}
