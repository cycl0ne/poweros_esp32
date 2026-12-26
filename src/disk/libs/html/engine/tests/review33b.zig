// SPDX-License-Identifier: MIT
//! Round r33's second review of counter styles in markers (html.library
//! 1.71), against Chrome 159.0.8154.58 headless: an inside `disc`,
//! `circle` or `square` as wide as Blink makes it, `disclosure-open` and
//! `-closed` too; an outside triangle its square's side and 8 pixels
//! before the text; a bullet down a column drawn as a shape; a marker or
//! generated content of any length; a combining mark alone counted as a
//! character; the inside marker of an item that holds blocks; a page of
//! more counter styles than are kept. Widths in `seam.Fixed`'s font at a
//! share of 64 - an em across, its ascent four fifths of it -, Blink's
//! formulas checked in Chrome with Liberation Serif at 10 to 50 pixels
//! (an inside disc at 16 pixels puts the text at 22, a triangle at
//! 16.94; an outside triangle starts 18.55 before the text). Blink's
//! `hebrew` and Armenian algorithms, and symbol markers by
//! css.library 1.41's `css.CounterStyle.symbol_marker`: a style that
//! extends a triangle painted as it, one that extends a bullet as text.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const paint = @import("../page/paint.zig");
const counters = @import("../page/counters.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const unit = seam.unit;

const Laid = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: page_tests.HostStyler = .{},
    fixed: seam.Fixed = .{ .share = 64 },

    fn init(laid: *Laid, html: []const u8) !void {
        laid.* = .{ .doc = undefined, .page = undefined };
        laid.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer laid.doc.destroy();
        laid.page = try page_mod.Page.create(memory_mod.test_memory, &laid.doc.public, .{
            .styler = laid.styler.styler(),
            .fonts = laid.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
        });
        errdefer laid.page.destroy();
        try laid.page.layOut(800, 600);
    }

    fn deinit(laid: *Laid) void {
        laid.page.destroy();
        laid.doc.destroy();
    }

    /// The display item of the text `text` of an element whose id is
    /// `id`'s, the n-th.
    fn textOf(laid: *Laid, text: []const u8, n: usize) ?paint.Item {
        var seen: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .text or item.box.pseudo == .marker) continue;
            if (item.box.parent != null and item.box.parent.?.pseudo == .marker) continue;
            if (!std.mem.eql(u8, item.text, text)) continue;
            if (seen == n) return item;
            seen += 1;
        }
        return null;
    }

    /// The n-th display item a marker draws that is not text: its shape.
    fn shapeOf(laid: *Laid, n: usize) ?paint.Item {
        var seen: usize = 0;
        for (laid.page.display.items()) |item| {
            const marker = item.box.pseudo == .marker or (item.box.parent != null and item.box.parent.?.pseudo == .marker);
            if (!marker or item.kind == .text) continue;
            if (seen == n) return item;
            seen += 1;
        }
        return null;
    }

    /// The n-th marker's text drawn.
    fn markerText(laid: *Laid, n: usize) ?[]const u8 {
        var seen: usize = 0;
        for (laid.page.display.items()) |item| {
            if (item.kind != .text) continue;
            const marker = item.box.pseudo == .marker or (item.box.parent != null and item.box.parent.?.pseudo == .marker);
            if (!marker) continue;
            if (seen == n) return item.text;
            seen += 1;
        }
        return null;
    }
};

test "an inside disc, circle or square is (⌊2/3 ascent⌋ + 1) / 2 + 2 pixels wide, a pixel back and an em before the text; a triangle 0.66 of an em and 0.4 of one before it, as Blink sets them (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ul { margin: 0; padding: 0; list-style-position: inside }
        \\.s { font-size: 15px }</style>
        \\<ul><li>a<li style="list-style-type:circle">b<li style="list-style-type:square">c<li style="list-style-type:disclosure-open">d<li style="list-style-type:disclosure-closed">e</ul>
        \\<ul class=s><li>f</ul>
    );
    defer laid.deinit();
    // 20 pixels: an ascent of 16, a bullet 7 pixels wide: the text at
    // -1 + 7 + 20.
    for ([_][]const u8{ "a", "b", "c" }) |t| {
        try testing.expectEqual(@as(i32, 26 * unit), laid.textOf(t, 0).?.x);
    }
    // A triangle: 0.66 × 20 = 13.1875 in 64ths, 0.4 × 20 = 8.
    for ([_][]const u8{ "d", "e" }) |t| {
        try testing.expectEqual(@as(i32, 844 + 8 * unit), laid.textOf(t, 0).?.x);
    }
    // 15 pixels: an ascent of 12, a bullet 6 wide: -1 + 6 + 15.
    try testing.expectEqual(@as(i32, 20 * unit), laid.textOf("f", 0).?.x);
    // Each still drawn as a shape (1.71's `bulletShape`, a widget), the
    // space after it as text of no width (the symbol's width is all).
    for (0..6) |n| try testing.expect(laid.shapeOf(n) != null);
    try testing.expectEqualStrings(" ", laid.markerText(0).?);
    for (laid.page.display.items()) |item| try testing.expect(item.width >= 0);
}

test "an outside triangle starts its square's side and 8 pixels before the text, a bullet ⌊2/3 ascent⌋ + 8 pixels before it, as wide as Blink makes them (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ul { margin: 0; padding: 0 40px }</style>
        \\<ul><li style="list-style-type:disclosure-closed">a<li>b</ul>
        \\<ul style="direction:rtl"><li style="list-style-type:disclosure-closed">c</ul>
    );
    defer laid.deinit();
    const triangle = laid.shapeOf(0).?;
    // Chrome: the square from 40 - 18.55 at 16 pixels; at 20 from
    // 40 - 13.1875 - 8 = 18.81, the nearest pixel as a widget is drawn.
    try testing.expectEqual(@as(i32, 19 * unit), triangle.x);
    const ul = laid.page.root.?.first.?.first.?;
    const b_item = ul.first.?.next.?;
    const bullet_marker = b_item.marker.?;
    // A bullet 7 pixels wide, 10 + 8 before the text.
    try testing.expectEqual(@as(i32, 7 * unit), bullet_marker.width);
    try testing.expectEqual(@as(i32, 40 * unit - 18 * unit), b_item.x + bullet_marker.x);
    // From right to left its square ends as far past the text's end.
    const rtl = laid.shapeOf(2).?;
    try testing.expectEqual(@as(i32, (760 + 21) * unit), rtl.x + rtl.width);
}

test "a bullet down a column is a shape a pixel from its marker's start, outside and inside, as Blink turns it (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } div { writing-mode: vertical-rl; height: 300px }
        \\ul { margin: 0; padding: 40px 0 0 } .in { list-style-position: inside; padding-top: 20px }</style>
        \\<div><ul><li>a</ul><ul class=in><li style="list-style-type:square">b</ul></div>
    );
    defer laid.deinit();
    // No marker's text is the font's bullet: each is drawn.
    var n: usize = 0;
    while (laid.markerText(n)) |text| : (n += 1) {
        try testing.expect(std.mem.indexOf(u8, text, "\u{2022}") == null);
        try testing.expect(std.mem.indexOf(u8, text, "\u{25A0}") == null);
    }
    const outside = laid.shapeOf(0).?;
    const inside = laid.shapeOf(1).?;
    // Outside: 40 - (10 + 8) + 1 down; inside: 20 - 1 + 1.
    try testing.expectEqual(@as(i32, 23 * unit), outside.y);
    try testing.expectEqual(@as(i32, 20 * unit), inside.y);
    // The text after the inside one at 20 - 1 + 7 + 20.
    try testing.expectEqual(@as(i32, 46 * unit), laid.textOf("b", 0).?.y);
}

test "a marker and generated content of any length, as Chrome writes 120 symbols of a style each as long as it is (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x }
        \\@counter-style long { system: additive; additive-symbols: 1 "abcdefghij"; suffix: "|" }
        \\@counter-style padded { system: extends decimal; pad: 100 "0123456789"; }
        \\ol { list-style: long inside } div::before { content: counter(c, long) counter(c, long) }
        \\div { counter-reset: c 120 }</style>
        \\<ol><li value=120>x<li value=121>y</ol><div></div><ol style="list-style-type:padded"><li value=7>z</ol>
    );
    defer laid.deinit();
    // 1200 bytes and the suffix; past 120 symbols the fallback, decimal.
    try testing.expectEqual(@as(usize, 1201), laid.markerText(0).?.len);
    try testing.expectEqualStrings("121|", laid.markerText(1).?);
    // 2400 bytes of `content`, not the 1024 that were kept before.
    var before: usize = 0;
    for (laid.page.display.items()) |item| {
        if (item.kind == .text and item.box.pseudo == .before) before += item.text.len;
    }
    try testing.expectEqual(@as(usize, 2400), before);
    // 99 pads of 10 bytes, the 7 and the suffix: 993 bytes, not 128 -
    // its space at the end of the line it fills gone, as an inside
    // marker's white space is the item's in Chrome 159 (1.78).
    try testing.expectEqual(@as(usize, 990 + 1 + 1), laid.markerText(2).?.len);
}

test "a pad or negative sign that is a combining mark alone is a character of its own, as Blink counts it (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ol { list-style-position: inside }
        \\@counter-style comb { system: extends decimal; pad: 3 "\301"; negative: "\301"; }</style>
        \\<ol style="list-style-type:comb"><li value=-7>x<li value=7>x<li value=-12>x<li value=60>x</ol>
    );
    defer laid.deinit();
    // Chrome 159: "\u{301}\u{301}7. " at -7 and at 7, "\u{301}12. " at
    // -12, "\u{301}60. " at 60.
    try testing.expectEqualStrings("\u{301}\u{301}7. ", laid.markerText(0).?);
    try testing.expectEqualStrings("\u{301}\u{301}7. ", laid.markerText(1).?);
    try testing.expectEqualStrings("\u{301}12. ", laid.markerText(2).?);
    try testing.expectEqualStrings("\u{301}60. ", laid.markerText(3).?);
}

test "an inside marker of an item that holds blocks: on the first line of its text before them, else on a line of its own before the first, as Blink sets it (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ol { margin: 0; padding: 0; list-style-position: inside } p { margin: 0 }</style>
        \\<ol><li>ab<ol><li>cd</ol></ol>
        \\<ol><li><p>ef</p><p>gh</p></ol>
    );
    defer laid.deinit();
    try testing.expectEqualStrings("1. ", laid.markerText(0).?);
    try testing.expectEqualStrings("1. ", laid.markerText(1).?);
    // Alone on its line, its space at the end gone: an inside marker's
    // white space is the item's in Chrome 159 (1.78).
    try testing.expectEqualStrings("1.", laid.markerText(2).?);
    // "ab" after its marker on the same line; "ef" a line below its own.
    const ab = laid.textOf("ab", 0).?;
    try testing.expectEqual(@as(i32, 3 * 20 * unit), ab.x);
    try testing.expectEqual(@as(i32, 0), ab.y);
    const ef = laid.textOf("ef", 0).?;
    try testing.expectEqual(@as(i32, 0), ef.x);
    try testing.expectEqual(@as(i32, 3 * 20 * unit), ef.y);
}

test "a page of more counter styles than are kept, each item another, writes each (1.71)" {
    var room: [8 * 1024]u8 = undefined;
    var w = std.Io.Writer.fixed(&room);
    try w.writeAll("<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x }\n");
    for (0..20) |i| try w.print("@counter-style s{d} {{ system: cyclic; symbols: \"{c}\"; suffix: \"\" }}\n", .{ i, @as(u8, 'A' + @as(u8, @intCast(i))) });
    try w.writeAll("</style><ol>");
    for (0..60) |k| try w.print("<li style='list-style-type:s{d}'>x", .{k % 20});
    try w.writeAll("</ol>");
    var laid: Laid = undefined;
    try laid.init(w.buffered());
    defer laid.deinit();
    for (0..60) |k| {
        const want = [1]u8{'A' + @as(u8, @intCast(k % 20))};
        try testing.expectEqualStrings(&want, laid.markerText(k).?);
    }
}

test "a counter's text grows in memory past its buffer, else what does not fit is dropped, a sign put in before it cut at the end (1.71)" {
    var small: [4]u8 = undefined;
    var fixed = counters.Writer{ .buffer = &small };
    fixed.write("abc");
    fixed.insert(1, "XY");
    try testing.expectEqualStrings("aXYb", fixed.written());
    var room: [4]u8 = undefined;
    var grows = counters.Writer{ .buffer = &room, .memory = memory_mod.test_memory };
    defer grows.deinit();
    for (0..300) |_| grows.write("0123456789");
    grows.insert(0, "-");
    try testing.expectEqual(@as(usize, 3001), grows.len);
    try testing.expectEqualStrings("-012", grows.written()[0..4]);
}

test "hebrew to 999999 and the Armenian styles to 99999999 by Blink's algorithms, as Chrome 159 writes them, then their fallback (1.71)" {
    const css = @import("sdk").css;
    const Case = struct { css.CounterSystem, i32, []const u8 };
    const cases = [_]Case{
        .{ .hebrew, 0, "אפס" },
        .{ .hebrew, 15, "טו" },
        .{ .hebrew, 16, "טז" },
        .{ .hebrew, 115, "קטו" },
        .{ .hebrew, 999, "תתקצט" },
        .{ .hebrew, 1000, "א׳" },
        .{ .hebrew, 1001, "א׳א" },
        .{ .hebrew, 10999, "י׳תתקצט" },
        .{ .hebrew, 11000, "יא׳" },
        .{ .hebrew, 12345, "יב׳שמה" },
        .{ .hebrew, 15016, "טו׳טז" },
        .{ .hebrew, 99999, "צט׳תתקצט" },
        .{ .hebrew, 100000, "ק׳" },
        .{ .hebrew, 123456, "קכג׳תנו" },
        .{ .hebrew, 999999, "תתקצט׳תתקצט" },
        .{ .hebrew, 1000000, "1000000" },
        .{ .hebrew, -1, "-1" },
        .{ .upper_armenian, 1, "Ա" },
        .{ .upper_armenian, 9999, "ՔՋՂԹ" },
        .{ .upper_armenian, 10000, "Ա̂" },
        .{ .upper_armenian, 10001, "Ա̂Ա" },
        .{ .upper_armenian, 12345, "Ա̂ՍՅԽԵ" },
        .{ .upper_armenian, 77777, "Է̂ՒՉՀԷ" },
        .{ .upper_armenian, 123456, "Ժ̂Բ̂ՎՆԾԶ" },
        .{ .upper_armenian, 99999999, "Ք̂Ջ̂Ղ̂Թ̂ՔՋՂԹ" },
        .{ .upper_armenian, 100000000, "100000000" },
        .{ .upper_armenian, 0, "0" },
        .{ .upper_armenian, -5, "-5" },
        .{ .lower_armenian, 12345, "ա̂սյխե" },
        .{ .lower_armenian, 9999999, "ջ̂ղ̂թ̂քջղթ" },
    };
    for (cases) |c| {
        const style = css.CounterStyle{ .system = c[0] };
        var room: [64]u8 = undefined;
        var out = counters.Writer{ .buffer = &room };
        counters.represent(&style, c[1], &out);
        try testing.expectEqualStrings(c[2], out.written());
    }
    // Of every value, a negative one with its sign; padded by graphemes,
    // a letter with its circumflex one (`extends armenian; range: -20
    // infinite; negative: "~"; pad: 3 "_"`).
    const every = [_][2]i32{.{ std.math.minInt(i32), std.math.maxInt(i32) }};
    const all = css.CounterStyle{ .system = .hebrew, .range_count = 1, .ranges = &every };
    var room: [64]u8 = undefined;
    var out = counters.Writer{ .buffer = &room };
    counters.represent(&all, -1000, &out);
    try testing.expectEqualStrings("-א׳", out.written());
    const from = [_][2]i32{.{ -20, std.math.maxInt(i32) }};
    const padded = css.CounterStyle{ .system = .upper_armenian, .range_count = 1, .ranges = &from, .negative_before = "~", .pad_length = 3, .pad_symbol = "_" };
    for ([_]struct { i32, []const u8 }{ .{ -5, "~_Ե" }, .{ 7000, "__Ւ" }, .{ 70000, "__Է̂" }, .{ -10001, "-10001" } }) |c| {
        out.len = 0;
        counters.represent(&padded, c[0], &out);
        try testing.expectEqualStrings(c[1], out.written());
    }
}

test "a style that extends a disclosure triangle is painted as it, its prefix and suffix not drawn; one that extends a disc is text, as Chrome 159 paints them (1.71)" {
    var laid: Laid = undefined;
    try laid.init(
        \\<!DOCTYPE html><meta charset=utf-8><style>body { margin: 0; font: 20px/1 x } ul { margin: 0; padding: 0; list-style-position: inside }
        \\@counter-style xo { system: extends disclosure-closed; prefix: "("; suffix: "|"; }
        \\@counter-style xo2 { system: extends xo; }
        \\@counter-style xd { system: extends disc; }
        \\</style>
        \\<ul><li style="list-style-type:xo">a<li style="list-style-type:xo2">b<li style="list-style-type:xd">c</ul>
    );
    defer laid.deinit();
    // As `disclosure-closed`: 0.66 × 20 and 0.4 × 20 before the text.
    for ([_][]const u8{ "a", "b" }) |t| {
        try testing.expectEqual(@as(i32, 844 + 8 * unit), laid.textOf(t, 0).?.x);
    }
    try testing.expect(laid.shapeOf(0) != null);
    try testing.expect(laid.shapeOf(1) != null);
    try testing.expect(laid.shapeOf(2) == null);
    try testing.expectEqualStrings(" ", laid.markerText(0).?);
    // `xd`: the bullet and the space as text, two ems.
    try testing.expectEqualStrings("\u{2022} ", laid.markerText(2).?);
    try testing.expectEqual(@as(i32, 40 * unit), laid.textOf("c", 0).?.x);
}
