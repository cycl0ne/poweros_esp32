// SPDX-License-Identifier: MIT
//! PointPage: the pointer over a page, and the look of the page's own
//! controls under it.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The pointer told the page as it moves over it: what it is over of the
/// controls the page draws itself - a `<video>`'s or an `<audio>`'s -
/// drawn as Chrome draws it under the pointer.
///
/// SYNOPSIS:
/// ```zig
/// fn PointPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, damage: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.62. LVO -200.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `x`, `y`: where the pointer is, in pixels on the page, as `HitPage`
///   takes them; (-1, -1) where it left the page.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// True where what is drawn changed, `damage` the parts whose look
/// changed - a button's circle, a thumb, the row of buttons an opened
/// volume slider moved -, where they were and are, not the whole of the
/// element; false where nothing drawn changed, `damage` empty.
///
/// BEHAVIOR:
/// The media elements with controls (`controls`) the page plays
/// (`HPA_Media`) keep the part of their controls the pointer is over,
/// drawn as Chrome 159 draws it: behind a button that does something -
/// the play, full screen and more buttons - a dark circle, a video's 36
/// pixels across at rgba(32, 33, 36, 0.71), an audio's 32 at 0.06; the
/// timeline's thumb, 12 across, where the film is, shown only while the
/// pointer is over it; over the mute button of a film with sound, the
/// volume slider opened at its left - 52 pixels, on a pill as dark as a
/// button's circle under both, the parts beside it moved as Chrome's
/// row moves them -, its thumb shown while the pointer is on the
/// slider. The slider stays open while the pointer is over it or the
/// mute button, and after a press on either while the element has the
/// focus, until a press elsewhere. A press on it (`ActivateNode`) sets
/// the volume where the thumb's middle falls and unmutes the element; a
/// press held and dragged goes on setting it. In the list of captions
/// the overflow menu opens, the row the pointer was last over is marked.
/// The pointer leaving an element - over another, or (-1, -1) - takes
/// what it was over away. Controls hidden while their film plays keep
/// what is under the pointer for when they are shown again; nothing is
/// drawn otherwise till then. A page without media elements with
/// controls answers at once.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do, on a stack as deep as `DrawPage`'s: what
///   changed is painted again.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// A program calls it as the pointer moves over the page - with
/// `SetNodeState`'s `HTMLSTATE_HOVER` for the element under it, which
/// shows a playing film's controls -, and with (-1, -1) as it leaves.
/// `HitPage` finds the element; this finds the part of its controls,
/// which `HitPage` does not tell.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `HitPage`, `SetNodeState`, `ActivateNode`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// if (hb.PointPage(page, x, y, &damage)) redraw(damage);
/// // The pointer gone from the page:
/// if (hb.PointPage(page, -1, -1, &damage)) redraw(damage);
/// ```
pub fn PointPage(hb: *HTMLBase, page: *html.Page, x: i32, y: i32, damage: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const unit = engine.page_seam.unit;
    // Off the page: a point no box holds. On it, the middle of the
    // pixel, as `HitPage` takes it.
    const off = x < 0 and y < 0;
    const px: i32 = if (off) -(1 << 20) else x *| unit +| unit / 2;
    const py: i32 = if (off) -(1 << 20) else y *| unit +| unit / 2;
    const r = (h.page.point(px, py) catch {
        damage.* = _page.whole(h);
        return true;
    }) orelse return false;
    damage.* = .{
        .min_x = @divFloor(r.x, unit),
        .min_y = @divFloor(r.y, unit),
        .max_x = _page.pixelsUp(r.x + r.width),
        .max_y = _page.pixelsUp(r.y + r.height),
    };
    return true;
}
