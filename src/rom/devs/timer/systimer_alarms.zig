// SPDX-License-Identifier: MPL-2.0
//! timer.device's alarms on the ESP32s: SYSTIMER's alarm 0, the micro
//! timer in one-shot mode, and alarm 1, VBLANK in periodic mode, both on
//! unit 0 - the E-clock, 16 MHz from boot - each with an interrupt source
//! of its own.

const sdk = @import("sdk");
const ExecBase = sdk.interface.exec.ExecBase;
const systimer = sdk.hardware.systimer;
const reg = sdk.hardware.mmio.reg;

/// The E-clock's rate: SYSTIMER's.
pub const eclock_hz: u32 = systimer.SYSTIMER_HZ;
/// ETS_SYSTIMER_TARGET0_INTR_SOURCE (57) and TARGET1 (58).
pub const micro_source: u32 = sdk.hardware.intbits.INTB_SYSTIMER_TARGET0;
pub const vblank_source: u32 = sdk.hardware.intbits.INTB_SYSTIMER_TARGET1;
/// Where the micro timer waits while nothing does: the counter's last
/// value, which it reaches after some 8.9 years.
pub const parked: u64 = (1 << 52) - 1;
/// How far ahead a micro timer target that is already past gets moved.
const min_ahead_ticks: u64 = 2 * (eclock_hz / 1_000_000);

/// The E-clock now: the unit the alarms compare against, read as it is.
pub fn now(_: *ExecBase) u64 {
    return systimer.readUnit0();
}

pub fn uptimeUs(sys: *ExecBase) u64 {
    return sys.UptimeUs();
}

/// Set the micro timer to `ticks`.
pub fn armMicro(_: *ExecBase, ticks: u64) void {
    arm(ticks);
}

/// The comparator holds 52 bits: a target past them - more than 8.9 years
/// ahead, a request that means "forever" - is parked. Cut to its low bits
/// it would be a wrong time: one already past, which these chips raise at
/// once on loading, so that the micro timer's server, finding nothing due,
/// would load it again and again; or one years off that comes due for
/// nothing, and the same from then on. A target already past raises its
/// interrupt as it is loaded; should it not have, it moves to just after
/// now.
fn arm(ticks: u64) void {
    var target: u64 = @min(ticks, parked);
    while (true) {
        reg(systimer.TARGET0_HI).* = @as(u32, @truncate(target >> 32)) & systimer.VALUE_HI_MASK;
        reg(systimer.TARGET0_LO).* = @truncate(target);
        reg(systimer.COMP0_LOAD).* = 1;
        if (target > systimer.readUnit0() or reg(systimer.INT_RAW).* & systimer.INT_TARGET0 != 0) return;
        target = systimer.readUnit0() + min_ahead_ticks;
    }
}

/// Both alarms quiet until their servers are in place - an interrupt
/// raised before its source is routed is lost, and the line stays high
/// with no new edge - the micro timer parked, VBLANK running every
/// `vblank_period` ticks.
pub fn setUp(vblank_period: u32) void {
    reg(systimer.INT_ENA).* &= ~(systimer.INT_TARGET0 | systimer.INT_TARGET1);
    reg(systimer.TARGET0_CONF).* = 0; // one-shot, on unit 0
    arm(parked);
    reg(systimer.TARGET1_CONF).* = systimer.TARGET_PERIOD_MODE | vblank_period; // periodic, on unit 0
    reg(systimer.COMP1_LOAD).* = 1;
    reg(systimer.CONF).* |= systimer.CONF_TARGET0_WORK_EN | systimer.CONF_TARGET1_WORK_EN;
}

/// Both alarms' interrupts on, their servers in place.
pub fn start(_: *ExecBase) void {
    reg(systimer.INT_CLR).* = systimer.INT_TARGET0 | systimer.INT_TARGET1;
    reg(systimer.INT_ENA).* |= systimer.INT_TARGET0 | systimer.INT_TARGET1;
}

/// Both alarms stopped, for the expunge.
pub fn stop() void {
    reg(systimer.INT_ENA).* &= ~(systimer.INT_TARGET0 | systimer.INT_TARGET1);
    reg(systimer.CONF).* &= ~(systimer.CONF_TARGET0_WORK_EN | systimer.CONF_TARGET1_WORK_EN);
    reg(systimer.INT_CLR).* = systimer.INT_TARGET0 | systimer.INT_TARGET1;
}

/// Whether the micro timer raised its interrupt, cleared.
pub fn takeMicro() bool {
    if (reg(systimer.INT_ST).* & systimer.INT_TARGET0 == 0) return false;
    reg(systimer.INT_CLR).* = systimer.INT_TARGET0;
    return true;
}

/// Whether VBLANK raised its interrupt, cleared.
pub fn takeVblank() bool {
    if (reg(systimer.INT_ST).* & systimer.INT_TARGET1 == 0) return false;
    reg(systimer.INT_CLR).* = systimer.INT_TARGET1;
    return true;
}
