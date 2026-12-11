// SPDX-License-Identifier: MIT
//! Host tests of WebVTT cues' styles (1.31): a cue's root by `::cue`
//! (`stylePseudo` and `styleOver` with `css.Pseudo.cue`), its nodes by
//! `::cue()` (`styleCue`), `:past` and `:future`, and what a cue takes
//! of the declarations, as Chrome applies them.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const green: u32 = 0xFF008000;
const blue: u32 = 0xFF0000FF;
const purple: u32 = 0xFF800080;
const black: u32 = 0xFF000000;
const white: u32 = 0xFFFFFFFF;

/// A cascade of one author sheet, and a `<body>` with a `<video>` in it
/// entered.
const Page = struct {
    cascade: *Cascade,
    sheet: *sheet_module.Sheet,
    body: *const css.Style,
    video: *const css.Style,

    fn init(text: []const u8, video_name: [:0]const u8) !Page {
        const cascade = try Cascade.init(test_memory, .{});
        errdefer cascade.deinit();
        const sheet = try sheet_module.parse(test_memory, text, .{ .origin = .author });
        errdefer sheet_module.dispose(sheet);
        try cascade.addSheet(sheet);
        const body = css.Element{ .name = "body", .flags = .{ .root = true } };
        const body_style = (try cascade.enter(&body)).?;
        const classes = [_][*:0]const u8{"film"};
        const video = css.Element{ .name = video_name, .id = "v", .classes = &classes, .class_count = 1 };
        const video_style = (try cascade.enter(&video)).?;
        return .{ .cascade = cascade, .sheet = sheet, .body = body_style, .video = video_style };
    }

    fn deinit(page: *Page) void {
        page.cascade.leave();
        page.cascade.leave();
        page.cascade.deinit();
        sheet_module.dispose(page.sheet);
    }

    /// A node of a cue as html.library hands it: in no namespace, its
    /// names matched as written.
    fn node(page: *Page, name: [*:0]const u8, classes: []const [*:0]const u8, attributes: []const css.Attribute, state: css.ElementState, parent: *const css.Style) !*const css.Style {
        const e = css.Element{
            .name = name,
            .namespace = "",
            .id = "c1",
            .classes = classes.ptr,
            .class_count = @intCast(classes.len),
            .attributes = attributes.ptr,
            .attribute_count = @intCast(attributes.len),
            .state = state,
            .flags = .{ .not_html = true },
        };
        return (try page.cascade.styleCue(&e, parent)).?;
    }
};

test "a cue's root: ::cue rules of the element, cut to what a cue takes" {
    var page = try Page.init(
        \\body { font-size: 20px }
        \\video::cue { color: rgb(0 128 0); background-color: black; padding-top: 7px; letter-spacing: 3px; font-variant: small-caps; opacity: 0.5 }
        \\audio::cue { color: blue }
        \\div::cue { color: blue }
        \\::cue(b) { color: blue }
    , "video");
    defer page.deinit();
    const root = (try page.cascade.stylePseudo(.cue)).?;
    try testing.expectEqual(green, root.text.color.argb);
    try testing.expectEqual(black, root.background.color.argb);
    try testing.expectEqual(@as(f32, 0.5), root.box.opacity);
    // Passed over: what Chrome does not apply to a cue.
    try testing.expectEqual(@as(f32, 0), root.edges.padding[0].px);
    try testing.expect(root.text.letter_spacing.normal);
    try testing.expectEqual(css.VariantCaps.normal, root.font.variant_caps);
    // Over another parent: what it inherits comes from there.
    const over = (try page.cascade.styleOver(.cue, 0, page.body)).?;
    try testing.expectEqual(green, over.text.color.argb);
    try testing.expectEqual(@as(f32, 20), over.font.size);
}

test "a cue's nodes: ::cue() of the element, matched against the node alone" {
    var page = try Page.init(
        \\::cue { color: white; font-size: 9px }
        \\::cue(b) { color: rgb(0 128 0); margin-left: 5px }
        \\#v::cue(.loud) { font-weight: 700 }
        \\audio::cue(.loud) { font-style: italic }
        \\::cue(v[voice="Esme"]) { color: blue }
        \\::cue(:past) { opacity: 0.25 }
        \\::cue(:future) { color: purple }
        \\::cue(#c1) { text-decoration-line: underline }
        \\::cue(:root) { background-color: blue }
        \\::cue(B) { background-color: blue }
    , "video");
    defer page.deinit();
    const root = (try page.cascade.styleOver(.cue, 0, page.video)).?;
    try testing.expectEqual(white, root.text.color.argb);
    // `::cue(#c1)` reaches the nodes, not the root.
    try testing.expect(!root.box.text_decoration_line.underline);

    const no_classes = [_][*:0]const u8{};
    const loud = [_][*:0]const u8{"loud"};
    const b = try page.node("b", &no_classes, &.{}, .{}, root);
    try testing.expectEqual(green, b.text.color.argb);
    try testing.expectEqual(@as(f32, 9), b.font.size);
    try testing.expectEqual(@as(f32, 0), b.edges.margin[3].value.px);
    try testing.expect(b.box.text_decoration_line.underline);
    // Neither `:root` nor a name in another case.
    try testing.expectEqual(@as(u32, 0), b.background.color.alpha);

    const c = try page.node("c", &loud, &.{}, .{}, b);
    try testing.expectEqual(@as(f32, 700), c.font.weight);
    try testing.expectEqual(css.FontStyleKind.normal, c.font.style.kind);
    // Inherited from the node it is in.
    try testing.expectEqual(green, c.text.color.argb);

    const esme = [_]css.Attribute{.{ .name = "voice", .value = "Esme" }};
    const v = try page.node("v", &no_classes, &esme, .{}, root);
    try testing.expectEqual(blue, v.text.color.argb);

    const past = try page.node("i", &no_classes, &.{}, .{ .past = true }, root);
    try testing.expectEqual(@as(f32, 0.25), past.box.opacity);
    const future = try page.node("i", &no_classes, &.{}, .{ .future = true }, root);
    try testing.expectEqual(purple, future.text.color.argb);
    try testing.expectEqual(@as(f32, 1), future.box.opacity);

    // The element's own pseudo-elements are still there after.
    const again = (try page.cascade.stylePseudo(.cue)).?;
    try testing.expectEqual(white, again.text.color.argb);
}

test "a cue's nodes: rules of another element pass over them" {
    var page = try Page.init(
        \\audio::cue(b) { color: blue }
        \\video b { color: blue }
        \\b { color: blue }
    , "video");
    defer page.deinit();
    const root = (try page.cascade.styleOver(.cue, 0, page.video)).?;
    const b = try page.node("b", &.{}, &.{}, .{}, root);
    try testing.expectEqual(root.text.color.argb, b.text.color.argb);
}

test "::cue and ::cue() read and matched as Blink: :past and :future outside a cue match nothing" {
    var page = try Page.init(
        \\video:past, video:future { color: blue }
        \\:past { color: blue }
    , "video");
    defer page.deinit();
    try testing.expect(page.video.text.color.argb != blue);
}
