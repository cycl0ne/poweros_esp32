// SPDX-License-Identifier: MIT
//! HTMLText: a node's text as it reads.

const sdk = @import("sdk");
const html = sdk.html;
const engine = @import("html");
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _cut = @import("_cut.zig");

/// A node's text as a reader of the page sees it, a block a line, as
/// `innerText` reads it.
///
/// SYNOPSIS:
/// ```zig
/// fn HTMLText(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize) usize
/// ```
///
/// SINCE: 1.0. LVO -48.
///
/// INPUTS:
/// - `node`: an element, a document's node, a fragment or a text node;
///   null, or another kind of node, has no text.
/// - `buffer`: where the text goes; null to only measure it.
/// - `size`: the buffer's size in bytes, its NUL included.
///
/// RESULT:
/// How long the whole text is in bytes, UTF-8, its NUL aside - more
/// than fits when the buffer was too small. 0, and an empty buffer,
/// without the memory.
///
/// BEHAVIOR:
/// What the node holds is read as HTML's own rendering shows it, no
/// page's style asked: what it does not show is left out - the `head`,
/// scripts and styles, templates, `[hidden]`, a `dialog` not open, a
/// closed `details` but its summary, a select but its options, what an
/// image, a frame or a form control holds, SVG's text outside `<text>`.
/// White space is collapsed as CSS collapses it, and kept in `pre` and
/// its kin; a block is a line of its own, a paragraph has an empty line
/// before and after, `<br>` ends a line, a table's cells have a tab
/// between them and its rows a line each. A shadow root's slots read
/// the light nodes given to them. A node that is not shown, a `title` or
/// a `script`, reads as all the text in it, as it is; a text node as its
/// own text.
///
/// What fits is written, and a NUL after it whenever `size` is not 0,
/// so a buffer too small holds the text's start, cut perhaps inside a
/// character; a second call with a buffer of the answer plus one holds
/// all of it.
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
/// BUGS:
/// html.library 1.0 knows no page's style: an element a sheet hides,
/// or shows otherwise than HTML's rendering, reads as that rendering
/// shows it.
///
/// SEE ALSO:
/// `FormatHTML`, `QueryHTML`
///
/// EXAMPLES:
/// ```zig
/// var title: [256]u8 = undefined;
/// _ = hb.HTMLText(hb.QueryHTML(document.node, "title"), &title, title.len);
/// ```
pub fn HTMLText(hb: *HTMLBase, node: ?*const html.Node, buffer: ?[*]u8, size: usize) usize {
    var sink = _cut.Sink{ .buffer = buffer, .size = if (buffer == null) 0 else size };
    const n = node orelse return sink.finish(true);
    const ended = if (engine.text.text(_base.memoryOf(hb), &sink, n)) true else |_| false;
    return sink.finish(ended);
}
