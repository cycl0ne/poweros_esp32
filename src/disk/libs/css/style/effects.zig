// SPDX-License-Identifier: MIT
//! The effects group (css.library 1.9, E38): what row 8 of the plan
//! paints - pictures with their gradients, shadows, outlines, borders of
//! a picture, how a replaced element's picture fits, clips and masks,
//! the filters of what is behind a box, the single transforms, motion
//! paths and stroked text - worked out into `css.Effects`. The handlers
//! are computed.zig's slots', which read the values as the other groups'
//! do.

const std = @import("std");
const css = @import("sdk").css;
const computed = @import("computed.zig");
const grammar = @import("grammar.zig");
const calc = @import("calc.zig");
const values_module = @import("values.zig");
const Match = grammar.Match;
const Builder = computed.Builder;
const Source = computed.Source;
const Error = computed.Error;
const most_layers = computed.most_layers;
const keep = computed.keep;
const keepSlice = computed.keepSlice;

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// How many matches are inside a match.
fn innerOf(m: Match) usize {
    return switch (m.role) {
        .function, .property, .group, .part => m.inner,
        else => 0,
    };
}

// --- pictures -----------------------------------------------------------------------

const gradient_names = [_]struct { []const u8, css.GradientKind, bool }{
    .{ "linear-gradient", .linear, false }, .{ "repeating-linear-gradient", .linear, true },
    .{ "radial-gradient", .radial, false }, .{ "repeating-radial-gradient", .radial, true },
    .{ "conic-gradient", .conic, false },   .{ "repeating-conic-gradient", .conic, true },
};

/// Whether a function is one of a picture's: a gradient, `image-set()`,
/// `light-dark()`.
pub fn isImageFunction(name: []const u8) bool {
    for (gradient_names) |g| if (eql(g[0], name)) return true;
    return eql(name, "image-set") or eql(name, "-webkit-image-set") or eql(name, "light-dark") or eql(name, "image");
}

/// The picture among `items` - a list's item, or a value -: an address,
/// a gradient, `image-set()`'s choices, of `light-dark()`'s two the one
/// the element's colour scheme picks; none where there is none.
pub fn imageOf(b: *Builder, s: Source, items: []const Match) Error!css.Image {
    var i: usize = 0;
    while (i < items.len) : (i += 1) {
        const m = items[i];
        switch (m.role) {
            .leaf => if (m.node.kind == .basic and m.node.basic == .url) return urlImage(b, s, grammar.urlText(s.values, m.start)),
            .function => {
                const inner = items[i + 1 ..][0..m.inner];
                const name = m.node.text;
                if (eql(name, "light-dark")) return lightDark(b, s, inner);
                if (eql(name, "image-set") or eql(name, "-webkit-image-set")) return imageSet(b, s, inner);
                if (eql(name, "image")) {
                    // `image()` of a colour: a picture of it, as large as
                    // it is drawn.
                    for (inner) |c| if (c.role == .leaf) {
                        var colour = try computed.colourOf(b, s, c);
                        computed.resolveCurrent(&colour, b.text.color);
                        return .{ .kind = .colour, .colour = colour };
                    };
                    return .{};
                }
                for (gradient_names) |g| if (eql(g[0], name)) return gradientImage(b, s, g[1], g[2], inner);
                i += m.inner;
            },
            else => {},
        }
    }
    return .{};
}

fn urlImage(b: *Builder, s: Source, text: []const u8) Error!css.Image {
    return .{
        .kind = .url,
        .url = try keep(b, text),
        .base = if (s.address) |a| try keep(b, a) else null,
    };
}

/// `light-dark()`: its first picture in a light scheme, its second in a
/// dark one; `none` none.
fn lightDark(b: *Builder, s: Source, inner: []const Match) Error!css.Image {
    var i: usize = 0;
    while (i < inner.len) : (i += 1 + innerOf(inner[i])) {
        const m = inner[i];
        if (m.role != .separator) continue;
        const pick = if (b.usedDark()) inner[i + 1 ..] else inner[0..i];
        // `none` is a picture of nothing: `image(transparent)`.
        for (pick) |p| if (p.role == .leaf and p.node.kind == .keyword and eql(p.node.text, "none")) return .{ .kind = .colour, .colour = .{ .argb = 0, .alpha = 0 } };
        return imageOf(b, s, pick);
    }
    return .{};
}

/// `image-set()`: each choice's picture - a string is an address -, its
/// resolution in dots per pixel and its type.
fn imageSet(b: *Builder, s: Source, inner: []const Match) Error!css.Image {
    var list: [32]css.ImageOption = undefined;
    var n: usize = 0;
    var items = computed.Items{ .matches = inner };
    while (items.next()) |item| {
        if (n == list.len) break;
        var option = css.ImageOption{};
        var i: usize = 0;
        while (i < item.len) : (i += 1 + innerOf(item[i])) {
            const m = item[i];
            if (m.role == .function) {
                const fn_inner = item[i + 1 ..][0..m.inner];
                if (eql(m.node.text, "type")) {
                    for (fn_inner) |leaf| if (leaf.role == .leaf) {
                        option.type = try keep(b, s.values.string(computed.token(s, leaf).value));
                        break;
                    };
                } else if (option.image.kind == .none) option.image = try imageOf(b, s, item[i .. i + 1 + m.inner]);
                continue;
            }
            if (m.role != .leaf or m.node.kind != .basic) {
                // A group's or part's matches are looked at one by one.
                if (m.role == .group or m.role == .part or m.role == .property) {
                    const sub = item[i + 1 ..][0..m.inner];
                    if (option.image.kind == .none) {
                        const image = try imageOf(b, s, sub);
                        if (image.kind != .none) option.image = image;
                    }
                    for (sub, 0..) |leaf, k| {
                        if (leaf.role == .leaf and leaf.node.kind == .basic and leaf.node.basic == .resolution) {
                            option.resolution = @floatCast(try canonicalOf(b, s, leaf));
                        } else if (leaf.role == .function and eql(leaf.node.text, "type") and option.type == null) {
                            // `type()` within the group too.
                            for (sub[k + 1 ..][0..leaf.inner]) |t| if (t.role == .leaf) {
                                option.type = try keep(b, s.values.string(computed.token(s, t).value));
                                break;
                            };
                        }
                    }
                }
                continue;
            }
            switch (m.node.basic) {
                .url => option.image = try urlImage(b, s, grammar.urlText(s.values, m.start)),
                .string => option.image = try urlImage(b, s, s.values.string(computed.token(s, m).value)),
                .resolution => option.resolution = @floatCast(try canonicalOf(b, s, m)),
                else => {},
            }
        }
        list[n] = option;
        n += 1;
    }
    return .{
        .kind = .image_set,
        .option_count = @intCast(n),
        .options = if (n == 0) null else try keepSlice(b, css.ImageOption, list[0..n]),
    };
}

/// A value in its kind's canonical unit (a resolution in dots per
/// pixel).
fn canonicalOf(b: *Builder, s: Source, m: Match) Error!f64 {
    if (m.is_calc) return computed.angleOf(b, s, m);
    const t = computed.token(s, m);
    if (t.kind != .dimension) return t.number;
    const unit = values_module.unitOf(s.values.string(t.value)) orelse return t.number;
    return t.number * (values_module.Unit.canonicalFactor(unit) orelse 1);
}

/// The most stops a gradient keeps.
const most_stops = 256;

/// A gradient (CSS Images 3 §3, 4 §3): its line or shape and centre,
/// the space its colours are mixed in, its stops and hints.
fn gradientImage(b: *Builder, s: Source, kind: css.GradientKind, repeating: bool, inner: []const Match) Error!css.Image {
    // The leaves and separators, in order, at any depth - in memory, not
    // on the stack: a program's stack is 32 KB.
    const memory = b.context.memory;
    const leaves = memory.alloc(Match, @max(1, @min(inner.len, most_stops * 4))) orelse return error.OutOfMemory;
    defer memory.free(Match, leaves);
    var count: usize = 0;
    for (inner) |m| {
        if (m.role != .leaf and m.role != .separator) continue;
        if (count == leaves.len) break;
        leaves[count] = m;
        count += 1;
    }
    const all = leaves[0..count];
    const first_colour = for (all, 0..) |m, i| {
        if (m.role == .leaf and m.node.kind == .basic and m.node.basic == .colour) break i;
    } else count;

    var g = css.Gradient{ .kind = kind, .repeating = repeating, .angle = if (kind == .conic) 0 else 180 };
    try gradientHead(b, s, &g, all[0..first_colour]);

    const stops = memory.alloc(css.ColourStop, most_stops) orelse return error.OutOfMemory;
    defer memory.free(css.ColourStop, stops);
    var n: usize = 0;
    var legacy = true;
    var i = first_colour;
    while (i < count and n + 2 <= stops.len) {
        // An item: the leaves up to the next comma.
        var end = i;
        while (end < count and all[end].role != .separator) end += 1;
        const item = all[i..end];
        i = end + 1;
        if (item.len == 0) continue;
        const head = item[0];
        if (head.node.kind == .basic and head.node.basic == .colour) {
            var c = try computed.colourOf(b, s, head);
            computed.resolveCurrent(&c, b.text.color);
            if (!c.legacy) legacy = false;
            var stop = css.ColourStop{ .colour = c };
            if (item.len > 1) {
                stop.position = try stopPosition(b, s, kind, item[1]);
                stop.given = true;
            }
            stops[n] = stop;
            n += 1;
            if (item.len > 2) {
                stop.position = try stopPosition(b, s, kind, item[2]);
                stops[n] = stop;
                n += 1;
            }
        } else {
            stops[n] = .{ .hint = true, .given = true, .position = try stopPosition(b, s, kind, head) };
            n += 1;
        }
    }
    if (!g.space_given) g.space = if (legacy) .srgb else .oklab;
    g.stop_count = @intCast(n);
    g.stops = if (n == 0) null else try keepSlice(b, css.ColourStop, stops[0..n]);
    const kept = try keepSlice(b, css.Gradient, &.{g});
    return .{ .kind = .gradient, .gradient = &kept[0] };
}

/// A stop's or hint's position: a length-percentage, or for a conic
/// gradient an angle (degrees in `px`) or a percentage of the turn.
fn stopPosition(b: *Builder, s: Source, kind: css.GradientKind, m: Match) Error!css.LengthPercentage {
    if (kind != .conic) return computed.lengthPercentage(b, s, m);
    if (m.is_calc) {
        const env = b.environment();
        var scratch: calc.Tree = .{};
        defer scratch.deinit(b.context.memory);
        const root = calc.simplify(&s.store.tree, m.payload, &scratch, b.context.memory, .{ .environment = &env }) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return .{},
        };
        const v = calc.numeric(&scratch, root) orelse return .{};
        if (v.unit == .percent) return .{ .percent = @floatCast(v.number), .kind = .percentage };
        return .{ .px = @floatCast(v.number), .kind = .length };
    }
    const t = computed.token(s, m);
    if (t.kind == .percentage) return .{ .percent = @floatCast(t.number), .kind = .percentage };
    return .{ .px = @floatCast(try computed.angleOf(b, s, m)), .kind = .length };
}

/// What comes before a gradient's stops: its direction or `from`, its
/// shape and size, its centre, the space its colours are mixed in.
fn gradientHead(b: *Builder, s: Source, g: *css.Gradient, head: []const Match) Error!void {
    var sizes: [2]css.LengthPercentage = .{ .{}, .{} };
    var size_count: usize = 0;
    var i: usize = 0;
    while (i < head.len) {
        const m = head[i];
        i += 1;
        if (m.role != .leaf) continue;
        if (m.node.kind != .keyword) {
            switch (g.kind) {
                .linear => {
                    g.angle = @floatCast(try computed.angleOf(b, s, m));
                    g.to = false;
                },
                .radial => if (size_count < 2) {
                    sizes[size_count] = try computed.lengthPercentage(b, s, m);
                    size_count += 1;
                },
                .conic => {},
            }
            continue;
        }
        const word = m.node.text;
        if (eql(word, "to")) {
            g.to = true;
            var x: ?bool = null; // right
            var y: ?bool = null; // bottom
            while (i < head.len and head[i].role == .leaf and head[i].node.kind == .keyword) : (i += 1) {
                const side = head[i].node.text;
                if (eql(side, "left")) x = false else if (eql(side, "right")) x = true else if (eql(side, "top")) y = false else if (eql(side, "bottom")) y = true else break;
            }
            if (x != null and y != null) {
                g.corner = if (y.?) (if (x.?) .bottom_right else .bottom_left) else (if (x.?) .top_right else .top_left);
                g.angle = if (y.?) (if (x.?) 135 else 225) else (if (x.?) 45 else 315);
            } else if (x) |right| {
                g.angle = if (right) 90 else 270;
            } else if (y) |bottom| g.angle = if (bottom) 180 else 0;
        } else if (eql(word, "from")) {
            if (i < head.len and head[i].role == .leaf) {
                g.angle = @floatCast(try computed.angleOf(b, s, head[i]));
                i += 1;
            }
        } else if (eql(word, "at")) {
            var r = computed.ShapeReader{ .b = b, .s = s, .items = head[i..] };
            g.at = try r.position();
            i += r.at;
        } else if (eql(word, "in")) {
            if (i < head.len and head[i].role == .leaf and head[i].node.kind == .keyword) {
                const space = head[i].node.text;
                g.space = if (eql(space, "xyz")) .xyz_d65 else computed.enumOf(css.ColourSpace, space) orelse .oklab;
                g.space_given = true;
                i += 1;
                if (i < head.len and head[i].role == .leaf and head[i].node.kind == .keyword) {
                    if (computed.enumOf(css.HueInterpolation, head[i].node.text)) |hue| {
                        g.hue = hue;
                        i += 2;
                    }
                }
            }
        } else if (eql(word, "circle")) {
            g.circle = true;
        } else if (eql(word, "ellipse")) {
            g.circle = false;
        } else if (computed.enumOf(css.RadialExtent, word)) |extent| {
            g.extent = extent;
        }
    }
    if (size_count > 0) {
        g.extent = .size;
        g.size = .{ sizes[0], if (size_count == 2) sizes[1] else sizes[0] };
        g.circle = size_count == 1;
    }
}

/// A list of pictures, an item for each of the value's.
pub fn imagesOf(b: *Builder, s: Source, list: *[most_layers]css.Image) Error!usize {
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        list[n] = try imageOf(b, s, item);
        n += 1;
    }
    return n;
}

/// `background-image`'s pictures, for the effects group (the background
/// group has their addresses).
pub fn backgroundImages(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.Image = undefined;
    const n = try imagesOf(b, s, &list);
    b.effects.background_image_count = @intCast(n);
    b.effects.background_images = if (n == 0) null else try keepSlice(b, css.Image, list[0..n]);
}

/// `background-clip`: the background group's boxes, the effects group's
/// with `text`.
pub fn backgroundClips(b: *Builder, s: Source) Error!void {
    var boxes: [most_layers]css.VisualBox = undefined;
    var clips: [most_layers]css.BackgroundClip = undefined;
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == boxes.len) break;
        var clip: css.BackgroundClip = .border_box;
        for (item) |m| if (m.role == .leaf and m.node.kind == .keyword) {
            if (computed.enumOf(css.BackgroundClip, m.node.text)) |c| clip = c;
        };
        clips[n] = clip;
        boxes[n] = switch (clip) {
            .border_box, .text, .border_area => .border_box,
            .padding_box => .padding_box,
            .content_box => .content_box,
        };
        n += 1;
    }
    b.background.clip_count = @intCast(n);
    b.background.clips = if (n == 0) null else try keepSlice(b, css.VisualBox, boxes[0..n]);
    b.effects.background_clip_count = @intCast(n);
    b.effects.background_clips = if (n == 0) null else try keepSlice(b, css.BackgroundClip, clips[0..n]);
}

/// `list-style-image`: the picture, its address in the list group too.
pub fn listStyleImage(b: *Builder, s: Source) Error!void {
    const image = try imageOf(b, s, s.matches);
    b.effects.list_style_image = image;
    b.list.list_style_image = if (image.kind == .url) image.url else null;
}

/// `border-image-source`.
pub fn borderImageSource(b: *Builder, s: Source) Error!void {
    b.effects.border_image.source = try imageOf(b, s, s.matches);
}

/// `mask-image`: each layer's picture, the first address in the box
/// group.
pub fn maskImages(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.Image = undefined;
    const n = try imagesOf(b, s, &list);
    b.effects.mask_image_count = @intCast(n);
    b.effects.mask_images = if (n == 0) null else try keepSlice(b, css.Image, list[0..n]);
    b.box.mask_image = null;
    for (list[0..n]) |image| if (image.kind == .url) {
        b.box.mask_image = image.url;
        break;
    };
}

// --- shadows ------------------------------------------------------------------------

/// The most shadows a list keeps.
const most_shadows = 32;

fn shadowsOf(b: *Builder, s: Source, list: *[most_shadows]css.Shadow) Error!usize {
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    const env = b.environment();
    while (items.next()) |item| {
        if (n == list.len) break;
        var shadow = css.Shadow{};
        var lengths: usize = 0;
        var any = false;
        for (item) |m| {
            if (m.role != .leaf) continue;
            if (m.node.kind == .keyword) {
                if (eql(m.node.text, "inset")) shadow.inset = true;
                continue;
            }
            any = true;
            if (m.node.basic == .colour) {
                shadow.colour = try computed.colourOf(b, s, m);
                continue;
            }
            const px: f32 = @floatCast(try computed.pixels(b, s, m, &env));
            switch (lengths) {
                0 => shadow.x = px,
                1 => shadow.y = px,
                2 => shadow.blur = @max(px, 0),
                else => shadow.spread = px,
            }
            lengths += 1;
        }
        if (!any) continue;
        list[n] = shadow;
        n += 1;
    }
    return n;
}

pub fn boxShadows(b: *Builder, s: Source) Error!void {
    var list: [most_shadows]css.Shadow = undefined;
    const n = try shadowsOf(b, s, &list);
    b.effects.box_shadow_count = @intCast(n);
    b.effects.box_shadows = if (n == 0) null else try keepSlice(b, css.Shadow, list[0..n]);
}

pub fn textShadows(b: *Builder, s: Source) Error!void {
    var list: [most_shadows]css.Shadow = undefined;
    const n = try shadowsOf(b, s, &list);
    b.effects.text_shadow_count = @intCast(n);
    b.effects.text_shadows = if (n == 0) null else try keepSlice(b, css.Shadow, list[0..n]);
}

/// A list of shadows or filters with `currentcolor` in it made the
/// element's colour, kept again where that changes it; where `again`, a
/// colour made from it worked out again with that colour too (1.29,
/// `Builder.settleColour`).
pub fn resolveColours(comptime T: type, b: *Builder, count: u32, items: *?[*]const T, again: bool) Error!void {
    const list = items.* orelse return;
    const current = b.text.color;
    var changed = false;
    for (list[0..count]) |item| {
        if (item.colour.current and item.colour.argb != current.argb) changed = true;
        if (again and item.colour.made != 0) changed = true;
    }
    if (!changed) return;
    var copy: [32]T = undefined;
    const n = @min(count, copy.len);
    for (list[0..n], 0..) |item, i| {
        copy[i] = item;
        try b.settleColour(&copy[i].colour, again);
    }
    items.* = try keepSlice(b, T, copy[0..n]);
}

// --- outlines and borders of a picture -------------------------------------------------

pub fn outlineColor(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.role == .leaf and m.node.kind == .keyword and eql(m.node.text, "auto")) {
        b.effects.outline_color = .{ .current = true };
        b.effects.outline_color_auto = true;
        return;
    }
    b.effects.outline_color = try computed.colourOf(b, s, m);
    b.effects.outline_color_auto = false;
}

pub fn outlineWidth(b: *Builder, s: Source) Error!void {
    b.effects.outline_width = try computed.borderWidth(b, s);
}

/// `outline-offset`: a length, or `inset` - the outline inside the
/// border by its width.
pub fn outlineOffset(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.effects.outline_offset = 0;
        b.effects.outline_offset_inset = true;
        return;
    }
    const env = b.environment();
    b.effects.outline_offset = @floatCast(try computed.pixels(b, s, m, &env));
    b.effects.outline_offset_inset = false;
}

/// `border-image-slice`: one to four numbers or percentages, as the
/// sides take them, and `fill`.
pub fn borderImageSlice(b: *Builder, s: Source) Error!void {
    var list: [4]css.NumberPercentage = undefined;
    var n: usize = 0;
    var fill = false;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            fill = true;
            continue;
        }
        if (n == 4) continue;
        list[n] = if (m.node.basic == .percentage)
            .{ .value = @floatCast(if (m.is_calc) try computed.percentOf(b, s, m) else computed.token(s, m).number), .percent = true }
        else
            .{ .value = @floatCast(try computed.numberOf(b, s, m)) };
        n += 1;
    }
    if (n == 0) return;
    b.effects.border_image.slice = sides(css.NumberPercentage, list[0..n]);
    b.effects.border_image.fill = fill;
}

/// Whether a value is a number: one the grammar took as a number, or a
/// 0 without a unit (a length too, but a number first in
/// `border-image-width` and `-outset`).
fn isNumber(s: Source, m: Match) bool {
    if (m.node.basic == .number) return true;
    return !m.is_calc and computed.token(s, m).kind == .number;
}

/// One to four values as the four sides: top, right, bottom, left.
fn sides(comptime T: type, list: []const T) [4]T {
    return switch (list.len) {
        1 => .{ list[0], list[0], list[0], list[0] },
        2 => .{ list[0], list[1], list[0], list[1] },
        3 => .{ list[0], list[1], list[2], list[1] },
        else => .{ list[0], list[1], list[2], list[3] },
    };
}

pub fn borderImageWidth(b: *Builder, s: Source) Error!void {
    var list: [4]css.BorderImageWidth = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or n == 4) continue;
        if (m.node.kind == .keyword) {
            list[n] = .{ .kind = .auto };
        } else if (isNumber(s, m)) {
            list[n] = .{ .kind = .number, .number = @floatCast(try computed.numberOf(b, s, m)) };
        } else list[n] = .{ .kind = .length_percentage, .value = try computed.lengthPercentage(b, s, m) };
        n += 1;
    }
    if (n > 0) b.effects.border_image.width = sides(css.BorderImageWidth, list[0..n]);
}

pub fn borderImageOutset(b: *Builder, s: Source) Error!void {
    var list: [4]css.NumberLength = undefined;
    var n: usize = 0;
    const env = b.environment();
    for (s.matches) |m| {
        if (m.role != .leaf or n == 4) continue;
        list[n] = if (isNumber(s, m))
            .{ .value = @floatCast(try computed.numberOf(b, s, m)) }
        else
            .{ .value = @floatCast(@max(try computed.pixels(b, s, m, &env), 0)), .length = true };
        n += 1;
    }
    if (n > 0) b.effects.border_image.outset = sides(css.NumberLength, list[0..n]);
}

pub fn borderImageRepeat(b: *Builder, s: Source) Error!void {
    var list: [2]css.BorderImageRepeat = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword or n == 2) continue;
        list[n] = computed.enumOf(css.BorderImageRepeat, m.node.text) orelse .stretch;
        n += 1;
    }
    if (n == 0) return;
    b.effects.border_image.repeat = .{ list[0], if (n == 2) list[1] else list[0] };
}

// --- pictures in their boxes -----------------------------------------------------------

/// `object-fit`: one of its words, `contain scale-down` the same as
/// `scale-down`, `cover scale-down` cover but never larger.
pub fn objectFit(b: *Builder, s: Source) Error!void {
    var fit: css.ObjectFit = .fill;
    var down = false;
    for (s.matches) |m| {
        if (m.role != .leaf or m.node.kind != .keyword) continue;
        const word = computed.enumOf(css.ObjectFit, m.node.text) orelse continue;
        if (word == .scale_down) down = true else fit = word;
    }
    b.effects.object_fit = if (!down) fit else if (fit == .cover) .cover_scale_down else .scale_down;
}

pub fn objectPosition(b: *Builder, s: Source) Error!void {
    var r = computed.ShapeReader{ .b = b, .s = s, .items = s.matches };
    const at = try r.position();
    b.effects.object_position = .{ .x = at[0], .y = at[1] };
}

pub fn imageOrientation(b: *Builder, s: Source) Error!void {
    const word = computed.firstKeyword(s) orelse return;
    b.effects.image_orientation_none = eql(word, "none");
}

pub fn backdropFilter(b: *Builder, s: Source) Error!void {
    var list: [32]css.Filter = undefined;
    const n = try computed.filtersOf(b, s, &list);
    b.effects.backdrop_filter_count = @intCast(n);
    b.effects.backdrop_filters = if (n == 0) null else try keepSlice(b, css.Filter, list[0..n]);
}

// --- clips and masks ----------------------------------------------------------------

fn geometryBox(word: []const u8) ?css.GeometryBox {
    return computed.enumOf(css.GeometryBox, word);
}

/// `clip-path`: an address, or a basic shape and its box, or the box
/// alone; the address in the box group too.
pub fn clipPath(b: *Builder, s: Source) Error!void {
    var clip = css.ClipPath{};
    b.box.clip_path = null;
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (m.role == .function) {
            clip.shape = try computed.shapeFunction(b, s, m, s.matches[i + 1 ..][0..m.inner]);
            clip.kind = .shape;
            i += m.inner;
            continue;
        }
        if (m.role != .leaf) continue;
        if (m.node.kind == .basic and m.node.basic == .url) {
            clip.kind = .url;
            clip.url = try keep(b, grammar.urlText(s.values, m.start));
            b.box.clip_path = clip.url;
        } else if (m.node.kind == .keyword) {
            if (geometryBox(m.node.text)) |box| {
                clip.box = box;
                clip.box_given = true;
                if (clip.kind == .none) clip.kind = .box;
            }
        }
    }
    b.effects.clip_path = clip;
}

/// `border-shape` (since 1.43): one or two basic shapes, each on the box
/// written after it; `half-border-box`, the box one shape is on where
/// none is written, read as none written (Chrome 159 writes it back so),
/// and of two shapes taken as none written too - `ClipPath.box` has no
/// word for it.
pub fn borderShape(b: *Builder, s: Source) Error!void {
    var shape = css.BorderShape{};
    // `half-border-box` written after a shape: not a geometry box, kept
    // as no box given.
    var half = [2]bool{ false, false };
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (m.role == .function) {
            if (shape.count == 2) break;
            shape.shapes[shape.count] = .{ .kind = .shape, .shape = try computed.shapeFunction(b, s, m, s.matches[i + 1 ..][0..m.inner]) };
            shape.count += 1;
            i += m.inner;
            continue;
        }
        if (m.role != .leaf or m.node.kind != .keyword or shape.count == 0) continue;
        if (geometryBox(m.node.text)) |box| {
            shape.shapes[shape.count - 1].box = box;
            shape.shapes[shape.count - 1].box_given = true;
        } else if (std.ascii.eqlIgnoreCase(m.node.text, "half-border-box")) half[shape.count - 1] = true;
    }
    // Two shapes the same on the same box: one, as Chrome 159 computes
    // them (Blink's `HasSeparateInnerShape`).
    if (shape.count == 2) {
        const one = shape.shapes[0];
        const two = shape.shapes[1];
        const boxes_same = if (half[0] or half[1])
            half[0] and half[1]
        else
            (if (one.box_given) one.box else .border_box) == (if (two.box_given) two.box else .padding_box);
        if (boxes_same and sameShape(one.shape, two.shape)) {
            shape.count = 1;
            shape.shapes[1] = .{};
        }
    }
    b.effects.border_shape = shape;
}

/// Whether two basic shapes are the same, their paths' data compared.
fn sameShape(a: css.ShapeOutside, z: css.ShapeOutside) bool {
    var x = a;
    var y = z;
    if (a.path != null and z.path != null) {
        if (!std.mem.eql(u8, std.mem.span(a.path.?), std.mem.span(z.path.?))) return false;
        x.path = null;
        y.path = null;
    }
    if (a.points != null and z.points != null and a.point_count == z.point_count) {
        const n = 2 * a.point_count;
        if (!std.mem.eql(u8, std.mem.sliceAsBytes(a.points.?[0..n]), std.mem.sliceAsBytes(z.points.?[0..n]))) return false;
        x.points = null;
        y.points = null;
    }
    // `shape()`'s commands, kept apart, not compared: two are not one.
    return std.meta.eql(x, y);
}

fn geometryBoxes(s: Source, list: *[most_layers]css.GeometryBox) usize {
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var box: css.GeometryBox = .border_box;
        for (item) |m| if (m.role == .leaf and m.node.kind == .keyword) {
            if (geometryBox(m.node.text)) |g| box = g;
        };
        list[n] = box;
        n += 1;
    }
    return n;
}

pub fn maskClips(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.GeometryBox = undefined;
    const n = geometryBoxes(s, &list);
    b.effects.mask_clip_count = @intCast(n);
    b.effects.mask_clips = if (n == 0) null else try keepSlice(b, css.GeometryBox, list[0..n]);
}

pub fn maskOrigins(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.GeometryBox = undefined;
    const n = geometryBoxes(s, &list);
    b.effects.mask_origin_count = @intCast(n);
    b.effects.mask_origins = if (n == 0) null else try keepSlice(b, css.GeometryBox, list[0..n]);
}

pub fn maskPositions(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.LengthPair = undefined;
    var n: usize = 0;
    var items = computed.Items{ .matches = s.matches };
    while (items.next()) |item| {
        if (n == list.len) break;
        var at: [2]css.LengthPercentage = .{ .{ .kind = .percentage }, .{ .kind = .percentage } };
        const initial = for (item) |m| {
            if (m.role == .leaf and m.node == &grammar.initial_item) break true;
        } else false;
        if (!initial) {
            var r = computed.ShapeReader{ .b = b, .s = s, .items = item };
            at = try r.position();
        }
        list[n] = .{ .x = at[0], .y = at[1] };
        n += 1;
    }
    b.effects.mask_position_count = @intCast(n);
    b.effects.mask_positions = if (n == 0) null else try keepSlice(b, css.LengthPair, list[0..n]);
}

pub fn maskSizes(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.BackgroundSize = undefined;
    const n = try computed.sizesOf(b, s, &list);
    b.effects.mask_size_count = @intCast(n);
    b.effects.mask_sizes = if (n == 0) null else try keepSlice(b, css.BackgroundSize, list[0..n]);
}

pub fn maskRepeats(b: *Builder, s: Source) Error!void {
    var list: [most_layers]css.BackgroundRepeat = undefined;
    const n = computed.repeatsOf(s, &list);
    b.effects.mask_repeat_count = @intCast(n);
    b.effects.mask_repeats = if (n == 0) null else try keepSlice(b, css.BackgroundRepeat, list[0..n]);
}

// --- the single transforms and motion paths ---------------------------------------------

pub fn translate(b: *Builder, s: Source) Error!void {
    var t = css.Translate{ .none = false };
    var n: usize = 0;
    const env = b.environment();
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            b.effects.translate = .{};
            return;
        }
        switch (n) {
            0 => t.x = try computed.lengthPercentage(b, s, m),
            1 => t.y = try computed.lengthPercentage(b, s, m),
            else => t.z = @floatCast(try computed.pixels(b, s, m, &env)),
        }
        n += 1;
    }
    b.effects.translate = t;
}

pub fn rotate(b: *Builder, s: Source) Error!void {
    var r = css.Rotate{ .none = false };
    var numbers: [3]f32 = undefined;
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            const word = m.node.text;
            if (eql(word, "none")) {
                b.effects.rotate = .{};
                return;
            }
            r.axis = if (eql(word, "x")) .{ 1, 0, 0 } else if (eql(word, "y")) .{ 0, 1, 0 } else .{ 0, 0, 1 };
            continue;
        }
        if (m.node.basic == .angle) {
            r.angle = @floatCast(try computed.angleOf(b, s, m));
        } else if (n < 3) {
            numbers[n] = @floatCast(try computed.numberOf(b, s, m));
            n += 1;
        }
    }
    if (n == 3) r.axis = numbers;
    b.effects.rotate = r;
}

pub fn scale(b: *Builder, s: Source) Error!void {
    var sc = css.Scale{ .none = false };
    var n: usize = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            b.effects.scale = .{};
            return;
        }
        if (n == 3) continue;
        sc.factors[n] = @floatCast(try computed.factorOf(b, s, m));
        n += 1;
    }
    if (n == 1) sc.factors[1] = sc.factors[0];
    b.effects.scale = sc;
}

/// `perspective` (row 16): none, or the eye's distance in pixels - as
/// it is given, never below 0; the layout uses one under a pixel as one.
pub fn perspective(b: *Builder, s: Source) Error!void {
    const m = computed.firstLeaf(s) orelse return;
    if (m.node.kind == .keyword) {
        b.effects.perspective = .{};
        return;
    }
    const env = b.environment();
    b.effects.perspective = .{ .none = false, .length = @floatCast(@max(0, try computed.pixels(b, s, m, &env))) };
}

/// `clip` (1.42): `auto`, or `rect()`'s four edges - top, right,
/// bottom, left -, each a length in pixels or `auto`.
pub fn clipRect(b: *Builder, s: Source) Error!void {
    var r = css.ClipRect{};
    var function = false;
    var n: usize = 0;
    const env = b.environment();
    for (s.matches) |m| {
        if (m.role == .function) function = true;
        if (m.role != .leaf or !function or n == 4) continue;
        if (m.node.kind == .keyword) {
            r.edge_auto[n] = true;
        } else r.edges[n] = @floatCast(try computed.pixels(b, s, m, &env));
        n += 1;
    }
    r.auto = n != 4;
    if (r.auto) r = .{};
    b.effects.clip = r;
}

/// `perspective-origin`: a position, as `object-position`'s.
pub fn perspectiveOrigin(b: *Builder, s: Source) Error!void {
    var r = computed.ShapeReader{ .b = b, .s = s, .items = s.matches };
    const at = try r.position();
    b.effects.perspective_origin = .{ .x = at[0], .y = at[1] };
}

/// `offset-path`: a ray, an address, a basic shape, and a box.
pub fn offsetPath(b: *Builder, s: Source) Error!void {
    var path = css.OffsetPath{};
    var i: usize = 0;
    while (i < s.matches.len) : (i += 1) {
        const m = s.matches[i];
        if (m.role == .function) {
            const inner = s.matches[i + 1 ..][0..m.inner];
            if (eql(m.node.text, "ray")) {
                path.kind = .ray;
                var k: usize = 0;
                while (k < inner.len) : (k += 1) {
                    const leaf = inner[k];
                    if (leaf.role != .leaf) continue;
                    if (leaf.node.kind != .keyword) {
                        path.ray_angle = @floatCast(try computed.angleOf(b, s, leaf));
                        continue;
                    }
                    const word = leaf.node.text;
                    if (eql(word, "contain")) {
                        path.ray_contain = true;
                    } else if (eql(word, "at")) {
                        // The position is the rest of the part `at` is in.
                        var stop = inner.len;
                        var p = k;
                        while (p > 0) {
                            p -= 1;
                            if (inner[p].role == .part and p + inner[p].inner >= k) {
                                stop = p + 1 + inner[p].inner;
                                break;
                            }
                        }
                        var r = computed.ShapeReader{ .b = b, .s = s, .items = inner[k + 1 .. stop] };
                        path.ray_at = try r.position();
                        path.ray_at_given = true;
                        k += r.at;
                    } else if (computed.enumOf(css.RaySize, word)) |size| path.ray_size = size;
                }
            } else {
                path.kind = .shape;
                path.shape = try computed.shapeFunction(b, s, m, inner);
            }
            i += m.inner;
            continue;
        }
        if (m.role != .leaf) continue;
        if (m.node.kind == .basic and m.node.basic == .url) {
            path.kind = .url;
            path.url = try keep(b, grammar.urlText(s.values, m.start));
        } else if (m.node.kind == .keyword) {
            if (geometryBox(m.node.text)) |box| {
                path.box = box;
                path.box_given = true;
                if (path.kind == .none) path.kind = .box;
            }
        }
    }
    b.effects.offset_path = path;
}

pub fn offsetDistance(b: *Builder, s: Source) Error!void {
    b.effects.offset_distance = try computed.lengthPercentage(b, s, s.matches[0]);
}

fn offsetPlace(b: *Builder, s: Source) Error!css.OffsetPlace {
    const m = s.matches[0];
    if (s.matches.len == 1 and m.role == .leaf and m.node.kind == .keyword) {
        if (eql(m.node.text, "normal")) return .{ .kind = .normal };
        if (eql(m.node.text, "auto")) return .{ .kind = .auto };
    }
    var r = computed.ShapeReader{ .b = b, .s = s, .items = s.matches };
    const at = try r.position();
    return .{ .kind = .position, .x = at[0], .y = at[1] };
}

pub fn offsetPosition(b: *Builder, s: Source) Error!void {
    b.effects.offset_position = try offsetPlace(b, s);
}

pub fn offsetAnchor(b: *Builder, s: Source) Error!void {
    b.effects.offset_anchor = try offsetPlace(b, s);
}

/// `offset-rotate`: `reverse` is `auto` and half a turn more.
pub fn offsetRotate(b: *Builder, s: Source) Error!void {
    var auto = false;
    var angle: f64 = 0;
    for (s.matches) |m| {
        if (m.role != .leaf) continue;
        if (m.node.kind == .keyword) {
            auto = true;
            if (eql(m.node.text, "reverse")) angle += 180;
            continue;
        }
        angle += try computed.angleOf(b, s, m);
    }
    b.effects.offset_rotate_auto = auto;
    b.effects.offset_rotate = @floatCast(angle);
}

// --- stroked text -----------------------------------------------------------------------

pub fn textStrokeWidth(b: *Builder, s: Source) Error!void {
    const m = s.matches[0];
    if (m.node.kind == .keyword) {
        b.effects.text_stroke_width = if (eql(m.node.text, "thin")) 1 else if (eql(m.node.text, "thick")) 5 else 3;
        return;
    }
    const env = b.environment();
    b.effects.text_stroke_width = @floatCast(@max(try computed.pixels(b, s, m, &env), 0));
}
