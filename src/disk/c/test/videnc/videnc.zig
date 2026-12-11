// SPDX-License-Identifier: MIT
//! VidEnc: a film decoded and written again as H.264, H.265 or AV1 - an
//! MP4 or a Matroska file - by videocodec.library's writer, which says
//! how long it took. Built against the SDK only.
//!
//!   VidEnc FROM/A,TO/A,RATE/K/N,QP/K/N,KEY/K/N,FRAMES/K/N,KIND/K,CODEC/K,PRESET/K,PROFILE/K,CORES/K/N,MEMORY/S
//!
//! RATE is the average bit rate in kbit/s; QP a quantiser kept for every
//! picture (0 to 51); without either, QP 23. KEY puts a key picture every
//! so many frames, FRAMES stops after so many, and KIND is MP4 or MKV -
//! without it, TO's name says: .mkv makes a Matroska file, any other an
//! MP4. CODEC is H264 (the default), H265 or AV1, as far as a module on
//! the disk encodes it. PRESET, PROFILE and CORES go to the writer as
//! C:Convert hands them on: PRESET is FASTEST, FAST, MEDIUM or SLOWEST,
//! or 0 to 3; PROFILE BASELINE, MAIN or HIGH for H.264, MAIN for H.265
//! and AV1; CORES how many cores the encoder works on, 0 for all of
//! them; each the encoder's choice without.
//!
//! MEMORY decodes the pictures first - FRAMES of them, 100 without -
//! into memory of its own, and only then encodes them, so that the
//! encoder has the machine to itself and its time is measured alone: a
//! 1080p picture takes 3 MiB. Without it each picture is encoded as it
//! is decoded, and the decoder shares the cores.
//!
//! The pictures alone are written, at the times the film gives them. At
//! the end it says the frames, the bytes and the bit rate they make, the
//! time the encoder took, the pictures a second and the milliseconds a
//! picture that is, and which module encoded them, with the stream's
//! profile and level. Ctrl-C stops it, and the film written so far is
//! finished.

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
const VERSION_STRING = "\x00$VER: VidEnc 1.3 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FROM/A,TO/A,RATE/K/N,QP/K/N,KEY/K/N,FRAMES/K/N,KIND/K,CODEC/K,PRESET/K,PROFILE/K,CORES/K/N,MEMORY/S";
const arg_from = 0;
const arg_to = 1;
const arg_rate = 2;
const arg_qp = 3;
const arg_key = 4;
const arg_frames = 5;
const arg_kind = 6;
const arg_codec = 7;
const arg_preset = 8;
const arg_profile = 9;
const arg_cores = 10;
const arg_memory = 11;
const arg_count = 12;

/// The pictures MEMORY holds when FRAMES does not say.
const memory_frames = 100;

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

/// The preset PRESET names, by its name or its number; null for one that
/// is none.
fn presetOf(text: []const u8) ?u32 {
    const names = [_][]const u8{ "fastest", "fast", "medium", "slowest" };
    for (names, 0..) |name, preset| {
        if (sameWord(text, name)) return @intCast(preset);
    }
    if (text.len == 1 and text[0] >= '0' and text[0] <= '3') return text[0] - '0';
    return null;
}

/// The profile PROFILE names, as `codec` numbers it: H.264's Baseline,
/// Main and High; H.265's and AV1's Main, AV1's being its profile 0.
/// Null for one the codec has not.
fn profileOf(text: []const u8, codec: u32) ?u32 {
    const main = sameWord(text, "main");
    switch (codec) {
        vc.VCODEC_H264 => {
            if (sameWord(text, "baseline")) return 66;
            if (main) return 77;
            if (sameWord(text, "high")) return 100;
        },
        vc.VCODEC_H265 => if (main) return 1,
        vc.VCODEC_AV1 => if (main) return 0,
        else => {},
    }
    return null;
}

/// A number ReadArgs read, or null.
fn number(argv: []const usize, at: usize) ?u32 {
    if (argv[at] == 0) return null;
    return @bitCast(@as(*const i32, @ptrFromInt(argv[at])).*);
}

/// The writer's tags, one after another.
const TagList = struct {
    items: [18]TagItem = @splat(.{}),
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
    /// VENC_PRESET_*, the profile as the codec numbers it, the cores;
    /// each the encoder's choice where null.
    preset: ?u32,
    profile: ?u32,
    cores: ?u32,
    /// The pictures decoded into memory first, and the encoding timed
    /// alone.
    memory: bool,
};

/// A picture decoded into memory of its own (MEMORY): the frame, its
/// planes pointing into `samples`.
const Held = struct {
    frame: vc.VideoFrame,
    samples: *anyopaque,
};

/// The planes of `frame` copied into memory of its own; null where there
/// is none.
fn hold(sys: *ExecBase, frame: *const vc.VideoFrame) ?Held {
    const picture = &frame.picture;
    const rows: usize = frame.height;
    const chroma_rows = (rows + 1) / 2;
    const luma_bytes = @as(usize, picture.y_pitch) * rows;
    const plane_bytes = @as(usize, picture.c_pitch) * chroma_rows;
    const two_planes = picture.layout == sdk.rtg.RTGYUV_I420;
    const bytes = luma_bytes + plane_bytes * @as(usize, if (two_planes) 2 else 1);
    const memory = sys.AllocVec(bytes, exec.MEMF_ANY) orelse return null;
    const samples: [*]u8 = @ptrCast(memory);
    @memcpy(samples[0..luma_bytes], picture.y[0..luma_bytes]);
    @memcpy(samples[luma_bytes..][0..plane_bytes], picture.cb[0..plane_bytes]);
    var held: Held = .{ .frame = frame.*, .samples = memory };
    held.frame.picture.y = samples;
    held.frame.picture.cb = samples + luma_bytes;
    if (two_planes) {
        const cr = samples + luma_bytes + plane_bytes;
        @memcpy(cr[0..plane_bytes], picture.cr.?[0..plane_bytes]);
        held.frame.picture.cr = cr;
    }
    return held;
}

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
    if (settings.preset) |preset| tags.add(vc.VCA_Preset, preset);
    if (settings.profile) |profile| tags.add(vc.VCA_Profile, profile);
    if (settings.cores) |cores| tags.add(vc.VCA_Cores, cores);
    if (info.title[0] != 0) tags.add(media.MDA_Title, @intFromPtr(&info.title));
    var result: i32 = dos.RETURN_OK;
    var frame: vc.VideoFrame = .{};

    // MEMORY: the pictures decoded first, each into memory of its own.
    var held: []Held = &.{};
    var decoding: u64 = 0;
    if (settings.memory) {
        const most = settings.frames orelse memory_frames;
        const list = sys.AllocVec(@as(usize, most) * @sizeOf(Held), exec.MEMF_ANY) orelse {
            _ = Printf(dl, "No memory for %u pictures\n", .{most});
            return dos.RETURN_FAIL;
        };
        const slots: [*]Held = @ptrCast(@alignCast(list));
        held = slots[0..0];
        const decode_started = now(tb);
        while (held.len < most) {
            if (stopped(sys)) {
                _ = Printf(dl, "***Break\n", .{});
                result = dos.RETURN_WARN;
                break;
            }
            const decoded = vcb.DecodeVideoFrame(film, &frame);
            if (decoded == vc.VCERR_END) break;
            if (decoded != vc.VCERR_OK) {
                _ = Printf(dl, "%s: frame %u: %s\n", .{ from, @as(u32, @intCast(held.len)), vcb.VideoErrorText(decoded) });
                result = dos.RETURN_WARN;
                break;
            }
            const copy = hold(sys, &frame);
            vcb.ReleaseVideoFrame(film, &frame);
            slots[held.len] = copy orelse {
                _ = Printf(dl, "No memory for picture %u\n", .{@as(u32, @intCast(held.len))});
                result = dos.RETURN_WARN;
                break;
            };
            held = slots[0 .. held.len + 1];
        }
        decoding = now(tb) - decode_started;
    }
    defer if (settings.memory) {
        for (held) |copy| sys.FreeVec(copy.samples);
        sys.FreeVec(@ptrCast(held.ptr));
    };

    const writer = vcb.OpenVideoWriter(&tags.items, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ to, vcb.VideoErrorText(err) });
        return dos.RETURN_ERROR;
    };

    var written: u32 = 0;
    var encoding: u64 = 0;
    const started = now(tb);
    while (settings.frames == null or written < settings.frames.?) {
        if (stopped(sys)) {
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            break;
        }
        var from_film = false;
        if (settings.memory) {
            if (written >= held.len) break;
            frame = held[written].frame;
        } else {
            const decoded = vcb.DecodeVideoFrame(film, &frame);
            if (decoded == vc.VCERR_END) break;
            if (decoded != vc.VCERR_OK) {
                _ = Printf(dl, "%s: frame %u: %s\n", .{ from, written, vcb.VideoErrorText(decoded) });
                result = dos.RETURN_WARN;
                break;
            }
            from_film = true;
        }
        const asked = now(tb);
        const wrote = vcb.WriteVideoFrame(writer, &frame);
        encoding += now(tb) - asked;
        if (from_film) vcb.ReleaseVideoFrame(film, &frame);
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
    // and milliseconds a frame, each to a tenth.
    const seconds_x1000 = @max(@as(u64, written) * rate_den * 1000 / rate_num, 1);
    const kbits = done.bytes * 8 / seconds_x1000;
    const tenths = @as(u64, written) * 10_000_000 / @max(encoding, 1);
    const each = encoding / 100 / @max(written, 1);
    _ = Printf(dl, "%u frames, %u key; %lu bytes, %lu kbit/s\n", .{ written, done.keys, done.bytes, kbits });
    if (settings.memory) {
        _ = Printf(dl, "encoded alone in %lu ms: %lu.%lu frames a second, %lu.%lu ms a frame (decoded first in %lu ms)\n", .{ encoding / 1000, tenths / 10, tenths % 10, each / 10, each % 10, decoding / 1000 });
    } else {
        _ = Printf(dl, "encoded in %lu ms, %lu.%lu frames a second, %lu.%lu ms a frame (%lu ms with decoding)\n", .{ encoding / 1000, tenths / 10, tenths % 10, each / 10, each % 10, took / 1000 });
    }
    const module: [*:0]const u8 = @ptrCast(&done.name);
    _ = Printf(dl, "by %s %u.%u, profile %u, level %s\n", .{ module, done.version, done.revision, done.profile, vcb.VideoLevelName(done.codec, done.level) });
    return result;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const from: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const named: ?[*:0]const u8 = if (argv[arg_kind] != 0) @ptrFromInt(argv[arg_kind]) else null;
    const codec_named: ?[*:0]const u8 = if (argv[arg_codec] != 0) @ptrFromInt(argv[arg_codec]) else null;
    var settings: Settings = .{
        .kind = kindOf(named, span(to)),
        .codec = codecOf(codec_named),
        .rate = number(&argv, arg_rate),
        .qp = number(&argv, arg_qp),
        .key = number(&argv, arg_key),
        .frames = number(&argv, arg_frames),
        .preset = null,
        .profile = null,
        .cores = number(&argv, arg_cores),
        .memory = argv[arg_memory] != 0,
    };
    if (settings.kind == media.MEDIA_UNKNOWN) {
        _ = Printf(dl, "KIND is MP4 or MKV\n", .{});
        return dos.RETURN_ERROR;
    }
    if (settings.codec == vc.VCODEC_UNKNOWN) {
        _ = Printf(dl, "CODEC is H264, H265 or AV1\n", .{});
        return dos.RETURN_ERROR;
    }
    if (argv[arg_preset] != 0) {
        const text: [*:0]const u8 = @ptrFromInt(argv[arg_preset]);
        settings.preset = presetOf(span(text)) orelse {
            _ = Printf(dl, "PRESET is FASTEST, FAST, MEDIUM or SLOWEST, or 0 to 3\n", .{});
            return dos.RETURN_ERROR;
        };
    }
    if (argv[arg_profile] != 0) {
        const text: [*:0]const u8 = @ptrFromInt(argv[arg_profile]);
        settings.profile = profileOf(span(text), settings.codec) orelse {
            _ = Printf(dl, "PROFILE is BASELINE, MAIN or HIGH for H.264, MAIN for H.265 and AV1\n", .{});
            return dos.RETURN_ERROR;
        };
    }
    if (settings.cores) |cores| {
        if (@as(i32, @bitCast(cores)) < 0) {
            _ = Printf(dl, "CORES is how many cores, 0 for all of them\n", .{});
            return dos.RETURN_ERROR;
        }
    }
    if (settings.frames) |most| {
        if (most == 0) settings.frames = null;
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
