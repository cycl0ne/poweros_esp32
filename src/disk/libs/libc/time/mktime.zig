// SPDX-License-Identifier: MIT
//! mktime: the time a `tm` in the local zone names.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Answers the time a date and time of day in the local zone name, and
/// puts the `tm` right.
///
/// SYNOPSIS:
/// ```zig
/// fn mktime(base: *LibCBase, fields: *libc.tm) libc.time_t
/// ```
///
/// SINCE: 1.1. LVO -1156.
///
/// INPUTS:
/// - `fields`: `tm_year`, `tm_mon`, `tm_mday`, `tm_hour`, `tm_min` and
///   `tm_sec` say when, and `tm_isdst` whether that is meant in summer
///   time (above 0), in standard time (0), or as the zone has it then
///   (below 0). `tm_wday`, `tm_yday`, `tm_gmtoff` and `tm_zone` are not
///   read. All of it is rewritten as `localtime_r` would fill it for
///   the answer.
///
/// RESULT:
/// The seconds since 1 January 1970, 00:00 UTC. -1, errno EOVERFLOW and
/// `fields` as it was, when the year is beyond what a `tm` holds.
///
/// BEHAVIOR:
/// A field outside its range is carried into the next: 32 January is
/// 1 February, month 12 the next year's January, hour -1 is 23 o'clock
/// the day before, second 3600 an hour on. That is how a program adds
/// to a date: it adds to a field and calls `mktime`.
///
/// With `tm_isdst` below 0 the zone decides which of its two times
/// holds. The hour the clocks show twice, when summer time ends, is
/// taken as the second of the two, the one in standard time. An hour
/// they skip, when it starts, is counted on in standard time, which
/// makes it the hour after: 02:30 on that night comes back as 03:30. With
/// `tm_isdst` 0 or above, the time is read in standard or summer time
/// as said, whatever the date, and comes back in what the zone has
/// then: noon in "summer time" in January is 11 o'clock.
///
/// The zone is the opener's, as `localtime_r` has it.
///
/// CONTEXT:
/// - Waits: at the opener's first call, which reads the zone; no after
///   that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file the zone is read
///   from.
///
/// NOTES:
/// -1 is also the second before 1970: who needs to tell the two apart
/// sets errno to 0 before the call.
///
/// SEE ALSO:
/// `localtime_r`, `timegm`, `tzset`, `difftime`
pub fn mktime(base: *LibCBase, fields: *libc.tm) callconv(.c) libc.time_t {
    const wall = _time.join(fields) orelse return overflow(base);
    const seconds = _time.fromLocal(base, wall, fields.tm_isdst);
    var right: libc.tm = .{};
    if (!_time.zoned(base, seconds, &right)) return overflow(base);
    fields.* = right;
    return seconds;
}

fn overflow(base: *LibCBase) libc.time_t {
    _errno.set(base, libc.EOVERFLOW);
    return -1;
}
