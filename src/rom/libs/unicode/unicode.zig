// SPDX-License-Identifier: MPL-2.0
//! unicode.library: what each character is by Unicode's tables - its
//! case, its class, the cells it takes, how it stands to the emoji, the
//! letter under its marks, its mirror, what two characters compose to
//! and what one is taken apart into, the script it is written in, how it
//! joins its neighbours, its class in the bidirectional algorithm and
//! the bracket it pairs with - and of a text, where its clusters, lines
//! (as the browsers break them) and words break and how two texts compare
//! once folded, and its normal forms; and the sets of characters a
//! property names.
//!
//! The calls answer from constant tables, Unicode 18.0.0, which
//! tools/foldgen writes; they keep no state, so any task, and an
//! interrupt, may call them at once (`FoldCharSet` and the normal
//! forms, which may allocate, aside). Each call is a file of its own in the folder of its area -
//! `case/`, `chars/`, `clusters/`, `compare/`, `breaks/`, `sets/`,
//! `normal/`. The tables most calls read, and the code that reads them,
//! are `tables/`, a module of its own (`unicode_tables`) that a few
//! outside the library build in; the tables of the scripts, the joining,
//! the bidirectional classes, the sets and the normal forms only the
//! library reads, each beside its calls. The jump table is
//! unicode_lvo.zig, the ROM tag and init unicode_init.zig, the base
//! unicode_base.zig. This file holds the names the rest of the kernel
//! reaches the library by, and the tests of the calls; `tests/` those of
//! the tables module.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;

/// unicode.library's base (unicode_base.zig).
const unicode_base = @import("unicode_base.zig");
/// unicode.library's ROM tag and init routine (unicode_init.zig).
const unicode_init = @import("unicode_init.zig");
const unicode_lvo = @import("unicode_lvo.zig");

// The tag is an export in .resident, found there by its address; this
// keeps it in whatever is built from unicode.library.
comptime {
    _ = &unicode_init.unicode_library_tag;
}

/// The library's base, for the modules that keep a pointer to it.
pub const UnicodeBase = unicode_base.UnicodeBase;
/// What the library is on exec's list as.
pub const LIBRARY_NAME = unicode_init.LIBRARY_NAME;
/// The ROM tag, for the host tests that make the library from it.
pub const unicode_library_tag = unicode_init.unicode_library_tag;

// --- tests ------------------------------------------------------------------------

const testing = std.testing;
const kexec = @import("../exec/exec.zig");

test {
    _ = unicode_base;
    _ = unicode_init;
    _ = unicode_lvo;
    _ = @import("tests/tables.zig");
}

/// The library made from its ROM tag and opened as a program opens it.
fn setUp() !*sdk.interface.unicode.UnicodeBase {
    try kexec.setUp();
    _ = kexec.InitResident(kexec.SysBase, &unicode_library_tag, null) orelse return error.NoLibrary;
    const opened = kexec.SysBase.iface().OpenLibrary(unicode.UNICODENAME, 1) orelse return error.NoBase;
    return @ptrCast(opened);
}

/// For the tests of what calls unicode.library: the library made from
/// its tag on the exec a test has set up, unless it is there already -
/// for what the test makes next to open (utility.library first) - and
/// opened for the test itself. `freeForTests` takes it down, opens and
/// all.
pub fn makeForTests() !*sdk.interface.unicode.UnicodeBase {
    const sys = kexec.SysBase;
    if (kexec.FindName(sys, &sys.lib_list, unicode.UNICODENAME) == null) {
        _ = kexec.InitResident(sys, &unicode_library_tag, null) orelse return error.NoUnicode;
    }
    return @ptrCast(kexec.SysBase.iface().OpenLibrary(unicode.UNICODENAME, 1) orelse return error.NoUnicode);
}

/// For a test of code that calls unicode.library and nothing else of
/// the system: exec set up, the library made and opened. `kexec.deinit`
/// ends both.
pub fn setUpForTests() !*sdk.interface.unicode.UnicodeBase {
    try kexec.setUp();
    return makeForTests();
}

/// The bytes `makeOnHost` lays the library out in: its jump table, then
/// its base.
pub const host_size = host_table_size + std.mem.alignForward(usize, @sizeOf(unicode_base.UnicodeBase), 8);
const host_table_size = std.mem.alignForward(usize, unicode_lvo.vectors.len * exec.slot_size, 8);

/// For a program on the host that is no test - a tool, which exec does
/// not stand under -: the library laid out in `block`, `host_size`
/// bytes, as exec lays a library out - its jump table in front of the
/// base -, without exec. The calls answer from their tables as they do
/// in the ROM; those that take memory - `FoldCharSet`, and
/// `NormalizeText` and `IsNormalized` for a run of more than 32 marks -
/// are not for it, since no exec is behind it to give any.
pub fn makeOnHost(block: *align(8) [host_size]u8) *sdk.interface.unicode.UnicodeBase {
    @memset(block, 0);
    const vectors = &unicode_lvo.vectors;
    const table: [*]*const anyopaque = @ptrCast(@alignCast(block[host_table_size - vectors.len * exec.slot_size ..].ptr));
    for (vectors, 0..) |vector, index| table[vectors.len - 1 - index] = vector;
    const lib: *exec.Library = @ptrCast(@alignCast(block[host_table_size..].ptr));
    lib.* = .{ .neg_size = host_table_size, .pos_size = host_size - host_table_size };
    lib.node.name = unicode.UNICODENAME;
    lib.version = unicode_init.LIBRARY_VERSION;
    lib.revision = unicode_init.LIBRARY_REVISION;
    return @ptrCast(lib);
}

/// The library taken off exec's list and freed, whoever still has it
/// open: the end of a test that made it, before its check for leaks.
pub fn freeForTests() void {
    const sys = kexec.SysBase;
    const node = kexec.FindName(sys, &sys.lib_list, unicode.UNICODENAME) orelse return;
    const lib: *exec.Library = @fieldParentPtr("node", node);
    kexec.Remove(sys, &lib.node);
    kexec.freeLibraryMemory(sys, lib);
}

/// Closed, taken off exec's list and freed; then nothing may be left.
fn tearDown(ub: *sdk.interface.unicode.UnicodeBase) !void {
    const sys = kexec.SysBase.iface();
    const lib: *exec.Library = @ptrCast(@alignCast(ub));
    sys.CloseLibrary(lib);
    kexec.Remove(kexec.SysBase, &lib.node);
    kexec.freeLibraryMemory(kexec.SysBase, lib);
    try kexec.expectNoLeaks();
}

test "case: folding, simple and full case, final sigma, through the jump table" {
    const ub = try setUp();
    defer kexec.deinit();
    try testing.expectEqual(@as(u32, 0xE4), ub.FoldChar(0xC4)); // Ä ä
    try testing.expectEqual(@as(u32, 0xDF), ub.FoldChar(0x1E9E)); // ẞ ß
    try testing.expectEqual(@as(u32, 0x3C3), ub.FoldChar(0x3C2)); // ς σ
    try testing.expectEqual(@as(u32, 'a'), ub.FoldChar('A'));
    try testing.expectEqual(@as(u32, 0xC4), ub.UpperChar(0xE4));
    try testing.expectEqual(@as(u32, 0xDF), ub.UpperChar(0xDF)); // ß has no simple upper case
    try testing.expectEqual(@as(u32, 'i'), ub.LowerChar(0x130)); // İ
    try testing.expectEqual(@as(u32, 0x1C5), ub.TitleChar(0x1C6)); // ǆ ǅ
    try testing.expectEqual(@as(u32, 0x110000), ub.FoldChar(0x110000));

    var into: [3]u32 = undefined;
    try testing.expectEqual(@as(u32, 2), ub.FullCase(0xDF, unicode.UNICODE_UPPER, &into));
    try testing.expectEqualSlices(u32, &.{ 'S', 'S' }, into[0..2]);
    try testing.expectEqual(@as(u32, 2), ub.FullCase(0xDF, unicode.UNICODE_TITLE, &into));
    try testing.expectEqualSlices(u32, &.{ 'S', 's' }, into[0..2]);
    try testing.expectEqual(@as(u32, 3), ub.FullCase(0xFB03, unicode.UNICODE_UPPER, &into)); // ﬃ
    try testing.expectEqual(@as(u32, 1), ub.FullCase(0x3A3, unicode.UNICODE_LOWER, &into));
    try testing.expectEqual(@as(u32, 0x3C3), into[0]);
    try testing.expectEqual(@as(u32, 1), ub.FullCase(0x3A3, unicode.UNICODE_LOWER_FINAL, &into));
    try testing.expectEqual(@as(u32, 0x3C2), into[0]);
    try testing.expectEqual(@as(u32, 1), ub.FullCase('x', 99, &into));
    try testing.expectEqual(@as(u32, 'x'), into[0]);

    try testing.expect(ub.IsCased('a'));
    try testing.expect(!ub.IsCased('1'));
    try testing.expect(ub.IsCaseIgnorable('\''));
    try testing.expect(!ub.IsCaseIgnorable('a'));
    const before = "ΟΔΟ";
    const after = " και";
    try testing.expect(ub.IsFinalSigma(before.ptr, before.len, after.ptr, after.len));
    try testing.expect(!ub.IsFinalSigma(before.ptr, before.len, after[1..].ptr, after.len - 1));
    try tearDown(ub);
}

test "characters: class, width, emoji, full width, base letter, mirror, composition" {
    const ub = try setUp();
    defer kexec.deinit();
    try testing.expectEqual(unicode.Class.upper, ub.CharClass('A'));
    try testing.expectEqual(unicode.Class.lower, ub.CharClass(0x101)); // ā, of the alternating run
    try testing.expectEqual(unicode.Class.mark, ub.CharClass(0x301));
    try testing.expectEqual(unicode.Class.digit, ub.CharClass(0x967)); // Devanagari one
    try testing.expectEqual(unicode.Class.unassigned, ub.CharClass(0x110000));
    try testing.expectEqual(@as(u32, 1), ub.CharWidth('A'));
    try testing.expectEqual(@as(u32, 0), ub.CharWidth(0x301));
    try testing.expectEqual(@as(u32, 2), ub.CharWidth(0x4E2D)); // 中
    try testing.expectEqual(unicode.Emoji.picture, ub.CharEmoji(0x1F600));
    try testing.expectEqual(unicode.Emoji.text, ub.CharEmoji(0x2764));
    try testing.expectEqual(unicode.Emoji.none, ub.CharEmoji('A'));
    try testing.expectEqual(@as(u32, 0xFF21), ub.FullWidthChar('A'));
    try testing.expectEqual(@as(u32, 0x3000), ub.FullWidthChar(' '));
    try testing.expectEqual(@as(u32, 0x4E2D), ub.FullWidthChar(0x4E2D));
    try testing.expectEqual(@as(u32, 'A'), ub.BaseLetter(0x100)); // Ā
    try testing.expectEqual(@as(u32, 0), ub.BaseLetter('A'));
    try testing.expectEqual(@as(u32, ')'), ub.MirrorChar('('));
    try testing.expectEqual(@as(u32, 0xBB), ub.MirrorChar(0xAB)); // « »
    try testing.expectEqual(@as(u32, 0), ub.MirrorChar('a'));
    try testing.expectEqual(@as(u32, 0xE9), ub.ComposeChars('e', 0x301)); // é
    try testing.expectEqual(@as(u32, 0x304C), ub.ComposeChars(0x304B, 0x3099)); // が
    try testing.expectEqual(@as(u32, 0), ub.ComposeChars('q', 0x301));
    try tearDown(ub);
}

test "clusters and compares: a letter with its mark, a flag, an emoji's picture, folded names" {
    const ub = try setUp();
    defer kexec.deinit();
    const text = "e\u{301}x\u{1F1E9}\u{1F1EA}!";
    try testing.expectEqual(@as(usize, 3), ub.ClusterEnd(text.ptr, text.len, 0));
    try testing.expectEqual(@as(usize, 4), ub.ClusterEnd(text.ptr, text.len, 3));
    try testing.expectEqual(@as(usize, 12), ub.ClusterEnd(text.ptr, text.len, 4)); // the flag, two indicators
    try testing.expectEqual(text.len, ub.ClusterEnd(text.ptr, text.len, text.len));
    try testing.expectEqual(@as(usize, 0), ub.ClusterStart(text.ptr, text.len, 2));
    try testing.expectEqual(@as(usize, 4), ub.ClusterStart(text.ptr, text.len, 9));
    try testing.expectEqual(text.len, ub.ClusterStart(text.ptr, text.len, text.len));
    try testing.expect(ub.IsPictured(text[4..12].ptr, 8));
    try testing.expect(!ub.IsPictured(text.ptr, 3));
    const heart = "\u{2764}\u{FE0F}";
    try testing.expect(ub.IsPictured(heart.ptr, heart.len));
    try testing.expect(!ub.IsPictured(heart.ptr, 0));

    const one = "Ärger";
    const other = "äRGER";
    try testing.expectEqual(@as(i32, 0), ub.CompareFolded(one.ptr, one.len, other.ptr, other.len));
    try testing.expect(ub.CompareFolded("abc", 3, "abd", 3) < 0);
    try testing.expect(ub.CompareFolded("abc", 3, "ab", 2) > 0);
    try testing.expect(ub.CompareFolded("Straße", 7, "STRASSE", 7) != 0);
    try tearDown(ub);
}

test "breaks: the places a line may break at, and where words begin and end" {
    const ub = try setUp();
    defer kexec.deinit();
    var lines: unicode.LineBreaker = .{ .text = "A dog's day.", .tailoring = .{} };
    var place: unicode.LineBreak = undefined;
    var found: [4]usize = undefined;
    var count: usize = 0;
    while (ub.NextLineBreak(&lines, &place)) : (count += 1) {
        found[count] = place.at;
        try testing.expectEqual(count == 2, place.mandatory);
    }
    try testing.expectEqualSlices(usize, &.{ 2, 8, 12 }, found[0..count]);
    try testing.expect(!ub.NextLineBreak(&lines, &place));
    // Revision 10: the wave dash starts a line in Chinese and Japanese
    // text alone.
    try testing.expect(ub.lib().revision >= 10);
    for ([2]bool{ false, true }) |cjk| {
        var wave: unicode.LineBreaker = .{ .text = "中〜中", .tailoring = .{ .strictness = .normal, .cjk = cjk } };
        count = 0;
        while (ub.NextLineBreak(&wave, &place)) : (count += 1) found[count] = place.at;
        try testing.expectEqualSlices(usize, if (cjk) &.{ 3, 6, 9 } else &.{ 6, 9 }, found[0..count]);
    }

    var words: unicode.WordBreaker = .{ .text = "Don't stop." };
    var at: usize = undefined;
    count = 0;
    while (ub.NextWordBreak(&words, &at)) : (count += 1) found[count] = at;
    try testing.expectEqualSlices(usize, &.{ 5, 6, 10, 11 }, found[0..count]);
    try tearDown(ub);
}

test "sets: names, counts, a capacity too small, strings, a set folded, through the jump table" {
    const ub = try setUp();
    defer kexec.deinit();
    var ranges: [4][2]u32 = undefined;
    try testing.expectEqual(@as(u32, 1), ub.GetCharSet("ASCII", null, 0, &ranges, ranges.len));
    try testing.expectEqual([2]u32{ 0, 0x7F }, ranges[0]);
    try testing.expectEqual(@as(u32, 1), ub.GetCharSet("Any", null, 0, &ranges, ranges.len));
    try testing.expectEqual([2]u32{ 0, 0x10FFFF }, ranges[0]);
    // Upper case letters: A-Z first, then À-Ö; the count is all of them.
    const upper = ub.GetCharSet("General_Category", "Lu", 0, null, 0);
    try testing.expect(upper > 600);
    try testing.expectEqual(upper, ub.GetCharSet("gc", "Uppercase_Letter", 0, &ranges, 2));
    try testing.expectEqual([2]u32{ 'A', 'Z' }, ranges[0]);
    try testing.expectEqual([2]u32{ 0xC0, 0xD6 }, ranges[1]);
    try testing.expectEqual(upper, ub.GetCharSet("Lu", null, 0, null, 0));
    try testing.expectEqual(upper, ub.GetCharSet("general category", "uppercase-letter", unicode.CHARSET_LOOSE, null, 0));
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.GetCharSet("general category", "Lu", 0, null, 0));
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.GetCharSet("gc", "Greek", 0, null, 0));
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.GetCharSet("Greek", null, 0, null, 0)); // a script needs its property
    // Short, long and loose names are one set; an `is` in front is passed over.
    const alphabetic = ub.GetCharSet("Alphabetic", null, 0, null, 0);
    try testing.expectEqual(alphabetic, ub.GetCharSet("Alpha", null, 0, null, 0));
    try testing.expectEqual(alphabetic, ub.GetCharSet("isAlphabetic", null, unicode.CHARSET_LOOSE, null, 0));
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.GetCharSet("alpha", null, 0, null, 0));
    try testing.expectEqual(ub.GetCharSet("sc", "Greek", 0, null, 0), ub.GetCharSet("Script", "Grek", 0, null, 0));
    try testing.expect(ub.GetCharSet("scx", "Grek", 0, null, 0) > ub.GetCharSet("sc", "Grek", 0, null, 0));
    try testing.expectEqual(@as(u32, 10), ub.GetCharSet("White_Space", null, 0, &ranges, 1)); // the first only written
    try testing.expectEqual([2]u32{ 9, 13 }, ranges[0]);

    // Strings: a flag is two regional indicators; one character alone is a set's.
    var flags: [256]u8 = undefined;
    const size = ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, null, 0);
    try testing.expect(size > 8 * 200);
    var big: [4096]u8 = undefined;
    try testing.expectEqual(size, ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, &big, big.len));
    try testing.expect(std.mem.indexOf(u8, big[0..size], "\x00\u{1F1E9}\u{1F1EA}\x00") != null);
    try testing.expectEqualSlices(u8, "\x00\x00", big[size - 2 .. size]);
    try testing.expectEqual(size, ub.GetCharStrings("RGI_Emoji_Flag_Sequence", 0, &flags, flags.len)); // too small: nothing written
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.GetCharStrings("Emoji", 0, null, 0));
    try testing.expect(ub.GetCharSet("Basic_Emoji", null, 0, null, 0) > 50);
    try testing.expectEqual(@as(u32, 0), ub.GetCharSet("RGI_Emoji_Flag_Sequence", null, 0, null, 0));
    var whole: u32 = 1;
    for ([_][*:0]const u8{ "Basic_Emoji", "Emoji_Keycap_Sequence", "RGI_Emoji_Modifier_Sequence", "RGI_Emoji_Flag_Sequence", "RGI_Emoji_Tag_Sequence", "RGI_Emoji_ZWJ_Sequence" }) |name| {
        whole += ub.GetCharStrings(name, 0, null, 0) - 1;
    }
    try testing.expectEqual(whole, ub.GetCharStrings("RGI_Emoji", 0, null, 0));

    // A-Z folds to a-z; ẞ to ß; ß has no upper case of one character,
    // ſ none outside ASCII.
    const capitals = [_][2]u32{.{ 'A', 'Z' }};
    try testing.expectEqual(@as(u32, 1), ub.FoldCharSet(&capitals, 1, unicode.CHARSET_FOLD, &ranges, ranges.len));
    try testing.expectEqual([2]u32{ 'a', 'z' }, ranges[0]);
    const small = [_][2]u32{.{ 'a', 'z' }};
    try testing.expectEqual(@as(u32, 1), ub.FoldCharSet(&small, 1, unicode.CHARSET_UPPER, &ranges, ranges.len));
    try testing.expectEqual([2]u32{ 'A', 'Z' }, ranges[0]);
    const sharp = [_][2]u32{ .{ 0xDF, 0xDF }, .{ 0x17F, 0x17F }, .{ 0x1E9E, 0x1E9E } };
    try testing.expectEqual(@as(u32, 2), ub.FoldCharSet(&sharp, 3, unicode.CHARSET_FOLD, &ranges, ranges.len));
    try testing.expectEqualSlices([2]u32, &.{ .{ 's', 's' }, .{ 0xDF, 0xDF } }, ranges[0..2]);
    try testing.expectEqual(@as(u32, 3), ub.FoldCharSet(&sharp, 3, unicode.CHARSET_UPPER, &ranges, ranges.len));
    try testing.expectEqualSlices([2]u32, &.{ .{ 0xDF, 0xDF }, .{ 0x17F, 0x17F }, .{ 0x1E9E, 0x1E9E } }, ranges[0..3]);
    try testing.expectEqual(unicode.CHARSET_UNKNOWN, ub.FoldCharSet(&sharp, 3, 7, null, 0));
    try testing.expectEqual(@as(u32, 0), ub.FoldCharSet(&sharp, 0, unicode.CHARSET_FOLD, null, 0));
    try tearDown(ub);
}

/// One of Unicode's files, read whole; null when they are not fetched.
fn ucdFile(name: []const u8) !?[]u8 {
    const test_options = @import("test_options");
    if (test_options.unicode_dir.len == 0) return null;
    var path_buffer: [1024]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "{s}/{s}", .{ test_options.unicode_dir, name });
    return std.Io.Dir.cwd().readFileAlloc(testing.io, path, testing.allocator, .limited(16 << 20)) catch |err| switch (err) {
        error.FileNotFound => null,
        else => err,
    };
}

/// A line of a file of Unicode's: its code points and its first two
/// fields.
const UcdLine = struct { first: u32, last: u32, fields: [2][]const u8 };

fn ucdLine(raw: []const u8) !?UcdLine {
    const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
    if (line.len == 0) return null;
    var parts = std.mem.splitScalar(u8, line, ';');
    const span = std.mem.trim(u8, parts.next().?, " ");
    const dots = std.mem.indexOf(u8, span, "..");
    var found: UcdLine = .{ .first = try std.fmt.parseInt(u32, span[0 .. dots orelse span.len], 16), .last = 0, .fields = .{ "", "" } };
    found.last = if (dots) |at| try std.fmt.parseInt(u32, span[at + 2 ..], 16) else found.first;
    for (&found.fields) |*field| field.* = std.mem.trim(u8, parts.next() orelse break, " ");
    return found;
}

/// A set from the library, sorted, none overlapping or touching
/// another; the caller frees it.
fn charSet(ub: *sdk.interface.unicode.UnicodeBase, name: []const u8, value: ?[]const u8) ![][2]u32 {
    const name_z = try testing.allocator.dupeZ(u8, name);
    defer testing.allocator.free(name_z);
    const value_z = if (value) |text| try testing.allocator.dupeZ(u8, text) else null;
    defer if (value_z) |text| testing.allocator.free(text);
    const count = ub.GetCharSet(name_z, if (value_z) |text| text.ptr else null, 0, null, 0);
    if (count >= unicode.CHARSET_NOMEMORY) {
        std.debug.print("no set {s} {s}\n", .{ name, value orelse "" });
        return error.NoSet;
    }
    const ranges = try testing.allocator.alloc([2]u32, count);
    errdefer testing.allocator.free(ranges);
    try testing.expectEqual(count, ub.GetCharSet(name_z, if (value_z) |text| text.ptr else null, 0, ranges.ptr, count));
    for (ranges, 0..) |range, at| {
        try testing.expect(range[0] <= range[1] and range[1] <= 0x10FFFF);
        if (at > 0) try testing.expect(range[0] > ranges[at - 1][1] + 1);
    }
    return ranges;
}

/// Ranges sorted and made one where they overlap or touch.
fn mergedRanges(ranges: *std.ArrayList([2]u32)) void {
    std.mem.sort([2]u32, ranges.items, {}, struct {
        fn lessThan(_: void, a: [2]u32, b: [2]u32) bool {
            return a[0] < b[0];
        }
    }.lessThan);
    var kept: usize = 0;
    for (ranges.items) |range| {
        if (kept > 0 and range[0] <= ranges.items[kept - 1][1] + 1) {
            ranges.items[kept - 1][1] = @max(ranges.items[kept - 1][1], range[1]);
        } else {
            ranges.items[kept] = range;
            kept += 1;
        }
    }
    ranges.shrinkRetainingCapacity(kept);
}

fn setSize(ranges: []const [2]u32) u64 {
    var size: u64 = 0;
    for (ranges) |range| size += range[1] - range[0] + 1;
    return size;
}

/// Whether the ranges hold `char`, `cursor` kept between calls whose
/// characters only go up.
fn holdsAt(ranges: []const [2]u32, cursor: *usize, char: u32) bool {
    while (cursor.* < ranges.len and ranges[cursor.*][1] < char) cursor.* += 1;
    return cursor.* < ranges.len and ranges[cursor.*][0] <= char;
}

test "sets: every binary property against Unicode's files, and a look-up at each of its edges" {
    const sets = @import("sets/_sets.zig");
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    var listed: std.StringArrayHashMapUnmanaged(std.ArrayList([2]u32)) = .empty;
    defer {
        for (listed.values()) |*ranges| ranges.deinit(allocator);
        listed.deinit(allocator);
    }
    var texts: [5]?[]u8 = @splat(null);
    defer for (texts) |text| if (text) |bytes| allocator.free(bytes);
    for ([_][]const u8{ "PropList.txt", "DerivedCoreProperties.txt", "DerivedBinaryProperties.txt", "DerivedNormalizationProps.txt", "emoji-data.txt" }, 0..) |file, at| {
        texts[at] = try ucdFile(file) orelse return error.SkipZigTest;
        var lines = std.mem.splitScalar(u8, texts[at].?, '\n');
        while (lines.next()) |raw| {
            const line = try ucdLine(raw) orelse continue;
            if (line.fields[1].len != 0) continue;
            const entry = try listed.getOrPut(allocator, line.fields[0]);
            if (!entry.found_existing) entry.value_ptr.* = .empty;
            try entry.value_ptr.append(allocator, .{ line.first, line.last });
        }
    }
    var checked: usize = 0;
    for (listed.keys(), listed.values()) |name, *expected| {
        const name_z = try allocator.dupeZ(u8, name);
        defer allocator.free(name_z);
        if (ub.GetCharSet(name_z, null, 0, null, 0) == unicode.CHARSET_UNKNOWN) continue; // not one a pattern names
        mergedRanges(expected);
        const got = try charSet(ub, name, null);
        defer allocator.free(got);
        try testing.expectEqualSlices([2]u32, expected.items, got);
        const number = sets.find(name_z, false, &.{.binary}).?.number;
        for (expected.items) |range| {
            try testing.expect(sets.holds(number, range[0]) and sets.holds(number, range[1]));
            if (range[0] > 0) try testing.expect(!sets.holds(number, range[0] - 1));
            try testing.expect(!sets.holds(number, range[1] + 1));
        }
        checked += 1;
    }
    try testing.expectEqual(@as(usize, 50), checked);
    try testing.expect(sets.holds(sets.assigned, 'A') and !sets.holds(sets.assigned, 0x378));
    try tearDown(ub);
}

test "sets: every general category and group against UnicodeData.txt" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const data = try ucdFile("UnicodeData.txt") orelse return error.SkipZigTest;
    defer allocator.free(data);
    const aliases = try ucdFile("PropertyValueAliases.txt") orelse return error.SkipZigTest;
    defer allocator.free(aliases);
    const names = [_][]const u8{ "Cn", "Lu", "Ll", "Lt", "Lm", "Lo", "Mn", "Mc", "Me", "Nd", "Nl", "No", "Pc", "Pd", "Ps", "Pe", "Pi", "Pf", "Po", "Sm", "Sc", "Sk", "So", "Zs", "Zl", "Zp", "Cc", "Cf", "Cs", "Co" };
    const category_of = try allocator.alloc(u8, 0x110000);
    defer allocator.free(category_of);
    @memset(category_of, 0);
    var lines = std.mem.splitScalar(u8, data, '\n');
    var range_first: u32 = 0;
    while (lines.next()) |line| {
        var fields = std.mem.splitScalar(u8, line, ';');
        const code = std.fmt.parseInt(u32, fields.next().?, 16) catch continue;
        const name = fields.next().?;
        const short = fields.next().?;
        const category: u8 = for (names, 0..) |known, at| {
            if (std.mem.eql(u8, known, short)) break @intCast(at);
        } else return error.NoCategory;
        if (std.mem.endsWith(u8, name, ", First>")) {
            range_first = code;
        } else if (std.mem.endsWith(u8, name, ", Last>")) {
            @memset(category_of[range_first .. code + 1], category);
        } else {
            category_of[code] = category;
        }
    }
    var all: [names.len][][2]u32 = undefined;
    for (names, 0..) |name, at| all[at] = try charSet(ub, "gc", name);
    defer for (all) |ranges| allocator.free(ranges);
    var cursors: [names.len]usize = @splat(0);
    var total: u64 = 0;
    for (all) |ranges| total += setSize(ranges);
    try testing.expectEqual(@as(u64, 0x110000), total);
    for (category_of, 0..) |category, char| {
        if (!holdsAt(all[category], &cursors[category], @intCast(char))) {
            std.debug.print("U+{X}: not in {s}\n", .{ char, names[category] });
            return error.NotInCategory;
        }
    }
    // The groups: as large as their members together, and every member in.
    var groups: usize = 0;
    var alias_lines = std.mem.splitScalar(u8, aliases, '\n');
    while (alias_lines.next()) |raw| {
        if (!std.mem.startsWith(u8, raw, "gc ;")) continue;
        const hash = std.mem.indexOfScalar(u8, raw, '#') orelse continue;
        var fields = std.mem.splitScalar(u8, raw[0..hash], ';');
        _ = fields.next();
        const group_name = std.mem.trim(u8, fields.next().?, " ");
        const long_name = std.mem.trim(u8, fields.next().?, " ");
        const group = try charSet(ub, "gc", group_name);
        defer allocator.free(group);
        const long_z = try allocator.dupeZ(u8, long_name);
        defer allocator.free(long_z);
        try testing.expectEqual(@as(u32, @intCast(group.len)), ub.GetCharSet("gc", long_z, 0, null, 0));
        var members = std.mem.tokenizeAny(u8, raw[hash + 1 ..], " |");
        var size: u64 = 0;
        while (members.next()) |member| {
            const at = for (names, 0..) |known, number| {
                if (std.mem.eql(u8, known, member)) break number;
            } else return error.NoMember;
            size += setSize(all[at]);
            var cursor: usize = 0;
            for (all[at]) |range| try testing.expect(holdsAt(group, &cursor, range[0]) and holdsAt(group, &cursor, range[1]));
        }
        try testing.expectEqual(size, setSize(group));
        groups += 1;
    }
    try testing.expectEqual(@as(usize, 8), groups);
    try tearDown(ub);
}

test "sets: every script and its extensions against Scripts.txt and ScriptExtensions.txt" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const aliases = try ucdFile("PropertyValueAliases.txt") orelse return error.SkipZigTest;
    defer allocator.free(aliases);
    const scripts_text = try ucdFile("Scripts.txt") orelse return error.SkipZigTest;
    defer allocator.free(scripts_text);
    const extensions_text = try ucdFile("ScriptExtensions.txt") orelse return error.SkipZigTest;
    defer allocator.free(extensions_text);

    // The scripts, by their short and long names.
    var shorts: std.ArrayList([]const u8) = .empty;
    defer shorts.deinit(allocator);
    var longs: std.ArrayList([]const u8) = .empty;
    defer longs.deinit(allocator);
    var alias_lines = std.mem.splitScalar(u8, aliases, '\n');
    while (alias_lines.next()) |raw| {
        if (!std.mem.startsWith(u8, raw, "sc ;")) continue;
        var fields = std.mem.splitScalar(u8, raw, ';');
        _ = fields.next();
        try shorts.append(allocator, std.mem.trim(u8, fields.next().?, " \r"));
        try longs.append(allocator, std.mem.trim(u8, fields.next().?, " \r"));
    }
    const numberOf = struct {
        fn of(names: []const []const u8, name: []const u8) !u8 {
            for (names, 0..) |known, at| {
                if (std.mem.eql(u8, known, name)) return @intCast(at);
            }
            return error.NoScript;
        }
    }.of;
    const script_of = try allocator.alloc(u8, 0x110000);
    defer allocator.free(script_of);
    @memset(script_of, try numberOf(longs.items, "Unknown"));
    var lines = std.mem.splitScalar(u8, scripts_text, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        @memset(script_of[line.first .. line.last + 1], try numberOf(longs.items, line.fields[0]));
    }
    // Each character's extensions: the number of its line, 0 for none.
    const extension_of = try allocator.alloc(u16, 0x110000);
    defer allocator.free(extension_of);
    @memset(extension_of, 0);
    var lists: std.ArrayList([]const u8) = .empty;
    defer lists.deinit(allocator);
    try lists.append(allocator, "");
    lines = std.mem.splitScalar(u8, extensions_text, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        try lists.append(allocator, line.fields[0]);
        @memset(extension_of[line.first .. line.last + 1], @intCast(lists.items.len - 1));
    }

    const count = longs.items.len;
    const by_script = try allocator.alloc([][2]u32, count);
    defer allocator.free(by_script);
    const by_extension = try allocator.alloc([][2]u32, count);
    defer allocator.free(by_extension);
    for (longs.items, shorts.items, 0..) |long, short, at| {
        by_script[at] = try charSet(ub, "sc", long);
        by_extension[at] = try charSet(ub, "Script_Extensions", short);
    }
    defer for (by_script, by_extension) |one, other| {
        allocator.free(one);
        allocator.free(other);
    };
    const cursors = try allocator.alloc(usize, 2 * count);
    defer allocator.free(cursors);
    @memset(cursors, 0);
    var script_total: u64 = 0;
    var extension_total: u64 = 0;
    for (by_script, by_extension) |one, other| {
        script_total += setSize(one);
        extension_total += setSize(other);
    }
    var expected_total: u64 = 0;
    for (script_of, extension_of, 0..) |script, list, char| {
        const code: u32 = @intCast(char);
        try testing.expect(holdsAt(by_script[script], &cursors[script], code));
        if (list == 0) {
            try testing.expect(holdsAt(by_extension[script], &cursors[count + script], code));
            expected_total += 1;
            continue;
        }
        var members = std.mem.tokenizeScalar(u8, lists.items[list], ' ');
        while (members.next()) |member| {
            const number = try numberOf(shorts.items, member);
            if (!holdsAt(by_extension[number], &cursors[count + number], code)) {
                std.debug.print("U+{X}: not in scx {s}\n", .{ code, member });
                return error.NotInExtension;
            }
            expected_total += 1;
        }
    }
    try testing.expectEqual(@as(u64, 0x110000), script_total);
    try testing.expectEqual(expected_total, extension_total);
    try tearDown(ub);
}

test "sets: every emoji sequence property against emoji-sequences.txt and emoji-zwj-sequences.txt" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const names = [_][:0]const u8{ "Basic_Emoji", "Emoji_Keycap_Sequence", "RGI_Emoji_Modifier_Sequence", "RGI_Emoji_Flag_Sequence", "RGI_Emoji_Tag_Sequence", "RGI_Emoji_ZWJ_Sequence" };
    var strings: [names.len]std.ArrayList(u8) = @splat(.empty);
    var singles: [names.len + 1]std.ArrayList([2]u32) = @splat(.empty);
    defer for (&strings) |*text| text.deinit(allocator);
    defer for (&singles) |*ranges| ranges.deinit(allocator);
    for ([_][]const u8{ "emoji-sequences.txt", "emoji-zwj-sequences.txt" }) |file| {
        const text = try ucdFile(file) orelse return error.SkipZigTest;
        defer allocator.free(text);
        var lines = std.mem.splitScalar(u8, text, '\n');
        while (lines.next()) |raw| {
            const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
            if (line.len == 0) continue;
            var fields = std.mem.splitScalar(u8, line, ';');
            const points = std.mem.trim(u8, fields.next().?, " ");
            const kind = std.mem.trim(u8, fields.next().?, " ");
            const number = for (names, 0..) |name, at| {
                if (std.mem.eql(u8, name, kind)) break at;
            } else return error.NoProperty;
            if (std.mem.indexOf(u8, points, "..")) |dots| {
                const range = [2]u32{ try std.fmt.parseInt(u32, points[0..dots], 16), try std.fmt.parseInt(u32, points[dots + 2 ..], 16) };
                try singles[number].append(allocator, range);
                try singles[names.len].append(allocator, range);
                continue;
            }
            var codes: [16]u32 = undefined;
            var length: usize = 0;
            var words = std.mem.tokenizeScalar(u8, points, ' ');
            while (words.next()) |word| : (length += 1) codes[length] = try std.fmt.parseInt(u32, word, 16);
            if (length == 1) {
                try singles[number].append(allocator, .{ codes[0], codes[0] });
                try singles[names.len].append(allocator, .{ codes[0], codes[0] });
                continue;
            }
            for (codes[0..length]) |code| {
                var bytes: [4]u8 = undefined;
                const size = try std.unicode.utf8Encode(@intCast(code), &bytes);
                try strings[number].appendSlice(allocator, bytes[0..size]);
            }
            try strings[number].append(allocator, 0);
        }
    }
    var whole: std.ArrayList(u8) = .empty;
    defer whole.deinit(allocator);
    for (names, 0..) |name, at| {
        try whole.appendSlice(allocator, strings[at].items);
        try strings[at].append(allocator, 0);
        const size = ub.GetCharStrings(name, 0, null, 0);
        const got = try allocator.alloc(u8, size);
        defer allocator.free(got);
        try testing.expectEqual(size, ub.GetCharStrings(name, 0, got.ptr, size));
        try testing.expectEqualSlices(u8, strings[at].items, got);
        mergedRanges(&singles[at]);
        const set = try charSet(ub, name, null);
        defer allocator.free(set);
        try testing.expectEqualSlices([2]u32, singles[at].items, set);
    }
    try whole.append(allocator, 0);
    const size = ub.GetCharStrings("RGI_Emoji", 0, null, 0);
    const got = try allocator.alloc(u8, size);
    defer allocator.free(got);
    try testing.expectEqual(size, ub.GetCharStrings("RGI_Emoji", 0, got.ptr, size));
    try testing.expectEqualSlices(u8, whole.items, got);
    mergedRanges(&singles[names.len]);
    const set = try charSet(ub, "RGI_Emoji", null);
    defer allocator.free(set);
    try testing.expectEqualSlices([2]u32, singles[names.len].items, set);
    try tearDown(ub);
}

/// What `FoldCharSet` maps a character by, from the library's calls of
/// one character.
fn caseMapped(ub: *sdk.interface.unicode.UnicodeBase, char: u32, how: u32) u32 {
    if (how == unicode.CHARSET_FOLD) return ub.FoldChar(char);
    var into: [3]u32 = undefined;
    if (ub.FullCase(char, unicode.UNICODE_UPPER, &into) != 1) return char;
    if (char >= 0x80 and into[0] < 0x80) return char;
    return into[0];
}

test "sets: a set's image under folding and upper case, against each member mapped by itself" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const marked = try allocator.alloc(bool, 0x110000);
    defer allocator.free(marked);
    var sparse: [600][2]u32 = undefined;
    for (&sparse, 0..) |*range, at| {
        const first: u32 = @intCast(0x40 + at * 7);
        range.* = .{ first, first + @as(u32, @intCast(at % 3)) };
    }
    const latin = try charSet(ub, "sc", "Latin");
    defer allocator.free(latin);
    const letters = try charSet(ub, "L", null);
    defer allocator.free(letters);
    const greek = try charSet(ub, "scx", "Greek");
    defer allocator.free(greek);
    const sets_asked = [_][]const [2]u32{ &.{.{ 0, 0x10FFFF }}, &.{.{ 0, 0x7F }}, latin, letters, greek, &sparse, &.{ .{ 0x10400, 0x1044F }, .{ 0x1E900, 0x1E943 } } };
    for (sets_asked) |set| {
        for ([_]u32{ unicode.CHARSET_FOLD, unicode.CHARSET_UPPER }) |how| {
            @memset(marked, false);
            for (set) |range| {
                var char = range[0];
                while (char <= range[1]) : (char += 1) marked[caseMapped(ub, char, how)] = true;
            }
            var expected: std.ArrayList([2]u32) = .empty;
            defer expected.deinit(allocator);
            for (marked, 0..) |in, char| {
                if (!in) continue;
                const code: u32 = @intCast(char);
                if (expected.items.len > 0 and expected.items[expected.items.len - 1][1] + 1 == code) {
                    expected.items[expected.items.len - 1][1] = code;
                } else {
                    try expected.append(allocator, .{ code, code });
                }
            }
            const count = ub.FoldCharSet(set.ptr, @intCast(set.len), how, null, 0);
            try testing.expectEqual(@as(u32, @intCast(expected.items.len)), count);
            const got = try allocator.alloc([2]u32, count);
            defer allocator.free(got);
            try testing.expectEqual(count, ub.FoldCharSet(set.ptr, @intCast(set.len), how, got.ptr, count));
            try testing.expectEqualSlices([2]u32, expected.items, got);
        }
    }
    try tearDown(ub);
}

test "what a character is, further: identifiers, white space, soft dots, combining classes, the full folding" {
    const ub = try setUp();
    defer kexec.deinit();
    try testing.expect(ub.IsIdStart('a') and ub.IsIdStart(0x4E2D) and ub.IsIdStart(0x216B)); // 中, Ⅻ
    try testing.expect(!ub.IsIdStart('1') and !ub.IsIdStart('_') and !ub.IsIdStart(0x110000));
    try testing.expect(ub.IsIdContinue('1') and ub.IsIdContinue('_') and ub.IsIdContinue(0x301));
    try testing.expect(!ub.IsIdContinue('-') and !ub.IsIdContinue(' '));
    try testing.expect(ub.IsSpace(' ') and ub.IsSpace('\t') and ub.IsSpace(0x85) and ub.IsSpace(0x3000) and ub.IsSpace(0x2029));
    try testing.expect(!ub.IsSpace(0x200B) and !ub.IsSpace('a'));
    try testing.expect(ub.IsSoftDotted('i') and ub.IsSoftDotted('j') and ub.IsSoftDotted(0x12F)); // į
    try testing.expect(!ub.IsSoftDotted('k') and !ub.IsSoftDotted(0x131)); // ı has no dot
    try testing.expectEqual(@as(u32, 230), ub.CombiningClass(0x301));
    try testing.expectEqual(@as(u32, 220), ub.CombiningClass(0x316));
    try testing.expectEqual(@as(u32, 9), ub.CombiningClass(0x94D)); // the Devanagari virama
    try testing.expectEqual(@as(u32, 0), ub.CombiningClass('a'));
    try testing.expectEqual(@as(u32, 0), ub.CombiningClass(0x110000));

    var into: [3]u32 = undefined;
    try testing.expectEqual(@as(u32, 2), ub.FullCase(0xDF, unicode.UNICODE_FOLD, &into));
    try testing.expectEqualSlices(u32, &.{ 's', 's' }, into[0..2]);
    try testing.expectEqual(@as(u32, 2), ub.FullCase(0x1E9E, unicode.UNICODE_FOLD, &into)); // ẞ
    try testing.expectEqualSlices(u32, &.{ 's', 's' }, into[0..2]);
    try testing.expectEqual(@as(u32, 2), ub.FullCase(0x130, unicode.UNICODE_FOLD, &into)); // İ
    try testing.expectEqualSlices(u32, &.{ 'i', 0x307 }, into[0..2]);
    try testing.expectEqual(@as(u32, 3), ub.FullCase(0x390, unicode.UNICODE_FOLD, &into)); // ΐ
    try testing.expectEqual(@as(u32, 1), ub.FullCase('A', unicode.UNICODE_FOLD, &into));
    try testing.expectEqual(@as(u32, 'a'), into[0]);
    try testing.expectEqual(@as(u32, 1), ub.FullCase(0x3C2, unicode.UNICODE_FOLD, &into)); // ς σ
    try testing.expectEqual(@as(u32, 0x3C3), into[0]);
    try tearDown(ub);
}

test "what a character is, further: every code point against Unicode's files" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const core = try ucdFile("DerivedCoreProperties.txt") orelse return error.SkipZigTest;
    defer allocator.free(core);
    const list = try ucdFile("PropList.txt") orelse return error.SkipZigTest;
    defer allocator.free(list);
    const data = try ucdFile("UnicodeData.txt") orelse return error.SkipZigTest;
    defer allocator.free(data);
    const folding = try ucdFile("CaseFolding.txt") orelse return error.SkipZigTest;
    defer allocator.free(folding);

    // The four properties, a bit each.
    const held = try allocator.alloc(u8, 0x110000);
    defer allocator.free(held);
    @memset(held, 0);
    const listed = [_]struct { text: []const u8, name: []const u8, bit: u8 }{
        .{ .text = core, .name = "ID_Start", .bit = 1 },
        .{ .text = core, .name = "ID_Continue", .bit = 2 },
        .{ .text = list, .name = "White_Space", .bit = 4 },
        .{ .text = list, .name = "Soft_Dotted", .bit = 8 },
    };
    for (listed) |property| {
        var lines = std.mem.splitScalar(u8, property.text, '\n');
        while (lines.next()) |raw| {
            const line = try ucdLine(raw) orelse continue;
            if (!std.mem.eql(u8, line.fields[0], property.name)) continue;
            for (held[line.first .. line.last + 1]) |*bits| bits.* |= property.bit;
        }
    }
    // The combining classes, 0 where UnicodeData.txt has no line.
    const classes = try allocator.alloc(u8, 0x110000);
    defer allocator.free(classes);
    @memset(classes, 0);
    var lines = std.mem.splitScalar(u8, data, '\n');
    while (lines.next()) |line| {
        var fields = std.mem.splitScalar(u8, line, ';');
        const code = std.fmt.parseInt(u32, fields.next().?, 16) catch continue;
        _ = fields.next();
        _ = fields.next();
        classes[code] = try std.fmt.parseInt(u8, fields.next().?, 10);
    }
    // The full folding: C, then F where a character has one.
    const folds = try allocator.alloc([4]u32, 0x110000);
    defer allocator.free(folds);
    for (folds, 0..) |*fold, code| fold.* = .{ 1, @intCast(code), 0, 0 };
    lines = std.mem.splitScalar(u8, folding, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = std.mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u32, std.mem.trim(u8, fields.next().?, " "), 16);
        const status = std.mem.trim(u8, fields.next().?, " ");
        if (!std.mem.eql(u8, status, "C") and !std.mem.eql(u8, status, "F")) continue;
        var fold: [4]u32 = .{ 0, 0, 0, 0 };
        var words = std.mem.tokenizeScalar(u8, fields.next().?, ' ');
        while (words.next()) |word| : (fold[0] += 1) fold[fold[0] + 1] = try std.fmt.parseInt(u32, word, 16);
        folds[code] = fold;
    }
    var into: [3]u32 = undefined;
    for (0..0x110000) |at| {
        const code: u32 = @intCast(at);
        const bits = held[at];
        if (ub.IsIdStart(code) != (bits & 1 != 0) or ub.IsIdContinue(code) != (bits & 2 != 0) or
            ub.IsSpace(code) != (bits & 4 != 0) or ub.IsSoftDotted(code) != (bits & 8 != 0))
        {
            std.debug.print("U+{X}: properties {b}\n", .{ code, bits });
            return error.PropertyDiffers;
        }
        try testing.expectEqual(@as(u32, classes[at]), ub.CombiningClass(code));
        const length = ub.FullCase(code, unicode.UNICODE_FOLD, &into);
        if (length != folds[at][0] or !std.mem.eql(u32, into[0..length], folds[at][1 .. 1 + length])) {
            std.debug.print("U+{X}: folds to {d} characters\n", .{ code, length });
            return error.FoldDiffers;
        }
    }
    try tearDown(ub);
}

/// A text in a normal form, in the test's own memory.
fn normalized(ub: *sdk.interface.unicode.UnicodeBase, text: []const u8, form: u32) ![]u8 {
    const size = ub.NormalizeText(text.ptr, text.len, form, null, 0);
    if (size >= unicode.NORMAL_NOMEMORY) return error.NoForm;
    const into = try testing.allocator.alloc(u8, size);
    errdefer testing.allocator.free(into);
    try testing.expectEqual(size, ub.NormalizeText(text.ptr, text.len, form, into.ptr, size));
    return into;
}

test "normal forms: composed, taken apart, compatibility, a buffer too small, through the jump table" {
    const ub = try setUp();
    defer kexec.deinit();
    const cases = [_]struct { text: []const u8, nfc: []const u8, nfd: []const u8, nfkc: []const u8, nfkd: []const u8 }{
        .{ .text = "e\u{301}", .nfc = "\u{E9}", .nfd = "e\u{301}", .nfkc = "\u{E9}", .nfkd = "e\u{301}" },
        .{ .text = "\u{1E69}", .nfc = "\u{1E69}", .nfd = "s\u{323}\u{307}", .nfkc = "\u{1E69}", .nfkd = "s\u{323}\u{307}" }, // ṩ
        .{ .text = "s\u{307}\u{323}", .nfc = "\u{1E69}", .nfd = "s\u{323}\u{307}", .nfkc = "\u{1E69}", .nfkd = "s\u{323}\u{307}" },
        .{ .text = "\u{FB01}", .nfc = "\u{FB01}", .nfd = "\u{FB01}", .nfkc = "fi", .nfkd = "fi" }, // ﬁ
        .{ .text = "\u{D55C}", .nfc = "\u{D55C}", .nfd = "\u{1112}\u{1161}\u{11AB}", .nfkc = "\u{D55C}", .nfkd = "\u{1112}\u{1161}\u{11AB}" }, // 한
        .{ .text = "\u{1112}\u{1161}\u{11AB}", .nfc = "\u{D55C}", .nfd = "\u{1112}\u{1161}\u{11AB}", .nfkc = "\u{D55C}", .nfkd = "\u{1112}\u{1161}\u{11AB}" },
        .{ .text = "\u{212B}", .nfc = "\u{C5}", .nfd = "A\u{30A}", .nfkc = "\u{C5}", .nfkd = "A\u{30A}" }, // Å, the Ångström sign
        .{ .text = "x\xFFy", .nfc = "x\u{FFFD}y", .nfd = "x\u{FFFD}y", .nfkc = "x\u{FFFD}y", .nfkd = "x\u{FFFD}y" },
        .{ .text = "", .nfc = "", .nfd = "", .nfkc = "", .nfkd = "" },
    };
    for (cases) |case| {
        const forms = [_]struct { form: u32, expected: []const u8 }{
            .{ .form = unicode.UNICODE_NFC, .expected = case.nfc },
            .{ .form = unicode.UNICODE_NFD, .expected = case.nfd },
            .{ .form = unicode.UNICODE_NFKC, .expected = case.nfkc },
            .{ .form = unicode.UNICODE_NFKD, .expected = case.nfkd },
        };
        for (forms) |one| {
            const got = try normalized(ub, case.text, one.form);
            defer testing.allocator.free(got);
            try testing.expectEqualStrings(one.expected, got);
            try testing.expectEqual(std.mem.eql(u8, got, case.text), ub.IsNormalized(case.text.ptr, case.text.len, one.form));
        }
    }
    // Whole characters as far as they reach.
    var small: [4]u8 = @splat(0xAA);
    const text = "\u{1112}\u{1161}\u{11AB}a";
    try testing.expectEqual(@as(usize, 4), ub.NormalizeText(text.ptr, text.len, unicode.UNICODE_NFC, &small, 3));
    try testing.expectEqualSlices(u8, "\u{D55C}\xAA", &small);
    try testing.expectEqual(@as(usize, 1), ub.NormalizeText("a", 1, unicode.UNICODE_NFC, &small, 0));
    try testing.expectEqual(unicode.NORMAL_UNKNOWN, ub.NormalizeText("a", 1, 9, null, 0));
    try testing.expect(!ub.IsNormalized("a", 1, 9));
    try testing.expect(ub.IsNormalized("plain", 5, unicode.UNICODE_NFKD));
    // A run of 100 marks, past the 32 on the stack, sorted all the same.
    var marks: [1 + 100 * 2]u8 = undefined;
    marks[0] = 'a';
    for (0..100) |at| {
        const mark: []const u8 = if (at % 2 == 0) "\u{301}" else "\u{316}"; // 230, 220
        @memcpy(marks[1 + at * 2 ..][0..2], mark);
    }
    const sorted = try normalized(ub, &marks, unicode.UNICODE_NFD);
    defer testing.allocator.free(sorted);
    try testing.expectEqualSlices(u8, "\u{316}" ** 50 ++ "\u{301}" ** 50, sorted[1..]);
    const composed = try normalized(ub, &marks, unicode.UNICODE_NFC);
    defer testing.allocator.free(composed);
    try testing.expectEqualSlices(u8, "\u{E1}" ++ "\u{316}" ** 50 ++ "\u{301}" ** 49, composed); // á takes the first acute
    try tearDown(ub);
}

test "normal forms: every line of Unicode's NormalizationTest.txt in all four, and every other character as it is" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const listing = try ucdFile("NormalizationTest.txt") orelse return error.SkipZigTest;
    defer allocator.free(listing);
    const listed = try allocator.alloc(bool, 0x110000);
    defer allocator.free(listed);
    @memset(listed, false);
    var part: u32 = 0;
    var checked: usize = 0;
    var lines = std.mem.splitScalar(u8, listing, '\n');
    while (lines.next()) |raw| {
        if (std.mem.startsWith(u8, raw, "@Part")) {
            part = raw[5] - '0';
            continue;
        }
        const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        // c1;c2;c3;c4;c5: the text, NFC, NFD, NFKC, NFKD.
        var columns: [5][]u8 = undefined;
        var fields = std.mem.splitScalar(u8, line, ';');
        for (&columns) |*column| {
            var bytes: std.ArrayList(u8) = .empty;
            var words = std.mem.tokenizeScalar(u8, fields.next().?, ' ');
            while (words.next()) |word| {
                const char = try std.fmt.parseInt(u21, word, 16);
                if (part == 1) listed[char] = true;
                var encoded: [4]u8 = undefined;
                try bytes.appendSlice(allocator, encoded[0..try std.unicode.utf8Encode(char, &encoded)]);
            }
            column.* = try bytes.toOwnedSlice(allocator);
        }
        defer for (columns) |column| allocator.free(column);
        // NFC: c2 of c1, c2, c3; c4 of c4, c5. NFD: c3 of c1, c2, c3; c5
        // of c4, c5. NFKC: c4 of all. NFKD: c5 of all.
        const expected = [4][5]u8{ .{ 1, 1, 1, 3, 3 }, .{ 2, 2, 2, 4, 4 }, .{ 3, 3, 3, 3, 3 }, .{ 4, 4, 4, 4, 4 } };
        const forms = [4]u32{ unicode.UNICODE_NFC, unicode.UNICODE_NFD, unicode.UNICODE_NFKC, unicode.UNICODE_NFKD };
        for (forms, expected) |form, wanted| {
            for (columns, wanted) |column, column_wanted| {
                const got = try normalized(ub, column, form);
                defer allocator.free(got);
                if (!std.mem.eql(u8, got, columns[column_wanted])) {
                    std.debug.print("NormalizationTest.txt: {s} (form {d})\n", .{ line, form });
                    return error.FormDiffers;
                }
                if (ub.IsNormalized(column.ptr, column.len, form) != std.mem.eql(u8, column, got)) {
                    std.debug.print("NormalizationTest.txt: {s} (form {d}) IsNormalized\n", .{ line, form });
                    return error.CheckDiffers;
                }
            }
        }
        checked += 1;
    }
    try testing.expect(checked > 19000);
    // Part 1 lists every character that changes; every other is itself.
    var bytes: [4]u8 = undefined;
    for (0..0x110000) |at| {
        if (listed[at] or (at >= 0xD800 and at <= 0xDFFF)) continue;
        const length = try std.unicode.utf8Encode(@intCast(at), &bytes);
        for ([_]u32{ unicode.UNICODE_NFC, unicode.UNICODE_NFD, unicode.UNICODE_NFKC, unicode.UNICODE_NFKD }) |form| {
            var into: [8]u8 = undefined;
            if (ub.NormalizeText(&bytes, length, form, &into, into.len) != length or !std.mem.eql(u8, into[0..length], bytes[0..length])) {
                std.debug.print("U+{X} changes in form {d}\n", .{ at, form });
                return error.FormDiffers;
            }
        }
    }
    try tearDown(ub);
}

test "a character's script, joining, class in the bidirectional algorithm, brackets and parts, through the jump table" {
    const ub = try setUp();
    defer kexec.deinit();
    const scripts = [_]struct { char: u32, letters: *const [4]u8, neighbours: *const [4]u8 }{
        .{ .char = 'A', .letters = "Latn", .neighbours = "Latn" },
        .{ .char = ' ', .letters = "Zyyy", .neighbours = "Zyyy" },
        .{ .char = 0x0301, .letters = "Zinh", .neighbours = "Zinh" },
        .{ .char = 0x0627, .letters = "Arab", .neighbours = "Arab" },
        .{ .char = 0x0915, .letters = "Deva", .neighbours = "Deva" },
        .{ .char = 0x3042, .letters = "Hira", .neighbours = "Hira" },
        .{ .char = 0xAC00, .letters = "Hang", .neighbours = "Hang" },
        // Private use, between Hangul and the CJK compatibility
        // ideographs; the last code point, after the variation selectors.
        .{ .char = 0xE000, .letters = "Zzzz", .neighbours = "Zyyy" },
        .{ .char = 0x10FFFF, .letters = "Zzzz", .neighbours = "Zyyy" },
        // Not assigned, between characters of Arabic, and of Greek.
        .{ .char = 0x0893, .letters = "Zzzz", .neighbours = "Arab" },
        .{ .char = 0x0378, .letters = "Zzzz", .neighbours = "Grek" },
    };
    for (scripts) |entry| {
        const letters = std.mem.readInt(u32, entry.letters, .big);
        const neighbours = std.mem.readInt(u32, entry.neighbours, .big);
        try testing.expectEqual(letters, ub.CharScript(entry.char, unicode.UNICODE_SCRIPT));
        try testing.expectEqual(neighbours, ub.CharScript(entry.char, unicode.UNICODE_SCRIPT_NEIGHBOURS));
    }
    try testing.expectEqual(unicode.SCRIPT_COMMON, ub.CharScript('1', unicode.UNICODE_SCRIPT));
    try testing.expectEqual(unicode.SCRIPT_INHERITED, ub.CharScript(0x064B, unicode.UNICODE_SCRIPT));
    try testing.expectEqual(unicode.SCRIPT_UNKNOWN, ub.CharScript(0xF0000, unicode.UNICODE_SCRIPT));

    try testing.expectEqual(unicode.UNICODE_JOIN_DUAL, ub.CharJoining(0x0628)); // beh
    try testing.expectEqual(unicode.UNICODE_JOIN_RIGHT, ub.CharJoining(0x0627)); // alef
    try testing.expectEqual(unicode.UNICODE_JOIN_CAUSING, ub.CharJoining(0x200D));
    try testing.expectEqual(unicode.UNICODE_JOIN_TRANSPARENT, ub.CharJoining(0x064B));
    try testing.expectEqual(unicode.UNICODE_JOIN_ALAPH, ub.CharJoining(0x0710));
    try testing.expectEqual(unicode.UNICODE_JOIN_DALATH_RISH, ub.CharJoining(0x0715));
    try testing.expectEqual(unicode.UNICODE_JOIN_NONE, ub.CharJoining('a'));

    try testing.expectEqual(unicode.UNICODE_BIDI_L, ub.CharBidi('x'));
    try testing.expectEqual(unicode.UNICODE_BIDI_R, ub.CharBidi(0x05D0));
    try testing.expectEqual(unicode.UNICODE_BIDI_AL, ub.CharBidi(0x0627));
    try testing.expectEqual(unicode.UNICODE_BIDI_EN, ub.CharBidi('7'));
    try testing.expectEqual(unicode.UNICODE_BIDI_WS, ub.CharBidi(' '));
    try testing.expectEqual(unicode.UNICODE_BIDI_B, ub.CharBidi(0x2029));
    try testing.expectEqual(unicode.UNICODE_BIDI_PDI, ub.CharBidi(0x2069));
    // Not assigned: by the block it is in.
    try testing.expectEqual(unicode.UNICODE_BIDI_R, ub.CharBidi(0x05FF));
    try testing.expectEqual(unicode.UNICODE_BIDI_ET, ub.CharBidi(0x20CF));

    var other: u32 = undefined;
    try testing.expectEqual(unicode.UNICODE_BRACKET_OPEN, ub.BracketPair('(', &other));
    try testing.expectEqual(@as(u32, ')'), other);
    try testing.expectEqual(unicode.UNICODE_BRACKET_CLOSE, ub.BracketPair(0x300B, &other)); // 》
    try testing.expectEqual(@as(u32, 0x300A), other);
    try testing.expectEqual(unicode.UNICODE_BRACKET_NONE, ub.BracketPair('<', &other));
    try testing.expectEqual(@as(u32, 0), other);

    var parts: [2]u32 = .{ 7, 7 };
    try testing.expectEqual(@as(u32, 0), ub.DecomposeChar('e', &parts));
    try testing.expectEqual([2]u32{ 7, 7 }, parts);
    try testing.expectEqual(@as(u32, 2), ub.DecomposeChar(0x1E09, &parts)); // ḉ
    try testing.expectEqual([2]u32{ 0xE7, 0x301 }, parts);
    try testing.expectEqual(@as(u32, 1), ub.DecomposeChar(0x212A, &parts)); // the Kelvin sign
    try testing.expectEqual([2]u32{ 'K', 0 }, parts);
    try testing.expectEqual(@as(u32, 2), ub.DecomposeChar(0xD55C, &parts)); // 한: 하 and ᆫ
    try testing.expectEqual([2]u32{ 0xD558, 0x11AB }, parts);
    try testing.expectEqual(@as(u32, 2), ub.DecomposeChar(0xD558, &parts)); // 하: ᄒ and ᅡ
    try testing.expectEqual([2]u32{ 0x1112, 0x1161 }, parts);

    // Past the BMP, and Hangul's jamo, put together.
    try testing.expectEqual(@as(u32, 0x1109A), ub.ComposeChars(0x11099, 0x110BA));
    try testing.expectEqual(@as(u32, 0xD558), ub.ComposeChars(0x1112, 0x1161));
    try testing.expectEqual(@as(u32, 0xD55C), ub.ComposeChars(0xD558, 0x11AB));
    // Excluded.
    try testing.expectEqual(@as(u32, 0), ub.ComposeChars(0x0915, 0x093C));
    try tearDown(ub);
}

test "the tables of the scripts, the joining and the classes: sorted, from 0, each a change" {
    const tables = .{ @import("chars/_script_table.zig").starts, @import("chars/_joining_table.zig").starts, @import("chars/_bidi_table.zig").starts };
    inline for (tables) |starts| {
        try testing.expectEqual(@as(u32, 0), starts[0] >> 8);
        for (starts[1..], starts[0 .. starts.len - 1]) |entry, before| {
            try testing.expect(entry >> 8 > before >> 8);
            try testing.expect(@as(u8, @truncate(entry)) != @as(u8, @truncate(before)));
        }
    }
    const script_table = @import("chars/_script_table.zig");
    for (script_table.starts) |entry| try testing.expect(@as(u8, @truncate(entry)) < script_table.codes.len);
    try testing.expectEqualStrings("Zyyy", &script_table.codes[script_table.common]);
    try testing.expectEqualStrings("Zinh", &script_table.codes[script_table.inherited]);
    try testing.expectEqualStrings("Zzzz", &script_table.codes[script_table.unknown]);
    const brackets = @import("chars/_bidi_table.zig").brackets;
    for (brackets[1..], brackets[0 .. brackets.len - 1]) |pair, before| try testing.expect(pair >> 21 > before >> 21);
}

/// The scripts of every code point by Scripts.txt, their four letters
/// from PropertyValueAliases.txt; `Zzzz` where no line names one.
fn scriptsOfFiles(scripts_text: []const u8, aliases: []const u8) ![]u32 {
    const allocator = testing.allocator;
    const zzzz = std.mem.readInt(u32, "Zzzz", .big);
    const held = try allocator.alloc(u32, 0x110000);
    errdefer allocator.free(held);
    @memset(held, zzzz);
    var lines = std.mem.splitScalar(u8, scripts_text, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        var names = std.mem.splitScalar(u8, aliases, '\n');
        const letters: u32 = while (names.next()) |alias_line| {
            var fields = std.mem.splitScalar(u8, alias_line, ';');
            if (!std.mem.eql(u8, std.mem.trim(u8, fields.next().?, " "), "sc")) continue;
            const short = std.mem.trim(u8, fields.next() orelse continue, " ");
            const long = std.mem.trim(u8, fields.next() orelse continue, " \r");
            if (std.mem.eql(u8, long, line.fields[0])) break std.mem.readInt(u32, short[0..4], .big);
        } else return error.NoScriptName;
        @memset(held[line.first .. line.last + 1], letters);
    }
    return held;
}

test "a character's script, joining, class, brackets and parts: every code point against Unicode's files" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const scripts_text = try ucdFile("Scripts.txt") orelse return error.SkipZigTest;
    defer allocator.free(scripts_text);
    const aliases = try ucdFile("PropertyValueAliases.txt") orelse return error.SkipZigTest;
    defer allocator.free(aliases);
    const shaping = try ucdFile("ArabicShaping.txt") orelse return error.SkipZigTest;
    defer allocator.free(shaping);
    const derived = try ucdFile("DerivedBidiClass.txt") orelse return error.SkipZigTest;
    defer allocator.free(derived);
    const bracket_text = try ucdFile("BidiBrackets.txt") orelse return error.SkipZigTest;
    defer allocator.free(bracket_text);
    const data = try ucdFile("UnicodeData.txt") orelse return error.SkipZigTest;
    defer allocator.free(data);
    const exclusions = try ucdFile("CompositionExclusions.txt") orelse return error.SkipZigTest;
    defer allocator.free(exclusions);

    // Scripts, and a stretch of none read as its neighbours.
    const scripts = try scriptsOfFiles(scripts_text, aliases);
    defer allocator.free(scripts);
    const zzzz = unicode.SCRIPT_UNKNOWN;
    var at: usize = 0;
    while (at < 0x110000) {
        var end = at + 1;
        while (end < 0x110000 and scripts[end] == scripts[at]) end += 1;
        var neighbours = scripts[at];
        if (neighbours == zzzz) {
            const before = if (at > 0) scripts[at - 1] else zzzz;
            const after = if (end < 0x110000) scripts[end] else zzzz;
            neighbours = if (before == after and before != zzzz) before else unicode.SCRIPT_COMMON;
        }
        for (at..end) |code| {
            const char: u32 = @intCast(code);
            if (ub.CharScript(char, unicode.UNICODE_SCRIPT) != scripts[code] or ub.CharScript(char, unicode.UNICODE_SCRIPT_NEIGHBOURS) != neighbours) {
                std.debug.print("U+{X}: script\n", .{char});
                return error.ScriptDiffers;
            }
        }
        at = end;
    }

    // Joining: transparent where UnicodeData.txt has a mark or a format
    // character, none elsewhere, then ArabicShaping.txt's lines.
    const kinds = try allocator.alloc(u8, 0x110000);
    defer allocator.free(kinds);
    @memset(kinds, @intCast(unicode.UNICODE_JOIN_NONE));
    // And from UnicodeData.txt, the canonical parts and combining classes.
    const parts = try allocator.alloc([2]u32, 0x110000);
    defer allocator.free(parts);
    @memset(parts, .{ 0, 0 });
    const classes = try allocator.alloc(u8, 0x110000);
    defer allocator.free(classes);
    @memset(classes, 0);
    var first_of_range: ?u32 = null;
    var lines = std.mem.splitScalar(u8, data, '\n');
    while (lines.next()) |line| {
        var fields = std.mem.splitScalar(u8, line, ';');
        const code = std.fmt.parseInt(u32, fields.next().?, 16) catch continue;
        const name = fields.next().?;
        const general = fields.next().?;
        classes[code] = try std.fmt.parseInt(u8, fields.next().?, 10);
        _ = fields.next();
        const decomposition = fields.next().?;
        const passed = std.mem.eql(u8, general, "Mn") or std.mem.eql(u8, general, "Me") or std.mem.eql(u8, general, "Cf");
        const kind: u8 = @intCast(if (passed) unicode.UNICODE_JOIN_TRANSPARENT else unicode.UNICODE_JOIN_NONE);
        if (std.mem.endsWith(u8, name, ", First>")) {
            first_of_range = code;
            continue;
        }
        if (std.mem.endsWith(u8, name, ", Last>")) {
            @memset(kinds[first_of_range.? .. code + 1], kind);
            continue;
        }
        kinds[code] = kind;
        if (decomposition.len == 0 or decomposition[0] == '<') continue;
        var words = std.mem.tokenizeScalar(u8, decomposition, ' ');
        var count: usize = 0;
        while (words.next()) |word| : (count += 1) parts[code][count] = try std.fmt.parseInt(u32, word, 16);
    }
    lines = std.mem.splitScalar(u8, shaping, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw[0 .. std.mem.indexOfScalar(u8, raw, '#') orelse raw.len], " \t\r");
        if (line.len == 0) continue;
        var fields = std.mem.splitScalar(u8, line, ';');
        const code = try std.fmt.parseInt(u32, std.mem.trim(u8, fields.next().?, " "), 16);
        _ = fields.next();
        const letter = std.mem.trim(u8, fields.next().?, " ");
        const group = std.mem.trim(u8, fields.next() orelse "", " ");
        const kind: u32 = if (std.mem.eql(u8, group, "ALAPH"))
            unicode.UNICODE_JOIN_ALAPH
        else if (std.mem.eql(u8, group, "DALATH RISH"))
            unicode.UNICODE_JOIN_DALATH_RISH
        else switch (letter[0]) {
            'U' => unicode.UNICODE_JOIN_NONE,
            'R' => unicode.UNICODE_JOIN_RIGHT,
            'L' => unicode.UNICODE_JOIN_LEFT,
            'D' => unicode.UNICODE_JOIN_DUAL,
            'C' => unicode.UNICODE_JOIN_CAUSING,
            'T' => unicode.UNICODE_JOIN_TRANSPARENT,
            else => return error.JoiningType,
        };
        kinds[code] = @intCast(kind);
    }

    // The bidirectional classes: the defaults of the @missing lines,
    // then the lines.
    const bidi_names = [_][]const u8{ "L", "R", "AL", "EN", "ES", "ET", "AN", "CS", "NSM", "BN", "B", "S", "WS", "ON", "LRE", "LRO", "RLE", "RLO", "PDF", "LRI", "RLI", "FSI", "PDI" };
    const long_names = [_]struct { name: []const u8, class: u32 }{
        .{ .name = "Left_To_Right", .class = unicode.UNICODE_BIDI_L },
        .{ .name = "Right_To_Left", .class = unicode.UNICODE_BIDI_R },
        .{ .name = "Arabic_Letter", .class = unicode.UNICODE_BIDI_AL },
        .{ .name = "European_Terminator", .class = unicode.UNICODE_BIDI_ET },
        .{ .name = "Boundary_Neutral", .class = unicode.UNICODE_BIDI_BN },
    };
    const bidi = try allocator.alloc(u8, 0x110000);
    defer allocator.free(bidi);
    @memset(bidi, 0);
    const missing = "# @missing:";
    lines = std.mem.splitScalar(u8, derived, '\n');
    while (lines.next()) |raw| {
        if (!std.mem.startsWith(u8, raw, missing)) continue;
        const line = try ucdLine(raw[missing.len..]) orelse continue;
        const class = for (long_names) |entry| {
            if (std.mem.eql(u8, entry.name, line.fields[0])) break entry.class;
        } else return error.BidiDefault;
        @memset(bidi[line.first .. line.last + 1], @intCast(class));
    }
    lines = std.mem.splitScalar(u8, derived, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        const class = for (bidi_names, 0..) |name, number| {
            if (std.mem.eql(u8, name, line.fields[0])) break number;
        } else return error.BidiClass;
        @memset(bidi[line.first .. line.last + 1], @intCast(class));
    }

    // The brackets: each code point's kind and the other of its pair.
    const pairs = try allocator.alloc([2]u32, 0x110000);
    defer allocator.free(pairs);
    @memset(pairs, .{ unicode.UNICODE_BRACKET_NONE, 0 });
    lines = std.mem.splitScalar(u8, bracket_text, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        const other = try std.fmt.parseInt(u32, line.fields[0], 16);
        const kind = if (std.mem.eql(u8, line.fields[1], "o")) unicode.UNICODE_BRACKET_OPEN else unicode.UNICODE_BRACKET_CLOSE;
        pairs[line.first] = .{ kind, other };
    }

    // What two characters are put together as: each pair of a canonical
    // decomposition, unless excluded or of a character or a first part
    // with a combining class.
    var excluded = std.AutoHashMap(u32, void).init(allocator);
    defer excluded.deinit();
    lines = std.mem.splitScalar(u8, exclusions, '\n');
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        for (line.first..line.last + 1) |code| try excluded.put(@intCast(code), {});
    }
    var composed = std.AutoHashMap(u64, u32).init(allocator);
    defer composed.deinit();
    for (parts, 0..) |pair, code| {
        if (pair[1] == 0 or excluded.contains(@intCast(code)) or classes[code] != 0 or classes[pair[0]] != 0) continue;
        try composed.put(@as(u64, pair[0]) << 21 | pair[1], @intCast(code));
    }

    var into: [2]u32 = undefined;
    for (0..0x110000) |code| {
        const char: u32 = @intCast(code);
        try testing.expectEqual(@as(u32, kinds[code]), ub.CharJoining(char));
        try testing.expectEqual(@as(u32, bidi[code]), ub.CharBidi(char));
        var other: u32 = undefined;
        try testing.expectEqual(pairs[code][0], ub.BracketPair(char, &other));
        try testing.expectEqual(pairs[code][1], other);
        // Hangul's syllables are counted out, not listed.
        if (char >= 0xAC00 and char <= 0xD7A3) continue;
        const count: u32 = if (parts[code][0] == 0) 0 else if (parts[code][1] == 0) 1 else 2;
        try testing.expectEqual(count, ub.DecomposeChar(char, &into));
        if (count != 0) try testing.expectEqualSlices(u32, parts[code][0..count], into[0..count]);
        if (count == 2) {
            const expected = composed.get(@as(u64, parts[code][0]) << 21 | parts[code][1]) orelse 0;
            try testing.expectEqual(expected, ub.ComposeChars(parts[code][0], parts[code][1]));
        }
    }
    try tearDown(ub);
}

test "how a character stands in a column: letters turned, ideographs upright, brackets and small kana in the font's form, through the jump table" {
    const ub = try setUp();
    defer kexec.deinit();
    const Orientation = unicode.VerticalOrientation;
    try testing.expectEqual(Orientation.rotated, ub.CharOrientation('A'));
    try testing.expectEqual(Orientation.rotated, ub.CharOrientation(0x0628)); // Arabic beh
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0x00A9)); // ©
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0x65E5)); // 日
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0xAC00)); // 가
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0x1F600)); // an emoji
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0x20000)); // plane 2
    try testing.expectEqual(Orientation.upright, ub.CharOrientation(0xE000)); // private use
    try testing.expectEqual(Orientation.transformed_rotated, ub.CharOrientation(0x3008)); // 〈
    try testing.expectEqual(Orientation.transformed_rotated, ub.CharOrientation(0x30FC)); // ー
    try testing.expectEqual(Orientation.transformed_upright, ub.CharOrientation(0x3001)); // 、
    try testing.expectEqual(Orientation.transformed_upright, ub.CharOrientation(0x3041)); // ぁ
    try testing.expectEqual(Orientation.rotated, ub.CharOrientation(0x10FFFF));
    try testing.expectEqual(Orientation.rotated, ub.CharOrientation(0x110000));
    try tearDown(ub);
}

test "how a character stands in a column: every code point as Unicode's VerticalOrientation.txt has it" {
    const ub = try setUp();
    defer kexec.deinit();
    const allocator = testing.allocator;
    const listing = try ucdFile("VerticalOrientation.txt") orelse return error.SkipZigTest;
    defer allocator.free(listing);
    // R where no line names a value (its @missing line), then the lines.
    const expected = try allocator.alloc(unicode.VerticalOrientation, 0x110000);
    defer allocator.free(expected);
    @memset(expected, .rotated);
    var lines = std.mem.splitScalar(u8, listing, '\n');
    var ranges: usize = 0;
    while (lines.next()) |raw| {
        const line = try ucdLine(raw) orelse continue;
        const name = line.fields[0];
        const value: unicode.VerticalOrientation = if (std.mem.eql(u8, name, "R"))
            .rotated
        else if (std.mem.eql(u8, name, "U"))
            .upright
        else if (std.mem.eql(u8, name, "Tr"))
            .transformed_rotated
        else if (std.mem.eql(u8, name, "Tu"))
            .transformed_upright
        else
            return error.UnknownValue;
        @memset(expected[line.first .. @as(usize, line.last) + 1], value);
        ranges += 1;
    }
    try testing.expectEqual(@as(usize, 2499), ranges);
    for (expected, 0..) |value, code| {
        try testing.expectEqual(value, ub.CharOrientation(@intCast(code)));
    }
    try tearDown(ub);
}
