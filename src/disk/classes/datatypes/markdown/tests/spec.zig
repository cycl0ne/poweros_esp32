// SPDX-License-Identifier: MIT
//! markdown.datatype's converter against the examples it is written to:
//! CommonMark 0.31.2's specification, every example as the HTML it
//! makes, and cmark-gfm 0.29.0.gfm.13's examples of GitHub's extensions
//! - tables, struck-out text, links found in text, the tag filter, lists
//! of tasks. scripts/fetch-commonmark.sh fetches them; the tests skip
//! where it has not run.
//!
//! The HTML is compared byte for byte, as cmark writes it.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const test_options = @import("test_options");
const commonmark = @import("../commonmark.zig");
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const UnicodeBase = @import("sdk").interface.unicode.UnicodeBase;

const Example = struct {
    number: usize,
    section: []const u8,
    /// What follows `example` on its fence: the extension it shows, or
    /// `disabled`.
    extension: []const u8,
    markdown: []const u8,
    html: []const u8,
};

const fence = "````````````````````````````````";

/// The examples of a specification, numbered as it numbers them, with
/// its `→` as the tab it stands for.
fn examplesOf(arena: mem.Allocator, text: []const u8) ![]Example {
    var list: std.ArrayList(Example) = .empty;
    var lines = mem.splitScalar(u8, text, '\n');
    var section: []const u8 = "";
    var number: usize = 0;
    while (lines.next()) |line| {
        if (mem.startsWith(u8, line, "#")) {
            section = mem.trim(u8, mem.trimStart(u8, line, "#"), " ");
            continue;
        }
        if (!mem.startsWith(u8, line, fence ++ " example")) continue;
        number += 1;
        var markdown: std.ArrayList(u8) = .empty;
        var html: std.ArrayList(u8) = .empty;
        var in_html = false;
        while (lines.next()) |inner| {
            if (mem.eql(u8, inner, fence)) break;
            if (!in_html and mem.eql(u8, inner, ".")) {
                in_html = true;
                continue;
            }
            const into = if (in_html) &html else &markdown;
            var rest = inner;
            while (mem.indexOf(u8, rest, "→")) |at| {
                try into.appendSlice(arena, rest[0..at]);
                try into.append(arena, '\t');
                rest = rest[at + "→".len ..];
            }
            try into.appendSlice(arena, rest);
            try into.append(arena, '\n');
        }
        try list.append(arena, .{
            .number = number,
            .section = section,
            .extension = mem.trim(u8, line[fence.len + " example".len ..], " "),
            .markdown = markdown.items,
            .html = html.items,
        });
    }
    return list.items;
}

fn readSpec(arena: mem.Allocator, path: []const u8) ![]const u8 {
    const io = testing.io;
    return std.Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(4 << 20));
}

/// The examples run; those that fail told, at most `shown` of them in
/// full. How many failed.
fn run(unicode_base: *UnicodeBase, name: []const u8, examples: []const Example, options: commonmark.Options, wanted: *const fn (Example) bool) !usize {
    const shown = 8;
    var failed: usize = 0;
    var ran: usize = 0;
    for (examples) |example| {
        if (!wanted(example)) continue;
        ran += 1;
        const got = try commonmark.toHtml(testing.allocator, unicode_base, example.markdown, options);
        defer testing.allocator.free(got);
        // An example that need only be read without a crash.
        if (mem.eql(u8, example.html, "<IGNORE>\n")) continue;
        if (mem.eql(u8, got, example.html)) continue;
        failed += 1;
        if (failed <= shown) std.debug.print(
            "{s}, example {d} ({s}):\n{s}--- wanted\n{s}--- got\n{s}---\n",
            .{ name, example.number, example.section, example.markdown, example.html, got },
        );
    }
    if (failed > 0) std.debug.print("{s}: {d} of {d} examples fail\n", .{ name, failed, ran });
    return failed;
}

fn every(_: Example) bool {
    return true;
}

test "CommonMark 0.31.2's examples" {
    if (test_options.commonmark_dir.len == 0) return error.SkipZigTest;
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const path = try std.fmt.allocPrint(arena, "{s}/commonmark-spec/spec.txt", .{test_options.commonmark_dir});
    const examples = try examplesOf(arena, try readSpec(arena, path));
    try testing.expectEqual(@as(usize, 652), examples.len);
    try testing.expectEqual(@as(usize, 0), try run(unicode_base, "CommonMark", examples, .{}, every));
}

/// Of GitHub's specification, the examples of an extension it has
/// switched on: not those of CommonMark 0.29 it is written on, which
/// 0.31.2 has changed, nor those it shows switched off.
fn extension(example: Example) bool {
    return example.extension.len > 0 and !mem.eql(u8, example.extension, "disabled");
}

/// Of cmark-gfm's own examples of its extensions, all but those of
/// footnotes, which GitHub's Markdown has and this does not yet.
fn notFootnote(example: Example) bool {
    return mem.indexOf(u8, example.section, "ootnote") == null and mem.indexOf(u8, example.markdown, "[^") == null;
}

test "cmark-gfm's examples of GitHub's extensions" {
    if (test_options.commonmark_dir.len == 0) return error.SkipZigTest;
    const unicode_base = try host_rom.unicode.setUpForTests();
    defer kexec.deinit();
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const spec_path = try std.fmt.allocPrint(arena, "{s}/cmark-gfm/spec.txt", .{test_options.commonmark_dir});
    const spec = try examplesOf(arena, try readSpec(arena, spec_path));
    const extensions_path = try std.fmt.allocPrint(arena, "{s}/cmark-gfm/extensions.txt", .{test_options.commonmark_dir});
    const extensions = try examplesOf(arena, try readSpec(arena, extensions_path));
    var failed = try run(unicode_base, "GitHub's specification", spec, .{ .gfm = true }, extension);
    failed += try run(unicode_base, "cmark-gfm's extensions", extensions, .{ .gfm = true }, notFootnote);
    try testing.expectEqual(@as(usize, 0), failed);
}
