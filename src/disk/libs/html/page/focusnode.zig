// SPDX-License-Identifier: MIT
//! FocusNode: the element of a page with the focus.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The element of the page with the focus: the one `PageKey` gives keys
/// to, as `:focus` styles it.
///
/// SYNOPSIS:
/// ```zig
/// fn FocusNode(hb: *HTMLBase, page: *html.Page) ?*const html.Node
/// ```
///
/// SINCE: 1.41. LVO -188.
///
/// INPUTS:
/// - `page`: the page.
///
/// RESULT:
/// The element with the focus; null where none has it - before any
/// press or Tab gave it one, or after the program took it away.
///
/// BEHAVIOR:
/// It answers where the focus is now, after whatever moved it last:
/// Tab and Shift-Tab along the page's order (`PageKey`), a press on what
/// takes the focus or on a label for it (`ActivateNode`), a dialog shown
/// or closed, or the program (`SetNodeState` with `HTMLSTATE_FOCUS`).
/// Nothing is laid out; the page need not have been.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The node is the document's.
///
/// NOTES:
/// A program that keeps keys of its own away from the page while a text
/// field has the focus - its menus' shortcuts - asks this after the keys
/// it gave, as Tab may have taken the focus elsewhere.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PageKey`, `ActivateNode`, `SetNodeState`, `FieldMarkText`
///
/// EXAMPLES:
/// ```zig
/// // After Tab: whether a textarea has the keys now.
/// _ = hb.PageKey(page, html.HTMLKEY_TAB, &damage);
/// const focus = hb.FocusNode(page);
/// const in_textarea = focus != null and focus.?.tag == @intFromEnum(html.Tag.textarea);
/// ```
pub fn FocusNode(hb: *HTMLBase, page: *html.Page) ?*const html.Node {
    _ = hb;
    return _page.heldOf(page).page.user.focus;
}
