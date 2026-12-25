// SPDX-License-Identifier: MIT
//! Round r36's legacy row (css.library 1.44): Chrome 159's `-webkit-`
//! names, functions and pseudo-elements, the values it rejects, and the
//! approved fields - `background-clip: border-area text`,
//! `half-border-box` of two border shapes, `-webkit-text-security`,
//! `-webkit-box-reflect` and the margin quirk's `__qem` - read, written
//! back and computed as Chrome 159 does.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const computed_text = @import("computed_text.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
;

/// `text` read as `name`'s value and written back as a specified value
/// - each longhand's for a shorthand, by `; ` -; null where it is not
/// read.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse return testing.expect(!read);
    try testing.expect(read);
    var buffer: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i != 0) try writer.writeAll("; ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    try testing.expectEqualStrings(want, writer.buffered());
}

fn enter(cascade: *Cascade, class: [*:0]const u8) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1 };
    return (try cascade.enter(&e)).?;
}

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

test "background-clip: border-area text read and written back as Chrome 159 (1.44)" {
    try expectSpecified("background-clip", "border-area text", "border-area text");
    try expectSpecified("background-clip", "text border-area", "border-area text");
    try expectSpecified("background-clip", "border-area text, content-box", "border-area text, content-box");
    try expectSpecified("background-clip", "text, border-area text", "text, border-area text");
    try expectSpecified("background-clip", "border-area border-area", null);
    try expectSpecified("background-clip", "text text", null);
    try expectSpecified("background-clip", "border-area text border-area", null);
    try expectSpecified("background-clip", "border-area padding-box", null);
}

test "border-area text and text through the background shorthand as Chrome 159 (1.44)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { background-clip: text border-area }
        \\.b { background: border-area text }
        \\.c { background: text }
        \\.d { background: content-box text border-area }
        \\.e { background: text content-box }
        \\.f { border-shape: circle(50%) half-border-box circle(10px) half-border-box }
        \\.g { border-shape: circle(50%) half-border-box circle(50%) half-border-box }
        \\.h { border-shape: circle(50%) circle(10px) half-border-box }
        \\.i { background: border-area content-box text }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    {
        const st = try enter(cascade, "a");
        defer cascade.leave();
        try testing.expectEqual(css.BackgroundClip.border_area_text, st.effects.background_clips.?[0]);
        try testing.expectEqual(css.VisualBox.border_box, st.background.clips.?[0]);
        try expectComputed(st, "background-clip", "border-area text");
    }
    {
        const st = try enter(cascade, "b");
        defer cascade.leave();
        try testing.expectEqual(css.BackgroundClip.border_area_text, st.effects.background_clips.?[0]);
        try expectComputed(st, "background-clip", "border-area text");
        try expectComputed(st, "background-origin", "border-box");
    }
    {
        const st = try enter(cascade, "c");
        defer cascade.leave();
        try expectComputed(st, "background-clip", "text");
        try expectComputed(st, "background-origin", "padding-box");
    }
    {
        const st = try enter(cascade, "d");
        defer cascade.leave();
        try expectComputed(st, "background-clip", "border-area text");
        try expectComputed(st, "background-origin", "content-box");
    }
    {
        const st = try enter(cascade, "e");
        defer cascade.leave();
        try expectComputed(st, "background-clip", "text");
        try expectComputed(st, "background-origin", "content-box");
    }
    {
        const st = try enter(cascade, "f");
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 2), st.effects.border_shape.count);
        try testing.expectEqual(css.GeometryBox.half_border_box, st.effects.border_shape.shapes[0].box);
        try testing.expect(st.effects.border_shape.shapes[0].box_given);
        try testing.expectEqual(css.GeometryBox.half_border_box, st.effects.border_shape.shapes[1].box);
        try expectComputed(st, "border-shape", "circle(50%) half-border-box circle(10px) half-border-box");
    }
    {
        const st = try enter(cascade, "g");
        defer cascade.leave();
        try testing.expectEqual(@as(u8, 1), st.effects.border_shape.count);
        try testing.expect(!st.effects.border_shape.shapes[0].box_given);
    }
    {
        const st = try enter(cascade, "h");
        defer cascade.leave();
        try testing.expect(!st.effects.border_shape.shapes[0].box_given);
        try testing.expectEqual(css.GeometryBox.half_border_box, st.effects.border_shape.shapes[1].box);
        try expectComputed(st, "border-shape", "circle(50%) circle(10px) half-border-box");
    }
    {
        // Not read: the clip and the origin apart.
        const st = try enter(cascade, "i");
        defer cascade.leave();
        try testing.expectEqual(@as(u32, 0), st.effects.background_clip_count);
    }
}

test "the approved values at the ends of their enums (1.44)" {
    try testing.expectEqual(@as(u8, 5), @intFromEnum(css.BackgroundClip.border_area_text));
    try testing.expectEqual(@as(u8, 8), @intFromEnum(css.GeometryBox.half_border_box));
}

test "-webkit-box-reflect and -webkit-text-security read as Chrome 159 reads them (1.44)" {
    try expectSpecified("-webkit-box-reflect", "below", "below");
    try expectSpecified("-webkit-box-reflect", "above 10px", "above 10px");
    try expectSpecified("-webkit-box-reflect", "right calc(1px + 10%)", "right calc(10% + 1px)");
    try expectSpecified("-webkit-box-reflect", "below 10px none", "below 10px none");
    try expectSpecified("-webkit-box-reflect", "none", null);
    try expectSpecified("-webkit-box-reflect", "below linear-gradient(red, blue)", null);
    try expectSpecified("-webkit-box-reflect", "10px below", null);
    try expectSpecified("-webkit-box-reflect", "below none", null);
    try expectSpecified("-webkit-box-reflect", "below auto", null);
    try expectSpecified("-webkit-box-reflect", "below url(a.png) 30 30% 10", null);
    try expectSpecified("-webkit-box-reflect", "below 10px url(a) / 4px", null);
    try expectSpecified("-webkit-box-reflect", "none below", null);
    try expectSpecified("-webkit-box-reflect", "below linear-gradient(red,blue) 10px", null);
    try expectSpecified("-webkit-text-security", "DISC", "disc");
    try expectSpecified("-webkit-text-security", "square", "square");
    try expectSpecified("-webkit-text-security", "auto", null);
}

test "-webkit-box-reflect and -webkit-text-security computed as Chrome 159 computes them (1.44)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { -webkit-box-reflect: below; -webkit-text-security: circle }
        \\.b { -webkit-box-reflect: above 1em }
        \\.c { -webkit-box-reflect: below 10px linear-gradient(red, blue) }
        \\.d { -webkit-box-reflect: left 5px linear-gradient(red, blue) 30 fill / 10px / 2px round }
        \\.e { -webkit-box-reflect: right 10% linear-gradient(red, blue) stretch repeat }
        \\.f { -webkit-box-reflect: below 10px linear-gradient(red, blue) 10% / / 2px }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    const r = (try cascade.enter(&root)).?;
    defer cascade.leave();
    try expectComputed(r, "-webkit-box-reflect", "none");
    try expectComputed(r, "-webkit-text-security", "none");
    {
        const st = try enter(cascade, "a");
        defer cascade.leave();
        try expectComputed(st, "-webkit-box-reflect", "below 0px none");
        try testing.expectEqual(css.TextSecurity.circle, st.text.text_security);
        // Inherited, the reflection not.
        const child = css.Element{ .name = "div" };
        const inner = (try cascade.enter(&child)).?;
        defer cascade.leave();
        try expectComputed(inner, "-webkit-text-security", "circle");
        try expectComputed(inner, "-webkit-box-reflect", "none");
    }
    {
        const st = try enter(cascade, "b");
        defer cascade.leave();
        try expectComputed(st, "-webkit-box-reflect", "above 16px none");
    }
    {
        const st = try enter(cascade, "c");
        defer cascade.leave();
        try expectComputed(st, "-webkit-box-reflect", "below 10px linear-gradient(rgb(255, 0, 0), rgb(0, 0, 255)) 0 fill / auto / 0 stretch");
        try testing.expect(st.effects.box_reflect.mask.fill);
    }
    {
        const st = try enter(cascade, "d");
        defer cascade.leave();
        try expectComputed(st, "-webkit-box-reflect", "left 5px linear-gradient(rgb(255, 0, 0), rgb(0, 0, 255)) 30 fill / 10px / 2px round");
    }
    {
        const st = try enter(cascade, "e");
        defer cascade.leave();
        try expectComputed(st, "-webkit-box-reflect", "right 10% linear-gradient(rgb(255, 0, 0), rgb(0, 0, 255)) 0 fill / auto / 0 stretch repeat");
        try testing.expectEqual(css.BorderImageRepeat.repeat, st.effects.box_reflect.mask.repeat[1]);
    }
}

test "the -webkit- names Chrome 159 reads, as its longhands (1.44)" {
    try expectSpecified("-webkit-background-size", "10px", "10px 10px");
    // Chrome 159 writes the first `10px` alone, computed `10px auto`.
    try expectSpecified("-webkit-background-size", "10px, 20%", "10px auto, 20% 20%");
    try expectSpecified("-webkit-background-clip", "padding", null);
    try expectSpecified("-webkit-background-clip", "border-area", null);
    try expectSpecified("-webkit-background-origin", "content, border", "content-box, border-box");
    try expectSpecified("-webkit-border-image", "url(a) 10 / 5px", "url(\"a\"); 10 fill; 5px; 0; stretch");
    try expectSpecified("-webkit-border-image", "url(a)", "url(\"a\"); 100%; 1; 0; stretch");
    try expectSpecified("-webkit-column-break-after", "always", "column");
    try expectSpecified("-webkit-column-break-after", "left", null);
    try expectSpecified("-webkit-column-break-inside", "avoid-column", null);
    try expectSpecified("-webkit-mask-composite", "add", null);
    try expectSpecified("-webkit-mask-composite", "xor, source-in", "exclude, intersect");
    try expectSpecified("-webkit-mask-clip", "no-clip", null);
    try expectSpecified("-webkit-mask-clip", "fill-box", null);
    try expectSpecified("-webkit-mask", "url(a) xor", null);
    try expectSpecified("-webkit-mask", "url(a) no-clip", null);
    try expectSpecified("-webkit-perspective", "1000", "1000px");
    try expectSpecified("-webkit-perspective", "-1", null);
    try expectSpecified("-webkit-transform", "perspective(25)", "perspective(25px)");
    try expectSpecified("-webkit-transform", "translate(1)", null);
    try expectSpecified("-webkit-transform", "perspective(-1)", null);
    try expectSpecified("transform", "perspective(25)", null);
    try expectSpecified("-webkit-margin-before", "1px", "1px");
    try expectSpecified("-webkit-line-break", "anywhere", null);
    try expectSpecified("-webkit-locale", "en", null);
    try expectSpecified("-webkit-font-smoothing", "grayscale", null);
    // Not a name Chrome 159 knows.
    try testing.expect(properties.lookup("-webkit-text-decoration-line") == null);
}

test "Blink's __qem: an em of a quirky margin in a user agent's sheet alone (1.44)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory,
        \\html, div { display: block }
        \\.a { margin-block: 1__qem; }
        \\.b { margin-block-start: 0.67__qem; margin-block-end: 0.67em; font-size: 20px }
        \\.c { margin-block: 1__qem; writing-mode: vertical-rl }
        \\.d { margin-block: 1__qem; }
    , .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.d { margin-top: 2em }
        \\.e { margin-top: 1__qem }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    {
        const st = try enter(cascade, "a");
        defer cascade.leave();
        try testing.expect(st.layout.margin_quirk.block_start and st.layout.margin_quirk.block_end);
        try testing.expectEqual(@as(f32, 16), st.edges.margin[0].value.px);
        try testing.expectEqual(@as(f32, 16), st.edges.margin[2].value.px);
    }
    {
        const st = try enter(cascade, "b");
        defer cascade.leave();
        try testing.expect(st.layout.margin_quirk.block_start and !st.layout.margin_quirk.block_end);
        try testing.expectApproxEqAbs(@as(f32, 13.4), st.edges.margin[0].value.px, 0.01);
    }
    {
        const st = try enter(cascade, "c");
        defer cascade.leave();
        try testing.expect(st.layout.margin_quirk.block_start and st.layout.margin_quirk.block_end);
        try testing.expectEqual(@as(f32, 16), st.edges.margin[1].value.px);
        try testing.expectEqual(@as(f32, 0), st.edges.margin[0].value.px);
    }
    {
        // The page's margin is no quirky one.
        const st = try enter(cascade, "d");
        defer cascade.leave();
        try testing.expect(!st.layout.margin_quirk.block_start and st.layout.margin_quirk.block_end);
        try testing.expectEqual(@as(f32, 32), st.edges.margin[0].value.px);
    }
    {
        // Not a unit in a page's sheet.
        const st = try enter(cascade, "e");
        defer cascade.leave();
        try testing.expect(!st.layout.margin_quirk.block_start);
        try testing.expectEqual(@as(f32, 0), st.edges.margin[0].value.px);
    }
}

test "the approved fields at the ends of their structs (1.44)" {
    try testing.expectEqual(std.mem.alignForward(usize, @offsetOf(css.Layout, "margin_quirk") + 1, @alignOf(css.Layout)), @sizeOf(css.Layout));
    try testing.expectEqual(@as(usize, 1), @sizeOf(css.MarginQuirk));
    try testing.expectEqual(@offsetOf(css.Text, "text_fit") + @sizeOf(css.TextFit), @offsetOf(css.Text, "text_security"));
    try testing.expectEqual(std.mem.alignForward(usize, @offsetOf(css.Effects, "border_shape") + @sizeOf(css.BorderShape), @alignOf(css.BoxReflect)), @offsetOf(css.Effects, "box_reflect"));
    try testing.expectEqual(css.TextSecurity.none, (css.Text{}).text_security);
    try testing.expect((css.Effects{}).box_reflect.direction == .none);
}

/// The first background picture's gradient of `class`.
fn gradientOf(cascade: *Cascade, class: [*:0]const u8) !css.Gradient {
    const st = try enter(cascade, class);
    defer cascade.leave();
    try testing.expect(st.effects.background_image_count >= 1);
    const image = st.effects.background_images.?[0];
    try testing.expectEqual(css.ImageKind.gradient, image.kind);
    return image.gradient.?.*;
}

fn expectStop(g: css.Gradient, index: usize, px: f32, percent: f32) !void {
    try testing.expect(index < g.stop_count);
    const stop = g.stops.?[index];
    try testing.expect(stop.given);
    try testing.expectApproxEqAbs(px, stop.position.px, 0.001);
    try testing.expectApproxEqAbs(percent, stop.position.percent, 0.001);
}

test "WebKit's gradients and -webkit-cross-fade() read as Chrome 159 reads them (1.44)" {
    const valid = [_][]const u8{
        "-webkit-linear-gradient(red, blue)",                                                 "-webkit-linear-gradient(left top, red, blue)",
        "-webkit-linear-gradient(45deg in oklab, red, blue)",                                 "-webkit-linear-gradient(red 10% 20%, blue)",
        "-webkit-repeating-linear-gradient(top, red, blue 20px)",                             "-webkit-radial-gradient(center, red, blue)",
        "-webkit-radial-gradient(10px 20px, circle, red, blue)",                              "-webkit-radial-gradient(contain, red, blue)",
        "-webkit-radial-gradient(10px 20px, 30px 40px, red, blue)",                           "-webkit-radial-gradient(circle closest-side, red, blue)",
        "-webkit-gradient(linear, 0 0, 0 100%, from(red), to(blue))",                         "-webkit-gradient(linear, 0 0, 0 100%)",
        "-webkit-gradient(radial, 50% 50%, 0, 50% 50%, 50, from(red), to(blue))",             "-webkit-gradient(linear, 50% top, 1.5 bottom, from(red))",
        "-webkit-cross-fade(url(\"a\"), url(\"b\"), 50%)",                                    "-webkit-cross-fade(none, url(\"b\"), 0.5)",
        "-webkit-cross-fade(-webkit-cross-fade(url(\"a\"), url(\"b\"), 10%), url(\"b\"), 1)",
    };
    for (valid) |v| try expectSpecified("background-image", v, v);
    const invalid = [_][]const u8{
        "-webkit-linear-gradient(to top, red, blue)",                 "-webkit-linear-gradient(red 10%, 30%, blue)",
        "-webkit-linear-gradient(center, red, blue)",                 "-webkit-radial-gradient(circle at center, red, blue)",
        "-webkit-radial-gradient(30px 40px, 10px, red, blue)",        "-webkit-radial-gradient(10px 20px 30px, red, blue)",
        "-webkit-radial-gradient(in oklab, red, blue)",               "-webkit-radial-gradient(left 10px top 20px, red, blue)",
        "-webkit-gradient(linear, 0px 0, 0 100%, from(red))",         "-webkit-gradient(radial, 1 2, 3%, 4 5, 6)",
        "-webkit-gradient(linear, top left, bottom left, from(red))", "-webkit-gradient(linear,0 0,0 100%,from(red),to(blue),)",
        "-webkit-gradient(conic, 0 0, 0 1, from(red))",               "-webkit-cross-fade(url(a), url(b))",
        "-webkit-cross-fade(red, url(b), 1)",
    };
    for (invalid) |v| try expectSpecified("background-image", v, null);
    try expectSpecified("list-style-image", "-webkit-linear-gradient(red, blue)", "-webkit-linear-gradient(red, blue)");
    try expectSpecified("mask-image", "-webkit-gradient(linear, 0 0, 0 100%, from(red))", "-webkit-gradient(linear, 0 0, 0 100%, from(red))");
}

test "WebKit's gradients drawn as Blink draws them (1.44)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { background-image: -webkit-linear-gradient(red, blue) }
        \\.b { background-image: -webkit-linear-gradient(left, red, blue) }
        \\.c { background-image: -webkit-linear-gradient(bottom right, red, blue) }
        \\.d { background-image: -webkit-linear-gradient(0deg, red, blue) }
        \\.e { background-image: -webkit-linear-gradient(30deg, red, blue) }
        \\.f { background-image: -webkit-radial-gradient(10px 20%, circle contain, red, blue) }
        \\.g { background-image: -webkit-radial-gradient(cover, red, blue) }
        \\.h { background-image: -webkit-radial-gradient(center, 10px 20%, red, blue) }
        \\.i { background-image: -webkit-gradient(linear, 0 0, 0 100%, to(blue), color-stop(0.25, lime), from(red)) }
        \\.j { background-image: -webkit-gradient(linear, 0 20, 0 10%, from(red), to(blue)) }
        \\.k { background-image: -webkit-gradient(linear, right top, left top, from(red), to(blue)) }
        \\.l { background-image: -webkit-gradient(linear, left top, right bottom, from(red), to(blue)) }
        \\.m { background-image: -webkit-gradient(radial, 50% 50%, 10, 50% 50%, 50, from(red), to(blue)) }
        \\.n { background-image: -webkit-gradient(radial, 50% 50%, 40, 50% 50%, 0, from(red), color-stop(25%, lime), to(blue)) }
        \\.o { background-image: -webkit-cross-fade(url(a), -webkit-linear-gradient(red, blue), 0.6) }
        \\.p { background-image: -webkit-cross-fade(url(a), -webkit-linear-gradient(red, blue), 40%) }
        \\.q { background-image: -webkit-cross-fade(none, url(b), 150%) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();

    var g = try gradientOf(cascade, "a");
    try testing.expectEqual(@as(f32, 180), g.angle);
    try testing.expectEqual(@as(u32, 2), g.stop_count);
    g = try gradientOf(cascade, "b");
    try testing.expectEqual(@as(f32, 90), g.angle);
    g = try gradientOf(cascade, "c");
    try testing.expectEqual(css.GradientCorner.top_left, g.corner);
    // An angle from the right against the clock.
    g = try gradientOf(cascade, "d");
    try testing.expectEqual(@as(f32, 90), g.angle);
    g = try gradientOf(cascade, "e");
    try testing.expectEqual(@as(f32, 60), g.angle);
    g = try gradientOf(cascade, "f");
    try testing.expect(g.circle);
    try testing.expectEqual(css.RadialExtent.closest_side, g.extent);
    try testing.expectEqual(@as(f32, 10), g.at[0].px);
    try testing.expectEqual(@as(f32, 20), g.at[1].percent);
    g = try gradientOf(cascade, "g");
    try testing.expect(!g.circle);
    try testing.expectEqual(css.RadialExtent.farthest_corner, g.extent);
    g = try gradientOf(cascade, "h");
    try testing.expectEqual(css.RadialExtent.size, g.extent);
    try testing.expectEqual(@as(f32, 10), g.size[0].px);
    try testing.expectEqual(@as(f32, 20), g.size[1].percent);
    // The old gradient's stops sorted, at fractions of the way.
    g = try gradientOf(cascade, "i");
    try testing.expectEqual(@as(f32, 180), g.angle);
    try testing.expectEqual(@as(u32, 3), g.stop_count);
    try expectStop(g, 0, 0, 0);
    try expectStop(g, 1, 0, 25);
    try expectStop(g, 2, 0, 100);
    try testing.expectEqual(@as(u32, 0xffff0000), g.stops.?[0].colour.argb);
    try testing.expectEqual(@as(u32, 0xff0000ff), g.stops.?[2].colour.argb);
    // Up from 20 pixels to a tenth of the box.
    g = try gradientOf(cascade, "j");
    try testing.expectEqual(@as(f32, 0), g.angle);
    try expectStop(g, 0, -20, 100);
    try expectStop(g, 1, 0, 90);
    g = try gradientOf(cascade, "k");
    try testing.expectEqual(@as(f32, 270), g.angle);
    try expectStop(g, 0, 0, 0);
    try expectStop(g, 1, 0, 100);
    g = try gradientOf(cascade, "l");
    try testing.expectEqual(css.GradientCorner.bottom_right, g.corner);
    g = try gradientOf(cascade, "m");
    try testing.expect(g.circle);
    try expectStop(g, 0, 10, 0);
    try expectStop(g, 1, 50, 0);
    // Shrinking outwards: the stops the other way round.
    g = try gradientOf(cascade, "n");
    try expectStop(g, 0, 0, 0);
    try expectStop(g, 1, 30, 0);
    try expectStop(g, 2, 40, 0);
    try testing.expectEqual(@as(u32, 0xff0000ff), g.stops.?[0].colour.argb);
    // -webkit-cross-fade(): both pictures and the amount (1.45).
    {
        const st = try enter(cascade, "o");
        defer cascade.leave();
        const cf = st.effects.background_images.?[0].crossFade().?;
        try testing.expectEqual(css.ImageKind.url, cf.from.kind);
        try testing.expectEqual(css.ImageKind.gradient, cf.to.kind);
        try testing.expectEqual(@as(f32, 180), cf.to.gradient.?.angle);
        try testing.expectApproxEqAbs(@as(f32, 0.6), cf.amount, 1e-6);
    }
    {
        const st = try enter(cascade, "p");
        defer cascade.leave();
        const cf = st.effects.background_images.?[0].crossFade().?;
        try testing.expectEqualStrings("a", std.mem.span(cf.from.url.?));
        try testing.expectApproxEqAbs(@as(f32, 0.4), cf.amount, 1e-6);
    }
    {
        // `none` a picture of nothing; the amount held at 1.
        const st = try enter(cascade, "q");
        defer cascade.leave();
        const cf = st.effects.background_images.?[0].crossFade().?;
        try testing.expectEqual(css.ImageKind.none, cf.from.kind);
        try testing.expectEqual(css.ImageKind.url, cf.to.kind);
        try testing.expectEqual(@as(f32, 1), cf.amount);
    }
}
