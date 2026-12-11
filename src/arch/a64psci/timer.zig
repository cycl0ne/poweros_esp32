// SPDX-License-Identifier: MPL-2.0
//! Time keeping. The generic timer's system counter runs at CNTFRQ_EL0
//! from the machine's start and gives the wall-clock time; each core has
//! a virtual timer of its own on it (CNTV_CVAL_EL0, CNTV_CTL_EL0), which
//! EL1 sets itself and which raises the core's PPI 11 (interrupt ID 27)
//! for as long as the counter has reached it. Setting it again lowers it.
//!
//! The comparator serves three: the kernel's tick, one period on each
//! time, on every core - each core's tick counts off its own time slice;
//! core 0's keeps the log - and on core 0 the drivers' alarms
//! (sdk.hardware.systimer: timer.device's micro timer and VBLANK) and the
//! soonest time limit of exec's waiters (WaitForAny), which exec tells
//! the kernel (`wakeWaiters`). It is always set to the soonest of them;
//! when it fires, every alarm that is due raises its interrupt number
//! through exec, and the tick, if it is due, runs - or, if only the
//! waiters' time is, exec wakes the waiters whose time ran out. So a
//! time limit before the next tick is met at its own time; with nobody
//! waiting for one the comparator is set as it was.
//!
//! A time limit exec tells on another core is set by core 0, at its
//! cross-core interrupt, when it comes before core 0's next tick: the
//! limit and the next tick are written and read in one order on both
//! cores, so that one told while core 0's tick runs is either seen by
//! that tick or makes the other core ask (`wakeWaiters`).

const cpu = @import("cpu.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const gic = @import("gic.zig");
const trap = @import("trap.zig");
const hardware = @import("sdk").hardware;
const systimer = hardware.systimer;
const intbits = hardware.intbits;
const max_cores = @import("cpu.zig").max_cores;
const WAIT_FOREVER = @import("sdk").exec.WAIT_FOREVER;

/// The virtual timer's PPI, each core's: its interrupt ID.
pub const tick_irq: u32 = 27;
/// CNTV_CTL_EL0: on, its interrupt not masked.
const CTL_ENABLE: u64 = 1 << 0;

/// The CPU's clock as measured against the counter at `init`: there is
/// no other word for it at EL1.
pub var measured_cpu_hz: u32 = 0;
pub var cpu_hz: u32 = 0;
pub var tick_hz: u32 = 0;
var period: u64 = 0;
/// Each core's ticks; core 0's are the system's.
var ticks: [max_cores]u32 = @splat(0);
/// Each core's next tick, in the timebase's units.
var next_tick: [max_cores]u64 = @splat(0);
/// Another core changed an alarm: core 0 sets its comparator again at
/// its cross-core interrupt.
var rethink_asked: u32 = 0;
/// The soonest time limit of exec's waiters, in the timebase's units;
/// `systimer.never` for none. Written under exec's system interrupt lock
/// (`wakeWaiters`), read by core 0 as it sets its comparator.
var waiters_at: u64 = systimer.never;

/// The system counter, in the timebase's units.
pub fn now() u64 {
    return systimer.read();
}

/// The rate the machine's counter counts at, in Hz. The kernel's root
/// sets it as it starts, before anything is timed by it; exec answers it
/// to whoever asks (`GetTimeBase`), and nothing outside the kernel reads
/// it here.
pub var timebase_hz: u64 = 62_500_000;

/// The counter's rate.
pub fn timebase() u64 {
    return timebase_hz;
}

/// A count of the counter in microseconds. The rate need not be a whole
/// number of MHz: the remainder is kept.
pub fn toUs(count: u64) u64 {
    const hz = timebase_hz;
    return count / hz * 1_000_000 + count % hz * 1_000_000 / hz;
}

/// `us` microseconds in the counter's units.
pub fn fromUs(us: u64) u64 {
    const hz = timebase_hz;
    return us / 1_000_000 * hz + us % 1_000_000 * hz / 1_000_000;
}

/// `us` microseconds in the counter's units, rounded up: the first count
/// `toUs` reads as `us` or more, so a time limit set by it is never met
/// short.
fn fromUsUp(us: u64) u64 {
    const hz = timebase_hz;
    return us / 1_000_000 *| hz +| (us % 1_000_000 * hz + 999_999) / 1_000_000;
}

/// The time since the machine came up, in microseconds.
pub fn uptimeUs() u64 {
    return toUs(now());
}

/// `us` microseconds waited out without giving the CPU away.
pub fn spinUs(us: u64) void {
    const until = now() + fromUs(us);
    while (now() < until) {}
}

pub fn tickCount() u32 {
    return coreTickCount(0);
}

/// Core 1's ticks.
pub fn core1TickCount() u32 {
    return coreTickCount(1);
}

/// Core `core`'s ticks.
pub fn coreTickCount(core: u32) u32 {
    return @atomicLoad(u32, &ticks[core], .monotonic);
}

/// Core 0's tick at `hz` ticks a second, and the CPU's clock measured;
/// exec told where its waiters' time limits go.
pub fn init(hz: u32) void {
    measured_cpu_hz = measureCpuHz();
    cpu_hz = measured_cpu_hz;
    tick_hz = hz;
    period = timebase_hz / hz;
    systimer.rethink = &rethink;
    start();
    exec.clock_hardware.wake = &wakeWaiters;
}

/// Another core's tick, on that core: its own comparator, at core 0's
/// rate.
pub fn initCore1() void {
    start();
}

fn start() void {
    const core = cpu.coreId();
    next_tick[core] = now() + period;
    trap.setHandler(@intCast(tick_irq), onTick);
    program(core);
    asm volatile ("msr cntv_ctl_el0, %[ctl]; isb"
        :
        : [ctl] "r" (CTL_ENABLE),
        : .{ .memory = true });
    gic.enablePrivate(tick_irq);
}

/// This core's comparator at the soonest of its tick and, on core 0, the
/// alarms and the waiters' time limit. Interrupts masked.
fn program(core: u32) void {
    var soonest = @atomicLoad(u64, &next_tick[core], .seq_cst);
    if (core == 0) {
        for (&systimer.alarms) |*alarm| soonest = @min(soonest, alarm.target);
        soonest = @min(soonest, @atomicLoad(u64, &waiters_at, .seq_cst));
    }
    asm volatile ("msr cntv_cval_el0, %[at]; isb"
        :
        : [at] "r" (soonest),
        : .{ .memory = true });
}

/// An alarm changed (systimer.setAlarm): core 0's comparator set again,
/// by core 0.
fn rethink() void {
    if (cpu.coreId() == 0) return program(0);
    @atomicStore(u32, &rethink_asked, 1, .release);
    gic.raiseCrossCore(0);
}

/// Core 0's part of its cross-core interrupt: an alarm, or a waiter's
/// time limit, another core set.
pub fn rethinkIfAsked() void {
    if (@atomicRmw(u32, &rethink_asked, .Xchg, 0, .acquire) != 0) program(0);
}

/// exec's soonest time limit (`clock_hardware.wake`): `us`, the uptime in
/// microseconds, or WAIT_FOREVER for none. Called with exec's system
/// interrupt lock held, so this core's interrupts are masked and no other
/// core writes the limit meanwhile. On core 0 the comparator is set again
/// at once. On another core core 0 is asked to - by its cross-core
/// interrupt - only when the limit moved sooner and comes before core 0's
/// next tick: one after it is seen by that tick, as the limit is written
/// before the next tick is read here, and the tick moves on before it
/// reads the limit (`program`).
fn wakeWaiters(us: u64) void {
    const target = if (us == WAIT_FOREVER) systimer.never else fromUsUp(us);
    const before = @atomicLoad(u64, &waiters_at, .monotonic);
    @atomicStore(u64, &waiters_at, target, .seq_cst);
    if (cpu.coreId() == 0) return program(0);
    if (target >= before or target >= @atomicLoad(u64, &next_tick[0], .seq_cst)) return;
    @atomicStore(u32, &rethink_asked, 1, .release);
    gic.raiseCrossCore(0);
}

/// The cycle counter measured against the system counter for 10 ms,
/// rounded to whole MHz.
fn measureCpuHz() u32 {
    const hz_time: u64 = timebase_hz;
    const t0 = now();
    const c0 = hardware.cpu.cycles();
    var t1 = t0;
    while (t1 - t0 < hz_time / 100) t1 = now();
    const cycles = hardware.cpu.cycles() -% c0;
    const hz = cycles / (t1 - t0) * hz_time + cycles % (t1 - t0) * hz_time / (t1 - t0);
    return @intCast(@min((hz + 500_000) / 1_000_000 * 1_000_000, 0xFFFF_FFFF));
}

/// The comparator fired: on core 0 every alarm that is due marked, set
/// one period on or parked, and its interrupt raised; the tick if it is
/// due - one period on from where it was, so it keeps its rate, or from
/// now if the core fell more than a period behind - with the time slice
/// and on core 0 the log and the waiters' time limits (WaitForAny), or on
/// core 0 the waiters' time limits alone if only theirs is due; then the
/// comparator set again, which lowers the interrupt.
fn onTick(_: u6) void {
    const core = cpu.coreId();
    const at = now();
    if (core == 0) {
        for (&systimer.alarms, 0..) |*alarm, n| {
            if (alarm.target > at) continue;
            alarm.target = if (alarm.period == 0) systimer.never else @max(alarm.target + alarm.period, at + 1);
            @atomicStore(u32, &alarm.fired, 1, .release);
            gic.dispatch(@intCast(intbits.INTB_ALARM0 + n));
        }
    }
    const tick_at = next_tick[core];
    if (at >= tick_at) {
        const next = if (tick_at + period > at) tick_at + period else at + period;
        @atomicStore(u64, &next_tick[core], next, .seq_cst);
        ticks[core] +%= 1;
        exec.tickQuantum(exec.SysBase);
        if (core == 0) {
            exec.tickLog(exec.SysBase);
            exec.expireWaitables(exec.SysBase);
        }
    } else if (core == 0 and @atomicLoad(u64, &waiters_at, .seq_cst) <= at) {
        exec.expireWaitables(exec.SysBase);
    }
    program(core);
}
