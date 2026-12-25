// SPDX-License-Identifier: MIT
//! A page read into a document (§13.2): the encoding its bytes are in
//! found, the bytes decoded, tokenized and built into the tree; read a
//! second time, certain of it, where a `<meta>` past the prescan's
//! 1024 bytes names another encoding. A fragment is read the same way
//! inside the element it is for (§13.4), in the encoding given, else
//! UTF-8. XML is read by `xml.zig`, in the encoding of its byte order
//! mark, the caller's, its XML declaration's, else UTF-8.

const std = @import("std");
const memory_mod = @import("memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("tree.zig");
const encoding = @import("encoding.zig");
const builder_mod = @import("builder.zig");
const xml = @import("xml.zig");
const dom = @import("dom.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;
const Doc = tree.Doc;

pub const Error = memory_mod.Error;

pub const Options = struct {
    /// The encoding the caller says the bytes are in (`HTMLA_Charset`).
    given: ?encoding.Encoding = null,
    /// For a fragment, the element it is read in, and the quirks mode of
    /// that element's document.
    context: ?*const Node = null,
    context_quirks: u32 = sdk_html.HTMLQ_NONE,
    /// Whether `<template shadowrootmode>` attaches a shadow root.
    allow_shadow_roots: bool = true,
    /// The address the page came from (`HTMLA_Address`).
    address: ?[]const u8 = null,
    /// The bytes are XML (`HTMLA_XML`).
    xml: bool = false,
    /// The document is an iframe's `srcdoc`, never in quirks mode
    /// (HTML's §13.2.6.4.1; since 1.75).
    srcdoc: bool = false,
};

pub const Parsed = struct {
    doc: *Doc,
    /// The encoding the standard found for the bytes, and what said so;
    /// `doc.public.charset` names it. Since 1.24 every encoding is
    /// decoded; before, a Chinese, Japanese or Korean one was read as
    /// windows-1252, which `charset` named.
    encoding: encoding.Encoding,
    source: encoding.Source,
};

/// The encoding a fragment's bytes are read in: their byte order mark's,
/// the one given, or UTF-8.
fn fragmentEncoding(bytes: []const u8, given: ?encoding.Encoding) encoding.Sniffed {
    if (encoding.bomOf(bytes)) |bom| return .{ .encoding = bom[0], .confidence = .certain, .source = .bom };
    if (given) |g| return .{ .encoding = g, .confidence = .certain, .source = .given };
    return .{ .encoding = .utf_8, .confidence = .certain, .source = .default };
}

/// The encoding XML's bytes are read in: their byte order mark's, the
/// one given, their XML declaration's, else UTF-8, XML's own.
fn xmlEncoding(bytes: []const u8, given: ?encoding.Encoding) encoding.Sniffed {
    if (encoding.bomOf(bytes)) |bom| return .{ .encoding = bom[0], .confidence = .certain, .source = .bom };
    if (given) |g| return .{ .encoding = g, .confidence = .certain, .source = .given };
    if (encoding.xmlEncoding(bytes)) |e| return .{ .encoding = e, .confidence = .certain, .source = .meta };
    return .{ .encoding = .utf_8, .confidence = .certain, .source = .utf8 };
}

fn parseXml(memory: Memory, bytes: []const u8, options: Options) Error!Parsed {
    const fragment = options.context != null;
    const sniffed = if (fragment) fragmentEncoding(bytes, options.given) else xmlEncoding(bytes, options.given);
    var text: List(u8) = .{};
    defer text.deinit(memory);
    // Bytes not of the encoding are an error to XML: what is before them
    // is read, and reading stops there.
    const malformed = try encoding.decodeChecked(memory, bytes, sniffed.encoding, &text);
    const doc = Doc.create(memory, if (fragment) tree.FRAGMENT else tree.DOCUMENT) orelse return error.OutOfMemory;
    errdefer doc.destroy();
    try xml.parse(doc, memory, text.items()[0 .. malformed orelse text.len], .{
        .context = options.context,
        .cut = malformed != null,
        .found = if (sniffed.source == .given) null else sniffed.encoding,
    });
    try finish(doc, sniffed, options);
    if (options.context == null) try closeExclusiveDetails(memory, doc.public.node);
    return .{ .doc = doc, .encoding = sniffed.encoding, .source = sniffed.source };
}

pub fn parse(memory: Memory, bytes: []const u8, options: Options) Error!Parsed {
    if (options.xml) return parseXml(memory, bytes, options);
    const fragment = options.context != null;
    var sniffed = if (fragment) fragmentEncoding(bytes, options.given) else encoding.sniff(bytes, options.given);
    var text: List(u8) = .{};
    defer text.deinit(memory);
    while (true) {
        text.clear();
        try encoding.decode(memory, bytes, sniffed.encoding, &text);
        const doc = Doc.create(memory, if (fragment) tree.FRAGMENT else tree.DOCUMENT) orelse return error.OutOfMemory;
        var b = builder_mod.Builder.init(doc, memory, .{
            .context = options.context,
            .context_quirks = options.context_quirks,
            .allow_shadow_roots = options.allow_shadow_roots,
            .srcdoc = options.srcdoc,
            .encoding = sniffed.encoding,
            .confidence = sniffed.confidence,
        });
        defer b.deinit();
        b.run(text.items()) catch |e| {
            doc.destroy();
            switch (e) {
                error.ChangeEncoding => {
                    sniffed = .{ .encoding = b.change_to.?, .confidence = .certain, .source = .meta };
                    continue;
                },
                error.OutOfMemory => return error.OutOfMemory,
            }
        };
        errdefer doc.destroy();
        try finish(doc, sniffed, options);
        if (!fragment) try closeExclusiveDetails(memory, doc.public.node);
        return .{ .doc = doc, .encoding = sniffed.encoding, .source = sniffed.source };
    }
}

/// HTML's "ensure details exclusivity by closing the given element if
/// needed", done as each `<details>` is put in the tree, as Chrome 159
/// does it for those the parser puts there (since 1.75): one with a
/// `name` and `open` closed where one before it in the tree with that
/// name is open.
fn closeExclusiveDetails(memory: Memory, top: *Node) Error!void {
    var open: List([]const u8) = .{};
    defer open.deinit(memory);
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (!tree.isHtml(n, .details) or tree.attribute(n, "open") == null) continue;
        const name = tree.attributeValue(n, "name") orelse continue;
        if (name.len == 0) continue;
        for (open.items()) |o| {
            if (std.mem.eql(u8, o, name)) {
                dom.removeAttribute(n, "open");
                break;
            }
        } else try open.append(memory, name);
    }
}

fn finish(doc: *Doc, sniffed: encoding.Sniffed, options: Options) Error!void {
    const public = &doc.public;
    public.charset = encoding.nameOf(sniffed.encoding);
    public.charset_source = @intFromEnum(sniffed.source);
    if (options.context != null) {
        public.flags |= sdk_html.HTMLDF_FRAGMENT;
    } else {
        var child = public.node.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == tree.ELEMENT) {
                public.root = c;
                break;
            }
        }
    }
    if (options.address) |a| public.address = (doc.dupeZ(a) orelse return error.OutOfMemory).ptr;
}

test "a page read into its tree" {
    const parsed = try parse(memory_mod.test_memory, "<!DOCTYPE html><p>One<p>Two", .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    const html = doc.root.?;
    try std.testing.expect(tree.isHtml(html, .html));
    const body = html.last.?;
    try std.testing.expect(tree.isHtml(body, .body));
    try std.testing.expect(tree.isHtml(body.first.?, .p));
    try std.testing.expectEqualStrings("One", body.first.?.first.?.text.?[0..body.first.?.first.?.length]);
    try std.testing.expectEqual(sdk_html.HTMLQ_NONE, doc.quirks);
}

test "a page in Shift_JIS, as its meta names it, read in it" {
    const parsed = try parse(memory_mod.test_memory, "<meta charset=shift_jis><p>\x93\xFA\x96\x7B", .{});
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    try std.testing.expectEqualStrings("Shift_JIS", std.mem.span(doc.charset));
    try std.testing.expectEqual(sdk_html.HTMLCS_META, doc.charset_source);
    try std.testing.expectEqual(@as(u32, 0), doc.flags & sdk_html.HTMLDF_UNREAD_CHARSET);
    const p = doc.root.?.last.?.first.?;
    try std.testing.expect(tree.isHtml(p, .p));
    try std.testing.expectEqualStrings("\u{65E5}\u{672C}", p.first.?.text.?[0..p.first.?.length]);
}

test "XML in the encoding its declaration names" {
    const parsed = try parse(memory_mod.test_memory, "<?xml version='1.0' encoding='iso-8859-1'?>\r\n<a>caf\xE9\r\n</a>", .{ .xml = true });
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    try std.testing.expectEqualStrings("windows-1252", std.mem.span(doc.charset));
    try std.testing.expectEqual(sdk_html.HTMLCS_META, doc.charset_source);
    try std.testing.expect(doc.flags & sdk_html.HTMLDF_XML != 0);
    const text = doc.root.?.first.?;
    try std.testing.expectEqualStrings("caf\u{E9}\n", text.text.?[0..text.length]);
}

test "a meta past the prescan reads the page again" {
    var page: std.ArrayList(u8) = .empty;
    defer page.deinit(std.testing.allocator);
    try page.appendSlice(std.testing.allocator, "<!-- ");
    try page.appendNTimes(std.testing.allocator, 'x', 1100);
    try page.appendSlice(std.testing.allocator, " --><meta charset=iso-8859-2><p>\xB1");
    const parsed = try parse(memory_mod.test_memory, page.items, .{});
    defer parsed.doc.destroy();
    try std.testing.expectEqual(encoding.Encoding.iso_8859_2, parsed.encoding);
    try std.testing.expectEqualStrings("ISO-8859-2", std.mem.span(parsed.doc.public.charset));
}
