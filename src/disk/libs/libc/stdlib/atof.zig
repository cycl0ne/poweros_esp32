// SPDX-License-Identifier: MIT
//! atof: a number read from a string, as a double.

const LibCBase = @import("../libc_base.zig").LibCBase;
const strtod = @import("strtod.zig").strtod;

/// Reads a number from a string, as a double.
///
/// SYNOPSIS:
/// ```zig
/// fn atof(base: *LibCBase, text: [*:0]const u8) f64
/// ```
///
/// SINCE: 1.0. LVO -316.
///
/// INPUTS:
/// - `text`: the string, as `strtod` reads one.
///
/// RESULT:
/// The number; 0 when the string holds none.
///
/// BEHAVIOR:
/// What `strtod(text, null)` reads, correctly rounded, with no word of
/// where it stopped. errno is set as `strtod` sets it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strtod`, `atoi`, `atol`
pub fn atof(base: *LibCBase, text: [*:0]const u8) callconv(.c) f64 {
    return strtod(base, text, null);
}
