// SPDX-License-Identifier: MIT
//! getrusage: what a program used of the machine - here the time gone by.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _time = @import("_time.zig");

/// Tells what the program has used of the machine: the time since it
/// began as its user time, and zeros for everything else.
///
/// SYNOPSIS:
/// ```zig
/// fn getrusage(base: *LibCBase, who: c_int, usage: *libc.rusage) c_int
/// ```
///
/// SINCE: 1.4. LVO -1828.
///
/// INPUTS:
/// - `who`: RUSAGE_SELF (0), the program itself, or RUSAGE_CHILDREN
///   (-1), the programs it started and waited for.
/// - `usage`: told what was used; every field is written.
///
/// RESULT:
/// 0. -1, errno EINVAL and `usage` as it was, for another `who`.
///
/// BEHAVIOR:
/// For RUSAGE_SELF `ru_utime` is `clock`'s time in seconds and
/// microseconds: exec's count since the machine came up (`UptimeUs`),
/// less what it said when this opener opened the library - for a C
/// program, when it started. Nothing sets that clock, so the difference
/// of two answers is the time that passed between them. `ru_stime` and
/// the fourteen counts after it are 0.
///
/// For RUSAGE_CHILDREN everything is 0: what `system` started is not
/// accounted for.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// POSIX has `ru_utime` and `ru_stime` count the processor time the
/// program used, in its own code and in the system's for it. PowerOS
/// does not count a task's processor time, so `ru_utime` is the time on
/// the wall, as `clock`'s is: what the program spent waiting - for a
/// key, for the disk, for other tasks to have their turn - is counted
/// in, and nothing is told apart as the system's. A program that
/// prints "real", "user" and "sys" prints the same time twice and a 0.
///
/// The memory used, the faults, the blocks read and written and the
/// switches of context (`ru_maxrss` to `ru_nivcsw`) are not counted
/// either: they are 0, which says nothing about the program.
///
/// SEE ALSO:
/// `clock`, `clock_gettime`, `gettimeofday`
pub fn getrusage(base: *LibCBase, who: c_int, usage: *libc.rusage) callconv(.c) c_int {
    switch (who) {
        libc.RUSAGE_SELF => {
            const micros: u64 = (_time.uptime(base) -% base.time.started) & 0x7FFF_FFFF_FFFF_FFFF;
            usage.* = .{ .ru_utime = .{ .tv_sec = @intCast(micros / 1_000_000), .tv_usec = @intCast(micros % 1_000_000) } };
        },
        libc.RUSAGE_CHILDREN => usage.* = .{},
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    }
    return 0;
}
