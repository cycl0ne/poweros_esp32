// SPDX-License-Identifier: MPL-2.0
//! The display's clocks: its mailbox to the device's power manager, the
//! manager's table of clock levels, and the clocks running now.
//!
//! **The mailbox** is the display's own three registers in the power
//! manager's second segment - the message, its argument, and the answer
//! - beside the ones amdgpu.resource sends its messages through, and
//! written by nothing else, so it needs no lock shared with the resource.
//! The answer reads 0 while the manager is busy with a message; a
//! message is sent once it reads anything else: the answer cleared, the
//! argument written - a clock's messages take it in MHz - then the
//! message, and the answer waited for again. What the manager hands back
//! is in the argument register. 1 is done; 0xFF failed, 0xFE a message
//! it does not know, 0xFD one it refuses before something else is done,
//! 0xFC one it refuses while it is busy.
//!
//! **The table of levels** (`TABLE_DPMCLOCKS`) is copied by the manager
//! into memory the device reaches, at an address told it in two halves
//! first: a piece of the device's memory, taken for the copy and given
//! back after.
//!
//! **The clocks running now** are divided from one PLL of the device's
//! clock generator, whose multiplier of a 48 MHz reference the generator
//! holds (`CLK1_CLK_PLL_REQ`, 8 bits whole and 16 bits of fraction); the
//! display clock is that PLL's frequency divided by the divider the
//! engine's own clock block reads back (`DENTIST_DISPCLK_CNTL`'s read
//! divider), named by a number that stands for a divider counted in
//! quarters. The manager sets the dividers itself and leaves the fields a
//! driver writes them through at 0, and the pipes' clock's divider is not
//! read back: what that clock runs at is what the manager answered when it
//! was set (`clocks.zig`). The fabric's clock is the manager's to answer
//! (GetFclkFrequency).
//!
//! **The DP reference clock** (`dpReferenceKhz`) is 600 MHz from the
//! generator's system PLL, which the DP DTOs divide - a DisplayPort
//! pipe's pixel clock and the clock the samples are counted out by. Where
//! the generator spreads that PLL (its spread spectrum on), the clock is
//! spread down by the step its second clock's bypass names - 0.375 % for
//! the last three of its five, none for the first two - and runs on
//! average half the step below 600 MHz, which is what a DTO dividing it
//! is told it is: the pixels and the samples come out at their own rate.
//!
//! **What the display asks** (`ask`, `clocks.zig`): the least the display
//! controller's clock runs at, and runs at in deep sleep, the display clock
//! and the pipes' clock, each in MHz; that it is in use, with no idle
//! optimization, and that the engine's deeper power states are not to be
//! entered (`useDisplay`); and the watermark sets the manager picks by the
//! controller's clock (`sendRanges`, `TABLE_WATERMARKS`), copied from
//! memory the device reaches as the table of levels is copied into it.
//!
//! Nothing here is sent unless asked for: the board's controls
//! (RTGCTRL_AMD_*) ask, which `C:test/Gpu CLOCKS` does with the watchdog
//! armed, and the clocks are asked as the board lights its planes.

const sdk = @import("sdk");
const exec = sdk.exec;
const amdgpu = sdk.resources.amdgpu;
const reg = sdk.hardware.mmio.reg;
const rtg = sdk.rtg;
const err = rtg.errors;
const ExecBase = sdk.interface.exec.ExecBase;
const AMDGPUBase = sdk.interface.amdgpu.AMDGPUBase;
const dcn = @import("dcn.zig");

/// The mailbox's registers, counted in 32-bit words from the power
/// manager's second address.
const manager_segment = 1;
const mailbox_message = 0x283;
const mailbox_argument = 0x293;
const mailbox_answer = 0x29b;

/// The answers.
pub const ANSWER_BUSY: u32 = 0x00;
pub const ANSWER_DONE: u32 = 0x01;

/// The messages sent.
const message_version: u32 = 0x02;
const message_address_high: u32 = 0x0e;
const message_address_low: u32 = 0x0f;
const message_table_out: u32 = 0x10;
/// The display clock and the pipes' clock set, and the least the display
/// controller's clock may run at: each in MHz, answered with the clock
/// set.
pub const message_display_clock: u32 = 0x04;
pub const message_pipes_clock: u32 = 0x06;
pub const message_least_controller_clock: u32 = 0x07;
/// The least the display controller's clock falls to in deep sleep, in MHz.
pub const message_deep_sleep_clock: u32 = 0x08;
/// The fabric's clock now, answered in MHz.
const message_fabric_clock: u32 = 0x0a;
/// A table copied from the memory told to the manager.
const message_table_in: u32 = 0x11;
/// The display's idle optimizations - none while it is in use - and which
/// of the engine's deeper power states may be entered: none for 0.
const message_idle: u32 = 0x12;
const message_deeper_states: u32 = 0x15;

/// The manager's tables, by their numbers - its watermark sets and its
/// table of clock levels - and what the memory one is copied into or from
/// starts on: a page, as the manager's tables are handed it.
const table_watermarks: u32 = 1;
const table_levels: u32 = 4;
const table_alignment: u32 = 4096;

/// How long an answer is waited for, and how often it is looked at.
const answer_most_us: u64 = 2_000_000;
const answer_step_us: u32 = 10;

/// The PLL's multiplier, in the clock generator's first segment, and the
/// reference it multiplies.
const pll_request = 0x237;
const pll_whole_mask: u32 = 0x1ff;
const pll_fraction_shift = 16;
const reference_khz: u64 = 48_000;
/// How far past its first address the generator's register is.
const generator_reach: u64 = 0x240;

/// The DP reference clock, in kHz; in the generator's first segment, its
/// second clock's bypass and the system PLL's spread spectrum; and the
/// step of spread each of the bypass's five selects names, in thousandths
/// of a percent.
const dp_reference_khz: u32 = 600_000;
const bypass_control = 0x29c;
const bypass_select_mask: u32 = 0x7;
const system_pll_spread = 0x464b;
const spread_on: u32 = 1 << 13;
const spread_steps = [_]u32{ 0, 0, 375, 375, 375 };

/// The engine's dividers: the display clock's as it runs, read back in
/// bits 14-8.
const dentist = 0x64;
const divider_mask: u32 = 0x7f;
const read_divider_shift = 8;

/// The manager's table, as it copies it out (all little-endian): its
/// clocks per level, then the data fabric's states, then the counts.
const Table = extern struct {
    dcf: [8]u32,
    disp: [8]u32,
    dpp: [8]u32,
    soc: [8]u32,
    video: [8]u32,
    decode: [8]u32,
    soc_voltage: [8]u32,
    fabric: [4]extern struct {
        fabric_mhz: u32,
        memory_mhz: u32,
        voltage: u32,
        ratio: u8,
        spare: [3]u8,
    },
    dcf_count: u8,
    disp_count: u8,
    soc_count: u8,
    video_count: u8,
    fabric_count: u8,
    spare: [3]u8,
    min_graphics: u32,
    max_graphics: u32,
};

comptime {
    // As the manager lays it out.
    if (@sizeOf(Table) != 7 * 8 * 4 + 4 * 16 + 8 + 8) @compileError("the manager's table is laid out otherwise");
}

/// The manager's watermark sets (`Watermarks_t`): for the SoC's clock and
/// for the display controller's, four ranges each, each naming the set
/// (`setting`, A to D) the hub reads within it - a range of the clock,
/// and one the manager calls the memory's, which it compares with the
/// display controller's clock in the rows for that clock - and the
/// latency the set is for (`kind`, 0 the memory clock's change).
const WatermarkRow = extern struct {
    min_clock: u16,
    max_clock: u16,
    min_memory: u16,
    max_memory: u16,
    setting: u8,
    kind: u8,
    padding: [2]u8 = .{ 0, 0 },
};

const Watermarks = extern struct {
    rows: [2][4]WatermarkRow,
    padding: [7]u32 = @splat(0),
};

/// The rows by clock, and the latency a set is for.
const rows_soc = 0;
const rows_controller = 1;
const kind_memory_change: u8 = 0;

comptime {
    if (@sizeOf(Watermarks) != 2 * 4 * 12 + 7 * 4) @compileError("the manager's watermark table is laid out otherwise");
}

/// Where the mailbox and the clock generator are: the register window as
/// the machine reaches it, and each one's first register in 32-bit words
/// into it - 0 for one the device's table does not name.
pub const Mailbox = struct {
    registers: usize = 0,
    manager: u32 = 0,
    generator: u32 = 0,
};

/// The mailbox of the device behind `engine`, and its clock generator,
/// as the device's table places them. The manager's place is the one
/// amdgpu.resource's own mailbox is counted from, which is where the
/// display's registers are; a table that places either outside the
/// device's registers names nothing.
pub fn find(engine: dcn.Engine) Mailbox {
    var info: amdgpu.GPUInfo = .{};
    if (!engine.gpu.GetGPUInfo(&info)) return .{};
    var mailbox: Mailbox = .{ .registers = engine.registers };
    var block: amdgpu.GPUBlock = .{};
    if (engine.gpu.FindGPUBlock(amdgpu.GPUBLOCK_POWER, 0, &block) and block.count > manager_segment) {
        const end = (@as(u64, block.addresses[manager_segment]) + mailbox_answer + 1) * 4;
        if (end <= info.registers_bytes) mailbox.manager = block.addresses[manager_segment];
    }
    if (engine.gpu.FindGPUBlock(amdgpu.GPUBLOCK_CLOCKS, 0, &block) and block.count > 0) {
        const end = (@as(u64, block.addresses[0]) + generator_reach) * 4;
        if (end <= info.registers_bytes) mailbox.generator = block.addresses[0];
    }
    return mailbox;
}

/// What a message was answered with: the answer, and what the manager
/// handed back.
pub const Answer = struct { answer: u32, value: u32 };

/// `message` sent with `argument`: what the manager answered, or null
/// where there is no mailbox, or it did not take the last message, or
/// this one, in time.
pub fn send(sys: *ExecBase, mailbox: Mailbox, message: u32, argument: u32) ?Answer {
    if (mailbox.manager == 0) return null;
    const at = mailbox.registers + @as(usize, mailbox.manager) * 4;
    if (!answered(sys, at)) return null;
    reg(at + mailbox_answer * 4).* = ANSWER_BUSY;
    reg(at + mailbox_argument * 4).* = argument;
    reg(at + mailbox_message * 4).* = message;
    if (!answered(sys, at)) return null;
    return .{
        .answer = reg(at + mailbox_answer * 4).*,
        .value = reg(at + mailbox_argument * 4).*,
    };
}

/// Whether the answer register reads other than busy within the time an
/// answer is waited for, by the machine's clock.
fn answered(sys: *ExecBase, at: usize) bool {
    const until = sys.UptimeUs() + answer_most_us;
    while (reg(at + mailbox_answer * 4).* == ANSWER_BUSY) {
        if (sys.UptimeUs() > until) return false;
        dcn.pause(sys, answer_step_us);
    }
    return true;
}

/// The manager's firmware version, as RTGCTRL_AMD_FIRMWARE answers it.
pub fn version(sys: *ExecBase, mailbox: Mailbox) isize {
    const answer = send(sys, mailbox, message_version, 0) orelse return err.RTGERR_TIMEOUT;
    if (answer.answer != ANSWER_DONE) return err.RTGERR_IO;
    return answer.value;
}

/// `clocks` filled in, as RTGCTRL_AMD_CLOCKS answers it.
pub fn clocks(engine: dcn.Engine, mailbox: Mailbox, into: *rtg.tags.RtgAmdClocks) isize {
    const sys = engine.sys;
    into.* = .{};
    readRunning(engine, mailbox, into);
    const firmware = version(sys, mailbox);
    if (firmware < 0) return firmware;
    into.firmware = @intCast(firmware);

    var memory: amdgpu.GPUMemory = .{};
    if (!engine.gpu.AllocGPUMemory(@sizeOf(Table), table_alignment, &memory)) return err.RTGERR_NO_MEMORY;
    defer engine.gpu.FreeGPUMemory(&memory);
    const table: *volatile Table = @ptrFromInt(@as(usize, @intCast(memory.cpu)));
    const bytes: [*]volatile u8 = @ptrCast(table);
    for (0..@sizeOf(Table)) |index| bytes[index] = 0;
    const steps = [_]struct { message: u32, argument: u32 }{
        .{ .message = message_address_high, .argument = @truncate(memory.device >> 32) },
        .{ .message = message_address_low, .argument = @truncate(memory.device) },
        .{ .message = message_table_out, .argument = table_levels },
    };
    for (steps) |step| {
        const answer = send(sys, mailbox, step.message, step.argument) orelse return err.RTGERR_TIMEOUT;
        into.answer = answer.answer;
        into.message = step.message;
        if (answer.answer != ANSWER_DONE) return err.RTGERR_IO;
    }
    const copy: Table = table.*;
    into.dcf_count = @min(copy.dcf_count, rtg.tags.RTG_AMD_LEVELS);
    into.disp_count = @min(copy.disp_count, rtg.tags.RTG_AMD_LEVELS);
    into.soc_count = @min(copy.soc_count, rtg.tags.RTG_AMD_LEVELS);
    into.fabric_count = @min(copy.fabric_count, rtg.tags.RTG_AMD_FABRIC_STATES);
    into.dcf_mhz = copy.dcf;
    into.disp_mhz = copy.disp;
    into.dpp_mhz = copy.dpp;
    into.soc_mhz = copy.soc;
    into.soc_voltage = copy.soc_voltage;
    for (copy.fabric, 0..) |state, index| {
        into.fabric_mhz[index] = state.fabric_mhz;
        into.memory_mhz[index] = state.memory_mhz;
        into.fabric_voltage[index] = state.voltage;
        into.fabric_ratio[index] = state.ratio;
    }
    return err.RTGERR_OK;
}

/// The clock `message` sets asked for `khz`, in MHz rounded up, as the
/// manager takes it: the MHz it answers it set, or null where it did not
/// answer or refused.
pub fn ask(sys: *ExecBase, mailbox: Mailbox, message: u32, khz: u32) ?u32 {
    const answer = send(sys, mailbox, message, (khz + 999) / 1000) orelse return null;
    if (answer.answer != ANSWER_DONE) return null;
    return answer.value;
}

/// The manager told the display is in use - no idle optimization - and
/// that the engine's deeper power states are not to be entered: whether
/// it took both.
pub fn useDisplay(sys: *ExecBase, mailbox: Mailbox) bool {
    for ([_]u32{ message_idle, message_deeper_states }) |message| {
        const answer = send(sys, mailbox, message, 0) orelse return false;
        if (answer.answer != ANSWER_DONE) return false;
    }
    return true;
}

/// The watermark sets the manager picks by the display controller's clock,
/// as the vendor's driver hands them over: set A up to the clock's first
/// level, B above it to the second, C to the third, D above; the SoC's
/// rows all set A. `levels` are the controller clock's first four levels,
/// in MHz. Whether the manager took the table.
pub fn sendRanges(engine: dcn.Engine, mailbox: Mailbox, levels: [4]u32) bool {
    const table = rangesOf(levels);
    var memory: amdgpu.GPUMemory = .{};
    if (!engine.gpu.AllocGPUMemory(@sizeOf(Watermarks), table_alignment, &memory)) return false;
    defer engine.gpu.FreeGPUMemory(&memory);
    const into: *volatile Watermarks = @ptrFromInt(@as(usize, @intCast(memory.cpu)));
    into.* = table;
    sdk.hardware.barrier.full();
    const steps = [_]struct { message: u32, argument: u32 }{
        .{ .message = message_address_high, .argument = @truncate(memory.device >> 32) },
        .{ .message = message_address_low, .argument = @truncate(memory.device) },
        .{ .message = message_table_in, .argument = table_watermarks },
    };
    for (steps) |step| {
        const answer = send(engine.sys, mailbox, step.message, step.argument) orelse return false;
        if (answer.answer != ANSWER_DONE) return false;
    }
    return true;
}

/// The watermark table `sendRanges` hands over.
fn rangesOf(levels: [4]u32) Watermarks {
    const none: WatermarkRow = .{ .min_clock = 0, .max_clock = 0, .min_memory = 0, .max_memory = 0, .setting = 0, .kind = 0 };
    var table: Watermarks = .{ .rows = .{ @splat(none), @splat(none) } };
    for (0..4) |set| {
        table.rows[rows_controller][set] = .{
            .min_clock = 0,
            .max_clock = 0xffff,
            .min_memory = if (set == 0) 0 else @intCast(@min(0xffff, levels[set - 1] + 1)),
            .max_memory = if (set == 3) 0xffff else @intCast(@min(0xffff, levels[set])),
            .setting = @intCast(set),
            .kind = kind_memory_change,
        };
    }
    table.rows[rows_soc][0] = .{ .min_clock = 0, .max_clock = 0xffff, .min_memory = 0, .max_memory = 0xffff, .setting = 0, .kind = 0 };
    return table;
}

/// The fabric's clock now, in MHz, as the manager answers it: 0 where it
/// did not.
pub fn fabricNow(sys: *ExecBase, mailbox: Mailbox) u32 {
    const answer = send(sys, mailbox, message_fabric_clock, 0) orelse return 0;
    return if (answer.answer == ANSWER_DONE) answer.value else 0;
}

/// The highest of a clock's levels.
pub fn top(levels: []const u32) u32 {
    var highest: u32 = 0;
    for (levels) |level| highest = @max(highest, level);
    return highest;
}

/// The clocks running now into `into`: the PLL's frequency from the
/// generator, and the display clock from the divider the engine reads
/// back. Read only; nothing where the generator is not known.
pub fn readRunning(engine: dcn.Engine, mailbox: Mailbox, into: *rtg.tags.RtgAmdClocks) void {
    if (mailbox.generator == 0) return;
    const request = reg(engine.registers + (@as(usize, mailbox.generator) + pll_request) * 4).*;
    into.pll_khz = pllKhz(request);
    const dividers = reg(engine.registers + (@as(usize, engine.clocks) + dentist) * 4).*;
    into.disp_khz = dividedKhz(into.pll_khz, dividers >> read_divider_shift & divider_mask);
}

/// The display's DP reference clock in kHz as the DP DTOs divide it, as
/// the file's header says: 600 MHz, less half the step of its spread
/// where the generator spreads it (`spreadKhz`). 600 MHz where the
/// generator is not known or its spread's register is past the device's
/// registers. Read only.
pub fn dpReferenceKhz(engine: dcn.Engine, mailbox: Mailbox) u32 {
    if (mailbox.generator == 0) return dp_reference_khz;
    var info: amdgpu.GPUInfo = .{};
    if (!engine.gpu.GetGPUInfo(&info)) return dp_reference_khz;
    if ((@as(u64, mailbox.generator) + system_pll_spread + 1) * 4 > info.registers_bytes) return dp_reference_khz;
    const spread = reg(engine.registers + (@as(usize, mailbox.generator) + system_pll_spread) * 4).*;
    const bypass = reg(engine.registers + (@as(usize, mailbox.generator) + bypass_control) * 4).*;
    return spreadKhz(dp_reference_khz, spread & spread_on != 0, bypass & bypass_select_mask);
}

/// `clock_khz` at the average a spread down leaves it: less half the
/// step the bypass's `select` names where the spread is `on`, rounded
/// down as the clock is counted; as it is where the spread is off or the
/// select names no step.
pub fn spreadKhz(clock_khz: u32, on: bool, select: u32) u32 {
    if (!on or select >= spread_steps.len) return clock_khz;
    // Half a step in thousandths of a percent is the step over 200 000.
    const below = (@as(u64, clock_khz) * spread_steps[select] + 199_999) / 200_000;
    return clock_khz - @as(u32, @intCast(below));
}

/// The PLL's frequency in kHz from its request register: the reference
/// times the multiplier, its fraction in 16 bits.
pub fn pllKhz(request: u32) u32 {
    const whole: u64 = request & pll_whole_mask;
    const fraction: u64 = request >> pll_fraction_shift;
    return @intCast((whole * reference_khz) + (fraction * reference_khz >> 16));
}

/// A clock in kHz divided from `pll_khz` by the divider the number `id`
/// stands for, in quarters: from 0x08 up in quarters from 2, from 0x40 in
/// halves from 16, from 0x60 in wholes from 32, and from 0x7E in steps of
/// 66 from 62 - which makes 0x7F 128. A number below 0x08 is taken as
/// 0x08, one above 0x7F as 0x7F, as the engine takes them.
pub fn dividedKhz(pll_khz: u32, id: u32) u32 {
    const number: u32 = @min(@max(id, 0x08), 0x7f);
    const quarters: u64 = if (number < 0x40)
        8 + (number - 0x08)
    else if (number < 0x60)
        64 + (number - 0x40) * 2
    else if (number < 0x7e)
        128 + (number - 0x60) * 4
    else
        248 + (number - 0x7e) * 264;
    return @intCast(@as(u64, pll_khz) * 4 / quarters);
}

// --- tests ------------------------------------------------------------------------

const testing = @import("std").testing;

test "the PLL's frequency is the reference times its multiplier, fraction and all" {
    // 75 whole: 3.6 GHz.
    try testing.expectEqual(@as(u32, 3_600_000), pllKhz(75));
    // 75 and a half.
    try testing.expectEqual(@as(u32, 3_624_000), pllKhz(75 | 0x8000 << 16));
    // Bits between the whole and the fraction are not the multiplier's.
    try testing.expectEqual(@as(u32, 3_600_000), pllKhz(75 | 0xf000));
}

test "the DP reference clock at the average its spread leaves it" {
    // The box: the spread on, the bypass's select 4 - 0.375 %, half of it
    // below.
    try testing.expectEqual(@as(u32, 598_875), spreadKhz(600_000, true, 4));
    try testing.expectEqual(@as(u32, 598_875), spreadKhz(600_000, true, 2));
    // Off, or a select that names no step: as it is.
    try testing.expectEqual(@as(u32, 600_000), spreadKhz(600_000, false, 4));
    try testing.expectEqual(@as(u32, 600_000), spreadKhz(600_000, true, 1));
    try testing.expectEqual(@as(u32, 600_000), spreadKhz(600_000, true, 7));
    // Rounded down: 100 001 less 187.502 is 99 813.498.
    try testing.expectEqual(@as(u32, 99_813), spreadKhz(100_001, true, 3));
}

test "a clock's top is its highest level, wherever it stands" {
    // The box's display clock's levels.
    try testing.expectEqual(@as(u32, 1200), top(&.{ 600, 685, 800, 800, 960, 960, 960, 1200 }));
    try testing.expectEqual(@as(u32, 960), top(&.{ 200, 960, 800 }));
    try testing.expectEqual(@as(u32, 0), top(&.{}));
}

test "a divider's number stands for quarters, halves and wholes by its range" {
    // 0x08: 2.00, 0x0c: 3.00, 0x40: 16.0, 0x41: 16.5, 0x60: 32, 0x7e: 62, 0x7f: 128.
    try testing.expectEqual(@as(u32, 1_800_000), dividedKhz(3_600_000, 0x08));
    try testing.expectEqual(@as(u32, 1_200_000), dividedKhz(3_600_000, 0x0c));
    try testing.expectEqual(@as(u32, 225_000), dividedKhz(3_600_000, 0x40));
    try testing.expectEqual(@as(u32, 218_181), dividedKhz(3_600_000, 0x41));
    try testing.expectEqual(@as(u32, 112_500), dividedKhz(3_600_000, 0x60));
    try testing.expectEqual(@as(u32, 58_064), dividedKhz(3_600_000, 0x7e));
    try testing.expectEqual(@as(u32, 28_125), dividedKhz(3_600_000, 0x7f));
    // Below the first number, the first's divider.
    try testing.expectEqual(@as(u32, 1_800_000), dividedKhz(3_600_000, 0x00));
}

test "the watermark sets the manager picks by the display controller's clock" {
    const table = rangesOf(.{ 200, 400, 436, 533 });
    const rows = table.rows[rows_controller];
    try testing.expectEqual(@as(u16, 0), rows[0].min_memory);
    try testing.expectEqual(@as(u16, 200), rows[0].max_memory);
    try testing.expectEqual(@as(u16, 201), rows[1].min_memory);
    try testing.expectEqual(@as(u16, 400), rows[1].max_memory);
    try testing.expectEqual(@as(u16, 437), rows[3].min_memory);
    try testing.expectEqual(@as(u16, 0xffff), rows[3].max_memory);
    for (rows, 0..) |row, set| {
        try testing.expectEqual(@as(u8, @intCast(set)), row.setting);
        try testing.expectEqual(@as(u16, 0), row.min_clock);
        try testing.expectEqual(@as(u16, 0xffff), row.max_clock);
    }
    try testing.expectEqual(@as(u16, 0xffff), table.rows[rows_soc][0].max_memory);
    try testing.expectEqual(@as(u16, 0), table.rows[rows_soc][1].max_clock);
}
