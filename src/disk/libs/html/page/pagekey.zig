// SPDX-License-Identifier: MIT
//! PageKey: a key given to a page, done as a browser does it.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A key given to the element of a page with the focus: what a browser
/// does by default with no script.
///
/// SYNOPSIS:
/// ```zig
/// fn PageKey(hb: *HTMLBase, page: *html.Page, key: u32, damage: *graphics.Rect) u32
/// ```
///
/// SINCE: 1.6. LVO -128.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `key`: a character typed, as its code point, or one of
///   `HTMLKEY_*`; `HTMLKEYF_SHIFT`, `_CONTROL` and `_ALT` or'd in for
///   the qualifiers held.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// `HTMLACT_*`, as `ActivateNode` answers: `HTMLACT_NONE` for a key the
/// page did nothing with - which the program may use itself, to scroll
/// or to go back.
///
/// BEHAVIOR:
/// - Tab moves the focus along the page's order, Shift-Tab back: the
///   elements with a `tabindex` above 0 by it first, then the others
///   that take the focus as the page has them; none with a `tabindex`
///   below 0, none disabled, none not shown. A text field Tab comes to
///   has all its text marked; a `<textarea>` its caret and mark where
///   it left them, at its start the first time, as Blink brings them
///   back (since 1.42).
/// - Any key shows the focus (`:focus-visible`, since 1.42), where a
///   press alone left it unshown; the page's `outline: auto` drawn
///   round it as Blink draws its focus ring.
/// - In a text field: a character typed goes in at the caret, in place
///   of what is marked, as many as `maxlength` leaves room for - counted
///   in UTF-16 code units, a character past U+FFFF two, as Blink counts
///   them (since 1.37) -, none where it is `readonly` or disabled; a
///   number field takes only a number's characters, where one may stand,
///   as Blink's does (since 1.37) - see `InsertFieldText` -, what is
///   marked taken out by one it does not take; Backspace and Delete
///   take one out, or what is marked; Left, Right, Home and End move the caret -
///   Up and Down too in a `<textarea>` -, marking with Shift;
///   Control-A marks all of it. Enter goes in a `<textarea>`, and in a
///   line of text sends its form: as its first submit button would,
///   or, with none, where the form has no other line of text.
/// - On a button, a checkbox, a radio button, a details' summary:
///   Space does what a press does, Enter too but on a checkbox.
/// - On a link, Enter follows it.
/// - On a `<video>` or an `<audio>` with controls (since 1.58): Space
///   and Enter play it or pause it, Left and Right move it a hundredth
///   of its length back or on, Home and End to its start and its end,
///   Up and Down make it louder or quieter, as Chrome's controls take
///   them.
/// - The arrows go round a radio button's group, choosing as they go,
///   step a range - up by Up and Right, by Left where it is read right
///   to left (since 1.35), as Blink has it -, and choose a select's next
///   option or the one before; Space or Alt and an arrow opens a
///   select's list, Space or Enter closes it.
/// - In a field set down a column - its writing mode vertical, since
///   1.32 -, the arrows are turned with it, as Blink's and Gecko's are:
///   Down moves on along the column (Up in `sideways-lr`), Left and
///   Right from line to line - Left to the next in `vertical-rl` -, and
///   choose a list's option, which lie across; a range steps up by the
///   arrows toward its inline-end side and its line-over side.
/// - Escape closes a select's list open, else hides the `auto` popover
///   shown last, or closes the modal dialog shown last, unless it says
///   `closedby=none`; a `manual` popover stays.
///
/// Where the page changed it is styled and laid out again, and `damage`
/// is the whole page.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits, where it lays the page out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// As for `ActivateNode`.
///
/// NOTES:
/// A program gives the page the keys a window gets while the page has
/// a focus, and keeps those it answers `HTMLACT_NONE` for - Escape with
/// nothing to close among them.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ActivateNode`, `FormSubmission`, `FieldValue`, `InsertFieldText`, `FieldMarkText`, `MarkField`
///
/// EXAMPLES:
/// ```zig
/// var damage: graphics.Rect = .{};
/// const what = hb.PageKey(page, html.HTMLKEY_TAB | html.HTMLKEYF_SHIFT, &damage);
/// if (what == html.HTMLACT_CHANGED) redraw(damage);
/// ```
pub fn PageKey(hb: *HTMLBase, page: *html.Page, key: u32, damage: *graphics.Rect) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    const answer = h.page.key(key) catch {
        damage.* = _page.whole(h);
        return html.HTMLACT_CHANGED;
    };
    if (h.page.pending.changed) damage.* = _page.whole(h);
    return answer;
}
