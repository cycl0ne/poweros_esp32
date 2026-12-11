// SPDX-License-Identifier: MIT
//! atol: a whole number read from a string in base 10, as a `long`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const strtol = @import("strtol.zig").strtol;

/// Reads a whole number in base 10 from a string, as a `long`.
///
/// SYNOPSIS:
/// ```zig
/// fn atol(base: *LibCBase, text: [*:0]const u8) c_long
/// ```
///
/// SINCE: 1.0. LVO -312.
///
/// INPUTS:
/// - `text`: the string: white space, a sign or none, digits.
///
/// RESULT:
/// The number; 0 when the string holds none.
///
/// BEHAVIOR:
/// What `strtol(text, null, 10)` reads, with no word of where it stopped.
/// A number that does not fit a `long` answers the nearest that does and
/// sets errno to ERANGE, as `strtol` does. `atoll` is this call under
/// its name: a `long long` is as wide as a `long` on the 64-bit
/// machines.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strtol`, `atoi`, `atof`
pub fn atol(base: *LibCBase, text: [*:0]const u8) callconv(.c) c_long {
    return strtol(base, text, null, 10);
}
