// SPDX-License-Identifier: MIT
//! videocodec.library's host tests: the library made from its ROM tag on
//! the host's exec, with media.library and audiocodec.library beside it,
//! the codec modules chip.vcodec, mjpeg.vcodec, h264.vcodec, av1.vcodec,
//! hevc.vcodec and vp8.vcodec made from theirs and given as the table
//! LIBS:codecs/ would make (`_codec.test_modules`), the films on a RAM
//! disk behind WORK: and in memory (`VCA_Memory`).
//!
//! The host has no chip decoder - chip.vcodec opens none - so the films
//! decoded here are Motion JPEG, H.264, AV1 and H.265 in software, made with
//! ffmpeg from its `testsrc2` pattern: `clip.mov` 96 x 64
//! at 10 frames a second for a second, its colour halved both ways, with
//! a second of AAC at 22050 Hz mono - its index at the end, as ffmpeg
//! writes a MOV; `clip.mp4` 48 x 32 at 5 a second with sound, MPEG-4's
//! `mp4v` entry naming JPEG, its index in front (`-movflags +faststart`);
//! `wide.mov` and `full.mov` 90 x 60 with the colour halved across only
//! and kept whole; `grey.mov` 64 x 48 grey pictures (written by Pillow,
//! put into a MOV by ffmpeg as they are). `tiny.mp4` is five H.264
//! pictures of 64 x 48 (High profile, three B pictures between its I and
//! its P). The `_ref` files are ffmpeg's own decode of the same pictures
//! (`-f rawvideo -pix_fmt yuvj420p`, `yuvj422p`, `yuvj444p`, `gray`,
//! `yuv420p`): `clip_ref.yuv` frames 0 and 9, `tiny_ref.yuv` all five,
//! the others frame 0.
//! `av1.mp4` is five AV1 pictures of 64 x 48 by libaom, its setup an
//! `av1C` - written again by media.library with a crop, read as the part
//! shown -, and `grey_av1.mp4` three without colour; `av1_ref.yuv` and
//! `grey_av1_ref.y` are dav1d's decode of them (through ffmpeg).
//! `hevc.mp4` is five H.265 pictures of 62 x 46 by x265 (three B
//! pictures, its entry `hvc1`, its setup an `hvcC`), coded as 64 x 48
//! with a conformance window; `hevc_ref.yuv` is ffmpeg's decode.
//! `clip.mkv` is clip.mov's tracks remuxed into Matroska by ffmpeg.
//! `subs.mkv` is clip.mkv's with more tracks, muxed by ffmpeg: AC-3 mono
//! at 48 kHz ("deu", "Kommentar") and Opus, then subtitles - SubRip
//! ("eng", default), SubStation Alpha ("deu", default and forced: two
//! lines, a sign, a drawing) and a Blu-ray's pictures (PGS, a .sup made
//! by hand: a 4 x 2 picture at 0.2 s, an 8 x 4 one cropped to 6 x 4 on a
//! canvas twice the film's at 0.5 s, cleared at 0.7 s); `subs_ac3_ref.raw`
//! ffmpeg's decode of its AC-3, the first 4096 frames. `clip.webm` is a
//! WebM by ffmpeg: a second of `testsrc2` in VP8 (libvpx) at 64 x 48, 10
//! pictures a second, a key frame every 5, and a 440 Hz tone in Opus,
//! mono at 48 kHz.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const vc = sdk.videocodec;
const ac = sdk.audiocodec;
const media = sdk.media;
const rtg = sdk.rtg;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const videocodec_init = @import("../videocodec_init.zig");
const media_init = @import("../../media/media_init.zig");
const audiocodec_init = @import("../../audiocodec/audiocodec_init.zig");
const sound_modules = @import("../../audiocodec/tests/modules.zig");
const container_modules = @import("../../media/tests/modules.zig");
const chip_init = @import("../../codecs/chip/chip_init.zig");
const mjpeg_init = @import("../../codecs/mjpeg/mjpeg_init.zig");
const h264_init = @import("../../codecs/h264/h264_init.zig");
const videoparse_init = @import("../../videoparse/videoparse_init.zig");
const av1_init = @import("../../codecs/av1/av1_init.zig");
const hevc_init = @import("../../codecs/hevc/hevc_init.zig");
const vp8_init = @import("../../codecs/vp8/vp8_init.zig");
const videoencode = @import("videoencode");
const module = @import("../../codecs/module.zig");
const _codec = @import("../codec/_codec.zig");
const vcodec = sdk.vcodec;
const loadfile = dos.loadfile;

const testing = std.testing;
const DosBase = sdk.interface.dos.DosBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;

test {
    _ = @import("../videocodec_lvo.zig");
    _ = @import("../../codecs/chip/annexb.zig");
    _ = @import("../../codecs/module.zig");
}

const clip_mov = @embedFile("clip.mov");
const clip_mp4 = @embedFile("clip.mp4");
const clip_ref = @embedFile("clip_ref.yuv");
const wide_mov = @embedFile("wide.mov");
const wide_ref = @embedFile("wide_ref.yuv");
const full_mov = @embedFile("full.mov");
const full_ref = @embedFile("full_ref.yuv");
const grey_mov = @embedFile("grey.mov");
const grey_ref = @embedFile("grey_ref.y");
const tiny_mp4 = @embedFile("tiny.mp4");
const tiny_ref = @embedFile("tiny_ref.yuv");
const av1_mp4 = @embedFile("av1.mp4");
const av1_ref = @embedFile("av1_ref.yuv");
const grey_av1_mp4 = @embedFile("grey_av1.mp4");
const grey_av1_ref = @embedFile("grey_av1_ref.y");
const hevc_mp4 = @embedFile("hevc.mp4");
const hevc_ref = @embedFile("hevc_ref.yuv");
const clip_mkv = @embedFile("clip.mkv");
const subs_mkv = @embedFile("subs.mkv");
const subs_ac3_ref = @embedFile("subs_ac3_ref.raw");
const clip_webm = @embedFile("clip.webm");
const subtitle = @import("../subtitle/_subtitle.zig");
const _stream = @import("../stream/_stream.zig");
const _ahead = @import("../ahead/_ahead.zig");

/// How far a sample of ours may be from ffmpeg's: two decoders' inverse
/// transforms round apart.
const near = 3;

// --- the rig ----------------------------------------------------------------------

/// The RAM disk behind WORK:, answering the test process's packets.
const Disk = struct {
    var port: exec.MsgPort = undefined;
    var disk: host.ram.RamDisk = undefined;
    var dl: *DosBase = undefined;

    fn wait(proc: *dos.Process, sys: *sdk.interface.exec.ExecBase) callconv(.c) *exec.Message {
        const pkt = dos.DosPacket.fromMessage(sys.GetMsg(&port).?);
        const reply = disk.answer(pkt);
        dl.ReplyPkt(pkt, reply.res1, reply.res2);
        return sys.GetMsg(&proc.msg_port).?;
    }
};

/// Memory lent to exec.
var lent: [3 * 1024 * 1024]u8 align(16) = undefined;

/// exec, utility and dos with memory lent; a process with WORK: behind
/// it; videocodec.library, media.library and audiocodec.library made, the
/// codec modules with videoparse.library and videoencode.library, and
/// videocodec opened. The writing tests (writing.zig) take it too.
pub const Rig = struct {
    db: *host.dos.DosBase,
    region: *exec.MemHeader = undefined,
    proc: dos.Process = .{},
    saved: ?*kexec.Task = null,
    library: *exec.Library = undefined,
    media_library: *exec.Library = undefined,
    audio_library: *exec.Library = undefined,
    sound_modules: sound_modules.Made = undefined,
    containers: container_modules.Made = undefined,
    chip_library: *exec.Library = undefined,
    mjpeg_library: *exec.Library = undefined,
    h264_library: *exec.Library = undefined,
    /// videoparse.library, which h264.vcodec reads its streams through.
    parse_library: *exec.Library = undefined,
    /// videoencode.library, which the encoders weigh their choices with.
    encode_library: *exec.Library = undefined,
    av1_library: *exec.Library = undefined,
    hevc_library: *exec.Library = undefined,
    vp8_library: *exec.Library = undefined,
    vcb: *VideoCodecBase = undefined,

    pub fn init(rig: *Rig) !void {
        rig.* = .{ .db = try host.dos.testSetUp() };
        rig.region = rig.sysLib().AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        rig.proc.task.node.name = "test process";
        host.dos_process.initMsgPort(&rig.proc);
        rig.saved = kexec.SysBase.cpu().this_task;
        kexec.SysBase.cpu().this_task = &rig.proc.task;

        const dl = rig.dosLib();
        Disk.dl = dl;
        Disk.port = .{ .flags = exec.PA_IGNORE };
        Disk.port.msg_list.init(.message);
        Disk.disk = try host.ram.RamDisk.init(rig.db.sys_base, dl, rig.db.utility_base, &Disk.port);
        const node = dl.MakeDosEntry("WORK", dos.DLT_DEVICE).?;
        node.task = &Disk.port;
        try testing.expect(dl.AddDosEntry(node));
        rig.proc.pkt_wait = &Disk.wait;

        rig.library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &videocodec_init.videocodec_library_tag, null) orelse return error.NoLibrary));
        rig.media_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &media_init.media_library_tag, null) orelse return error.NoLibrary));
        rig.audio_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &audiocodec_init.audiocodec_library_tag, null) orelse return error.NoLibrary));
        try sound_modules.make(kexec, &rig.sound_modules);
        try container_modules.make(kexec, &rig.containers);
        rig.chip_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &chip_init.chip_vcodec_tag.resident, null) orelse return error.NoLibrary));
        rig.mjpeg_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &mjpeg_init.mjpeg_vcodec_tag.resident, null) orelse return error.NoLibrary));
        rig.h264_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &h264_init.h264_vcodec_tag.resident, null) orelse return error.NoLibrary));
        rig.parse_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &videoparse_init.videoparse_library_tag, null) orelse return error.NoLibrary));
        rig.encode_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, videoencode.videoencode_library_tag, null) orelse return error.NoLibrary));
        rig.av1_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &av1_init.av1_vcodec_tag.resident, null) orelse return error.NoLibrary));
        rig.hevc_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &hevc_init.hevc_vcodec_tag.resident, null) orelse return error.NoLibrary));
        rig.vp8_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &vp8_init.vp8_vcodec_tag.resident, null) orelse return error.NoLibrary));
        _codec.test_modules = &modules;
        rig.vcb = @ptrCast(rig.sysLib().OpenLibrary(vc.VIDEOCODECNAME, 1) orelse return error.NoBase);
    }

    pub fn sysLib(_: *Rig) *sdk.interface.exec.ExecBase {
        return kexec.SysBase.iface();
    }

    pub fn dosLib(rig: *Rig) *DosBase {
        return host.dos.testBase(rig.db);
    }

    /// The libraries closed and expunged, the disk taken down, and
    /// nothing left behind.
    pub fn deinit(rig: *Rig) !void {
        rig.sysLib().CloseLibrary(rig.vcb.lib());
        _ = rig.sysLib().RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, vc.VIDEOCODECNAME) == null);
        _ = rig.sysLib().RemLibrary(rig.audio_library);
        sound_modules.take(rig.sysLib(), &rig.sound_modules);
        container_modules.take(rig.sysLib(), &rig.containers);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, ac.AUDIOCODECNAME) == null);
        _ = rig.sysLib().RemLibrary(rig.media_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, media.MEDIANAME) == null);
        _ = rig.sysLib().RemLibrary(rig.chip_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, chip_init.LIBRARY_NAME) == null);
        _ = rig.sysLib().RemLibrary(rig.mjpeg_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, mjpeg_init.LIBRARY_NAME) == null);
        _ = rig.sysLib().RemLibrary(rig.h264_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, h264_init.LIBRARY_NAME) == null);
        _ = rig.sysLib().RemLibrary(rig.parse_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, sdk.videoparse.VIDEOPARSENAME) == null);
        _ = rig.sysLib().RemLibrary(rig.encode_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, sdk.videoencode.VIDEOENCODENAME) == null);
        _ = rig.sysLib().RemLibrary(rig.av1_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, av1_init.LIBRARY_NAME) == null);
        _ = rig.sysLib().RemLibrary(rig.hevc_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, hevc_init.LIBRARY_NAME) == null);
        _ = rig.sysLib().RemLibrary(rig.vp8_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, vp8_init.LIBRARY_NAME) == null);
        _codec.test_modules = null;
        Disk.disk.deinit();
        kexec.SysBase.cpu().this_task = rig.saved.?;
        try host.dos.testTearDown(rig.db);
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        rig.sysLib().Remove(&rig.region.node);
        kexec.deinit();
    }

    /// A file on the disk.
    pub fn write(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
        const dl = rig.dosLib();
        const fh = dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
        defer _ = dl.Close(fh);
        try testing.expectEqual(@as(isize, @intCast(bytes.len)), dl.Write(fh, bytes.ptr, @intCast(bytes.len)));
    }

    pub fn open(rig: *Rig, name: [*:0]const u8, err: *i32) ?*vc.VideoStream {
        return rig.vcb.OpenVideoStream(&[_]utility.TagItem{
            .{ .tag = vc.VCA_Name, .data = @intFromPtr(name) },
            .{},
        }, err);
    }

    /// A film in memory, read where it lies.
    fn openBytes(rig: *Rig, bytes: []const u8, err: *i32) ?*vc.VideoStream {
        return rig.vcb.OpenVideoStream(&[_]utility.TagItem{
            .{ .tag = vc.VCA_Memory, .data = @intFromPtr(bytes.ptr) },
            .{ .tag = vc.VCA_MemorySize, .data = bytes.len },
            .{},
        }, err);
    }
};

/// A module of the table as LIBS:codecs/ would make it from its tag, by
/// the name the host's exec finds it under.
pub fn moduleOf(name: []const u8, tag: *const vcodec.ResidentVCodec) _codec.Module {
    var made: _codec.Module = .{ .codecs = tag.codecs, .kind = tag.kind, .priority = tag.priority, .version = tag.resident.version, .encodes = tag.encodes };
    @memcpy(made.name[0..name.len], name);
    return made;
}

/// The modules on the disk: the chip's, Motion JPEG's, H.264's, AV1's,
/// H.265's and VP8's.
pub const modules = [_]_codec.Module{
    moduleOf(chip_init.LIBRARY_NAME, &chip_init.chip_vcodec_tag),
    moduleOf(mjpeg_init.LIBRARY_NAME, &mjpeg_init.mjpeg_vcodec_tag),
    moduleOf(h264_init.LIBRARY_NAME, &h264_init.h264_vcodec_tag),
    moduleOf(av1_init.LIBRARY_NAME, &av1_init.av1_vcodec_tag),
    moduleOf(hevc_init.LIBRARY_NAME, &hevc_init.hevc_vcodec_tag),
    moduleOf(vp8_init.LIBRARY_NAME, &vp8_init.vp8_vcodec_tag),
};

/// Bytes in memory, handed over by a read function in pieces.
const Memory = struct {
    bytes: []const u8,
    at: usize = 0,

    fn read(data: ?*anyopaque, buffer: [*]u8, length: u32) callconv(.c) i32 {
        const memory: *Memory = @ptrCast(@alignCast(data.?));
        const count = @min(@as(usize, length), 1000, memory.bytes.len - memory.at);
        @memcpy(buffer[0..count], memory.bytes[memory.at..][0..count]);
        memory.at += count;
        return @intCast(count);
    }
};

/// A plane of ours - `pitch` bytes a row - against ffmpeg's, `width` by
/// `height`, rows `step` apart in it: no sample further than `near`.
fn expectPlane(ours: [*]const u8, pitch: u32, reference: []const u8, width: usize, height: usize, step: usize) !void {
    var worst: u32 = 0;
    for (0..height) |y| {
        for (0..width) |x| {
            const a = ours[y * pitch + x];
            const b = reference[y * step * width + x];
            worst = @max(worst, @abs(@as(i32, a) - b));
        }
    }
    if (worst > near) {
        std.debug.print("a sample {d} from ffmpeg's\n", .{worst});
        return error.TooFar;
    }
}

/// A frame of an I420 picture against ffmpeg's yuvj420p frame.
fn expectFrame(frame: *const vc.VideoFrame, reference: []const u8) !void {
    const w: usize = frame.width;
    const h: usize = frame.height;
    const p = frame.picture;
    try testing.expectEqual(rtg.RTGYUV_I420, p.layout);
    try testing.expectEqual(rtg.RTGYUV_BT601, p.matrix);
    try testing.expectEqual(rtg.RTGYUV_FULL, p.range);
    try expectPlane(p.y, p.y_pitch, reference[0 .. w * h], w, h, 1);
    const cw = (w + 1) / 2;
    const ch = (h + 1) / 2;
    try expectPlane(p.cb, p.c_pitch, reference[w * h ..][0 .. cw * ch], cw, ch, 1);
    try expectPlane(p.cr.?, p.c_pitch, reference[w * h + cw * ch ..][0 .. cw * ch], cw, ch, 1);
}

// --- the tests --------------------------------------------------------------------

test "IdentifyVideo: H.264, AV1, H.265, MJPEG in MPEG-4's entry, an index at the end, not a film" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try testing.expectEqual(vc.VCODEC_H264, vcb.IdentifyVideo(tiny_mp4, tiny_mp4.len));
    try testing.expectEqual(vc.VCODEC_AV1, vcb.IdentifyVideo(av1_mp4, av1_mp4.len));
    try testing.expectEqual(vc.VCODEC_H265, vcb.IdentifyVideo(hevc_mp4, hevc_mp4.len));
    try testing.expectEqual(vc.VCODEC_MJPEG, vcb.IdentifyVideo(clip_mp4, clip_mp4.len));
    // The index behind the bytes given: nothing yet.
    try testing.expectEqual(vc.VCODEC_UNKNOWN, vcb.IdentifyVideo(clip_mov, 4096));
    try testing.expectEqual(vc.VCODEC_MJPEG, vcb.IdentifyVideo(clip_mov, clip_mov.len));
    try testing.expectEqual(vc.VCODEC_UNKNOWN, vcb.IdentifyVideo(tiny_mp4, 64));
    try testing.expectEqual(vc.VCODEC_UNKNOWN, vcb.IdentifyVideo("RIFF....WAVEfmt ", 16));
}

test "a Motion JPEG film with sound: its info, every frame near ffmpeg's, its sound, the end" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:clip.mov", clip_mov);
    var err: i32 = -99;
    const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    try testing.expectEqual(vc.VCERR_OK, err);

    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_MJPEG, info.codec);
    try testing.expectEqual(@as(u32, 96), info.width);
    try testing.expectEqual(@as(u32, 64), info.height);
    try testing.expectEqual(@as(u32, 10), info.rate_num);
    try testing.expectEqual(@as(u32, 1), info.rate_den);
    try testing.expectEqual(@as(u32, 10), info.frames);
    try testing.expectEqual(@as(u64, 1_000_000), info.duration);
    try testing.expectEqual(@as(u32, 1), info.seekable);
    try testing.expectEqual(ac.ACODEC_AAC, info.sound_codec);
    try testing.expectEqual(@as(u32, 22050), info.sound_rate);
    try testing.expectEqual(@as(u32, 1), info.sound_channels);

    const frame_bytes = 96 * 64 * 3 / 2;
    var frame: vc.VideoFrame = .{};
    for (0..10) |n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
        try testing.expectEqual(@as(u32, @intCast(n)), frame.number);
        try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
        try testing.expectEqual(@as(u32, 96), frame.width);
        try testing.expectEqual(@as(u32, 64), frame.height);
        if (n == 0) try expectFrame(&frame, clip_ref[0..frame_bytes]);
        if (n == 9) try expectFrame(&frame, clip_ref[frame_bytes..]);
        vcb.ReleaseVideoFrame(film, &frame);
        try testing.expectEqual(@as(u32, 0), frame.private[1]);
    }
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));

    // The sound: the whole second, then the end.
    var samples: [1000]i16 = undefined;
    var total: u32 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, &samples, samples.len);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    try testing.expectEqual(@as(u32, 22050), total);
}

test "a Motion JPEG film in Matroska: what it is by its tracks, every frame as the MOV's, its sound to the millisecond" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try testing.expectEqual(vc.VCODEC_MJPEG, vcb.IdentifyVideo(clip_mkv, clip_mkv.len));
    // Its tracks cut off: nothing yet.
    try testing.expectEqual(vc.VCODEC_UNKNOWN, vcb.IdentifyVideo(clip_mkv, 300));

    try rig.write("WORK:clip.mkv", clip_mkv);
    var err: i32 = -99;
    const film = rig.open("WORK:clip.mkv", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_MJPEG, info.codec);
    try testing.expectEqual(@as(u32, 96), info.width);
    try testing.expectEqual(@as(u32, 64), info.height);
    try testing.expectEqual(@as(u32, 10), info.rate_num);
    try testing.expectEqual(@as(u32, 1), info.rate_den);
    try testing.expectEqual(@as(u32, 1), info.seekable);
    try testing.expectEqual(ac.ACODEC_AAC, info.sound_codec);
    try testing.expectEqual(@as(u32, 22050), info.sound_rate);
    try testing.expectEqual(@as(u32, 1), info.sound_channels);

    const frame_bytes = 96 * 64 * 3 / 2;
    var frame: vc.VideoFrame = .{};
    for (0..10) |n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
        try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
        if (n == 0) try expectFrame(&frame, clip_ref[0..frame_bytes]);
        if (n == 9) try expectFrame(&frame, clip_ref[frame_bytes..]);
        vcb.ReleaseVideoFrame(film, &frame);
    }
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));

    // The sound's track lasts 1046 ms to the millisecond, its priming of
    // 46.44 ms with it: 22040 frames of the 22050.
    var samples: [1000]i16 = undefined;
    var total: u32 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, &samples, samples.len);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    try testing.expectEqual(@as(u32, 22040), total);
}

test "frames held and given back; a seek moves the pictures and the sound together" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:clip.mov", clip_mov);
    var err: i32 = 0;
    const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);

    var frames: [vc.VIDEO_HELD_FRAMES]vc.VideoFrame = @splat(.{});
    for (&frames, 0..) |*frame, n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, frame));
        try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
    }
    // Each frame its own planes, as they were.
    try testing.expect(frames[0].picture.y != frames[1].picture.y);
    var extra: vc.VideoFrame = .{};
    try testing.expectEqual(vc.VCERR_BUSY, vcb.DecodeVideoFrame(film, &extra));
    var first = frames[0];
    vcb.ReleaseVideoFrame(film, &frames[0]);
    // Given back twice, or a copy of one given back: passed by.
    vcb.ReleaseVideoFrame(film, &frames[0]);
    vcb.ReleaseVideoFrame(film, &first);
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 300_000), extra.time);
    vcb.ReleaseVideoFrame(film, &extra);
    vcb.ReleaseVideoFrame(film, &frames[1]);

    // Every picture is a key frame: a seek lands on the one at or before.
    try testing.expectEqual(@as(i64, 400_000), vcb.SeekVideo(film, 450_000));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 400_000), extra.time);
    try testing.expectEqual(@as(u32, 0), extra.number);
    vcb.ReleaseVideoFrame(film, &extra);
    // The sound from 0.4 s on.
    var samples: [1000]i16 = undefined;
    var total: u32 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, &samples, samples.len);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    try testing.expectEqual(@as(u32, 22050 - 8820), total);
    // Before the start: the first.
    try testing.expectEqual(@as(i64, 0), vcb.SeekVideo(film, -5_000_000));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 0), extra.time);
    vcb.ReleaseVideoFrame(film, &extra);
    // Closed with a frame still lent: it goes with the stream.
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
}

test "decoded ahead: the queue filled to its length, frames in order from it, held and given back, emptied by a seek, the end said again" {
    // The process's work is done here, a step at a time.
    _ahead.decode_inline = true;
    defer _ahead.decode_inline = false;
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:clip.mov", clip_mov);
    var err: i32 = 0;
    const film = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:clip.mov") },
        .{ .tag = vc.VCA_DecodeAhead, .data = 2 },
        .{},
    }, &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    const s = _stream.of(film);
    const ahead = s.ahead orelse return error.NotAhead;
    try testing.expectEqual(vc.VIDEO_HELD_FRAMES + 2, s.slots);

    // Two frames, and the queue is full.
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(_ahead.Stepped.idle, _ahead.step(ahead));
    try testing.expectEqual(@as(u32, 2), ahead.count);

    // Taken in order - the third decoded when the queue is empty - and
    // each its own planes.
    var frames: [vc.VIDEO_HELD_FRAMES]vc.VideoFrame = @splat(.{});
    for (&frames, 0..) |*frame, n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, frame));
        try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
        try testing.expectEqual(@as(u32, @intCast(n)), frame.number);
    }
    try testing.expect(frames[0].picture.y != frames[2].picture.y);
    // The queue fills behind the three held: every slot in use.
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(_ahead.Stepped.idle, _ahead.step(ahead));
    var extra: vc.VideoFrame = .{};
    try testing.expectEqual(vc.VCERR_BUSY, vcb.DecodeVideoFrame(film, &extra));

    // Given back - twice is passed by - and handed to the decoder by the
    // next step, which decodes into it.
    vcb.ReleaseVideoFrame(film, &frames[0]);
    vcb.ReleaseVideoFrame(film, &frames[0]);
    try testing.expectEqual(@as(u32, 1), @popCount(ahead.given_back));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 300_000), extra.time);
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(@as(u32, 0), ahead.given_back);
    try testing.expectEqual(@as(u32, 2), ahead.count);

    // A seek: what was queued goes back, decoding goes on from the key
    // frame.
    try testing.expectEqual(@as(i64, 700_000), vcb.SeekVideo(film, 750_000));
    try testing.expectEqual(@as(u32, 0), ahead.count);
    vcb.ReleaseVideoFrame(film, &extra);
    vcb.ReleaseVideoFrame(film, &frames[1]);
    vcb.ReleaseVideoFrame(film, &frames[2]);
    var count: u32 = 0;
    while (vcb.DecodeVideoFrame(film, &extra) == vc.VCERR_OK) : (count += 1) {
        try testing.expectEqual(@as(i64, 700_000) + @as(i64, count) * 100_000, extra.time);
        try testing.expectEqual(count, extra.number);
        vcb.ReleaseVideoFrame(film, &extra);
    }
    try testing.expectEqual(@as(u32, 3), count);
    // The end, said again until a seek.
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 0), vcb.SeekVideo(film, 0));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &extra));
    try testing.expectEqual(@as(i64, 0), extra.time);

    // Asked about while a frame is queued.
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(@as(u32, 96), info.width);
    var decoder: vc.VideoDecoderInfo = .{};
    vcb.GetVideoDecoder(film, &decoder);
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, decoder.kind);

    // No more than VIDEO_MOST_AHEAD; none for a film read through a
    // function, which is decoded on the caller's task.
    const most = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:clip.mov") },
        .{ .tag = vc.VCA_DecodeAhead, .data = 99 },
        .{},
    }, &err) orelse return error.NoStream;
    try testing.expectEqual(vc.VIDEO_HELD_FRAMES + vc.VIDEO_MOST_AHEAD, _stream.of(most).slots);
    vcb.CloseVideoStream(most);
    var memory: Memory = .{ .bytes = clip_mp4 };
    const read = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_ReadFunc, .data = @intFromPtr(&Memory.read) },
        .{ .tag = vc.VCA_ReadData, .data = @intFromPtr(&memory) },
        .{ .tag = vc.VCA_DecodeAhead, .data = 2 },
        .{},
    }, &err) orelse return error.NoStream;
    try testing.expect(_stream.of(read).ahead == null);
    try testing.expectEqual(vc.VIDEO_HELD_FRAMES, _stream.of(read).slots);
    vcb.CloseVideoStream(read);
    // Closed with a frame held and one queued: they go with the stream.
}

/// Every plane of a Motion JPEG frame, and each of its rows, starts on 16
/// bytes, as a display's video layer reads them.
fn expectLayerReads(picture: *const rtg.RtgYuv) !void {
    try testing.expectEqual(@as(usize, 0), @intFromPtr(picture.y) % 16);
    try testing.expectEqual(@as(usize, 0), @intFromPtr(picture.cb) % 16);
    try testing.expectEqual(@as(usize, 0), @intFromPtr(picture.cr.?) % 16);
    try testing.expectEqual(@as(u32, 0), picture.y_pitch % 16);
    try testing.expectEqual(@as(u32, 0), picture.c_pitch % 16);
}

test "colour halved across, kept whole, and none: the frame in I420 all the same" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    var err: i32 = 0;
    var frame: vc.VideoFrame = .{};
    const w = 90;
    const h = 60;

    // 4:2:2: every other colour row of ffmpeg's.
    try rig.write("WORK:wide.mov", wide_mov);
    const wide = rig.open("WORK:wide.mov", &err) orelse return error.NoStream;
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(wide, &frame));
    try testing.expectEqual(@as(u32, w), frame.width);
    try expectPlane(frame.picture.y, frame.picture.y_pitch, wide_ref[0 .. w * h], w, h, 1);
    try expectPlane(frame.picture.cb, frame.picture.c_pitch, wide_ref[w * h ..][0 .. 45 * 60], 45, 30, 2);
    try expectPlane(frame.picture.cr.?, frame.picture.c_pitch, wide_ref[w * h + 45 * 60 ..][0 .. 45 * 60], 45, 30, 2);
    try expectLayerReads(&frame.picture);
    vcb.ReleaseVideoFrame(wide, &frame);
    vcb.CloseVideoStream(wide);

    // 4:4:4: ffmpeg's colour averaged two by two.
    try rig.write("WORK:full.mov", full_mov);
    const full = rig.open("WORK:full.mov", &err) orelse return error.NoStream;
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(full, &frame));
    try expectPlane(frame.picture.y, frame.picture.y_pitch, full_ref[0 .. w * h], w, h, 1);
    // Its rows on 16 bytes, where a video layer reads them.
    try testing.expectEqual(@as(u32, 48), frame.picture.c_pitch);
    try expectLayerReads(&frame.picture);
    var halved: [2][45 * 30]u8 = undefined;
    for (0..2) |plane| {
        const from = full_ref[w * h * (plane + 1) ..][0 .. w * h];
        for (0..30) |y| {
            for (0..45) |x| {
                const sum = @as(u32, from[2 * y * w + 2 * x]) + from[2 * y * w + 2 * x + 1] +
                    from[(2 * y + 1) * w + 2 * x] + from[(2 * y + 1) * w + 2 * x + 1];
                halved[plane][y * 45 + x] = @intCast((sum + 2) / 4);
            }
        }
    }
    try expectPlane(frame.picture.cb, frame.picture.c_pitch, &halved[0], 45, 30, 1);
    try expectPlane(frame.picture.cr.?, frame.picture.c_pitch, &halved[1], 45, 30, 1);
    vcb.ReleaseVideoFrame(full, &frame);
    vcb.CloseVideoStream(full);

    // Grey: its brightness, and the colour planes the middle.
    try rig.write("WORK:grey.mov", grey_mov);
    const grey = rig.open("WORK:grey.mov", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(grey);
    for (0..2) |n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(grey, &frame));
        try testing.expectEqual(@as(u32, 64), frame.width);
        if (n == 0) try expectPlane(frame.picture.y, frame.picture.y_pitch, grey_ref, 64, 48, 1);
        try expectLayerReads(&frame.picture);
        for (0..24) |y| {
            for (0..32) |x| {
                try testing.expectEqual(@as(u8, 128), frame.picture.cb[y * frame.picture.c_pitch + x]);
                try testing.expectEqual(@as(u8, 128), frame.picture.cr.?[y * frame.picture.c_pitch + x]);
            }
        }
        vcb.ReleaseVideoFrame(grey, &frame);
    }
}

test "H.264 in software: every frame as ffmpeg's, in the order shown, at its time; a seek back to the start" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:tiny.mp4", tiny_mp4);
    var err: i32 = -99;
    const film = rig.open("WORK:tiny.mp4", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    try testing.expectEqual(vc.VCERR_OK, err);

    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_H264, info.codec);
    try testing.expectEqual(@as(u32, 64), info.width);
    try testing.expectEqual(@as(u32, 48), info.height);
    try testing.expectEqual(@as(u32, 5), info.frames);

    const frame_bytes = 64 * 48 * 3 / 2;
    var frame: vc.VideoFrame = .{};
    for (0..2) |round| {
        for (0..5) |n| {
            try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
            try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
            try testing.expectEqual(@as(u32, 64), frame.width);
            try testing.expectEqual(@as(u32, 48), frame.height);
            const p = frame.picture;
            try testing.expectEqual(rtg.RTGYUV_I420, p.layout);
            // No VUI and fewer than 720 rows: BT.601, video's range.
            try testing.expectEqual(rtg.RTGYUV_BT601, p.matrix);
            try testing.expectEqual(rtg.RTGYUV_LIMITED, p.range);
            const reference = tiny_ref[n * frame_bytes ..][0..frame_bytes];
            for (0..48) |y| try testing.expectEqualSlices(u8, reference[y * 64 ..][0..64], p.y[y * p.y_pitch ..][0..64]);
            for (0..24) |y| {
                try testing.expectEqualSlices(u8, reference[64 * 48 + y * 32 ..][0..32], p.cb[y * p.c_pitch ..][0..32]);
                try testing.expectEqualSlices(u8, reference[64 * 48 * 5 / 4 + y * 32 ..][0..32], p.cr.?[y * p.c_pitch ..][0..32]);
            }
            vcb.ReleaseVideoFrame(film, &frame);
        }
        try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
        if (round == 0) try testing.expectEqual(@as(i64, 0), vcb.SeekVideo(film, 0));
    }
}

test "AV1 in software, from an MP4 with its av1C: every frame as dav1d's, at its time; a seek back to the start; grey given colour" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:av1.mp4", av1_mp4);
    var err: i32 = -99;
    const film = rig.open("WORK:av1.mp4", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    try testing.expectEqual(vc.VCERR_OK, err);

    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_AV1, info.codec);
    try testing.expectEqual(@as(u32, 64), info.width);
    try testing.expectEqual(@as(u32, 48), info.height);
    try testing.expectEqual(@as(u32, 5), info.frames);

    const frame_bytes = 64 * 48 * 3 / 2;
    var frame: vc.VideoFrame = .{};
    for (0..2) |round| {
        for (0..5) |n| {
            try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
            try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
            try testing.expectEqual(@as(u32, 64), frame.width);
            try testing.expectEqual(@as(u32, 48), frame.height);
            const p = frame.picture;
            try testing.expectEqual(rtg.RTGYUV_I420, p.layout);
            // No matrix said and fewer than 720 rows: BT.601, video's
            // range.
            try testing.expectEqual(rtg.RTGYUV_BT601, p.matrix);
            try testing.expectEqual(rtg.RTGYUV_LIMITED, p.range);
            const reference = av1_ref[n * frame_bytes ..][0..frame_bytes];
            for (0..48) |y| try testing.expectEqualSlices(u8, reference[y * 64 ..][0..64], p.y[y * p.y_pitch ..][0..64]);
            for (0..24) |y| {
                try testing.expectEqualSlices(u8, reference[64 * 48 + y * 32 ..][0..32], p.cb[y * p.c_pitch ..][0..32]);
                try testing.expectEqualSlices(u8, reference[64 * 48 * 5 / 4 + y * 32 ..][0..32], p.cr.?[y * p.c_pitch ..][0..32]);
            }
            vcb.ReleaseVideoFrame(film, &frame);
        }
        try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
        if (round == 0) try testing.expectEqual(@as(i64, 0), vcb.SeekVideo(film, 0));
    }

    // Monochrome: the brightness as dav1d's, the colour grey.
    try rig.write("WORK:grey_av1.mp4", grey_av1_mp4);
    const grey = rig.open("WORK:grey_av1.mp4", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(grey);
    const grey_value = [_]u8{128} ** 32;
    for (0..3) |n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(grey, &frame));
        const p = frame.picture;
        const reference = grey_av1_ref[n * 64 * 48 ..][0 .. 64 * 48];
        for (0..48) |y| try testing.expectEqualSlices(u8, reference[y * 64 ..][0..64], p.y[y * p.y_pitch ..][0..64]);
        for (0..24) |y| {
            try testing.expectEqualSlices(u8, &grey_value, p.cb[y * p.c_pitch ..][0..32]);
            try testing.expectEqualSlices(u8, &grey_value, p.cr.?[y * p.c_pitch ..][0..32]);
        }
        vcb.ReleaseVideoFrame(grey, &frame);
    }
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(grey, &frame));
}

/// av1.mp4's pictures written by media.library into a file of `kind`
/// at `name`, as a track of `width` x `height` with `crop_left` and
/// `crop_top` cropped: the rest of the 64 x 48 its sequence header codes
/// cropped at the right and the bottom as AddMediaTrack finds it.
fn writeCropped(rig: *Rig, name: [*:0]const u8, kind: u32, width: u32, height: u32, crop_left: u32, crop_top: u32) !void {
    const sys = rig.sysLib();
    const mb: *sdk.interface.media.MediaBase = @ptrCast(sys.OpenLibrary(media.MEDIANAME, 1) orelse return error.NoMedia);
    defer sys.CloseLibrary(mb.lib());
    var err: i32 = -1;
    const film = mb.OpenMedia(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr("WORK:av1.mp4") },
        .{},
    }, &err) orelse return error.NoFilm;
    defer mb.CloseMedia(film);
    var track: media.MediaTrack = .{};
    try testing.expectEqual(media.MERR_OK, mb.GetMediaTrack(film, 0, &track));
    track.width = width;
    track.height = height;
    track.crop_left = crop_left;
    track.crop_top = crop_top;
    const writer = mb.OpenMediaWriter(&[_]utility.TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(name) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{},
    }, &err) orelse return error.NoWriter;
    try testing.expectEqual(@as(i32, 0), mb.AddMediaTrack(writer, &track));
    var packet: media.MediaPacket = .{};
    while (mb.ReadMediaPacket(film, 0, &packet) == media.MERR_OK) try testing.expectEqual(media.MERR_OK, mb.WriteMediaPacket(writer, 0, &packet));
    try testing.expectEqual(media.MERR_OK, mb.CloseMediaWriter(writer));
}

test "AV1 cropped by its container - Matroska's PixelCrop, an MP4's clean aperture: every frame the part shown of dav1d's, its size the stream's too" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:av1.mp4", av1_mp4);
    // 64 x 48 coded, 56 x 40 shown from 4 across and 4 down; and 59 x 45
    // from 3 across and 1 down, whose left and top are taken in whole
    // pairs - 2 and 0 - the pixel left over shown: 60 x 46.
    const cases = [_]struct { name: [*:0]const u8, kind: u32, width: u32, height: u32, left: u32, top: u32, shown_width: u32, shown_height: u32, from_x: usize, from_y: usize }{
        .{ .name = "WORK:crop.mkv", .kind = media.MEDIA_MKV, .width = 56, .height = 40, .left = 4, .top = 4, .shown_width = 56, .shown_height = 40, .from_x = 4, .from_y = 4 },
        .{ .name = "WORK:crop.mp4", .kind = media.MEDIA_MP4, .width = 56, .height = 40, .left = 4, .top = 4, .shown_width = 56, .shown_height = 40, .from_x = 4, .from_y = 4 },
        .{ .name = "WORK:odd.mkv", .kind = media.MEDIA_MKV, .width = 59, .height = 45, .left = 3, .top = 1, .shown_width = 60, .shown_height = 46, .from_x = 2, .from_y = 0 },
    };
    const frame_bytes = 64 * 48 * 3 / 2;
    for (cases) |case| {
        try writeCropped(&rig, case.name, case.kind, case.width, case.height, case.left, case.top);
        var err: i32 = -99;
        const film = rig.open(case.name, &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        var info: vc.VideoStreamInfo = .{};
        vcb.GetVideoStreamInfo(film, &info);
        try testing.expectEqual(case.shown_width, info.width);
        try testing.expectEqual(case.shown_height, info.height);
        var frame: vc.VideoFrame = .{};
        for (0..5) |n| {
            try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
            try testing.expectEqual(case.shown_width, frame.width);
            try testing.expectEqual(case.shown_height, frame.height);
            const p = frame.picture;
            const reference = av1_ref[n * frame_bytes ..][0..frame_bytes];
            const w = case.shown_width;
            for (0..case.shown_height) |y| try testing.expectEqualSlices(u8, reference[(y + case.from_y) * 64 + case.from_x ..][0..w], p.y[y * p.y_pitch ..][0..w]);
            for (0..case.shown_height / 2) |y| {
                const at = (y + case.from_y / 2) * 32 + case.from_x / 2;
                try testing.expectEqualSlices(u8, reference[64 * 48 + at ..][0 .. w / 2], p.cb[y * p.c_pitch ..][0 .. w / 2]);
                try testing.expectEqualSlices(u8, reference[64 * 48 * 5 / 4 + at ..][0 .. w / 2], p.cr.?[y * p.c_pitch ..][0 .. w / 2]);
            }
            vcb.ReleaseVideoFrame(film, &frame);
        }
        try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
    }
}

test "H.265 in software, from an MP4 with its hvcC: every frame as ffmpeg's, in the order shown, at its time, its window cut out; a seek back to the start" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    try rig.write("WORK:hevc.mp4", hevc_mp4);
    var err: i32 = -99;
    const film = rig.open("WORK:hevc.mp4", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    try testing.expectEqual(vc.VCERR_OK, err);

    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(vc.VCODEC_H265, info.codec);
    try testing.expectEqual(@as(u32, 62), info.width);
    try testing.expectEqual(@as(u32, 46), info.height);
    try testing.expectEqual(@as(u32, 5), info.frames);

    const w = 62;
    const h = 46;
    const frame_bytes = w * h + 2 * 31 * 23;
    var frame: vc.VideoFrame = .{};
    for (0..2) |round| {
        for (0..5) |n| {
            try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
            try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
            try testing.expectEqual(@as(u32, w), frame.width);
            try testing.expectEqual(@as(u32, h), frame.height);
            const p = frame.picture;
            try testing.expectEqual(rtg.RTGYUV_I420, p.layout);
            // No matrix said and fewer than 720 rows: BT.601, video's
            // range.
            try testing.expectEqual(rtg.RTGYUV_BT601, p.matrix);
            try testing.expectEqual(rtg.RTGYUV_LIMITED, p.range);
            const reference = hevc_ref[n * frame_bytes ..][0..frame_bytes];
            for (0..h) |y| try testing.expectEqualSlices(u8, reference[y * w ..][0..w], p.y[y * p.y_pitch ..][0..w]);
            for (0..23) |y| {
                try testing.expectEqualSlices(u8, reference[w * h + y * 31 ..][0..31], p.cb[y * p.c_pitch ..][0..31]);
                try testing.expectEqualSlices(u8, reference[w * h + 31 * 23 + y * 31 ..][0..31], p.cr.?[y * p.c_pitch ..][0..31]);
            }
            vcb.ReleaseVideoFrame(film, &frame);
        }
        try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
        if (round == 0) try testing.expectEqual(@as(i64, 0), vcb.SeekVideo(film, 0));
    }
}

test "what does not open, and a film through a read function: pictures alone, no seek" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;
    var err: i32 = 0;

    // H.264 with no module for it.
    try rig.write("WORK:tiny.mp4", tiny_mp4);
    const chip_mjpeg = modules[0..2];
    _codec.test_modules = chip_mjpeg;
    try testing.expect(rig.open("WORK:tiny.mp4", &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    _codec.test_modules = &modules;
    // Not a film; no file; no source.
    try rig.write("WORK:text", "Not a film at all, only words.");
    try testing.expect(rig.open("WORK:text", &err) == null);
    try testing.expectEqual(vc.VCERR_UNKNOWN, err);
    try testing.expect(rig.open("WORK:nothing", &err) == null);
    try testing.expectEqual(vc.VCERR_OPEN, err);
    try testing.expect(vcb.OpenVideoStream(null, &err) == null);
    try testing.expectEqual(vc.VCERR_OPEN, err);

    // Its sound left out by VCA_Sound.
    try rig.write("WORK:clip.mp4", clip_mp4);
    const quiet = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr("WORK:clip.mp4") },
        .{ .tag = vc.VCA_Sound, .data = 0 },
        .{},
    }, &err) orelse return error.NoStream;
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(quiet, &info);
    try testing.expectEqual(vc.VCODEC_MJPEG, info.codec);
    try testing.expectEqual(@as(u32, 0), info.sound_codec);
    var samples: [100]i16 = undefined;
    try testing.expectEqual(vc.VCERR_NOSOUND, vcb.DecodeVideoSound(quiet, &samples, samples.len));
    vcb.CloseVideoStream(quiet);

    // Through a read function: every picture, no sound, no seek.
    var memory: Memory = .{ .bytes = clip_mp4 };
    const film = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_ReadFunc, .data = @intFromPtr(&Memory.read) },
        .{ .tag = vc.VCA_ReadData, .data = @intFromPtr(&memory) },
        .{},
    }, &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(@as(u32, 48), info.width);
    try testing.expectEqual(@as(u32, 0), info.seekable);
    try testing.expectEqual(@as(u32, 0), info.sound_codec);
    try testing.expectEqual(vc.VCERR_NOSEEK, vcb.SeekVideo(film, 0));
    var frame: vc.VideoFrame = .{};
    var count: u32 = 0;
    while (vcb.DecodeVideoFrame(film, &frame) == vc.VCERR_OK) : (count += 1) {
        try testing.expectEqual(@as(i64, count * 200_000), frame.time);
        vcb.ReleaseVideoFrame(film, &frame);
    }
    try testing.expectEqual(@as(u32, 5), count);
}

/// Two frames of a 4:2:0 picture alike: the same time, number and size,
/// and every sample of their planes the same.
fn expectSameFrame(a: *const vc.VideoFrame, b: *const vc.VideoFrame) !void {
    try testing.expectEqual(a.time, b.time);
    try testing.expectEqual(a.number, b.number);
    try testing.expectEqual(a.width, b.width);
    try testing.expectEqual(a.height, b.height);
    const p = a.picture;
    const q = b.picture;
    try testing.expectEqual(p.layout, q.layout);
    const w: usize = a.width;
    const h: usize = a.height;
    for (0..h) |y| try testing.expectEqualSlices(u8, p.y[y * p.y_pitch ..][0..w], q.y[y * q.y_pitch ..][0..w]);
    // NV12's chroma interleaved, a row as wide as the luma's; I420's a
    // plane each, half as wide.
    const cw = if (p.layout == rtg.RTGYUV_NV12) (w + 1) / 2 * 2 else (w + 1) / 2;
    for (0..(h + 1) / 2) |y| {
        try testing.expectEqualSlices(u8, p.cb[y * p.c_pitch ..][0..cw], q.cb[y * q.c_pitch ..][0..cw]);
        if (p.layout != rtg.RTGYUV_NV12) try testing.expectEqualSlices(u8, p.cr.?[y * p.c_pitch ..][0..cw], q.cr.?[y * q.c_pitch ..][0..cw]);
    }
}

/// Up to `samples.len` samples of each film's sound, as many of each, the
/// same: how many frames of sound that was.
fn expectSameSound(vcb: *VideoCodecBase, a: *vc.VideoStream, b: *vc.VideoStream, samples: []i16, other: []i16, channels: u32) !u32 {
    var total: u32 = 0;
    const frames: u32 = @intCast(samples.len / @max(channels, 1));
    while (true) {
        const got = vcb.DecodeVideoSound(a, samples.ptr, frames);
        try testing.expectEqual(got, vcb.DecodeVideoSound(b, other.ptr, frames));
        try testing.expect(got >= 0);
        if (got <= 0) break;
        const count: usize = @as(usize, @intCast(got)) * channels;
        try testing.expectEqualSlices(i16, samples[0..count], other[0..count]);
        total += @intCast(got);
    }
    return total;
}

/// `bytes` opened as a file on the disk and as bytes in memory: the same
/// film - what it is, every frame sample for sample, its sound sample for
/// sample - and a move to its middle lands both on the same frame, with
/// the same sound after it. The film's info.
fn expectSameAsFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !vc.VideoStreamInfo {
    const vcb = rig.vcb;
    try rig.write(name, bytes);
    var err: i32 = -99;
    const from_file = rig.open(name, &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(from_file);
    err = -99;
    const from_memory = rig.openBytes(bytes, &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(from_memory);
    try testing.expectEqual(vc.VCERR_OK, err);

    var file_info: vc.VideoStreamInfo = .{};
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(from_file, &file_info);
    vcb.GetVideoStreamInfo(from_memory, &info);
    try testing.expectEqualSlices(u8, std.mem.asBytes(&file_info), std.mem.asBytes(&info));
    try testing.expectEqual(@as(u32, 1), info.seekable);

    var one: vc.VideoFrame = .{};
    var two: vc.VideoFrame = .{};
    var count: u32 = 0;
    while (true) : (count += 1) {
        const got = vcb.DecodeVideoFrame(from_file, &one);
        try testing.expectEqual(got, vcb.DecodeVideoFrame(from_memory, &two));
        if (got != vc.VCERR_OK) break;
        try expectSameFrame(&one, &two);
        vcb.ReleaseVideoFrame(from_file, &one);
        vcb.ReleaseVideoFrame(from_memory, &two);
    }
    try testing.expect(count > 1);
    var samples: [2000]i16 = undefined;
    var other: [2000]i16 = undefined;
    if (info.sound_codec != 0) try testing.expect(try expectSameSound(vcb, from_file, from_memory, &samples, &other, info.sound_channels) > 0);

    // Moved: the same key frame, the same pictures and sound from there.
    const middle: i64 = @intCast(info.duration / 2);
    const landed = vcb.SeekVideo(from_file, middle);
    try testing.expect(landed >= 0 and landed <= middle);
    try testing.expectEqual(landed, vcb.SeekVideo(from_memory, middle));
    for (0..2) |_| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(from_file, &one));
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(from_memory, &two));
        try expectSameFrame(&one, &two);
        vcb.ReleaseVideoFrame(from_file, &one);
        vcb.ReleaseVideoFrame(from_memory, &two);
    }
    if (info.sound_codec != 0) _ = try expectSameSound(vcb, from_file, from_memory, &samples, &other, info.sound_channels);
    return info;
}

test "a film in memory - WebM, MP4, MOV, Matroska - read where it lies: what a file gives, its sound, seeks, decoded ahead, its subtitles" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const vcb = rig.vcb;

    // WebM: VP8 and Opus.
    const webm = try expectSameAsFile(&rig, "WORK:clip.webm", clip_webm);
    try testing.expectEqual(vc.VCODEC_VP8, webm.codec);
    try testing.expectEqual(@as(u32, 64), webm.width);
    try testing.expectEqual(@as(u32, 48), webm.height);
    try testing.expectEqual(ac.ACODEC_OPUS, webm.sound_codec);
    try testing.expectEqual(@as(u32, 48000), webm.sound_rate);
    // An MP4 with its index in front, a MOV with it behind - which a read
    // function cannot have - and Matroska: Motion JPEG and AAC.
    const mp4 = try expectSameAsFile(&rig, "WORK:clip.mp4", clip_mp4);
    try testing.expectEqual(ac.ACODEC_AAC, mp4.sound_codec);
    const mov = try expectSameAsFile(&rig, "WORK:clip.mov", clip_mov);
    try testing.expectEqual(ac.ACODEC_AAC, mov.sound_codec);
    _ = try expectSameAsFile(&rig, "WORK:clip.mkv", clip_mkv);

    // The WebM in memory on its own: its key frames every half second,
    // a move to 0.7 s lands on the one at 0.5 s, pictures and sound.
    var err: i32 = -99;
    const film = rig.openBytes(clip_webm, &err) orelse return error.NoStream;
    var frame: vc.VideoFrame = .{};
    try testing.expectEqual(@as(i64, 500_000), vcb.SeekVideo(film, 700_000));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
    try testing.expectEqual(@as(i64, 500_000), frame.time);
    vcb.ReleaseVideoFrame(film, &frame);
    var samples: [1000]i16 = undefined;
    var total: u32 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, &samples, samples.len);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    // From half a second to the end of the tone's 1.008 s, give or take
    // the packet the move lands in.
    try testing.expect(total > 48000 / 2 - 960 and total < 48000 / 2 + 960 + 384);
    vcb.CloseVideoStream(film);

    // Decoded ahead, as a file is; a read function's is not.
    _ahead.decode_inline = true;
    defer _ahead.decode_inline = false;
    const ahead_film = vcb.OpenVideoStream(&[_]utility.TagItem{
        .{ .tag = vc.VCA_Memory, .data = @intFromPtr(clip_webm.ptr) },
        .{ .tag = vc.VCA_MemorySize, .data = clip_webm.len },
        .{ .tag = vc.VCA_DecodeAhead, .data = 2 },
        .{},
    }, &err) orelse return error.NoStream;
    const ahead = _stream.of(ahead_film).ahead orelse return error.NotAhead;
    try testing.expectEqual(_ahead.Stepped.decoded, _ahead.step(ahead));
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(ahead_film, &frame));
    try testing.expectEqual(@as(i64, 0), frame.time);
    vcb.ReleaseVideoFrame(ahead_film, &frame);
    vcb.CloseVideoStream(ahead_film);

    // Subtitles, read from the bytes as from the file.
    subtitle.read_inline = true;
    defer subtitle.read_inline = false;
    const subs = rig.openBytes(subs_mkv, &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(subs);
    try expectText(vcb, subs, 100_000, "Erste schräg Zeile", vc.VSUB_TEXT, 0, 600_000);
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(subs, 4, 0));
    try expectText(vcb, subs, 200_000, "Hello", vc.VSUB_TEXT | vc.VSUB_ITALIC, 100_000, 400_000);

    // No bytes, no film: nothing to open.
    try testing.expect(vcb.OpenVideoStream(&[_]utility.TagItem{ .{ .tag = vc.VCA_MemorySize, .data = 100 }, .{} }, &err) == null);
    try testing.expectEqual(vc.VCERR_OPEN, err);
    try testing.expect(rig.openBytes("Not a film at all, only words.", &err) == null);
    try testing.expectEqual(vc.VCERR_UNKNOWN, err);
}

/// What shows at `time`: text, its flags and when it shows from and to.
fn expectText(vcb: *VideoCodecBase, film: *vc.VideoStream, time: i64, want: []const u8, flags: u32, start: i64, end: i64) !void {
    var shown: vc.VideoSubtitle = .{};
    try testing.expectEqual(vc.VCERR_OK, vcb.GetVideoSubtitle(film, time, &shown));
    try testing.expectEqualStrings(want, std.mem.span(shown.text.?));
    try testing.expectEqual(flags, shown.flags);
    try testing.expectEqual(start, shown.start);
    try testing.expectEqual(end, shown.end);
}

fn expectNothing(vcb: *VideoCodecBase, film: *vc.VideoStream, time: i64) !void {
    var shown: vc.VideoSubtitle = .{ .flags = 99 };
    try testing.expectEqual(vc.VCERR_END, vcb.GetVideoSubtitle(film, time, &shown));
    try testing.expectEqual(@as(u32, 0), shown.flags);
}

test "a sound track whose module is not on this disk: listed as decoded by nothing, and refused" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    // The host's exec runs no processes: the subtitles are read in line.
    subtitle.read_inline = true;
    defer subtitle.read_inline = false;
    const vcb = rig.vcb;

    // The library knows Opus since 1.9, but opus.acodec is not on this
    // disk: the table audiocodec.library reads has no row that decodes
    // Opus, as a board whose disk the module was left off reads none.
    sound_modules.hide(ac.ACODEC_OPUS);
    defer sound_modules.showAll();

    try rig.write("WORK:subs.mkv", subs_mkv);
    var err: i32 = -99;
    const film = rig.open("WORK:subs.mkv", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);

    // The AAC and the AC-3 are decoded; the Opus is not, although the
    // library is new enough to say it decodes Opus - it answers from the
    // modules it can open (ACA_Codecs), not from its version.
    const decoded: i32 = vc.VTRK_DECODED;
    const both: i32 = vc.VTRK_DECODED | vc.VTRK_CHOSEN;
    var track: media.MediaTrack = .{};
    try testing.expectEqual(both, vcb.GetVideoTrack(film, 1, &track));
    try testing.expectEqual(decoded, vcb.GetVideoTrack(film, 2, &track));
    try testing.expectEqual(@as(i32, 0), vcb.GetVideoTrack(film, 3, &track));
    try testing.expectEqual(media.MCODEC_OPUS, track.codec);
    // And it cannot be picked.
    try testing.expectEqual(vc.VCERR_NOCODEC, vcb.SelectVideoTrack(film, 3, 0));
    try testing.expectEqual(both, vcb.GetVideoTrack(film, 1, &track));
}

test "a film's tracks: listed, what decodes them; subtitles of each kind at their times; another sound, another track" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    // The host's exec runs no processes: the subtitles are read in line.
    subtitle.read_inline = true;
    defer subtitle.read_inline = false;
    const vcb = rig.vcb;
    try rig.write("WORK:subs.mkv", subs_mkv);
    var err: i32 = -99;
    const film = rig.open("WORK:subs.mkv", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);

    // The pictures and the marked sound chosen; of the subtitles the ASS,
    // marked forced, before the SubRip marked only default. The film's
    // three sound tracks are AAC, AC-3 and Opus, and audiocodec.library
    // decodes all three since 1.9 - so none of them is a track nothing
    // decodes, and this film no longer covers that answer.
    const decoded: i32 = vc.VTRK_DECODED;
    const both: i32 = vc.VTRK_DECODED | vc.VTRK_CHOSEN;
    const expected = [_]struct { kind: u32, flags: i32 }{
        .{ .kind = media.MTRACK_VIDEO, .flags = both },
        .{ .kind = media.MTRACK_AUDIO, .flags = both },
        .{ .kind = media.MTRACK_AUDIO, .flags = decoded },
        .{ .kind = media.MTRACK_AUDIO, .flags = decoded },
        .{ .kind = media.MTRACK_TEXT, .flags = decoded },
        .{ .kind = media.MTRACK_TEXT, .flags = both },
        .{ .kind = media.MTRACK_TEXT, .flags = decoded },
    };
    var track: media.MediaTrack = .{};
    for (expected, 0..) |want, number| {
        try testing.expectEqual(want.flags, vcb.GetVideoTrack(film, @intCast(number), &track));
        try testing.expectEqual(want.kind, track.kind);
    }
    try testing.expectEqual(vc.VCERR_END, vcb.GetVideoTrack(film, 7, &track));
    _ = vcb.GetVideoTrack(film, 2, &track);
    try testing.expectEqualStrings("deu", std.mem.sliceTo(&track.language, 0));
    try testing.expectEqualStrings("Kommentar", std.mem.sliceTo(&track.name, 0));

    // SubStation Alpha: a line with italics in it; two at once, joined -
    // from the later start to the earlier end; the sign and the drawing
    // left out; a style's italics.
    try expectText(vcb, film, 100_000, "Erste schräg Zeile", vc.VSUB_TEXT, 0, 600_000);
    try expectText(vcb, film, 300_000, "Erste schräg Zeile\nGedacht", vc.VSUB_TEXT, 200_000, 600_000);
    try expectText(vcb, film, 450_000, "Erste schräg Zeile\nGedacht", vc.VSUB_TEXT, 200_000, 600_000);
    try expectText(vcb, film, 650_000, "Gedacht", vc.VSUB_TEXT | vc.VSUB_ITALIC, 200_000, 800_000);
    try expectNothing(vcb, film, 850_000);

    // SubRip, chosen from the start.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 4, 0));
    try testing.expectEqual(both, vcb.GetVideoTrack(film, 4, &track));
    try testing.expectEqual(decoded, vcb.GetVideoTrack(film, 5, &track));
    try expectText(vcb, film, 200_000, "Hello", vc.VSUB_TEXT | vc.VSUB_ITALIC, 100_000, 400_000);
    try expectNothing(vcb, film, 450_000);
    try expectText(vcb, film, 600_000, "Two\nlines", vc.VSUB_TEXT, 500_000, 900_000);

    // Pictures: each shows until the next set; the second's canvas is
    // twice the film's, and it is fitted to it.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 6, 0));
    try expectNothing(vcb, film, 100_000);
    const white: u32 = 0xFFFFFFFF;
    const half: u32 = 0x80000000;
    var shown: vc.VideoSubtitle = .{};
    try testing.expectEqual(vc.VCERR_OK, vcb.GetVideoSubtitle(film, 300_000, &shown));
    try testing.expectEqual(vc.VSUB_BITMAP, shown.flags);
    try testing.expectEqual(@as(i64, 200_000), shown.start);
    try testing.expectEqual(@as(i64, 500_000), shown.end);
    try testing.expectEqual([4]u32{ 10, 40, 4, 2 }, [4]u32{ shown.x, shown.y, shown.width, shown.height });
    try testing.expectEqualSlices(u32, &.{ white, white, half, half, 0, 0, 0, 0 }, shown.pixels.?[0..8]);
    try testing.expectEqual(vc.VCERR_OK, vcb.GetVideoSubtitle(film, 600_000, &shown));
    try testing.expectEqual(@as(i64, 500_000), shown.start);
    try testing.expectEqual(@as(i64, 700_000), shown.end);
    try testing.expectEqual([4]u32{ 20, 40, 3, 2 }, [4]u32{ shown.x, shown.y, shown.width, shown.height });
    try testing.expectEqualSlices(u32, &.{ white, white, half, 0, 0, 0 }, shown.pixels.?[0..6]);
    try expectNothing(vcb, film, 750_000);

    // None; and what cannot be chosen, what was chosen kept.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, vc.VIDEO_NO_TRACK, 0));
    try expectNothing(vcb, film, 300_000);
    try testing.expectEqual(decoded, vcb.GetVideoTrack(film, 6, &track));
    try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.SelectVideoTrack(film, 0, 0));
    try testing.expectEqual(vc.VCERR_END, vcb.SelectVideoTrack(film, 7, 0));
    try testing.expectEqual(both, vcb.GetVideoTrack(film, 1, &track));

    // After a seek the lines still showing where it lands are read too.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 5, 0));
    try testing.expectEqual(@as(i64, 500_000), vcb.SeekVideo(film, 500_000));
    try expectText(vcb, film, 550_000, "Erste schräg Zeile\nGedacht", vc.VSUB_TEXT, 200_000, 600_000);

    // The AC-3 commentary from the start: its rate and its one channel,
    // ffmpeg's samples; the AAC no longer chosen.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 2, 0));
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    try testing.expectEqual(ac.ACODEC_AC3, info.sound_codec);
    try testing.expectEqual(@as(u32, 48000), info.sound_rate);
    try testing.expectEqual(@as(u32, 1), info.sound_channels);
    try testing.expectEqual(both, vcb.GetVideoTrack(film, 2, &track));
    try testing.expectEqual(decoded, vcb.GetVideoTrack(film, 1, &track));
    var samples: [4096]i16 = undefined;
    try testing.expectEqual(@as(i32, 4096), vcb.DecodeVideoSound(film, &samples, samples.len));
    var worst: u32 = 0;
    for (samples, 0..) |sample, n| {
        const reference = std.mem.readInt(i16, subs_ac3_ref[n * 2 ..][0..2], .little);
        worst = @max(worst, @abs(@as(i32, sample) - reference));
    }
    try testing.expect(worst <= 1);
    // From half way: the rest of its second.
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 1, 0));
    try testing.expectEqual(vc.VCERR_OK, vcb.SelectVideoTrack(film, 2, 500_000));
    var total: u32 = 0;
    while (true) {
        const got = vcb.DecodeVideoSound(film, &samples, samples.len);
        try testing.expect(got >= 0);
        if (got == 0) break;
        total += @intCast(got);
    }
    try testing.expectEqual(@as(u32, 32 * 1536 - 24000), total);
}

/// A module of the tests' own, which claims Motion JPEG and decodes
/// nothing: how often each call was made, and what OpenVCodec answers.
const Fake = struct {
    var opened: u32 = 0;
    var closed: u32 = 0;
    var sent: u32 = 0;
    var received: u32 = 0;
    /// A decoder (VCERR_OK), or this error.
    var open_answer: i32 = vc.VCERR_OK;
    /// The stream refused as its first packet is sent, rather than when a
    /// frame is asked for after it.
    var refuse_sent: bool = false;
    var decoder: u8 = 0;

    fn reset(answer: i32) void {
        opened = 0;
        closed = 0;
        sent = 0;
        received = 0;
        open_answer = answer;
        refuse_sent = false;
    }

    pub fn GetVCodecInfo(_: *module.Base, _: *vcodec.VCodecDecoder, _: *vcodec.VCodecInfo) i32 {
        return vc.VCERR_NEED_DATA;
    }
    pub fn OpenVCodec(_: *module.Base, _: *const vcodec.VCodecParams, err: ?*i32) ?*vcodec.VCodecDecoder {
        opened += 1;
        if (err) |out| out.* = open_answer;
        return if (open_answer == vc.VCERR_OK) @ptrCast(&decoder) else null;
    }
    pub fn CloseVCodec(_: *module.Base, _: ?*vcodec.VCodecDecoder) void {
        closed += 1;
    }
    pub fn SendVCodecPacket(_: *module.Base, _: *vcodec.VCodecDecoder, _: *const vcodec.VCodecPacket) i32 {
        sent += 1;
        return if (refuse_sent) vc.VCERR_UNSUPPORTED else vc.VCERR_OK;
    }
    /// A packet asked for, and once it has one the stream refused - as the
    /// chip does a stream it reads it cannot decode.
    pub fn ReceiveVCodecFrame(_: *module.Base, _: *vcodec.VCodecDecoder, _: *vc.VideoFrame) i32 {
        received += 1;
        return if (sent == 0) vc.VCERR_NEED_DATA else vc.VCERR_UNSUPPORTED;
    }
    pub fn ReleaseVCodecFrame(_: *module.Base, _: *vcodec.VCodecDecoder, _: *vc.VideoFrame) void {}
    pub fn FlushVCodec(_: *module.Base, _: *vcodec.VCodecDecoder) void {}
};

const FakeModule = module.Module(0, Fake);

const fake_tag: vcodec.ResidentVCodec = .{
    .resident = .{
        .match_tag = @ptrCast(&fake_tag),
        .flags = exec.RTF_AUTOINIT,
        .version = 1,
        .type = .library,
        .name = "fake.vcodec",
        .id_string = "fake.vcodec 1.0 (30.10.2026)\r\n",
        .init = &FakeModule.init_table,
    },
    .codecs = vcodec.codecBit(vc.VCODEC_MJPEG),
    .kind = vcodec.VCMOD_CHIP,
};

/// The fake module in the table as `kind` with `priority`.
fn fakeAs(kind: u32, priority: i32) _codec.Module {
    var made = moduleOf("fake.vcodec", &fake_tag);
    made.kind = kind;
    made.priority = priority;
    return made;
}

/// clip.mov's ten frames from the start, frame 0 near ffmpeg's.
fn expectClip(vcb: *VideoCodecBase, film: *vc.VideoStream) !void {
    var frame: vc.VideoFrame = .{};
    for (0..10) |n| {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(film, &frame));
        try testing.expectEqual(@as(i64, @intCast(n * 100_000)), frame.time);
        if (n == 0) try expectFrame(&frame, clip_ref[0 .. 96 * 64 * 3 / 2]);
        vcb.ReleaseVideoFrame(film, &frame);
    }
    try testing.expectEqual(vc.VCERR_END, vcb.DecodeVideoFrame(film, &frame));
}

test "the codec modules: a chip's first, software by priority; one that opens nothing, or refuses the stream, gives way to the next" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const fake_library: *exec.Library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &fake_tag.resident, null) orelse return error.NoLibrary));
    defer _ = rig.sysLib().RemLibrary(fake_library);
    const vcb = rig.vcb;
    try rig.write("WORK:clip.mov", clip_mov);
    var err: i32 = 0;

    // A chip's, listed after software: tried first; it takes a packet,
    // then refuses the stream, and Motion JPEG's decodes it from the
    // start.
    const chip_first = [_]_codec.Module{ modules[1], fakeAs(vcodec.VCMOD_CHIP, 0) };
    _codec.test_modules = &chip_first;
    Fake.reset(vc.VCERR_OK);
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        try expectClip(vcb, film);
        try testing.expectEqual(@as(u32, 1), Fake.opened);
        try testing.expectEqual(@as(u32, 1), Fake.sent);
        try testing.expectEqual(@as(u32, 2), Fake.received);
        try testing.expectEqual(@as(u32, 1), Fake.closed);
    }
    // The same, refused as the packet is sent.
    Fake.reset(vc.VCERR_OK);
    Fake.refuse_sent = true;
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        try expectClip(vcb, film);
        try testing.expectEqual(@as(u32, 1), Fake.sent);
        try testing.expectEqual(@as(u32, 1), Fake.received);
        try testing.expectEqual(@as(u32, 1), Fake.closed);
    }

    // One that opens no decoder here - the board has not its chip.
    Fake.reset(vc.VCERR_NOCODEC);
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        try expectClip(vcb, film);
        try testing.expectEqual(@as(u32, 1), Fake.opened);
        try testing.expectEqual(@as(u32, 0), Fake.closed);
    }

    // Software among software: the higher priority first, and a lower
    // one never asked.
    const higher = [_]_codec.Module{ modules[1], fakeAs(vcodec.VCMOD_SOFTWARE, 5) };
    _codec.test_modules = &higher;
    Fake.reset(vc.VCERR_OK);
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        try expectClip(vcb, film);
        try testing.expectEqual(@as(u32, 1), Fake.opened);
    }
    const lower = [_]_codec.Module{ fakeAs(vcodec.VCMOD_SOFTWARE, -5), modules[1] };
    _codec.test_modules = &lower;
    Fake.reset(vc.VCERR_OK);
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        try expectClip(vcb, film);
        try testing.expectEqual(@as(u32, 0), Fake.opened);
    }

    // Nothing after it: the refusal is the program's.
    const alone = [_]_codec.Module{fakeAs(vcodec.VCMOD_CHIP, 0)};
    _codec.test_modules = &alone;
    Fake.reset(vc.VCERR_OK);
    {
        const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        var frame: vc.VideoFrame = .{};
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.DecodeVideoFrame(film, &frame));
    }
    // A film read through a function cannot be read again from its key
    // packet: the refusal stays, though Motion JPEG's would take it.
    _codec.test_modules = &chip_first;
    Fake.reset(vc.VCERR_OK);
    {
        var memory: Memory = .{ .bytes = clip_mp4 };
        const film = vcb.OpenVideoStream(&[_]utility.TagItem{
            .{ .tag = vc.VCA_ReadFunc, .data = @intFromPtr(&Memory.read) },
            .{ .tag = vc.VCA_ReadData, .data = @intFromPtr(&memory) },
            .{},
        }, &err) orelse return error.NoStream;
        defer vcb.CloseVideoStream(film);
        var frame: vc.VideoFrame = .{};
        try testing.expectEqual(vc.VCERR_UNSUPPORTED, vcb.DecodeVideoFrame(film, &frame));
    }

    // No module opens a decoder: the first refusal that is not "not
    // here", else "not here"; and none at all for the codec.
    Fake.reset(vc.VCERR_BUSY);
    _codec.test_modules = &alone;
    try testing.expect(rig.open("WORK:clip.mov", &err) == null);
    try testing.expectEqual(vc.VCERR_BUSY, err);
    const nothing = [_]_codec.Module{modules[0]};
    _codec.test_modules = &nothing;
    try testing.expect(rig.open("WORK:clip.mov", &err) == null);
    try testing.expectEqual(vc.VCERR_NOCODEC, err);
    _codec.test_modules = &modules;
}

test "GetVideoDecoder: the module decoding by kind, name and version - the chip's, then the software's it handed the stream to" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const fake_library: *exec.Library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &fake_tag.resident, null) orelse return error.NoLibrary));
    defer _ = rig.sysLib().RemLibrary(fake_library);
    const vcb = rig.vcb;
    try rig.write("WORK:clip.mov", clip_mov);
    var err: i32 = 0;

    // The chip's takes the stream when it is opened and refuses it as the
    // first frame is asked for; Motion JPEG's decodes it from there.
    const chip_first = [_]_codec.Module{ modules[1], fakeAs(vcodec.VCMOD_CHIP, 0) };
    _codec.test_modules = &chip_first;
    defer _codec.test_modules = &modules;
    Fake.reset(vc.VCERR_OK);
    const film = rig.open("WORK:clip.mov", &err) orelse return error.NoStream;
    defer vcb.CloseVideoStream(film);
    var decoder: vc.VideoDecoderInfo = .{};
    vcb.GetVideoDecoder(film, &decoder);
    try testing.expectEqual(vcodec.VCMOD_CHIP, decoder.kind);
    try testing.expectEqualStrings("fake.vcodec", std.mem.sliceTo(&decoder.name, 0));
    try testing.expectEqual(@as(u32, fake_tag.resident.version), decoder.version);

    try expectClip(vcb, film);
    vcb.GetVideoDecoder(film, &decoder);
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, decoder.kind);
    try testing.expectEqualStrings(mjpeg_init.LIBRARY_NAME, std.mem.sliceTo(&decoder.name, 0));
    try testing.expectEqual(@as(u32, mjpeg_init.mjpeg_vcodec_tag.resident.version), decoder.version);
}

fn put32(into: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, into[at..][0..4], value, .little);
}

test "a codec module's tag read from its load file: what it decodes and encodes, its kind, priority and version; nothing else is one" {
    // The header, then a data segment of 160 bytes with a library's tag
    // at 32 (as a 32-bit file has it: its name at offset 16, its ID string
    // at 20, the module's words from 28 on), the name at 96, the ID
    // string at 112.
    var file: [20 + 16 + 160]u8 = @splat(0);
    @memcpy(file[0..4], &loadfile.MAGIC);
    std.mem.writeInt(u16, file[4..6], loadfile.VERSION, .little);
    std.mem.writeInt(u16, file[6..8], 1, .little);
    std.mem.writeInt(u16, file[10..12], loadfile.native_machine, .little);
    file[16] = 4;
    file[20] = @intFromEnum(loadfile.SegmentKind.data);
    put32(&file, 24, 160);
    put32(&file, 28, 160);
    const seg = 36;
    const tag = seg + 32;
    std.mem.writeInt(u16, file[tag..][0..2], 0x4AFC, .little);
    put32(&file, tag + 4, 32);
    file[tag + 12] = exec.RTF_AUTOINIT;
    file[tag + 13] = 1;
    file[tag + 14] = @intFromEnum(exec.NodeType.library);
    put32(&file, tag + 16, 96);
    put32(&file, tag + 20, 112);
    put32(&file, tag + 28, vcodec.VCODEC_MAGIC);
    put32(&file, tag + 32, vcodec.codecBit(vc.VCODEC_H264));
    put32(&file, tag + 36, vcodec.VCMOD_SOFTWARE);
    put32(&file, tag + 40, @bitCast(@as(i32, -3)));
    put32(&file, tag + 44, vcodec.codecBit(vc.VCODEC_H264));
    @memcpy(file[seg + 96 ..][0..12], "h264.vcodec\x00");
    @memcpy(file[seg + 112 ..][0..29], "h264.vcodec 1.2 (30.10.2026)\x00");

    var bytes = loadfile.Bytes{ .data = &file };
    var found: _codec.Module = .{};
    try testing.expect(_codec.readTag(bytes.source(), &found, "h264.vcodec"));
    try testing.expectEqual(vcodec.codecBit(vc.VCODEC_H264), found.codecs);
    try testing.expectEqual(vcodec.VCMOD_SOFTWARE, found.kind);
    try testing.expectEqual(@as(i32, -3), found.priority);
    try testing.expectEqual(vcodec.codecBit(vc.VCODEC_H264), found.encodes);
    try testing.expectEqual(@as(u8, 1), found.version);
    try testing.expectEqual(@as(u16, 2), found.revision);
    // Named otherwise than its file: ramlib would not load it by that.
    try testing.expect(!_codec.readTag(bytes.source(), &found, "hevc.vcodec"));
    // A library's tag without the module's words; a device's.
    put32(&file, tag + 28, 0);
    try testing.expect(!_codec.readTag(bytes.source(), &found, "h264.vcodec"));
    put32(&file, tag + 28, vcodec.VCODEC_MAGIC);
    file[tag + 14] = @intFromEnum(exec.NodeType.device);
    try testing.expect(!_codec.readTag(bytes.source(), &found, "h264.vcodec"));
}

test "every error code says something of its own" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    var code: i32 = vc.VCERR_WRITE;
    while (code <= vc.VCERR_OK) : (code += 1) {
        try testing.expect(!std.mem.eql(u8, "unknown error", std.mem.span(rig.vcb.VideoErrorText(code))));
    }
    try testing.expectEqualStrings("unknown error", std.mem.span(rig.vcb.VideoErrorText(-100)));
}

/// A film's sound from its start, a channel of it: frames of it.
var whole_sound: [48_384]i16 = undefined;

/// A move to `place`, made as videocodec.datatype makes it, against the
/// film played from its start: SeekVideo lands on the key frame `key`;
/// the pictures decoded on from there to the last due at or before the
/// place are the picture due at `due`, and the one after it the next;
/// the sound dropped from the key frame up to the place, the samples
/// after it those played from the start there, within rounding - to
/// `slack` frames, how precisely the container gives its times.
fn expectExactMove(rig: *Rig, bytes: []const u8, place: i64, key: i64, due: i64, slack: i64) !void {
    const vcb = rig.vcb;
    var err: i32 = 0;
    const from_start = rig.openBytes(bytes, &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(from_start);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(from_start, &info);
    try testing.expectEqual(@as(u32, 1), info.sound_channels);
    const rate: i64 = info.sound_rate;
    var heard: usize = 0;
    while (heard < whole_sound.len) {
        const got = vcb.DecodeVideoSound(from_start, whole_sound[heard..].ptr, @intCast(@min(whole_sound.len - heard, 4096)));
        if (got <= 0) break;
        heard += @intCast(got);
    }
    var shown_then: vc.VideoFrame = .{};
    while (true) {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(from_start, &shown_then));
        if (shown_then.time == due) break;
        vcb.ReleaseVideoFrame(from_start, &shown_then);
    }
    defer vcb.ReleaseVideoFrame(from_start, &shown_then);

    const moved = rig.openBytes(bytes, &err) orelse return error.NoFilm;
    defer vcb.CloseVideoStream(moved);
    const landed = vcb.SeekVideo(moved, place);
    try testing.expectEqual(key, landed);
    var shown: vc.VideoFrame = .{};
    try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(moved, &shown));
    var after: vc.VideoFrame = .{};
    while (true) {
        try testing.expectEqual(vc.VCERR_OK, vcb.DecodeVideoFrame(moved, &after));
        if (after.time > place) break;
        vcb.ReleaseVideoFrame(moved, &shown);
        shown = after;
    }
    defer vcb.ReleaseVideoFrame(moved, &shown);
    defer vcb.ReleaseVideoFrame(moved, &after);
    // The picture after it is the next one: a frame's time later.
    const frame_us: i64 = @divTrunc(@as(i64, info.rate_den) * 1_000_000, @max(@as(i64, info.rate_num), 1));
    try testing.expect(after.time > place and after.time - shown_then.time <= frame_us + 1);
    // The same picture as played from the start; counted from the key
    // frame, not from the start.
    var same = shown;
    same.number = shown_then.number;
    try expectSameFrame(&shown_then, &same);

    // The sound from the key frame to the place dropped, a piece at a
    // time; then what comes is what played from the start there.
    var left = @divTrunc(place * rate, 1_000_000) - @divTrunc(landed * rate, 1_000_000);
    var scratch: [1000]i16 = undefined;
    while (left > 0) {
        const got = vcb.DecodeVideoSound(moved, &scratch, @intCast(@min(left, scratch.len)));
        try testing.expect(got > 0);
        left -= got;
    }
    const from: i64 = @divTrunc(place * rate, 1_000_000);
    var rest: [2000]i16 = undefined;
    var got_rest: usize = 0;
    while (got_rest < rest.len) {
        const got = vcb.DecodeVideoSound(moved, rest[got_rest..].ptr, @intCast(rest.len - got_rest));
        if (got <= 0) break;
        got_rest += @intCast(got);
    }
    try testing.expectEqual(rest.len, got_rest);
    try testing.expect(from + slack + @as(i64, rest.len) <= @as(i64, @intCast(heard)));
    // A decoder started again a little before the place, as a move
    // starts it, comes out within rounding of one that ran on.
    var shift: i64 = -slack;
    shifts: while (shift <= slack) : (shift += 1) {
        const at: usize = @intCast(from + shift);
        for (whole_sound[at..][0..rest.len], &rest) |a, b| {
            if (@abs(@as(i32, a) - b) > 1) continue :shifts;
        }
        return;
    }
    return error.SoundNotAtThePlace;
}

test "a move to a time itself, as videocodec.datatype makes one: the key frame's pictures decoded on to the place, the sound dropped up to it - what is shown and heard is what playing from the start gives there" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch {};
    // An MP4's times are in the sound's own samples: exact. Key frames
    // every 0.2 s, MJPEG, AAC at 22.05 kHz.
    try expectExactMove(&rig, clip_mp4, 730_000, 600_000, 600_000, 0);
    // A WebM's are in milliseconds, and FFmpeg wrote this one's Opus
    // blocks a millisecond late - its time and the codec's delay each
    // rounded up: so far, and no further, from the place. Key frames at
    // 0 and 0.5 s, VP8 at 10 frames a second.
    try expectExactMove(&rig, clip_webm, 720_000, 500_000, 700_000, 48);
}

test "a level is named as its codec numbers it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch |e| std.debug.panic("deinit: {}", .{e});
    const Case = struct { codec: u32, level: u32, name: []const u8 };
    const cases = [_]Case{
        .{ .codec = vc.VCODEC_H264, .level = 9, .name = "1b" },
        .{ .codec = vc.VCODEC_H264, .level = 41, .name = "4.1" },
        .{ .codec = vc.VCODEC_H264, .level = 40, .name = "4" },
        .{ .codec = vc.VCODEC_H264, .level = 0, .name = "unknown" },
        .{ .codec = vc.VCODEC_H264, .level = 43, .name = "unknown" },
        .{ .codec = vc.VCODEC_H265, .level = 60, .name = "2" },
        .{ .codec = vc.VCODEC_H265, .level = 153, .name = "5.1" },
        .{ .codec = vc.VCODEC_H265, .level = 61, .name = "unknown" },
        .{ .codec = vc.VCODEC_VP9, .level = 31, .name = "3.1" },
        .{ .codec = vc.VCODEC_AV1, .level = 0, .name = "2.0" },
        .{ .codec = vc.VCODEC_AV1, .level = 9, .name = "4.1" },
        .{ .codec = vc.VCODEC_AV1, .level = 23, .name = "7.3" },
        .{ .codec = vc.VCODEC_AV1, .level = 24, .name = "unknown" },
        .{ .codec = vc.VCODEC_AV1, .level = 31, .name = "any" },
        .{ .codec = vc.VCODEC_MJPEG, .level = 10, .name = "unknown" },
    };
    for (cases) |case| {
        try testing.expectEqualStrings(case.name, std.mem.span(rig.vcb.VideoLevelName(case.codec, case.level)));
    }
}
