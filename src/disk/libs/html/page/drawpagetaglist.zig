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
///     those hold, and what is drawn over them; since 1.20 without the
///     boxes that move (`HDPL_MOVING`). `HDPL_VIEWPORT` is what is
///     bound, where the viewport is now (`ScrollNode` with a null node),
///     and since 1.18 what scrolls with the page but is drawn over it
///     where it may be, drawn over what is in the RastPort. `HDPL_MOVING`
///     (since 1.20) is the boxes that move, as they are now, over what
///     is in the RastPort.
///
/// RESULT:
/// True where it was drawn; false, and nothing drawn, where the page may
/// not be drawn in parts. `HDPL_ALL` is always drawn.
///
/// BEHAVIOR:
/// The parts together are the page: `HDPL_PAGE` drawn, `HDPL_MOVING`
/// over it and `HDPL_VIEWPORT` over that make the pixels `HDPL_ALL`
/// makes. What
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
/// Since 1.20 a box whose animations or transitions run is drawn apart,
/// in `HDPL_MOVING`, where it may be (`MovedPart` says where): from
/// pixels the page keeps of all it holds, unturned, drawn the first time
/// it is asked for, moved and faded as it is now. A frame that only
/// turns, moves or fades it changes nothing `HDPL_PAGE` draws - a
/// spinner, a box that slides in, a card that grows as the pointer is
/// over it draw no piece of the page again. Before 1.20 such a frame
/// drew the pieces it touched again, and a program that draws
/// `HDPL_PAGE` and `HDPL_VIEWPORT` alone now leaves those boxes out.
///
/// A page may not be drawn in parts where what is bound is in a group of
/// the page's that does something to what it holds (an opacity, a
/// filter, a transform, a clip path or a mask of a box it is in): that
/// is of the whole group; and where what reads what is drawn under it
/// (`backdrop-filter`, `mix-blend-mode`) is bound or drawn over what is:
/// in the viewport's part it would read that part, not what the RastPort
/// holds under it. Since 1.20 a page that reads what is under a box in
/// what scrolls with it - GitHub's pages, three buttons in their header
/// with a frosted glass - is drawn in parts: `HDPL_PAGE` draws a piece
/// as far round as such a box reads, so that near the piece's edge it
/// reads what the page drawn whole has, and on such a page what is bound
/// is in no group of the page's at all. Before 1.20 such a page was
/// drawn whole. A page with nothing bound to the viewport, drawn over
/// what is, or moving, has a viewport part of nothing. More than 64 stretches drawn over what is bound, or groups
/// more than 64 deep, and the page is drawn whole.
///
/// Since 1.23 several tasks may draw one page at once, `HDPL_PAGE` and
/// `HDPL_VIEWPORT` - a program draws the pieces it keeps on the other
/// cores (exec's `PostWork`), each into a RastPort of its own -, while
/// the page is held from changes: no task lays it out, works it, marks
/// it, scrolls it or shows a frame of it meanwhile. A drawing only reads
/// the page: what it would make the first time - vector.library opened,
/// the outlines a stroked text or a text in colour is drawn from - is
/// made as the page is painted, and a picture turned back is made once,
/// under a lock of the page's. Each task's pieces have the pixels one
/// task drawing them all would draw. `HDPL_MOVING` keeps the layers it
/// draws, and stays one task's at a time.
///
/// CONTEXT:
/// - Waits: no, as `DrawPage`.
/// - Interrupts: no.
/// - Locks: none taken but for a moment, as `DrawPage`; the caller keeps
///   other tasks from changing the page - drawing it, since 1.23, from
///   several tasks at once for `HDPL_PAGE` and `HDPL_VIEWPORT`.
/// - Process: a Task will do; since 1.23 a worker of exec's (`PostWork`)
///   will, as it opens nothing and reads no file.
///
/// OWNERSHIP:
/// None; the RastPort is the caller's. The pixels `HDPL_MOVING` keeps
/// are the page's: given back as it is painted again, or given back.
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
/// `DrawPage`, `ScrollNode`, `LayoutPage`, `MovedPart`
///
/// EXAMPLES:
/// ```zig
/// // A piece of 256 by 256 pixels kept, then the view put together.
/// const piece = graphics.Rect{ .min_x = 0, .min_y = 512, .max_x = 256, .max_y = 768 };
/// const page_part = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
/// if (hb.DrawPageTagList(page, tile_rp, 0, -512, &piece, &page_part)) {
///     // ... the pieces laid into the view's picture, then:
///     const moving = [_]utility.TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
///     _ = hb.DrawPageTagList(page, view_rp, -view_x, -view_y, &view, &moving);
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
            html.HDPL_MOVING => .moving,
            else => .all,
        },
        else => {},
    };
    return drawpage.drawPart(page, rp, x, y, area, part);
}
