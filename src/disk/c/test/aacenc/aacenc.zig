// SPDX-License-Identifier: MIT
//! AacEnc: a sound file coded into AAC-LC or Opus and written into an MP4
//! - or a Matroska file - by audiocodec.library and media.library. Built
//! against the SDK only.
//!
//!   AacEnc FROM/A,TO/A,BITRATE/K/N,KIND/K,CODEC/K
//!
//! FROM is any sound audiocodec.library decodes - a WAV, an MP3, a FLAC,
//! a film's sound track - in one or two channels. CODEC is AAC, the
//! default, or OPUS. AAC is coded at the sound's own rate where AAC has
//! it, else at the nearest it has; Opus at 48 kHz; the library converts
//! the samples to the rate coded. BITRATE is the kbit/s it comes to on
//! average (without it the encoder chooses: 64 a channel for AAC, 48 and
//! 3 more for Opus). KIND is MP4 or MKV (MKA says MKV too); without it,
//! TO's name says: .mkv and .mka make a Matroska file, any other an MP4.
//! The source's title, artist and album go with it. What was written is
//! said at the end - the frames, the packets, the bytes and the bit rate
//! they came to - and how long the coding took, against how long the
//! sound plays. Ctrl-C stops it, and the file written so far is finished.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const ac = sdk.audiocodec;
const media = sdk.media;
const timer = sdk.devices.timer;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;
const MediaBase = sdk.interface.media.MediaBase;
const TimerBase = timer.TimerBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "AacEnc";
const VERSION_STRING = "\x00$VER: AacEnc 1.1 (12.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FROM/A,TO/A,BITRATE/K/N,KIND/K,CODEC/K";
const arg_from = 0;
const arg_to = 1;
const arg_bitrate = 2;
const arg_kind = 3;
const arg_codec = 4;

/// The revisions that encode AAC, that encode Opus, and that write.
const encoding_revision = 18;
const opus_revision = 21;
const writing_revision = 13;

/// Frames decoded at a time: 4 KiB of samples, on the stack.
const piece = 1024;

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
    for (text, word) |a, b| {
        if (lower(a) != lower(b)) return false;
    }
    return true;
}

fn span(text: [*:0]const u8) []const u8 {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return text[0..length];
}

/// The container to write: KIND's, else TO's name's.
fn kindOf(kind: ?[*:0]const u8, to: []const u8) u32 {
    if (kind) |given| {
        const word = span(given);
        if (sameWord(word, "mp4") or sameWord(word, "m4a")) return media.MEDIA_MP4;
        if (sameWord(word, "mkv") or sameWord(word, "mka")) return media.MEDIA_MKV;
        return media.MEDIA_UNKNOWN;
    }
    for ([_][]const u8{ ".mkv", ".mka" }) |ending| {
        if (to.len > ending.len and sameWord(to[to.len - ending.len ..], ending)) return media.MEDIA_MKV;
    }
    return media.MEDIA_MP4;
}

/// What a sound is coded into: its audiocodec.library kind, its
/// media.library codec, its name and the revision that encodes it.
const Codec = struct {
    kind: u32,
    track: u32,
    name: [*:0]const u8,
    revision: u32,
};

const aac: Codec = .{ .kind = ac.ACODEC_AAC, .track = media.MCODEC_AAC, .name = "AAC", .revision = encoding_revision };
const opus: Codec = .{ .kind = ac.ACODEC_OPUS, .track = media.MCODEC_OPUS, .name = "Opus", .revision = opus_revision };

/// The codec CODEC names, AAC without it; null for one it does not.
fn codecOf(named: ?[*:0]const u8) ?*const Codec {
    const given = named orelse return &aac;
    const word = span(given);
    if (sameWord(word, "aac")) return &aac;
    if (sameWord(word, "opus")) return &opus;
    return null;
}

/// What the libraries and the timer are.
const Libraries = struct {
    sys: *ExecBase,
    dl: *DosBase,
    acb: *AudioCodecBase,
    mb: *MediaBase,
    tb: *TimerBase,
};

/// FROM decoded and coded into TO.
fn convert(libs: *const Libraries, from: [*:0]const u8, to: [*:0]const u8, kind: u32, codec: *const Codec, bitrate: u32) i32 {
    const dl = libs.dl;
    const acb = libs.acb;
    const mb = libs.mb;
    var err: i32 = 0;
    const stream = acb.OpenAudioStream(&[_]TagItem{
        .{ .tag = ac.ACA_Name, .data = @intFromPtr(from) },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ from, acb.AudioErrorText(err) });
        return dos.RETURN_ERROR;
    };
    defer acb.CloseAudioStream(stream);
    var source: ac.AudioStreamInfo = .{};
    acb.GetAudioStreamInfo(stream, &source);

    const encoder = acb.OpenAudioEncoder(&[_]TagItem{
        .{ .tag = ac.ACA_Codec, .data = codec.kind },
        .{ .tag = ac.ACA_Rate, .data = source.rate },
        .{ .tag = ac.ACA_Channels, .data = source.channels },
        .{ .tag = ac.ACA_BitRate, .data = bitrate },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s from %u Hz in %u channels: %s\n", .{ codec.name, source.rate, source.channels, acb.AudioErrorText(err) });
        return dos.RETURN_ERROR;
    };
    defer acb.CloseAudioEncoder(encoder);
    var info: ac.AudioEncoderInfo = .{};
    acb.GetAudioEncoderInfo(encoder, &info);

    const writer = mb.OpenMediaWriter(&[_]TagItem{
        .{ .tag = media.MDA_Name, .data = @intFromPtr(to) },
        .{ .tag = media.MDA_Kind, .data = kind },
        .{ .tag = media.MDA_Title, .data = @intFromPtr(&source.title) },
        .{ .tag = media.MDA_Artist, .data = @intFromPtr(&source.artist) },
        .{ .tag = media.MDA_Album, .data = @intFromPtr(&source.album) },
        .{},
    }, &err) orelse {
        _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(err) });
        return dos.RETURN_ERROR;
    };
    // The sound's length at the rate it is coded at, converted to it
    // where that is not its own, rounded up as the library rounds.
    const length: u64 = if (source.rate != 0)
        (@as(u64, source.frames) * info.rate + source.rate - 1) / source.rate
    else
        0;
    const track: media.MediaTrack = .{
        .kind = media.MTRACK_AUDIO,
        .codec = codec.track,
        .timescale = info.rate,
        .rate = info.rate,
        .channels = info.channels,
        .bitrate = info.bitrate,
        .max_packet = info.max_packet,
        .delay = info.delay,
        .length = length,
        .config = info.config,
        .config_size = info.config_size,
    };
    const number = mb.AddMediaTrack(writer, &track);
    if (number < 0) {
        _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(number) });
        _ = mb.CloseMediaWriter(writer);
        return dos.RETURN_ERROR;
    }
    _ = Printf(dl, "%s: %u Hz, %u channels, coded as %s at %u Hz, %u kbit/s\n", .{
        from, source.rate, info.channels, codec.name, info.rate, info.bitrate / 1000,
    });

    const started = now(libs.tb);
    var buffer: [piece * 2]i16 = undefined;
    var frames: u64 = 0;
    var packets: u32 = 0;
    var bytes: u64 = 0;
    var result: i32 = dos.RETURN_OK;
    var ended = false;
    var packet: media.MediaPacket = .{};
    while (!ended and result == dos.RETURN_OK) {
        var got = acb.DecodeAudio(stream, &buffer, piece);
        if (got < 0) {
            _ = Printf(dl, "%s: %s\n", .{ from, acb.AudioErrorText(got) });
            result = dos.RETURN_WARN;
            got = 0;
        }
        if (stopped(libs.sys)) {
            _ = Printf(dl, "***Break\n", .{});
            result = dos.RETURN_WARN;
            got = 0;
        }
        const count: u32 = @intCast(got);
        frames += count;
        ended = count == 0;
        var at: u32 = 0;
        // The decoded frames handed in - the end when there are none -
        // and the packets that are ready written after each hand.
        while (true) {
            const took = acb.EncodeAudio(encoder, if (ended) null else buffer[at * info.channels ..].ptr, count - at);
            if (took < 0) break;
            at += @intCast(took);
            while (true) {
                const coded = acb.ReceiveAudioPacket(encoder, &packet);
                if (coded == ac.ACERR_NEED_DATA or coded == ac.ACERR_END) break;
                if (coded != ac.ACERR_OK) {
                    _ = Printf(dl, "coding: %s\n", .{acb.AudioErrorText(coded)});
                    result = dos.RETURN_ERROR;
                    break;
                }
                const wrote = mb.WriteMediaPacket(writer, @intCast(number), &packet);
                if (wrote != media.MERR_OK) {
                    _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(wrote) });
                    result = dos.RETURN_ERROR;
                    break;
                }
                packets += 1;
                bytes += packet.size;
            }
            if (ended or at >= count or result == dos.RETURN_ERROR) break;
        }
    }
    const closed = mb.CloseMediaWriter(writer);
    if (closed != media.MERR_OK) {
        _ = Printf(dl, "%s: %s\n", .{ to, mb.MediaErrorText(closed) });
        return dos.RETURN_ERROR;
    }
    const took = @max(now(libs.tb) - started, 1);
    const sound_us = if (source.rate != 0) frames * 1_000_000 / source.rate else 0;
    const kbits = if (sound_us != 0) bytes * 8 * 1000 / sound_us else 0;
    const times = sound_us * 10 / took;
    _ = Printf(dl, "%lu frames, %u packets, %lu bytes: %lu kbit/s\n", .{ frames, packets, bytes, kbits });
    _ = Printf(dl, "decoded and coded in %lu.%03lu s: %lu.%lu times as fast as it plays\n", .{
        took / 1_000_000, took / 1000 % 1000, times / 10, times % 10,
    });
    return result;
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [5]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const from: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);
    const named: ?[*:0]const u8 = if (argv[arg_kind] != 0) @ptrFromInt(argv[arg_kind]) else null;
    const kind = kindOf(named, span(to));
    if (kind == media.MEDIA_UNKNOWN) {
        _ = Printf(dl, "KIND is MP4 or MKV\n", .{});
        return dos.RETURN_ERROR;
    }
    const codec = codecOf(if (argv[arg_codec] != 0) @ptrFromInt(argv[arg_codec]) else null) orelse {
        _ = Printf(dl, "CODEC is AAC or OPUS\n", .{});
        return dos.RETURN_ERROR;
    };
    var bitrate: u32 = 0;
    if (argv[arg_bitrate] != 0) {
        const given: *const i32 = @ptrFromInt(argv[arg_bitrate]);
        if (given.* <= 0) {
            _ = Printf(dl, "BITRATE is in kbit/s, above 0\n", .{});
            return dos.RETURN_ERROR;
        }
        bitrate = @as(u32, @intCast(given.*)) *| 1000;
    }

    const codec_lib = sys.OpenLibrary(ac.AUDIOCODECNAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{ac.AUDIOCODECNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(codec_lib);
    if (codec_lib.revision < codec.revision) {
        _ = Printf(dl, "%s 1.%u does not encode %s; 1.%u does\n", .{ ac.AUDIOCODECNAME, @as(u32, codec_lib.revision), codec.name, codec.revision });
        return dos.RETURN_FAIL;
    }
    const media_lib = sys.OpenLibrary(media.MEDIANAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{media.MEDIANAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(media_lib);
    if (media_lib.revision < writing_revision) {
        _ = Printf(dl, "%s 1.%u does not write; 1.%u does\n", .{ media.MEDIANAME, @as(u32, media_lib.revision), @as(u32, writing_revision) });
        return dos.RETURN_FAIL;
    }

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);

    const libs: Libraries = .{
        .sys = sys,
        .dl = dl,
        .acb = @ptrCast(codec_lib),
        .mb = @ptrCast(media_lib),
        .tb = @ptrCast(timer_req.node.device.?),
    };
    return convert(&libs, from, to, kind, codec, bitrate);
}
