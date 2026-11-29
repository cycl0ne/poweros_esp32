// SPDX-License-Identifier: MIT
//! Idle: the cores' idle states, and what resting in them is worth.
//!
//! Without arguments it lists each core's states - how the core enters
//! each, its depth and its latency - and how often and how long the core
//! rested in each since they were handed over (platform.resource's
//! GetIdleStates). With SECONDS it watches the cores for that long and
//! says how they rested meanwhile: each state's share of the time over
//! every core, and how often each was entered. COMPARE watches twice,
//! first with the states as they are, then with each core given the halt
//! alone (SetIdleStates), and hands every core its states back after. On
//! a processor that counts the energy its package takes - an AMD one
//! with RAPL - each watch says the package's power as well.
//!
//! A machine that keeps no idle states, which is every one but x86-64,
//! says so.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const platform = sdk.resources.platform;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const PlatformBase = sdk.interface.platform.PlatformBase;
const Printf = dos.stdio.Printf;

const NAME = "Idle";
const VERSION_STRING = "\x00$VER: Idle 1.0 (29.11.2026)\r\n";
const TEMPLATE = "SECONDS/N,COMPARE/S";

const default_seconds = 10;
/// Delay's ticks in a second.
const TICKS_PER_SECOND = 50;
const ROOM = platform.IDLE_STATES_MAX;

/// What the program keeps of a core: its states as they were handed to
/// it, and the counts at the start of a watch.
const Core = struct {
    has: u32 = 0,
    states: [ROOM]platform.IdleState = @splat(.{}),
    before: [ROOM]platform.IdleState = @splat(.{}),
};

/// The halt alone, what COMPARE's second watch gives every core.
const halt_alone = [_]platform.IdleState{.{ .entry = platform.IDLE_HALT, .depth = 1 }};

/// AMD's energy counters: whether the processor has them (CPUID
/// 0x8000_0007, EDX bit 14), the unit, and the package's count.
const energy = struct {
    const UNIT = 0xC001_0299;
    const PACKAGE = 0xC001_029B;

    /// The counter's unit, 1/2^n joules; null where there is none.
    fn unit() ?u5 {
        if (comptime sdk.hardware.chip != .x64uefi) return null;
        const cpu = sdk.hardware.cpu;
        const vendor = cpu.leaf(0, 0);
        if (vendor.ebx != 0x6874_7541 or vendor.edx != 0x6974_6E65 or vendor.ecx != 0x444D_4163) return null; // "AuthenticAMD"
        if (cpu.leaf(0x8000_0000, 0).eax < 0x8000_0007) return null;
        if (cpu.leaf(0x8000_0007, 0).edx & (1 << 14) == 0) return null;
        return @truncate(cpu.readMsr(UNIT) >> 8 & 0x1F);
    }

    /// The package's count, which wraps at 32 bits.
    fn package() u32 {
        if (comptime sdk.hardware.chip != .x64uefi) return 0;
        return @truncate(sdk.hardware.cpu.readMsr(PACKAGE));
    }
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(TEMPLATE, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const seconds_given = dos.rdargs.number(argv[0]);
    const compare = argv[1] != 0;
    const seconds: u32 = @intCast(@min(seconds_given orelse default_seconds, 3600));
    if (seconds == 0) {
        _ = Printf(dl, "%s: SECONDS is 1 to 3600\n", .{@as([*:0]const u8, NAME)});
        return dos.RETURN_ERROR;
    }

    const found = sys.OpenResource(platform.PLATFORMNAME) orelse {
        _ = Printf(dl, "%s: no %s\n", .{ @as([*:0]const u8, NAME), @as([*:0]const u8, platform.PLATFORMNAME) });
        return dos.RETURN_FAIL;
    };
    const pb: *PlatformBase = @ptrCast(found);
    const count = sys.CoreCount();
    const block = sys.AllocVec(@as(usize, count) * @sizeOf(Core), exec.MEMF_CLEAR) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(block);
    const cores: []Core = @as([*]Core, @ptrCast(@alignCast(block)))[0..count];
    for (cores, 0..) |*core, index| {
        core.* = .{};
        core.has = @min(pb.GetIdleStates(@intCast(index), &core.states, ROOM), ROOM);
    }
    if (cores[0].has == 0) {
        _ = Printf(dl, "This machine keeps no idle states.\n", .{});
        return dos.RETURN_OK;
    }

    if (seconds_given == null and !compare) {
        list(dl, cores);
        return dos.RETURN_OK;
    }
    describe(dl, &cores[0]);
    const unit = energy.unit();
    if (!compare) return if (watch(sys, dl, pb, cores, seconds, unit, "the states as they are")) dos.RETURN_OK else dos.RETURN_WARN;
    var whole = watch(sys, dl, pb, cores, seconds, unit, "the states as they are");
    if (whole) {
        for (cores, 0..) |_, index| _ = pb.SetIdleStates(@intCast(index), &halt_alone, halt_alone.len);
        whole = watch(sys, dl, pb, cores, seconds, unit, "the halt alone");
    }
    for (cores, 0..) |*core, index| _ = pb.SetIdleStates(@intCast(index), &core.states, core.has);
    _ = Printf(dl, "Each core has its states back.\n", .{});
    return if (whole) dos.RETURN_OK else dos.RETURN_WARN;
}

/// A state's entry as words.
fn entryName(entry: u32) [*:0]const u8 {
    return switch (entry) {
        platform.IDLE_MWAIT => "wait",
        platform.IDLE_PORT => "port",
        else => "halt",
    };
}

/// The states of `core`, a line each.
fn describe(dl: *DosBase, core: *const Core) void {
    _ = Printf(dl, "Idle states of core 0:\n", .{});
    for (core.states[0..core.has], 0..) |state, index| {
        _ = Printf(dl, "  %u: C%u %s 0x%lx, %u us\n", .{ @as(u32, @intCast(index + 1)), state.depth, entryName(state.entry), state.address, state.latency_us });
    }
}

/// Every core's states, and how it rested in each.
fn list(dl: *DosBase, cores: []const Core) void {
    describe(dl, &cores[0]);
    _ = Printf(dl, "How each core rested since they were handed over:\n", .{});
    for (cores, 0..) |*core, index| {
        _ = Printf(dl, "  core %u:", .{@as(u32, @intCast(index))});
        for (core.states[0..core.has]) |state| {
            _ = Printf(dl, "  C%u %ux %ld ms", .{ state.depth, state.entered, state.time_us / 1000 });
        }
        _ = Printf(dl, "\n", .{});
    }
}

/// The cores watched for `seconds`: each state's share of the time over
/// every core and how often it was entered, and the package's power
/// where `unit` says there is a counter. False where CTRL-C ended it.
fn watch(sys: *ExecBase, dl: *DosBase, pb: *PlatformBase, cores: []Core, seconds: u32, unit: ?u5, what: [*:0]const u8) bool {
    _ = Printf(dl, "Watching for %u s with %s ...\n", .{ seconds, what });
    for (cores, 0..) |*core, index| _ = pb.GetIdleStates(@intCast(index), &core.before, ROOM);
    const energy_before = energy.package();
    const began = sys.UptimeUs();
    var waited: u32 = 0;
    while (waited < seconds) : (waited += 1) {
        dl.Delay(TICKS_PER_SECOND);
        if (sys.SetSignal(0, 0) & exec.SIGBREAKF_CTRL_C != 0) {
            _ = sys.SetSignal(0, exec.SIGBREAKF_CTRL_C);
            _ = Printf(dl, "***Break\n", .{});
            return false;
        }
    }
    const elapsed = sys.UptimeUs() - began;
    const energy_after = energy.package();

    var now: [ROOM]platform.IdleState = undefined;
    var rested: [ROOM]u64 = @splat(0);
    var entered: [ROOM]u64 = @splat(0);
    var depths: [ROOM]u32 = @splat(0);
    var kinds: u32 = 0;
    for (cores, 0..) |*core, index| {
        const has = @min(pb.GetIdleStates(@intCast(index), &now, ROOM), ROOM);
        kinds = @max(kinds, has);
        for (now[0..has], 0..) |state, at| {
            depths[at] = state.depth;
            rested[at] += state.time_us -| core.before[at].time_us;
            entered[at] += state.entered -% core.before[at].entered;
        }
    }
    const whole = elapsed * cores.len;
    var asleep: u64 = 0;
    for (0..kinds) |at| {
        asleep += rested[at];
        const share = if (whole == 0) 0 else rested[at] * 1000 / whole;
        _ = Printf(dl, "  C%u: %ld.%ld %% of the time, entered %ld times\n", .{ depths[at], share / 10, share % 10, entered[at] });
    }
    const awake = if (whole == 0) 0 else (whole -| asleep) * 1000 / whole;
    _ = Printf(dl, "  awake: %ld.%ld %% of the time\n", .{ awake / 10, awake % 10 });
    if (unit) |shift| {
        const joules_scaled: u64 = energy_after -% energy_before;
        const milliwatts = if (elapsed == 0) 0 else joules_scaled * 1_000_000_000 / elapsed >> shift;
        _ = Printf(dl, "  the package: %ld mW\n", .{milliwatts});
    } else {
        _ = Printf(dl, "  the package's power: no counter on this processor\n", .{});
    }
    return true;
}

export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
