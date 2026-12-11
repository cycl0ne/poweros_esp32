// SPDX-License-Identifier: MIT
//! atoi: a whole number read from a string in base 10, as an `int`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const strtol = @import("strtol.zig").strtol;

/// Reads a whole number in base 10 from a string, as an `int`.
///
/// SYNOPSIS:
/// ```zig
/// fn atoi(base: *LibCBase, text: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.0. LVO -308.
///
/// INPUTS:
/// - `text`: the string: white space, a sign or none, digits.
///
/// RESULT:
/// The number; 0 when the string holds none.
///
/// BEHAVIOR:
/// What `strtol(text, null, 10)` reads, with no word of where it stopped
/// or of an error that the answer could tell from a number. A number
/// that does not fit an `int` is cut to its low 32 bits, where C leaves
/// the answer undefined; one that does not fit a `long` either sets
/// errno to ERANGE, as `strtol` does.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strtol`, `atol`, `atof`
pub fn atoi(base: *LibCBase, text: [*:0]const u8) callconv(.c) c_int {
    return @truncate(strtol(base, text, null, 10));
}
