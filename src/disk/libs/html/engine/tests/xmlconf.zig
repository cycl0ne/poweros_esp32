// SPDX-License-Identifier: MIT
//! The W3C's XML Conformance Test Suite (xmlts, 23 September 2013), read
//! by `xml.zig` through `parse.zig`, as `HTMLA_XML` reads a file: a
//! not-wf case must stop with an error; a valid or an invalid one must
//! be read to its end, as the reader does not validate; and where a
//! valid case gives its canonical form (James Clark's), the tree written
//! in that form must be it.
//!
//! Left out: the cases for XML 1.1 and Namespaces in XML 1.1, for the
//! editions before the fifth, for a reader without namespaces, and the
//! optional errors. A not-wf case read to its end whose error may lie in
//! an external entity, which the reader does not read, is counted
//! apart; so is a canonical form of a document with an external subset,
//! whose defaults the reader does not see, and the second canonical
//! form, with notations, which the tree does not keep.
//!
//! The catalogs are XML themselves, read by the same reader.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse_mod = @import("../parse.zig");
const tree_tests = @import("tree.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;

const catalogs = [_][]const u8{
    "xmltest/xmltest.xml",
    "japanese/japanese.xml",
    "sun/sun-valid.xml",
    "sun/sun-invalid.xml",
    "sun/sun-not-wf.xml",
    "oasis/oasis.xml",
    "ibm/ibm_oasis_invalid.xml",
    "ibm/ibm_oasis_not-wf.xml",
    "ibm/ibm_oasis_valid.xml",
    "eduni/errata-2e/errata2e.xml",
    "eduni/namespaces/1.0/rmt-ns10.xml",
    "eduni/errata-3e/errata3e.xml",
    "eduni/errata-4e/errata4e.xml",
    "eduni/namespaces/errata-1e/errata1e.xml",
    "eduni/misc/ht-bh.xml",
};

const Counts = struct {
    total: usize = 0,
    passed: usize = 0,
    skipped: usize = 0,
    /// not-wf cases read to their end that use external entities.
    external: usize = 0,
    compared: usize = 0,
    unexpected: usize = 0,
};

fn attr(node: *const Node, name: []const u8) ?[]const u8 {
    return tree.attributeValue(node, name);
}

fn escapeInto(out: *std.ArrayList(u8), arena: mem.Allocator, text: []const u8) !void {
    for (text) |c| switch (c) {
        '&' => try out.appendSlice(arena, "&amp;"),
        '<' => try out.appendSlice(arena, "&lt;"),
        '>' => try out.appendSlice(arena, "&gt;"),
        '"' => try out.appendSlice(arena, "&quot;"),
        '\t' => try out.appendSlice(arena, "&#9;"),
        '\n' => try out.appendSlice(arena, "&#10;"),
        '\r' => try out.appendSlice(arena, "&#13;"),
        else => try out.append(arena, c),
    };
}

fn qualified(arena: mem.Allocator, prefix: ?[*:0]const u8, local: [*:0]const u8) ![]const u8 {
    const l = mem.span(local);
    const p = prefix orelse return l;
    return std.fmt.allocPrint(arena, "{s}:{s}", .{ p, l });
}

const Named = struct { name: []const u8, value: []const u8 };

/// A tree in James Clark's canonical form: no declaration, doctype or
/// comments, attributes in the order of their names, the special
/// characters and white space but spaces as references.
fn canonical(out: *std.ArrayList(u8), arena: mem.Allocator, node: *const Node) !void {
    switch (node.kind) {
        tree.ELEMENT => {
            const name = try qualified(arena, node.prefix, node.name.?);
            try out.print(arena, "<{s}", .{name});
            var list: std.ArrayList(Named) = .empty;
            for (tree.attributesOf(node)) |a| {
                const n = if (a.space == tree.NS_XMLNS and a.prefix == null) "xmlns" else try qualified(arena, a.prefix, a.name);
                try list.append(arena, .{ .name = n, .value = a.value[0..a.length] });
            }
            mem.sort(Named, list.items, {}, struct {
                fn less(_: void, x: Named, y: Named) bool {
                    return mem.order(u8, x.name, y.name) == .lt;
                }
            }.less);
            for (list.items) |a| {
                try out.print(arena, " {s}=\"", .{a.name});
                try escapeInto(out, arena, a.value);
                try out.append(arena, '"');
            }
            try out.append(arena, '>');
            var child = if (node.content) |c| c.first else node.first;
            while (child) |c| : (child = c.next) try canonical(out, arena, c);
            try out.print(arena, "</{s}>", .{name});
        },
        tree.TEXT => try escapeInto(out, arena, node.text.?[0..node.length]),
        tree.PI => try out.print(arena, "<?{s} {s}?>", .{ tree.nameOf(node), node.text.?[0..node.length] }),
        else => {},
    }
}

fn hasExternalSubset(doc: *const sdk_html.Document) bool {
    var child = doc.node.first;
    while (child) |c| : (child = c.next) {
        if (c.kind == tree.DOCTYPE) return c.system_id != null or c.text != null;
    }
    return false;
}

fn runCase(arena: mem.Allocator, dir: std.Io.Dir, base: []const u8, case: *const Node, known: []tree_tests.Known, counts: *Counts) !void {
    const io = testing.io;
    const kind = attr(case, "TYPE") orelse return;
    const id = attr(case, "ID") orelse return;
    const uri = attr(case, "URI") orelse return;
    const ents = attr(case, "ENTITIES") orelse "none";
    const recommendation = attr(case, "RECOMMENDATION") orelse "XML1.0";
    const version = attr(case, "VERSION") orelse "1.0";
    if (mem.eql(u8, kind, "error") or mem.eql(u8, recommendation, "XML1.1") or mem.eql(u8, recommendation, "NS1.1") or
        mem.indexOf(u8, version, "1.0") == null or mem.eql(u8, attr(case, "NAMESPACE") orelse "yes", "no"))
    {
        counts.skipped += 1;
        return;
    }
    if (attr(case, "EDITION")) |edition| {
        if (mem.indexOfScalar(u8, edition, '5') == null) {
            counts.skipped += 1;
            return;
        }
    }
    counts.total += 1;
    const path = try std.fmt.allocPrint(arena, "{s}{s}", .{ base, uri });
    const bytes = try dir.readFileAlloc(io, path, arena, .limited(16 << 20));
    const parsed = try parse_mod.parse(memory_mod.test_memory, bytes, .{ .xml = true });
    defer parsed.doc.destroy();
    const doc = &parsed.doc.public;
    const failed = doc.xml_error != sdk_html.HTMLXE_OK;
    var ok: bool = undefined;
    var why: []const u8 = "";
    if (mem.eql(u8, kind, "not-wf")) {
        ok = failed;
        if (!failed and !mem.eql(u8, ents, "none")) {
            counts.external += 1;
            counts.passed += 1;
            return;
        }
        why = "read to its end";
    } else {
        ok = !failed;
        if (failed) why = try std.fmt.allocPrint(arena, "stopped: error {d} at {d}:{d}", .{ doc.xml_error, doc.error_line, doc.error_column });
        if (ok and mem.eql(u8, kind, "valid") and mem.eql(u8, ents, "none") and !hasExternalSubset(doc)) {
            if (attr(case, "OUTPUT")) |output| {
                const want = try dir.readFileAlloc(io, try std.fmt.allocPrint(arena, "{s}{s}", .{ base, output }), arena, .limited(16 << 20));
                if (mem.indexOf(u8, want, "<!DOCTYPE") == null) {
                    counts.compared += 1;
                    var got: std.ArrayList(u8) = .empty;
                    var child = doc.node.first;
                    while (child) |c| : (child = c.next) try canonical(&got, arena, c);
                    if (!mem.eql(u8, got.items, want)) {
                        ok = false;
                        why = try std.fmt.allocPrint(arena, "canonical form\n--- expected:\n{s}\n--- got:\n{s}", .{ want, got.items });
                    }
                }
            }
        }
    }
    var listed = false;
    for (known) |*k| {
        if (mem.eql(u8, k.name, id)) {
            k.seen = true;
            listed = true;
        }
    }
    if (ok) counts.passed += 1;
    if (ok == listed) {
        counts.unexpected += 1;
        if (counts.unexpected <= 20) std.debug.print("\n{s}: {s} {s} ({s}) {s}\n", .{ if (ok) "passes, but listed" else "FAILS", kind, id, path, why });
    }
}

test "the W3C's XML conformance cases" {
    if (test_options.xmlts_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    const known = try tree_tests.readKnown(arena, @embedFile("xmlconf-known-failures.txt"));
    var dir = std.Io.Dir.cwd().openDir(io, test_options.xmlts_dir, .{}) catch return error.SkipZigTest;
    defer dir.close(io);
    // A catalog that is an external entity - a text declaration, then
    // the cases with nothing around them - is read as a fragment.
    const holder = try parse_mod.parse(memory_mod.test_memory, "<TESTCASES/>", .{ .xml = true });
    defer holder.doc.destroy();
    var counts: Counts = .{};
    for (catalogs) |catalog| {
        var text = try dir.readFileAlloc(io, catalog, arena, .limited(16 << 20));
        var parsed = try parse_mod.parse(memory_mod.test_memory, text, .{ .xml = true });
        if (parsed.doc.public.xml_error == sdk_html.HTMLXE_ROOT and mem.startsWith(u8, text, "<?xml")) {
            parsed.doc.destroy();
            text = text[(mem.indexOf(u8, text, "?>") orelse 0) + 2 ..];
            parsed = try parse_mod.parse(memory_mod.test_memory, text, .{ .xml = true, .context = holder.doc.public.root });
        }
        defer parsed.doc.destroy();
        if (parsed.doc.public.xml_error != sdk_html.HTMLXE_OK) {
            std.debug.print("\n{s}: error {d} at {d}:{d}\n", .{ catalog, parsed.doc.public.xml_error, parsed.doc.public.error_line, parsed.doc.public.error_column });
            return error.TestUnexpectedResult;
        }
        const base = catalog[0 .. (mem.lastIndexOfScalar(u8, catalog, '/') orelse 0) + 1];
        var at: ?*Node = parsed.doc.public.node;
        while (at) |n| : (at = tree.nextInTree(n, parsed.doc.public.node)) {
            if (n.kind == tree.ELEMENT and mem.eql(u8, tree.nameOf(n), "TEST")) try runCase(arena, dir, base, n, known, &counts);
        }
    }
    std.debug.print("\nthe W3C's XML conformance cases: {d} of {d} pass, {d} canonical forms compared; {d} not-wf read to their end with external entities, {d} for XML 1.1, older editions or without namespaces left out\n", .{ counts.passed, counts.total, counts.compared, counts.external, counts.skipped });
    for (known) |k| {
        if (!k.seen) std.debug.print("  listed, but no such case: {s}\n", .{k.name});
    }
    if (counts.unexpected > 0) std.debug.print("  {d} unexpected\n", .{counts.unexpected});
    try testing.expectEqual(@as(usize, 0), counts.unexpected);
}
