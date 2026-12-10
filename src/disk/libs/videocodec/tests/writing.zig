// SPDX-License-Identifier: MIT
//! videocodec.library's host tests of films written: h264.vcodec's
//! encoder through its module calls, and OpenVideoWriter's films - on
//! the rig videocodec.zig makes, the files on its RAM disk - read back
//! with OpenVideoStream and decoded by h264.vcodec's decoder.
//!
//! The pictures are made here, smooth patterns that move from frame to
//! frame, in memory of the test's own (`testing.allocator`). A film at
//! QP 22 comes back within 40 dB of them; one at an average bit rate
//! within a sixth of it; pictures of red, green and blue at QP 10 come
//! back in red, green and blue within a few steps.
//!
//! With VIDEO_WRITE_DIR set, the films are left there too, for ffprobe
//! and ffmpeg.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const vp = sdk.videoparse;
const media = sdk.media;
const rtg = sdk.rtg;
const utility = sdk.utility;
const videocodec_tests = @import("videocodec.zig");
const h264_init = @import("../../codecs/h264/h264_init.zig");
const mjpeg_init = @import("../../codecs/mjpeg/mjpeg_init.zig");
const _codec = @import("../codec/_codec.zig");
const Rig = videocodec_tests.Rig;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

test {
    _ = @import("../writer/_writer.zig");
    _ = @import("../writer/writevideopicture.zig");
}

// --- pictures ---------------------------------------------------------------------

/// An I420 picture of the test's own memory.
const Picture = struct {
    width: u32,
    height: u32,
    planes: []u8,

    fn make(width: u32, height: u32) !Picture {
        return .{ .width = width, .height = height, .planes = try allocator.alloc(u8, width * height * 3 / 2) };
    }

    fn free(picture: *Picture) void {
        allocator.free(picture.planes);
    }

    fn y(picture: *const Picture) []u8 {
        return picture.planes[0 .. picture.width * picture.height];
    }

    fn cb(picture: *const Picture) []u8 {
        return picture.planes[picture.width * picture.height ..][0 .. picture.width * picture.height / 4];
    }

    fn cr(picture: *const Picture) []u8 {
        return picture.planes[picture.width * picture.height * 5 / 4 ..][0 .. picture.width * picture.height / 4];
    }

    /// Frame `number` of the moving pattern, in video's range.
    fn draw(picture: *Picture, number: u32) void {
        const time: f64 = @floatFromInt(number);
        const luma = picture.y();
        for (0..picture.height) |row| {
            for (0..picture.width) |column| {
                const across: f64 = @floatFromInt(column);
                const down: f64 = @floatFromInt(row);
                const value = 128 + 50 * @sin((across + 2 * time) / 11) * @cos((down + time) / 13) + 20 * @sin((across + down) / 23);
                luma[row * picture.width + column] = @intFromFloat(@round(value));
            }
        }
        const half = picture.width / 2;
        for (0..picture.height / 2) |row| {
            for (0..half) |column| {
                const across: f64 = @floatFromInt(column);
                const down: f64 = @floatFromInt(row);
                picture.cb()[row * half + column] = @intFromFloat(@round(128 + 30 * @sin((across + time) / 9)));
                picture.cr()[row * half + column] = @intFromFloat(@round(128 + 30 * @cos((down - time) / 10)));
            }
        }
    }

    /// The picture as a frame to write, shown at `time`.
    fn frame(picture: *const Picture, time: i64) vc.VideoFrame {
        return .{
            .picture = .{
                .y = picture.y().ptr,
                .cb = picture.cb().ptr,
                .cr = picture.cr().ptr,
                .y_pitch = picture.width,
                .c_pitch = picture.width / 2,
                .layout = rtg.RTGYUV_I420,
                .matrix = rtg.RTGYUV_BT601,
            },
            .width = picture.width,
            .height = picture.height,
            .time = time,
        };
    }
};

/// The squared differences of a plane of a frame and one of ours.
fn squares(ours: [*]const u8, pitch: u32, reference: []const u8, width: usize, height: usize) u64 {
    var sum: u64 = 0;
    for (0..height) |row| {
        for (0..width) |column| {
            const difference = @as(i64, ours[row * pitch + column]) - reference[row * width + column];
            sum += @intCast(difference * difference);
        }
    }
    return sum;
}

/// A decoded frame's PSNR against the picture, all three planes.
fn psnr(frame: *const vc.VideoFrame, picture: *const Picture) f64 {
    const decoded = frame.picture;
    const width = picture.width;
    const height = picture.height;
    var sum = squares(decoded.y, decoded.y_pitch, picture.y(), width, height);
    sum += squares(decoded.cb, decoded.c_pitch, picture.cb(), width / 2, height / 2);
    sum += squares(decoded.cr.?, decoded.c_pitch, picture.cr(), width / 2, height / 2);
    if (sum == 0) return 99;
    const samples: f64 = @floatFromInt(picture.planes.len);
    const mean = @as(f64, @floatFromInt(sum)) / samples;
    return 10 * std.math.log10(255.0 * 255.0 / mean);
}

// --- the films ----------------------------------------------------------------------

/// What VIDEO_WRITE_DIR asks: what a test measured, as a line of text
/// in a file of its own there.
fn note(host_name: []const u8, comptime format: []const u8, values: anytype) !void {
    const dir = std.testing.environ.getPosix("VIDEO_WRITE_DIR") orelse return;
    var line: [256]u8 = undefined;
    const text = try std.fmt.bufPrint(&line, format ++ "\n", values);
    var path: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&path, "{s}/{s}", .{ dir, host_name });
    try std.Io.Dir.cwd().writeFile(std.testing.io, .{ .sub_path = full, .data = text });
}

/// What VIDEO_WRITE_DIR asks: a film written on the disk left on the
/// host.
fn leave(rig: *Rig, name: [*:0]const u8, host_name: []const u8) !void {
    const dir = std.testing.environ.getPosix("VIDEO_WRITE_DIR") orelse return;
    const dl = rig.dosLib();
    const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(fh);
    const bytes = try allocator.alloc(u8, 4 * 1024 * 1024);
    defer allocator.free(bytes);
    const got = dl.Read(fh, bytes.ptr, @intCast(bytes.len));
    try testing.expect(got > 0 and got < bytes.len);
    var path: [512]u8 = undefined;
    const full = try std.fmt.bufPrint(&path, "{s}/{s}", .{ dir, host_name });
    try std.Io.Dir.cwd().writeFile(std.testing.io, .{ .sub_path = full, .data = bytes[0..@intCast(got)] });
}

/// The size of a file on the disk.
fn fileSize(rig: *Rig, name: [*:0]const u8) !u64 {
    const dl = rig.dosLib();
    const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(fh);
    _ = dl.Seek(fh, 0, dos.OFFSET_END);
    return @intCast(dl.Seek(fh, 0, dos.OFFSET_BEGINNING));
}

/// A film of `count` frames of the pattern written with `tags` after the
/// name, size and rate: its writer's info at the end.
fn writeFilm(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32, more: []const utility.TagItem) !vc.VideoWriterInfo {
    const vcb = rig.vcb;
    var tags: [16]utility.TagItem = @splat(.{});
    tags[0] = .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) };
    tags[1] = .{ .tag = vc.VCA_Width, .data = width };
    tags[2] = .{ .tag = vc.VCA_Height, .data = height };
    @memcpy(tags[3..][0..more.len], more);
    var err: i32 = 0;
    const film = vcb.OpenVideoWriter(&tags, &err) orelse {
        std.debug.print("OpenVideoWriter: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoWriter;
    };
    var picture = try Picture.make(width, height);
    defer picture.free();
    for (0..count) |number| {
        picture.draw(@intCast(number));
        const frame = picture.frame(0);
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &frame));
    }
    var info: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(film, &info);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    return info;
}

/// A film read back: each frame's PSNR against the pattern at its
/// number, the worst of them, the frames counted, and their times at
/// the rate.
fn readFilm(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32, frame_us: i64) !f64 {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const film = rig.open(name, &err) orelse {
        std.debug.print("OpenVideoStream: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoFilm;
    };
    defer vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_H264, info.codec);
    try testing.expectEqual(width, info.width);
    try testing.expectEqual(height, info.height);
    var picture = try Picture.make(width, height);
    defer picture.free();
    var worst: f64 = 99;
    var number: u32 = 0;
    var frame: vc.VideoFrame = .{};
    while (true) {
        const decoded = vcb.DecodeVideoFrame(film, &frame);
        if (decoded == vc.VCERR_END) break;
        try testing.expectEqual(vc.VCERR_OK, decoded);
        defer vcb.ReleaseVideoFrame(film, &frame);
        try testing.expectEqual(@as(i64, number) * frame_us, frame.time);
        try testing.expectEqual(rtg.RTGYUV_LIMITED, frame.picture.range);
        picture.draw(number);
        worst = @min(worst, psnr(&frame, &picture));
        number += 1;
    }
    try testing.expectEqual(count, number);
    return worst;
}

// --- the tests ----------------------------------------------------------------------

test "h264.vcodec encodes: its record read by the parser - size, rate, colours - key pictures at the interval, a packet a frame, the end; Motion JPEG's encodes nothing" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    const vb: *VCodecBase = @ptrCast(sys.OpenLibrary(h264_init.LIBRARY_NAME, 1) orelse return error.NoModule);
    defer sys.CloseLibrary(vb.lib());

    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .qp = 26, .key_interval = 5, .matrix = 6, .range = 1 };
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 66), info.profile);
    try testing.expect(info.level >= 10);
    try testing.expectEqual(@as(u32, 0), info.delay);
    try testing.expectEqual(@as(u8, 6), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.range);
    const config = info.config.?[0..info.config_size];
    // An avcC: version 1, the profile, its compatibility (Constrained
    // Baseline's), the level, lengths of four bytes.
    try testing.expectEqual(@as(u8, 1), config[0]);
    try testing.expectEqual(@as(u8, 66), config[1]);
    try testing.expect(config[2] & 0x40 != 0);
    try testing.expectEqual(@as(u8, 0xFF), config[4]);

    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_H264, config.ptr, @intCast(config.len), null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);

    var picture = try Picture.make(64, 48);
    defer picture.free();
    var sequence: ?vp.VideoSequence = null;
    var shown: u32 = 0;
    for (0..12) |number| {
        picture.draw(@intCast(number));
        const frame = picture.frame(@as(i64, @intCast(number)) * 40_000);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &frame));
        // The packet waits to be taken: no room for another frame.
        try testing.expectEqual(vc.VCERR_FULL, vb.SendVEncoderFrame(encoder, &frame));
        var packet: media.MediaPacket = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(number % 5 == 0, packet.flags & media.MPKT_KEY != 0);
        try testing.expectEqual(frame.time, packet.pts);
        try testing.expectEqual(frame.time, packet.dts);
        try testing.expectEqual(@as(u32, 40_000), packet.duration);
        try testing.expectEqual(@as(u32, @intCast(number)), packet.index);
        try testing.expect(packet.size <= info.max_packet);
        try testing.expectEqual(vc.VCERR_NEED_DATA, vb.ReceiveVEncoderPacket(encoder, &packet));

        // The packet as a container would hand it to the parser.
        const given: vp.VideoPacket = .{ .data = packet.data, .bytes = packet.size, .flags = vp.VPPKT_ACCESS_UNIT, .time = packet.pts };
        try testing.expectEqual(vp.VPERR_OK, vpb.ParseVideoPacket(parser, &given));
        var event: vp.VideoEvent = .{};
        while (true) {
            const next = vpb.NextVideoEvent(parser, &event);
            if (next == vp.VPERR_NEED_DATA) break;
            try testing.expectEqual(vp.VPERR_OK, next);
            switch (event.kind) {
                vp.VPEV_SEQUENCE => sequence = event.sequence.?.*,
                vp.VPEV_SHOW => shown += 1,
                vp.VPEV_FREE => vpb.ReleaseVideoSlot(parser, event.slot),
                else => {},
            }
        }
    }
    const seen = sequence orelse return error.NoSequence;
    try testing.expectEqual(@as(u32, 64), seen.width);
    try testing.expectEqual(@as(u32, 48), seen.height);
    // Two ticks a frame: 50 ticks a second of two each.
    try testing.expectEqual(@as(u32, 50), seen.rate_num);
    try testing.expectEqual(@as(u32, 2), seen.rate_den);
    try testing.expectEqual(@as(u8, 6), seen.matrix);
    try testing.expectEqual(@as(u8, 6), seen.transfer);
    try testing.expect(!seen.full_range);
    try testing.expectEqual(@as(u32, 0), seen.reorder);
    // Each picture shown as it came: nothing is held back.
    try testing.expectEqual(@as(u32, 12), shown);

    // The end: nothing more to take, and no frame after it.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, null));
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(vc.VCERR_END, vb.ReceiveVEncoderPacket(encoder, &packet));
    const late = picture.frame(480_000);
    try testing.expectEqual(vc.VCERR_END, vb.SendVEncoderFrame(encoder, &late));

    // Another size, a QP past 51, a codec of another module.
    var small = try Picture.make(32, 32);
    defer small.free();
    const second = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(second);
    small.draw(0);
    const wrong = small.frame(0);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderFrame(second, &wrong));
    var coarse = params;
    coarse.qp = 52;
    try testing.expect(vb.OpenVEncoder(&coarse, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    var elsewhere = params;
    elsewhere.codec = vc.VCODEC_H265;
    try testing.expect(vb.OpenVEncoder(&elsewhere, &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);

    const mjpeg: *VCodecBase = @ptrCast(sys.OpenLibrary(mjpeg_init.LIBRARY_NAME, 1) orelse return error.NoModule);
    defer sys.CloseLibrary(mjpeg.lib());
    var mjpeg_params = params;
    mjpeg_params.codec = vc.VCODEC_MJPEG;
    try testing.expect(mjpeg.OpenVEncoder(&mjpeg_params, &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
}

test "a film written at QP 22 and read back: every frame within 40 dB of its picture, at its time; what wrote it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;
    const count = 30;
    const written = try writeFilm(&rig, "WORK:qp.mp4", width, height, count, &.{
        .{ .tag = vc.VCA_QP, .data = 22 },
        .{ .tag = vc.VCA_KeyInterval, .data = 10 },
        .{ .tag = media.MDA_Title, .data = @intFromPtr("Pattern") },
    });
    try testing.expectEqualStrings(h264_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, written.kind);
    try testing.expectEqual(@as(u32, h264_init.LIBRARY_REVISION), written.revision);
    try testing.expectEqual(vc.VCODEC_H264, written.codec);
    try testing.expectEqual(@as(u32, 66), written.profile);
    try testing.expectEqual(@as(u32, count), written.frames);
    try testing.expectEqual(@as(u32, count), written.packets);
    try testing.expectEqual(@as(u32, 3), written.keys);
    try testing.expect(written.bytes > 0 and written.bytes < try fileSize(&rig, "WORK:qp.mp4"));
    try leave(&rig, "WORK:qp.mp4", "qp22.mp4");
    const worst = try readFilm(&rig, "WORK:qp.mp4", width, height, count, 40_000);
    try note("qp22.txt", "QP 22: worst PSNR {d:.2} dB, {d} bytes of pictures, {d} key", .{ worst, written.bytes, written.keys });
    try testing.expect(worst >= 40);

    // The track says the size, the rate and the colours.
    var err: i32 = 0;
    const film = rig.open("WORK:qp.mp4", &err) orelse return error.NoFilm;
    defer rig.vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    rig.vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(@as(u32, count), info.frames);
    try testing.expectEqual(@as(u64, count * 40_000), info.duration);
    try testing.expectEqualStrings("Pattern", std.mem.sliceTo(&info.title, 0));
    var track: media.MediaTrack = .{};
    try testing.expect(rig.vcb.GetVideoTrack(film, 0, &track) >= 0);
    try testing.expectEqual(@as(u8, 6), track.matrix);
    try testing.expectEqual(@as(u8, 1), track.range);
}

test "at an average bit rate: the film within a sixth of it; in Matroska, frames at their own times" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;
    const count = 100;
    const bit_rate = 150_000;
    const written = try writeFilm(&rig, "WORK:rate.mp4", width, height, count, &.{
        .{ .tag = vc.VCA_BitRate, .data = bit_rate },
        .{ .tag = vc.VCA_RateNum, .data = 25 },
    });
    try leave(&rig, "WORK:rate.mp4", "rate.mp4");
    const seconds = @as(f64, count) / 25;
    const rate = @as(f64, @floatFromInt(written.bytes * 8)) / seconds;
    const rate_worst = try readFilm(&rig, "WORK:rate.mp4", width, height, count, 40_000);
    try note("rate.txt", "average {d}: {d:.0} bit/s over {d:.1} s, worst PSNR {d:.2} dB", .{ bit_rate, rate, seconds, rate_worst });
    try testing.expect(@abs(rate - bit_rate) < bit_rate / 6.0);
    try testing.expect(rate_worst > 30);

    // Matroska, the frames' own times: 30000/1001 a second, kept to the
    // millisecond Matroska counts in.
    const vcb = rig.vcb;
    var err: i32 = 0;
    const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:times.mkv") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
        .{ .tag = vc.VCA_Width, .data = width },
        .{ .tag = vc.VCA_Height, .data = height },
        .{ .tag = vc.VCA_RateNum, .data = 30000 },
        .{ .tag = vc.VCA_RateDen, .data = 1001 },
        .{ .tag = vc.VCA_FrameTimes, .data = 1 },
        .{},
    }, &err) orelse return error.NoWriter;
    var picture = try Picture.make(width, height);
    defer picture.free();
    const start: i64 = 5_000_000;
    for (0..10) |number| {
        picture.draw(@intCast(number));
        const frame = picture.frame(start + @as(i64, @intCast(number)) * 33_367);
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &frame));
    }
    // A time that does not rise is refused, the film as it was.
    const again = picture.frame(start);
    try testing.expectEqual(vc.VCERR_CORRUPT, vcb.WriteVideoFrame(film, &again));
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    try leave(&rig, "WORK:times.mkv", "times.mkv");
    const back = rig.open("WORK:times.mkv", &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(back);
    var frame: vc.VideoFrame = .{};
    var number: u32 = 0;
    while (vcb.DecodeVideoFrame(back, &frame) == vc.VCERR_OK) : (number += 1) {
        defer vcb.ReleaseVideoFrame(back, &frame);
        const want = @as(i64, number) * 33_367;
        try testing.expect(@abs(frame.time - want) <= 1000);
    }
    try testing.expectEqual(@as(u32, 10), number);
}

/// Red, green and blue of a pixel of the colourful pattern.
fn rgbAt(column: usize, row: usize) [3]u8 {
    const across: f64 = @floatFromInt(column);
    const down: f64 = @floatFromInt(row);
    return .{
        @intFromFloat(@round(128 + 90 * @sin(across / 17) * @cos(down / 23))),
        @intFromFloat(@round(128 + 80 * @cos((across + down) / 29))),
        @intFromFloat(@round(128 + 90 * @sin((across - down) / 19))),
    };
}

/// A decoded sample's red, green and blue: BT.709's matrix, video's
/// range.
fn rgbOf(luma: u8, blue_difference: u8, red_difference: u8) [3]f64 {
    const ys = (@as(f64, @floatFromInt(luma)) - 16) * 255 / 219;
    const pb = (@as(f64, @floatFromInt(blue_difference)) - 128) * 255 / 224;
    const pr = (@as(f64, @floatFromInt(red_difference)) - 128) * 255 / 224;
    const kr = 0.2126;
    const kb = 0.0722;
    const kg = 1 - kr - kb;
    const red = ys + 2 * (1 - kr) * pr;
    const blue = ys + 2 * (1 - kb) * pb;
    const green = (ys - kr * red - kb * blue) / kg;
    return .{ red, green, blue };
}

test "pictures of red, green and blue written at QP 10: read back in red, green and blue within a few steps; formats refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const vcb = rig.vcb;
    const width = 128;
    const height = 96;
    var err: i32 = 0;
    const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:rgb.mp4") },
        .{ .tag = vc.VCA_Width, .data = width },
        .{ .tag = vc.VCA_Height, .data = height },
        .{ .tag = vc.VCA_QP, .data = 10 },
        .{ .tag = vc.VCA_Matrix, .data = rtg.RTGYUV_BT709 },
        .{},
    }, &err) orelse return error.NoWriter;
    const pixels = try allocator.alloc(u8, width * height * 4);
    defer allocator.free(pixels);
    for (0..height) |row| {
        for (0..width) |column| {
            const rgb = rgbAt(column, row);
            pixels[(row * width + column) * 4 ..][0..4].* = .{ rgb[2], rgb[1], rgb[0], 255 };
        }
    }
    var surface: rtg.Surface = .{ .pixels = pixels.ptr, .width = width, .height = height, .pitch = width * 4, .size_bytes = pixels.len, .format = .bgra32 };
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoPicture(film, &surface, 0));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoPicture(film, &surface, 0));
    // A format it does not convert, another size: refused, the film as
    // it was.
    var indexed = surface;
    indexed.format = .indexed8;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoPicture(film, &indexed, 0));
    var narrow = surface;
    narrow.width = width - 2;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoPicture(film, &narrow, 0));
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    try leave(&rig, "WORK:rgb.mp4", "rgb.mp4");

    const back = rig.open("WORK:rgb.mp4", &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(back);
    var track: media.MediaTrack = .{};
    try testing.expect(vcb.GetVideoTrack(back, 0, &track) >= 0);
    try testing.expectEqual(@as(u8, 1), track.matrix);
    var frame: vc.VideoFrame = .{};
    var frames: u32 = 0;
    while (vcb.DecodeVideoFrame(back, &frame) == vc.VCERR_OK) : (frames += 1) {
        defer vcb.ReleaseVideoFrame(back, &frame);
        const decoded = frame.picture;
        try testing.expectEqual(rtg.RTGYUV_BT709, decoded.matrix);
        var sum: f64 = 0;
        var worst: f64 = 0;
        for (0..height) |row| {
            for (0..width) |column| {
                const got = rgbOf(decoded.y[row * decoded.y_pitch + column], decoded.cb[row / 2 * decoded.c_pitch + column / 2], decoded.cr.?[row / 2 * decoded.c_pitch + column / 2]);
                const want = rgbAt(column, row);
                for (got, want) |channel, expected| {
                    const difference = @abs(channel - @as(f64, @floatFromInt(expected)));
                    sum += difference * difference;
                    worst = @max(worst, difference);
                }
            }
        }
        const mean = sum / (width * height * 3);
        const ratio = 10 * std.math.log10(255.0 * 255.0 / mean);
        try note("rgb.txt", "RGB at QP 10: PSNR {d:.2} dB, worst {d:.1} steps", .{ ratio, worst });
        try testing.expect(ratio >= 38);
        try testing.expect(worst <= 16);
    }
    try testing.expectEqual(@as(u32, 2), frames);
}

test "what OpenVideoWriter refuses, and a frame refused while the film goes on" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const vcb = rig.vcb;
    var err: i32 = 0;
    // Nowhere to write to; no size; a codec nothing here encodes; a QP
    // the encoder does not take.
    try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{},
    }, &err) == null);
    try testing.expectEqual(vc.VCERR_OPEN, err);
    try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:none.mp4") },
        .{},
    }, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:none.mp4") },
        .{ .tag = vc.VCA_Codec, .data = vc.VCODEC_AV1 },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{},
    }, &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:none.mp4") },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_QP, .data = 60 },
        .{},
    }, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    // None of them left a file behind.
    try testing.expect(rig.dosLib().Lock("WORK:none.mp4", dos.ACCESS_READ) == null);

    // A frame of another size refused; the film goes on.
    const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:two.mp4") },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{},
    }, &err) orelse return error.NoWriter;
    var picture = try Picture.make(64, 48);
    defer picture.free();
    var small = try Picture.make(32, 32);
    defer small.free();
    picture.draw(0);
    small.draw(0);
    const frame = picture.frame(0);
    const wrong = small.frame(0);
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &frame));
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoFrame(film, &wrong));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &frame));
    var info: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(film, &info);
    try testing.expectEqual(@as(u32, 2), info.frames);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(null));
    try testing.expectEqualStrings("it could not be written", std.mem.span(vcb.VideoErrorText(vc.VCERR_WRITE)));
}
