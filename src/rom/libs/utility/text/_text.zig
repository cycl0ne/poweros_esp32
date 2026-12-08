// SPDX-License-Identifier: MPL-2.0
//! The tests of the SDK's `utf8`, which every part of the system reads
//! text with, run with the text calls.

const std = @import("std");
const utf8 = @import("sdk").utility.utf8;

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

const Step = utf8.Step;
const decode = utf8.decode;

test "decode: characters of every length, and what is no UTF-8" {
    try testing.expectEqual(Step{ .kind = .char, .char = 'A', .length = 1 }, decode("A"));
    try testing.expectEqual(Step{ .kind = .char, .char = 0xE4, .length = 2 }, decode("\xC3\xA4"));
    try testing.expectEqual(Step{ .kind = .char, .char = 0x20AC, .length = 3 }, decode("\xE2\x82\xAC"));
    try testing.expectEqual(Step{ .kind = .char, .char = 0x1F600, .length = 4 }, decode("\xF0\x9F\x98\x80"));
    try testing.expectEqual(Step{ .kind = .char, .char = 0x10FFFF, .length = 4 }, decode("\xF4\x8F\xBF\xBF"));
    // Cut short: right so far.
    try testing.expectEqual(Step.Kind.short, decode("\xE2\x82").kind);
    try testing.expectEqual(@as(usize, 2), decode("\xE2\x82").length);
    try testing.expectEqual(Step.Kind.short, decode("\xF0").kind);
    // Broken: a stray continuation, an overlong form, a surrogate, past
    // U+10FFFF, a lead whose next byte is no continuation.
    for ([_][]const u8{ "\x80", "\xBF", "\xC0\x80", "\xC1\xBF", "\xE0\x80\x80", "\xED\xA0\x80", "\xF0\x80\x80\x80", "\xF4\x90\x80\x80", "\xF5\x80", "\xFF", "\xC3A", "\xE2\x82A" }) |bytes| {
        const step = decode(bytes);
        try testing.expectEqual(Step.Kind.broken, step.kind);
        try testing.expectEqual(@as(usize, 1), step.length);
    }
}

test "utf8.read: a byte that is no UTF-8 reads as U+FFFD" {
    try testing.expectEqual(utf8.Read{ .char = 0x20AC, .length = 3 }, utf8.read("\xE2\x82\xACx"));
    // A byte alone, a Latin-1 letter among them.
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.read("\xFCll"));
    // A broken sequence is one, and the byte that broke it is read again.
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 2, .broken = true }, utf8.read("\xE2\x82x"));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.read("\x80\x80"));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 3, .broken = true }, utf8.read("\xE0\x80\x80"));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.read("\xC3\x1B["));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.read("\xFF"));
    // The end of a string cuts a character short.
    try testing.expectEqual(@as(usize, 1), utf8.readZ("\xC3").length);
    try testing.expectEqual(@as(u32, 0xE4), utf8.readZ("\xC3\xA4").char);
}

test "utf8.encode and utf8.valid" {
    var bytes: [4]u8 = undefined;
    for ([_]u32{ 'A', 0xE4, 0x20AC, 0x1F600, 0x10FFFF }) |char| {
        const length = utf8.encode(char, &bytes);
        try testing.expectEqual(utf8.lengthOf(char), length);
        try testing.expect(utf8.valid(bytes[0..length]));
        try testing.expectEqual(utf8.Read{ .char = char, .length = length }, utf8.read(bytes[0..length]));
    }
    // A surrogate and past U+10FFFF are written as U+FFFD.
    try testing.expectEqualSlices(u8, "\xEF\xBF\xBD", bytes[0..utf8.encode(0xD800, &bytes)]);
    try testing.expectEqualSlices(u8, "\xEF\xBF\xBD", bytes[0..utf8.encode(0x110000, &bytes)]);
    try testing.expect(utf8.valid("Caf\xC3\xA9 \xE6\x97\xA5\xE6\x9C\xAC \xF0\x90\x90\x80"));
    try testing.expect(!utf8.valid("a\x80b"));
    try testing.expect(!utf8.valid("\xE2\x82"));
}

test "utf8.cut: never inside a character, anywhere in what is no UTF-8" {
    const text = "a\xC3\xA4\xE2\x82\xAC\xF0\x9F\x98\x80"; // a ä € and an emoji
    const kept = [_]usize{ 0, 1, 1, 3, 3, 3, 6, 6, 6, 6, 10, 10 };
    for (kept, 0..) |want, limit| try testing.expectEqual(want, utf8.cut(text, limit));
    try testing.expectEqual(@as(usize, 1), utf8.cut("a\xB0b", 1)); // a stray continuation
    try testing.expectEqual(@as(usize, 1), utf8.cut("\xFC\xA4x", 1)); // a byte that starts nothing
    try testing.expectEqual(@as(usize, 1), utf8.cut("a\xE2\x82", 2)); // right so far
    try testing.expectEqual(@as(usize, 1), utf8.cut("\xE2\x82x", 1)); // broken off
    try testing.expectEqual(@as(usize, 0), utf8.cut("", 0));
}

test "utf8.copyCut, fromLatin1, fromForeign: whole characters as fit" {
    var into: [6]u8 = undefined;
    try testing.expectEqualStrings("Grüß", into[0..utf8.copyCut("Grüße", &into)]);
    try testing.expectEqualStrings("Grü", into[0..utf8.copyCut("Grüße", into[0..5])]);
    try testing.expectEqualStrings("Gr\xC3\xBCn", into[0..utf8.fromLatin1("Gr\xFCn", &into)]);
    try testing.expectEqual(@as(usize, 1), utf8.fromLatin1("a\xFC", into[0..2]));
    try testing.expectEqualStrings("€ab", into[0..utf8.fromForeign("€ab", &into)]);
    try testing.expectEqualStrings("\xC3\xA2\xC2\x82", into[0..utf8.fromForeign("\xE2\x82", &into)]);
}

test "utf8.cp1252, fromCp1252, cp1252Length: Windows' Western code page as UTF-8" {
    try testing.expectEqual(@as(u32, 0x20AC), utf8.cp1252(0x80));
    try testing.expectEqual(@as(u32, 0x201C), utf8.cp1252(0x93));
    try testing.expectEqual(@as(u32, 0x81), utf8.cp1252(0x81));
    try testing.expectEqual(@as(u32, 0xFC), utf8.cp1252(0xFC));
    try testing.expectEqual(@as(u32, 'a'), utf8.cp1252('a'));
    const given = "\x93Gr\xFCn\x94 \x80";
    var into: [16]u8 = undefined;
    try testing.expectEqual(@as(usize, 15), utf8.cp1252Length(given));
    try testing.expectEqualStrings("“Grün” €", into[0..utf8.fromCp1252(given, &into)]);
    // Only whole characters: the euro sign's three bytes do not fit.
    try testing.expectEqualStrings("“Grün” ", into[0..utf8.fromCp1252(given, into[0..13])]);
}

test "utf8.readLast: walking back reads what walking forward reads" {
    try testing.expectEqual(utf8.Read{ .char = 0xE4, .length = 2 }, utf8.readLast("a\xC3\xA4"));
    try testing.expectEqual(utf8.Read{ .char = 0x1F600, .length = 4 }, utf8.readLast("x\xF0\x9F\x98\x80"));
    try testing.expectEqual(utf8.Read{ .char = 'x', .length = 1 }, utf8.readLast("\xE2\x82x"));
    // Bytes that are no character end with U+FFFD, as the walk forward
    // reads them: the sequence broken off, or the last byte alone.
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 2, .broken = true }, utf8.readLast("\xE2\x82"));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.readLast("\xC3\xA4\xA4"));
    try testing.expectEqual(utf8.Read{ .char = 0xFFFD, .length = 1, .broken = true }, utf8.readLast("M\xFC"));
    // Forward and back, the same characters.
    const text = "a\xC3\xA4\xE2\x82x\xFC\xF0\x9F\x98\x80\x80";
    var forward: [16]u32 = undefined;
    var count: usize = 0;
    var at: usize = 0;
    while (at < text.len) : (count += 1) forward[count] = utf8.next(text, &at);
    var end: usize = text.len;
    while (end > 0) {
        const found = utf8.readLast(text[0..end]);
        count -= 1;
        try testing.expectEqual(forward[count], found.char);
        end -= found.length;
    }
    try testing.expectEqual(@as(usize, 0), count);
}
