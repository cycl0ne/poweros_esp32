// SPDX-License-Identifier: MPL-2.0
//! The names among a package's elements resolved (interpreter/
//! resolve.zig): a method's package as it is made - a name of data its
//! value, a name the method made for itself still its value once the
//! method has returned, a field read, a device's name kept -; a table's
//! own packages once the tables are loaded - a name defined after the
//! package, the name's object shared, so that a store into the name is
//! what the element holds, and a store into the element leaves the name;
//! a device's name and a field's kept, the field read when the element
//! is, the names handed out by EvaluateAcpi -; a name nearer the
//! package that a later table defines meant over one an earlier did; a
//! name a table Load brings resolved once it is loaded; and packages
//! that would hold themselves left their names.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const load = @import("../aml/load.zig");
const interpreter = @import("../interpreter/_interpreter.zig");
const resolve = @import("../interpreter/resolve.zig");
const EvaluateAcpi = @import("../evaluate/evaluateacpi.zig").EvaluateAcpi;
const FreeAcpiValue = @import("../evaluate/freeacpivalue.zig").FreeAcpiValue;
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const method = aml.method;
const name = aml.name;
const byte = aml.byte;
const word = aml.word;
const dword = aml.dword;
const package = aml.package;
const nameOf = aml.nameOf;
const ZERO = aml.ZERO;
const ONE = aml.ONE;
const RETURN = aml.RETURN;
const STORE = aml.STORE;

const SPACE_MEMORY = hardware_acpi.SPACE_SYSTEM_MEMORY;

const packages = aml.table("DSDT", 2, code(.{
    // A table's own package: a name defined after it, a device, a field.
    nameOf("PKG0", package(3, code(.{ name("LATE"), name("\\_SB.DEV0"), name("FLD0") }))),
    nameOf("LATE", byte(7)),
    nameOf("SPED", dword(1800)),
    // A package that names itself, one inside it that names the package
    // around it, and two that name each other.
    nameOf("SELF", package(1, name("SELF"))),
    nameOf("OUTR", package(1, package(1, name("OUTR")))),
    nameOf("RNGA", package(1, name("RNGB"))),
    nameOf("RNGB", package(1, name("RNGA"))),
    // A fan's _FST: its revision, its level and its speed by a name; and
    // one by a name the method made for itself, which is gone once it
    // returns.
    method("FST0", 0, code(.{ RETURN, package(4, code(.{ ZERO, byte(50), name("SPED"), name("\\_SB.DEV0") })) })),
    method("FST1", 0, code(.{
        nameOf("TEMP", byte(60)),
        code(.{ RETURN, package(2, code(.{ name("TEMP"), name("FLD0") })) }),
    })),
    method("BUMP", 0, code(.{ STORE, byte(9), name("LATE"), RETURN, ZERO })),
    method("SETE", 0, code(.{ STORE, byte(3), aml.INDEX, name("PKG0"), ZERO, ZERO, RETURN, ZERO })),
    method("RDFL", 0, code(.{ RETURN, aml.DEREF_OF, aml.INDEX, name("PKG0"), byte(2), ZERO })),
    aml.region("REG0", SPACE_MEMORY, word(0x1000), byte(4)),
    aml.field("REG0", 0x01, aml.unit("FLD0", 8)),
    aml.pkg(aml.SCOPE, name("\\_SB") ++ aml.pkg(aml.DEVICE, name("DEV0"))),
}));

fn evaluate(ab: *AcpiBase, path: [*:0]const u8) !*acpi.AcpiValue {
    var err: u32 = 0;
    return EvaluateAcpi(ab, null, path, null, 0, &err) orelse error.NoValue;
}

/// The element `index` of the package `path` names, as the namespace
/// holds it.
fn elementAt(ab: *AcpiBase, path: [*:0]const u8, index: usize) ?*object.Object {
    const node = run.nodeAt(ab, path) orelse return null;
    const held = node.object orelse return null;
    return held.value.package.elements[index];
}

test "a method's package: a name of data its value as the package is made, a name the method made itself still its value after it returns, a field read, a device's name kept" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, packages);
    defer namespace.discard(ab);
    try test_machine.poke(SPACE_MEMORY, 0x1000, 0x5A);

    const fan = try evaluate(ab, "\\FST0");
    defer FreeAcpiValue(ab, fan);
    try testing.expectEqual(@as(u32, 4), fan.count);
    try testing.expectEqual(@as(u64, 50), fan.to.elements[1].integer);
    try testing.expectEqual(acpi.ACPI_VALUE_INTEGER, fan.to.elements[2].kind);
    try testing.expectEqual(@as(u64, 1800), fan.to.elements[2].integer);
    try testing.expectEqual(acpi.ACPI_VALUE_REFERENCE, fan.to.elements[3].kind);
    try testing.expectEqual(@as(*Node, @ptrCast(@alignCast(fan.to.elements[3].to.node))), run.nodeAt(ab, "\\_SB.DEV0").?);
    {
        const held = try run.evaluate(ab, "\\FST0", &.{});
        defer interpreter.release(ab, held);
        try testing.expectEqual(object.Kind.name, held.object.value.package.elements[3].?.kind());
    }

    const made = try evaluate(ab, "\\FST1");
    defer FreeAcpiValue(ab, made);
    try testing.expectEqual(acpi.ACPI_VALUE_INTEGER, made.to.elements[0].kind);
    try testing.expectEqual(@as(u64, 60), made.to.elements[0].integer);
    try testing.expectEqual(@as(u64, 0x5A), made.to.elements[1].integer);
}

test "a table's own package: a name of data shared with it once the tables are loaded, a device's name and a field's kept, the field read when the element is" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, packages);
    defer namespace.discard(ab);
    try test_machine.poke(SPACE_MEMORY, 0x1000, 0x21);

    // A name defined after the package: the name's own object.
    const late = elementAt(ab, "\\PKG0", 0).?;
    try testing.expect(late == run.nodeAt(ab, "\\LATE").?.object.?);
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\PKG0", 1).?.kind());
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\PKG0", 2).?.kind());
    {
        const list = try evaluate(ab, "\\PKG0");
        defer FreeAcpiValue(ab, list);
        try testing.expectEqual(@as(u64, 7), list.to.elements[0].integer);
        try testing.expectEqual(acpi.ACPI_VALUE_REFERENCE, list.to.elements[1].kind);
        try testing.expectEqual(@as(*Node, @ptrCast(@alignCast(list.to.elements[1].to.node))), run.nodeAt(ab, "\\_SB.DEV0").?);
        try testing.expectEqual(acpi.ACPI_VALUE_REFERENCE, list.to.elements[2].kind);
        try testing.expectEqual(@as(*Node, @ptrCast(@alignCast(list.to.elements[2].to.node))), run.nodeAt(ab, "\\FLD0").?);
    }
    try run.expectInteger(ab, "\\RDFL", 0x21);
    // A store into the name is what the element holds; one into the
    // element replaces it and leaves the name.
    try run.expectInteger(ab, "\\BUMP", 0);
    {
        const list = try evaluate(ab, "\\PKG0");
        defer FreeAcpiValue(ab, list);
        try testing.expectEqual(@as(u64, 9), list.to.elements[0].integer);
    }
    try run.expectInteger(ab, "\\SETE", 0);
    {
        const list = try evaluate(ab, "\\PKG0");
        defer FreeAcpiValue(ab, list);
        try testing.expectEqual(@as(u64, 3), list.to.elements[0].integer);
    }
    {
        const value = try evaluate(ab, "\\LATE");
        defer FreeAcpiValue(ab, value);
        try testing.expectEqual(@as(u64, 9), value.integer);
    }

    // Packages that would hold themselves keep the names: one of the two
    // that name each other is resolved, the other not.
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\SELF", 0).?.kind());
    const inner = elementAt(ab, "\\OUTR", 0).?;
    try testing.expectEqual(object.Kind.name, inner.value.package.elements[0].?.kind());
    try testing.expect(elementAt(ab, "\\RNGA", 0).? == run.nodeAt(ab, "\\RNGB").?.object.?);
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\RNGB", 0).?.kind());
    {
        const list = try evaluate(ab, "\\SELF");
        defer FreeAcpiValue(ab, list);
        try testing.expectEqual(acpi.ACPI_VALUE_PACKAGE, list.to.elements[0].kind);
    }
}

const first = aml.table("DSDT", 2, code(.{
    nameOf("NEAR", byte(1)),
    aml.pkg(aml.SCOPE, name("\\_SB") ++ nameOf("PKG2", package(2, code(.{ name("NEAR"), name("MORE") })))),
}));
const second = aml.table("SSDT", 2, code(.{
    aml.pkg(aml.SCOPE, name("\\_SB") ++ nameOf("NEAR", byte(2))),
}));
const third = aml.table("SSDT", 2, code(.{nameOf("MORE", byte(5))}));

test "the tables' packages resolved once they are all loaded, a nearer name a later table defines the one meant, and a name a table Load brings once it is loaded" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = test_machine.base();
    try testing.expect(namespace.make(ab));
    defer namespace.discard(ab);
    _ = load.loadTable(ab, .{ .code = first, .index = 1 });
    _ = load.loadTable(ab, .{ .code = second, .index = 2 });
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\_SB.PKG2", 0).?.kind());
    resolve.loaded(ab);
    try testing.expect(elementAt(ab, "\\_SB.PKG2", 0).? == run.nodeAt(ab, "\\_SB.NEAR").?.object.?);
    try testing.expectEqual(object.Kind.name, elementAt(ab, "\\_SB.PKG2", 1).?.kind());
    try testing.expect(load.loadMore(ab, third, ab.root.?, null, false));
    try testing.expect(elementAt(ab, "\\_SB.PKG2", 1).? == run.nodeAt(ab, "\\MORE").?.object.?);
}
