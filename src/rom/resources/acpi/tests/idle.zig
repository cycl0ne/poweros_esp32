// SPDX-License-Identifier: MPL-2.0
//! The cores' idle states, the start's last step: each processor's
//! `_CST` read by its rules, and its states handed to the core whose
//! controller the interrupt table names for the processor - a processor
//! declared as a device by its `_UID`, a Processor term by its number,
//! the wide kind of entry for a device only.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const platform = sdk.resources.platform;
const hardware_acpi = sdk.hardware.acpi;
const namespace = @import("../namespace/_namespace.zig");
const _start = @import("../start/_start.zig");
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const name = aml.name;
const text = aml.text;
const byte = aml.byte;
const word = aml.word;
const package = aml.package;
const nameOf = aml.nameOf;
const ZERO = aml.ZERO;
const ONE = aml.ONE;

const FIXED = hardware_acpi.SPACE_FUNCTIONAL_FIXED;
const PORTS = hardware_acpi.SPACE_SYSTEM_IO;
const MEMORY = hardware_acpi.SPACE_SYSTEM_MEMORY;

/// `ResourceTemplate () { Register (space, width, class, address) }`.
fn register(comptime space: u8, comptime width: u8, comptime class: u8, comptime address: u64) []const u8 {
    var where: [8]u8 = undefined;
    for (0..8) |index| where[index] = @truncate(address >> (index * 8));
    const bytes = [_]u8{ 0x82, 0x0C, 0x00, space, width, class, 0 } ++ where ++ [_]u8{ 0x79, 0x00 };
    return aml.buffer(byte(17), &bytes);
}

/// One of a `_CST`'s states: its register, depth, latency and power.
fn state(comptime entry: []const u8, comptime depth: u8, comptime latency: anytype) []const u8 {
    return package(4, code(.{ entry, byte(depth), latency, ZERO }));
}

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

/// `Processor (path, id, 0, 0) { body }`.
fn processor(comptime path: []const u8, comptime id: u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.PROCESSOR, name(path) ++ [_]u8{ id, 0, 0, 0, 0, 0 } ++ body);
}

const identity = nameOf("_HID", text("ACPI0007"));

const processors = aml.table("DSDT", 2, code(.{
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        // Three states, the box's: C1 by the core's wait, two ports.
        device("C000", code(.{
            identity,
            nameOf("_UID", ZERO),
            nameOf("_CST", package(4, code(.{
                byte(3),
                state(register(FIXED, 2, 2, 0), 1, ONE),
                state(register(PORTS, 8, 0, 0x414), 2, byte(18)),
                state(register(PORTS, 8, 0, 0x415), 3, word(350)),
            }))),
        })),
        // Not there: passed over.
        device("C001", code(.{
            identity,
            nameOf("_UID", ONE),
            aml.method("_STA", 0, code(.{ aml.RETURN, ZERO })),
            nameOf("_CST", package(2, code(.{ byte(1), state(register(FIXED, 2, 2, 0), 1, ONE) }))),
        })),
        // By the wide entry, its method's answer: a halt of another
        // class kept, the rest passed over - a deeper wait with no hint,
        // a state in memory, a package of three.
        device("C002", code(.{
            identity,
            nameOf("_UID", byte(5)),
            aml.method("_CST", 0, code(.{ aml.RETURN, package(5, code(.{
                byte(4),
                state(register(FIXED, 1, 1, 0x10), 1, ONE),
                state(register(FIXED, 2, 2, 0), 2, byte(20)),
                state(register(MEMORY, 8, 0, 0x1000), 2, byte(20)),
                package(3, code(.{ register(PORTS, 8, 0, 0x414), byte(2), byte(18) })),
            })) })),
        })),
        // A count that is not the package's: nothing read.
        processor("CPU3", 3, nameOf("_CST", package(2, code(.{ byte(3), state(register(PORTS, 8, 0, 0x414), 2, byte(18)) })))),
        // A Processor term that only the wide entry names: no core.
        processor("CPU5", 5, nameOf("_CST", package(2, code(.{ byte(1), state(register(FIXED, 2, 2, 0), 1, ONE) })))),
        // Not a processor.
        device("DEV0", code(.{ nameOf("_HID", text("PNP0C0C")), nameOf("_UID", ZERO) })),
    })),
}));

/// An interrupt table: processor 0's controller 0, processor 1's 2,
/// processor 3's 6, and the wide entry for processor 5 the controller
/// 0x105.
const interrupts = madt: {
    var bytes: [44 + 3 * 8 + 16]u8 = @splat(0);
    @memcpy(bytes[0..4], "APIC");
    bytes[4] = bytes.len;
    const locals = [_][2]u8{ .{ 0, 0 }, .{ 1, 2 }, .{ 3, 6 } };
    for (locals, 0..) |local, index| {
        const at = 44 + index * 8;
        bytes[at..][0..8].* = .{ 0, 8, local[0], local[1], 1, 0, 0, 0 };
    }
    const wide = 44 + 3 * 8;
    bytes[wide..][0..16].* = .{ 9, 16, 0, 0, 0x05, 0x01, 0, 0, 1, 0, 0, 0, 5, 0, 0, 0 };
    break :madt bytes;
};

test "each processor's _CST handed to the core the interrupt table names for it" {
    var test_machine: TestMachine = .{ .tables = &.{&interrupts} };
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, processors);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    try testing.expectEqual(@as(u32, 2), test_machine.handed_count);
    const first = test_machine.handed[0];
    try testing.expectEqual(@as(u32, 0), first.controller);
    try testing.expectEqual(@as(u32, 3), first.count);
    try testing.expectEqual(platform.IDLE_MWAIT, first.states[0].entry);
    try testing.expectEqual(@as(u64, 0), first.states[0].address);
    try testing.expectEqual(@as(u32, 1), first.states[0].depth);
    try testing.expectEqual(@as(u32, 1), first.states[0].latency_us);
    try testing.expectEqual(platform.IDLE_PORT, first.states[1].entry);
    try testing.expectEqual(@as(u64, 0x414), first.states[1].address);
    try testing.expectEqual(@as(u32, 2), first.states[1].depth);
    try testing.expectEqual(@as(u32, 18), first.states[1].latency_us);
    try testing.expectEqual(platform.IDLE_PORT, first.states[2].entry);
    try testing.expectEqual(@as(u64, 0x415), first.states[2].address);
    try testing.expectEqual(@as(u32, 3), first.states[2].depth);
    try testing.expectEqual(@as(u32, 350), first.states[2].latency_us);

    const second = test_machine.handed[1];
    try testing.expectEqual(@as(u32, 0x105), second.controller);
    try testing.expectEqual(@as(u32, 1), second.count);
    try testing.expectEqual(platform.IDLE_HALT, second.states[0].entry);
    try testing.expectEqual(@as(u64, 0), second.states[0].address);
    try testing.expectEqual(@as(u32, 1), second.states[0].depth);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "the interrupt table's controller for a processor, by its kind of declaration" {
    const table = @intFromPtr(&interrupts);
    try testing.expectEqual(@as(?u32, 0), hardware_acpi.madtController(table, 0, false));
    try testing.expectEqual(@as(?u32, 2), hardware_acpi.madtController(table, 1, true));
    try testing.expectEqual(@as(?u32, 6), hardware_acpi.madtController(table, 3, false));
    try testing.expectEqual(@as(?u32, 0x105), hardware_acpi.madtController(table, 5, true));
    try testing.expectEqual(@as(?u32, null), hardware_acpi.madtController(table, 5, false));
    try testing.expectEqual(@as(?u32, null), hardware_acpi.madtController(table, 2, true));
}
