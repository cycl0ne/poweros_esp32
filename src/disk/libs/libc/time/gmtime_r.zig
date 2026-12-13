// SPDX-License-Identifier: MIT
//! gmtime_r: a time as the calendar has it, in UTC, into the caller's
//! `tm`.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Splits a time into year, month, day, hour, minute and second in UTC.
///
/// SYNOPSIS:
/// ```zig
/// fn gmtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) ?*libc.tm
/// ```
///
/// SINCE: 1.1. LVO -1168.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC; before it, below
///   0.
/// - `result`: filled in.
///
/// RESULT:
/// `result`. Null, errno EOVERFLOW and `result` as it was, when the year
/// is none a `tm` holds - `tm_year`, the year less 1900, is an int: a
/// time more than two billion years away.
///
/// BEHAVIOR:
/// The calendar is the Gregorian one, counted backwards before it was
/// kept, and a day has 86400 seconds: `tm_sec` is never 60. `tm_wday`
/// and `tm_yday` are filled in, `tm_isdst` is 0, `tm_gmtoff` 0 and
/// `tm_zone` "UTC".
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, but for errno, which is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `gmtime`, `localtime_r`, `timegm`, `strftime`
pub fn gmtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) callconv(.c) ?*libc.tm {
    if (!_time.universal(when.*, result)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return result;
}
