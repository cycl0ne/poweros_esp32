// SPDX-License-Identifier: MIT
//! LeaveElement: the element entered last left.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element entered last and not yet left, left, once its children
/// are done.
///
/// SYNOPSIS:
/// ```zig
/// fn LeaveElement(cb: *CSSBase, cascade: *css.Cascade) void
/// ```
///
/// SINCE: 1.0. LVO -68.
///
/// INPUTS:
/// - `cascade` - the cascade.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The element is closed: the next `StyleElement` is its next sibling,
/// or, after its parent is left as well, its parent's. It stays among
/// the siblings before the next, and what the cascade kept of its
/// children goes back. In a walk that looks ahead (`MarkElement`), the
/// questions about its children are answered in their marks and its
/// own. With no element open it does nothing.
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
/// `StyleElement`, `MarkElement`
///
/// EXAMPLES:
/// ```zig
/// cb.LeaveElement(cascade);
/// ```
pub fn LeaveElement(cb: *CSSBase, cascade: *css.Cascade) void {
    _base.onCascadeStack(cb, cascade, style.cascade.Cascade.leave, .{_base.cascadeOf(cascade)});
}
