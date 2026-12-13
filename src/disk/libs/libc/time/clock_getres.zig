// SPDX-License-Identifier: MIT
//! clock_getres: how fine a clock counts.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Tells the smallest step of one of `clock_gettime`'s clocks.
///
/// SYNOPSIS:
/// ```zig
/// fn clock_getres(base: *LibCBase, which: libc.clockid_t, step: ?*libc.timespec) c_int
/// ```
///
/// SINCE: 1.1. LVO -1212.
///
/// INPUTS:
/// - `which`: CLOCK_REALTIME (0) or CLOCK_MONOTONIC (1).
/// - `step`: told the step; null tells nothing.
///
/// RESULT:
/// 0. -1 and errno EINVAL for another clock.
///
/// BEHAVIOR:
/// Both clocks count microseconds: the step is 1000 nanoseconds. That
/// is the unit they are told in, not how often the machine's own
/// counter moves, which is exec's to say (`GetTimeBase`). On a machine
/// without timer.device the time of day is dos's, and its step a
/// fiftieth of a second.
///
/// CONTEXT:
/// - Waits: at an opener's first call about the time of day, which
///   opens timer.device; no after that.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `clock_gettime`
pub fn clock_getres(base: *LibCBase, which: libc.clockid_t, step: ?*libc.timespec) callconv(.c) c_int {
    const nanoseconds: c_long = switch (which) {
        libc.CLOCK_REALTIME => if (_time.timerOf(base) != null) 1000 else 20_000_000,
        libc.CLOCK_MONOTONIC => 1000,
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    };
    if (step) |told| told.* = .{ .tv_sec = 0, .tv_nsec = nanoseconds };
    return 0;
}
