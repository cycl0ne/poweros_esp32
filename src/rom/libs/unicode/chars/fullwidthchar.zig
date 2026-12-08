// SPDX-License-Identifier: MPL-2.0
//! FullWidthChar: a character's full-width form.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// A character's full-width form.
///
/// SYNOPSIS:
/// ```zig
/// fn FullWidthChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its full-width form - `Ａ` for `A`, U+3000 for the space, `￥` for `¥`,
/// `カ` for the half-width `ｶ` -, or `char` itself where it has none.
///
/// BEHAVIOR:
/// The character whose `<wide>` decomposition `char` is, or `char`'s own
/// `<narrow>` one, as CSS's `text-transform: full-width` asks.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it reads constant tables and nothing else.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CharWidth`
///
/// EXAMPLES:
/// ```zig
/// out[at] = ub.FullWidthChar(char);
/// ```
pub fn FullWidthChar(_: *UnicodeBase, char: u32) u32 {
    return tables.fullWidth(char);
}
