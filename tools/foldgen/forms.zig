// SPDX-License-Identifier: MPL-2.0
//! `foldgen forms <unicode-dir> <out.zig>`: what unicode.library takes
//! characters apart and puts them together by
//! (src/rom/libs/unicode/normal/_normal_table.zig), from the files
//! scripts/fetch-unicode.sh fetches into `<unicode-dir>`.
//!
//! - **Combining classes**: UnicodeData.txt's fourth field, as the places
//!   it changes.
//!
//! It stops where a file is not what this is written for: a combining
//! class on a character that is no mark.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;
const foldgen = @import("foldgen.zig");

pub fn write(arena: mem.Allocator, io: Io, dir: []const u8, out_path: []const u8) !void {
    const data = try read(arena, io, dir, "UnicodeData.txt");
    const exclusions = try read(arena, io, dir, "CompositionExclusions.txt");
    const version = try foldgen.versionNamed(exclusions, "# CompositionExclusions-", "CompositionExclusions.txt");
    const normal = try foldgen.normalOf(arena, data, exclusions);

    var out: std.ArrayList(u8) = .empty;
    try out.print(arena,
        \\// SPDX-License-Identifier: MIT
        \\//! What unicode.library takes characters apart and puts them together
        \\//! by, from Unicode {s}: the combining classes of UnicodeData.txt.
        \\//! Written by tools/foldgen (`foldgen forms`) from the files
        \\//! scripts/fetch-unicode.sh fetches; never edited by hand.
        \\//!
        \\//! {d} places the combining class changes at.
        \\
        \\/// The Unicode version the tables are from.
        \\pub const unicode_version = "{s}";
        \\
        \\
    , .{ version, normal.starts.len, version });
    try out.appendSlice(arena, "/// Where the combining class changes: `code << 8 | class`, from 0 on.\npub const class_starts = [_]u32{\n");
    for (normal.starts, 0..) |start, at| {
        if (at % 8 == 0) try out.appendSlice(arena, "   ");
        try out.print(arena, " 0x{X:0>8},", .{start});
        if (at % 8 == 7 or at + 1 == normal.starts.len) try out.appendSlice(arena, "\n");
    }
    try out.appendSlice(arena, "};\n");
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = out_path, .data = out.items });
}

fn read(arena: mem.Allocator, io: Io, dir: []const u8, name: []const u8) ![]const u8 {
    const path = try std.fmt.allocPrint(arena, "{s}/{s}", .{ dir, name });
    return Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(16 * 1024 * 1024));
}
