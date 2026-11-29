// SPDX-License-Identifier: MPL-2.0
//! The machine started: what StartAcpi does once the firmware's tables
//! are loaded, in the order the firmware is written for - and what
//! tools/acpicheck --run does over a folder of saved tables, with this
//! same code.
//!
//! **Before the tables load** the fixed description says where the lock
//! the firmware shares with the system is, where its control blocks are
//! and where its event blocks (`facts`): the tables' own code may take
//! that lock as they load. Nothing is touched.
//!
//! **Then, in order** (`run`):
//! - the mode in which the machine's events are the system's (ACPI
//!   mode): where the first control block says the machine is not in
//!   it, the value the fixed description names is written to its port,
//!   and the block read until it says so, for at most three seconds. A
//!   machine that would not change is left as it is, and nothing of the
//!   firmware's is run. A machine without the fixed hardware has no
//!   other mode;
//! - where the firmware's tables send their own debug lines, said before
//!   the first method: AMD's print through `\M460` to the UART whose
//!   memory address or port `\M453` holds, when it is not 0, and every
//!   method that prints then waits for that UART;
//! - the embedded controller the ECDT describes, where the machine has
//!   that table: reachable from here on, for the methods that reach it
//!   before its device is found, its regions not told yet
//!   (`ec/_ec.zig`);
//! - `\_PIC(1)`: the interrupt controllers are the I/O APICs, so that
//!   the routing the `_PRT`s give from then on is theirs;
//! - `\_INI`, where there is one, and `\_SB._INI`;
//! - memory, the ports and PCI's configuration space connected, and the
//!   `_REG` of each region of PCI's configuration space run - memory and
//!   the ports are always there, and their regions are not told;
//! - each device, processor and thermal zone in the namespace's order:
//!   its `_STA`, its `_INI` where that says it is present, and the names
//!   inside it where it is present or works. One whose `_STA` fails, or
//!   answers no integer, counts as working but not present;
//! - `\_SB._OSC`: the capabilities of the platform the system has
//!   (`PLATFORM_SUPPORT`) asked for, and what the firmware granted said;
//!   and what USB4's would hand over of its tunnels said, nothing taken
//!   (grant.zig);
//! - the embedded controller: the first device with its id whose `_CRS`
//!   names its two ports, in place of the ECDT's, and its space
//!   connected - the `_REG` of each region of it run, and the
//!   controller's own where it has no such region;
//! - each processor's `_CST`, its idle states handed to its core
//!   (idle.zig), and its `_CPC`, the frequencies of its core's levels
//!   handed to the core, whose speed the system sets from then on
//!   (speed.zig);
//! - the machine's events: the methods under `\_GPE` found, the events
//!   the devices' `_PRW`s name marked as waking the machine - all the
//!   devices', there or not, but the buttons' and the lid's -, the server
//!   put on the event line and the events with a method that wake
//!   nothing turned on, with the embedded controller's, which runs its
//!   queries (events/_events.zig);
//! - each host bridge there handed to the board's list as a PCI part,
//!   with what its `_OSC` grants (grant.zig), where its `_PRT`s and
//!   those of the bridges below it route its lines (routing.zig), and
//!   the windows of its `_CRS` (bridges.zig); after it, each xHCI
//!   controller below it whose ports' sockets are described, as the part
//!   of its PCI function (sockets.zig);
//! - whoever asked to be told of the firmware's notifications told that
//!   the start is done, by one about the root (ACPI_NOTIFY_STARTED): what
//!   the namespace describes is there to be looked for from then on.
//!
//! An evaluation that ends with an error is said by the interpreter and
//! counted, and the start goes on with the next. Each method is said in
//! the log at the debug level before it runs, so that a start that never
//! comes back names the method it stopped in; the tool watches each
//! evaluation instead (`Watch`).

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const acpi_base = @import("../acpi_base.zig");
const AcpiBase = acpi_base.AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const Error = interpreter.Error;
const region = @import("../region/_region.zig");
const idle = @import("idle.zig");
const events = @import("../events/_events.zig");
const notice = @import("../interpreter/notice.zig");
const _ec = @import("../ec/_ec.zig");
const bridges = @import("bridges.zig");
const grant = @import("grant.zig");

/// Told of each name the start evaluates: before, with the arguments its
/// method is given, and after, with what it answered or the error it
/// ended with - what the answer holds is the start's, and let go of
/// after. Told as well before and after each space is connected, which
/// runs the `_REG`s of its regions in between.
pub const Watch = struct {
    before: *const fn (ab: *AcpiBase, node: *Node, args: []const Item) void,
    after: *const fn (ab: *AcpiBase, node: *Node, answer: Error!Item) void,
    connect: *const fn (ab: *AcpiBase, space: u8, done: bool) void,
};

/// What `_STA` answers for a device that has none: present, decoding,
/// shown and working.
pub const STATUS_ALL: u64 = acpi.ACPI_STA_PRESENT | acpi.ACPI_STA_ENABLED | acpi.ACPI_STA_SHOWN | acpi.ACPI_STA_FUNCTIONING;

/// How long the machine is given to change its mode, in milliseconds.
const MODE_PATIENCE_MS = 3000;

/// The control block's bit that says the machine is in ACPI mode.
const SCI_EN: u64 = 1 << 0;

/// The spaces connected before the devices start, in this order.
const CONNECTED = [_]u8{
    hardware_acpi.SPACE_SYSTEM_MEMORY,
    hardware_acpi.SPACE_SYSTEM_IO,
    hardware_acpi.SPACE_PCI_CONFIG,
};

/// `\_SB._OSC`'s UUID for the platform's capabilities,
/// 0811B06E-4A27-44F9-8D60-3CBBC22E7B48, in the byte order ToUUID writes.
const PLATFORM_UUID = [16]u8{ 0x6E, 0xB0, 0x11, 0x08, 0x27, 0x4A, 0xF9, 0x44, 0x8D, 0x60, 0x3C, 0xBB, 0xC2, 0x2E, 0x7B, 0x48 };

/// The platform's capabilities the system has, the second word of
/// `\_SB._OSC`'s buffer. A step that gives the system one adds its bit
/// here: the cores' speed by their `_CPC`, in its first and second
/// version (speed.zig).
pub const PLATFORM_SUPPORT: u32 = OSC_CPPC | OSC_CPPC2;

/// The capabilities' bits: collaborative performance control, and its
/// second version.
const OSC_CPPC: u32 = 1 << 5;
const OSC_CPPC2: u32 = 1 << 6;

/// What the start did, for the line it ends with.
pub const Counts = struct {
    /// `_STA`s asked, and the devices they said are not there.
    statuses: u32 = 0,
    absent: u32 = 0,
    /// `_INI`s run.
    inits: u32 = 0,
    /// Evaluations that ended with an error.
    failed: u32 = 0,
};

/// What the start and `\_GL` take from the fixed description before the
/// tables load: the firmware's lock in its control structure, the
/// control blocks the firmware is told through, and the event blocks.
/// Nothing is touched; a machine without the fixed hardware has none of
/// them.
pub fn facts(ab: *AcpiBase) void {
    const fadt = ab.machine.findTable(ab, "FACP", "", "") orelse return;
    const fixed = hardware_acpi.readFadt(@intFromPtr(fadt.ptr));
    if (fixed.flags & hardware_acpi.FLAG_HW_REDUCED_ACPI != 0) return;
    ab.control = .{ registerOf(fixed.pm1a_cnt_blk), registerOf(fixed.pm1b_cnt_blk) };
    sharedLock(ab);
    events.facts(ab, &fixed);
}

/// The firmware's half of the shared lock, in its control structure.
fn sharedLock(ab: *AcpiBase) void {
    const structure = ab.machine.findTable(ab, "FACS", "", "") orelse return;
    if (structure.len < FACS_LEAST) return;
    const control = hardware_acpi.readFacs(@intFromPtr(structure.ptr));
    if (control.length >= FACS_LEAST) ab.firmware_lock = control.global_lock;
}

/// The least a control structure is: up to its flags, the lock among
/// them.
const FACS_LEAST = 40;

/// A control block as the start reaches it: its address, its space and
/// how many bytes each access to it is - what the register says, its bit
/// width where it says nothing, two bytes where neither does.
fn registerOf(block: hardware_acpi.Register) acpi_base.Register {
    if (!block.present()) return .{};
    const width: u8 = switch (block.access_size) {
        hardware_acpi.ACCESS_BYTE => 1,
        hardware_acpi.ACCESS_WORD => 2,
        hardware_acpi.ACCESS_DWORD => 4,
        else => switch (block.bit_width) {
            8 => 1,
            32 => 4,
            else => 2,
        },
    };
    return .{ .address = block.address, .space = block.space_id, .width = width };
}

/// The machine started, its tables loaded: everything the file's header
/// lists, in that order. ACPIERR_OK, or ACPIERR_NO_MODE where the machine
/// would not enter ACPI mode and nothing was run.
pub fn run(ab: *AcpiBase, watch: ?*const Watch) u32 {
    const root = ab.root orelse return acpi.ACPIERR_NO_MEMORY;
    if (!enterMode(ab)) return acpi.ACPIERR_NO_MODE;
    sayDebugPort(ab);
    _ec.early(ab, root);
    var counts: Counts = .{};
    if (childOf(root, "_PIC")) |method| runOnce(ab, watch, method, &.{.{ .integer = 1 }}, &counts);
    if (childOf(root, "_INI")) |method| runOnce(ab, watch, method, &.{}, &counts);
    const system_bus = childOf(root, "_SB_");
    if (system_bus) |bus| {
        if (childOf(bus, "_INI")) |method| runOnce(ab, watch, method, &.{}, &counts);
    }
    for (CONNECTED) |space| {
        if (watch) |seen| seen.connect(ab, space, false);
        region.connectSpace(ab, space);
        if (watch) |seen| seen.connect(ab, space, true);
    }
    startDevices(ab, watch, root, system_bus, &counts);
    if (system_bus) |bus| {
        askPlatform(ab, watch, bus, &counts);
        grant.askUsb4(ab, watch, bus, &counts);
    }
    _ec.start(ab, watch, root, &counts);
    idle.handOver(ab, watch, root, &counts);
    events.start(ab, watch, root, &counts);
    bridges.hand(ab, watch, root, &counts);
    machine.log(ab, exec.LOG_INFO, "started: %u _STA asked, %u devices not there; %u _INI run; %u evaluations ended with an error\n", .{
        counts.statuses, counts.absent, counts.inits, counts.failed,
    });
    notice.keep(ab, root, acpi.ACPI_NOTIFY_STARTED);
    return acpi.ACPIERR_OK;
}

/// The machine in ACPI mode, where it has the fixed hardware: true where
/// it is - was, or is now -, false where it would not change.
fn enterMode(ab: *AcpiBase) bool {
    const control = ab.control[0];
    if (control.address == 0) return true;
    if (inMode(ab, control) orelse return refused(ab, "its control block cannot be read")) {
        machine.log(ab, exec.LOG_INFO, "the machine was in ACPI mode\n", .{});
        return true;
    }
    const fadt = ab.machine.findTable(ab, "FACP", "", "") orelse return refused(ab, "no fixed description");
    const fixed = hardware_acpi.readFadt(@intFromPtr(fadt.ptr));
    if (fixed.smi_cmd == 0 or fixed.smi_cmd > 0xFFFF or fixed.acpi_enable == 0) return refused(ab, "it names no port to ask on");
    var value: u64 = fixed.acpi_enable;
    const ask: machine.Access = .{ .space = hardware_acpi.SPACE_SYSTEM_IO, .address = fixed.smi_cmd, .width = 1, .write = true };
    if (!ab.machine.access(ab, &ask, &value)) return refused(ab, "its port cannot be reached");
    const start = ab.machine.time(ab);
    while (!(inMode(ab, control) orelse false)) {
        if (ab.machine.time(ab) - start >= MODE_PATIENCE_MS * 10_000) return refused(ab, "it did not change within 3 s");
        ab.machine.sleep(ab, 1);
    }
    machine.log(ab, exec.LOG_INFO, "the machine is in ACPI mode now\n", .{});
    return true;
}

/// Whether the control block says the machine is in ACPI mode; null
/// where it cannot be read.
fn inMode(ab: *AcpiBase, control: acpi_base.Register) ?bool {
    var value: u64 = 0;
    const request: machine.Access = .{ .space = control.space, .address = control.address, .width = control.width, .write = false };
    if (!ab.machine.access(ab, &request, &value)) return null;
    return value & SCI_EN != 0;
}

fn refused(ab: *AcpiBase, why: [*:0]const u8) bool {
    machine.log(ab, exec.LOG_ERROR, "the machine is not in ACPI mode, and %s: nothing of the firmware's is run\n", .{why});
    return false;
}

/// Where the firmware's tables send their own debug lines, said before
/// the first method runs (see the file's header). Nothing is said where
/// the tables have no such method.
fn sayDebugPort(ab: *AcpiBase) void {
    const root = ab.root orelse return;
    const printer = childOf(root, "M460") orelse return;
    if (printer.kind() != .method) return;
    const where = childOf(root, "M453") orelse return;
    const answer = interpreter.evaluate(ab, where, &.{}) catch return;
    defer interpreter.release(ab, answer);
    const value = integerIn(answer) orelse return;
    if (value == 0) {
        machine.log(ab, exec.LOG_INFO, "the firmware's debug lines (\\M460) are not sent: \\M453 is 0\n", .{});
    } else {
        machine.log(ab, exec.LOG_INFO, "the firmware's debug lines (\\M460) go to the UART at 0x%lx (\\M453)\n", .{value});
    }
}

/// Each device, processor and thermal zone below `root` started, in the
/// namespace's order (see the file's header). The system bus's own
/// `_INI` was run before.
fn startDevices(ab: *AcpiBase, watch: ?*const Watch, root: *Node, system_bus: ?*Node, counts: *Counts) void {
    var at = namespace.next(root, root);
    while (at) |node| {
        switch (node.kind()) {
            .device, .processor, .thermal_zone => {
                const status = statusOf(ab, node, watch, counts);
                if (status & acpi.ACPI_STA_PRESENT != 0) {
                    if (node != system_bus) {
                        if (childOf(node, "_INI")) |method| runOnce(ab, watch, method, &.{}, counts);
                    }
                } else {
                    counts.absent += 1;
                    if (status & acpi.ACPI_STA_FUNCTIONING == 0) {
                        at = namespace.after(root, node);
                        continue;
                    }
                }
            },
            .method => {
                at = namespace.after(root, node);
                continue;
            },
            else => {},
        }
        at = namespace.next(root, node);
    }
}

/// `\_SB._OSC` asked for the platform's capabilities the system has, and
/// what it granted - the answer's second word - said, with the errors of
/// its first where it has any.
fn askPlatform(ab: *AcpiBase, watch: ?*const Watch, system_bus: *Node, counts: *Counts) void {
    const method = childOf(system_bus, "_OSC") orelse {
        machine.log(ab, exec.LOG_INFO, "the firmware has no \\_SB._OSC\n", .{});
        return;
    };
    const uuid = bufferOf(ab, &PLATFORM_UUID) orelse return;
    defer object.release(ab, uuid);
    var words: [8]u8 = @splat(0);
    putWord(&words, 1, PLATFORM_SUPPORT);
    const capabilities = bufferOf(ab, &words) orelse return;
    defer object.release(ab, capabilities);
    const args = [_]Item{ .{ .object = uuid }, .{ .integer = 1 }, .{ .integer = 2 }, .{ .object = capabilities } };
    const answer = evaluate(ab, watch, method, &args) catch {
        counts.failed += 1;
        return;
    };
    defer interpreter.release(ab, answer);
    const bytes = bytesIn(answer) orelse {
        machine.log(ab, exec.LOG_WARNING, "\\_SB._OSC answered no buffer\n", .{});
        return;
    };
    if (bytes.len < 8) {
        machine.log(ab, exec.LOG_WARNING, "\\_SB._OSC answered %u bytes\n", .{@as(u32, @intCast(bytes.len))});
        return;
    }
    const errors = wordOf(bytes, 0);
    const granted = wordOf(bytes, 1);
    if (errors & ~@as(u32, 1) != 0) {
        machine.log(ab, exec.LOG_INFO, "\\_SB._OSC: asked for 0x%x, granted 0x%x, errors 0x%x\n", .{ PLATFORM_SUPPORT, granted, errors });
    } else {
        machine.log(ab, exec.LOG_INFO, "\\_SB._OSC: asked for 0x%x, granted 0x%x\n", .{ PLATFORM_SUPPORT, granted });
    }
}

/// A buffer object of `bytes`; null without memory.
pub fn bufferOf(ab: *AcpiBase, bytes: []const u8) ?*Object {
    const made = object.makeBytes(ab, @intCast(bytes.len)) orelse return null;
    @memcpy(made.bytes[0..bytes.len], bytes);
    return object.make(ab, .{ .buffer = made }) orelse {
        object.freeBytes(ab, made);
        return null;
    };
}

/// The 32-bit word `index` of `bytes`, the lowest byte first.
pub fn wordOf(bytes: []const u8, index: usize) u32 {
    const at = index * 4;
    return @as(u32, bytes[at]) | @as(u32, bytes[at + 1]) << 8 | @as(u32, bytes[at + 2]) << 16 | @as(u32, bytes[at + 3]) << 24;
}

pub fn putWord(bytes: []u8, index: usize, value: u32) void {
    const at = index * 4;
    bytes[at] = @truncate(value);
    bytes[at + 1] = @truncate(value >> 8);
    bytes[at + 2] = @truncate(value >> 16);
    bytes[at + 3] = @truncate(value >> 24);
}

/// `device`'s status, as `_STA` answers it (`ACPI_STA_*`): STATUS_ALL
/// where it has none, working but not present where it ends with an
/// error or answers no integer. Asked through `watch` where the start
/// is watched, and counted in `counts` where they are given.
pub fn statusOf(ab: *AcpiBase, device: *Node, watch: ?*const Watch, counts: ?*Counts) u64 {
    const node = childOf(device, "_STA") orelse return STATUS_ALL;
    if (counts) |sums| sums.statuses += 1;
    const answer = evaluate(ab, watch, node, &.{}) catch {
        if (counts) |sums| sums.failed += 1;
        return acpi.ACPI_STA_FUNCTIONING;
    };
    defer interpreter.release(ab, answer);
    return integerIn(answer) orelse acpi.ACPI_STA_FUNCTIONING;
}

/// `method` run once for the start, what it answers let go of, an error
/// counted.
fn runOnce(ab: *AcpiBase, watch: ?*const Watch, method: *Node, args: []const Item, counts: *Counts) void {
    if (method.kind() == .method and method.name == namespace.nameOf("_INI")) counts.inits += 1;
    const answer = evaluate(ab, watch, method, args) catch {
        counts.failed += 1;
        return;
    };
    interpreter.release(ab, answer);
}

/// `node` evaluated for the start: watched where it is watched, said at
/// the debug level first otherwise, where it is a method.
pub fn evaluate(ab: *AcpiBase, watch: ?*const Watch, node: *Node, args: []const Item) Error!Item {
    if (watch) |seen| {
        seen.before(ab, node, args);
        const answer = interpreter.evaluate(ab, node, args);
        seen.after(ab, node, answer);
        return answer;
    }
    if (node.kind() == .method) {
        var where: [namespace.PATH_ROOM]u8 = undefined;
        _ = namespace.pathOf(node, &where);
        machine.log(ab, exec.LOG_DEBUG, "%s\n", .{@as([*:0]const u8, @ptrCast(&where))});
    }
    return interpreter.evaluate(ab, node, args);
}

/// The integer `item` is, or holds; null for anything else.
pub fn integerIn(item: Item) ?u64 {
    return switch (item) {
        .integer => |value| value,
        .object => |held| switch (held.value) {
            .integer => |value| value,
            else => null,
        },
        else => null,
    };
}

/// The bytes of the buffer `item` holds; null for anything else.
pub fn bytesIn(item: Item) ?[]const u8 {
    return switch (item) {
        .object => |held| switch (held.value) {
            .buffer => |buffer| buffer.slice(),
            else => null,
        },
        else => null,
    };
}

/// The integer a package's element is; null for anything else.
pub fn elementInteger(element: ?*Object) ?u64 {
    const held = element orelse return null;
    return switch (held.value) {
        .integer => |value| value,
        else => null,
    };
}

/// The child `name` of `scope`, by its four characters.
pub fn childOf(scope: *Node, comptime name: *const [4]u8) ?*Node {
    return namespace.child(scope, namespace.nameOf(name));
}
