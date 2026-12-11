// SPDX-License-Identifier: MPL-2.0
//! FlushVideoEncoder: every picture fed to come out.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Has every picture fed to an encoder come out, for the stream's end.
///
/// SYNOPSIS:
/// ```zig
/// fn FlushVideoEncoder(vb: *VideoBase, encoder: *VideoEncoder) void
/// ```
///
/// SINCE: 1.14. LVO -64.
///
/// INPUTS:
/// - `encoder` - the encoder.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// From here on ReceiveVideoPacket waits for the chip to finish each
/// picture fed, rather than answering VDERR_NEED_DATA while it is at
/// one, until every one has come out - then it answers VDERR_NEED_DATA.
/// On the AMD device's encoder the next FeedVideoEncoder goes on with
/// the stream as before: nothing is dropped, and the stream's references
/// are kept. The VideoCore's firmware is handed the end of the stream:
/// once its last packet was received, the next picture fed starts the
/// stream again - a key picture, with the parameter sets in front.
///
/// CONTEXT:
/// - Waits: no; on the VideoCore's firmware for its answers to what it
///   sent meanwhile. - Interrupts: no.
/// - Locks: the resource's. - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReceiveVideoPacket`, `CloseVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// vb.FlushVideoEncoder(enc);
/// while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
///     write(&packet);
///     vb.ReleaseVideoPacket(enc, &packet);
/// }
/// ```
pub fn FlushVideoEncoder(vb: *VideoBase, encoder: *types.VideoEncoder) void {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    Backend.flush(encoding.of(encoder));
}
