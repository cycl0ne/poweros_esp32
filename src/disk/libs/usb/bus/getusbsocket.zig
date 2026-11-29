// SPDX-License-Identifier: MIT
//! GetUSBSocket: the socket of the machine's a device is plugged into.

const sdk = @import("sdk");
const exec = sdk.exec;
const usb = sdk.usb;
const usbhc = sdk.devices.usbhc;
const st = sdk.expansion.systemtags;
const utility = sdk.utility;
const UsbBase = @import("../usb_base.zig").UsbBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const ExpansionBase = sdk.interface.expansion.ExpansionBase;
const _bus = @import("_bus.zig");
const Bus = _bus.Bus;

/// The socket of the machine's that a device is plugged into, as the
/// board or the machine's firmware describes it.
///
/// SYNOPSIS:
/// ```zig
/// fn GetUSBSocket(base: *UsbBase, device: *usb.USBDevice, socket: *st.UsbSocket) bool
/// ```
///
/// SINCE: 1.21. LVO -88.
///
/// INPUTS:
/// - `device` - a device on the list (ObtainUSBDeviceList), plugged into
///   a root port or behind hubs.
/// - `socket` - what is answered: the socket's kind, whether it is on the
///   case and something can be plugged into it, the side of the case and
///   the number the machine gives it (`st.UsbSocket`).
///
/// RESULT:
/// True when `socket` is filled; false for a root hub, and where nothing
/// describes the socket of the root port the device is behind.
///
/// BEHAVIOR:
/// The socket is that of the root port the device is plugged into, or
/// the first hub on its way to it is: what a person plugged in, and a
/// device behind a hub is in that socket as much as the hub is. The
/// root port is named as its controller numbers its ports - the bus asks
/// the controller once it has opened it (UHCMD_QUERYDEVICE) - and found
/// among the sockets the bus's own part describes (PART_UsbSockets), or,
/// where it describes none, for a controller on PCI, those of the part
/// of its PCI function (PARTKIND_PCI_FUNCTION, PART_PciAddress) - a
/// board that describes its first xHCI function on PCI as its own USB
/// part leaves its sockets to the firmware. Such a part may be added
/// while the system runs (a machine's firmware is read once it does),
/// and is looked for on each call: a device plugged in before it came is
/// answered all the same.
///
/// CONTEXT:
/// - Waits: no. expansion.library is opened, which the ROM has.
/// - Interrupts: no.
/// - Locks: the caller holds the device list (ObtainUSBDeviceList), and
///   `device` is not taken away while it does; none of the library's
///   are taken.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// `socket` is the caller's; nothing is kept.
///
/// NOTES:
/// A socket is described by the board's tag list for its own
/// controllers, and by the firmware's tables for those on PCI:
/// acpi.resource writes a part for each xHCI function whose ports they
/// describe. A machine that describes neither has no sockets to answer.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `ObtainUSBDeviceList`, `sdk/libs/expansion/systemtags.zig`
/// (`UsbSocket`)
///
/// EXAMPLES:
/// ```zig
/// var socket: st.UsbSocket = .{};
/// if (ub.GetUSBSocket(device, &socket) and socket.kind == st.USBSOCKET_C) {
///     // plugged into a USB-C socket
/// }
/// ```
pub fn GetUSBSocket(base: *UsbBase, device: *usb.USBDevice, socket: *st.UsbSocket) bool {
    var plugged = device;
    if (plugged.depth == 0) return false;
    while (plugged.depth > 1) plugged = plugged.hub orelse return false;
    const bus = _bus.deviceOf(plugged).bus;
    const number = numberOf(bus, plugged.port) orelse return false;
    const ub = base.utility orelse return false;
    const sys = base.sys_base;
    const expansion_lib = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return false;
    defer sys.CloseLibrary(expansion_lib);
    const eb: *ExpansionBase = @ptrCast(expansion_lib);
    const tags = socketsPart(bus, ub, eb) orelse return false;
    const sockets = ub.GetTagData(st.PART_UsbSockets, 0, tags);
    const count = ub.GetTagData(st.PART_UsbSocketCount, 0, tags);
    for (@as([*]const st.UsbSocket, @ptrFromInt(sockets))[0..count]) |each| {
        if (each.port != number) continue;
        socket.* = each;
        return true;
    }
    return false;
}

/// The controller's own number for root hub port `port`; null for a port
/// it does not have.
fn numberOf(bus: *const Bus, port: u8) ?u8 {
    if (port == 0) return null;
    const numbers = bus.port_numbers orelse return port;
    if (port > bus.ports) return null;
    return numbers[port - 1];
}

/// The tags that describe the bus's sockets: its own part's, or its PCI
/// function's part's; null where neither has sockets.
fn socketsPart(bus: *const Bus, ub: *UtilityBase, eb: *ExpansionBase) ?[*]const utility.TagItem {
    if (bus.part) |own| {
        if (ub.GetTagData(st.PART_UsbSockets, 0, own.tags) != 0) return own.tags;
    }
    if (bus.function == usbhc.USBHC_NO_FUNCTION) return null;
    var part = eb.FindBoardPart(null, st.PARTKIND_PCI_FUNCTION, st.CHIP_ANY);
    while (part) |it| : (part = eb.FindBoardPart(it, st.PARTKIND_PCI_FUNCTION, st.CHIP_ANY)) {
        if (ub.GetTagData(st.PART_PciAddress, usbhc.USBHC_NO_FUNCTION, it.tags) != bus.function) continue;
        if (ub.GetTagData(st.PART_UsbSockets, 0, it.tags) != 0) return it.tags;
    }
    return null;
}
