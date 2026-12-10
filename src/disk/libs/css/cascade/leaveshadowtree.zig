// SPDX-License-Identifier: MIT
//! LeaveShadowTree: the shadow tree entered last left.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The shadow tree entered last and not yet left, left: the walk goes on
/// where it was entered.
///
/// SYNOPSIS:
/// ```zig
/// fn LeaveShadowTree(cb: *CSSBase, cascade: *css.Cascade) void
/// ```
///
/// SINCE: 1.2. LVO -112.
///
/// INPUTS:
/// - `cascade` - the cascade.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// Elements of the tree still open are left with it. The next
/// `StyleElement` is a child of the element that was open when the tree
/// was entered, after the children styled before it, and what the
/// cascade kept of the tree goes back. After an `EnterShadowTree` that
/// answered false, it does nothing; with no tree entered, nothing. An
/// element left with a shadow tree of it still entered leaves the tree
/// first. The elements put in the tree's slots stop being its host's
/// children to the selectors of what follows (1.25).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The styles made stay the cascade's.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `EnterShadowTree`, `LeaveElement`
///
/// EXAMPLES:
/// ```zig
/// cb.LeaveShadowTree(cascade);
/// ```
pub fn LeaveShadowTree(cb: *CSSBase, cascade: *css.Cascade) void {
    _base.onCascadeStack(cb, cascade, style.cascade.Cascade.leaveShadow, .{_base.cascadeOf(cascade)});
}
