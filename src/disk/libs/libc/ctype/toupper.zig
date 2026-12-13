// SPDX-License-Identifier: MIT
//! toupper: a small letter of ASCII as its capital one.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Answers a small letter of ASCII as its capital one.
///
/// SYNOPSIS:
/// ```zig
/// fn toupper(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -280.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// The capital letter for one of the 26 small letters of ASCII; any other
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
/// `tolower`, `islower`
pub fn toupper(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return if (_class.lower(character)) character - ('a' - 'A') else character;
}
