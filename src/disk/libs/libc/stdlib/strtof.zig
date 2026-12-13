// SPDX-License-Identifier: MIT
//! strtof: a number read from a string, as a float.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const strtod = @import("strtod.zig").strtod;
const _number = @import("_number.zig");

/// Reads a number from a string, as a float.
///
/// SYNOPSIS:
/// ```zig
/// fn strtof(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) f32
/// ```
///
/// SINCE: 1.0. LVO -344.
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
/// The string is read as `strtod` reads it. From 1.1 a decimal number
/// is rounded once, from its digits to the nearest float, a tie to the
/// even one; 1.0 rounded the double `strtod` answers.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// A hexadecimal number is still rounded twice, to a double and then to
/// a float. For one of more than 53 bits that lies almost exactly
/// between two floats that can give the neighbour of the nearest float.
///
/// SEE ALSO:
/// `strtod`, `strtold`, `atof`
pub fn strtof(base: *LibCBase, text: [*:0]const u8, end: ?*?[*:0]u8) callconv(.c) f32 {
    var stop: ?[*:0]u8 = null;
    const wide = strtod(base, text, &stop);
    if (end) |told| told.* = stop;
    var narrow: f32 = @floatCast(wide);
    // Decimal digits are read again, as a float: `strtod` has said
    // where they end.
    var at = _number.skipSpace(text);
    const negative = at[0] == '-';
    if (at[0] == '+' or at[0] == '-') at += 1;
    const length = @intFromPtr(stop.?) -| @intFromPtr(at);
    const decimal = (at[0] >= '0' and at[0] <= '9') or at[0] == '.';
    const hexadecimal = length >= 2 and at[0] == '0' and at[1] | 0x20 == 'x';
    if (length != 0 and decimal and !hexadecimal) {
        if (std.fmt.parseFloat(f32, at[0..length])) |once| {
            narrow = if (negative) -once else once;
        } else |_| {}
    }
    const lost = (std.math.isInf(narrow) and !std.math.isInf(wide)) or (narrow == 0 and wide != 0);
    if (lost) _errno.set(base, libc.ERANGE);
    return narrow;
}
