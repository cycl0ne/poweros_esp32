// SPDX-License-Identifier: MIT
//! iswcntrl: whether a wide character is a control character.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a wide character is a control character.
///
/// SYNOPSIS:
/// ```zig
/// fn iswcntrl(base: *LibCBase, character: libc.wint_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1444.
///
/// INPUTS:
/// - `character`: a wide character, or `WEOF`.
///
/// RESULT:
/// Not 0 when it is, 0 when it is not. 0 for `WEOF` and for every number
/// that is no character.
///
/// BEHAVIOR:
/// U+0000 to U+001F and U+007F; above ASCII, U+0080 to U+009F (Cc) and
/// the separators of lines and paragraphs (U+2028, U+2029). A character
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
/// `iswctype`, `wctype`, `iscntrl`
pub fn iswcntrl(base: *LibCBase, character: libc.wint_t) callconv(.c) c_int {
    return @intFromBool(_class.is(base, character, .cntrl));
}
