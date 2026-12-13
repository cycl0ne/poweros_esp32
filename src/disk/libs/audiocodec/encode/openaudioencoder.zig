// SPDX-License-Identifier: MIT
//! OpenAudioEncoder: an encoder of sound, its kind's module opened.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const utility = sdk.utility;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const interface = @import("../audiocodec_base.zig").interface;
const _modules = @import("../modules/_modules.zig");
const _encode = @import("_encode.zig");
const Encoder = _encode.Encoder;

/// Opens an encoder of sound.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenAudioEncoder(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.AudioEncoder
/// ```
///
/// SINCE: 1.18 (Opus and the tags of how it is coded 1.21, ACA_Bandwidth
/// 1.23). LVO -52.
///
/// INPUTS:
/// - `tags`: `ACA_Codec`, the kind to code into - `ACODEC_AAC` or
///   `ACODEC_OPUS`; `ACA_Rate` and `ACA_Channels`, what the samples
///   handed in are - 2 channels when not given, and 48000 frames a second
///   for Opus, 44100 for the rest; `ACA_BitRate`, the bits a second it is
///   coded in on average, 0 or not given for the module's choice. Where
///   the kind has a choice: `ACA_RateControl` (`ACRATE_VBR`, the
///   default, `ACRATE_CVBR`, `ACRATE_CBR`), `ACA_FrameDuration` (the
///   microseconds a packet codes, 0 for the module's),
///   `ACA_Complexity` (0 to 10, -1 for the module's),
///   `ACA_Application` (`ACAPP_AUDIO`, the default, `ACAPP_VOICE`,
///   `ACAPP_LOWDELAY`) and `ACA_Bandwidth` (the highest frequency coded,
///   1000 to 384000 Hz, 0 for no limit).
/// - `err`: where to say why it failed (ACERR_*), or null.
///
/// RESULT:
/// The encoder, ready for samples; or null, with `err` set:
/// ACERR_UNSUPPORTED when no module on the disk encodes the kind, or none
/// codes that rate - or, for a kind coded at a rate of its own, none the
/// resampler converts from, 1000 to 768000 -, that many channels or that
/// duration of a packet, or a tag's value is none of those it may be;
/// ACERR_NOMEMORY.
///
/// BEHAVIOR:
/// A kind's encoder is in its module in LIBS:codecs/, beside its decoder:
/// the module is the one whose ROM tag says it encodes the kind, read out
/// of its file with nothing loaded, as a decoder's is found
/// (`ACA_Encoders`). Where several do, each is tried in the order the
/// decoders are, until one opens; the error answered is the first that
/// was not plain ACERR_UNSUPPORTED.
///
/// AAC is coded as AAC-LC by aac.acodec: one or two channels at 8000,
/// 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000, 64000,
/// 88200 or 96000 frames a second - 7350 as well. Samples at another
/// rate are converted on their way in to the nearest of those, the
/// higher of two as near (aac.acodec 1.4): 192000 to 96000, 12345 to
/// 12000; what the encoder says is at that rate. A bit rate is held to
/// 8000 bits a second a channel at the least, and at the most to what a
/// packet may hold, 6144 bits a channel; the module's choice is 64000 a
/// channel. Each packet codes 1024 frames and the packets begin with
/// 1024 of priming. It has no choices: the bits follow the sound from a
/// reservoir, and the other tags are passed over.
///
/// Opus is coded by opus.acodec: one or two channels at 48000 frames a
/// second, the rate Opus codes at. Samples at another rate are converted
/// to it on their way in (SINCE 1.21), by the library's resampler at
/// ACRS_GOOD (`OpenResampler`), which shifts nothing in time: what the
/// encoder says - a packet's frames, the pre-skip, the packets' times -
/// is at 48000. A packet codes 2.5, 5, 10 or 20 ms (20 when not given),
/// or 40 or 60 as frames gathered into one packet. The bit rate is held
/// to 6000 bits a second at the least - 32 bits a packet at 2.5 ms and
/// 5 ms - and to what a packet holds, 1275 bytes a frame; the module's
/// choice is 60 bits a packet and 48000 bits a second a channel.
///
/// Each packet is coded in one of Opus's three modes (SINCE 1.23; up to
/// 1.22 a stream kept the mode of its first packet, and there was no
/// hybrid): SILK, the speech mode, at narrowband and wideband; hybrid -
/// SILK's wideband below 8 kHz and the transform above it in one packet -
/// at superwideband and fullband; CELT, the transform mode, for music
/// and every other sound. The mode, the band and the channels follow the
/// rate, weighed by how likely the sound is speech: SILK or hybrid below
/// some 10 kbit/s for music and some 64 for speech (44 for two
/// channels), CELT above; narrowband below some 9 kbit/s, wideband below
/// 11 to 13.5, superwideband below 12 to 14, fullband above; one channel
/// below 17 to 19 kbit/s - each with a margin, so a rate near one does
/// not flip back and forth. From complexity 7 the encoder listens to the
/// sound first - how tonal it is, how likely music, how wide its band,
/// whether it holds sound at all - and decides by that, changing the
/// mode where the sound is quiet rather than in its middle; below 7,
/// `ACAPP_VOICE` says speech, `ACAPP_AUDIO` rather not. A packet under
/// 10 ms, and every packet of `ACAPP_LOWDELAY`, is CELT. Where the mode
/// changes, or SILK's rate steps from one band to the next - a step at a
/// time, in a pause, its low-pass opening over 5 s after a step up and
/// closing over half that before a step down - a redundant CELT frame of
/// 5 ms in the packet carries the sound across. `ACA_Bandwidth`
/// (SINCE 1.23) holds the band at or below a frequency. No frame is
/// coded a second time for a decoder that loses packets, and silence is
/// coded, not left out.
///
/// `ACRATE_CVBR` holds a packet to twice the average, less what the
/// packets before it spent above the average; `ACRATE_CBR` makes every
/// packet the same size, the gathered ones padded to it. The complexity
/// is 9 when not given: from 1 attacks are found and coded in short
/// blocks, from 2 each band's resolution in time is chosen, from 3 how
/// widely its pulses are spread, from 4 the energies are coded two ways
/// and the cheaper kept, from 5 the pitch is searched for and filtered -
/// a pure tone's at any complexity -, from 7 the sound is analysed, from
/// 8 the bands of a frame of short blocks are measured in a long
/// transform too and the stereo angle is chosen by trying it;
/// SILK searches the pitch more finely and follows more choices of its
/// quantiser as it rises. `ACAPP_VOICE` leaves out what is below 60 Hz
/// - up to 100 Hz while SILK codes a high voice - and keeps the narrower
/// band and one channel up to higher rates; `ACAPP_LOWDELAY` looks 2.5
/// ms ahead in place of 6.5. The packets begin with that look-ahead,
/// Opus's pre-skip: 312 frames, 120 for `ACAPP_LOWDELAY`.
///
/// What is said of the sound is in `GetAudioEncoderInfo`.
///
/// CONTEXT:
/// - Waits: yes: `LIBS:codecs/` is looked through, and the module loaded.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The encoder is the caller's, given back with `CloseAudioEncoder`. It
/// may be handed to another task; two never use it at once.
///
/// NOTES:
/// An AAC encoder takes about 140 KiB: the tables of its transforms and
/// model, three packets' samples of each channel, what each band costs in
/// each codebook, and a packet. An Opus encoder takes about 270 KiB: 254
/// for its state - CELT's 86 (the samples kept for the look-ahead and the
/// pitch filter, the room its transform, pitch search and band coding
/// work in), SILK's 74, the analysis's 27, the samples the modes share -
/// and up to 15 for a 60 ms packet's samples and the packet. Either,
/// from a rate it does not code, takes the resampler's as well: 99 KiB
/// for 44.1 kHz into 48 in stereo.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CloseAudioEncoder`, `EncodeAudio`, `ReceiveAudioPacket`,
/// `GetAudioEncoderInfo`, `GetAudioStreamAttrs`, `OpenResampler`
///
/// EXAMPLES:
/// ```zig
/// var err: i32 = 0;
/// const encoder = acb.OpenAudioEncoder(&[_]utility.TagItem{
///     .{ .tag = ac.ACA_Codec, .data = ac.ACODEC_AAC },
///     .{ .tag = ac.ACA_Rate, .data = 48000 },
///     .{ .tag = ac.ACA_Channels, .data = 2 },
///     .{ .tag = ac.ACA_BitRate, .data = 128000 },
///     .{},
/// }, &err) orelse return;
/// defer acb.CloseAudioEncoder(encoder);
/// ```
pub fn OpenAudioEncoder(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.AudioEncoder {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const codec: u32 = @truncate(ub.GetTagData(ac.ACA_Codec, ac.ACODEC_UNKNOWN, tags));
    // Opus codes at 48 kHz: that, unless the sound is converted to it.
    const rate: u32 = @truncate(ub.GetTagData(ac.ACA_Rate, if (codec == ac.ACODEC_OPUS) 48000 else 44100, tags));
    const channels: u32 = @truncate(ub.GetTagData(ac.ACA_Channels, 2, tags));
    const bitrate: u32 = @truncate(ub.GetTagData(ac.ACA_BitRate, 0, tags));
    const rate_control: u32 = @truncate(ub.GetTagData(ac.ACA_RateControl, ac.ACRATE_VBR, tags));
    const frame_duration: u32 = @truncate(ub.GetTagData(ac.ACA_FrameDuration, 0, tags));
    const complexity: i32 = @bitCast(@as(u32, @truncate(ub.GetTagData(ac.ACA_Complexity, 0xFFFF_FFFF, tags))));
    const application: u32 = @truncate(ub.GetTagData(ac.ACA_Application, ac.ACAPP_AUDIO, tags));
    const bandwidth: u32 = @truncate(ub.GetTagData(ac.ACA_Bandwidth, 0, tags));
    if (codec == ac.ACODEC_UNKNOWN or rate == 0 or channels == 0) return failed(err, ac.ACERR_UNSUPPORTED);
    if (rate_control > ac.ACRATE_CBR or complexity < -1 or complexity > 10 or application > ac.ACAPP_LOWDELAY) return failed(err, ac.ACERR_UNSUPPORTED);
    // Below 1 kHz nothing would be left to hear.
    if (bandwidth != 0 and (bandwidth < 1000 or bandwidth > 384000)) return failed(err, ac.ACERR_UNSUPPORTED);

    const memory = sys.AllocVec(@sizeOf(Encoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return failed(err, ac.ACERR_NOMEMORY);
    const encoder: *Encoder = @ptrCast(@alignCast(memory));
    encoder.* = .{ .coder = .{
        .layout = acodec.ACODEC_LAYOUT,
        .base = .{ .sys_base = sys, .dos_base = base.dos_base, .utility_base = ub, .compression_base = base.compression_base },
        .codec = codec,
        .rate = rate,
        .channels = channels,
        .bitrate = bitrate,
        .rate_control = rate_control,
        .frame_duration = frame_duration,
        .complexity = complexity,
        .application = application,
        .bandwidth = bandwidth,
        .info = .{},
        .config = @splat(0),
        .module = null,
        .state = null,
        .taken = 0,
    }, .library = base };

    const result = openModule(base, encoder, codec);
    if (result != ac.ACERR_OK) {
        _encode.destroy(encoder);
        return failed(err, result);
    }
    const info = &encoder.coder.info;
    if (info.rate != rate) {
        // A kind coded at a rate of its own: the samples converted to it.
        var refused: i32 = ac.ACERR_OK;
        encoder.resampler = interface(base).OpenResampler(&[_]utility.TagItem{
            .{ .tag = ac.ACA_Rate, .data = rate },
            .{ .tag = ac.ACA_ToRate, .data = info.rate },
            .{ .tag = ac.ACA_Channels, .data = channels },
            .{ .tag = ac.ACA_Quality, .data = ac.ACRS_GOOD },
            .{},
        }, &refused) orelse {
            _encode.destroy(encoder);
            return failed(err, refused);
        };
    }
    const chunk_bytes = @as(usize, info.frame_size) * info.channels * @sizeOf(i16);
    const buffers = sys.AllocVec(@intCast(chunk_bytes + info.max_packet), exec.MEMF_ANY) orelse {
        _encode.destroy(encoder);
        return failed(err, ac.ACERR_NOMEMORY);
    };
    encoder.buffers = buffers;
    const bytes: [*]u8 = @ptrCast(buffers);
    encoder.chunk = @ptrCast(@alignCast(bytes));
    encoder.packet = bytes + chunk_bytes;
    if (err) |out| out.* = ac.ACERR_OK;
    return _encode.publicOf(encoder);
}

/// The first module that encodes `codec` and takes the encoder opened for
/// it: ACERR_OK, or the first error that was not plain ACERR_UNSUPPORTED.
fn openModule(base: *AudioCodecBase, encoder: *Encoder, codec: u32) i32 {
    const sys = base.sys_base;
    var answer: i32 = ac.ACERR_UNSUPPORTED;
    var tried: u32 = 0;
    while (_modules.nthEncoder(base, codec, tried)) |found| : (tried += 1) {
        const library = sys.OpenLibrary(@ptrCast(&found.name), 1) orelse continue;
        encoder.coder.module = library;
        const module = _encode.moduleOf(encoder).?;
        const result = module.OpenACodecEncoder(&encoder.coder);
        const info = &encoder.coder.info;
        if (result == ac.ACERR_OK and info.frame_size != 0 and info.max_packet != 0 and info.channels == encoder.coder.channels) return ac.ACERR_OK;
        if (answer == ac.ACERR_UNSUPPORTED and result != ac.ACERR_OK) answer = result;
        // What the module made given back, and the next one asked.
        module.CloseACodecEncoder(&encoder.coder);
        sys.CloseLibrary(library);
        encoder.coder.module = null;
        encoder.coder.info = .{};
    }
    return answer;
}

fn failed(err: ?*i32, code: i32) ?*ac.AudioEncoder {
    if (err) |out| out.* = code;
    return null;
}
