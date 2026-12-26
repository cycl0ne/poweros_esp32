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
/// What is painted over the rest is found first: a box positioned or
/// floated over the flow, a higher `z-index` over a lower one (since
/// 1.2). Only what is shown is found: not what a box cuts off
/// (`overflow`), and what a box that scrolls holds where it is scrolled
/// to (`ScrollNode`), a box `fixed` to the viewport where the viewport
/// is; not a box hidden (`visibility`), nor one that `pointer-events:
/// none` lets the pointer through - what is beneath it is found.
/// `hit.place` is the place in the text the point is nearest on the
/// line it is at, or nearest it: a text node and the byte of it a
/// character starts at, as its white space is in the document, so that
/// a selection dragged from there begins between the two characters
/// the pointer is between; its node is null where the line has no
/// text. Generated content - a list's marker, `::before` and `::after`
/// - is no place. `hit.link` is the `<a>` with an `href` the element
/// is in, null for none.
///
/// Since 1.2, `hit.scroller` is the element of the innermost box that
/// scrolls the point is over, null where it is only the viewport; and
/// `hit.part` what of the page the point is on: `HTMLHP_CONTENT`, or a
/// part of `hit.scroller`'s scroll bars, which the page draws -
/// `HTMLHP_TRACK_V` and `HTMLHP_THUMB_V` for the vertical one,
/// `HTMLHP_TRACK_H` and `HTMLHP_THUMB_H` for the horizontal one,
/// `HTMLHP_CORNER` where the two meet.
/// Since 1.44, `HTMLHP_RESIZER` where the point is on the resizer of a
/// box that may be resized (`resize`, a textarea's): the corner of its
/// padding box where its bars meet - bottom right, bottom left right to
/// left -, as thick as the bar it has, which it shortens, 15 pixels
/// square with none, over what the box holds; found before what it is
/// over, as Blink takes a press there before all. `hit.scroller` is the
/// box's element, `hit.cursor` the pointer Blink shows there
/// (`ns_resize`, `ew_resize`, `se_resize`, `sw_resize`), and
/// `ResizeNode` what a press there does.
/// Since 1.49 the bars are Chrome's own, an arrow button at each end:
/// `HTMLHP_ARROW_UP` and `HTMLHP_ARROW_DOWN` at the top and the bottom
/// of the vertical one, `HTMLHP_ARROW_LEFT` and `HTMLHP_ARROW_RIGHT` at
/// the ends of the horizontal one - 18 pixels long, 12 on a thin bar -,
/// the track between them; the thumb is found the bar across, as in
/// Chrome, though drawn thinner. `SetBarState` draws the part pressed.
/// Since 1.59 a box a transform moves - `transform`, `translate`,
/// `rotate`, `scale`, a `perspective`, its own or one it is in - is
/// found where it is drawn: within its turned corners, not where it was
/// laid out, a point inside the box round its corners but outside them
/// on what is beneath; `hit.place` where the point is on its turned
/// lines. So is what a `<foreignObject>` holds, through what places it
/// in its `<svg>` and within what cuts it off there; the
/// foreignObject's own area, where it holds nothing, is the
/// foreignObject, and what an `<svg>` draws of its own the `<svg>`.
/// Since 1.61 what a foreignObject holds is found in SVG's order, as
/// Chrome 158 finds it: not where a graphic the svg draws after it is
/// over it - by that graphic's alpha there -, nor past a clip by `url()`
/// of an SVG element around it; the `<svg>` is found there.
/// Since 1.78, on a page made with `HPA_ScrollParts`, a scroll marker
/// under the point is `HTMLHP_SCROLL_MARKER` and a scroll button
/// `HTMLHP_SCROLL_BUTTON_BLOCK_START`, `_INLINE_START`, `_INLINE_END`
/// or `_BLOCK_END`, `hit.node` the element they are of; a press there is
/// the content's still (`ActivateNode`). Without it they are
/// `HTMLHP_CONTENT`.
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
/// A press on a scroll bar is the program's too: a thumb dragged, the
/// track pressed a page on, with `NodeScroll` and `ScrollNode`; the
/// wheel scrolls `hit.scroller`, the viewport where it is null or
/// scrolled as far as it goes.
///
/// BUGS:
/// Where an `<svg>`'s graphic is over what a `<foreignObject>` holds,
/// the point finds the `<svg>`, where Chrome finds the graphic's
/// element (since 1.61; until then it found what the foreignObject
/// holds). What
/// spills out of a foreignObject past an `<svg>` of `overflow:
/// visible` is found as far as it is drawn; Chrome finds it only
/// within the svg's box and its foreignObjects' own.
///
/// SEE ALSO:
/// `PageText`, `NodeBox`, `ScrollNode`, `NodeScroll`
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
    hit.* = h.page.hitDeep(x * unit + unit / 2, y * unit + unit / 2) orelse return false;
    // A scroll marker or button by its own part, for a program that
    // asked for them (`HPA_ScrollParts`, since 1.78).
    if (h.scroll_parts and hit.part == html.HTMLHP_CONTENT) if (h.page.hit_scroll) |f| {
        hit.part = switch (f.pseudo) {
            .scroll_marker, .column_scroll_marker => html.HTMLHP_SCROLL_MARKER,
            .scroll_button_block_start => html.HTMLHP_SCROLL_BUTTON_BLOCK_START,
            .scroll_button_inline_start => html.HTMLHP_SCROLL_BUTTON_INLINE_START,
            .scroll_button_inline_end => html.HTMLHP_SCROLL_BUTTON_INLINE_END,
            .scroll_button_block_end => html.HTMLHP_SCROLL_BUTTON_BLOCK_END,
            else => hit.part,
        };
    };
    return true;
}
