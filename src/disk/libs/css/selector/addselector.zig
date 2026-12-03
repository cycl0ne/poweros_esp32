// SPDX-License-Identifier: MIT
//! AddSelector: a selector list whose look-ahead questions a cascade
//! answers.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A selector list whose questions about what comes after an element
/// the walk that looks ahead answers with the sheets', so that
/// `MatchSelector` answers them.
///
/// SYNOPSIS:
/// ```zig
/// fn AddSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool
/// ```
///
/// SINCE: 1.3. LVO -116.
///
/// INPUTS:
/// - `cascade` - the cascade.
/// - `selector` - what `ParseSelector` answered.
///
/// RESULT:
/// True, or false when there was not the memory to add it.
///
/// BEHAVIOR:
/// `:has()`, and `:nth-last-child()` and `:nth-last-of-type()` with
/// `of`, ask what comes after an element, which only the walk that
/// looks ahead (`MarkElement`) learns. A selector list added here asks
/// them in that walk as the sheets' rules do: `CascadeUsesHas` says
/// true, `CascadeMarkWords` counts its questions, and in the walk that
/// styles after it `MatchSelector` answers them from the marks. A list
/// that asks nothing ahead is matched without, and adding it does
/// nothing; one added twice counts once. A program finds what
/// `querySelectorAll()` would find, `:has()` and all, by adding the
/// list, walking the tree twice when `CascadeUsesHas` says so, and
/// asking `MatchSelector` after each `StyleElement` of the second walk.
/// A list added after the walk that looks ahead counts from the next
/// one on.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The selector stays the caller's, and must last until the cascade is
/// given back; it is not changed. One selector may be added to several
/// cascades, of several tasks.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`: of
/// the caller's it takes no more than the call.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseSelector`, `MatchSelector`, `CascadeUsesHas`, `MarkElement`,
/// `AddSheet`
///
/// EXAMPLES:
/// ```zig
/// const query = cb.ParseSelector(text, text.len) orelse return error.NoSelector;
/// if (!cb.AddSelector(cascade, query)) return error.NoMemory;
/// if (cb.CascadeUsesHas(cascade)) {
///     giveMarks(root, cb.CascadeMarkWords(cascade));
///     markTree(cascade, root); // MarkElement ... LeaveElement
///     cb.ResetCascade(cascade, null);
/// }
/// findIn(cascade, root, query); // StyleElement, MatchSelector, LeaveElement
/// ```
pub fn AddSelector(cb: *CSSBase, cascade: *css.Cascade, selector: *const css.Selector) bool {
    return _base.onCascadeStack(cb, cascade, addSelector, .{ _base.cascadeOf(cascade), _base.selectorOf(selector) });
}

fn addSelector(c: *style.cascade.Cascade, selector: *const style.cascade.Standalone) bool {
    c.addSelector(selector) catch return false;
    return true;
}
