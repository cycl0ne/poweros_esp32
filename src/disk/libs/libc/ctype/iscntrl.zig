// SPDX-License-Identifier: MIT
//! iscntrl: whether a character is a control character of ASCII.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a character is a control character of ASCII.
///
/// SYNOPSIS:
/// ```zig
/// fn iscntrl(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -240.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// 1 when it is, 0 when it is not.
///
/// BEHAVIOR:
/// The bytes 0 to 31 and 127 (DEL) are. The classes are the "C"
/// locale's: no byte above 127 is in any, and neither is `EOF` or any
/// number that is no byte's value.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its argument alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `isprint`
pub fn iscntrl(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return @intFromBool(_class.in(character, 0, 0x1F) or character == 0x7F);
}
