// SPDX-License-Identifier: MPL-2.0
//! acpicheck: loads a machine's tables of bytecode - a folder C:Acpi
//! saved them to (`Acpi TO`) - into a namespace on the host, with
//! acpi.resource's own interpreter, and says what loading them found;
//! with --run it then runs the firmware's methods as the resource starts
//! the machine, and says what each answered and what it touched; with
//! --resources it reads every device's resource templates.
//!
//! usage: acpicheck [--namespace] [--acpiexec | --run | --resources] <folder>
//!
//! The tables are loaded in the order the resource loads them: DSDT.aml,
//! then SSDT1.aml, SSDT2.aml and on, then PSDT1.aml and on, each as long
//! as its header says, the code at its own level run as it loads - and,
//! as the resource does before, the lock the firmware shares and the
//! control blocks taken from FACP.aml and FACS.aml. Every
//! table in the folder is there for what a method asks for by its
//! signature (LoadTable, a DataTableRegion). A line for each table says
//! how many names it made, how many terms outside a method it holds, how
//! many of its names were there already, how many of its scopes were not,
//! and how many of its terms could not be read; the interpreter's own
//! lines come before it, and a line for the whole after the last, with
//! each place the code at the tables' own level touched as they loaded.
//!
//! The machine is the host's: each address space is memory that reads 0
//! until it is written, each function's configuration space its own; the
//! clock moves only as the interpreter looks at it (100 microseconds a
//! look), sleeps or stalls, so that nothing waits. Its firmware answers
//! the system's request for ACPI mode at once: the value FACP.aml names,
//! written to its port, sets the first control block's SCI_EN.
//!
//! --run then starts the machine with the resource's own start, as
//! StartAcpi does once the tables are loaded - the machine asked into
//! ACPI mode, `\_PIC(1)`, `\_INI` and `\_SB._INI`, memory, the ports and
//! PCI's configuration space connected, each device's, processor's and
//! thermal zone's `_STA` and `_INI` in the namespace's order (a child's
//! only where its parent is present or functioning), `\_SB._OSC` asking
//! for the capabilities the system has, each processor's `_CST` and
//! `_CPC`, with the idle states and the scale its core would be handed
//! (`idle`, the controller and each state; `speed`, the controller and
//! the two frequencies), the machine's events found and turned on as the
//! resource would - `events`, the line FACP.aml names, and each general
//! event: its number, its method, whether it wakes the machine and
//! whether it would be on -, the parts it would hand over - `part`, the
//! kind, the chip, the label and the configuration space of each host
//! bridge's - and then evaluates every `_CRS` and `_PRT`,
//! each thermal zone's `_TMP`, `\_S5` and `\_PTS(5)`. Each evaluation is a
//! line with its path (each space
//! connected one with its number); the resource's lines follow, then
//! what it answered, each
//! place it touched - `mem`, `io`, `pci` segment:bus:device.function+
//! offset, `cmos`, `ec`, any other space by its number - read (`r`) or
//! written (`w`) at its width, and how often, what it waited for, and the
//! notifications it queued. After the last, every place any of them
//! touched, by space.
//!
//! --acpiexec instead does what ACPICA's acpiexec does before it dumps
//! its namespace: the spaces it connects - the embedded controllers'
//! first, then SMBus, CMOS, PCI BAR target, IPMI, GPIO, the generic
//! serial bus, PCC, PRM, fixed hardware, 0x80 and 0xE4; PCI's
//! configuration never - connected, and every device's `_STA` asked as
//! its own checks ask them (a device neither present nor functioning
//! keeps those below it from being asked), so that what `_REG` and
//! `_STA` set is the same in both dumps.
//!
//! --resources does the same, and then reads the templates of every
//! device in the namespace's order, as acpiexec's "resources" does: a
//! `Device:` line for each that has a `_CRS`, a `_PRS` or an `_AEI`, an
//! `Evaluating` line for each of them, and a line for each resource
//! GetAcpiResources read from it - its index, kind, descriptor, flags and
//! the fields its kind has, `name=value` each - or why there were none.
//!
//! With --namespace the namespace follows, a name a line in its order -
//! how deep, the name, what it holds and what that is - in the layout of
//! acpiexec's ("namespace"), so that the two can be compared.
//!
//! The exit code is 0 when every term could be read and every evaluation
//! ran to its end, 1 when an opcode was not known, a term could not be
//! read or an evaluation ended with an error, and 2 when the folder could
//! not be loaded at all.

const std = @import("std");
const mem = std.mem;
const Io = std.Io;
const sdk = @import("sdk");
const hardware_acpi = sdk.hardware.acpi;
const platform = sdk.resources.platform;
const sdk_acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
const acpi = @import("acpi");
const AcpiBase = acpi.AcpiBase;
const namespace = acpi.namespace;
const Node = namespace.Node;
const object = acpi.object;
const Object = object.Object;
const interpreter = acpi.interpreter;
const Item = interpreter.Item;
const acpi_types = sdk.resources.acpi;
const AcpiResource = acpi_types.AcpiResource;

/// A byte of an address space: the space, the function whose
/// configuration space it is in, its address.
const Key = struct {
    space: u8,
    function: u64,
    address: u64,
};

/// A place an evaluation touched: where, how wide, read or written.
const Touch = struct {
    space: u8,
    function: u64,
    address: u64,
    width: u8,
    write: bool,
};

/// Each place touched, and how often.
const Places = std.AutoArrayHashMapUnmanaged(Touch, u32);

/// The interpreter's machine on the host.
const Tool = struct {
    acpi: AcpiBase = .{ .lib = undefined, .sys_base = undefined, .machine = &machine },
    allocator: mem.Allocator,
    out: *std.ArrayList(u8),
    /// Every table in the folder.
    tables: []const []const u8 = &.{},
    /// In units of 100 nanoseconds.
    clock: u64 = 0,
    /// What the evaluation running has waited for, in microseconds.
    waited: u64 = 0,
    bytes: std.AutoHashMapUnmanaged(Key, u8) = .empty,
    /// What the evaluation running touched, and what all of them did.
    touched: Places = .empty,
    all: Places = .empty,
    evaluations: u32 = 0,
    /// The evaluations that ended with an error.
    failed: u32 = 0,
    /// The port and the value that ask the firmware for ACPI mode, and
    /// the control block whose SCI_EN it sets: FACP.aml's.
    mode_port: u64 = 0,
    mode_value: u8 = 0,
    control: hardware_acpi.Register = .{},
    /// The notifications shown so far: the number of the next.
    notices_shown: u32 = 0,
};

const machine = acpi.machine.Machine{
    .allocate = allocate,
    .free = free,
    .log = log,
    .lock = lock,
    .unlock = unlock,
    .time = time,
    .sleep = sleep,
    .stall = stall,
    .findTable = findTable,
    .access = access,
    .idleStates = idleStates,
    .speedScale = speedScale,
    .startEvents = startEvents,
    .wakeEvents = wakeEvents,
    .holdServer = holdServer,
    .releaseServer = releaseServer,
    .signal = signal,
    .lockGiven = lockGiven,
    .awaitLock = sleep,
    .addPart = addPart,
};

/// The events' task and server, which the tool does not start: the line
/// said, and each general event the resource found, as it would serve it.
fn startEvents(ab: *AcpiBase, line: u32) bool {
    const tool = toolOf(ab);
    print(tool, "events: on line {d}\n", .{line}) catch return false;
    const events = &ab.events;
    const table = events.table orelse return true;
    for (table[0..events.count], 0..) |gpe, slot| {
        if (gpe.flags & (sdk_acpi.ACPI_EVENTF_METHOD | sdk_acpi.ACPI_EVENTF_WAKE | sdk_acpi.ACPI_EVENTF_CONTROLLER) == 0) continue;
        const number = acpi.events.numberOf(events, @intCast(slot));
        const controller = gpe.flags & sdk_acpi.ACPI_EVENTF_CONTROLLER != 0;
        const kind = if (controller) "_Q.." else if (gpe.flags & sdk_acpi.ACPI_EVENTF_METHOD == 0) "-   " else if (gpe.flags & sdk_acpi.ACPI_EVENTF_LEVEL != 0) "_L.." else "_E..";
        const wake = gpe.flags & sdk_acpi.ACPI_EVENTF_WAKE != 0;
        const on = controller or (gpe.flags & sdk_acpi.ACPI_EVENTF_METHOD != 0 and !wake);
        print(tool, "events: 0x{X:0>2} {s}{s}{s}\n", .{ number, kind, if (wake) " wakes" else "", if (on) " on" else "" }) catch return false;
    }
    return true;
}

/// A part the start hands over, said: its kind, its chip, its label and
/// its configuration space, where it has one, and a USB controller's
/// sockets, a line each. The tool has no board to add it to.
fn addPart(ab: *AcpiBase, tags: [*]const sdk.utility.TagItem) bool {
    const tool = toolOf(ab);
    var kind: usize = 0;
    var chip: usize = 0;
    var label: [*:0]const u8 = "";
    var config: usize = 0;
    var first_bus: usize = 0;
    var grant: ?usize = null;
    var routes: usize = 0;
    var address: ?usize = null;
    var sockets: usize = 0;
    var socket_count: usize = 0;
    var windows: [3][2]usize = @splat(@splat(0));
    var at: usize = 0;
    while (tags[at].tag != sdk.utility.TAG_DONE) : (at += 1) {
        const item = tags[at];
        switch (item.tag) {
            st.PART_Kind => kind = item.data,
            st.PART_Chip => chip = item.data,
            st.PART_Label => label = @ptrFromInt(item.data),
            st.PART_PciConfig => config = item.data,
            st.PART_PciFirstBus => first_bus = item.data,
            st.PART_PciGrant => grant = item.data,
            st.PART_PciRouteCount => routes = item.data,
            st.PART_PciAddress => address = item.data,
            st.PART_UsbSockets => sockets = item.data,
            st.PART_UsbSocketCount => socket_count = item.data,
            st.PART_PciMem => windows[0][0] = item.data,
            st.PART_PciMemSize => windows[0][1] = item.data,
            st.PART_PciPref => windows[1][0] = item.data,
            st.PART_PciPrefSize => windows[1][1] = item.data,
            st.PART_PciIo => windows[2][0] = item.data,
            st.PART_PciIoSize => windows[2][1] = item.data,
            else => {},
        }
    }
    print(tool, "part: kind {d}, chip {d}, \"{s}\"", .{ kind, chip, mem.span(label) }) catch return false;
    if (config != 0) print(tool, ", configuration space at 0x{x} from bus {d}", .{ config, first_bus }) catch return false;
    if (grant) |granted| print(tool, ", granted 0x{x}", .{granted}) catch return false;
    if (routes != 0) print(tool, ", {d} lines routed", .{routes}) catch return false;
    if (address) |function| print(tool, ", function {d}.{d}.{d}", .{ function >> 8 & 0xFF, function >> 3 & 0x1F, function & 7 }) catch return false;
    const names = [3][]const u8{ "memory", "above 4 GiB", "ports" };
    for (windows, names) |window, window_name| {
        if (window[1] != 0) print(tool, ", {s} 0x{x} (0x{x})", .{ window_name, window[0], window[1] }) catch return false;
    }
    put(tool, "\n") catch return false;
    if (sockets == 0) return true;
    for (@as([*]const st.UsbSocket, @ptrFromInt(sockets))[0..socket_count]) |socket| {
        print(tool, "  socket: port {d}, kind {d}, flags 0x{x}, side {d}, position {d}\n", .{ socket.port, socket.kind, socket.flags, socket.side, socket.position }) catch return false;
    }
    return true;
}

/// One task: the tool never runs the server, nor anyone to signal.
fn wakeEvents(_: *AcpiBase) void {}
fn holdServer(_: *AcpiBase) void {}
fn releaseServer(_: *AcpiBase) void {}
fn signal(_: *AcpiBase, _: *sdk.exec.Task, _: u32) void {}
fn lockGiven(_: *AcpiBase) void {}

/// The scale a core would be handed, said: the controller and the two
/// frequencies.
fn speedScale(ab: *AcpiBase, controller: u32, lowest_mhz: u32, nominal_mhz: u32) bool {
    const tool = toolOf(ab);
    print(tool, "speed: the core of controller {d}: {d} MHz at the least, {d} at the nominal level\n", .{ controller, lowest_mhz, nominal_mhz }) catch return false;
    return true;
}

/// The states a core would be handed, said: the controller, then each.
fn idleStates(ab: *AcpiBase, controller: u32, states: []const platform.IdleState) bool {
    const tool = toolOf(ab);
    print(tool, "idle: the core of controller {d}:", .{controller}) catch return false;
    for (states) |state| {
        const entry = switch (state.entry) {
            platform.IDLE_MWAIT => "wait",
            platform.IDLE_PORT => "port",
            else => "halt",
        };
        print(tool, " C{d} {s} 0x{x} {d} us {d} mW;", .{ state.depth, entry, state.address, state.latency_us, state.power_mw }) catch return false;
    }
    put(tool, "\n") catch return false;
    return true;
}

fn toolOf(ab: *AcpiBase) *Tool {
    return @fieldParentPtr("acpi", ab);
}

fn allocate(ab: *AcpiBase, bytes: usize) ?[*]u8 {
    const block = toolOf(ab).allocator.alignedAlloc(u8, .@"16", bytes) catch return null;
    return block.ptr;
}

fn free(ab: *AcpiBase, memory: [*]u8, bytes: usize) void {
    const aligned: [*]align(16) u8 = @alignCast(memory);
    toolOf(ab).allocator.free(aligned[0..bytes]);
}

/// One task, nothing to lock against.
fn lock(_: *AcpiBase, _: bool) void {}
fn unlock(_: *AcpiBase) void {}

/// What a look at the clock moves it on by: 100 microseconds.
const LOOK = 1000;

fn time(ab: *AcpiBase) u64 {
    const tool = toolOf(ab);
    tool.clock += LOOK;
    return tool.clock;
}

fn sleep(ab: *AcpiBase, milliseconds: u32) void {
    const tool = toolOf(ab);
    tool.clock += @as(u64, milliseconds) * 10_000;
    tool.waited += @as(u64, milliseconds) * 1000;
}

fn stall(ab: *AcpiBase, microseconds: u32) void {
    const tool = toolOf(ab);
    tool.clock += @as(u64, microseconds) * 10;
    tool.waited += microseconds;
}

fn findTable(ab: *AcpiBase, signature: *const [4]u8, oem_id: []const u8, oem_table_id: []const u8) ?[]const u8 {
    for (toolOf(ab).tables) |code| {
        if (!mem.eql(u8, code[0..4], signature)) continue;
        if (!acpi.machine.idMatches(code[10..16], oem_id) or !acpi.machine.idMatches(code[16..24], oem_table_id)) continue;
        return code;
    }
    return null;
}

fn access(ab: *AcpiBase, request: *const acpi.machine.Access, value: *u64) bool {
    const tool = toolOf(ab);
    const pci = request.pci;
    const function: u64 = if (request.space != hardware_acpi.SPACE_PCI_CONFIG) 0 else @as(u64, pci.segment) << 24 | @as(u64, pci.bus) << 16 | @as(u64, pci.device) << 8 | pci.function;
    var index: u8 = 0;
    if (request.write) {
        while (index < request.width) : (index += 1) {
            const key: Key = .{ .space = request.space, .function = function, .address = request.address +% index };
            tool.bytes.put(tool.allocator, key, @truncate(value.* >> @intCast(8 * @as(u32, index)))) catch return false;
        }
    } else {
        var read: u64 = 0;
        while (index < request.width) : (index += 1) {
            const key: Key = .{ .space = request.space, .function = function, .address = request.address +% index };
            const byte: u64 = tool.bytes.get(key) orelse 0;
            read |= byte << @intCast(8 * @as(u32, index));
        }
        value.* = read;
    }
    if (request.write) answerMode(tool, request, value.*);
    const touch: Touch = .{ .space = request.space, .function = function, .address = request.address, .width = request.width, .write = request.write };
    count(tool, &tool.touched, touch) catch return false;
    count(tool, &tool.all, touch) catch return false;
    return true;
}

/// What the firmware does when it is asked for ACPI mode - the value
/// FACP.aml names written to its port: the first control block's SCI_EN
/// set, at once.
fn answerMode(tool: *Tool, request: *const acpi.machine.Access, value: u64) void {
    if (request.space != hardware_acpi.SPACE_SYSTEM_IO or tool.mode_port == 0) return;
    if (request.address != tool.mode_port or @as(u8, @truncate(value)) != tool.mode_value) return;
    if (!tool.control.present()) return;
    const key: Key = .{ .space = tool.control.space_id, .function = 0, .address = tool.control.address };
    const old = tool.bytes.get(key) orelse 0;
    tool.bytes.put(tool.allocator, key, old | 1) catch {};
}

fn count(tool: *Tool, places: *Places, touch: Touch) !void {
    const entry = try places.getOrPut(tool.allocator, touch);
    if (!entry.found_existing) entry.value_ptr.* = 0;
    entry.value_ptr.* += 1;
}

/// A line of the interpreter's: its RawDoFmt format with the values its
/// stream packs, the level's mark at its start written as the log writes
/// a level that is not information.
fn log(ab: *AcpiBase, format: [*:0]const u8, stream: ?*const anyopaque) void {
    const tool = toolOf(ab);
    formatInto(tool.allocator, tool.out, mem.span(format), @ptrCast(stream)) catch {};
}

fn formatInto(allocator: mem.Allocator, out: *std.ArrayList(u8), format: []const u8, stream: ?[*]const u8) !void {
    var text = format;
    if (text.len >= 2 and text[0] == sdk.exec.log.LOG_MARK) {
        try out.appendSlice(allocator, switch (text[1]) {
            '1' => "E: ",
            '2' => "W: ",
            else => "",
        });
        text = text[2..];
    }
    var at: usize = 0;
    var index: usize = 0;
    while (index < text.len) : (index += 1) {
        const char = text[index];
        if (char != '%') {
            try out.append(allocator, char);
            continue;
        }
        index += 1;
        var left = false;
        if (index < text.len and text[index] == '-') {
            left = true;
            index += 1;
        }
        var width: usize = 0;
        var zeros = false;
        if (index < text.len and text[index] == '0') zeros = true;
        while (index < text.len and std.ascii.isDigit(text[index])) : (index += 1) width = width * 10 + (text[index] - '0');
        var long = false;
        if (index < text.len and (text[index] == 'l' or text[index] == 'z')) {
            long = text[index] == 'l' or @sizeOf(usize) == 8;
            index += 1;
        }
        if (index >= text.len) break;
        const conversion = text[index];
        var piece: [64]u8 = undefined;
        const shown: []const u8 = switch (conversion) {
            '%' => "%",
            's' => blk: {
                const address = readValue(usize, stream.?, &at);
                if (address == 0) break :blk "(null)";
                const string: [*:0]const u8 = @ptrFromInt(address);
                break :blk mem.span(string);
            },
            'c' => blk: {
                piece[0] = @truncate(readValue(u32, stream.?, &at));
                break :blk piece[0..1];
            },
            'd', 'u', 'x', 'X' => blk: {
                const value: u64 = if (long) readValue(u64, stream.?, &at) else readValue(u32, stream.?, &at);
                break :blk switch (conversion) {
                    'd' => std.fmt.bufPrint(&piece, "{d}", .{if (long) @as(i64, @bitCast(value)) else @as(i32, @bitCast(@as(u32, @truncate(value))))}) catch unreachable,
                    'u' => std.fmt.bufPrint(&piece, "{d}", .{value}) catch unreachable,
                    'x' => std.fmt.bufPrint(&piece, "{x}", .{value}) catch unreachable,
                    else => std.fmt.bufPrint(&piece, "{X}", .{value}) catch unreachable,
                };
            },
            else => "",
        };
        if (!left) try pad(allocator, out, shown.len, width, if (zeros) '0' else ' ');
        try out.appendSlice(allocator, shown);
        if (left) try pad(allocator, out, shown.len, width, ' ');
    }
}

fn readValue(comptime T: type, stream: [*]const u8, at: *usize) T {
    const value = mem.readInt(T, stream[at.*..][0..@sizeOf(T)], @import("builtin").cpu.arch.endian());
    at.* += @sizeOf(T);
    return value;
}

fn pad(allocator: mem.Allocator, out: *std.ArrayList(u8), length: usize, width: usize, char: u8) !void {
    var counted = length;
    while (counted < width) : (counted += 1) try out.append(allocator, char);
}

fn put(tool: *Tool, text: []const u8) !void {
    try tool.out.appendSlice(tool.allocator, text);
}

fn print(tool: *Tool, comptime format: []const u8, args: anytype) !void {
    try tool.out.print(tool.allocator, format, args);
}

fn usage() noreturn {
    std.debug.print("usage: acpicheck [--namespace] [--acpiexec | --run | --resources] <folder>\n", .{});
    std.process.exit(2);
}

const Mode = enum { load, acpiexec, run, resources };

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var dump = false;
    var mode: Mode = .load;
    var folder_path: ?[]const u8 = null;
    for (args[1..]) |arg| {
        if (mem.eql(u8, arg, "--namespace")) {
            dump = true;
        } else if (mem.eql(u8, arg, "--run") and mode == .load) {
            mode = .run;
        } else if (mem.eql(u8, arg, "--acpiexec") and mode == .load) {
            mode = .acpiexec;
        } else if (mem.eql(u8, arg, "--resources") and mode == .load) {
            mode = .resources;
        } else if (folder_path == null and arg.len > 0 and arg[0] != '-') {
            folder_path = arg;
        } else usage();
    }
    const path = folder_path orelse usage();
    var folder = Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch |err| {
        std.debug.print("acpicheck: {s}: {t}\n", .{ path, err });
        std.process.exit(2);
    };
    defer folder.close(io);

    var out: std.ArrayList(u8) = .empty;
    var tool: Tool = .{ .allocator = init.gpa, .out = &out };
    tool.tables = readTables(io, arena, folder) catch |err| {
        std.debug.print("acpicheck: {s}: {t}\n", .{ path, err });
        std.process.exit(2);
    };
    const ab = &tool.acpi;
    if (!namespace.make(ab)) {
        std.debug.print("acpicheck: no memory for the namespace\n", .{});
        std.process.exit(2);
    }
    if (findTable(ab, "FACP", "", "")) |fadt| {
        const fixed = hardware_acpi.readFadt(@intFromPtr(fadt.ptr));
        tool.mode_port = fixed.smi_cmd;
        tool.mode_value = fixed.acpi_enable;
        tool.control = fixed.pm1a_cnt_blk;
        ab.events.line = fixed.sci_int;
    }
    acpi.start.facts(ab);

    // The DSDT, then each SSDT and each PSDT by its number.
    var index: u16 = 0;
    const dsdt = folder.readFileAlloc(io, "DSDT.aml", arena, .limited(hardware_acpi.MOST_TABLE_BYTES)) catch |err| {
        std.debug.print("acpicheck: {s}/DSDT.aml: {t}\n", .{ path, err });
        std.process.exit(2);
    };
    try loadOne(&tool, dsdt, "DSDT", &index, 1);
    for ([_]*const [4]u8{ "SSDT", "PSDT" }) |signature| {
        var place: u16 = 1;
        while (true) : (place += 1) {
            var name_buffer: [16]u8 = undefined;
            const name = try std.fmt.bufPrint(&name_buffer, "{s}{d}.aml", .{ signature, place });
            const code = folder.readFileAlloc(io, name, arena, .limited(hardware_acpi.MOST_TABLE_BYTES)) catch |err| switch (err) {
                error.FileNotFound => break,
                else => {
                    std.debug.print("acpicheck: {s}/{s}: {t}\n", .{ path, name, err });
                    std.process.exit(2);
                },
            };
            try loadOne(&tool, code, signature, &index, place);
        }
    }
    acpi.resolve.loaded(ab);
    const sum = ab.loaded;
    try print(&tool, "{d} tables, {d} names; {d} terms outside a method; {d} defined again, {d} not there, {d} not known, {d} broken\n", .{
        ab.tables, sum.names, sum.code, sum.again, sum.missing, sum.unknown, sum.broken,
    });
    // What the code at the tables' own level touched as they loaded.
    try showTouched(&tool);
    try showNotices(&tool);
    switch (mode) {
        .load => {},
        .acpiexec, .resources => {
            for (ACPIEXEC_SPACES) |space| acpi.region.connectSpace(ab, space);
            if (ab.root) |root| askStatus(&tool, root);
            if (mode == .resources) try showTemplates(&tool);
        },
        .run => try runStart(&tool),
    }
    try showNotices(&tool);
    if (dump) {
        try put(&tool, "ACPI Namespace (from Namespace Root):\n");
        try dumpNamespace(&tool);
    }
    try Io.File.stdout().writeStreamingAll(io, out.items);
    std.process.exit(if (sum.unknown + sum.broken + tool.failed == 0) 0 else 1);
}

/// Every table in `folder`: each `.aml` file whose header holds, in the
/// order of their names, each as long as its header says and aligned as
/// the firmware aligns its own - the control structure's lock is reached
/// as a word in place.
fn readTables(io: Io, arena: mem.Allocator, folder: Io.Dir) ![]const []const u8 {
    var names: std.ArrayList([]const u8) = .empty;
    var walker = folder.iterate();
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file or !mem.endsWith(u8, entry.name, ".aml")) continue;
        try names.append(arena, try arena.dupe(u8, entry.name));
    }
    mem.sort([]const u8, names.items, {}, nameBefore);
    var tables: std.ArrayList([]const u8) = .empty;
    for (names.items) |name| {
        const code = folder.readFileAlloc(io, name, arena, .limited(hardware_acpi.MOST_TABLE_BYTES)) catch continue;
        if (code.len < 36) continue;
        const length = mem.readInt(u32, code[4..8], .little);
        if (length < 36 or length > code.len) continue;
        const aligned = try arena.alignedAlloc(u8, .@"64", length);
        @memcpy(aligned, code[0..length]);
        try tables.append(arena, aligned);
    }
    return tables.items;
}

fn nameBefore(_: void, one: []const u8, other: []const u8) bool {
    return mem.order(u8, one, other) == .lt;
}

/// `code`, the `place`th table of `signature`, loaded as the next.
fn loadOne(tool: *Tool, code: []const u8, signature: *const [4]u8, index: *u16, place: u16) !void {
    const ab = &tool.acpi;
    const length = if (code.len >= 8) mem.readInt(u32, code[4..8], .little) else 0;
    if (code.len < 36 or !mem.eql(u8, code[0..4], signature) or length < 36 or length > code.len) {
        try print(tool, "{s} {d}: not a table of its signature, or shorter than it says: left out\n", .{ signature, place });
        return;
    }
    index.* += 1;
    const loaded = acpi.load.loadTable(ab, .{ .code = code[0..length], .index = index.*, .place = place });
    try print(tool, "{s} {d}: {d} bytes, {d} names; {d} terms outside a method; {d} defined again, {d} not there, {d} not known, {d} broken\n", .{
        signature, place, length, loaded.names, loaded.code, loaded.again, loaded.missing, loaded.unknown, loaded.broken,
    });
}

// --- the start, and what the steps after it ask -----------------------------------

/// The spaces acpiexec connects before it dumps, in its order.
const ACPIEXEC_SPACES = [_]u8{
    hardware_acpi.SPACE_EMBEDDED_CONTROL,   hardware_acpi.SPACE_SMBUS,
    hardware_acpi.SPACE_SYSTEM_CMOS,        hardware_acpi.SPACE_PCI_BAR_TARGET,
    hardware_acpi.SPACE_IPMI,               hardware_acpi.SPACE_GENERAL_PURPOSE_IO,
    hardware_acpi.SPACE_GENERIC_SERIAL_BUS, hardware_acpi.SPACE_PCC,
    hardware_acpi.SPACE_PRM,                hardware_acpi.SPACE_FUNCTIONAL_FIXED,
    0x80,                                   0xE4,
};

fn runStart(tool: *Tool) !void {
    const ab = &tool.acpi;
    const root = ab.root orelse return;
    try put(tool, "--- the start\n");
    const answer = acpi.start.run(ab, &watch);
    if (answer != acpi_types.ACPIERR_OK) {
        try print(tool, "--- the start ended without starting the machine ({d})\n", .{answer});
        tool.failed += 1;
        return;
    }

    try put(tool, "--- what the steps after it ask\n");
    try evaluateEach(tool, "_CRS", &.{ .device, .processor, .thermal_zone, .power_resource });
    try evaluateEach(tool, "_PRT", &.{.device});
    try evaluateEach(tool, "_TMP", &.{.thermal_zone});
    if (childOf(root, "_S5_")) |node| _ = try evaluate(tool, node, &.{});
    if (childOf(root, "_PTS")) |method| _ = try evaluate(tool, method, &.{.{ .integer = 5 }});
    try print(tool, "--- {d} evaluations, {d} ended with an error; every place touched:\n", .{ tool.evaluations, tool.failed });
    try showAll(tool);
}

/// The resource's start told of each evaluation and each space it
/// connects, shown as the tool shows its own.
const watch: acpi.start.Watch = .{ .before = watchBefore, .after = watchAfter, .connect = watchConnect };

fn watchBefore(ab: *AcpiBase, node: *Node, args: []const Item) void {
    begin(toolOf(ab), node, args) catch {};
}

fn watchAfter(ab: *AcpiBase, _: *Node, answer: interpreter.Error!Item) void {
    finish(toolOf(ab), answer) catch {};
}

fn watchConnect(ab: *AcpiBase, space: u8, done: bool) void {
    const tool = toolOf(ab);
    if (!done) {
        print(tool, "connect space {d}\n", .{space}) catch {};
        beginEvaluation(tool);
        return;
    }
    showTouched(tool) catch {};
    showNotices(tool) catch {};
}

/// Each device's `_STA` below `scope`, in the namespace's order, as
/// acpiexec's own checks ask them before it dumps: a device neither
/// present nor functioning, or whose `_STA` fails, keeps the devices
/// below it from being asked.
fn askStatus(tool: *Tool, scope: *Node) void {
    const ab = &tool.acpi;
    var at = scope.first;
    while (at) |node| : (at = node.next) {
        switch (node.kind()) {
            .method => continue,
            .device => if (childOf(node, "_STA")) |method| {
                const result = interpreter.call(ab, method, &.{}) catch continue;
                defer interpreter.release(ab, result);
                const status: u64 = switch (result) {
                    .integer => |value| value,
                    .object => |answered| switch (answered.value) {
                        .integer => |value| value,
                        else => 0,
                    },
                    else => 0,
                };
                if (status & 0x09 == 0) continue;
            },
            else => {},
        }
        askStatus(tool, node);
    }
}

/// Every name `name` in the namespace whose parent is of one of `kinds`,
/// evaluated.
fn evaluateEach(tool: *Tool, comptime name: *const [4]u8, kinds: []const object.Kind) !void {
    const root = tool.acpi.root orelse return;
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.name != namespace.nameOf(name)) continue;
        const parent = node.parent orelse continue;
        if (mem.indexOfScalar(object.Kind, kinds, parent.kind()) == null) continue;
        _ = try evaluate(tool, node, &.{});
    }
}

fn childOf(scope: *Node, comptime name: *const [4]u8) ?*Node {
    return namespace.child(scope, namespace.nameOf(name));
}

fn beginEvaluation(tool: *Tool) void {
    tool.touched.clearRetainingCapacity();
    tool.waited = 0;
}

/// An evaluation's line: its path, and the arguments its method is
/// given.
fn begin(tool: *Tool, node: *Node, args: []const Item) error{OutOfMemory}!void {
    try showPath(tool, node);
    if (args.len > 0) {
        try put(tool, " (");
        for (args, 0..) |arg, index| {
            if (index > 0) try put(tool, ", ");
            try showItem(tool, arg, 1);
        }
        try put(tool, ")");
    }
    try put(tool, "\n");
    beginEvaluation(tool);
    tool.evaluations += 1;
}

/// What an evaluation answered, or the error it ended with; what it
/// touched and what it queued.
fn finish(tool: *Tool, answer: interpreter.Error!Item) error{OutOfMemory}!void {
    if (answer) |result| {
        try put(tool, "  = ");
        try showItem(tool, result, 0);
        try put(tool, "\n");
    } else |err| {
        tool.failed += 1;
        try print(tool, "  failed: {t}\n", .{err});
    }
    try showTouched(tool);
    try showNotices(tool);
}

/// `node` evaluated with `args` as the resource evaluates a name - its
/// method run, or what it holds read -, shown as the start's are: the
/// integer it answered, null where it answered none or failed.
fn evaluate(tool: *Tool, node: *Node, args: []const Item) error{OutOfMemory}!?u64 {
    const ab = &tool.acpi;
    try begin(tool, node, args);
    const answer = interpreter.evaluate(ab, node, args);
    try finish(tool, answer);
    const result = answer catch return null;
    defer interpreter.release(ab, result);
    return acpi.start.integerIn(result);
}

// --- what was answered and touched -------------------------------------------------

fn showPath(tool: *Tool, node: *const Node) !void {
    var path: [namespace.PATH_ROOM]u8 = undefined;
    const length = namespace.pathOf(node, &path);
    try put(tool, path[0..length]);
}

fn showItem(tool: *Tool, item: Item, depth: u32) error{OutOfMemory}!void {
    switch (item) {
        .none => try put(tool, "(nothing)"),
        .integer => |value| try print(tool, "0x{X}", .{value}),
        .object => |held| try showObject(tool, held, depth),
        else => try put(tool, "(a reference)"),
    }
}

/// An object as a line shows it: a package's elements two deep, a
/// buffer's every byte.
fn showObject(tool: *Tool, held: *const Object, depth: u32) error{OutOfMemory}!void {
    switch (held.value) {
        .integer => |value| try print(tool, "0x{X}", .{value}),
        .string => |text| try print(tool, "\"{s}\"", .{text.slice()}),
        .buffer => |bytes| {
            try print(tool, "Buffer ({d})", .{bytes.length});
            if (bytes.length > 0) try put(tool, " =");
            for (bytes.slice()) |byte| try print(tool, " {X:0>2}", .{byte});
        },
        .package => |package| {
            try print(tool, "Package ({d})", .{package.count});
            if (depth >= 2 or package.count == 0) return;
            try put(tool, " {");
            for (package.elements[0..package.count], 0..) |element, index| {
                try put(tool, if (index == 0) " " else ", ");
                if (element) |inside| try showObject(tool, inside, depth + 1) else try put(tool, "-");
            }
            try put(tool, " }");
        },
        .name => |reference| try showNameString(tool, reference.path[0..reference.length]),
        .reference => try put(tool, "(a reference)"),
        else => try put(tool, typeName(held)),
    }
}

/// A name string as the bytecode writes it, as text.
fn showNameString(tool: *Tool, bytes: []const u8) !void {
    var at: usize = 0;
    while (at < bytes.len and (bytes[at] == '\\' or bytes[at] == '^')) : (at += 1) try tool.out.append(tool.allocator, bytes[at]);
    var segments: usize = 1;
    if (at < bytes.len) switch (bytes[at]) {
        0x00 => return,
        0x2E => {
            segments = 2;
            at += 1;
        },
        0x2F => {
            if (at + 1 >= bytes.len) return;
            segments = bytes[at + 1];
            at += 2;
        },
        else => {},
    };
    var index: usize = 0;
    while (index < segments and at + 4 <= bytes.len) : (index += 1) {
        if (index > 0) try put(tool, ".");
        try put(tool, bytes[at .. at + 4]);
        at += 4;
    }
}

fn showPlace(tool: *Tool, touch: Touch) !void {
    switch (touch.space) {
        hardware_acpi.SPACE_SYSTEM_MEMORY => try print(tool, "mem {X:0>8}", .{touch.address}),
        hardware_acpi.SPACE_SYSTEM_IO => try print(tool, "io {X:0>4}", .{touch.address}),
        hardware_acpi.SPACE_PCI_CONFIG => try print(tool, "pci {X:0>4}:{X:0>2}:{X:0>2}.{X}+{X:0>3}", .{
            touch.function >> 24, (touch.function >> 16) & 0xFF, (touch.function >> 8) & 0xFF, touch.function & 0xFF, touch.address,
        }),
        hardware_acpi.SPACE_SYSTEM_CMOS => try print(tool, "cmos {X:0>2}", .{touch.address}),
        hardware_acpi.SPACE_EMBEDDED_CONTROL => try print(tool, "ec {X:0>2}", .{touch.address}),
        else => try print(tool, "space {X:0>2} {X}", .{ touch.space, touch.address }),
    }
}

/// What the evaluation running touched, each place once with how often,
/// and what it waited for.
fn showTouched(tool: *Tool) !void {
    if (tool.touched.count() == 0 and tool.waited == 0) return;
    try put(tool, "  touched:");
    for (tool.touched.keys(), tool.touched.values(), 0..) |touch, times, index| {
        try put(tool, if (index == 0) " " else ", ");
        try showPlace(tool, touch);
        try print(tool, " {c}{d}", .{ @as(u8, if (touch.write) 'w' else 'r'), touch.width });
        if (times > 1) try print(tool, " x{d}", .{times});
    }
    if (tool.waited > 0) try print(tool, "; waited {d} us", .{tool.waited});
    try put(tool, "\n");
}

fn showNotices(tool: *Tool) !void {
    const ab = &tool.acpi;
    while (acpi.notice.next(ab, &tool.notices_shown, null)) |taken| {
        try put(tool, "  notify ");
        try showPath(tool, taken.node);
        try print(tool, " 0x{X}", .{taken.value});
        if (taken.missed != 0) try print(tool, " ({d} before it not kept)", .{taken.missed});
        try put(tool, "\n");
    }
}

fn touchBefore(_: void, one: Touch, other: Touch) bool {
    if (one.space != other.space) return one.space < other.space;
    if (one.function != other.function) return one.function < other.function;
    if (one.address != other.address) return one.address < other.address;
    if (one.write != other.write) return !one.write;
    return one.width < other.width;
}

/// Every place any evaluation touched, a line a place: how it was read
/// and written, and how often.
fn showAll(tool: *Tool) !void {
    const places = try tool.allocator.dupe(Touch, tool.all.keys());
    defer tool.allocator.free(places);
    mem.sort(Touch, places, {}, touchBefore);
    var index: usize = 0;
    while (index < places.len) {
        const first = places[index];
        try put(tool, "  ");
        try showPlace(tool, first);
        while (index < places.len and places[index].space == first.space and places[index].function == first.function and places[index].address == first.address) : (index += 1) {
            const touch = places[index];
            try print(tool, " {c}{d} x{d}", .{ @as(u8, if (touch.write) 'w' else 'r'), touch.width, tool.all.get(touch).? });
        }
        try put(tool, "\n");
    }
}

// --- the resource templates ------------------------------------------------------

/// Each device's templates in the namespace's order, a line for each
/// resource read from them.
fn showTemplates(tool: *Tool) !void {
    const ab = &tool.acpi;
    const root = ab.root orelse return;
    const names = [_]*const [4]u8{ "_CRS", "_PRS", "_AEI" };
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.kind() != .device) continue;
        var any = false;
        inline for (names) |name| any = any or childOf(node, name) != null;
        if (!any) continue;
        try put(tool, "\nDevice: ");
        try showPath(tool, node);
        try put(tool, "\n");
        inline for (names) |name| {
            if (childOf(node, name)) |template| {
                try print(tool, "Evaluating {s}\n", .{name});
                tool.evaluations += 1;
                var err: u32 = acpi_types.ACPIERR_OK;
                if (acpi.GetAcpiResources(ab, @ptrCast(template), &err)) |list| {
                    defer acpi.FreeAcpiResources(ab, list);
                    for (list.items[0..list.count], 0..) |*resource, index| try showResource(tool, index, resource);
                } else {
                    tool.failed += 1;
                    try print(tool, "No resources: {s}\n", .{switch (err) {
                        acpi_types.ACPIERR_NO_TEMPLATE => "no template",
                        acpi_types.ACPIERR_FAILED => "the method failed",
                        acpi_types.ACPIERR_BROKEN => "the template is broken",
                        acpi_types.ACPIERR_NO_MEMORY => "no memory",
                        else => "a reason not known",
                    }});
                }
            }
        }
    }
}

/// The kinds' names, by ACPI_RES_*.
const KIND_NAMES = [_][]const u8{
    "none",  "memory",       "io",          "bus",       "space",              "interrupt",
    "dma",   "register",     "gpio",        "i2c",       "spi",                "uart",
    "csi2",  "pin_function", "pin_config",  "pin_group", "pin_group_function", "pin_group_config",
    "clock", "choice",       "choices_end", "vendor",    "unknown",
};

/// The flags' names, by the bit of each ACPI_RESF_*.
const FLAG_NAMES = [_][]const u8{
    "producer",    "shared",     "wake",     "edge",             "low",       "both",
    "isa",         "writable",   "decode16", "subtractive",      "min_fixed", "max_fixed",
    "translate",   "sparse",     "master",   "device_initiated", "ten_bit",   "three_wire",
    "select_high", "big_endian", "variable",
};

/// A resource as a line: its index, kind and descriptor, its flags, the
/// fields its kind has, the controller it names, the vendor's bytes.
fn showResource(tool: *Tool, index: usize, resource: *const AcpiResource) !void {
    const kind = if (resource.kind < KIND_NAMES.len) KIND_NAMES[resource.kind] else "?";
    try print(tool, "[{X:0>2}] {s} d=0x{X:0>2} rev={d} flags=", .{ index, kind, resource.descriptor, resource.revision });
    var shown = false;
    for (FLAG_NAMES, 0..) |name, bit| {
        if (resource.flags & (@as(u32, 1) << @intCast(bit)) == 0) continue;
        try print(tool, "{s}{s}", .{ if (shown) "," else "", name });
        shown = true;
    }
    if (!shown) try put(tool, "-");
    const data = resource.data;
    switch (resource.kind) {
        acpi_types.ACPI_RES_MEMORY, acpi_types.ACPI_RES_IO, acpi_types.ACPI_RES_BUS, acpi_types.ACPI_RES_SPACE => {
            const range = data.range;
            try print(tool, " space={d} min=0x{X} max=0x{X} len=0x{X} align=0x{X} gran=0x{X} tra=0x{X} attr=0x{X}", .{
                range.space, range.minimum, range.maximum, range.length, range.alignment, range.granularity, range.translation, range.attributes,
            });
            try print(tool, " caching={d} memkind={d} ioranges={d} typeflags=0x{X}", .{ range.caching, range.memory_kind, range.io_ranges, range.type_flags });
        },
        acpi_types.ACPI_RES_INTERRUPT => try showNumbers(tool, "numbers", u32, data.interrupt.numbers[0..data.interrupt.count]),
        acpi_types.ACPI_RES_DMA => {
            try showNumbers(tool, "channels", u32, data.dma.channels[0..data.dma.count]);
            try print(tool, " request={d} widths=0x{X} speed={d}", .{ data.dma.request_line, data.dma.widths, data.dma.speed });
        },
        acpi_types.ACPI_RES_REGISTER => try print(tool, " space={d} width={d} offset={d} access={d} address=0x{X}", .{
            data.register.space, data.register.bit_width, data.register.bit_offset, data.register.access_size, data.register.address,
        }),
        acpi_types.ACPI_RES_GPIO => {
            const gpio = data.gpio;
            try print(tool, " connection={d} pull={d} restriction={d} drive={d} debounce={d}", .{
                gpio.connection, gpio.pull, gpio.restriction, gpio.drive_strength, gpio.debounce,
            });
            try showNumbers(tool, "pins", u16, gpio.pins[0..gpio.count]);
        },
        acpi_types.ACPI_RES_I2C => try print(tool, " speed={d} address=0x{X} typerev={d}", .{ data.i2c.speed, data.i2c.address, data.i2c.type_revision }),
        acpi_types.ACPI_RES_SPI => try print(tool, " speed={d} select={d} bits={d} phase={d} polarity={d} typerev={d}", .{
            data.spi.speed, data.spi.chip_select, data.spi.data_bits, data.spi.phase, data.spi.polarity, data.spi.type_revision,
        }),
        acpi_types.ACPI_RES_UART => try print(tool, " baud={d} rx={d} tx={d} bits={d} stop={d} parity={d} flow={d} lines=0x{X} typerev={d}", .{
            data.uart.baud,   data.uart.rx_fifo,      data.uart.tx_fifo, data.uart.data_bits,     data.uart.stop_bits,
            data.uart.parity, data.uart.flow_control, data.uart.lines,   data.uart.type_revision,
        }),
        acpi_types.ACPI_RES_CSI2 => try print(tool, " phy={d} port={d} typerev={d}", .{ data.csi2.phy, data.csi2.port, data.csi2.type_revision }),
        acpi_types.ACPI_RES_PIN_FUNCTION,
        acpi_types.ACPI_RES_PIN_CONFIG,
        acpi_types.ACPI_RES_PIN_GROUP,
        acpi_types.ACPI_RES_PIN_GROUP_FUNCTION,
        acpi_types.ACPI_RES_PIN_GROUP_CONFIG,
        => {
            const pins = data.pins;
            try print(tool, " function={d} config={d} value={d}", .{ pins.function, pins.config, pins.value });
            try showNumbers(tool, "pins", u16, pins.pins[0..pins.count]);
            if (pins.label) |label| try print(tool, " label={s}", .{mem.span(label)});
        },
        acpi_types.ACPI_RES_CLOCK => try print(tool, " numerator={d} divisor={d} scale={d}", .{ data.clock.numerator, data.clock.divisor, data.clock.scale }),
        acpi_types.ACPI_RES_CHOICE => try print(tool, " compatibility={d} performance={d}", .{ data.choice.compatibility, data.choice.performance }),
        else => {},
    }
    if (resource.source) |source| try print(tool, " source={s} index={d}", .{ mem.span(source), resource.source_index });
    if (resource.vendor) |bytes| {
        try put(tool, " vendor=");
        for (bytes[0..resource.vendor_length], 0..) |byte, at| try print(tool, "{s}{X:0>2}", .{ if (at == 0) "" else ",", byte });
    }
    try put(tool, "\n");
}

/// ` name=` and the numbers, by commas; `-` for none.
fn showNumbers(tool: *Tool, name: []const u8, comptime T: type, numbers: []const T) !void {
    try print(tool, " {s}=", .{name});
    if (numbers.len == 0) return put(tool, "-");
    for (numbers, 0..) |number, at| try print(tool, "{s}{d}", .{ if (at == 0) "" else ",", number });
}

// --- the namespace, as acpiexec lays it out ---------------------------------------

fn dumpNamespace(tool: *Tool) !void {
    const root = tool.acpi.root orelse return;
    var at = namespace.next(root, root);
    while (at) |node| : (at = namespace.next(root, node)) {
        const depth = namespace.depthOf(node);
        try print(tool, "{d:>2} ", .{depth});
        try tool.out.appendNTimes(tool.allocator, ' ', 2 * depth + 1);
        try put(tool, &namespace.textOf(node.name));
        try print(tool, " {s: <12} ", .{if (node.object) |held| typeName(held) else "Scope"});
        try details(tool, node);
        try put(tool, "\n");
    }
}

/// What acpiexec calls the kind of object `held` is.
fn typeName(held: *const Object) []const u8 {
    return switch (held.value) {
        .uninitialized => "Untyped",
        .integer => "Integer",
        .string => "String",
        .buffer => "Buffer",
        .package => "Package",
        .field_unit => |field| switch (field.kind) {
            .region => "RegionField",
            .bank => "BankField",
            .index => "IndexField",
        },
        .device => "Device",
        .event => "Event",
        .method => "Method",
        .mutex => "Mutex",
        .region => "Region",
        .power_resource => "Power",
        .processor => "Processor",
        .thermal_zone => "Thermal",
        .buffer_field => "BufferField",
        .debug => "DebugObject",
        .name, .reference => "Reference",
        .alias => "Alias",
    };
}

/// acpiexec's names of the address spaces.
fn spaceName(space: u8) []const u8 {
    return switch (space) {
        hardware_acpi.SPACE_SYSTEM_MEMORY => "SystemMemory",
        hardware_acpi.SPACE_SYSTEM_IO => "SystemIO",
        hardware_acpi.SPACE_PCI_CONFIG => "PCI_Config",
        hardware_acpi.SPACE_EMBEDDED_CONTROL => "EmbeddedControl",
        hardware_acpi.SPACE_SMBUS => "SMBus",
        hardware_acpi.SPACE_SYSTEM_CMOS => "SystemCMOS",
        hardware_acpi.SPACE_PCI_BAR_TARGET => "PCIBARTarget",
        hardware_acpi.SPACE_IPMI => "IPMI",
        hardware_acpi.SPACE_GENERAL_PURPOSE_IO => "GeneralPurposeIo",
        hardware_acpi.SPACE_GENERIC_SERIAL_BUS => "GenericSerialBus",
        hardware_acpi.SPACE_PCC => "PCC",
        hardware_acpi.SPACE_PRM => "PlatformRtMechanism",
        hardware_acpi.SPACE_FUNCTIONAL_FIXED => "FunctionalFixedHW",
        else => "UserDefinedRegion",
    };
}

/// How many bytes each access of a field reaches: any access and a
/// buffer's are a byte's.
fn accessBytes(field: object.Field) u32 {
    return switch (field.access()) {
        object.ACCESS_WORD => 2,
        object.ACCESS_DWORD => 4,
        object.ACCESS_QWORD => 8,
        else => 1,
    };
}

/// The name that holds `target`, for a buffer field's buffer.
fn holderOf(root: *Node, target: *const Object) ?*Node {
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.object == target) return node;
    }
    return null;
}

fn details(tool: *Tool, node: *const Node) !void {
    const held = node.object orelse return;
    switch (held.value) {
        .integer => |value| try print(tool, "= {X:0>16}", .{value}),
        .string => |text| try print(tool, "Len {X:0>2} \"{s}\"", .{ text.length, text.slice() }),
        .buffer => |bytes| {
            try print(tool, "Len {X:0>2}", .{bytes.length});
            if (bytes.length > 0) {
                try put(tool, " =");
                for (bytes.slice()[0..@min(bytes.length, 12)]) |byte| try print(tool, " {X:0>2}", .{byte});
            }
        },
        .package => |package| try print(tool, "Elements {X:0>2}", .{package.count}),
        .method => |method| try print(tool, "Args {d} Len {X:0>4}", .{ method.args(), method.length }),
        .region => |region| try print(tool, "[{s}] Addr {X:0>16} Len {X:0>4}", .{ spaceName(region.space), region.offset, region.length }),
        .field_unit => |field| {
            switch (field.kind) {
                .region => try print(tool, "Rgn [{s}]", .{&namespace.textOf(field.container.name)}),
                .bank => try print(tool, "Rgn [{s}] Bnk [{s}]", .{ &namespace.textOf(field.container.name), &namespace.textOf(field.second.?.name) }),
                .index => try print(tool, "Idx [{s}] Dat [{s}]", .{ &namespace.textOf(field.container.name), &namespace.textOf(field.second.?.name) }),
            }
            try print(tool, " Off {X:0>3} Len {X:0>2} Acc {X:0>2}", .{ field.bit_offset, field.bit_length, accessBytes(field) });
        },
        .buffer_field => |field| {
            if (holderOf(tool.acpi.root.?, field.buffer)) |holder| try print(tool, "Buf [{s}]", .{&namespace.textOf(holder.name)});
            const bytes: u32 = if (field.as_buffer or field.bit_length <= 8) 1 else field.bit_length / 8;
            try print(tool, " Off {X:0>3} Len {X:0>2} Acc {X:0>2}", .{ field.bit_offset, field.bit_length, bytes });
        },
        .processor => |cpu| try print(tool, "ID {X:0>2} Len {X:0>2} Addr {X:0>16}", .{ cpu.id, cpu.block_length, cpu.block_address }),
        .alias => |target| try print(tool, "Target {s}", .{&namespace.textOf(target.name)}),
        else => {},
    }
}
