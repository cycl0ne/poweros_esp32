// SPDX-License-Identifier: MIT
//! isspace: whether a character is white space.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a character is white space.
///
/// SYNOPSIS:
/// ```zig
/// fn isspace(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -264.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// 1 when it is, 0 when it is not.
///
/// BEHAVIOR:
/// The space, the horizontal tab, the line feed, the vertical tab, the
/// form feed and the carriage return: the bytes 9 to 13 and 32 are. The
/// classes are the "C" locale's: no byte above 127 is in any, and
/// neither is `EOF` or any number that is no byte's value.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It looks at its argument alone.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `isblank`
pub fn isspace(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return @intFromBool(character == ' ' or _class.in(character, '\t', '\r'));
}
