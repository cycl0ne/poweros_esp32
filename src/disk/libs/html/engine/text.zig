// SPDX-License-Identifier: MIT
//! A node's text as it reads: the standard's `innerText` (§3.2.7, the
//! rendered text collection steps) with the HTML standard's own
//! rendering (§15) in place of a page's style, which html.library 1.0
//! does not work out yet. Its children are walked through the flat tree,
//! what the rendering does not show left out - `head`, scripts,
//! templates, `[hidden]`, a `dialog` not open, a closed `details` but
//! its summary, a select's all but its options, the insides of images,
//! frames and form controls, SVG's text but in `<text>`; white space
//! collapsed as CSS collapses it and kept in `pre` and its kin; a line
//! around each block and two around a paragraph, a line for `<br>`, a
//! tab between a row's cells and a line between its rows.
//!
//! A node the rendering does not show reads as all the text under it,
//! as it is (`textContent`): a `<title>`, a script. A text node reads as
//! its own text, its white space collapsed unless kept and its ends
//! dropped.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const tree = @import("tree.zig");
const flat = @import("flat.zig");

const Node = tree.Node;
const Tag = tree.Tag;

pub const Error = memory_mod.Error;

const tag_count = @typeInfo(Tag).@"enum".fields.len;

fn tagSet(comptime tags: []const Tag) [tag_count]bool {
    var set = [_]bool{false} ** tag_count;
    for (tags) |t| set[@intFromEnum(t)] = true;
    return set;
}

/// `display: none` in the standard's rendering.
const hidden_tags = tagSet(&.{ .area, .base, .basefont, .datalist, .head, .link, .meta, .noembed, .noframes, .param, .rp, .script, .style, .template, .title });

/// Block-level boxes in the standard's rendering: a line before and
/// after their text.
const block_tags = tagSet(&.{
    .html,     .body,    .address, .blockquote, .center,  .dialog,   .div,        .figure, .figcaption, .footer,
    .form,     .header,  .hr,      .legend,     .listing, .main,     .plaintext,  .pre,    .search,     .xmp,
    .article,  .aside,   .h1,      .h2,         .h3,      .h4,       .h5,         .h6,     .hgroup,     .nav,
    .section,  .dir,     .dd,      .dl,         .dt,      .menu,     .ol,         .ul,     .li,         .table,
    .caption,  .fieldset, .details, .summary,   .optgroup, .option,  .frameset,
});

/// Table rows and cells, and the groups of rows: each its own box, the
/// white space at its ends dropped.
const table_tags = tagSet(&.{ .td, .th, .tr, .thead, .tbody, .tfoot });

/// Replaced elements and form controls: one thing on the line, their
/// children not shown. (With scripting off a canvas shows its children;
/// an object shows them as nothing it would load is.)
const atomic_tags = tagSet(&.{ .img, .iframe, .video, .audio, .embed, .input, .textarea, .meter, .progress, .frame });

/// Inline blocks: on the line as one thing, the white space at the ends
/// of what they hold dropped.
const inline_block_tags = tagSet(&.{ .button, .marquee });

/// White space kept as it is (`white-space: pre`).
const pre_tags = tagSet(&.{ .pre, .listing, .plaintext, .xmp });

inline fn inSet(set: *const [tag_count]bool, node: *const Node) bool {
    return node.kind == tree.ELEMENT and node.space == tree.NS_HTML and set[node.tag];
}

fn isCollapsible(c: u8) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r';
}

fn Collector(comptime Sink: type) type {
    return struct {
        const Self = @This();
        sink: Sink,
        /// Line breaks wanted before the next text (the most asked for);
        /// dropped at the start and the end.
        breaks: u8 = 0,
        started: bool = false,
        /// A collapsed space waiting for more on the line.
        space: bool = false,
        /// At the start of a line, where white space is dropped.
        line_start: bool = true,
        pre_depth: usize = 0,

        fn string(c: *Self, s: []const u8) void {
            if (s.len == 0) return;
            if (c.started) {
                var n = c.breaks;
                while (n > 0) : (n -= 1) c.sink.put("\n");
            }
            c.breaks = 0;
            c.started = true;
            c.sink.put(s);
        }

        fn requireBreaks(c: *Self, n: u8) void {
            c.endLine();
            c.breaks = @max(c.breaks, n);
        }

        /// A line ends: a space waiting at its end is dropped.
        fn endLine(c: *Self) void {
            c.space = false;
            c.line_start = true;
        }

        /// Something on the line that is not white space: a space before
        /// it is kept.
        fn content(c: *Self) void {
            if (c.space) c.string(" ");
            c.space = false;
            c.line_start = false;
        }

        fn text(c: *Self, s: []const u8) void {
            if (c.pre_depth > 0) {
                c.string(s);
                if (s.len > 0) c.line_start = s[s.len - 1] == '\n';
                return;
            }
            var i: usize = 0;
            while (i < s.len) {
                if (isCollapsible(s[i])) {
                    if (!c.line_start) c.space = true;
                    i += 1;
                    continue;
                }
                var end = i;
                while (end < s.len and !isCollapsible(s[end])) end += 1;
                c.content();
                c.string(s[i..end]);
                i = end;
            }
        }
    };
}

fn isCell(node: *const Node) bool {
    return tree.isHtml(node, .td) or tree.isHtml(node, .th);
}

fn isRowGroup(node: *const Node) bool {
    return tree.isHtml(node, .thead) or tree.isHtml(node, .tbody) or tree.isHtml(node, .tfoot);
}

fn hasRow(group: *const Node) bool {
    var at = group.first;
    while (at) |n| : (at = n.next) {
        if (tree.isHtml(n, .tr)) return true;
    }
    return false;
}

/// Whether a cell has another after it in its row.
fn hasCellAfter(cell: *const Node) bool {
    var at = cell.next;
    while (at) |n| : (at = n.next) {
        if (isCell(n)) return true;
    }
    return false;
}

/// Whether a row has another after it in its table, in its own group or
/// in one after it.
fn hasRowAfter(row: *const Node) bool {
    const parent = row.parent orelse return false;
    const direct = tree.isHtml(parent, .table);
    var at = row.next;
    while (at) |n| : (at = n.next) {
        if (tree.isHtml(n, .tr)) return true;
        if (direct and isRowGroup(n) and hasRow(n)) return true;
    }
    if (!isRowGroup(parent)) return false;
    const table = parent.parent orelse return false;
    if (!tree.isHtml(table, .table)) return false;
    var group = parent.next;
    while (group) |n| : (group = n.next) {
        if (tree.isHtml(n, .tr)) return true;
        if (isRowGroup(n) and hasRow(n)) return true;
    }
    return false;
}

/// The first summary a details holds, which a closed one shows.
fn firstSummary(details: *const Node) ?*const Node {
    var at = details.first;
    while (at) |n| : (at = n.next) {
        if (tree.isHtml(n, .summary)) return n;
    }
    return null;
}

/// SVG's elements that draw nothing of what they hold.
const svg_hidden = [_][]const u8{ "title", "desc", "defs", "style", "script", "symbol", "metadata", "clipPath", "mask", "pattern", "marker", "linearGradient", "radialGradient", "filter" };

/// Whether an element and what it holds are not rendered.
fn isHidden(node: *const Node) bool {
    switch (node.space) {
        tree.NS_HTML => {
            if (inSet(&hidden_tags, node)) return true;
            if (tree.attribute(node, "hidden") != null and !tree.isHtml(node, .embed)) return true;
            if (tree.isHtml(node, .dialog) and tree.attribute(node, "open") == null) return true;
            if (tree.isHtml(node, .input)) {
                if (tree.attributeValue(node, "type")) |t| if (std.ascii.eqlIgnoreCase(t, "hidden")) return true;
            }
        },
        tree.NS_SVG => {
            const name = tree.nameOf(node);
            for (svg_hidden) |n| if (mem.eql(u8, n, name)) return true;
        },
        tree.NS_MATHML => {
            const name = tree.nameOf(node);
            if (mem.eql(u8, name, "annotation") or mem.eql(u8, name, "annotation-xml")) return true;
        },
        else => {},
    }
    return false;
}

/// Whether `child` is left out of `parent`'s boxes: a select shows only
/// its options and groups of options, a group only its options, a
/// closed details only its first summary.
fn isLeftOut(parent: *const Node, child: *const Node) bool {
    if (tree.isHtml(parent, .select)) return !(tree.isHtml(child, .option) or tree.isHtml(child, .optgroup));
    if (tree.isHtml(parent, .optgroup)) return !tree.isHtml(child, .option);
    if (tree.isHtml(parent, .details) and tree.attribute(parent, "open") == null) return firstSummary(parent) != child;
    return false;
}

/// Whether text in SVG is drawn: in a `<text>`, or in a `foreignObject`.
fn isDrawnInSvg(node: *const Node) bool {
    var at = node.parent;
    while (at) |p| : (at = p.parent) {
        if (p.kind != tree.ELEMENT or p.space != tree.NS_SVG) return false;
        const name = tree.nameOf(p);
        if (mem.eql(u8, name, "text") or mem.eql(u8, name, "foreignObject")) return true;
    }
    return false;
}

/// Whether a node is rendered: it and all it is in, up the flat tree,
/// shown. A fragment read as a document is; a template's content and a
/// node placed nowhere are not.
fn isRendered(node: *const Node) bool {
    var at = node;
    while (true) {
        if (at.kind == tree.ELEMENT and isHidden(at)) return false;
        if (at.kind == tree.TEXT) {
            if (at.parent) |p| if (p.kind == tree.ELEMENT and p.space == tree.NS_SVG and !isDrawnInSvg(at)) return false;
        }
        const parent = at.parent orelse {
            if (at.host) |host| {
                if (host.shadow != at) return false;
                at = host;
                continue;
            }
            const document = at.document orelse return false;
            return document.node == at;
        };
        if (isLeftOut(parent, at) or inSet(&atomic_tags, parent)) return false;
        if (parent.kind == tree.ELEMENT and parent.shadow != null) {
            at = flat.assignedSlot(parent, at) orelse return false;
            continue;
        }
        at = parent;
    }
}

/// Whether white space at `node` is kept: it or an element it is in
/// keeps it.
fn isKept(node: *const Node) bool {
    var at: ?*const Node = node;
    while (at) |n| : (at = n.parent orelse n.host) {
        if (inSet(&pre_tags, n)) return true;
    }
    return false;
}

/// All the text under `node`, as it is.
fn descendantText(sink: anytype, node: *const Node) void {
    var at = tree.nextInTree(node, node);
    while (at) |n| : (at = tree.nextInTree(n, node)) {
        if (n.kind == tree.TEXT) sink.put(n.text.?[0..n.length]);
    }
}

/// A node's text as it reads, into `sink`, whose `put(bytes)` takes each
/// piece.
pub fn text(memory: Memory, sink: anytype, node: *const Node) Error!void {
    var c = Collector(@TypeOf(sink)){ .sink = sink };
    switch (node.kind) {
        tree.TEXT => {
            const data = node.text.?[0..node.length];
            if (!isRendered(node) or isKept(node)) return sink.put(data);
            return c.text(data);
        },
        tree.ELEMENT, tree.DOCUMENT, tree.FRAGMENT => {},
        else => return,
    }
    if (!isRendered(node)) return descendantText(sink, node);
    if (inSet(&atomic_tags, node)) return;
    if (isKept(node)) c.pre_depth = 1;
    var w = try flat.Walker.init(memory, node);
    defer w.deinit();
    // Only what the node holds is read, not the node's own lines.
    _ = try w.next();
    while (try w.next()) |event| switch (event) {
        .enter => |n| {
            if (n.parent) |p| if (isLeftOut(p, n)) {
                w.skipChildren();
                continue;
            };
            switch (n.kind) {
                tree.TEXT => {
                    if (n.parent) |p| if (p.kind == tree.ELEMENT and p.space == tree.NS_SVG and !isDrawnInSvg(n)) continue;
                    c.text(n.text.?[0..n.length]);
                },
                tree.ELEMENT => {
                    if (isHidden(n)) {
                        w.skipChildren();
                        continue;
                    }
                    if (inSet(&atomic_tags, n)) {
                        c.content();
                        w.skipChildren();
                        continue;
                    }
                    if (tree.isHtml(n, .br)) {
                        c.endLine();
                        c.string("\n");
                        w.skipChildren();
                        continue;
                    }
                    if (tree.isHtml(n, .p)) {
                        c.requireBreaks(2);
                    } else if (inSet(&block_tags, n)) {
                        c.requireBreaks(1);
                    } else if (inSet(&table_tags, n)) {
                        c.endLine();
                    } else if (inSet(&inline_block_tags, n)) {
                        c.content();
                        c.line_start = true;
                    }
                    if (inSet(&pre_tags, n)) c.pre_depth += 1;
                },
                else => {},
            }
        },
        .leave => |n| {
            if (n == node or n.kind != tree.ELEMENT) continue;
            if (inSet(&pre_tags, n)) c.pre_depth -= 1;
            if (tree.isHtml(n, .p)) {
                c.requireBreaks(2);
            } else if (inSet(&block_tags, n)) {
                c.requireBreaks(1);
            } else if (isCell(n)) {
                c.endLine();
                if (hasCellAfter(n)) c.string("\t");
            } else if (tree.isHtml(n, .tr)) {
                c.endLine();
                if (hasRowAfter(n)) c.string("\n");
            } else if (inSet(&table_tags, n)) {
                c.endLine();
            } else if (inSet(&inline_block_tags, n)) {
                c.space = false;
                c.line_start = false;
            }
        },
    };
}

const TestSink = struct {
    out: *std.ArrayList(u8),
    fn put(s: TestSink, bytes: []const u8) void {
        s.out.appendSlice(std.testing.allocator, bytes) catch @panic("out of memory");
    }
};

fn expectText(page: []const u8, id: ?[]const u8, expected: []const u8) !void {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    const node: *const Node = if (id) |i| tree.findId(parsed.doc.public.node, i).? else parsed.doc.public.node;
    try text(memory_mod.test_memory, TestSink{ .out = &out }, node);
    try std.testing.expectEqualStrings(expected, out.items);
}

test "a page's text as it reads" {
    try expectText("<title>T</title><h1> The   title </h1>\n<p>One <b> two </b>\n three.</p><p>Four<br>  five</p>", null, "The title\n\nOne two three.\n\nFour\nfive");
    try expectText("<div>a<div>b</div>c</div><pre>  x\n  y</pre>z", null, "a\nb\nc\n  x\n  y\nz");
    try expectText("<table><tr><td>1<td> 2 <tr><td>3<td>4</table>after", null, "1\t2\n3\t4\nafter");
    try expectText("<table><thead><tr><th>h</thead><tbody><tr><td>b</table>", null, "h\nb");
    try expectText("<ul><li>a<li>b</ul><script>no</script><p hidden>no</p><template>no</template><dialog>no</dialog>", null, "a\nb");
    try expectText("a <img src=x> b <button> OK </button> c <textarea>no</textarea>d", null, "a  b OK c d");
    try expectText("<details><summary>S</summary>hidden</details><details open><summary>S</summary>shown</details>", null, "S\nS\nshown");
    try expectText("<div><template shadowrootmode=open>[<slot></slot>]</template>light</div>", null, "[light]");
    try expectText("<svg><title>no</title><text>yes</text>no<foreignObject>fo</foreignObject></svg><math><mi>x</mi><semantics><mn>1</mn><annotation>no</annotation></semantics></math>", null, "yesfox1");
    try expectText("a<select><option>A</option>no<optgroup label=g><option>B</option></optgroup></select>b", null, "a\nA\nB\nb");
    try expectText("<canvas>fallback</canvas><video>no</video>", null, "fallback");
}

test "a node's own text: only what it holds, and as it is where not shown" {
    try expectText("<p id=p> One <b>two</b> </p>", "p", "One two");
    try expectText("<table><tr><td id=c>cell<td>next</table>", "c", "cell");
    try expectText("<title id=t> The  title </title>", "t", " The  title ");
    try expectText("<pre id=p>  a\n  b</pre>", "p", "  a\n  b");
    try expectText("<div hidden id=h><p>a</p> <p>b</p></div>", "h", "a b");
    try expectText("<div id=h><template shadowrootmode=open><b id=in>in <slot></slot></b></template>  light  </div>", "h", "in light");
}
