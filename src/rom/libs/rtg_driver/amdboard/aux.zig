// SPDX-License-Identifier: MPL-2.0
//! A socket's AUX channel: driven by its own AUX engine's registers, or
//! made ready for the display controller to use.
//!
//! Each DDC line's two pins serve either I2C - an HDMI or DVI monitor's
//! EDID - or DisplayPort's AUX channel, by the pad's mode; and each line
//! has an AUX engine of its own, which drives the channel. The line's pad
//! is put into AUX mode - its mode bit set, its I2C mode cleared - and
//! driven by the engine (its GPIO masks cleared, which it gets back
//! after); the engine is switched on, reset on the way where it was off,
//! and asked for at its arbitration register. An engine the controller
//! holds for itself is left alone.
//!
//! **A transaction by the engine** (`transfer`): its done flag
//! acknowledged and waited for to clear - where it does not, the engine
//! is reset and it is acknowledged again, and an engine whose flag still
//! stays set is stuck and sends nothing - the header written into its
//! buffer - the command and the address's top four bits, the address's
//! other two bytes, the length less one where there is a length - then a
//! write's bytes, and the engine told how many bytes to send and to go.
//! It is waited for until it says it is done, six times as long as the
//! engine waits for a reply (`configureTimeout`), 2.4 ms at the least; a
//! socket with nothing on it says so (`unplugged`), and a reply that
//! timed out or came broken is told apart from one that came. The reply's
//! first byte holds the sink's answer in its top four bits - an ACK, a
//! NACK or a DEFER, for the AUX channel and for the I2C bus behind it -
//! and the bytes read follow. The engine is given back after each.
//!
//! **Asked again** as a sink needs: a transaction of its own registers
//! (`native`, its DPCD) until it is ACKed whole, 32 times at the most,
//! half a millisecond apart but after a reply that did not come in time;
//! an I2C packet (`i2cPacket`) seven times at the least - more where the
//! I2C bus, taken at 10 kHz, needs longer than as many tries and their
//! waits - a DEFER waited out half a millisecond, the bus's DEFERs adding
//! up to seven tries, a write the bus DEFERred or took in part asked on
//! by its status, a reply that could not be read or a channel held asked
//! again at once, and a NACK or no reply in time the end. A stuck engine
//! ends either at once.
//!
//! **The sink's capabilities** (`readCapabilities`), as a sink just found
//! needs them read: the reply waited for 3.2 ms, as long as repeaters on
//! the cable (LTTPR) may take; their capabilities read (from F0000h) -
//! where that does not go through, the sink woken first: its power state
//! (600h) read until a read goes through, ten times a millisecond apart -
//! and where they name repeaters, those put in transparent mode (F0003h
//! to 55h) and told how many there are in all (F000Ah, the count's byte
//! as they gave it). Transparent is the mode every repeater has: it
//! passes the link's training through to the sink, which then trains as
//! it would without them; another system's training may have left them
//! in the other, where each is trained on its own. Then the receiver's
//! own capabilities (its first 16 bytes), each try 30 ms after the last,
//! 20 at the most; the reply's wait back to 552 us where no repeater
//! answered. A stuck engine ends the read where it is found.
//!
//! **The EDID over AUX** (`readEdid`) is I2C over AUX: each message
//! starts with a bare address packet that keeps the bus (middle of
//! transaction), its bytes go 16 at a time, and a bare packet without it
//! ends the whole. The blocks are those the I2C engine reads (`i2c.zig`).
//!
//! **Set up once**, as the board starts (`initialize`), as the vendor
//! sets up each link's engine as it makes the link: the engine watches
//! its connector's hot-plug line, does not read the link's status of its
//! own accord at a sink's interrupt - firmware that looked at the socket
//! before the start may have left that on - and its receiver's window
//! is the widest allowed.
//!
//! **For the controller** (`ready`): the pad and the engine made ready
//! as above, then the engine asked for and given back once, which settles
//! who may use its registers; the controller does the transaction itself.

const sdk = @import("sdk");
const reg = sdk.hardware.mmio.reg;
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const tags = sdk.rtg.tags;
const dcn = @import("dcn.zig");
const i2c = @import("i2c.zig");

/// How many lines there are with an AUX engine.
pub const lines = 5;

/// The first line's pad mask register and each next one's step; the
/// register holding every pad's I2C mode.
const pad_mask_at = 0x28d0;
const pad_mask_stride = 4;
const pad_control_5 = 0x291d;

/// The first engine's control and arbitration registers and each next
/// engine's step.
const aux_control_at = 0x1f50;
const aux_sw_control_at = 0x1f51;
const aux_arbitration_at = 0x1f52;
const aux_interrupt_at = 0x1f53;
const aux_status_at = 0x1f54;
const aux_data_at = 0x1f56;
const aux_receive_at = 0x1f5a;
const aux_receive_1_at = 0x1f5b;
const aux_stride = 0x1c;

/// Their bits.
const pad_aux_mode: u32 = 1 << 16;
const pad_i2c_mode_first: u32 = 1 << 12;
const aux_enable: u32 = 1 << 0;
const aux_reset: u32 = 1 << 4;
const aux_reset_done: u32 = 1 << 5;
const aux_status_read: u32 = 1 << 8;
const aux_hot_plug_shift = 20;
const aux_hot_plug_mask: u32 = 0x7 << aux_hot_plug_shift;
/// AUX_DPHY_RX_CONTROL0's receive window: 0 the widest allowed, a quarter.
const receive_window_mask: u32 = 0x7 << 8;
const arbitration_owner_mask: u32 = 0x3 << 2;
const arbitration_controller_owns: u32 = 2 << 2;
const arbitration_software_owns: u32 = 1 << 2;
const arbitration_request: u32 = 1 << 16;
const arbitration_done: u32 = 1 << 17;
const pad_clock_mask: u32 = 1 << 0;
const pad_data_mask: u32 = 1 << 8;

/// AUX_SW_CONTROL's: go, how many bytes to send.
const sw_go: u32 = 1 << 0;
const sw_start_delay_mask: u32 = 0xf << 4;
const sw_bytes_shift = 16;
const sw_bytes_mask: u32 = 0x1f << sw_bytes_shift;
/// AUX_INTERRUPT_CONTROL's acknowledge of done.
const interrupt_done_ack: u32 = 1 << 1;
/// AUX_SW_STATUS's: done, the reply's time out, nothing on the socket,
/// a broken reply, how many bytes came.
const status_done: u32 = 1 << 0;
const status_timeout_state: u32 = 0x7 << 4;
const status_timeout: u32 = 1 << 7;
const status_unplugged: u32 = 1 << 9;
const status_invalid_stop: u32 = 1 << 14;
const status_no_detect: u32 = 1 << 20;
const status_invalid_high: u32 = 1 << 22;
const status_invalid_low: u32 = 1 << 23;
const status_count_shift = 24;
const status_count_mask: u32 = 0x1f;
/// AUX_SW_DATA's: reading, the byte, where in the buffer, that place not
/// moved on.
const data_read: u32 = 1 << 0;
const data_shift = 8;
const data_mask: u32 = 0xff << data_shift;
const data_index_mask: u32 = 0x1f << 16;
const data_hold_index: u32 = 1 << 31;

/// AUX_DPHY_RX_CONTROL1's wait for a reply: its length in steps, and the
/// step - 8, 16, 32 or 64 us; the most steps, and how long steps of 8 us
/// cover (twice that for 16, four times for 32).
const timeout_length_shift = 8;
const timeout_length_mask: u32 = 0x7f << timeout_length_shift;
const timeout_step_shift = 15;
const timeout_step_mask: u32 = 0x3 << timeout_step_shift;
const longest_timeout_length = 127;
const timeout_increment_us = 1016;

/// The reply's wait while repeaters on the cable may answer, and after.
pub const repeater_timeout_us = 3200;
pub const default_timeout_us = 552;

/// How long a transaction is waited for: six times as long as the engine
/// waits for its reply, six times 400 us at the least, in steps of 10.
const polling_factor = 6;
const least_polling_us = 6 * 400;
const polling_step_us = 10;

/// The commands, in the header's top four bits: I2C's write, read, a
/// write's status and keep-the-bus, DPCD's write and read.
pub const i2c_write: u32 = 0x00;
pub const i2c_read: u32 = 0x10;
pub const i2c_status: u32 = 0x20;
pub const i2c_more: u32 = 0x40;
pub const dpcd_write: u32 = 0x80;
pub const dpcd_read: u32 = 0x90;

/// A reply's answers: the channel's in its low two bits, the I2C bus's in
/// the next two.
const reply_native_mask: u32 = 0x3;
const reply_nack: u32 = 0x1;
const reply_defer: u32 = 0x2;
const reply_i2c_shift = 2;

/// The most a transaction carries.
pub const most_bytes = 16;

/// A DPCD transaction's most tries, and the wait before the next after a
/// failure but a reply not in time; an I2C packet's least tries, the
/// bus's speed its time is counted at, and the most tries its DEFERs add.
const native_tries = 32;
const retry_wait_us = 500;
const i2c_least_tries = 7;
const i2c_speed_khz = 10;
const i2c_defer_tries = 7;

/// The sink's registers read here: its receiver's capabilities (16 bytes
/// from 0), its power state (600h: 1 on, 2 asleep), and the capabilities
/// of the repeaters on the cable (10 bytes from F0000h: the revision of
/// their layout at 0, their fastest 8b/10b rate at 1 - LINK_BW_SET's
/// values - their count at 2, one bit from the top for 1 to 8, their
/// lanes at 4, and at 7 the 128b/132b rates they take, a bit each for
/// UHBR10, UHBR20 and UHBR13.5).
const dpcd_receiver_caps = 0x0;
pub const receiver_caps_bytes = 16;
const dpcd_set_power = 0x600;
const power_on: u8 = 1;
const power_asleep: u8 = 2;
const dpcd_repeater_caps = 0xF0000;
pub const repeater_caps_bytes = 10;
pub const repeater_revision_at = 0;
pub const repeater_rate_at = 1;
const repeater_count_at = 2;
pub const repeater_lanes_at = 4;
pub const repeater_uhbr_at = 7;
pub const repeater_uhbr_mask: u8 = 0x7;

/// The repeaters' mode (F0003h) and its value for transparent; where
/// they are told how many repeaters there are in all (F000Ah).
pub const dpcd_repeater_mode = 0xF0003;
pub const repeater_transparent: u8 = 0x55;
const dpcd_repeater_total = 0xF000A;

/// The sink woken: its power state read ten times at the most, a
/// millisecond apart. Its capabilities read 20 times at the most, 30 ms
/// apart.
const wake_tries = 10;
const wake_wait_us = 1000;
const caps_tries = 20;
const caps_wait_us = 30_000;

fn at(engine: dcn.Engine, offset: u32) *volatile u32 {
    return reg(engine.registers + (@as(usize, engine.block) + offset) * 4);
}

/// Where line `line`'s registers are.
pub fn padMask(line: u32) u32 {
    return pad_mask_at + line * pad_mask_stride;
}

pub fn auxControl(line: u32) u32 {
    return aux_control_at + line * aux_stride;
}

/// Line `line`'s engine set up for a connector whose hot-plug line is
/// `hot_plug` (0 for the first, none past the last), as the vendor sets
/// up each link's: watching that line, its own reads of the link's
/// status off, its receiver's window the widest allowed. Whether it is
/// on is left as it is.
pub fn initialize(engine: dcn.Engine, line: u32, hot_plug: u32) void {
    if (line >= lines) return;
    const control = at(engine, auxControl(line));
    var value = control.* & ~aux_status_read;
    if (hot_plug <= aux_hot_plug_mask >> aux_hot_plug_shift) value = (value & ~aux_hot_plug_mask) | (hot_plug << aux_hot_plug_shift);
    control.* = value;
    const receive = at(engine, aux_receive_at + line * aux_stride);
    receive.* &= ~receive_window_mask;
}

/// Line `line`'s engine's control, arbitration, status and receive
/// registers into `into`.
pub fn read(engine: dcn.Engine, line: u32, into: *[4]u32) void {
    if (line >= lines) return;
    const step = line * aux_stride;
    into.* = .{
        at(engine, aux_control_at + step).*,
        at(engine, aux_arbitration_at + step).*,
        at(engine, aux_status_at + step).*,
        at(engine, aux_receive_at + step).*,
    };
}

/// Line `line`'s pad in AUX mode and its engine on: false for a line
/// that has none, or whose engine the controller holds.
pub fn ready(engine: dcn.Engine, line: u32) bool {
    if (line >= lines) return false;
    padToAux(engine, line);
    if (!switchOn(engine, line)) return false;
    // Asked for and given back: whoever used its registers last is done.
    const arbitration = at(engine, aux_arbitration_at + line * aux_stride);
    arbitration.* |= arbitration_request;
    arbitration.* = arbitration.* & ~arbitration_request | arbitration_done;
    return true;
}

/// The pad in AUX mode, its I2C mode cleared.
fn padToAux(engine: dcn.Engine, line: u32) void {
    const mask = at(engine, padMask(line));
    if (mask.* & pad_aux_mode == 0) mask.* |= pad_aux_mode;
    const pads = at(engine, pad_control_5);
    pads.* &= ~(pad_i2c_mode_first << @intCast(line));
}

/// The engine on, reset on the way where it was off: false where the
/// controller holds it.
fn switchOn(engine: dcn.Engine, line: u32) bool {
    const arbitration = at(engine, aux_arbitration_at + line * aux_stride);
    if (arbitration.* & arbitration_owner_mask == arbitration_controller_owns) return false;
    const control = at(engine, auxControl(line));
    if (control.* & aux_enable == 0) reset(engine, line);
    return true;
}

/// Line `line`'s engine switched on and reset: its reset asked for and
/// waited for, then let go and waited for to end.
fn reset(engine: dcn.Engine, line: u32) void {
    const control = at(engine, auxControl(line));
    control.* |= aux_enable | aux_reset;
    waitFor(engine.sys, control, aux_reset_done, aux_reset_done);
    control.* &= ~aux_reset;
    waitFor(engine.sys, control, aux_reset_done, 0);
}

/// How a transaction went, the sink's answer and the bytes it sent, and
/// how many times it was sent.
pub const Reply = struct {
    result: u32 = tags.RTG_AMD_AUX_OK,
    answer: u32 = 0,
    bytes: u32 = 0,
    tries: u32 = 1,
};

/// Whether a transaction went through: replied to, and ACKed.
pub fn went(reply: Reply) bool {
    return reply.result == tags.RTG_AMD_AUX_OK and reply.answer == 0;
}

/// One transaction on line `line` by its engine: `command` (one of the
/// commands above, I2C's with `i2c_more` where the bus is kept) at
/// `address`, `data` written or read into - 16 bytes at the most, none
/// for a bare address packet.
pub fn transfer(engine: dcn.Engine, line: u32, command: u32, address: u32, data: []u8) Reply {
    if (line >= lines or data.len > most_bytes) return .{ .result = tags.RTG_AMD_AUX_UNKNOWN };
    const pads = at(engine, padMask(line));
    const masks = pads.* & (pad_clock_mask | pad_data_mask);
    pads.* &= ~(pad_clock_mask | pad_data_mask);
    defer pads.* = pads.* & ~(pad_clock_mask | pad_data_mask) | masks;
    padToAux(engine, line);
    if (!switchOn(engine, line)) return .{ .result = tags.RTG_AMD_AUX_BUSY };
    const arbitration = at(engine, aux_arbitration_at + line * aux_stride);
    arbitration.* |= arbitration_request;
    defer arbitration.* = arbitration.* & ~arbitration_request | arbitration_done;
    if (arbitration.* & arbitration_owner_mask != arbitration_software_owns) return .{ .result = tags.RTG_AMD_AUX_BUSY };

    const step = line * aux_stride;
    const status = at(engine, aux_status_at + step);
    const polling = pollingUs(engine, line);
    const interrupt = at(engine, aux_interrupt_at + step);
    interrupt.* |= interrupt_done_ack;
    if (!until(engine.sys, status, status_done, 0, polling)) {
        // A done flag that stays set starts no transaction.
        reset(engine, line);
        arbitration.* |= arbitration_request;
        if (arbitration.* & arbitration_owner_mask != arbitration_software_owns) return .{ .result = tags.RTG_AMD_AUX_BUSY };
        interrupt.* |= interrupt_done_ack;
        if (!until(engine.sys, status, status_done, 0, polling)) return .{ .result = tags.RTG_AMD_AUX_STUCK };
    }
    const writes = isWrite(command);
    const count: u32 = @intCast(data.len);
    const sent = headerBytes(count) + (if (writes) count else 0);
    const sw_control = at(engine, aux_sw_control_at + step);
    sw_control.* = sw_control.* & ~(sw_start_delay_mask | sw_bytes_mask) | sent << sw_bytes_shift;
    const data_register = at(engine, aux_data_at + step);
    // The first byte at the buffer's start, the place held to write it;
    // the rest after it.
    var value = data_register.* & ~(data_index_mask | data_read | data_mask) | data_hold_index |
        (command | (address >> 16 & 0xf)) << data_shift;
    data_register.* = value;
    value = value & ~(data_hold_index | data_mask) | (address >> 8 & 0xff) << data_shift;
    data_register.* = value;
    value = value & ~data_mask | (address & 0xff) << data_shift;
    data_register.* = value;
    if (count != 0) {
        value = value & ~data_mask | (count - 1) << data_shift;
        data_register.* = value;
    }
    if (writes) {
        for (data) |byte| {
            value = value & ~data_mask | @as(u32, byte) << data_shift;
            data_register.* = value;
        }
    }
    sw_control.* |= sw_go;

    // Nothing on the socket is said whether or not the engine got done.
    const done = until(engine.sys, status, status_done, status_done, polling);
    const found = status.*;
    if (found & status_unplugged != 0) return .{ .result = tags.RTG_AMD_AUX_UNPLUGGED };
    if (!done) return .{ .result = tags.RTG_AMD_AUX_TIMEOUT };
    const result = resultOf(found);
    if (result != tags.RTG_AMD_AUX_OK) return .{ .result = result };
    // The reply: its first byte the answer, then what was read - the
    // buffer's start, its place held, read from there on.
    const replied = found >> status_count_shift & status_count_mask;
    value = data_register.* & ~data_index_mask;
    data_register.* = value;
    value |= data_hold_index;
    data_register.* = value;
    value |= data_read;
    data_register.* = value;
    const answer = (data_register.* >> data_shift & 0xff) >> 4;
    var reply: Reply = .{ .answer = answer };
    if (answer != 0) return reply;
    const bytes = replied - 1;
    if (bytes > data.len) return .{ .result = tags.RTG_AMD_AUX_BAD_REPLY, .answer = answer };
    if (!writes) {
        for (data[0..bytes]) |*byte| byte.* = @truncate(data_register.* >> data_shift);
    }
    reply.bytes = bytes;
    return reply;
}

/// The header's bytes: the command and the address, and the length where
/// there is one.
pub fn headerBytes(count: u32) u32 {
    return if (count != 0) 4 else 3;
}

fn isWrite(command: u32) bool {
    if (command & 0x80 != 0) return command == dpcd_write;
    return command & ~i2c_more == i2c_write;
}

/// What the status says of a transaction that is done.
pub fn resultOf(status: u32) u32 {
    if (status & status_unplugged != 0) return tags.RTG_AMD_AUX_UNPLUGGED;
    if (status & (status_timeout_state | status_timeout) != 0) return tags.RTG_AMD_AUX_TIMEOUT;
    if (status & (status_invalid_stop | status_no_detect | status_invalid_high | status_invalid_low) != 0) return tags.RTG_AMD_AUX_BAD_REPLY;
    if (status >> status_count_shift & status_count_mask == 0) return tags.RTG_AMD_AUX_BAD_REPLY;
    return tags.RTG_AMD_AUX_OK;
}

/// `register`'s `bits` waited for until they read `value`, `us` at the
/// most: whether they did.
fn until(sys: *ExecBase, register: *volatile u32, bits: u32, value: u32, us: u64) bool {
    const end = sys.UptimeUs() + us;
    while (register.* & bits != value) {
        if (sys.UptimeUs() > end) return false;
        dcn.pause(sys, polling_step_us);
    }
    return true;
}

/// AUX_DPHY_RX_CONTROL1's wait for a reply of `us` microseconds: the
/// smallest step that reaches it, as many as it takes, 127 at the most.
pub fn timeoutField(us: u32) u32 {
    var step: u5 = 0;
    while (step < 3 and us > @as(u32, timeout_increment_us) << step) step += 1;
    const step_us = @as(u32, 8) << step;
    const length: u32 = @min((us + step_us - 1) / step_us, longest_timeout_length);
    return length << timeout_length_shift | @as(u32, step) << timeout_step_shift;
}

/// The microseconds AUX_DPHY_RX_CONTROL1 `field` waits for a reply.
pub fn timeoutOf(field: u32) u32 {
    const length = (field & timeout_length_mask) >> timeout_length_shift;
    const step: u5 = @intCast((field & timeout_step_mask) >> timeout_step_shift);
    return length * (@as(u32, 8) << step);
}

/// Line `line`'s engine set to wait `us` microseconds for a reply.
pub fn configureTimeout(engine: dcn.Engine, line: u32, us: u32) void {
    if (line >= lines) return;
    const control = at(engine, aux_receive_1_at + line * aux_stride);
    control.* = control.* & ~(timeout_length_mask | timeout_step_mask) | timeoutField(us);
}

/// How long a transaction on line `line` is waited for.
fn pollingUs(engine: dcn.Engine, line: u32) u64 {
    const waits = timeoutOf(at(engine, aux_receive_1_at + line * aux_stride).*);
    return @max(least_polling_us, polling_factor * @as(u64, waits));
}

/// How an EDID read over AUX went: the bytes read, whole blocks, and the
/// last transaction's result and answer.
pub const Edid = struct {
    bytes: u32 = 0,
    reply: Reply = .{},
};

/// The monitor's EDID on line `line`'s AUX channel into `into`, as many
/// blocks as it has and `into` holds.
pub fn readEdid(engine: dcn.Engine, line: u32, into: []u8) Edid {
    var read_so_far: Edid = .{};
    const room: u32 = @intCast(into.len / i2c.block_bytes);
    if (room == 0) return read_so_far;
    read_so_far.reply = readBlock(engine, line, 0, into[0..i2c.block_bytes]);
    if (read_so_far.reply.result != tags.RTG_AMD_AUX_OK or read_so_far.reply.answer != 0) return read_so_far;
    read_so_far.bytes = i2c.block_bytes;
    const blocks = @min(room, 1 + @as(u32, into[126]));
    var block: u32 = 1;
    while (block < blocks) : (block += 1) {
        const place = block * i2c.block_bytes;
        read_so_far.reply = readBlock(engine, line, block, into[place..][0..i2c.block_bytes]);
        if (read_so_far.reply.result != tags.RTG_AMD_AUX_OK or read_so_far.reply.answer != 0) break;
        read_so_far.bytes += i2c.block_bytes;
    }
    return read_so_far;
}

/// Block `block` into `into`: the segment where past the second, the
/// offset, then the block 16 bytes at a time, the bus kept throughout and
/// let go at the end; tried again where its bytes do not sum to 0.
fn readBlock(engine: dcn.Engine, line: u32, block: u32, into: *[i2c.block_bytes]u8) Reply {
    var reply: Reply = .{};
    var tried: u32 = 0;
    while (tried < 3) : (tried += 1) {
        reply = readBlockOnce(engine, line, block, into);
        if (reply.result != tags.RTG_AMD_AUX_OK or reply.answer != 0) return reply;
        if (i2c.sum(into) == 0) return reply;
        reply.result = tags.RTG_AMD_AUX_BAD_REPLY;
    }
    return reply;
}

fn readBlockOnce(engine: dcn.Engine, line: u32, block: u32, into: *[i2c.block_bytes]u8) Reply {
    var segment = [1]u8{@intCast(block / 2)};
    var offset = [1]u8{if (block % 2 == 0) 0 else i2c.block_bytes};
    // The bus let go at the end, by a bare packet of the last message's
    // kind without keeping it.
    var none: [0]u8 = .{};
    defer _ = i2cPacket(engine, line, i2c_read, 0x50, &none);
    if (segment[0] != 0) {
        const reply = message(engine, line, 0x30, false, &segment);
        if (reply.result != tags.RTG_AMD_AUX_OK or reply.answer != 0) return reply;
    }
    const reply = message(engine, line, 0x50, false, &offset);
    if (reply.result != tags.RTG_AMD_AUX_OK or reply.answer != 0) return reply;
    return message(engine, line, 0x50, true, into);
}

/// One I2C message over AUX, the bus kept: a bare address packet, then
/// `bytes` 16 at a time - a short reply asked on from where it ended.
fn message(engine: dcn.Engine, line: u32, address: u32, reading: bool, bytes: []u8) Reply {
    const command = (if (reading) i2c_read else i2c_write) | i2c_more;
    var none: [0]u8 = .{};
    var reply = i2cPacket(engine, line, command, address, &none);
    if (reply.result != tags.RTG_AMD_AUX_OK or reply.answer != 0) return reply;
    var done: usize = 0;
    while (done < bytes.len) {
        const piece = bytes[done..][0..@min(most_bytes, bytes.len - done)];
        reply = i2cPacket(engine, line, command, address, piece);
        if (reply.result != tags.RTG_AMD_AUX_OK or reply.answer != 0) return reply;
        // A write is taken whole; a read is as long as the reply.
        const took: usize = if (reading) reply.bytes else piece.len;
        if (took == 0) return .{ .result = tags.RTG_AMD_AUX_BAD_REPLY };
        done += took;
    }
    return reply;
}

/// A transaction of the sink's own registers (its DPCD), asked again
/// until it is ACKed whole: 32 times at the most, half a millisecond
/// apart but after a reply that did not come in time. An ACK that brings
/// fewer bytes than asked, or a write taken in part, is no end. Where
/// none went through, the first failure is what is returned.
pub fn native(engine: dcn.Engine, line: u32, command: u32, address: u32, data: []u8) Reply {
    var first: Reply = .{};
    var last: Reply = .{};
    var tried: u32 = 0;
    while (tried < native_tries) : (tried += 1) {
        if (tried != 0 and last.result != tags.RTG_AMD_AUX_TIMEOUT) dcn.pause(engine.sys, retry_wait_us);
        last = transfer(engine, line, command, address, data);
        if (last.result == tags.RTG_AMD_AUX_STUCK) {
            last.tries = tried + 1;
            return last;
        }
        if (went(last)) {
            const whole = if (isWrite(command)) last.bytes == 0 else last.bytes == data.len;
            if (whole) {
                last.tries = tried + 1;
                return last;
            }
            last.result = tags.RTG_AMD_AUX_PROTOCOL;
        }
        if (tried == 0) first = last;
    }
    first.tries = native_tries;
    return first;
}

/// The tries an I2C packet of `length` bytes is given: seven at the
/// least, or as many as the bus takes at 10 kHz to move them - a start,
/// the address, the bytes and a stop - over the time of a try: its
/// request and reply on the AUX channel at 1 MHz (each a precharge, a
/// sync, a stop and the command; the request's address and length, the
/// reply's pad; a write's bytes going, a read's coming) and the wait
/// after it.
pub fn i2cTries(command: u32, length: u32) u32 {
    const writes = command & i2c_read == 0;
    const request_us = 10 + 20 + 4 + 4 + 20 + 8 + (if (writes) length * 8 else 0);
    const reply_us = 10 + 20 + 4 + 4 + 4 + (if (writes) 0 else length * 8);
    const bus_us = ((1 + 9 + length * 9 + 1) * 1000 + i2c_speed_khz - 1) / i2c_speed_khz;
    const each_us = request_us + reply_us + retry_wait_us;
    return @max(i2c_least_tries, (bus_us + each_us - 1) / each_us);
}

/// One I2C packet over AUX, asked again as the sink needs: the channel's
/// DEFER waited out half a millisecond; the bus's too, each adding a try,
/// seven at the most, and a write then asked on by its status - as one
/// the bus ACKed in part is; a reply that could not be read, or the
/// channel held, asked again at once. A NACK, no reply in time or nothing
/// on the socket is the end, and so is the last try.
fn i2cPacket(engine: dcn.Engine, line: u32, command: u32, address: u32, data: []u8) Reply {
    const most = i2cTries(command, @intCast(data.len));
    var request = command;
    var status_bytes: [most_bytes]u8 = undefined;
    var bus_defers: u32 = 0;
    var sent: u32 = 0;
    var reply: Reply = .{};
    while (sent < most + bus_defers) {
        const asking_status = request & ~i2c_more == i2c_status;
        reply = transfer(engine, line, request, address, if (asking_status) status_bytes[0..data.len] else data);
        sent += 1;
        if (reply.result == tags.RTG_AMD_AUX_BAD_REPLY or reply.result == tags.RTG_AMD_AUX_BUSY) continue;
        if (reply.result != tags.RTG_AMD_AUX_OK) break;
        const channel = reply.answer & reply_native_mask;
        if (channel == reply_defer) {
            dcn.pause(engine.sys, retry_wait_us);
            continue;
        }
        if (channel != 0) break;
        const bus = reply.answer >> reply_i2c_shift & reply_native_mask;
        if (bus == reply_defer) {
            if (bus_defers < i2c_defer_tries) bus_defers += 1;
            dcn.pause(engine.sys, retry_wait_us);
            request = statusOf(request);
            continue;
        }
        if (bus != 0) break;
        // A write ACKed with a byte took that many: asked on by its status.
        const write_in_part = (isWrite(command) or asking_status) and reply.bytes != 0;
        if (!write_in_part) break;
        request = statusOf(request);
    }
    reply.tries = sent;
    return reply;
}

/// The request that asks after a write's status in place of `request`,
/// the bus kept as it was; a read's stays as it is.
pub fn statusOf(request: u32) u32 {
    if (request & ~i2c_more != i2c_write) return request;
    return request & i2c_more | i2c_status;
}

/// What the sink and the repeaters on its cable can do, as
/// `readCapabilities` found it: the receiver's capabilities and the last
/// reply to their read, the repeaters', and how many transactions it
/// took over how many microseconds.
pub const Capabilities = struct {
    reply: Reply = .{},
    receiver: [receiver_caps_bytes]u8 = @splat(0),
    repeaters: [repeater_caps_bytes]u8 = @splat(0),
    tries: u32 = 0,
    us: u64 = 0,
};

/// The sink's capabilities and those of the repeaters on its cable,
/// read on line `line` as a sink just found needs: see the file's head.
pub fn readCapabilities(engine: dcn.Engine, line: u32, into: *Capabilities) void {
    const start = engine.sys.UptimeUs();
    defer into.us = engine.sys.UptimeUs() - start;
    configureTimeout(engine, line, repeater_timeout_us);
    const repeaters_read = readRepeaters(engine, line, into);
    if (!went(repeaters_read)) {
        into.reply = repeaters_read;
        if (repeaters_read.result == tags.RTG_AMD_AUX_STUCK) return;
        if (!wake(engine, line, into)) return;
        _ = readRepeaters(engine, line, into);
    }
    if (repeaters(&into.repeaters) != 0) makeTransparent(engine, line, into);
    var tried: u32 = 0;
    while (tried < caps_tries) : (tried += 1) {
        dcn.pause(engine.sys, caps_wait_us);
        into.reply = native(engine, line, dpcd_read, dpcd_receiver_caps, &into.receiver);
        into.tries += into.reply.tries;
        if (went(into.reply) or into.reply.result == tags.RTG_AMD_AUX_STUCK) break;
    }
    if (!went(into.reply)) into.receiver = @splat(0);
    if (repeaters(&into.repeaters) == 0) configureTimeout(engine, line, default_timeout_us);
}

/// The repeaters' capabilities into `into`, left all 0 where their read
/// did not go through: its reply.
fn readRepeaters(engine: dcn.Engine, line: u32, into: *Capabilities) Reply {
    const reply = native(engine, line, dpcd_read, dpcd_repeater_caps, &into.repeaters);
    into.tries += reply.tries;
    if (!went(reply)) into.repeaters = @splat(0);
    return reply;
}

/// The repeaters `into` names put in transparent mode, and told how many
/// there are in all: see the file's head.
fn makeTransparent(engine: dcn.Engine, line: u32, into: *Capabilities) void {
    var mode = [1]u8{repeater_transparent};
    into.tries += native(engine, line, dpcd_write, dpcd_repeater_mode, &mode).tries;
    var total = [1]u8{into.repeaters[repeater_count_at]};
    into.tries += native(engine, line, dpcd_write, dpcd_repeater_total, &total).tries;
}

/// How many repeaters the capabilities say are on the cable: their count
/// one bit from the top for 1 to 8, with 1 to 4 lanes; 0 for none, or
/// for capabilities that do not add up.
pub fn repeaters(caps: *const [repeater_caps_bytes]u8) u32 {
    const count_bit = caps[repeater_count_at];
    if (count_bit == 0 or count_bit & (count_bit - 1) != 0) return 0;
    const lanes = caps[repeater_lanes_at];
    if (lanes == 0 or lanes > 4) return 0;
    return 8 - @as(u32, @ctz(count_bit));
}

/// The sink's AUX channel woken: its power state read until a read goes
/// through, ten times at the most, a millisecond's wait after each that
/// failed or found it asleep. Where none went through, false - the sink
/// told on and then asleep, `into.reply` the last read's reply; a stuck
/// engine is false at once.
fn wake(engine: dcn.Engine, line: u32, into: *Capabilities) bool {
    var state = [1]u8{0};
    var tried: u32 = 0;
    while (tried < wake_tries) {
        into.reply = native(engine, line, dpcd_read, dpcd_set_power, &state);
        into.tries += into.reply.tries;
        if (into.reply.result == tags.RTG_AMD_AUX_STUCK) return false;
        const answered = went(into.reply);
        if (!answered or state[0] == power_asleep) {
            dcn.pause(engine.sys, wake_wait_us);
            tried += 1;
        }
        if (answered) return true;
    }
    const last = into.reply;
    var on = [1]u8{power_on};
    into.tries += native(engine, line, dpcd_write, dpcd_set_power, &on).tries;
    var asleep = [1]u8{power_asleep};
    into.tries += native(engine, line, dpcd_write, dpcd_set_power, &asleep).tries;
    into.reply = last;
    return false;
}

/// Whether an answer is a DEFER, of the channel or of the bus.
pub fn defers(answer: u32) bool {
    return answer & reply_native_mask == reply_defer or (answer >> reply_i2c_shift) & reply_native_mask == reply_defer;
}

/// Whether an answer is a NACK, of the channel or of the bus.
pub fn nacks(answer: u32) bool {
    return answer & reply_native_mask == reply_nack or (answer >> reply_i2c_shift) & reply_native_mask == reply_nack;
}

/// `register` waited for until its `bits` read `value`, 11 times a
/// microsecond's wait at the most, as long as the engine's reset takes.
fn waitFor(sys: *ExecBase, register: *volatile u32, bits: u32, value: u32) void {
    var tries: u32 = 0;
    while (tries < 11 and register.* & bits != value) : (tries += 1) dcn.pause(sys, 1);
}

test "a transaction's header and how its end reads" {
    const testing = @import("std").testing;
    try testing.expectEqual(@as(u32, 3), headerBytes(0));
    try testing.expectEqual(@as(u32, 4), headerBytes(16));
    try testing.expect(isWrite(dpcd_write));
    try testing.expect(!isWrite(dpcd_read));
    try testing.expect(isWrite(i2c_write | i2c_more));
    try testing.expect(!isWrite(i2c_read | i2c_more));
    // Nothing on the socket wins over every other bit.
    try testing.expectEqual(tags.RTG_AMD_AUX_UNPLUGGED, resultOf(status_done | status_unplugged | status_timeout));
    try testing.expectEqual(tags.RTG_AMD_AUX_TIMEOUT, resultOf(status_done | status_timeout));
    try testing.expectEqual(tags.RTG_AMD_AUX_BAD_REPLY, resultOf(status_done | status_no_detect | 1 << status_count_shift));
    try testing.expectEqual(tags.RTG_AMD_AUX_BAD_REPLY, resultOf(status_done));
    try testing.expectEqual(tags.RTG_AMD_AUX_OK, resultOf(status_done | 17 << status_count_shift));
}

test "an answer's DEFER and NACK, of the channel and of the bus" {
    const testing = @import("std").testing;
    try testing.expect(defers(0x2));
    try testing.expect(defers(0x8));
    try testing.expect(!defers(0x0));
    try testing.expect(nacks(0x1));
    try testing.expect(nacks(0x4));
    try testing.expect(!nacks(0x8));
}

test "a reply's wait, its I2C tries, a write's status and the repeaters' count" {
    const testing = @import("std").testing;
    // 3.2 ms is 100 steps of 32 us; 552 us 69 of 8; past 64 us * 127 the most.
    try testing.expectEqual(@as(u32, 100 << timeout_length_shift | 2 << timeout_step_shift), timeoutField(repeater_timeout_us));
    try testing.expectEqual(@as(u32, 69 << timeout_length_shift), timeoutField(default_timeout_us));
    try testing.expectEqual(@as(u32, 1016), timeoutOf(timeoutField(1016)));
    try testing.expectEqual(@as(u32, 1024), timeoutOf(timeoutField(1017)));
    try testing.expectEqual(@as(u32, 127 * 64), timeoutOf(timeoutField(100_000)));
    try testing.expectEqual(@as(u32, 3200), timeoutOf(timeoutField(repeater_timeout_us)));
    // A bare packet and a byte's write take seven; 16 bytes read take 22.
    try testing.expectEqual(@as(u32, 7), i2cTries(i2c_write | i2c_more, 0));
    try testing.expectEqual(@as(u32, 7), i2cTries(i2c_write | i2c_more, 1));
    try testing.expectEqual(@as(u32, 22), i2cTries(i2c_read | i2c_more, 16));
    try testing.expectEqual(i2c_status | i2c_more, statusOf(i2c_write | i2c_more));
    try testing.expectEqual(i2c_status, statusOf(i2c_write));
    try testing.expectEqual(i2c_read | i2c_more, statusOf(i2c_read | i2c_more));
    var caps: [repeater_caps_bytes]u8 = @splat(0);
    try testing.expectEqual(@as(u32, 0), repeaters(&caps));
    caps[repeater_count_at] = 0x80;
    try testing.expectEqual(@as(u32, 0), repeaters(&caps));
    caps[repeater_lanes_at] = 4;
    try testing.expectEqual(@as(u32, 1), repeaters(&caps));
    caps[repeater_count_at] = 0x01;
    try testing.expectEqual(@as(u32, 8), repeaters(&caps));
    caps[repeater_count_at] = 0x81;
    try testing.expectEqual(@as(u32, 0), repeaters(&caps));
}

test "each line's registers are a step on" {
    const testing = @import("std").testing;
    try testing.expectEqual(@as(u32, 0x28d0), padMask(0));
    try testing.expectEqual(@as(u32, 0x28e0), padMask(4));
    try testing.expectEqual(@as(u32, 0x1f50), auxControl(0));
    try testing.expectEqual(@as(u32, 0x1f6c), auxControl(1));
}
