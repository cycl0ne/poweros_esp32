// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.68's text a piece is shaped with
//! (`Fragment.around_before`, `around_after`): a side of characters no
//! text shows alone - a zero width space, a soft hyphen a line ends at,
//! a joiner in a span of its own - is none, the piece joined by it as
//! `joinsAt` tells. Shaped with nothing before them, such characters
//! would hand their cluster to the piece's first glyph, as HarfBuzz
//! takes them out, and the glyph would count as theirs
//! (css/CSS2/text/white-space-normal-005, hyphens-shaping-001). Laid
//! out with the font of fixed advances (`seam.Fixed`).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

/// The text fragments of the first paragraph of `body`, laid out
/// `width` pixels wide: their `around_before`, `around_after`,
/// `join_before` and `join_after` into `out`; how many.
fn sidesOf(body: []const u8, width: u32, out: [][4]u8) !usize {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\"><p lang=ug style=\"hyphens: manual\">{s}</p>", .{body});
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
    try page.layOut(width, 300);
    const p = page.root.?.first.?.first.?;
    const lines = p.lines orelse return error.TestUnexpectedResult;
    var n: usize = 0;
    for (lines.fragments) |f| {
        if (f.kind != .text or f.end == f.start) continue;
        if (n == out.len) break;
        out[n] = .{ f.around_before, f.around_after, @intFromBool(f.join_before), @intFromBool(f.join_after) };
        n += 1;
    }
    return n;
}

test "a side of zero width spaces alone is no text to shape a piece with" {
    var sides: [4][4]u8 = undefined;
    // The span's text is shaped with the `X`s beside it; the `X`s with
    // nothing - beside them a zero width space, then a space.
    try testing.expectEqual(@as(usize, 3), try sidesOf("X<span>\u{200B} \u{200B}</span>X", 400, &sides));
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, &sides[0]);
    try testing.expectEqualSlices(u8, &.{ 1, 1, 0, 0 }, &sides[1]);
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0 }, &sides[2]);
    // A letter among them: shaped with them.
    try testing.expectEqual(@as(usize, 2), try sidesOf("<span>a\u{200B}</span>X", 400, &sides));
    try testing.expectEqualSlices(u8, &.{ 4, 0, 0, 0 }, &sides[1]);
}

test "a soft hyphen a line ends at is no text to shape the letters before it with: they join by a joiner" {
    var sides: [4][4]u8 = undefined;
    // `دامي` then a soft hyphen in a span, `دى` on the next line: the
    // first piece is joined after, as Blink shapes the word whole; the
    // soft hyphen is shaped with the letters before it.
    try testing.expect(try sidesOf("\u{62F}\u{627}\u{645}\u{64A}<span>\u{AD}</span>\u{62F}\u{649}", 30, &sides) >= 3);
    try testing.expectEqualSlices(u8, &.{ 0, 0, 0, 1 }, &sides[0]);
    try testing.expectEqualSlices(u8, &.{ 8, 0, 0, 0 }, &sides[1]);
}
