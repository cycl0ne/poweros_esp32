// SPDX-License-Identifier: MPL-2.0
//! The start's tests: the order a namespace is started in, each method
//! recording its turn in a name; the machine asked into ACPI mode and
//! left as it is where it would not change; the lock the firmware
//! shares, by its protocol and through `\_GL`; and what EvaluateAcpi,
//! GetAcpiPath and FormatAcpiValue answer, every block given back to the
//! test allocator.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const Item = interpreter.Item;
const Error = interpreter.Error;
const globallock = @import("../interpreter/globallock.zig");
const _start = @import("../start/_start.zig");
const EvaluateAcpi = @import("../evaluate/evaluateacpi.zig").EvaluateAcpi;
const FreeAcpiValue = @import("../evaluate/freeacpivalue.zig").FreeAcpiValue;
const GetAcpiPath = @import("../namespace/getacpipath.zig").GetAcpiPath;
const FormatAcpiValue = @import("../evaluate/formatacpivalue.zig").FormatAcpiValue;
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const method = aml.method;
const name = aml.name;
const byte = aml.byte;
const word = aml.word;
const dword = aml.dword;
const text = aml.text;
const buffer = aml.buffer;
const package = aml.package;
const nameOf = aml.nameOf;

const ZERO = aml.ZERO;
const ONE = aml.ONE;
const ARG0 = aml.ARG0;
const ARG1 = aml.ARG1;
const ARG2 = aml.ARG2;
const ARG3 = aml.ARG3;
const RETURN = aml.RETURN;
const STORE = aml.STORE;

const SPACE_MEMORY = hardware_acpi.SPACE_SYSTEM_MEMORY;
const SPACE_IO = hardware_acpi.SPACE_SYSTEM_IO;
const SPACE_PCI = hardware_acpi.SPACE_PCI_CONFIG;

/// `\SEQ_ = \SEQ_ * 16 + turn`: a method's turn recorded, a digit each.
fn turn(comptime digit: u8) []const u8 {
    return code(.{ aml.ADD, aml.MULTIPLY, name("\\SEQ_"), byte(16), ZERO, byte(digit), name("\\SEQ_") });
}

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

fn scope(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.SCOPE, name(path) ++ body);
}

// --- the order ---------------------------------------------------------------------

/// Each method that runs adds its digit; one that must not run adds E.
const order = aml.table("DSDT", 2, code(.{
    nameOf("SEQ_", ZERO),
    nameOf("PICM", ZERO),
    nameOf("OSCR", ZERO),
    nameOf("OSCC", ZERO),
    method("_PIC", 1, code(.{ STORE, ARG0, name("PICM"), turn(1) })),
    method("_INI", 0, turn(2)),
    scope("\\_SB", code(.{
        method("_INI", 0, turn(3)),
        // _OSC (UUID, revision, count, capabilities): what was asked
        // granted as it is.
        method("_OSC", 4, code(.{ STORE, ARG1, name("\\OSCR"), STORE, ARG2, name("\\OSCC"), turn(6), RETURN, ARG3 })),
        device("DEV1", code(.{
            method("_STA", 0, code(.{ RETURN, byte(0x0F) })),
            method("_INI", 0, turn(4)),
            aml.region("PCF1", SPACE_PCI, ZERO, word(0x100)),
            method("_REG", 2, turn(7)),
        })),
        // Neither present nor working: neither it nor what is inside it.
        device("DEV2", code(.{
            method("_STA", 0, code(.{ RETURN, ZERO })),
            method("_INI", 0, turn(0xE)),
            device("KID1", method("_INI", 0, turn(0xE))),
        })),
        // Working but not present: not it, but what is inside it.
        device("DEV3", code(.{
            method("_STA", 0, code(.{ RETURN, byte(0x08) })),
            method("_INI", 0, turn(0xE)),
            device("KID2", method("_INI", 0, turn(5))),
        })),
        // A _STA that fails counts as working, not present.
        device("DEV4", code(.{
            method("_STA", 0, code(.{ RETURN, aml.DIVIDE, ONE, ZERO, ZERO, ZERO })),
            method("_INI", 0, turn(0xE)),
        })),
    })),
}));

/// What a watched start saw.
const Watched = struct {
    test_machine: TestMachine = .{},
    before: u32 = 0,
    after: u32 = 0,
    failed: u32 = 0,
    connected: u32 = 0,

    fn of(ab: *AcpiBase) *Watched {
        const test_machine: *TestMachine = @fieldParentPtr("acpi", ab);
        return @fieldParentPtr("test_machine", test_machine);
    }

    fn sawBefore(ab: *AcpiBase, _: *Node, _: []const Item) void {
        of(ab).before += 1;
    }

    fn sawAfter(ab: *AcpiBase, _: *Node, answer: Error!Item) void {
        const watched = of(ab);
        watched.after += 1;
        _ = answer catch {
            watched.failed += 1;
        };
    }

    fn sawConnect(ab: *AcpiBase, _: u8, done: bool) void {
        if (done) of(ab).connected += 1;
    }

    const watch: _start.Watch = .{ .before = sawBefore, .after = sawAfter, .connect = sawConnect };
};

test "the start's order: _PIC, \\_INI, \\_SB._INI, the _REGs, each device's _STA and _INI, \\_SB._OSC" {
    var watched: Watched = .{};
    defer watched.test_machine.deinit();
    const ab = try run.loaded(&watched.test_machine, order);
    defer namespace.discard(ab);

    // No fixed description: a machine with no other mode.
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, &Watched.watch));
    // \_SB._OSC twice: for the platform's capabilities, then USB4's
    // query, the last with three words.
    try testing.expectEqual(@as(u64, 0x12374566), try run.integerAt(ab, "\\SEQ_"));
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\PICM"));
    try testing.expectEqual(@as(u64, 1), try run.integerAt(ab, "\\OSCR"));
    try testing.expectEqual(@as(u64, 3), try run.integerAt(ab, "\\OSCC"));
    try testing.expect(watched.test_machine.said("started:"));
    // _PIC, \_INI, \_SB._INI, four _STAs, DEV1's and KID2's _INI, the two
    // _OSCs; the _REG is the region's, not the start's.
    try testing.expectEqual(@as(u32, 11), watched.before);
    try testing.expectEqual(watched.before, watched.after);
    try testing.expectEqual(@as(u32, 1), watched.failed);
    try testing.expectEqual(@as(u32, 3), watched.connected);
    try testing.expectEqual(@as(i32, 0), watched.test_machine.held);
}

// --- the mode ----------------------------------------------------------------------

/// The fixed description's fields the start reads.
const FADT_LENGTH = 116;
const FADT_MODE_PORT = 48;
const FADT_MODE_VALUE = 52;
const FADT_PM1A_CONTROL = 64;
const FADT_PM1_CONTROL_LENGTH = 89;

/// A second on the test machine's clock, in its units of 100 ns.
const SECOND = 10_000_000;

const MODE_PORT = 0xB2;
const ENABLE = 0xF0;
const CONTROL = 0x404;

fn putLong(bytes: []u8, at: usize, value: u32) void {
    std.mem.writeInt(u32, bytes[at..][0..4], value, .little);
}

/// A fixed description of the first revision's length: the mode's port
/// and value, the first control block a port of two bytes.
fn fixedDescription(into: *[FADT_LENGTH]u8) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACP");
    putLong(into, 4, FADT_LENGTH);
    into[8] = 2;
    putLong(into, FADT_MODE_PORT, MODE_PORT);
    into[FADT_MODE_VALUE] = ENABLE;
    putLong(into, FADT_PM1A_CONTROL, CONTROL);
    into[FADT_PM1_CONTROL_LENGTH] = 2;
}

/// A control structure: its signature and its length, the rest clear.
fn controlStructure(into: *[64]u8) void {
    into.* = @splat(0);
    @memcpy(into[0..4], "FACS");
    putLong(into, 4, 64);
}

test "a machine not in ACPI mode is asked, and one that would not change is left as it is, nothing run" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    var fadt: [FADT_LENGTH]u8 align(8) = undefined;
    fixedDescription(&fadt);
    var facs: [64]u8 align(8) = undefined;
    controlStructure(&facs);
    const tables = [_][]const u8{ fadt[0..], facs[0..] };
    test_machine.tables = &tables;
    const ab = try run.loaded(&test_machine, order);
    defer namespace.discard(ab);

    _start.facts(ab);
    try testing.expectEqual(@as(u64, CONTROL), ab.control[0].address);
    try testing.expectEqual(SPACE_IO, ab.control[0].space);
    try testing.expectEqual(@as(u8, 2), ab.control[0].width);
    try testing.expectEqual(@as(u64, 0), ab.control[1].address);
    try testing.expectEqual(@intFromPtr(&facs) + 16, ab.firmware_lock);

    // The control block says the machine is not in the mode, and nothing
    // on the test machine changes it: three seconds on its clock.
    const asked = test_machine.clock;
    try testing.expectEqual(acpi.ACPIERR_NO_MODE, _start.run(ab, null));
    try testing.expectEqual(@as(u8, ENABLE), test_machine.peek(SPACE_IO, MODE_PORT));
    try testing.expect(test_machine.said("nothing of the firmware's is run"));
    try testing.expect(test_machine.clock - asked >= 3 * SECOND);
    try testing.expectEqual(@as(u64, 0), try run.integerAt(ab, "\\SEQ_"));

    // Once it is, the start goes on.
    try test_machine.poke(SPACE_IO, CONTROL, 0x01);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u64, 0x12374566), try run.integerAt(ab, "\\SEQ_"));
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

// --- the firmware's lock -----------------------------------------------------------

const OWNED = hardware_acpi.LOCK_OWNED;
const PENDING = hardware_acpi.LOCK_PENDING;

test "the firmware's lock: taken when free, waited for and refused while the firmware keeps it, its release told when the firmware waits" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = test_machine.base();
    var lock: u32 align(4) = 0;
    ab.firmware_lock = @intFromPtr(&lock);
    ab.control = .{ .{ .address = CONTROL, .space = SPACE_IO, .width = 2 }, .{} };

    // Free: owned while held, free again after, the firmware not told.
    try testing.expect(globallock.take(ab));
    try testing.expectEqual(OWNED, lock);
    var from = test_machine.accesses;
    globallock.give(ab);
    try testing.expectEqual(@as(u32, 0), lock);
    try testing.expectEqual(from, test_machine.accesses);

    // The firmware keeps it: the system's wait marked, and given up
    // after two seconds.
    lock = OWNED;
    const waited = test_machine.clock;
    try testing.expect(!globallock.take(ab));
    try testing.expectEqual(OWNED | PENDING, lock);
    try testing.expect(test_machine.said("kept the global lock"));
    try testing.expect(test_machine.clock - waited >= 2 * SECOND);

    // Held, and the firmware waits for it: given back and told through
    // the control block's release bit, its sleep enable left clear.
    lock = 0;
    try testing.expect(globallock.take(ab));
    lock |= PENDING;
    try test_machine.poke(SPACE_IO, CONTROL, 0x01);
    try test_machine.poke(SPACE_IO, CONTROL + 1, 0x20);
    from = test_machine.accesses;
    globallock.give(ab);
    try testing.expectEqual(@as(u32, 0), lock);
    const made = test_machine.since(from);
    try testing.expectEqual(@as(usize, 2), made.len);
    try testing.expect(!made[0].write);
    try testing.expect(made[1].write);
    try testing.expectEqual(@as(u64, 0x0005), made[1].value);
}

const locking = aml.table("DSDT", 2, code(.{
    method("GL01", 0, code(.{ aml.ACQUIRE, name("\\_GL"), 0xFF, 0xFF, aml.RELEASE, name("\\_GL"), RETURN, ONE })),
    method("GL02", 0, code(.{ RETURN, aml.ACQUIRE, name("\\_GL"), 0xFF, 0xFF })),
}));

test "\\_GL takes the firmware's lock with it, and an Acquire the firmware keeps it from times out" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, locking);
    defer namespace.discard(ab);
    var lock: u32 align(4) = 0;
    ab.firmware_lock = @intFromPtr(&lock);

    try run.expectInteger(ab, "\\GL01", 1);
    try testing.expectEqual(@as(u32, 0), lock);
    // Held at the method's end, and given back with it.
    try run.expectInteger(ab, "\\GL02", 0);
    try testing.expectEqual(@as(u32, 0), lock);
    lock = OWNED;
    try run.expectInteger(ab, "\\GL02", run.ALL);
    try testing.expectEqual(OWNED | PENDING, lock);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

// --- EvaluateAcpi and GetAcpiPath ------------------------------------------------------

const values = aml.table("DSDT", 2, code(.{
    nameOf("INT1", dword(0x12345678)),
    nameOf("STR1", text("hello")),
    nameOf("BUF1", buffer(byte(3), &[_]u8{ 1, 2, 3 })),
    nameOf("PKG1", package(3, code(.{ ONE, text("ab"), package(3, code(.{ name("INT1"), name("NONE"), name("\\_SB.DEV1") })) }))),
    method("ADD2", 2, code(.{ RETURN, aml.ADD, ARG0, ARG1, ZERO })),
    method("SIZE", 1, code(.{ RETURN, aml.SIZE_OF, ARG0 })),
    method("PICK", 1, code(.{ RETURN, aml.DEREF_OF, aml.INDEX, ARG0, ONE, ZERO })),
    method("NAMD", 1, code(.{ RETURN, aml.OBJECT_TYPE, ARG0 })),
    method("ELEM", 0, code(.{ RETURN, aml.INDEX, name("PKG1"), ONE, ZERO })),
    method("FAIL", 0, code(.{ RETURN, aml.DIVIDE, ONE, ZERO, ZERO, ZERO })),
    method("NOTH", 0, code(.{aml.NOOP})),
    aml.region("REG1", SPACE_MEMORY, word(0x1000), byte(4)),
    aml.field("REG1", 0x01, aml.unit("FLD1", 8)),
    scope("\\_SB", device("DEV1", nameOf("_ADR", ZERO))),
}));

fn evaluate(ab: *AcpiBase, path: [*:0]const u8, args: []const acpi.AcpiValue, err: *u32) ?*acpi.AcpiValue {
    return EvaluateAcpi(ab, null, path, args.ptr, @intCast(args.len), err);
}

test "EvaluateAcpi: what names hold and methods answer, in one block each, and the reasons for none" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, values);
    defer namespace.discard(ab);
    try test_machine.poke(SPACE_MEMORY, 0x1000, 0x5A);
    var err: u32 = 99;

    const integer = evaluate(ab, "\\INT1", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPIERR_OK, err);
    try testing.expectEqual(acpi.ACPI_VALUE_INTEGER, integer.kind);
    try testing.expectEqual(@as(u64, 0x12345678), integer.integer);
    FreeAcpiValue(ab, integer);

    const string = evaluate(ab, "STR1", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_STRING, string.kind);
    try testing.expectEqualStrings("hello", std.mem.span(string.to.text));
    try testing.expectEqual(@as(u32, 5), string.count);
    FreeAcpiValue(ab, string);

    const bytes = evaluate(ab, "\\BUF1", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_BUFFER, bytes.kind);
    try testing.expectEqualSlices(u8, &.{ 1, 2, 3 }, bytes.to.bytes[0..bytes.count]);
    FreeAcpiValue(ab, bytes);

    // A package: its values after it, a name of data as what the name
    // holds, one that is not there as none, a device's as the name.
    const list = evaluate(ab, "\\PKG1", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_PACKAGE, list.kind);
    try testing.expectEqual(@as(u32, 3), list.count);
    const elements = list.to.elements;
    try testing.expectEqual(@as(u64, 1), elements[0].integer);
    try testing.expectEqualStrings("ab", std.mem.span(elements[1].to.text));
    const inner = elements[2];
    try testing.expectEqual(acpi.ACPI_VALUE_PACKAGE, inner.kind);
    try testing.expectEqual(@as(u32, 3), inner.count);
    try testing.expectEqual(acpi.ACPI_VALUE_INTEGER, inner.to.elements[0].kind);
    try testing.expectEqual(@as(u64, 0x12345678), inner.to.elements[0].integer);
    try testing.expectEqual(acpi.ACPI_VALUE_NONE, inner.to.elements[1].kind);
    try testing.expectEqual(acpi.ACPI_VALUE_REFERENCE, inner.to.elements[2].kind);
    try testing.expectEqual(@as(*Node, @ptrCast(@alignCast(inner.to.elements[2].to.node))), run.nodeAt(ab, "\\_SB.DEV1").?);
    FreeAcpiValue(ab, list);

    // A field read from where it is.
    const field = evaluate(ab, "\\FLD1", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(@as(u64, 0x5A), field.integer);
    FreeAcpiValue(ab, field);

    // Methods given integers, a string, a package, a reference.
    const sum = evaluate(ab, "\\ADD2", &.{ .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 2 }, .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 40 } }, &err) orelse return error.NoValue;
    try testing.expectEqual(@as(u64, 42), sum.integer);
    FreeAcpiValue(ab, sum);
    const size = evaluate(ab, "\\SIZE", &.{.{ .kind = acpi.ACPI_VALUE_STRING, .count = 4, .to = .{ .text = "four" } }}, &err) orelse return error.NoValue;
    try testing.expectEqual(@as(u64, 4), size.integer);
    FreeAcpiValue(ab, size);
    const pair = [_]acpi.AcpiValue{ .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 1 }, .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 7 } };
    const picked = evaluate(ab, "\\PICK", &.{.{ .kind = acpi.ACPI_VALUE_PACKAGE, .count = 2, .to = .{ .elements = &pair } }}, &err) orelse return error.NoValue;
    try testing.expectEqual(@as(u64, 7), picked.integer);
    FreeAcpiValue(ab, picked);
    const bus: *acpi.AcpiNode = @ptrCast(run.nodeAt(ab, "\\_SB.DEV1").?);
    const kind = evaluate(ab, "\\NAMD", &.{.{ .kind = acpi.ACPI_VALUE_REFERENCE, .to = .{ .node = bus } }}, &err) orelse return error.NoValue;
    try testing.expectEqual(@as(u64, acpi.ACPI_TYPE_DEVICE), kind.integer);
    FreeAcpiValue(ab, kind);

    // A reference to an element answered as what it refers to.
    const element = evaluate(ab, "\\ELEM", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_STRING, element.kind);
    try testing.expectEqualStrings("ab", std.mem.span(element.to.text));
    FreeAcpiValue(ab, element);

    // A method that answers nothing, and a name that is no data.
    const nothing = evaluate(ab, "\\NOTH", &.{}, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_NONE, nothing.kind);
    FreeAcpiValue(ab, nothing);
    const other = EvaluateAcpi(ab, bus, null, null, 0, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_OTHER, other.kind);
    try testing.expectEqual(@as(u64, acpi.ACPI_TYPE_DEVICE), other.integer);
    try testing.expectEqual(bus, other.to.node);
    FreeAcpiValue(ab, other);
    // From a scope.
    const address = EvaluateAcpi(ab, bus, "_ADR", null, 0, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_INTEGER, address.kind);
    FreeAcpiValue(ab, address);

    // The reasons for none.
    try testing.expect(evaluate(ab, "\\NONE", &.{}, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NOT_FOUND, err);
    try testing.expect(evaluate(ab, "\\TOOLONGNAME", &.{}, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NOT_FOUND, err);
    try testing.expect(evaluate(ab, "\\FAIL", &.{}, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_FAILED, err);
    const eight: [8]acpi.AcpiValue = @splat(.{ .kind = acpi.ACPI_VALUE_INTEGER });
    try testing.expect(evaluate(ab, "\\ADD2", &eight, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_BAD_ARGS, err);
    try testing.expect(evaluate(ab, "\\ADD2", &.{.{ .kind = acpi.ACPI_VALUE_OTHER }}, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_BAD_ARGS, err);
    try testing.expect(EvaluateAcpi(ab, null, "\\ADD2", null, 1, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_BAD_ARGS, err);
    FreeAcpiValue(ab, null);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

test "GetAcpiPath: a name's path from the root, cut to the room it is given" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, values);
    defer namespace.discard(ab);
    const bus: *acpi.AcpiNode = @ptrCast(run.nodeAt(ab, "\\_SB.DEV1").?);
    var path: [namespace.PATH_ROOM]u8 = undefined;
    try testing.expectEqual(@as(u32, 9), GetAcpiPath(ab, bus, &path, path.len));
    try testing.expectEqualStrings("\\_SB.DEV1", std.mem.sliceTo(&path, 0));
    try testing.expectEqual(@as(u32, 3), GetAcpiPath(ab, bus, &path, 4));
    try testing.expectEqualStrings("\\_S", std.mem.sliceTo(&path, 0));
    try testing.expectEqual(@as(u32, 1), GetAcpiPath(ab, @ptrCast(ab.root.?), &path, path.len));
    try testing.expectEqualStrings("\\", std.mem.sliceTo(&path, 0));
    try testing.expectEqual(@as(u32, 0), GetAcpiPath(ab, null, &path, path.len));
    try testing.expectEqual(@as(u32, 0), GetAcpiPath(ab, bus, &path, 0));
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

/// What FormatAcpiValue writes of `value` with `flags`: `expected`, and
/// its NUL after it.
fn expectText(ab: *AcpiBase, value: ?*const acpi.AcpiValue, flags: u32, expected: []const u8) !void {
    var text_room: [80]u8 = @splat(0xAA);
    const length = FormatAcpiValue(ab, value, flags, &text_room, text_room.len);
    try testing.expectEqualStrings(expected, text_room[0..length]);
    try testing.expectEqual(@as(u8, 0), text_room[length]);
}

test "FormatAcpiValue: integers, identities, strings, buffers, packages and names as text, cut to the room it is given" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, values);
    defer namespace.discard(ab);
    var err: u32 = 99;
    const HEX = acpi.ACPI_FORMATF_HEX;
    const DECIMAL = acpi.ACPI_FORMATF_DECIMAL;
    const QUOTED = acpi.ACPI_FORMATF_QUOTED;
    const IDENTITY = acpi.ACPI_FORMATF_IDENTITY;

    // An integer: in hexadecimal unless decimal alone is asked for.
    const integer = evaluate(ab, "\\INT1", &.{}, &err) orelse return error.NoValue;
    try expectText(ab, integer, 0, "0x12345678");
    try expectText(ab, integer, HEX, "0x12345678");
    try expectText(ab, integer, DECIMAL, "305419896");
    try expectText(ab, integer, HEX | DECIMAL, "0x12345678 (305419896)");
    // No identity: its letters would be past Z.
    try expectText(ab, integer, IDENTITY, "0x12345678");
    FreeAcpiValue(ab, integer);
    const zero: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0 };
    try expectText(ab, &zero, HEX | DECIMAL, "0x0 (0)");
    try expectText(ab, &zero, IDENTITY, "0x0");
    const most: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0xFFFF_FFFF_FFFF_FFFF };
    try expectText(ab, &most, HEX | DECIMAL, "0xFFFFFFFFFFFFFFFF (18446744073709551615)");

    // Identities: EisaId ("PNP0C0C") is 0x0C0CD041; the high bit set or
    // more than 32 bits is none.
    const button: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0x0C0CD041 };
    try expectText(ab, &button, IDENTITY, "PNP0C0C");
    try expectText(ab, &button, IDENTITY | HEX | DECIMAL, "PNP0C0C");
    try expectText(ab, &button, HEX, "0xC0CD041");
    const high: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0x080AD0C1 };
    try expectText(ab, &high, IDENTITY, "0x80AD0C1");
    const wide: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0x1_080A_D041 };
    try expectText(ab, &wide, IDENTITY | DECIMAL, "4429893697");
    // A _CID's list: a number and a string, a space between them.
    const ids = [_]acpi.AcpiValue{
        .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0x030AD041 },
        .{ .kind = acpi.ACPI_VALUE_STRING, .count = 8, .to = .{ .text = "ACPI0003" } },
    };
    const compatible: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_PACKAGE, .count = 2, .to = .{ .elements = &ids } };
    try expectText(ab, &compatible, IDENTITY, "PNP0A03 ACPI0003");

    // A string as it is, or in quotes; a byte that is no printable
    // character as "?".
    const string = evaluate(ab, "\\STR1", &.{}, &err) orelse return error.NoValue;
    try expectText(ab, string, 0, "hello");
    try expectText(ab, string, QUOTED, "\"hello\"");
    FreeAcpiValue(ab, string);
    const odd: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_STRING, .count = 5, .to = .{ .text = "a\x01b\xffc" } };
    try expectText(ab, &odd, QUOTED, "\"a?b?c\"");

    // A buffer's bytes; none.
    const bytes = evaluate(ab, "\\BUF1", &.{}, &err) orelse return error.NoValue;
    try expectText(ab, bytes, 0, "01 02 03");
    FreeAcpiValue(ab, bytes);
    const nothing_held: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_BUFFER, .count = 0, .to = .{ .bytes = "" } };
    try expectText(ab, &nothing_held, 0, "");

    // A package: its values, one inside it in braces, an element nothing
    // was put in as a dash, a name by its path.
    const list = evaluate(ab, "\\PKG1", &.{}, &err) orelse return error.NoValue;
    try expectText(ab, list, 0, "0x1 ab {0x12345678 - \\_SB.DEV1}");
    try expectText(ab, list, QUOTED | DECIMAL, "1 \"ab\" {305419896 - \\_SB.DEV1}");
    FreeAcpiValue(ab, list);
    // Packages nine deep: the ninth not written.
    var chain: [10]acpi.AcpiValue = undefined;
    chain[9] = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 1 };
    var level: usize = 9;
    while (level > 0) {
        level -= 1;
        chain[level] = .{ .kind = acpi.ACPI_VALUE_PACKAGE, .count = 1, .to = .{ .elements = chain[level + 1 ..].ptr } };
    }
    try expectText(ab, &chain[0], 0, "{{{{{{{{...}}}}}}}}");

    // A name that holds no data, by its path; none, and null: no text.
    const bus: *acpi.AcpiNode = @ptrCast(run.nodeAt(ab, "\\_SB.DEV1").?);
    const other = EvaluateAcpi(ab, bus, null, null, 0, &err) orelse return error.NoValue;
    try expectText(ab, other, 0, "\\_SB.DEV1");
    const none: acpi.AcpiValue = .{};
    try expectText(ab, &none, QUOTED, "");
    try expectText(ab, null, 0, "");

    // Cut to the room: still with its NUL; no room, nothing written.
    var room: [8]u8 = @splat(0xAA);
    try testing.expectEqual(@as(u32, 5), FormatAcpiValue(ab, other, 0, &room, 6));
    try testing.expectEqualStrings("\\_SB.", room[0..5]);
    try testing.expectEqual(@as(u8, 0), room[5]);
    try testing.expectEqual(@as(u32, 3), FormatAcpiValue(ab, &button, HEX, &room, 4));
    try testing.expectEqualStrings("0xC", room[0..3]);
    try testing.expectEqual(@as(u32, 0), FormatAcpiValue(ab, &button, HEX, &room, 1));
    try testing.expectEqual(@as(u8, 0), room[0]);
    room = @splat(0xAA);
    try testing.expectEqual(@as(u32, 0), FormatAcpiValue(ab, &button, HEX, &room, 0));
    try testing.expectEqual(@as(u8, 0xAA), room[0]);
    FreeAcpiValue(ab, other);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}
