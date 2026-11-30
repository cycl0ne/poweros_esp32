// SPDX-License-Identifier: MPL-2.0
//! RemBoardPart: a part AddBoardPart added, taken away.

const sdk = @import("sdk");
const BoardPart = sdk.expansion.BoardPart;
const ExpansionBase = @import("../expansion_base.zig").ExpansionBase;
const _part = @import("_part.zig");

/// A part AddBoardPart added, taken away.
///
/// SYNOPSIS:
/// ```zig
/// fn RemBoardPart(eb: *ExpansionBase, part: ?*const BoardPart) bool
/// ```
///
/// SINCE: 1.7. LVO -76.
///
/// INPUTS:
/// - `part` - the part, as AddBoardPart answered it; null does nothing.
///
/// RESULT:
/// True where it was taken away; false for a part the board has, one
/// taken away already, and anything AddBoardPart did not answer.
///
/// BEHAVIOR:
/// FindBoardPart answers the part no more, and a search that goes on
/// from it goes on from where it was. The part itself stays as it was,
/// its tags with it: a driver still holding it reads the facts it read
/// before. Its unit is free for the next part of its kind. Every request
/// AddPartNotify made for its kind, or for every kind, is signalled.
///
/// CONTEXT:
/// - Waits: for the library's lock on the parts added, which is held
///   only while one is added or taken away.
/// - Interrupts: no.
/// - Locks: none held on return.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The part stays the library's and its tag list the caller's, both for
/// as long as the machine runs (AddBoardPart): a caller whose part comes
/// back hands the same list to AddBoardPart again.
///
/// NOTES:
/// The board's own parts are there for as long as the machine runs. A
/// driver of a part that can go away asks to be told (AddPartNotify) and
/// looks for its part again when it is: one that is gone is not found.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `AddBoardPart`, `AddPartNotify`
///
/// EXAMPLES:
/// ```zig
/// if (eb.RemBoardPart(bridge.part)) bridge.part = null;
/// ```
pub fn RemBoardPart(eb: *ExpansionBase, part: ?*const BoardPart) bool {
    const sys = eb.sys_base;
    const given = part orelse return false;
    sys.ObtainSemaphore(&eb.added_lock);
    defer sys.ReleaseSemaphore(&eb.added_lock);
    const entry = _part.entryOf(eb, given) orelse return false;
    if (_part.isGone(entry)) return false;
    @atomicStore(u32, &entry.gone, 1, .release);
    _part.changed(eb, entry.part.kind);
    return true;
}
