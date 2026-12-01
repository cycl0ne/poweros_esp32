// SPDX-License-Identifier: MIT
//! ScopeElement: the element entered last made `:scope`.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element entered last made `:scope` to `MatchSelector` until it
/// is left.
///
/// SYNOPSIS:
/// ```zig
/// fn ScopeElement(cb: *CSSBase, cascade: *css.Cascade) void
/// ```
///
/// SINCE: 1.3. LVO -120.
///
/// INPUTS:
/// - `cascade` - a cascade walking a tree, the element entered with
///   `StyleElement` and not yet left.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// `querySelector()` reads `:scope` as the element it is asked of:
/// `:scope > p` finds that element's `p` children. A program that finds
/// the elements in an element a selector names enters that element,
/// calls this, and asks `MatchSelector` of each element it enters
/// inside it. `:scope` is that element until `LeaveElement` leaves it,
/// or another call makes another element it; before and after, it is
/// the root, as in a sheet. In a shadow tree entered inside it, whose
/// selectors see nothing outside it, `:scope` matches no element.
/// Nothing changes in the walk that looks ahead (`MarkElement`), nor
/// where the element entered last could not be entered; a sheet's
/// rules are not touched: their `:scope` is `@scope`'s root, or the
/// root.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MatchSelector`, `StyleElement`, `LeaveElement`, `AddSelector`
///
/// EXAMPLES:
/// ```zig
/// _ = cb.StyleElement(cascade, &from.element);
/// cb.ScopeElement(cascade); // `:scope > p`: from's p children
/// findIn(cascade, from, query); // StyleElement, MatchSelector, LeaveElement
/// cb.LeaveElement(cascade);
/// ```
pub fn ScopeElement(cb: *CSSBase, cascade: *css.Cascade) void {
    return _base.onCascadeStack(cb, cascade, scopeElement, .{_base.cascadeOf(cascade)});
}

fn scopeElement(c: *style.cascade.Cascade) void {
    c.scopeElement();
}
