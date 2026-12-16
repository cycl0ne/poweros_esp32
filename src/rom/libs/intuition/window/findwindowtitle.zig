// SPDX-License-Identifier: MPL-2.0
//! FindWindowTitle: an open window found by its title or a pattern of it.
//!
//! The pattern is made into utility.library's tokens, folded for case, in
//! memory the call takes for it; then every screen is looked through in
//! the screens' order, each one's windows in their depth order, and the
//! first title the tokens match is the answer.

const sdk = @import("sdk");
const exec = sdk.exec;
const layers = sdk.layers;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _window = @import("_window.zig");
const Window = _window.Window;
const Screen = @import("../screen/_screen.zig").Screen;
const lock = _window.lock;
const unlock = _window.unlock;

/// The open window whose title a pattern matches - the frontmost, or the
/// next one behind another, for a walk through all of them.
///
/// SYNOPSIS:
/// ```zig
/// fn FindWindowTitle(ib: *IntuitionBase, after: ?*Window, pattern: [*:0]const u8) ?*Window
/// ```
///
/// SINCE: 1.132. LVO -572.
///
/// INPUTS:
/// - `after` - the window found last, to go on from; null to start at the
///   front.
/// - `pattern` - a title, in UTF-8, or a pattern of utility.library's:
///   `?` one character, `#?` any text, `(a|b)` either, `[a-z]` one of a
///   class, `~x` anything `x` is not, `'x` the character itself; `*` as
///   `#?` while `SetWildStar` makes it a wildcard.
///
/// RESULT:
/// The first window after `after` whose title the pattern matches. Null
/// when none does, when the pattern does not parse - IoErr
/// `ERROR_BAD_TEMPLATE` for a process - or when there was no memory for
/// it.
///
/// BEHAVIOR:
/// The whole title has to match, and case does not count: the title and
/// the pattern are compared by Unicode's simple case folding, as names
/// are. "Shell" finds a window called "shell" but not "Shell 1";
/// "Shell#?" finds both.
///
/// Every screen of every display is looked through, the screens in their
/// order, front to back, and on each its windows front to back as
/// `NextWindow` walks them. The first answer is the frontmost window that
/// matches; given back as `after`, each answer gives the next one, down
/// to null. A window put away (`WA_Hidden`) is found like any other; a
/// window without a title never is.
///
/// CONTEXT:
/// - Waits: yes, for the screens' semaphore, and in `AllocVec`.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Task will do; only a process gets the IoErr.
///
/// OWNERSHIP:
/// The window is its opener's. It stays open only while the caller holds
/// `LockIBase`, which also keeps the order still for a walk: `after` must
/// be a window found under the same hold. Its number (`WA_Number`) finds
/// it again with `FindWindowNumber` once the lock is let go.
///
/// NOTES:
/// - The pattern is parsed at each call. A walk through many windows with
///   one pattern parses it once for each answer, which is little next to
///   the walk.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextWindow`, `FindWindowNumber`, `GetWindowAttrs`, `LockIBase`,
/// utility.library's `ParsePatternNoCase`
///
/// EXAMPLES:
/// ```zig
/// // The number of the frontmost shell window, to keep past the lock.
/// const held = ib.LockIBase(0);
/// defer ib.UnlockIBase(held);
/// const window = ib.FindWindowTitle(null, "Shell#?") orelse return null;
/// var number: usize = 0;
/// ib.GetWindowAttrs(window, &[_]TagItem{ .{ .tag = WA_Number, .data = @intFromPtr(&number) }, .{} });
/// ```
pub fn FindWindowTitle(ib: *IntuitionBase, after: ?*Window, pattern: [*:0]const u8) ?*Window {
    const sys = ib.sys_base;
    const size = sdk.utility.parsedSize(ib.utility_base.Strlen(pattern));
    const memory = sys.AllocVec(size, exec.MEMF_ANY) orelse return null;
    defer sys.FreeVec(memory);
    const tokens: [*]u8 = @ptrCast(memory);
    if (ib.utility_base.ParsePatternNoCase(pattern, tokens, size) < 0) return null;

    lock(ib);
    defer unlock(ib);
    // From `after`'s screen on - there the windows behind `after`, on the
    // screens after it all of theirs - or from the first screen.
    var node: ?*exec.MinNode = if (after) |window| &window.screen.node else ib.screen_list.head;
    var behind = after;
    while (node) |screen_node| : (node = screen_node.succ) {
        if (screen_node.succ == null) break;
        const screen: *Screen = @ptrCast(@alignCast(screen_node));
        if (frontmostMatch(ib, screen, behind, @ptrCast(tokens))) |found| return found;
        behind = null;
    }
    return null;
}

/// The frontmost window of `screen` whose title the tokens match - of the
/// windows behind `after` when it is one of the screen's.
fn frontmostMatch(ib: *IntuitionBase, screen: *Screen, after: ?*Window, tokens: [*:0]const u8) ?*Window {
    // The depth order runs from the screen's ground forward, back to
    // front: the frontmost match is the last one found, and the one
    // behind `after` the last one found before it. A window's other
    // layers - its interior, its requesters - name it again and are
    // passed over.
    var found: ?*Window = null;
    var last: ?*Window = null;
    var at: ?*layers.Layer = screen.ground;
    while (at) |layer| : (at = _window.layerInFront(ib, layer)) {
        const window = _window.windowOfLayer(screen, layer) orelse continue;
        if (window == last) continue;
        last = window;
        if (window == after) return found;
        const title = window.title orelse continue;
        if (ib.utility_base.MatchPatternNoCase(tokens, title)) found = window;
    }
    return found;
}
