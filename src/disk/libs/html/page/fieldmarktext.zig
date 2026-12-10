// SPDX-License-Identifier: MIT
//! FieldMarkText: the text marked in a field, to be copied.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The text marked in the text field with the focus: what a copy takes
/// and a cut takes out.
///
/// SYNOPSIS:
/// ```zig
/// fn FieldMarkText(hb: *HTMLBase, page: *html.Page, buffer: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.37. LVO -180.
///
/// INPUTS:
/// - `page`: the page.
/// - `buffer`: where it goes, cut to `size` with a NUL - not in the
///   middle of a character -; null to ask its length.
/// - `size`: how large `buffer` is.
///
/// RESULT:
/// The length of the whole text marked, in bytes of UTF-8, without its
/// NUL; 0 where nothing is marked, no text field has the focus, or it
/// is a password field.
///
/// BEHAVIOR:
/// It reads the text field with the focus - a line of text, a search
/// field, a number field, a textarea -: the part of its text between
/// the caret and the other end of what is marked, whichever end the
/// caret is at, as the field shows it - a number field's as typed, a
/// textarea's line breaks LF. What `PageKey` marked with Shift or
/// Control-A, `MarkField` by the pointer, `ActivateNode` or Tab as the
/// field got the focus.
///
/// A password field answers 0: its text is not copied, as browsers
/// copy none of it. A field `readonly` answers what is marked in it.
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
/// A cut is this, then `PageKey` with `HTMLKEY_DELETE`, which takes out
/// what is marked - and nothing in a field `readonly`. The clipboard is
/// the program's: iffparse.library's, as a program puts text there.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `InsertFieldText`, `MarkField`, `PageKey`, `FieldValue`, `PageText`
///
/// EXAMPLES:
/// ```zig
/// // Control-C in a field: what is marked to the clipboard.
/// const length = hb.FieldMarkText(page, null, 0);
/// if (length == 0) return;
/// const text = allocate(length + 1) orelse return;
/// _ = hb.FieldMarkText(page, text.ptr, text.len);
/// _ = clip.writeText(ip, text[0..length]);
/// ```
pub fn FieldMarkText(hb: *HTMLBase, page: *html.Page, buffer: ?[*]u8, size: usize) usize {
    _ = hb;
    const h = _page.heldOf(page);
    const memory = h.page.memory;
    if (buffer) |b| {
        if (size > 0) b[0] = 0;
    }
    var out: engine.memory.List(u8) = .{};
    defer out.deinit(memory);
    const marked = h.page.fieldMarkText(&out) catch return 0;
    if (!marked) return 0;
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
