// SPDX-License-Identifier: MPL-2.0
//! FullCase: a character's full upper, lower or title case, or its full
//! case folding.

const sdk = @import("sdk");
const unicode = sdk.unicode;
const tables = @import("unicode_tables");
const unicode_base = @import("../unicode_base.zig");
const UnicodeBase = unicode_base.UnicodeBase;
const sets = @import("../sets/_sets.zig");

/// A character's full upper, lower or title case, or its full case
/// folding.
///
/// SYNOPSIS:
/// ```zig
/// fn FullCase(ub: *UnicodeBase, char: u32, how: u32, into: *[3]u32) u32
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
/// - `how`: `UNICODE_UPPER`, `UNICODE_LOWER`, `UNICODE_LOWER_FINAL` (a
///   capital sigma that ends a word, as `IsFinalSigma` says),
///   `UNICODE_TITLE` or `UNICODE_FOLD`.
/// - `into`: where the characters go.
///
/// RESULT:
/// How many characters were written to `into`, one to three: `SS` for
/// `ß` in capitals, `FFI` for `ﬃ`, `Ss` for `ß` in title case, `i` with a
/// dot above for `İ` in small letters, `ς` for `Σ` with
/// `UNICODE_LOWER_FINAL`, `ss` for `ß` and `ẞ` folded. A `how` that is
/// none of the five writes `char` itself, one character.
///
/// BEHAVIOR:
/// SpecialCasing.txt's mappings that hold in every language first, the
/// simple case where a character has none of them. The folding is
/// CaseFolding.txt's full one (its C and F lines): what two texts are
/// compared by when `STRASSE` and `Straße` are to be one.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and writes `into` only.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// The rules of one language - Turkish's dotted and dotless i,
/// Lithuanian's dots - are not kept. `UNICODE_FOLD` is there since 1.3.
/// On the ESP32s, whose ROM has no full case, it is the simple one, one
/// character - and the final sigma still `ς`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `UpperChar`, `LowerChar`, `TitleChar`, `FoldChar`, `IsFinalSigma`
///
/// EXAMPLES:
/// ```zig
/// var written: [3]u32 = undefined;
/// const count = ub.FullCase(char, sdk.unicode.UNICODE_UPPER, &written);
/// ```
pub fn FullCase(_: *UnicodeBase, char: u32, how: u32, into: *[3]u32) u32 {
    if (!unicode_base.layout_tables) {
        into[0] = switch (how) {
            unicode.UNICODE_UPPER => tables.upper(char),
            unicode.UNICODE_LOWER => tables.lower(char),
            unicode.UNICODE_LOWER_FINAL => if (char == 0x3A3) 0x3C2 else tables.lower(char),
            unicode.UNICODE_TITLE => tables.title(char),
            unicode.UNICODE_FOLD => tables.fold(char),
            else => char,
        };
        return 1;
    }
    if (how == unicode.UNICODE_FOLD) {
        if (sets.fullFold(char)) |full| {
            for (into[0..full.length], full.to[0..full.length]) |*to, from| to.* = from;
            return full.length;
        }
        into[0] = tables.fold(char);
        return 1;
    }
    const written = switch (how) {
        unicode.UNICODE_UPPER => tables.upperFull(char, into),
        unicode.UNICODE_LOWER => tables.lowerFull(char, false, into),
        unicode.UNICODE_LOWER_FINAL => tables.lowerFull(char, true, into),
        unicode.UNICODE_TITLE => tables.titleFull(char, into),
        else => blk: {
            into[0] = char;
            break :blk into[0..1];
        },
    };
    return @intCast(written.len);
}
