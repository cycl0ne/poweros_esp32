// SPDX-License-Identifier: MIT
//! towlower: a wide character's small letter; the character itself when
//! it has none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Answers a wide character's small letter.
///
/// SYNOPSIS:
/// ```zig
/// fn towlower(base: *LibCBase, character: libc.wint_t) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1480.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// The small letter of a capital; every other character, `WEOF` and every
/// number that is no character as it is.
///
/// BEHAVIOR:
/// ASCII's letters by ASCII; a character above it by unicode.library's
/// simple case, which makes one character of one: `ß` has no capital, and
/// the capital of `ǆ` is `Ǆ`, not the title-case `ǅ`.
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
/// `towupper`, `towctrans`, `twlower`
pub fn towlower(base: *LibCBase, character: libc.wint_t) callconv(.c) libc.wint_t {
    return _class.cased(base, character, false);
}
