// SPDX-License-Identifier: MIT
//! Host tests of MultiView 1.18's picture in picture window in the
//! film's shape (Chrome 159's `CalculateAndUpdateWindowBounds` and
//! `SizeRectToAspectRatio`) and of a download's words.

const std = @import("std");
const films = @import("../films.zig");
const download = @import("../download.zig");

const testing = std.testing;

test "a 4:3 film on 1920 by 1080: 384 by 288 at 1513, 769, as Chrome opens it" {
    const at = films.placed(1920, 1080, 21, .{ 320, 240 });
    try testing.expectEqual(@as(i32, 384), at.width);
    try testing.expectEqual(@as(i32, 288), at.height);
    try testing.expectEqual(@as(i32, 1513), at.left);
    try testing.expectEqual(@as(i32, 769), at.top);
}

test "a 16:9 film: 384 by 216, 24 in; a tall one as wide, its height its shape's" {
    const wide = films.placed(1920, 1080, 21, .{ 1280, 720 });
    try testing.expectEqual([4]i32{ 1512, 840, 384, 216 }, [4]i32{ wide.left, wide.top, wide.width, wide.height });
    // 9:16: 384 / 0.5625 = 682.7, rounded; (1536 + 397) / 2 * 2% = 19.
    const tall = films.placed(1920, 1080, 21, .{ 720, 1280 });
    try testing.expectEqual([4]i32{ 1517, 378, 384, 683 }, [4]i32{ tall.left, tall.top, tall.width, tall.height });
}

test "a shape held between Chrome's least and most: a very wide film no lower than 160" {
    const limits = films.Limits.of(1920, 1080, 21);
    // 4:1 from 384 wide would be 96 high: 160, and 640 wide from it.
    try testing.expectEqual([2]i32{ 640, 160 }, films.shaped(true, 4.0, 384, 211, limits));
    // Four fifths at the most: 1536 by 847 on this screen.
    try testing.expectEqual(@as(i32, 1536), limits.most_w);
    try testing.expectEqual(@as(i32, 847), limits.most_h);
    try testing.expectEqual([2]i32{ 1129, 847 }, films.shaped(false, 4.0 / 3.0, 1200, 847, limits));
}

test "a resize kept in shape: the side drawn out the more sets the other" {
    const limits = films.Limits.of(1920, 1080, 21);
    const aspect = films.aspectOf(.{ 320, 240 });
    // Drawn out sideways from 384 by 288 to 480 by 300: 480 by 360.
    try testing.expect(films.widthLeads(.{ 384, 288 }, .{ 480, 300 }));
    try testing.expectEqual([2]i32{ 480, 360 }, films.shaped(true, aspect, 480, 300, limits));
    // Drawn down to 400 by 400: the height sets it, 533 by 400.
    try testing.expect(!films.widthLeads(.{ 384, 288 }, .{ 400, 400 }));
    try testing.expectEqual([2]i32{ 533, 400 }, films.shaped(false, aspect, 400, 400, limits));
    // Already in shape: as it is.
    try testing.expectEqual([2]i32{ 384, 288 }, films.shaped(true, aspect, 384, 288, limits));
}

test "how far a download has come, in the bubble's words" {
    var room: [64]u8 = undefined;
    var n = download.progressText(&room, 1258291, 3565158);
    try testing.expectEqualStrings("1.2 of 3.4 MB", room[0..n]);
    n = download.progressText(&room, 655360, 0);
    try testing.expectEqualStrings("640 KB", room[0..n]);
    n = download.progressText(&room, 0, 512);
    try testing.expectEqualStrings("0 of 512 B", room[0..n]);
    n = download.progressText(&room, 300 << 10, 2 << 20);
    try testing.expectEqualStrings("0.3 of 2.0 MB", room[0..n]);
}

test "why a download failed, in the words of Chrome's bubble after \"Failed - \"" {
    try testing.expectEqualStrings("Network error", download.failureWords(.network));
    try testing.expectEqualStrings("File incomplete", download.failureWords(.incomplete));
    try testing.expectEqualStrings("No file", download.failureWords(.no_file));
    try testing.expectEqualStrings("Needs authorization", download.failureWords(.unauthorized));
    try testing.expectEqualStrings("Forbidden", download.failureWords(.forbidden));
    try testing.expectEqualStrings("Server problem", download.failureWords(.server));
    try testing.expectEqualStrings("Disk full", download.failureWords(.disk_full));
    try testing.expectEqualStrings("Insufficient permissions", download.failureWords(.denied));
    try testing.expectEqualStrings("Download error", download.failureWords(.file));
}
