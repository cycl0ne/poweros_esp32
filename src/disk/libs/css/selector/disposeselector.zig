// SPDX-License-Identifier: MIT
//! DisposeSelector: a selector list given back.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A selector list given back. Null does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeSelector(cb: *CSSBase, selector: ?*css.Selector) void
/// ```
///
/// SINCE: 1.0. LVO -80.
///
/// INPUTS:
/// - `selector` - what `ParseSelector` answered, or null.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The list's memory goes back.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The list is gone: the handle must not be used again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseSelector`
///
/// EXAMPLES:
/// ```zig
/// cb.DisposeSelector(selector);
/// ```
pub fn DisposeSelector(cb: *CSSBase, selector: ?*css.Selector) void {
    _ = cb;
    if (selector) |it| style.cascade.disposeSelector(_base.selectorOf(it));
}
