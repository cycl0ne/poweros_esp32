// SPDX-License-Identifier: MPL-2.0
//! ReceiveVideoPacket: an encoder's next packet.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Hands out an encoder's next packet.
///
/// SYNOPSIS:
/// ```zig
/// fn ReceiveVideoPacket(vb: *VideoBase, encoder: *VideoEncoder,
///     packet: *VideoEncPacket) u32
/// ```
///
/// SINCE: 1.14. LVO -52.
///
/// INPUTS:
/// - `encoder` - the encoder.
/// - `packet` - filled in.
///
/// RESULT:
/// VDERR_OK, and `packet` holds the next picture's packet in the order
/// the pictures were fed (see VideoEncPacket), lent until
/// ReleaseVideoPacket. Otherwise `packet` is left as it was, and:
/// VDERR_NEED_DATA when the chip is still at the next picture and more
/// pictures can be fed meanwhile, or every picture fed has come out;
/// VDERR_FULL when every packet the encoder keeps is lent - one is to be
/// released first; VDERR_CORRUPT when the chip did not finish the
/// picture in time, or wrote no bytes or more than its buffer holds, or
/// the VideoCore's firmware reported an error - the stream stops there;
/// VDERR_NO_ENGINE once the chip stopped answering;
/// VDERR_NO_MEMORY where a packet with its parameter sets in front has
/// no memory.
///
/// BEHAVIOR:
/// The next picture's packet is made once the chip has finished it: the
/// units fed with the picture, then the bytes the chip wrote, as many as
/// its feedback says, copied into a buffer of the system's memory. While
/// the chip is at it, the call waits only where nothing more can be fed
/// - every place for a picture taken - or after FlushVideoEncoder;
/// otherwise it answers VDERR_NEED_DATA, so that a caller who feeds and
/// receives in turn keeps the chip busy with the next picture while it
/// writes out the last.
///
/// The VideoCore's firmware writes the stream's parameter sets itself,
/// before each key picture: they come in that picture's packet, in front
/// of its units, as the units a picture is fed with do on a chip whose
/// headers the caller writes - `coded` counts the picture's own bytes.
/// Its packets are taken from the firmware as they come; the call waits
/// only after FlushVideoEncoder.
///
/// CONTEXT:
/// - Waits: yes, for the chip, a second at the most; on the VideoCore's
///   firmware after FlushVideoEncoder alone, 3 seconds a packet.
/// - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: a Task will do.
///
/// OWNERSHIP:
/// The packet's bytes are the encoder's, lent: readable until
/// ReleaseVideoPacket or CloseVideoEncoder.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FeedVideoEncoder`, `ReleaseVideoPacket`, `FlushVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// var packet: video.VideoEncPacket = .{};
/// while (vb.ReceiveVideoPacket(enc, &packet) == video.VDERR_OK) {
///     _ = dl.Write(file, packet.data.?, packet.length);
///     vb.ReleaseVideoPacket(enc, &packet);
/// }
/// ```
pub fn ReceiveVideoPacket(vb: *VideoBase, encoder: *types.VideoEncoder, packet: *types.VideoEncPacket) u32 {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    return Backend.receive(encoding.of(encoder), packet);
}
