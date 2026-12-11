// SPDX-License-Identifier: MPL-2.0
//! ReleaseVideoFrame: a frame handed back to its decoder.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const Decoder = @import("_decoder.zig").Decoder;
const Session = @import("../video_init.zig").Session;
const engine = @import("../video_init.zig").engine;
const sessions = @import("../video_init.zig").sessions;

/// Gives a frame DecodeVideoFrame handed out back to the decoder.
///
/// SYNOPSIS:
/// ```zig
/// fn ReleaseVideoFrame(vb: *VideoBase, decoder: *VideoDecoder,
///     frame: *VideoDecFrame) void
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `decoder` - the decoder it came from.
/// - `frame` - as DecodeVideoFrame filled it in.
///
/// RESULT:
/// Nothing. `frame` is all zero afterwards.
///
/// BEHAVIOR:
/// The chip may decode into the frame's buffer again. A frame not handed
/// out - all zero - or given back already is left alone.
///
/// CONTEXT:
/// - Waits: yes, for the chip to take the command. - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: a Task will do.
///
/// OWNERSHIP:
/// The planes are the decoder's again: nothing may read them afterwards.
///
/// NOTES:
/// Frames may be given back in any order.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DecodeVideoFrame`
///
/// EXAMPLES:
/// ```zig
/// defer vb.ReleaseVideoFrame(decoder, &frame);
/// ```
pub fn ReleaseVideoFrame(vb: *VideoBase, decoder: *types.VideoDecoder, frame: *types.VideoDecFrame) void {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    if (comptime sessions) return Session.of(decoder).release(frame);
    Decoder.of(decoder).release(frame);
}
