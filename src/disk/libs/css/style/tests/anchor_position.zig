// SPDX-License-Identifier: MIT
//! Host tests of CSS Anchor Positioning 1 (1.42), as Chrome 159 reads,
//! writes back and computes it: `anchor()` and `anchor-size()` in the
//! insets, sizes and margins, `anchor-name`, `position-anchor`,
//! `anchor-scope`, `position-area`, `position-visibility`,
//! `position-try-fallbacks`, `position-try-order` and `position-try`;
//! the anchor functions worked out with an anchor (`calcValueWith`), and
//! an element styled with an option of its fallbacks
//! (`stylePositionTry`): an `@position-try` rule's declarations, its
//! tactics' flips, an area.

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
const anchors = @import("../anchors.zig");
const computed_text = @import("computed_text.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, p { display: block }
    \\span { display: inline }
;

/// `text` read as `name`'s value and written back as a specified value;
/// null where Chrome 159 does not read it.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse {
        if (read) std.debug.print("read, which Chrome does not: {s}: {s}\n", .{ name, text });
        return testing.expect(!read);
    };
    if (!read) std.debug.print("not read: {s}: {s}\n", .{ name, text });
    try testing.expect(read);
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    for (out.items(), 0..) |declaration, i| {
        if (i > 0) try writer.writeAll(" | ");
        try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    }
    try testing.expectEqualStrings(want, writer.buffered());
}

fn expectComputed(style: *const css.Style, name: []const u8, expected: []const u8) !void {
    var buffer: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try testing.expectEqual(computed_text.Written.written, try computed_text.write(&writer, style, null, properties.lookup(name).?));
    try testing.expectEqualStrings(expected, writer.buffered());
}

fn enter(cascade: *Cascade, name: [*:0]const u8, class: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = name,
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

test "anchor() and anchor-size() read and written back as Chrome 159 does (1.42)" {
    try expectSpecified("top", "anchor(--a top)", "anchor(--a top)");
    try expectSpecified("top", "anchor(top --a)", "anchor(--a top)");
    try expectSpecified("left", "anchor(LEFT)", "anchor(left)");
    try expectSpecified("top", "anchor(--a top,0)", "anchor(--a top, 0px)");
    try expectSpecified("top", "anchor(--a top, calc(10px + 2em))", "anchor(--a top, calc(2em + 10px))");
    try expectSpecified("top", "anchor(--a 10%)", "anchor(--a 10%)");
    try expectSpecified("top", "anchor(--a calc(10%))", "anchor(--a calc(10%))");
    try expectSpecified("top", "calc(anchor(--a top) + 10px)", "calc(10px + anchor(--a top))");
    try expectSpecified("top", "calc(anchor(--a top) / 2)", "calc(0.5 * anchor(--a top))");
    try expectSpecified("top", "calc(anchor(--a top) * 2 + 10px)", "calc(10px + (2 * anchor(--a top)))");
    try expectSpecified("top", "anchor(--a top, anchor-size(width))", "anchor(--a top, anchor-size(width))");
    try expectSpecified("width", "anchor-size()", "anchor-size()");
    try expectSpecified("width", "anchor-size(width --a)", "anchor-size(--a width)");
    try expectSpecified("width", "anchor-size(10px)", "anchor-size(10px)");
    try expectSpecified("margin-left", "anchor-size(--a height)", "anchor-size(--a height)");
    try expectSpecified("inset", "anchor(--a top)", "anchor(--a top) | anchor(--a top) | anchor(--a top) | anchor(--a top)");
    // What Chrome 159 rejects.
    for ([_][2][]const u8{
        .{ "top", "anchor()" },                           .{ "top", "anchor(--a)" },                             .{ "top", "anchor(--a top,)" },
        .{ "top", "anchor(--a --b top)" },                .{ "top", "anchor(--a 10px)" },                        .{ "top", "anchor(--a calc(10% + 1px))" },
        .{ "top", "anchor(--a top, auto)" },              .{ "top", "calc(anchor(--a top) * anchor(--a top))" }, .{ "width", "anchor(--a top)" },
        .{ "padding-left", "anchor(--a top)" },           .{ "padding-left", "anchor-size(width)" },             .{ "font-size", "anchor-size(width)" },
        .{ "width", "anchor-size(width, anchor(left))" }, .{ "line-height", "anchor-size(width)" },              .{ "flex-basis", "anchor-size(width)" },
    }) |bad| try expectSpecified(bad[0], bad[1], null);
}

test "anchor-name, position-anchor, anchor-scope, position-visibility, position-try read and written back as Chrome 159 does (1.42)" {
    try expectSpecified("anchor-name", "--a, --b", "--a, --b");
    try expectSpecified("anchor-name", "none", "none");
    try expectSpecified("anchor-name", "all", null);
    try expectSpecified("anchor-name", "--a --b", null);
    try expectSpecified("position-anchor", "--a", "--a");
    try expectSpecified("position-anchor", "AUTO", "auto");
    try expectSpecified("position-anchor", "--a, --b", null);
    try expectSpecified("anchor-scope", "all", "all");
    try expectSpecified("anchor-scope", "--a, --b", "--a, --b");
    try expectSpecified("position-visibility", "anchors-visible", "anchor-visible");
    try expectSpecified("position-visibility", "no-overflow anchor-visible", "anchor-visible no-overflow");
    try expectSpecified("position-visibility", "always", "always");
    try expectSpecified("position-visibility", "always no-overflow", null);
    try expectSpecified("position-try-fallbacks", "flip-start --flop", "--flop flip-start");
    try expectSpecified("position-try-fallbacks", "flip-y flip-x", "flip-y flip-x");
    try expectSpecified("position-try-fallbacks", "--a, inline-end block-start, flip-block", "--a, block-start inline-end, flip-block");
    try expectSpecified("position-try-fallbacks", "--a --b", null);
    try expectSpecified("position-try-fallbacks", "flip-x flip-x", null);
    try expectSpecified("position-try-fallbacks", "none, --a", null);
    try expectSpecified("position-try-order", "most-width", "most-width");
    try expectSpecified("position-try", "most-height --a, flip-block", "most-height | --a, flip-block");
    try expectSpecified("position-try", "--a", "normal | --a");
    try expectSpecified("container-type", "anchored size", "size anchored");
}

test "position-area read and written back as Chrome 159 does (1.42)" {
    try expectSpecified("position-area", "top left", "left top");
    try expectSpecified("position-area", "top", "top");
    try expectSpecified("position-area", "top top", null);
    try expectSpecified("position-area", "span-all top", "top");
    try expectSpecified("position-area", "top center", "center top");
    try expectSpecified("position-area", "center left", "left center");
    try expectSpecified("position-area", "inline-end block-start", "block-start inline-end");
    try expectSpecified("position-area", "start start", "start");
    try expectSpecified("position-area", "start center", "start center");
    try expectSpecified("position-area", "span-all center", "span-all center");
    try expectSpecified("position-area", "self-x-end y-start", "self-x-end y-start");
    try expectSpecified("position-area", "left block-start", null);
    try expectSpecified("position-area", "start self-start", null);
    try expectSpecified("position-area", "block-start self-inline-end", null);
    try expectSpecified("position-area", "none top", null);
    try expectSpecified("position-area", "x-self-start", null);
}

test "anchor positioning computed as Chrome 159 computes it (1.42): the names, the area's start and end words, a box not positioned absolutely taking the fallbacks" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { anchor-name: --x, --y; anchor-scope: all; position-anchor: --x; position-area: inline-start block-end; position-visibility: no-overflow; container-type: inline-size anchored }
        \\.b { position-area: span-all start; position-try-order: most-block-size; top: anchor(--x top, 10px); width: anchor-size(--x width); margin-left: anchor-size(width) }
        \\.c { position: absolute; top: anchor(--x top, 10px); width: calc(anchor-size(--x width) + 5px); margin-left: anchor-size(height) }
        \\.d { top: anchor(--x top); left: anchor(--x left, 10%); max-width: anchor-size(width) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    _ = try enter(cascade, "html", null, true);
    defer cascade.leave();
    const a = try enter(cascade, "div", "a", false);
    try expectComputed(a, "anchor-name", "--x, --y");
    try expectComputed(a, "anchor-scope", "all");
    try expectComputed(a, "position-anchor", "--x");
    try expectComputed(a, "position-area", "end start");
    try expectComputed(a, "position-visibility", "no-overflow");
    try expectComputed(a, "container-type", "inline-size anchored");
    try expectComputed(a, "position-try-fallbacks", "none");
    cascade.leave();
    const b = try enter(cascade, "div", "b", false);
    try expectComputed(b, "anchor-name", "none");
    try expectComputed(b, "position-anchor", "normal");
    try expectComputed(b, "position-visibility", "anchor-visible");
    try expectComputed(b, "position-area", "inline-start");
    try expectComputed(b, "position-try-order", "most-block-size");
    try testing.expectEqual(@as(f32, 10), b.position.inset[0].value.px);
    try testing.expectEqual(css.SizeKind.auto, b.box.width.kind);
    try testing.expectEqual(@as(u8, 0), b.position.anchored);
    cascade.leave();
    const c = try enter(cascade, "div", "c", false);
    try testing.expectEqual(@as(u8, 1 | css.CSS_ANCHORED_SIZE | css.CSS_ANCHORED_MARGIN), c.position.anchored);
    cascade.leave();
    const d = try enter(cascade, "div", "d", false);
    try expectComputed(d, "top", "auto");
    try expectComputed(d, "left", "10%");
    try expectComputed(d, "max-width", "none");
    cascade.leave();
}

/// The anchor a query answers: 100px from the left, 50px down, 40 by 20.
const Anchor = struct {
    var asked: ?[*:0]const u8 = null;
    var answer: f32 = 0;

    fn function(_: ?*anyopaque, name: ?[*:0]const u8, ask: *const css.AnchorAsk) callconv(.c) ?*const f32 {
        asked = name;
        answer = switch (ask.kind) {
            .side => if (ask.vertical) 0 else 0,
            .size => if (ask.vertical) 20 else 40,
        };
        if (ask.kind == .side) answer = 100 + 40 * ask.percent / 100;
        return &answer;
    }

    fn none(_: ?*anyopaque, _: ?[*:0]const u8, _: *const css.AnchorAsk) callconv(.c) ?*const f32 {
        return null;
    }
};

test "anchor functions worked out with an anchor (CalcValueWith, 1.42): a side from the containing block's edge, the far insets from the other, a size, the fallback where no anchor answers" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\.c { position: absolute; left: anchor(--x right); right: anchor(--x left); width: calc(anchor-size(--x width) * 2); top: anchor(--x center, 7px); bottom: anchor(--x 25%) }
        \\.r { position: absolute; direction: rtl; left: anchor(--x start) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    _ = try enter(cascade, "html", null, true);
    defer cascade.leave();
    const c = try enter(cascade, "div", "c", false);
    defer cascade.leave();
    const memory = test_memory;
    var query = css.AnchorQuery{ .function = &Anchor.function, .axis = 0, .side = 3 };
    try testing.expectEqual(@as(f64, 140), anchors.calcValueWith(c.position.inset[3].value.expression.?, 300, &query, memory));
    try testing.expectEqualStrings("--x", std.mem.span(Anchor.asked.?));
    query.side = 1;
    // `right`: from the containing block's right edge, 300 across.
    try testing.expectEqual(@as(f64, 200), anchors.calcValueWith(c.position.inset[1].value.expression.?, 300, &query, memory));
    query.side = 4;
    try testing.expectEqual(@as(f64, 80), anchors.calcValueWith(c.box.width.value.expression.?, 300, &query, memory));
    // A side of the other axis: the fallback; none answering, NaN.
    query = .{ .function = &Anchor.function, .axis = 1, .side = 0 };
    try testing.expectEqual(@as(f64, 120), anchors.calcValueWith(c.position.inset[0].value.expression.?, 300, &query, memory));
    query.function = &Anchor.none;
    try testing.expectEqual(@as(f64, 7), anchors.calcValueWith(c.position.inset[0].value.expression.?, 300, &query, memory));
    query.side = 2;
    try testing.expect(std.math.isNan(anchors.calcValueWith(c.position.inset[2].value.expression.?, 300, &query, memory)));
}

test "an element styled with an option of its position-try-fallbacks (StylePositionTry, 1.42): the rule's declarations over the page's, its tactics flipping the insets, margins and anchor sides, an area in place of its own" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\@position-try --below { top: anchor(--x bottom); color: red; margin-top: 4px !important; position-area: none }
        \\@media screen { @position-try --left { left: 1px } }
        \\.c { position: absolute; top: anchor(--x top); left: 3px; margin-top: 2px; width: 30px; height: 10px; align-self: start;
        \\  position-try-fallbacks: --below, flip-block, flip-start, --missing, top span-all, --left flip-inline; position-area: bottom; color: blue }
        \\.c { top: anchor(--x top) !important }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    _ = try enter(cascade, "html", null, true);
    defer cascade.leave();
    // The element stays: StylePositionTry reads it again.
    const classes = [_][*:0]const u8{"c"};
    const element = css.Element{ .name = "div", .classes = &classes, .class_count = 1 };
    const c = (try cascade.enter(&element)).?;
    defer cascade.leave();
    try testing.expectEqual(@as(u32, 6), c.position.try_count);
    // The rule's: under the page's important top, its own important
    // margin and color dropped, its position-area over the page's.
    const below = (try cascade.stylePositionTry(c, 0)).?;
    try testing.expectEqual(c.text.color.argb, below.text.color.argb);
    try testing.expectEqual(@as(f32, 2), below.edges.margin[0].value.px);
    try testing.expectEqual(css.AreaKeyword.none, below.position.position_area.first);
    // flip-block: top's anchor(top) is bottom's anchor(bottom).
    const flipped = (try cascade.stylePositionTry(c, 1)).?;
    try testing.expectEqual(css.SizeKind.auto, flipped.position.inset[0].kind);
    try testing.expectEqual(@as(f32, 2), flipped.edges.margin[2].value.px);
    try testing.expectEqual(css.AlignKind.end, flipped.layout.align_self.kind);
    try testing.expectEqual(css.AreaKeyword.span_all, flipped.position.position_area.first);
    try testing.expectEqual(css.AreaKeyword.top, flipped.position.position_area.second);
    var query = css.AnchorQuery{ .function = &Anchor.function, .axis = 1, .side = 2 };
    // anchor(--x bottom) from the bottom of a 600px block: 600 - (100 + 40).
    try testing.expectEqual(@as(f64, 460), anchors.calcValueWith(flipped.position.inset[2].value.expression.?, 600, &query, test_memory));
    // flip-start: top to left, width with height.
    const start = (try cascade.stylePositionTry(c, 2)).?;
    try testing.expectEqual(@as(f32, 3), start.position.inset[0].value.px);
    try testing.expectEqual(@as(f32, 10), start.box.width.value.px);
    try testing.expectEqual(@as(f32, 30), start.box.height.value.px);
    try testing.expectEqual(@as(f32, 2), start.edges.margin[3].value.px);
    try testing.expectEqual(css.AlignKind.start, start.layout.justify_self.kind);
    try testing.expectEqual(null, try cascade.stylePositionTry(c, 3));
    const area = (try cascade.stylePositionTry(c, 4)).?;
    try testing.expectEqual(css.AreaKeyword.top, area.position.position_area.first);
    // In @media that holds; flip-inline then takes its left to the right.
    const left = (try cascade.stylePositionTry(c, 5)).?;
    try testing.expectEqual(@as(f32, 1), left.position.inset[1].value.px);
    try testing.expectEqual(css.SizeKind.auto, left.position.inset[3].kind);
    try testing.expectEqual(null, try cascade.stylePositionTry(c, 6));
}
