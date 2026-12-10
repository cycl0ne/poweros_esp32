// SPDX-License-Identifier: MIT
//! MatchSelector: whether the element entered last is one a selector
//! list names.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// Whether the element entered last is one the selector list names.
///
/// SYNOPSIS:
/// ```zig
/// fn MatchSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool
/// ```
///
/// SINCE: 1.0. LVO -84.
///
/// INPUTS:
/// - `cascade` - a cascade walking a tree, an element entered and not yet
///   left.
/// - `selector` - what `ParseSelector` answered.
///
/// RESULT:
/// True when one of the list's selectors matches the element; false
/// when none does, when no element is entered, in a walk that looks
/// ahead (`MarkElement`), and when there was not the memory to look.
///
/// BEHAVIOR:
/// The element is matched where it stands in the walk, as a sheet's
/// rules are: against the open elements above it and the siblings left
/// before it. A program finds the elements a selector names - as
/// `querySelectorAll()` does - by asking after each `StyleElement`.
/// `:has()`, and `:nth-last-child()` and `:nth-last-of-type()` with
/// `of`, ask what comes after the element: they are answered from its
/// marks where the list was added with `AddSelector` (1.3) before the
/// walk that looked ahead, and match no element otherwise. `:scope` is
/// the element `ScopeElement` (1.3) made it, else the root.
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
/// Before 1.3, `:has()`, and `:nth-last-child()` and
/// `:nth-last-of-type()` with `of`, matched no element: there was no
/// `AddSelector`.
///
/// SEE ALSO:
/// `ParseSelector`, `StyleElement`, `AddSelector`, `ScopeElement`
///
/// EXAMPLES:
/// ```zig
/// node.style = cb.StyleElement(cascade, &node.element);
/// if (cb.MatchSelector(cascade, external)) node.flags.external = true;
/// ```
pub fn MatchSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool {
    return _base.onCascadeStack(cb, cascade, matchSelector, .{ _base.cascadeOf(cascade), _base.selectorOf(selector) });
}

fn matchSelector(c: *style.cascade.Cascade, selector: *const style.cascade.Standalone) bool {
    return c.matchStandalone(selector) catch false;
}
