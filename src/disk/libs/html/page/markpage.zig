// SPDX-License-Identifier: MIT
//! MarkPage: the text a user marked, drawn marked.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The text from one place to another marked, or nothing marked.
///
/// SYNOPSIS:
/// ```zig
/// fn MarkPage(hb: *HTMLBase, page: *html.Page, from: ?*const html.Place, to: ?*const html.Place, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.2. LVO -112.
///
/// INPUTS:
/// - `page`: a page.
/// - `from`, `to`: two places, as `HitPage` gives them, in either order;
///   one whose node is null is the page's start for `from` and its end
///   for `to`, as `PageText` takes them. Null for either marks nothing.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True with `damage` set where what is drawn changed - the text marked
/// before and the text marked now -; false where nothing need be drawn
/// again, and without the memory, when nothing is marked.
///
/// BEHAVIOR:
/// `DrawPage` draws the text between the two places marked: on the
/// colour the page's `::selection` gives its `background-color`, in
/// the one it gives its `color` - the `::selection` of the nearest
/// element the text is in that a rule names one for -, and where the
/// page names none, on the system's `Highlight` in `HighlightText`, as
/// the element's colour scheme has them. Only the page's own text is
/// marked: generated content - a list's markers, `::before` and
/// `::after` - is not, as it is not copied (`PageText`). The places are
/// kept with the page, and what they mark is found again each time it
/// is laid out.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The places are copied; their nodes must stay in the document while
/// they are marked.
///
/// NOTES:
/// What a reader does as the pointer is dragged over a page: `HitPage`
/// where the press was and where the pointer is, `MarkPage` with the
/// two places, and `DrawPage` for `damage`; `PageText` with the same
/// places is what it copies.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `PageText`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// if (hb.MarkPage(page, &pressed.place, &now.place, &damage)) redraw(damage);
/// ```
pub fn MarkPage(hb: *HTMLBase, page: *html.Page, from: ?*const html.Place, to: ?*const html.Place, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const first: ?html.Place = if (from) |f| f.* else null;
    const last: ?html.Place = if (to) |t| t.* else null;
    const area = h.page.markText(first, last) catch return false;
    const r = area orelse return false;
    if (r.width <= 0 or r.height <= 0) return false;
    damage.* = .{
        .min_x = @divFloor(r.x, _page.seam.unit),
        .min_y = @divFloor(r.y, _page.seam.unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
    return true;
}
