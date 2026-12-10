// SPDX-License-Identifier: MIT
//! PageSize: how large a page laid out is.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// How large the page laid out is, in pixels.
///
/// SYNOPSIS:
/// ```zig
/// fn PageSize(hb: *HTMLBase, page: *const html.Page, width: *u32, height: *u32) void
/// ```
///
/// SINCE: 1.1. LVO -88.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `width`, `height`: where its size goes.
///
/// RESULT:
/// None; the size is in `width` and `height`: 0 by 0 for a page not
/// laid out, or whose last layout ran out of memory.
///
/// BEHAVIOR:
/// The viewport it was laid out for at least, and as far right and
/// down as anything it draws reaches, a part of a pixel counted as a
/// pixel: what a program scrolls through.
///
/// A page that starts at its right - its writing mode `vertical-rl`,
/// or read right to left - counts too what reaches left of the
/// viewport (since 1.25): its coordinates begin at the leftmost thing
/// it draws, and `NodeScroll` of no node tells where the viewport is,
/// at its right end after its first layout.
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
/// None known.
///
/// SEE ALSO:
/// `LayoutPage`, `DrawPage`
///
/// EXAMPLES:
/// ```zig
/// var width: u32 = 0;
/// var height: u32 = 0;
/// hb.PageSize(page, &width, &height);
/// ```
pub fn PageSize(hb: *HTMLBase, page: *const html.Page, width: *u32, height: *u32) void {
    _ = hb;
    const h = _page.heldOfConst(page);
    const p = h.page;
    if (!p.laid) {
        width.* = 0;
        height.* = 0;
        return;
    }
    width.* = @intCast(@divFloor(@max(0, p.width) + 63, 64));
    height.* = @intCast(@divFloor(@max(0, p.height) + 63, 64));
}
