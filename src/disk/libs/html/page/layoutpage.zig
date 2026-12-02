// SPDX-License-Identifier: MIT
//! LayoutPage: a page laid out for a viewport.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A page styled and laid out for a viewport of `width` by `height`
/// pixels.
///
/// SYNOPSIS:
/// ```zig
/// fn LayoutPage(hb: *HTMLBase, page: *html.Page, width: u32, height: u32) i32
/// ```
///
/// SINCE: 1.1. LVO -84.
///
/// INPUTS:
/// - `page`: what `CreatePageTagList` made.
/// - `width`, `height`: the viewport, in pixels: what the page's root
///   is as wide as, and what `vw`, `vh` and media queries are asked of.
///
/// RESULT:
/// `HTML_OK`, or `HTMLERR_NOMEM` - the page then has nothing to draw
/// and nothing to ask of until it is laid out again.
///
/// BEHAVIOR:
/// Every element is styled by the cascade, through css.library, and
/// made the boxes CSS makes of it; then the boxes are laid out - blocks
/// down the page in normal flow, their margins collapsing, the text in
/// lines broken where Unicode lets them, each line put at its side -
/// and what is drawn listed in the order CSS paints it. Each call styles
/// the document as it is then, so a program that changed it - a node
/// put in, an attribute set - lays the page out again to show the
/// change.
///
/// CONTEXT:
/// - Waits: yes, for a font to be loaded, and for font.prefs to be
///   read for the generic families.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page and
///   its document.
/// - Process: a Process, for the fonts that load from the disk.
///
/// OWNERSHIP:
/// What it lays out is the page's.
///
/// NOTES:
/// Floats, positioned boxes, tables, flex and grid come with later
/// revisions; until then each is laid out as a block in normal flow.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreatePageTagList`, `PageSize`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// if (hb.LayoutPage(page, window_width, window_height) != html.HTML_OK) return error.NoMemory;
/// var width: u32 = 0;
/// var height: u32 = 0;
/// hb.PageSize(page, &width, &height);
/// ```
pub fn LayoutPage(hb: *HTMLBase, page: *html.Page, width: u32, height: u32) i32 {
    _ = hb;
    const h = _page.heldOf(page);
    h.page.layOut(width, height) catch return html.HTMLERR_NOMEM;
    return html.HTML_OK;
}
