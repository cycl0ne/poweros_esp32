// SPDX-License-Identifier: MPL-2.0
//! LockPubScreen: locks a public screen, opening the default one if needed.

const sdk = @import("sdk");
const utility = sdk.utility;
const intuition = sdk.intuition;
const sc = intuition.screens;
const TagItem = utility.TagItem;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const findVisitable = _screen.findVisitable;
const visit = _screen.visit;
const lock = _screen.lock;
const unlock = _screen.unlock;
const pubLock = _screen.pubLock;
const pubUnlock = _screen.pubUnlock;

/// Locks a public screen, opening the default one if needed.
///
/// SYNOPSIS:
/// ```zig
/// fn LockPubScreen(ib: *IntuitionBase, name: ?[*:0]const u8) ?*Screen
/// ```
///
/// SINCE: 0.4. LVO -124.
///
/// INPUTS:
/// - `name` - the public screen's name, in any case, or null for the
///   default public screen: the one `SetDefaultPubScreen` chose, or else
///   `WBENCHNAME`.
///
/// RESULT:
/// The screen, locked, or null: no public screen of that name, or it is
/// private, or - for null - the Workbench screen could not be opened (no
/// display, or the display already shows another screen).
///
/// BEHAVIOR:
/// The screen cannot close until each lock has its `UnlockPubScreen`. Null
/// opens the Workbench screen the first time, public at once; a name opens
/// nothing. A screen its owner has not yet opened to visitors with
/// `PubScreenStatus` is not found.
///
/// CONTEXT:
/// - Waits: for the public screens' semaphore - not the screen list's,
///   which is held while a gadget's class runs: a task a class may be
///   waiting for, such as one laying out a datatype's object, can call it.
///   Only to open the Workbench screen does it wait for the screen list's.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The screen stays its owner's. The Workbench screen opened here belongs
/// to nobody in particular and stays open when the last lock goes.
///
/// NOTES:
/// - This is how a program finds a screen to open its window on.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `UnlockPubScreen`, `OpenScreenTagList`
///
/// EXAMPLES:
/// ```zig
/// const screen = ib.LockPubScreen(null) orelse return;
/// defer ib.UnlockPubScreen(null, screen);
/// ```
pub fn LockPubScreen(ib: *IntuitionBase, name: ?[*:0]const u8) ?*Screen {
    {
        pubLock(ib);
        defer pubUnlock(ib);
        if (found(ib, name)) |s| {
            visit(s);
            return s;
        }
        if (name != null) return null;
    }
    // No Workbench screen: opened with the screen list held - taken
    // before the public screens -, so that no other screen opens or
    // closes meanwhile; looked for again first, as another task may have
    // opened it since.
    lock(ib);
    defer unlock(ib);
    {
        pubLock(ib);
        defer pubUnlock(ib);
        if (found(ib, null)) |s| {
            visit(s);
            return s;
        }
    }
    // Only the Workbench screen is opened on demand; any other is a screen
    // its owner opens. It is public from the start: it belongs to nobody
    // who would open it later.
    const open = [_]TagItem{
        .{ .tag = sc.SA_PubName, .data = @intFromPtr(sc.WBENCHNAME) },
        .{ .tag = sc.SA_Title, .data = @intFromPtr(sdk.release.NAME ++ " Screen") },
        .{},
    };
    const opened = ib.iface().OpenScreenTagList(&open) orelse return null;
    const wb: *Screen = @ptrCast(@alignCast(opened));
    pubLock(ib);
    defer pubUnlock(ib);
    wb.pub_node.flags &= ~sc.PSNF_PRIVATE;
    visit(wb);
    return wb;
}

/// The public screen `name` names, open to visitors, or for null the
/// default one or else the Workbench screen; with the public screens held.
fn found(ib: *IntuitionBase, name: ?[*:0]const u8) ?*Screen {
    if (name) |wanted| return findVisitable(ib, wanted);
    if (ib.default_pub) |default| return default;
    return findVisitable(ib, sc.WBENCHNAME);
}
