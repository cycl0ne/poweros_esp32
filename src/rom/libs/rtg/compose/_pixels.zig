// SPDX-License-Identifier: MPL-2.0
//! A pixel of the picture taken apart into its colours and put together
//! again in another format: what a capture's read converts its picture
//! with (`capture/`), and what a video layer's key is looked for in
//! (`video/_video.zig`).
//!
//! Each channel comes out as eight bits: one of five or six bits is
//! spread over the eight, its top bits repeated below it, so that white
//! stays white. A pixel is put together by the pointer's `pack`, the
//! order every drawing call writes a pixel of the format in, with the
//! coverage of a 32-bit format whole.

const rtg = @import("sdk").rtg;
const pointers = @import("../pointer/setboardpointer.zig");

pub const Colour = pointers.Colour;
pub const pack = pointers.pack;

/// Whether a format's pixels are colours this file takes apart and puts
/// together: whole bytes, each a channel or the five and six bits of
/// one. A pen's number (`indexed8`) is not.
///
/// INPUTS:
/// - `format` - the pixel format.
pub fn known(format: rtg.PixelFormat) bool {
    return switch (format) {
        .rgba32, .bgra32, .rgb24, .bgr24, .rgb565, .argb1555, .gray8 => true,
        else => false,
    };
}

/// Bytes a pixel of a known format takes.
///
/// INPUTS:
/// - `format` - a format `known` takes.
pub fn bytesOf(format: rtg.PixelFormat) u32 {
    return switch (format) {
        .rgba32, .bgra32 => 4,
        .rgb24, .bgr24 => 3,
        .rgb565, .argb1555 => 2,
        else => 1,
    };
}

/// Five bits spread over eight.
fn five(value: u32) u32 {
    return (value << 3) | (value >> 2);
}

/// The colours of the pixel at `at`.
///
/// INPUTS:
/// - `format` - a format `known` takes.
/// - `at` - the pixel's first byte.
pub fn colourAt(format: rtg.PixelFormat, at: [*]const u8) Colour {
    switch (format) {
        .rgba32 => return .{ .red = at[0], .green = at[1], .blue = at[2], .alpha = at[3] },
        .bgra32 => return .{ .blue = at[0], .green = at[1], .red = at[2], .alpha = at[3] },
        .rgb24 => return .{ .red = at[0], .green = at[1], .blue = at[2], .alpha = 255 },
        .bgr24 => return .{ .blue = at[0], .green = at[1], .red = at[2], .alpha = 255 },
        .rgb565 => {
            const word = @as(u32, at[0]) | @as(u32, at[1]) << 8;
            const green = (word >> 5) & 0x3F;
            return .{ .red = five(word >> 11), .green = (green << 2) | (green >> 4), .blue = five(word & 0x1F), .alpha = 255 };
        },
        .argb1555 => {
            const word = @as(u32, at[0]) | @as(u32, at[1]) << 8;
            return .{ .red = five((word >> 10) & 0x1F), .green = five((word >> 5) & 0x1F), .blue = five(word & 0x1F), .alpha = if (word & 0x8000 != 0) 255 else 0 };
        },
        else => return .{ .red = at[0], .green = at[0], .blue = at[0], .alpha = 255 },
    }
}

/// A pixel `pack` made written at `at`: its word's bytes, the low byte
/// first.
///
/// INPUTS:
/// - `at` - where it goes.
/// - `pixel` - what `pack` answered.
/// - `bytes` - how many bytes a pixel of its format takes.
pub fn put(at: [*]u8, pixel: u32, bytes: u32) void {
    var i: u32 = 0;
    while (i < bytes) : (i += 1) at[i] = @truncate(pixel >> @intCast(8 * i));
}

/// A row of pixels turned from one known format into another.
///
/// INPUTS:
/// - `from_format`, `from` - the row as it is.
/// - `into_format`, `into` - where it goes, in the format it goes in;
///   not the same bytes as `from`.
/// - `count` - its pixels.
pub fn convertRow(from_format: rtg.PixelFormat, from: [*]const u8, into_format: rtg.PixelFormat, into: [*]u8, count: u32) void {
    const from_bytes = bytesOf(from_format);
    const into_bytes = bytesOf(into_format);
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const colour = colourAt(from_format, from + @as(usize, i) * from_bytes);
        put(into + @as(usize, i) * into_bytes, pack(into_format, colour), into_bytes);
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "a pixel taken apart and put together again keeps its colour" {
    const formats = [_]rtg.PixelFormat{ .rgba32, .bgra32, .rgb24, .bgr24, .rgb565, .argb1555 };
    for (formats) |format| {
        var one: [4]u8 = undefined;
        put(&one, pack(format, .{ .red = 255, .green = 0, .blue = 255 }), bytesOf(format));
        const back = colourAt(format, &one);
        try testing.expectEqual(@as(u32, 255), back.red);
        try testing.expectEqual(@as(u32, 0), back.green);
        try testing.expectEqual(@as(u32, 255), back.blue);
    }
    // RGB565's red, green and blue each spread over eight bits.
    const word = [_]u8{ 0x01, 0x08 };
    const near_black = colourAt(.rgb565, &word);
    try testing.expectEqual(@as(u32, 8), near_black.red);
    try testing.expectEqual(@as(u32, 0), near_black.green);
    try testing.expectEqual(@as(u32, 8), near_black.blue);
}

test "a row turned from RGB565 into BGRA32" {
    const from = [_]u16{ 0xF800, 0x07E0, 0x001F };
    var into: [12]u8 = undefined;
    convertRow(.rgb565, @ptrCast(&from), .bgra32, &into, 3);
    try testing.expectEqualSlices(u8, &.{ 0, 0, 255, 255, 0, 255, 0, 255, 255, 0, 0, 255 }, &into);
    try testing.expect(!known(.indexed8));
}
