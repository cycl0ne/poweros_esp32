// SPDX-License-Identifier: MIT
//! The pattern read as text: the escapes that stand for one character
//! (`\n`, `\x41`, `A`, `\u{1F600}`, the old octal ones), decimal
//! numbers, and the UTF-8 the pattern is written in. The pattern is
//! read from a copy that ends in a NUL past its last byte, so a look at
//! the next byte never needs its length; a NUL inside it is told from
//! that end by its place.

/// How `\u` is read.
pub const Utf16 = enum {
    /// Neither `\u{...}` nor pairs.
    none,
    /// `\u{...}` too, a pair of surrogates two characters.
    braces,
    /// `\u{...}` too, and a pair of escaped surrogates one character.
    pairs,
};

/// Why an escape is not one.
pub const Escape = union(enum) {
    char: u32,
    /// Malformed: `\x` without two hexadecimal digits, and the like.
    malformed,
    /// No escape of a character: `\d`, `\k`, `\q` and the rest.
    other,
};

/// The value of a hexadecimal digit, or null.
pub fn hexValue(byte: u8) ?u32 {
    return switch (byte) {
        '0'...'9' => byte - '0',
        'a'...'f' => byte - 'a' + 10,
        'A'...'F' => byte - 'A' + 10,
        else => null,
    };
}

pub fn isDigit(byte: u8) bool {
    return byte >= '0' and byte <= '9';
}

pub fn isHighSurrogate(char: u32) bool {
    return char >> 10 == 0xD800 >> 10;
}

pub fn isLowSurrogate(char: u32) bool {
    return char >> 10 == 0xDC00 >> 10;
}

pub fn fromSurrogates(high: u32, low: u32) u32 {
    return 0x10000 + ((high & 0x3FF) << 10) + (low & 0x3FF);
}

/// A decimal number at `at`, which goes past it; past 2^31 - 1 it is
/// that, with `saturate`, and null without.
pub fn readDigits(text: [*:0]const u8, at: *usize, saturate: bool) ?u32 {
    const limit: u64 = 0x7FFF_FFFF;
    var value: u64 = 0;
    var place = at.*;
    while (isDigit(text[place])) : (place += 1) {
        value = value * 10 + (text[place] - '0');
        if (value >= limit) {
            if (!saturate) return null;
            value = limit;
        }
    }
    at.* = place;
    return @intCast(value);
}

/// The escape whose letter is at `at` - the byte after the backslash -,
/// `at` moved past it when it is one.
pub fn readEscape(text: [*:0]const u8, at: *usize, utf16: Utf16) Escape {
    var place = at.*;
    const letter = text[place];
    place += 1;
    const char: u32 = switch (letter) {
        'b' => 0x08,
        'f' => 0x0C,
        'n' => '\n',
        'r' => '\r',
        't' => '\t',
        'v' => 0x0B,
        'x' => blk: {
            const high = hexValue(text[place]) orelse return .malformed;
            const low = hexValue(text[place + 1]) orelse return .malformed;
            place += 2;
            break :blk high << 4 | low;
        },
        'u' => blk: {
            if (text[place] == '{' and utf16 != .none) {
                place += 1;
                var value: u32 = 0;
                while (true) {
                    const digit = hexValue(text[place]) orelse return .malformed;
                    place += 1;
                    value = value << 4 | digit;
                    if (value > 0x10FFFF) return .malformed;
                    if (text[place] == '}') break;
                }
                place += 1;
                break :blk value;
            }
            var value: u32 = 0;
            for (0..4) |_| {
                const digit = hexValue(text[place]) orelse return .malformed;
                place += 1;
                value = value << 4 | digit;
            }
            if (isHighSurrogate(value) and utf16 == .pairs and text[place] == '\\' and text[place + 1] == 'u') {
                var low: u32 = 0;
                var digits: usize = 0;
                while (digits < 4) : (digits += 1) {
                    const digit = hexValue(text[place + 2 + digits]) orelse break;
                    low = low << 4 | digit;
                }
                if (digits == 4 and isLowSurrogate(low)) {
                    place += 6;
                    value = fromSurrogates(value, low);
                }
            }
            break :blk value;
        },
        '0'...'7' => blk: {
            var value: u32 = letter - '0';
            if (utf16 == .pairs) {
                // Only `\0`, and not before a digit.
                if (value != 0 or isDigit(text[place])) return .malformed;
                break :blk value;
            }
            // The old octal escapes: up to three digits, below 256.
            if (text[place] < '0' or text[place] > '7') break :blk value;
            value = value << 3 | (text[place] - '0');
            place += 1;
            if (value >= 32) break :blk value;
            if (text[place] < '0' or text[place] > '7') break :blk value;
            value = value << 3 | (text[place] - '0');
            place += 1;
            break :blk value;
        },
        else => return .other,
    };
    at.* = place;
    return .{ .char = char };
}

/// The character of the UTF-8 sequence at `at`, of a pattern `end` bytes
/// long, which goes past it. A byte that starts no whole sequence is one
/// character, U+DC00 plus its value - U+DC80 to U+DCFF -, as in the text.
pub fn readUtf8(text: [*]const u8, at: *usize, end: usize) u32 {
    const lead = text[at.*];
    if (lead < 0x80) {
        at.* += 1;
        return lead;
    }
    const len: usize, const first: u32, const lowest: u32 = switch (lead) {
        0xC2...0xDF => .{ 2, lead & 0x1F, 0x80 },
        0xE0...0xEF => .{ 3, lead & 0x0F, 0x800 },
        0xF0...0xF4 => .{ 4, lead & 0x07, 0x10000 },
        else => .{ 0, 0, 0 },
    };
    if (len == 0 or at.* + len > end) return stray(at, lead);
    var char = first;
    for (1..len) |offset| {
        const byte = text[at.* + offset];
        if (byte & 0xC0 != 0x80) return stray(at, lead);
        char = char << 6 | (byte & 0x3F);
    }
    if (char < lowest or char > 0x10FFFF or (char >= 0xD800 and char <= 0xDFFF)) return stray(at, lead);
    at.* += len;
    return char;
}

fn stray(at: *usize, byte: u8) u32 {
    at.* += 1;
    return 0xDC00 + @as(u32, byte);
}

/// `char` in UTF-8 into `into`, which has room for 4; how many bytes.
pub fn writeUtf8(into: [*]u8, char: u32) usize {
    if (char < 0x80) {
        into[0] = @intCast(char);
        return 1;
    }
    if (char < 0x800) {
        into[0] = @intCast(0xC0 | char >> 6);
        into[1] = @intCast(0x80 | (char & 0x3F));
        return 2;
    }
    if (char < 0x10000) {
        into[0] = @intCast(0xE0 | char >> 12);
        into[1] = @intCast(0x80 | (char >> 6 & 0x3F));
        into[2] = @intCast(0x80 | (char & 0x3F));
        return 3;
    }
    into[0] = @intCast(0xF0 | char >> 18);
    into[1] = @intCast(0x80 | (char >> 12 & 0x3F));
    into[2] = @intCast(0x80 | (char >> 6 & 0x3F));
    into[3] = @intCast(0x80 | (char & 0x3F));
    return 4;
}
