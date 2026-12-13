// SPDX-License-Identifier: MIT
//! timespec_get: the time of day, in seconds and nanoseconds, as C11
//! asks for it.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Tells the time now in seconds since 1 January 1970, 00:00 UTC, and
/// the nanoseconds of the second begun.
///
/// SYNOPSIS:
/// ```zig
/// fn timespec_get(base: *LibCBase, now: *libc.timespec, time_base: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1204.
///
/// INPUTS:
/// - `now`: told the time.
/// - `time_base`: TIME_UTC (1), the one there is.
///
/// RESULT:
/// `time_base`. 0, and `now` as it was, for another base.
///
/// BEHAVIOR:
/// The clock is `clock_gettime`'s CLOCK_REALTIME: it counts
/// microseconds, so the nanoseconds told are whole thousands. errno is
/// not set.
///
/// CONTEXT:
/// - Waits: at an opener's first call for the time, which opens
///   timer.device and utility.library; no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `clock_gettime`, `time`
pub fn timespec_get(base: *LibCBase, now: *libc.timespec, time_base: c_int) callconv(.c) c_int {
    if (time_base != libc.TIME_UTC) return 0;
    const moment = _time.now(base);
    now.* = .{ .tv_sec = moment.seconds, .tv_nsec = moment.nanoseconds };
    return time_base;
}
