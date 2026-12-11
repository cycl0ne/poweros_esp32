// SPDX-License-Identifier: MPL-2.0
//! The machine's clock as exec reads it: the kernel's own, for the chip
//! the kernel is built for - its counter's rate, which the kernel
//! learned as it started, the time since the machine came up, and the
//! wait that does not give the CPU away. exec's calls answer it to
//! every module (`GetTimeBase`, `UptimeUs`, `SpinUs`), and exec's own
//! waits read it here. And the other way: the soonest time limit of
//! exec's waiters, which the kernel's timer keeps (`wake`).
//!
//! The kernel's root puts its clock here before exec is made, as it
//! puts the log's (`exec.clock_hardware`), and its timer puts `wake`
//! once its tick runs. Until then, and in the host tests, which have no
//! chip, the rate is the ESP32-S3's, the time stands still, a spin
//! returns at once and a time limit is told to nobody.

/// What exec's time calls read.
pub const Clock = struct {
    /// How many times a second the machine's counter counts.
    timebase: *const fn () u64 = &noTimebase,
    /// Microseconds since the machine came up.
    uptimeUs: *const fn () u64 = &noUptime,
    /// `us` microseconds waited out without giving the CPU away.
    spinUs: *const fn (us: u64) void = &noSpin,
    /// The soonest time limit of exec's waiters is `us`, the uptime in
    /// microseconds - WAIT_FOREVER for none (waitable/_waitable.zig).
    /// When it comes before core 0's next tick, the kernel sets core 0's
    /// timer for it and calls `exec.expireWaitables` at that time; a time
    /// limit after the next tick is told again from the tick. Called with
    /// the system's interrupt lock held, from any core.
    wake: *const fn (us: u64) void = &noWake,
};

/// The kernel's clock; nothing's, until the kernel's root sets it.
pub var clock: Clock = .{};

fn noTimebase() u64 {
    return 16_000_000;
}

fn noUptime() u64 {
    return 0;
}

fn noSpin(_: u64) void {}

fn noWake(_: u64) void {}
