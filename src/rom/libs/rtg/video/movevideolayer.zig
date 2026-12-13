// SPDX-License-Identifier: MPL-2.0
//! MoveVideoLayer: a video layer's place on the display.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const err = rtg.errors;
const privateOf = @import("../board/_board.zig").privateOf;
const video = @import("_video.zig");
const captures = @import("../capture/_capture.zig");

/// Puts a video layer somewhere on the display, or hides it.
///
/// SYNOPSIS:
/// ```zig
/// fn MoveVideoLayer(rb: *RtgBase, layer: *rtg.RtgVideoLayer, place: *const rtg.RtgRect) i32
/// ```
///
/// SINCE: 1.10. LVO -192.
///
/// INPUTS:
/// - `layer` - the layer.
/// - `place` - where its picture is shown, scaled to fill it, in the
///   display's coordinates. It may lie partly off the display. An empty
///   one hides the layer.
///
/// RESULT:
/// `RTGERR_OK`; `RTGERR_BAD_ARG` when the picture shown cannot be scaled
/// into the place (`max_up`, `max_down`), which hides the layer until a
/// place or a picture it can show.
///
/// BEHAVIOR:
/// The place is taken from the next frame. The picture shown stays, and
/// is shown in the new place: a window dragged with a paused film in it
/// takes the film along. Under the board's picture, the layer is seen
/// only where the picture has its key colour, so its place is normally
/// the place a program filled with that colour.
///
/// A screen's coordinates are the display's from its top edge down: a
/// window's place on the display is its place on its screen, its screen's
/// top edge (`SA_Top`) added.
///
/// CONTEXT:
/// - Waits: if the driver does, and for a capture's read that lays the
///   picture (`ReadDisplayCapture`).
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ShowVideoFrame`, `OpenVideoLayer`
///
/// EXAMPLES:
/// ```zig
/// const place = rtg.RtgRect{ .x = left + box.min_x, .y = top + box.min_y, .width = box.width(), .height = box.height() };
/// _ = rb.MoveVideoLayer(layer, &place);
/// ```
pub fn MoveVideoLayer(rb: *RtgBase, layer: *rtg.RtgVideoLayer, place: *const rtg.RtgRect) i32 {
    const board = layer.board;
    const code = board.ops.?.video.?.move(board, layer, place);
    // Where the layer is now, kept for the captures; a place the picture
    // cannot be scaled into hides it.
    const sys = rb.sys_base;
    const private = privateOf(board);
    const kept = video.of(layer);
    sys.ObtainSemaphore(&private.kept_lock);
    const was = video.seen(kept);
    kept.place = place.*;
    kept.refused = code != err.RTGERR_OK;
    const is = video.seen(kept);
    sys.ReleaseSemaphore(&private.kept_lock);
    captures.videoChanged(rb, board, was, is);
    return code;
}
