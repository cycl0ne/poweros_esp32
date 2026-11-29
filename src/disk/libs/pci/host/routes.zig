// SPDX-License-Identifier: MIT
//! A function's INTx line where its host bridge's part says where the
//! lines go (PART_PciRoutes): the line the entry for its bus, its device
//! and its line names; where there is none, the one for the bridge above
//! it, the line moved on by the bridge's rotation - INTA of device 1 is
//! INTB above it -, and so on up to the host bridge's bus. A line no
//! entry names stays where the chip, or the firmware, put it.
//!
//! **Routes that arrive after the walk** (describe.zig) move each
//! function's line they route elsewhere: its servers taken off the line
//! it was on and put on the new one, and `interrupt` set to it, under
//! Disable - which AddPCIIntServer and RemPCIIntServer change a
//! function's servers under, on every core.

const sdk = @import("sdk");
const pci = sdk.pci;
const _host = @import("_host.zig");
const Host = _host.Host;

/// The line `device` goes to by `host`'s routes; null where it has no
/// INTx line, or no entry names it.
pub fn routedLine(host: *const Host, device: *const pci.PCIDevice) ?u32 {
    if (host.routes.len == 0 or device.interrupt_pin == 0 or device.interrupt_pin > 4) return null;
    var bus = device.bus;
    var slot = device.device;
    var pin = device.interrupt_pin;
    var above = device.parent;
    while (true) {
        for (host.routes) |route| {
            if (route.bus == bus and route.device == slot and route.pin == pin) return route.interrupt;
        }
        const bridge = above orelse return null;
        pin = (pin - 1 + slot) % 4 + 1;
        slot = bridge.device;
        bus = bridge.bus;
        above = bridge.parent;
    }
}

/// Each of `host`'s functions whose line its routes put elsewhere moved
/// there, its servers with it. How many were.
pub fn reroute(host: *Host) u32 {
    const sys = host.sys;
    var moved: u32 = 0;
    for (host.entries) |*entry| {
        if (entry.root_pin == 0) continue;
        const line = routedLine(host, &entry.device) orelse continue;
        sys.Disable();
        defer sys.Enable();
        if (line == entry.device.interrupt) continue;
        for (entry.servers) |slot| {
            if (slot) |server| _host.remServer(entry, server);
        }
        entry.device.interrupt = line;
        for (entry.servers) |slot| {
            if (slot) |server| _host.addServer(entry, server);
        }
        moved += 1;
    }
    return moved;
}
