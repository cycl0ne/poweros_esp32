// SPDX-License-Identifier: MIT
//! videocodec.library's host tests of films written: h264.vcodec's
//! encoder through its module calls, and OpenVideoWriter's films - on
//! the rig videocodec.zig makes, the files on its RAM disk - read back
//! with OpenVideoStream and decoded by h264.vcodec's decoder.
//!
//! The pictures are made here, smooth patterns that move from frame to
//! frame, in memory of the test's own (`testing.allocator`). A film at
//! QP 22 comes back within 40 dB of them - in Baseline, Main and High, at
//! the fastest preset and the slowest; one at an average bit rate within
//! a sixth of it; pictures of red, green and blue at QP 10 come back in
//! red, green and blue within a few steps. Each profile asked for is the
//! one written, and a film coded on four cores is the one coded on one.
//!
//! The sound: `clip.mov` - Motion JPEG and AAC - written again as H.264
//! and AAC, in Matroska and in an MP4, comes back with as many frames of
//! sound as it had, its packets in the file beside the pictures' in the
//! order they are decoded (a Matroska file's blocks read here, in the
//! file's order); a film made here of dark pictures with one white, and
//! silence with one click at the same moment, comes back with the two
//! together.
//!
//! With VIDEO_WRITE_DIR set, the films are left there too, for ffprobe
//! and ffmpeg.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const vc = sdk.videocodec;
const ac = sdk.audiocodec;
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

    const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .qp = 26, .key_interval = 5, .profile = 66, .matrix = 6, .range = 1 };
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
    // High, the module's choice.
    try testing.expectEqual(@as(u32, 100), written.profile);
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

test "h264.vcodec's profiles: each coded in one it contains, High for the module's choice, the one written said; presets past the slowest and profiles of no H.264 it codes refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const sys = rig.sysLib();
    const vb: *VCodecBase = @ptrCast(sys.OpenLibrary(h264_init.LIBRARY_NAME, 1) orelse return error.NoModule);
    defer sys.CloseLibrary(vb.lib());

    // Asked for, and written: Extended as Constrained Baseline, the High
    // profiles of more bits and colour as High.
    const pairs = [_][2]u32{ .{ 0, 100 }, .{ 66, 66 }, .{ 77, 77 }, .{ 88, 66 }, .{ 100, 100 }, .{ 110, 100 }, .{ 122, 100 }, .{ 244, 100 } };
    for (pairs) |pair| {
        const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .profile = pair[0] };
        var err: i32 = 0;
        const encoder = vb.OpenVEncoder(&params, &err) orelse return error.NoEncoder;
        defer vb.CloseVEncoder(encoder);
        var info: vcodec.VEncInfo = .{};
        try testing.expectEqual(vc.VCERR_OK, vb.GetVEncoderInfo(encoder, &info));
        try testing.expectEqual(pair[1], info.profile);
        // The avcC says it too.
        try testing.expectEqual(@as(u8, @intCast(pair[1])), info.config.?[1]);
    }
    // CAVLC 4:4:4 Intra, a number no profile has, a preset past the
    // slowest.
    for ([_][2]u32{ .{ 44, vcodec.VENC_PRESET_MEDIUM }, .{ 3, vcodec.VENC_PRESET_MEDIUM }, .{ 0, vcodec.VENC_PRESET_SLOWEST + 1 } }) |refused| {
        const params: vcodec.VEncParams = .{ .codec = vc.VCODEC_H264, .width = 64, .height = 48, .profile = refused[0], .preset = refused[1] };
        var err: i32 = 0;
        try testing.expect(vb.OpenVEncoder(&params, &err) == null);
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    }
}

/// A file on the disk, read whole into the test's memory.
fn fileBytes(rig: *Rig, name: [*:0]const u8) ![]u8 {
    const size: usize = @intCast(try fileSize(rig, name));
    const bytes = try allocator.alloc(u8, size);
    errdefer allocator.free(bytes);
    const dl = rig.dosLib();
    const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(fh);
    try testing.expectEqual(@as(isize, @intCast(size)), dl.Read(fh, bytes.ptr, @intCast(size)));
    return bytes;
}

test "Baseline, Main and High at the fastest and the slowest preset: every frame back within 40 dB at QP 22, the profile written as asked; four cores' film the same as one's" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const width = 160;
    const height = 96;
    const count = 12;
    const Case = struct { profile: u32, preset: u32, host_name: []const u8 };
    const cases = [_]Case{
        .{ .profile = 66, .preset = vcodec.VENC_PRESET_FASTEST, .host_name = "baseline-fastest" },
        .{ .profile = 66, .preset = vcodec.VENC_PRESET_SLOWEST, .host_name = "baseline-slowest" },
        .{ .profile = 77, .preset = vcodec.VENC_PRESET_FASTEST, .host_name = "main-fastest" },
        .{ .profile = 77, .preset = vcodec.VENC_PRESET_SLOWEST, .host_name = "main-slowest" },
        .{ .profile = 100, .preset = vcodec.VENC_PRESET_FASTEST, .host_name = "high-fastest" },
        .{ .profile = 100, .preset = vcodec.VENC_PRESET_SLOWEST, .host_name = "high-slowest" },
    };
    for (cases) |case| {
        const written = try writeFilm(&rig, "WORK:profile.mp4", width, height, count, &.{
            .{ .tag = vc.VCA_QP, .data = 22 },
            .{ .tag = vc.VCA_KeyInterval, .data = 6 },
            .{ .tag = vc.VCA_Profile, .data = case.profile },
            .{ .tag = vc.VCA_Preset, .data = case.preset },
        });
        try testing.expectEqual(case.profile, written.profile);
        try testing.expectEqual(@as(u32, 2), written.keys);
        var host_file: [64]u8 = undefined;
        try leave(&rig, "WORK:profile.mp4", try std.fmt.bufPrint(&host_file, "{s}.mp4", .{case.host_name}));
        const worst = try readFilm(&rig, "WORK:profile.mp4", width, height, count, 40_000);
        var host_note: [64]u8 = undefined;
        try note(try std.fmt.bufPrint(&host_note, "{s}.txt", .{case.host_name}), "{s}: worst PSNR {d:.2} dB, {d} bytes of pictures", .{ case.host_name, worst, written.bytes });
        try testing.expect(worst >= 40);
        try testing.expect(rig.dosLib().DeleteFile("WORK:profile.mp4"));
    }

    // The same film on one core and on four: byte for byte, as the lanes
    // make the same stream however many there are. (The host runs one
    // core, so both are coded on the caller's lane here; the encoder's
    // own tests run its lanes on threads.)
    var films: [2][]u8 = .{ &.{}, &.{} };
    defer for (films) |film| allocator.free(film);
    for ([_]u32{ 1, 4 }, 0..) |cores, index| {
        _ = try writeFilm(&rig, "WORK:cores.mp4", width, height, count, &.{
            .{ .tag = vc.VCA_QP, .data = 26 },
            .{ .tag = vc.VCA_Cores, .data = cores },
        });
        films[index] = try fileBytes(&rig, "WORK:cores.mp4");
        try testing.expect(rig.dosLib().DeleteFile("WORK:cores.mp4"));
    }
    try testing.expectEqualSlices(u8, films[0], films[1]);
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
    // A format it does not convert, a picture larger than the film:
    // refused, the film as it was.
    var indexed = surface;
    indexed.format = .indexed8;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoPicture(film, &indexed, 0));
    var wide = surface;
    wide.width = width + 2;
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.WriteVideoPicture(film, &wide, 0));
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
        .{ .tag = vc.VCA_Codec, .data = vc.VCODEC_VP9 },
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

// --- the sound ----------------------------------------------------------------------

const clip_mov = @embedFile("clip.mov");

/// How the sound is handed in beside the pictures: after each frame, up
/// to its end - as a program converting a film does - or all of it after
/// the last frame.
const Feed = enum { together, pictures_first };

/// Sound of `film` decoded and handed to `copy` until `until` frames of it
/// have been, or it ends: how many it handed.
fn feedSound(vcb: *VideoCodecBase, film: *vc.VideoStream, copy: *vc.VideoWriter, samples: []i16, channels: u32, until: u64, handed: u64) !u64 {
    var count = handed;
    while (count < until) {
        const want: u32 = @intCast(@min(until - count, samples.len / channels));
        const got = vcb.DecodeVideoSound(film, samples.ptr, want);
        try testing.expect(got >= 0);
        if (got == 0) break;
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(copy, samples.ptr, @intCast(got)));
        count += @intCast(got);
    }
    return count - handed;
}

/// A film decoded and written again as H.264 and AAC into `to`, of
/// `kind`: what the writer says it wrote.
fn convert(rig: *Rig, from: [*:0]const u8, to: [*:0]const u8, kind: u32, feed: Feed) !vc.VideoWriterInfo {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const film = rig.open(from, &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expect(info.sound_rate != 0);
    const copy = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr(to) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{ .tag = vc.VCA_Width, .data = info.width },
        .{ .tag = vc.VCA_Height, .data = info.height },
        .{ .tag = vc.VCA_RateNum, .data = info.rate_num },
        .{ .tag = vc.VCA_RateDen, .data = info.rate_den },
        .{ .tag = vc.VCA_FrameTimes, .data = 1 },
        .{ .tag = vc.VCA_QP, .data = 22 },
        .{ .tag = vc.VCA_SoundRate, .data = info.sound_rate },
        .{ .tag = vc.VCA_SoundChannels, .data = info.sound_channels },
        .{},
    }, &err) orelse {
        std.debug.print("OpenVideoWriter: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoWriter;
    };
    const channels = info.sound_channels;
    const samples = try allocator.alloc(i16, 700 * channels);
    defer allocator.free(samples);
    const frame_us: i64 = @intCast(@as(u64, info.rate_den) * 1_000_000 / info.rate_num);
    var handed: u64 = 0;
    var frame: vc.VideoFrame = .{};
    while (true) {
        const decoded = vcb.DecodeVideoFrame(film, &frame);
        if (decoded == vc.VCERR_END) break;
        try testing.expectEqual(vc.VCERR_OK, decoded);
        const ends: u64 = @intCast(@divFloor((frame.time + frame_us) * info.sound_rate, 1_000_000));
        const wrote = vcb.WriteVideoFrame(copy, &frame);
        vcb.ReleaseVideoFrame(film, &frame);
        try testing.expectEqual(vc.VCERR_OK, wrote);
        if (feed == .together) handed += try feedSound(vcb, film, copy, samples, channels, ends, handed);
    }
    handed += try feedSound(vcb, film, copy, samples, channels, std.math.maxInt(u64), handed);
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(copy, null, 0));
    // The end said once: samples after it are refused.
    try testing.expectEqual(vc.VCERR_END, vcb.WriteVideoSound(copy, samples.ptr, 1));
    var written: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(copy, &written);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(copy));
    try testing.expectEqual(handed, written.sound_frames);
    return written;
}

/// A film's sound decoded whole: how many frames it has.
fn soundLength(rig: *Rig, name: [*:0]const u8) !u64 {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const film = rig.open(name, &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    const samples = try allocator.alloc(i16, 1024 * @max(info.sound_channels, 1));
    defer allocator.free(samples);
    var total: u64 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, samples.ptr, 1024);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    return total;
}

/// A block of a Matroska file, in the file's order: its track's number,
/// and when it is decoded in nanoseconds - its track's CodecDelay taken
/// off, so the sound's and the pictures' count from the same moment.
const Block = struct { track: u64, ns: i64 };

/// An EBML number at `at`: an element's ID with its marker kept, or a
/// size without it - and whether it is a size of all ones, not known.
fn vint(bytes: []const u8, at: *usize, keep_marker: bool, unknown: ?*bool) !u64 {
    if (at.* >= bytes.len or bytes[at.*] == 0) return error.BadNumber;
    const first = bytes[at.*];
    const length: usize = @as(usize, @clz(first)) + 1;
    if (at.* + length > bytes.len) return error.BadNumber;
    var value: u64 = if (keep_marker) first else first & @as(u8, @truncate(@as(u16, 0xFF) >> @intCast(length)));
    for (bytes[at.* + 1 .. at.* + length]) |byte| value = value << 8 | byte;
    at.* += length;
    if (unknown) |all_ones| all_ones.* = value == (@as(u64, 1) << @intCast(7 * length)) - 1;
    return value;
}

fn uint(bytes: []const u8) u64 {
    var value: u64 = 0;
    for (bytes) |byte| value = value << 8 | byte;
    return value;
}

/// What the walk through a Matroska file keeps: each track's CodecDelay
/// by its number, the cluster's time, and the blocks met.
const Walk = struct {
    delays: [8]u64 = @splat(0),
    cluster_ms: u64 = 0,
    blocks: std.ArrayList(Block) = .empty,
};

/// The elements of `bytes[start..end]`: into those that hold others, the
/// tracks' numbers and delays, the clusters' times and the blocks.
fn walk(bytes: []const u8, start: usize, end: usize, into: *Walk) !void {
    var at = start;
    while (at < end) {
        const id = try vint(bytes, &at, true, null);
        var unknown = false;
        const size = try vint(bytes, &at, false, &unknown);
        const body = at;
        const body_end = if (unknown) end else @min(end, body + size);
        switch (id) {
            // Segment, Cluster, Tracks, BlockGroup.
            0x18538067, 0x1F43B675, 0x1654AE6B, 0xA0 => try walk(bytes, body, body_end, into),
            // TrackEntry: its number and CodecDelay.
            0xAE => {
                var inner = body;
                var number: u64 = 0;
                var delay: u64 = 0;
                while (inner < body_end) {
                    const child = try vint(bytes, &inner, true, null);
                    const length = try vint(bytes, &inner, false, null);
                    if (child == 0xD7) number = uint(bytes[inner..][0..length]);
                    if (child == 0x56AA) delay = uint(bytes[inner..][0..length]);
                    inner += length;
                }
                if (number < into.delays.len) into.delays[number] = delay;
            },
            // A cluster's Timestamp.
            0xE7 => into.cluster_ms = uint(bytes[body..body_end]),
            // SimpleBlock, Block: the track, the time from the cluster's.
            0xA3, 0xA1 => {
                var inside = body;
                const track = try vint(bytes, &inside, false, null);
                const relative: i16 = @bitCast(@as(u16, bytes[inside]) << 8 | bytes[inside + 1]);
                const ms = @as(i64, @intCast(into.cluster_ms)) + relative;
                const delay: i64 = if (track < into.delays.len) @intCast(into.delays[track]) else 0;
                try into.blocks.append(allocator, .{ .track = track, .ns = ms * 1_000_000 - delay });
            },
            else => {},
        }
        at = body_end;
    }
}

/// A Matroska file on the disk read whole, and its blocks in its order.
fn readBlocks(rig: *Rig, name: [*:0]const u8, into: *Walk) !void {
    const dl = rig.dosLib();
    const fh = dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    defer _ = dl.Close(fh);
    const bytes = try allocator.alloc(u8, 1024 * 1024);
    defer allocator.free(bytes);
    const got = dl.Read(fh, bytes.ptr, @intCast(bytes.len));
    try testing.expect(got > 0 and got < bytes.len);
    try walk(bytes, 0, @intCast(got), into);
}

test "a film with sound written again as H.264 and AAC: both tracks, the sound to the frame, its packets beside the pictures' in decode order" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    try rig.write("WORK:clip.mov", clip_mov);
    const source_length = try soundLength(&rig, "WORK:clip.mov");
    try testing.expect(source_length > 20_000);

    for ([_]u32{ media.MEDIA_MKV, media.MEDIA_MP4 }) |kind| {
        const name: [*:0]const u8 = if (kind == media.MEDIA_MKV) "WORK:sound.mkv" else "WORK:sound.mp4";
        const written = try convert(&rig, "WORK:clip.mov", name, kind, .together);
        try testing.expectEqual(ac.ACODEC_AAC, written.sound_codec);
        try testing.expectEqual(@as(u32, 22050), written.sound_rate);
        try testing.expectEqual(@as(u32, 1), written.sound_channels);
        try testing.expectEqual(source_length, written.sound_frames);
        try testing.expectEqual(@as(u32, 10), written.frames);
        try leave(&rig, name, if (kind == media.MEDIA_MKV) "sound.mkv" else "sound.mp4");

        // Both tracks there: H.264 and AAC, as they were.
        var err: i32 = 0;
        const back = rig.open(name, &err) orelse return error.NoFilm;
        var info: vc.VideoStreamInfo = .{};
        rig.vcb.GetVideoStreamInfo(back, &info);
        rig.vcb.CloseVideoStream(back);
        try testing.expectEqual(vc.VCODEC_H264, info.codec);
        try testing.expectEqual(ac.ACODEC_AAC, info.sound_codec);
        try testing.expectEqual(@as(u32, 22050), info.sound_rate);
        try testing.expectEqual(@as(u32, 1), info.sound_channels);
        // A Matroska file does not say how many pictures it has.
        if (kind == media.MEDIA_MP4) try testing.expectEqual(@as(u32, 10), info.frames);
        // The sound to the frame.
        const length = try soundLength(&rig, name);
        try note(if (kind == media.MEDIA_MKV) "sound_mkv.txt" else "sound_mp4.txt", "sound: {d} frames in, {d} back; {d} packets, {d} bytes", .{ source_length, length, written.sound_packets, written.sound_bytes });
        try testing.expectEqual(source_length, length);
    }

    // The Matroska file's blocks in its order: never one decoded before
    // a block written ahead of it - a millisecond, what a block's time
    // is rounded to, apart.
    var blocks: Walk = .{};
    defer blocks.blocks.deinit(allocator);
    try readBlocks(&rig, "WORK:sound.mkv", &blocks);
    var latest: i64 = std.math.minInt(i64);
    var back_most: i64 = 0;
    var counts: [3]u32 = @splat(0);
    for (blocks.blocks.items) |block| {
        back_most = @max(back_most, latest - block.ns);
        latest = @max(latest, block.ns);
        if (block.track < counts.len) counts[block.track] += 1;
    }
    try note("sound_order.txt", "{d} blocks of pictures, {d} of sound; the most one went back: {d} ns", .{ counts[1], counts[2], back_most });
    try testing.expectEqual(@as(u32, 10), counts[1]);
    // Every frame of the sound and the priming, a packet of 1024 each.
    try testing.expectEqual(@as(u32, @intCast((source_length + 1024 + 1023) / 1024)), counts[2]);
    try testing.expect(back_most <= 1_000_000);

    // Handed in after the last picture, a short film's sound still goes
    // in its place: the pictures waited for it.
    _ = try convert(&rig, "WORK:clip.mov", "WORK:late.mkv", media.MEDIA_MKV, .pictures_first);
    try testing.expectEqual(source_length, try soundLength(&rig, "WORK:late.mkv"));
    var late: Walk = .{};
    defer late.blocks.deinit(allocator);
    try readBlocks(&rig, "WORK:late.mkv", &late);
    latest = std.math.minInt(i64);
    back_most = 0;
    for (late.blocks.items) |block| {
        back_most = @max(back_most, latest - block.ns);
        latest = @max(latest, block.ns);
    }
    try testing.expect(back_most <= 1_000_000);
}

/// A frame's mean brightness.
fn meanLuma(frame: *const vc.VideoFrame) u64 {
    var sum: u64 = 0;
    for (0..frame.height) |row| {
        for (0..frame.width) |column| sum += frame.picture.y[row * frame.picture.y_pitch + column];
    }
    return sum / (@as(u64, frame.width) * frame.height);
}

/// The film of a flash and a click: dark pictures but the white one at
/// `flash`, silence but a burst of 10 ms at the same moment - each frame's
/// sound after it, or all of it after the last frame.
fn writeFlashAndClick(rig: *Rig, name: [*:0]const u8, kind: u32, count: u32, flash: u32, rate: u32, feed: Feed) !void {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const copy = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_RateNum, .data = 25 },
        .{ .tag = vc.VCA_QP, .data = 24 },
        .{ .tag = vc.VCA_SoundRate, .data = rate },
        .{ .tag = vc.VCA_SoundChannels, .data = 2 },
        .{ .tag = vc.VCA_SoundBitRate, .data = 96_000 },
        .{},
    }, &err) orelse {
        std.debug.print("OpenVideoWriter: {s}\n", .{vcb.VideoErrorText(err)});
        return error.NoWriter;
    };
    var picture = try Picture.make(64, 48);
    defer picture.free();
    const per_frame = rate / 25;
    const samples = try allocator.alloc(i16, per_frame * 2);
    defer allocator.free(samples);
    const click_at = @as(u64, flash) * per_frame;
    for (0..count) |number| {
        picture.draw(@intCast(number));
        const white = number == flash;
        for (picture.y()) |*sample| sample.* = if (white) 235 else sample.* / 4 + 16;
        const frame = picture.frame(0);
        try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoFrame(copy, &frame));
        if (feed == .together) try clickSound(vcb, copy, samples, number, click_at, rate);
    }
    if (feed == .pictures_first) {
        for (0..count) |number| try clickSound(vcb, copy, samples, number, click_at, rate);
    }
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(copy));
}

/// Frame `number`'s share of the flash film's sound, written.
fn clickSound(vcb: *VideoCodecBase, copy: *vc.VideoWriter, samples: []i16, number: usize, click_at: u64, rate: u32) !void {
    const per_frame = rate / 25;
    {
        {
            for (0..per_frame) |within| {
                const at = @as(u64, number) * per_frame + within;
                const into = at -% click_at;
                const value: i16 = if (at >= click_at and into < rate / 100)
                    @intFromFloat(20000 * @sin(@as(f64, @floatFromInt(into)) * 2 * std.math.pi * 1000 / @as(f64, @floatFromInt(rate))))
                else
                    0;
                samples[within * 2] = value;
                samples[within * 2 + 1] = value;
            }
            try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(copy, samples.ptr, per_frame));
        }
    }
}

test "a flash and a click at the same moment come back together, the sound as long as it was" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const vcb = rig.vcb;
    const count = 60;
    const flash = 37;
    const rate = 48000;
    for ([_]u32{ media.MEDIA_MP4, media.MEDIA_MKV }) |kind| {
        const name: [*:0]const u8 = if (kind == media.MEDIA_MKV) "WORK:sync.mkv" else "WORK:sync.mp4";
        try writeFlashAndClick(&rig, name, kind, count, flash, rate, .together);
        try leave(&rig, name, if (kind == media.MEDIA_MKV) "sync.mkv" else "sync.mp4");
        var err: i32 = 0;
        const back = rig.open(name, &err) orelse return error.NoFilm;
        defer vcb.CloseVideoStream(back);
        var info: vc.VideoStreamInfo = .{};
        vcb.GetVideoStreamInfo(back, &info);
        try testing.expectEqual(@as(u32, 2), info.sound_channels);
        // The brightest frame, and when it is shown.
        var frame: vc.VideoFrame = .{};
        var brightest: u64 = 0;
        var flash_us: i64 = -1;
        var frames: u32 = 0;
        while (vcb.DecodeVideoFrame(back, &frame) == vc.VCERR_OK) : (frames += 1) {
            defer vcb.ReleaseVideoFrame(back, &frame);
            const luma = meanLuma(&frame);
            if (luma > brightest) {
                brightest = luma;
                flash_us = frame.time;
            }
        }
        try testing.expectEqual(@as(u32, count), frames);
        try testing.expect(brightest > 200);
        // The first sample of the click, and how long the sound is.
        const samples = try allocator.alloc(i16, 1024 * 2);
        defer allocator.free(samples);
        var position: u64 = 0;
        var click: ?u64 = null;
        while (true) {
            const got = vcb.DecodeVideoSound(back, samples.ptr, 1024);
            try testing.expect(got >= 0);
            if (got == 0) break;
            for (0..@intCast(got)) |within| {
                if (click == null and @abs(samples[within * 2]) > 10000) click = position + within;
            }
            position += @intCast(got);
        }
        const click_us: i64 = @intCast(click.? * 1_000_000 / rate);
        try note(if (kind == media.MEDIA_MKV) "sync_mkv.txt" else "sync_mp4.txt", "flash at {d} us, click at {d} us ({d} samples): {d} us apart; sound {d} frames of {d}", .{ flash_us, click_us, click.?, click_us - flash_us, position, count * rate / 25 });
        try testing.expectEqual(@as(i64, flash * 40_000), flash_us);
        // Within a frame - and in fact within a millisecond.
        try testing.expect(@abs(click_us - flash_us) < 40_000);
        try testing.expect(@abs(click_us - flash_us) <= 1000);
        try testing.expectEqual(@as(u64, count * rate / 25), position);
    }
}

test "the sound OpenVideoWriter refuses, and WriteVideoSound without sound; a WebM's sound Opus" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const vcb = rig.vcb;
    var err: i32 = 0;
    // A codec no module encodes, a rate no sound is converted from, three
    // channels: no file left behind.
    const refused = [_][2]utility.TagItem{
        .{ .{ .tag = vc.VCA_SoundCodec, .data = ac.ACODEC_MP3 }, .{ .tag = vc.VCA_SoundRate, .data = 48000 } },
        .{ .{ .tag = vc.VCA_SoundRate, .data = 500 }, .{} },
        .{ .{ .tag = vc.VCA_SoundChannels, .data = 3 }, .{ .tag = vc.VCA_SoundRate, .data = 48000 } },
        .{ .{ .tag = vc.VCA_SoundCodec, .data = ac.ACODEC_WAV }, .{ .tag = vc.VCA_SoundRate, .data = 48000 } },
    };
    for (refused) |sound| {
        try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
            .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:none.mp4") },
            .{ .tag = vc.VCA_Width, .data = 64 },
            .{ .tag = vc.VCA_Height, .data = 48 },
            sound[0],
            sound[1],
            .{},
        }, &err) == null);
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
        try testing.expect(rig.dosLib().Lock("WORK:none.mp4", dos.ACCESS_READ) == null);
    }

    // Pictures alone: no sound to write, nothing said of one.
    const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:silent.mp4") },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{},
    }, &err) orelse return error.NoWriter;
    var samples: [64]i16 = @splat(0);
    try testing.expectEqual(vc.VCERR_NOSOUND, vcb.WriteVideoSound(film, &samples, 32));
    try testing.expectEqual(vc.VCERR_NOSOUND, vcb.WriteVideoSound(film, null, 0));
    var info: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(film, &info);
    try testing.expectEqual(@as(u32, 0), info.sound_codec);
    try testing.expectEqual(@as(u64, 0), info.sound_frames);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(film));

    // Sound with no pictures and no end said: CloseVideoWriter ends it.
    const quiet = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:quiet.mkv") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_SoundRate, .data = 44100 },
        .{ .tag = vc.VCA_SoundChannels, .data = 1 },
        .{},
    }, &err) orelse return error.NoWriter;
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(quiet, &samples, 64));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(quiet, &samples, 0));
    vcb.GetVideoWriterInfo(quiet, &info);
    try testing.expectEqual(ac.ACODEC_AAC, info.sound_codec);
    try testing.expectEqual(@as(u32, 44100), info.sound_rate);
    try testing.expectEqual(@as(u32, 64000), info.sound_bitrate);
    try testing.expectEqual(@as(u64, 64), info.sound_frames);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(quiet));

    // Opus from 44.1 kHz: coded at its 48000 frames a second, the writer
    // saying the rate handed in and the frames counted as they came.
    const opus = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:opus.mkv") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_MKV },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_SoundCodec, .data = ac.ACODEC_OPUS },
        .{ .tag = vc.VCA_SoundRate, .data = 44100 },
        .{ .tag = vc.VCA_SoundChannels, .data = 1 },
        .{},
    }, &err) orelse return error.NoWriter;
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(opus, &samples, 64));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(opus, null, 0));
    vcb.GetVideoWriterInfo(opus, &info);
    try testing.expectEqual(ac.ACODEC_OPUS, info.sound_codec);
    try testing.expectEqual(@as(u32, 44100), info.sound_rate);
    try testing.expectEqual(@as(u64, 64), info.sound_frames);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(opus));

    // A WebM: H.264 refused, and nothing left of it; AV1 with sound of no
    // codec named coded as Opus, which a WebM carries.
    try testing.expect(vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:none.webm") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_WEBM },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_SoundRate, .data = 48000 },
        .{},
    }, &err) == null);
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, err);
    const webm = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:clip.webm") },
        .{ .tag = media.MDA_Kind, .data = media.MEDIA_WEBM },
        .{ .tag = vc.VCA_Codec, .data = vc.VCODEC_AV1 },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_SoundRate, .data = 48000 },
        .{ .tag = vc.VCA_SoundChannels, .data = 1 },
        .{},
    }, &err) orelse return error.NoWriter;
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(webm, &samples, 64));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(webm, null, 0));
    vcb.GetVideoWriterInfo(webm, &info);
    try testing.expectEqual(ac.ACODEC_OPUS, info.sound_codec);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(webm));

    // AAC from a rate it has no tables for: coded at the nearest, 12000,
    // the writer saying the rate handed in.
    const odd = vcb.OpenVideoWriter(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:odd.mp4") },
        .{ .tag = vc.VCA_Width, .data = 64 },
        .{ .tag = vc.VCA_Height, .data = 48 },
        .{ .tag = vc.VCA_SoundRate, .data = 12345 },
        .{ .tag = vc.VCA_SoundChannels, .data = 1 },
        .{},
    }, &err) orelse return error.NoWriter;
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(odd, &samples, 64));
    try testing.expectEqual(vc.VCERR_OK, vcb.WriteVideoSound(odd, null, 0));
    vcb.GetVideoWriterInfo(odd, &info);
    try testing.expectEqual(ac.ACODEC_AAC, info.sound_codec);
    try testing.expectEqual(@as(u32, 12345), info.sound_rate);
    try testing.expectEqual(@as(u64, 64), info.sound_frames);
    try testing.expectEqual(vc.VCERR_OK, vcb.CloseVideoWriter(odd));
}

test "sound handed in after every picture: the pictures held a second of their own at the most, the film still in sync" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |failure| std.debug.panic("deinit: {}", .{failure});
    const count = 75;
    try writeFlashAndClick(&rig, "WORK:late.mkv", media.MEDIA_MKV, count, 60, 48000, .pictures_first);
    try leave(&rig, "WORK:late.mkv", "late.mkv");
    // A second of pictures and the frame past it held; those before them
    // written while they waited, ahead of the sound.
    var blocks: Walk = .{};
    defer blocks.blocks.deinit(allocator);
    try readBlocks(&rig, "WORK:late.mkv", &blocks);
    var pictures_before: u32 = 0;
    for (blocks.blocks.items) |block| {
        if (block.track == 2) break;
        pictures_before += 1;
    }
    const held_most = 1_000_000 / 40_000 + 1;
    try note("late.txt", "{d} pictures before the first sound, {d} held", .{ pictures_before, count - pictures_before });
    try testing.expectEqual(@as(u32, count - held_most), pictures_before);
    try testing.expectEqual(@as(u64, count * 48000 / 25), try soundLength(&rig, "WORK:late.mkv"));
    // Every packet there, the flash and the click together all the same.
    var err: i32 = 0;
    const back = rig.open("WORK:late.mkv", &err) orelse return error.NoFilm;
    defer rig.vcb.CloseVideoStream(back);
    var frame: vc.VideoFrame = .{};
    var frames: u32 = 0;
    var flash_us: i64 = -1;
    while (rig.vcb.DecodeVideoFrame(back, &frame) == vc.VCERR_OK) : (frames += 1) {
        defer rig.vcb.ReleaseVideoFrame(back, &frame);
        if (meanLuma(&frame) > 200) flash_us = frame.time;
    }
    try testing.expectEqual(@as(u32, count), frames);
    try testing.expectEqual(@as(i64, 60 * 40_000), flash_us);
}
