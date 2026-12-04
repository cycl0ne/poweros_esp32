// SPDX-License-Identifier: MIT
//! ScrollTarget: what a wheel or a key scrolls at a point, and where to.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// What a wheel or a key scrolling by (`dx`, `dy`) at (`x`, `y`) scrolls,
/// and where to: the place the program then scrolls it to.
///
/// SYNOPSIS:
/// ```zig
/// fn ScrollTarget(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, dx: i32, dy: i32, to: *html.ScrollTo) bool
/// ```
///
/// SINCE: 1.6. LVO -148.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `x`, `y`: the point, in pixels on the page, as `HitPage` takes it.
/// - `dx`, `dy`: how far the user scrolls, in pixels: right and down
///   more than 0, left and up less.
/// - `to`: the box to scroll and where to goes.
///
/// RESULT:
/// True with `to` set; false where nothing at the point may be
/// scrolled that way.
///
/// BEHAVIOR:
/// The innermost box that scrolls at the point - `HitPage`'s
/// `scroller` -, or the viewport. One the user may not scroll along an
/// axis (`overflow: hidden`), or that is at its end, lets the scroll go
/// on to the box that scrolls it in turn, up to the viewport, unless
/// its `overscroll-behavior` there is `contain` or `none`. Where the
/// box goes is snapped as its `scroll-snap-type` says (CSS Scroll Snap
/// 1): to the place one of its snap areas' `scroll-snap-align` makes it
/// nearest where it would go, past where it is that way - at once where
/// it is `mandatory`, within a third of the scrollport by `proximity`
/// -, a snap area that says `scroll-snap-stop: always` not passed; with
/// its `scroll-padding` and the areas' `scroll-margin`.
/// `HTMLSCROLLF_SMOOTH` where its `scroll-behavior` is `smooth`.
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
/// It scrolls nothing: the program does, by `ScrollNode`, at once or a
/// little at a time for `HTMLSCROLLF_SMOOTH`. `overscroll-behavior`'s
/// bounce at the end is the program's; a snap's block axis is taken as
/// the vertical one.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ScrollNode`, `RevealNode`, `HitPage`
///
/// EXAMPLES:
/// ```zig
/// // The wheel turned down three lines at the pointer.
/// var to: html.ScrollTo = .{};
/// if (hb.ScrollTarget(page, px, py, 0, 48, &to)) {
///     var damage: graphics.Rect = .{};
///     if (hb.ScrollNode(page, to.node, to.x, to.y, &damage)) redraw(damage);
/// }
/// ```
pub fn ScrollTarget(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, dx: i32, dy: i32, to: *html.ScrollTo) bool {
    _ = hb;
    const h = _page.heldOf(page);
    to.* = .{};
    const unit = engine.page_seam.unit;
    const t = h.page.scrollTarget(x *| unit +| unit / 2, y *| unit +| unit / 2, dx *| unit, dy *| unit) catch return false;
    const found = t orelse return false;
    to.* = .{
        .node = found.node,
        .x = @divFloor(found.x + unit / 2, unit),
        .y = @divFloor(found.y + unit / 2, unit),
        .flags = if (found.smooth) html.HTMLSCROLLF_SMOOTH else 0,
    };
    return true;
}
