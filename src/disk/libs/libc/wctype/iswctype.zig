// SPDX-License-Identifier: MIT
//! iswctype: whether a wide character is in a class wctype answered.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is in a class `wctype` answered.
///
/// SYNOPSIS:
/// ```zig
/// fn iswctype(base: *LibCBase, character: libc.wint_t, class: libc.wctype_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1492.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
/// - `class`: what `wctype` answered.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not; 0 for a class of 0 and for any
/// number `wctype` does not answer.
///
/// BEHAVIOR:
/// `iswctype(c, wctype("alpha"))` is `iswalpha(c)`, and so for each of
/// the twelve.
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
/// `wctype`, `towctrans`
pub fn iswctype(base: *LibCBase, character: libc.wint_t, class: libc.wctype_t) callconv(.c) c_int {
    if (class == 0 or class >= _class.names.len) return 0;
    return @intFromBool(_class.is(base, character, @enumFromInt(class)));
}
