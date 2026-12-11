// SPDX-License-Identifier: MIT
//! GatherElement: an element kept for StyleAheadTagList to style.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element reached in a walk that gathers, kept with its
/// declarations for `StyleAheadTagList` to style.
///
/// SYNOPSIS:
/// ```zig
/// fn GatherElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool
/// ```
///
/// SINCE: 1.30. LVO -160.
///
/// INPUTS:
/// - `cascade` - the cascade, its sheets added.
/// - `element` - the element as `StyleElement` takes it, with
///   `flags.ordered` set and `order` its place among the elements in the
///   order of the walk, from 0.
///
/// RESULT:
/// True when the element was gathered; false without the memory for it,
/// and when another walk is open - one that styles, or one that looks
/// ahead without gathering.
///
/// BEHAVIOR:
/// A walk that begins with `GatherElement` after `CreateCascadeTagList`,
/// `ResetCascade` or `RestartCascade` - or after the walk a
/// `StyleAheadTagList` answers - gathers: the elements are entered and
/// left in the flat tree's order as in a walk that styles
/// (`LeaveElement`, `EnterShadowTree` and `LeaveShadowTree` as in any
/// walk), each kept with where it stands - the elements above it and the
/// siblings before it, which is all a selector reads. No style is made
/// and no mark set: `StyleElement` and `StylePseudo` answer null in it.
/// It may be a part of a tree: the elements above those to be styled,
/// the siblings before each, and the subtrees wanted, as a restyle walks
/// them. It may hold elements the walk after it never reaches.
/// `StyleAheadTagList` ends it.
///
/// `MarkElement`, on a cascade of more than one worker
/// (`CSSA_Workers`), gathers as well as it marks, so a page whose sheets
/// ask `:has()` is walked once before it is styled, as before 1.30.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The element's strings are copied. Its `style` and `hints`
/// declarations, `transitions`, `animation_times` and `marks` are the
/// caller's and must stay until the walk after `StyleAheadTagList` has
/// passed the element. What is gathered is given back by the next
/// `ResetCascade`, `RestartCascade` or walk that gathers, and with the
/// cascade; the memory it is kept in - some hundred bytes an element -
/// by `ResetCascade`, `RestartCascade` and `DisposeCascade`.
///
/// NOTES:
/// Every `GatherElement` is followed by its `LeaveElement`, also when it
/// answered false - unless the caller stops gathering there: then
/// `RestartCascade` or `ResetCascade` closes the walk, whatever is still
/// open in it, and begins the cascade again for the walk that styles.
/// Without one of them, after a false answer the walk goes on to its end
/// and `StyleAheadTagList`, which answers 0; until then `StyleElement`
/// answers null. It runs on the cascade's own stack, through exec's
/// `StackRun`.
///
/// BUGS:
/// An element or a shadow tree that could not be gathered - there was
/// not the memory - leaves the whole walk unstyled ahead, the first
/// element gathered too: `StyleAheadTagList` answers 0 and the walk
/// after it styles every element itself.
///
/// SEE ALSO:
/// `StyleAheadTagList`, `MarkElement`, `StyleElement`, `LeaveElement`,
/// `CSSA_Workers`
///
/// EXAMPLES:
/// ```zig
/// var order: u32 = 0;
/// gatherTree(cb, cascade, root, &order); // GatherElement ... LeaveElement
/// _ = cb.StyleAheadTagList(cascade, null);
/// order = 0;
/// styleTree(cb, cascade, root, &order); // StyleElement, the same orders
/// ```
pub fn GatherElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool {
    return _base.onCascadeStack(cb, cascade, style.cascade.Cascade.gather, .{ _base.cascadeOf(cascade), element });
}
