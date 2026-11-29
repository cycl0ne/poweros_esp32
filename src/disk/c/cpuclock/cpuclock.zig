// SPDX-License-Identifier: MIT
//! CpuClock: the cores' clock. On a machine whose cores say how fast they
//! run - x86-64's, through platform.resource - each core's speed over a
//! second, the scale it runs on, what it is asked to run at, and the
//! package's power; on a Compute Module 4 or 5 the clock as the
//! VideoCore's firmware has it. Built against the SDK only.
//!
//!   CpuClock PREFER/K
//!
//! **The cores' speed** is watched for a second (platform.resource's
//! GetCoreSpeed): each core's speed while it was awake, and the share of
//! the second it was. Where the cores have levels, their scale follows -
//! in MHz once the machine's firmware has said what the levels stand for
//! (SetSpeedScale, which acpi.resource's start calls for each core its
//! firmware describes) - and, where the system sets the cores' speed, the
//! range each is asked to run in and how it chooses in it. A core whose
//! scale or request is not core 0's is a line of its own. Where the cores
//! rank themselves - the higher, the faster a core runs alone - each
//! core's rank is a column. Where the processor counts the energy its
//! package takes, the package's power over the second follows
//! (ReadEnergy).
//!
//! PREFER asks each core whose speed the system sets to choose by another
//! preference, keeping its range (SetCoreSpeed): QUIET, the most sparing,
//! BALANCED, or PERFORMANCE, the fastest - a name or its start, in any
//! case -, or a number from 0, the fastest, to 255, the most sparing. What
//! is shown after is the cores with the new preference.
//!
//! **On a Compute Module 4 or 5** it is the rate the firmware set the
//! cores to, the rate it measures, the most it allows, the V3D's the same,
//! the chip's temperature, and what holds the cores back, now and since
//! the machine started. The kernel measures the clock once, as it starts
//! (`Platform CLOCK`); the firmware lowers it while the supply sags or the
//! chip is too hot, and raises it again once that is over - a weak supply
//! swapped for a strong one, say - so this asks it now, through its
//! mailbox, which the board names as its firmware part
//! (CHIP_RPI_FIRMWARE). The firmware sets the clock itself and takes no
//! preference.
//!
//! A machine whose cores say nothing of their speed, and that has no such
//! firmware, says so and returns WARN, so a script can ask `If WARN`; so
//! does PREFER where a core does not take it.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const platform = sdk.resources.platform;
const videocore = sdk.hardware.videocore;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const PlatformBase = sdk.interface.platform.PlatformBase;
const CoreSpeed = platform.CoreSpeed;
const st_expansion = sdk.expansion;
const st = st_expansion.systemtags;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "CpuClock";
const VERSION_STRING = "\x00$VER: CpuClock 1.4 (29.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "PREFER/K";
const arg_prefer = 0;

/// How long the cores are watched: a second, in Delay's ticks.
const TICKS_PER_SECOND = 50;

/// The preferences PREFER takes by name, and the lines say by name.
const preferences = [_]struct { name: [*:0]const u8, value: u32 }{
    .{ .name = "quiet", .value = platform.PREFER_QUIET },
    .{ .name = "balanced", .value = platform.PREFER_BALANCED },
    .{ .name = "performance", .value = platform.PREFER_PERFORMANCE },
};

const TAG_GET_CLOCK_RATE: u32 = 0x0003_0002;
const TAG_GET_MAX_CLOCK_RATE: u32 = 0x0003_0004;
const TAG_GET_TEMPERATURE: u32 = 0x0003_0006;
const TAG_GET_THROTTLED: u32 = 0x0003_0046;
const TAG_GET_CLOCK_RATE_MEASURED: u32 = 0x0003_0047;
/// The firmware's number for the cores' clock.
const CLOCK_ARM: u32 = 3;
const CLOCK_V3D: u32 = 5;

/// What GET_THROTTLED says holds the cores back, a bit each, in its low
/// 16 bits for now and the same 16 bits up for since the start.
const reasons = [_]struct { bit: u32, name: [*:0]const u8 }{
    .{ .bit = 1 << 0, .name = "the supply is too low (under-voltage)" },
    .{ .bit = 1 << 1, .name = "the clock is capped" },
    .{ .bit = 1 << 2, .name = "the cores are throttled" },
    .{ .bit = 1 << 3, .name = "the chip is at its soft temperature limit" },
};
const SINCE_START = 16;

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);

    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    var preference: ?u32 = null;
    if (argv[arg_prefer] != 0) {
        const given: [*:0]const u8 = @ptrFromInt(argv[arg_prefer]);
        preference = preferenceOf(dl, given) orelse {
            _ = Printf(dl, "%s: PREFER is quiet, balanced, performance or 0 to 255\n", .{COMMAND_NAME});
            return dos.RETURN_ERROR;
        };
    }

    if (mailboxOf(sys)) |mailbox| {
        if (preference != null) {
            _ = Printf(dl, "The firmware sets this machine's clock: it takes no preference\n", .{});
            return dos.RETURN_WARN;
        }
        return showFirmware(sys, dl, mailbox);
    }
    return showCores(sys, dl, preference);
}

// --- the cores ---------------------------------------------------------------

/// The cores' speed over a second (see the file's header), each core
/// first asked to choose by `preference` where one is given.
fn showCores(sys: *ExecBase, dl: *DosBase, preference: ?u32) i32 {
    const found = sys.OpenResource(platform.PLATFORMNAME) orelse return nothingSaid(dl);
    const pr: *PlatformBase = @ptrCast(found);
    const cores: usize = sys.CoreCount();
    const memory = sys.AllocVec(2 * cores * @sizeOf(CoreSpeed), exec.MEMF_CLEAR) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const speeds: [*]CoreSpeed = @ptrCast(@alignCast(memory));
    const before = speeds[0..cores];
    const after = speeds[cores .. 2 * cores];

    readAll(pr, before);
    var said = false;
    for (before) |speed| said = said or speed.flags != 0;
    if (!said) return nothingSaid(dl);
    var result: i32 = dos.RETURN_OK;
    if (preference) |wanted| {
        if (!prefer(dl, pr, before, wanted)) result = dos.RETURN_WARN;
        readAll(pr, before);
    }

    var energy_before: platform.Energy = .{};
    const counted = pr.ReadEnergy(&energy_before);
    const began = sys.UptimeUs();
    dl.Delay(TICKS_PER_SECOND);
    readAll(pr, after);
    var energy_after: platform.Energy = .{};
    _ = pr.ReadEnergy(&energy_after);
    const elapsed = sys.UptimeUs() - began;

    showScales(dl, after);
    showTable(dl, before, after, pr.CpuClock());
    if (counted and energy_after.per_joule != 0 and elapsed != 0) {
        const used: u64 = energy_after.count -% energy_before.count;
        const milliwatts = used * 1_000_000_000 / elapsed / energy_after.per_joule;
        _ = Printf(dl, "package      %lu.%02lu W\n", .{ milliwatts / 1000, milliwatts % 1000 / 10 });
    }
    return result;
}

/// That the cores say nothing of their speed here: WARN.
fn nothingSaid(dl: *DosBase) i32 {
    _ = Printf(dl, "This machine's cores say nothing of their speed\n", .{});
    return dos.RETURN_WARN;
}

/// Every core's speed read into `speeds`; a core that did not answer has
/// no flags.
fn readAll(pr: *PlatformBase, speeds: []CoreSpeed) void {
    for (speeds, 0..) |*speed, core| {
        speed.* = .{};
        if (pr.GetCoreSpeed(@intCast(core), speed, @sizeOf(CoreSpeed)) == 0) speed.* = .{};
    }
}

/// Each core whose speed the system sets asked to choose by `preference`,
/// keeping its range: false, having said so, where a core did not take it.
fn prefer(dl: *DosBase, pr: *PlatformBase, speeds: []const CoreSpeed, preference: u32) bool {
    var asked: u32 = 0;
    for (speeds, 0..) |speed, core| {
        if (speed.flags & platform.SPEEDF_SET == 0) continue;
        if (pr.SetCoreSpeed(@intCast(core), speed.minimum, speed.maximum, preference)) asked += 1;
    }
    if (asked == 0) {
        _ = Printf(dl, "The system does not set the cores' speed here: they take no preference\n", .{});
        return false;
    }
    if (asked < speeds.len) {
        _ = Printf(dl, "%u of the %u cores asked to prefer ", .{ asked, @as(u32, @intCast(speeds.len)) });
    } else {
        _ = Printf(dl, "Every core asked to prefer ", .{});
    }
    sayPreference(dl, preference);
    _ = Printf(dl, "\n", .{});
    return asked == speeds.len;
}

/// The scale and the request of the first core that has levels, each
/// followed by those of the cores whose own are not that one's, a line
/// each.
fn showScales(dl: *DosBase, speeds: []const CoreSpeed) void {
    var first: ?usize = null;
    for (speeds, 0..) |speed, core| {
        if (speed.flags & platform.SPEEDF_LEVELS == 0) continue;
        first = core;
        break;
    }
    const model_core = first orelse return;
    const model = &speeds[model_core];
    showScale(dl, "scale        ", null, model);
    for (speeds, 0..) |*speed, core| {
        if (core == model_core or speed.flags & platform.SPEEDF_LEVELS == 0 or sameScale(speed, model)) continue;
        showScale(dl, continued, @intCast(core), speed);
    }
    showRequest(dl, "asked        ", null, model);
    for (speeds, 0..) |*speed, core| {
        if (core == model_core or speed.flags & platform.SPEEDF_LEVELS == 0 or sameRequest(speed, model)) continue;
        showRequest(dl, continued, @intCast(core), speed);
    }
}

/// The label of a line that goes on with another core's.
const continued = "             ";

/// A line's label, and the core it is of where it is not the first's.
fn sayLabel(dl: *DosBase, label: [*:0]const u8, core: ?u32) void {
    _ = Printf(dl, "%s", .{label});
    if (core) |number| _ = Printf(dl, "core %u: ", .{number});
}

/// A core's scale: in MHz where the firmware said what the levels stand
/// for, as levels where it did not.
fn showScale(dl: *DosBase, label: [*:0]const u8, core: ?u32, speed: *const CoreSpeed) void {
    sayLabel(dl, label, core);
    if (speed.nominal_mhz != 0) {
        _ = Printf(dl, "%u to %u MHz, nominal %u, efficient down to %u\n", .{
            speed.lowest_mhz, speed.highest_mhz, speed.nominal_mhz, speed.lowest_nonlinear_mhz,
        });
    } else {
        _ = Printf(dl, "levels %u to %u, nominal %u, efficient down to %u\n", .{
            speed.lowest, speed.highest, speed.nominal, speed.lowest_nonlinear,
        });
    }
}

/// What a core is asked: the range, the speed it is to keep where it is
/// asked to keep one, and the preference; or that the firmware sets it.
fn showRequest(dl: *DosBase, label: [*:0]const u8, core: ?u32, speed: *const CoreSpeed) void {
    sayLabel(dl, label, core);
    if (speed.flags & platform.SPEEDF_SET == 0) {
        _ = Printf(dl, "as the firmware sets it\n", .{});
        return;
    }
    if (speed.nominal_mhz != 0) {
        _ = Printf(dl, "%u to %u MHz, ", .{ mhzOf(speed, speed.minimum), mhzOf(speed, speed.maximum) });
    } else {
        _ = Printf(dl, "levels %u to %u, ", .{ speed.minimum, speed.maximum });
    }
    if (speed.desired != 0) {
        if (speed.nominal_mhz != 0) {
            _ = Printf(dl, "kept at %u MHz, ", .{mhzOf(speed, speed.desired)});
        } else {
            _ = Printf(dl, "kept at level %u, ", .{speed.desired});
        }
    }
    sayPreference(dl, speed.preference);
    _ = Printf(dl, "\n", .{});
}

/// What `level` stands for on a core's scale, in MHz, rounded up as the
/// scale is; 0 for a scale without a nominal level.
fn mhzOf(speed: *const CoreSpeed, level: u32) u32 {
    if (speed.nominal == 0) return 0;
    const product = @as(u64, speed.nominal_mhz) * level;
    return @intCast((product + speed.nominal - 1) / speed.nominal);
}

fn sameScale(one: *const CoreSpeed, other: *const CoreSpeed) bool {
    return one.highest == other.highest and one.nominal == other.nominal and
        one.lowest_nonlinear == other.lowest_nonlinear and one.lowest == other.lowest and
        one.nominal_mhz == other.nominal_mhz;
}

fn sameRequest(one: *const CoreSpeed, other: *const CoreSpeed) bool {
    return one.flags & platform.SPEEDF_SET == other.flags & platform.SPEEDF_SET and
        one.minimum == other.minimum and one.maximum == other.maximum and
        one.desired == other.desired and one.preference == other.preference;
}

/// Each core's speed while it was awake and the share of the second it
/// was, from its counters' two readings at the counter's rate `hz`, and
/// its rank where the cores rank themselves.
fn showTable(dl: *DosBase, before: []const CoreSpeed, after: []const CoreSpeed, hz: u32) void {
    var ranked = false;
    for (after) |speed| ranked = ranked or (speed.flags & platform.SPEEDF_LEVELS != 0 and speed.rank != speed.highest);
    _ = Printf(dl, "%s\n", .{@as([*:0]const u8, if (ranked) "core      speed    awake  rank" else "core      speed    awake")});
    for (before, after, 0..) |first, second, core| {
        const number: u32 = @intCast(core);
        if (first.flags & second.flags & platform.SPEEDF_COUNTERS == 0) {
            _ = Printf(dl, "%4u  no counters\n", .{number});
            continue;
        }
        const actual = second.actual -% first.actual;
        const reference = second.reference -% first.reference;
        const counter = second.counter -% first.counter;
        const mhz: u64 = if (reference == 0) 0 else actual * (hz / 1000) / reference / 1000;
        const awake: u64 = if (counter == 0) 0 else @min(reference * 1000 / counter, 1000);
        _ = Printf(dl, "%4u  %5lu MHz  %3lu.%lu %%", .{ number, mhz, awake / 10, awake % 10 });
        if (ranked) _ = Printf(dl, "  %4u", .{second.rank});
        _ = Printf(dl, "\n", .{});
    }
}

/// A preference said by its name, or by its number where it has none.
fn sayPreference(dl: *DosBase, preference: u32) void {
    for (preferences) |known| {
        if (known.value != preference) continue;
        _ = Printf(dl, "%s", .{known.name});
        return;
    }
    _ = Printf(dl, "preference %u", .{preference});
}

/// The preference `given` names - a name or its start, in any case, or a
/// number from 0 to 255 -; null for anything else.
fn preferenceOf(dl: *DosBase, given: [*:0]const u8) ?u32 {
    for (preferences) |known| {
        if (startsName(given, known.name)) return known.value;
    }
    var value: i32 = 0;
    const used = dl.StrToLong(given, &value);
    if (used <= 0 or given[@intCast(used)] != 0 or value < 0 or value > 0xFF) return null;
    return @intCast(value);
}

/// Whether `given` is `name` or a start of it, letters in any case.
fn startsName(given: [*:0]const u8, name: [*:0]const u8) bool {
    if (given[0] == 0) return false;
    var at: usize = 0;
    while (given[at] != 0) : (at += 1) {
        if (name[at] == 0 or given[at] | 0x20 != name[at]) return false;
    }
    return true;
}

// --- the firmware ------------------------------------------------------------

/// The clock as the firmware behind `mailbox` has it (see the file's
/// header).
fn showFirmware(sys: *ExecBase, dl: *DosBase, mailbox: usize) i32 {
    const bytes = 2 * videocore.buffer_bytes;
    const memory = sys.AllocMem(bytes, exec.MEMF_DMA) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeMem(memory, bytes);
    const buffer = videocore.bufferIn(memory) orelse return dos.RETURN_FAIL;

    var set = [_]u32{ CLOCK_ARM, 0 };
    var measured = [_]u32{ CLOCK_ARM, 0 };
    var most = [_]u32{ CLOCK_ARM, 0 };
    if (!videocore.call(sys, mailbox, buffer, TAG_GET_CLOCK_RATE, &set) or
        !videocore.call(sys, mailbox, buffer, TAG_GET_CLOCK_RATE_MEASURED, &measured) or
        !videocore.call(sys, mailbox, buffer, TAG_GET_MAX_CLOCK_RATE, &most))
    {
        _ = Printf(dl, "The firmware does not answer\n", .{});
        return dos.RETURN_FAIL;
    }
    _ = Printf(dl, "clock        %lu MHz (set to %lu, at most %lu)\n", .{
        @as(u64, (measured[1] + 500_000) / 1_000_000), @as(u64, set[1] / 1_000_000), @as(u64, most[1] / 1_000_000),
    });
    var v3d_set = [_]u32{ CLOCK_V3D, 0 };
    var v3d_measured = [_]u32{ CLOCK_V3D, 0 };
    var v3d_most = [_]u32{ CLOCK_V3D, 0 };
    if (videocore.call(sys, mailbox, buffer, TAG_GET_CLOCK_RATE, &v3d_set) and
        videocore.call(sys, mailbox, buffer, TAG_GET_CLOCK_RATE_MEASURED, &v3d_measured) and
        videocore.call(sys, mailbox, buffer, TAG_GET_MAX_CLOCK_RATE, &v3d_most))
    {
        _ = Printf(dl, "V3D          %lu MHz (set to %lu, at most %lu)\n", .{
            @as(u64, (v3d_measured[1] + 500_000) / 1_000_000), @as(u64, v3d_set[1] / 1_000_000), @as(u64, v3d_most[1] / 1_000_000),
        });
    }
    var temperature = [_]u32{ 0, 0 };
    if (videocore.call(sys, mailbox, buffer, TAG_GET_TEMPERATURE, &temperature)) {
        const tenths = (temperature[1] + 50) / 100;
        _ = Printf(dl, "temperature  %lu.%lu °C\n", .{ @as(u64, tenths / 10), @as(u64, tenths % 10) });
    }
    var held = [_]u32{0};
    if (videocore.call(sys, mailbox, buffer, TAG_GET_THROTTLED, &held)) {
        showHeld(dl, "now          ", held[0]);
        showHeld(dl, "since start  ", held[0] >> SINCE_START);
    }
    return dos.RETURN_OK;
}

/// The firmware's mailbox, as the board's firmware part names it; null
/// on a board without one.
fn mailboxOf(sys: *ExecBase) ?usize {
    const utility_lib = sys.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return null;
    defer sys.CloseLibrary(utility_lib);
    const utility: *UtilityBase = @ptrCast(utility_lib);
    const expansion_lib = sys.OpenLibrary(st_expansion.EXPANSIONNAME, 1) orelse return null;
    defer sys.CloseLibrary(expansion_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    const part = eb.FindBoardPart(null, st.PARTKIND_FIRMWARE, st.CHIP_RPI_FIRMWARE) orelse return null;
    const address = utility.GetTagData(st.PART_Address, 0, part.tags);
    return if (address != 0) address else null;
}

/// A line of what `flags` says holds the cores back - each reason on a
/// line of its own - or that nothing does.
fn showHeld(dl: *DosBase, label: [*:0]const u8, flags: u32) void {
    var any = false;
    for (reasons) |reason| {
        if (flags & reason.bit == 0) continue;
        _ = Printf(dl, "%s%s\n", .{ if (any) @as([*:0]const u8, "             ") else label, reason.name });
        any = true;
    }
    if (!any) _ = Printf(dl, "%snothing holds the cores back\n", .{label});
}
