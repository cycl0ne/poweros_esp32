// SPDX-License-Identifier: MIT
//! ActivateNode: a press on a page, done as a browser does it.

const sdk = @import("sdk");
const html = sdk.html;
const graphics = sdk.graphics;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// A press - a click, a tap - on a page: what a browser does by default
/// with no script.
///
/// SYNOPSIS:
/// ```zig
/// fn ActivateNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) u32
/// ```
///
/// SINCE: 1.6. LVO -124.
///
/// INPUTS:
/// - `page`: a page `LayoutPage` laid out.
/// - `node`: what was pressed - `HitPage`'s `node`, the innermost
///   element at the point, or a text in it -; null for none.
/// - `x`, `y`: where, in pixels on the page, as `HitPage` takes them.
/// - `damage`: where what must be drawn again goes, in pixels.
///
/// RESULT:
/// - `HTMLACT_NONE`: nothing happened.
/// - `HTMLACT_CHANGED`: the page changed; `damage` says where.
/// - `HTMLACT_SUBMIT`: a form is to be sent - `FormSubmission` says
///   where and what.
/// - `HTMLACT_FILE`: a file field wants files: the program asks the
///   user for them and gives their names to `SetFieldValue`.
/// - `HTMLACT_LINK`: a link is followed - `FormSubmission`'s `address`.
///
/// BEHAVIOR:
/// The focus goes to what was pressed where that takes it - a link, a
/// field, a button, a details' summary, an element with a `tabindex` -,
/// else to the nearest element it is in that takes it, else nowhere;
/// `:focus` matches it from now on - `:focus-visible` too in a field
/// typed into, a line of text or a textarea, but elsewhere only once a
/// key is given, as Blink shows the focus (since 1.42). Then, by what
/// was pressed:
/// - a checkbox is ticked or unticked, a radio button chosen and the
///   others of its group no more; a range set to the point;
/// - a text field gets the caret at the character nearest the point,
///   drawn in its `caret-color`;
/// - a `<label>` does what a press on its field does, and gives it the
///   focus;
/// - a `<details>`' summary opens it or closes it;
/// - an option of a list is chosen - one more of a list of several;
/// - a select of one line opens its list, under it in the top layer,
///   `:open` matching the select; a press on an option there chooses
///   it and closes the list, a press elsewhere closes it too;
/// - a submit button sends its form: its fields are checked first, as
///   their `required`, `pattern`, `min`, `max`, `step`, `minlength` and
///   types ask, unless the form says `novalidate` or the button
///   `formnovalidate`; with one not valid nothing is sent, the focus
///   goes to the first of them and all the form's fields are shown as
///   `:user-invalid` or `:user-valid`. A form with `method=dialog`
///   closes the dialog it is in instead;
/// - a reset button gives its form's fields their first values back;
/// - a button with `commandfor` does its `command` to the element it
///   names - `show-modal`, `close` or `request-close` to a `<dialog>`,
///   `toggle-popover`, `show-popover` or `hide-popover` to a popover -,
///   one with `popovertarget` its `popovertargetaction`;
/// - a link is followed;
/// - on a `<video>`'s or an `<audio>`'s controls (since 1.58), each
///   does what Chrome's does: the play button, or a video's picture,
///   plays it or pauses it, the volume's mutes it - a film that has
///   sound -, a press on the timeline moves it there, the menu's button
///   (⋮) opens its menu of captions, where it has text tracks; full
///   screen is drawn but does nothing. A press while the element is
///   still held by the one before - `:active` given it at that press and
///   not yet taken away - is the pointer dragged: one that began on the
///   timeline moves the film to the point across it, as Chrome's
///   timeline follows a drag, any other does nothing. A program calls
///   it as the button goes down on one, and again for each place it is
///   dragged to.
///
/// A modal dialog and a popover showing are in the page's top layer:
/// laid out against the viewport and drawn above all the page, in the
/// order shown, each over its `::backdrop`; `:modal` and
/// `:popover-open` match them. A modal dialog gets the focus as shown -
/// what in it says `autofocus`, else the first that takes it - and
/// gives it back as it closes; the page under it is inert: a press
/// there does nothing, Tab keeps to it. A press outside the `auto`
/// popovers hides them - but the one it is in, or whose button it is
/// on, and those that one was shown from -, and closes a modal dialog
/// that says `closedby=any`; showing an `auto` popover hides the others
/// but those it is in.
///
/// Where the page changed it is styled and laid out again, and `damage`
/// is the whole page.
///
/// Since 1.61 the point is taken into what was pressed as it is drawn,
/// as Chrome 158 takes it: back through the transforms of the boxes it
/// is in and its own - a `<foreignObject>`'s place in its `<svg>` among
/// them - where a range is set, a text field's caret placed, an image
/// button's point sent, and a press found in or out of a popover or a
/// dialog.
///
/// CONTEXT:
/// - Waits: as `LayoutPage` waits, where it lays the page out.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Process, as for `LayoutPage`.
///
/// OWNERSHIP:
/// What `FormSubmission` gives stays the page's until the next
/// `ActivateNode` or `PageKey`.
///
/// NOTES:
/// A file field's `multiple` and `accept` say how many files, and of
/// what kind, the program asks for (`GetHTMLAttribute`). Without the
/// memory to lay the page out again, it has nothing to draw until the
/// next `LayoutPage`, and the answer is `HTMLACT_CHANGED`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `PageKey`, `FormSubmission`, `FieldValue`, `SetFieldValue`,
/// `HitPage`, `SetNodeState`
///
/// EXAMPLES:
/// ```zig
/// var hit: html.Hit = .{};
/// _ = hb.HitPage(page, px, py, &hit);
/// var damage: graphics.Rect = .{};
/// switch (hb.ActivateNode(page, hit.node, px, py, &damage)) {
///     html.HTMLACT_CHANGED => redraw(damage),
///     html.HTMLACT_SUBMIT, html.HTMLACT_LINK => {
///         var s: html.Submission = .{};
///         if (hb.FormSubmission(page, &s)) go(s.address, s.body, s.body_length);
///     },
///     else => {},
/// }
/// ```
pub fn ActivateNode(hb: *HTMLBase, page: *html.Page, node: ?*const html.Node, x: i32, y: i32, damage: *graphics.Rect) u32 {
    _ = hb;
    const h = _page.heldOf(page);
    damage.* = .{};
    if (node) |n| {
        if (engine.tree.rootOf(n) != h.document.node) return html.HTMLACT_NONE;
    }
    const unit = engine.page_seam.unit;
    const answer = h.page.activate(node, x *| unit, y *| unit) catch {
        damage.* = _page.whole(h);
        return html.HTMLACT_CHANGED;
    };
    if (h.page.pending.changed) damage.* = _page.whole(h);
    return answer;
}
