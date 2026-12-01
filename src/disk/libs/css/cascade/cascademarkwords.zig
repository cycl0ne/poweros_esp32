// SPDX-License-Identifier: MIT
//! CascadeMarkWords: how much the walk that looks ahead marks on each
//! element.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// The words of marks each element keeps for the walk that looks ahead.
///
/// SYNOPSIS:
/// ```zig
/// fn CascadeMarkWords(cb: *CSSBase, cascade: *const css.Cascade) u32
/// ```
///
/// SINCE: 1.0. LVO -96.
///
/// INPUTS:
/// - `cascade` - the cascade, its sheets added.
///
/// RESULT:
/// How many 32-bit words `css.Element.marks` points at for each element;
/// 0 when the sheets ask nothing ahead, and when there was not the
/// memory to put them in order.
///
/// BEHAVIOR:
/// The sheets are put in order here if they were not yet, and their
/// questions about what comes after an element counted: what `:has()`,
/// and `:nth-last-child()` and `:nth-last-of-type()` with `of`, ask. The
/// number holds until a sheet is added, or `ResetCascade` changes what
/// the media queries answer or the quirks; it is asked again before each
/// walk that looks ahead.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands. The words are the caller's to keep, zeroed
/// before each walk that looks ahead; what is in them is the library's.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MarkElement`, `CascadeUsesHas`
///
/// EXAMPLES:
/// ```zig
/// const words = cb.CascadeMarkWords(cascade);
/// for (nodes) |*node| {
///     node.marks = marks[node.index * words ..][0..words];
///     @memset(node.marks, 0);
///     node.element.marks = if (words > 0) node.marks.ptr else null;
/// }
/// ```
pub fn CascadeMarkWords(cb: *CSSBase, cascade: *const css.Cascade) u32 {
    return _base.onCascadeStack(cb, cascade, markWords, .{_base.cascadeOf(cascade)});
}

fn markWords(c: *style.cascade.Cascade) u32 {
    return c.markWords() catch 0;
}
