// SPDX-License-Identifier: MIT
//! MarkElement: an element entered in the walk that looks ahead.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The element reached in the walk that looks ahead: its answers to the
/// sheets' questions about what comes after it set in its marks.
///
/// SYNOPSIS:
/// ```zig
/// fn MarkElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool
/// ```
///
/// SINCE: 1.0, gathering since 1.30. LVO -92.
///
/// INPUTS:
/// - `cascade` - the cascade, its sheets added.
/// - `element` - the element, as `StyleElement` takes it, its `marks`
///   pointing at the `CascadeMarkWords` words the caller keeps on the
///   node, zeroed before this walk.
///
/// RESULT:
/// True when the element was entered; false when there was not the
/// memory for it, and when a walk that styles is open.
///
/// BEHAVIOR:
/// The first of the two walks a tree needs when `CascadeUsesHas` says
/// its sheets ask what only a look ahead tells - `:has()`, and
/// `:nth-last-child()` and `:nth-last-of-type()` with `of`. A walk that
/// begins with `MarkElement`, after `CreateCascadeTagList` or
/// `ResetCascade`, looks ahead: the elements are entered and left in
/// document order as in a walk that styles, and once what a question
/// asks about has been walked - an element's children at its
/// `LeaveElement`, the roots at `ResetCascade` - its answer is set in
/// the marks of the element it is asked of. No style is made in it:
/// `StyleElement` and `StylePseudo` answer null, `MatchSelector` false.
/// `ResetCascade` ends it; the next walk, given the same marks, styles,
/// and reads the answers from them.
///
/// A page with shadow trees (1.25) is walked so in the flat tree's
/// order, as the walk that styles goes: the host with its `shadow_tree`
/// set, `EnterShadowTree` with null, at each slot its assigned elements
/// with `flags.slotted`, `LeaveShadowTree`; the same calls in both walks.
/// A host's marks answer the questions of the rules about it from
/// outside and of its tree's `:host:has()`; what the page's `:has()`
/// asks about a host's children is answered by the children walked, in
/// the slots they are put in.
///
/// On a cascade of more than one worker (1.30, `CSSA_Workers`), the
/// walk that looks ahead gathers as well (`GatherElement`): the marks
/// are set when `StyleAheadTagList` ends it, which then styles the
/// elements on the workers; `ResetCascade` or `RestartCascade` ends it
/// as before, with what was gathered given back.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The marks are the caller's: the library writes them during this walk
/// and reads them during the next, and keeps them no longer than the
/// element it was handed with them.
///
/// NOTES:
/// Every MarkElement is followed by its LeaveElement, also when it
/// answered false. The tree must be the same in both walks: an element
/// added, removed or moved, or a class, id or attribute changed, wants
/// both walks again.
///
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CascadeMarkWords`, `CascadeUsesHas`, `StyleElement`, `LeaveElement`,
/// `ResetCascade`, `GatherElement`, `StyleAheadTagList`
///
/// EXAMPLES:
/// ```zig
/// if (cb.CascadeUsesHas(cascade)) {
///     giveMarks(root, cb.CascadeMarkWords(cascade)); // zeroed, per node
///     markTree(cb, cascade, root);
///     cb.ResetCascade(cascade, null);
/// }
/// styleTree(cb, cascade, root);
///
/// fn markTree(cb: *CSSBase, cascade: *css.Cascade, node: *Node) void {
///     _ = cb.MarkElement(cascade, &node.element);
///     for (node.children) |child| markTree(cb, cascade, child);
///     cb.LeaveElement(cascade);
/// }
/// ```
pub fn MarkElement(cb: *CSSBase, cascade: *css.Cascade, element: *const css.Element) bool {
    return _base.onCascadeStack(cb, cascade, markElement, .{ _base.cascadeOf(cascade), element });
}

fn markElement(c: *style.cascade.Cascade, element: *const css.Element) bool {
    return c.mark(element);
}
