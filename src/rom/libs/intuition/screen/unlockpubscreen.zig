// SPDX-License-Identifier: MPL-2.0
//! UnlockPubScreen: unlocks a public screen.

const sdk = @import("sdk");
const intuition = sdk.intuition;
const sc = intuition.screens;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const findPublic = _screen.findPublic;
const leave = _screen.leave;
const pubLock = _screen.pubLock;
const pubUnlock = _screen.pubUnlock;

/// Unlocks a public screen.
///
/// SYNOPSIS:
/// ```zig
/// fn UnlockPubScreen(ib: *IntuitionBase, name: ?[*:0]const u8,
///     screen: ?*Screen) void
/// ```
///
/// SINCE: 0.4. LVO -128.
///
/// INPUTS:
/// - `name` - the screen's name, used when `screen` is null; null names
///   the default public screen.
/// - `screen` - the screen LockPubScreen answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// One lock fewer. A screen with none can close, and its owner is sent
/// `SA_PubSig` if it asked for it.
///
/// CONTEXT:
/// - Waits: for the public screens' semaphore, not the screen list's.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The caller may not use the screen after this unless it holds another
/// lock or opened it.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LockPubScreen`
///
/// EXAMPLES:
/// ```zig
/// ib.UnlockPubScreen(null, screen);
/// ```
pub fn UnlockPubScreen(ib: *IntuitionBase, name: ?[*:0]const u8, screen: ?*Screen) void {
    pubLock(ib);
    defer pubUnlock(ib);
    const s = if (screen) |given| given else if (name) |wanted| (findPublic(ib, wanted) orelse return) else (ib.default_pub orelse findPublic(ib, sc.WBENCHNAME) orelse return);
    leave(ib, s);
}
