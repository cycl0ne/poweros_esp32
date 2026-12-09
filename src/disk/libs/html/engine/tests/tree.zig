// SPDX-License-Identifier: MIT
//! The tree builder against the tree-construction cases of
//! web-platform-tests (html/syntax/parsing/resources/*.dat, BSD-3,
//! fetched by scripts/fetch-wpt.sh into toolchain/wpt; html5lib-tests
//! moved its own there): each case read - as a document, or as a
//! fragment in the element it names - and its tree written out as the
//! cases write theirs, then compared.
//!
//! The library reads with scripting off: a case for scripting on only
//! (`#script-on`) is skipped, and so are the `scripted_*` files, whose
//! scripts change the page as it is read. The parse errors a case
//! lists are not compared: the library reports none. A case that fails
//! is listed in `tree-known-failures.txt` with why; one that fails
//! unlisted, or passes listed, fails the test.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const test_options = @import("test_options");
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse_mod = @import("../parse.zig");
const sdk_html = @import("sdk").html;

const Node = tree.Node;

pub const Case = struct {
    index: usize,
    description: []const u8 = "",
    data: []const u8 = "",
    /// The context element of a fragment case, as the case names it:
    /// `td`, `svg path`, `math mi`.
    fragment: ?[]const u8 = null,
    script: enum { both, on, off } = .both,
    document: []const u8 = "",
};

const Section = enum { none, description, data, errors, new_errors, fragment, document };

fn sectionOf(line: []const u8) ?Section {
    const names = [_]struct { []const u8, Section }{
        .{ "#description", .description },
        .{ "#data", .data },
        .{ "#errors", .errors },
        .{ "#new-errors", .new_errors },
        .{ "#document-fragment", .fragment },
        .{ "#document", .document },
    };
    for (names) |n| if (mem.eql(u8, n[0], line)) return n[1];
    return null;
}

/// The cases of a `.dat` file. A case begins at `#data` or
/// `#description` once the one before has had its `#document`; the
/// blank line that ends that one is not part of its tree.
pub fn readCases(arena: mem.Allocator, text: []const u8) ![]Case {
    var cases: std.ArrayList(Case) = .empty;
    var lines: std.ArrayList([]const u8) = .empty;
    var section: Section = .none;
    var case: Case = .{ .index = 0 };
    var it = mem.splitScalar(u8, text, '\n');
    const finishSection = struct {
        fn f(a: mem.Allocator, c: *Case, s: Section, l: *std.ArrayList([]const u8)) !void {
            switch (s) {
                .description => c.description = try mem.join(a, "\n", l.items),
                .data => c.data = try mem.join(a, "\n", l.items),
                .fragment => c.fragment = if (l.items.len > 0) l.items[0] else "",
                .document => {
                    var n = l.items.len;
                    while (n > 0 and l.items[n - 1].len == 0) n -= 1;
                    c.document = try mem.join(a, "\n", l.items[0..n]);
                },
                else => {},
            }
            l.clearRetainingCapacity();
        }
    }.f;
    while (it.next()) |line| {
        if (sectionOf(line)) |next| {
            const begins = (next == .data and section != .description) or next == .description;
            if (begins and section != .none) {
                try finishSection(arena, &case, section, &lines);
                try cases.append(arena, case);
                case = .{ .index = cases.items.len };
            } else if (section != .none) {
                try finishSection(arena, &case, section, &lines);
            }
            section = next;
            continue;
        }
        if (section != .data and section != .document and section != .description) {
            if (mem.eql(u8, line, "#script-on")) {
                try finishSection(arena, &case, section, &lines);
                case.script = .on;
                section = .none;
                continue;
            }
            if (mem.eql(u8, line, "#script-off")) {
                try finishSection(arena, &case, section, &lines);
                case.script = .off;
                section = .none;
                continue;
            }
        }
        try lines.append(arena, line);
    }
    if (section != .none) {
        try finishSection(arena, &case, section, &lines);
        try cases.append(arena, case);
    }
    return cases.items;
}

// --- a tree written as the cases write theirs ----------------------------------------

fn designator(space: u32) []const u8 {
    return switch (space) {
        tree.NS_SVG => "svg ",
        tree.NS_MATHML => "math ",
        tree.NS_XLINK => "xlink ",
        tree.NS_XML => "xml ",
        tree.NS_XMLNS => "xmlns ",
        else => "",
    };
}

fn newLine(out: *std.ArrayList(u8), arena: mem.Allocator, depth: usize) mem.Allocator.Error!void {
    if (out.items.len > 0) try out.append(arena, '\n');
    try out.appendSlice(arena, "| ");
    try out.appendNTimes(arena, ' ', depth * 2);
}

/// Whether `a` sorts before `b` by UTF-16 code units, as the cases sort
/// attribute names.
fn utf16Less(a: []const u8, b: []const u8) bool {
    var x = std.unicode.Utf8View.initUnchecked(a).iterator();
    var y = std.unicode.Utf8View.initUnchecked(b).iterator();
    while (true) {
        const p = x.nextCodepoint() orelse return y.nextCodepoint() != null;
        const q = y.nextCodepoint() orelse return false;
        if (p == q) continue;
        // A code point past the BMP is a surrogate pair: its first unit
        // is D800-DBFF, below E000-FFFF.
        const pu: u32 = if (p > 0xFFFF) 0xD800 else p;
        const qu: u32 = if (q > 0xFFFF) 0xD800 else q;
        if (pu != qu) return pu < qu;
        return p < q;
    }
}

const NamedAttr = struct { name: []const u8, value: []const u8 };

pub fn dumpChildren(out: *std.ArrayList(u8), arena: mem.Allocator, parent: *const Node, depth: usize) mem.Allocator.Error!void {
    var child = parent.first;
    while (child) |c| : (child = c.next) try dumpNode(out, arena, c, depth);
}

fn dumpNode(out: *std.ArrayList(u8), arena: mem.Allocator, node: *const Node, depth: usize) mem.Allocator.Error!void {
    try newLine(out, arena, depth);
    switch (node.kind) {
        tree.DOCTYPE => {
            try out.appendSlice(arena, "<!DOCTYPE ");
            try out.appendSlice(arena, tree.nameOf(node));
            const public = if (node.text) |t| t[0..node.length] else "";
            const system = if (node.system_id) |s| mem.span(s) else "";
            if (public.len > 0 or system.len > 0) {
                try out.print(arena, " \"{s}\" \"{s}\"", .{ public, system });
            }
            try out.append(arena, '>');
        },
        tree.ELEMENT => {
            try out.print(arena, "<{s}{s}>", .{ designator(node.space), tree.nameOf(node) });
            const attrs = tree.attributesOf(node);
            const named = try arena.alloc(NamedAttr, attrs.len);
            for (attrs, named) |a, *n| {
                n.* = .{ .name = try std.fmt.allocPrint(arena, "{s}{s}", .{ designator(a.space), mem.span(a.name) }), .value = a.value[0..a.length] };
            }
            mem.sort(NamedAttr, named, {}, struct {
                fn less(_: void, p: NamedAttr, q: NamedAttr) bool {
                    return utf16Less(p.name, q.name);
                }
            }.less);
            for (named) |n| {
                try newLine(out, arena, depth + 1);
                try out.print(arena, "{s}=\"{s}\"", .{ n.name, n.value });
            }
            if (node.shadow) |shadow| {
                // Not in the cases' format, which has no shadow roots: as a
                // first child, with how it was made.
                try newLine(out, arena, depth + 1);
                try out.print(arena, "#shadow-root ({s}", .{if (shadow.flags & sdk_html.HTMLNF_CLOSED != 0) "closed" else "open"});
                const named_flags = [_]struct { u32, []const u8 }{
                    .{ sdk_html.HTMLNF_DELEGATES_FOCUS, "delegatesfocus" },
                    .{ sdk_html.HTMLNF_SERIALIZABLE, "serializable" },
                    .{ sdk_html.HTMLNF_CLONABLE, "clonable" },
                    .{ sdk_html.HTMLNF_MANUAL_SLOTS, "manual" },
                };
                for (named_flags) |f| if (shadow.flags & f[0] != 0) try out.print(arena, " {s}", .{f[1]});
                try out.append(arena, ')');
                try dumpChildren(out, arena, shadow, depth + 2);
            }
            if (tree.isHtml(node, .template)) {
                if (node.content) |content| {
                    try newLine(out, arena, depth + 1);
                    try out.appendSlice(arena, "content");
                    try dumpChildren(out, arena, content, depth + 2);
                }
            }
            try dumpChildren(out, arena, node, depth + 1);
        },
        tree.TEXT => try out.print(arena, "\"{s}\"", .{node.text.?[0..node.length]}),
        tree.COMMENT => try out.print(arena, "<!-- {s} -->", .{node.text.?[0..node.length]}),
        tree.PI => try out.print(arena, "<?{s} {s}?>", .{ tree.nameOf(node), node.text.?[0..node.length] }),
        else => try out.appendSlice(arena, "<?unknown node?>"),
    }
}

/// A case read as the harness reads it: the tree it gives, written out.
pub fn run(arena: mem.Allocator, case: Case) ![]const u8 {
    const memory = memory_mod.test_memory;
    var context: ?*const Node = null;
    var context_doc: ?*tree.Doc = null;
    defer if (context_doc) |d| d.destroy();
    if (case.fragment) |f| {
        const d = tree.Doc.create(memory, tree.DOCUMENT) orelse return error.OutOfMemory;
        context_doc = d;
        var space: u32 = tree.NS_HTML;
        var name = f;
        if (mem.startsWith(u8, f, "svg ")) {
            space = tree.NS_SVG;
            name = f[4..];
        } else if (mem.startsWith(u8, f, "math ")) {
            space = tree.NS_MATHML;
            name = f[5..];
        }
        context = d.newElement(name, space, null) orelse return error.OutOfMemory;
    }
    const parsed = try parse_mod.parse(memory, case.data, .{ .given = .utf_8, .context = context });
    defer parsed.doc.destroy();
    var out: std.ArrayList(u8) = .empty;
    try dumpChildren(&out, arena, parsed.doc.public.node, 0);
    return out.items;
}

pub const Known = struct { name: []const u8, seen: bool = false };

pub fn readKnown(arena: mem.Allocator, text: []const u8) ![]Known {
    var known: std.ArrayList(Known) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        if (l.len == 0 or l[0] == '#') continue;
        const end = mem.indexOf(u8, l, " -- ") orelse l.len;
        try known.append(arena, .{ .name = l[0..end] });
    }
    return known.items;
}

pub const Counts = struct { total: usize = 0, passed: usize = 0, skipped: usize = 0, unexpected: usize = 0 };

/// The cases of one file run and compared, those listed in `known`
/// expected to fail.
pub fn runFile(arena: mem.Allocator, file: []const u8, text: []const u8, known: []Known, counts: *Counts) !void {
    const cases = try readCases(arena, text);
    for (cases) |case| {
        if (case.script == .on) {
            counts.skipped += 1;
            continue;
        }
        counts.total += 1;
        const got = try run(arena, case);
        const ok = mem.eql(u8, got, case.document);
        const name = try std.fmt.allocPrint(arena, "{s} #{d}", .{ file, case.index });
        var listed = false;
        for (known) |*k| {
            if (mem.eql(u8, k.name, name)) {
                k.seen = true;
                listed = true;
            }
        }
        if (ok) counts.passed += 1;
        if (ok == listed) {
            counts.unexpected += 1;
            if (counts.unexpected <= 12) {
                std.debug.print("\n{s}: {s}{s}{s}\n--- data:\n{s}\n", .{ if (ok) "passes, but listed" else "FAILS", name, if (case.fragment != null) " in " else "", case.fragment orelse "", case.data });
                if (!ok) std.debug.print("--- expected:\n{s}\n--- got:\n{s}\n", .{ case.document, got });
            }
        }
    }
}

test "web-platform-tests' tree-construction cases" {
    if (test_options.wpt_dir.len == 0) return error.SkipZigTest;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    const known = try readKnown(arena, @embedFile("tree-known-failures.txt"));

    const dir_path = try std.fmt.allocPrint(arena, "{s}/html/syntax/parsing/resources", .{test_options.wpt_dir});
    var dir = std.Io.Dir.cwd().openDir(io, dir_path, .{ .iterate = true }) catch return error.SkipZigTest;
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| {
        if (!mem.endsWith(u8, entry.name, ".dat")) continue;
        if (mem.startsWith(u8, entry.name, "scripted_")) continue;
        try names.append(arena, try arena.dupe(u8, entry.name));
    }
    mem.sort([]const u8, names.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return mem.order(u8, a, b) == .lt;
        }
    }.less);

    var counts: Counts = .{};
    for (names.items) |file| {
        const text = try dir.readFileAlloc(io, file, arena, .limited(16 << 20));
        try runFile(arena, file, text, known, &counts);
    }
    std.debug.print("\nweb-platform-tests' tree construction: {d} of {d} cases pass ({d} for scripting on skipped)\n", .{ counts.passed, counts.total, counts.skipped });
    for (known) |k| {
        if (!k.seen) std.debug.print("  listed, but no such case: {s}\n", .{k.name});
    }
    if (counts.unexpected > 0) std.debug.print("  {d} unexpected\n", .{counts.unexpected});
    try testing.expectEqual(@as(usize, 0), counts.unexpected);
}

test "the library's own tree-construction cases" {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var counts: Counts = .{};
    try runFile(arena, "features.dat", @embedFile("features.dat"), &.{}, &counts);
    // Said only when a case fails: a test that prints fails the build's run.
    if (counts.unexpected > 0) std.debug.print("\nthe library's own tree construction: {d} of {d} cases pass\n", .{ counts.passed, counts.total });
    try testing.expect(counts.total > 0);
    try testing.expectEqual(@as(usize, 0), counts.unexpected);
}

test "a select's options chosen alike, added at its end or before a marker" {
    // Options added after everything in their select take the parser's
    // short way through the selectedness setting algorithm; put in
    // before a `<?marker>` by a `<template for>`, they go the whole way.
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var prng = std.Random.DefaultPrng.init(0x5E1EC7);
    const random = prng.random();
    for (0..400) |round| {
        var select_attrs: std.ArrayList(u8) = .empty;
        switch (random.uintLessThan(u8, 6)) {
            0 => try select_attrs.appendSlice(arena, " multiple"),
            1 => try select_attrs.appendSlice(arena, " size=\"3\""),
            2 => try select_attrs.appendSlice(arena, " size=\"1\""),
            else => {},
        }
        var options: std.ArrayList(u8) = .empty;
        const count = random.uintLessThan(usize, 9);
        var in_group = false;
        for (0..count) |i| {
            if (random.uintLessThan(u8, 5) == 0) {
                if (in_group) try options.appendSlice(arena, "</optgroup>");
                try options.appendSlice(arena, if (random.boolean()) "<optgroup disabled>" else "<optgroup>");
                in_group = true;
            }
            try options.appendSlice(arena, "<option");
            if (random.uintLessThan(u8, 3) == 0) try options.appendSlice(arena, " selected");
            if (random.uintLessThan(u8, 4) == 0) try options.appendSlice(arena, " disabled");
            try options.print(arena, ">o{d}</option>", .{i});
        }
        if (in_group) try options.appendSlice(arena, "</optgroup>");
        const head = "<select{s}><button><selectedcontent></selectedcontent></button>";
        const plain = try std.fmt.allocPrint(arena, head ++ "{s}</select>", .{ select_attrs.items, options.items });
        const patched = try std.fmt.allocPrint(arena, head ++ "<?marker name=\"m\"></select><template for=\"m\">{s}</template>", .{ select_attrs.items, options.items });
        const a = try run(arena, .{ .index = round, .data = plain });
        const b = try run(arena, .{ .index = round, .data = patched });
        if (!mem.eql(u8, a, b)) {
            std.debug.print("\n{s}\n--- at the end:\n{s}\n--- before a marker:\n{s}\n", .{ plain, a, b });
            return error.TestUnexpectedResult;
        }
    }
}
