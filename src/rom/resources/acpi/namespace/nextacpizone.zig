// SPDX-License-Identifier: MPL-2.0
//! NextAcpiZone: the namespace's thermal zones gone through, in its
//! order - the ones a device that is not there holds left out, as
//! NextAcpiDevice leaves out what such a device holds.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const _namespace = @import("_namespace.zig");
const Node = _namespace.Node;
const _start = @import("../start/_start.zig");

/// The thermal zone after `old`.
///
/// SYNOPSIS:
/// ```zig
/// fn NextAcpiZone(ab: *AcpiBase, old: ?*acpi.AcpiNode) ?*acpi.AcpiNode
/// ```
///
/// SINCE: 1.10. LVO -60.
///
/// INPUTS:
/// - `old` - the zone the last call answered, or any other node; null to
///   start at the beginning.
///
/// RESULT:
/// The next thermal zone in the namespace's order, or null after the
/// last.
///
/// BEHAVIOR:
/// The namespace's order is NextAcpiDevice's: the order the names were
/// defined in, each name followed by those inside it. A thermal zone is
/// a name that holds a ThermalZone - `\_TZ.TZ01`, or one inside a device
/// under `\_SB`. A zone has no `_STA` of its own and is always there;
/// one inside a device whose `_STA` says it is neither present nor
/// working is passed over with the device, and one inside a device that
/// works without being present is not.
///
/// CONTEXT:
/// - Waits: for the namespace; for the `_STA` of the devices on the way.
/// - Interrupts: no.
/// - Locks: takes the namespace for itself, given up while a method
///   sleeps.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The node is the resource's and stays where it is for as long as the
/// system runs.
///
/// NOTES:
/// What a zone says of itself is read with EvaluateAcpi: its temperature
/// (`_TMP`), its hot and critical ones (`_HOT`, `_CRT`), how often it
/// wants to be read (`_TZP`), each in its own units. Before StartAcpi
/// the namespace holds the names it starts with alone, and no zone.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `NextAcpiDevice`, `EvaluateAcpi`, `AddAcpiNotify`
///
/// EXAMPLES:
/// ```zig
/// var zone: ?*acpi.AcpiNode = null;
/// while (ab.NextAcpiZone(zone)) |found| : (zone = found) {
///     // a thermal zone the firmware describes
/// }
/// ```
pub fn NextAcpiZone(ab: *AcpiBase, old: ?*acpi.AcpiNode) ?*acpi.AcpiNode {
    ab.machine.lock(ab, false);
    defer ab.machine.unlock(ab);
    const root = ab.root orelse return null;
    const from: *Node = if (old) |given| @ptrCast(@alignCast(given)) else root;
    var at = _namespace.next(root, from);
    while (at) |node| {
        switch (node.kind()) {
            .thermal_zone => return @ptrCast(node),
            .device => {
                const status = _start.statusOf(ab, node, null, null);
                if (status & (acpi.ACPI_STA_PRESENT | acpi.ACPI_STA_FUNCTIONING) == 0) {
                    at = _namespace.after(root, node);
                    continue;
                }
            },
            else => {},
        }
        at = _namespace.next(root, node);
    }
    return null;
}

// --- tests ------------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;
const testmachine = @import("../tests/machine.zig");
const aml = @import("../tests/aml.zig");
const run = @import("../tests/run.zig");

/// A zone where the firmware puts them, one in a device that is there,
/// one in a device that is not, and one in a device that works without
/// being present.
const zones = aml.table("DSDT", 2, aml.code(.{
    aml.pkg(aml.SCOPE, aml.name("\\_TZ") ++ aml.pkg(aml.THERMAL_ZONE, aml.name("TZ01"))),
    aml.pkg(aml.SCOPE, aml.name("\\_SB") ++ aml.code(.{
        aml.pkg(aml.DEVICE, aml.name("DEV1") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.byte(0x0F) })),
            aml.pkg(aml.THERMAL_ZONE, aml.name("TZ02")),
        })),
        aml.pkg(aml.DEVICE, aml.name("DEV2") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.ZERO })),
            aml.pkg(aml.THERMAL_ZONE, aml.name("TZ03")),
        })),
        aml.pkg(aml.DEVICE, aml.name("DEV3") ++ aml.code(.{
            aml.method("_STA", 0, aml.code(.{ aml.RETURN, aml.byte(0x08) })),
            aml.pkg(aml.THERMAL_ZONE, aml.name("TZ04")),
        })),
    })),
}));

test "the thermal zones in the namespace's order, but for one in a device that is not there" {
    var test_machine: testmachine.TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, zones);
    defer _namespace.discard(ab);

    var names: [4]u32 = undefined;
    var count: usize = 0;
    var at: ?*acpi.AcpiNode = null;
    while (NextAcpiZone(ab, at)) |found| : (at = found) {
        names[count] = @as(*Node, @ptrCast(@alignCast(found))).name;
        count += 1;
    }
    try testing.expectEqualSlices(u32, &.{
        _namespace.nameOf("TZ02"), _namespace.nameOf("TZ04"), _namespace.nameOf("TZ01"),
    }, names[0..count]);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}
