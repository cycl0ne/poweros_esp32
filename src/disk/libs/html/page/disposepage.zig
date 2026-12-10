// SPDX-License-Identifier: MIT
//! DisposePage: a page given back.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");
const Held = _page.Held;
const drawpage = @import("drawpage.zig");

/// A page given back, its document left as it is.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposePage(hb: *HTMLBase, page: ?*html.Page) void
/// ```
///
/// SINCE: 1.1. LVO -80.
///
/// INPUTS:
/// - `page`: what `CreatePageTagList` made, or null.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The page's boxes, its lines and what it draws are freed, its fonts
/// closed, its style sheets and its cascade given back to css.library,
/// and the libraries it opened closed. The document is not touched.
/// Null does nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The page is gone after the call; what `HitPage` gave of it - nodes
/// - is the document's and stays.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreatePageTagList`, `DisposeHTMLDocument`
///
/// EXAMPLES:
/// ```zig
/// hb.DisposePage(page);
/// hb.DisposeHTMLDocument(document);
/// ```
pub fn DisposePage(hb: *HTMLBase, page: ?*html.Page) void {
    const p = page orelse return;
    const h = _page.heldOf(p);
    const memory = _base.memoryOf(hb);
    drawpage.forgetKept(h, true);
    h.page.destroy();
    _page.closeFaces(h);
    _page.freeWebFonts(h);
    h.heap.deinit();
    h.gb.FreeRastPort(h.rp);
    if (h.user_sheet) |copy| memory.free(u8, copy);
    _page.closeClock(h);
    _page.closeLibraries(h);
    memory.destroy(Held, h);
}
