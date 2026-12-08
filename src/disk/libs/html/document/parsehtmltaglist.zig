// SPDX-License-Identifier: MIT
//! ParseHTMLTagList: bytes read into a document.

const sdk = @import("sdk");
const html = sdk.html;
const utility = sdk.utility;
const HTMLBase = @import("../html_base.zig").HTMLBase;
const _read = @import("_read.zig");

/// `length` bytes read into a new document, as the HTML standard reads a
/// page with scripting off, or as XML.
///
/// SYNOPSIS:
/// ```zig
/// fn ParseHTMLTagList(hb: *HTMLBase, bytes: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*html.Document
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `bytes`, `length`: the page as it came, in any encoding.
/// - `tags`: `HTMLA_Charset` - the encoding the bytes came in as HTTP's
///   `charset` names it, a label of the Encoding Standard's;
///   `HTMLA_Address` - the address they came from, kept as the
///   document's; `HTMLA_XML` - true to read them as XML; `HTMLA_Context`
///   - an element of another document to read them inside, as a
///   fragment. Null for none.
///
/// RESULT:
/// The document; null without the memory. Bytes are never refused: what
/// is no HTML is read as the standard reads it, and XML that is not
/// well-formed is read up to where it breaks, `xml_error` saying why and
/// `error_line` and `error_column` where.
///
/// BEHAVIOR:
/// The encoding is the byte order mark's, else the one `HTMLA_Charset`
/// names, else the one a `<meta>` names that the standard's prescan
/// finds in the first kilobytes - or, for XML, the XML declaration's -,
/// else UTF-8 where the bytes are that, else windows-1252: `charset` and
/// `charset_source` say which. A `<meta>` found later than the prescan
/// reads the bytes again in its encoding, as the standard does. Since
/// 1.24 the Chinese, Japanese and Korean multi-byte encodings are read
/// too - Shift_JIS, EUC-JP, ISO-2022-JP, gb18030, GBK, Big5 and EUC-KR,
/// as the Encoding Standard decodes them; before, their bytes were read
/// as windows-1252, with `HTMLDF_UNREAD_CHARSET`.
///
/// The tree is built as the standard builds it with scripting off -
/// misnested formatting closed, tables' strays fostered out, `<svg>` and
/// `<math>` in their namespaces, `<noscript>`'s children read as markup -
/// and a `<template shadowrootmode>` becomes its parent's shadow root.
/// `quirks` is what the doctype says. With `HTMLA_Context` the document
/// holds what the bytes make inside that element, as `innerHTML` reads
/// them: its node is a fragment, `HTMLDF_FRAGMENT` is set, and `root` is
/// null. As XML the bytes are read by XML 1.0 and its namespaces, the
/// internal subset's entities and defaults included; the 2125 references
/// HTML names are read in a document whose doctype names XHTML or
/// MathML, as the standard asks; no external entity is fetched.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The document is the caller's, given back with
/// `DisposeHTMLDocument`. Nothing of `bytes`, the tags' strings or the
/// context is kept.
///
/// NOTES:
/// It reads without recursion, in memory of its own: a page nested
/// however deep takes no more of the caller's stack.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ReadHTMLFile`, `DisposeHTMLDocument`, `FormatHTML`
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = html.HTMLA_Charset, .data = @intFromPtr(charset) },
///     .{},
/// };
/// const document = hb.ParseHTMLTagList(body.ptr, body.len, &tags) orelse return error.NoMemory;
/// defer hb.DisposeHTMLDocument(document);
/// ```
pub fn ParseHTMLTagList(hb: *HTMLBase, bytes: [*]const u8, length: usize, tags: ?[*]const utility.TagItem) ?*html.Document {
    return _read.read(hb, bytes[0..length], tags);
}
