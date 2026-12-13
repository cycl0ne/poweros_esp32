// SPDX-License-Identifier: MPL-2.0
//! ShowVideoFrame: a picture handed to a video layer.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const err = rtg.errors;
const privateOf = @import("../board/_board.zig").privateOf;
const video = @import("_video.zig");
const captures = @import("../capture/_capture.zig");

/// Shows a picture in YUV on a video layer, scaled into its place.
///
/// SYNOPSIS:
/// ```zig
/// fn ShowVideoFrame(rb: *RtgBase, layer: *rtg.RtgVideoLayer, picture: ?*const rtg.RtgYuv, src: ?*const rtg.RtgRect) i32
/// ```
///
/// SINCE: 1.10. LVO -188.
///
/// INPUTS:
/// - `layer` - the layer.
/// - `picture` - the planes, as a decoder lends them (`RtgYuv`), or null
///   to show nothing.
/// - `src` - the part of the picture shown, which is how its size is
///   known: the whole of a frame is (0, 0) by its width and height.
///   Needed with a picture; not read without one.
///
/// RESULT:
/// `RTGERR_OK`; `RTGERR_BAD_ARG` for a picture without a part, an empty
/// part, or one the layer cannot read - its planes where the controller
/// does not reach, rows it cannot step, more than `max_width` by
/// `max_height` - or scale into its place (`max_up`, `max_down`), or not
/// as well as what the display reads already: with no plane of its free,
/// or no clock to spare for it.
///
/// BEHAVIOR:
/// The picture is shown from the next frame on, its part scaled into the
/// layer's place (`MoveVideoLayer`), its colours as the picture's
/// `matrix`, `transfer`, `primaries` and `range` say.
/// The call returns once the controller has taken it: the picture shown
/// before is no longer read, and may be given back. This one is read
/// until the next is shown, or the layer is closed, so it stays lent
/// until then - by the controller, and by a capture of the display
/// (`ReadDisplayCapture`), which lays it where the layer is seen. The
/// `RtgYuv` itself is copied: only its planes are lent.
///
/// A picture the layer cannot take shows nothing, and is put down
/// through graphics instead (`ScaleYUVPixelArray`).
///
/// CONTEXT:
/// - Waits: for the next frame, and for a capture's read that lays the
///   picture before.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The planes stay the caller's; the layer reads them until the next
/// picture is shown.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MoveVideoLayer`, `OpenVideoLayer`, `OpenDisplayCapture`
///
/// EXAMPLES:
/// ```zig
/// const all = rtg.RtgRect{ .width = @intCast(frame.width), .height = @intCast(frame.height) };
/// if (rb.ShowVideoFrame(layer, &frame.picture, &all) == rtg.errors.RTGERR_OK) {
///     if (shown) |*old| vcb.ReleaseVideoFrame(film, old);
///     shown = frame;
/// }
/// ```
pub fn ShowVideoFrame(rb: *RtgBase, layer: *rtg.RtgVideoLayer, picture: ?*const rtg.RtgYuv, src: ?*const rtg.RtgRect) i32 {
    const board = layer.board;
    if (picture != null) {
        const part = src orelse return err.RTGERR_BAD_ARG;
        if (part.x < 0 or part.y < 0 or part.width <= 0 or part.height <= 0) return err.RTGERR_BAD_ARG;
        // Added wide: a part near the end of the numbers is refused, not
        // wrapped round to one that fits.
        if (@as(i64, part.x) + part.width > layer.max_width or @as(i64, part.y) + part.height > layer.max_height) return err.RTGERR_BAD_ARG;
    }
    const code = board.ops.?.video.?.show(board, layer, picture, if (picture != null) src else null);
    // What the layer shows now, kept for the captures: once a read that
    // lays the picture before has ended, which is before the caller may
    // give that one back.
    const sys = rb.sys_base;
    const private = privateOf(board);
    const kept = video.of(layer);
    sys.ObtainSemaphore(&private.kept_lock);
    const was = video.seen(kept);
    if (code == err.RTGERR_OK and picture != null) {
        kept.picture = picture.?.*;
        kept.src = src.?.*;
        kept.showing = true;
        kept.refused = false;
    } else {
        kept.showing = false;
    }
    const is = video.seen(kept);
    sys.ReleaseSemaphore(&private.kept_lock);
    captures.videoChanged(rb, board, was, is);
    return code;
}
