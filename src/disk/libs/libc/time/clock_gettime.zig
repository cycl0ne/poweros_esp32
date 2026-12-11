// SPDX-License-Identifier: MIT
//! clock_gettime: one of the clocks read, in seconds and nanoseconds.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Reads a clock: the time of day, or the time since the machine came
/// up.
///
/// SYNOPSIS:
/// ```zig
/// fn clock_gettime(base: *LibCBase, which: libc.clockid_t, now: *libc.timespec) c_int
/// ```
///
/// SINCE: 1.1. LVO -1208.
///
/// INPUTS:
/// - `which`: CLOCK_REALTIME (0) or CLOCK_MONOTONIC (1).
/// - `now`: told the clock's time.
///
/// RESULT:
/// 0. -1, errno EINVAL and `now` as it was, for another clock.
///
/// BEHAVIOR:
/// CLOCK_REALTIME is `time`'s clock - seconds since 1 January 1970,
/// 00:00 UTC, from timer.device's system time with the zone taken off -
/// and jumps when the clock is set. CLOCK_MONOTONIC is exec's count
/// since the machine came up (`UptimeUs`), which nothing sets: the one
/// to measure with. Both count microseconds, so the nanoseconds told
/// are whole thousands.
///
/// CONTEXT:
/// - Waits: at an opener's first call for the time of day, which opens
///   timer.device and utility.library; no after that, and never for
///   CLOCK_MONOTONIC.
/// - Interrupts: CLOCK_MONOTONIC is safe; CLOCK_REALTIME is not.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// There is no clock of the processor time a program used
/// (CLOCK_PROCESS_CPUTIME_ID): PowerOS does not count it.
///
/// SEE ALSO:
/// `clock_getres`, `time`, `gettimeofday`, `timespec_get`, `clock`
pub fn clock_gettime(base: *LibCBase, which: libc.clockid_t, now: *libc.timespec) callconv(.c) c_int {
    switch (which) {
        libc.CLOCK_REALTIME => {
            const moment = _time.now(base);
            now.* = .{ .tv_sec = moment.seconds, .tv_nsec = moment.nanoseconds };
        },
        libc.CLOCK_MONOTONIC => {
            const micros = _time.uptime(base);
            now.* = .{ .tv_sec = @intCast(micros / 1_000_000), .tv_nsec = @intCast(micros % 1_000_000 * 1000) };
        },
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    }
    return 0;
}
