// SPDX-License-Identifier: MIT
//! Host tests of the line and the paragraph separator (U+2028, U+2029),
//! which a run draws with the font's space (`_normal.zig`, since 1.16)
//! as Blink's shaper reads them: neither a missing glyph nor a glyph
//! the font has for them, and as wide as the space.

const std = @import("std");
const tts = @import("sdk").truetypeshaping;
const harness = @import("harness.zig");

const shapeText = harness.shapeText;
const testing = std.testing;

test "the line and the paragraph separator are drawn with the font's space" {
    // The font lacks the line separator and has a glyph of its own for
    // the paragraph separator; both are its space, 512 wide.
    const run = shapeText(.{}, "a\u{2028}b\u{2029}", .{
        .glyphs = &.{.{ 0x2028, 0 }},
        .advances = &.{ .{ ' ', 512 }, .{ 0x2029, 1500 } },
    });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 'a', ' ', 'b', ' ' });
    try run.expectAdvances(&.{ 1000, 512, 1000, 512 });
    try testing.expectEqual(@as(u32, 1), run.glyphs[1].cluster);
    try testing.expectEqual(@as(u32, 5), run.glyphs[3].cluster);
}

test "a font without a space draws the separators with its missing glyph" {
    const run = shapeText(.{}, "a\u{2029}", .{ .glyphs = &.{.{ ' ', 0 }} });
    try testing.expectEqual(tts.TTS_OK, run.result);
    try run.expectGlyphs(&.{ 'a', 0 });
}
