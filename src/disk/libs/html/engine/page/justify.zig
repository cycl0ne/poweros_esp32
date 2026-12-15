// SPDX-License-Identifier: MIT
//! Where a justified line widens (`text-align: justify`, CSS Text 3's
//! 7.3), as Chrome 159 widens it for `text-justify: auto` (Blink's
//! `JustificationContext`, since 1.67): after each space - a space, a
//! tab, a no-break space -, and before and after each CJK ideograph or
//! symbol (Blink's `IsCjkIdeographOrSymbol`: the Han ideographs, kana,
//! bopomofo, CJK punctuation and the fullwidth forms, the ideographic
//! space among them; not Hangul, whose words spaces part), but not
//! before one right after another opportunity, nor before the line's
//! first character. Anything else - a letter, an inline block - has
//! none, and a character no text shows (default ignorable) is passed
//! over. `line.zig` gives each the same share of the room, the last
//! what is left, and takes off the one after the line's last
//! character.

const std = @import("std");

/// The opportunities walked so far: whether the last was after the
/// character before, so that none goes before the next.
pub const Context = struct {
    /// At the start of a line nothing widens before its first
    /// character (Blink's `allows_leading_expansion` false).
    after: bool = true,

    /// The opportunities before and after `char`, the walk on past it.
    pub fn check(ctx: *Context, char: u32) Sides {
        if (ignorable(char)) return .{};
        if (isSpace(char)) {
            ctx.after = true;
            return .{ .after = true };
        }
        if (!isCjk(char)) {
            ctx.after = false;
            return .{};
        }
        const before = !ctx.after;
        ctx.after = true;
        return .{ .before = before, .after = true };
    }
};

pub const Sides = struct { before: bool = false, after: bool = false };

/// What an inline block counts as (Blink's U+FFFC): none, and none
/// before what follows it but a CJK character's.
pub const object: u32 = 0xFFFC;

/// What a text combined counts as (Blink's `kTextCombineItemMarker`,
/// U+3042): a CJK character.
pub const combined: u32 = 0x3042;

/// A space a justified line widens after (Blink's `TreatAsSpace`).
pub fn isSpace(char: u32) bool {
    return switch (char) {
        ' ', '\t', '\n', 0xA0 => true,
        else => false,
    };
}

/// A character no text shows, passed over (Unicode's
/// Default_Ignorable_Code_Point, the ranges Blink meets in text).
fn ignorable(char: u32) bool {
    return switch (char) {
        0xAD, 0x34F, 0x61C, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180B...0x180F, 0x200B...0x200F, 0x202A...0x202E, 0x2060...0x206F, 0x3164, 0xFE00...0xFE0F, 0xFEFF, 0xFFA0, 0xFFF0...0xFFF8, 0x1BCA0...0x1BCA3, 0x1D173...0x1D17A, 0xE0000...0xE0FFF => true,
        else => false,
    };
}

/// Blink's `IsCjkIdeographOrSymbol` (character_property_data.h): its
/// single characters, its ranges, the emoji shown as such, and the
/// pictographs of the emoji sequences joined or with a skin tone
/// (Blink's `SetExtPictFromEmojiSequences`) - each as Chrome 159
/// widens a justified line beside it, measured code point by code
/// point up to U+1FFFF. The ranges first: the ideographs are there.
pub fn isCjk(char: u32) bool {
    if (char < 0x2C7) return false;
    var k: usize = 0;
    while (k < ranges.len) : (k += 2) {
        if (char >= ranges[k] and char <= ranges[k + 1]) return true;
    }
    for (singles) |s| {
        if (s == char) return true;
    }
    return false;
}

const singles = [_]u32{
    0x2C7,   0x2CA,   0x2CB,   0x2D9,   0x2020,  0x2021,  0x2030,  0x203B,  0x203C,  0x2042,  0x2047,  0x2048,
    0x2049,  0x2051,  0x20DD,  0x20DE,  0x2100,  0x2103,  0x2105,  0x2109,  0x210A,  0x2113,  0x2116,  0x2121,
    0x212B,  0x213B,  0x2150,  0x2151,  0x2152,  0x217F,  0x2189,  0x2307,  0x2312,  0x23CE,  0x2423,  0x25A0,
    0x25A1,  0x25A2,  0x25AA,  0x25AB,  0x25B1,  0x25B2,  0x25B3,  0x25B6,  0x25B7,  0x25BC,  0x25BD,  0x25C0,
    0x25C1,  0x25C6,  0x25C7,  0x25C9,  0x25CB,  0x25CC,  0x25EF,  0x2605,  0x2606,  0x260E,  0x2616,  0x2617,
    0x26A0,  0x2713,  0x271A,  0x273F,  0x2740,  0x2756,  0x2763,  0x2B1A,  0xFE10,  0xFE11,  0xFE12,  0xFE19,
    0xFF1D,  0x1F100, 0x1F200, 0x1F237, 0x1F32C, 0x1F336, 0x1F37D, 0x1F43F, 0x1F54F, 0x1F93B, 0x1F946,
    // Emoji shown as such (Emoji_Presentation) below the planes' blocks.
    0x231A,  0x231B,  0x23F0,  0x23F3,  0x25FD,  0x25FE,  0x2614,  0x2615,  0x267F,  0x2693,  0x26A1,  0x26AA,
    0x26AB,  0x26BD,  0x26BE,  0x26C4,  0x26C5,  0x26CE,  0x26D4,  0x26EA,  0x26F2,  0x26F3,  0x26F5,  0x26FA,
    0x26FD,  0x2705,  0x270A,  0x270B,  0x2728,  0x274C,  0x274E,  0x2757,  0x27B0,  0x27BF,  0x2B1B,  0x2B1C,
    0x2B50,  0x2B55,
    // Pictographs of the emoji sequences joined (ZWJ) or with a skin
    // tone that are not shown as emoji alone, and emoji shown as such
    // the lists above leave out, as Chrome 159 has them.
    0x2194,  0x2195,  0x261D,  0x2620,  0x2640,  0x2642,  0x2695,  0x2696,  0x26A7,  0x26D3,  0x26F9,  0x2708,
    0x270C,  0x270D,  0x2744,  0x2764,  0x27A1,  0x1F004, 0x1F0CF, 0x1F18E, 0x1F32B, 0x1F3CB, 0x1F3CC, 0x1F3F3,
    0x1F3F4, 0x1F441, 0x1F574, 0x1F575, 0x1F590, 0x1F5E8, 0x1F6D8,
};

/// First and last of each range.
const ranges = [_]u32{
    // Ideographs: radicals, strokes, the unified ones and their
    // extensions, the compatibility ones.
    0x2E80,  0x2FDF,  0x31C0,  0x31EF,  0x3400,  0x4DBF,  0x4E00,  0x9FFF,  0xF900,  0xFAFF,  0x20000, 0x2FFFF,
    // Symbols.
    0x2156,  0x215A,  0x2160,  0x216B,  0x2170,  0x217B,  0x23BE,  0x23CC,  0x2460,  0x2492,  0x249C,  0x24FF,
    0x25CE,  0x25D3,  0x25E2,  0x25E6,  0x2600,  0x2603,  0x2660,  0x266F,  0x2672,  0x267D,  0x2776,  0x277F,
    // Ideographic description characters, CJK symbols and punctuation
    // but U+302E and U+302F, kana, bopomofo.
    0x2FF0,  0x302D,  0x3031,  0x312F,  0x3190,  0x31BF,
    // Enclosed CJK letters and months, CJK compatibility.
    0x3200,  0x33FF,  0x4DC0,  0x4DFF,  0xF860,  0xF862,
    // CJK compatibility forms, small form variants; halfwidth and
    // fullwidth forms.
    0xFE30,  0xFE6F,  0xFF00,  0xFF0C,  0xFF0E,  0xFF1A,  0xFF1F,  0xFFEF,
    // Ideographic symbols, Tangut, kana supplements, Nushu.
    0x16FE0, 0x16FFF, 0x17000, 0x187FF, 0x18800, 0x18AFF, 0x1B000, 0x1B0FF, 0x1B100, 0x1B12F, 0x1B170, 0x1B2FF,
    // Emoji.
    0x1F110, 0x1F129, 0x1F130, 0x1F149, 0x1F150, 0x1F169, 0x1F170, 0x1F189, 0x1F202, 0x1F219, 0x1F21B, 0x1F22E,
    0x1F230, 0x1F231, 0x1F23B, 0x1F24F, 0x1F252, 0x1F2FF, 0x1F321, 0x1F32A, 0x1F394, 0x1F39F, 0x1F3CD, 0x1F3CE,
    0x1F3D4, 0x1F3DF, 0x1F3F1, 0x1F3F2, 0x1F3F5, 0x1F3F7, 0x1F4FD, 0x1F4FE, 0x1F53E, 0x1F54A, 0x1F568, 0x1F573,
    0x1F576, 0x1F579, 0x1F57B, 0x1F58F, 0x1F591, 0x1F594, 0x1F597, 0x1F5A3, 0x1F5A5, 0x1F5E7, 0x1F5E9, 0x1F5FA,
    0x1F650, 0x1F67F, 0x1F6C6, 0x1F6CB, 0x1F6CD, 0x1F6CF, 0x1F6D3, 0x1F6D4, 0x1F6D9, 0x1F6DB, 0x1F6E0, 0x1F6EA,
    0x1F6ED, 0x1F6F3, 0x1F6FD, 0x1F6FF, 0x1F900, 0x1F90B, 0x1FAC9, 0x1FACC,
    // Emoji shown as such (Emoji_Presentation) in their blocks.
    0x23E9,  0x23EC,  0x2648,  0x2653,  0x2753,  0x2755,  0x2795,  0x2797,  0x1F1E6, 0x1F1FF, 0x1F300, 0x1F320,
    0x1F32D, 0x1F335, 0x1F337, 0x1F37C, 0x1F37E, 0x1F393, 0x1F3A0, 0x1F3CA, 0x1F3CF, 0x1F3D3, 0x1F3E0, 0x1F3F0,
    0x1F3F8, 0x1F43E, 0x1F440, 0x1F440, 0x1F442, 0x1F4FC, 0x1F4FF, 0x1F53D, 0x1F54B, 0x1F54E, 0x1F550, 0x1F567,
    0x1F57A, 0x1F57A, 0x1F595, 0x1F596, 0x1F5A4, 0x1F5A4, 0x1F5FB, 0x1F64F, 0x1F680, 0x1F6C5, 0x1F6CC, 0x1F6CC,
    0x1F6D0, 0x1F6D2, 0x1F6D5, 0x1F6D7, 0x1F6DC, 0x1F6DF, 0x1F6EB, 0x1F6EC, 0x1F6F4, 0x1F6FC, 0x1F7E0, 0x1F7EB,
    0x1F7F0, 0x1F7F0, 0x1F90C, 0x1F93A, 0x1F93C, 0x1F945, 0x1F947, 0x1F9FF, 0x1FA70, 0x1FA7C, 0x1FA80, 0x1FA8A,
    0x1FA8E, 0x1FAC6, 0x1FAC8, 0x1FADC, 0x1FADF, 0x1FAEA, 0x1FAEF, 0x1FAF8,
    // The squared letters and the enclosed ideographic supplement whole,
    // as Chrome 159 has them.
    0x1F191, 0x1F19A, 0x1F200, 0x1F2FF,
};

test "the opportunities of CJK text, of Latin text, and between them, as Blink's text-justify: auto has them" {
    var ctx = Context{};
    // The first character has none before it.
    try std.testing.expectEqual(Sides{ .after = true }, ctx.check(0x6F22));
    try std.testing.expectEqual(Sides{ .after = true }, ctx.check(0x5B57));
    // A letter after it none; a CJK character after the letter both.
    try std.testing.expectEqual(Sides{}, ctx.check('a'));
    try std.testing.expectEqual(Sides{ .before = true, .after = true }, ctx.check(0x5B57));
    try std.testing.expectEqual(Sides{ .after = true }, ctx.check(' '));
    try std.testing.expectEqual(Sides{ .after = true }, ctx.check(0xA0));
    // A soft hyphen is passed over; Hangul is no CJK character here.
    try std.testing.expectEqual(Sides{}, ctx.check(0xAD));
    try std.testing.expectEqual(Sides{}, ctx.check(0xD55C));
    try std.testing.expect(isCjk(0x3000) and isCjk(0x3001) and isCjk(0xFF01) and isCjk(0x30A2));
    try std.testing.expect(!isCjk(0x302E) and !isCjk(0xAC00) and !isCjk('A') and !isCjk(object));
}
