//! Tests of `TilePixelArray`'s seams (since 0.71): copies made larger
//! that meet mix the pixels at their edges with the next copy's, as
//! Chrome 159 filters a repeated background (Skia's repeat tile mode);
//! spaced copies, a side drawn once and unsmoothed copies keep their own
//! edge pixels.

const std = @import("std");
const sdk = @import("sdk");
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const testing = std.testing;
const lib = @import("../graphics.zig");
const kexec = @import("../../exec/exec.zig");

const wide = 200;
const tall = 50;
const pitch = wide * 4;

/// Red, blue over green, yellow: the picture Chrome was measured with.
const quad = [4]u32{ 0xFFFF_0000, 0xFF00_00FF, 0xFF00_FF00, 0xFFFF_FF00 };

fn draw(gb: anytype, into: *[pitch * tall]u8, tiling: graphics.Tiling, smooth: bool) !void {
    @memset(into, 0xFF);
    var surface = rtg.Surface{ .pixels = into, .width = wide, .height = tall, .pitch = pitch, .size_bytes = into.len, .format = .bgra32 };
    const rp = lib.base(gb).CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_Smooth, .data = @intFromBool(smooth) },
        .{},
    }) orelse return error.NoRastPort;
    defer lib.base(gb).FreeRastPort(rp);
    const src = graphics.Rect{ .max_x = 2, .max_y = 2 };
    const pixels: [*]const u8 = @ptrCast(&quad);
    lib.base(gb).TilePixelArray(rp, pixels, 2 * 4, @intFromEnum(rtg.bitmaps.PixelFormat.bgra32), &src, &tiling, &.{ .max_x = wide, .max_y = tall });
}

fn at(from: *const [pitch * tall]u8, x: usize, y: usize) u32 {
    return std.mem.readInt(u32, from[y * pitch + x * 4 ..][0..4], .little) & 0x00FF_FFFF;
}

const u = 64;

/// Each of a colour's three channels within 2 of Chrome's.
fn near(chrome: u32, ours: u32) !void {
    var shift: u5 = 0;
    while (shift <= 16) : (shift += 8) {
        const a: i32 = @intCast(chrome >> shift & 0xFF);
        const b: i32 = @intCast(ours >> shift & 0xFF);
        if (@abs(a - b) > 2) {
            std.debug.print("Chrome {x:0>6}, ours {x:0>6}\n", .{ chrome, ours });
            return error.TestExpectedEqual;
        }
    }
}

test "TilePixelArray (0.71): copies of 40 pixels that meet across mix red and blue at the seams, as Chrome 159 draws background-repeat: repeat-x; down they keep their edges" {
    const gb = try lib.setUp();
    defer kexec.deinit();
    var shown: [pitch * tall]u8 align(64) = undefined;
    try draw(gb, &shown, .{ .width = 40 * u, .height = 40 * u, .step_x = 40 * u }, true);
    // Chrome 159 on either side of the seam at 40: 0x790086, 0x860079.
    const left = at(&shown, 39, 0);
    const right = at(&shown, 40, 0);
    try near(0x790086, left);
    try near(0x860079, right);
    // Every copy alike, the first's left edge mixed too.
    try testing.expectEqual(left, at(&shown, 79, 0));
    try testing.expectEqual(right, at(&shown, 0, 0));
    try testing.expectEqual(at(&shown, 20, 10), at(&shown, 60, 10));
    // Down, one copy: its bottom row green into yellow, no red.
    try testing.expectEqual(@as(u32, 0), at(&shown, 39, 39) & 0xFF);
    try testing.expect(at(&shown, 5, 39) & 0xFF == 0 and at(&shown, 5, 39) >> 8 & 0xFF == 0xFF);
}

test "TilePixelArray (0.71): spaced copies and unsmoothed ones keep their own edge pixels" {
    const gb = try lib.setUp();
    defer kexec.deinit();
    var shown: [pitch * tall]u8 align(64) = undefined;
    // Room between: the copy's right edge blue alone.
    try draw(gb, &shown, .{ .width = 40 * u, .height = 40 * u, .step_x = 50 * u }, true);
    try testing.expectEqual(@as(u32, 0x0000FF), at(&shown, 39, 0));
    try testing.expectEqual(@as(u32, 0xFF0000), at(&shown, 0, 0));
    // Meeting but not smooth: the nearest pixel.
    try draw(gb, &shown, .{ .width = 40 * u, .height = 40 * u, .step_x = 40 * u }, false);
    try testing.expectEqual(@as(u32, 0x0000FF), at(&shown, 39, 0));
    try testing.expectEqual(@as(u32, 0xFF0000), at(&shown, 40, 0));
}

test "TilePixelArray (0.71): copies that meet both ways mix all four colours at a corner, as background-repeat: repeat" {
    const gb = try lib.setUp();
    defer kexec.deinit();
    var shown: [pitch * tall]u8 align(64) = undefined;
    try draw(gb, &shown, .{ .width = 40 * u, .height = 40 * u, .step_x = 40 * u, .step_y = 40 * u }, true);
    // Chrome 159 at the corner where four copies meet, mixed in 16ths.
    try near(0x7f7f3f, at(&shown, 40, 40));
    try near(0x818f3e, at(&shown, 39, 39));
    // Blue along the top row: 0x6f a pixel in, none at the middle of
    // its pixel.
    try near(0x6f, at(&shown, 1, 10) & 0xFF);
    try near(0x00, at(&shown, 10, 10) & 0xFF);
    try testing.expectEqual(at(&shown, 40, 40), at(&shown, 0, 0));
}

test "TilePixelArray (0.71): a side one copy covers keeps its edges while copies that meet the other way mix, as Blink keeps such a side within its tile" {
    const gb = try lib.setUp();
    defer kexec.deinit();
    var shown: [pitch * tall]u8 align(64) = undefined;
    // Repeated both ways, but one copy 50 tall covers all 50 rows.
    try draw(gb, &shown, .{ .width = 50 * u, .height = 50 * u, .step_x = 50 * u, .step_y = 50 * u }, true);
    // Its bottom row green into yellow, no red or blue from the top.
    try testing.expectEqual(@as(u32, 0x00FF00), at(&shown, 12, 49));
    try testing.expectEqual(@as(u32, 0), at(&shown, 49, 49) & 0xFF);
    // Across, copies still mix at the seams.
    try testing.expect(at(&shown, 49, 0) >> 16 & 0xFF > 0x40 and at(&shown, 49, 0) & 0xFF > 0x40);
    try testing.expectEqual(at(&shown, 49, 0), at(&shown, 99, 0));
}
