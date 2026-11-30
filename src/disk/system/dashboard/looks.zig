// SPDX-License-Identifier: MIT
//! What the dashboard shows, read from the system: what stays as it is
//! once read, and the figures read again at every look.
//!
//! **What stays**: the machine as its firmware names it (expansion's
//! system tags, `SYSTAG_Machine`, else the board's name), the processor
//! (platform.resource's `CpuName`, or its cores by kind where they are of
//! more than one), the chip (`PlatformName`), the system's release (its ROM
//! tag) and exec's version.
//!
//! **Each look** reads:
//!
//!   - each core's time in tasks, at rest and in interrupts since the
//!     last look (exec's `ReadCoreTimes`): its load, and all of the
//!     cores' together, which is kept for the curve;
//!   - each core's counters where it has them (`GetCoreSpeed`): the speed
//!     it ran at while awake, as `C:CpuClock` works it out; and the energy
//!     counter (`ReadEnergy`): the power drawn since the last look;
//!   - every sensor and fan thermal.resource has a reading of;
//!   - the memory, by who holds it (`sdk.exec.memowners`): free, the
//!     system's, the running tasks' and what tasks that have ended left
//!     behind - every third look, since its walk holds exec's memory list;
//!   - the network's interfaces (bsdsocket.library, where it opens): each
//!     one's state, address, speed and counts, and the bytes a second
//!     each way since the last look - kept for the curve for the one
//!     shown: the first that is up and not a loopback;
//!   - the time up, and the host name every tenth look.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const bsd = sdk.bsdsocket;
const platform = sdk.resources.platform;
const thermal = sdk.resources.thermal;
const st = sdk.expansion.systemtags;
const ExecBase = sdk.interface.exec.ExecBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const SocketBase = sdk.interface.bsdsocket.SocketBase;
const PlatformBase = platform.PlatformBase;
const ThermalBase = thermal.ThermalBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const TagItem = utility.TagItem;
const figures = @import("figures.zig");
const Line = figures.Line;

pub const max_sensors = 8;
pub const max_fans = 4;
pub const max_links = 4;
/// The owners of memory told apart; the rest are counted together.
const max_owners = 192;
/// The longest sensor, fan or interface name kept, its NUL aside.
pub const label_max = 31;

/// Every how many looks the memory is walked.
const memory_every = 3;
/// Every how many looks the host name is asked.
const host_every = 10;

/// One core.
pub const Core = struct {
    times: exec.CoreTimes = .{},
    speed: platform.CoreSpeed = .{},
    /// Busy since the last look, in tenths of a percent.
    load: u32 = 0,
    /// The speed it ran at while awake since the last look; 0 unknown.
    mhz: u32 = 0,
};

pub const Sensor = struct {
    name: [label_max:0]u8 = @splat(0),
    millicelsius: i32 = 0,
    hot_millicelsius: i32 = 0,
    critical_millicelsius: i32 = 0,
};

pub const Fan = struct {
    name: [label_max:0]u8 = @splat(0),
    rpm: u32 = 0,
    percent: u32 = 0,
    /// thermal.FANF_*: which of the two it has.
    flags: u32 = 0,
};

/// One network interface.
pub const Link = struct {
    name: [label_max:0]u8 = @splat(0),
    up: bool = false,
    loopback: bool = false,
    /// IPv4, in network order; 0 for none yet.
    address: u32 = 0,
    /// Bits a second; 0 unknown.
    speed: u64 = 0,
    bytes: [2]u64 = @splat(0),
    /// Bytes a second since the last look, received and sent.
    rate: [2]u64 = @splat(0),
    /// `bytes` holds a reading the next one is measured against.
    read: bool = false,
};

pub const received = 0;
pub const sent = 1;

/// The memory, by who holds it.
pub const Memory = struct {
    free: u64 = 0,
    system: u64 = 0,
    /// Running tasks'.
    tasks: u64 = 0,
    /// Left behind by tasks that have ended.
    ended: u64 = 0,
    walked: bool = false,

    pub fn total(memory: *const Memory) u64 {
        return memory.free + memory.system + memory.tasks + memory.ended;
    }
};

pub const Looks = struct {
    sys: *ExecBase,
    ub: *UtilityBase,
    pr: ?*PlatformBase = null,
    tb: ?*ThermalBase = null,
    sb: ?*SocketBase = null,

    // --- what stays ---------------------------------------------------------------

    /// The machine as its firmware names it, where it does.
    machine: ?*const st.Machine = null,
    /// The board's name: "Raspberry Pi 4 Model B".
    board_name: ?[*:0]const u8 = null,
    /// The chip: "BCM2711", "ESP32-S3".
    chip_name: ?[*:0]const u8 = null,
    /// The processor: its name, or its cores by kind.
    processor: Line = .{},
    /// The system's release: "PowerOS 0.2 (13.10.2026)".
    release: ?[*:0]const u8 = null,
    /// exec.library's version and revision.
    kernel_version: u16 = 0,
    kernel_revision: u16 = 0,
    /// The cores' count and each one's figures.
    cores: []Core = &.{},
    /// The cores' clock where they have no counters, in Hz.
    clock_hz: u32 = 0,

    // --- each look ------------------------------------------------------------------

    /// When the last look was, by exec's clock.
    looked_us: u64 = 0,
    looks: u32 = 0,
    up_us: u64 = 0,
    /// All cores' load, tenths of a percent, and its last looks.
    load: u32 = 0,
    load_history: figures.Ring(u16) = .{},
    /// The cores' speed while awake, the average of those that were;
    /// 0 unknown.
    mhz: u32 = 0,
    /// Power drawn since the last look, in milliwatts; null unknown.
    milliwatts: ?u64 = null,
    energy: platform.Energy = .{},
    energy_read: bool = false,

    sensors: [max_sensors]Sensor = @splat(.{}),
    sensor_count: u32 = 0,
    /// The sensor that measures the processor, where one does.
    processor_sensor: ?u32 = null,
    fans: [max_fans]Fan = @splat(.{}),
    fan_count: u32 = 0,

    memory: Memory = .{},
    tally: exec.memowners.Tally(max_owners) = .{},

    links: [max_links]Link = @splat(.{}),
    link_count: u32 = 0,
    /// The interface shown, by its place in `links`.
    shown: ?u32 = null,
    /// Its name, which its curves are of.
    shown_name: [label_max:0]u8 = @splat(0),
    received_history: figures.Ring(u64) = .{},
    sent_history: figures.Ring(u64) = .{},

    host: [63:0]u8 = @splat(0),

    /// What stays read, and the first look's counts taken; false without
    /// the memory for the cores.
    pub fn begin(looks: *Looks) bool {
        const sys = looks.sys;
        if (sys.OpenResource(platform.PLATFORMNAME)) |found| looks.pr = @ptrCast(@alignCast(found));
        if (sys.OpenResource(thermal.THERMALNAME)) |found| looks.tb = @ptrCast(@alignCast(found));
        const lib = sys.lib();
        looks.kernel_version = lib.version;
        looks.kernel_revision = lib.revision;
        if (sys.FindResident(sdk.release.RELEASE_RESIDENT)) |tag| looks.release = tag.id_string;
        looks.readMachine();
        const count: usize = @max(sys.CoreCount(), 1);
        const memory = sys.AllocVec(count * @sizeOf(Core), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return false;
        const cores: [*]Core = @ptrCast(@alignCast(memory));
        looks.cores = cores[0..count];
        for (looks.cores) |*core| core.* = .{};
        if (looks.pr) |pr| {
            looks.clock_hz = pr.CpuClock();
            looks.chip_name = pr.PlatformName();
            const kinds = platform.CoreKinds.of(pr, @intCast(count));
            if (kinds.used > 1) {
                for (kinds.kinds[0..kinds.used], 0..) |kind, index| {
                    if (index > 0) looks.processor.add(" + ");
                    looks.processor.number(kind.count);
                    looks.processor.add(" ");
                    looks.processor.addField(&kind.name);
                }
            } else {
                looks.processor.addZ(pr.CpuName());
            }
        }
        // The counts the first look is measured against.
        looks.looked_us = sys.UptimeUs();
        for (looks.cores, 0..) |*core, index| {
            _ = sys.ReadCoreTimes(@intCast(index), &core.times);
            if (looks.pr) |pr| {
                if (pr.GetCoreSpeed(@intCast(index), &core.speed, @sizeOf(platform.CoreSpeed)) == 0) core.speed = .{};
            }
        }
        if (looks.pr) |pr| looks.energy_read = pr.ReadEnergy(&looks.energy);
        looks.readLinks(0);
        looks.readHost();
        looks.readMemory();
        looks.readThermal();
        looks.up_us = looks.looked_us;
        return true;
    }

    pub fn free(looks: *Looks) void {
        if (looks.cores.len > 0) looks.sys.FreeVec(looks.cores.ptr);
        looks.cores = &.{};
    }

    /// The figures read again.
    pub fn look(looks: *Looks) void {
        const sys = looks.sys;
        const now = sys.UptimeUs();
        const micros = @max(now -| looks.looked_us, 1);
        looks.looked_us = now;
        looks.up_us = now;
        looks.looks +%= 1;
        looks.readCores();
        looks.readEnergy(micros);
        looks.readThermal();
        looks.readLinks(micros);
        if (looks.looks % memory_every == 0) looks.readMemory();
        if (looks.looks % host_every == 0) looks.readHost();
    }

    // --- what stays -------------------------------------------------------------------

    fn readMachine(looks: *Looks) void {
        const sys = looks.sys;
        const library = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return;
        defer sys.CloseLibrary(library);
        const eb: *ExpansionBase = @ptrCast(library);
        const tags = eb.SystemTags();
        const name = looks.ub.GetTagData(st.SYSTAG_Name, 0, tags);
        if (name != 0) looks.board_name = @ptrFromInt(name);
        const machine = looks.ub.GetTagData(st.SYSTAG_Machine, 0, tags);
        if (machine != 0) looks.machine = @ptrFromInt(machine);
    }

    // --- each look --------------------------------------------------------------------

    fn readCores(looks: *Looks) void {
        const sys = looks.sys;
        var busy_all: u64 = 0;
        var time_all: u64 = 0;
        var mhz_sum: u64 = 0;
        var mhz_cores: u32 = 0;
        const hz: u64 = if (looks.pr) |pr| pr.CpuClock() else 0;
        for (looks.cores, 0..) |*core, index| {
            var times: exec.CoreTimes = .{};
            if (sys.ReadCoreTimes(@intCast(index), &times)) {
                const tasks = times.tasks -% core.times.tasks;
                const idle = times.idle -% core.times.idle;
                const interrupts = times.interrupts -% core.times.interrupts;
                core.times = times;
                const all = tasks +% idle +% interrupts;
                core.load = figures.share(tasks +% interrupts, all);
                busy_all +%= tasks +% interrupts;
                time_all +%= all;
            }
            const pr = looks.pr orelse continue;
            var speed: platform.CoreSpeed = .{};
            if (pr.GetCoreSpeed(@intCast(index), &speed, @sizeOf(platform.CoreSpeed)) == 0) speed = .{};
            core.mhz = 0;
            if (speed.flags & core.speed.flags & platform.SPEEDF_COUNTERS != 0) {
                const actual = speed.actual -% core.speed.actual;
                const reference = speed.reference -% core.speed.reference;
                if (reference != 0 and hz != 0) {
                    core.mhz = @intCast(@min(actual * (hz / 1000) / reference / 1000, 1_000_000));
                    mhz_sum += core.mhz;
                    mhz_cores += 1;
                }
            }
            core.speed = speed;
        }
        looks.load = figures.share(busy_all, time_all);
        looks.load_history.push(@intCast(looks.load));
        looks.mhz = if (mhz_cores > 0) @intCast(mhz_sum / mhz_cores) else 0;
    }

    fn readEnergy(looks: *Looks, micros: u64) void {
        const pr = looks.pr orelse return;
        var energy: platform.Energy = .{};
        if (!pr.ReadEnergy(&energy)) {
            looks.energy_read = false;
            looks.milliwatts = null;
            return;
        }
        if (looks.energy_read and energy.per_joule != 0) {
            const used: u64 = energy.count -% looks.energy.count;
            looks.milliwatts = used * 1_000_000_000 / micros / energy.per_joule;
        }
        looks.energy = energy;
        looks.energy_read = true;
    }

    fn readThermal(looks: *Looks) void {
        looks.sensor_count = 0;
        looks.fan_count = 0;
        looks.processor_sensor = null;
        const tb = looks.tb orelse return;
        var unit: u32 = 0;
        // Units are looked through past one that has no reading yet.
        while (unit < max_sensors * 2 and looks.sensor_count < max_sensors) : (unit += 1) {
            var state: thermal.ThermalState = .{};
            if (!tb.ReadTemperature(unit, &state)) continue;
            if (state.flags & thermal.THERMF_MEASURED == 0) continue;
            const sensor = &looks.sensors[looks.sensor_count];
            sensor.* = .{
                .millicelsius = state.millicelsius,
                .hot_millicelsius = state.hot_millicelsius,
                .critical_millicelsius = state.critical_millicelsius,
            };
            copyLabel(&sensor.name, state.name);
            if (looks.processor_sensor == null and namesProcessor(&sensor.name)) looks.processor_sensor = looks.sensor_count;
            looks.sensor_count += 1;
        }
        unit = 0;
        while (unit < max_fans * 2 and looks.fan_count < max_fans) : (unit += 1) {
            var state: thermal.FanState = .{};
            if (!tb.ReadFan(unit, &state)) continue;
            if (state.flags & (thermal.FANF_SPEED | thermal.FANF_LEVEL) == 0) continue;
            const fan = &looks.fans[looks.fan_count];
            fan.* = .{ .rpm = state.rpm, .percent = state.percent, .flags = state.flags };
            copyLabel(&fan.name, state.name);
            looks.fan_count += 1;
        }
    }

    fn readMemory(looks: *Looks) void {
        const sys = looks.sys;
        const tally = &looks.tally;
        tally.take(sys);
        tally.name(sys);
        var memory = Memory{ .free = tally.free_bytes, .walked = true };
        for (tally.owners[0..tally.used]) |*owner| {
            if (owner.system()) {
                memory.system += owner.bytes;
            } else if (owner.living) {
                memory.tasks += owner.bytes;
            } else {
                memory.ended += owner.bytes;
            }
        }
        // Owners there was no room for: counted as running tasks', which
        // most are.
        memory.tasks += tally.rest.bytes;
        looks.memory = memory;
    }

    fn readHost(looks: *Looks) void {
        const sb = looks.sb orelse return;
        var name: [63:0]u8 = @splat(0);
        if (sb.GetHostName(&name, name.len) != 0) return;
        looks.host = name;
    }

    /// Every interface's state and counts; the rates since the last look,
    /// `micros` ago - none at the first.
    fn readLinks(looks: *Looks, micros: u64) void {
        const sb = looks.sb orelse return;
        const list = sb.ObtainInterfaceList() orelse return;
        defer sb.ReleaseInterfaceList(list);
        var kept: [max_links]Link = @splat(.{});
        var count: u32 = 0;
        var it = list.iterator();
        while (it.next()) |node| {
            if (count == max_links) break;
            const name = node.name orelse continue;
            var state: u32 = 0;
            var address: u32 = 0;
            var speed: u64 = 0;
            var bytes: [2]u64 = @splat(0);
            const tags = [_]TagItem{
                .{ .tag = bsd.IFQ_State, .data = @intFromPtr(&state) },
                .{ .tag = bsd.IFQ_Address, .data = @intFromPtr(&address) },
                .{ .tag = bsd.IFQ_Speed, .data = @intFromPtr(&speed) },
                .{ .tag = bsd.IFQ_BytesReceived, .data = @intFromPtr(&bytes[received]) },
                .{ .tag = bsd.IFQ_BytesSent, .data = @intFromPtr(&bytes[sent]) },
                .{},
            };
            if (sb.QueryInterfaceTagList(name, &tags) != 0) continue;
            if (state & bsd.IFSTATE_LOOPBACK != 0) continue;
            const link = &kept[count];
            link.* = .{
                .up = state & bsd.IFSTATE_UP != 0,
                .address = address,
                .speed = speed,
                .bytes = bytes,
                .read = true,
            };
            copyLabel(&link.name, name);
            // Its rates, against its counts at the last look.
            if (looks.find(&link.name)) |before| {
                if (micros > 0 and before.read) {
                    for (0..2) |direction| {
                        // Counts that went back are of an interface made
                        // again under the same name.
                        const moved = bytes[direction] -| before.bytes[direction];
                        link.rate[direction] = moved * 1_000_000 / micros;
                    }
                }
            }
            count += 1;
        }
        looks.links = kept;
        looks.link_count = count;
        // The one shown: the first that is up, else the first.
        var shown: ?u32 = null;
        for (looks.links[0..count], 0..) |*link, index| {
            if (!link.up) continue;
            shown = @intCast(index);
            break;
        }
        if (shown == null and count > 0) shown = 0;
        looks.shown = shown;
        const index = shown orelse return;
        const link = &looks.links[index];
        if (!sameLabel(&link.name, &looks.shown_name)) {
            looks.shown_name = link.name;
            looks.received_history = .{};
            looks.sent_history = .{};
        }
        if (micros > 0) {
            looks.received_history.push(link.rate[received]);
            looks.sent_history.push(link.rate[sent]);
        }
    }

    fn find(looks: *const Looks, name: *const [label_max:0]u8) ?*const Link {
        for (looks.links[0..looks.link_count]) |*link| {
            if (sameLabel(&link.name, name)) return link;
        }
        return null;
    }
};

/// Whether a sensor's name says it measures the processor.
fn namesProcessor(name: *const [label_max:0]u8) bool {
    const names = [_][]const u8{ "Processor", "SoC", "CPU", "Package" };
    for (names) |known| {
        if (startsWith(name, known)) return true;
    }
    return false;
}

fn startsWith(name: *const [label_max:0]u8, start: []const u8) bool {
    if (start.len > label_max) return false;
    for (start, 0..) |char, at| {
        if (name[at] != char) return false;
    }
    return true;
}

fn sameLabel(one: *const [label_max:0]u8, other: *const [label_max:0]u8) bool {
    for (one, other) |a, b| {
        if (a != b) return false;
        if (a == 0) return true;
    }
    return true;
}

fn copyLabel(into: *[label_max:0]u8, name: ?[*:0]const u8) void {
    into.* = @splat(0);
    const text = name orelse return;
    var at: usize = 0;
    while (at < label_max and text[at] != 0) : (at += 1) into[at] = text[at];
}
