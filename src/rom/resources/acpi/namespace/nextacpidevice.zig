// SPDX-License-Identifier: MPL-2.0
//! NextAcpiDevice: the namespace's devices that are there gone through,
//! all of them or those of one identity - which the machine's events ask
//! of a device too (`identifies`).

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _namespace = @import("_namespace.zig");
const Node = _namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const _start = @import("../start/_start.zig");

/// The device after `old` whose identity or compatible identity is `id`.
///
/// SYNOPSIS:
/// ```zig
/// fn NextAcpiDevice(ab: *AcpiBase, old: ?*acpi.AcpiNode, id: ?[*:0]const u8) ?*acpi.AcpiNode
/// ```
///
/// SINCE: 1.0. LVO -8.
///
/// INPUTS:
/// - `old` - the device the last call answered, or any other node; null
///   to start at the beginning.
/// - `id` - the identity wanted, as the firmware writes it: a device's
///   hardware identity ("PNP0C0C", "AMDI0030", "ACPI0007") or one it is
///   compatible with; null for every device.
///
/// RESULT:
/// The next device in the namespace's order that is there, or null after
/// the last.
///
/// BEHAVIOR:
/// The namespace's order is the order the names were defined in, each
/// name followed by those inside it: `\_SB`, then its first device, the
/// devices inside that one, then its second device. A device is a name
/// that holds a Device; processors, thermal zones and power resources
/// are not.
///
/// Whether a device is there is its `_STA`'s to say: one whose `_STA`
/// says it is not present is passed over, and so are the devices inside
/// it unless it says it works. A device without a `_STA` is there; one
/// whose `_STA` ends with an error, or answers no integer, is not, but
/// those inside it are asked.
///
/// Its identity is its `_HID`, and the identities it is compatible with
/// its `_CID`: a string, the integer the source's `EisaId ("PNP0C0C")`
/// makes, or a package of either - each as the name holds it or as its
/// method answers it. `id` is matched against each exactly, as text,
/// upper and lower case being different.
///
/// CONTEXT:
/// - Waits: for the namespace; for the methods of `_STA`, `_HID` and
///   `_CID`.
/// - Interrupts: no.
/// - Locks: takes the namespace for itself, given up while a method
///   sleeps.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The node is the resource's and stays where it is for as long as the
/// system runs. `id` is the caller's, read during the call.
///
/// NOTES:
/// Before StartAcpi the namespace holds the names it starts with alone,
/// `\_SB` and `\_TZ` the devices among them. Since 1.3 a device's
/// `_STA` is asked, and an identity a method answers is read.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `FindAcpiNode`
///
/// EXAMPLES:
/// ```zig
/// var button: ?*acpi.AcpiNode = null;
/// while (ab.NextAcpiDevice(button, "PNP0C0C")) |found| : (button = found) {
///     // a power button the firmware describes
/// }
/// ```
pub fn NextAcpiDevice(ab: *AcpiBase, old: ?*acpi.AcpiNode, id: ?[*:0]const u8) ?*acpi.AcpiNode {
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const root = ab.root orelse return null;
    const from: *Node = if (old) |given| @ptrCast(@alignCast(given)) else root;
    var at = _namespace.next(root, from);
    while (at) |node| {
        if (node.kind() == .device) {
            const status = _start.statusOf(ab, node, null, null);
            if (status & acpi.ACPI_STA_PRESENT == 0) {
                at = if (status & acpi.ACPI_STA_FUNCTIONING != 0) _namespace.next(root, node) else _namespace.after(root, node);
                continue;
            }
            const wanted = id orelse return @ptrCast(node);
            if (identifies(ab, node, wanted)) return @ptrCast(node);
        }
        at = _namespace.next(root, node);
    }
    return null;
}

/// Whether `device`'s identity, or one it is compatible with, is `id`.
pub fn identifies(ab: *AcpiBase, device: *Node, id: [*:0]const u8) bool {
    if (_namespace.child(device, _namespace.nameOf("_HID"))) |hid| {
        if (answers(ab, hid, id)) return true;
    }
    const cid = _namespace.child(device, _namespace.nameOf("_CID")) orelse return false;
    return answers(ab, cid, id);
}

/// Whether what `node` holds or its method answers is `id`, or a package
/// with `id` among its elements.
fn answers(ab: *AcpiBase, node: *Node, id: [*:0]const u8) bool {
    const answer = interpreter.evaluate(ab, node, &.{}) catch return false;
    defer interpreter.release(ab, answer);
    switch (answer) {
        .integer => |value| return eisaIs(value, id),
        .object => |held| switch (held.value) {
            .package => |package| {
                for (package.elements[0..package.count]) |element| {
                    if (matches(element, id)) return true;
                }
                return false;
            },
            else => return matches(held, id),
        },
        else => return false,
    }
}

/// Whether the EISA identity `value` is the text `id`.
fn eisaIs(value: u64, id: [*:0]const u8) bool {
    var text: [8]u8 = undefined;
    if (!object.eisaText(value, &text)) return false;
    return same(text[0..7], id);
}

/// Whether `held` is the identity `id`: a string of the same text, or an
/// EISA identity whose text it is.
fn matches(maybe: ?*Object, id: [*:0]const u8) bool {
    const held = maybe orelse return false;
    switch (held.value) {
        .string => |text| return same(text.slice(), id),
        .integer => |value| return eisaIs(value, id),
        else => return false,
    }
}

fn same(text: []const u8, id: [*:0]const u8) bool {
    for (text, 0..) |char, index| {
        if (id[index] != char) return false;
    }
    return id[text.len] == 0;
}

// --- tests ------------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;
const testmachine = @import("../tests/machine.zig");
const builder = @import("../tests/builder.zig");
const load = @import("../aml/load.zig");

test "devices gone through in order, by an identity of either form, the lock given back" {
    var test_machine: testmachine.TestMachine = .{};
    const ab = test_machine.base();
    try testing.expect(_namespace.make(ab));
    defer _namespace.discard(ab);
    var table = builder.Table.init(testing.allocator, "DSDT", 2);
    defer table.deinit();
    try table.scope("\\_SB_", struct {
        fn body(sb: *builder.Table) anyerror!void {
            try sb.device("PCI0", struct {
                fn body(pci: *builder.Table) anyerror!void {
                    try pci.nameInteger("_HID", 0x080AD041); // EisaId ("PNP0A08")
                    try pci.nameInteger("_CID", 0x030AD041); // EisaId ("PNP0A03")
                    try pci.device("PWRB", struct {
                        fn body(button: *builder.Table) anyerror!void {
                            try button.nameText("_HID", "PNP0C0C");
                        }
                    }.body);
                }
            }.body);
            try sb.device("GPIO", struct {
                fn body(gpio: *builder.Table) anyerror!void {
                    try gpio.nameText("_HID", "AMDI0030");
                    try gpio.nameOf("_CID", struct {
                        fn data(cid: *builder.Table) anyerror!void {
                            try cid.packageOf(2, struct {
                                fn elements(list: *builder.Table) anyerror!void {
                                    try list.string("AMDIFFFF");
                                    try list.integer(0x0C0CD041); // EisaId ("PNP0C0C")
                                }
                            }.elements);
                        }
                    }.data);
                }
            }.body);
            try sb.thermalZone("TZ01", struct {
                fn body(_: *builder.Table) anyerror!void {}
            }.body);
        }
    }.body);
    _ = load.loadTable(ab, .{ .code = try table.finish(), .index = 1 });

    var names: [8]u32 = undefined;
    var count: usize = 0;
    var at: ?*acpi.AcpiNode = null;
    while (NextAcpiDevice(ab, at, null)) |found| : (at = found) {
        const node: *Node = @ptrCast(@alignCast(found));
        names[count] = node.name;
        count += 1;
    }
    try testing.expectEqualSlices(u32, &.{
        _namespace.nameOf("_SB"),  _namespace.nameOf("PCI0"), _namespace.nameOf("PWRB"),
        _namespace.nameOf("GPIO"), _namespace.nameOf("_TZ"),
    }, names[0..count]);

    const pci = NextAcpiDevice(ab, null, "PNP0A08") orelse return error.NotFound;
    try testing.expectEqual(pci, NextAcpiDevice(ab, null, "PNP0A03").?);
    // The button, by its string, then the GPIO controller compatible with
    // it by the package's EISA identity.
    const button = NextAcpiDevice(ab, null, "PNP0C0C") orelse return error.NotFound;
    try testing.expectEqual(_namespace.nameOf("PWRB"), @as(*Node, @ptrCast(@alignCast(button))).name);
    const gpio = NextAcpiDevice(ab, button, "PNP0C0C") orelse return error.NotFound;
    try testing.expectEqual(_namespace.nameOf("GPIO"), @as(*Node, @ptrCast(@alignCast(gpio))).name);
    try testing.expectEqual(@as(?*acpi.AcpiNode, null), NextAcpiDevice(ab, gpio, "PNP0C0C"));
    try testing.expectEqual(gpio, NextAcpiDevice(ab, null, "AMDIFFFF").?);
    try testing.expectEqual(@as(?*acpi.AcpiNode, null), NextAcpiDevice(ab, null, "pnp0c0c"));
    try testing.expectEqual(@as(?*acpi.AcpiNode, null), NextAcpiDevice(ab, null, "PNP0C0"));
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}

const aml = @import("../tests/aml.zig");
const run = @import("../tests/run.zig");

/// Devices that are there and devices that are not, and identities
/// answered by methods.
const present = aml.table("DSDT", 2, aml.code(.{
    aml.pkg(aml.SCOPE, aml.name("\\_SB") ++ aml.code(.{
        aml.pkg(aml.DEVICE, aml.name("DEV1") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.byte(0x0F) })),
            aml.method("_HID", 0, aml.code(.{ aml.RETURN, aml.text("ABCD0001") })),
            aml.method("_CID", 0, aml.code(.{ aml.RETURN, aml.package(2, aml.code(.{ aml.text("PNP0C0D"), aml.dword(0x030AD041) })) })),
        })),
        // Neither present nor working: not it, nor what is inside it.
        aml.pkg(aml.DEVICE, aml.name("DEV2") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.ZERO })),
            aml.pkg(aml.DEVICE, aml.name("KID1") ++ aml.nameOf("_HID", aml.text("ABCD0002"))),
        })),
        // Working but not present: not it, but what is inside it.
        aml.pkg(aml.DEVICE, aml.name("DEV3") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.byte(0x08) })),
            aml.pkg(aml.DEVICE, aml.name("KID2") ++ aml.method("_HID", 0, aml.code(.{ aml.RETURN, aml.dword(0x0C0CD041) }))),
        })),
        // A _STA that fails: as working but not present.
        aml.pkg(aml.DEVICE, aml.name("DEV4") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.DIVIDE, aml.ONE, aml.ZERO, aml.ZERO, aml.ZERO })),
            aml.pkg(aml.DEVICE, aml.name("KID3") ++ aml.nameOf("_ADR", aml.ZERO)),
        })),
    })),
}));

test "only the devices that are there, and the identities their methods answer" {
    var test_machine: testmachine.TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, present);
    defer _namespace.discard(ab);

    var names: [8]u32 = undefined;
    var count: usize = 0;
    var at: ?*acpi.AcpiNode = null;
    while (NextAcpiDevice(ab, at, null)) |found| : (at = found) {
        const node: *Node = @ptrCast(@alignCast(found));
        names[count] = node.name;
        count += 1;
    }
    try testing.expectEqualSlices(u32, &.{
        _namespace.nameOf("_SB"),  _namespace.nameOf("DEV1"), _namespace.nameOf("KID2"),
        _namespace.nameOf("KID3"), _namespace.nameOf("_TZ"),
    }, names[0..count]);

    const first = NextAcpiDevice(ab, null, "ABCD0001") orelse return error.NotFound;
    try testing.expectEqual(_namespace.nameOf("DEV1"), @as(*Node, @ptrCast(@alignCast(first))).name);
    try testing.expectEqual(first, NextAcpiDevice(ab, null, "PNP0C0D").?);
    try testing.expectEqual(first, NextAcpiDevice(ab, null, "PNP0A03").?);
    try testing.expectEqual(@as(?*acpi.AcpiNode, null), NextAcpiDevice(ab, null, "ABCD0002"));
    const button = NextAcpiDevice(ab, null, "PNP0C0C") orelse return error.NotFound;
    try testing.expectEqual(_namespace.nameOf("KID2"), @as(*Node, @ptrCast(@alignCast(button))).name);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}
