// SPDX-License-Identifier: MIT
//! InsertFieldText: text put into a field, as a paste puts it.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Text put into the text field with the focus as typing it would put
/// it, laid out once: a paste.
///
/// SYNOPSIS:
/// ```zig
/// fn InsertFieldText(hb: *HTMLBase, page: *html.Page, text: [*]const u8, length: usize, damage: *graphics.Rect) u32
/// ```
///
/// SINCE: 1.37. LVO -184.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `text`, `length`: the text, in bytes of UTF-8; bytes that are no
///   UTF-8 read each as U+FFFD.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// - `HTMLACT_CHANGED`: the field's value changed; `damage` is the
///   whole page.
/// - `HTMLACT_NONE`: nothing changed - no text field has the focus, it
///   is `readonly`, the field took none of the text and nothing was
///   marked -; `damage` empty.
///
/// BEHAVIOR:
/// It acts in the text field with the focus - a line of text, a
/// password, a search field, a number field, a textarea -, as if each
/// character of the text were typed there with `PageKey`, one after
/// the other: what is marked is taken out, the text goes in at the
/// caret, and the caret is after it. The field takes the text as
/// Blink's fields take a paste:
/// - A line of text: the line breaks at the text's end are left out,
///   the others - CR LF, CR, LF - are each a space.
/// - A textarea: CR LF and CR are each an LF.
/// - `maxlength`: no more than it leaves room for, counted in UTF-16
///   code units as a script counts a string - a character past U+FFFF
///   two -, the text cut where the room ends.
/// - A number field: only the characters a number is written with -
///   digits, `.`, `e`, `E`, `+`, `-`; the full-width digits, minus and
///   full stop as those -, each where one may stand: no second `.` or
///   `e`, no `.` after the `e`, a sign at the start or just after the
///   `e`. Its `maxlength` counts for nothing.
/// - Tabs and the other control characters go in as they are.
///
/// Where the field takes none of the text, what is marked is still
/// taken out. Nothing goes into a field `readonly`. The field is then
/// one the user changed, `:user-valid` or `:user-invalid`, as after
/// typing, and the page is laid out again.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits, where it lays the page out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// `text` stays the caller's; the field keeps a copy.
///
/// NOTES:
/// Control-V and Amiga-V in a field are this with the clipboard's text,
/// which the program reads - iffparse.library's, as a program reads
/// text there. `SetFieldValue` sets a whole value as the program's,
/// not the user's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FieldMarkText`, `PageKey`, `MarkField`, `SetFieldValue`
///
/// EXAMPLES:
/// ```zig
/// // Control-V in a field: the clipboard's text put in.
/// const text = clip.readText(sys, ip) orelse return;
/// defer sys.FreeVec(text.ptr);
/// var damage: graphics.Rect = .{};
/// if (hb.InsertFieldText(page, text.ptr, text.len, &damage) == html.HTMLACT_CHANGED) redraw(damage);
/// ```
pub fn InsertFieldText(hb: *HTMLBase, page: *html.Page, text: [*]const u8, length: usize, damage: *graphics.Rect) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const answer = h.page.insertFieldText(text[0..length]) catch {
        damage.* = _page.whole(h);
        return html.HTMLACT_CHANGED;
    };
    if (h.page.pending.changed) damage.* = _page.whole(h);
    return answer;
}
