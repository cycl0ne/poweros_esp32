// SPDX-License-Identifier: MIT
//! AbortLayout: the layouts of a page stopped, or let be again.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A layout of the page under way on another task stopped as soon as it
/// can, and every one after it at once, until they are let be again.
///
/// SYNOPSIS:
/// ```zig
/// fn AbortLayout(hb: *HTMLBase, page: *html.Page, abort: bool) void
/// ```
///
/// SINCE: 1.17. LVO -168.
///
/// INPUTS:
/// - `page`: what `CreatePageTagList` made.
/// - `abort`: true to stop the page's layouts, false to let them be
///   laid out again.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// While `abort` is set, a call that styles or lays the page out stops
/// before the next element it styles or the next block it lays out:
/// `LayoutPage` returns `HTMLERR_ABORTED`; `SetNodeState`,
/// `ActivateNode`, `PageKey`, `SetFieldValue` and `AnimatePage`, where
/// what they change lays the page out again, return what they return
/// where memory runs out. The page then has nothing to draw and nothing
/// to ask of until it is laid out again, as after `HTMLERR_NOMEM`.
///
/// A call under way on another task when `abort` is set stops so: the
/// task that waits for the page - to give it back, or to lay it out at
/// another size - waits for an element or a block, not for the whole of
/// a layout (GitHub's pages took 20 s and more on a NUC before
/// html.library 1.17). The setting is the page's until it is changed: a
/// layout asked for while it is set stops at once, so a stop asked for
/// just before the other task begins is not lost.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken - it is the one call that may be made while
///   another task lays the page out.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing changes hands.
///
/// NOTES:
/// The other task sees the setting at its next element or block; on a
/// machine with several processors that is soon after the call returns,
/// not at once. Each call also stops at that point where it is made on
/// the task that lays the page out.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `LayoutPage`, `DisposePage`
///
/// EXAMPLES:
/// ```zig
/// // The layout process let go of the page in a moment, not a layout.
/// hb.AbortLayout(page, true);
/// sys.ObtainSemaphore(&lock);
/// hb.DisposePage(page);
/// sys.ReleaseSemaphore(&lock);
/// ```
pub fn AbortLayout(hb: *HTMLBase, page: *html.Page, abort: bool) void {
    _ = hb;
    const h = _page.heldOf(page);
    h.page.abort.store(abort, .monotonic);
}
