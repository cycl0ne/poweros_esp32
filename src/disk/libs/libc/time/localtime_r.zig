// SPDX-License-Identifier: MIT
//! localtime_r: a time as the calendar has it, in the local zone, into
//! the caller's `tm`.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Splits a time into year, month, day, hour, minute and second in the
/// local zone.
///
/// SYNOPSIS:
/// ```zig
/// fn localtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) ?*libc.tm
/// ```
///
/// SINCE: 1.1. LVO -1172.
///
/// INPUTS:
/// - `when`: seconds since 1 January 1970, 00:00 UTC.
/// - `result`: filled in.
///
/// RESULT:
/// `result`. Null, errno EOVERFLOW and `result` as it was, when the year
/// is none an int holds.
///
/// BEHAVIOR:
/// The zone is the opener's, read at the first call that needs it and
/// again at each `tzset`: the variable `TZ` when it holds a POSIX rule,
/// else the system's rule in `ENV:Sys/timezone`, else what
/// utility.library says the clock's zone is at that moment. The rule's
/// summer time holds for every year asked about, the ones before it was
/// made among them.
///
/// `tm_isdst` is 1 in the zone's summer time and 0 otherwise.
/// `tm_gmtoff` is how many seconds the zone is east of UTC at that
/// moment, and `tm_zone` its name then: the same text `tzname` has.
///
/// CONTEXT:
/// - Waits: at the opener's first call, which reads the zone (a
///   variable, a file of ENV:); no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Process, for the variable and the file; to a Task the
///   zone is utility.library's.
///
/// OWNERSHIP:
/// `tm_zone` points into the opener's base: it is text until the
/// library is closed, and may say another name after a `tzset`.
///
/// NOTES:
/// A `TZ` changed while the program runs is not seen until the program
/// calls `tzset`: the zone is not read again at every call.
///
/// SEE ALSO:
/// `localtime`, `gmtime_r`, `mktime`, `tzset`, `strftime`
pub fn localtime_r(base: *LibCBase, when: *const libc.time_t, result: *libc.tm) callconv(.c) ?*libc.tm {
    if (!_time.zoned(base, when.*, result)) {
        _errno.set(base, libc.EOVERFLOW);
        return null;
    }
    return result;
}
