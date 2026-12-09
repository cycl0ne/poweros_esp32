// SPDX-License-Identifier: MIT
//! ResizeNode: a box resized by its resizer.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A box resized by its resizer (`resize`) - pressed, then dragged with
/// the button held - as Blink resizes it.
///
/// SYNOPSIS:
/// ```zig
/// fn ResizeNode(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.44. LVO -192.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `x`, `y`: where the pointer is, in pixels on the page, as
///   `HitPage` takes them; anywhere while a resizer is held.
/// - `how`: `HTMLRS_START` for the press, `HTMLRS_DRAG` for each place
///   the pointer is dragged to after it.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// - `HTMLRS_START`: true where the point is on a box's resizer - where
///   `HitPage` finds `HTMLHP_RESIZER` -, the box held from then on;
///   false elsewhere, none held. `damage` empty.
/// - `HTMLRS_DRAG`: true where the box held was resized, the page laid
///   out again and `damage` all of it; false where nothing changed - no
///   resizer held, the size the same -, `damage` empty.
///
/// BEHAVIOR:
/// As Blink resizes a box (its `PaintLayerScrollableArea::Resize`), the
/// corner of the box held follows the pointer as far from it as it was
/// at the press: the box's border box as large, across and down, as it
/// was at the press and as far again as the pointer moved from there -
/// across the other way where its resizer is on the left, right to
/// left -, in whole pixels, no smaller than its resizer's corner. Only
/// which way it resizes changes: across and down for `both`, across
/// alone for `horizontal`, down alone for `vertical`, `block` and
/// `inline` as its writing mode turns them. The size is written as
/// Chrome writes it, into the element's `style` attribute - `width`
/// and `height` in pixels, less its borders and padding for a
/// `content-box` one, each only where it changes, in place of one there
/// or after the others -, which `GetHTMLAttribute` reads back and the
/// page keeps as the author's. The press gives no element the focus,
/// marks nothing and is not a press on what the box holds: Blink takes
/// it before all.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: lays the page out, as `ActivateNode` does: on a stack as
///   large as `LayoutPage` needs.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// A program asks `HitPage` at a press: where it finds `HTMLHP_RESIZER`,
/// it calls this with `HTMLRS_START` in place of `ActivateNode`, then
/// with `HTMLRS_DRAG` as the pointer moves until the button is let go;
/// over the resizer `Hit.cursor` is the pointer to show. A box with no
/// bars has its resizer over what it holds, the bottom right 15 pixels
/// square of its padding box.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `ActivateNode`, `NodeScroll`, `GetHTMLAttribute`
///
/// EXAMPLES:
/// ```zig
/// // A press on a textarea's resizer, dragged 40 pixels right and down.
/// var hit: html.Hit = .{};
/// if (hb.HitPage(page, x, y, &hit) and hit.part == html.HTMLHP_RESIZER) {
///     _ = hb.ResizeNode(page, x, y, html.HTMLRS_START, &damage);
///     if (hb.ResizeNode(page, x + 40, y + 40, html.HTMLRS_DRAG, &damage)) redraw(damage);
/// }
/// ```
pub fn ResizeNode(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, how: u32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const unit = engine.page_seam.unit;
    const resized = h.page.resizeNode(x *| unit, y *| unit, how) catch {
        damage.* = _page.whole(h);
        return how == html.HTMLRS_DRAG;
    };
    if (resized and how == html.HTMLRS_DRAG) damage.* = _page.whole(h);
    return resized;
}
