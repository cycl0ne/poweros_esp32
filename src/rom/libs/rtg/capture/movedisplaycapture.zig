// SPDX-License-Identifier: MPL-2.0
//! MoveDisplayCapture: the part of the display a capture reads, or where
//! the buffer it reads is seen.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const err = rtg.errors;
const RtgBase = @import("../rtg.zig").RtgBase;
const boards = @import("../board/_board.zig");
const composer = @import("../compose/_compose.zig");
const captures = @import("_capture.zig");

/// Moves a capture: the part of the display it reads, or where the
/// buffer it reads is seen.
///
/// SYNOPSIS:
/// ```zig
/// fn MoveDisplayCapture(rb: *RtgBase, capture: *rtg.RtgCapture, left: i32, top: i32) i32
/// ```
///
/// SINCE: 1.55. LVO -256.
///
/// INPUTS:
/// - `capture` - the capture.
/// - `left`, `top` - in the display's coordinates: for a capture of the
///   display, where the top left of the part it reads is; for one of a
///   buffer, where the buffer's top left is seen - a window's place on
///   the display, its screen's top edge added.
///
/// RESULT:
/// `RTGERR_OK`; `RTGERR_BOUNDS` for a capture of the display whose part
/// would not be wholly inside it, which is not moved; `RTGERR_NO_MODE`
/// for one of a display in no mode.
///
/// BEHAVIOR:
/// The capture's `left` and `top` say the place. A capture of the
/// display reads the same size of the display from there on, and its
/// next read has all of it. A capture of a buffer lays the pointer and
/// each video layer's film over the buffer where they are seen with the
/// buffer there; its next read has all of it where the place changed. A
/// window that moves and records itself says so with each move.
///
/// CONTEXT:
/// - Waits: for the board's compose lock, while another task hands on,
///   moves the pointer or shows.
/// - Interrupts: no.
/// - Locks: takes the board's compose lock, and its capture lock, a
///   spinlock, for a moment. No spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenDisplayCapture`, `ReadDisplayCapture`
///
/// EXAMPLES:
/// ```zig
/// // The window's buffer is seen where the window is now.
/// _ = rb.MoveDisplayCapture(capture, window.left_edge, screen.top_edge + window.top_edge);
/// ```
pub fn MoveDisplayCapture(rb: *RtgBase, capture: *rtg.RtgCapture, left: i32, top: i32) i32 {
    const sys = rb.sys_base;
    const kept = captures.of(capture);
    const board = capture.board;
    const private = boards.privateOf(board);
    composer.obtain(rb, board);
    defer composer.release(rb, board);
    if (kept.kind == .display) {
        if (private.mode == null) return err.RTGERR_NO_MODE;
        const state = composer.stateOf(board);
        if (left < 0 or top < 0) return err.RTGERR_BOUNDS;
        if (@as(i64, left) + capture.width > state.width or @as(i64, top) + capture.height > state.height) return err.RTGERR_BOUNDS;
    }
    sys.AcquireLock(&private.capture_lock);
    defer sys.ReleaseLock(&private.capture_lock);
    if (capture.left == left and capture.top == top and kept.kind == .buffer) return err.RTGERR_OK;
    capture.left = left;
    capture.top = top;
    kept.damage.add(captures.wholeOf(capture));
    return err.RTGERR_OK;
}
