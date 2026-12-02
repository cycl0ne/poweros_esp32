// SPDX-License-Identifier: MIT
//! HitPage: what is at a point of a page.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// What is at a point of a page: the element, the place in its text,
/// the link.
///
/// SYNOPSIS:
/// ```zig
/// fn HitPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, hit: *html.Hit) bool
/// ```
///
/// SINCE: 1.1. LVO -96.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `x`, `y`: the pixel, from the page's top left corner.
/// - `hit`: where the answer goes.
///
/// RESULT:
/// True with `hit` filled; false for a page not laid out, with `hit`
/// emptied.
///
/// BEHAVIOR:
/// `hit.node` is the innermost element whose box holds the pixel's
/// middle - an inline element where the point is on one of its parts
/// on a line -, the root where the point is below the page's content.
/// `hit.place` is the place in the text the point is nearest on the
/// line it is at, or nearest it: a text node and the byte of it a
/// character starts at, as its white space is in the document, so that
/// a selection dragged from there begins between the two characters
/// the pointer is between; its node is null where the line has no
/// text. Generated content - a list's marker, `::before` and `::after`
/// - is no place. `hit.link` is the `<a>` with an `href` the element
/// is in, null for none.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The nodes are the document's.
///
/// NOTES:
/// The pointer over a link is what `hit.link` says; a press on it is
/// the program's to follow, with the address read against the page's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PageText`, `NodeBox`
///
/// EXAMPLES:
/// ```zig
/// var hit: html.Hit = .{};
/// if (hb.HitPage(page, mouse_x, mouse_y + top, &hit)) {
///     if (hit.link) |a| follow(hb.GetHTMLAttribute(a, "href"));
/// }
/// ```
pub fn HitPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, hit: *html.Hit) bool {
    _ = hb;
    const h = _page.heldOf(page);
    hit.* = .{};
    const unit = engine.page_seam.unit;
    hit.* = h.page.hit(x * unit + unit / 2, y * unit + unit / 2) orelse return false;
    return true;
}
