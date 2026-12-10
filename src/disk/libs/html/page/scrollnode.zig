// SPDX-License-Identifier: MIT
//! ScrollNode: a box that scrolls, or the viewport, scrolled.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A box that scrolls what it holds, or the viewport, scrolled.
///
/// SYNOPSIS:
/// ```zig
/// fn ScrollNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.2. LVO -116.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: the element whose box scrolls - one whose `overflow` is
///   `auto`, `scroll` or `hidden` -; null for the viewport.
/// - `x`, `y`: where it is scrolled to, in pixels: how far what it holds
///   is moved to the left and up, 0 its start.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True with `damage` set where it moved; false where it was there
/// already, or `node` makes no box that scrolls on the page.
///
/// BEHAVIOR:
/// It is held to its content: from 0 to how far its scrollable
/// overflow reaches past its scrollport - its padding box less its
/// scroll bars -, along a side it may be scrolled at all. `DrawPage` and
/// `HitPage` take what it holds as moved that far: `damage` is its
/// scrollport and its scroll bars as they are drawn now. Where the page
/// is laid out again - a new size, `SetNodeState` - each box keeps where
/// its element was scrolled to, held to its new content.
///
/// The viewport is the window the page is shown in: the program draws
/// the part of the page it shows itself (`DrawPage`), and tells the
/// page where that is with a null `node`, so that a box `fixed` to the
/// viewport stays where it is in it, and one `sticky` to it keeps to it.
/// Its `damage` is the whole viewport where it is now. A page laid out
/// again keeps the viewport where it was, held to the page as large as
/// it is then.
///
/// Since 1.10 it lays nothing out: where the viewport or a box moved so
/// that a part with `content-visibility: auto` whose contents are
/// skipped comes near the view, the page is stale (`PageStale`), and
/// `LayoutPage` at the size it has lays that part out. Since 1.14 it
/// styles nothing either: where it moved an animation on a scroll or
/// view timeline on in its range, the page is stale, and `LayoutPage`
/// at the size it has styles that element again.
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
/// Where a box is scrolled to is given as a browser's `scrollLeft` and
/// `scrollTop` are, but for a box laid out right to left, which is
/// scrolled by 0 at its start - its right - here, and by more to its
/// left. `NodeScroll` says how far a box may be scrolled; `HitPage`
/// which box is under the pointer and which part of its scroll bars.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NodeScroll`, `HitPage`, `DrawPage`, `LayoutPage`
///
/// EXAMPLES:
/// ```zig
/// // The wheel turned over a page: the box under the pointer scrolled
/// // three lines down.
/// var hit: html.Hit = .{};
/// var s: html.Scroll = .{};
/// if (hb.HitPage(page, px, py, &hit) and hb.NodeScroll(page, hit.scroller, &s)) {
///     var damage: graphics.Rect = .{};
///     if (hb.ScrollNode(page, hit.scroller, s.x, s.y + 48, &damage)) redraw(damage);
/// }
/// ```
pub fn ScrollNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    if (node) |n| {
        if (n.kind != html.HTML_ELEMENT) return false;
        if (engine.tree.rootOf(n) != h.document.node) return false;
    }
    const unit = engine.page_seam.unit;
    const area = h.page.scrollNode(node, x *| unit, y *| unit) catch return false;
    const r = area orelse return false;
    damage.* = .{
        .min_x = @divFloor(r.x, unit),
        .min_y = @divFloor(r.y, unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
    return true;
}
