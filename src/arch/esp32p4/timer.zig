// SPDX-License-Identifier: MPL-2.0
//! Time keeping. SYSTIMER's unit 0 runs at a fixed 16 MHz and gives the
//! wall-clock time; its alarm 2, once on unit 0 and set again each time it
//! comes, drives the kernel's tick. Alarms 0 and 1 are timer.device's, as
//! on the ESP32-S3, and the chip has no other: the one alarm left is core
//! 0's, and core 0's tick hands core 1 its own through the cross-core
//! interrupt (`takeCore1Tick`). Each core's tick counts off its own time
//! slice; core 0's keeps the log and the time limits of exec's waiters
//! (WaitForAny).
//!
//! **The alarm serves two:** the tick, one period on each time from where
//! it was, so it keeps its rate, and the soonest time limit exec tells
//! the kernel (`wakeWaiters`). It is always set to the sooner of them;
//! when it comes, the tick runs if it is due, and exec wakes the waiters
//! whose time ran out if theirs is - so a time limit before the next tick
//! is met at its own time, and with nobody waiting for one the alarm is
//! set for the tick alone.
//!
//! The limit is core 0's to keep, as the alarm is. One exec tells on core
//! 1 that comes before core 0's next tick has core 0 ask exec for it again
//! at its cross-core interrupt (`waitersIfAsked`); one further off is told
//! again from core 0's ticks and set from the one before it.
//!
//! The alarm's interrupt is a matrix source (SYSTIMER_TARGET2), routed to
//! core 0's tick line.

const clock = @import("clock.zig");
const cpu = @import("cpu.zig");
const cpu1 = @import("cpu1.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const intmatrix = @import("intmatrix.zig");
const trap = @import("trap.zig");
const hardware = @import("sdk").hardware;
const reg = hardware.mmio.reg;
const systimer = hardware.systimer;
const WAIT_FOREVER = @import("sdk").exec.WAIT_FOREVER;

pub const systimer_hz = systimer.SYSTIMER_HZ;

/// The tick's interrupt line, each core's.
pub const tick_irq = trap.tick_line;
/// The CPU's clock as measured against SYSTIMER at `init`, and the one
/// the system times by: the configured one while the measurement agrees
/// with it within 5%, else the measured one.
pub var measured_cpu_hz: u32 = 0;
pub var cpu_hz: u32 = 0;
pub var tick_hz: u32 = 0;
var period: u32 = 0;
var ticks: u32 = 0;
var core1_ticks: u32 = 0;
/// A tick's period in microseconds: a time limit nearer than this from
/// now comes before core 0's next tick.
var period_us: u64 = 0;
/// When core 0's next tick is due, in SYSTIMER's units. Core 0's alone.
var next_tick: u64 = 0;
/// An alarm target that is never reached: the counter's last value, which
/// it reaches after some 8.9 years.
const never: u64 = (1 << 52) - 1;
/// The soonest time limit of exec's waiters, in SYSTIMER's units; `never`
/// for none. Core 0's alone: written as exec tells it on core 0, read as
/// the alarm is set, all with core 0's interrupts masked.
var waiters_at: u64 = never;
/// Exec told core 1 a time limit before core 0's next tick: core 0 asks
/// exec for it at its cross-core interrupt.
var waiters_asked: u32 = 0;
/// How far ahead a target that is already past gets moved.
const min_ahead_ticks: u64 = 2 * (systimer_hz / 1_000_000);

/// SYSTIMER unit 0, in 1/16 us.
pub fn now() u64 {
    return systimer.readUnit0();
}

pub fn uptimeUs() u64 {
    return now() / (systimer_hz / 1_000_000);
}

/// The counter's rate.
pub fn timebase() u64 {
    return systimer_hz;
}

/// `us` microseconds waited out without giving the CPU away.
pub fn spinUs(us: u64) void {
    const until = uptimeUs() + us;
    while (uptimeUs() < until) {}
}

pub fn tickCount() u32 {
    return @as(*volatile u32, &ticks).*;
}

/// Core 1's ticks.
pub fn core1TickCount() u32 {
    return @as(*volatile u32, &core1_ticks).*;
}

/// Core 1's tick is waiting for it: set by core 0's tick, taken in core
/// 1's cross-core interrupt.
var core1_tick_pending: u32 = 0;

/// Core 0's tick at `hz` ticks a second, and the CPU's clock measured;
/// exec told where its waiters' time limits go.
pub fn init(hz: u32) void {
    measured_cpu_hz = measureCpuHz();
    const deviation = @abs(@as(i64, measured_cpu_hz) - clock.cpu_hz);
    cpu_hz = if (deviation * 20 <= clock.cpu_hz) clock.cpu_hz else measured_cpu_hz;
    tick_hz = hz;
    period = systimer_hz / hz;
    period_us = 1_000_000 / hz;
    // Unit 0 (bit 31 clear), once, at the first tick.
    reg(systimer.CONF).* &= ~systimer.CONF_TARGET2_WORK_EN;
    reg(systimer.TARGET2_CONF).* = 0;
    next_tick = now() + period;
    arm(next_tick);
    reg(systimer.INT_CLR).* = systimer.INT_TARGET2;
    reg(systimer.INT_ENA).* |= systimer.INT_TARGET2;
    trap.setHandler(trap.tick_line, onTick);
    intmatrix.route(0, hardware.intbits.INTB_SYSTIMER_TARGET2, trap.tick_line);
    intmatrix.enableLine(trap.tick_line);
    exec.clock_hardware.wake = &wakeWaiters;
}

/// The alarm at the sooner of the next tick and the waiters' time limit.
/// On core 0, its interrupts masked.
fn program() void {
    arm(@min(next_tick, waiters_at));
}

/// The alarm set to `target`. A target already past raises its interrupt
/// as it is loaded; should it not have, it moves to just after now.
///
/// The alarm is turned off while its target is loaded and on again after:
/// esp-emulator takes a new target only as the alarm is turned on, and
/// the chip's SDK sets its alarms so too. The register that turns it on
/// is shared with timer.device's alarms, whose bits are read and written
/// back as they are. timer.device writes it as it starts, on core 0
/// before core 1 takes tasks, so this - on core 0, with its interrupts
/// masked - comes between its read and its write whole and leaves the
/// register as it found it; and as it is expunged, which dos.library,
/// holding it open, keeps from happening.
fn arm(target: u64) void {
    var at = target;
    while (true) {
        reg(systimer.CONF).* &= ~systimer.CONF_TARGET2_WORK_EN;
        reg(systimer.TARGET2_HI).* = @as(u32, @truncate(at >> 32)) & systimer.VALUE_HI_MASK;
        reg(systimer.TARGET2_LO).* = @truncate(at);
        reg(systimer.COMP2_LOAD).* = 1;
        reg(systimer.CONF).* |= systimer.CONF_TARGET2_WORK_EN;
        if (at > now() or reg(systimer.INT_RAW).* & systimer.INT_TARGET2 != 0) return;
        at = now() + min_ahead_ticks;
    }
}

/// exec's soonest time limit (`clock_hardware.wake`): `us`, the uptime in
/// microseconds, or WAIT_FOREVER for none. Called with exec's system
/// interrupt lock held. On core 0 the limit is kept and the alarm set
/// again at once. On core 1 core 0 is asked to ask exec again, by its
/// cross-core interrupt, only when the limit comes before core 0's next
/// tick - nearer than a tick's period from now; one further off is told
/// again from that tick, and one later than core 0 keeps costs it an
/// alarm that finds nothing due, which is no more than the interrupt
/// asking it would.
fn wakeWaiters(us: u64) void {
    if (cpu.coreId() == 0) {
        waiters_at = if (us == WAIT_FOREVER) never else @min(us *| (systimer_hz / 1_000_000), never);
        program();
        return;
    }
    if (us == WAIT_FOREVER or us >= uptimeUs() + period_us) return;
    @atomicStore(u32, &waiters_asked, 1, .release);
    intmatrix.raiseCrossCore(0);
}

/// Core 0's part of its cross-core interrupt: a time limit exec told core
/// 1, which exec tells again here, on core 0.
pub fn waitersIfAsked() void {
    if (@atomicRmw(u32, &waiters_asked, .Xchg, 0, .acquire) != 0) exec.expireWaitables(exec.SysBase);
}

/// Core 1's tick, on core 1: nothing to set up, its ticks come from core
/// 0's.
pub fn initCore1() void {}

/// Core 1's part of its cross-core interrupt: the tick core 0 handed it,
/// if there is one.
pub fn takeCore1Tick() void {
    if (@atomicRmw(u32, &core1_tick_pending, .Xchg, 0, .acquire) == 0) return;
    core1_ticks +%= 1;
    exec.tickQuantum(exec.SysBase);
}

/// The cycle counter measured against SYSTIMER for 10 ms, rounded to whole
/// MHz.
fn measureCpuHz() u32 {
    const t0 = now();
    const c0 = cpu.ccount();
    var t1 = t0;
    while (t1 - t0 < systimer_hz / 100) t1 = now();
    const cycles = cpu.ccount() -% c0;
    const hz = @as(u64, cycles) * systimer_hz / (t1 - t0);
    return @intCast((hz + 500_000) / 1_000_000 * 1_000_000);
}

/// The alarm came: the tick if it is due - one period on from where it
/// was, so it keeps its rate, or from now if core 0 fell more than a
/// period behind - with core 1's handed on, the time slice, the log and
/// the waiters' time limits; or the waiters' time limits alone if only
/// theirs is due; then the alarm set again. The waiters' time is let go
/// before exec is asked, which tells the next if there is one: what core
/// 0 kept may be a limit core 1 has since seen gone.
fn onTick(_: u6) void {
    reg(systimer.INT_CLR).* = systimer.INT_TARGET2;
    const at = now();
    const waiters_due = waiters_at <= at;
    if (waiters_due) waiters_at = never;
    if (at >= next_tick) {
        next_tick = if (next_tick + period > at) next_tick + period else at + period;
        ticks +%= 1;
        if (cpu1.isUp()) {
            @atomicStore(u32, &core1_tick_pending, 1, .release);
            intmatrix.raiseCrossCore(1);
        }
        exec.tickQuantum(exec.SysBase);
        exec.tickLog(exec.SysBase);
        exec.expireWaitables(exec.SysBase);
    } else if (waiters_due) {
        exec.expireWaitables(exec.SysBase);
    }
    program();
}
