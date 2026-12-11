// SPDX-License-Identifier: MIT
//! hevc.vcodec's encoder in the system: its module calls, on the rig
//! videocodec.library's tests make (videocodec/tests/videocodec.zig), and
//! films written as H.265 by videocodec.library's writer - an MP4 at a
//! fixed QP, a Matroska file at an average bit rate - read back with
//! OpenVideoStream and decoded by the module's own decoder.
//!
//! The pictures are made here, smooth patterns that move from frame to
//! frame, in memory of the test's own (`testing.allocator`). The module's
//! hvcC is read by videoparse.library, and its packets parsed as a
//! container hands them over: the size, the rate and the colours as they
//! were asked for, every picture shown as it came. The film at QP 22 comes
//! back within 40 dB of its pictures, the one at an average bit rate
//! within a sixth of it, each with as many pictures as went in, at their
//! times.
//!
//! With VIDEO_WRITE_DIR set, the films are left there too, as
//! `h265.mp4` and `h265.mkv`, for ffprobe and ffmpeg, beside a line each
//! of what was measured.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const vp = sdk.videoparse;
const media = sdk.media;
const rtg = sdk.rtg;
const utility = sdk.utility;
const videocodec_tests = @import("../../../videocodec/tests/videocodec.zig");
const hevc_init = @import("../hevc_init.zig");
const Rig = videocodec_tests.Rig;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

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

    fn luma(picture: *const Picture) []u8 {
        return picture.planes[0 .. picture.width * picture.height];
    }

    fn blue(picture: *const Picture) []u8 {
        return picture.planes[picture.width * picture.height ..][0 .. picture.width * picture.height / 4];
    }

    fn red(picture: *const Picture) []u8 {
        return picture.planes[picture.width * picture.height * 5 / 4 ..][0 .. picture.width * picture.height / 4];
    }

    /// Frame `number` of the moving pattern, in video's range.
    fn draw(picture: *Picture, number: u32) void {
        const time: f64 = @floatFromInt(number);
        const samples = picture.luma();
        for (0..picture.height) |row| {
            for (0..picture.width) |column| {
                const across: f64 = @floatFromInt(column);
                const down: f64 = @floatFromInt(row);
                const value = 128 + 50 * @sin((across + 2 * time) / 11) * @cos((down + time) / 13) + 20 * @sin((across + down) / 23);
                samples[row * picture.width + column] = @intFromFloat(@round(value));
            }
        }
        const half = picture.width / 2;
        for (0..picture.height / 2) |row| {
            for (0..half) |column| {
                const across: f64 = @floatFromInt(column);
                const down: f64 = @floatFromInt(row);
                picture.blue()[row * half + column] = @intFromFloat(@round(128 + 30 * @sin((across + time) / 9)));
                picture.red()[row * half + column] = @intFromFloat(@round(128 + 30 * @cos((down - time) / 10)));
            }
        }
    }

    /// The picture as a frame to write, shown at `time`.
    fn frame(picture: *const Picture, time: i64) vc.VideoFrame {
        return .{
            .picture = .{
                .y = picture.luma().ptr,
                .cb = picture.blue().ptr,
                .cr = picture.red().ptr,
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
fn psnr(decoded_frame: *const vc.VideoFrame, picture: *const Picture) f64 {
    const decoded = decoded_frame.picture;
    const width = picture.width;
    const height = picture.height;
    var sum = squares(decoded.y, decoded.y_pitch, picture.luma(), width, height);
    sum += squares(decoded.cb, decoded.c_pitch, picture.blue(), width / 2, height / 2);
    sum += squares(decoded.cr.?, decoded.c_pitch, picture.red(), width / 2, height / 2);
    if (sum == 0) return 99;
    const samples: f64 = @floatFromInt(picture.planes.len);
    const mean = @as(f64, @floatFromInt(sum)) / samples;
    return 10 * std.math.log10(255.0 * 255.0 / mean);
}

// --- the films --------------------------------------------------------------------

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

/// A film of `count` frames of the pattern written as H.265 with `more`
/// after the name, size and codec: its writer's info at the end.
fn writeFilm(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32, more: []const utility.TagItem) !vc.VideoWriterInfo {
    const vcb = rig.vcb;
    var tags: [16]utility.TagItem = @splat(.{});
    tags[0] = .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) };
    tags[1] = .{ .tag = vc.VCA_Width, .data = width };
    tags[2] = .{ .tag = vc.VCA_Height, .data = height };
    tags[3] = .{ .tag = vc.VCA_Codec, .data = vc.VCODEC_H265 };
    @memcpy(tags[4..][0..more.len], more);
    var err: i32 = 0;
    const film = vcb.OpenVideoWriter(&tags, &err) orelse {
        std.debug.print("OpenVideoWriter: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoWriter;
    };
    var picture = try Picture.make(width, height);
    defer picture.free();
    for (0..count) |number| {
        picture.draw(@intCast(number));
        const written = picture.frame(0);
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(film, &written));
    }
    var info: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(film, &info);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));
    return info;
}

/// A film read back as H.265 by hevc.vcodec: each frame's PSNR against
/// the pattern at its number, the worst of them, the frames counted, and
/// their times at the rate.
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
    try testing.expectEqual(vc.VCODEC_H265, info.codec);
    try testing.expectEqual(width, info.width);
    try testing.expectEqual(height, info.height);
    var picture = try Picture.make(width, height);
    defer picture.free();
    var worst: f64 = 99;
    var number: u32 = 0;
    var decoded: vc.VideoFrame = .{};
    while (true) {
        const result = vcb.DecodeVideoFrame(film, &decoded);
        if (result == vc.VCERR_END) break;
        try testing.expectEqual(vc.VCERR_OK, result);
        defer vcb.ReleaseVideoFrame(film, &decoded);
        try testing.expectEqual(@as(i64, number) * frame_us, decoded.time);
        try testing.expectEqual(rtg.RTGYUV_LIMITED, decoded.picture.range);
        picture.draw(number);
        worst = @min(worst, psnr(&decoded, &picture));
        number += 1;
    }
    try testing.expectEqual(count, number);
    var decoder: vc.VideoDecoderInfo = .{};
    vcb.GetVideoDecoder(film, &decoder);
    try testing.expectEqualStrings(hevc_init.LIBRARY_NAME, std.mem.sliceTo(&decoder.name, 0));
    return worst;
}

/// What wrote a film: hevc.vcodec, H.265 Main, a packet a frame.
fn expectWriter(written: *const vc.VideoWriterInfo, count: u32) !void {
    try testing.expectEqualStrings(hevc_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, written.kind);
    try testing.expectEqual(@as(u32, hevc_init.LIBRARY_REVISION), written.revision);
    try testing.expectEqual(vc.VCODEC_H265, written.codec);
    try testing.expectEqual(@as(u32, 1), written.profile);
    try testing.expectEqual(count, written.frames);
    try testing.expectEqual(count, written.packets);
}

// --- the tests --------------------------------------------------------------------

test "hevc.vcodec encodes: its hvcC read by the parser - size, rate, colours - IDR pictures at the interval, a packet a frame, the end; what it refuses" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    const vb: *VCodecBase = @ptrCast(sys.OpenLibrary(hevc_init.LIBRARY_NAME, 1) orelse return error.NoModule);
    defer sys.CloseLibrary(vb.lib());

    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H265, .width = 64, .height = 48, .qp = 26, .key_interval = 5, .matrix = 6, .range = 1 };
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    try testing.expectEqual(@as(u32, 1), info.profile);
    try testing.expect(info.level >= 30);
    try testing.expectEqual(@as(u32, 0), info.delay);
    try testing.expectEqual(@as(u8, 6), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.range);
    const config = info.config.?[0..info.config_size];
    // An hvcC: version 1, Main, the level, lengths of four bytes, and an
    // array each of the VPS, the SPS and the PPS.
    try testing.expectEqual(@as(u8, 1), config[0]);
    try testing.expectEqual(@as(u8, 1), config[1] & 0x1F);
    try testing.expectEqual(@as(u8, @intCast(info.level)), config[12]);
    try testing.expectEqual(@as(u8, 3), config[21] & 3);
    try testing.expectEqual(@as(u8, 3), config[22]);

    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_HEVC, config.ptr, @intCast(config.len), null, &err) orelse return error.NoParser;
    defer vpb.CloseVideoParser(parser);

    var picture = try Picture.make(64, 48);
    defer picture.free();
    var sequence: ?vp.VideoSequence = null;
    var shown: u32 = 0;
    for (0..12) |number| {
        picture.draw(@intCast(number));
        const sent = picture.frame(@as(i64, @intCast(number)) * 40_000);
        try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, &sent));
        // The packet waits to be taken: no room for another frame.
        try testing.expectEqual(vc.VCERR_FULL, vb.SendVEncoderFrame(encoder, &sent));
        var packet: media.MediaPacket = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.ReceiveVEncoderPacket(encoder, &packet));
        try testing.expectEqual(number % 5 == 0, packet.flags & media.MPKT_KEY != 0);
        try testing.expectEqual(sent.time, packet.pts);
        try testing.expectEqual(sent.time, packet.dts);
        try testing.expectEqual(@as(u32, 40_000), packet.duration);
        try testing.expectEqual(@as(u32, @intCast(number)), packet.index);
        try testing.expect(packet.size <= info.max_packet);
        // One unit after its length in four bytes: an IDR picture's
        // (IDR_N_LP, 20) or a TRAIL_R picture's (1).
        const bytes = packet.data.?[0..packet.size];
        try testing.expectEqual(@as(u32, packet.size - 4), std.mem.readInt(u32, bytes[0..4], .big));
        try testing.expectEqual(@as(u8, if (number % 5 == 0) 20 else 1), bytes[4] >> 1);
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
    // A tick a picture.
    try testing.expectEqual(@as(u32, 25), seen.rate_num);
    try testing.expectEqual(@as(u32, 1), seen.rate_den);
    try testing.expectEqual(@as(u8, 6), seen.matrix);
    try testing.expectEqual(@as(u8, 6), seen.transfer);
    try testing.expectEqual(@as(u8, 6), seen.colour_primaries);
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

    // A level asked for above the stream's own is the one written; the
    // whole byte and BT.709 when they are asked for.
    var high = params;
    high.level = 123;
    high.matrix = 1;
    high.range = 2;
    const raised = vb.OpenVEncoder(&high, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(raised);
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(raised, &info));
    try testing.expectEqual(@as(u32, 123), info.level);
    try testing.expectEqual(@as(u8, 123), info.config.?[12]);
    try testing.expectEqual(@as(u8, 1), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.primaries);
    try testing.expectEqual(@as(u8, 1), info.transfer);
    try testing.expectEqual(@as(u8, 2), info.range);

    // Another size, a QP past 51, a preset past the slowest, a profile
    // other than Main, a level there is not, a size not even, a codec of
    // another module.
    var small = try Picture.make(32, 32);
    defer small.free();
    const second = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(second);
    small.draw(0);
    const wrong = small.frame(0);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vb.SendVEncoderFrame(second, &wrong));
    var refused = params;
    refused.qp = 52;
    try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    refused = params;
    refused.preset = vcodec.VENC_PRESET_SLOWEST + 1;
    try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    for ([_]u32{ 2, 3, 4 }) |profile| {
        refused = params;
        refused.profile = profile;
        try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    }
    refused = params;
    refused.level = 31;
    try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    refused = params;
    refused.width = 63;
    try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    refused = params;
    refused.codec = vc.VCODEC_H264;
    try testing.expect(vb.OpenVEncoder(&refused, &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
}

test "films written as H.265 - an MP4 at QP 22, Matroska at an average bit rate - read back by hevc.vcodec: every picture at its time, within 40 dB at QP 22, the rate within a sixth" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;

    // An MP4 at QP 22, an IDR picture every ten.
    const count = 30;
    const written = try writeFilm(&rig, "WORK:h265.mp4", width, height, count, &.{
        .{ .tag = vc.VCA_QP, .data = 22 },
        .{ .tag = vc.VCA_KeyInterval, .data = 10 },
        .{ .tag = media.MDA_Title, .data = @intFromPtr("Pattern") },
    });
    try expectWriter(&written, count);
    try testing.expectEqual(@as(u32, 3), written.keys);
    try leave(&rig, "WORK:h265.mp4", "h265.mp4");
    const worst = try readFilm(&rig, "WORK:h265.mp4", width, height, count, 40_000);
    try note("h265-qp22.txt", "H.265 at QP 22: worst PSNR {d:.2} dB, {d} bytes of pictures, {d} key", .{ worst, written.bytes, written.keys });
    try testing.expect(worst >= 40);

    // Matroska at an average bit rate.
    const rate_count = 75;
    const bit_rate = 150_000;
    const rated = try writeFilm(&rig, "WORK:h265.mkv", width, height, rate_count, &.{
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
        .{ .tag = vc.VCA_BitRate, .data = bit_rate },
    });
    try expectWriter(&rated, rate_count);
    try leave(&rig, "WORK:h265.mkv", "h265.mkv");
    const seconds = @as(f64, rate_count) / 25;
    const rate = @as(f64, @floatFromInt(rated.bytes * 8)) / seconds;
    const rate_worst = try readFilm(&rig, "WORK:h265.mkv", width, height, rate_count, 40_000);
    try note("h265-rate.txt", "H.265 at {d} bit/s: {d:.0} bit/s over {d:.1} s, worst PSNR {d:.2} dB", .{ bit_rate, rate, seconds, rate_worst });
    try testing.expect(@abs(rate - bit_rate) < bit_rate / 6.0);
    try testing.expect(rate_worst > 30);
}
