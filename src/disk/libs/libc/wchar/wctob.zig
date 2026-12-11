// SPDX-License-Identifier: MIT
//! wctob: the single byte a wide character is as a multibyte one, for a
//! character of ASCII; EOF for any other.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Makes a wide character a single byte, when it is one.
///
/// SYNOPSIS:
/// ```zig
/// fn wctob(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1272.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// The byte, for U+0000 to U+007F. `EOF` for every other character, which
/// takes two bytes or more, and for `WEOF`.
///
/// BEHAVIOR:
/// A character of ASCII is one byte of UTF-8, with its own value.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `btowc`, `wcrtomb`
pub fn wctob(_: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    if (character > 0x7F) return libc.EOF;
    return @intCast(character);
}
