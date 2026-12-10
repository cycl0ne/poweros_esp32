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
///   element is open. Null after an element whose `shadow_tree` is set
///   enters that shadow tree (1.25).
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
/// the top of it. Its top elements inherit from the host - its values
/// and its custom properties - and `rem` stays of the document's root,
/// the top element styled last outside a shadow tree. A shadow tree may
/// be entered in another. In a walk that looks ahead (`MarkElement`) it
/// is entered the same way.
///
/// Which sheets style it (1.25): entered with null after an element
/// whose `css.Element.shadow_tree` is n - a page's shadow root, from a
/// declarative `<template shadowrootmode>` - it is tree n, styled as
/// Blink styles one. The page's sheets of tree n (`CSSA_Tree`) and the
/// user agent's and the user's style its elements, the page's of other
/// trees not; the host stands above its top elements to those rules,
/// featureless - matched by `:host`, `:host()`, `:host-context()`,
/// `:scope` and `:host:has()` alone, as CSS Scoping 1 says -, and tree
/// n's `:host` rules styled the host when it was entered. Its layers are
/// its own, and its `@keyframes` are for its own rules. An element with
/// `flags.slotted` entered in a slot of it - the slot's assigned nodes,
/// in the order of the slot's list - is the host's child to the rules of
/// the host's tree (as the page's are), its siblings there the host's
/// children put in slots before it; tree n's `::slotted()` styles it,
/// and those of the trees of the slots that slot is put in, each further
/// in; and it inherits from the slot. A slot of a shadow tree put in a
/// slot is none of that slot's `::slotted()`, as in Blink; a `slot` of
/// the document's is an element as any. What it holds is walked inside
/// it as ever, in its tree. An element of tree n with a `part` attribute is
/// styled by the `::part()` rules of the tree the host is in - and of
/// tree n, after `:host` -, and through each host whose `exportparts`
/// passes the name on, by those of the trees further out. The rules of
/// each tree are a context of CSS Cascade 5 §6.1: of the page's normal
/// declarations the further out win, of its important ones the further
/// in; the style attribute is of its element's tree. Entered with a host
/// style, or after an element whose `shadow_tree` is 0, the tree is
/// styled by the sheets of the tree it is entered in, with nothing above
/// it: SVG 2 styles what a `use` draws so, as a shadow tree of the
/// `use`.
///
/// A caller walks a page in the flat tree's order: `StyleElement` of the
/// host with its `shadow_tree` set; `EnterShadowTree` with null; the
/// tree's elements; at each slot its assigned elements with
/// `flags.slotted` - a slot put in another slot too - and what they hold,
/// or else the slot's own children; `LeaveElement` of each,
/// `LeaveShadowTree`, and `LeaveElement` of the host. A walk that looks
/// ahead goes the same way with `MarkElement`, the same flags set.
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
/// A tree's number is the caller's, from 1, the same in its sheets'
/// `CSSA_Tree` and its host's `shadow_tree`; a sheet of a number no
/// host has styles nothing. The elements put in a tree's slots are kept
/// by the cascade until the outermost shadow tree is left.
///
/// BUGS:
/// The selectors of an element put in a slot see among the host's
/// children only those put in slots before it, in the order of the
/// host's children: one put in no slot, or in a slot further on, is no
/// sibling before it to `+`, `~` and `:nth-child(... of S)` - and none
/// that is not walked is a descendant to the page's `:has()` -, where
/// Blink sees them all (`:nth-child()` alone counts them, from
/// `css.Element.index`). A tree entered with a host style is of no
/// number: it is styled as SVG's `use` is.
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
