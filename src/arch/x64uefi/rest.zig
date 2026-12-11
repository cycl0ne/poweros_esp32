// SPDX-License-Identifier: MPL-2.0
//! The cores at rest: the states a core sleeps in while it has nothing to
//! run, and which of them each sleep takes.
//!
//! **The states** are the firmware's, handed over by platform.resource
//! (SetIdleStates), for each core from the lightest to the deepest: how one
//! is entered - the core's halt, its wait with a hint (`mwait`), or a read
//! of a port that the machine answers by resting the core - and how long
//! the core takes to come back from it. A core keeps those it can enter. A
//! wait wants the instruction, a hint the core names sub-states for, and
//! interrupts that end it while they are masked (CPUID's leaves 1 and 5);
//! the lightest state is the halt where the wait cannot be had. A state
//! deeper than the lightest wants the core's timer, which is its tick, and
//! its counter, which is its clock, to run on in it (CPUID's ARAT and the
//! invariant counter); one of the third depth wants a core whose caches
//! stay coherent in it without the system's help - AMD's since Zen,
//! Intel's since the Core 2 -, as nothing here writes them back first.
//! Until it is handed any, and where it keeps none, a core halts.
//!
//! **Which one a sleep takes** (`rest`): the deepest state the core is
//! expected to stay asleep in for at least twice its latency, the rule the
//! firmware's own residencies follow where it gives them. What is expected
//! is the shorter of the time to the core's next tick or, on the boot core,
//! its next alarm or the soonest time limit of exec's waiters, and the
//! core's recent sleeps: an average in which the last counts a quarter. A
//! sleep lasts from the moment the core is put to rest to the interrupt
//! that ends it, which the trap entry notes (`woke`): what comes after,
//! which another task may have had, is not the sleep's.
//!
//! **Entering one** is done with the core's interrupts masked, which is how
//! the idle task runs: the halt with `sti; hlt`, the others as they are -
//! the wait with the bit that lets an interrupt end it while masked, the
//! port read on its own - since an interrupt ends both, and then the
//! interrupt let in with `sti; nop; cli`. A wait that ended for nothing
//! lets nothing in, and the idle task goes round again. A wait watches a
//! line of the core's own that nothing writes, so that only an interrupt
//! ends it.
//!
//! Each core counts how often it entered each state and how long it rested
//! there (`get`, GetIdleStates).

const sdk = @import("sdk");
const hardware = sdk.hardware;
const platform = sdk.resources.platform;
const cpu = @import("cpu.zig");
const timer = @import("timer.zig");
const rendezvous = @import("rendezvous.zig");
const coretables = @import("coretables.zig");

/// A state as a core keeps it.
const State = struct {
    /// The hint, or the port.
    address: u64 = 0,
    /// The shortest sleep it is worth, in the counter's units.
    residency: u64 = 0,
    entry: u32 = platform.IDLE_HALT,
    depth: u32 = 1,
    latency_us: u32 = 0,
    power_mw: u32 = 0,
};

/// A core's states, and what it made of them.
const Core = struct {
    /// What a wait watches: a line of its own, which nothing writes.
    watched: [64]u8 align(64) = @splat(0),
    states: [platform.IDLE_STATES_MAX]State = @splat(.{}),
    /// How many of `states` there are: 0 for the halt alone.
    count: u32 = 0,
    /// 1 from the moment the core is put to rest until the interrupt that
    /// ends its sleep.
    resting: u32 = 0,
    /// When that interrupt came, in the counter's units.
    woke: u64 = 0,
    /// The recent sleeps' average, in the counter's units.
    expected: u64 = 0,
    /// How often each state was entered, and how long the core rested in
    /// it, in the counter's units.
    entered: [platform.IDLE_STATES_MAX]u32 = @splat(0),
    time: [platform.IDLE_STATES_MAX]u64 = @splat(0),
};

/// `mwait`'s extension bit: an interrupt ends the wait while masked.
const BREAK_ON_INTERRUPT: u32 = 1 << 0;

/// Each core's states; core 0's own until the tables are taken.
var cores_at: [*]Core = &one_core;
var one_core: [1]Core = .{.{}};

/// This chip's share of the cores' tables.
pub fn layTables(bump: *coretables.Bump, count: u32) void {
    if (bump.take(Core, count)) |at| cores_at = at;
}

/// The idle task's sleep: the deepest of this core's states it is
/// expected to stay in long enough, entered with the interrupts masked as
/// the idle task has them, and counted. Back with them masked.
pub fn rest() void {
    const here = cpu.coreId();
    const core = &cores_at[here];
    const count = @atomicLoad(u32, &core.count, .acquire);
    const began = timer.now();
    var chosen: u32 = 0;
    if (count > 1) {
        const expected = @min(timer.untilComparator(here, began), core.expected);
        var index: u32 = 1;
        while (index < count and core.states[index].residency <= expected) : (index += 1) chosen = index;
    }
    @atomicStore(u32, &core.resting, 1, .monotonic);
    if (count == 0) cpu.waitForInterrupt() else enter(core, &core.states[chosen]);
    const ended = if (@atomicLoad(u32, &core.resting, .monotonic) == 0) core.woke else timer.now();
    @atomicStore(u32, &core.resting, 0, .monotonic);
    const slept = ended -| began;
    // Only this core writes them; another reads them (`get`).
    @atomicStore(u32, &core.entered[chosen], @atomicLoad(u32, &core.entered[chosen], .monotonic) +% 1, .monotonic);
    @atomicStore(u64, &core.time[chosen], @atomicLoad(u64, &core.time[chosen], .monotonic) +% slept, .monotonic);
    core.expected = core.expected - core.expected / 4 + slept / 4;
}

/// From the trap entry, for every exception: a core that was put to rest
/// has the moment its sleep ended noted.
pub inline fn woke() void {
    const core = &cores_at[cpu.coreId()];
    if (@atomicLoad(u32, &core.resting, .monotonic) == 0) return;
    core.woke = timer.now();
    @atomicStore(u32, &core.resting, 0, .monotonic);
}

fn enter(core: *Core, state: *const State) void {
    switch (state.entry) {
        platform.IDLE_MWAIT => {
            monitor(@intFromPtr(&core.watched));
            mwait(@truncate(state.address), BREAK_ON_INTERRUPT);
            letIn();
        },
        platform.IDLE_PORT => {
            _ = hardware.mmio.in8(@truncate(state.address));
            letIn();
        },
        else => cpu.waitForInterrupt(),
    }
}

/// The interrupt that ended a sleep taken: `sti` lets it in after the
/// instruction that follows it.
inline fn letIn() void {
    asm volatile (
        \\sti
        \\nop
        \\cli
        ::: .{ .memory = true });
}

inline fn monitor(address: usize) void {
    asm volatile ("monitor"
        :
        : [address] "{rax}" (address),
          [extensions] "{ecx}" (@as(u32, 0)),
          [hints] "{edx}" (@as(u32, 0)),
        : .{ .memory = true });
}

inline fn mwait(hint: u32, extensions: u32) void {
    asm volatile ("mwait"
        :
        : [hint] "{eax}" (hint),
          [extensions] "{ecx}" (extensions),
        : .{ .memory = true });
}

/// Core `core`'s states, the firmware's `given`: those it can enter kept,
/// in the order of their latencies, while every other core is held. False,
/// and nothing changed, where it keeps none or the tables hold no such
/// core.
pub fn set(core: u32, given: []const platform.IdleState) bool {
    if (core >= coretables.cores) return false;
    var kept: [platform.IDLE_STATES_MAX]State = @splat(.{});
    const count = keep(given, &kept);
    if (count == 0) return false;
    const interrupts = cpu.disableInterrupts();
    rendezvous.holdOther();
    const target = &cores_at[core];
    target.states = kept;
    target.entered = @splat(0);
    target.time = @splat(0);
    target.expected = 0;
    @atomicStore(u32, &target.count, count, .release);
    rendezvous.releaseOther();
    cpu.restoreInterrupts(interrupts);
    return true;
}

/// Core `core`'s states into `into`, with what it made of them: how many
/// it has - one, the halt, where it was handed none -, which may be more
/// than `into` holds. 0 for a core the tables do not hold.
pub fn get(core: u32, into: []platform.IdleState) u32 {
    if (core >= coretables.cores) return 0;
    const source = &cores_at[core];
    const count = @atomicLoad(u32, &source.count, .acquire);
    const has = @max(count, 1);
    for (into[0..@min(has, into.len)], 0..) |*state, index| {
        const kept: State = if (count == 0) .{} else source.states[index];
        state.* = .{
            .address = kept.address,
            .entry = kept.entry,
            .depth = kept.depth,
            .latency_us = kept.latency_us,
            .power_mw = kept.power_mw,
            .entered = @atomicLoad(u32, &source.entered[index], .monotonic),
            .time_us = timer.toUs(@atomicLoad(u64, &source.time[index], .monotonic)),
        };
    }
    return has;
}

/// What this core can enter.
const Abilities = struct {
    /// The wait with a hint, ended by an interrupt while masked.
    wait: bool = false,
    /// How many sub-states each of the wait's states has, four bits each.
    sub_states: u32 = 0,
    /// States deeper than the lightest: its timer and its counter run on.
    deep: bool = false,
    /// States of the third depth: its caches stay coherent in them.
    coherent: bool = false,

    /// Whether the wait's hint names a state the core has sub-states of.
    fn waitsWith(can: Abilities, hint: u64) bool {
        const kind: u5 = @intCast(((hint >> 4) + 1) & 0xF);
        if (kind >= 8) return false;
        return can.sub_states >> (kind * 4) & 0xF != 0;
    }
};

fn abilities() Abilities {
    var can: Abilities = .{};
    const top = cpu.leaf(0, 0);
    const basic = cpu.leaf(1, 0);
    if (basic.ecx & (1 << 3) != 0 and top.eax >= 5) {
        const waiting = cpu.leaf(5, 0);
        can.wait = waiting.ecx & 0x3 == 0x3;
        can.sub_states = waiting.edx;
    }
    can.deep = top.eax >= 6 and cpu.leaf(6, 0).eax & (1 << 2) != 0 and hardware.cpu.invariantTsc();
    const base_family = basic.eax >> 8 & 0xF;
    const family = base_family + if (base_family == 0xF) basic.eax >> 20 & 0xFF else 0;
    const model = (basic.eax >> 4 & 0xF) | if (base_family == 6 or base_family == 0xF) (basic.eax >> 16 & 0xF) << 4 else 0;
    const amd = top.ebx == 0x6874_7541 and top.edx == 0x6974_6E65 and top.ecx == 0x444D_4163; // "AuthenticAMD"
    const hygon = top.ebx == 0x6F67_7948 and top.edx == 0x6E65_476E and top.ecx == 0x656E_6975; // "HygonGenuine"
    const intel = top.ebx == 0x756E_6547 and top.edx == 0x4965_6E69 and top.ecx == 0x6C65_746E; // "GenuineIntel"
    can.coherent = ((amd or hygon) and family >= 0x17) or (intel and (family > 0xF or (family == 6 and model >= 0x0F)));
    return can;
}

/// The states of `given` this core can enter, made its own and placed in
/// the order of their latencies: how many, at most `into`'s room. A list
/// whose lightest is deeper than the first depth starts with the halt.
fn keep(given: []const platform.IdleState, into: *[platform.IDLE_STATES_MAX]State) u32 {
    const can = abilities();
    var count: u32 = 0;
    for (given) |offered| {
        if (count == into.len) break;
        if (offered.depth < 1 or offered.depth > 3) continue;
        if (offered.depth > 1 and !can.deep) continue;
        if (offered.depth > 2 and !can.coherent) continue;
        var state: State = .{
            .address = offered.address,
            .entry = offered.entry,
            .depth = offered.depth,
            .latency_us = offered.latency_us,
            .power_mw = offered.power_mw,
            .residency = timer.fromUs(2 * @as(u64, offered.latency_us)),
        };
        switch (offered.entry) {
            platform.IDLE_HALT => state.address = 0,
            platform.IDLE_MWAIT => if (!can.wait or !can.waitsWith(offered.address)) {
                if (offered.depth != 1) continue;
                state.entry = platform.IDLE_HALT;
                state.address = 0;
            },
            platform.IDLE_PORT => if (offered.address == 0 or offered.address > 0xFFFF) continue,
            else => continue,
        }
        var at = count;
        while (at > 0 and into[at - 1].latency_us > state.latency_us) : (at -= 1) into[at] = into[at - 1];
        into[at] = state;
        count += 1;
    }
    if (count != 0 and into[0].depth != 1) {
        if (count == into.len) count -= 1;
        var at = count;
        while (at > 0) : (at -= 1) into[at] = into[at - 1];
        into[0] = .{};
        count += 1;
    }
    return count;
}
