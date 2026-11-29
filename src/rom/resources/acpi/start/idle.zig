// SPDX-License-Identifier: MPL-2.0
//! The cores' idle states: the last step of the start, each processor's
//! `_CST` read and handed to the core the processor is (`handOver`),
//! which rests in those states from then on while it has nothing to run.
//! The same walk hands each core the frequencies of its processor's
//! `_CPC` (speed.zig).
//!
//! **The processors** are the namespace's Processor terms, each by the
//! number it declares, and its devices of the identity ACPI0007, each by
//! its `_UID`; one whose `_STA` says it is not there is passed over. A
//! processor's core is the one whose own interrupt controller the
//! interrupt table (MADT) names for that number - an entry of the wide
//! kind only for a processor declared as a device -, which the machine
//! finds among the cores it runs.
//!
//! **A `_CST`** is a package: how many states, then a package for each -
//! the register that enters it, its depth (1 to 3), its latency in
//! microseconds and its power in milliwatts. The count must be one less
//! than the package's elements, or nothing of it is read. A state is read
//! where its register is a buffer that starts with a generic register's
//! descriptor and the other three are integers: one entered through the
//! processor's own means (the functional fixed space) of the class beyond
//! the halt is the core's wait, with the register's address as its hint;
//! one of another class, the halt where it is of the first depth; one in
//! the space of the ports, a read of the port the register names. A state
//! of a deeper depth whose hint is 0, one whose port is 0 and one of any
//! other space are passed over. The first `IDLE_STATES_MAX` are handed
//! over; which of them a core can enter is the chip's to say
//! (SetIdleStates). A processor without a `_CST` is handed nothing, and
//! its core halts.
//!
//! What the step found is a line in the log, each state it read one at
//! the debug level; speed.zig's a line of its own.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const platform = sdk.resources.platform;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const _start = @import("_start.zig");
const speed = @import("speed.zig");

/// A generic register's descriptor: its tag, its size with the tag and
/// the length word, and where its space, its class (the bit offset) and
/// its address are.
const REGISTER_TAG: u8 = 0x82;
const REGISTER_BYTES = 15;
const REGISTER_SPACE = 3;
const REGISTER_CLASS = 5;
const REGISTER_ADDRESS = 7;

/// The class of a state entered through the processor's own means that is
/// the processor's own, beyond the halt.
const CLASS_BEYOND_HALT: u8 = 2;

/// A processor as the namespace declares it: its number, and whether it
/// is declared as a device.
const Processor = struct {
    uid: u32,
    device: bool,
};

/// What the step found.
const Found = struct {
    processors: u32 = 0,
    described: u32 = 0,
    handed: u32 = 0,
};

/// Each processor's `_CST` and `_CPC` below `root` read and handed to its
/// core (see the file's header), the evaluations that end with an error
/// counted in `counts`.
pub fn handOver(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) void {
    const table = ab.machine.findTable(ab, "APIC", "", "");
    var found: Found = .{};
    var speeds: speed.Found = .{};
    var at = namespace.next(root, root);
    while (at) |node| {
        switch (node.kind()) {
            .processor, .device => if (processorOf(ab, node)) |processor| {
                found.processors += 1;
                if (_start.statusOf(ab, node, watch, null) & acpi.ACPI_STA_PRESENT != 0) {
                    const controller = if (table) |bytes| hardware_acpi.madtController(@intFromPtr(bytes.ptr), processor.uid, processor.device) else null;
                    handTo(ab, watch, node, processor, controller, counts, &found);
                    speed.handTo(ab, watch, node, controller, counts, &speeds);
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
    machine.log(ab, exec.LOG_INFO, "idle states: %u processors, %u with a _CST, %u cores handed theirs\n", .{
        found.processors, found.described, found.handed,
    });
    speed.report(ab, &speeds);
}

/// `processor`'s `_CST`, which `node` holds, read and handed to its core,
/// the one whose controller is `controller`.
fn handTo(ab: *AcpiBase, watch: ?*const _start.Watch, node: *Node, processor: Processor, controller: ?u32, counts: *_start.Counts, found: *Found) void {
    const method = _start.childOf(node, "_CST") orelse return;
    const answer = _start.evaluate(ab, watch, method, &.{}) catch {
        counts.failed += 1;
        return;
    };
    defer interpreter.release(ab, answer);
    var states: [platform.IDLE_STATES_MAX]platform.IdleState = undefined;
    const count = statesOf(answer, &states);
    var where: [namespace.PATH_ROOM]u8 = undefined;
    _ = namespace.pathOf(node, &where);
    const path: [*:0]const u8 = @ptrCast(&where);
    if (count == 0) {
        machine.log(ab, exec.LOG_WARNING, "%s: its _CST describes no state the system can enter\n", .{path});
        return;
    }
    found.described += 1;
    for (states[0..count]) |state| {
        machine.log(ab, exec.LOG_DEBUG, "%s: depth %u, %s 0x%lx, %u us, %u mW\n", .{
            path, state.depth, entryName(state.entry), state.address, state.latency_us, state.power_mw,
        });
    }
    const core = controller orelse {
        machine.log(ab, exec.LOG_DEBUG, "%s: the interrupt table names no core for processor %u\n", .{ path, processor.uid });
        return;
    };
    if (ab.machine.idleStates(ab, core, states[0..count])) found.handed += 1;
}

fn entryName(entry: u32) [*:0]const u8 {
    return switch (entry) {
        platform.IDLE_MWAIT => "wait",
        platform.IDLE_PORT => "port",
        else => "halt",
    };
}

/// `node` as a processor: a Processor term by its number, a device of the
/// identity ACPI0007 by its `_UID`; null for anything else.
fn processorOf(ab: *AcpiBase, node: *Node) ?Processor {
    const held = node.object orelse return null;
    switch (held.value) {
        .processor => |processor| return .{ .uid = processor.id, .device = false },
        .device => {},
        else => return null,
    }
    const hid = _start.childOf(node, "_HID") orelse return null;
    if (!answersText(ab, hid, "ACPI0007")) return null;
    const uid = _start.childOf(node, "_UID") orelse return null;
    const answer = interpreter.evaluate(ab, uid, &.{}) catch return null;
    defer interpreter.release(ab, answer);
    const value = _start.integerIn(answer) orelse return null;
    return .{ .uid = @truncate(value), .device = true };
}

/// Whether what `node` holds, or its method answers, is the string `text`.
fn answersText(ab: *AcpiBase, node: *Node, comptime text: []const u8) bool {
    const answer = interpreter.evaluate(ab, node, &.{}) catch return false;
    defer interpreter.release(ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return false,
    };
    const string = switch (held.value) {
        .string => |string| string.slice(),
        else => return false,
    };
    if (string.len != text.len) return false;
    for (string, text) |have, want| {
        if (have != want) return false;
    }
    return true;
}

/// The states of the `_CST` answer `answer` in `into`: how many, 0 where
/// it is not such a package (see the file's header).
fn statesOf(answer: Item, into: *[platform.IDLE_STATES_MAX]platform.IdleState) u32 {
    const held = switch (answer) {
        .object => |held| held,
        else => return 0,
    };
    const package = switch (held.value) {
        .package => |package| package,
        else => return 0,
    };
    if (package.count < 2) return 0;
    const count = integerOf(package.elements[0]) orelse return 0;
    if (count < 1 or count != package.count - 1) return 0;
    var kept: u32 = 0;
    for (package.elements[1..package.count]) |element| {
        if (kept == into.len) break;
        into[kept] = stateOf(element) orelse continue;
        kept += 1;
    }
    return kept;
}

/// One of a `_CST`'s states, as the file's header reads it; null where it
/// is passed over.
fn stateOf(element: ?*Object) ?platform.IdleState {
    const held = element orelse return null;
    const entry = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (entry.count != 4) return null;
    const register = bytesOf(entry.elements[0]) orelse return null;
    const depth = integerOf(entry.elements[1]) orelse return null;
    const latency = integerOf(entry.elements[2]) orelse return null;
    const power = integerOf(entry.elements[3]) orelse return null;
    if (register.len < REGISTER_BYTES or register[0] != REGISTER_TAG) return null;
    if (depth < 1 or depth > 3) return null;
    var address: u64 = 0;
    for (register[REGISTER_ADDRESS..][0..8], 0..) |byte, index| address |= @as(u64, byte) << @intCast(8 * index);
    var state: platform.IdleState = .{
        .address = address,
        .depth = @intCast(depth),
        .latency_us = @intCast(@min(latency, 0xFFFF_FFFF)),
        .power_mw = @intCast(@min(power, 0xFFFF_FFFF)),
    };
    switch (register[REGISTER_SPACE]) {
        hardware_acpi.SPACE_FUNCTIONAL_FIXED => if (register[REGISTER_CLASS] == CLASS_BEYOND_HALT) {
            if (depth > 1 and address == 0) return null;
            state.entry = platform.IDLE_MWAIT;
        } else {
            if (depth > 1) return null;
            state.entry = platform.IDLE_HALT;
            state.address = 0;
        },
        hardware_acpi.SPACE_SYSTEM_IO => {
            if (address == 0) return null;
            state.entry = platform.IDLE_PORT;
        },
        else => return null,
    }
    return state;
}

/// The integer `element` is; null for anything else.
fn integerOf(element: ?*Object) ?u64 {
    const held = element orelse return null;
    return switch (held.value) {
        .integer => |value| value,
        else => null,
    };
}

/// The bytes of the buffer `element` is; null for anything else.
fn bytesOf(element: ?*Object) ?[]const u8 {
    const held = element orelse return null;
    return switch (held.value) {
        .buffer => |buffer| buffer.slice(),
        else => null,
    };
}
