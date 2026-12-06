// SPDX-License-Identifier: MIT
//! PageStale: whether parts of a page came near the view and wait to be
//! laid out, or a scroll moved the timelines of its animations.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Whether parts of the page with `content-visibility: auto` came near
/// the view since it was laid out, and wait to be laid out; or a scroll
/// moved what an animation on a scroll or view timeline shows (since
/// 1.14).
///
/// SYNOPSIS:
/// ```zig
/// fn PageStale(hb: *HTMLBase, page: *const html.Page) bool
/// ```
///
/// SINCE: 1.10. LVO -156.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
///
/// RESULT:
/// True where `ScrollNode` moved the viewport, or a box that scrolls,
/// so that a part skipped came near the view, or an animation on a
/// scroll or view timeline is somewhere else in its range; false where
/// none did, and for a page not laid out.
///
/// BEHAVIOR:
/// A box with `content-visibility: auto` far from the view is laid out
/// as its `contain-intrinsic-size` makes it, and what it holds is
/// neither laid out, nor drawn, nor found (CSS Contain 2's 4.1). Within
/// half the viewport's height and width of the view - and of the
/// scrollport of a box that scrolls it -, or holding the element with
/// the focus or the target, it is near, and `LayoutPage` lays out what
/// it holds; from then on for the page's life. `ScrollNode` lays out
/// nothing: it finds where a part skipped comes near, and the page is
/// stale. `LayoutPage` at the size the page has lays it out then
/// without styling the page again, and keeps the view on what it shows
/// where parts above it grew: the program reads `PageSize` and where
/// the viewport is (`NodeScroll` for no node) again after it.
///
/// An animation whose `animation-timeline` is `scroll()`, `view()` or a
/// timeline's name runs through its range as its scroller is scrolled
/// (CSS Scroll-driven Animations 1). `ScrollNode` takes where each such
/// animation is then, and the page is stale where one shows something
/// else; `LayoutPage` at the size the page has styles those elements
/// again - painting the page again where only what is drawn changed -
/// and lays nothing else out (since 1.14).
///
/// A program that lays the page out on a process of its own, and moves
/// the view on a task that may not, asks after a scroll, and has the
/// page laid out where it is stale - a part shows as large as its
/// `contain-intrinsic-size` until then, as in a browser.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// None.
///
/// BUGS:
/// A part once near stays laid out while the page lives; a browser
/// skips it again once it is far.
///
/// SEE ALSO:
/// `ScrollNode`, `LayoutPage`, `PageSize`, `NodeScroll`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// _ = hb.ScrollNode(page, null, 0, top, &damage);
/// if (hb.PageStale(page)) _ = hb.LayoutPage(page, width, height);
/// ```
pub fn PageStale(hb: *HTMLBase, page: *const html.Page) bool {
    _ = hb;
    const h = _page.heldOfConst(page);
    return h.page.isStale();
}
