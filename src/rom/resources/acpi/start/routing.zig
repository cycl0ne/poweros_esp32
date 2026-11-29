// SPDX-License-Identifier: MPL-2.0
//! Where a host bridge's INTx lines go, as the namespace's `_PRT`s say:
//! the host bridge's own, for the functions on its first bus, and that of
//! each PCI-to-PCI bridge described below it - a device with an `_ADR` -
//! for the functions on the bridge's secondary bus, which the bridge's
//! configuration space says: a root port's, a switch's ports'. A device
//! that the configuration space does not show to be a bridge, or whose
//! secondary bus is not set, is passed over with what is below it.
//!
//! **An entry** of a `_PRT` is a package of four: the device, in the
//! high word of an address whose low word means each of its functions;
//! its line, 0 to 3 for INTA to INTD; where the line goes - a link device
//! (PNP0C0F), by its name or a reference to it, or 0; and, for 0, the
//! interrupt itself, for a link device which of its resources the
//! interrupt is. A link device's interrupt is the first number of that
//! resource of its `_CRS`, read once for all the entries that name it;
//! one that is not there (`_STA`), or whose interrupt is 0, routes
//! nothing - one would be chosen from its `_PRS` and set with its `_SRS`,
//! which is not done. Its trigger and polarity are not kept: the line is
//! taken as the machine takes that interrupt (PciRoute).
//!
//! The entries are what the `_PRT`s answer after `\_PIC(1)`, which the
//! start has run: the I/O APICs' interrupts. They become `PciRoute`s - a
//! bus, a device, a line 1 to 4 and an interrupt - in a block of the
//! resource's that the bridge's record keeps for as long as the machine
//! runs. An entry that is no such package, or names a device above 31 or
//! a line above 3, is passed over.

const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
const hardware_acpi = sdk.hardware.acpi;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const object = @import("../object/_object.zig");
const Object = object.Object;
const interpreter = @import("../interpreter/_interpreter.zig");
const Reader = @import("../aml/_aml.zig").Reader;
const resourcesOf = @import("../template/getacpiresources.zig").resourcesOf;
const _start = @import("_start.zig");
const integerOf = @import("bridges.zig").integerOf;

/// The most entries a host bridge's routes keep, below it all; the rest
/// are said and passed over.
const MOST_ROUTES = 512;
/// The most link devices whose interrupt is kept while the entries are
/// read.
const MOST_LINKS = 16;
/// How deep below the host bridge bridges are looked for.
const MOST_DEPTH = 8;

/// A function's configuration space: its vendor's id (the low half of
/// the first word), its header's type (the third byte of the fourth
/// word, a bridge's 1) and a bridge's bus numbers (the primary, the
/// secondary, the subordinate).
const CONFIG_ID = 0x00;
const CONFIG_HEADER = 0x0C;
const CONFIG_BUSES = 0x18;
const HEADER_BRIDGE = 0x01;

/// A host bridge's routes: `count` of them, in a block of the resource's.
pub const Routes = struct {
    entries: ?[*]st.PciRoute = null,
    count: u32 = 0,

    /// The block given back.
    pub fn free(routes: *Routes, ab: *AcpiBase) void {
        const entries = routes.entries orelse return;
        machine.freeBytes(ab, @ptrCast(entries), routes.count * @sizeOf(st.PciRoute));
        routes.* = .{};
    }
};

/// A link device, and its interrupt as it was read.
const Link = struct {
    node: *Node,
    interrupt: u32,
};

/// The entries as they are gathered, and the link devices read.
const Gather = struct {
    ab: *AcpiBase,
    watch: ?*const _start.Watch,
    counts: *_start.Counts,
    /// The host bridge's segment, whose configuration space says where
    /// the bridges below it are.
    segment: u16,
    into: [*]st.PciRoute,
    count: u32 = 0,
    full: bool = false,
    links: [MOST_LINKS]Link = undefined,
    link_count: u32 = 0,
};

/// The routes of the host bridge `host`, at `path`, of segment `segment`
/// and whose first bus is `first_bus`: its `_PRT`'s and those of the
/// bridges below it. None where it has none, or without memory.
pub fn routesOf(ab: *AcpiBase, watch: ?*const _start.Watch, host: *Node, path: [*:0]const u8, segment: u16, first_bus: u8, counts: *_start.Counts) Routes {
    const bytes = MOST_ROUTES * @sizeOf(st.PciRoute);
    const block = machine.allocBytes(ab, bytes) orelse return .{};
    defer machine.freeBytes(ab, block, bytes);
    var gather: Gather = .{ .ab = ab, .watch = watch, .counts = counts, .segment = segment, .into = @ptrCast(@alignCast(block)) };
    table(&gather, host, first_bus);
    below(&gather, host, first_bus, 0);
    if (gather.full) {
        machine.log(ab, exec.LOG_WARNING, "the host bridge %s: more than %u of its lines routed, the rest passed over\n", .{ path, @as(u32, MOST_ROUTES) });
    }
    if (gather.count == 0) return .{};
    const kept_bytes = gather.count * @sizeOf(st.PciRoute);
    const kept = machine.allocBytes(ab, kept_bytes) orelse return .{};
    @memcpy(kept[0..kept_bytes], block[0..kept_bytes]);
    return .{ .entries = @ptrCast(@alignCast(kept)), .count = gather.count };
}

/// The bridges described below `scope`, whose functions are on `bus`:
/// each one's `_PRT` read for its secondary bus, and those below it in
/// turn.
fn below(gather: *Gather, scope: *Node, bus: u8, depth: u32) void {
    if (depth == MOST_DEPTH) return;
    var at = scope.first;
    while (at) |node| : (at = node.next) {
        if (node.kind() != .device) continue;
        const address = integerOf(gather.ab, gather.watch, node, "_ADR", gather.counts) orelse continue;
        const device = address >> 16 & 0xFFFF;
        const function = address & 0xFFFF;
        if (device > 31 or function > 7) continue;
        const secondary = secondaryOf(gather.ab, .{ .segment = gather.segment, .bus = bus, .device = @intCast(device), .function = @intCast(function) }) orelse continue;
        table(gather, node, secondary);
        below(gather, node, secondary, depth + 1);
    }
}

/// The secondary bus of the function `at`; null where it is no bridge,
/// or its secondary bus is not set beyond its own.
pub fn secondaryOf(ab: *AcpiBase, at: machine.Pci) ?u8 {
    if (!there(ab, at)) return null;
    const header = configWord(ab, at, CONFIG_HEADER) orelse return null;
    if (header >> 16 & 0x7F != HEADER_BRIDGE) return null;
    const buses = configWord(ab, at, CONFIG_BUSES) orelse return null;
    const secondary: u8 = @truncate(buses >> 8);
    if (secondary <= at.bus) return null;
    return secondary;
}

/// Whether there is a function at `at`: one whose vendor reads as
/// neither all ones nor 0.
pub fn there(ab: *AcpiBase, at: machine.Pci) bool {
    const id = configWord(ab, at, CONFIG_ID) orelse return false;
    const vendor = id & 0xFFFF;
    return vendor != 0xFFFF and vendor != 0;
}

/// The word at `offset` of the configuration space of the function `at`;
/// null where the machine cannot reach it - a segment other than the
/// one the board's PCI part names.
pub fn configWord(ab: *AcpiBase, at: machine.Pci, offset: u64) ?u32 {
    var value: u64 = 0;
    const request: machine.Access = .{
        .space = hardware_acpi.SPACE_PCI_CONFIG,
        .address = offset,
        .width = 4,
        .write = false,
        .pci = at,
    };
    if (!ab.machine.access(ab, &request, &value)) return null;
    return @truncate(value);
}

/// The `_PRT` of `node`, for the functions on `bus`, gathered.
fn table(gather: *Gather, node: *Node, bus: u8) void {
    const prt = _start.childOf(node, "_PRT") orelse return;
    const answer = _start.evaluate(gather.ab, gather.watch, prt, &.{}) catch {
        gather.counts.failed += 1;
        return;
    };
    defer interpreter.release(gather.ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return,
    };
    const entries = switch (held.value) {
        .package => |package| package,
        else => return,
    };
    for (entries.elements[0..entries.count]) |element| {
        const route = routeOf(gather, node, bus, element) orelse continue;
        if (gather.count == MOST_ROUTES) {
            gather.full = true;
            return;
        }
        gather.into[gather.count] = route;
        gather.count += 1;
    }
}

/// The route an entry of the `_PRT` of `scope` gives, for a device on
/// `bus`; null where it gives none (see the top of the file).
fn routeOf(gather: *Gather, scope: *Node, bus: u8, element: ?*Object) ?st.PciRoute {
    const held = element orelse return null;
    const entry = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (entry.count != 4) return null;
    const address = _start.elementInteger(entry.elements[0]) orelse return null;
    const pin = _start.elementInteger(entry.elements[1]) orelse return null;
    const index = _start.elementInteger(entry.elements[3]) orelse return null;
    const device = address >> 16 & 0xFFFF;
    if (device > 31 or pin > 3) return null;
    const source = entry.elements[2];
    const interrupt: u64 = if (linkOf(gather.ab, scope, source)) |link|
        linkInterrupt(gather, link, index)
    else if ((_start.elementInteger(source) orelse 1) == 0)
        index
    else
        return null;
    if (interrupt == 0 or interrupt > 0xFFFF_FFFF) return null;
    return .{ .bus = bus, .device = @intCast(device), .pin = @intCast(pin + 1), .interrupt = @intCast(interrupt) };
}

/// The link device an entry's third element names - by its name, as a
/// reference, or as a string - looked for from `scope`; null where it
/// names none.
fn linkOf(ab: *AcpiBase, scope: *Node, element: ?*Object) ?*Node {
    const held = element orelse return null;
    switch (held.value) {
        .name => |name| {
            var reader = Reader.of(name.path[0..name.length], 0);
            const path = reader.name() orelse return null;
            return namespace.find(ab, name.scope, path, .search);
        },
        .reference => |reference| return switch (reference) {
            .node => |node| namespace.target(node),
            else => null,
        },
        .string => |chars| {
            const text = chars.slice();
            var bytes: [namespace.PATH_ROOM]u8 = undefined;
            if (text.len >= bytes.len) return null;
            @memcpy(bytes[0..text.len], text);
            bytes[text.len] = 0;
            var parsed: namespace.TextPath = undefined;
            if (!namespace.parseText(@ptrCast(&bytes), &parsed)) return null;
            return namespace.find(ab, scope, parsed.path, .search);
        },
        else => return null,
    }
}

/// The interrupt of the link device `link`'s resource `index`: 0 where it
/// is not there or has none. Read once, for the first resource, however
/// many entries name it.
fn linkInterrupt(gather: *Gather, link: *Node, index: u64) u64 {
    if (index == 0) {
        for (gather.links[0..gather.link_count]) |known| {
            if (known.node == link) return known.interrupt;
        }
    }
    var interrupt: u32 = 0;
    const status = _start.statusOf(gather.ab, link, gather.watch, gather.counts);
    if (status & acpi.ACPI_STA_PRESENT != 0) interrupt = currentOf(gather.ab, link, index);
    if (index == 0 and gather.link_count < MOST_LINKS) {
        gather.links[gather.link_count] = .{ .node = link, .interrupt = interrupt };
        gather.link_count += 1;
    }
    return interrupt;
}

/// The first number of the resource `index` of `link`'s `_CRS`, where
/// that is an interrupt; 0 otherwise.
fn currentOf(ab: *AcpiBase, link: *Node, index: u64) u32 {
    var reason: u32 = acpi.ACPIERR_OK;
    const resources = resourcesOf(ab, link, &reason) orelse return 0;
    defer machine.freeBytes(ab, @ptrCast(resources), resources.size);
    if (index >= resources.count) return 0;
    const resource = resources.items[@intCast(index)];
    if (resource.kind != acpi.ACPI_RES_INTERRUPT or resource.data.interrupt.count == 0) return 0;
    return resource.data.interrupt.numbers[0];
}
