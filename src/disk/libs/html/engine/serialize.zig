// SPDX-License-Identifier: MIT
//! A tree written out as HTML, as the standard serializes a fragment
//! (§13.3): an element's start tag with its attributes, its children,
//! and its end tag unless it serializes as void; text escaped, except
//! in the elements whose text the parser reads raw; comments, processing
//! instructions and the doctype as they are; a shadow root the page
//! made serializable written as a `<template shadowrootmode>` at the
//! start of its host, where asked. A template's children are those of
//! its content.
//!
//! The walk keeps its place in memory of its own, not on the stack, so
//! a page of elements nested ten thousand deep is written as any other.

const std = @import("std");
const mem = std.mem;
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;

pub const Error = memory_mod.Error;

pub const Options = struct {
    /// Only the node's children (`innerHTML`); else the node itself.
    children: bool = false,
    /// Shadow roots made serializable written out with their hosts.
    shadow_roots: bool = false,
};

/// Whether an element serializes as void: it has no end tag and its
/// children are not written.
pub fn isVoid(node: *const Node) bool {
    if (node.kind != tree.ELEMENT or node.space != tree.NS_HTML) return false;
    return switch (tree.tagIn(node)) {
        .area, .base, .br, .col, .embed, .hr, .img, .input, .link, .meta, .source, .track, .wbr => true,
        .basefont, .bgsound, .frame, .keygen, .param => true,
        else => false,
    };
}

/// Whether the parser reads an element's text raw, so it is written
/// as it is (scripting is off: `noscript`'s is escaped).
fn isRawTextParent(node: ?*const Node) bool {
    const p = node orelse return false;
    if (p.kind != tree.ELEMENT or p.space != tree.NS_HTML) return false;
    return switch (tree.tagIn(p)) {
        .style, .script, .xmp, .iframe, .noembed, .noframes, .plaintext => true,
        else => false,
    };
}

/// Where a writing goes next once a container's children are written.
const Close = enum { none, element, shadow_template };

const Frame = struct {
    /// The child to write next; null when the container's are done.
    at: ?*const Node,
    close: Close,
    /// The element whose end tag closes the frame, or the shadow root's
    /// host, whose own children follow its `</template>`.
    element: ?*const Node = null,
};

fn Writer(comptime Sink: type) type {
    return struct {
        const Self = @This();
        sink: Sink,
        options: Options,

        fn put(w: *Self, bytes: []const u8) void {
            w.sink.put(bytes);
        }

        /// Text escaped: `&`, U+00A0, `<` and `>`, and in an attribute
        /// `"` too.
        fn escaped(w: *Self, text: []const u8, attribute: bool) void {
            var start: usize = 0;
            var i: usize = 0;
            while (i < text.len) {
                const c = text[i];
                const replacement: ?[]const u8 = switch (c) {
                    '&' => "&amp;",
                    '<' => "&lt;",
                    '>' => "&gt;",
                    '"' => if (attribute) "&quot;" else null,
                    0xC2 => if (i + 1 < text.len and text[i + 1] == 0xA0) "&nbsp;" else null,
                    else => null,
                };
                if (replacement) |r| {
                    w.put(text[start..i]);
                    w.put(r);
                    i += if (c == 0xC2) 2 else 1;
                    start = i;
                } else {
                    i += 1;
                }
            }
            w.put(text[start..]);
        }

        fn qualified(w: *Self, prefix: ?[*:0]const u8, local: []const u8) void {
            if (prefix) |p| {
                w.put(mem.span(p));
                w.put(":");
            }
            w.put(local);
        }

        fn tagName(w: *Self, node: *const Node) void {
            switch (node.space) {
                tree.NS_HTML, tree.NS_SVG, tree.NS_MATHML => w.put(tree.nameOf(node)),
                else => w.qualified(node.prefix, tree.nameOf(node)),
            }
        }

        fn startTag(w: *Self, node: *const Node) void {
            w.put("<");
            w.tagName(node);
            for (tree.attributesOf(node)) |a| {
                w.put(" ");
                const local = mem.span(a.name);
                switch (a.space) {
                    tree.NS_NONE => w.put(local),
                    tree.NS_XML => {
                        w.put("xml:");
                        w.put(local);
                    },
                    tree.NS_XMLNS => if (mem.eql(u8, local, "xmlns")) w.put("xmlns") else {
                        w.put("xmlns:");
                        w.put(local);
                    },
                    tree.NS_XLINK => {
                        w.put("xlink:");
                        w.put(local);
                    },
                    else => w.qualified(a.prefix, local),
                }
                w.put("=\"");
                w.escaped(a.value[0..a.length], true);
                w.put("\"");
            }
            w.put(">");
        }

        fn shadowTemplate(w: *Self, shadow: *const Node) void {
            const f = shadow.flags;
            w.put(if (f & sdk_html.HTMLNF_CLOSED != 0) "<template shadowrootmode=\"closed\"" else "<template shadowrootmode=\"open\"");
            if (f & sdk_html.HTMLNF_DELEGATES_FOCUS != 0) w.put(" shadowrootdelegatesfocus=\"\"");
            if (f & sdk_html.HTMLNF_SERIALIZABLE != 0) w.put(" shadowrootserializable=\"\"");
            if (f & sdk_html.HTMLNF_MANUAL_SLOTS != 0) w.put(" shadowrootslotassignment=\"manual\"");
            if (f & sdk_html.HTMLNF_CLONABLE != 0) w.put(" shadowrootclonable=\"\"");
            w.put(">");
        }

        /// The shadow root written out with its host, if any is.
        fn shadowOf(w: *Self, node: *const Node) ?*const Node {
            const shadow = node.shadow orelse return null;
            if (!w.options.shadow_roots or shadow.flags & sdk_html.HTMLNF_SERIALIZABLE == 0) return null;
            return shadow;
        }

        /// The first of an element's children as they are written: a
        /// template's are its content's.
        fn firstChild(node: *const Node) ?*const Node {
            if (tree.isHtml(node, .template)) {
                if (node.content) |content| return content.first;
            }
            return node.first;
        }

        /// The frames to write a container's children: a shadow root
        /// first where it has one to write.
        fn open(w: *Self, frames: *List(Frame), memory: Memory, node: *const Node, close: Close) Error!void {
            if (node.kind == tree.ELEMENT) {
                if (w.shadowOf(node)) |shadow| {
                    w.shadowTemplate(shadow);
                    return frames.append(memory, .{ .at = shadow.first, .close = .shadow_template, .element = node });
                }
            }
            try frames.append(memory, .{ .at = firstChild(node), .close = close, .element = node });
        }

        fn run(w: *Self, memory: Memory, node: *const Node) Error!void {
            var frames: List(Frame) = .{};
            defer frames.deinit(memory);
            if (w.options.children or node.kind == tree.DOCUMENT or node.kind == tree.FRAGMENT) {
                if (isVoid(node)) return;
                try w.open(&frames, memory, node, .none);
            } else {
                try frames.append(memory, .{ .at = null, .close = .none });
                try w.one(&frames, memory, node);
            }
            while (frames.len > 0) {
                const top = &frames.room[frames.len - 1];
                const at = top.at orelse {
                    const done = frames.pop().?;
                    switch (done.close) {
                        .none => {},
                        .element => {
                            w.put("</");
                            w.tagName(done.element.?);
                            w.put(">");
                        },
                        .shadow_template => {
                            w.put("</template>");
                            const host = done.element.?;
                            try frames.append(memory, .{ .at = firstChild(host), .close = if (host == node and frames.len == 0 and w.options.children) .none else .element, .element = host });
                        },
                    }
                    continue;
                };
                top.at = at.next;
                try w.one(&frames, memory, at);
            }
        }

        /// One node written: all of it but an element's children, whose
        /// frame is pushed.
        fn one(w: *Self, frames: *List(Frame), memory: Memory, node: *const Node) Error!void {
            switch (node.kind) {
                tree.ELEMENT => {
                    w.startTag(node);
                    if (isVoid(node)) return;
                    try w.open(frames, memory, node, .element);
                },
                tree.TEXT => {
                    const text = node.text.?[0..node.length];
                    if (isRawTextParent(node.parent)) w.put(text) else w.escaped(text, false);
                },
                tree.COMMENT => {
                    w.put("<!--");
                    w.put(node.text.?[0..node.length]);
                    w.put("-->");
                },
                tree.PI => {
                    w.put("<?");
                    w.put(tree.nameOf(node));
                    w.put(" ");
                    w.put(node.text.?[0..node.length]);
                    w.put("?>");
                },
                tree.DOCTYPE => {
                    w.put("<!DOCTYPE ");
                    w.put(tree.nameOf(node));
                    w.put(">");
                },
                tree.DOCUMENT, tree.FRAGMENT => try w.open(frames, memory, node, .none),
                else => {},
            }
        }
    };
}

/// `node` written out into `sink`, whose `put(bytes)` takes each piece.
pub fn serialize(memory: Memory, sink: anytype, node: *const Node, options: Options) Error!void {
    var w = Writer(@TypeOf(sink)){ .sink = sink, .options = options };
    try w.run(memory, node);
}

/// What a test writes into: all of it, kept.
const TestSink = struct {
    out: *std.ArrayList(u8),
    fn put(s: TestSink, bytes: []const u8) void {
        s.out.appendSlice(std.testing.allocator, bytes) catch @panic("out of memory");
    }
};

fn expectWritten(page: []const u8, select_body: bool, options: Options, expected: []const u8) !void {
    const parse = @import("parse.zig");
    const parsed = try parse.parse(memory_mod.test_memory, page, .{});
    defer parsed.doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(std.testing.allocator);
    var node: *const Node = parsed.doc.public.node;
    if (select_body) node = parsed.doc.public.root.?.last.?;
    try serialize(memory_mod.test_memory, TestSink{ .out = &out }, node, options);
    try std.testing.expectEqualStrings(expected, out.items);
}

test "a page written out as the standard writes it" {
    try expectWritten("<!DOCTYPE html><title>A&B</title><p class=\"x\" title='say \"hi\" <now>'>a<b>b</b>&nbsp;c<br>d<!--n--><?pi data>",
        false, .{}, "<!DOCTYPE html><html><head><title>A&amp;B</title></head><body><p class=\"x\" title=\"say &quot;hi&quot; &lt;now&gt;\">a<b>b</b>&nbsp;c<br>d<!--n--><?pi data?></p></body></html>");
    try expectWritten("<body><script>if (a < b && c) x()</script><style>p > q {}</style><noscript><p>a & b</p></noscript><xmp><&></xmp>",
        true, .{ .children = true }, "<script>if (a < b && c) x()</script><style>p > q {}</style><noscript><p>a &amp; b</p></noscript><xmp><&></xmp>");
    try expectWritten("<template><p>in</p></template><svg viewBox=\"0 0 1 1\"><a xlink:href=\"#x\" xml:lang=\"en\"/></svg><math><mi>x</mi></math>",
        true, .{ .children = true }, "<svg viewBox=\"0 0 1 1\"><a xlink:href=\"#x\" xml:lang=\"en\"></a></svg><math><mi>x</mi></math>");
    try expectWritten("<div><template shadowrootmode=\"open\" shadowrootserializable shadowrootclonable><slot></slot></template><span>light</span></div><div><template shadowrootmode=closed>hidden</template>x</div>",
        true, .{ .children = true, .shadow_roots = true }, "<div><template shadowrootmode=\"open\" shadowrootserializable=\"\" shadowrootclonable=\"\"><slot></slot></template><span>light</span></div><div>x</div>");
    try expectWritten("<div><template shadowrootmode=\"open\" shadowrootserializable>s</template>x</div>",
        true, .{ .children = true }, "<div>x</div>");
    try expectWritten("<p>a<img src=x>b", true, .{}, "<body><p>a<img src=\"x\">b</p></body>");
}

test "a template's content, and elements nested deeper than a stack would hold" {
    try expectWritten("<template><p>in</p></template>", false, .{}, "<html><head><template><p>in</p></template></head><body></body></html>");
    var page: std.ArrayList(u8) = .empty;
    defer page.deinit(std.testing.allocator);
    var expected: std.ArrayList(u8) = .empty;
    defer expected.deinit(std.testing.allocator);
    try expected.appendSlice(std.testing.allocator, "<body>");
    for (0..20000) |_| {
        try page.appendSlice(std.testing.allocator, "<div>");
        try expected.appendSlice(std.testing.allocator, "<div>");
    }
    for (0..20000) |_| try expected.appendSlice(std.testing.allocator, "</div>");
    try expected.appendSlice(std.testing.allocator, "</body>");
    try expectWritten(page.items, true, .{}, expected.items);
}
