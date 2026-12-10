// SPDX-License-Identifier: MPL-2.0
//! hyphgen: a set of hyphenation patterns for `LOCALE:Hyphenation`, made
//! of hyph-utf8's patterns and exceptions as scripts/fetch-hyphenation.sh
//! fetched them.
//!
//! usage: hyphgen <set> <out> <hyph-*.pat.txt> [<hyph-*.hyp.txt>]
//!
//! Writes the set - one of `sdk.locale.hyphenation.sets`, whose fewest
//! letters before and after a hyphen it takes - in the form
//! `sdk/libs/locale/hyphenation.zig` describes and reads; what was
//! written is opened again with that reader, and a set it does not take
//! fails the build.

const std = @import("std");
const sdk = @import("sdk");
const hyphenation = sdk.locale.hyphenation;
const testing = std.testing;

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const cwd = std.Io.Dir.cwd();
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 4 or args.len > 5) {
        std.debug.print("usage: hyphgen <set> <out> <hyph-*.pat.txt> [<hyph-*.hyp.txt>]\n", .{});
        std.process.exit(2);
    }
    const set = hyphenation.sets[hyphenation.find(args[1]) orelse {
        std.debug.print("hyphgen: {s}: no such set\n", .{args[1]});
        std.process.exit(2);
    }];
    const patterns = try cwd.readFileAlloc(io, args[3], arena, .unlimited);
    const exceptions = if (args.len == 5) try cwd.readFileAlloc(io, args[4], arena, .unlimited) else "";
    const bytes = hyphenation.build(arena, patterns, exceptions, set.before, set.after) catch |err| {
        std.debug.print("hyphgen: {s}: {s}\n", .{ args[3], @errorName(err) });
        std.process.exit(1);
    };
    if (hyphenation.Patterns.open(bytes) == null) {
        std.debug.print("hyphgen: {s}: the set made does not read back\n", .{args[3]});
        std.process.exit(1);
    }
    try cwd.writeFile(io, .{ .sub_path = args[2], .data = bytes });
}


/// The places of `word` as it is written with them (`hy-phen-ation`).
fn shown(p: *const hyphenation.Patterns, word: []const u8, before: u32, after: u32, into: []u8) []const u8 {
    var points: [256]u8 = undefined;
    _ = p.hyphenate(word, &points, before, after);
    var n: usize = 0;
    for (word, 0..) |byte, i| {
        if (points[i] == 1) {
            into[n] = '-';
            n += 1;
        }
        into[n] = byte;
        n += 1;
    }
    return into[0..n];
}

test "a word broken where its patterns' odd digits are, its exceptions as they are written" {
    // Liang's own example: `hy3ph he2n hena4 hen5at 1na n2at 1tio 2io o2n`
    // break `hyphenation` as `hy-phen-ation`.
    const bytes = try hyphenation.build(testing.allocator, "hy3ph he2n hena4 hen5at 1na n2at 1tio 2io o2n", "ta-ble\npresent", 2, 3);
    defer testing.allocator.free(bytes);
    const p = hyphenation.Patterns.open(bytes).?;
    var buffer: [128]u8 = undefined;
    try testing.expectEqualStrings("hy-phen-ation", shown(&p, "hyphenation", 0, 0, &buffer));
    // Capitals are the same letters.
    try testing.expectEqualStrings("HY-PHEN-ATION", shown(&p, "HYPHENATION", 0, 0, &buffer));
    // The fewest letters before and after a hyphen.
    try testing.expectEqualStrings("hyphen-ation", shown(&p, "hyphenation", 3, 0, &buffer));
    try testing.expectEqualStrings("hy-phenation", shown(&p, "hyphenation", 0, 6, &buffer));
    // An exception wins over the patterns, and one of no hyphens keeps a
    // word whole.
    try testing.expectEqualStrings("ta-ble", shown(&p, "table", 2, 2, &buffer));
    try testing.expectEqualStrings("present", shown(&p, "present", 2, 2, &buffer));
    // A character the set has no letter for: no places.
    var points: [32]u8 = undefined;
    try testing.expectEqual(@as(u32, 0), p.hyphenate("hyphen1ation", &points, 0, 0));
    try testing.expectEqual(@as(u32, 2), p.hyphenate("hyphenation", &points, 0, 0));
}

test "letters past ASCII: places before the byte a letter starts at, ß's capital ẞ" {
    const bytes = try hyphenation.build(testing.allocator, "hä1s e2r 1ße g2r r2o", "", 2, 2);
    defer testing.allocator.free(bytes);
    const p = hyphenation.Patterns.open(bytes).?;
    var buffer: [128]u8 = undefined;
    try testing.expectEqualStrings("hä-ser", shown(&p, "häser", 0, 0, &buffer));
    try testing.expectEqualStrings("HÄ-SER", shown(&p, "HÄSER", 0, 0, &buffer));
    try testing.expectEqualStrings("gro-ße", shown(&p, "große", 0, 0, &buffer));
    try testing.expectEqualStrings("GRO-ẞE", shown(&p, "GROẞE", 0, 0, &buffer));
    // A letter the builder knows no capital for is refused.
    try testing.expectError(error.UnknownLetter, hyphenation.build(testing.allocator, "α1β", "", 2, 2));
}

test "a word longer than the most letters is not hyphenated, nor bytes that are not one" {
    const bytes = try hyphenation.build(testing.allocator, "a1b", "", 1, 1);
    defer testing.allocator.free(bytes);
    const p = hyphenation.Patterns.open(bytes).?;
    var points: [80]u8 = undefined;
    try testing.expectEqual(@as(u32, 31), p.hyphenate("ab" ** 31, &points, 0, 0));
    try testing.expectEqual(@as(u32, 0), p.hyphenate("ab" ** 31 ++ "a", &points, 0, 0));
    try testing.expectEqual(@as(u32, 0), p.hyphenate("ab\xffab", &points, 0, 0));
    try testing.expectEqual(@as(u32, 0), p.hyphenate("", &points, 0, 0));
}

test "a file cut short or pointing past its end is refused" {
    const bytes = try hyphenation.build(testing.allocator, "a1b b1c", "", 2, 2);
    defer testing.allocator.free(bytes);
    try testing.expect(hyphenation.Patterns.open(bytes) != null);
    try testing.expect(hyphenation.Patterns.open(bytes[0 .. bytes.len - 1]) == null);
    const broken = try testing.allocator.dupe(u8, bytes);
    defer testing.allocator.free(broken);
    // The root's first child far past the nodes: the root after the
    // header (24 bytes) and the letters (8 each).
    const root = 24 + std.mem.readInt(u32, bytes[8..12], .little) * 8;
    std.mem.writeInt(u32, broken[root..][0..4], 1000, .little);
    try testing.expect(hyphenation.Patterns.open(broken) == null);
    try testing.expect(hyphenation.Patterns.open("HYPX") == null);
}

test "a language's set, as Chrome picks it" {
    const cases = [_][2][]const u8{
        .{ "de", "de-1996" },           .{ "DE", "de-1996" },             .{ "de-DE", "de-1996" },
        .{ "de-AT", "de-1996" },        .{ "de-CH", "de-1996" },          .{ "de-LI", "de-1996" },
        .{ "de-1901", "de-1901" },      .{ "de-CH-1901", "de-ch-1901" },  .{ "DE-ch-1901", "de-ch-1901" },
        .{ "de-LI-1901", "de-ch-1901" }, .{ "de-DE-1901", "de-1996" },    .{ "de-1901-x-foo", "de-1901" },
        .{ "de-Latn-CH-1901", "de-1996" }, .{ "de-x-1901", "de-1996" },   .{ "de-", "de-1996" },
        .{ "en", "en-us" },             .{ "EN", "en-us" },               .{ "en-US", "en-us" },
        .{ "en-us-x-foo", "en-us" },    .{ "en-US-POSIX", "en-us" },      .{ "en-PR", "en-us" },
        .{ "en-VI", "en-us" },          .{ "en-GB", "en-gb" },            .{ "en-CA", "en-gb" },
        .{ "en-AU", "en-gb" },          .{ "en-Latn-US", "en-gb" },       .{ "en-x-us", "en-gb" },
        .{ "en-", "en-gb" },            .{ "en-150", "en-gb" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], hyphenation.setOf(case[0]) orelse "none");
    for ([_][]const u8{ "", "fr", "de_DE", "deu", "und", "x-de", "-de", "i-default" }) |tag| {
        try testing.expect(hyphenation.setOf(tag) == null);
    }
}
