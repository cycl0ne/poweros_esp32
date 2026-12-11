// SPDX-License-Identifier: MIT
//! strtold: a number read from a string, as a long double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const strtod = @import("strtod.zig").strtod;

/// Reads a number from a string, as a long double.
///
/// SYNOPSIS:
/// ```zig
/// fn strtold(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) c_longdouble
/// ```
///
/// SINCE: 1.0. LVO -324.
///
/// INPUTS:
/// - `text`: the string, as `strtod` reads one.
/// - `end`: told where the number ended, or null.
///
/// RESULT:
/// What `strtod` read, as a long double, and errno as `strtod` sets it.
///
/// BEHAVIOR:
/// The number is read at the precision of a double and widened. That is
/// exact for every number a double holds.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// For a number no double holds the answer is 11 bits (x86-64) or 60
/// bits (AArch64, RISC-V 64) short of what the type could carry, and a
/// number beyond a double's range is an infinity or 0 though the type
/// could hold it.
///
/// SEE ALSO:
/// `strtod`, `strtof`
pub fn strtold(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) callconv(.c) c_longdouble {
    return strtod(base, text, end);
}
