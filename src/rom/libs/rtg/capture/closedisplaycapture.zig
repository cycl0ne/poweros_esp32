// SPDX-License-Identifier: MPL-2.0
//! CloseDisplayCapture: a capture given back.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const RtgBase = @import("../rtg.zig").RtgBase;
const boards = @import("../board/_board.zig");
const captures = @import("_capture.zig");

/// Gives a capture back.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseDisplayCapture(rb: *RtgBase, capture: ?*rtg.RtgCapture) void
/// ```
///
/// SINCE: 1.55. LVO -260.
///
/// INPUTS:
/// - `capture` - what `OpenDisplayCapture` answered, or null, which does
///   nothing.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The capture keeps nothing from now on, and what it held is freed. The
/// board's other captures go on as they were; once none is open the
/// board is not slowed by them.
///
/// CONTEXT:
/// - Waits: for a read of the board's captures that has begun.
/// - Interrupts: no.
/// - Locks: takes the board's capture lock, a spinlock, for a moment. No
///   spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The capture is freed and must not be used again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenDisplayCapture`
///
/// EXAMPLES:
/// ```zig
/// rb.CloseDisplayCapture(capture);
/// ```
pub fn CloseDisplayCapture(rb: *RtgBase, capture: ?*rtg.RtgCapture) void {
    const gone = capture orelse return;
    const sys = rb.sys_base;
    const kept = captures.of(gone);
    const private = boards.privateOf(gone.board);
    sys.ObtainSemaphore(&private.kept_lock);
    sys.AcquireLock(&private.capture_lock);
    sys.Remove(&kept.node);
    _ = @atomicRmw(u32, &private.capture_count, .Sub, 1, .release);
    sys.ReleaseLock(&private.capture_lock);
    sys.ReleaseSemaphore(&private.kept_lock);
    if (kept.scratch) |rows| sys.FreeVec(rows);
    sys.FreeVec(kept);
}
