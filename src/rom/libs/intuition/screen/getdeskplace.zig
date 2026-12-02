// SPDX-License-Identifier: MPL-2.0
//! GetDeskPlace: where a display stands on the desk.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const sc = sdk.intuition.screens;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _desk = @import("_desk.zig");

/// Where a board's display stands on the desk.
///
/// SYNOPSIS:
/// ```zig
/// fn GetDeskPlace(ib: *IntuitionBase, board: *rtg.RtgBoard, place: *sc.DeskPlace) bool
/// ```
///
/// SINCE: 1.119. LVO -568.
///
/// INPUTS:
/// - `board` - the board, one rtg.library lists.
/// - `place` - filled in: the display's top left on the desk, in
///   pixels, and its size.
///
/// RESULT:
/// True, `place` filled in. False, `place` as it was, while the board's
/// display is not on the desk: no screen is on it, it has no monitor
/// while another display has one, or the board has gone.
///
/// BEHAVIOR:
/// The desk is where the displays stand for the pointer, which goes from
/// one to the next where their edges meet. Each stands where its board's
/// settings line places it (rtg.library's `RTGSET_PLACE`, as `C:Rtg
/// <board> SET PLACE=x,y` writes it). Where the line names no place,
/// the first display in the order rtg.library lists their boards - the
/// main one - stands at 0,0, and each other one right of the display that
/// ends furthest right, in that order, its top in line with that one's.
/// Its size is its board's mode. The answer
/// is the desk as it was last laid: it is laid again as screens open,
/// close and move, and as the boards change.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `place` stays the caller's.
///
/// NOTES:
/// - Once a screen is up every monitor shows one - a plain screen of
///   intuition's own where no program's is - so every board with a
///   monitor is on the desk then.
/// - The desk holds six displays; a seventh is on no place of it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ScreenToBoard`, `FrontScreen`, rtg.library's `NextBoard`,
/// `GetBoardSettings`
///
/// EXAMPLES:
/// ```zig
/// var place: sc.DeskPlace = .{};
/// if (ib.GetDeskPlace(board, &place)) {
///     // The display's right edge on the desk: place.left + place.width.
/// }
/// ```
pub fn GetDeskPlace(ib: *IntuitionBase, board: *rtg.RtgBoard, place: *sc.DeskPlace) bool {
    var desk: _desk.Desk = .{};
    _desk.copy(ib, &desk);
    const index = _desk.placeOf(&desk, board) orelse return false;
    const at = desk.places[index];
    place.* = .{ .left = at.left, .top = at.top, .width = at.width, .height = at.height };
    return true;
}
