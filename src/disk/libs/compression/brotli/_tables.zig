// SPDX-License-Identifier: MIT
//! The tables of Brotli (RFC 7932): the lengths behind the codes of
//! insertions, copies and block counts, the lookups that make a
//! literal's context of the two bytes before it, and the static
//! dictionary with the transforms a reference into it is made with.
//! Every table is the RFC's; the three lookups, the dictionary and the
//! transforms have the CRC-32s it gives (tests/compression.zig).
//!
//! The dictionary - 122,784 bytes of words in six languages, from RFC
//! 7932's Appendix A (scripts/fetch-brotli.sh) - is in the library on
//! the 64-bit machines only; elsewhere there is no Brotli.

/// Whether the library unpacks Brotli: where it has room for the
/// dictionary.
pub const has_dictionary = @sizeOf(usize) == 8;

pub const dictionary: []const u8 = if (has_dictionary) @embedFile("dictionary.bin") else &.{};

/// How many bits a word's number takes, for each length a word may have
/// (4 to 24): there are 2 to that many words of the length.
pub const ndbits = [25]u5{ 0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5 };

/// Where the words of each length start in the dictionary.
pub const word_offsets: [25]u32 = blk: {
    var at: [25]u32 = @splat(0);
    var sum: u32 = 0;
    for (4..25) |length| {
        at[length] = sum;
        sum += @as(u32, length) << ndbits[length];
    }
    if (sum != 122784) @compileError("the dictionary's words do not add up");
    break :blk at;
};

pub const Kind = union(enum) {
    identity,
    /// FermentFirst and FermentAll: a word's first character, or every
    /// one, upper case as the RFC makes it.
    upper_first,
    upper_all,
    omit_first: u8,
    omit_last: u8,
};

pub const Transform = struct {
    prefix: []const u8,
    kind: Kind,
    suffix: []const u8,
};

/// The 121 transforms, in the order of their numbers (Appendix B).
pub const transforms = [121]Transform{
    .{ .prefix = "", .kind = .identity, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " " },
    .{ .prefix = " ", .kind = .identity, .suffix = " " },
    .{ .prefix = "", .kind = .{ .omit_first = 1 }, .suffix = "" },
    .{ .prefix = "", .kind = .upper_first, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = " the " },
    .{ .prefix = " ", .kind = .identity, .suffix = "" },
    .{ .prefix = "s ", .kind = .identity, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = " of " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " and " },
    .{ .prefix = "", .kind = .{ .omit_first = 2 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 1 }, .suffix = "" },
    .{ .prefix = ", ", .kind = .identity, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = ", " },
    .{ .prefix = " ", .kind = .upper_first, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = " in " },
    .{ .prefix = "", .kind = .identity, .suffix = " to " },
    .{ .prefix = "e ", .kind = .identity, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = "\"" },
    .{ .prefix = "", .kind = .identity, .suffix = "." },
    .{ .prefix = "", .kind = .identity, .suffix = "\">" },
    .{ .prefix = "", .kind = .identity, .suffix = "\n" },
    .{ .prefix = "", .kind = .{ .omit_last = 3 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = "]" },
    .{ .prefix = "", .kind = .identity, .suffix = " for " },
    .{ .prefix = "", .kind = .{ .omit_first = 3 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 2 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " a " },
    .{ .prefix = "", .kind = .identity, .suffix = " that " },
    .{ .prefix = " ", .kind = .upper_first, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = ". " },
    .{ .prefix = ".", .kind = .identity, .suffix = "" },
    .{ .prefix = " ", .kind = .identity, .suffix = ", " },
    .{ .prefix = "", .kind = .{ .omit_first = 4 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " with " },
    .{ .prefix = "", .kind = .identity, .suffix = "'" },
    .{ .prefix = "", .kind = .identity, .suffix = " from " },
    .{ .prefix = "", .kind = .identity, .suffix = " by " },
    .{ .prefix = "", .kind = .{ .omit_first = 5 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_first = 6 }, .suffix = "" },
    .{ .prefix = " the ", .kind = .identity, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 4 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = ". The " },
    .{ .prefix = "", .kind = .upper_all, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " on " },
    .{ .prefix = "", .kind = .identity, .suffix = " as " },
    .{ .prefix = "", .kind = .identity, .suffix = " is " },
    .{ .prefix = "", .kind = .{ .omit_last = 7 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 1 }, .suffix = "ing " },
    .{ .prefix = "", .kind = .identity, .suffix = "\n\t" },
    .{ .prefix = "", .kind = .identity, .suffix = ":" },
    .{ .prefix = " ", .kind = .identity, .suffix = ". " },
    .{ .prefix = "", .kind = .identity, .suffix = "ed " },
    .{ .prefix = "", .kind = .{ .omit_first = 9 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_first = 7 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 6 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = "(" },
    .{ .prefix = "", .kind = .upper_first, .suffix = ", " },
    .{ .prefix = "", .kind = .{ .omit_last = 8 }, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = " at " },
    .{ .prefix = "", .kind = .identity, .suffix = "ly " },
    .{ .prefix = " the ", .kind = .identity, .suffix = " of " },
    .{ .prefix = "", .kind = .{ .omit_last = 5 }, .suffix = "" },
    .{ .prefix = "", .kind = .{ .omit_last = 9 }, .suffix = "" },
    .{ .prefix = " ", .kind = .upper_first, .suffix = ", " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "\"" },
    .{ .prefix = ".", .kind = .identity, .suffix = "(" },
    .{ .prefix = "", .kind = .upper_all, .suffix = " " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "\">" },
    .{ .prefix = "", .kind = .identity, .suffix = "=\"" },
    .{ .prefix = " ", .kind = .identity, .suffix = "." },
    .{ .prefix = ".com/", .kind = .identity, .suffix = "" },
    .{ .prefix = " the ", .kind = .identity, .suffix = " of the " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "'" },
    .{ .prefix = "", .kind = .identity, .suffix = ". This " },
    .{ .prefix = "", .kind = .identity, .suffix = "," },
    .{ .prefix = ".", .kind = .identity, .suffix = " " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "(" },
    .{ .prefix = "", .kind = .upper_first, .suffix = "." },
    .{ .prefix = "", .kind = .identity, .suffix = " not " },
    .{ .prefix = " ", .kind = .identity, .suffix = "=\"" },
    .{ .prefix = "", .kind = .identity, .suffix = "er " },
    .{ .prefix = " ", .kind = .upper_all, .suffix = " " },
    .{ .prefix = "", .kind = .identity, .suffix = "al " },
    .{ .prefix = " ", .kind = .upper_all, .suffix = "" },
    .{ .prefix = "", .kind = .identity, .suffix = "='" },
    .{ .prefix = "", .kind = .upper_all, .suffix = "\"" },
    .{ .prefix = "", .kind = .upper_first, .suffix = ". " },
    .{ .prefix = " ", .kind = .identity, .suffix = "(" },
    .{ .prefix = "", .kind = .identity, .suffix = "ful " },
    .{ .prefix = " ", .kind = .upper_first, .suffix = ". " },
    .{ .prefix = "", .kind = .identity, .suffix = "ive " },
    .{ .prefix = "", .kind = .identity, .suffix = "less " },
    .{ .prefix = "", .kind = .upper_all, .suffix = "'" },
    .{ .prefix = "", .kind = .identity, .suffix = "est " },
    .{ .prefix = " ", .kind = .upper_first, .suffix = "." },
    .{ .prefix = "", .kind = .upper_all, .suffix = "\">" },
    .{ .prefix = " ", .kind = .identity, .suffix = "='" },
    .{ .prefix = "", .kind = .upper_first, .suffix = "," },
    .{ .prefix = "", .kind = .identity, .suffix = "ize " },
    .{ .prefix = "", .kind = .upper_all, .suffix = "." },
    .{ .prefix = "\xc2\xa0", .kind = .identity, .suffix = "" },
    .{ .prefix = " ", .kind = .identity, .suffix = "," },
    .{ .prefix = "", .kind = .upper_first, .suffix = "=\"" },
    .{ .prefix = "", .kind = .upper_all, .suffix = "=\"" },
    .{ .prefix = "", .kind = .identity, .suffix = "ous " },
    .{ .prefix = "", .kind = .upper_all, .suffix = ", " },
    .{ .prefix = "", .kind = .upper_first, .suffix = "='" },
    .{ .prefix = " ", .kind = .upper_first, .suffix = "," },
    .{ .prefix = " ", .kind = .upper_all, .suffix = "=\"" },
    .{ .prefix = " ", .kind = .upper_all, .suffix = ", " },
    .{ .prefix = "", .kind = .upper_all, .suffix = "," },
    .{ .prefix = "", .kind = .upper_all, .suffix = "(" },
    .{ .prefix = "", .kind = .upper_all, .suffix = ". " },
    .{ .prefix = " ", .kind = .upper_all, .suffix = "." },
    .{ .prefix = "", .kind = .upper_all, .suffix = "='" },
    .{ .prefix = " ", .kind = .upper_all, .suffix = ". " },
    .{ .prefix = " ", .kind = .upper_first, .suffix = "=\"" },
    .{ .prefix = " ", .kind = .upper_all, .suffix = "='" },
    .{ .prefix = " ", .kind = .upper_first, .suffix = "='" },
};

/// The insertion lengths' codes: the first length and the extra bits.
pub const insert_base = [24]u32{ 0, 1, 2, 3, 4, 5, 6, 8, 10, 14, 18, 26, 34, 50, 66, 98, 130, 194, 322, 578, 1090, 2114, 6210, 22594 };
pub const insert_extra = [24]u5{ 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24 };
/// The copy lengths' codes.
pub const copy_base = [24]u32{ 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198, 326, 582, 1094, 2118 };
pub const copy_extra = [24]u5{ 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24 };
/// Where an insert-and-copy code's 64 lie among the two codes: the first
/// insertion code and the first copy code of each.
pub const insert_cell = [11]u8{ 0, 0, 0, 0, 8, 8, 0, 16, 8, 16, 16 };
pub const copy_cell = [11]u8{ 0, 8, 0, 8, 0, 8, 16, 0, 16, 8, 16 };
/// The block counts' codes.
pub const count_base = [26]u32{ 1, 5, 9, 13, 17, 25, 33, 41, 49, 65, 81, 97, 113, 145, 177, 209, 241, 305, 369, 497, 753, 1265, 2289, 4337, 8433, 16625 };
pub const count_extra = [26]u5{ 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 6, 6, 7, 8, 9, 10, 11, 12, 13, 24 };

/// The order the code lengths' code gives its lengths in.
pub const length_order = [18]u8{ 1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
/// The fixed code the code lengths' code's lengths are read with: for
/// four bits ahead, how many it takes and the length they say.
pub const length_bits = [16]u8{ 2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 2, 3, 2, 2, 2, 4 };
pub const length_value = [16]u8{ 0, 4, 3, 2, 0, 4, 3, 1, 0, 4, 3, 2, 0, 4, 3, 5 };

/// The context lookups of the UTF8 and Signed modes (Section 7.1).
pub const lut0 = [_]u8{
    0,  0,  0,  0,  0,  0,  0,  0,  0,  4,  4,  0,  0,  4,  0,  0,
    0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,
    8,  12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12,
    44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12,
    12, 48, 52, 52, 52, 48, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48,
    52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28, 12, 12,
    12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56,
    60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60, 24, 12, 28, 12, 0,
} ++ [_]u8{ 0, 1 } ** 32 ++ [_]u8{ 2, 3 } ** 32;

pub const lut1 = [_]u8{0} ** 32 ++ [_]u8{
    0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1,
    1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1,
    1, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 1, 1, 1, 1, 0,
} ++ [_]u8{0} ** 96 ++ [_]u8{2} ** 32;

pub const lut2 = [_]u8{0} ++ [_]u8{1} ** 15 ++ [_]u8{2} ** 48 ++ [_]u8{3} ** 64 ++
    [_]u8{4} ** 64 ++ [_]u8{5} ** 48 ++ [_]u8{6} ** 15 ++ [_]u8{7};

/// The most a dictionary word comes to through a transform.
pub const most_made = blk: {
    var most: usize = 0;
    for (transforms) |t| most = @max(most, t.prefix.len + 24 + t.suffix.len);
    break :blk most;
};

comptime {
    if (lut0.len != 256 or lut1.len != 256 or lut2.len != 256) @compileError("a context lookup is not 256 long");
}
