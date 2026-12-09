// SPDX-License-Identifier: MIT
//! MarkField: text marked in a field by the pointer.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Text marked in the field with the focus by the pointer - dragged
/// over, pressed with Shift held, pressed twice or three times - as a
/// browser marks it.
///
/// SYNOPSIS:
/// ```zig
/// fn MarkField(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.36. LVO -176.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `x`, `y`: where the pointer is, in pixels on the page, as
///   `HitPage` takes them; beyond the field too.
/// - `how`: what is marked - `HTMLMF_EXTEND`, `HTMLMF_WORD` or
///   `HTMLMF_LINE`.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// - true: the caret or the mark moved; `damage` says where.
/// - false: nothing moved - no text field has the focus, the point
///   leaves the caret where it is, `how` is none of the three -;
///   `damage` empty.
///
/// BEHAVIOR:
/// It acts in the text field with the focus - a line of text, a
/// password, a search field, a textarea; laid out across or down a
/// column -, which `ActivateNode` gave it, the caret at the press. The
/// place nearest the point is the one between two characters of its
/// text closest to it, on the line nearest the point: a point beyond
/// the field, as a drag past its end leaves it, is taken to the
/// field's nearest edge. Then, by `how`:
/// - `HTMLMF_EXTEND`: the caret goes to that place, the other end of
///   the mark kept where it is anchored - a press, the last word or
///   paragraph marked -: a drag with the button held, a press with
///   Shift held. After a `HTMLMF_WORD` or a `HTMLMF_LINE`, the mark
///   grows by whole words or paragraphs: from the one those marked to
///   the end of the one at the point, or back to its start - the far
///   end of the first then the anchor.
/// - `HTMLMF_WORD`: the word at the place is marked, the caret at its
///   end - a second press. The word is the piece of the text between
///   Unicode's word bounds (UAX #29) that holds the character after the
///   place, the one before it at the text's end: a word, a run of
///   spaces, a mark of punctuation, a line break. As Blink has them, a
///   colon ends a word and is one of its own, a full stop as well but
///   between two digits: `example.com` is three pieces, `3.14` one,
///   `don't` one.
/// - `HTMLMF_LINE`: all of a line of text is marked, of a textarea the
///   paragraph at the place, from the line break before it to the one
///   after it, that one with it - a third press.
///
/// A password field marks its whole value for a word and a paragraph.
/// A key (`PageKey`) and a press (`ActivateNode`) leave the words and
/// paragraphs: the next `HTMLMF_EXTEND` keeps the anchor and moves the
/// caret alone. What is marked is drawn in the field's `::selection`
/// colours, the system's Highlight and HighlightText where it gives
/// none; `PageKey` types over it and takes it out.
///
/// Where the caret or the mark moved the page is laid out again, and
/// `damage` is the whole page.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits, where it lays the page out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// Nothing is given or taken.
///
/// NOTES:
/// A program counts the presses itself - as intuition.library's
/// `DoubleClick` says, near enough the last -, does a first press with
/// `ActivateNode` as the button goes down, and calls this as the
/// pointer moves with the button held after any of them. The page's own
/// text, which `MarkPage` marks, stays as it is.
///
/// BUGS:
/// As with the keys, a field's text is not scrolled to keep the caret
/// in sight.
///
/// SEE ALSO:
/// `ActivateNode`, `PageKey`, `FieldValue`, `MarkPage`, `HitPage`
///
/// EXAMPLES:
/// ```zig
/// // The button went down a second time at (px, py) on the field that
/// // has the focus.
/// var damage: graphics.Rect = .{};
/// if (hb.MarkField(page, px, py, html.HTMLMF_WORD, &damage)) redraw(damage);
/// // ... and the pointer moved to (qx, qy) with it held: by words.
/// if (hb.MarkField(page, qx, qy, html.HTMLMF_EXTEND, &damage)) redraw(damage);
/// ```
pub fn MarkField(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const unit = engine.page_seam.unit;
    const moved = h.page.markField(x *| unit, y *| unit, how) catch {
        damage.* = _page.whole(h);
        return true;
    };
    if (moved) damage.* = _page.whole(h);
    return moved;
}
