// SPDX-License-Identifier: MIT
//! av1.vcodec's host tests of its encoder: its module calls - the av1C,
//! the packets read by videoparse.library as a container hands them on,
//! key frames at the interval, the end - and films written by
//! videocodec.library's OpenVideoWriter into MP4 and Matroska on the RAM
//! disk of videocodec's own rig, read back with OpenVideoStream and
//! decoded by the module's decoder.
//!
//! The pictures are made here, smooth patterns that move from frame to
//! frame. A film at QP 22 comes back within 40 dB of them, each frame at
//! its time - one of a size no block divides as well, coded at its own
//! size -; one at an average bit rate within 5% of it.
//!
//! With VIDEO_WRITE_DIR set, the films are left there too, for ffprobe
//! and ffmpeg.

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
const av1_init = @import("../av1_init.zig");
const Rig = videocodec_tests.Rig;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;

const testing = std.testing;
const allocator = testing.allocator;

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

/// A film of `count` frames of the pattern written in AV1 with `more`
/// after the name, size and codec: its writer's info at the end.
fn writeFilm(rig: *Rig, name: [*:0]const u8, width: u32, height: u32, count: u32, more: []const utility.TagItem) !vc.VideoWriterInfo {
    const vcb = rig.vcb;
    var tags: [16]utility.TagItem = @splat(.{});
    tags[0] = .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) };
    tags[1] = .{ .tag = vc.VCA_Width, .data = width };
    tags[2] = .{ .tag = vc.VCA_Height, .data = height };
    tags[3] = .{ .tag = vc.VCA_Codec, .data = vc.VCODEC_AV1 };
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
    try testing.expectEqual(vc.VCODEC_AV1, info.codec);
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
        picture.draw(number);
        worst = @min(worst, psnr(&frame, &picture));
        number += 1;
    }
    try testing.expectEqual(count, number);
    return worst;
}

test "av1.vcodec encodes: its av1C read by the parser - size, rate, colours - key frames at the interval, a packet a frame, the end" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    const vb: *VCodecBase = @ptrCast(sys.OpenLibrary(av1_init.LIBRARY_NAME, 1) orelse return error.NoModule);
    defer sys.CloseLibrary(vb.lib());

    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_AV1, .width = 64, .height = 48, .qp = 26, .key_interval = 5, .matrix = 6, .range = 1 };
    var err: i32 = 0;
    const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(encoder);
    var info: vcodec.VEncInfo = .{};
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
    // Main, the first level.
    try testing.expectEqual(@as(u32, 0), info.profile);
    try testing.expectEqual(@as(u32, 0), info.level);
    try testing.expectEqual(@as(u32, 0), info.delay);
    try testing.expectEqual(@as(u8, 6), info.matrix);
    try testing.expectEqual(@as(u8, 1), info.range);
    const config = info.config.?[0..info.config_size];
    // An av1C: the marker and version, Main at its level, 8 bits of
    // 4:2:0, then the sequence header OBU.
    try testing.expectEqual(@as(u8, 0x81), config[0]);
    try testing.expectEqual(@as(u8, 0), config[1]);
    try testing.expectEqual(@as(u8, 0x0C), config[2] & 0x7C);
    try testing.expectEqual(@as(u8, vp.av1.OBU_SEQUENCE_HEADER << 3 | 2), config[4]);

    const vpb: *VideoParseBase = @ptrCast(sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return error.NoParser);
    defer sys.CloseLibrary(vpb.lib());
    const parser = vpb.OpenVideoParser(vp.VPCODEC_AV1, config.ptr, @intCast(config.len), null, &err) orelse return error.NoParser;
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
        const key = number % 5 == 0;
        try testing.expectEqual(key, packet.flags & media.MPKT_KEY != 0);
        // A key frame's temporal unit starts with the sequence header, an
        // inter frame's with its frame OBU; neither with a delimiter.
        const first_obu: u8 = if (key) vp.av1.OBU_SEQUENCE_HEADER else vp.av1.OBU_FRAME;
        try testing.expectEqual(first_obu, (packet.data.?[0] >> 3) & 15);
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
    // A tick a frame, 25 a second.
    try testing.expectEqual(@as(u32, 25), seen.rate_num);
    try testing.expectEqual(@as(u32, 1), seen.rate_den);
    try testing.expectEqual(@as(u8, 6), seen.matrix);
    try testing.expectEqual(@as(u8, 6), seen.transfer);
    try testing.expect(!seen.full_range);
    try testing.expectEqual(@as(u32, 0), seen.reorder);
    try testing.expectEqual(@as(u32, 12), shown);

    // The end: nothing more to take, and no frame after it.
    try testing.expectEqual(vc.VCERR_OK, vb.SendVEncoderFrame(encoder, null));
    var packet: media.MediaPacket = .{};
    try testing.expectEqual(vc.VCERR_END, vb.ReceiveVEncoderPacket(encoder, &packet));
    const late = picture.frame(480_000);
    try testing.expectEqual(vc.VCERR_END, vb.SendVEncoderFrame(encoder, &late));

    // Another size, a QP past 51, a profile past Professional, a level
    // AV1 has not, a codec of another module.
    var small = try Picture.make(32, 32);
    defer small.free();
    const second = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
    small.draw(0);
    const wrong = small.frame(0);
    const refused = vb.SendVEncoderFrame(second, &wrong);
    vb.CloseVEncoder(second);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, refused);
    var coarse = params;
    coarse.qp = 52;
    try testing.expect(vb.OpenVEncoder(&coarse, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    var profile = params;
    profile.profile = 3;
    try testing.expect(vb.OpenVEncoder(&profile, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    var level = params;
    level.level = 2;
    try testing.expect(vb.OpenVEncoder(&level, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    var elsewhere = params;
    elsewhere.codec = vc.VCODEC_H264;
    try testing.expect(vb.OpenVEncoder(&elsewhere, &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);

    // A level asked for above the stream's own is the one written.
    var higher = params;
    higher.level = 8;
    const third = vb.OpenVEncoder(&higher, &err) orelse return error.NoEncoder;
    defer vb.CloseVEncoder(third);
    try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(third, &info));
    try testing.expectEqual(@as(u32, 8), info.level);
}

test "films written at QP 22 into MP4 and Matroska and read back: every frame within 40 dB of its picture, at its time; what wrote them" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;
    const count = 20;
    const kinds = [_]struct { kind: u32, name: [*:0]const u8, host: []const u8 }{
        .{ .kind = media.MEDIA_MP4, .name = "WORK:qp.mp4", .host = "av1-qp22.mp4" },
        .{ .kind = media.MEDIA_MKV, .name = "WORK:qp.mkv", .host = "av1-qp22.mkv" },
    };
    for (kinds) |kind| {
        const written = try writeFilm(&rig, kind.name, width, height, count, &.{
            .{ .tag = media.MDA_Kind, .data = kind.kind },
            .{ .tag = vc.VCA_QP, .data = 22 },
            .{ .tag = vc.VCA_KeyInterval, .data = 10 },
        });
        try testing.expectEqualStrings(av1_init.LIBRARY_NAME, std.mem.sliceTo(&written.name, 0));
        try testing.expectEqual(vcodec.VCMOD_SOFTWARE, written.kind);
        try testing.expectEqual(@as(u32, av1_init.LIBRARY_REVISION), written.revision);
        try testing.expectEqual(vc.VCODEC_AV1, written.codec);
        try testing.expectEqual(@as(u32, 0), written.profile);
        try testing.expectEqual(@as(u32, count), written.frames);
        try testing.expectEqual(@as(u32, count), written.packets);
        try testing.expectEqual(@as(u32, 2), written.keys);
        try leave(&rig, kind.name, kind.host);
        const worst = try readFilm(&rig, kind.name, width, height, count, 40_000);
        try testing.expect(worst >= 40);
    }
}

test "a film of a size no block divides - 154 x 86 - into a WebM: coded at that size, nothing cropped, every frame within 40 dB" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 154;
    const height = 86;
    const count = 10;
    _ = try writeFilm(&rig, "WORK:odd.webm", width, height, count, &.{
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_WEBM },
        .{ .tag = vc.VCA_QP, .data = 22 },
    });
    try leave(&rig, "WORK:odd.webm", "av1-154x86.webm");
    // The sequence header's frames the film's size: the container crops
    // nothing.
    const mb: *sdk.interface.media.MediaBase = @ptrCast(rig.sysLib().OpenLibrary(media.MEDIANAME, 1) orelse return error.NoMedia);
    defer rig.sysLib().CloseLibrary(mb.lib());
    var err: i32 = -1;
    const file = mb.OpenMedia(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr("WORK:odd.webm") },
        .{},
    }, &err) orelse return error.NoFilm;
    var track: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(file, 0, &track));
    mb.CloseMedia(file);
    try testing.expectEqual(@as(u32, width), track.width);
    try testing.expectEqual(@as(u32, height), track.height);
    try testing.expectEqual(@as(u32, 0), track.crop_right + track.crop_bottom);
    const worst = try readFilm(&rig, "WORK:odd.webm", width, height, count, 40_000);
    try testing.expect(worst >= 40);
}

test "a film at an average bit rate: within 5% of it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;
    const count = 75;
    // What the pattern takes at qindex 40 or so: well inside what the
    // encoder can spend on it.
    const bit_rate = 40_000;
    const written = try writeFilm(&rig, "WORK:rate.mp4", width, height, count, &.{
        .{ .tag = vc.VCA_BitRate, .data = bit_rate },
    });
    try leave(&rig, "WORK:rate.mp4", "av1-rate.mp4");
    const rate = @as(f64, @floatFromInt(written.bytes * 8)) * 25 / count;
    try testing.expect(@abs(rate - bit_rate) < 0.05 * bit_rate);
    _ = try readFilm(&rig, "WORK:rate.mp4", width, height, count, 40_000);
}
