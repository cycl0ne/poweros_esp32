// SPDX-License-Identifier: MIT
//! iswpunct: whether a wide character is punctuation or a symbol.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is punctuation or a symbol.
///
/// SYNOPSIS:
/// ```zig
/// fn iswpunct(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1464.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
/// that is no character.
///
/// BEHAVIOR:
/// What `iswgraph` has and `iswalnum` has not: ASCII's punctuation, and
/// above ASCII the punctuation, symbols, marks and numbers that are no
/// decimal digits. A character above ASCII is asked of unicode.library.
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
/// `iswctype`, `wctype`, `ispunct`
pub fn iswpunct(base: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    return @intFromBool(_class.is(base, character, .punct));
}
