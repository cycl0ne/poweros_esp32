// SPDX-License-Identifier: MIT
//! clock: how long the program has run.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _time = @import("_time.zig");

/// Answers the time since the opener's base was made, in microseconds:
/// `CLOCKS_PER_SEC` is 1000000.
///
/// SYNOPSIS:
/// ```zig
/// fn clock(base: *LibCBase) libc.clock_t
/// ```
///
/// SINCE: 1.1. LVO -1148.
///
/// RESULT:
/// The microseconds, from 0 up. There is no failure.
///
/// BEHAVIOR:
/// The clock is exec's count of microseconds since the machine came up
/// (`UptimeUs`), less what it said when this opener opened the library -
/// for a C program, when it started. Nothing sets that clock, so the
/// difference of two answers is the time that passed between them.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// BUGS:
/// C has `clock` count the processor time the program used. PowerOS
/// does not count a task's processor time, so this is the time on the
/// wall: what the program spent waiting - for a key, for the disk, for
/// other tasks to have their turn - is counted in.
///
/// SEE ALSO:
/// `clock_gettime`, `time`
pub fn clock(base: *LibCBase) callconv(.c) libc.clock_t {
    return @intCast((_time.uptime(base) -% base.time.started) & 0x7FFF_FFFF_FFFF_FFFF);
}
