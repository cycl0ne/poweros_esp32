// SPDX-License-Identifier: MIT
//! SetBarState: a part of a box's scroll bars under the pointer or
//! pressed.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A part of the scroll bars of a box in the page given a state - under
/// the pointer, pressed - as a program's pointer goes over them, drawn
/// as Chrome draws its own.
///
/// SYNOPSIS:
/// ```zig
/// fn SetBarState(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, part: u32, state: u32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.49. LVO -196.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: the element whose box scrolls - `Hit.scroller` -; null,
///   the viewport, whose bars a program draws itself, does nothing.
/// - `part`: the part of its bars (`HTMLHP_*`) - its thumbs, its arrow
///   buttons, its tracks -, as `HitPage` finds it; `HTMLHP_CONTENT`
///   with `HTMLBS_NONE` for all of them at once.
/// - `state`: `HTMLBS_NONE`, `HTMLBS_HOVER` or `HTMLBS_PRESSED`.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True where the bars look otherwise for it - a thumb or an arrow
/// pressed or let go -, `damage` the bar it is on where it is drawn now,
/// both where the one let go was on the other; false where nothing
/// drawn changed, `damage` empty.
///
/// BEHAVIOR:
/// A box's bars have one part under the pointer and one pressed, as
/// Blink's `Scrollbar` keeps them: `HTMLBS_HOVER` makes `part` the one
/// under the pointer, `HTMLBS_PRESSED` the one pressed, `HTMLBS_NONE`
/// it neither. A thumb or an arrow pressed is drawn as Chrome draws it
/// held: Chrome's own grey darker (#636363 for #8B8B8B; #D1D1D1 for the
/// dark scheme's #9F9F9F), a page's own `scrollbar-color` blended
/// towards white where it is dark and towards #202124 where not, until
/// the two stand 1.8 to 1 apart in contrast. A part under the pointer
/// is drawn as it is by itself, as Chrome's own bars are; a track
/// pressed too. The states last until set again, or the page is laid
/// out again.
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
/// A program that scrolls a box by its bars - `HitPage` finding a
/// thumb, an arrow (`HTMLHP_ARROW_UP` and the others) or a track -
/// sets the part pressed at the press and `HTMLBS_NONE` when the button
/// is let go. Chrome's arrow scrolls a line - 40 pixels - at the press,
/// then again every 50 milliseconds from 250 on while it is held, the
/// thumb follows the pointer, a track's press goes a page: seven
/// eighths of what is seen.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `NodeScroll`, `ScrollNode`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// var hit: html.Hit = .{};
/// if (hb.HitPage(page, x, y, &hit) and hit.part == html.HTMLHP_ARROW_DOWN) {
///     var damage: graphics.Rect = .{};
///     if (hb.SetBarState(page, hit.scroller, hit.part, html.HTMLBS_PRESSED, &damage)) redraw(damage);
/// }
/// ```
pub fn SetBarState(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, part: u32, state: u32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const n = node orelse return false;
    if (n.kind != html.HTML_ELEMENT) return false;
    if (engine.tree.rootOf(n) != h.document.node) return false;
    const unit = engine.page_seam.unit;
    const r = h.page.setBarState(n, part, state) orelse return false;
    damage.* = .{
        .min_x = @divFloor(r.x, unit),
        .min_y = @divFloor(r.y, unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
    return true;
}
