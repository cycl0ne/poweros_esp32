// SPDX-License-Identifier: MPL-2.0
//! CloseVideoEncoder: an encoder ended, its memory given back.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Closes an encoder.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseVideoEncoder(vb: *VideoBase, encoder: ?*VideoEncoder) void
/// ```
///
/// SINCE: 1.14. LVO -44.
///
/// INPUTS:
/// - `encoder` - the encoder, or null.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The chip finishes the pictures it was given, whose packets are
/// dropped, and the session is ended on it; then the encoder's memory
/// is given back - its packets too, those handed out and not released
/// among them. A chip that does not finish, or does not answer the
/// session's end, keeps the memory it was given, since it may still
/// write it. A null encoder does nothing.
///
/// CONTEXT:
/// - Waits: yes, for the chip. - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: a Task will do.
///
/// OWNERSHIP:
/// Every packet of the encoder is gone with it: none is to be read once
/// the call returns.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoEncoder`, `FlushVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// vb.FlushVideoEncoder(enc);
/// while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
///     write(&packet);
///     vb.ReleaseVideoPacket(enc, &packet);
/// }
/// vb.CloseVideoEncoder(enc);
/// ```
pub fn CloseVideoEncoder(vb: *VideoBase, encoder: ?*types.VideoEncoder) void {
    const handle = encoder orelse return;
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    Backend.close(encoding.of(handle));
}
