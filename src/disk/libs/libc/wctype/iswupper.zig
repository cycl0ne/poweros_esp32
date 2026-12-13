// SPDX-License-Identifier: MIT
//! iswupper: whether a wide character is a capital letter.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is a capital letter.
///
/// SYNOPSIS:
/// ```zig
/// fn iswupper(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1472.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
/// that is no character.
///
/// BEHAVIOR:
/// `A` to `Z`; above ASCII, Unicode's capitals and its title-case letters
/// (Lu, Lt). A character above ASCII is asked of unicode.library.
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
/// `iswctype`, `wctype`, `isupper`
pub fn iswupper(base: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    return @intFromBool(_class.is(base, character, .upper));
}
