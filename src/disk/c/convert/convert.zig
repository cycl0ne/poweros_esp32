// SPDX-License-Identifier: MIT
//! Convert: a film written again - its pictures as H.264, its sound as
//! AAC beside them, into an MP4 or a Matroska file - by
//! videocodec.library's writer. Built against the SDK only.
//!
//!   Convert FROM/A,TO/A,KIND/K,CODEC/K,RATE/K/N,QUALITY/K/N,QP/K/N,PRESET/K,PROFILE/K,CORES/K/N,SOUNDRATE/K/N,NOSOUND/S,SIZE/K,FRAMES/K/N,QUIET/S
//!
//! FROM is any film videocodec.library opens. KIND is MP4 or MKV -
//! without it, TO's name says: .mkv makes a Matroska file, any other an
//! MP4. CODEC is H264 (the default), H265 or AV1, as far as a module on
//! the disk encodes it. How fine: RATE an average bit rate in kbit/s,
//! QUALITY from 1 to 100, or QP a quantiser kept for every picture (0 to
//! 51) - the first of these given; none, QP 23. PRESET is how much work
//! a picture is worth - FASTEST, FAST, MEDIUM or SLOWEST, or 0 to 3 -
//! the slower the smaller the film for its quality; the encoder's
//! MEDIUM without. PROFILE is the profile the stream keeps to: BASELINE,
//! MAIN or HIGH for H.264, MAIN for H.265 and AV1; the encoder's choice
//! without. CORES is how many of the machine's cores the encoder works
//! on; 0, or none given, for all of them. SOUNDRATE is the sound's bit
//! rate in kbit/s (the encoder's choice without: 64 a channel);
//! NOSOUND leaves the sound out. SIZE, as 1280x720, makes the pictures
//! that big - a side given as 0 is worked out from the other, keeping
//! the film's shape, and both are taken down to even numbers. FRAMES
//! stops after so many pictures, and the sound with them. QUIET says
//! nothing but what goes wrong.
//!
//! The pictures go to the writer as they are decoded, at their own times.
//! One the writer does not take as it is - another size than the film's,
//! more than 8 bits a sample - is scaled smooth by graphics.library into
//! a picture of red, green and blue of the film's size, which the writer
//! converts back. The sound keeps its rate and two of its channels: it is
//! decoded after each picture up to that picture's end, so neither track
//! waits for the other; what is heard before the first picture is left
//! out, what is heard after the last kept.
//!
//! While it works, an interactive output gets a line each half second:
//! the pictures written, where in the film that is, the pictures a
//! second and the time left. At the end it says what it wrote. Ctrl-C
//! stops it with a film that plays to where it got: the sound ended at
//! the last picture, the file finished.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const media = sdk.media;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const ac = sdk.audiocodec;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const TimerBase = timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Convert";
const VERSION_STRING = "\x00$VER: Convert 1.2 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FROM/A,TO/A,KIND/K,CODEC/K,RATE/K/N,QUALITY/K/N,QP/K/N,PRESET/K,PROFILE/K,CORES/K/N,SOUNDRATE/K/N,NOSOUND/S,SIZE/K,FRAMES/K/N,QUIET/S";
const arg_from = 0;
const arg_to = 1;
const arg_kind = 2;
const arg_codec = 3;
const arg_rate = 4;
const arg_quality = 5;
const arg_qp = 6;
const arg_preset = 7;
const arg_profile = 8;
const arg_cores = 9;
const arg_soundrate = 10;
const arg_nosound = 11;
const arg_size = 12;
const arg_frames = 13;
const arg_quiet = 14;
const arg_count = 15;

/// videocodec.library's revision that writes a film's sound.
const sound_revision = 16;
/// Frames of sound decoded and handed over at a time.
const sound_chunk = 1024;
/// How often the line while it works is written again, in microseconds.
const progress_every = 500_000;
/// The largest side SIZE takes.
const most_side = 16384;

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

/// SIZE's two sides, 0 for one worked out from the other; null for a
/// SIZE that is none.
fn sizeOf(text: []const u8) ?[2]u32 {
    var sides: [2]u32 = .{ 0, 0 };
    var side: usize = 0;
    for (text) |letter| {
        if (letter == 'x' or letter == 'X') {
            if (side == 1) return null;
            side = 1;
            continue;
        }
        if (letter < '0' or letter > '9') return null;
        sides[side] = sides[side] * 10 + (letter - '0');
        if (sides[side] > most_side) return null;
    }
    if (side != 1 or (sides[0] == 0 and sides[1] == 0)) return null;
    return sides;
}

/// A number ReadArgs read, or null.
fn number(argv: []const usize, at: usize) ?u32 {
    if (argv[at] == 0) return null;
    return @bitCast(@as(*const i32, @ptrFromInt(argv[at])).*);
}

/// The writer's tags, one after another: room for all Convert gives, and
/// the end after them.
const TagList = struct {
    items: [24]TagItem = @splat(.{}),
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
    quality: ?u32,
    qp: ?u32,
    /// VENC_PRESET_*, the profile as the codec numbers it, the cores; each
    /// the encoder's choice where not given.
    preset: ?u32,
    profile: ?u32,
    cores: ?u32,
    sound_kbits: ?u32,
    sound: bool,
    /// SIZE's sides, 0 where not given.
    size: [2]u32,
    frames: ?u32,
    quiet: bool,
};

/// One film converted: the libraries, the two ends, and how far it got.
const Job = struct {
    sys: *ExecBase,
    dl: *DosBase,
    vcb: *VideoCodecBase,
    gb: ?*GraphicsBase,
    tb: *TimerBase,
    from: [*:0]const u8,
    to: [*:0]const u8,
    settings: *const Settings,
    film: *vc.VideoStream,
    info: vc.VideoStreamInfo = .{},
    writer: ?*vc.VideoWriter = null,
    /// The film written: its size and rate, a frame's length in
    /// microseconds, and when its first picture is shown in the film read.
    width: u32 = 0,
    height: u32 = 0,
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    frame_us: i64 = 40_000,
    first_us: i64 = 0,
    /// The sound: whether it is written, the film's channels and those
    /// kept, the samples decoded at a time (the job's own memory), the
    /// frames of it written - counted from the first picture - and
    /// whether the film's sound has ended.
    sound: bool = false,
    channels: u32 = 0,
    kept_channels: u32 = 0,
    samples: ?[*]i16 = null,
    heard: u64 = 0,
    sound_ended: bool = false,
    /// The picture a frame is scaled into, made when the first one is.
    surface: ?*rtg.Surface = null,
    canvas: ?*graphics.RastPort = null,
    /// The pictures written, how many of them were scaled; the line while
    /// it works, and when it was last written.
    frames: u32 = 0,
    scaled: u32 = 0,
    live: bool = false,
    shown_at: u64 = 0,
};

/// The frames of sound from the first picture to `time` in the film read.
fn soundFrames(job: *const Job, time: i64) u64 {
    const since = time - job.first_us;
    if (since <= 0) return 0;
    return @intCast(@divFloor(since * @as(i64, job.info.sound_rate), 1_000_000));
}

/// Up to `want` frames of the film's sound into the job's samples, two of
/// its channels kept where it has more: how many, 0 at its end, below 0
/// for an error.
fn decodeSound(job: *Job, want: u32) i32 {
    const samples = job.samples.?;
    const got = job.vcb.DecodeVideoSound(job.film, samples, want);
    if (got <= 0 or job.channels <= 2) return got;
    const channels: usize = job.channels;
    for (0..@intCast(got)) |frame| {
        samples[frame * 2] = samples[frame * channels];
        samples[frame * 2 + 1] = samples[frame * channels + 1];
    }
    return got;
}

/// The film's sound handed to the writer up to `until` frames from the
/// first picture, or to its end: VCERR_OK, or what the writer answered.
/// A sound that cannot be decoded further ends there, and is said.
fn soundTo(job: *Job, until: u64) i32 {
    while (!job.sound_ended and job.heard < until) {
        const got = decodeSound(job, @intCast(@min(until - job.heard, sound_chunk)));
        if (got <= 0) {
            if (got < 0) _ = Printf(job.dl, "%s: the sound: %s\n", .{ job.from, job.vcb.VideoErrorText(got) });
            job.sound_ended = true;
            break;
        }
        const wrote = job.vcb.WriteVideoSound(job.writer.?, job.samples.?, @intCast(got));
        if (wrote != vc.VCERR_OK) return wrote;
        job.heard += @intCast(got);
    }
    return vc.VCERR_OK;
}

/// The sound lined up with the first picture: what is heard before it
/// decoded and dropped, or silence written where it starts after it.
fn alignSound(job: *Job) i32 {
    const offset: u64 = @abs(job.first_us) * job.info.sound_rate / 1_000_000;
    if (job.first_us > 0) {
        var left = offset;
        while (left > 0) {
            const got = decodeSound(job, @intCast(@min(left, sound_chunk)));
            if (got <= 0) {
                job.sound_ended = true;
                return vc.VCERR_OK;
            }
            left -= @intCast(got);
        }
    } else if (job.first_us < 0) {
        const samples = job.samples.?;
        @memset(samples[0 .. sound_chunk * 2], 0);
        while (job.heard < offset) {
            const count: u32 = @intCast(@min(offset - job.heard, sound_chunk));
            const wrote = job.vcb.WriteVideoSound(job.writer.?, samples, count);
            if (wrote != vc.VCERR_OK) return wrote;
            job.heard += count;
        }
    }
    return vc.VCERR_OK;
}

/// The picture frames are scaled into, the film's size, and a RastPort
/// that scales smooth onto it: made once, the first time it is needed.
fn canvasOf(job: *Job) ?*graphics.RastPort {
    if (job.canvas) |canvas| return canvas;
    const gb = job.gb orelse {
        _ = Printf(job.dl, "No %s to scale the pictures with\n", .{graphics.GRAPHICSNAME});
        return null;
    };
    var why: i32 = 0;
    const surface = gb.AllocBitMapTagList(&[_]TagItem{
        .{ .tag = graphics.BMTAG_Width, .data = job.width },
        .{ .tag = graphics.BMTAG_Height, .data = job.height },
        .{ .tag = graphics.BMTAG_Format, .data = @intFromEnum(rtg.PixelFormat.bgra32) },
        .{ .tag = graphics.BMTAG_ErrorPtr, .data = @intFromPtr(&why) },
        .{},
    }) orelse {
        _ = Printf(job.dl, "No picture of %u x %u to scale into: %s\n", .{ job.width, job.height, gb.GraphicsErrorText(why) });
        return null;
    };
    const canvas = gb.CreateRastPortTagList(&[_]TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) },
        .{},
    }) orelse {
        gb.FreeBitMap(surface);
        return null;
    };
    gb.SetRPAttrs(canvas, &[_]TagItem{ .{ .tag = graphics.RPTAG_Smooth, .data = 1 }, .{} });
    job.surface = surface;
    job.canvas = canvas;
    return canvas;
}

/// Whether a frame goes to the writer as it is: the film's size, 8 bits.
fn takenAsItIs(job: *const Job, frame: *const vc.VideoFrame) bool {
    return frame.width == job.width and frame.height == job.height and frame.picture.depth == 8;
}

/// A frame written: as it is, or scaled into the film's size.
fn writePicture(job: *Job, frame: *const vc.VideoFrame) i32 {
    if (takenAsItIs(job, frame)) return job.vcb.WriteVideoFrame(job.writer.?, frame);
    const canvas = canvasOf(job) orelse return vc.VCERR_NOMEMORY;
    const gb = job.gb.?;
    gb.ScaleYUVPixelArray(
        canvas,
        &frame.picture,
        &.{ .max_x = @intCast(frame.width), .max_y = @intCast(frame.height) },
        &.{ .max_x = @intCast(job.width), .max_y = @intCast(job.height) },
    );
    var why: i32 = graphics.GERR_OK;
    gb.GetRPAttrs(canvas, &[_]TagItem{ .{ .tag = graphics.RPTAG_LastError, .data = @intFromPtr(&why) }, .{} });
    if (why != graphics.GERR_OK) {
        _ = Printf(job.dl, "%s: picture %u: %s\n", .{ job.from, job.frames, gb.GraphicsErrorText(why) });
        return vc.VCERR_UNSUPPORTED;
    }
    job.scaled += 1;
    return job.vcb.WriteVideoPicture(job.writer.?, job.surface.?, frame.time);
}

/// How many channels: mono, stereo, or their number.
fn sayChannels(dl: *DosBase, channels: u32) void {
    switch (channels) {
        1 => _ = Printf(dl, "mono", .{}),
        2 => _ = Printf(dl, "stereo", .{}),
        else => _ = Printf(dl, "%u channels", .{channels}),
    }
}

/// Microseconds as minutes and seconds.
fn minutes(us: u64) u64 {
    return us / 60_000_000;
}

fn seconds(us: u64) u64 {
    return us / 1_000_000 % 60;
}

/// The line while it works: the pictures written, how far into the film
/// that is, the pictures a second, and the time left where the film's
/// length is known.
fn progress(job: *Job, started: u64, done_us: i64) void {
    if (!job.live) return;
    const at = now(job.tb);
    if (at - job.shown_at < progress_every) return;
    job.shown_at = at;
    const took = @max(at - started, 1);
    const tenths = @as(u64, job.frames) * 10_000_000 / took;
    const done: u64 = @intCast(@max(done_us, 1));
    var total: u64 = job.info.duration;
    if (job.settings.frames) |most| {
        const limit = @as(u64, most) * @as(u64, @intCast(job.frame_us));
        if (total == 0 or limit < total) total = limit;
    }
    if (total > done) {
        const left = took * (total - done) / done;
        _ = Printf(job.dl, "%u pictures, %lu:%02lu of %lu:%02lu, %lu.%lu a second, %lu:%02lu left\x1b[K\r", .{
            job.frames,    minutes(done), seconds(done), minutes(total), seconds(total), tenths / 10, tenths % 10,
            minutes(left), seconds(left),
        });
    } else {
        _ = Printf(job.dl, "%u pictures, %lu:%02lu, %lu.%lu a second\x1b[K\r", .{ job.frames, minutes(done), seconds(done), tenths / 10, tenths % 10 });
    }
}

/// The film's size: the first picture's, or SIZE's - a side not given
/// worked out from the other - taken down to even numbers.
fn sizeFor(job: *Job, first: *const vc.VideoFrame) void {
    const given = job.settings.size;
    var width = given[0];
    var height = given[1];
    if (width == 0 and height == 0) {
        job.width = first.width;
        job.height = first.height;
        return;
    }
    if (width == 0) {
        width = @intCast((@as(u64, first.width) * height + first.height / 2) / @max(first.height, 1));
    } else if (height == 0) {
        height = @intCast((@as(u64, first.height) * width + first.width / 2) / @max(first.width, 1));
    }
    job.width = @max(width & ~@as(u32, 1), 2);
    job.height = @max(height & ~@as(u32, 1), 2);
}

/// The writer opened for the film, the first picture's colours named
/// where it goes over as it is: false, said, where it could not be.
fn openWriter(job: *Job, first: *const vc.VideoFrame) bool {
    const settings = job.settings;
    var tags: TagList = .{};
    tags.add(vc.VCA_Name, @intFromPtr(job.to));
    tags.add(media.MDA_Kind, settings.kind);
    tags.add(vc.VCA_Codec, settings.codec);
    tags.add(vc.VCA_Width, job.width);
    tags.add(vc.VCA_Height, job.height);
    tags.add(vc.VCA_RateNum, job.rate_num);
    tags.add(vc.VCA_RateDen, job.rate_den);
    tags.add(vc.VCA_FrameTimes, 1);
    if (settings.rate) |kbits| {
        tags.add(vc.VCA_BitRate, @as(usize, kbits) * 1000);
    } else if (settings.quality) |quality| {
        tags.add(vc.VCA_Quality, quality);
    } else if (settings.qp) |qp| {
        tags.add(vc.VCA_QP, qp);
    }
    if (settings.preset) |preset| tags.add(vc.VCA_Preset, preset);
    if (settings.profile) |profile| tags.add(vc.VCA_Profile, profile);
    if (settings.cores) |cores| tags.add(vc.VCA_Cores, cores);
    if (takenAsItIs(job, first)) {
        tags.add(vc.VCA_Matrix, first.picture.matrix);
        tags.add(vc.VCA_Range, first.picture.range);
        tags.add(vc.VCA_Primaries, first.picture.primaries);
        tags.add(vc.VCA_Transfer, first.picture.transfer);
    }
    if (job.sound) {
        tags.add(vc.VCA_SoundRate, job.info.sound_rate);
        tags.add(vc.VCA_SoundChannels, job.kept_channels);
        if (settings.sound_kbits) |kbits| tags.add(vc.VCA_SoundBitRate, @as(usize, kbits) * 1000);
    }
    if (job.info.title[0] != 0) tags.add(media.MDA_Title, @intFromPtr(&job.info.title));
    var err: i32 = 0;
    job.writer = job.vcb.OpenVideoWriter(&tags.items, &err) orelse {
        _ = Printf(job.dl, "%s: %s\n", .{ job.to, job.vcb.VideoErrorText(err) });
        if (err == vc.VCERR_UNSUPPORTED and job.sound) {
            _ = Printf(job.dl, "  (its sound would be AAC at %u Hz, ", .{job.info.sound_rate});
            sayChannels(job.dl, job.kept_channels);
            _ = Printf(job.dl, ": NOSOUND leaves it out)\n", .{});
        }
        return false;
    };
    return true;
}

/// What was written, said at the end.
fn summary(job: *Job, done: *const vc.VideoWriterInfo, took: u64) void {
    const dl = job.dl;
    const length_ms: u64 = if (job.frames == 0) 0 else @as(u64, job.frames) * job.rate_den * 1000 / job.rate_num;
    const kbits = done.bytes * 8 / @max(length_ms, 1);
    const tenths = @as(u64, job.frames) * 10_000_000 / @max(took, 1);
    _ = Printf(dl, "%s: %u pictures, %u x %u, %lu.%03lu s; %lu bytes, %lu kbit/s\n", .{ job.to, job.frames, job.width, job.height, length_ms / 1000, length_ms % 1000, done.bytes, kbits });
    const module: [*:0]const u8 = @ptrCast(&done.name);
    const level = levelOf(done.codec, done.level);
    _ = Printf(dl, "  pictures by %s %u.%u, profile %u, level %u.%u", .{ module, done.version, done.revision, done.profile, level[0], level[1] });
    if (job.scaled != 0) _ = Printf(dl, "; %u of them scaled", .{job.scaled});
    _ = Printf(dl, "\n", .{});
    if (done.sound_codec != 0) {
        const codec: [*:0]const u8 = if (done.sound_codec == ac.ACODEC_AAC) "AAC" else "sound";
        _ = Printf(dl, "  %s, %u Hz, ", .{ codec, done.sound_rate });
        sayChannels(dl, done.sound_channels);
        _ = Printf(dl, ", %u kbit/s: %lu frames, %lu bytes\n", .{ done.sound_bitrate / 1000, done.sound_frames, done.sound_bytes });
    }
    _ = Printf(dl, "  in %lu.%lu s, %lu.%lu pictures a second\n", .{ took / 1_000_000, took / 100_000 % 10, tenths / 10, tenths % 10 });
}

fn convert(job: *Job) i32 {
    const vcb = job.vcb;
    const dl = job.dl;
    if (job.info.rate_num != 0 and job.info.rate_den != 0) {
        job.rate_num = job.info.rate_num;
        job.rate_den = job.info.rate_den;
    }
    job.frame_us = @intCast(@as(u64, job.rate_den) * 1_000_000 / job.rate_num);
    job.sound = job.settings.sound and job.info.sound_rate != 0 and job.info.sound_channels != 0;
    job.channels = job.info.sound_channels;
    job.kept_channels = @min(job.channels, 2);

    var frame: vc.VideoFrame = .{};
    const first = vcb.DecodeVideoFrame(job.film, &frame);
    if (first != vc.VCERR_OK) {
        _ = Printf(dl, "%s: no picture: %s\n", .{ job.from, vcb.VideoErrorText(first) });
        return dos.RETURN_ERROR;
    }
    job.first_us = frame.time;
    sizeFor(job, &frame);
    if (!job.settings.quiet) {
        _ = Printf(dl, "%s: %u x %u, %u/%u pictures a second", .{ job.from, frame.width, frame.height, job.rate_num, job.rate_den });
        if (job.info.duration != 0) _ = Printf(dl, ", %lu:%02lu", .{ minutes(job.info.duration), seconds(job.info.duration) });
        if (job.sound) {
            _ = Printf(dl, "; sound %u Hz, ", .{job.info.sound_rate});
            sayChannels(dl, job.channels);
        }
        _ = Printf(dl, "\n", .{});
    }
    if (!openWriter(job, &frame)) {
        vcb.ReleaseVideoFrame(job.film, &frame);
        return dos.RETURN_ERROR;
    }
    const writer = job.writer.?;

    var result: i32 = dos.RETURN_OK;
    var ended = false;
    const started = now(job.tb);
    job.shown_at = started;
    if (job.sound) {
        const aligned = alignSound(job);
        if (aligned != vc.VCERR_OK) {
            _ = Printf(dl, "%s: the sound: %s\n", .{ job.to, vcb.VideoErrorText(aligned) });
            result = dos.RETURN_ERROR;
        }
    }
    while (result == dos.RETURN_OK) {
        const wrote = writePicture(job, &frame);
        const ends = frame.time + job.frame_us;
        vcb.ReleaseVideoFrame(job.film, &frame);
        if (wrote != vc.VCERR_OK) {
            _ = Printf(dl, "%s: picture %u: %s\n", .{ job.to, job.frames, vcb.VideoErrorText(wrote) });
            result = dos.RETURN_ERROR;
            break;
        }
        job.frames += 1;
        if (job.sound) {
            const heard = soundTo(job, soundFrames(job, ends));
            if (heard != vc.VCERR_OK) {
                _ = Printf(dl, "%s: the sound: %s\n", .{ job.to, vcb.VideoErrorText(heard) });
                result = dos.RETURN_ERROR;
                break;
            }
        }
        if (job.settings.frames) |most| {
            if (job.frames >= most) break;
        }
        if (stopped(job.sys)) {
            if (job.live) _ = Printf(dl, "\x1b[K", .{});
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            break;
        }
        progress(job, started, ends - job.first_us);
        const decoded = vcb.DecodeVideoFrame(job.film, &frame);
        if (decoded == vc.VCERR_END) {
            ended = true;
            break;
        }
        if (decoded != vc.VCERR_OK) {
            _ = Printf(dl, "%s: picture %u: %s\n", .{ job.from, job.frames, vcb.VideoErrorText(decoded) });
            result = dos.RETURN_WARN;
            break;
        }
    }
    // The sound past the last picture, where the film came to its end;
    // then the sound's end, and the file finished.
    if (job.sound and ended) {
        const heard = soundTo(job, ~@as(u64, 0));
        if (heard != vc.VCERR_OK) {
            _ = Printf(dl, "%s: the sound: %s\n", .{ job.to, vcb.VideoErrorText(heard) });
            result = dos.RETURN_ERROR;
        }
    }
    if (job.sound) _ = vcb.WriteVideoSound(writer, null, 0);
    var done: vc.VideoWriterInfo = .{};
    vcb.GetVideoWriterInfo(writer, &done);
    const closed = vcb.CloseVideoWriter(writer);
    job.writer = null;
    const took = @max(now(job.tb) - started, 1);
    if (job.live) _ = Printf(dl, "\x1b[K", .{});
    if (closed != vc.VCERR_OK) {
        _ = Printf(dl, "%s: %s\n", .{ job.to, vcb.VideoErrorText(closed) });
        return dos.RETURN_ERROR;
    }
    if (!job.settings.quiet or result != dos.RETURN_OK) summary(job, &done, took);
    return result;
}

/// The arguments read into the settings: false, said, where one is wrong.
fn settingsOf(dl: *DosBase, argv: []const usize, settings: *Settings) bool {
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const kind: ?[*:0]const u8 = if (argv[arg_kind] != 0) @ptrFromInt(argv[arg_kind]) else null;
    const codec: ?[*:0]const u8 = if (argv[arg_codec] != 0) @ptrFromInt(argv[arg_codec]) else null;
    settings.* = .{
        .kind = kindOf(kind, span(to)),
        .codec = codecOf(codec),
        .rate = number(argv, arg_rate),
        .quality = number(argv, arg_quality),
        .qp = number(argv, arg_qp),
        .preset = null,
        .profile = null,
        .cores = number(argv, arg_cores),
        .sound_kbits = number(argv, arg_soundrate),
        .sound = argv[arg_nosound] == 0,
        .size = .{ 0, 0 },
        .frames = number(argv, arg_frames),
        .quiet = argv[arg_quiet] != 0,
    };
    if (settings.kind == media.MEDIA_UNKNOWN) {
        _ = Printf(dl, "KIND is MP4 or MKV\n", .{});
        return false;
    }
    if (settings.codec == vc.VCODEC_UNKNOWN) {
        _ = Printf(dl, "CODEC is H264, H265 or AV1\n", .{});
        return false;
    }
    if (argv[arg_preset] != 0) {
        const text: [*:0]const u8 = @ptrFromInt(argv[arg_preset]);
        settings.preset = presetOf(span(text)) orelse {
            _ = Printf(dl, "PRESET is FASTEST, FAST, MEDIUM or SLOWEST, or 0 to 3\n", .{});
            return false;
        };
    }
    if (argv[arg_profile] != 0) {
        const text: [*:0]const u8 = @ptrFromInt(argv[arg_profile]);
        settings.profile = profileOf(span(text), settings.codec) orelse {
            _ = Printf(dl, "PROFILE is BASELINE, MAIN or HIGH for H.264, MAIN for H.265 and AV1\n", .{});
            return false;
        };
    }
    if (settings.cores) |cores| {
        if (@as(i32, @bitCast(cores)) < 0) {
            _ = Printf(dl, "CORES is how many cores, 0 for all of them\n", .{});
            return false;
        }
    }
    if (argv[arg_size] != 0) {
        const text: [*:0]const u8 = @ptrFromInt(argv[arg_size]);
        settings.size = sizeOf(span(text)) orelse {
            _ = Printf(dl, "SIZE is a width and a height, as 1280x720; one of them 0 keeps the shape\n", .{});
            return false;
        };
    }
    if (settings.frames) |most| {
        if (most == 0) settings.frames = null;
    }
    return true;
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
    var settings: Settings = undefined;
    if (!settingsOf(dl, &argv, &settings)) return dos.RETURN_ERROR;
    const from: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);

    const codec_lib = sys.OpenLibrary(vc.VIDEOCODECNAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{vc.VIDEOCODECNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(codec_lib);
    if (codec_lib.revision < sound_revision) {
        _ = Printf(dl, "%s 1.%u does not write a film's sound; 1.%u does\n", .{ vc.VIDEOCODECNAME, @as(u32, codec_lib.revision), @as(u32, sound_revision) });
        return dos.RETURN_FAIL;
    }
    const vcb: *VideoCodecBase = @ptrCast(codec_lib);
    // Only a picture another size, or of more than 8 bits, needs it.
    const graphics_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0);
    defer if (graphics_lib) |opened| sys.CloseLibrary(opened);

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);

    var err: i32 = 0;
    const film = vcb.OpenVideoStream(&[_]TagItem{
        .{ .tag = vc.VCA_Name, .data = @intFromPtr(from) },
        .{ .tag = vc.VCA_Sound, .data = @intFromBool(settings.sound) },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ from, vcb.VideoErrorText(err) });
        return dos.RETURN_ERROR;
    };
    defer vcb.CloseVideoStream(film);

    var job: Job = .{
        .sys = sys,
        .dl = dl,
        .vcb = vcb,
        .gb = if (graphics_lib) |opened| @ptrCast(opened) else null,
        .tb = @ptrCast(timer_req.node.device.?),
        .from = from,
        .to = to,
        .settings = &settings,
        .film = film,
        .live = !settings.quiet and dl.IsInteractive(dl.Output()),
    };
    vcb.GetVideoStreamInfo(film, &job.info);
    // The sound decoded at a time: the film's channels, however many.
    const sample_bytes = sound_chunk * @as(usize, @max(job.info.sound_channels, 2)) * @sizeOf(i16);
    const block = sys.AllocVec(sample_bytes, exec.MEMF_ANY) orelse {
        _ = Printf(dl, "No memory\n", .{});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(block);
    job.samples = @ptrCast(@alignCast(block));
    // The picture scaled into, and its RastPort freed before it.
    defer if (job.surface) |surface| job.gb.?.FreeBitMap(surface);
    defer if (job.canvas) |canvas| job.gb.?.FreeRastPort(canvas);
    return convert(&job);
}
