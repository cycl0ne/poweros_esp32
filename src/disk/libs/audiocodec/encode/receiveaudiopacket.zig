// SPDX-License-Identifier: MIT
//! ReceiveAudioPacket: the next packet an encoder coded.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const media = sdk.media;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _encode = @import("_encode.zig");

/// Hands out the next packet an encoder coded.
///
/// SYNOPSIS:
/// ```zig
/// fn ReceiveAudioPacket(base: *AudioCodecBase, encoder: *ac.AudioEncoder, packet: *media.MediaPacket) i32
/// ```
///
/// SINCE: 1.18. LVO -68.
///
/// INPUTS:
/// - `encoder`: an open encoder.
/// - `packet`: where the packet goes.
///
/// RESULT:
/// ACERR_OK with `packet` filled in; ACERR_NEED_DATA when it wants more
/// samples first; ACERR_END when the end was handed in and every packet
/// handed out; ACERR_NOMEMORY or another ACERR_* from the module.
///
/// BEHAVIOR:
/// The frames gathered are coded when a packet is asked for. A module
/// may hold samples back to look ahead - aac.acodec codes a packet once
/// the next packet's frames are in, for the attacks there - so the first
/// packets come some samples late and the end brings the rest.
///
/// The packet is as `WriteMediaPacket` takes it: its bytes and size,
/// `MPKT_KEY` - every packet of sound is one a decoder can start at -
/// `pts` and `dts` in microseconds from the first sample, below 0 for
/// the priming, `duration`, `index` counted from 0, `ticks` - the frame
/// it begins at, counted from the first packet's - and on the last
/// packet `padding_ns`, the silence at its end it was filled up with.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do: the one that has the encoder.
///
/// OWNERSHIP:
/// The bytes are the encoder's, good until the next `ReceiveAudioPacket`
/// or `CloseAudioEncoder`.
///
/// NOTES:
/// Coding takes the time: a packet of AAC in stereo at 48 kHz, 21 ms of
/// sound, takes about 0.15 ms of a current desktop machine's core; one
/// of Opus, 20 ms, about 0.1 ms.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `EncodeAudio`, `GetAudioEncoderInfo`, `WriteMediaPacket`
///
/// EXAMPLES:
/// ```zig
/// _ = acb.EncodeAudio(encoder, null, 0);
/// var packet: media.MediaPacket = .{};
/// while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK) {
///     _ = mb.WriteMediaPacket(writer, track, &packet);
/// }
/// ```
pub fn ReceiveAudioPacket(_: *AudioCodecBase, encoder: *ac.AudioEncoder, packet: *media.MediaPacket) i32 {
    return _encode.receive(_encode.encoderOf(encoder), packet);
}
