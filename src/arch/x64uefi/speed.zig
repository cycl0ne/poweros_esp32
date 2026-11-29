// SPDX-License-Identifier: MPL-2.0
//! The cores' speed: what a core can run at, what it is asked to run at
//! and how fast it ran - by AMD's collaborative performance control
//! (CPPC) in each core's model registers, where the core has it (CPUID
//! leaf 0x8000_0008, EBX bit 27) beside the hardware's own speeds (leaf
//! 0x8000_0007, EDX bit 7) and is not a family 0x17 core below model
//! 0x30, and by the two counters of the cycles a core ran while it was
//! not resting, at its own speed and at the reference rate (APERF and
//! MPERF, leaf 6, ECX bit 0).
//!
//! **A core's scale** is its levels, 0 to 255 (CPPC_CAP1): the highest it
//! reaches, its nominal - what it keeps under any load while it is cool
//! enough -, the lowest below which running slower no longer saves energy
//! in proportion, and its lowest. The firmware says what the nominal
//! level stands for in MHz, and the lowest frequency it runs at (`_CPC`),
//! which platform.resource hands over (`scale`, SetSpeedScale): a level
//! stands for the nominal frequency times the level over the nominal
//! level, rounded up, and a scale whose levels the two frequencies do not
//! fit is refused. Where the cores' highest levels differ from core to
//! core, the chip ranks its cores by them and the highest a core reaches
//! is a level of its own: 196 on the Zen 4 of models 0x70 to 0x7F, each
//! core's own on a chip of two kinds of cores (leaf 0x8000_0026, EAX bit
//! 30), and 166 on the others. The rank is kept beside it.
//!
//! **Handing a core its scale** takes its speed into the system's hands:
//! the speeds of old put at the first (PERF_CTL 0), the control switched
//! on, which only a reset switches off again, and the core asked to run
//! anywhere from the least the firmware asked for - or, where it asked
//! for none, the lowest level that saves energy in proportion - to its
//! highest, choosing for itself between them (a desired level of 0) and
//! preferring speed (PREFER_PERFORMANCE): a core at rest rests in its idle
//! states whatever it prefers, so the preference costs nothing there,
//! and the short work that wakes a core - a signal, a task's end - is
//! done sooner. `request` (SetCoreSpeed) asks it for another.
//!
//! **Another core's registers are that core's alone**, so a core asks
//! another by its cross-core interrupt: the question in the core's slot,
//! the interrupt raised, and the answer spun for, 100 ms at the most. The
//! interrupt's handler answers (`answerIfAsked`), with the interrupts
//! masked: a write first where the question asks for one, then the
//! registers read. A core asked by itself answers at once.
//! platform.resource lets one task ask at a time.
//!
//! **The package's energy** is a counter of the chip's own (RAPL on AMD's
//! and Hygon's: leaf 0x8000_0007, EDX bit 14), which counts in units of
//! 1/2^n joules that its unit register names (`energy`).

const sdk = @import("sdk");
const platform = sdk.resources.platform;
const cpu = @import("cpu.zig");
const timer = @import("timer.zig");
const apic = @import("apic.zig");
const coretables = @import("coretables.zig");

const MSR_MPERF: u32 = 0xE7;
const MSR_APERF: u32 = 0xE8;
const MSR_PERF_CTL: u32 = 0xC001_0062;
const MSR_ENERGY_UNIT: u32 = 0xC001_0299;
const MSR_PACKAGE_ENERGY: u32 = 0xC001_029B;
const MSR_CPPC_CAP1: u32 = 0xC001_02B0;
const MSR_CPPC_ENABLE: u32 = 0xC001_02B1;
const MSR_CPPC_REQ: u32 = 0xC001_02B3;

/// The request's four fields, a byte each from the lowest: the most, the
/// least, the desired level and the preference.
const REQUEST_FIELDS: u64 = 0xFFFF_FFFF;

/// The highest level of a chip that ranks its cores: the Zen 4 of models
/// 0x70 to 0x7F, and the others.
const RANKED_HIGHEST_ZEN4_PHOENIX: u32 = 196;
const RANKED_HIGHEST: u32 = 166;

/// How long a core is given to answer another.
const patience_us: u64 = 100_000;

/// What a question has the core write before it reads its registers.
const Write = enum(u32) {
    none = 0,
    /// The request's fields.
    request,
    /// The speeds of old at the first, the control on, then the request's
    /// fields.
    control,
};

/// A core's registers, as it read them.
const Registers = struct {
    capabilities: u64 = 0,
    request: u64 = 0,
    actual: u64 = 0,
    reference: u64 = 0,
    counter: u64 = 0,
};

/// A core's slot: the question another core asks it, the answer, and
/// what it was handed.
const Core = struct {
    /// The question's number and the last one answered; the question is
    /// out while they differ.
    asked: u32 = 0,
    answered: u32 = 0,
    write: Write = .none,
    fields: u32 = 0,
    read: Registers = .{},
    /// What the nominal level stands for, 0 until the core is handed its
    /// scale.
    nominal_mhz: u32 = 0,
    /// The least level the firmware asked for, as it left the request.
    firmware_minimum: u32 = 0,
    /// The system sets the core's speed: it was handed its scale.
    controlled: bool = false,
};

var cores_at: [*]Core = &one_core;
var one_core: [1]Core = .{.{}};

/// Whether the cores rank themselves, asked of every core once.
var ranked: ?bool = null;

/// This chip's share of the cores' tables.
pub fn layTables(bump: *coretables.Bump, count: u32) void {
    if (bump.take(Core, count)) |at| cores_at = at;
}

/// What the cores have: the same on every core of the machine.
const Can = struct {
    counters: bool = false,
    control: bool = false,
    energy: bool = false,
    mixed: bool = false,
    family: u32 = 0,
    model: u32 = 0,
};

fn can() Can {
    var has: Can = .{};
    const top = cpu.leaf(0, 0);
    const basic = cpu.leaf(1, 0);
    const base_family = basic.eax >> 8 & 0xF;
    has.family = base_family + if (base_family == 0xF) basic.eax >> 20 & 0xFF else 0;
    has.model = (basic.eax >> 4 & 0xF) | if (base_family == 6 or base_family == 0xF) (basic.eax >> 16 & 0xF) << 4 else 0;
    if (top.eax >= 6) has.counters = cpu.leaf(6, 0).ecx & (1 << 0) != 0;
    const amd = top.ebx == 0x6874_7541 and top.edx == 0x6974_6E65 and top.ecx == 0x444D_4163; // "AuthenticAMD"
    const hygon = top.ebx == 0x6F67_7948 and top.edx == 0x6E65_476E and top.ecx == 0x656E_6975; // "HygonGenuine"
    if (!amd and !hygon) return has;
    const extended = cpu.leaf(0x8000_0000, 0).eax;
    var own_speeds = false;
    if (extended >= 0x8000_0007) {
        const power = cpu.leaf(0x8000_0007, 0).edx;
        own_speeds = power & (1 << 7) != 0;
        has.energy = power & (1 << 14) != 0;
    }
    const early_zen = has.family == 0x17 and has.model < 0x30;
    if (extended >= 0x8000_0008 and own_speeds and !early_zen) has.control = cpu.leaf(0x8000_0008, 0).ebx & (1 << 27) != 0;
    if (extended >= 0x8000_0026) has.mixed = cpu.leaf(0x8000_0026, 0).eax & (1 << 30) != 0;
    return has;
}

/// A core's levels, from its capabilities register.
const Levels = struct {
    highest: u32,
    nominal: u32,
    lowest_nonlinear: u32,
    lowest: u32,
    rank: u32,

    fn of(capabilities: u64, has: Can, is_ranked: bool) Levels {
        const own: u32 = @intCast(capabilities >> 24 & 0xFF);
        const phoenix = has.family == 0x19 and has.model >= 0x70 and has.model <= 0x7F;
        return .{
            .highest = if (!is_ranked) own else if (phoenix) RANKED_HIGHEST_ZEN4_PHOENIX else if (has.mixed) own else RANKED_HIGHEST,
            .nominal = @intCast(capabilities >> 16 & 0xFF),
            .lowest_nonlinear = @intCast(capabilities >> 8 & 0xFF),
            .lowest = @intCast(capabilities & 0xFF),
            .rank = own,
        };
    }

    /// What `level` stands for, in MHz, with the nominal level standing
    /// for `nominal_mhz`; 0 with no nominal level.
    fn mhzOf(levels: Levels, level: u32, nominal_mhz: u32) u32 {
        if (levels.nominal == 0) return 0;
        const product = @as(u64, nominal_mhz) * level;
        return @intCast((product + levels.nominal - 1) / levels.nominal);
    }
};

/// The request's fields: the most and the least level, a desired level of
/// 0 - the core's own choice between them - and the preference.
fn fieldsOf(least: u32, most: u32, preference: u32) u32 {
    return (preference & 0xFF) << 24 | (least & 0xFF) << 8 | (most & 0xFF);
}

/// The question in this core's slot, answered: called on the core, with
/// its interrupts masked.
fn answer(core: *Core) void {
    const has = can();
    if (has.control) {
        switch (core.write) {
            .none => {},
            .control => {
                cpu.writeMsr(MSR_PERF_CTL, 0);
                cpu.writeMsr(MSR_CPPC_ENABLE, 1);
                writeFields(core.fields);
            },
            .request => writeFields(core.fields),
        }
        core.read.capabilities = cpu.readMsr(MSR_CPPC_CAP1);
        core.read.request = cpu.readMsr(MSR_CPPC_REQ);
    }
    if (has.counters) {
        core.read.actual = cpu.readMsr(MSR_APERF);
        core.read.reference = cpu.readMsr(MSR_MPERF);
    }
    core.read.counter = cpu.cycles();
}

/// The request's fields written, what the register holds beside them
/// kept.
fn writeFields(fields: u32) void {
    const was = cpu.readMsr(MSR_CPPC_REQ);
    cpu.writeMsr(MSR_CPPC_REQ, (was & ~REQUEST_FIELDS) | fields);
}

/// A question another core asked this one, answered: the cross-core
/// interrupt's handler calls it.
pub fn answerIfAsked() void {
    const core = &cores_at[cpu.coreId()];
    const asked = @atomicLoad(u32, &core.asked, .acquire);
    if (asked == core.answered) return;
    answer(core);
    @atomicStore(u32, &core.answered, asked, .release);
}

/// Core `number` asked to write what `write` says and read its
/// registers: what it read, or null where it did not answer in time.
fn ask(number: u32, write: Write, fields: u32) ?Registers {
    const core = &cores_at[number];
    const interrupts = cpu.disableInterrupts();
    core.write = write;
    core.fields = fields;
    if (cpu.coreId() == number) {
        answer(core);
        const read = core.read;
        cpu.restoreInterrupts(interrupts);
        return read;
    }
    const asked = core.asked +% 1;
    @atomicStore(u32, &core.asked, asked, .release);
    apic.raiseCrossCore(number);
    cpu.restoreInterrupts(interrupts);
    const began = timer.now();
    while (@atomicLoad(u32, &core.answered, .acquire) != asked) {
        if (timer.toUs(timer.now() -% began) > patience_us) return null;
        cpu.relax();
    }
    return core.read;
}

/// Whether the cores rank themselves - their highest levels differ -,
/// asked of the `running` cores once.
fn isRanked(running: u32) bool {
    if (ranked) |known| return known;
    var first: ?u64 = null;
    var differ = false;
    var number: u32 = 0;
    while (number < @min(running, coretables.cores)) : (number += 1) {
        const read = ask(number, .none, 0) orelse continue;
        const highest = read.capabilities >> 24 & 0xFF;
        if (first) |seen| {
            if (seen != highest) differ = true;
        } else first = highest;
    }
    ranked = differ;
    return differ;
}

/// Core `number`, one of `running`, handed its scale - its nominal level
/// stands for `nominal_mhz`, and it runs at `lowest_mhz` at the least -
/// and its speed taken into the system's hands. False, and the core left
/// as it was, where it has no such control, did not answer, or the
/// frequencies do not fit its levels.
pub fn scale(number: u32, running: u32, lowest_mhz: u32, nominal_mhz: u32) bool {
    if (number >= coretables.cores) return false;
    const has = can();
    if (!has.control or lowest_mhz == 0 or nominal_mhz == 0) return false;
    const before = ask(number, .none, 0) orelse return false;
    const levels = Levels.of(before.capabilities, has, isRanked(running));
    if (levels.nominal == 0 or levels.highest < levels.nominal or levels.lowest > levels.lowest_nonlinear) return false;
    const highest_mhz = levels.mhzOf(levels.highest, nominal_mhz);
    const nonlinear_mhz = levels.mhzOf(levels.lowest_nonlinear, nominal_mhz);
    if (lowest_mhz > highest_mhz or nonlinear_mhz < lowest_mhz or nonlinear_mhz > nominal_mhz) return false;
    const core = &cores_at[number];
    if (!core.controlled) core.firmware_minimum = @intCast(before.request >> 8 & 0xFF);
    const least = if (core.firmware_minimum != 0) @min(@max(core.firmware_minimum, levels.lowest), levels.highest) else levels.lowest_nonlinear;
    _ = ask(number, .control, fieldsOf(least, levels.highest, platform.PREFER_PERFORMANCE)) orelse return false;
    core.nominal_mhz = nominal_mhz;
    core.controlled = true;
    return true;
}

/// Core `number`, one of `running`, asked to run between `minimum` and
/// `maximum`, held to its lowest and highest levels, by `preference`.
/// False where the system does not set its speed or it did not answer.
pub fn request(number: u32, running: u32, minimum: u32, maximum: u32, preference: u32) bool {
    if (number >= coretables.cores) return false;
    const core = &cores_at[number];
    if (!core.controlled) return false;
    const read = ask(number, .none, 0) orelse return false;
    const levels = Levels.of(read.capabilities, can(), isRanked(running));
    const most = @max(@min(maximum, levels.highest), levels.lowest);
    const least = @min(@max(minimum, levels.lowest), most);
    _ = ask(number, .request, fieldsOf(least, most, @min(preference, 0xFF))) orelse return false;
    return true;
}

/// Core `number`'s speed, one of `running`, read on it into `into`. False
/// where it did not answer.
pub fn get(number: u32, running: u32, into: *platform.CoreSpeed) bool {
    if (number >= coretables.cores) return false;
    const has = can();
    into.* = .{};
    if (!has.counters and !has.control) return true;
    const read = ask(number, .none, 0) orelse return false;
    into.counter = read.counter;
    if (has.counters) {
        into.flags |= platform.SPEEDF_COUNTERS;
        into.actual = read.actual;
        into.reference = read.reference;
    }
    if (!has.control) return true;
    const levels = Levels.of(read.capabilities, has, isRanked(running));
    into.flags |= platform.SPEEDF_LEVELS;
    into.highest = levels.highest;
    into.nominal = levels.nominal;
    into.lowest_nonlinear = levels.lowest_nonlinear;
    into.lowest = levels.lowest;
    into.rank = levels.rank;
    into.maximum = @intCast(read.request & 0xFF);
    into.minimum = @intCast(read.request >> 8 & 0xFF);
    into.desired = @intCast(read.request >> 16 & 0xFF);
    into.preference = @intCast(read.request >> 24 & 0xFF);
    const core = &cores_at[number];
    if (core.controlled) into.flags |= platform.SPEEDF_SET;
    if (core.nominal_mhz != 0) {
        into.highest_mhz = levels.mhzOf(levels.highest, core.nominal_mhz);
        into.nominal_mhz = core.nominal_mhz;
        into.lowest_nonlinear_mhz = levels.mhzOf(levels.lowest_nonlinear, core.nominal_mhz);
        into.lowest_mhz = levels.mhzOf(levels.lowest, core.nominal_mhz);
    }
    return true;
}

/// The package's energy counter into `into`; false where the chip has
/// none this knows.
pub fn energy(into: *platform.Energy) bool {
    if (!can().energy) return false;
    const unit: u5 = @intCast(cpu.readMsr(MSR_ENERGY_UNIT) >> 8 & 0x1F);
    into.* = .{ .count = @truncate(cpu.readMsr(MSR_PACKAGE_ENERGY)), .per_joule = @as(u32, 1) << unit };
    return true;
}
