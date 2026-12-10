// SPDX-License-Identifier: MIT
//! FieldValue: a field's value, as a form would send it.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A field's value as the user left it.
///
/// SYNOPSIS:
/// ```zig
/// fn FieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, buffer: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.6. LVO -136.
///
/// INPUTS:
/// - `page`: the page.
/// - `node`: an `<input>`, a `<textarea>` or a `<select>` of the page's
///   document.
/// - `buffer`: where it goes, cut to `size` with a NUL - not in the
///   middle of a character -; null to ask its length.
/// - `size`: how large `buffer` is.
///
/// RESULT:
/// The length of the whole value, without its NUL; 0 for an empty one
/// and for an element that is no field.
///
/// BEHAVIOR:
/// A text's value as it is typed, sanitised as its type says - a
/// number field's text that is no number is no value -; a
/// `<textarea>`'s with its line ends LF; a checkbox's or a radio
/// button's `value` (`on` without one) where it is checked, nothing
/// where it is not; a select's chosen options' values, a line each; a
/// file field's names as `SetFieldValue` gave them, a line each. Before
/// the user changed it, a field's value is the page's.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `SetFieldValue`, `FormSubmission`
///
/// EXAMPLES:
/// ```zig
/// const field = hb.FindHTMLElement(document, "search") orelse return;
/// var words: [256]u8 = undefined;
/// _ = hb.FieldValue(page, field, &words, words.len);
/// ```
pub fn FieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, buffer: ?[*]u8, size: usize) usize {
    const h = _page.heldOf(page);
    _ = hb;
    // What the engine fills, in its page's memory.
    const memory = h.page.memory;
    if (buffer) |b| {
        if (size > 0) b[0] = 0;
    }
    if (node.kind != html.HTML_ELEMENT or engine.tree.rootOf(node) != h.document.node) return 0;
    var out: engine.memory.List(u8) = .{};
    defer out.deinit(memory);
    const field = h.page.fieldValue(node, &out) catch return 0;
    if (!field) return 0;
    const text = out.items();
    if (buffer) |b| {
        if (size > 0) {
            var n = @min(text.len, size - 1);
            // Not in the middle of a character.
            if (n < text.len) {
                while (n > 0 and text[n] & 0xC0 == 0x80) n -= 1;
            }
            @memcpy(b[0..n], text[0..n]);
            b[n] = 0;
        }
    }
    return text.len;
}
