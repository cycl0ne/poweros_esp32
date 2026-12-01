// SPDX-License-Identifier: MIT
//! FindHTMLElement: an element by its id.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;

/// The first element of a document's tree whose id is `id`, as
/// `getElementById()` finds it.
///
/// SYNOPSIS:
/// ```zig
/// fn FindHTMLElement(hb: *HTMLBase, document: ?*const html.Document, id: [*:0]const u8) ?*html.Node
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `document`: the document; null finds nothing.
/// - `id`: the id, UTF-8; empty finds nothing.
///
/// RESULT:
/// The element; null for none.
///
/// BEHAVIOR:
/// Ids are compared byte for byte, capitals and all, in quirks mode
/// too. The tree is gone through in the order of the page from the
/// document's node - a fragment's, for a fragment -, so of two elements
/// with one id the first is found. A template's content and a shadow
/// root are trees of their own, not looked in; nor are nodes made and
/// not yet placed in the tree. Any element's `id` counts, of whatever
/// namespace.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The element is the document's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `QueryHTML`, `GetHTMLAttribute`
///
/// EXAMPLES:
/// ```zig
/// const menu = hb.FindHTMLElement(document, "menu") orelse return;
/// ```
pub fn FindHTMLElement(_: *HTMLBase, document: ?*const html.Document, id: [*:0]const u8) ?*html.Node {
    const d = document orelse return null;
    const wanted = std.mem.span(id);
    if (wanted.len == 0) return null;
    return engine.tree.findId(d.node, wanted);
}
