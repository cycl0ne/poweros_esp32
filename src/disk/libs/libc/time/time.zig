// SPDX-License-Identifier: MIT
//! time: the time of day, in seconds.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Answers the time now: seconds since 1 January 1970, 00:00 UTC.
///
/// SYNOPSIS:
/// ```zig
/// fn time(base: *LibCBase, result: ?*libc.time_t) libc.time_t
/// ```
///
/// SINCE: 1.1. LVO -1144.
///
/// INPUTS:
/// - `result`: told the same number, unless it is null.
///
/// RESULT:
/// The seconds. There is no failure.
///
/// BEHAVIOR:
/// The system's clock is read (timer.device's `GetSysTime`). It keeps
/// the local time of the system's zone, counted from 1978, and
/// utility.library takes the zone off (`DateToUtc`): what is answered is
/// UTC, whatever zone the clock is set to, and does not jump when summer
/// time starts. It does jump when the clock is set. Days have 86400
/// seconds: there are no leap seconds in the count.
///
/// CONTEXT:
/// - Waits: at an opener's first call for the time, which opens
///   timer.device and utility.library; no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// A `time_t` is 64 bits wide: the count does not end in 2038. The
/// system's clock counts in 32 bits from 1978 and ends in 2114.
///
/// SEE ALSO:
/// `gettimeofday`, `clock_gettime`, `localtime`, `difftime`
pub fn time(base: *LibCBase, result: ?*libc.time_t) callconv(.c) libc.time_t {
    const seconds: libc.time_t = _time.now(base).seconds;
    if (result) |told| told.* = seconds;
    return seconds;
}
