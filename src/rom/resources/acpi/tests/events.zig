// SPDX-License-Identifier: MPL-2.0
//! The machine's events: the blocks out of the fixed description, the
//! methods under `\_GPE` given to their events, the wake events a `_PRW`
//! names left off - an absent device's too, the button's and the lid's
//! not -, the server's work and the task's - an edge event
//! cleared by the server, a level one after its method -, the fixed
//! events the resource answers beside the power button it leaves alone,
//! the clock's alarm turned on as a wake and off once it came, what a
//! method's Notify tells the requests for it, and GetAcpiEvents.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const _start = @import("../start/_start.zig");
const _events = @import("../events/_events.zig");
const notice = @import("../interpreter/notice.zig");
const AddAcpiNotify = @import("../notify/addacpinotify.zig").AddAcpiNotify;
const NextAcpiNotify = @import("../notify/nextacpinotify.zig").NextAcpiNotify;
const RemAcpiNotify = @import("../notify/remacpinotify.zig").RemAcpiNotify;
const GetAcpiEvents = @import("../events/getacpievents.zig").GetAcpiEvents;
const SetAcpiWake = @import("../sleep/setacpiwake.zig").SetAcpiWake;
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const name = aml.name;
const byte = aml.byte;
const dword = aml.dword;
const package = aml.package;
const nameOf = aml.nameOf;
const method = aml.method;
const ZERO = aml.ZERO;
const ONE = aml.ONE;

const IO = hardware_acpi.SPACE_SYSTEM_IO;

/// The fixed event block (its status half, then its enable half), and a
/// general block of two registers of each.
const EVENTS = 0x400;
const GENERAL = 0x420;

/// The fixed description's fields the events read.
const FADT_LENGTH = 116;
const FADT_PM1A_EVENT = 56;
const FADT_GPE0 = 80;
const FADT_PM1_EVENT_LENGTH = 88;
const FADT_GPE0_LENGTH = 92;
const FADT_FLAGS = 112;

fn putLong(bytes: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[at..][0..4], value, .little);
}

/// A fixed description with an event block of four bytes and a general
/// block of four - two status registers and two enable registers -, and
/// `flags`: the sleep button fixed hardware where they leave it so, the
/// clock's alarm in the block where they do not say otherwise.
fn fixedDescription(into: *[FADT_LENGTH]u8, flags: u32) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACP");
    putLong(into, 4, FADT_LENGTH);
    into[8] = 2;
    putLong(into, FADT_PM1A_EVENT, EVENTS);
    into[FADT_PM1_EVENT_LENGTH] = 4;
    putLong(into, FADT_GPE0, GENERAL);
    into[FADT_GPE0_LENGTH] = 4;
    putLong(into, FADT_FLAGS, flags);
}

/// A control structure, its shared lock free.
fn controlStructure(into: *[64]u8) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACS");
    putLong(into, 4, 64);
}

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

fn scope(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.SCOPE, name(path) ++ body);
}

/// `\name = \name + 1`.
fn count(comptime path: []const u8) []const u8 {
    return code(.{ aml.INCREMENT, name(path) });
}

const machine_events = aml.table("DSDT", 2, code(.{
    nameOf("CNT1", ZERO),
    nameOf("CNT2", ZERO),
    nameOf("CNT9", ZERO),
    scope("\\_GPE", code(.{
        // Level: tells DEV1 and counts; the button's own wake event, and
        // on all the same.
        method("_L01", 0, code(.{ aml.NOTIFY, name("\\_SB.DEV1"), byte(0x80), count("\\CNT1") })),
        // Edge: counts; the lid's wake event, on all the same.
        method("_E02", 0, count("\\CNT2")),
        // DEV3's wake event: left off.
        method("_L03", 0, count("\\CNT9")),
        // The second register's first event, edge.
        method("_E08", 0, count("\\CNT9")),
        // DEV4's wake event, though DEV4 is not there: left off.
        method("_E09", 0, count("\\CNT9")),
        // Beyond the blocks: not an event of this machine.
        method("_E1A", 0, count("\\CNT9")),
        // Not a number: no event's.
        method("_LXY", 0, count("\\CNT9")),
    })),
    scope("\\_SB", code(.{
        // The power button, waking the machine by event 1.
        device("DEV1", code(.{ nameOf("_HID", aml.text("PNP0C0C")), nameOf("_PRW", package(2, byte(1) ++ byte(4))) })),
        // A block device's event: not the fixed description's.
        device("DEV2", nameOf("_PRW", package(2, package(2, code(.{ name("\\_SB.DEV1"), ZERO })) ++ byte(3)))),
        device("DEV3", nameOf("_PRW", package(2, byte(3) ++ byte(4)))),
        // Not there, and its event a wake event all the same.
        device("DEV4", code(.{ method("_STA", 0, code(.{ aml.RETURN, ZERO })), nameOf("_PRW", package(2, byte(9) ++ byte(3))) })),
        // The lid, known by its compatible identity (EisaId ("PNP0C0D")),
        // waking the machine by event 2.
        device("DEV5", code(.{ nameOf("_HID", aml.text("TST0001")), nameOf("_CID", dword(0x0D0CD041)), nameOf("_PRW", package(2, byte(2) ++ byte(3))) })),
    })),
}));

/// A test machine with the events' tables, the event block's and the
/// general block's status halves made to clear on a written 1, the
/// power button turned on as power.resource leaves it and the timer's
/// overflow as the firmware left it, and the machine started.
const Started = struct {
    test_machine: TestMachine = .{},
    fadt: [FADT_LENGTH]u8 align(8) = undefined,
    facs: [64]u8 align(8) = undefined,
    tables: [2][]const u8 = undefined,
    /// The fixed description's flags: the clock's alarm not in the block.
    flags: u32 = hardware_acpi.FLAG_FIX_RTC,

    fn start(started: *Started) !*AcpiBase {
        fixedDescription(&started.fadt, started.flags);
        controlStructure(&started.facs);
        started.tables = .{ started.fadt[0..], started.facs[0..] };
        const test_machine = &started.test_machine;
        test_machine.tables = &started.tables;
        test_machine.clears(IO, EVENTS, 2);
        test_machine.clears(IO, GENERAL, 2);
        // The enable half: the power button (bit 8) and the timer (bit 0).
        try test_machine.poke(IO, EVENTS + 2, 0x01);
        try test_machine.poke(IO, EVENTS + 3, 0x01);
        // Events raised before the start: cleared by it, and not run.
        try test_machine.poke(IO, GENERAL, 0xFF);
        try test_machine.poke(IO, GENERAL + 2, 0xFF);
        const ab = try run.loaded(test_machine, machine_events);
        ab.events.line = 9;
        _start.facts(ab);
        try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
        return ab;
    }
};

test "the events found, the wake ones and those without a method left off, the server put on the line" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;

    try testing.expectEqual(@as(?u32, 9), test_machine.events_line);
    try testing.expectEqual(@as(u32, 16), ab.events.count);
    // On: 1, 2 and 8; 3 wakes DEV3 and 9 DEV4, 0 has no method; the
    // button's 1 and the lid's 2 are events of the running machine.
    try testing.expectEqual(@as(u8, 0b0000_0110), test_machine.peek(IO, GENERAL + 2));
    try testing.expectEqual(@as(u8, 0b0000_0001), test_machine.peek(IO, GENERAL + 3));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 1));
    const table = ab.events.table.?;
    try testing.expect(table[3].flags & acpi.ACPI_EVENTF_WAKE != 0);
    try testing.expect(table[3].flags & acpi.ACPI_EVENTF_LEVEL != 0);
    try testing.expect(table[2].flags & acpi.ACPI_EVENTF_LEVEL == 0);
    try testing.expect(table[8].flags & acpi.ACPI_EVENTF_ENABLED != 0);
    try testing.expect(table[9].flags & acpi.ACPI_EVENTF_WAKE != 0);
    try testing.expect(table[9].flags & acpi.ACPI_EVENTF_ENABLED == 0);
    try testing.expectEqual(acpi.ACPI_EVENTF_LEVEL | acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_ENABLED, table[1].flags);
    try testing.expectEqual(acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_ENABLED, table[2].flags);
    // The fixed events: the lock given back (the control structure has
    // the lock) and the sleep button on, the timer off, the power
    // button's bit as it was.
    try testing.expectEqual(_events.GLOBAL_LOCK | _events.SLEEP_BUTTON, ab.events.fixed_served);
    try testing.expectEqual(@as(u8, 0x20), test_machine.peek(IO, EVENTS + 2));
    try testing.expectEqual(@as(u8, 0x03), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(@as(i32, 0), test_machine.holding);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
    try testing.expect(test_machine.said("started:"));

    // The start's own word that it is done, about the root.
    var place: u32 = 0;
    const done = notice.next(ab, &place, null) orelse return error.NoNotice;
    try testing.expectEqual(acpi.ACPI_NOTIFY_STARTED, done.value);
    try testing.expectEqual(ab.root.?, done.node);
    try testing.expect(notice.next(ab, &place, null) == null);
}

test "a level event cleared after its method, an edge one by the server, each turned on again; its Notify told to the request for its node" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;

    var listener: exec.Task = .{};
    const button = run.nodeAt(ab, "\\_SB.DEV1").?;
    const for_button = AddAcpiNotify(ab, @ptrCast(button), &listener, 0x100) orelse return error.NoMemory;
    defer RemAcpiNotify(ab, for_button);
    const for_other = AddAcpiNotify(ab, @ptrCast(run.nodeAt(ab, "\\_SB.DEV3").?), &listener, 0x200) orelse return error.NoMemory;
    defer RemAcpiNotify(ab, for_other);

    // The level one: masked by the server, still raised until its method
    // has run.
    try test_machine.poke(IO, GENERAL, 0x02);
    try testing.expect(_events.serve(ab));
    try testing.expectEqual(@as(u32, 1), test_machine.woken);
    try testing.expectEqual(@as(u8, 0b0000_0100), test_machine.peek(IO, GENERAL + 2));
    try testing.expectEqual(@as(u8, 0x02), test_machine.peek(IO, GENERAL));
    _events.dispatch(ab);
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\CNT1"));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL));
    try testing.expectEqual(@as(u8, 0b0000_0110), test_machine.peek(IO, GENERAL + 2));
    try testing.expectEqual(@as(u32, 1), ab.events.table.?[1].raised);

    // Its Notify: the request for DEV1 signalled, the other not.
    try testing.expectEqual(@as(u32, 1), test_machine.signalled);
    try testing.expectEqual(@as(u32, 0x100), test_machine.last_signal.?.signals);
    var told: acpi.AcpiNotice = .{};
    try testing.expect(NextAcpiNotify(ab, for_button, &told));
    try testing.expectEqual(@as(?*acpi.AcpiNode, @ptrCast(button)), told.node);
    try testing.expectEqual(@as(u32, 0x80), told.value);
    try testing.expect(!NextAcpiNotify(ab, for_button, &told));
    try testing.expect(!NextAcpiNotify(ab, for_other, &told));

    // The edge one, in the second register: cleared by the server at once.
    try test_machine.poke(IO, GENERAL + 1, 0x01);
    try testing.expect(_events.serve(ab));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 1));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 3));
    _events.dispatch(ab);
    try testing.expectEqual(@as(u8, 0x01), test_machine.peek(IO, GENERAL + 3));
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\CNT9"));

    // A wake event raised is not the server's while the machine runs.
    try test_machine.poke(IO, GENERAL, 0x08);
    try testing.expect(!_events.serve(ab));
    try testing.expectEqual(@as(u32, 2), test_machine.woken);
    try testing.expectEqual(@as(i32, 0), test_machine.holding);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "the fixed events: the lock given back and the sleep button taken, the power button left to power.resource" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;

    // The lock given back and the power button pressed at once.
    try test_machine.poke(IO, EVENTS, 0x20);
    try test_machine.poke(IO, EVENTS + 1, 0x01);
    try testing.expect(_events.serve(ab));
    try testing.expectEqual(@as(u32, 1), test_machine.given);
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS));
    try testing.expectEqual(@as(u8, 0x01), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u32, 0), test_machine.woken);

    // The power button alone is not this server's.
    try testing.expect(!_events.serve(ab));

    // The sleep button: cleared, and said by the task.
    try test_machine.poke(IO, EVENTS + 1, 0x03);
    try testing.expect(_events.serve(ab));
    try testing.expectEqual(@as(u8, 0x01), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u32, 1), test_machine.woken);
    _events.dispatch(ab);
    try testing.expect(test_machine.said("sleep button"));

    // GetAcpiEvents: the two fixed ones, then 1, 2, 3, 8 and 9.
    var events: [8]acpi.AcpiEvent = undefined;
    try testing.expectEqual(@as(u32, 7), GetAcpiEvents(ab, &events, events.len));
    try testing.expectEqual(acpi.ACPI_EVENT_FIXED, events[0].kind);
    try testing.expectEqual(acpi.ACPI_FIXED_GLOBAL_LOCK, events[0].number);
    try testing.expectEqual(@as(u32, 1), events[0].raised);
    try testing.expectEqual(acpi.ACPI_FIXED_SLEEP_BUTTON, events[1].number);
    try testing.expectEqual(acpi.ACPI_EVENT_GENERAL, events[2].kind);
    try testing.expectEqual(@as(u16, 1), events[2].number);
    try testing.expectEqual(acpi.ACPI_EVENTF_LEVEL | acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_ENABLED, events[2].flags);
    try testing.expectEqual(acpi.ACPI_EVENTF_LEVEL | acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_WAKE, events[4].flags);
    try testing.expectEqual(@as(u16, 8), events[5].number);
    try testing.expectEqual(@as(u16, 9), events[6].number);
    try testing.expectEqual(acpi.ACPI_EVENTF_METHOD | acpi.ACPI_EVENTF_WAKE, events[6].flags);
    try testing.expectEqual(@as(u32, 7), GetAcpiEvents(ab, null, 0));
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "the clock's alarm: on as a wake with what came before cleared, off once it comes, and nothing that names no wake" {
    var started: Started = .{ .flags = 0 };
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    ab.started = true;
    // Left off by the start (bit 10): the power button and the sleep
    // button on (bits 8 and 9).
    try testing.expectEqual(@as(u8, 0x03), test_machine.peek(IO, EVENTS + 3));

    // An alarm that came before: cleared as the wake is turned on.
    try test_machine.poke(IO, EVENTS + 1, 0x04);
    try testing.expectEqual(acpi.ACPIERR_OK, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u8, 0x07), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(@as(i32, 0), test_machine.holding);
    var events: [8]acpi.AcpiEvent = undefined;
    _ = GetAcpiEvents(ab, &events, events.len);
    try testing.expectEqual(acpi.ACPI_EVENT_FIXED, events[2].kind);
    try testing.expectEqual(acpi.ACPI_FIXED_RTC, events[2].number);
    try testing.expectEqual(acpi.ACPI_EVENTF_ENABLED, events[2].flags);

    // It comes while the machine runs: cleared, said, and off - the wake
    // it was for is past.
    try test_machine.poke(IO, EVENTS + 1, 0x04);
    try testing.expect(_events.serve(ab));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 1));
    try testing.expectEqual(@as(u8, 0x03), test_machine.peek(IO, EVENTS + 3));
    _events.dispatch(ab);
    try testing.expect(test_machine.said("the clock's alarm was raised"));
    _ = GetAcpiEvents(ab, &events, events.len);
    try testing.expectEqual(@as(u32, 1), events[2].raised);
    try testing.expectEqual(@as(u8, 0), events[2].flags);

    // On again; a bit that names nothing changes nothing; off for none.
    try testing.expectEqual(acpi.ACPIERR_OK, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM));
    try testing.expectEqual(acpi.ACPIERR_NO_WAKE, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM | 1 << 7));
    try testing.expectEqual(@as(u8, 0x07), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(acpi.ACPIERR_OK, SetAcpiWake(ab, 0));
    try testing.expectEqual(@as(u8, 0x03), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(@as(i32, 0), test_machine.holding);
}

test "the clock's alarm is no wake before the start, nor where the fixed block does not report it" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    try testing.expectEqual(acpi.ACPIERR_NOT_STARTED, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM));
    ab.started = true;
    try testing.expectEqual(acpi.ACPIERR_NO_WAKE, SetAcpiWake(ab, acpi.ACPI_WAKEF_ALARM));
    try testing.expectEqual(@as(u8, 0x03), test_machine.peek(IO, EVENTS + 3));
}

test "a machine whose events' task does not start has every event left off" {
    var started: Started = .{};
    started.test_machine.events_fail = true;
    defer started.test_machine.deinit();
    const ab = try started.start();
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 2));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 3));
    try testing.expectEqual(@as(u8, 0x01), test_machine.peek(IO, EVENTS + 3));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, EVENTS + 2));
    try testing.expect(!ab.events.serving);
}
