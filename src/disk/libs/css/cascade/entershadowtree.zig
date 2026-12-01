// SPDX-License-Identifier: MIT
//! EnterShadowTree: a shadow tree entered in the walk.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A shadow tree entered: the elements styled until it is left are its,
/// the selectors see nothing outside it, and its top elements inherit
/// from its host.
///
/// SYNOPSIS:
/// ```zig
/// fn EnterShadowTree(cb: *CSSBase, cascade: *css.Cascade, host: ?*const css.Style) bool
/// ```
///
/// SINCE: 1.2. LVO -108.
///
/// INPUTS:
/// - `cascade` - the cascade.
/// - `host` - the style of a host outside the walk, made by this cascade
///   or another; null for the element entered last, or for none when no
///   element is open.
///
/// RESULT:
/// True; false without the memory, and the tree is not entered.
///
/// BEHAVIOR:
/// The tree is walked as a document is, with `StyleElement` and
/// `LeaveElement`, its top elements one after another. A selector is
/// matched in it alone, as CSS Scoping 1 has it: its top elements have
/// no parent nor siblings outside it, and an element outside it is no
/// ancestor of one inside - a rule `g rect` does not style a `rect` at
/// the top of it. The sheets are those of the cascade. Its top elements
/// inherit from the host - its values and its custom properties - and
/// `rem` stays of the document's root, the top element styled last
/// outside a shadow tree. SVG 2 styles what a `use` draws so: a shadow
/// tree of the `use`. A shadow tree may be entered in another. In a walk
/// that looks ahead (`MarkElement`) it is entered the same way.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `host` is read here and must stay until the tree is left; its custom
/// properties are copied.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call. `LeaveShadowTree` pairs
/// with it however it answered: after false it does nothing.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LeaveShadowTree`, `StyleElement`, `LeaveElement`
///
/// EXAMPLES:
/// ```zig
/// const use_style = cb.StyleElement(cascade, &use_element);
/// _ = cb.EnterShadowTree(cascade, null);
/// const instance = cb.StyleElement(cascade, &referenced);
/// cb.LeaveElement(cascade);
/// cb.LeaveShadowTree(cascade);
/// cb.LeaveElement(cascade);
/// ```
pub fn EnterShadowTree(cb: *CSSBase, cascade: *css.Cascade, host: ?*const css.Style) bool {
    return _base.onCascadeStack(cb, cascade, enterShadowTree, .{ _base.cascadeOf(cascade), host });
}

fn enterShadowTree(c: *style.cascade.Cascade, host: ?*const css.Style) bool {
    c.enterShadow(host) catch return false;
    return true;
}
