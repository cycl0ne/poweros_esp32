// SPDX-License-Identifier: MPL-2.0
//! The host bridges, the start's last step before it says it is done:
//! each PCI Express or PCI host bridge there handed over as a PCI part,
//! labelled with its path - its configuration space the first segment's,
//! from its first bus on; what its `_OSC` grants, asked first as a query
//! for every control and then for the capability structure alone; its
//! lines as its `_PRT` routes them, through link devices, and as those
//! of the bridges below it route theirs, each for its secondary bus; and
//! the windows of its `_CRS`. One of another segment without its
//! configuration space; one not there, and a device of another kind,
//! passed over.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const utility = sdk.utility;
const TagItem = utility.TagItem;
const acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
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
const dword = aml.dword;
const nameOf = aml.nameOf;
const ZERO = aml.ZERO;
const ONE = aml.ONE;

/// PNP0A08, PNP0A03 and PNP0C0F, as EISAID () compresses them.
const EXPRESS = dword(0x080A_D041);
const CONVENTIONAL = dword(0x030A_D041);
const LINK_ID = dword(0x0F0C_D041);

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

/// A `_PRT` entry: the device, its line 0 to 3, where it goes, and which.
fn entry(comptime address: u32, comptime pin: anytype, comptime source: anytype, comptime index: anytype) []const u8 {
    return aml.package(4, code(.{ dword(address), pin, source, index }));
}

/// PCI0's `_CRS`: its buses, the ports it takes for itself, its ports,
/// the screen's memory below the first MiB, its memory below 4 GiB and
/// above.
const WINDOWS = [_]u8{
    // WordBusNumber: 0 to 0xFF.
    0x88, 0x0D, 0x00, 0x02, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x01,
    // IO: the configuration ports, its own.
    0x47, 0x01, 0xF8, 0x0C, 0xF8, 0x0C, 0x01, 0x08,
    // WordIO: 0x1000 to 0xFFFF.
    0x88, 0x0D, 0x00, 0x01, 0x0C, 0x03, 0x00, 0x00,
    0x00, 0x10, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0xF0,
    // DWordMemory: 0xA0000 to 0xBFFFF.
    0x87, 0x17, 0x00, 0x00, 0x0C, 0x03, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x0A, 0x00, 0xFF, 0xFF, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x02, 0x00,
    // DWordMemory: 0xC0000000 to 0xFEBFFFFF.
    0x87, 0x17, 0x00, 0x00, 0x0C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xC0,
    0xFF, 0xFF, 0xBF, 0xFE, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xC0, 0x3E,
    // QWordMemory: 32 GiB from 32 GiB.
    0x8A, 0x2B, 0x00, 0x00,
    0x0C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00,
    0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x00, 0x79, 0x00,
};

/// A link device's `_CRS`: Interrupt (ResourceConsumer, Level,
/// ActiveHigh, Shared) {0x16}.
const LINK_LINE = [_]u8{ 0x89, 0x06, 0x00, 0x09, 0x01, 0x16, 0x00, 0x00, 0x00, 0x79, 0x00 };
const LINK_OFF = [_]u8{ 0x89, 0x06, 0x00, 0x09, 0x01, 0x17, 0x00, 0x00, 0x00, 0x79, 0x00 };

/// An `_OSC` that keeps the controls a query asks for in `query`, those
/// a request asks for in `request`, and offers of them what `mask` has.
fn osc(comptime query: []const u8, comptime request: []const u8, comptime mask: u8) []const u8 {
    return aml.method("_OSC", 4, code(.{
        aml.CREATE_DWORD_FIELD,                                                                                   aml.ARG3,                                                      ZERO,       name("CDW1"),
        aml.CREATE_DWORD_FIELD,                                                                                   aml.ARG3,                                                      byte(8),    name("CDW3"),
        aml.ifThen(code(.{ aml.AND, name("CDW1"), ONE, ZERO }), code(.{ aml.STORE, name("CDW3"), name(query) })), aml.orElse(code(.{ aml.STORE, name("CDW3"), name(request) })), aml.AND,    name("CDW3"),
        byte(mask),                                                                                               name("CDW3"),                                                  aml.RETURN, aml.ARG3,
    }));
}

const bridges = aml.table("DSDT", 2, code(.{
    nameOf("OSQ0", ZERO),
    nameOf("OSR0", ZERO),
    nameOf("OSQ1", ZERO),
    nameOf("OSR1", ZERO),
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        // A PCI Express bridge that is a PCI one as well, at bus 0: its
        // _OSC offers what QEMU's does.
        device("PCI0", code(.{
            nameOf("_HID", EXPRESS),
            nameOf("_CID", CONVENTIONAL),
            nameOf("_CRS", aml.buffer(byte(WINDOWS.len), &WINDOWS)),
            osc("\\OSQ0", "\\OSR0", 0x1E),
            nameOf("_PRT", aml.package(5, code(.{
                entry(0x0002_FFFF, ZERO, ZERO, byte(0x10)),
                entry(0x0002_FFFF, ONE, name("LNKA"), ZERO),
                // Through a link device that is not there; a line past
                // INTD.
                entry(0x0003_FFFF, ZERO, name("LNKB"), ZERO),
                entry(0x001C_FFFF, ZERO, ZERO, byte(0x14)),
                entry(0x0005_FFFF, byte(4), ZERO, byte(0x11)),
            }))),
            // A root port, on bus 3, with a switch's port below it, on
            // bus 4; and a device the configuration space has no bridge
            // at.
            device("RP01", code(.{
                nameOf("_ADR", dword(0x001C_0000)),
                nameOf("_PRT", aml.package(2, code(.{
                    entry(0x0000_FFFF, ZERO, ZERO, byte(0x20)),
                    entry(0x0000_FFFF, ONE, ZERO, byte(0x21)),
                }))),
                device("SW01", code(.{
                    nameOf("_ADR", ZERO),
                    nameOf("_PRT", aml.package(1, code(.{entry(0x0000_FFFF, ZERO, ZERO, byte(0x28))}))),
                })),
            })),
            device("RP02", code(.{
                nameOf("_ADR", dword(0x001C_0001)),
                nameOf("_PRT", aml.package(1, code(.{entry(0x0000_FFFF, ZERO, ZERO, byte(0x30))}))),
            })),
        })),
        device("LNKA", code(.{ nameOf("_HID", LINK_ID), nameOf("_CRS", aml.buffer(byte(LINK_LINE.len), &LINK_LINE)) })),
        device("LNKB", code(.{
            nameOf("_HID", LINK_ID),
            aml.method("_STA", 0, code(.{ aml.RETURN, ZERO })),
            nameOf("_CRS", aml.buffer(byte(LINK_OFF.len), &LINK_OFF)),
        })),
        // A PCI one by its name, whose first bus a method answers, and
        // whose _OSC offers nothing the system takes.
        device("PCI1", code(.{
            nameOf("_HID", text("PNP0A03")),
            aml.method("_BBN", 0, code(.{ aml.RETURN, byte(0x80) })),
            osc("\\OSQ1", "\\OSR1", 0x0E),
        })),
        // One of another segment.
        device("PCI2", code(.{ nameOf("_HID", EXPRESS), nameOf("_SEG", ONE) })),
        // Not there.
        device("PCI3", code(.{ nameOf("_HID", EXPRESS), aml.method("_STA", 0, code(.{ aml.RETURN, ZERO })) })),
        // Not a bridge.
        device("PWRB", code(.{nameOf("_HID", text("PNP0C0C"))})),
    })),
}));

/// The root port's and the switch port's configuration space: a vendor,
/// a bridge's header, and the secondary bus.
fn bridgesInSpace(test_machine: *TestMachine) !void {
    const space = hardware_acpi.SPACE_PCI_CONFIG;
    const ports = [_]struct { function: u32, vendor: u16, secondary: u8 }{
        .{ .function = 0x00_1C_00, .vendor = 0x1022, .secondary = 3 },
        .{ .function = 0x03_00_00, .vendor = 0x10B5, .secondary = 4 },
    };
    for (ports) |port| {
        try test_machine.pokeAt(space, port.function, 0x00, @truncate(port.vendor));
        try test_machine.pokeAt(space, port.function, 0x01, @truncate(port.vendor >> 8));
        try test_machine.pokeAt(space, port.function, 0x0E, 0x01);
        try test_machine.pokeAt(space, port.function, 0x19, port.secondary);
    }
}

/// What the first item of `tag` in `tags` holds; null where it has none.
fn dataOf(tags: [*]const TagItem, tag: utility.Tag) ?usize {
    var at: usize = 0;
    while (tags[at].tag != utility.TAG_DONE) : (at += 1) {
        if (tags[at].tag == tag) return tags[at].data;
    }
    return null;
}

fn labelOf(tags: [*]const TagItem) []const u8 {
    const label: [*:0]const u8 = @ptrFromInt(dataOf(tags, st.PART_Label) orelse return "");
    return std.mem.span(label);
}

fn routesOf(tags: [*]const TagItem) []const st.PciRoute {
    const routes: [*]const st.PciRoute = @ptrFromInt(dataOf(tags, st.PART_PciRoutes) orelse return &.{});
    return routes[0 .. dataOf(tags, st.PART_PciRouteCount) orelse 0];
}

fn expectRoute(route: st.PciRoute, bus: u8, slot: u8, pin: u8, interrupt: u32) !void {
    try testing.expectEqual(bus, route.bus);
    try testing.expectEqual(slot, route.device);
    try testing.expectEqual(pin, route.pin);
    try testing.expectEqual(interrupt, route.interrupt);
}

test "each host bridge there handed over as a PCI part: its configuration space, its first bus, its grant" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try bridgesInSpace(&test_machine);
    ab.pci_config = 0xE000_0000;
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    try testing.expectEqual(@as(u32, 3), test_machine.part_count);
    for (test_machine.parts[0..3]) |tags| {
        try testing.expectEqual(@as(?usize, st.PARTKIND_PCI), dataOf(tags, st.PART_Kind));
        try testing.expectEqual(@as(?usize, st.CHIP_PCI_ECAM), dataOf(tags, st.PART_Chip));
        try testing.expectEqual(@as(?usize, st.BUS_MEMORY), dataOf(tags, st.PART_Bus));
    }
    // Asked for every control as a query, offered what its mask lets
    // through, and asked for the capability structure alone.
    const first = test_machine.parts[0];
    try testing.expectEqualStrings("\\_SB.PCI0", labelOf(first));
    try testing.expectEqual(@as(?usize, 0xE000_0000), dataOf(first, st.PART_PciConfig));
    try testing.expectEqual(@as(?usize, 0), dataOf(first, st.PART_PciFirstBus));
    try testing.expectEqual(@as(u64, 0xBF), try run.integerAt(ab, "\\OSQ0"));
    try testing.expectEqual(@as(u64, 0x10), try run.integerAt(ab, "\\OSR0"));
    try testing.expectEqual(@as(?usize, st.PCIGRANT_CAPABILITY), dataOf(first, st.PART_PciGrant));
    // Bus 0's configuration space, from bus 0x80 on; offered nothing it
    // takes, so not asked again.
    const second = test_machine.parts[1];
    try testing.expectEqualStrings("\\_SB.PCI1", labelOf(second));
    try testing.expectEqual(@as(?usize, 0xE000_0000), dataOf(second, st.PART_PciConfig));
    try testing.expectEqual(@as(?usize, 0x80), dataOf(second, st.PART_PciFirstBus));
    try testing.expectEqual(@as(u64, 0xBF), try run.integerAt(ab, "\\OSQ1"));
    try testing.expectEqual(@as(u64, 0), try run.integerAt(ab, "\\OSR1"));
    try testing.expectEqual(@as(?usize, 0), dataOf(second, st.PART_PciGrant));
    // The board's part names the first segment's alone; no _OSC grants
    // nothing.
    const third = test_machine.parts[2];
    try testing.expectEqualStrings("\\_SB.PCI2", labelOf(third));
    try testing.expectEqual(@as(?usize, null), dataOf(third, st.PART_PciConfig));
    try testing.expectEqual(@as(?usize, 0), dataOf(third, st.PART_PciGrant));
}

test "a host bridge's lines: its own _PRT's, through a link device, and those of the bridges below it for their buses" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try bridgesInSpace(&test_machine);
    ab.pci_config = 0xE000_0000;
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    const routes = routesOf(test_machine.parts[0]);
    try testing.expectEqual(@as(usize, 6), routes.len);
    try expectRoute(routes[0], 0, 2, 1, 0x10);
    try expectRoute(routes[1], 0, 2, 2, 0x16);
    try expectRoute(routes[2], 0, 0x1C, 1, 0x14);
    try expectRoute(routes[3], 3, 0, 1, 0x20);
    try expectRoute(routes[4], 3, 0, 2, 0x21);
    try expectRoute(routes[5], 4, 0, 1, 0x28);
    // A bridge with no _PRT routes nothing.
    try testing.expectEqual(@as(?usize, null), dataOf(test_machine.parts[1], st.PART_PciRoutes));
}

test "a host bridge's windows: the largest of its memory below 4 GiB, above it, and of its ports, those it takes itself passed over" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    const first = test_machine.parts[0];
    try testing.expectEqual(@as(?usize, 0xC000_0000), dataOf(first, st.PART_PciMem));
    try testing.expectEqual(@as(?usize, 0x3EC0_0000), dataOf(first, st.PART_PciMemSize));
    try testing.expectEqual(@as(?usize, null), dataOf(first, st.PART_PciMemBus));
    try testing.expectEqual(@as(?usize, 0x8_0000_0000), dataOf(first, st.PART_PciPref));
    try testing.expectEqual(@as(?usize, 0x8_0000_0000), dataOf(first, st.PART_PciPrefSize));
    try testing.expectEqual(@as(?usize, 0x1000), dataOf(first, st.PART_PciIo));
    try testing.expectEqual(@as(?usize, 0xF000), dataOf(first, st.PART_PciIoSize));
    try testing.expectEqual(@as(?usize, 0x1000), dataOf(first, st.PART_PciIoBus));
    // Without a _CRS, none.
    try testing.expectEqual(@as(?usize, null), dataOf(test_machine.parts[1], st.PART_PciMem));
    try testing.expectEqual(@as(?usize, null), dataOf(test_machine.parts[1], st.PART_PciIo));
}

test "a bridge whose part could not be added is said, and nothing of it kept" {
    var test_machine: TestMachine = .{ .parts_fail = true };
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try bridgesInSpace(&test_machine);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u32, 0), test_machine.part_count);
    try testing.expect(ab.bridges == null);
}

test "without a configuration space for the board, the parts are handed over without one" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, bridges);
    defer namespace.discard(ab);
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u32, 3), test_machine.part_count);
    for (test_machine.parts[0..3]) |tags| {
        try testing.expectEqual(@as(?usize, null), dataOf(tags, st.PART_PciConfig));
    }
}
