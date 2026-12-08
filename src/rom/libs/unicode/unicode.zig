// SPDX-License-Identifier: MPL-2.0
//! unicode.library: what each character is by Unicode's tables - its
//! case, its class, the cells it takes, how it stands to the emoji, the
//! letter under its marks, its mirror, what two characters compose to -
//! and of a text, where its clusters, lines and words break and how two
//! texts compare once folded.
//!
//! The calls answer from constant tables, Unicode 18.0.0, which
//! tools/foldgen writes; they keep no state, so any task, and an
//! interrupt, may call them at once. Each call is a file of its own in
//! the folder of its area - `case/`, `chars/`, `clusters/`, `compare/`,
//! `breaks/`. The jump table is unicode_lvo.zig, the ROM tag and init
//! unicode_init.zig, the base unicode_base.zig. This file holds the
//! names the rest of the kernel reaches the library by, and the tests of
//! the calls.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const unicode = sdk.unicode;

/// unicode.library's base (unicode_base.zig).
const unicode_base = @import("unicode_base.zig");
/// unicode.library's ROM tag and init routine (unicode_init.zig).
const unicode_init = @import("unicode_init.zig");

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
    _ = @import("unicode_lvo.zig");
}

/// The library made from its ROM tag and opened as a program opens it.
fn setUp() !*sdk.interface.unicode.UnicodeBase {
    try kexec.setUp();
    _ = kexec.InitResident(kexec.SysBase, &unicode_library_tag, null) orelse return error.NoLibrary;
    const opened = kexec.SysBase.iface().OpenLibrary(unicode.UNICODENAME, 1) orelse return error.NoBase;
    return @ptrCast(opened);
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

    var words: unicode.WordBreaker = .{ .text = "Don't stop." };
    var at: usize = undefined;
    count = 0;
    while (ub.NextWordBreak(&words, &at)) : (count += 1) found[count] = at;
    try testing.expectEqualSlices(usize, &.{ 5, 6, 10, 11 }, found[0..count]);
    try tearDown(ub);
}
