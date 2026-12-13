// SPDX-License-Identifier: MIT
//! asctime_r: a `tm` as a line of text, into the caller's buffer.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Writes a `tm` as "Thu Jan  1 00:00:00 1970\n".
///
/// SYNOPSIS:
/// ```zig
/// fn asctime_r(base: *LibCBase, fields: *const libc.tm, text: *[26]u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -1184.
///
/// INPUTS:
/// - `fields`: `tm_wday`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min`,
///   `tm_sec` and `tm_year`, as they stand: nothing is put right or
///   worked out.
/// - `text`: room for 26 bytes.
///
/// RESULT:
/// `text`: 24 characters, a newline and a NUL for a year of four
/// digits. Null, errno EOVERFLOW, when the line does not fit in 26
/// bytes - a year past 9999 - and then what `text` holds is not a
/// string.
///
/// BEHAVIOR:
/// The day's and the month's names are English and three letters long;
/// the day of the month takes two places, with a space in front of one
/// digit; hour, minute and second take two digits each. A `tm_wday` or
/// `tm_mon` that names no day or month is written as "?".
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `strftime` writes a date in any shape, into a buffer of any size.
///
/// SEE ALSO:
/// `asctime`, `ctime_r`, `strftime`
pub fn asctime_r(base: *LibCBase, fields: *const libc.tm, text: *[_time.text_size]u8) callconv(.c) ?[*:0]u8 {
    if (!_time.describe(fields, text)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return @ptrCast(text);
}
