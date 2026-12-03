// SPDX-License-Identifier: MPL-2.0
//! ScreenToBoard: a screen moved to another monitor.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const lock = _screen.lock;
const unlock = _screen.unlock;
const _move = @import("_move.zig");

/// Moves a screen to another monitor.
///
/// SYNOPSIS:
/// ```zig
/// fn ScreenToBoard(ib: *IntuitionBase, screen: *Screen, board: *rtg.RtgBoard) bool
/// ```
///
/// SINCE: 1.116. LVO -564.
///
/// INPUTS:
/// - `screen` - the screen.
/// - `board` - the board whose display it goes to: one rtg.library lists
///   (`NextBoard`, `FindBoard`).
///
/// RESULT:
/// True once the screen is on the board's display, also for a screen
/// that is there already. False, with the screen where it was, for a
/// board that is not listed or has gone, a board that shows nothing and
/// has no monitor to light, a display in another pixel format than the
/// screen's, a board with no room or no memory for it, while a menu is
/// up, while the pointer holds something of the screen's - a window of
/// it being dragged or sized, a border gadget pressed, its bar - and for
/// the plain screen intuition keeps on a monitor that has no other.
///
/// BEHAVIOR:
/// The screen is made again at the size of the screens on that display -
/// as a screen opening there would be: one mode a board - and comes up in
/// front there, its top at the display's top. A board with no screen on
/// it shows what it showed, or is lit as for a screen opening there.
///
/// Everything on it comes along: its windows and what they show, its bar,
/// its ground. The RastPort `SA_RastPort` answers stays the screen's and
/// draws on the new display, as each window's RastPort does. Its windows
/// are laid out for the new size: an edge of a window on the screen's
/// edge stays on it - the top edge counting as on it down to the bar's
/// bottom - so a backdrop spans the new screen and a window along the
/// bottom stays at the bottom; a window on neither edge of a side keeps
/// its middle where it was, as the new size is to the old. Each is then
/// kept on the screen and within its limits, and its program told as for
/// any size or move (`IDCMP_NEWSIZE`, `IDCMP_CHANGEWINDOW`). A largest
/// size that was the old screen's is the new screen's, and a window
/// spanning a side may be as small as the new span there, whatever its
/// smallest size was.
///
/// The display it left shows the screen behind it there, or - none left
/// - goes black and is off the desk, and is shown a plain screen of
/// intuition's own while other monitors show screens. A monitor that
/// showed only such a screen keeps it behind the one that came.
///
/// A buffer made with `SB_SCREEN_BITMAP` stands for the screen's own
/// wherever it is: `ChangeScreenBuffer` shows the new one through it.
///
/// CONTEXT:
/// - Waits: for the screen list's semaphore, for the screen's layers, and
///   for the displays to take their new pictures up.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands. A buffer the screen drew in on its old display
/// is given back where it was the screen's own.
///
/// NOTES:
/// - A screen keeps its pixel format - the pens of every RastPort on it
///   are in it - so it goes only to a display in that format.
/// - A program that shows buffers of its own (`AllocScreenBuffer`) makes
///   them again after its screen moved: one of the old size is not shown
///   (`ChangeScreenBuffer` answers false), and the screen's own buffer is
///   shown meanwhile. `GetScreenAttrs` answers the new size, board and
///   mode.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenScreenTagList`, `GetScreenAttrs`, `ChangeWindowBox`,
/// rtg.library's `NextBoard`, `FindBoard`
///
/// EXAMPLES:
/// ```zig
/// // The screen to the monitor on the second display connector.
/// const board = rb.FindBoard("amd.1") orelse return;
/// if (!ib.ScreenToBoard(screen, board)) return; // another format, or no room
/// ```
pub fn ScreenToBoard(ib: *IntuitionBase, screen: *Screen, board: *rtg.RtgBoard) bool {
    lock(ib);
    defer unlock(ib);
    if (@import("../input/menus.zig").busy(ib) or @import("../input/_input.zig").holding(ib, screen)) return false;
    // Only a board on the library's walk: one that has gone is off it.
    const rb = ib.rtg_base orelse return false;
    var each = rb.NextBoard(null);
    while (each) |listed| : (each = rb.NextBoard(listed)) {
        if (listed == board) return _move.move(ib, screen, board);
    }
    return false;
}
