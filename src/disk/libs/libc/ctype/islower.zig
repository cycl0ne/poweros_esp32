// SPDX-License-Identifier: MIT
//! islower: whether a character is a small letter of ASCII.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a character is a small letter of ASCII.
///
/// SYNOPSIS:
/// ```zig
/// fn islower(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -260.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// 1 when it is, 0 when it is not.
///
/// BEHAVIOR:
/// `a` to `z` are. The classes are the "C" locale's: no byte above 127
/// is in any, and neither is `EOF` or any number that is no byte's
/// value.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its argument alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `isupper`, `toupper`
pub fn islower(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return @intFromBool(_class.lower(character));
}
