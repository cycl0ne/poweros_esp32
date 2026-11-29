// SPDX-License-Identifier: MIT
//! Host tests of a function's line by its host bridge's routes
//! (host/routes.zig): its own entry, or the bridge's above it with the
//! line rotated, up to the host bridge's bus; and of routes that arrive
//! after the walk, which move each function's line they put elsewhere
//! with its servers on exec's chains, AddPCIIntServer and
//! RemPCIIntServer finding them there. The parts a host bridge is made
//! from, and those that describe it later, read through utility.library
//! (host/_host.zig's `take`, `describes`).

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const exec = sdk.exec;
const pci = sdk.pci;
const st = sdk.expansion.systemtags;
const TagItem = sdk.utility.TagItem;
const host_rom = @import("host_rom");
const kexec = host_rom.exec;
const _host = @import("../host/_host.zig");
const routes = @import("../host/routes.zig");
const AddPCIIntServer = @import("../interrupt/addpciintserver.zig").AddPCIIntServer;
const RemPCIIntServer = @import("../interrupt/rempciintserver.zig").RemPCIIntServer;

/// A root port at device 0x1C on bus 0, its bus 3; behind it a switch's
/// port at device 0, its bus 4.
const table = [_]st.PciRoute{
    .{ .bus = 0, .device = 2, .pin = 1, .interrupt = 16 },
    .{ .bus = 0, .device = 0x1C, .pin = 1, .interrupt = 20 },
    .{ .bus = 0, .device = 0x1C, .pin = 2, .interrupt = 21 },
    .{ .bus = 3, .device = 0, .pin = 1, .interrupt = 32 },
};

test "a function's line by the routes: its own entry, or the bridge's above it with the line rotated, up to the host bridge's bus" {
    var host: _host.Host = .{ .sys = undefined, .chip = .ecam, .segment = 0, .routes = &table };
    var port: pci.PCIDevice = .{ .bus = 0, .device = 0x1C, .interrupt_pin = 1 };
    var switch_port: pci.PCIDevice = .{ .bus = 3, .device = 0, .interrupt_pin = 1, .parent = &port };

    // On the host bridge's bus, by its own entry.
    const nic: pci.PCIDevice = .{ .bus = 0, .device = 2, .interrupt_pin = 1 };
    try testing.expectEqual(@as(?u32, 16), routes.routedLine(&host, &nic));
    // Behind the root port, by the entry for bus 3; its INTB by the
    // port's INTB, device 0 rotating nothing.
    const disk: pci.PCIDevice = .{ .bus = 3, .device = 0, .interrupt_pin = 1, .parent = &port };
    try testing.expectEqual(@as(?u32, 32), routes.routedLine(&host, &disk));
    const second: pci.PCIDevice = .{ .bus = 3, .device = 0, .function = 1, .interrupt_pin = 2, .parent = &port };
    try testing.expectEqual(@as(?u32, 21), routes.routedLine(&host, &second));
    // Device 1 behind the switch's port: INTA is INTB there, and the
    // root port's INTB above that.
    const deep: pci.PCIDevice = .{ .bus = 4, .device = 1, .interrupt_pin = 1, .parent = &switch_port };
    try testing.expectEqual(@as(?u32, 21), routes.routedLine(&host, &deep));
    // A line no entry names up to the host bridge's bus, and none at all.
    const stray: pci.PCIDevice = .{ .bus = 0, .device = 5, .interrupt_pin = 1 };
    try testing.expectEqual(@as(?u32, null), routes.routedLine(&host, &stray));
    const quiet: pci.PCIDevice = .{ .bus = 0, .device = 2, .interrupt_pin = 0 };
    try testing.expectEqual(@as(?u32, null), routes.routedLine(&host, &quiet));
    // Without routes, nothing is routed.
    host.routes = &.{};
    try testing.expectEqual(@as(?u32, null), routes.routedLine(&host, &nic));
}

fn countServer(_: ?*anyopaque, _: u32) callconv(.c) u32 {
    return 0;
}

fn onChain(number: u32, server: *exec.Interrupt) bool {
    var at = kexec.SysBase.int_vects[number].servers.head;
    while (at) |node| : (at = node.succ) {
        if (node == &server.node) return true;
        if (node.succ == null) break;
    }
    return false;
}

test "routes that arrive after the walk move a line's servers to where they route it, and the server comes off the line it is on" {
    try kexec.setUp();
    defer kexec.deinit();
    var host: _host.Host = .{ .sys = kexec.SysBase.iface(), .chip = .ecam, .segment = 0 };
    var entries = [_]_host.Entry{
        .{ .device = .{ .bus = 0, .device = 2, .interrupt_pin = 1, .interrupt = 5 }, .host = &host, .root_pin = 1 },
        .{ .device = .{ .bus = 0, .device = 3, .interrupt_pin = 1, .interrupt = 6 }, .host = &host, .root_pin = 1 },
    };
    host.entries = &entries;
    var server: exec.Interrupt = .{ .node = .{ .type = .interrupt, .name = "test" }, .code = @ptrCast(&countServer) };
    var other: exec.Interrupt = .{ .node = .{ .type = .interrupt, .name = "other" }, .code = @ptrCast(&countServer) };
    var third: exec.Interrupt = .{ .node = .{ .type = .interrupt, .name = "third" }, .code = @ptrCast(&countServer) };
    try testing.expect(AddPCIIntServer(undefined, &entries[0].device, &server));
    try testing.expect(AddPCIIntServer(undefined, &entries[0].device, &other));
    // Two servers are all a line takes.
    try testing.expect(!AddPCIIntServer(undefined, &entries[0].device, &third));
    try testing.expect(onChain(5, &server) and onChain(5, &other));

    // Device 2's line is routed elsewhere, device 3's where it is.
    const arrived = [_]st.PciRoute{
        .{ .bus = 0, .device = 2, .pin = 1, .interrupt = 7 },
        .{ .bus = 0, .device = 3, .pin = 1, .interrupt = 6 },
    };
    host.routes = &arrived;
    try testing.expectEqual(@as(u32, 1), routes.reroute(&host));
    try testing.expectEqual(@as(u32, 7), entries[0].device.interrupt);
    try testing.expectEqual(@as(u32, 6), entries[1].device.interrupt);
    try testing.expect(!onChain(5, &server) and !onChain(5, &other));
    try testing.expect(onChain(7, &server) and onChain(7, &other));

    // Off the line it is on now; one never put on it is left alone.
    RemPCIIntServer(undefined, &entries[0].device, &server);
    RemPCIIntServer(undefined, &entries[0].device, &third);
    try testing.expect(!onChain(7, &server));
    try testing.expect(onChain(7, &other));
    try testing.expect(AddPCIIntServer(undefined, &entries[0].device, &third));
    RemPCIIntServer(undefined, &entries[0].device, &other);
    RemPCIIntServer(undefined, &entries[0].device, &third);
    try testing.expect(!onChain(7, &other) and !onChain(7, &third));
    try kexec.expectNoLeaks();
}

test "a part that describes a host bridge: its chip, its configuration space and its first bus; what it says taken, the windows only where there were none" {
    const ub = try host_rom.utility.setUp();
    defer host_rom.utility.tearDown(ub) catch {};
    const uib: *sdk.interface.utility.UtilityBase = @ptrCast(ub);
    var host: _host.Host = .{ .sys = undefined, .chip = .ecam, .segment = 0, .config = 0xE000_0000, .placed = true };
    const board = [_]TagItem{
        .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
        .{ .tag = st.PART_PciConfig, .data = 0xE000_0000 },
        .{ .tag = st.PART_PciGrant, .data = 0 },
        .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
    };
    try testing.expect(!_host.take(uib, &host, &board));
    try testing.expectEqual(@as(u32, 0), host.grant);

    const other_bus = [_]TagItem{
        .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
        .{ .tag = st.PART_PciConfig, .data = 0xE000_0000 },
        .{ .tag = st.PART_PciFirstBus, .data = 0x80 },
        .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
    };
    try testing.expect(!_host.describes(uib, &host, &other_bus));
    const described = [_]TagItem{
        .{ .tag = st.PART_Chip, .data = st.CHIP_PCI_ECAM },
        .{ .tag = st.PART_PciConfig, .data = 0xE000_0000 },
        .{ .tag = st.PART_PciGrant, .data = st.PCIGRANT_CAPABILITY },
        .{ .tag = st.PART_PciRoutes, .data = @intFromPtr(&table) },
        .{ .tag = st.PART_PciRouteCount, .data = table.len },
        .{ .tag = st.PART_PciMem, .data = 0xC000_0000 },
        .{ .tag = st.PART_PciMemSize, .data = 0x3EC0_0000 },
        .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
    };
    try testing.expect(_host.describes(uib, &host, &described));
    try testing.expect(_host.take(uib, &host, &described));
    try testing.expectEqual(st.PCIGRANT_CAPABILITY, host.grant);
    try testing.expectEqual(table.len, host.routes.len);
    try testing.expectEqual(@as(u64, 0xC000_0000), host.windows.mem.cpu);
    try testing.expectEqual(@as(u64, 0x3EC0_0000), host.windows.mem.size);
    // Windows the host has are kept.
    const later = [_]TagItem{
        .{ .tag = st.PART_PciMem, .data = 0x8000_0000 },
        .{ .tag = st.PART_PciMemSize, .data = 0x1000_0000 },
        .{ .tag = sdk.utility.TAG_DONE, .data = 0 },
    };
    _ = _host.take(uib, &host, &later);
    try testing.expectEqual(@as(u64, 0xC000_0000), host.windows.mem.cpu);
    // A part that says nothing of the grant leaves it.
    try testing.expectEqual(st.PCIGRANT_CAPABILITY, host.grant);
}
