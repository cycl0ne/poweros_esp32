// SPDX-License-Identifier: MIT
//! NodeBox: where an element is on a page.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const pixels = _page.pixels;

/// Where an element is on a page, as a browser's
/// `getBoundingClientRect` has it.
///
/// SYNOPSIS:
/// ```zig
/// fn NodeBox(hb: *HTMLBase, page: *html.Page, node: *const html.Node, box: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.1. LVO -100.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: an element of the page's document.
/// - `box`: where its place goes.
///
/// RESULT:
/// True with `box` filled, in the page's pixels; false where the
/// element makes no box - `display: none`, `display: contents`, in a
/// `<head>` - or the page is not laid out.
///
/// BEHAVIOR:
/// A block's or an inline block's border box; for an inline element,
/// its parts on every line joined - each the height of its font with
/// its paddings and borders -, with the blocks that split it, where it
/// holds any, in between. The ellipsis a line ends with - a clamp's,
/// `text-overflow`'s - is one of those parts where it is put after
/// what the element holds and neither the element nor one between has
/// a background, border, padding, margin, outline or position of its
/// own, as Chrome measures it; a `<br>` that ends such a line has that
/// ellipsis's box, and none elsewhere (since 1.56). Lines a
/// `line-clamp` hides are none. The edges fall on whole pixels as a
/// browser puts them when it draws.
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
/// What a program scrolls to for an anchor - `#top` - is the top of
/// this box.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `FindHTMLElement`
///
/// EXAMPLES:
/// ```zig
/// const target = hb.FindHTMLElement(document, "notes") orelse return;
/// var box: graphics.Rect = .{};
/// if (hb.NodeBox(page, target, &box)) scrollTo(box.min_y);
/// ```
pub fn NodeBox(hb: *HTMLBase, page: *html.Page, node: *const html.Node, box: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    const r = h.page.nodeBox(node) orelse return false;
    box.* = .{
        .min_x = pixels(r.x),
        .min_y = pixels(r.y),
        .max_x = pixels(r.x + r.width),
        .max_y = pixels(r.y + r.height),
    };
    return true;
}
