// SPDX-License-Identifier: MIT
//! PagePrefsChanged: the user's settings of captions read again for a
//! page that plays media, so the captions it shows change as they did.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// Reads the user's settings of captions again for a page.
///
/// SYNOPSIS:
/// ```zig
/// fn PagePrefsChanged(hb: *HTMLBase, page: *html.Page) bool
/// ```
///
/// SINCE: 1.67. LVO -212.
///
/// INPUTS:
/// - `page`: a page made with `HPA_Media`.
///
/// RESULT:
/// True where the settings changed: the page's next `LayoutPage` styles
/// it again with them, and its captions are drawn so from then on - the
/// program lays it out again and draws it. False where they are as the
/// page has them, ENV:Sys/captions.prefs is as it was, or the page was
/// made without `HPA_Media`.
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
    if (!h.media) return false;
    return h.page.prefsChanged(_page.captionSettings(h));
}
