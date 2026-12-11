// SPDX-License-Identifier: MIT
//! EncodeAudio: samples handed to an encoder, or the end.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const interface = @import("../audiocodec_base.zig").interface;
const _encode = @import("_encode.zig");

/// Hands samples to an encoder, or the end of them.
///
/// SYNOPSIS:
/// ```zig
/// fn EncodeAudio(base: *AudioCodecBase, encoder: *ac.AudioEncoder, samples: ?[*]const i16, frames: u32) i32
/// ```
///
/// SINCE: 1.18. LVO -64.
///
/// INPUTS:
/// - `encoder`: an open encoder.
/// - `samples`: 16-bit samples, the channels interleaved - as
///   `DecodeAudio` hands them out - or null for the end of the sound.
/// - `frames`: how many frames `samples` holds.
///
/// RESULT:
/// How many frames it took: all of them, or fewer - 0 too - when it holds
/// a packet's frames that `ReceiveAudioPacket` has not coded yet; the
/// rest are handed in again after it. 0 for the end, and for samples
/// after it.
///
/// BEHAVIOR:
/// The samples are gathered until they make a packet's frames
/// (`AudioEncoderInfo.frame_size`), which are coded when the next packet
/// is asked for. The end lets the last frames be coded, filled up with
/// silence to a whole packet, and the packets the module held back to
/// look ahead: `ReceiveAudioPacket` hands them out until ACERR_END.
///
/// For a kind coded at a rate of its own (`AudioEncoderInfo.rate`, Opus's
/// 48000) the samples are converted to it on their way in (SINCE 1.21),
/// by the library's resampler at ACRS_GOOD: a packet's frames are frames
/// at that rate, so the frames taken make more or fewer of them - 44100
/// make 48000 - and the end lets the resampler's last frames out too.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do: the one that has the encoder.
///
/// OWNERSHIP:
/// The samples are copied: they are the caller's again when the call
/// returns.
///
/// NOTES:
/// Any number of frames at a time will do; a packet's worth is the most
/// taken before the packets are received.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReceiveAudioPacket`, `OpenAudioEncoder`, `DecodeAudio`, `Resample`
///
/// EXAMPLES:
/// ```zig
/// var at: u32 = 0;
/// while (at < frames) {
///     const took = acb.EncodeAudio(encoder, samples + at * channels, frames - at);
///     if (took < 0) break;
///     at += @intCast(took);
///     var packet: media.MediaPacket = .{};
///     while (acb.ReceiveAudioPacket(encoder, &packet) == ac.ACERR_OK) {
///         _ = mb.WriteMediaPacket(writer, track, &packet);
///     }
/// }
/// ```
pub fn EncodeAudio(base: *AudioCodecBase, encoder: *ac.AudioEncoder, samples: ?[*]const i16, frames: u32) i32 {
    const own = _encode.encoderOf(encoder);
    if (own.ending) return 0;
    const given = samples orelse {
        own.ending = true;
        return 0;
    };
    const info = &own.coder.info;
    const room = info.frame_size - own.filled;
    const channels: usize = info.channels;
    const at = own.filled * channels;
    if (own.resampler) |resampler| {
        // Converted to the module's rate as far as the packet has room.
        if (room == 0) return 0;
        var taken: u32 = @min(frames, 0x7FFF_FFFF);
        const made = interface(base).Resample(resampler, @ptrCast(given), &taken, @ptrCast(own.chunk + at), room);
        own.filled += made;
        own.taken += made;
        return @intCast(taken);
    }
    const taken = @min(room, frames, 0x7FFF_FFFF);
    @memcpy(own.chunk[at .. at + taken * channels], given[0 .. taken * channels]);
    own.filled += taken;
    own.taken += taken;
    return @intCast(taken);
}
