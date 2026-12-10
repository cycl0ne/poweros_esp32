// SPDX-License-Identifier: MIT
//! Host tests of a photo stood up by its Exif orientation: the TIFF
//! structure read either way round (sdk.datatypes.exif), and the pens
//! turned and mirrored as each of the eight says (picture.datatype 1.2).

const std = @import("std");
const sdk = @import("sdk");
const exif = sdk.datatypes.exif;
const pixels = @import("../pixels.zig");

const testing = std.testing;

test "the orientation out of a TIFF structure either way round, and 1 where there is none" {
    // Little-endian: a directory of two entries, the orientation second.
    const ii = "II\x2A\x00\x08\x00\x00\x00" ++ "\x02\x00" ++
        "\x0F\x01\x02\x00\x06\x00\x00\x00\x26\x00\x00\x00" ++
        "\x12\x01\x03\x00\x01\x00\x00\x00\x06\x00\x00\x00" ++ "\x00\x00\x00\x00";
    try testing.expectEqual(@as(u32, 6), exif.orientation(ii));
    const mm = "MM\x00\x2A\x00\x00\x00\x08" ++ "\x00\x01" ++
        "\x01\x12\x00\x03\x00\x00\x00\x01\x00\x08\x00\x00" ++ "\x00\x00\x00\x00";
    try testing.expectEqual(@as(u32, 8), exif.orientation(mm));
    // Past 8, the wrong type, cut short, a directory past the end, not
    // TIFF at all: 1.
    try testing.expectEqual(@as(u32, 1), exif.orientation("MM\x00\x2A\x00\x00\x00\x08\x00\x01\x01\x12\x00\x03\x00\x00\x00\x01\x00\x09\x00\x00"));
    try testing.expectEqual(@as(u32, 1), exif.orientation("MM\x00\x2A\x00\x00\x00\x08\x00\x01\x01\x12\x00\x04\x00\x00\x00\x01\x00\x06\x00\x00"));
    try testing.expectEqual(@as(u32, 1), exif.orientation(mm[0..14]));
    try testing.expectEqual(@as(u32, 1), exif.orientation("MM\x00\x2A\xFF\xFF\xFF\xF0"));
    try testing.expectEqual(@as(u32, 1), exif.orientation("GIF89a.."));
}

test "each of the eight stands a picture up: the corner that was the camera's top left lands where Exif says" {
    // Three across, two down, each pen its own place: 10 * y + x.
    const width = 3;
    const height = 2;
    var from: [width * height]u32 = undefined;
    for (0..height) |y| for (0..width) |x| {
        from[y * width + x] = @intCast(10 * y + x);
    };
    // The turned pictures, row after row, as the Exif standard draws
    // them for its letter F.
    const want = [_][]const u32{
        &.{ 0, 1, 2, 10, 11, 12 },
        &.{ 2, 1, 0, 12, 11, 10 },
        &.{ 12, 11, 10, 2, 1, 0 },
        &.{ 10, 11, 12, 0, 1, 2 },
        &.{ 0, 10, 1, 11, 2, 12 },
        &.{ 10, 0, 11, 1, 12, 2 },
        &.{ 12, 2, 11, 1, 10, 0 },
        &.{ 2, 12, 1, 11, 0, 10 },
    };
    for (want, 1..) |rows, orientation| {
        var into: [width * height]u32 = undefined;
        pixels.turnInto(&from, width, width, height, @intCast(orientation), &into);
        try testing.expectEqualSlices(u32, rows, &into);
    }
    // A row with room past its pixels: only the pixels are read.
    var wide: [4 * height]u32 = @splat(99);
    for (0..height) |y| for (0..width) |x| {
        wide[y * 4 + x] = @intCast(10 * y + x);
    };
    var into: [width * height]u32 = undefined;
    pixels.turnInto(&wide, 4, width, height, 6, &into);
    try testing.expectEqualSlices(u32, want[5], &into);
}
