// SPDX-License-Identifier: MIT
//! SetFieldValue: a field's value set by the program.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const std = @import("std");

/// A field's value set by the program: the files a file field holds,
/// a value the program kept from before.
///
/// SYNOPSIS:
/// ```zig
/// fn SetFieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, value: [*:0]const u8, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.6. LVO -140.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: an `<input>`, a `<textarea>` or a `<select>` of the page's
///   document.
/// - `value`: its value, UTF-8.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True with `damage` the whole page; false for an element that is no
/// field.
///
/// BEHAVIOR:
/// A text's value is sanitised as its type says - its line ends taken
/// out of a line of text, a number that is no number none, a colour
/// made `#rrggbb` -; a checkbox or a radio button is checked by its own
/// value (`on` without one) and unchecked by any other, a radio button
/// checked unchecking its group; a select's options are chosen by their
/// values, a line each, the first of them only for a select of one; a
/// file field holds the files named, a line each, as the program found
/// them for `HTMLACT_FILE` - `FormSubmission` reads them through
/// dos.library. The field is not the user's for `:user-valid` and
/// `:user-invalid`. The page is styled and laid out again.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// The page copies `value`.
///
/// NOTES:
/// A reset button gives a field its first value back, whatever was set.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FieldValue`, `ActivateNode`
///
/// EXAMPLES:
/// ```zig
/// // HTMLACT_FILE: the user picked a file.
/// var s: html.Submission = .{};
/// if (hb.FormSubmission(page, &s) and s.action == html.HTMLACT_FILE) {
///     var damage: graphics.Rect = .{};
///     if (hb.SetFieldValue(page, s.node.?, "Work:notes.txt", &damage)) redraw(damage);
/// }
/// ```
pub fn SetFieldValue(hb: *HTMLBase, page: *html.Page, node: *const html.Node, value: [*:0]const u8, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    if (node.kind != html.HTML_ELEMENT or engine.tree.rootOf(node) != h.document.node) return false;
    const set = h.page.setFieldValue(node, std.mem.span(value)) catch {
        damage.* = _page.whole(h);
        return true;
    };
    if (!set) return false;
    damage.* = _page.whole(h);
    return true;
}
