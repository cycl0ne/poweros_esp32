// SPDX-License-Identifier: MPL-2.0
//! `foldgen forms <unicode-dir> <out.zig>`: what unicode.library takes
//! characters apart and puts them together by
//! (src/rom/libs/unicode/normal/_normal_table.zig), from the files
//! scripts/fetch-unicode.sh fetches into `<unicode-dir>`.
//!
//! - **Combining classes**: UnicodeData.txt's fourth field, as the places
//!   it changes.
//! - **Canonical decompositions**: UnicodeData.txt's sixth field where it
//!   has no tag - one or two characters, each a step: a part may be taken
//!   apart again -, and the pairs a character is put together from, the
//!   full composition exclusions left out (CompositionExclusions.txt, the
//!   decompositions of one character, those that start with a mark).
//! - **Compatibility decompositions**: the sixth field where it has a tag
//!   (`<font>`, `<compat>`, ...), each the characters in UTF-8 in one
//!   byte array, one step as well.
//! - **Quick checks**: DerivedNormalizationProps.txt's NFD_QC, NFC_QC,
//!   NFKD_QC and NFKC_QC, a bit each for No and Maybe, as the places they
//!   change.
//!
//! The syllables of Hangul are not listed: their parts are counted out.
//! It stops where a file is not what this is written for: a combining
//! class on a character that is no mark, a canonical decomposition of
//! more than two characters, a character more than 18 once taken apart.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;
const foldgen = @import("foldgen.zig");
const fatal = foldgen.fatal;

/// The quick checks' bits, as `check_starts` holds them.
const checks = [_]struct { property: []const u8, value: []const u8, bit: u8 }{
    .{ .property = "NFD_QC", .value = "N", .bit = 1 << 0 },
    .{ .property = "NFC_QC", .value = "N", .bit = 1 << 1 },
    .{ .property = "NFC_QC", .value = "M", .bit = 1 << 2 },
    .{ .property = "NFKD_QC", .value = "N", .bit = 1 << 3 },
    .{ .property = "NFKC_QC", .value = "N", .bit = 1 << 4 },
    .{ .property = "NFKC_QC", .value = "M", .bit = 1 << 5 },
};

/// The most characters one character becomes, taken apart.
const longest = 18;

pub fn write(arena: mem.Allocator, io: Io, dir: []const u8, out_path: []const u8) !void {
    const data = try read(arena, io, dir, "UnicodeData.txt");
    const exclusions = try read(arena, io, dir, "CompositionExclusions.txt");
    const derived = try read(arena, io, dir, "DerivedNormalizationProps.txt");
    const version = try foldgen.versionNamed(exclusions, "# CompositionExclusions-", "CompositionExclusions.txt");
    const normal = try foldgen.normalOf(arena, data, exclusions);

    // The compatibility decompositions, one step each.
    var compat_index: std.ArrayList(u64) = .empty;
    var compat_bytes: std.ArrayList(u8) = .empty;
    var compat_of = try arena.alloc(?[]const u21, 0x110000);
    @memset(compat_of, null);
    var lines = mem.splitScalar(u8, data, '\n');
    while (lines.next()) |raw| {
        const line = mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        var fields = mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u21, fields.next().?, 16);
        for (0..4) |_| _ = fields.next();
        const mapping = fields.next() orelse continue;
        if (mapping.len == 0 or mapping[0] != '<') continue;
        const tag_end = mem.indexOfScalar(u8, mapping, '>') orelse fatal("{X}: a tag with no end", .{code});
        var chars: std.ArrayList(u21) = .empty;
        var words = mem.tokenizeScalar(u8, mapping[tag_end + 1 ..], ' ');
        while (words.next()) |word| try chars.append(arena, try std.fmt.parseInt(u21, word, 16));
        if (chars.items.len == 0) fatal("{X}: an empty decomposition", .{code});
        compat_of[code] = chars.items;
        const offset = compat_bytes.items.len;
        for (chars.items) |char| {
            var bytes: [4]u8 = undefined;
            const size = try std.unicode.utf8Encode(char, &bytes);
            try compat_bytes.appendSlice(arena, bytes[0..size]);
        }
        const size = compat_bytes.items.len - offset;
        if (offset >= 1 << 24 or size > 255) fatal("{X}: the decompositions do not fit", .{code});
        try compat_index.append(arena, @as(u64, code) << 32 | @as(u64, offset) << 8 | size);
    }

    // No character is more than `longest` once taken apart.
    var canonical_of = try arena.alloc(?[2]u21, 0x110000);
    @memset(canonical_of, null);
    for (normal.parts) |part| {
        canonical_of[@intCast(part >> 42)] = .{ @intCast((part >> 21) & 0x1F_FFFF), @intCast(part & 0x1F_FFFF) };
    }
    for (0..0x110000) |code| {
        const length = fullLength(canonical_of, compat_of, @intCast(code));
        if (length > longest) fatal("{X} is {d} characters taken apart", .{ code, length });
    }

    // The quick checks.
    const bits = try arena.alloc(u8, 0x110000);
    @memset(bits, 0);
    var listing: foldgen.Listing = .of(derived);
    while (try listing.next()) |line| {
        for (checks) |check| {
            if (!mem.eql(u8, line.fields[0], check.property) or !mem.eql(u8, line.fields[1], check.value)) continue;
            for (bits[line.first .. @as(usize, line.last) + 1]) |*value| value.* |= check.bit;
        }
    }
    var check_starts: std.ArrayList(u32) = .empty;
    for (bits, 0..) |value, code| {
        if (code == 0 or value != bits[code - 1]) try check_starts.append(arena, @as(u32, @intCast(code)) << 8 | value);
    }

    var out: std.ArrayList(u8) = .empty;
    try out.print(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! What unicode.library takes characters apart and puts them together
        \\//! by, from Unicode {s}: the combining classes, the canonical and
        \\//! the compatibility decompositions of UnicodeData.txt, the pairs a
        \\//! character is put together from, and DerivedNormalizationProps.txt's
        \\//! quick checks. Written by tools/foldgen (`foldgen forms`) from the
        \\//! files scripts/fetch-unicode.sh fetches; never edited by hand.
        \\//!
        \\//! {d} places the combining class changes at; {d} canonical
        \\//! decompositions, {d} pairs put together; {d} compatibility
        \\//! decompositions in {d} bytes; {d} places the quick checks change at.
        \\//! The syllables of Hangul are not listed: their parts are counted
        \\//! out.
        \\
        \\/// The Unicode version the tables are from.
        \\pub const unicode_version = "{s}";
        \\
        \\/// The most characters one character becomes, taken apart.
        \\pub const longest = {d};
        \\
        \\/// The quick checks' bits in `check_starts`: No for each form, Maybe
        \\/// for the composed ones.
        \\pub const NFD_NO: u8 = 1 << 0;
        \\pub const NFC_NO: u8 = 1 << 1;
        \\pub const NFC_MAYBE: u8 = 1 << 2;
        \\pub const NFKD_NO: u8 = 1 << 3;
        \\pub const NFKC_NO: u8 = 1 << 4;
        \\pub const NFKC_MAYBE: u8 = 1 << 5;
        \\
        \\
    , .{
        version,                normal.starts.len,      normal.parts.len,       normal.joined.len,
        compat_index.items.len, compat_bytes.items.len, check_starts.items.len, version,
        longest,
    });
    try writeU32s(arena, &out, "class_starts", "Where the combining class changes: `code << 8 | class`, from 0 on.", normal.starts);
    try out.appendSlice(arena, "/// The characters that are one or two others: `char << 42 | first << 21 |\n/// second`, `second` 0 for one; sorted.\npub const parts = [_]u64{\n");
    for (normal.parts, 0..) |part, at| {
        if (at % 4 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>16},", .{part});
        if (at % 4 == 3 or at + 1 == normal.parts.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n/// The places in `parts` of the pairs a character is put together\n/// from, sorted by the first of the two and then the second.\npub const joined = [_]u16{\n");
    for (normal.joined, 0..) |place, at| {
        if (at % 12 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>4},", .{place});
        if (at % 12 == 11 or at + 1 == normal.joined.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n/// The compatibility decompositions: `char << 32 | offset << 8 | bytes`,\n/// the characters at `compat_bytes[offset..][0..bytes]`; sorted.\npub const compat_index = [_]u64{\n");
    for (compat_index.items, 0..) |entry, at| {
        if (at % 4 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>16},", .{entry});
        if (at % 4 == 3 or at + 1 == compat_index.items.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n");
    try out.appendSlice(arena, "/// The characters of the compatibility decompositions, in UTF-8.\npub const compat_bytes = [_]u8{\n");
    for (compat_bytes.items, 0..) |value, at| {
        if (at % 16 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>2},", .{value});
        if (at % 16 == 15 or at + 1 == compat_bytes.items.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n");
    try writeU32s(arena, &out, "check_starts", "Where the quick checks change: `code << 8 | bits`, from 0 on.", check_starts.items);
    out.shrinkRetainingCapacity(out.items.len - 1);
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = out_path, .data = out.items });
}

/// How many characters `code` is taken apart for compatibility.
fn fullLength(canonical_of: []const ?[2]u21, compat_of: []const ?[]const u21, code: u21) usize {
    if (canonical_of[code]) |pair| {
        return fullLength(canonical_of, compat_of, pair[0]) + if (pair[1] != 0) fullLength(canonical_of, compat_of, pair[1]) else 0;
    }
    if (compat_of[code]) |chars| {
        var length: usize = 0;
        for (chars) |char| length += fullLength(canonical_of, compat_of, char);
        return length;
    }
    return 1;
}

fn read(arena: mem.Allocator, io: Io, dir: []const u8, name: []const u8) ![]const u8 {
    const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ dir, name });
    return Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(16 * 1024 * 1024));
}

fn writeU32s(arena: mem.Allocator, out: *std.ArrayList(u8), name: []const u8, doc: []const u8, values: []const u32) !void {
    try out.print(arena, "/// {s}\npub const {s} = [_]u32{{\n", .{ doc, name });
    for (values, 0..) |value, at| {
        if (at % 8 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>8},", .{value});
        if (at % 8 == 7 or at + 1 == values.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n\n");
}
