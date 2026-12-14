// SPDX-License-Identifier: MIT
//! MediaFrameSize: a video's film's natural size - the shape a program
//! opens its picture in picture window in.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// The natural size of a video's film: HTML's `videoWidth` and
/// `videoHeight`.
///
/// SYNOPSIS:
/// ```zig
/// fn MediaFrameSize(hb: *HTMLBase, page: *html.Page, node: *const html.Node, width: *u32, height: *u32) bool
/// ```
///
/// SINCE: 1.66. LVO -208.
///
/// INPUTS:
/// - `page`: a page made with `HPA_Media`.
/// - `node`: a `<video>` of the page - the one the program's
///   `PictureInPictureHook` was called for, say.
/// - `width`, `height`: where its size is written.
///
/// RESULT:
/// True with the film's pictures' size in pixels written to `width` and
/// `height`, as the film says it - its `videoWidth` and `videoHeight`;
/// false, nothing written, where the element has no film with pictures:
/// a sound, an `<audio>`, a film not had yet or that could not be.
///
/// BEHAVIOR:
/// The program asks it as it opens its picture in picture window, to
/// open the window in the film's shape - as Chrome 159 opens its, a
/// fifth of the screen wide where the film is wider than the screen's
/// fifth is (a 4:3 film on 1920 by 1080: 384 by 288 at 1513, 769), else
/// as high as that - and to keep it in that shape as the user resizes
/// it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken. The element in picture in picture may be asked
///   on the program's own task while another lays the page out, as
///   `DrawMediaFrame` draws it; another, only where the caller keeps
///   other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// The size is that of the film's pictures, not of the box the page
/// shows them in (`NodeBox`).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `DrawMediaFrame`, `CreatePageTagList` (`HPA_PictureInPicture`)
///
/// EXAMPLES:
/// ```zig
/// var w: u32 = 0;
/// var h: u32 = 0;
/// if (hb.MediaFrameSize(page, node, &w, &h)) openWindowShaped(w, h);
/// ```
pub fn MediaFrameSize(hb: *HTMLBase, page: *html.Page, node: *const html.Node, width: *u32, height: *u32) bool {
    _ = hb;
    const h = _page.heldOf(page);
    const size = engine.page_media.naturalSize(h.page, node) orelse return false;
    width.* = size[0];
    height.* = size[1];
    return true;
}
