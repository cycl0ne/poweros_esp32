// SPDX-License-Identifier: MIT
//! iswalpha: whether a wide character is a letter.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is a letter.
///
/// SYNOPSIS:
/// ```zig
/// fn iswalpha(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1436.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
/// that is no character.
///
/// BEHAVIOR:
/// ASCII's letters; above ASCII, every letter Unicode has (the categories
/// Lu, Ll, Lt, Lm, Lo) and the decimal digits of other scripts (Nd),
/// which are parts of words and which `iswdigit` must not be. A character
/// above ASCII is asked of unicode.library.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe for a character of ASCII; any other opens
///   unicode.library when it is the opener's first, which no interrupt
///   may.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `iswctype`, `wctype`, `isalpha`
pub fn iswalpha(base: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    return @intFromBool(_class.is(base, character, .alpha));
}
