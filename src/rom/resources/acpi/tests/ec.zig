// SPDX-License-Identifier: MPL-2.0
//! The embedded controller, against the test machine's fake one: a byte
//! of its space read and written, a transaction each, a slow controller
//! waited for and a dead one given up on; the controller the start finds
//! by its id - its ports out of its `_CRS`, its event, its space
//! connected and its `_REG` run - and its space's fields reached through
//! it; its event, which asks what it has to tell and runs each answer's
//! method in place of the event's own; `_GLK`; and the ECDT's controller,
//! reached before the tables' first method.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const interpreter = @import("../interpreter/_interpreter.zig");
const region = @import("../region/_region.zig");
const _start = @import("../start/_start.zig");
const _events = @import("../events/_events.zig");
const _ec = @import("../ec/_ec.zig");
const AddAcpiNotify = @import("../notify/addacpinotify.zig").AddAcpiNotify;
const NextAcpiNotify = @import("../notify/nextacpinotify.zig").NextAcpiNotify;
const RemAcpiNotify = @import("../notify/remacpinotify.zig").RemAcpiNotify;
const testmachine = @import("machine.zig");
const TestMachine = testmachine.TestMachine;
const FakeController = testmachine.FakeController;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const name = aml.name;
const byte = aml.byte;
const dword = aml.dword;
const nameOf = aml.nameOf;
const method = aml.method;
const unit = aml.unit;
const skip = aml.skip;
const ZERO = aml.ZERO;
const ONE = aml.ONE;
const ONES = aml.ONES;
const STORE = aml.STORE;
const RETURN = aml.RETURN;
const ARG0 = aml.ARG0;
const ARG1 = aml.ARG1;

const IO = hardware_acpi.SPACE_SYSTEM_IO;
const EC = hardware_acpi.SPACE_EMBEDDED_CONTROL;

/// The fixed event block, and a general block of two status registers
/// and two enable registers: events 0 to 15.
const EVENTS = 0x400;
const GENERAL = 0x420;

/// The fixed description's fields the events read.
const FADT_LENGTH = 116;
const FADT_PM1A_EVENT = 56;
const FADT_GPE0 = 80;
const FADT_PM1_EVENT_LENGTH = 88;
const FADT_GPE0_LENGTH = 92;

/// A field's byte access.
const BYTE_ACC = 0x01;

fn putLong(bytes: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[at..][0..4], value, .little);
}

fn fixedDescription(into: *[FADT_LENGTH]u8) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACP");
    putLong(into, 4, FADT_LENGTH);
    into[8] = 2;
    putLong(into, FADT_PM1A_EVENT, EVENTS);
    into[FADT_PM1_EVENT_LENGTH] = 4;
    putLong(into, FADT_GPE0, GENERAL);
    into[FADT_GPE0_LENGTH] = 4;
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

/// The controller's two ports, data first: IO (Decode16, 0x62, 0x62, 0,
/// 1), IO (Decode16, 0x66, 0x66, 0, 1).
const PORTS = [_]u8{
    0x47, 0x01, 0x62, 0x00, 0x62, 0x00, 0x00, 0x01,
    0x47, 0x01, 0x66, 0x00, 0x66, 0x00, 0x00, 0x01,
    0x79, 0x00,
};

/// A machine with a power button and an embedded controller - EisaId
/// ("PNP0C09"), its ports, event 0x0B, a region of its space with a byte
/// and a word at 0x10, a `_REG` that keeps what it is told, `_Q54` that
/// tells the button it was pressed - and a method under `\_GPE` for the
/// controller's event, which the controller's queries take the place of.
/// `root` goes at the table's top, `inside` into the controller.
fn machineWith(comptime root: []const u8, comptime inside: []const u8) []const u8 {
    return aml.table("DSDT", 2, code(.{
        nameOf("QCNT", ZERO),
        nameOf("LCNT", ZERO),
        root,
        scope("\\_GPE", method("_L0B", 0, count("\\LCNT"))),
        scope("\\_SB", code(.{
            device("PWRB", nameOf("_HID", dword(0x0C0CD041))),
            device("EC0", code(.{
                nameOf("_HID", dword(0x090CD041)),
                nameOf("_GPE", byte(0x0B)),
                nameOf("_CRS", aml.buffer(byte(PORTS.len), &PORTS)),
                nameOf("REGA", ONES),
                nameOf("REGB", ONES),
                inside,
                aml.region("ECOR", EC, ZERO, byte(0xFF)),
                aml.field("ECOR", BYTE_ACC, code(.{ skip(0x10 * 8), unit("BYT1", 8), unit("WRD1", 16) })),
                method("_REG", 2, code(.{ STORE, ARG0, name("REGA"), STORE, ARG1, name("REGB") })),
                method("_Q54", 0, code(.{ aml.NOTIFY, name("\\_SB.PWRB"), byte(0x80), count("\\QCNT") })),
                method("RD01", 0, code(.{ RETURN, name("BYT1") })),
                method("WR01", 1, code(.{ STORE, ARG0, name("WRD1") })),
            })),
        })),
    }));
}

const plain = machineWith("", "");

/// The same controller, its `_GLK` asking for the global lock.
const locked = machineWith("", nameOf("_GLK", ONE));

/// The same controller, and a `\_INI` that reads its byte and what its
/// `_REG` was told so far.
const early = machineWith(code(.{
    nameOf("EARL", ZERO),
    nameOf("EREG", ZERO),
    method("_INI", 0, code(.{ STORE, name("\\_SB.EC0.BYT1"), name("\\EARL"), STORE, name("\\_SB.EC0.REGB"), name("\\EREG") })),
}), "");

/// The controller in the ECDT: its command port 0x66, its data port 0x62,
/// event 0x0A, and its device's path.
const ecdt = aml.table("ECDT", 1, &([_]u8{
    1, 8, 0, 1, 0x66, 0, 0, 0, 0, 0, 0, 0,
    1, 8, 0, 1, 0x62, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0x0A,
} ++ "\\_SB.EC0".* ++ [_]u8{0}));

const empty = aml.table("DSDT", 2, nameOf("NONE", ZERO));

/// A test machine with the fixed description above, the event block's
/// and the general block's status halves clearing on a written 1, the
/// fake controller on its ports,
/// and `dsdt` - with `table` beside it where there is one - started.
const Started = struct {
    test_machine: TestMachine = .{},
    controller: FakeController = .{},
    fadt: [FADT_LENGTH]u8 align(8) = undefined,
    tables: [2][]const u8 = undefined,

    fn start(started: *Started, dsdt: []const u8, table: ?[]const u8) !*AcpiBase {
        fixedDescription(&started.fadt);
        started.tables[0] = started.fadt[0..];
        var tables: usize = 1;
        if (table) |more| {
            started.tables[1] = more;
            tables = 2;
        }
        const test_machine = &started.test_machine;
        test_machine.tables = started.tables[0..tables];
        test_machine.controller = &started.controller;
        test_machine.clears(IO, EVENTS, 2);
        test_machine.clears(IO, GENERAL, 2);
        const ab = try run.loaded(test_machine, dsdt);
        ab.events.line = 9;
        _start.facts(ab);
        try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
        return ab;
    }
};

fn request(address: u64, width: u8, write: bool) machine.Access {
    return .{ .space = EC, .address = address, .width = width, .write = write };
}

/// The controller's event raised: the server's work, then the task's.
fn raise(test_machine: *TestMachine, ab: *AcpiBase) !void {
    try test_machine.poke(IO, GENERAL + 1, 0x08);
    try testing.expect(_events.serve(ab));
    _events.dispatch(ab);
}

test "a byte of the controller's space read and written, a transaction each; a slow controller waited for, a dead one given up on" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    var controller: FakeController = .{};
    test_machine.controller = &controller;
    const ab = try run.loaded(&test_machine, empty);
    defer namespace.discard(ab);

    // No controller found: its space is not reached.
    var value: u64 = 0;
    try testing.expect(!_ec.access(ab, &request(0x10, 1, false), &value));
    try testing.expectEqual(@as(u32, 0), controller.command_count);

    ab.controller = .{ .data = 0x62, .command = 0x66, .reachable = true };
    controller.space[0x10] = 0x5A;
    try testing.expect(_ec.access(ab, &request(0x10, 1, false), &value));
    try testing.expectEqual(@as(u64, 0x5A), value);
    value = 0xBEEF;
    try testing.expect(_ec.access(ab, &request(0x20, 2, true), &value));
    try testing.expectEqual(@as(u8, 0xEF), controller.space[0x20]);
    try testing.expectEqual(@as(u8, 0xBE), controller.space[0x21]);
    controller.space[0x22] = 0x11;
    controller.space[0x23] = 0x22;
    try testing.expect(_ec.access(ab, &request(0x20, 4, false), &value));
    try testing.expectEqual(@as(u64, 0x2211BEEF), value);
    try testing.expectEqualSlices(u8, &.{ 0x80, 0x81, 0x81, 0x80, 0x80, 0x80, 0x80 }, controller.commands[0..controller.command_count]);

    // Past its 256 bytes: no transaction.
    try testing.expect(!_ec.access(ab, &request(0xFF, 2, false), &value));
    try testing.expect(!_ec.access(ab, &request(0x100, 1, false), &value));
    try testing.expectEqual(@as(u32, 7), controller.command_count);

    // Slow: five looks at its status before it takes the command, five
    // before it answers, each 10 µs after the last.
    controller.slowness = 5;
    controller.space[0x30] = 0x33;
    const stalled = test_machine.stalled;
    try testing.expect(_ec.access(ab, &request(0x30, 1, false), &value));
    try testing.expectEqual(@as(u64, 0x33), value);
    try testing.expectEqual(stalled + 100, test_machine.stalled);
    try testing.expectEqual(@as(u32, 0), ab.controller.unanswered);

    // Dead: given up on after half a second, and said.
    controller.dead = true;
    const clock = test_machine.clock;
    try testing.expect(!_ec.access(ab, &request(0x30, 1, false), &value));
    try testing.expect(test_machine.clock - clock >= 500 * 10_000);
    try testing.expectEqual(@as(u32, 1), ab.controller.unanswered);
    try testing.expect(test_machine.said("did not answer"));
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "the controller found by its id after \\_SB._OSC: its ports out of its _CRS, its event, its space connected and its _REG run" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start(plain, null);
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    const controller = &started.controller;

    try testing.expectEqual(run.nodeAt(ab, "\\_SB.EC0").?, ab.controller.node.?);
    try testing.expectEqual(@as(u16, 0x62), ab.controller.data);
    try testing.expectEqual(@as(u16, 0x66), ab.controller.command);
    try testing.expectEqual(@as(u32, 0x0B), ab.controller.event);
    try testing.expect(!ab.controller.global_lock);
    try testing.expect(region.isConnected(ab, EC));
    try testing.expectEqual(@as(u64, EC), try run.integerAt(ab, "\\_SB.EC0.REGA"));
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\_SB.EC0.REGB"));

    // Its event: on, raised once as it begins, the controller's - though
    // `\_GPE` has a level method for it.
    try testing.expectEqual(acpi.ACPI_EVENTF_CONTROLLER | acpi.ACPI_EVENTF_ENABLED, ab.events.table.?[0x0B].flags);
    try testing.expectEqual(@as(u8, 0), ab.events.levels.?[1]);
    try testing.expectEqual(@as(u8, 0x08), test_machine.peek(IO, GENERAL + 3));

    // Its space's fields, a transaction a byte.
    controller.space[0x10] = 0x77;
    try run.expectInteger(ab, "\\_SB.EC0.RD01", 0x77);
    const written = try run.evaluate(ab, "\\_SB.EC0.WR01", &.{.{ .integer = 0x1234 }});
    interpreter.release(ab, written);
    try testing.expectEqual(@as(u8, 0x34), controller.space[0x11]);
    try testing.expectEqual(@as(u8, 0x12), controller.space[0x12]);
    try testing.expectEqualSlices(u8, &.{ 0x80, 0x81, 0x81 }, controller.commands[0..controller.command_count]);
    try testing.expectEqual(@as(u32, 0), controller.locked);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "the controller's event: what it has to tell asked for, each answer's method run, for as long as it says there is more" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start(plain, null);
    defer namespace.discard(ab);
    const test_machine = &started.test_machine;
    const controller = &started.controller;

    var listener: exec.Task = .{};
    const button = run.nodeAt(ab, "\\_SB.PWRB").?;
    const asked = AddAcpiNotify(ab, @ptrCast(button), &listener, 0x100) orelse return error.NoMemory;
    defer RemAcpiNotify(ab, asked);

    // Two things to tell: the button's, and one it has no method for.
    controller.raise(0x54);
    controller.raise(0x33);
    try test_machine.poke(IO, GENERAL + 1, 0x08);
    try testing.expect(_events.serve(ab));
    // Cleared by the server at once, and off until the task has asked.
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 1));
    try testing.expectEqual(@as(u8, 0), test_machine.peek(IO, GENERAL + 3));
    _events.dispatch(ab);
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\QCNT"));
    try testing.expectEqual(@as(u64, 0), try run.integerAt(ab, "\\LCNT"));
    try testing.expectEqual(@as(u32, 2), ab.controller.queries);
    try testing.expectEqual(@as(u32, 0), controller.query_count);
    try testing.expectEqualSlices(u8, &.{ 0x84, 0x84 }, controller.commands[0..controller.command_count]);
    try testing.expect(test_machine.said("has no method"));
    try testing.expectEqual(@as(u8, 0x08), test_machine.peek(IO, GENERAL + 3));
    try testing.expectEqual(@as(u32, 1), ab.events.table.?[0x0B].raised);
    var told: acpi.AcpiNotice = .{};
    try testing.expect(NextAcpiNotify(ab, asked, &told));
    try testing.expectEqual(@as(?*acpi.AcpiNode, @ptrCast(button)), told.node);
    try testing.expectEqual(@as(u32, 0x80), told.value);

    // Raised with nothing to tell: nothing asked.
    try raise(test_machine, ab);
    try testing.expectEqual(@as(u32, 2), controller.command_count);

    // The answer without a method again: asked, but said only the first
    // time.
    const lines = test_machine.lines;
    controller.raise(0x33);
    try raise(test_machine, ab);
    try testing.expectEqual(@as(u32, 3), controller.command_count);
    try testing.expectEqual(@as(u32, 3), ab.controller.queries);
    try testing.expectEqual(lines, test_machine.lines);

    // An answer of 0 is nothing more, whatever its status said.
    controller.raise(0x00);
    try raise(test_machine, ab);
    try testing.expectEqual(@as(u32, 4), controller.command_count);
    try testing.expectEqual(@as(u32, 3), ab.controller.queries);
    try testing.expectEqual(@as(u32, 4), ab.events.table.?[0x0B].raised);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "_GLK: each of the controller's transactions with \\_GL held, a field's and a query's" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    const ab = try started.start(locked, null);
    defer namespace.discard(ab);
    const controller = &started.controller;

    try testing.expect(ab.controller.global_lock);
    try run.expectInteger(ab, "\\_SB.EC0.RD01", 0);
    controller.raise(0x54);
    try raise(&started.test_machine, ab);
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\QCNT"));
    try testing.expectEqualSlices(u8, &.{ 0x80, 0x84 }, controller.commands[0..controller.command_count]);
    try testing.expectEqual(@as(u32, 2), controller.locked);
    const lock = namespace.child(ab.root.?, namespace.nameOf("_GL_")).?.object.?;
    try testing.expect(lock.value.mutex.owner == null);
}

test "the ECDT's controller reached before the tables' first method; the device found later takes its place, the ECDT's event kept" {
    var started: Started = .{};
    defer started.test_machine.deinit();
    started.controller.space[0x10] = 0x99;
    const ab = try started.start(early, ecdt);
    defer namespace.discard(ab);

    // `\_INI` read the byte through the ECDT's ports, before the `_REG`.
    try testing.expectEqual(@as(u64, 0x99), try run.integerAt(ab, "\\EARL"));
    try testing.expectEqual(run.ALL, try run.integerAt(ab, "\\EREG"));
    // Then the device: its node, its `_REG` run; the same two ports, so
    // the ECDT's event.
    try testing.expectEqual(run.nodeAt(ab, "\\_SB.EC0").?, ab.controller.node.?);
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\_SB.EC0.REGB"));
    try testing.expectEqual(@as(u32, 0x0A), ab.controller.event);
    try testing.expect(ab.events.table.?[0x0A].flags & acpi.ACPI_EVENTF_CONTROLLER != 0);
    try testing.expect(ab.events.table.?[0x0B].flags & acpi.ACPI_EVENTF_CONTROLLER == 0);
    try testing.expectEqual(@as(i32, 0), started.test_machine.held);
}
