// SPDX-License-Identifier: MPL-2.0
//! Entering the off state: the firmware told by `\_TTS`, `\_PTS` and
//! `\_SI._SST`, every event off and every status cleared, `\_S5`'s two
//! values written into the two control blocks - the type, then with the
//! bit that enters the state, and again after the machine's ten seconds -
//! and on a machine that went on running the events back on; the clock's
//! alarm, turned on, kept on through it; the states and machines it is
//! refused for.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const _start = @import("../start/_start.zig");
const EnterAcpiState = @import("../sleep/enteracpistate.zig").EnterAcpiState;
const SetAcpiWake = @import("../sleep/setacpiwake.zig").SetAcpiWake;
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const name = aml.name;
const byte = aml.byte;
const word = aml.word;
const package = aml.package;
const nameOf = aml.nameOf;
const method = aml.method;
const ZERO = aml.ZERO;

const IO = hardware_acpi.SPACE_SYSTEM_IO;

/// The fixed event block, the two control blocks, and a general block of
/// one status register and one enable register.
const EVENTS = 0x400;
const CONTROL_A = 0x404;
const CONTROL_B = 0x408;
const GENERAL = 0x420;

/// The fixed description's fields the start and the sleep read.
const FADT_LENGTH = 116;
const FADT_PM1A_EVENT = 56;
const FADT_PM1A_CONTROL = 64;
const FADT_PM1B_CONTROL = 68;
const FADT_GPE0 = 80;
const FADT_PM1_EVENT_LENGTH = 88;
const FADT_PM1_CONTROL_LENGTH = 89;
const FADT_GPE0_LENGTH = 92;
const FADT_FLAGS = 112;

/// The control block's bit that says the machine is in ACPI mode.
const SCI_EN = 0x01;

fn putLong(bytes: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[at..][0..4], value, .little);
}

/// A fixed description with an event block of four bytes, two control
/// blocks of two, a general block of two bytes, and `flags`.
fn fixedDescription(into: *[FADT_LENGTH]u8, flags: u32) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACP");
    putLong(into, 4, FADT_LENGTH);
    into[8] = 2;
    putLong(into, FADT_PM1A_EVENT, EVENTS);
    into[FADT_PM1_EVENT_LENGTH] = 4;
    putLong(into, FADT_PM1A_CONTROL, CONTROL_A);
    putLong(into, FADT_PM1B_CONTROL, CONTROL_B);
    into[FADT_PM1_CONTROL_LENGTH] = 2;
    putLong(into, FADT_GPE0, GENERAL);
    into[FADT_GPE0_LENGTH] = 2;
    putLong(into, FADT_FLAGS, flags);
}

fn scope(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.SCOPE, name(path) ++ body);
}

/// `\name = Arg0`.
fn keep(comptime path: []const u8) []const u8 {
    return code(.{ aml.STORE, aml.ARG0, name(path) });
}

/// `\_S5` of two values, one for each block; the three methods keep what
/// they are given; an event with a method, which the start turns on.
const machine_off = aml.table("DSDT", 2, code(.{
    nameOf("TTSA", byte(0xFF)),
    nameOf("PTSA", byte(0xFF)),
    nameOf("SSTA", byte(0xFF)),
    nameOf("GPEC", ZERO),
    nameOf("_S5_", package(4, byte(5) ++ byte(3) ++ code(.{ ZERO, ZERO }))),
    method("_TTS", 1, keep("\\TTSA")),
    method("_PTS", 1, keep("\\PTSA")),
    scope("\\_SI", method("_SST", 1, keep("\\SSTA"))),
    scope("\\_GPE", method("_E02", 0, code(.{ aml.INCREMENT, name("\\GPEC") }))),
}));

/// `\_S5` as one integer of two bytes, and none of the methods.
const machine_one_value = aml.table("DSDT", 2, code(.{
    nameOf("_S5_", package(1, word(0x0605))),
}));

/// `\_S5` with no package.
const machine_no_state = aml.table("DSDT", 2, code(.{
    nameOf("_S5_", byte(5)),
}));

/// A test machine with `dsdt`, the fixed description above, the event
/// and general blocks' status halves clearing on a written 1, the machine
/// in ACPI mode already, and a press of the power button and the wake
/// status left raised: started, as StartAcpi starts it.
const Started = struct {
    test_machine: TestMachine = .{},
    fadt: [FADT_LENGTH]u8 align(8) = undefined,
    tables: [1][]const u8 = undefined,
    /// The fixed description's flags: neither the sleep button nor the
    /// clock's alarm in the block.
    flags: u32 = hardware_acpi.FLAG_FIX_RTC | hardware_acpi.FLAG_SLP_BUTTON,

    fn start(started: *Started, dsdt: []const u8) !*AcpiBase {
        fixedDescription(&started.fadt, started.flags);
        started.tables = .{started.fadt[0..]};
        const test_machine = &started.test_machine;
        test_machine.tables = &started.tables;
        test_machine.clears(IO, EVENTS, 2);
        test_machine.clears(IO, GENERAL, 1);
        try test_machine.poke(IO, CONTROL_A, SCI_EN);
        try test_machine.poke(IO, CONTROL_B, SCI_EN);
        const ab = try run.loaded(test_machine, dsdt);
        ab.events.line = 9;
        _start.facts(ab);
        try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
        ab.started = true;
        // Raised after the start: the power button (bit 8) and the wake
        // status (bit 15).
        try test_machine.poke(IO, EVENTS + 1, 0x81);
        return ab;
    }
};

/// The writes to the control blocks since `from`, in order.
fn controlWrites(test_machine: *const TestMachine, from: u32, into: []u64) []u64 {
    var count: usize = 0;
    for (test_machine.since(from)) |seen| {
        if (!seen.write or seen.space != IO or (seen.address != CONTROL_A and seen.address != CONTROL_B)) continue;
        if (count == into.len) break;
        into[count] = (seen.address << 32) | seen.value;
        count += 1;
    }
    return into[0..count];
}

fn writeOf(address: u64, value: u64) u64 {
    return (address << 32) | value;
}

test "off: the firmware told, the events silenced, each block its own type and then the bit, asked again, and the events back on where it stayed" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start(machine_off);
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    try testing.expectEqual(@as(u8, 0x04), test_machine.peek(IO, GENERAL + 1));

    const from = test_machine.accesses;
    const slept_before = test_machine.slept;
    try testing.expectEqual(acpi.ACPIERR_NOT_ENTERED, EnterAcpiState(ab, acpi.ACPI_STATE_OFF));

    // The firmware told the state, and its indicators off.
    try testing.expectEqual(@as(u64, 5), try run.integerAt(ab, "\\TTSA"));
    try testing.expectEqual(@as(u64, 5), try run.integerAt(ab, "\\PTSA"));
    try testing.expectEqual(@as(u64, 0), try run.integerAt(ab, "\\SSTA"));

    // The type with the mode's bit kept, then with SLP_EN, for each block
    // its own; twice, ten seconds apart, and a second given after.
    var writes: [8]u64 = undefined;
    const seen = controlWrites(test_machine, from, &writes);
    const expected = [_]u64{
        writeOf(CONTROL_A, 0x1401), writeOf(CONTROL_B, 0x0C01),
        writeOf(CONTROL_A, 0x3401), writeOf(CONTROL_B, 0x2C01),
        writeOf(CONTROL_A, 0x1401), writeOf(CONTROL_B, 0x0C01),
        writeOf(CONTROL_A, 0x3401), writeOf(CONTROL_B, 0x2C01),
    };
    try testing.expectEqualSlices(u64, &expected, seen);
    try testing.expectEqual(@as(u64, 11_000_000), test_machine.slept - slept_before);

    // Every status cleared, the wake status and the button's among them;
    // the event with a method on again; the server and the namespace let
    // go of.
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u8, 0x04), test_machine.peek(IO, GENERAL + 1));
    try testing.expectEqual(@as(i32, 0), test_machine.holding);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
    try testing.expect(test_machine.said("still running"));
}

test "off: the clock's alarm, turned on as a wake, kept on through it, what came before cleared" {
    var started: Started = .{ .flags = hardware_acpi.FLAG_SLP_BUTTON };
    defer started.test_machine.deinit();
    const ab = try started.start(machine_off);
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(acpi.ACPIERR_OK, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM));
    try testing.expectEqual(@as(u8, 0x04), test_machine.peek(IO, EVENTS + 3));

    // The alarm raised before the off, beside the button and the wake
    // status: cleared with them, and its enable bit left on - as it is
    // at the control blocks' writes, nothing writing it in between.
    try test_machine.poke(IO, EVENTS + 1, 0x85);
    const from = test_machine.accesses;
    try testing.expectEqual(acpi.ACPIERR_NOT_ENTERED, EnterAcpiState(ab, acpi.ACPI_STATE_OFF));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u8, 0x04), test_machine.peek(IO, EVENTS + 3));
    for (test_machine.since(from)) |seen| {
        try testing.expect(!(seen.write and seen.space == IO and seen.address == EVENTS + 2));
    }
}

test "off: one integer's two bytes as the two types; refused before the start, for another state, and without a package" {
    {
        var started: Started = .{};
        defer started.test_machine.deinit();
        const ab = try started.start(machine_one_value);
        defer namespace.discard(ab);
        const test_machine = &started.test_machine;

        try testing.expectEqual(acpi.ACPIERR_NO_STATE, EnterAcpiState(ab, 3));
        ab.started = false;
        try testing.expectEqual(acpi.ACPIERR_NOT_STARTED, EnterAcpiState(ab, acpi.ACPI_STATE_OFF));
        ab.started = true;

        const from = test_machine.accesses;
        try testing.expectEqual(acpi.ACPIERR_NOT_ENTERED, EnterAcpiState(ab, acpi.ACPI_STATE_OFF));
        var writes: [2]u64 = undefined;
        const seen = controlWrites(test_machine, from, &writes);
        try testing.expectEqualSlices(u64, &.{ writeOf(CONTROL_A, 0x1401), writeOf(CONTROL_B, 0x1801) }, seen);
    }
    {
        var started: Started = .{};
        defer started.test_machine.deinit();
        const ab = try started.start(machine_no_state);
        defer namespace.discard(ab);
        const test_machine = &started.test_machine;

        const from = test_machine.accesses;
        try testing.expectEqual(acpi.ACPIERR_NO_STATE, EnterAcpiState(ab, acpi.ACPI_STATE_OFF));
        var writes: [2]u64 = undefined;
        try testing.expectEqual(@as(usize, 0), controlWrites(test_machine, from, &writes).len);
        try testing.expectEqual(@as(u8, 0x81), test_machine.peek(IO, EVENTS + 1));
        try testing.expectEqual(@as(i32, 0), test_machine.held);
    }
}
