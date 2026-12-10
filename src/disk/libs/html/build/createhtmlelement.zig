// SPDX-License-Identifier: MIT
//! CreateHTMLElement: a new element.

const std = @import("std");
const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// A new element of HTML's in a document, placed nowhere yet, as
/// `createElement()` makes one.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateHTMLElement(hb: *HTMLBase, document: *html.Document, name: [*:0]const u8) ?*html.Node
/// ```
///
/// SINCE: 1.0. LVO -52.
///
/// INPUTS:
/// - `document`: the document it is made in and may go into.
/// - `name`: its local name, UTF-8: `p`, `my-widget`.
///
/// RESULT:
/// The element, with no attributes and no children; null for a name no
/// element can have, and without the memory.
///
/// BEHAVIOR:
/// The element is in HTML's namespace. Its name is put in lower case in
/// a document read as HTML, and kept as given in one read as XML, as an
/// XHTML page's. A name may hold any character but white space, NUL,
/// `/` and `>`, and starts with an ASCII letter, or past ASCII - as the
/// DOM has it now. A `template` comes with its content. It goes into
/// the tree with `InsertHTMLNode`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The element is the document's, placed or not, given back with it.
///
/// BUGS:
/// An element of SVG's or MathML's cannot be made; read it from markup
/// with `ParseHTMLTagList` and `HTMLA_Context` instead.
///
/// SEE ALSO:
/// `CreateHTMLText`, `SetHTMLAttribute`, `InsertHTMLNode`
///
/// EXAMPLES:
/// ```zig
/// const item = hb.CreateHTMLElement(document, "li") orelse return error.NoMemory;
/// _ = hb.InsertHTMLNode(list, item, null);
/// ```
pub fn CreateHTMLElement(_: *HTMLBase, document: *html.Document, name: [*:0]const u8) ?*html.Node {
    return engine.dom.createElement(_base.docOf(document), std.mem.span(name));
}
