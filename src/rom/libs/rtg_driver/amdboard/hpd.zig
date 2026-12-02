// SPDX-License-Identifier: MPL-2.0
//! The display engine's hot-plug lines: one per socket's HPD pin, five
//! in all, each sensing whether a monitor is at the far end.
//!
//! A line raises its interrupt when what it senses matches the polarity
//! it is told to wait for - so the polarity is always set to the opposite
//! of what it senses now, and turned again each time it raises one: a
//! plug wakes it, then an unplug, and so on. All five raise the same
//! source of the device's interrupt ring; which line it was is read from
//! the lines' own status registers, each acknowledged at its own control
//! register. Only a line the engine has switched on (its control's enable
//! bit, which the firmware sets for the sockets it uses) senses at all;
//! the others are switched on here, so that every socket is heard.
//!
//! A DisplayPort sink says something of itself - its link lost, what is
//! behind it changed - by a short pulse on its line (IRQ_HPD), too short
//! for the line's filter to take as an unplug. The line raises an
//! interrupt of its own for it, on the same source, read and
//! acknowledged beside the other: every line listens for both.
//!
//! What a line has done is counted beside the board (`Lines`), for
//! RTGCTRL_AMD_EVENTS to answer; a change of the board's own connector's
//! line, and a short pulse on it, has the library look at it again.

const sdk = @import("sdk");
const amdgpu = sdk.resources.amdgpu;
const exec = sdk.exec;
const reg = sdk.hardware.mmio.reg;
const tags = sdk.rtg.tags;
const dcn = @import("dcn.zig");

/// How many lines the engine has.
pub const count = tags.RTG_AMD_HOT_PLUG_LINES;

/// The first line's registers, in 32-bit words from the engine's third
/// address; each next line's are `stride` on.
const status_at = 0x1f14;
const int_control_at = 0x1f15;
const control_at = 0x1f16;
const stride = 8;

/// Their bits: the line raised its interrupt, what it senses (and that
/// after the line's filter), a short pulse raised its own; the
/// interrupt's acknowledge, the polarity waited for, the interrupt on,
/// the short pulse's acknowledge and its interrupt on; the line on.
pub const status_raised: u32 = 1 << 0;
pub const status_sense: u32 = 1 << 1;
pub const status_sense_delayed: u32 = 1 << 4;
pub const status_pulsed: u32 = 1 << 8;
const int_ack: u32 = 1 << 0;
const int_polarity: u32 = 1 << 8;
const int_enable: u32 = 1 << 16;
const pulse_ack: u32 = 1 << 20;
const pulse_enable: u32 = 1 << 24;
pub const control_enable: u32 = 1 << 28;

/// Both acknowledges: each is written alone, so that the other's
/// interrupt is not taken unread.
const acks = int_ack | pulse_ack;

/// Where the BIOS's table of pins names the lines: one GPIO register for
/// all, a line per bit.
const pins_register = 0x28f5;
const pin_bits = [count]u32{ 0, 8, 16, 24, 26 };

/// What the lines have done since they were first listened to: the
/// interrupts, and each line's changes and short pulses.
pub const Lines = struct {
    listening: bool = false,
    interrupts: u32 = 0,
    changes: [count]u32 = @splat(0),
    pulses: [count]u32 = @splat(0),
};

/// The lines an interrupt was raised for, a bit each from the first:
/// those whose sensing changed, and those a short pulse came on.
pub const Raised = struct {
    changed: u32 = 0,
    pulsed: u32 = 0,
};

fn at(engine: dcn.Engine, line: u32, offset: u32) *volatile u32 {
    return reg(engine.registers + (@as(usize, engine.block) + offset + line * stride) * 4);
}

/// The line a connector's hot-plug pin is (0 for the first): null where
/// the BIOS names none, or one past the engine's lines.
pub fn lineOf(engine: dcn.Engine, connector: amdgpu.GPUConnector) ?u32 {
    if (connector.hpd_pin < engine.block) return null;
    return lineOfPin(connector.hpd_pin - engine.block, connector.hpd_pin_bit);
}

pub fn lineOfPin(register: u32, bit: u32) ?u32 {
    if (register != pins_register) return null;
    for (pin_bits, 0..) |line_bit, line| {
        if (line_bit == bit) return @intCast(line);
    }
    return null;
}

/// Whether line `line` senses a monitor, past its filter.
pub fn senses(engine: dcn.Engine, line: u32) bool {
    if (line >= count) return false;
    return at(engine, line, status_at).* & status_sense_delayed != 0;
}

/// Each line's status and control registers into `into`.
pub fn read(engine: dcn.Engine, into: *tags.RtgAmdEvents) void {
    for (0..count) |index| {
        const line: u32 = @intCast(index);
        into.line_status[index] = at(engine, line, status_at).*;
        into.line_control[index] = at(engine, line, control_at).*;
    }
}

/// The polarity a line is told to wait for: the opposite of what it
/// senses.
pub fn polarityFor(status: u32) u32 {
    return if (status & status_sense_delayed != 0) 0 else int_polarity;
}

/// Every line switched on and listened to - its changes and its short
/// pulses - `server` added for the lines' source: whether the server
/// could be added.
pub fn listen(engine: dcn.Engine, lines: *Lines, server: *exec.Interrupt) bool {
    if (lines.listening) return true;
    if (!engine.gpu.AddGPUIntServer(amdgpu.GPUINT_CLIENT_DISPLAY, amdgpu.GPUINT_DISPLAY_HOT_PLUG, server)) return false;
    lines.listening = true;
    for (0..count) |index| {
        const line: u32 = @intCast(index);
        const control = at(engine, line, control_at);
        if (control.* & control_enable == 0) control.* |= control_enable;
    }
    // The server turns the same registers on whichever core takes the
    // device's message.
    engine.sys.Disable();
    defer engine.sys.Enable();
    for (0..count) |index| {
        const line: u32 = @intCast(index);
        const status = at(engine, line, status_at).*;
        const int_control = at(engine, line, int_control_at);
        int_control.* = int_control.* & ~int_polarity | polarityFor(status) | acks | int_enable | pulse_enable;
    }
    return true;
}

/// The lines' interrupts off and the server taken off.
pub fn unlisten(engine: dcn.Engine, lines: *Lines, server: *exec.Interrupt) void {
    if (!lines.listening) return;
    engine.sys.Disable();
    for (0..count) |index| {
        const int_control = at(engine, @intCast(index), int_control_at);
        int_control.* = int_control.* & ~(int_enable | pulse_enable) | acks;
    }
    engine.sys.Enable();
    engine.gpu.RemGPUIntServer(server);
    lines.listening = false;
}

/// Line `line` (0 to 4) told to wait for what it senses now, so that
/// it raises its interrupt at once - which the server counts and turns
/// back. False for no such line or lines not listened to.
pub fn poke(engine: dcn.Engine, lines: *Lines, line: u32) bool {
    if (line >= count or !lines.listening) return false;
    engine.sys.Disable();
    defer engine.sys.Enable();
    const status = at(engine, line, status_at).*;
    const int_control = at(engine, line, int_control_at);
    int_control.* = int_control.* & ~(int_polarity | acks) | (polarityFor(status) ^ int_polarity);
    return true;
}

/// In the server: each line that raised its interrupt counted,
/// acknowledged and turned to wait for the opposite, and each a short
/// pulse came on counted and acknowledged. Which lines did either.
pub fn take(engine: dcn.Engine, lines: *Lines) Raised {
    lines.interrupts +%= 1;
    var raised: Raised = .{};
    for (0..count) |index| {
        const line: u32 = @intCast(index);
        const bit = @as(u32, 1) << @intCast(line);
        const status = at(engine, line, status_at).*;
        const int_control = at(engine, line, int_control_at);
        if (status & status_raised != 0) {
            lines.changes[index] +%= 1;
            raised.changed |= bit;
            int_control.* = int_control.* & ~(int_polarity | acks) | polarityFor(status) | int_ack;
        }
        if (status & status_pulsed != 0) {
            lines.pulses[index] +%= 1;
            raised.pulsed |= bit;
            int_control.* = int_control.* & ~acks | pulse_ack;
        }
    }
    return raised;
}

test "a pin's bit names its line" {
    const testing = @import("std").testing;
    try testing.expectEqual(@as(?u32, 0), lineOfPin(0x28f5, 0));
    try testing.expectEqual(@as(?u32, 1), lineOfPin(0x28f5, 8));
    try testing.expectEqual(@as(?u32, 4), lineOfPin(0x28f5, 26));
    // The sixth has no line here, and another register none at all.
    try testing.expectEqual(@as(?u32, null), lineOfPin(0x28f5, 28));
    try testing.expectEqual(@as(?u32, null), lineOfPin(0x28d1, 0));
}

test "a change and a short pulse each counted and acknowledged alone" {
    const testing = @import("std").testing;
    // The registers as words from the engine's third address, the lines
    // in memory.
    var words: [control_at + count * stride]u32 = @splat(0);
    const engine: dcn.Engine = .{
        .sys = undefined,
        .gpu = undefined,
        .memory = 0,
        .memory_bytes = 0,
        .registers = @intFromPtr(&words),
        .block = 0,
        .clocks = 0,
        .major = 3,
        .minor = 1,
        .revision = 4,
        .pipe = 0,
        .fetcher = 0,
        .width = 0,
        .height = 0,
        .h_total = 0,
        .v_total = 0,
        .surface = 0,
        .pitch = 0,
        .shift = 0,
    };
    const listened = int_enable | pulse_enable;
    // Line 1 sensed a monitor; line 2 had a short pulse; line 3 both.
    words[status_at + 1 * stride] = status_raised | status_sense_delayed;
    words[int_control_at + 1 * stride] = listened | int_polarity;
    words[status_at + 2 * stride] = status_pulsed | status_sense_delayed;
    words[int_control_at + 2 * stride] = listened;
    words[status_at + 3 * stride] = status_raised | status_pulsed;
    words[int_control_at + 3 * stride] = listened;
    var lines: Lines = .{ .listening = true };
    const raised = take(engine, &lines);
    try testing.expectEqual(@as(u32, 0b1010), raised.changed);
    try testing.expectEqual(@as(u32, 0b1100), raised.pulsed);
    try testing.expectEqual([count]u32{ 0, 1, 0, 1, 0 }, lines.changes);
    try testing.expectEqual([count]u32{ 0, 0, 1, 1, 0 }, lines.pulses);
    // A change: acknowledged, turned to wait for an unplug.
    try testing.expectEqual(listened | int_ack, words[int_control_at + 1 * stride]);
    // A short pulse: acknowledged alone, the polarity as it was.
    try testing.expectEqual(listened | pulse_ack, words[int_control_at + 2 * stride]);
    // Both: each acknowledged in a write of its own; memory keeps the
    // last.
    try testing.expectEqual(listened | int_polarity | pulse_ack, words[int_control_at + 3 * stride]);
    // Nothing raised on lines 0 and 4: their registers untouched.
    try testing.expectEqual(@as(u32, 0), words[int_control_at]);
    try testing.expectEqual(@as(u32, 0), words[int_control_at + 4 * stride]);
}

test "a line waits for the opposite of what it senses" {
    const testing = @import("std").testing;
    try testing.expectEqual(@as(u32, 0), polarityFor(status_sense_delayed | status_sense));
    try testing.expectEqual(int_polarity, polarityFor(0));
    // The undelayed sense alone is not taken: the filter has not passed it.
    try testing.expectEqual(int_polarity, polarityFor(status_sense));
}
