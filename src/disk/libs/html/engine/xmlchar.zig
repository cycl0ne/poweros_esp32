// SPDX-License-Identifier: MIT
//! XML 1.0's character classes (Fifth Edition, §2.2 and §2.3): the
//! characters a document may hold, the white space between its parts,
//! and those its names are made of.

/// `Char`: a character an XML document may hold.
pub fn isChar(cp: u21) bool {
    return switch (cp) {
        0x9, 0xA, 0xD => true,
        0x20...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF => true,
        else => false,
    };
}

/// `S`: the white space between a document's parts.
pub fn isSpace(c: u21) bool {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r';
}

/// `NameStartChar`: a character a name may begin with.
pub fn isNameStart(cp: u21) bool {
    return switch (cp) {
        ':', 'A'...'Z', '_', 'a'...'z' => true,
        0xC0...0xD6, 0xD8...0xF6, 0xF8...0x2FF, 0x370...0x37D, 0x37F...0x1FFF => true,
        0x200C...0x200D, 0x2070...0x218F, 0x2C00...0x2FEF, 0x3001...0xD7FF => true,
        0xF900...0xFDCF, 0xFDF0...0xFFFD, 0x10000...0xEFFFF => true,
        else => false,
    };
}

/// `NameChar`: a character a name may hold after its first.
pub fn isNameChar(cp: u21) bool {
    return isNameStart(cp) or switch (cp) {
        '-', '.', '0'...'9', 0xB7, 0x300...0x36F, 0x203F...0x2040 => true,
        else => false,
    };
}

/// The code point that begins `s[i..]`, and its length in bytes; an
/// invalid sequence reads as one byte that is no character.
pub fn decodeAt(s: []const u8, i: usize) struct { cp: u21, len: usize } {
    const std = @import("std");
    const n = std.unicode.utf8ByteSequenceLength(s[i]) catch return .{ .cp = 0xFFFF, .len = 1 };
    if (i + n > s.len) return .{ .cp = 0xFFFF, .len = 1 };
    const cp = std.unicode.utf8Decode(s[i..][0..n]) catch return .{ .cp = 0xFFFF, .len = 1 };
    return .{ .cp = cp, .len = n };
}

test "names and characters" {
    const testing = @import("std").testing;
    try testing.expect(isNameStart('x') and isNameStart(':') and isNameStart(0xE9));
    try testing.expect(!isNameStart('-') and !isNameStart('1') and !isNameStart(0xD7));
    try testing.expect(isNameChar('-') and isNameChar('7') and isNameChar(0xB7));
    try testing.expect(isChar(0x9) and !isChar(0x1) and !isChar(0xFFFE) and isChar(0x10FFFF));
    try testing.expect(isSpace('\r') and !isSpace(0x0C));
}
