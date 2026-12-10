// SPDX-License-Identifier: MIT
//! InsertHTMLNode: a node put into the tree.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;

/// A node put into a parent before another of its children, or last, as
/// `insertBefore()` puts it.
///
/// SYNOPSIS:
/// ```zig
/// fn InsertHTMLNode(hb: *HTMLBase, parent: *html.Node, node: *html.Node, before: ?*html.Node) bool
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `parent`: an element, a document's node, or a fragment - a
///   template's content too.
/// - `node`: a node of the same document: made, taken out, or where it
///   stands now.
/// - `before`: a child of `parent` to put it before; null for last.
///
/// RESULT:
/// True when it is in; false where the DOM refuses it, and nothing is
/// changed.
///
/// BEHAVIOR:
/// The node is taken from where it was, with all it holds, and put in.
/// A fragment's children go in its place, in their order, and the
/// fragment is left empty. Refused, as the DOM refuses it: a node of
/// another document; a node into itself or what it holds, a shadow
/// root's host and a template's included; `before` not a child of
/// `parent`; a document's node, or a doctype outside a document's node;
/// text, a second element or a second doctype in a document's node, or
/// an element before its doctype or a doctype after its element. The
/// document's `root` follows its node's element.
///
/// It does not do what the parser does: a `<p>` goes into a `<p>`, a
/// `<tr>` into a `<div>`, and `FormatHTML` writes them so - read back,
/// such markup makes another tree.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no; nothing is allocated.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nodes stay the document's wherever they are.
///
/// BUGS:
/// A `select` does not choose again when options come or go.
///
/// SEE ALSO:
/// `RemoveHTMLNode`, `CreateHTMLElement`, `CreateHTMLText`
///
/// EXAMPLES:
/// ```zig
/// // The first item to the end of its list.
/// _ = hb.InsertHTMLNode(list, list.first.?, null);
/// ```
pub fn InsertHTMLNode(_: *HTMLBase, parent: *html.Node, node: *html.Node, before: ?*html.Node) bool {
    return engine.dom.insertBefore(parent, node, before);
}
