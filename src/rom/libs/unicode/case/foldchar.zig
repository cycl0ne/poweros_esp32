// SPDX-License-Identifier: MPL-2.0
//! FoldChar: a character's simple case folding.

const sdk = @import("sdk");
const tables = @import("unicode_tables");
const UnicodeBase = @import("../unicode_base.zig").UnicodeBase;

/// A character's simple case folding.
///
/// SYNOPSIS:
/// ```zig
/// fn FoldChar(ub: *UnicodeBase, char: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `char`: a code point; one past U+10FFFF is no character.
///
/// RESULT:
/// The character Unicode's simple case folding makes of `char`: `ä` for
/// `Ä`, `ß` for `ẞ`, `σ` for `Σ` and `ς`; `char` itself where it folds to
/// none.
///
/// BEHAVIOR:
/// One code point to one, the same whatever language is set - the C and
/// S lines of CaseFolding.txt. The case table is runs of code points that
/// move by the same amount, searched by halves; ASCII needs no search.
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
/// What names are compared by (`CompareFolded`). A character whose full
/// folding is more than one (`ß` to `ss`) keeps its simple one, so
/// `Straße` and `STRASSE` are two names.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CompareFolded`, `UpperChar`, `LowerChar`
///
/// EXAMPLES:
/// ```zig
/// if (ub.FoldChar(typed) == ub.FoldChar(shortcut)) return item;
/// ```
pub fn FoldChar(_: *UnicodeBase, char: u32) u32 {
    return tables.fold(char);
}
