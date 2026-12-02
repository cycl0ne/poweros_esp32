// SPDX-License-Identifier: MPL-2.0
//! Plain screens: a screen of intuition's own on every monitor that has
//! no other.
//!
//! A board rtg.library lists, whose monitor is there (`RTGBF_NO_DISPLAY`
//! clear) but that no screen is on, gets one: no bar, nothing on it, its
//! ground in the screen pens' background. It opens as any first screen
//! on a board does - in the mode the board's settings line names, else
//! the one it is in, else its monitor's - on the picture the board
//! shows, so it takes no buffer of its own. The monitor shows a picture
//! of the system's and stays lit, and its display is a place on the
//! desk: the pointer goes there, and a screen can be moved there.
//!
//! **Only once a screen is up.** A machine with one display has none
//! while a screen of a program's is open, and a machine that has shown
//! no screen yet shows none of these either. Once open, one stays - also
//! when the last screen of the machine closes - behind every other
//! screen of its display (`behind`): a screen that leaves the display or
//! closes shows it at once. A screen that comes, opened or moved there,
//! comes in the board's mode, in a buffer of its own, and is shown in
//! one change. One that asks for another mode (`SA_BoardMode`) is the
//! board's first instead: the plain screen gives way (`giveWay`) and
//! comes back when the display is left without a screen.
//!
//! **Opened by intuition's input task**: `owe` wakes it after a screen
//! closed or left its display, and it opens what is owed (`fill`) - also
//! when it starts, and after the boards changed. So no program waits
//! while one opens, and a plain screen's memory is the system's.
//!
//! **A board that goes** closes its plain screen instead of moving it to
//! the first board (`dropGone`); one a program's window is on - a window
//! may open on any screen - moves as any other screen. A program's
//! `CloseScreen` and `ScreenToBoard` refuse a plain screen; `FrontScreen`
//! answers one where it is all its display shows.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const sc = sdk.intuition.screens;
const TagItem = sdk.utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const Display = _screen.Display;

/// The input task woken to look for monitors with no screen. From any
/// task, never waits. Nothing happens before the input task runs: the
/// host tests call `fill` themselves.
pub fn owe(ib: *IntuitionBase) void {
    const st = &ib.input;
    if (st.started != 1 or st.plain_mask == 0) return;
    ib.sys_base.Signal(&st.task, st.plain_mask);
}

/// A plain screen opened on every board that should have one and has no
/// screen, once some screen is up. A board where one cannot open - no
/// memory, no mode - is looked at again the next time. The pointer is
/// shown again on the display it is on: while that display had no
/// screen it was shown on the first.
///
/// CONTEXT:
/// On the input task. Takes the screens' lock.
pub fn fill(ib: *IntuitionBase) void {
    const rb = ib.rtg_base orelse return;
    const sys = ib.sys_base;
    _screen.lock(ib);
    defer _screen.unlock(ib);
    if (_screen.frontmost(ib) == null) return;
    // What they take is the system's, not the task's that asked.
    sys.BeginSystemMemory();
    defer sys.EndSystemMemory();
    var opened_any = false;
    defer if (opened_any) @import("../input/pointer.zig").update(ib);
    var board = rb.NextBoard(null);
    while (board) |one| : (board = rb.NextBoard(one)) {
        if (one.info.flags & rtg.boards.RTGBF_NO_DISPLAY != 0) continue;
        if (_screen.displayOf(ib, one) != null) continue;
        const tags = [_]TagItem{
            .{ .tag = sc.SA_Board, .data = @intFromPtr(one) },
            .{ .tag = sc.SA_Quiet, .data = 1 },
            .{ .tag = sc.SA_Behind, .data = 1 },
            .{ .tag = sc.SA_Draggable, .data = 0 },
            .{},
        };
        const opened = ib.iface().OpenScreenTagList(&tags) orelse continue;
        const s: *Screen = @ptrCast(@alignCast(opened));
        s.plain = true;
        opened_any = true;
    }
}

/// Every plain screen put behind the other screens of its display: to
/// the back of the list, in the order they stand in. With the screens'
/// lock held; the caller shows the displays.
pub fn behind(ib: *IntuitionBase) void {
    const sys = ib.sys_base;
    // As many as there are now: each one moved goes behind the last.
    var left: usize = 0;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        left += 1;
    }
    node = ib.screen_list.head;
    while (left != 0) : (left -= 1) {
        const n = node orelse return;
        node = n.succ;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (!s.plain) continue;
        sys.Remove(@ptrCast(&s.node));
        sys.AddTail(@ptrCast(&ib.screen_list), @ptrCast(&s.node));
    }
}

/// A display whose only screen is its plain one made free for a screen
/// that is the board's first after all: the plain screen closed, the
/// display gone with it. Answers whether it was. With the screens' lock
/// held.
pub fn giveWay(ib: *IntuitionBase, display: *Display) bool {
    const front = _screen.frontOn(ib, display) orelse return false;
    if (!front.plain) return false;
    front.plain = false;
    if (ib.iface().CloseScreen(@ptrCast(front))) return true;
    front.plain = true;
    return false;
}

/// The plain screens of boards that have gone, closed before the screens
/// of those boards move to the first one. One a program's window is on
/// does not close: it is a screen like any other from then on, and moves
/// with them. With the screens' lock held.
pub fn dropGone(ib: *IntuitionBase) void {
    var node = ib.screen_list.head;
    while (node) |n| {
        if (n.succ == null) break;
        const next = n.succ;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.plain and s.display.board.info.flags & rtg.boards.RTGBF_GONE != 0) {
            s.plain = false;
            _ = ib.iface().CloseScreen(@ptrCast(s));
        }
        node = next;
    }
}
