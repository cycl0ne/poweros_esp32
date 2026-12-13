// SPDX-License-Identifier: MIT
//! GetAudioEncoderInfo: what an encoder makes.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _encode = @import("_encode.zig");

/// Says what an encoder makes.
///
/// SYNOPSIS:
/// ```zig
/// fn GetAudioEncoderInfo(base: *AudioCodecBase, encoder: *ac.AudioEncoder, info: *ac.AudioEncoderInfo) void
/// ```
///
/// SINCE: 1.18. LVO -60.
///
/// INPUTS:
/// - `encoder`: an open encoder.
/// - `info`: where it goes.
///
/// RESULT:
/// None; `info` is filled in.
///
/// BEHAVIOR:
/// The kind; the rate it is coded at - the samples', or for a kind with a
/// rate of its own, Opus's 48000, the one they are converted to (SINCE
/// 1.21), at which the frames, the priming and the packets' times are
/// counted -; the channels, the bit rate the module codes at - the
/// one asked for, held to what it can do, or its own choice - the frames
/// each packet codes, the frames of priming the packets begin with, the
/// largest packet, and the setup a decoder of the kind wants before the
/// first packet: AAC's AudioSpecificConfig, two bytes; Opus's `dOps`
/// box, 11 bytes, its pre-skip the priming (SINCE 1.21). It is what a
/// container's track of the packets is described with: `delay` is the
/// track's priming, `config` its decoder's setup.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// `config` points into the encoder, good until `CloseAudioEncoder`.
///
/// NOTES:
/// It does not change while the encoder is open: it is known before the
/// first sample is handed in.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenAudioEncoder`, `ReceiveAudioPacket`
///
/// EXAMPLES:
/// ```zig
/// var info: ac.AudioEncoderInfo = .{};
/// acb.GetAudioEncoderInfo(encoder, &info);
/// var track: media.MediaTrack = .{
///     .kind = media.MTRACK_AUDIO,
///     .codec = media.MCODEC_AAC,
///     .timescale = info.rate,
///     .rate = info.rate,
///     .channels = info.channels,
///     .bitrate = info.bitrate,
///     .max_packet = info.max_packet,
///     .delay = info.delay,
///     .config = info.config,
///     .config_size = info.config_size,
/// };
/// ```
pub fn GetAudioEncoderInfo(_: *AudioCodecBase, encoder: *ac.AudioEncoder, info: *ac.AudioEncoderInfo) void {
    info.* = _encode.encoderOf(encoder).coder.info;
}
