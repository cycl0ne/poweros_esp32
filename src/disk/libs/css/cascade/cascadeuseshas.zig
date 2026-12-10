// SPDX-License-Identifier: MIT
//! CascadeUsesHas: whether a tree is walked twice.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// Whether the sheets added ask what only a look ahead tells - `:has()`
/// and the like -, or the selectors added, so that a tree is walked
/// twice.
///
/// SYNOPSIS:
/// ```zig
/// fn CascadeUsesHas(cb: *CSSBase, cascade: *const css.Cascade) bool
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `cascade` - the cascade, with its sheets added.
///
/// RESULT:
/// True when a rule of a sheet added, or a selector list added with
/// `AddSelector` (1.3), asks about an element's descendants or later
/// siblings: `:has()`, or `:nth-last-child()` and `:nth-last-of-type()`
/// with `of`. False when none does, and when there was not the memory
/// to put the sheets in order.
///
/// BEHAVIOR:
/// The sheets are put in order here if they were not yet. A tree is
/// walked once when the answer is false. When it is true, it is walked
/// twice: first with `MarkElement`, which learns for each element which
/// of the sheets' questions about what comes after it hold and sets that
/// in the `CascadeMarkWords` words of `css.Element.marks`, then, after
/// `ResetCascade`, with `StyleElement`, which reads it there. Walked once
/// all the same, such a selector matches no element.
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
/// `MarkElement`, `CascadeMarkWords`, `StyleElement`, `AddSheet`,
/// `AddSelector`
///
/// EXAMPLES:
/// ```zig
/// if (cb.CascadeUsesHas(cascade)) {
///     giveMarks(root, cb.CascadeMarkWords(cascade));
///     markTree(cascade, root); // MarkElement ... LeaveElement
///     cb.ResetCascade(cascade, null);
/// }
/// styleTree(cascade, root);
/// ```
pub fn CascadeUsesHas(cb: *CSSBase, cascade: *const css.Cascade) bool {
    return _base.onCascadeStack(cb, cascade, usesHas, .{_base.cascadeOf(cascade)});
}

fn usesHas(c: *style.cascade.Cascade) bool {
    return c.usesLookAhead() catch false;
}
