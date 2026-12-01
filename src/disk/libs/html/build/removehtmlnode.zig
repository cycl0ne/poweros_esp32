// SPDX-License-Identifier: MIT
//! RemoveHTMLNode: a node taken out of the tree.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const HTMLBase = @import("../html_base.zig").HTMLBase;

/// A node taken out of its parent, with all it holds, as `remove()`
/// takes it.
///
/// SYNOPSIS:
/// ```zig
/// fn RemoveHTMLNode(hb: *HTMLBase, node: *html.Node) void
/// ```
///
/// SINCE: 1.0. LVO -68.
///
/// INPUTS:
/// - `node`: the node; one in no parent stays as it is.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The node is placed nowhere, what it holds with it, and may go in
/// again with `InsertHTMLNode`. Taking out the root element leaves the
/// document's `root` null.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe in itself; nothing is allocated.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The node stays the document's, its memory given back with the
/// document's.
///
/// BUGS:
/// A `select` does not choose again when an option goes.
///
/// SEE ALSO:
/// `InsertHTMLNode`, `DisposeHTMLDocument`
///
/// EXAMPLES:
/// ```zig
/// while (hb.QueryHTML(document.node, "script")) |script| hb.RemoveHTMLNode(script);
/// ```
pub fn RemoveHTMLNode(_: *HTMLBase, node: *html.Node) void {
    engine.dom.remove(node);
}
