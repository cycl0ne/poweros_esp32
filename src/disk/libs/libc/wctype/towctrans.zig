// SPDX-License-Identifier: MIT
//! towctrans: a wide character mapped by a mapping wctrans answered.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Maps a wide character by a mapping `wctrans` answered.
///
/// SYNOPSIS:
/// ```zig
/// fn towctrans(base: *LibCBase, character: libc.wint_t, mapping: libc.wctrans_t) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1500.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
/// - `mapping`: what `wctrans` answered.
///
/// RESULT:
/// The character mapped; the character itself for a mapping of 0 and for
/// any number `wctrans` does not answer.
///
/// BEHAVIOR:
/// `towctrans(c, wctrans("toupper"))` is `towupper(c)`, and likewise for
/// "tolower".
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
/// `wctrans`, `towlower`, `towupper`
pub fn towctrans(base: *LibCBase, character: libc.wint_t, mapping: libc.wctrans_t) callconv(.c) libc.wint_t {
    if (mapping == _class.lower_mapping) return _class.cased(base, character, false);
    if (mapping == _class.upper_mapping) return _class.cased(base, character, true);
    return character;
}
