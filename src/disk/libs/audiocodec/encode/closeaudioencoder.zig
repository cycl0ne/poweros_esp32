// SPDX-License-Identifier: MIT
//! CloseAudioEncoder: an encoder given back.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _encode = @import("_encode.zig");

/// Closes an encoder.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseAudioEncoder(base: *AudioCodecBase, encoder: ?*ac.AudioEncoder) void
/// ```
///
/// SINCE: 1.18. LVO -56.
///
/// INPUTS:
/// - `encoder`: what OpenAudioEncoder made, or null.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// What the module made is given back, the module closed and the encoder
/// freed - whether the end was handed in or not: samples not yet coded
/// are dropped.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a task will do: the one that has the encoder.
///
/// OWNERSHIP:
/// The encoder is gone after the call, and with it the last packet's
/// bytes and the config `GetAudioEncoderInfo` pointed to.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenAudioEncoder`
///
/// EXAMPLES:
/// ```zig
/// acb.CloseAudioEncoder(encoder);
/// ```
pub fn CloseAudioEncoder(_: *AudioCodecBase, encoder: ?*ac.AudioEncoder) void {
    const public = encoder orelse return;
    _encode.destroy(_encode.encoderOf(public));
}
