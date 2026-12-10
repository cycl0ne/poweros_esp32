// SPDX-License-Identifier: MIT
//! FormatHTML: a node written out as HTML.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _cut = @import("_cut.zig");

/// A node written out as the HTML standard serialises it, as
/// `outerHTML`, or with `HTMLFF_CHILDREN` `innerHTML`, has it.
///
/// SYNOPSIS:
/// ```zig
/// fn FormatHTML(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize, flags: u32) usize
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `node`: any node; a document's node writes the whole page, its
///   doctype included. Null writes nothing.
/// - `buffer`: where the text goes; null to only measure it.
/// - `size`: the buffer's size in bytes, its NUL included.
/// - `flags`: `HTMLFF_CHILDREN` - only what the node holds, not the
///   node; `HTMLFF_SHADOW_ROOTS` - the shadow roots made serialisable
///   (`shadowrootserializable`) written in their hosts as
///   `<template shadowrootmode>`, as `getHTML({ serializableShadowRoots:
///   true })` writes them. 0 for the node with what it holds.
///
/// RESULT:
/// How long the whole text is in bytes, UTF-8, its NUL aside - more
/// than fits when the buffer was too small. 0, and an empty buffer,
/// without the memory.
///
/// BEHAVIOR:
/// Elements are written by their qualified names, attributes in their
/// order with values in double quotes, `&`, the no-break space, `"`, `<`
/// and `>` escaped in them and all but `"` in text, but in `script`,
/// `style` and the other elements whose text is raw; void
/// elements without an end tag; a template's content inside it.
/// Comments, processing instructions and the doctype as the standard
/// writes them. The text read back by `ParseHTMLTagList` makes the same
/// tree, but where the standard says it may not - a `<p>` put into
/// another by `InsertHTMLNode`, say.
///
/// What fits is written, and a NUL after it whenever `size` is not 0;
/// a second call with a buffer of the answer plus one holds all of it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none taken; the caller keeps other tasks off the document.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The buffer is the caller's. The room the walk keeps its place in is
/// the call's own, given back before it answers.
///
/// NOTES:
/// The tree is walked without recursion: a page nested however deep
/// takes no more of the caller's stack.
///
/// BUGS:
/// A document read as XML is written as HTML, not as XML: an empty
/// element gets an end tag, a namespace's declarations are not written,
/// and a CDATA section is written as the text it holds.
///
/// SEE ALSO:
/// `HTMLText`, `ParseHTMLTagList`
///
/// EXAMPLES:
/// ```zig
/// const length = hb.FormatHTML(document.node, null, 0, 0);
/// const page: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return);
/// _ = hb.FormatHTML(document.node, page, length + 1, 0);
/// ```
pub fn FormatHTML(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize, flags: u32) usize {
    var sink = _cut.Sink{ .buffer = buffer, .size = if (buffer == null) 0 else size };
    const n = node orelse return sink.finish(true);
    const options = engine.serialize.Options{
        .children = flags & html.HTMLFF_CHILDREN != 0,
        .shadow_roots = flags & html.HTMLFF_SHADOW_ROOTS != 0,
    };
    const ended = if (engine.serialize.serialize(_base.memoryOf(hb), &sink, n, options)) true else |_| false;
    return sink.finish(ended);
}
