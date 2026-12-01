// SPDX-License-Identifier: MIT
//! QueryHTML: the first element a selector names.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;
const _query = @import("_query.zig");

/// The first element at or under `from` that a CSS selector names, as
/// `querySelector()` finds it.
///
/// SYNOPSIS:
/// ```zig
/// fn QueryHTML(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8) ?*html.Node
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `from`: where to look: a document's node, a fragment, an element;
///   null, or another kind of node, finds nothing.
/// - `selector`: a selector list in CSS's words, UTF-8 - `nav >
///   a[href^="https:"]`, `li:nth-child(2 of .done)`, `:has(> img)`.
///
/// RESULT:
/// The first such element in the order of the page; null for none, for
/// a selector that is none, without css.library 1.3, and without the
/// memory.
///
/// BEHAVIOR:
/// The selector is read and matched by css.library - every selector
/// it reads, `:has()`, `:is()`, `:nth-child(An+B of S)` and the
/// namespaces' `|` included - against the elements of the tree `from`
/// is in, as each stands: its names in HTML's case or XML's, its
/// attributes, its place among its siblings, `:lang()` and `:dir()`,
/// and the states HTML gives a page nobody has touched (`:checked`,
/// `:disabled`, `:link`, `:placeholder-shown`, `:open` ...; never
/// `:hover`, `:focus`, `:target` or `:visited`). What it names may lie
/// above `from` - `div p` asked of a `p`'s parent finds that `p` in any
/// `div` -, but only elements at or under `from` are found, `from`
/// itself among them. `:scope` is `from`, or the root where `from` is a
/// document. The document's quirks make classes and ids match in any
/// case, as in a browser.
///
/// A template's content and a shadow root are trees of their own: asked
/// of the document, nothing in them is found; asked of the content or
/// the root itself, what is in it is. Where the selector asks what
/// comes after an element - `:has()`, `:nth-last-child(... of S)` - the
/// whole tree is walked once before, so finding takes twice as long.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The element is the document's. css.library is opened for the call,
/// and what it is given closed before it answers.
///
/// NOTES:
/// css.library's cascade does the matching: each element looked at is
/// given its style with no sheet, which is most of the time a query
/// takes.
///
/// BUGS:
/// A selector that names nothing for want of memory is not told from
/// one that names nothing.
///
/// SEE ALSO:
/// `QueryHTMLAll`, `FindHTMLElement`, css.library/`MatchSelector`
///
/// EXAMPLES:
/// ```zig
/// const title = hb.QueryHTML(document.node, "head > title") orelse return;
/// const length = hb.HTMLText(title, &buffer, buffer.len);
/// ```
pub fn QueryHTML(hb: *HTMLBase, from: ?*const html.Node, selector: [*:0]const u8) ?*html.Node {
    const node = from orelse return null;
    var room: [1]*html.Node = undefined;
    var found = engine.query.Found{ .into = &room, .first_only = true };
    _query.query(hb, node, selector, &found);
    return if (found.count > 0) room[0] else null;
}
