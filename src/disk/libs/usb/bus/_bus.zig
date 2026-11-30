// SPDX-License-Identifier: MIT
//! A bus: its process, what is plugged into it, and the hubs.
//!
//! **The process** owns the bus. It opens the controller, sets up the
//! root hub - the controller's root port, which answers as a hub - and
//! then waits for hubs to say that a port changed: each hub has an
//! interrupt transfer outstanding on its status endpoint, replied to the
//! process's port. Nothing else changes the bus's devices, so its lists
//! need no lock of their own; the library's list of devices is changed
//! under its semaphore, exclusive, so readers see whole devices.
//!
//! **A device that comes** is found by its hub's port: debounced, reset,
//! its speed taken from the port, asked at address 0 for its first eight
//! bytes (endpoint 0's packet size), given an address, asked for its
//! descriptors, its configuration and its strings, and put in its first
//! configuration. A hub is then the library's own (`hub.zig`'s half
//! here); every other interface is offered to the class drivers
//! (`bind/_bind.zig`).
//!
//! **A port that had an over-current** has no power: the hub took it, and
//! a hub may do so as its ports come on together at cold start, with a
//! mouse already in one of them. The power is given back once the cause
//! had 100 ms to pass, as Linux does, and what is in the port is found
//! then; a port whose over-current stays is left off.
//!
//! **A device that does not answer** is said so on the debug output. In
//! a socket it stays as it is: it can be pulled out and plugged in again.
//! One on a root port that says it cannot be - soldered to the board, the
//! VL805's own hub on a VisionFive 2, with the sockets and the mouse behind
//! it - can only come back by the controller's reset (UHCMD_USBRESET): the
//! bus is let go of, the controller reset, and everything found afresh. So
//! it is when the controller says it stopped answering (UHIOERR_HOSTERROR on
//! the root hub's status transfer). A bus does it twice at most, so a thing
//! that stays broken does not take the rest down with it again and again.
//!
//! **A SuperSpeed hub** has a descriptor and a port status of its own:
//! its descriptor is read as USB_DT_SS_HUB, its depth set before its ports
//! are powered, and its ports' status turned into the USB 2 form the rest
//! of the code reads (`superPortStatus`), the change features named its
//! way. A link of it that failed - SS.Inactive, compliance mode - comes
//! back by a warm reset. Its ports carry SuperSpeed only: its USB 2 half
//! is a hub of its own, found on the USB 2 side.
//!
//! **A SuperSpeed device's link rests** in U1 and U2 where its BOS offers
//! them (`linkPower`): the way back from each worked out from every link
//! on the way to it (`_linkpower.zig`), sent it with SET_SEL - whose
//! exit latency the controller allows for - its port's timeouts set, and
//! the device let take its link down itself (U1_ENABLE, U2_ENABLE). A
//! state the device refuses has its timeout back at 0, and the link stays
//! in U0. A hub's own link stays in U0, and so does a device's whose
//! configuration has an isochronous endpoint: its data cannot wait. The
//! root hub's BOS has its ports' exit latencies. What was set is taken
//! back at the port as the device goes.
//!
//! **A device that goes** takes what hangs off it: a hub's children
//! first, then each driver told (USBClassUnbind), then it leaves the list
//! and its address is free again. Addresses are handed out round, so one
//! that was just freed is not given to the next device at once.
//!
//! **input.device is told** of each device that comes, once its
//! interfaces are offered (a hub before what is plugged into it), and of
//! each that goes, once it is off the list: an IECLASS_USB event, so
//! windows hear of it through intuition (IDCMP_USBCHANGE).

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const usb = sdk.usb;
const usbhc = sdk.devices.usbhc;
const timer = sdk.devices.timer;
const ie = sdk.devices.inputevent;
const automount = sdk.devices.automount;
const d = usb.descriptors;
const BoardPart = sdk.expansion.BoardPart;
const ExecBase = sdk.interface.exec.ExecBase;
const UsbBase = @import("../usb_base.zig").UsbBase;
const _bind = @import("../bind/_bind.zig");
const _notify = @import("../notify/_notify.zig");
const _linkpower = @import("_linkpower.zig");

/// The most ports a hub's ports are kept for: what the four bytes of
/// its status bitmap hold, a bit each from bit 1. A hub plugged in has
/// fifteen at most; a controller's root hub is all its root ports, USB 2
/// and USB 3, which is more.
pub const max_ports = 31;
/// A control transfer's limit: a device that NAKs for longer is taken
/// for one that will not answer.
const control_timeout_ms = 1000;
/// As much of a BOS as is read: its SuperSpeed capability comes early.
const max_bos = 256;

/// A device as the library keeps it: what a program sees first, then
/// what is the library's.
pub const Device = struct {
    public: usb.USBDevice = .{},
    bus: *Bus,
    /// What its strings and configuration are in; freed with it.
    config_memory: ?[*]u8 = null,
    config_size: u32 = 0,
    strings: [3][64]u8 = @splat(@splat(0)),
    /// The language its strings are asked in.
    language: u16 = 0,
    /// Its hub half, if it is one.
    hub: ?*Hub = null,
    /// The transaction translator it is reached through, for the
    /// controller (`IOUsbHC.hub_address`, `hub_port`): 0, 0 for none.
    hub_address: u8 = 0,
    hub_port: u8 = 0,
    /// Each interface's binding and the driver that has it.
    bindings: [usb.USB_MAX_INTERFACES]usb.USBBinding = @splat(.{}),
    drivers: [usb.USB_MAX_INTERFACES]?*_bind.Driver = @splat(null),
    /// Its link's exit latencies from U1 and U2 in µs, from its BOS - a
    /// root hub's, its ports' - 0 for a state it does not have; and a
    /// SuperSpeed one's way back from each.
    exits: [2]u16 = .{ 0, 0 },
    path: _linkpower.Latencies = .{},
};

/// A hub's half: its ports, and the transfer that waits for them.
pub const Hub = struct {
    device: *Device,
    ports: u8 = 0,
    /// A SuperSpeed hub: its port status and features are USB 3's, and
    /// its header decode latency (in 0.1 µs) and delay (in ns) count on
    /// the way back from U1 and U2.
    super: bool = false,
    header_latency: u8 = 0,
    hub_delay: u16 = 0,
    /// From a port's power to its being good, in ms.
    power_ms: u32 = 100,
    /// The interrupt transfer on its status endpoint, and its bitmap.
    status: usbhc.IOUsbHC = .{},
    bitmap: [4]u8 = @splat(0),
    /// Whether `status` is out.
    pending: u8 = 0,
    children: [max_ports]?*Device = @splat(null),
    /// DeviceRemovable: a bit each from bit 1, set for a port whose device
    /// cannot be pulled out.
    fixed: u16 = 0,
};

/// A started bus.
/// The running bus numbered `number`, or null. The library's bus lock is
/// held by the caller.
pub fn busOf(base: *UsbBase, number: u32) ?*Bus {
    var it: ?*Bus = @ptrCast(@alignCast(base.bus_list));
    while (it) |bus| : (it = bus.next) {
        if (bus.number == number) return bus;
    }
    return null;
}

/// `record` taken off the chain of running buses, under the same lock.
pub fn unlinkBus(base: *UsbBase, record: *Bus) void {
    const head: ?*Bus = @ptrCast(@alignCast(base.bus_list));
    if (head == record) {
        base.bus_list = @ptrCast(record.next);
        return;
    }
    var it = head;
    while (it) |bus| : (it = bus.next) {
        if (bus.next == record) {
            bus.next = record.next;
            return;
        }
    }
}

pub const Bus = struct {
    usb_base: *UsbBase,
    number: u32,
    /// The next bus on the library's chain of running buses
    /// (`bus_list`), under its bus lock.
    next: ?*Bus = null,
    /// The controller: its device's name and unit, and the request it was
    /// opened with.
    hc_name: [*:0]const u8,
    hc_unit: u32,
    hc_io: usbhc.IOUsbHC = .{},
    /// What describes the sockets its root ports are brought out to
    /// (GetUSBSocket): the board's part for its controller, or the PCI
    /// function the controller says it is; and its own number for each
    /// of its root hub's ports - none where they are the root hub's.
    part: ?*const BoardPart = null,
    function: u32 = usbhc.USBHC_NO_FUNCTION,
    port_numbers: ?[*]const u8 = null,
    ports: u32 = 0,
    process: ?*exec.Task = null,
    /// The process's port: control transfers' replies, and the hubs'.
    port: ?*exec.MsgPort = null,
    delay_io: timer.TimeRequest = .{},
    /// The signal that has the bus offer the interfaces without a driver
    /// again (`lookAgain`); 0 without one.
    look_signal: u32 = 0,
    /// The stop, and who waits for it to be done.
    stop_signal: u32 = 0,
    waiter: ?*exec.Task = null,
    waiter_signal: i8 = -1,
    /// What the start came to: 0, or USBERR_*.
    result: i32 = 0,
    /// Addresses in use, a bit each; the next one to try.
    addresses: [4]u32 = .{ 1, 0, 0, 0 },
    next_address: u8 = 1,
    root: ?*Device = null,
    /// The controller wants its reset (see the top of the file), and how
    /// many it had.
    wants_reset: bool = false,
    resets: u8 = 0,
    /// input.device, opened by the process the first time a device comes.
    input: automount.Input = .{},
};

pub fn deviceOf(public: *usb.USBDevice) *Device {
    return @alignCast(@fieldParentPtr("public", public));
}

// --- the process ------------------------------------------------------------------

/// The bus's process: the controller opened, the root hub set up, then
/// hubs' changes until the bus is stopped.
pub fn busProcess(sys: *ExecBase) callconv(.c) void {
    const me = sys.FindTask(null).?;
    const bus: *Bus = @ptrCast(@alignCast(me.user_data.?));
    bus.process = me;
    const stop_bit = sys.AllocSignal(-1);
    bus.port = sys.CreateMsgPort();
    if (stop_bit < 0 or bus.port == null or !openTimer(bus)) {
        bus.result = usb.USBERR_NOMEM;
        return finishStart(bus, stop_bit);
    }
    bus.stop_signal = @as(u32, 1) << @intCast(stop_bit);
    const look_bit = sys.AllocSignal(-1);
    if (look_bit >= 0) bus.look_signal = @as(u32, 1) << @intCast(look_bit);
    bus.hc_io = .{};
    bus.hc_io.std.req.message.reply_port = bus.port;
    bus.hc_io.std.req.message.length = @sizeOf(usbhc.IOUsbHC);
    if (sys.OpenDevice(bus.hc_name, bus.hc_unit, &bus.hc_io.std.req, 0) != 0) {
        bus.hc_io.std.req.device = null;
        bus.result = usb.USBERR_CONTROLLER;
        return finishStart(bus, stop_bit);
    }
    bus.result = 0;
    askController(bus);
    told(bus);

    // The root hub, at address 0 until it has one, like any device.
    bus.root = attach(bus, null, 0, usbhc.USB_SPEED_FULL);
    recover(bus);

    const port_mask = bus.port.?.sigMask();
    while (true) {
        const got = sys.Wait(port_mask | bus.stop_signal | bus.look_signal);
        if (got & bus.stop_signal != 0) break;
        if (got & bus.look_signal != 0) {
            if (bus.root) |root| offerAgain(bus, root);
        }
        hubsChanged(bus);
        recover(bus);
    }

    if (bus.root) |root| detach(bus, root);
    bus.root = null;
    sys.CloseDevice(&bus.hc_io.std.req);
    finishStart(bus, stop_bit);
}

/// What the controller says it is (UHCMD_QUERYDEVICE): the PCI function,
/// and its own numbers for its root hub's ports, by which the board or
/// the machine's firmware names the ports' sockets. A controller that
/// answers neither leaves the bus without them.
pub fn askController(bus: *Bus) void {
    const sys = bus.usb_base.sys_base;
    var info: usbhc.USBHCInfo = .{};
    bus.hc_io.std.req.command = usbhc.UHCMD_QUERYDEVICE;
    bus.hc_io.std.data = &info;
    bus.hc_io.std.length = @sizeOf(usbhc.USBHCInfo);
    if (sys.DoIO(&bus.hc_io.std.req) != 0) return;
    bus.function = info.function;
    bus.port_numbers = info.port_numbers;
    bus.ports = info.ports;
}

/// The most times a bus has its controller reset.
pub const max_resets = 2;

/// The controller reset if it wants to be (see the top of the file):
/// everything on the bus let go, and found again. On the process, with no
/// hub being looked at.
pub fn recover(bus: *Bus) void {
    const sys = bus.usb_base.sys_base;
    while (bus.wants_reset) {
        bus.wants_reset = false;
        if (bus.resets >= max_resets) {
            sdk.exec.kprintf(sys, "%s: bus %d: its controller was reset %d times, and is left as it is\n", .{ usb.USBNAME, bus.number, @as(u32, max_resets) });
            return;
        }
        bus.resets += 1;
        sdk.exec.kprintf(sys, "%s: bus %d: its controller reset, everything found again\n", .{ usb.USBNAME, bus.number });
        if (bus.root) |root| detach(bus, root);
        bus.root = null;
        bus.hc_io.std.req.command = usbhc.UHCMD_USBRESET;
        _ = sys.DoIO(&bus.hc_io.std.req);
        bus.root = attach(bus, null, 0, usbhc.USB_SPEED_FULL);
    }
}

/// The process's end: what it opened let go, and whoever waits told.
fn finishStart(bus: *Bus, stop_bit: i8) void {
    const sys = bus.usb_base.sys_base;
    bus.input.end(sys);
    if (bus.delay_io.node.device != null) sys.CloseDevice(&bus.delay_io.node);
    if (bus.port) |port| sys.DeleteMsgPort(port);
    bus.port = null;
    if (stop_bit >= 0) sys.FreeSignal(stop_bit);
    bus.process = null;
    told(bus);
}

/// Whoever started or stops the bus told that it is done.
fn told(bus: *Bus) void {
    const waiter = bus.waiter orelse return;
    bus.waiter = null;
    bus.usb_base.sys_base.Signal(waiter, @as(u32, 1) << @intCast(bus.waiter_signal));
}

fn openTimer(bus: *Bus) bool {
    bus.delay_io = .{};
    bus.delay_io.node.message.reply_port = bus.port;
    bus.delay_io.node.message.length = @sizeOf(timer.TimeRequest);
    if (bus.usb_base.sys_base.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &bus.delay_io.node, 0) != 0) {
        bus.delay_io.node.device = null;
        return false;
    }
    return true;
}

fn delay(bus: *Bus, ms: u32) void {
    bus.delay_io.node.command = timer.TR_ADDREQUEST;
    bus.delay_io.time = timer.TimeVal.fromMicros(@as(u64, ms) * 1000);
    _ = bus.usb_base.sys_base.DoIO(&bus.delay_io.node);
}

// --- control transfers ------------------------------------------------------------

/// A request for `device`'s endpoint 0, replying to `port`.
pub fn controlRequest(device: *const Device, port: *exec.MsgPort) usbhc.IOUsbHC {
    const bus = device.bus;
    var io = usbhc.IOUsbHC{};
    io.std.req.device = bus.hc_io.std.req.device;
    io.std.req.unit = bus.hc_io.std.req.unit;
    io.std.req.message.reply_port = port;
    io.std.req.message.length = @sizeOf(usbhc.IOUsbHC);
    io.std.req.command = usbhc.UHCMD_CONTROLXFER;
    io.address = device.public.address;
    io.speed = device.public.speed;
    io.max_packet = packetSize0(device);
    io.hub_address = device.hub_address;
    io.hub_port = device.hub_port;
    io.nak_timeout = control_timeout_ms;
    return io;
}

/// Endpoint 0's packet size: 512 at SuperSpeed, whose bMaxPacketSize0 is
/// its exponent; else as the device said, 8 until it has.
pub fn packetSize0(device: *const Device) u16 {
    if (device.public.speed == usbhc.USB_SPEED_SUPER) return 512;
    const size = device.public.descriptor.max_packet_size0;
    return if (size != 0) size else 8;
}

/// A control transfer to `device`, replied to `port`: io_Error, and the
/// bytes moved in `actual`.
pub fn controlOn(sys: *ExecBase, device: *const Device, port: *exec.MsgPort, setup: d.SetupPacket, data: ?*anyopaque, actual: ?*u32) i8 {
    var io = controlRequest(device, port);
    io.setup = setup;
    io.std.data = data;
    io.std.length = setup.length;
    _ = sys.DoIO(&io.std.req);
    if (actual) |into| into.* = @intCast(io.std.actual);
    return io.std.req.err;
}

/// A control transfer on the bus's process.
fn control(bus: *Bus, device: *const Device, setup: d.SetupPacket, data: ?*anyopaque, actual: ?*u32) i8 {
    return controlOn(bus.usb_base.sys_base, device, bus.port.?, setup, data, actual);
}

fn setupPacket(request_type: u8, request: u8, value: u16, index: u16, length: u16) d.SetupPacket {
    return .{ .request_type = request_type, .request = request, .value = value, .index = index, .length = length };
}

fn getDescriptor(bus: *Bus, device: *const Device, kind: u8, index: u8, language: u16, into: []u8) ?u32 {
    var got: u32 = 0;
    const setup = setupPacket(d.USB_DIR_IN, d.USB_REQ_GET_DESCRIPTOR, (@as(u16, kind) << 8) | index, language, @intCast(into.len));
    if (control(bus, device, setup, into.ptr, &got) != 0) return null;
    return got;
}

// --- addresses --------------------------------------------------------------------

fn allocAddress(bus: *Bus) ?u8 {
    var tries: u32 = 0;
    while (tries < 127) : (tries += 1) {
        const address = bus.next_address;
        bus.next_address = if (address >= 127) 1 else address + 1;
        const word = address / 32;
        const bit = @as(u32, 1) << @intCast(address % 32);
        if (bus.addresses[word] & bit != 0) continue;
        bus.addresses[word] |= bit;
        return address;
    }
    return null;
}

fn freeAddress(bus: *Bus, address: u8) void {
    if (address == 0) return;
    bus.addresses[address / 32] &= ~(@as(u32, 1) << @intCast(address % 32));
}

// --- a device coming and going ----------------------------------------------------

/// How often a device just reset is asked for its first eight bytes, and
/// how long apart.
const first_tries = 4;
const first_retry_ms = 100;

/// The transaction translator `device`, plugged into `hub`'s `port`, is
/// reached through: a low- or full-speed device behind a high-speed hub
/// is reached through that hub's, at the port it is on; behind a hub of
/// its own speed, through the one that hub is reached through. A high-
/// or SuperSpeed device needs none, and neither does one on the root
/// hub, whose port talks to it at its own speed.
fn translatorOf(device: *Device, hub: *Hub, port: u8) void {
    if (device.public.speed == usbhc.USB_SPEED_HIGH or device.public.speed == usbhc.USB_SPEED_SUPER) return;
    const upstream = hub.device;
    // The root hub hangs off nothing.
    if (upstream.public.hub == null) return;
    if (upstream.public.speed == usbhc.USB_SPEED_HIGH) {
        device.hub_address = upstream.public.address;
        device.hub_port = port;
    } else {
        device.hub_address = upstream.hub_address;
        device.hub_port = upstream.hub_port;
    }
}

/// What was plugged into `parent`'s `port` (null, 0: the root hub), at
/// `speed`, set up and offered to its drivers; null if it could not be
/// spoken to at all.
pub fn attach(bus: *Bus, parent: ?*Hub, port: u8, speed: u8) ?*Device {
    const base = bus.usb_base;
    const sys = base.sys_base;
    const memory = sys.AllocMem(@sizeOf(Device), exec.MEMF_CLEAR) orelse return null;
    const device: *Device = @ptrCast(@alignCast(memory));
    device.* = .{ .bus = bus };
    device.public.bus = bus.number;
    device.public.speed = speed;
    device.public.port = port;
    if (parent) |hub| {
        device.public.hub = &hub.device.public;
        device.public.depth = hub.device.public.depth + 1;
        translatorOf(device, hub, port);
    }
    device.public.descriptor.max_packet_size0 = switch (speed) {
        usbhc.USB_SPEED_LOW => 8,
        usbhc.USB_SPEED_SUPER => 9,
        else => 64,
    };

    // Endpoint 0's packet size, at address 0: eight bytes are enough,
    // and every device sends them. A device may not answer yet in the
    // first moments after its reset - a stick has been seen to need more
    // than the ten milliseconds the specification gives it - so it is
    // asked again, a little later, a few times.
    var first: [8]u8 = undefined;
    var first_got: u32 = 0;
    var tries: u32 = 0;
    while (tries < first_tries) : (tries += 1) {
        if (tries > 0) delay(bus, first_retry_ms);
        first_got = getDescriptor(bus, device, d.USB_DT_DEVICE, 0, 0, &first) orelse 0;
        if (first_got >= 8 and first[7] != 0) break;
    }
    if (first_got < 8 or first[7] == 0) {
        sys.FreeMem(memory, @sizeOf(Device));
        return null;
    }
    device.public.descriptor.max_packet_size0 = first[7];

    const address = allocAddress(bus) orelse {
        sys.FreeMem(memory, @sizeOf(Device));
        return null;
    };
    if (control(bus, device, setupPacket(d.USB_DIR_OUT, d.USB_REQ_SET_ADDRESS, address, 0, 0), null, null) != 0) {
        freeAddress(bus, address);
        sys.FreeMem(memory, @sizeOf(Device));
        return null;
    }
    device.public.address = address;
    // The device's two milliseconds to take its address.
    delay(bus, 2);

    if (setUp(bus, device)) linkSetUp(bus, device, parent) else device.public.flags |= usb.USBDF_FAILED;
    device.public.node = .{ .type = .unknown, .name = if (device.strings[1][0] != 0) @ptrCast(&device.strings[1]) else null };

    sys.ObtainSemaphore(&base.devices_lock);
    sys.AddTail(&base.devices, &device.public.node);
    sys.ReleaseSemaphore(&base.devices_lock);
    _notify.changed(base);

    const failed = device.public.flags & usb.USBDF_FAILED != 0;
    const hub = !failed and isHub(device);
    if (!failed and !hub) bindAll(bus, device);
    // A hub is told of before what is plugged into it.
    announce(bus, device, ie.IESUBCLASS_USB_ATTACHED);
    if (hub) hubSetUp(bus, device);
    return device;
}

/// input.device told that `device` came or went.
fn announce(bus: *Bus, device: *const Device, subclass: u32) void {
    bus.input.write(bus.usb_base.sys_base, .{
        .class = ie.IECLASS_USB,
        .subclass = subclass,
        .code = bus.number << 8 | device.public.address,
        .x = device.public.descriptor.vendor_id,
        .y = device.public.descriptor.product_id,
    });
}

/// Configuration `index`'s descriptors read into the device. False if it
/// did not answer them.
fn readConfig(bus: *Bus, device: *Device, index: u8) bool {
    const sys = bus.usb_base.sys_base;
    var head: [@sizeOf(d.ConfigDescriptor)]u8 = undefined;
    const head_got = getDescriptor(bus, device, d.USB_DT_CONFIG, index, 0, &head) orelse return false;
    if (head_got < head.len) return false;
    const config_head: *align(1) const d.ConfigDescriptor = @ptrCast(&head);
    const total: u32 = @max(config_head.total_length, @sizeOf(d.ConfigDescriptor));
    const config_memory = sys.AllocMem(total, exec.MEMF_CLEAR) orelse return false;
    device.config_memory = @ptrCast(config_memory);
    device.config_size = total;
    const config_got = getDescriptor(bus, device, d.USB_DT_CONFIG, index, 0, device.config_memory.?[0..total]) orelse {
        dropConfig(bus, device);
        return false;
    };
    device.public.config = device.config_memory;
    device.public.config_length = config_got;
    return true;
}

fn dropConfig(bus: *Bus, device: *Device) void {
    if (device.config_memory) |config| bus.usb_base.sys_base.FreeMem(config, device.config_size);
    device.config_memory = null;
    device.public.config = null;
    device.public.config_length = 0;
}

/// Whether a class driver takes an interface of the configuration read;
/// a hub is the library's own, and counts.
fn driverTakes(bus: *Bus, device: *Device) bool {
    const bytes = device.public.config.?[0..device.public.config_length];
    const ids = device.public.descriptor;
    var at: usize = 0;
    while (at + 2 <= bytes.len) {
        const length = bytes[at];
        if (length < 2 or at + length > bytes.len) break;
        if (bytes[at + 1] == d.USB_DT_INTERFACE and length >= 9 and bytes[at + 3] == 0) {
            const class = bytes[at + 5];
            if (class == d.USB_CLASS_HUB) return true;
            if (_bind.anyTakes(bus.usb_base, ids.vendor_id, ids.product_id, class, bytes[at + 6], bytes[at + 7])) return true;
        }
        at += length;
    }
    return false;
}

/// The device's descriptors, configuration and strings read, and its
/// configuration chosen and set. False if it did not answer.
fn setUp(bus: *Bus, device: *Device) bool {
    const descriptor_bytes: *[@sizeOf(d.DeviceDescriptor)]u8 = @ptrCast(&device.public.descriptor);
    const got = getDescriptor(bus, device, d.USB_DT_DEVICE, 0, 0, descriptor_bytes) orelse return false;
    if (got < @sizeOf(d.DeviceDescriptor)) return false;

    // The first configuration a class driver takes something in - a
    // device may offer a vendor's own first and a standard class's after
    // it - else the first.
    const count = @max(device.public.descriptor.num_configurations, 1);
    var index: u8 = 0;
    while (index < count) : (index += 1) {
        if (!readConfig(bus, device, index)) {
            if (index == 0) return false;
            continue;
        }
        if (count == 1 or driverTakes(bus, device)) break;
        dropConfig(bus, device);
    } else {
        // None taken: the first, as the device lists it.
        if (!readConfig(bus, device, 0)) return false;
    }
    const config_head: *align(1) const d.ConfigDescriptor = @ptrCast(device.config_memory.?);

    readStrings(bus, device);

    if (control(bus, device, setupPacket(d.USB_DIR_OUT, d.USB_REQ_SET_CONFIGURATION, config_head.configuration_value, 0, 0), null, null) != 0) return false;
    device.public.flags |= usb.USBDF_CONFIGURED;
    return true;
}

// --- U1 and U2 --------------------------------------------------------------------

/// A device just configured: a SuperSpeed one's way back from U1 and U2
/// worked out, from the hub it hangs off, and its link let rest; the
/// root hub's ports' exit latencies read.
fn linkSetUp(bus: *Bus, device: *Device, parent: ?*Hub) void {
    if (parent != null and device.public.speed != usbhc.USB_SPEED_SUPER) return;
    readExits(bus, device);
    const hub = parent orelse return;
    const upstream = hub.device;
    device.path = _linkpower.pathOf(device.exits, .{
        .path = upstream.path,
        .exits = upstream.exits,
        .header_latency = hub.header_latency,
        .hub_delay = hub.hub_delay,
        .root = upstream.public.hub == null,
    }, device.public.depth -| 1);
    if (!isHub(device)) linkPower(bus, device, hub);
}

/// The exit latencies of the device's link, from the SuperSpeed
/// capability in its BOS; left 0 where it has none.
fn readExits(bus: *Bus, device: *Device) void {
    if (device.public.descriptor.bcd_usb < 0x0201) return;
    var head: [@sizeOf(d.BosDescriptor)]u8 = undefined;
    const head_got = getDescriptor(bus, device, d.USB_DT_BOS, 0, 0, &head) orelse return;
    if (head_got < head.len) return;
    const total: u32 = @min(@as(u32, head[2]) | @as(u32, head[3]) << 8, max_bos);
    var bos: [max_bos]u8 = undefined;
    const got = getDescriptor(bus, device, d.USB_DT_BOS, 0, 0, bos[0..total]) orelse return;
    const capability = d.superSpeedCapabilityOf(bos[0..got]) orelse return;
    device.exits = .{ capability.u1_exit, capability.u2_exit };
}

/// Whether a setting of the device's configuration has an isochronous
/// endpoint.
fn hasIsochronous(device: *const Device) bool {
    const config = device.public.config orelse return false;
    var at: u32 = 0;
    while (nextDescriptor(device, at, d.USB_DT_ENDPOINT)) |found| : (at = found) {
        const endpoint: *align(1) const d.EndpointDescriptor = @ptrCast(config + found);
        if (endpoint.attributes & d.USB_ENDPOINT_XFERTYPE_MASK == d.USB_ENDPOINT_XFER_ISOC) return true;
    }
    return false;
}

/// The device's link let rest in the states its BOS offers: SET_SEL, the
/// controller told the exit latency with it; then for each state the
/// port's timeout and the device's own U1_ENABLE or U2_ENABLE. A state
/// the device refuses has its port's timeout back at 0.
fn linkPower(bus: *Bus, device: *Device, hub: *Hub) void {
    if (device.exits[_linkpower.U1] == 0 and device.exits[_linkpower.U2] == 0) return;
    if (hasIsochronous(device)) return;
    var sel = _linkpower.selOf(device.path);
    var io = controlRequest(device, bus.port.?);
    io.setup = setupPacket(d.USB_DIR_OUT, d.USB_REQ_SET_SEL, 0, 0, @sizeOf(d.SelData));
    io.std.data = &sel;
    io.std.length = @sizeOf(d.SelData);
    io.exit_latency = _linkpower.exitLatencyOf(device.path, device.exits);
    _ = bus.usb_base.sys_base.DoIO(&io.std.req);
    if (io.std.req.err != 0) return;
    for ([_]u32{ _linkpower.U1, _linkpower.U2 }) |state| {
        if (device.exits[state] == 0) continue;
        if (setTimeout(bus, hub, device.public.port, state, _linkpower.timeoutOf(state, device.path)) != 0) continue;
        const feature: u16 = if (state == _linkpower.U1) d.USB_DEVICE_U1_ENABLE else d.USB_DEVICE_U2_ENABLE;
        if (control(bus, device, setupPacket(d.USB_DIR_OUT, d.USB_REQ_SET_FEATURE, feature, 0, 0), null, null) != 0) {
            _ = setTimeout(bus, hub, device.public.port, state, d.USB_LPM_TIMEOUT_OFF);
            continue;
        }
        device.public.flags |= usb.USBDF_U1 << @intCast(state);
    }
}

/// A hub's port's U1 or U2 timeout set.
fn setTimeout(bus: *Bus, hub: *Hub, port: u8, state: u32, timeout: u8) i8 {
    const feature: u16 = if (state == _linkpower.U1) d.USB_PORT_FEAT_U1_TIMEOUT else d.USB_PORT_FEAT_U2_TIMEOUT;
    return control(bus, hub.device, setupPacket(d.USB_DIR_OUT | d.USB_RT_PORT, d.USB_REQ_SET_FEATURE, feature, @as(u16, timeout) << 8 | port, 0), null, null);
}

/// The timeouts set for a device that goes taken back at its port: what
/// comes there next starts in U0.
fn linkTakenBack(bus: *Bus, device: *const Device) void {
    const parent = device.public.hub orelse return;
    const hub = deviceOf(parent).hub orelse return;
    for ([_]u32{ _linkpower.U1, _linkpower.U2 }) |state| {
        if (device.public.flags & (usb.USBDF_U1 << @intCast(state)) == 0) continue;
        _ = setTimeout(bus, hub, device.public.port, state, d.USB_LPM_TIMEOUT_OFF);
    }
}

/// The device's language and its three strings, in UTF-8.
fn readStrings(bus: *Bus, device: *Device) void {
    var languages: [4]u8 = undefined;
    const got = getDescriptor(bus, device, d.USB_DT_STRING, 0, 0, &languages) orelse return;
    if (got < 4) return;
    device.language = @as(u16, languages[2]) | @as(u16, languages[3]) << 8;
    const indices = [3]u8{
        device.public.descriptor.manufacturer_string,
        device.public.descriptor.product_string,
        device.public.descriptor.serial_string,
    };
    for (indices, 0..) |index, slot| {
        if (index == 0) continue;
        _ = readString(bus.usb_base.sys_base, device, bus.port.?, index, &device.strings[slot]);
    }
    device.public.manufacturer = if (device.strings[0][0] != 0) @ptrCast(&device.strings[0]) else null;
    device.public.product = if (device.strings[1][0] != 0) @ptrCast(&device.strings[1]) else null;
    device.public.serial = if (device.strings[2][0] != 0) @ptrCast(&device.strings[2]) else null;
}

/// String `index` of the device in UTF-8 into `into`, NUL-ended - a
/// character past U+FFFF from its surrogate pair, a control or a
/// surrogate without its pair `?`, as many whole characters as fit: its
/// length, or null if the device has none. Replies to `port`.
pub fn readString(sys: *ExecBase, device: *const Device, port: *exec.MsgPort, index: u8, into: []u8) ?u32 {
    if (into.len == 0) return null;
    var raw: [255]u8 = undefined;
    var got: u32 = 0;
    const setup = setupPacket(d.USB_DIR_IN, d.USB_REQ_GET_DESCRIPTOR, (@as(u16, d.USB_DT_STRING) << 8) | index, device.language, raw.len);
    if (controlOn(sys, device, port, setup, &raw, &got) != 0 or got < 2) return null;
    const length = @min(got, raw[0]);
    var count: u32 = 0;
    var at: u32 = 2;
    while (at + 1 < length) : (at += 2) {
        var char: u32 = @as(u16, raw[at]) | @as(u16, raw[at + 1]) << 8;
        if (char >= 0xD800 and char < 0xDC00 and at + 3 < length) {
            const low: u32 = @as(u16, raw[at + 2]) | @as(u16, raw[at + 3]) << 8;
            if (low >= 0xDC00 and low < 0xE000) {
                char = 0x10000 + ((char - 0xD800) << 10) + (low - 0xDC00);
                at += 2;
            }
        }
        if ((char >= 0xD800 and char < 0xE000) or char < 0x20 or (char >= 0x7F and char < 0xA0)) char = '?';
        var bytes: [4]u8 = undefined;
        const taken = sdk.utility.utf8.encode(char, &bytes);
        if (count + taken + 1 > into.len) break;
        @memcpy(into[count..][0..taken], bytes[0..taken]);
        count += @intCast(taken);
    }
    into[count] = 0;
    return count;
}

fn isHub(device: *const Device) bool {
    if (device.public.descriptor.device_class == d.USB_CLASS_HUB) return true;
    const first = firstInterface(device) orelse return false;
    return first.interface_class == d.USB_CLASS_HUB;
}

/// The descriptor after `offset` in the device's configuration of
/// `kind`, and where it is.
pub fn nextDescriptor(device: *const Device, offset: u32, kind: u8) ?u32 {
    const config = device.public.config orelse return null;
    var at = offset;
    if (at == 0) {
        at = config[0];
    } else {
        at += config[at];
    }
    while (at + 2 <= device.public.config_length) {
        const length = config[at];
        if (length < 2 or at + length > device.public.config_length) return null;
        if (kind == 0 or config[at + 1] == kind) return at;
        at += length;
    }
    return null;
}

fn firstInterface(device: *const Device) ?*align(1) const d.InterfaceDescriptor {
    const at = nextDescriptor(device, 0, d.USB_DT_INTERFACE) orelse return null;
    return @ptrCast(device.public.config.? + at);
}

/// Each interface's first setting offered to the class drivers.
fn bindAll(bus: *Bus, device: *Device) void {
    const base = bus.usb_base;
    var at: u32 = 0;
    while (nextDescriptor(device, at, d.USB_DT_INTERFACE)) |found| : (at = found) {
        const interface: *const d.InterfaceDescriptor = @ptrCast(@alignCast(device.public.config.? + found));
        if (interface.alternate_setting != 0) continue;
        const number = interface.interface_number;
        if (number >= usb.USB_MAX_INTERFACES) continue;
        if (device.public.drivers[number] != null) continue;
        device.bindings[number] = .{ .device = &device.public, .interface = interface };
        if (_bind.offer(base, &device.bindings[number])) |driver| {
            device.drivers[number] = driver;
            device.public.drivers[number] = @ptrCast(&driver.name);
            _notify.changed(base);
        }
    }
}

/// The bus told to offer every interface no driver has to the class
/// drivers again: there may be more of them now than when the device
/// came - a bus started before `DEVS:usb/` could be read. From any task.
pub fn lookAgain(bus: *Bus) void {
    const process = bus.process orelse return;
    if (bus.look_signal != 0) bus.usb_base.sys_base.Signal(process, bus.look_signal);
}

/// `device`'s interfaces without a driver offered again, and those of
/// everything behind it. On the bus's process.
fn offerAgain(bus: *Bus, device: *Device) void {
    bindAll(bus, device);
    const hub = device.hub orelse return;
    for (hub.children) |child| {
        if (child) |behind| offerAgain(bus, behind);
    }
}

/// Every driver of the device told it is gone.
fn unbindAll(bus: *Bus, device: *Device) void {
    for (&device.drivers, 0..) |*slot, number| {
        const driver = slot.* orelse continue;
        _bind.unbind(bus.usb_base, driver, &device.bindings[number]);
        slot.* = null;
        device.public.drivers[number] = null;
    }
}

/// A device gone, and everything that hung off it.
pub fn detach(bus: *Bus, device: *Device) void {
    const base = bus.usb_base;
    const sys = base.sys_base;
    if (device.hub) |hub| {
        if (hub.pending != 0) {
            _ = sys.AbortIO(&hub.status.std.req);
            _ = sys.WaitIO(&hub.status.std.req);
            hub.pending = 0;
        }
        for (&hub.children) |*child| {
            if (child.*) |gone| detach(bus, gone);
            child.* = null;
        }
        sys.FreeMem(hub, @sizeOf(Hub));
        device.hub = null;
    }
    unbindAll(bus, device);
    linkTakenBack(bus, device);
    sys.ObtainSemaphore(&base.devices_lock);
    sys.Remove(&device.public.node);
    sys.ReleaseSemaphore(&base.devices_lock);
    announce(bus, device, ie.IESUBCLASS_USB_DETACHED);
    freeAddress(bus, device.public.address);
    if (device.config_memory) |config| sys.FreeMem(config, device.config_size);
    sys.FreeMem(device, @sizeOf(Device));
    _notify.changed(base);
}

// --- hubs -------------------------------------------------------------------------

fn hubRequest(bus: *Bus, hub: *Hub, request_type: u8, request: u8, value: u16, port: u8, data: ?*anyopaque, length: u16) i8 {
    return control(bus, hub.device, setupPacket(request_type, request, value, port, length), data, null);
}

/// A port's status in the USB 2 form, and a SuperSpeed hub's port's
/// link state.
const PortState = struct {
    status: d.PortStatus,
    link: u16 = d.USB_SS_LINK_U0,

    /// A SuperSpeed link that failed: only a warm reset brings it back.
    fn needsWarmReset(state: PortState) bool {
        return state.link == d.USB_SS_LINK_INACTIVE or state.link == d.USB_SS_LINK_COMPLIANCE;
    }
};

fn portState(bus: *Bus, hub: *Hub, port: u8) ?PortState {
    var raw: d.PortStatus = .{};
    if (hubRequest(bus, hub, d.USB_DIR_IN | d.USB_RT_PORT, d.USB_REQ_GET_STATUS, 0, port, &raw, 4) != 0) return null;
    if (!hub.super) return .{ .status = raw };
    return .{ .status = d.superPortStatus(raw), .link = d.superLinkState(raw.status) };
}

fn portStatus(bus: *Bus, hub: *Hub, port: u8) ?d.PortStatus {
    return (portState(bus, hub, port) orelse return null).status;
}

fn setPortFeature(bus: *Bus, hub: *Hub, port: u8, feature: u16) i8 {
    return hubRequest(bus, hub, d.USB_DIR_OUT | d.USB_RT_PORT, d.USB_REQ_SET_FEATURE, feature, port, null, 0);
}

/// A change cleared, by the name its hub gives it: a SuperSpeed hub's
/// link change and config error are features of their own, and its warm
/// reset's end is cleared with the reset's.
fn clearPortFeature(bus: *Bus, hub: *Hub, port: u8, feature: u16) i8 {
    var named = feature;
    if (hub.super) switch (feature) {
        d.USB_PORT_FEAT_C_ENABLE => named = d.USB_PORT_FEAT_C_PORT_CONFIG_ERROR,
        d.USB_PORT_FEAT_C_SUSPEND => named = d.USB_PORT_FEAT_C_PORT_LINK_STATE,
        d.USB_PORT_FEAT_C_RESET => _ = hubRequest(bus, hub, d.USB_DIR_OUT | d.USB_RT_PORT, d.USB_REQ_CLEAR_FEATURE, d.USB_PORT_FEAT_C_BH_PORT_RESET, port, null, 0),
        else => {},
    };
    return hubRequest(bus, hub, d.USB_DIR_OUT | d.USB_RT_PORT, d.USB_REQ_CLEAR_FEATURE, named, port, null, 0);
}

/// A hub made the library's: its descriptor read, its ports powered,
/// what is already plugged in found, and its status transfer sent.
fn hubSetUp(bus: *Bus, device: *Device) void {
    const sys = bus.usb_base.sys_base;
    const memory = sys.AllocMem(@sizeOf(Hub), exec.MEMF_CLEAR) orelse return;
    const hub: *Hub = @ptrCast(@alignCast(memory));
    hub.* = .{ .device = device };
    device.hub = hub;
    device.public.flags |= usb.USBDF_HUB;
    device.public.drivers[0] = "usb.library";

    if (device.public.speed == usbhc.USB_SPEED_SUPER) {
        hub.super = true;
        var descriptor: d.SSHubDescriptor = .{};
        const descriptor_bytes: *[@sizeOf(d.SSHubDescriptor)]u8 = @ptrCast(&descriptor);
        if (hubRequest(bus, hub, d.USB_DIR_IN | d.USB_RT_HUB, d.USB_REQ_GET_DESCRIPTOR, @as(u16, d.USB_DT_SS_HUB) << 8, 0, descriptor_bytes, @sizeOf(d.SSHubDescriptor)) != 0) return;
        hub.ports = @min(descriptor.num_ports, max_ports);
        hub.power_ms = @max(@as(u32, descriptor.power_on_to_good) * 2, 20);
        hub.fixed = descriptor.removable;
        hub.header_latency = descriptor.header_latency;
        hub.hub_delay = descriptor.hub_delay;
        // Its depth, before anything below it is reset: the hubs above it,
        // 0 on a root port.
        const depth: u16 = device.public.depth -| 1;
        if (hubRequest(bus, hub, d.USB_DIR_OUT | d.USB_RT_HUB, d.USB_REQ_SET_HUB_DEPTH, depth, 0, null, 0) != 0) return;
    } else {
        var descriptor: d.HubDescriptor = .{};
        const descriptor_bytes: *[@sizeOf(d.HubDescriptor)]u8 = @ptrCast(&descriptor);
        if (hubRequest(bus, hub, d.USB_DIR_IN | d.USB_RT_HUB, d.USB_REQ_GET_DESCRIPTOR, @as(u16, d.USB_DT_HUB) << 8, 0, descriptor_bytes, @sizeOf(d.HubDescriptor)) != 0) return;
        hub.ports = @min(descriptor.num_ports, max_ports);
        hub.power_ms = @max(@as(u32, descriptor.power_on_to_good) * 2, 20);
        hub.fixed = descriptor.removable;
    }

    var port: u8 = 1;
    while (port <= hub.ports) : (port += 1) _ = setPortFeature(bus, hub, port, d.USB_PORT_FEAT_POWER);
    delay(bus, hub.power_ms);

    port = 1;
    while (port <= hub.ports) : (port += 1) portChanged(bus, hub, port);

    // The status endpoint: the hub interface's interrupt IN.
    const config = device.public.config orelse return;
    var at: u32 = 0;
    while (nextDescriptor(device, at, d.USB_DT_ENDPOINT)) |found| : (at = found) {
        const endpoint: *align(1) const d.EndpointDescriptor = @ptrCast(config + found);
        if (endpoint.endpoint_address & d.USB_DIR_IN == 0) continue;
        if (endpoint.attributes & d.USB_ENDPOINT_XFERTYPE_MASK != d.USB_ENDPOINT_XFER_INT) continue;
        var io = controlRequest(device, bus.port.?);
        io.std.req.command = usbhc.UHCMD_INTXFER;
        io.endpoint = endpoint.endpoint_address;
        io.max_packet = @max(endpoint.max_packet_size & 0x7FF, 1);
        io.interval = @max(endpoint.interval, 1);
        io.nak_timeout = 0;
        hub.status = io;
        sendStatus(bus, hub);
        return;
    }
}

fn sendStatus(bus: *Bus, hub: *Hub) void {
    hub.bitmap = @splat(0);
    hub.status.std.data = &hub.bitmap;
    hub.status.std.length = @min((@as(u32, hub.ports) + 8) / 8, hub.bitmap.len);
    hub.pending = 1;
    bus.usb_base.sys_base.SendIO(&hub.status.std.req);
}

/// Every hub's status transfer that came back dealt with. On the bus's
/// process.
pub fn hubsChanged(bus: *Bus) void {
    const sys = bus.usb_base.sys_base;
    while (sys.GetMsg(bus.port.?)) |msg| {
        const req: *usbhc.IOUsbHC = @ptrCast(@alignCast(msg));
        const hub: *Hub = @alignCast(@fieldParentPtr("status", req));
        hub.pending = 0;
        hubChanged(bus, hub);
    }
}

/// A hub's status transfer came back: each port it names looked at, and
/// the transfer sent again.
fn hubChanged(bus: *Bus, hub: *Hub) void {
    const err = hub.status.std.req.err;
    if (err == usbhc.UHIOERR_DETACHED or err == exec.IOERR_ABORTED) return;
    // The root hub is the controller's own: nothing on a wire failed.
    if (err == usbhc.UHIOERR_HOSTERROR and isRootHub(hub)) {
        sdk.exec.kprintf(bus.usb_base.sys_base, "%s: bus %d: its controller stopped answering\n", .{ usb.USBNAME, bus.number });
        bus.wants_reset = true;
    }
    if (err == 0) {
        var port: u8 = 1;
        while (port <= hub.ports) : (port += 1) {
            if (hub.bitmap[port / 8] & (@as(u8, 1) << @intCast(port % 8)) != 0) portChanged(bus, hub, port);
        }
    } else {
        // A transfer that failed is tried again after a breath, rather
        // than at once and for ever.
        delay(bus, 100);
    }
    sendStatus(bus, hub);
}

/// One port of a hub looked at: its changes cleared, its power given back
/// after an over-current, and what was plugged in or pulled out dealt
/// with.
fn portChanged(bus: *Bus, hub: *Hub, port: u8) void {
    var state = portState(bus, hub, port) orelse return;
    if (state.status.change & d.USB_PORT_STAT_C_OVERCURRENT != 0) {
        _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_OVER_CURRENT);
        state = cooledDown(bus, hub, port) orelse return;
    }
    const status = state.status;
    const change = status.change;
    if (change & d.USB_PORT_STAT_C_ENABLE != 0) _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_ENABLE);
    if (change & d.USB_PORT_STAT_C_SUSPEND != 0) _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_SUSPEND);
    if (change & d.USB_PORT_STAT_C_RESET != 0) _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_RESET);
    const connection_changed = change & d.USB_PORT_STAT_C_CONNECTION != 0;
    if (connection_changed) _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_CONNECTION);
    const child = hub.children[port - 1];
    if (child != null and (connection_changed or status.status & d.USB_PORT_STAT_CONNECTION == 0)) {
        detach(bus, child.?);
        hub.children[port - 1] = null;
    }
    if (hub.children[port - 1] != null) return;
    if (hub.super and state.needsWarmReset()) {
        // What is on the link shows as a connection once it is back.
        _ = setPortFeature(bus, hub, port, d.USB_PORT_FEAT_BH_PORT_RESET);
    } else if (status.status & d.USB_PORT_STAT_CONNECTION != 0) {
        connect(bus, hub, port);
    }
}

/// How long an over-current is given to pass before the port's power is
/// given back.
const overcurrent_cool_ms = 100;

/// A port a hub took the power of for an over-current, after the cause
/// had its time to pass: its power given back - where it is gone and the
/// over-current is not still there - and its state as it then is. A hub
/// turns the power off, and only the host turns it on again (USB 2.0
/// 11.12.5): until then the port shows nothing in it. A port whose
/// over-current stays is left without power.
fn cooledDown(bus: *Bus, hub: *Hub, port: u8) ?PortState {
    delay(bus, overcurrent_cool_ms);
    const state = portState(bus, hub, port) orelse return null;
    const status = state.status.status;
    if (status & d.USB_PORT_STAT_POWER != 0 or status & d.USB_PORT_STAT_OVERCURRENT != 0) return state;
    if (setPortFeature(bus, hub, port, d.USB_PORT_FEAT_POWER) != 0) return state;
    delay(bus, hub.power_ms);
    return portState(bus, hub, port);
}

/// Something plugged into a port: debounced, reset, set up.
fn connect(bus: *Bus, hub: *Hub, port: u8) void {
    delay(bus, 100);
    const state = portState(bus, hub, port) orelse return;
    var status = state.status;
    if (status.status & d.USB_PORT_STAT_CONNECTION == 0) return;
    const reset = if (hub.super and state.needsWarmReset()) d.USB_PORT_FEAT_BH_PORT_RESET else d.USB_PORT_FEAT_RESET;
    if (setPortFeature(bus, hub, port, reset) != 0) return;
    var waited: u32 = 0;
    while (waited < 500) : (waited += 10) {
        delay(bus, 10);
        status = portStatus(bus, hub, port) orelse return;
        if (status.change & d.USB_PORT_STAT_C_RESET != 0 or status.status & d.USB_PORT_STAT_RESET == 0) break;
    }
    _ = clearPortFeature(bus, hub, port, d.USB_PORT_FEAT_C_RESET);
    if (status.status & d.USB_PORT_STAT_ENABLE == 0) return;
    const speed: u8 = if (status.status & d.USB_PORT_STAT_SUPER_SPEED != 0)
        usbhc.USB_SPEED_SUPER
    else if (status.status & d.USB_PORT_STAT_LOW_SPEED != 0)
        usbhc.USB_SPEED_LOW
    else if (status.status & d.USB_PORT_STAT_HIGH_SPEED != 0)
        usbhc.USB_SPEED_HIGH
    else
        usbhc.USB_SPEED_FULL;
    // The device's ten milliseconds to recover from the reset.
    delay(bus, 10);
    const device = attach(bus, hub, port, speed);
    hub.children[port - 1] = device;
    if (device == null or device.?.public.flags & usb.USBDF_FAILED != 0) notAnswered(bus, hub, port);
}

/// Whether `hub` is the controller's own.
fn isRootHub(hub: *const Hub) bool {
    return hub.device.public.hub == null;
}

/// A device that was found on a port and did not answer, said so; and on a
/// root port it cannot be pulled out of, the controller to be reset.
fn notAnswered(bus: *Bus, hub: *const Hub, port: u8) void {
    // DeviceRemovable names the first fifteen ports; one past them can
    // be pulled out.
    const fixed = isRootHub(hub) and port < 16 and hub.fixed & (@as(u16, 1) << @intCast(port)) != 0;
    sdk.exec.kprintf(bus.usb_base.sys_base, "%s: bus %d: the device on port %d of the hub at address %d does not answer\n", .{ usb.USBNAME, bus.number, @as(u32, port), @as(u32, hub.device.public.address) });
    if (fixed) bus.wants_reset = true;
}
