// SPDX-License-Identifier: MIT
//! gettimeofday: the time of day, in seconds and microseconds.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Tells the time now in seconds since 1 January 1970, 00:00 UTC, and
/// the microseconds of the second begun.
///
/// SYNOPSIS:
/// ```zig
/// fn gettimeofday(base: *LibCBase, now: ?*libc.timeval, zone: ?*anyopaque) c_int
/// ```
///
/// SINCE: 1.1. LVO -1220.
///
/// INPUTS:
/// - `now`: told the time; null tells nothing.
/// - `zone`: not looked at, and nothing is written there.
///
/// RESULT:
/// 0. There is no failure.
///
/// BEHAVIOR:
/// The clock is `time`'s, read once for both numbers: timer.device's
/// system time with the zone taken off. It counts microseconds, and
/// jumps when the clock is set: what measures how long something took
/// reads `clock_gettime`'s CLOCK_MONOTONIC instead.
///
/// CONTEXT:
/// - Waits: at an opener's first call for the time, which opens
///   timer.device and utility.library; no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// POSIX's second argument was a `struct timezone`, which no system
/// fills any more and `sys/time.h` here does not declare: the zone is
/// `localtime`'s to tell (`tm_gmtoff`), or `timezone`'s.
///
/// On a machine without timer.device the time is dos's `DateStamp`,
/// which counts fiftieths of a second.
///
/// SEE ALSO:
/// `time`, `clock_gettime`, `localtime`
pub fn gettimeofday(base: *LibCBase, now: ?*libc.timeval, zone: ?*anyopaque) callconv(.c) c_int {
    _ = zone;
    const told = now orelse return 0;
    const moment = _time.now(base);
    told.* = .{ .tv_sec = moment.seconds, .tv_usec = moment.nanoseconds / 1000 };
    return 0;
}
