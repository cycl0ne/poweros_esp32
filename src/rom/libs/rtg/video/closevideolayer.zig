// SPDX-License-Identifier: MPL-2.0
//! CloseVideoLayer: a video layer given back.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const privateOf = @import("../board/_board.zig").privateOf;
const video = @import("_video.zig");
const captures = @import("../capture/_capture.zig");

/// Gives a video layer back to its board.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseVideoLayer(rb: *RtgBase, layer: ?*rtg.RtgVideoLayer) void
/// ```
///
/// SINCE: 1.10. LVO -184.
///
/// INPUTS:
/// - `layer` - what `OpenVideoLayer` answered, or null, which does
///   nothing.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// Nothing is shown on the layer from the next frame, and the board's
/// picture is seen whole again - its key colour as a colour. When this
/// returns neither the controller nor a capture of the display reads the
/// last picture shown, which may then be given back to whoever lent it.
///
/// CONTEXT:
/// - Waits: for the next frame, and for a capture's read that lays the
///   picture (`ReadDisplayCapture`).
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The layer is freed and must not be used again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoLayer`
///
/// EXAMPLES:
/// ```zig
/// rb.CloseVideoLayer(layer);
/// vcb.ReleaseVideoFrame(film, &shown);
/// ```
pub fn CloseVideoLayer(rb: *RtgBase, layer: ?*rtg.RtgVideoLayer) void {
    const gone = layer orelse return;
    const board = gone.board;
    const sys = rb.sys_base;
    const private = privateOf(board);
    const kept = video.of(gone);
    // Off the board's list first, once no capture's read lays it.
    sys.ObtainSemaphore(&private.kept_lock);
    const was = video.seen(kept);
    sys.Remove(&kept.node);
    sys.ReleaseSemaphore(&private.kept_lock);
    captures.videoChanged(rb, board, was, null);
    board.ops.?.video.?.close(board, gone);
    _ = @atomicRmw(u32, &private.video_layers, .Sub, 1, .monotonic);
    sys.FreeVec(kept);
}
