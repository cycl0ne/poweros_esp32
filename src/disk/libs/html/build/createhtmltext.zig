// SPDX-License-Identifier: MIT
//! CreateHTMLText: new text.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// New text in a document, placed nowhere yet, as `createTextNode()`
/// makes it.
///
/// SYNOPSIS:
/// ```zig
/// fn CreateHTMLText(hb: *HTMLBase, document: *html.Document, text: [*]const u8, length: u32) ?*html.Node
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `document`: the document it is made in and may go into.
/// - `text`, `length`: the text, UTF-8, as it is to read: no markup, no
///   references - `<` is a `<`.
///
/// RESULT:
/// The text node; null for text that is not UTF-8 or holds a NUL, and
/// without the memory.
///
/// BEHAVIOR:
/// The text is copied into the document. Text put next to text by
/// `InsertHTMLNode` stays two nodes, as in the DOM; `FormatHTML` writes
/// them as one.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The node is the document's, placed or not, given back with it.
/// Nothing of `text` is kept.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CreateHTMLElement`, `InsertHTMLNode`
///
/// EXAMPLES:
/// ```zig
/// const label = "Next >";
/// const text = hb.CreateHTMLText(document, label, label.len) orelse return error.NoMemory;
/// _ = hb.InsertHTMLNode(button, text, null);
/// ```
pub fn CreateHTMLText(_: *HTMLBase, document: *html.Document, text: [*]const u8, length: u32) ?*html.Node {
    return engine.dom.createTextNode(_base.docOf(document), text[0..length]);
}
