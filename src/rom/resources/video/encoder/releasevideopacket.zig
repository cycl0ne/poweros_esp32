// SPDX-License-Identifier: MPL-2.0
//! ReleaseVideoPacket: a packet given back to its encoder.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Gives a packet back to the encoder that handed it out.
///
/// SYNOPSIS:
/// ```zig
/// fn ReleaseVideoPacket(vb: *VideoBase, encoder: *VideoEncoder,
///     packet: *VideoEncPacket) void
/// ```
///
/// SINCE: 1.14. LVO -56.
///
/// INPUTS:
/// - `encoder` - the encoder.
/// - `packet` - a packet ReceiveVideoPacket filled in.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The packet's buffer is the encoder's again, for a packet to come; its
/// `data` is cleared. A packet already released, or one this encoder did
/// not hand out, is passed by.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no.
/// - Locks: the resource's. - Process: a Task will do.
///
/// OWNERSHIP:
/// The packet's bytes are not to be read once the call returns.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReceiveVideoPacket`
///
/// EXAMPLES:
/// ```zig
/// if (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
///     write(&packet);
///     vb.ReleaseVideoPacket(enc, &packet);
/// }
/// ```
pub fn ReleaseVideoPacket(vb: *VideoBase, encoder: *types.VideoEncoder, packet: *types.VideoEncPacket) void {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    Backend.release(encoding.of(encoder), packet);
}
