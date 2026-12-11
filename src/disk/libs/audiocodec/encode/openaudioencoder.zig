// SPDX-License-Identifier: MIT
//! OpenAudioEncoder: an encoder of sound, its kind's module opened.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const acodec = sdk.acodec;
const utility = sdk.utility;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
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
/// SINCE: 1.18. LVO -52.
///
/// INPUTS:
/// - `tags`: `ACA_Codec`, the kind to code into - `ACODEC_AAC`;
///   `ACA_Rate` and `ACA_Channels`, what the samples handed in are -
///   44100 and 2 when not given; `ACA_BitRate`, the bits a second it is
///   coded in on average, 0 or not given for the module's choice.
/// - `err`: where to say why it failed (ACERR_*), or null.
///
/// RESULT:
/// The encoder, ready for samples; or null, with `err` set:
/// ACERR_UNSUPPORTED when no module on the disk encodes the kind, or none
/// codes that rate or that many channels; ACERR_NOMEMORY.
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
/// 88200 or 96000 frames a second - 7350 as well. A bit rate is held to
/// 8000 bits a second a channel at the least, and at the most to what a
/// packet may hold, 6144 bits a channel; the module's choice is 64000 a
/// channel. Each packet codes 1024 frames and the packets begin with
/// 1024 of priming. What is said of the sound is in `GetAudioEncoderInfo`.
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
/// each codebook, and a packet.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CloseAudioEncoder`, `EncodeAudio`, `ReceiveAudioPacket`,
/// `GetAudioEncoderInfo`, `GetAudioStreamAttrs`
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
    const rate: u32 = @truncate(ub.GetTagData(ac.ACA_Rate, 44100, tags));
    const channels: u32 = @truncate(ub.GetTagData(ac.ACA_Channels, 2, tags));
    const bitrate: u32 = @truncate(ub.GetTagData(ac.ACA_BitRate, 0, tags));
    if (codec == ac.ACODEC_UNKNOWN or rate == 0 or channels == 0) return failed(err, ac.ACERR_UNSUPPORTED);

    const memory = sys.AllocVec(@sizeOf(Encoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return failed(err, ac.ACERR_NOMEMORY);
    const encoder: *Encoder = @ptrCast(@alignCast(memory));
    encoder.* = .{ .coder = .{
        .layout = acodec.ACODEC_LAYOUT,
        .base = .{ .sys_base = sys, .dos_base = base.dos_base, .utility_base = ub },
        .codec = codec,
        .rate = rate,
        .channels = channels,
        .bitrate = bitrate,
        .info = .{},
        .config = @splat(0),
        .module = null,
        .state = null,
    } };

    const result = openModule(base, encoder, codec);
    if (result != ac.ACERR_OK) {
        _encode.destroy(encoder);
        return failed(err, result);
    }
    const info = &encoder.coder.info;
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
