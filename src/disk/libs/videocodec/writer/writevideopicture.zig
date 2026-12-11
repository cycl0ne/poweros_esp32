// SPDX-License-Identifier: MIT
//! WriteVideoPicture: a picture of red, green and blue converted to the
//! encoder's NV12, encoded and written.
//!
//! The conversion is the one the stream says it was made with: the
//! writer's matrix (BT.601, BT.709 or BT.2020) and range, in whole
//! numbers scaled by 65536. Each pixel's brightness is its own; its
//! colour is taken for each two by two pixels where H.264 and HEVC place
//! it unless a stream says otherwise (chroma_sample_loc_type 0): beside
//! the left pixel of a pair and between the two rows, so the three
//! pixels around it across are weighed 1, 2, 1 and the two rows alike.
//! A large picture is converted in bands on every core (`ShareWork`).

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// What each plane's rows start on.
const plane_alignment = 16;

/// A picture of this many pixels or more is converted on every core.
const share_least: u64 = 64 * 1024;
/// The most bands a picture is cut into.
const most_bands: u32 = 8;

/// Converts a picture of red, green and blue to the film's pictures,
/// encodes it and writes it into the film.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteVideoPicture(base: *VideoCodecBase, writer: *vc.VideoWriter, picture: *const rtg.Surface, time: i64) i32
/// ```
///
/// SINCE: 1.15. LVO -84.
///
/// INPUTS:
/// - `writer`: what OpenVideoWriter made.
/// - `picture`: the pixels, their pitch and format, and the size - the
///   film's. The formats: `rgba32`, `bgra32`, `rgb24`, `bgr24`,
///   `rgb565`, `argb1555` and `gray8`, as a buffer of that format holds
///   its pixels; the coverage of `rgba32`, `bgra32` and `argb1555` is not
///   read.
/// - `time`: when it is shown, in microseconds, read where the writer
///   takes the frames' times (`VCA_FrameTimes`).
///
/// RESULT:
/// VCERR_OK; VCERR_UNSUPPORTED for a format it does not convert, another
/// size, or no pixels; VCERR_NOMEMORY without memory for the picture
/// converted - and what WriteVideoFrame answers.
///
/// BEHAVIOR:
/// The picture is converted to NV12 into planes the writer keeps, by the
/// matrix and range it was opened with (`VCA_Matrix`, `VCA_Range`; by
/// default BT.709 at 720 rows and more, BT.601 below, video's range),
/// then written as WriteVideoFrame writes a frame. The brightness is each
/// pixel's; the colour is each two by two pixels', at the place H.264
/// gives it without a word in the stream: beside the left pixel of a
/// pair, between its two rows. A picture of 64K pixels or more is
/// converted on every core.
///
/// CONTEXT:
/// - Waits: yes, on the file - and for the cores converting the bands.
/// - Interrupts: no.
/// - Locks: no spinlock may be held, nor a semaphore a band would need.
/// - Process: a process for a file; a task will do with MDA_WriteFunc.
///
/// OWNERSHIP:
/// The picture is the caller's again when the call returns. The planes it
/// is converted into are the writer's, made at the first picture - a
/// picture and a half of bytes - and freed with it.
///
/// NOTES:
/// A buffer's head is a surface: an `rtg.RtgBitMap` - a screen's - is
/// handed over as it is.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteVideoFrame`, `OpenVideoWriter`
///
/// EXAMPLES:
/// ```zig
/// // A bitmap of the film's size, drawn into for each frame.
/// const picture = gfx.AllocBitMapTagList(&[_]utility.TagItem{
///     .{ .tag = graphics.BMTAG_Width, .data = 1280 },
///     .{ .tag = graphics.BMTAG_Height, .data = 720 },
///     .{},
/// }) orelse return;
/// defer gfx.FreeBitMap(picture);
/// // ... drawn ...
/// const wrote = vcb.WriteVideoPicture(copy, picture, 0);
/// ```
pub fn WriteVideoPicture(_: *VideoCodecBase, writer: *vc.VideoWriter, picture: *const rtg.Surface, time: i64) i32 {
    const film = _writer.of(writer);
    if (film.broken != vc.VCERR_OK) return film.broken;
    const pixels = picture.pixels orelse return vc.VCERR_UNSUPPORTED;
    if (picture.width != film.width or picture.height != film.height) return vc.VCERR_UNSUPPORTED;
    switch (picture.format) {
        .rgba32, .bgra32, .rgb24, .bgr24, .rgb565, .argb1555, .gray8 => {},
        else => return vc.VCERR_UNSUPPORTED,
    }
    const y_pitch = (film.width + plane_alignment - 1) & ~@as(u32, plane_alignment - 1);
    const luma = @as(usize, y_pitch) * film.height;
    const size = luma + luma / 2;
    if (film.planes == null) {
        film.planes = @ptrCast(film.sys.AllocVec(size, exec.MEMF_ANY) orelse return vc.VCERR_NOMEMORY);
        film.planes_size = size;
    }
    const planes = film.planes.?;
    const job: Job = .{
        .pixels = pixels,
        .pitch = picture.pitch,
        .format = picture.format,
        .width = film.width,
        .height = film.height,
        .y = planes,
        .c = planes + luma,
        .y_pitch = y_pitch,
        .weights = weightsFor(film.matrix, film.range),
    };
    const pairs = film.height / 2;
    if (@as(u64, film.width) * film.height < share_least or pairs < 2) {
        job.rows(0, pairs);
    } else {
        _ = film.sys.ShareWork(&band, @constCast(&job), @min(pairs, most_bands));
    }
    const frame: vc.VideoFrame = .{
        .picture = .{
            .y = planes,
            .cb = planes + luma,
            .y_pitch = y_pitch,
            .c_pitch = y_pitch,
            .layout = rtg.RTGYUV_NV12,
            .matrix = film.matrix,
            .range = film.range,
        },
        .width = film.width,
        .height = film.height,
        .time = time,
    };
    return _writer.send(film, &frame);
}

/// One band of the picture, ShareWork's: as many pairs of rows each.
fn band(data: ?*anyopaque, part: u32, parts: u32) callconv(.c) void {
    const job: *const Job = @ptrCast(@alignCast(data.?));
    const pairs = job.height / 2;
    const first = @as(u64, pairs) * part / parts;
    const end = @as(u64, pairs) * (part + 1) / parts;
    job.rows(@intCast(first), @intCast(end));
}

/// What Y, Cb and Cr are made of red, green and blue, in 65536ths: each
/// one's three weights, and Y's offset.
const Weights = struct {
    y: [3]i32,
    y_offset: i32,
    cb: [3]i32,
    cr: [3]i32,
};

/// The weights of a matrix (its red and blue shares of the brightness)
/// in a range: video's 16 to 235 and 16 to 240, or the whole byte.
fn weightsOf(comptime kr: f64, comptime kb: f64, comptime full: bool) Weights {
    const kg = 1.0 - kr - kb;
    const y_scale: f64 = if (full) 1.0 else 219.0 / 255.0;
    const c_scale: f64 = if (full) 1.0 else 224.0 / 255.0;
    const one = 65536.0;
    return .{
        .y = .{ fixed(kr * y_scale * one), fixed(kg * y_scale * one), fixed(kb * y_scale * one) },
        .y_offset = if (full) 0 else 16,
        .cb = .{ fixed(-kr / (2 * (1 - kb)) * c_scale * one), fixed(-kg / (2 * (1 - kb)) * c_scale * one), fixed(0.5 * c_scale * one) },
        .cr = .{ fixed(0.5 * c_scale * one), fixed(-kg / (2 * (1 - kr)) * c_scale * one), fixed(-kb / (2 * (1 - kr)) * c_scale * one) },
    };
}

fn fixed(comptime value: f64) i32 {
    return @intFromFloat(@round(value));
}

/// BT.601's, BT.709's and BT.2020's weights, in video's range and the
/// whole byte's.
const all_weights = [3][2]Weights{
    .{ weightsOf(0.299, 0.114, false), weightsOf(0.299, 0.114, true) },
    .{ weightsOf(0.2126, 0.0722, false), weightsOf(0.2126, 0.0722, true) },
    .{ weightsOf(0.2627, 0.0593, false), weightsOf(0.2627, 0.0593, true) },
};

fn weightsFor(matrix: u8, range: u8) *const Weights {
    const which: usize = switch (matrix) {
        rtg.RTGYUV_BT709 => 1,
        rtg.RTGYUV_BT2020 => 2,
        else => 0,
    };
    return &all_weights[which][if (range == rtg.RTGYUV_FULL) 1 else 0];
}

/// A picture to convert, and where it goes.
const Job = struct {
    pixels: [*]const u8,
    pitch: u32,
    format: rtg.PixelFormat,
    width: u32,
    height: u32,
    y: [*]u8,
    c: [*]u8,
    y_pitch: u32,
    weights: *const Weights,

    /// Pairs of rows `first` up to `end`, the format known when the code
    /// is built.
    fn rows(job: *const Job, first: u32, end: u32) void {
        switch (job.format) {
            inline .rgba32, .bgra32, .rgb24, .bgr24, .rgb565, .argb1555, .gray8 => |format| job.rowsAs(format, first, end),
            else => {},
        }
    }

    fn rowsAs(job: *const Job, comptime format: rtg.PixelFormat, first: u32, end: u32) void {
        const weights = job.weights;
        var pair = first;
        while (pair < end) : (pair += 1) {
            const top = job.pixels + @as(usize, 2 * pair) * job.pitch;
            const bottom = top + job.pitch;
            const y_top = job.y + @as(usize, 2 * pair) * job.y_pitch;
            const y_bottom = y_top + job.y_pitch;
            const c_row = job.c + @as(usize, pair) * job.y_pitch;
            var x: u32 = 0;
            while (x < job.width) : (x += 2) {
                const top_left = colourAt(format, top, x);
                const top_right = colourAt(format, top, x + 1);
                const bottom_left = colourAt(format, bottom, x);
                const bottom_right = colourAt(format, bottom, x + 1);
                y_top[x] = brightness(weights, top_left);
                y_top[x + 1] = brightness(weights, top_right);
                y_bottom[x] = brightness(weights, bottom_left);
                y_bottom[x + 1] = brightness(weights, bottom_right);
                // The pixels before the pair, its own repeated at the
                // left edge.
                const left = if (x == 0) x else x - 1;
                const top_before = colourAt(format, top, left);
                const bottom_before = colourAt(format, bottom, left);
                var sum: [3]i32 = undefined;
                for (&sum, 0..) |*channel, which| {
                    channel.* = top_before[which] + bottom_before[which] + 2 * (top_left[which] + bottom_left[which]) +
                        top_right[which] + bottom_right[which];
                }
                c_row[x] = colour(&weights.cb, sum);
                c_row[x + 1] = colour(&weights.cr, sum);
            }
        }
    }
};

/// Red, green and blue of pixel `x` of a row, 0 to 255 each.
inline fn colourAt(comptime format: rtg.PixelFormat, row: [*]const u8, x: u32) [3]i32 {
    switch (format) {
        .rgba32 => return .{ row[4 * x], row[4 * x + 1], row[4 * x + 2] },
        .bgra32 => return .{ row[4 * x + 2], row[4 * x + 1], row[4 * x] },
        .rgb24 => return .{ row[3 * x], row[3 * x + 1], row[3 * x + 2] },
        .bgr24 => return .{ row[3 * x + 2], row[3 * x + 1], row[3 * x] },
        .rgb565 => {
            const word: i32 = @as(i32, row[2 * x]) | @as(i32, row[2 * x + 1]) << 8;
            const red = (word >> 11) & 0x1F;
            const green = (word >> 5) & 0x3F;
            const blue = word & 0x1F;
            return .{ (red << 3) | (red >> 2), (green << 2) | (green >> 4), (blue << 3) | (blue >> 2) };
        },
        .argb1555 => {
            const word: i32 = @as(i32, row[2 * x]) | @as(i32, row[2 * x + 1]) << 8;
            const red = (word >> 10) & 0x1F;
            const green = (word >> 5) & 0x1F;
            const blue = word & 0x1F;
            return .{ (red << 3) | (red >> 2), (green << 3) | (green >> 2), (blue << 3) | (blue >> 2) };
        },
        .gray8 => return .{ row[x], row[x], row[x] },
        else => unreachable,
    }
}

/// A pixel's Y.
inline fn brightness(weights: *const Weights, rgb: [3]i32) u8 {
    const value = ((weights.y[0] * rgb[0] + weights.y[1] * rgb[1] + weights.y[2] * rgb[2] + 32768) >> 16) + weights.y_offset;
    return @intCast(@max(0, @min(value, 255)));
}

/// Cb or Cr of a sum of colours weighed eight times over.
inline fn colour(weights: *const [3]i32, sum: [3]i32) u8 {
    const value = (weights[0] * sum[0] + weights[1] * sum[1] + weights[2] * sum[2] + (128 << 19) + (1 << 18)) >> 19;
    return @intCast(@max(0, @min(value, 255)));
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;

/// A picture converted on this task: its planes.
fn converted(format: rtg.PixelFormat, pixels: []const u8, pitch: u32, width: u32, height: u32, matrix: u8, range: u8, planes: []u8) void {
    const y_pitch = (width + plane_alignment - 1) & ~@as(u32, plane_alignment - 1);
    const job: Job = .{
        .pixels = pixels.ptr,
        .pitch = pitch,
        .format = format,
        .width = width,
        .height = height,
        .y = planes.ptr,
        .c = planes.ptr + y_pitch * height,
        .y_pitch = y_pitch,
        .weights = weightsFor(matrix, range),
    };
    job.rows(0, height / 2);
}

test "white, black and the primaries: video's range and the whole byte, BT.601 and BT.709" {
    // Two by two pixels of one colour each time, BGRA.
    const Case = struct { rgb: [3]u8, matrix: u8, range: u8, y: u8, cb: u8, cr: u8 };
    const cases = [_]Case{
        .{ .rgb = .{ 255, 255, 255 }, .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_LIMITED, .y = 235, .cb = 128, .cr = 128 },
        .{ .rgb = .{ 0, 0, 0 }, .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_LIMITED, .y = 16, .cb = 128, .cr = 128 },
        .{ .rgb = .{ 255, 0, 0 }, .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_LIMITED, .y = 81, .cb = 90, .cr = 240 },
        .{ .rgb = .{ 0, 0, 255 }, .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_LIMITED, .y = 41, .cb = 240, .cr = 110 },
        .{ .rgb = .{ 255, 0, 0 }, .matrix = rtg.RTGYUV_BT709, .range = rtg.RTGYUV_LIMITED, .y = 63, .cb = 102, .cr = 240 },
        .{ .rgb = .{ 0, 255, 0 }, .matrix = rtg.RTGYUV_BT709, .range = rtg.RTGYUV_LIMITED, .y = 173, .cb = 42, .cr = 26 },
        .{ .rgb = .{ 255, 255, 255 }, .matrix = rtg.RTGYUV_BT709, .range = rtg.RTGYUV_FULL, .y = 255, .cb = 128, .cr = 128 },
        .{ .rgb = .{ 255, 0, 0 }, .matrix = rtg.RTGYUV_BT601, .range = rtg.RTGYUV_FULL, .y = 76, .cb = 85, .cr = 255 },
    };
    for (cases) |case| {
        var pixels: [2 * 2 * 4]u8 = undefined;
        for (0..4) |index| pixels[index * 4 ..][0..4].* = .{ case.rgb[2], case.rgb[1], case.rgb[0], 255 };
        var planes: [16 * 3]u8 = @splat(0);
        converted(.bgra32, &pixels, 8, 2, 2, case.matrix, case.range, &planes);
        for (planes[0..2]) |sample| try testing.expectEqual(case.y, sample);
        for (planes[16..18]) |sample| try testing.expectEqual(case.y, sample);
        try testing.expectEqual(case.cb, planes[32]);
        try testing.expectEqual(case.cr, planes[33]);
    }
}

test "the formats read alike: the same picture in each, the same planes" {
    const width = 6;
    const height = 4;
    var rgb: [width * height][3]u8 = undefined;
    for (&rgb, 0..) |*pixel, index| pixel.* = .{ @intCast(index * 10 % 256), @intCast(255 - index * 7), @intCast(index * 23 % 256) };
    var reference: [16 * 6]u8 = @splat(0);
    var bytes: [width * height * 4]u8 = undefined;
    for (rgb, 0..) |pixel, index| bytes[index * 3 ..][0..3].* = pixel;
    converted(.rgb24, &bytes, width * 3, width, height, rtg.RTGYUV_BT709, rtg.RTGYUV_LIMITED, &reference);
    for (rgb, 0..) |pixel, index| bytes[index * 4 ..][0..4].* = .{ pixel[0], pixel[1], pixel[2], 0 };
    var planes: [16 * 6]u8 = @splat(0);
    converted(.rgba32, &bytes, width * 4, width, height, rtg.RTGYUV_BT709, rtg.RTGYUV_LIMITED, &planes);
    try testing.expectEqualSlices(u8, &reference, &planes);
    for (rgb, 0..) |pixel, index| bytes[index * 3 ..][0..3].* = .{ pixel[2], pixel[1], pixel[0] };
    @memset(&planes, 0);
    converted(.bgr24, &bytes, width * 3, width, height, rtg.RTGYUV_BT709, rtg.RTGYUV_LIMITED, &planes);
    try testing.expectEqualSlices(u8, &reference, &planes);
}

test "the colour of a pair: the pixels around its left one weighed 1, 2, 1, both rows alike" {
    // A grey ramp across, colour by a red edge: red at x = 2 alone.
    var pixels: [4 * 2 * 3]u8 = @splat(0);
    for (0..2) |row| pixels[row * 12 + 2 * 3] = 255;
    var planes: [16 * 3]u8 = @splat(0);
    converted(.rgb24, &pixels, 12, 4, 2, rtg.RTGYUV_BT601, rtg.RTGYUV_FULL, &planes);
    // The first pair's colour sees none of it; the second's a half: Cr
    // 128 + 0.5 * 127.5.
    try testing.expectEqual(@as(u8, 128), planes[33]);
    try testing.expectEqual(@as(u8, 192), planes[35]);
}
