// SPDX-License-Identifier: MPL-2.0
//! The cores' speed, beside their idle states in the start's last step:
//! each processor's `_CPC` read by its rules, and the two frequencies it
//! gives its core's levels handed to the core whose controller the
//! interrupt table names for the processor.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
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
const MEMORY = hardware_acpi.SPACE_SYSTEM_MEMORY;

const CAP1: u64 = 0xC001_02B0;
const ENABLE: u64 = 0xC001_02B1;
const REQ: u64 = 0xC001_02B3;
const STATUS: u64 = 0xC001_02B4;

/// `ResourceTemplate () { Register (space, width, offset, address, access) }`.
fn descriptor(comptime space: u8, comptime width: u8, comptime offset: u8, comptime access: u8, comptime address: u64) []const u8 {
    var where: [8]u8 = undefined;
    for (0..8) |index| where[index] = @truncate(address >> (index * 8));
    const bytes = [_]u8{ 0x82, 0x0C, 0x00, space, width, offset, access } ++ where ++ [_]u8{ 0x79, 0x00 };
    return aml.buffer(byte(17), &bytes);
}

/// A model register's bits, as the box's `_CPC` names them.
fn msr(comptime width: u8, comptime offset: u8, comptime address: u64) []const u8 {
    return descriptor(FIXED, width, offset, 4, address);
}

/// A register that is none.
const absent = descriptor(MEMORY, 0, 0, 0, 0);

/// The box's `_CPC` after its count and revision: every register a model
/// register, the autonomous selection 1, 400 MHz at the least and 3801 at
/// the nominal level.
const box_entries = [_][]const u8{
    msr(8, 24, CAP1), msr(8, 16, CAP1),  msr(8, 8, CAP1),   msr(8, 0, CAP1),
    absent,           msr(8, 16, REQ),   msr(8, 8, REQ),    msr(8, 0, REQ),
    absent,           absent,            absent,            msr(64, 0, 0xE7),
    msr(64, 0, 0xE8), msr(2, 0, STATUS), msr(1, 0, ENABLE), &[_]u8{ONE},
    absent,           msr(8, 24, REQ),   absent,            word(400),
    word(3801),
};

/// `Package () { count, revision, entries }`.
fn cpc(comptime count: u8, comptime revision: u8, comptime entries: []const []const u8) []const u8 {
    @setEvalBranchQuota(100_000);
    var body: []const u8 = byte(count) ++ byte(revision);
    for (entries) |entry| body = body ++ entry;
    return package(@intCast(entries.len + 2), body);
}

/// The box's entries with entry `index` replaced by `entry`.
fn boxWith(comptime index: usize, comptime entry: []const u8) [box_entries.len][]const u8 {
    var entries = box_entries;
    entries[index] = entry;
    return entries;
}

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

/// `Processor (path, id, 0, 0) { body }`.
fn processor(comptime path: []const u8, comptime id: u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.PROCESSOR, name(path) ++ [_]u8{ id, 0, 0, 0, 0, 0 } ++ body);
}

const identity = nameOf("_HID", text("ACPI0007"));

const revision_4 = box_entries[0..19] ++ [_][]const u8{ word(800), word(2000), &[_]u8{ZERO}, &[_]u8{ZERO} };

const processors = aml.table("DSDT", 2, code(.{
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        // The box's: handed over.
        device("C000", code(.{ identity, nameOf("_UID", ZERO), nameOf("_CPC", cpc(23, 3, &box_entries)) })),
        // Revision 2: read, but no frequencies in it.
        device("C001", code(.{ identity, nameOf("_UID", ONE), nameOf("_CPC", cpc(21, 2, box_entries[0..19])) })),
        // A desired level that is an integer other than 0, and a
        // preference's register of four bits: nothing read.
        device("C002", code(.{ identity, nameOf("_UID", byte(2)), nameOf("_CPC", cpc(23, 3, &boxWith(5, byte(5)))) })),
        device("C003", code(.{ identity, nameOf("_UID", byte(3)), nameOf("_CPC", cpc(23, 3, &boxWith(17, msr(4, 24, REQ)))) })),
        // Not there: passed over.
        device("C004", code(.{
            identity,
            nameOf("_UID", byte(4)),
            aml.method("_STA", 0, code(.{ aml.RETURN, ZERO })),
            nameOf("_CPC", cpc(23, 3, &box_entries)),
        })),
        // A Processor term the interrupt table names no core for.
        processor("CPU5", 5, nameOf("_CPC", cpc(23, 3, &box_entries))),
        // Revision 4 from a method: handed over.
        device("C006", code(.{ identity, nameOf("_UID", byte(6)), aml.method("_CPC", 0, code(.{ aml.RETURN, cpc(25, 4, revision_4) })) })),
        // Revision 3 with revision 4's count: nothing read.
        device("C007", code(.{ identity, nameOf("_UID", byte(7)), nameOf("_CPC", cpc(25, 3, revision_4)) })),
    })),
}));

/// An interrupt table: processors 0 to 4, 6 and 7 at controllers twice
/// their number.
const interrupts = madt: {
    const numbers = [_]u8{ 0, 1, 2, 3, 4, 6, 7 };
    var bytes: [44 + numbers.len * 8]u8 = @splat(0);
    @memcpy(bytes[0..4], "APIC");
    bytes[4] = bytes.len;
    for (numbers, 0..) |number, index| {
        const at = 44 + index * 8;
        bytes[at..][0..8].* = .{ 0, 8, number, number * 2, 1, 0, 0, 0 };
    }
    break :madt bytes;
};

test "each processor's _CPC read by its rules and its frequencies handed to its core" {
    var test_machine: TestMachine = .{ .tables = &.{&interrupts} };
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, processors);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    try testing.expectEqual(@as(u32, 2), test_machine.scaled_count);
    try testing.expectEqual(@as(u32, 0), test_machine.scaled[0].controller);
    try testing.expectEqual(@as(u32, 400), test_machine.scaled[0].lowest_mhz);
    try testing.expectEqual(@as(u32, 3801), test_machine.scaled[0].nominal_mhz);
    try testing.expectEqual(@as(u32, 12), test_machine.scaled[1].controller);
    try testing.expectEqual(@as(u32, 800), test_machine.scaled[1].lowest_mhz);
    try testing.expectEqual(@as(u32, 2000), test_machine.scaled[1].nominal_mhz);
    try testing.expectEqual(@as(u32, 0), test_machine.handed_count);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}
