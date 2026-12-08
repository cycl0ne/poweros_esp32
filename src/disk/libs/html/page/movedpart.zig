// SPDX-License-Identifier: MIT
//! MovedPart: whether the last change moved only the boxes drawn apart
//! as they move.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Whether the last change to a page moved or faded only its boxes that
/// move, drawn apart from the rest (`DrawPageTagList`'s `HDPL_MOVING`):
/// the pieces of the page a program keeps stay as they are.
///
/// SYNOPSIS:
/// ```zig
/// fn MovedPart(hb: *HTMLBase, page: *html.Page, part: *graphics.Rect) bool
/// ```
///
/// SINCE: 1.20. LVO -172.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `part`: where those boxes were and are now, in the page's pixels -
///   the damage the call gave, empty where it answers false.
///
/// RESULT:
/// True where the last `SetNodeState`, `ActivateNode`, `PageKey` or
/// `AnimatePage` changed only how the page's groups that move are moved
/// and faded, and nothing `HDPL_PAGE` or `HDPL_VIEWPORT` draws; false
/// where anything else changed, or nothing did.
///
/// BEHAVIOR:
/// A box whose animations or transitions run, that holds no box that
/// scrolls, is fixed or sticky, is in none fixed to the viewport or
/// sticky in it, and that no group of the page's around it fades, turns
/// or filters, is drawn apart where nothing bound to the viewport, or
/// drawn over that, may be where it lands - in a box that scrolls,
/// anywhere in that box as it is scrolled: `HDPL_PAGE` leaves it out,
/// and `HDPL_MOVING` draws it, from pixels the page keeps of all it
/// holds, moved and faded as it is now. What is drawn after it where it
/// may be is drawn over it, with what is bound (`HDPL_VIEWPORT`) - what
/// the box that scrolls it holds where it is in that box, which scrolls
/// with it. Where a box swept before, as it goes round, is where it is
/// taken to be: what is drawn over it changes no more.
///
/// A frame of an animation of `transform`, `translate`, `rotate`, `scale`
/// or `opacity` - a spinner, a box that fades in - and a `:hover` that
/// changes only those then change only where those boxes are: the
/// program lays down its pieces of the page as they are, draws
/// `HDPL_MOVING` and `HDPL_VIEWPORT` over them within `part`, and draws
/// no piece again.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// The answer is the last call's: a program that makes several - a
/// `:hover` moved, then `:active` - asks after each. `HDPL_MOVING` keeps
/// the pixels of each box that moves, 4 MiB of them for the page at
/// most, until the page is painted again or given back.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DrawPageTagList`, `AnimatePage`, `SetNodeState`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// const next = hb.AnimatePage(page, &damage);
/// var part: graphics.Rect = .{};
/// if (hb.MovedPart(page, &part)) {
///     // The pieces kept laid down within `part`, then:
///     const moving = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
///     _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &part, &moving);
///     // ... and HDPL_VIEWPORT over it.
/// } else {
///     // The pieces in `damage` drawn again.
/// }
/// _ = next;
/// ```
pub fn MovedPart(hb: *HTMLBase, page: *html.Page, part: *graphics.Rect) bool {
    _ = hb;
    const h = _page.heldOf(page);
    part.* = .{};
    if (!h.page.laid or h.page.redrawn != .painted or !h.page.moved_apart) return false;
    part.* = _page.redrawnPart(h);
    return true;
}
