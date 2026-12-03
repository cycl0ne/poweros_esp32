// SPDX-License-Identifier: MIT
//! DisposeHTMLDocument: a document given back.

const sdk = @import("sdk");
const html = sdk.html;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;

/// A document and every node in it given back.
///
/// SYNOPSIS:
/// ```zig
/// fn DisposeHTMLDocument(hb: *HTMLBase, document: ?*html.Document) void
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `document`: what `ParseHTMLTagList` or `ReadHTMLFile` answered;
///   null does nothing.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// Its pool goes in one: every node read or made for it, its strings,
/// the nodes taken out of its tree and those never placed in it, the
/// templates' contents and the shadow roots.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// No pointer into the document is good after it.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ParseHTMLTagList`, `ReadHTMLFile`
///
/// EXAMPLES:
/// ```zig
/// const document = hb.ParseHTMLTagList(text.ptr, text.len, null) orelse return;
/// defer hb.DisposeHTMLDocument(document);
/// ```
pub fn DisposeHTMLDocument(_: *HTMLBase, document: ?*html.Document) void {
    const d = document orelse return;
    _base.docOf(d).destroy();
}
