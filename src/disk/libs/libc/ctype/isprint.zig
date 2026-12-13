// SPDX-License-Identifier: MIT
//! isprint: whether a character is a character that is printed, the
//! space among them.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a character is a character that is printed, the space
/// among them.
///
/// SYNOPSIS:
/// ```zig
/// fn isprint(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -256.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// 1 when it is, 0 when it is not.
///
/// BEHAVIOR:
/// The bytes 32 to 126 are. The classes are the "C" locale's: no byte
/// above 127 is in any, and neither is `EOF` or any number that is no
/// byte's value.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its argument alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `isgraph`, `iscntrl`
pub fn isprint(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return @intFromBool(_class.in(character, 0x20, 0x7E));
}
