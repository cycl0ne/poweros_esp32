// SPDX-License-Identifier: MPL-2.0
//! The sockets each USB controller's ports are brought out to, as the
//! namespace describes them, handed to the board's list of parts as the
//! start ends. Below each host bridge handed over (bridges.zig), every
//! device with an `_ADR` whose
//! function the configuration space shows to be an xHCI controller
//! (class 0C0330) - on the host bridge's own bus, or on the secondary
//! bus of a bridge described above it - and whose root hub is described
//! (a device below it whose `_ADR` is 0) becomes the part of its PCI
//! function (PARTKIND_PCI_FUNCTION), labelled with its path, with a
//! socket for each of the root hub's ports that is described: a device
//! below the root hub whose `_ADR` is the controller's number for the
//! port, as its registers number them.
//!
//! **A socket** is what the port's `_UPC` and `_PLD` say:
//! - `_UPC`, a package: its first element whether anything can be
//!   plugged into the port, its second what - USB-A, USB-A with USB 3's
//!   contacts, USB-C (with or without the switch that turns its plug
//!   either way, or of USB 2 alone), USB-B of either USB, a mini or a
//!   micro socket, or 0xFF for what is wired inside the machine;
//! - `_PLD`, a package of buffers, of which the first says whether the
//!   socket is on the case where a person sees it (bit 64), the number
//!   the machine gives it among the sockets beside it (its group
//!   position, bits 87 to 94) - the USB 2 and the USB 3 port of one
//!   socket share it -, and the side of the case (the panel, bits 67 to
//!   69). The side is taken only where the buffer says the socket's shape
//!   (bits 74 to 77) is other than round: no USB socket is round, and a
//!   `_PLD` that says so is one whose fields were left 0, for which the
//!   first panel, the top, says nothing.
//!
//! Each part's tag list, its path and its sockets are a record of the
//! resource's memory, kept for as long as the machine runs - a part's
//! tags are read for as long as that -, on a chain in the base, which
//! the namespace's discard gives back (`forget`).

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const TagItem = utility.TagItem;
const st = sdk.expansion.systemtags;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const machine = @import("../machine/_machine.zig");
const namespace = @import("../namespace/_namespace.zig");
const Node = namespace.Node;
const interpreter = @import("../interpreter/_interpreter.zig");
const _start = @import("_start.zig");
const routing = @import("routing.zig");
const integerOf = @import("bridges.zig").integerOf;

/// The class, subclass and programming interface of an xHCI controller,
/// and where they are in a function's configuration space (above its
/// revision).
const XHCI_CLASS = 0x0C0330;
const CONFIG_CLASS = 0x08;
/// How deep below a host bridge the bridges are followed.
const MOST_DEPTH = 8;
/// The most sockets one controller's part has.
pub const MOST_SOCKETS = 32;
/// Room for every tag the part has, once each.
const MOST_TAGS = 10;
/// The name its part goes by: the chip's.
const CHIP_NAME = "xhci";

/// `_PLD`'s first buffer, read as the word at its byte 8: the bits named
/// above, counted from bit 64.
const PLD_WORD = 8;
const PLD_VISIBLE: u32 = 1 << 0;
const PLD_PANEL_SHIFT = 3;
const PLD_SHAPE_SHIFT = 10;
const PLD_POSITION_SHIFT = 23;
/// `_PLD`'s panels, in their order: top, bottom, left, right, front,
/// back, and one it does not know.
const panels = [_]u8{ st.USBSIDE_TOP, st.USBSIDE_BOTTOM, st.USBSIDE_LEFT, st.USBSIDE_RIGHT, st.USBSIDE_FRONT, st.USBSIDE_BACK, st.USBSIDE_UNKNOWN };

/// One controller's part: its tag list, the path it is labelled with,
/// its sockets, and the next controller's record.
pub const Function = extern struct {
    tags: [MOST_TAGS]TagItem,
    path: [namespace.PATH_ROOM]u8,
    sockets: [MOST_SOCKETS]st.UsbSocket,
    next: ?*Function,
};

/// What the walk below one host bridge needs.
const Walk = struct {
    ab: *AcpiBase,
    watch: ?*const _start.Watch,
    counts: *_start.Counts,
    segment: u16,
};

/// The controllers below the host bridge `host`, of segment `segment`
/// and whose first bus is `first_bus`, handed over: each one whose
/// sockets are described. The namespace is held.
pub fn hand(ab: *AcpiBase, watch: ?*const _start.Watch, host: *Node, segment: u16, first_bus: u8, counts: *_start.Counts) void {
    var walk: Walk = .{ .ab = ab, .watch = watch, .counts = counts, .segment = segment };
    below(&walk, host, first_bus, 0);
}

/// The devices described below `scope`, whose functions are on `bus`:
/// each controller among them handed over, and each bridge's followed to
/// its secondary bus.
fn below(walk: *Walk, scope: *Node, bus: u8, depth: u32) void {
    if (depth == MOST_DEPTH) return;
    var at = scope.first;
    while (at) |node| : (at = node.next) {
        if (node.kind() != .device) continue;
        const address = integerOf(walk.ab, walk.watch, node, "_ADR", walk.counts) orelse continue;
        const device = address >> 16 & 0xFFFF;
        const function = address & 0xFFFF;
        if (device > 31 or function > 7) continue;
        const pci: machine.Pci = .{ .segment = walk.segment, .bus = bus, .device = @intCast(device), .function = @intCast(function) };
        if (!routing.there(walk.ab, pci)) continue;
        const class = routing.configWord(walk.ab, pci, CONFIG_CLASS) orelse continue;
        if (class >> 8 == XHCI_CLASS) {
            controller(walk, node, pci);
            continue;
        }
        const secondary = routing.secondaryOf(walk.ab, pci) orelse continue;
        below(walk, node, secondary, depth + 1);
    }
}

/// The controller `node`, the function `pci`: its part made from its
/// root hub's ports and handed over, its record kept; said either way.
/// Nothing where none of its ports is described.
fn controller(walk: *Walk, node: *Node, pci: machine.Pci) void {
    const ab = walk.ab;
    const hub = rootHubOf(walk, node) orelse return;
    const memory = machine.allocBytes(ab, @sizeOf(Function)) orelse return;
    const record: *Function = @ptrCast(@alignCast(memory));
    record.* = .{ .tags = undefined, .path = undefined, .sockets = @splat(.{}), .next = null };
    var count: u32 = 0;
    var connectable: u32 = 0;
    var at = hub.first;
    while (at) |port| : (at = port.next) {
        if (port.kind() != .device) continue;
        const number = integerOf(ab, walk.watch, port, "_ADR", walk.counts) orelse continue;
        if (number == 0 or number > 0xFF) continue;
        const socket = socketOf(walk, port, @intCast(number)) orelse continue;
        if (count == MOST_SOCKETS) break;
        record.sockets[count] = socket;
        count += 1;
        if (socket.flags & st.USBSOCKETF_CONNECTABLE != 0) connectable += 1;
    }
    if (count == 0) {
        machine.freeBytes(ab, memory, @sizeOf(Function));
        return;
    }
    record.path[0] = 0;
    _ = namespace.pathOf(node, &record.path);
    const path: [*:0]const u8 = @ptrCast(&record.path);
    const address = @as(u32, pci.segment) << 16 | @as(u32, pci.bus) << 8 | @as(u32, pci.device) << 3 | pci.function;
    const tags = [_]TagItem{
        .{ .tag = st.PART_Kind, .data = st.PARTKIND_PCI_FUNCTION },
        .{ .tag = st.PART_Chip, .data = st.CHIP_XHCI },
        .{ .tag = st.PART_ChipName, .data = @intFromPtr(CHIP_NAME) },
        .{ .tag = st.PART_Bus, .data = st.BUS_PCI },
        .{ .tag = st.PART_PciAddress, .data = address },
        .{ .tag = st.PART_UsbSockets, .data = @intFromPtr(&record.sockets) },
        .{ .tag = st.PART_UsbSocketCount, .data = count },
        .{ .tag = st.PART_Label, .data = @intFromPtr(path) },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    @memcpy(record.tags[0..tags.len], &tags);
    if (!ab.machine.addPart(ab, &record.tags)) {
        machine.log(ab, exec.LOG_WARNING, "the USB controller %s: no part for it\n", .{path});
        machine.freeBytes(ab, memory, @sizeOf(Function));
        return;
    }
    record.next = ab.functions;
    ab.functions = record;
    machine.log(ab, exec.LOG_INFO, "the USB controller %s at %u.%u.%u: %u of its ports' sockets described, %u of them to plug into\n", .{
        path, @as(u32, pci.bus), @as(u32, pci.device), @as(u32, pci.function), count, connectable,
    });
}

/// The root hub described below the controller `node`: its device whose
/// `_ADR` is 0.
fn rootHubOf(walk: *Walk, node: *Node) ?*Node {
    var at = node.first;
    while (at) |child| : (at = child.next) {
        if (child.kind() != .device) continue;
        if ((integerOf(walk.ab, walk.watch, child, "_ADR", walk.counts) orelse continue) == 0) return child;
    }
    return null;
}

/// The socket the port `port`, the controller's port `number`, is
/// brought out to; null where it has neither `_UPC` nor `_PLD`.
fn socketOf(walk: *Walk, port: *Node, number: u8) ?st.UsbSocket {
    var socket: st.UsbSocket = .{ .port = number };
    const capabilities = capabilitiesOf(walk, port);
    const location = locationOf(walk, port);
    if (capabilities == null and location == null) return null;
    if (capabilities) |given| {
        if (given.connectable) socket.flags |= st.USBSOCKETF_CONNECTABLE;
        socket.kind = kindOf(given.kind);
    }
    if (location) |word| {
        if (word & PLD_VISIBLE != 0) socket.flags |= st.USBSOCKETF_VISIBLE;
        socket.position = @truncate(word >> PLD_POSITION_SHIFT);
        if (word >> PLD_SHAPE_SHIFT & 0xF != 0) socket.side = panels[@min(word >> PLD_PANEL_SHIFT & 7, panels.len - 1)];
    }
    return socket;
}

/// What `_UPC` says.
const Capabilities = struct {
    connectable: bool,
    kind: u64,
};

/// The port's `_UPC`; null where it has none, or it is no package of
/// at least two integers.
fn capabilitiesOf(walk: *Walk, port: *Node) ?Capabilities {
    const upc = _start.childOf(port, "_UPC") orelse return null;
    const answer = _start.evaluate(walk.ab, walk.watch, upc, &.{}) catch {
        walk.counts.failed += 1;
        return null;
    };
    defer interpreter.release(walk.ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return null,
    };
    const elements = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (elements.count < 2) return null;
    const connectable = _start.elementInteger(elements.elements[0]) orelse return null;
    const kind = _start.elementInteger(elements.elements[1]) orelse return null;
    return .{ .connectable = connectable != 0, .kind = kind };
}

/// The word at byte 8 of the port's first `_PLD` buffer; null where it
/// has none, or the buffer is shorter.
fn locationOf(walk: *Walk, port: *Node) ?u32 {
    const pld = _start.childOf(port, "_PLD") orelse return null;
    const answer = _start.evaluate(walk.ab, walk.watch, pld, &.{}) catch {
        walk.counts.failed += 1;
        return null;
    };
    defer interpreter.release(walk.ab, answer);
    const held = switch (answer) {
        .object => |held| held,
        else => return null,
    };
    const buffers = switch (held.value) {
        .package => |package| package,
        else => return null,
    };
    if (buffers.count == 0) return null;
    const first = buffers.elements[0] orelse return null;
    const bytes = switch (first.value) {
        .buffer => |buffer| buffer.slice(),
        else => return null,
    };
    if (bytes.len < PLD_WORD + 4) return null;
    return @as(u32, bytes[PLD_WORD]) | @as(u32, bytes[PLD_WORD + 1]) << 8 | @as(u32, bytes[PLD_WORD + 2]) << 16 | @as(u32, bytes[PLD_WORD + 3]) << 24;
}

/// `_UPC`'s connector types as USBSOCKET_*.
fn kindOf(given: u64) u8 {
    return switch (given) {
        0x00 => st.USBSOCKET_A,
        0x03 => st.USBSOCKET_A3,
        0x04, 0x07 => st.USBSOCKET_B,
        0x01, 0x05, 0x06 => st.USBSOCKET_MICRO,
        0x08, 0x09, 0x0A => st.USBSOCKET_C,
        0xFF => st.USBSOCKET_INTERNAL,
        else => st.USBSOCKET_UNKNOWN,
    };
}

/// The records given back, as the namespace is discarded.
pub fn forget(ab: *AcpiBase) void {
    while (ab.functions) |record| {
        ab.functions = record.next;
        machine.freeBytes(ab, @ptrCast(record), @sizeOf(Function));
    }
}
