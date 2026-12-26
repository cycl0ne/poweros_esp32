// SPDX-License-Identifier: MIT
//! PagePrefsChanged: the user's settings of captions read again for a
//! page that plays media, so the captions it shows change as they did;
//! and, since 1.78, which of its links the user visited.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Reads the user's settings of captions again for a page, and asks
/// again which of its links were visited.
///
/// SYNOPSIS:
/// ```zig
/// fn PagePrefsChanged(hb: *HTMLBase, page: *html.Page) bool
/// ```
///
/// SINCE: 1.67. LVO -212.
///
/// INPUTS:
/// - `page`: a page made with `HPA_Media` or `HPA_Visited`.
///
/// RESULT:
/// True where the settings changed, or since 1.78 a link was visited or
/// no more: the page's next `LayoutPage` styles it again with them, and
/// its captions and links are drawn so from then on - the program lays
/// it out again and draws it. False where they are as the page has
/// them, ENV:Sys/captions.prefs is as it was and each link's answer is
/// the same, or the page was made with neither tag.
///
/// BEHAVIOR:
/// ENV:Sys/captions.prefs is read again, as `CreatePageTagList` reads it
/// for a page made with `HPA_Media`: its size, font, colours, opacities
/// and edge put over what the page's `::cue` rules give the cues of its
/// videos, and its window colour behind each cue. A file that cannot be
/// read, or whose line is not one, is no settings: the page's own. The
/// next `LayoutPage` styles the page again and lays out the cues shown
/// in their new style - as Chrome 159 restyles the captions it shows at
/// once when its caption settings change. A program calls it when the
/// preferences change (`IDCMP_NEWPREFS`): Prefs' Captions page sends
/// that as the settings are used or saved.
///
/// Since 1.78, a page made with `HPA_Visited` asks its `VisitedHook`
/// again about each link it asked about since it was last styled, its
/// frames' too, on the calling task - as Chrome restyles a link its
/// history changes. A program calls it when a page was visited - the
/// user followed a link, another window went somewhere.
///
/// CONTEXT:
/// - Waits: yes, for ENV: to be read.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page, as
///   for `LayoutPage`.
/// - Process: a Process, for the file.
///
/// OWNERSHIP:
/// None.
///
/// NOTES:
/// What changed shows from the next `LayoutPage`: until then the page
/// is drawn as it was laid out.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreatePageTagList` (`HPA_Media`), `LayoutPage`
///
/// EXAMPLES:
/// ```zig
/// // On IDCMP_NEWPREFS:
/// if (hb.PagePrefsChanged(page)) {
///     _ = hb.LayoutPage(page, width, height);
///     redraw();
/// }
/// ```
pub fn PagePrefsChanged(hb: *HTMLBase, page: *html.Page) bool {
    _ = hb;
    const h = _page.heldOf(page);
    // The links the program answered for, asked again (since 1.78).
    const visited = h.page.visitedAgain();
    if (!h.media) return visited;
    return h.page.prefsChanged(_page.captionSettings(h)) or visited;
}
