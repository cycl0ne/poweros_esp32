// SPDX-License-Identifier: MIT
//! timegm: the time a `tm` in UTC names.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Answers the time a date and time of day in UTC name, and puts the
/// `tm` right: `gmtime`'s way back.
///
/// SYNOPSIS:
/// ```zig
/// fn timegm(base: *LibCBase, fields: *libc.tm) libc.time_t
/// ```
///
/// SINCE: 1.1. LVO -1196.
///
/// INPUTS:
/// - `fields`: `tm_year`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min` and
///   `tm_sec` say when; the others are not read. All of it is rewritten
///   as `gmtime_r` would fill it for the answer.
///
/// RESULT:
/// The seconds since 1 January 1970, 00:00 UTC. -1, errno EOVERFLOW and
/// `fields` as it was, when the year is beyond what a `tm` holds.
///
/// BEHAVIOR:
/// A field outside its range is carried into the next, as `mktime`
/// carries it. No zone is looked at.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// Not C's and not POSIX's, but what every system has beside `mktime`.
///
/// SEE ALSO:
/// `gmtime_r`, `mktime`
pub fn timegm(base: *LibCBase, fields: *libc.tm) callconv(.c) libc.time_t {
    const seconds = _time.join(fields) orelse return overflow(base);
    var right: libc.tm = .{};
    if (!_time.universal(seconds, &right)) return overflow(base);
    fields.* = right;
    return seconds;
}

fn overflow(base: *LibCBase) libc.time_t {
    _errno.set(base, libc.EOVERFLOW);
    return -1;
}
