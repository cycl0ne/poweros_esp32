// SPDX-License-Identifier: MIT
//! NodeScroll: where a box that scrolls, or the viewport, is scrolled to.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Where a box that scrolls what it holds, or the viewport, is scrolled
/// to, and how far it may be.
///
/// SYNOPSIS:
/// ```zig
/// fn NodeScroll(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, scroll: *html.Scroll) bool
/// ```
///
/// SINCE: 1.2. LVO -120.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: the element whose box scrolls; null for the viewport.
/// - `scroll`: where it goes, in pixels.
///
/// RESULT:
/// True with `scroll` set; false, and `scroll` all 0, where `node` makes
/// no box that scrolls on the page, or the page is not laid out.
///
/// BEHAVIOR:
/// `x` and `y` are how far it is scrolled, as `ScrollNode` takes them,
/// `most_x` and `most_y` the most it may be - 0 along a side it is not
/// scrolled along -; `view_width` and `view_height` what is seen of what
/// it holds at once, its scrollport - its padding box less its scroll
/// bars -, and `width` and `height` how far what it holds reaches, its
/// scrollable overflow, no less than the scrollport; `view_x` and
/// `view_y` where the scrollport is on the page as it is drawn now,
/// moved as the boxes it is in are scrolled. For the viewport, the size
/// it was laid out for, the page's size, and where it is scrolled to.
/// Since 1.44 `track_v` and `track_h` are how long its bars' tracks
/// are: as what is seen, but shorter by its resizer's corner beside a
/// bar alone (`HTMLHP_RESIZER`), which starts the horizontal one where
/// the corner is on the left.
///
/// A box, or a page, that starts at its right - in `vertical-rl`, or
/// read right to left - has its scroll origin at its right end (since
/// 1.25): what it holds reaches left from there, and `x` 0 is its left
/// end. It is laid out scrolled to its origin, at `most_x`; so is the
/// viewport after the page's first layout, which a program that keeps
/// its own scroll position takes from here. A later layout keeps the
/// viewport on what it showed, as the page grows or shrinks leftwards.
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
/// What a program drawing scroll bars of its own reads - the page draws
/// a box's own, in its `scrollbar-color` and `scrollbar-width`: a thumb
/// is as long, of its track (`track_v`), as `view_height` is of
/// `height`, and as far along it as `y` is of `most_y`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ScrollNode`, `HitPage`, `PageSize`
///
/// EXAMPLES:
/// ```zig
/// var s: html.Scroll = .{};
/// if (hb.NodeScroll(page, hit.scroller, &s) and s.most_y > 0) {
///     // A page down: what is seen, less a line.
///     _ = hb.ScrollNode(page, hit.scroller, s.x, s.y + @as(i32, @intCast(s.view_height)) - 16, &damage);
/// }
/// ```
pub fn NodeScroll(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, scroll: *html.Scroll) bool {
    _ = hb;
    const h = _page.heldOf(page);
    scroll.* = .{};
    if (node) |n| {
        if (n.kind != html.HTML_ELEMENT) return false;
        if (engine.tree.rootOf(n) != h.document.node) return false;
    }
    const s = h.page.nodeScroll(node) orelse return false;
    const unit = engine.page_seam.unit;
    scroll.* = .{
        .x = @divFloor(s.x, unit),
        .y = @divFloor(s.y, unit),
        .most_x = @divFloor(s.most_x, unit),
        .most_y = @divFloor(s.most_y, unit),
        .view_width = @intCast(@max(0, @divFloor(s.view_width, unit))),
        .view_height = @intCast(@max(0, @divFloor(s.view_height, unit))),
        .width = @intCast(@max(0, _page.pixelsUp(s.width))),
        .height = @intCast(@max(0, _page.pixelsUp(s.height))),
        .view_x = @divFloor(s.view_x, unit),
        .view_y = @divFloor(s.view_y, unit),
        .track_v = @intCast(@max(0, @divFloor(s.track_v, unit))),
        .track_h = @intCast(@max(0, @divFloor(s.track_h, unit))),
    };
    return true;
}
