// SPDX-License-Identifier: MIT
//! iswxdigit: whether a wide character is a hexadecimal digit.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is a hexadecimal digit.
///
/// SYNOPSIS:
/// ```zig
/// fn iswxdigit(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1476.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
/// that is no character.
///
/// BEHAVIOR:
/// `0` to `9`, `a` to `f` and `A` to `F` alone.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `iswctype`, `wctype`, `isxdigit`
pub fn iswxdigit(base: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    return @intFromBool(_class.is(base, character, .xdigit));
}
