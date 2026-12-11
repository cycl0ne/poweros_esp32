// SPDX-License-Identifier: MIT
//! strtof: a number read from a string, as a float.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const strtod = @import("strtod.zig").strtod;

/// Reads a number from a string, as a float.
///
/// SYNOPSIS:
/// ```zig
/// fn strtof(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) f32
/// ```
///
/// SINCE: 1.0. LVO -320.
///
/// INPUTS:
/// - `text`: the string, as `strtod` reads one.
/// - `end`: told where the number ended, or null.
///
/// RESULT:
/// The number as a float. An infinity with errno ERANGE for one too
/// large for a float, and 0 with errno ERANGE for one that is not 0 and
/// too small to be anything else.
///
/// BEHAVIOR:
/// The string is read as `strtod` reads it, and the double is rounded to
/// the nearest float.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// The number is rounded twice, to a double and then to a float. For a
/// text that lies almost exactly between two floats that can give the
/// neighbour of the nearest float.
///
/// SEE ALSO:
/// `strtod`, `strtold`, `atof`
pub fn strtof(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) callconv(.c) f32 {
    const wide = strtod(base, text, end);
    const narrow: f32 = @floatCast(wide);
    const lost = (std.math.isInf(narrow) and !std.math.isInf(wide)) or (narrow == 0 and wide != 0);
    if (lost) _errno.set(base, libc.ERANGE);
    return narrow;
}
