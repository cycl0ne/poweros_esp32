// SPDX-License-Identifier: MPL-2.0
//! LowerChar: a character's simple lower case.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// A character's simple lower case.
///
/// SYNOPSIS:
/// ```zig
/// fn LowerChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// Its lower case, one character - `ä` for `Ä`, `i` for `İ`, `σ` for
/// `Σ`; `char` itself where it has none.
///
/// BEHAVIOR:
/// UnicodeData.txt's simple lower case mapping, from the same runs as
/// `FoldChar`.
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
/// A capital sigma is always `σ` here; the one that ends a word is
/// `FullCase`'s `UNICODE_LOWER_FINAL`.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FullCase`, `UpperChar`, `FoldChar`
///
/// EXAMPLES:
/// ```zig
/// const small = ub.LowerChar(letter);
/// ```
pub fn LowerChar(_: *UnicodeBase, char: u32) u32 {
    return tables.lower(char);
}
