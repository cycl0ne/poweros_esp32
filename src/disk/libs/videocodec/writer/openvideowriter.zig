// SPDX-License-Identifier: MIT
//! OpenVideoWriter: a film opened to be written - an encoder found for
//! its pictures, one opened for its sound, and its file made with
//! media.library.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const media = sdk.media;
const rtg = sdk.rtg;
const ac = sdk.audiocodec;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const utility = sdk.utility;
const ExecBase = sdk.interface.exec.ExecBase;
const MediaBase = sdk.interface.media.MediaBase;
const AudioCodecBase = sdk.interface.audiocodec.AudioCodecBase;
const VCodecBase = sdk.interface.vcodec.VCodecBase;
const VideoCodecBase = @import("../videocodec_base.zig").VideoCodecBase;
const _codec = @import("../codec/_codec.zig");
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// media.library's first revision that writes.
const writing_revision = 13;

/// audiocodec.library's first revision that encodes.
const encoding_revision = 18;

/// QP when nothing says how fine.
const default_qp = 23;

/// Opens a film to be written, and finds an encoder for its pictures.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenVideoWriter(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*vc.VideoWriter
/// ```
///
/// SINCE: 1.15. LVO -76.
///
/// INPUTS:
/// - `tags`: where the film goes - `VCA_Name` (a file made), or
///   `VCA_FileHandle` (a file the program has open, written from where it
///   is), or media.library's `MDA_WriteFunc` with `MDA_WriteData` - and
///   the pictures: `VCA_Width` and `VCA_Height` (both needed, each even),
///   `VCA_Codec` (VCODEC_H264 by default), `VCA_RateNum` and `VCA_RateDen`
///   (25 / 1 by default); how fine - `VCA_BitRate` with `VCA_BufferBits`,
///   else `VCA_Quality`, else `VCA_QP`, in that order, QP 23 with
///   none -; `VCA_KeyInterval`, `VCA_Preset`, `VCA_Profile`,
///   `VCA_Level`, `VCA_Cores`; `VCA_FrameTimes`; the format of the
///   pictures WriteVideoPicture will be given (`VCA_PictureFormat`, SINCE
///   1.21); what the numbers mean
///   (`VCA_Matrix`, `VCA_Range`, `VCA_Primaries`, `VCA_Transfer`, as
///   `rtg.RtgYuv` numbers them); the sound (SINCE 1.16), where the film
///   has it: `VCA_SoundRate` - given, the film has sound - with
///   `VCA_SoundChannels` (2 by default), `VCA_SoundCodec` (audiocodec's
///   `ACODEC_AAC` by default, `ACODEC_OPUS` in a WebM - SINCE 1.20) and
///   `VCA_SoundBitRate` (the encoder's choice by default). media.library's
///   `MDA_Kind` - MEDIA_MP4 by default, MEDIA_MKV, or MEDIA_WEBM
///   (media.library 1.15), which takes AV1 pictures and Opus sound alone -
///   and its tags of the file, `MDA_Title` to `MDA_Tracks`, are handed on
///   to `OpenMediaWriter` as they are.
/// - `err`: where why it failed goes (VCERR_*), or null.
///
/// RESULT:
/// The writer, or null - and `err` says why: VCERR_OPEN without a place
/// to write to, when the file would not be made, or media.library 1.13 -
/// or for sound audiocodec.library 1.18 - could not be opened;
/// VCERR_UNSUPPORTED without a size, for a size or setting no encoder
/// takes, a container that cannot carry the codec, or a sound no module
/// encodes - a codec other than AAC and Opus, a rate or channels its
/// encoder does not take; VCERR_NOCODEC when no codec module encodes the codec here;
/// VCERR_BUSY when the chip's encoders are all in use and no other module
/// takes the film; VCERR_WRITE, VCERR_NOMEMORY.
///
/// BEHAVIOR:
/// The codec modules in LIBS:codecs/ whose tag says they encode the
/// codec are tried as a film's decoders are: a chip's before software,
/// the higher priority first; the first whose encoder takes the size,
/// the rate and the settings encodes the film - chip.vcodec H.264 on the
/// chip's encoder where video.resource has one, h264.vcodec H.264 and
/// hevc.vcodec H.265 in software. Then the file is made with
/// media.library, with one track of pictures: the encoder's record of
/// its stream (an avcC, an hvcC), the size, the
/// rate, and what the numbers mean - BT.709 at 720 rows and more, BT.601
/// below, video's range, unless the tags say - which the stream says as
/// well, so a player shows the colours right. A track counts its times
/// in the rate's numerator made at least 10000 by a whole factor (10000
/// a second at 25 frames), so a frame at the rate is a whole number of
/// ticks.
///
/// Without `VCA_FrameTimes` frame n is shown at n pictures of the rate,
/// whatever time it carries; with it each frame's own time is taken,
/// counted from the first frame's, and must rise - and the encoder is
/// told the frames come at times of their own (SINCE 1.21): a bit rate
/// spent by the time between them, a key picture once the key interval's
/// time has passed, the stream saying no fixed rate. With
/// `VCA_PictureFormat` an encoder that converts such pictures itself -
/// chip.vcodec on the AMD chip, `bgra32` or `rgba32` for a film of
/// BT.709 - is asked to take them as they are.
///
/// With `VCA_SoundRate` the sound's encoder is opened as well, before the
/// file, by audiocodec.library: AAC-LC by aac.acodec or Opus by
/// opus.acodec - Opus unless the tags say otherwise in a WebM, which
/// carries no AAC - one or two channels at any rate from 1000 to 768000,
/// the encoder's bit rate unless the tags say. A rate the kind does not
/// code at is converted on the way in, to the nearest of AAC's or to
/// Opus's 48000. The file gets a second track after the pictures': the
/// encoder's setup (AAC's AudioSpecificConfig, Opus's dOps), the rate it
/// codes at as the track's timescale, its priming as the track's delay.
/// `WriteVideoSound` takes the samples at the rate handed in.
///
/// CONTEXT:
/// - Waits: yes, on the file and LIBS:codecs/.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a process: the file is made, the modules' tags are read
///   and a module is loaded.
///
/// OWNERSHIP:
/// The writer is the caller's, finished with `CloseVideoWriter`, which
/// closes a file made with VCA_Name; a handle given with VCA_FileHandle
/// stays the program's and must stay open until then. The tags are the
/// caller's again when the call returns.
///
/// NOTES:
/// h264.vcodec takes, for a 1080p film, some 28 MiB on one core and
/// 1.2 MiB more for each other core it codes on: two pictures and the
/// source, the reference's half-sample planes, what it keeps of each
/// macroblock, and the buffer a slice is coded into, as large as the
/// worst a slice can be; hevc.vcodec some 36 MiB for a 1080p film, on
/// one core; an AAC encoder some 140 KiB. An MP4 is written in fragments, one at each key picture:
/// a key picture every ten seconds by default (at most 250 pictures),
/// which `VCA_KeyInterval` makes more often for a film to be cut or
/// sought in.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteVideoFrame`, `WriteVideoPicture`, `CloseVideoWriter`,
/// `GetVideoWriterInfo`, `OpenVideoStream`
///
/// EXAMPLES:
/// ```zig
/// var err: i32 = 0;
/// const film = vcb.OpenVideoWriter(&[_]utility.TagItem{
///     .{ .tag = vc.VCA_Name, .data = @intFromPtr("RAM:clip.mp4") },
///     .{ .tag = vc.VCA_Width, .data = 1280 },
///     .{ .tag = vc.VCA_Height, .data = 720 },
///     .{ .tag = vc.VCA_RateNum, .data = 30 },
///     .{ .tag = vc.VCA_BitRate, .data = 4_000_000 },
///     .{ .tag = vc.VCA_SoundRate, .data = 48000 },
///     .{ .tag = vc.VCA_SoundChannels, .data = 2 },
///     .{ .tag = media.MDA_Title, .data = @intFromPtr("Clip") },
///     .{},
/// }, &err) orelse {
///     _ = Printf(dl, "%s\n", .{vcb.VideoErrorText(err)});
///     return;
/// };
/// ```
pub fn OpenVideoWriter(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*vc.VideoWriter {
    var code: i32 = vc.VCERR_OK;
    const writer = open(base, tags, &code);
    if (err) |out| out.* = code;
    return writer;
}

fn failed(code: *i32, why: i32) ?*vc.VideoWriter {
    code.* = why;
    return null;
}

/// Whether the tag list has `tag`.
fn has(base: *VideoCodecBase, tag: utility.Tag, tags: ?[*]const utility.TagItem) bool {
    return base.utility_base.FindTagItem(tag, tags) != null;
}

/// The encoder's settings, as the tags say them.
fn paramsOf(base: *VideoCodecBase, tags: ?[*]const utility.TagItem) vcodec.VEncParams {
    const ub = base.utility_base;
    var params: vcodec.VEncParams = .{
        .codec = @truncate(ub.GetTagData(vc.VCA_Codec, vc.VCODEC_H264, tags)),
        .width = @truncate(ub.GetTagData(vc.VCA_Width, 0, tags)),
        .height = @truncate(ub.GetTagData(vc.VCA_Height, 0, tags)),
        .rate_num = @truncate(ub.GetTagData(vc.VCA_RateNum, 25, tags)),
        .rate_den = @truncate(ub.GetTagData(vc.VCA_RateDen, 1, tags)),
        .key_interval = @truncate(ub.GetTagData(vc.VCA_KeyInterval, 0, tags)),
        .preset = @truncate(ub.GetTagData(vc.VCA_Preset, vcodec.VENC_PRESET_MEDIUM, tags)),
        .profile = @truncate(ub.GetTagData(vc.VCA_Profile, 0, tags)),
        .level = @truncate(ub.GetTagData(vc.VCA_Level, 0, tags)),
        .cores = @truncate(ub.GetTagData(vc.VCA_Cores, 0, tags)),
    };
    if (has(base, vc.VCA_BitRate, tags)) {
        params.rate_control = vcodec.VENC_RATE_AVERAGE;
        params.bit_rate = @truncate(ub.GetTagData(vc.VCA_BitRate, 0, tags));
        params.buffer_bits = @truncate(ub.GetTagData(vc.VCA_BufferBits, 0, tags));
    } else if (has(base, vc.VCA_Quality, tags)) {
        params.rate_control = vcodec.VENC_RATE_QUALITY;
        params.quality = @truncate(ub.GetTagData(vc.VCA_Quality, 0, tags));
    } else {
        params.rate_control = vcodec.VENC_RATE_QP;
        params.qp = @truncate(ub.GetTagData(vc.VCA_QP, default_qp, tags));
    }
    const matrix = matrixOf(base, tags, params.height);
    const primaries: u8 = @truncate(ub.GetTagData(vc.VCA_Primaries, rtg.RTGYUV_BT709, tags));
    const transfer: u8 = @truncate(ub.GetTagData(vc.VCA_Transfer, rtg.RTGYUV_SDR, tags));
    params.matrix = _writer.matrixCode(matrix);
    params.primaries = _writer.primariesCode(primaries, matrix);
    params.transfer = _writer.transferCode(transfer);
    params.range = if (rangeOf(base, tags) == rtg.RTGYUV_FULL) 2 else 1;
    if (ub.GetTagData(vc.VCA_FrameTimes, 0, tags) != 0) params.flags |= vcodec.VENCF_FRAME_TIMES;
    if (has(base, vc.VCA_PictureFormat, tags)) {
        params.flags |= vcodec.VENCF_PICTURES;
        params.picture_format = @truncate(ub.GetTagData(vc.VCA_PictureFormat, 0, tags));
    }
    return params;
}

/// The matrix the tags say, or by the size: BT.709 at 720 rows and more.
fn matrixOf(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, height: u32) u8 {
    const by_size: u8 = if (height >= 720) rtg.RTGYUV_BT709 else rtg.RTGYUV_BT601;
    return @truncate(base.utility_base.GetTagData(vc.VCA_Matrix, by_size, tags));
}

fn rangeOf(base: *VideoCodecBase, tags: ?[*]const utility.TagItem) u8 {
    return @truncate(base.utility_base.GetTagData(vc.VCA_Range, rtg.RTGYUV_LIMITED, tags));
}

/// The sound's encoder as the tags ask for it, into `sound`: VCERR_OK, or
/// why not - with nothing left open.
fn openSound(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, sound: *_writer.Sound) i32 {
    const sys = base.sys_base;
    const ub = base.utility_base;
    // A WebM's sound is Opus where nothing else is asked for: it carries
    // no AAC.
    const webm = ub.GetTagData(media.MDA_Kind, media.MEDIA_MP4, tags) == media.MEDIA_WEBM;
    const usual: u32 = if (webm) ac.ACODEC_OPUS else ac.ACODEC_AAC;
    const codec: u32 = @truncate(ub.GetTagData(vc.VCA_SoundCodec, usual, tags));
    if (_writer.soundCodec(codec) == media.MCODEC_UNKNOWN) return vc.VCERR_UNSUPPORTED;
    const lib = sys.OpenLibrary(ac.AUDIOCODECNAME, 1) orelse return vc.VCERR_OPEN;
    if (lib.version == 1 and lib.revision < encoding_revision) {
        sys.CloseLibrary(lib);
        return vc.VCERR_OPEN;
    }
    const acb: *AudioCodecBase = @ptrCast(lib);
    const rate: u32 = @truncate(ub.GetTagData(vc.VCA_SoundRate, 0, tags));
    var refused: i32 = ac.ACERR_OK;
    const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
        .{ .tag = ac.ACA_Codec, .data = codec },
        .{ .tag = ac.ACA_Rate, .data = rate },
        .{ .tag = ac.ACA_Channels, .data = ub.GetTagData(vc.VCA_SoundChannels, 2, tags) },
        .{ .tag = ac.ACA_BitRate, .data = ub.GetTagData(vc.VCA_SoundBitRate, 0, tags) },
        .{},
    }, &refused) orelse {
        sys.CloseLibrary(lib);
        return _writer.fromAudio(refused);
    };
    sound.* = .{ .lib = lib, .acb = acb, .encoder = encoder, .rate = rate };
    acb.GetAudioEncoderInfo(encoder, &sound.info);
    return vc.VCERR_OK;
}

/// What open made before it failed given back: the sound's encoder, the
/// pictures', their module, media.library and the writer's memory.
fn undo(sys: *ExecBase, film: *Writer, media_lib: ?*exec.Library, sound: *_writer.Sound) void {
    _writer.closeSound(sys, sound);
    if (media_lib) |opened| sys.CloseLibrary(opened);
    film.vb.CloseVEncoder(film.encoder);
    sys.CloseLibrary(film.lib);
    sys.FreeVec(film);
}

/// The encoder of the first module that takes the film, into `writer`'s
/// `module`, `lib`, `vb` and `encoder`: VCERR_OK, or why none did - the
/// first refusal that was not VCERR_NOCODEC, else VCERR_NOCODEC.
fn findEncoder(base: *VideoCodecBase, params: *const vcodec.VEncParams, writer: *Writer) i32 {
    const sys = base.sys_base;
    const count = _codec.choose(base, params.codec, &writer.candidates, true);
    var why: i32 = vc.VCERR_NOCODEC;
    for (writer.candidates[0..count]) |*module| {
        const lib = _codec.openModule(sys, module) orelse continue;
        const vb: *VCodecBase = @ptrCast(lib);
        var refused: i32 = vc.VCERR_OK;
        if (vb.OpenVEncoder(params, &refused)) |encoder| {
            writer.module = module.*;
            writer.lib = lib;
            writer.vb = vb;
            writer.encoder = encoder;
            return vc.VCERR_OK;
        }
        sys.CloseLibrary(lib);
        if (why == vc.VCERR_NOCODEC and refused != vc.VCERR_OK) why = refused;
    }
    return why;
}

fn open(base: *VideoCodecBase, tags: ?[*]const utility.TagItem, code: *i32) ?*vc.VideoWriter {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const name = ub.GetTagData(vc.VCA_Name, 0, tags);
    const handle = ub.GetTagData(vc.VCA_FileHandle, 0, tags);
    const write_fn = ub.GetTagData(media.MDA_WriteFunc, 0, tags);
    if (name == 0 and handle == 0 and write_fn == 0) return failed(code, vc.VCERR_OPEN);
    const params = paramsOf(base, tags);
    if (params.width == 0 or params.height == 0) return failed(code, vc.VCERR_UNSUPPORTED);
    if (params.rate_num == 0 or params.rate_den == 0) return failed(code, vc.VCERR_UNSUPPORTED);
    const track_codec = _writer.containerCodec(params.codec);
    if (track_codec == media.MCODEC_UNKNOWN) return failed(code, vc.VCERR_NOCODEC);

    const memory = sys.AllocVec(@sizeOf(Writer), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return failed(code, vc.VCERR_NOMEMORY);
    const film: *Writer = @ptrCast(@alignCast(memory));
    const found = findEncoder(base, &params, film);
    if (found != vc.VCERR_OK) {
        sys.FreeVec(memory);
        return failed(code, found);
    }
    // What findEncoder filled in, kept over the writer's defaults.
    const module = film.module;
    const lib = film.lib;
    const vb = film.vb;
    const encoder = film.encoder;
    var info: vcodec.VEncInfo = .{};
    const told = vb.GetVEncoderInfo(encoder, &info);
    var sound: _writer.Sound = .{};

    const media_lib = sys.OpenLibrary(media.MEDIANAME, 1);
    const usable = if (media_lib) |opened| opened.version > 1 or opened.revision >= writing_revision else false;
    if (told != vc.VCERR_OK or !usable) {
        undo(sys, film, media_lib, &sound);
        return failed(code, if (told != vc.VCERR_OK) told else vc.VCERR_OPEN);
    }
    const mb: *MediaBase = @ptrCast(media_lib.?);
    // The sound's encoder before the file, so a sound nothing codes
    // leaves no file behind either.
    if (ub.GetTagData(vc.VCA_SoundRate, 0, tags) != 0) {
        const opened = openSound(base, tags, &sound);
        if (opened != vc.VCERR_OK) {
            undo(sys, film, media_lib, &sound);
            return failed(code, opened);
        }
    }

    // Where the film goes, the rest of the caller's tags after it.
    var where: [3]utility.TagItem = @splat(.{});
    var at: usize = 0;
    if (name != 0) {
        where[at] = .{ .tag = media.MDA_Name, .data = name };
        at += 1;
    } else if (handle != 0) {
        where[at] = .{ .tag = media.MDA_FileHandle, .data = handle };
        at += 1;
    }
    where[at] = .{ .tag = utility.TAG_MORE, .data = @intFromPtr(tags) };
    var media_err: i32 = media.MERR_OK;
    const file = mb.OpenMediaWriter(&where, &media_err) orelse {
        undo(sys, film, media_lib, &sound);
        return failed(code, _writer.fromMedia(media_err));
    };
    film.* = .{
        .base = base,
        .sys = sys,
        .media_lib = media_lib.?,
        .mb = mb,
        .file = file,
        .module = module,
        .lib = lib,
        .vb = vb,
        .encoder = encoder,
        .codec = params.codec,
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .frame_times = params.flags & vcodec.VENCF_FRAME_TIMES != 0,
        .pictures = params.flags & vcodec.VENCF_PICTURES != 0 and info.pictures != 0,
        .picture_format = @enumFromInt(@as(u8, @truncate(params.picture_format))),
        .matrix = matrixOf(base, tags, params.height),
        .range = rangeOf(base, tags),
        .profile = info.profile,
        .level = info.level,
        .sound = sound,
        .lines = .{ .{}, .{ .ended = sound.encoder == null } },
    };
    const timescale = _writer.timescaleOf(params.rate_num);
    var track: media.MediaTrack = .{
        .kind = media.MTRACK_VIDEO,
        .codec = track_codec,
        .timescale = timescale,
        .width = params.width,
        .height = params.height,
        .frame_rate = @intCast(@min(@as(u64, params.rate_num) * 1000 / params.rate_den, 0xFFFF_FFFF)),
        .matrix = info.matrix,
        .transfer = info.transfer,
        .primaries = info.primaries,
        .range = info.range,
        .bitrate = if (params.rate_control == vcodec.VENC_RATE_AVERAGE) params.bit_rate else 0,
        .config = info.config,
        .config_size = info.config_size,
    };
    track.language = "und\x00".*;
    const added = mb.AddMediaTrack(file, &track);
    const sound_added = if (added >= 0 and film.sound.encoder != null) addSound(mb, file, &film.sound.info) else added;
    if (added < 0 or sound_added < 0) {
        _ = mb.CloseMediaWriter(file);
        undo(sys, film, media_lib, &film.sound);
        // The file made is left, empty: what it should hold could not be
        // written into it.
        return failed(code, _writer.fromMedia(if (added < 0) added else sound_added));
    }
    film.track = @intCast(added);
    film.sound.track = @intCast(sound_added);
    return @ptrCast(film);
}

/// The sound's track added, as its encoder describes it: its number, or
/// media.library's error.
fn addSound(mb: *MediaBase, file: *media.MediaWriter, info: *const ac.AudioEncoderInfo) i32 {
    var track: media.MediaTrack = .{
        .kind = media.MTRACK_AUDIO,
        .codec = _writer.soundCodec(info.codec),
        .timescale = info.rate,
        .delay = info.delay,
        .rate = info.rate,
        .channels = info.channels,
        .bitrate = info.bitrate,
        .max_packet = info.max_packet,
        .config = info.config,
        .config_size = info.config_size,
    };
    track.language = "und\x00".*;
    return mb.AddMediaTrack(file, &track);
}
