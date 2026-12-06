// SPDX-License-Identifier: MIT
//! FreeTransitions: an element's transitions given back.

const sdk = @import("sdk");
const css = sdk.css;
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// An element's transitions given back: for a program that drops the
/// element, or the page, while some still run.
///
/// SYNOPSIS:
/// ```zig
/// fn FreeTransitions(cb: *CSSBase, cascade: *css.Cascade, transitions: ?*css.Transitions) void
/// ```
///
/// SINCE: 1.17. LVO -156.
///
/// INPUTS:
/// - `cascade` - the cascade whose `StartTransitions` made them.
/// - `transitions` - `css.Element.transitions`; null is none.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The transitions and the values they kept are given back.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `transitions` is not to be used after it; the caller sets the
/// element's to null.
///
/// NOTES:
/// Before `DisposeCascade`: the transitions are in the cascade's memory.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StartTransitions`
///
/// EXAMPLES:
/// ```zig
/// cb.FreeTransitions(cascade, element.transitions);
/// element.transitions = null;
/// ```
pub fn FreeTransitions(cb: *CSSBase, cascade: *css.Cascade, transitions: ?*css.Transitions) void {
    _ = cb;
    _base.cascadeOf(cascade).freeTransitions(transitions);
}
