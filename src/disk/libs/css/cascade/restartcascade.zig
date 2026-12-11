// SPDX-License-Identifier: MIT
//! RestartCascade: a cascade's walk begun again, its styles kept.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The walk begun again, the styles the cascade answered kept: for a
/// program that styles some elements of a tree again - those a state
/// reaches (`StateEffects`) - while what it made of the old styles
/// still holds them.
///
/// SYNOPSIS:
/// ```zig
/// fn RestartCascade(cb: *CSSBase, cascade: *css.Cascade) void
/// ```
///
/// SINCE: 1.14. LVO -148.
///
/// INPUTS:
/// - `cascade` - the cascade.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// Any walk still open is closed, as `ResetCascade` closes it - one that
/// looks ahead (`MarkElement`) with its roots' questions answered -, and
/// the next `StyleElement` begins a tree: its elements are entered from
/// the root down, each after the siblings before it, as in the first
/// walk. The settings, the sheets and every style answered stay: an
/// element styled as it was before is answered the same style, the same
/// pointer, so that a program sees what changed by comparing them. The
/// marks of the walk that looked ahead last are the caller's, to be
/// handed in again (`css.Element.marks`). What a walk gathered
/// (`GatherElement`) and `StyleAheadTagList` styled from it is given back
/// (1.30), and the memory it was kept in: the walk after it styles every
/// element itself. A program that styled ahead restarts once the walk
/// answered is over, so as not to hold that memory until the next walk.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The styles answered before stay the cascade's, and valid, until
/// `ResetCascade` or `DisposeCascade`. The styles a walk after it makes
/// that are not among them are kept with them: a program that restarts
/// often resets now and then, when it styles the whole tree again.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`.
/// html.library 1.9 restarts its page's cascade where `SetNodeState`
/// styles again only what a state reaches.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ResetCascade`, `StateEffects`, `StyleElement`
///
/// EXAMPLES:
/// ```zig
/// const was = styleOf(link);
/// cb.RestartCascade(cascade);
/// const now = styleAgain(link); // its ancestors and the siblings before them entered first
/// if (now != was) repaint(link, now);
/// ```
pub fn RestartCascade(cb: *CSSBase, cascade: *css.Cascade) void {
    _base.onCascadeStack(cb, cascade, style.cascade.Cascade.restart, .{_base.cascadeOf(cascade)});
}
