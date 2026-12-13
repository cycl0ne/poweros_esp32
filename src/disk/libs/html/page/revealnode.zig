// SPDX-License-Identifier: MIT
//! RevealNode: where to scroll to show an element.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Where to scroll to show an element: the boxes inside the viewport
/// that scroll it scrolled there now, and the viewport's place given
/// back for the program to scroll it to.
///
/// SYNOPSIS:
/// ```zig
/// fn RevealNode(hb: *HTMLBase, page: *html.Page, node: *const html.Node, to: *html.ScrollTo) bool
/// ```
///
/// SINCE: 1.6. LVO -152.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: an element of the page's document: a fragment's target,
///   the element the focus went to.
/// - `to`: where to scroll the viewport goes, a null `node`; and in its
///   `damage` where the boxes scrolled changed what is drawn.
///
/// RESULT:
/// True with `to` set; false where the element makes no box.
///
/// BEHAVIOR:
/// Each box that scrolls the element, from the innermost out, is
/// scrolled to show it: its border box with its `scroll-margin`, at the
/// start of the box's scrollport less its `scroll-padding` - at its end
/// or its middle where its `scroll-snap-align` says `end` or `center`
/// -, sideways only as far as shows it, as far as the box may be
/// scrolled, then snapped as its `scroll-snap-type` says. The viewport
/// is not scrolled: its place is in `to`, `HTMLSCROLLF_SMOOTH` where
/// the root's `scroll-behavior` is `smooth`.
/// Since 1.61 its box is taken where it is drawn, as Chrome 158's
/// `scrollIntoView` takes it: through the transforms of the boxes it is
/// in and its own - a `<foreignObject>`'s place in its `<svg>` among
/// them -, the box round its corners, into each box that scrolls it as
/// that lays out what it holds; once that is scrolled, what of it its
/// scrollport shows is what the boxes outside it show. A
/// foreignObject's own box, which cuts off what it holds, is one that
/// scrolls it.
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
/// A box that scrolls inside the viewport is scrolled at once, smooth
/// or not.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ScrollTarget`, `ScrollNode`, `NodeBox`
///
/// EXAMPLES:
/// ```zig
/// // page.html#notes: the element of that id shown.
/// var to: html.ScrollTo = .{};
/// if (hb.RevealNode(page, notes, &to)) {
///     var damage: graphics.Rect = .{};
///     _ = hb.ScrollNode(page, null, to.x, to.y, &damage);
///     redrawAll();
/// }
/// ```
pub fn RevealNode(hb: *HTMLBase, page: *html.Page, node: *const html.Node, to: *html.ScrollTo) bool {
    _ = hb;
    const h = _page.heldOf(page);
    to.* = .{};
    if (node.kind != html.HTML_ELEMENT or engine.tree.rootOf(node) != h.document.node) return false;
    const unit = engine.page_seam.unit;
    const t = h.page.reveal(node) catch return false;
    const found = t orelse return false;
    to.* = .{
        .node = null,
        .x = @divFloor(found.x + unit / 2, unit),
        .y = @divFloor(found.y + unit / 2, unit),
        .flags = if (found.smooth) html.HTMLSCROLLF_SMOOTH else 0,
    };
    if (found.damage) |r| to.damage = .{
        .min_x = @divFloor(r.x, unit),
        .min_y = @divFloor(r.y, unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
    return true;
}
