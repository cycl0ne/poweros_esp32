// SPDX-License-Identifier: MIT
//! ispunct: whether a character is a printed character that is neither
//! a letter, a digit nor the space.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _class = @import("_class.zig");

/// Says whether a character is a printed character that is neither a
/// letter, a digit nor the space.
///
/// SYNOPSIS:
/// ```zig
/// fn ispunct(base: *LibCBase, character: c_int) c_int
/// ```
///
/// SINCE: 1.0. LVO -268.
///
/// INPUTS:
/// - `character`: a byte's value, 0 to 255, or `EOF`.
///
/// RESULT:
/// 1 when it is, 0 when it is not.
///
/// BEHAVIOR:
/// The bytes 33 to 126 without the letters and the digits are. The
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
/// `isgraph`, `isalnum`
pub fn ispunct(_: *LibCBase, character: c_int) callconv(.c) c_int {
    return @intFromBool(_class.graphic(character) and !_class.upper(character) and !_class.lower(character) and !_class.digit(character));
}
