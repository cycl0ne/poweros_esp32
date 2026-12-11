// SPDX-License-Identifier: MPL-2.0
//! Time keeping. SYSTIMER runs at a fixed 16 MHz and gives us wall-clock
//! time; the core's CCOMPARE0 timer drives the periodic kernel tick. Each
//! core has a CCOMPARE0 of its own, and core 1 ticks at the same rate as
//! core 0: each tick counts off its own core's time slice, and core 0's
//! keeps the clock, the log and the time limits of exec's waiters
//! (WaitForAny).
//!
//! **The waiters' time.** SYSTIMER's alarm 2, which nothing else uses,
//! keeps the soonest time limit exec tells the kernel (`wakeWaiters`)
//! when it comes before the next tick: once, on unit 0, the uptime's own
//! counter, so the limit is met at its own time and not up to a tick
//! late. Its interrupt goes to core 0 through exec, to a server on its
//! number (`onWaiters`), and has exec wake the waiters whose time ran
//! out; exec then tells the next. A limit further off is told again from
//! each of core 0's ticks and set from the one before it. The alarm is
//! set only under exec's system interrupt lock, which exec holds as it
//! tells and its interrupt dispatch holds as the server runs, so either
//! core sets it without asking the other, and the tick's own comparator
//! is left as it is.

const clock = @import("clock.zig");
const cpu = @import("cpu.zig");
const exec = @import("../../rom/libs/exec/exec.zig");
const trap = @import("trap.zig");

const sdk = @import("sdk");
const systimer = sdk.hardware.systimer;
const reg = sdk.hardware.mmio.reg;
const WAIT_FOREVER = sdk.exec.WAIT_FOREVER;

pub const systimer_hz = systimer.SYSTIMER_HZ;
/// Internal interrupt wired to CCOMPARE0 (level 1).
pub const tick_irq = 6;

/// CCOUNT rate measured against SYSTIMER, to check the clock setup.
pub var measured_cpu_hz: u32 = 0;
/// CPU clock the tick is based on: `clock.cpu_hz`, unless the measurement
/// disagrees with it by more than 5% (QEMU does not emulate the PLL).
pub var cpu_hz: u32 = 0;
pub var tick_hz: u32 = 0;
var period: u32 = 0;
var ticks: u32 = 0;
var core1_ticks: u32 = 0;
/// A tick's period in microseconds: a time limit nearer than this from
/// now comes before core 0's next tick.
var period_us: u64 = 0;
/// Alarm 2's target while nothing is due: the counter's last value, which
/// it reaches after some 8.9 years.
const parked: u64 = (1 << 52) - 1;
/// How far ahead a target that is already past gets moved.
const min_ahead_ticks: u64 = 2 * (systimer_hz / 1_000_000);
/// Where alarm 2 is set, in SYSTIMER's units: `parked` while no time
/// limit of exec's waiters comes before the next tick. Under exec's
/// system interrupt lock.
var waiters_at: u64 = parked;
/// The server on alarm 2's interrupt number.
var waiters_server: exec.Interrupt = .{ .node = .{ .type = .interrupt, .name = "waiters' time" }, .code = &onWaiters };

/// SYSTIMER unit 0, in 1/16 µs.
pub fn now() linksection(".iram.text") u64 {
    @setRuntimeSafety(false);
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

/// Core 1's tick, on core 1, at the rate `init` set.
pub fn initCore1() void {
    trap.setHandler(tick_irq, onTick);
    cpu.setCcompare0(cpu.ccount() +% period);
    cpu.enableInterrupt(tick_irq);
}

/// Core 0's tick at `hz` ticks a second, and the CPU's clock measured;
/// alarm 2 made ready for exec's waiters, and exec told where their time
/// limits go.
pub fn init(hz: u32) void {
    measured_cpu_hz = measureCpuHz();
    const deviation = @abs(@as(i64, measured_cpu_hz) - clock.cpu_hz);
    cpu_hz = if (deviation * 20 <= clock.cpu_hz) clock.cpu_hz else measured_cpu_hz;
    tick_hz = hz;
    period = cpu_hz / hz;
    period_us = 1_000_000 / hz;
    trap.setHandler(tick_irq, onTick);
    cpu.setCcompare0(cpu.ccount() +% period);
    cpu.enableInterrupt(tick_irq);
    initWaiters();
}

/// Alarm 2 once, on unit 0, parked, its interrupt on and served on core 0
/// (`onWaiters`). The block's shared registers are read before they are
/// written, here and by timer.device, and the kernel writes them only
/// here, so alarms 0 and 1 stay as timer.device sets them.
fn initWaiters() void {
    reg(systimer.CONF).* &= ~systimer.CONF_TARGET2_WORK_EN;
    reg(systimer.TARGET2_CONF).* = 0; // one-shot, on unit 0
    armWaiters(parked);
    reg(systimer.CONF).* |= systimer.CONF_TARGET2_WORK_EN;
    reg(systimer.INT_CLR).* = systimer.INT_TARGET2;
    reg(systimer.INT_ENA).* |= systimer.INT_TARGET2;
    exec.SysBase.iface().AddIntServer(sdk.hardware.intbits.INTB_SYSTIMER_TARGET2, &waiters_server);
    exec.clock_hardware.wake = &wakeWaiters;
}

/// exec's soonest time limit (`clock_hardware.wake`): `us`, the uptime in
/// microseconds, or WAIT_FOREVER for none. Alarm 2 set for it when it is
/// nearer than a tick's period from now - before core 0's next tick -
/// and parked otherwise. Called with exec's system interrupt lock held,
/// from either core.
fn wakeWaiters(us: u64) void {
    const near = us != WAIT_FOREVER and us < uptimeUs() + period_us;
    const target = if (near) us * (systimer_hz / 1_000_000) else parked;
    if (target == waiters_at) return;
    waiters_at = target;
    armWaiters(target);
}

/// Alarm 2 set to `target`. A target already past raises its interrupt as
/// it is loaded; should it not have, it moves to just after now.
fn armWaiters(target: u64) void {
    var at = target;
    while (true) {
        reg(systimer.TARGET2_HI).* = @as(u32, @truncate(at >> 32)) & systimer.VALUE_HI_MASK;
        reg(systimer.TARGET2_LO).* = @truncate(at);
        reg(systimer.COMP2_LOAD).* = 1;
        if (at > now() or reg(systimer.INT_RAW).* & systimer.INT_TARGET2 != 0) return;
        at = now() + min_ahead_ticks;
    }
}

/// Alarm 2's interrupt, on core 0 under exec's system interrupt lock: the
/// waiters whose time ran out woken, and the next soonest time limit set
/// as exec tells it.
fn onWaiters(_: ?*anyopaque, _: u32) callconv(.c) i32 {
    if (reg(systimer.INT_ST).* & systimer.INT_TARGET2 == 0) return 0;
    reg(systimer.INT_CLR).* = systimer.INT_TARGET2;
    waiters_at = parked;
    exec.expireWaitables(exec.SysBase);
    return 1;
}

/// Measure CCOUNT against SYSTIMER for 10 ms, rounded to whole MHz.
fn measureCpuHz() u32 {
    const t0 = now();
    const c0 = cpu.ccount();
    var t1 = t0;
    while (t1 - t0 < systimer_hz / 100) t1 = now();
    const cycles = cpu.ccount() -% c0;
    const hz = @as(u64, cycles) * systimer_hz / (t1 - t0);
    return @intCast((hz + 500_000) / 1_000_000 * 1_000_000);
}

fn onTick(_: u5) void {
    var next = cpu.ccompare0() +% period;
    // Fell behind (e.g. a long masked section): resynchronise.
    if (@as(i32, @bitCast(next -% cpu.ccount())) <= 0) next = cpu.ccount() +% period;
    cpu.setCcompare0(next);
    if (cpu.coreId() != 0) {
        core1_ticks +%= 1;
        exec.tickQuantum(exec.SysBase);
        return;
    }
    ticks +%= 1;
    exec.tickQuantum(exec.SysBase);
    exec.tickLog(exec.SysBase);
    exec.expireWaitables(exec.SysBase);
}
