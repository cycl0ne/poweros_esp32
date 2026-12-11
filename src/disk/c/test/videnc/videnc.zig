// SPDX-License-Identifier: MIT
//! VidEnc: a film decoded and written again as H.264 or H.265 - an MP4
//! or a Matroska file - by videocodec.library's writer, which says how
//! long it took. Built against the SDK only.
//!
//!   VidEnc FROM/A,TO/A,RATE/K/N,QP/K/N,KEY/K/N,FRAMES/K/N,KIND/K,CODEC/K
//!
//! RATE is the average bit rate in kbit/s; QP a quantiser kept for every
//! picture (0 to 51); without either, QP 23. KEY puts a key picture every
//! so many frames, FRAMES stops after so many, and KIND is MP4 or MKV -
//! without it, TO's name says: .mkv makes a Matroska file, any other an
//! MP4. CODEC is H264 (the default), H265 or AV1, as far as a module on
//! the disk encodes it. The pictures alone are written, at the times the
//! film gives them. At the end it says the frames, the bytes and the bit
//! rate they make, the time the encoder took and the frames a second
//! that is, and which module encoded them, with the stream's profile and
//! level. Ctrl-C stops it, and the film written so far is finished.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const media = sdk.media;
const vc = sdk.videocodec;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const TimerBase = timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "VidEnc";
const VERSION_STRING = "\x00$VER: VidEnc 1.1 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FROM/A,TO/A,RATE/K/N,QP/K/N,KEY/K/N,FRAMES/K/N,KIND/K,CODEC/K";
const arg_from = 0;
const arg_to = 1;
const arg_rate = 2;
const arg_qp = 3;
const arg_key = 4;
const arg_frames = 5;
const arg_kind = 6;
const arg_codec = 7;

/// videocodec.library's revision that writes.
const writing_revision = 15;

fn now(tb: *TimerBase) u64 {
    var ev: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&ev);
    return ev.toTicks() * 1_000_000 / rate;
}

fn stopped(sys: *ExecBase) bool {
    return sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0;
}

fn lower(letter: u8) u8 {
    return if (letter >= 'A' and letter <= 'Z') letter + 32 else letter;
}

/// Whether `text` is `word`, big or small letters alike.
fn sameWord(text: []const u8, word: []const u8) bool {
    if (text.len != word.len) return false;
    for (text, word) |mine, theirs| {
        if (lower(mine) != lower(theirs)) return false;
    }
    return true;
}

fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// The kind KIND names, or TO's name says; MEDIA_UNKNOWN for a KIND that
/// is none.
fn kindOf(kind: ?[*:0]const u8, to: []const u8) u32 {
    if (kind) |given| {
        const word = span(given);
        if (sameWord(word, "mp4")) return media.MEDIA_MP4;
        if (sameWord(word, "mkv")) return media.MEDIA_MKV;
        return media.MEDIA_UNKNOWN;
    }
    if (to.len > 4 and sameWord(to[to.len - 4 ..], ".mkv")) return media.MEDIA_MKV;
    return media.MEDIA_MP4;
}

/// The codec CODEC names - H.264 without it; VCODEC_UNKNOWN for one that
/// is none.
fn codecOf(codec: ?[*:0]const u8) u32 {
    const word = span(codec orelse return vc.VCODEC_H264);
    if (sameWord(word, "h264") or sameWord(word, "avc")) return vc.VCODEC_H264;
    if (sameWord(word, "h265") or sameWord(word, "hevc")) return vc.VCODEC_H265;
    if (sameWord(word, "av1")) return vc.VCODEC_AV1;
    return vc.VCODEC_UNKNOWN;
}

/// A level as its codec says it, a major and a minor number: H.264
/// counts ten to a level, H.265 thirty, AV1 four to a major level from
/// 2.0.
fn levelOf(codec: u32, level: u32) [2]u32 {
    return switch (codec) {
        vc.VCODEC_H265 => .{ level / 30, level % 30 / 3 },
        vc.VCODEC_AV1 => .{ 2 + level / 4, level % 4 },
        else => .{ level / 10, level % 10 },
    };
}

/// A number ReadArgs read, or null.
fn number(argv: []const usize, at: usize) ?u32 {
    if (argv[at] == 0) return null;
    return @bitCast(@as(*const i32, @ptrFromInt(argv[at])).*);
}

/// The writer's tags, one after another.
const TagList = struct {
    items: [14]TagItem = @splat(.{}),
    count: usize = 0,

    fn add(list: *TagList, tag: u32, data: usize) void {
        list.items[list.count] = .{ .tag = tag, .data = data };
        list.count += 1;
    }
};

/// What the film is written with, as the arguments say it.
const Settings = struct {
    kind: u32,
    codec: u32,
    rate: ?u32,
    qp: ?u32,
    key: ?u32,
    frames: ?u32,
};

fn encode(sys: *ExecBase, dl: *DosBase, vcb: *VideoCodecBase, tb: *TimerBase, from: [*:0]const u8, to: [*:0]const u8, settings: Settings) i32 {
    var err: i32 = 0;
    const film = vcb.OpenVideoStream(&[_]TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr(from) },
        .{ .tag = vc.VCA_Sound, .data = 0 },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ from, vcb.VideoErrorText(err) });
        return dos.RETURN_ERROR;
    };
    defer vcb.CloseVideoStream(film);
    var info: vc.VideoStreamInfo = .{};
    vcb.GetVideoStreamInfo(film, &info);
    const rate_num = if (info.rate_num != 0 and info.rate_den != 0) info.rate_num else 25;
    const rate_den = if (info.rate_num != 0 and info.rate_den != 0) info.rate_den else 1;
    _ = Printf(dl, "%s: %u x %u, %u/%u frames a second, %u frames\n", .{ from, info.width, info.height, rate_num, rate_den, info.frames });

    // How fine: RATE, else QP; neither, QP 23.
    var tags: TagList = .{};
    tags.add(vc.VCA_Name, @intFromPtr(to));
    tags.add(media.MDA_Kind, settings.kind);
    tags.add(vc.VCA_Width, info.width);
    tags.add(vc.VCA_Height, info.height);
    tags.add(vc.VCA_Codec, settings.codec);
    tags.add(vc.VCA_RateNum, rate_num);
    tags.add(vc.VCA_RateDen, rate_den);
    tags.add(vc.VCA_FrameTimes, 1);
    if (settings.rate) |kbits| {
        tags.add(vc.VCA_BitRate, @as(usize, kbits) * 1000);
    } else {
        tags.add(vc.VCA_QP, settings.qp orelse 23);
    }
    if (settings.key) |interval| tags.add(vc.VCA_KeyInterval, interval);
    if (info.title[0] != 0) tags.add(media.MDA_Title, @intFromPtr(&info.title));
    const writer = vcb.OpenVideoWriter(&tags.items, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ to, vcb.VideoErrorText(err) });
        return dos.RETURN_ERROR;
    };

    var result: i32 = dos.RETURN_OK;
    var frame: vc.VideoFrame = .{};
    var written: u32 = 0;
    var encoding: u64 = 0;
    const started = now(tb);
    while (settings.frames == null or written < settings.frames.?) {
        if (stopped(sys)) {
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            break;
        }
        const decoded = vcb.DecodeVideoFrame(film, &frame);
        if (decoded == vc.VCERR_END) break;
        if (decoded != vc.VCERR_OK) {
            _ = Printf(dl, "%s: frame %u: %s\n", .{ from, written, vcb.VideoErrorText(decoded) });
            result = dos.RETURN_WARN;
            break;
        }
        const asked = now(tb);
        const wrote = vcb.WriteVideoFrame(writer, &frame);
        encoding += now(tb) - asked;
        vcb.ReleaseVideoFrame(film, &frame);
        if (wrote != vc.VCERR_OK) {
            _ = Printf(dl, "%s: frame %u: %s\n", .{ to, written, vcb.VideoErrorText(wrote) });
            result = dos.RETURN_ERROR;
            break;
        }
        written += 1;
    }
    var done: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(writer, &done);
    const closed = vcb.CloseVideoWriter(writer);
    const took = @max(now(tb) - started, 1);
    if (closed != vc.VCERR_OK) {
        _ = Printf(dl, "%s: %s\n", .{ to, vcb.VideoErrorText(closed) });
        return dos.RETURN_ERROR;
    }
    // The bit rate the pictures make, and the encoder's frames a second
    // to a tenth.
    const seconds_x1000 = @max(@as(u64, written) * rate_den * 1000 / rate_num, 1);
    const kbits = done.bytes * 8 / seconds_x1000;
    const tenths = @as(u64, written) * 10_000_000 / @max(encoding, 1);
    _ = Printf(dl, "%u frames, %u key; %lu bytes, %lu kbit/s\n", .{ written, done.keys, done.bytes, kbits });
    _ = Printf(dl, "encoded in %lu ms, %lu.%lu frames a second (%lu ms with decoding)\n", .{ encoding / 1000, tenths / 10, tenths % 10, took / 1000 });
    const module: [*:0]const u8 = @ptrCast(&done.name);
    const level = levelOf(done.codec, done.level);
    _ = Printf(dl, "by %s %u.%u, profile %u, level %u.%u\n", .{ module, done.version, done.revision, done.profile, level[0], level[1] });
    return result;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [8]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const from: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const named: ?[*:0]const u8 = if (argv[arg_kind] != 0) @ptrFromInt(argv[arg_kind]) else null;
    const codec_named: ?[*:0]const u8 = if (argv[arg_codec] != 0) @ptrFromInt(argv[arg_codec]) else null;
    const settings: Settings = .{
        .kind = kindOf(named, span(to)),
        .codec = codecOf(codec_named),
        .rate = number(&argv, arg_rate),
        .qp = number(&argv, arg_qp),
        .key = number(&argv, arg_key),
        .frames = number(&argv, arg_frames),
    };
    if (settings.kind == media.MEDIA_UNKNOWN) {
        _ = Printf(dl, "KIND is MP4 or MKV\n", .{});
        return dos.RETURN_ERROR;
    }
    if (settings.codec == vc.VCODEC_UNKNOWN) {
        _ = Printf(dl, "CODEC is H264, H265 or AV1\n", .{});
        return dos.RETURN_ERROR;
    }

    const codec_lib = sys.OpenLibrary(vc.VIDEOCODECNAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{vc.VIDEOCODECNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(codec_lib);
    if (codec_lib.revision < writing_revision) {
        _ = Printf(dl, "%s 1.%u does not write; 1.%u does\n", .{ vc.VIDEOCODECNAME, @as(u32, codec_lib.revision), @as(u32, writing_revision) });
        return dos.RETURN_FAIL;
    }

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);
    const tb: *TimerBase = @ptrCast(timer_req.node.device.?);
    return encode(sys, dl, @ptrCast(codec_lib), tb, from, to, settings);
}
