// SPDX-License-Identifier: MIT
//! Host tests of ShapeText on a stretch of a script written from left to
//! right in a text read from right to left - an override's Latin -: it
//! is shaped as its script is written, turned round, so that its pairs
//! kern as they are drawn, as HarfBuzz shapes it
//! (`hb_ensure_native_direction`), a letter and its marks at a time; a
//! stretch of no script's - spaces and digits - is shaped in the
//! direction asked. Liberation Sans, as
//! `scripts/fetch-fonts.sh` fetches it; skipped where it is not fetched.

const std = @import("std");
const sdk = @import("sdk");
const tts = sdk.truetypeshaping;
const reference = @import("text_reference.zig");
const Rig = @import("library.zig").Rig;

const testing = std.testing;

const room = 32;

fn shape(rig: *Rig, outline: anytype, text: []const u8, direction: u32, shaped: *[room]tts.ShapedGlyph) !u32 {
    const none = [_]tts.Feature{.{ .tag = 0 }};
    var run: tts.ShapedRun = .{ .glyphs = shaped, .room = room };
    try testing.expectEqual(tts.TTS_OK, rig.sb.ShapeText(outline, text.ptr, @intCast(text.len), direction, 0, &none, &run));
    return run.count;
}

test "truetypeshaping: Latin read from right to left kerns as it is drawn" {
    const bytes = reference.read(reference.liberation_sans_regular) catch return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var rig = try Rig.up();
    const outline = rig.tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotRead;

    // `AVAP` read from right to left is drawn `PAVA`: its glyphs, their
    // advances - P and A, A and V, V and A kerned - and offsets those of
    // `PAVA` shaped from the left, its clusters the other way round.
    var backward: [room]tts.ShapedGlyph = undefined;
    var forward: [room]tts.ShapedGlyph = undefined;
    const n = try shape(&rig, outline, "AVAP", tts.TTS_RIGHT_TO_LEFT, &backward);
    const m = try shape(&rig, outline, "PAVA", tts.TTS_LEFT_TO_RIGHT, &forward);
    try testing.expectEqual(@as(u32, 4), n);
    try testing.expectEqual(n, m);
    for (backward[0..n], forward[0..m], 0..) |b, f, i| {
        try testing.expectEqual(f.glyph, b.glyph);
        try testing.expectEqual(f.advance, b.advance);
        try testing.expectEqual(f.x_offset, b.x_offset);
        try testing.expectEqual(@as(u32, @intCast(3 - i)), b.cluster);
    }
    // Kerned at all: `PAVA` is narrower than its glyphs' own advances.
    var kerned: i32 = 0;
    var apart: i32 = 0;
    for (forward[0..m], 0..) |f, i| {
        kerned += f.advance;
        var one: [room]tts.ShapedGlyph = undefined;
        _ = try shape(&rig, outline, "PAVA"[i .. i + 1], tts.TTS_LEFT_TO_RIGHT, &one);
        apart += one[0].advance;
    }
    try testing.expect(kerned < apart);

    // With a mark: turned a letter and its marks at a time
    // (`_text.turnedInto`), the mark after its V as drawn and of
    // its cluster, as HarfBuzz has it (`text_turned_graphemes.zig`).
    const marked = "AV\u{0301}A";
    const k = try shape(&rig, outline, marked, tts.TTS_RIGHT_TO_LEFT, &backward);
    try testing.expectEqual(@as(u32, 4), k);
    try testing.expectEqual(@as(u32, 4), backward[0].cluster);
    try testing.expectEqual(@as(u32, 1), backward[1].cluster);
    try testing.expectEqual(@as(u32, 1), backward[2].cluster);
    try testing.expectEqual(@as(u32, 0), backward[3].cluster);

    rig.tb.CloseOutline(outline);
    try rig.down();
}

test "truetypeshaping: spaces and digits read from right to left are not turned" {
    const bytes = reference.read(reference.liberation_sans_regular) catch return error.SkipZigTest;
    defer testing.allocator.free(bytes);
    var rig = try Rig.up();
    const outline = rig.tb.OpenOutline(bytes.ptr, @intCast(bytes.len), null) orelse return error.NotRead;

    // Of no script's: shaped from the right as asked, drawn the other
    // way round - the glyphs those of the text turned, each its own.
    var backward: [room]tts.ShapedGlyph = undefined;
    var forward: [room]tts.ShapedGlyph = undefined;
    const n = try shape(&rig, outline, "1 2", tts.TTS_RIGHT_TO_LEFT, &backward);
    const m = try shape(&rig, outline, "2 1", tts.TTS_LEFT_TO_RIGHT, &forward);
    try testing.expectEqual(@as(u32, 3), n);
    try testing.expectEqual(n, m);
    for (backward[0..n], forward[0..m], 0..) |b, f, i| {
        try testing.expectEqual(f.glyph, b.glyph);
        try testing.expectEqual(@as(u32, @intCast(2 - i)), b.cluster);
    }

    rig.tb.CloseOutline(outline);
    try rig.down();
}
