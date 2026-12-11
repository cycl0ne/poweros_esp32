// SPDX-License-Identifier: MIT
//! tolower: a capital letter of ASCII as its small one.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Answers a capital letter of ASCII as its small one.
///
/// SYNOPSIS:
/// ```zig
/// fn tolower(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -284.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// The small letter for one of the 26 capital letters of ASCII; any other
/// number as it came, `EOF` among them.
///
/// BEHAVIOR:
/// The "C" locale's case: a letter above 127 has none here, whatever the
/// encoding of the text it stands in. The case of every character is
/// unicode.library's to say.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its argument alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `toupper`, `isupper`
pub fn tolower(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return if (_class.upper(character)) character + ('a' - 'A') else character;
}
