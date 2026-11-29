// SPDX-License-Identifier: MPL-2.0
//! The host bridges the namespace describes, handed to the board's list
//! of parts as the start ends: each device that names itself a PCI
//! Express or a PCI host bridge (PNP0A08, PNP0A03, by its `_HID` or a
//! `_CID`) and is there (`_STA`) becomes a PCI part of the ECAM kind,
//! labelled with its path, which says:
//! - its configuration space: where the board's PCI part says the first
//!   segment's is (`ab.pci_config`), which is bus 0's, and its first bus
//!   - the first of the bus numbers its `_CRS` gives it, or its `_BBN`.
//!   A bridge of another segment (`_SEG`) has its part without the
//!   configuration space, since the board's part names the first
//!   segment's alone;
//! - what its `_OSC` grants (grant.zig) and where its lines go
//!   (routing.zig);
//! - its windows, of its `_CRS`'s ranges that it gives those below it:
//!   the largest of memory below 4 GiB and above the first MiB, the
//!   largest above 4 GiB as its prefetchable one, and the largest of
//!   ports - each where the processor reaches it, and where it is on the
//!   bus where those differ, as a board writes them for its PCI part.
//!
//! The USB controllers below it whose sockets are described follow it
//! as parts of their own (sockets.zig).
//!
//! Each bridge's tag list, the path its part is labelled with and its
//! routes are a record of the resource's memory, kept for as long as the
//! machine runs - a part's tags are read for as long as that -, on a
//! chain in the base, which the namespace's discard gives back
//! (`forget`).

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const acpi = sdk.resources.acpi;
const st = sdk.expansion.systemtags;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const identifies = @import("../namespace/nextacpidevice.zig").identifies;
const resourcesOf = @import("../template/getacpiresources.zig").resourcesOf;
const _start = @import("_start.zig");
const grant = @import("grant.zig");
const routing = @import("routing.zig");
const sockets = @import("sockets.zig");

/// A PCI Express host bridge, and a PCI one.
const EXPRESS_ID = "PNP0A08";
const PCI_ID = "PNP0A03";
/// The name its part goes by: the chip's, as the board's own PCI part
/// names it.
const CHIP_NAME = "pcie-ecam";
/// The last bus a segment has.
const LAST_BUS = 0xFF;
/// Where memory windows may be: above the first MiB, which a PC keeps
/// for itself, and below 4 GiB - or above it, for the prefetchable one.
const FIRST_MIB: u64 = 1 << 20;
const FOUR_GIB: u64 = 1 << 32;
/// Room for every tag a part may have, once each.
const MOST_TAGS = 20;

/// One host bridge's part: its tag list, the path it is labelled with,
/// its routes, and the next bridge's record.
pub const Bridge = extern struct {
    tags: [MOST_TAGS]TagItem,
    path: [namespace.PATH_ROOM]u8,
    routes: ?[*]st.PciRoute,
    route_count: u32,
    next: ?*Bridge,
};

/// Each host bridge there handed over as a part, in the namespace's
/// order. The namespace is held.
pub fn hand(ab: *AcpiBase, watch: ?*const _start.Watch, root: *Node, counts: *_start.Counts) void {
    var at: ?*Node = root;
    while (at) |node| : (at = namespace.next(root, node)) {
        if (node.kind() != .device) continue;
        if (!identifies(ab, node, EXPRESS_ID) and !identifies(ab, node, PCI_ID)) continue;
        const status = _start.statusOf(ab, node, watch, counts);
        if (status & acpi.ACPI_STA_PRESENT == 0) continue;
        handOne(ab, watch, node, counts);
    }
}

/// A window: where the processor reaches it, where it is on the bus,
/// and how many bytes or ports.
const Window = struct {
    cpu: u64 = 0,
    bus: u64 = 0,
    size: u64 = 0,
};

/// What a host bridge's `_CRS` says: its first bus, and its windows.
const Described = struct {
    first_bus: ?u64 = null,
    mem: Window = .{},
    pref: Window = .{},
    io: Window = .{},
};

/// `node`'s part made and handed over, its record kept; said either way.
fn handOne(ab: *AcpiBase, watch: ?*const _start.Watch, node: *Node, counts: *_start.Counts) void {
    const memory = machine.allocBytes(ab, @sizeOf(Bridge)) orelse return;
    const bridge: *Bridge = @ptrCast(@alignCast(memory));
    bridge.* = .{ .tags = undefined, .path = undefined, .routes = null, .route_count = 0, .next = null };
    bridge.path[0] = 0;
    _ = namespace.pathOf(node, &bridge.path);
    const path: [*:0]const u8 = @ptrCast(&bridge.path);
    const segment = integerOf(ab, watch, node, "_SEG", counts) orelse 0;
    const described = describedOf(ab, node);
    const first_bus = described.first_bus orelse integerOf(ab, watch, node, "_BBN", counts) orelse 0;
    const config: usize = if (segment == 0 and first_bus <= LAST_BUS) ab.pci_config else 0;
    const granted = grant.askBridge(ab, watch, node, path, counts);
    const on_segment: ?u16 = if (segment <= 0xFFFF) @intCast(segment) else null;
    const walked = on_segment != null and first_bus <= LAST_BUS;
    var routes: routing.Routes = if (walked) routing.routesOf(ab, watch, node, path, on_segment.?, @intCast(first_bus), counts) else .{};

    var tags: Tags = .{ .into = &bridge.tags };
    tags.put(st.PART_Kind, st.PARTKIND_PCI);
    tags.put(st.PART_Chip, st.CHIP_PCI_ECAM);
    tags.put(st.PART_ChipName, @intFromPtr(CHIP_NAME));
    tags.put(st.PART_Bus, st.BUS_MEMORY);
    if (config != 0) tags.put(st.PART_PciConfig, config);
    tags.put(st.PART_PciFirstBus, @intCast(first_bus & LAST_BUS));
    tags.put(st.PART_PciGrant, granted);
    if (routes.entries) |entries| {
        tags.put(st.PART_PciRoutes, @intFromPtr(entries));
        tags.put(st.PART_PciRouteCount, routes.count);
    }
    tags.window(st.PART_PciMem, st.PART_PciMemSize, st.PART_PciMemBus, described.mem);
    tags.window(st.PART_PciPref, st.PART_PciPrefSize, st.PART_PciPrefBus, described.pref);
    if (described.io.size != 0) {
        tags.put(st.PART_PciIo, @intCast(described.io.cpu));
        tags.put(st.PART_PciIoSize, @intCast(described.io.size));
        tags.put(st.PART_PciIoBus, @intCast(described.io.bus));
    }
    tags.put(st.PART_Label, @intFromPtr(path));
    tags.put(utility.TAG_DONE, 0);

    if (!ab.machine.addPart(ab, &bridge.tags)) {
        machine.log(ab, exec.LOG_WARNING, "the host bridge %s: no part for it\n", .{path});
        routes.free(ab);
        machine.freeBytes(ab, memory, @sizeOf(Bridge));
        return;
    }
    bridge.routes = routes.entries;
    bridge.route_count = routes.count;
    bridge.next = ab.bridges;
    ab.bridges = bridge;
    if (config != 0) {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: a PCI part, its configuration space at 0x%lx, from bus %lu\n", .{ path, @as(u64, config), first_bus });
    } else {
        machine.log(ab, exec.LOG_INFO, "the host bridge %s: a PCI part, without its configuration space (segment %lu, bus %lu)\n", .{ path, segment, first_bus });
    }
    machine.log(ab, exec.LOG_INFO, "the host bridge %s: %u of its lines routed; memory 0x%lx (0x%lx), above 4 GiB 0x%lx (0x%lx), ports 0x%lx (0x%lx)\n", .{
        path,               routes.count,
        described.mem.cpu,  described.mem.size,
        described.pref.cpu, described.pref.size,
        described.io.cpu,   described.io.size,
    });
    if (walked) sockets.hand(ab, watch, node, on_segment.?, @intCast(first_bus), counts);
}

/// A part's tag list as it is written.
const Tags = struct {
    into: *[MOST_TAGS]TagItem,
    count: usize = 0,

    fn put(tags: *Tags, tag: utility.Tag, data: usize) void {
        tags.into[tags.count] = .{ .tag = tag, .data = data };
        tags.count += 1;
    }

    /// A memory window's tags, where it has one: where the processor
    /// reaches it, its size, and where it is on the bus where that is
    /// elsewhere.
    fn window(tags: *Tags, comptime at: utility.Tag, comptime size: utility.Tag, comptime on_bus: utility.Tag, given: Window) void {
        if (given.size == 0) return;
        tags.put(at, @intCast(given.cpu));
        tags.put(size, @intCast(given.size));
        if (given.bus != given.cpu) tags.put(on_bus, @intCast(given.bus));
    }
};

/// What `node`'s `_CRS` says of it (see the top of the file); nothing
/// where it has none.
fn describedOf(ab: *AcpiBase, node: *Node) Described {
    var described: Described = .{};
    var reason: u32 = acpi.ACPIERR_OK;
    const resources = resourcesOf(ab, node, &reason) orelse return described;
    defer machine.freeBytes(ab, @ptrCast(resources), resources.size);
    for (resources.items[0..resources.count]) |resource| {
        const range = resource.data.range;
        switch (resource.kind) {
            acpi.ACPI_RES_BUS => {
                if (described.first_bus == null) described.first_bus = range.minimum;
            },
            acpi.ACPI_RES_MEMORY, acpi.ACPI_RES_IO => {
                if (resource.flags & acpi.ACPI_RESF_PRODUCER == 0 or range.length == 0) continue;
                const window: Window = .{ .cpu = range.minimum +% range.translation, .bus = range.minimum, .size = range.length };
                if (resource.kind == acpi.ACPI_RES_IO) {
                    keepLarger(&described.io, window);
                } else if (window.cpu >= FOUR_GIB) {
                    keepLarger(&described.pref, window);
                } else if (window.cpu >= FIRST_MIB and window.size <= FOUR_GIB - window.cpu) {
                    keepLarger(&described.mem, window);
                }
            },
            else => {},
        }
    }
    return described;
}

fn keepLarger(kept: *Window, window: Window) void {
    if (window.size > kept.size) kept.* = window;
}

/// The integer `name` under `scope` is or answers; null where it has no
/// such name or that is no integer.
pub fn integerOf(ab: *AcpiBase, watch: ?*const _start.Watch, scope: *Node, comptime name: *const [4]u8, counts: *_start.Counts) ?u64 {
    const node = _start.childOf(scope, name) orelse return null;
    const answer = _start.evaluate(ab, watch, node, &.{}) catch {
        counts.failed += 1;
        return null;
    };
    defer interpreter.release(ab, answer);
    return _start.integerIn(answer);
}

/// Every bridge's record given back, its routes with it: the namespace's
/// discard's, on a machine whose parts go with it - the host tests' and
/// the tool's.
pub fn forget(ab: *AcpiBase) void {
    var at = ab.bridges;
    while (at) |bridge| {
        at = bridge.next;
        var routes: routing.Routes = .{ .entries = bridge.routes, .count = bridge.route_count };
        routes.free(ab);
        machine.freeBytes(ab, @ptrCast(bridge), @sizeOf(Bridge));
    }
    ab.bridges = null;
}
