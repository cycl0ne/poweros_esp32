// SPDX-License-Identifier: MIT
//! DrawPageTagList: a part of a page drawn, the part of it asked for.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const utility = sdk.utility;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const drawpage = @import("drawpage.zig");

/// The part `area` of a page drawn into a RastPort, as `DrawPage` draws
/// it - all of it, or only what scrolls with the page, or only what is
/// bound to the viewport.
///
/// SYNOPSIS:
/// ```zig
/// fn DrawPageTagList(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect, tags: ?[*]const utility.TagItem) bool
/// ```
///
/// SINCE: 1.15. LVO -164.
///
/// INPUTS:
/// - `page`, `rp`, `x`, `y`, `area`: as `DrawPage` takes them.
/// - `tags`:
///   - `HDPA_Layer` (`HDPL_*`): what is drawn. `HDPL_ALL`, the default,
///     is the whole page, as `DrawPage` draws it. `HDPL_PAGE` is what
///     scrolls with the page: all of it but what is bound to the
///     viewport - a box `fixed` to it, a box `sticky` in it rather than
///     in a box that scrolls, a background fixed to it -, and what
///     those hold, and what is drawn over them. `HDPL_VIEWPORT` is what
///     is bound, where the viewport is now (`ScrollNode` with a null
///     node), and since 1.18 what scrolls with the page but is drawn
///     over it where it may be, drawn over what is in the RastPort.
///
/// RESULT:
/// True where it was drawn; false, and nothing drawn, where the page may
/// not be drawn in parts. `HDPL_ALL` is always drawn.
///
/// BEHAVIOR:
/// The two parts together are the page: `HDPL_PAGE` drawn and
/// `HDPL_VIEWPORT` over it make the pixels `HDPL_ALL` makes. What
/// `HDPL_PAGE` draws does not depend on where the viewport is, and may
/// be drawn in pieces of any size, each on its own - a program keeps the
/// pieces as pixels, lays them down again as the viewport is scrolled
/// and draws only those that come into view, then the viewport's part
/// over them.
///
/// What is drawn after what is bound to the viewport and can be where
/// that is, at any scroll, is drawn over it: since 1.18 it goes with it
/// into the viewport's part, in the order the page draws them, and so
/// does what is drawn after that and can be where it is - a group, an
/// opacity or a transform of the page's, whole. A box fixed to the
/// viewport may be anywhere down the page, a sticky one anywhere in its
/// containing block, and what a box that scrolls holds anywhere in that
/// box; each is taken where it may be on its own. A page's header fixed
/// at its top with a `z-index`, the page's own header drawn over a box
/// fixed under it, a contents kept in its own column by `position:
/// sticky` beside the text and a box moved over that column are each
/// drawn in parts so. Before 1.18 a page with anything drawn over what
/// is bound was drawn whole.
///
/// A page may not be drawn in parts where what is bound is in a group of
/// the page's that does something to what it holds (an opacity, a
/// filter, a transform, a clip path or a mask of a box it is in): that
/// is of the whole group; and where anything on the page reads what is
/// drawn under it (`backdrop-filter`, `mix-blend-mode`, as GitHub's
/// pages do): near a piece's edge it would read past it, and in the
/// viewport's part it would read that part, not what the RastPort holds
/// under it. A page with nothing bound to the viewport may be drawn in
/// parts where nothing reads what is under it; its viewport part is
/// nothing. More than 64 stretches drawn over what is bound, or groups
/// more than 64 deep, and the page is drawn whole.
///
/// CONTEXT:
/// - Waits: no, as `DrawPage`.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None; the RastPort is the caller's.
///
/// NOTES:
/// Whether a page may be drawn in parts holds till it is laid out or
/// painted again (`LayoutPage`, `SetNodeState`, `AnimatePage` ...).
/// `ScrollNode` with a null node damages the whole viewport for a
/// program that draws the page whole; one that keeps the page's part
/// draws only the viewport's part again.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DrawPage`, `ScrollNode`, `LayoutPage`
///
/// EXAMPLES:
/// ```zig
/// // A piece of 256 by 256 pixels kept, then the view put together.
/// const piece = graphics.Rect{ .min_x = 0, .min_y = 512, .max_x = 256, .max_y = 768 };
/// const page_part = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
/// if (hb.DrawPageTagList(page, tile_rp, 0, -512, &piece, &page_part)) {
///     // ... the pieces laid into the view's picture, then:
///     const over = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
///     _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &view, &over);
/// } else hb.DrawPage(page, view_rp, -view_x, -view_y, &view);
/// ```
pub fn DrawPageTagList(hb: *HTMLBase, page: *html.Page, rp: *graphics.RastPort, x: i32, y: i32, area: *const graphics.Rect, tags: ?[*]const utility.TagItem) bool {
    _ = hb;
    var part: drawpage.Part = .all;
    var walk = _base.Tags{ .at = tags };
    while (walk.next()) |t| switch (t.tag) {
        html.HDPA_Layer => part = switch (t.data) {
            html.HDPL_PAGE => .page,
            html.HDPL_VIEWPORT => .viewport,
            else => .all,
        },
        else => {},
    };
    return drawpage.drawPart(page, rp, x, y, area, part);
}
