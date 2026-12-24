// SPDX-License-Identifier: MIT
//! Host tests of ShapeText on a stretch read against the way its script
//! is written - Latin read from right to left, Hebrew and Arabic from
//! left to right, as `<bdo>` asks -: turned round a letter and its marks
//! at a time and shaped as the script is written, as HarfBuzz 15.2
//! shapes it (`hb_ensure_native_direction`, `_hb_ot_layout_reverse_
//! graphemes`) and Chrome 159 draws it. Such a text is drawn as the text
//! turned round by its letters, read the way its script is written, is
//! drawn: the same glyphs, advances and offsets. Liberation Sans and
//! Noto Sans Arabic, as `scripts/fetch-fonts.sh` fetches them; skipped
//! where they are not fetched.

const std = @import("std");
const sdk = @import("sdk");
const tts = sdk.truetypeshaping;
const reference = @import("text_reference.zig");
const test_options = @import("test_options");
const Rig = @import("library.zig").Rig;

const testing = std.testing;

const room = 32;

fn shape(rig: *Rig, outline: anytype, text: []const u8, direction: u32, shaped: *[room]tts.ShapedGlyph) !u32 {
    const none = [_]tts.Feature{.{ .tag = 0 }};
    var run: tts.ShapedRun = .{ .glyphs = shaped, .room = room };
    try testing.expectEqual(tts.TTS_OK, rig.sb.ShapeText(outline, text.ptr, @intCast(text.len), direction, 0, &none, &run));
    return run.count;
}

/// `text` read `direction` is drawn as `turned` read the other way: the
/// same glyphs, advances and offsets, in the order drawn.
fn expectDrawnAs(rig: *Rig, outline: anytype, text: []const u8, direction: u32, turned: []const u8) !void {
    var a: [room]tts.ShapedGlyph = undefined;
    var b: [room]tts.ShapedGlyph = undefined;
    const other: u32 = if (direction == tts.TTS_RIGHT_TO_LEFT) tts.TTS_LEFT_TO_RIGHT else tts.TTS_RIGHT_TO_LEFT;
    const n = try shape(rig, outline, text, direction, &a);
    const m = try shape(rig, outline, turned, other, &b);
    try testing.expectEqual(m, n);
    for (a[0..n], b[0..m]) |x, y| {
        try testing.expectEqual(y.glyph, x.glyph);
        try testing.expectEqual(y.advance, x.advance);
        try testing.expectEqual(y.x_offset, x.x_offset);
        try testing.expectEqual(y.y_offset, x.y_offset);
    }
}

test "truetypeshaping: Latin with marks read from right to left is turned a letter and its marks at a time" {
    const bytes = reference.read(reference.liberation_sans_regular) catch return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var rig = try Rig.up();
    const outline = rig.tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotRead;

    // HarfBuzz 15.2: `AV\u{301}A` from right to left is A (cluster 4,
    // 1214 - kerned with the V beside it as drawn), V (1, 1366 - not
    // kerned past its mark), the acute on it (1, 0, 411 to the left),
    // A (0, 1366).
    var glyphs: [room]tts.ShapedGlyph = undefined;
    const n = try shape(&rig, outline, "AV\u{301}A", tts.TTS_RIGHT_TO_LEFT, &glyphs);
    try testing.expectEqual(@as(u32, 4), n);
    const want = [_][4]i32{ .{ 36, 4, 1214, 0 }, .{ 57, 1, 1366, 0 }, .{ 707, 1, 0, -411 }, .{ 36, 0, 1366, 0 } };
    for (glyphs[0..n], want) |g, w| {
        try testing.expectEqual(@as(u32, @intCast(w[0])), g.glyph);
        try testing.expectEqual(@as(u32, @intCast(w[1])), g.cluster);
        try testing.expectEqual(w[2], g.advance);
        try testing.expectEqual(w[3], g.x_offset);
    }
    // Drawn as the text turned by its letters is drawn from the left.
    try expectDrawnAs(&rig, outline, "PAV\u{301}", tts.TTS_RIGHT_TO_LEFT, "V\u{301}AP");
    try expectDrawnAs(&rig, outline, "A\u{308}\u{301}VAP", tts.TTS_RIGHT_TO_LEFT, "PAVA\u{308}\u{301}");

    // An override's start in it hides and turns with the rest: `PAVA`
    // kerned as drawn, 5008 units in all as HarfBuzz has them.
    const k = try shape(&rig, outline, "AV\u{202E}AP", tts.TTS_RIGHT_TO_LEFT, &glyphs);
    var sum: i32 = 0;
    for (glyphs[0..k]) |g| sum += g.advance;
    try testing.expectEqual(@as(i32, 5008), sum);

    rig.tb.CloseOutline(outline);
    try rig.down();
}

test "truetypeshaping: Hebrew read from left to right is turned and shaped from the right" {
    const bytes = reference.read(reference.liberation_sans_regular) catch return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var rig = try Rig.up();
    const outline = rig.tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotRead;

    // HarfBuzz 15.2: `שלום` from left to right is ש (0, 1495), ל (2,
    // 1065, 20 to the left - kerned with the ו as drawn), ו (4, 532),
    // ם (6, 1389).
    var glyphs: [room]tts.ShapedGlyph = undefined;
    const n = try shape(&rig, outline, "\u{5E9}\u{5DC}\u{5D5}\u{5DD}", tts.TTS_LEFT_TO_RIGHT, &glyphs);
    try testing.expectEqual(@as(u32, 4), n);
    const want = [_][4]i32{ .{ 1305, 0, 1495, 0 }, .{ 1292, 2, 1065, -20 }, .{ 1285, 4, 532, 0 }, .{ 1293, 6, 1389, 0 } };
    for (glyphs[0..n], want) |g, w| {
        try testing.expectEqual(@as(u32, @intCast(w[0])), g.glyph);
        try testing.expectEqual(@as(u32, @intCast(w[1])), g.cluster);
        try testing.expectEqual(w[2], g.advance);
        try testing.expectEqual(w[3], g.x_offset);
    }
    try expectDrawnAs(&rig, outline, "\u{5E9}\u{5DC}\u{5D5}\u{5DD}", tts.TTS_LEFT_TO_RIGHT, "\u{5DD}\u{5D5}\u{5DC}\u{5E9}");

    rig.tb.CloseOutline(outline);
    try rig.down();
}

test "truetypeshaping: Arabic read from left to right joins as it is turned" {
    if (test_options.fonts_dir.len == 0) return error.SkipZigTest;
    var path: [1024]u8 = undefined;
    const name = try std.fmt.bufPrint(&path, "{s}/noto/NotoSansArabic-Regular.ttf", .{test_options.fonts_dir});
    const bytes = std.Io.Dir.cwd().readFileAlloc(testing.io, name, testing.allocator, .limited(16 << 20)) catch return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var rig = try Rig.up();
    const outline = rig.tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotRead;

    // `لا` from left to right is drawn as `ال` from the right - no
    // ligature, the alef joined to the lam after it -, as HarfBuzz joins
    // it after it turns it; and with marks, each letter's on it.
    try expectDrawnAs(&rig, outline, "\u{644}\u{627}", tts.TTS_LEFT_TO_RIGHT, "\u{627}\u{644}");
    try expectDrawnAs(&rig, outline, "\u{628}\u{650}\u{633}\u{652}\u{645}\u{650}", tts.TTS_LEFT_TO_RIGHT, "\u{645}\u{650}\u{633}\u{652}\u{628}\u{650}");
    var glyphs: [room]tts.ShapedGlyph = undefined;
    try testing.expectEqual(@as(u32, 2), try shape(&rig, outline, "\u{644}\u{627}", tts.TTS_LEFT_TO_RIGHT, &glyphs));

    rig.tb.CloseOutline(outline);
    try rig.down();
}
