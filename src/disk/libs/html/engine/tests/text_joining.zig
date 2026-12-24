// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.57's text across the edges of its
//! pieces, as Chrome 158 sets it: the letters of a piece that join the
//! letters beside it in the block's text - across an inline box's edge,
//! a line's end, a hyphen - measured and drawn with a zero width joiner
//! on that side (`Fragment.join_before`, `join_after`), never across a
//! forced break or an isolate's edge; a piece shaped with the letters
//! of its word beside it where Blink shapes them in one run
//! (`Fragment.around_before`, `around_after`, `seam.Fonts.VTable.around`);
//! and a line of `line-height: normal` as high as the fallback fonts its
//! text is drawn in ask (`seam.Fonts.fallbacks`). Laid out with the font
//! of fixed advances (`seam.Fixed`): every character half the em across.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const box_mod = @import("../page/box.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

test "a joiner goes after a piece's last letter, before the soft hyphen it ends with" {
    var room: [32]u8 = undefined;
    var owned = false;
    const after = box_mod.joinedText(memory_mod.test_memory, "\u{628}\u{AD}", false, true, &room, &owned).?;
    try testing.expectEqualStrings("\u{628}\u{200D}\u{AD}", after);
    try testing.expect(!owned);
    const both = box_mod.joinedText(memory_mod.test_memory, "\u{628}", true, true, &room, &owned).?;
    try testing.expectEqualStrings("\u{200D}\u{628}\u{200D}", both);
    // Too long for the room: in memory, owned.
    const long = box_mod.joinedText(memory_mod.test_memory, "\u{628}\u{628}", true, false, room[0..2], &owned).?;
    defer memory_mod.test_memory.free(u8, long);
    try testing.expect(owned);
    try testing.expectEqualStrings("\u{200D}\u{628}\u{628}", long);
}

/// The join flags of the text fragments of the first paragraph of
/// `body`, in the order of the text, into `out`: how many.
fn joinsOf(body: []const u8, out: [][2]bool) !usize {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0\"><p dir=rtl>{s}</p>", .{body});
    var styler: page_tests.HostStyler = .{};
    var fixed: seam.Fixed = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fixed.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const p = page.root.?.first.?.first.?;
    const lines = p.lines orelse return error.TestUnexpectedResult;
    var starts: [8]u32 = undefined;
    var n: usize = 0;
    for (lines.fragments) |f| {
        if (f.kind != .text or f.end == f.start) continue;
        if (n == out.len or n == starts.len) break;
        // In the order of the text: the line's are in the order they
        // are drawn in, from the left.
        var at = n;
        while (at > 0 and starts[at - 1] > f.start) : (at -= 1) {
            starts[at] = starts[at - 1];
            out[at] = out[at - 1];
        }
        starts[at] = f.start;
        out[at] = .{ f.join_before, f.join_after };
        n += 1;
    }
    return n;
}

test "letters join across an inline box's edges, and across an embedding's" {
    var out: [4][2]bool = undefined;
    // Three ع, the middle one in a span: each joins its neighbours.
    try testing.expectEqual(@as(usize, 3), try joinsOf("\u{639}<span>\u{639}</span>\u{639}", &out));
    try testing.expectEqualSlices(bool, &.{ false, true }, &out[0]);
    try testing.expectEqualSlices(bool, &.{ true, true }, &out[1]);
    try testing.expectEqualSlices(bool, &.{ true, false }, &out[2]);
    try testing.expectEqual(@as(usize, 3), try joinsOf("\u{639}<span style=\"unicode-bidi: embed\">\u{639}</span>\u{639}", &out));
    try testing.expectEqualSlices(bool, &.{ true, true }, &out[1]);
    // An alef joins none after it.
    try testing.expectEqual(@as(usize, 2), try joinsOf("\u{627}<span>\u{639}</span>", &out));
    try testing.expectEqualSlices(bool, &.{ false, false }, &out[0]);
    try testing.expectEqualSlices(bool, &.{ false, false }, &out[1]);
    // Latin joins nothing.
    try testing.expectEqual(@as(usize, 2), try joinsOf("a<span>b</span>", &out));
    try testing.expectEqualSlices(bool, &.{ false, false }, &out[0]);
}

test "letters do not join across a forced break, an isolate's edge or an isolate's character" {
    var out: [4][2]bool = undefined;
    try testing.expectEqual(@as(usize, 2), try joinsOf("\u{639}<br>\u{639}", &out));
    try testing.expectEqualSlices(bool, &.{ false, false }, &out[0]);
    try testing.expectEqualSlices(bool, &.{ false, false }, &out[1]);
    try testing.expectEqual(@as(usize, 3), try joinsOf("\u{639}<bdi>\u{639}</bdi>\u{639}", &out));
    for (out[0..3]) |f| try testing.expectEqualSlices(bool, &.{ false, false }, &f);
    try testing.expectEqual(@as(usize, 3), try joinsOf("\u{639}<span dir=auto>\u{639}</span>\u{639}", &out));
    for (out[0..3]) |f| try testing.expectEqualSlices(bool, &.{ false, false }, &f);
    const n = try joinsOf("\u{639}\u{2068}\u{639}\u{2069}\u{639}", &out);
    for (out[0..n]) |f| try testing.expectEqualSlices(bool, &.{ false, false }, &f);
}

/// `seam.Fixed` with a seam that shapes a text with what is around it
/// (`seam.Fonts.VTable.around`): an `A` before a `V` a pixel closer to
/// it, across the cut too - the `A`'s advance the shorter, as a
/// shaper kerns.
const Kerned = struct {
    fixed: seam.Fixed = .{},
    vtable: seam.Fonts.VTable = undefined,
    /// How often the seam was asked.
    asked: usize = 0,

    var current: ?*Kerned = null;

    fn fonts(k: *Kerned) seam.Fonts {
        const own = k.fixed.fonts();
        k.vtable = own.vtable.*;
        k.vtable.around = around;
        current = k;
        return .{ .context = own.context, .vtable = &k.vtable };
    }

    fn around(context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, rtl: bool, width: *i32) bool {
        const k = current.?;
        k.asked += 1;
        width.* = k.vtable.width(context, font, text, spacing, rtl);
        _ = before;
        var pairs: i32 = 0;
        for (text, 0..) |byte, i| {
            const next = if (i + 1 < text.len) text[i + 1] else if (after.len > 0) after[0] else 0;
            if (byte == 'A' and next == 'V') pairs += 1;
        }
        width.* -= pairs * seam.unit;
        return true;
    }
};

/// The text fragments of the first paragraph of `body`, left to right,
/// laid out with `fonts`: their `around_before` and `around_after` into
/// `around`, their widths in pixels into `widths`; how many.
fn aroundOf(fonts: seam.Fonts, body: []const u8, around: [][2]u8, widths: []i32) !usize {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\"><p>{s}</p>", .{body});
    var styler: page_tests.HostStyler = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fonts,
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const p = page.root.?.first.?.first.?;
    const lines = p.lines orelse return error.TestUnexpectedResult;
    var n: usize = 0;
    for (lines.fragments) |f| {
        if (f.kind != .text or f.end == f.start) continue;
        if (n == around.len) break;
        around[n] = .{ f.around_before, f.around_after };
        widths[n] = @divTrunc(f.width, seam.unit);
        n += 1;
    }
    return n;
}

test "a piece is shaped with the letters of its word around it across an inline box's edges" {
    var fixed: seam.Fixed = .{};
    var around: [4][2]u8 = undefined;
    var widths: [4]i32 = undefined;
    // `AVA` and `VA` around the span's `A`, as Blink shapes them in one
    // run.
    try testing.expectEqual(@as(usize, 3), try aroundOf(fixed.fonts(), "AV<span>A</span>VA", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 3 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 2, 2 }, &around[1]);
    try testing.expectEqualSlices(u8, &.{ 3, 0 }, &around[2]);
    // A space ends the letters taken - but for the one space after a
    // piece, which it kerns with, as Blink shapes the run whole
    // (`<span>FIRST</span> ` as wide as `FIRST `, 1.72).
    try testing.expectEqual(@as(usize, 3), try aroundOf(fixed.fonts(), "A V<span>A</span> V", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 1 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 1, 1 }, &around[1]);
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &around[2]);
    // Two bytes of an `é`: letters, not bytes, are counted.
    try testing.expectEqual(@as(usize, 2), try aroundOf(fixed.fonts(), "\u{E9}\u{E9}<span>A</span>", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 1 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 4, 0 }, &around[1]);
}

test "a piece is shaped alone across a margin, vertical-align, other spacing or a forced break" {
    var fixed: seam.Fixed = .{};
    var around: [4][2]u8 = undefined;
    var widths: [4]i32 = undefined;
    // The span's start has a margin, its end none: the `A` is shaped
    // with the `VA` after it, which is shaped with it.
    try testing.expectEqual(@as(usize, 3), try aroundOf(fixed.fonts(), "AV<span style=\"margin-left: 1px\">A</span>VA", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 0, 2 }, &around[1]);
    try testing.expectEqualSlices(u8, &.{ 1, 0 }, &around[2]);
    // The span's end has a padding: the `AV` is shaped with its `A`.
    try testing.expectEqual(@as(usize, 3), try aroundOf(fixed.fonts(), "AV<span style=\"padding-right: 1px\">A</span>VA", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 1 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 2, 0 }, &around[1]);
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &around[2]);
    for ([_][]const u8{
        "AV<span style=\"vertical-align: super\">A</span>VA",
        "AV<span style=\"letter-spacing: 1px\">A</span>VA",
        "AV<span style=\"unicode-bidi: embed\">A</span>VA",
    }) |body| {
        try testing.expectEqual(@as(usize, 3), try aroundOf(fixed.fonts(), body, &around, &widths));
        for (around[0..3]) |sides| try testing.expectEqualSlices(u8, &.{ 0, 0 }, &sides);
    }
    try testing.expectEqual(@as(usize, 2), try aroundOf(fixed.fonts(), "AV<br>VA", &around, &widths));
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &around[0]);
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &around[1]);
}

test "a piece shaped with the text around it is measured by the seam with it, kerned across the cut" {
    var kerned: Kerned = .{};
    var around: [4][2]u8 = undefined;
    var widths: [4]i32 = undefined;
    // 10 pixels a letter at 20 pixels: the `A` before the span's `V`
    // 9 pixels across, the `V` 10.
    try testing.expectEqual(@as(usize, 2), try aroundOf(kerned.fonts(), "A<span>V</span>", &around, &widths));
    try testing.expect(kerned.asked > 0);
    try testing.expectEqual(@as(i32, 9), widths[0]);
    try testing.expectEqual(@as(i32, 10), widths[1]);
    // Across a margin each is shaped alone: 10 and 10.
    try testing.expectEqual(@as(usize, 2), try aroundOf(kerned.fonts(), "A<span style=\"margin-left: 1px\">V</span>", &around, &widths));
    try testing.expectEqual(@as(i32, 10), widths[0]);
    try testing.expectEqual(@as(i32, 10), widths[1]);
}

/// `seam.Fixed`, whose text beyond ASCII is drawn in a fallback whose
/// line reaches 30 pixels above the baseline and 12 below it, with no
/// gap: as Noto Sans Arabic's reaches at 22 pixels.
const Fallen = struct {
    fixed: seam.Fixed = .{},
    vtable: seam.Fonts.VTable = undefined,

    fn fonts(f: *Fallen) seam.Fonts {
        const own = f.fixed.fonts();
        f.vtable = own.vtable.*;
        f.vtable.fallbacks = fallbacks;
        return .{ .context = own.context, .vtable = &f.vtable };
    }

    fn fallbacks(_: *anyopaque, _: *anyopaque, text: []const u8, lines: []seam.Fonts.Line) usize {
        for (text) |byte| {
            if (byte >= 0x80) break;
        } else return 0;
        lines[0] = .{ .ascent = 30 * seam.unit, .descent = 12 * seam.unit };
        return 1;
    }
};

/// The height of the first line of `<p style="STYLE">BODY</p>`, in
/// pixels, laid out with `Fallen`'s fonts at 20 pixels.
fn lineHeightOf(style: []const u8, body: []const u8) !i32 {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\"><p style=\"margin: 0; {s}\">{s}</p>", .{ style, body });
    var styler: page_tests.HostStyler = .{};
    var fallen: Fallen = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fallen.fonts(),
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const p = page.root.?.first.?.first.?;
    const lines = p.lines orelse return error.TestUnexpectedResult;
    return @divTrunc(lines.lines[0].height, seam.unit);
}

test "a line of line-height: normal is as high as the fallback fonts its text is drawn in" {
    // The fixed font's own line at 20 pixels: 16 above, 4 below.
    try testing.expectEqual(@as(i32, 20), try lineHeightOf("", "abc"));
    // The fallback's 30 above and 12 below as well.
    try testing.expectEqual(@as(i32, 42), try lineHeightOf("", "abc \u{628}"));
    try testing.expectEqual(@as(i32, 42), try lineHeightOf("", "abc <span>\u{628}</span>"));
    // Not where the text's box's line height is not normal, as Blink
    // counts them (`InlineBoxState::include_used_fonts`).
    try testing.expectEqual(@as(i32, 25), try lineHeightOf("line-height: 25px", "abc \u{628}"));
    try testing.expectEqual(@as(i32, 25), try lineHeightOf("", "abc <span style=\"line-height: 25px\">\u{628}</span>"));
}
