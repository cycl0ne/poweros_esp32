// SPDX-License-Identifier: MIT
//! FormSubmission: what the last press or key asks of the program.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _page = @import("_page.zig");

/// What the last `ActivateNode` or `PageKey` that answered
/// `HTMLACT_SUBMIT`, `HTMLACT_FILE` or `HTMLACT_LINK` asks of the
/// program: a form to send, a file field that wants files, a link to
/// follow.
///
/// SYNOPSIS:
/// ```zig
/// fn FormSubmission(hb: *HTMLBase, page: *html.Page, submission: *html.Submission) bool
/// ```
///
/// SINCE: 1.6. LVO -132.
///
/// INPUTS:
/// - `page`: the page.
/// - `submission`: where it goes.
///
/// RESULT:
/// True with `submission` filled in; false where the last press or key
/// asked nothing - `submission` then `HTMLACT_NONE`.
///
/// BEHAVIOR:
/// A form sent (HTML's §4.10.21) has as its entries each of its fields
/// that has a name and is not disabled, in the order of the page: a
/// text's value, a checkbox's or a radio button's where it is checked,
/// a select's chosen options, a file field's files, the button that
/// sent it - an image button's point as `name.x` and `name.y` -, a
/// field's `dirname` with its text's direction. Its method is the
/// button's `formmethod`, else the form's `method`: a GET puts the
/// entries in its address's query, `application/x-www-form-urlencoded`;
/// a POST has them as its body, as its `formenctype` or `enctype` says:
/// `application/x-www-form-urlencoded`, `multipart/form-data` - each
/// file's bytes read through dos.library -, or `text/plain`, always in
/// UTF-8. Its address is the button's `formaction`, else the form's
/// `action`, else the page's own, read against the page's address and
/// its `<base>` - as a link's `href` is - where the page has
/// `HPA_Fetch`, as it is written where it has not. A link's address
/// keeps the place its `href` names: `/#faq` on `http://host/` is
/// `http://host/#faq`, `#faq` stays `#faq` (since 1.13).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the page.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Its strings and body are the page's until the next `ActivateNode`
/// or `PageKey`.
///
/// NOTES:
/// A form's `target` and a link's are the program's to read
/// (`GetHTMLAttribute` on `node`); so are a file field's `multiple` and
/// `accept`. Where a file named in a file field cannot be read, it is
/// sent empty.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ActivateNode`, `PageKey`, `SetFieldValue`
///
/// EXAMPLES:
/// ```zig
/// var s: html.Submission = .{};
/// if (hb.FormSubmission(page, &s) and s.action == html.HTMLACT_SUBMIT) {
///     post(s.method, s.address.?, s.content_type, s.body, s.body_length);
/// }
/// ```
pub fn FormSubmission(hb: *HTMLBase, page: *html.Page, submission: *html.Submission) bool {
    _ = hb;
    const h = _page.heldOf(page);
    submission.* = .{};
    const p = &h.page.pending;
    if (p.action == html.HTMLACT_NONE) return false;
    submission.action = p.action;
    submission.node = p.node;
    submission.method = if (p.post) "POST" else "GET";
    if (p.address.len > 0) submission.address = @ptrCast(p.address.items().ptr);
    if (p.content_type.len > 0) submission.content_type = @ptrCast(p.content_type.items().ptr);
    if (p.post) {
        submission.body = p.body.items().ptr;
        submission.body_length = p.body.len;
    }
    return true;
}
