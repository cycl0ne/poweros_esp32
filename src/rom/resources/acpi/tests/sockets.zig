// SPDX-License-Identifier: MPL-2.0
//! The USB controllers' sockets, handed over after their host bridge: an
//! xHCI controller found by its `_ADR` below a root port and by its
//! class in configuration space, its root hub's ports read through
//! their `_UPC` and `_PLD` - as a NucBox's methods build them, a
//! package's elements stored and a buffer's fields made over the
//! package's buffer, and as names - into the part of its PCI function,
//! with the side of the case only where the `_PLD` gives the socket a
//! shape. A function of another class, a controller with no port
//! described and one the configuration space does not have, passed
//! over.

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
const byte = aml.byte;
const dword = aml.dword;
const nameOf = aml.nameOf;
const ZERO = aml.ZERO;
const ONE = aml.ONE;

/// PNP0A08, as EISAID () compresses it.
const EXPRESS = dword(0x080A_D041);

fn device(comptime path: []const u8, comptime body: []const u8) []const u8 {
    return aml.pkg(aml.DEVICE, name(path) ++ body);
}

/// A root hub's port: its `_ADR` and its `_UPC` and `_PLD`, as methods
/// that answer the NucBox's `GUPC` and `GPLD` of `capabilities` and
/// `placed`.
fn port(comptime path: []const u8, comptime number: u8, comptime capabilities: []const u8, comptime placed: []const u8) []const u8 {
    return device(path, code(.{
        nameOf("_ADR", byte(number)),
        aml.method("_UPC", 0, code(.{ aml.RETURN, name("\\GUPC"), capabilities })),
        aml.method("_PLD", 0, code(.{ aml.RETURN, name("\\GPLD"), placed })),
    }));
}

/// `_PLD`'s first buffer with its revision, and the word at its byte 8
/// as given.
fn location(comptime word: u32) [16]u8 {
    var bytes: [16]u8 = @splat(0);
    bytes[0] = 0x02;
    std.mem.writeInt(u32, bytes[8..12], word, .little);
    return bytes;
}

/// A socket at the back, a vertical rectangle, the third beside the
/// others; one that says it is on the top, round.
const BACK = location(1 << 0 | 5 << 3 | 3 << 10 | 3 << 23);
const ROUND = location(1 << 0 | 0 << 3 | 0 << 10 | 4 << 23);

const sockets = aml.table("DSDT", 2, code(.{
    // A package's elements stored, and a buffer's fields made over the
    // package's buffer and written: the NucBox's.
    aml.method("GUPC", 0x0A, code(.{
        nameOf("PCKG", aml.package(4, code(.{ byte(0xFF), byte(0xFF), ZERO, ZERO }))),
        code(.{ aml.STORE, aml.ARG0, aml.INDEX, name("PCKG"), ZERO, ZERO }),
        code(.{ aml.STORE, aml.ARG1, aml.INDEX, name("PCKG"), ONE, ZERO }),
        code(.{ aml.RETURN, name("PCKG") }),
    })),
    aml.method("GPLD", 0x0A, code(.{
        nameOf("PCKG", aml.package(1, aml.buffer(byte(0x10), ""))),
        code(.{ aml.CREATE_FIELD, aml.DEREF_OF, aml.INDEX, name("PCKG"), ZERO, ZERO, ZERO, byte(7), name("REV_") }),
        code(.{ aml.STORE, byte(2), name("REV_") }),
        code(.{ aml.CREATE_FIELD, aml.DEREF_OF, aml.INDEX, name("PCKG"), ZERO, ZERO, byte(0x40), ONE, name("VISI") }),
        code(.{ aml.STORE, aml.ARG0, name("VISI") }),
        code(.{ aml.CREATE_FIELD, aml.DEREF_OF, aml.INDEX, name("PCKG"), ZERO, ZERO, byte(0x57), byte(8), name("GPOS") }),
        code(.{ aml.STORE, aml.ARG1, name("GPOS") }),
        code(.{ aml.RETURN, name("PCKG") }),
    })),
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        device("PCI0", code(.{
            nameOf("_HID", EXPRESS),
            // A root port, its bus 0x65: the controller on it, and a
            // function of another class beside it with a root hub of
            // its own.
            device("GP17", code(.{
                nameOf("_ADR", dword(0x0008_0001)),
                device("XHC0", code(.{
                    nameOf("_ADR", byte(3)),
                    device("RHUB", code(.{
                        nameOf("_ADR", ZERO),
                        port("PRT1", 1, code(.{ ONE, ZERO }), code(.{ ONE, ONE })),
                        port("PRT3", 3, code(.{ ONE, byte(0x09) }), code(.{ ONE, byte(3) })),
                        port("PRT4", 4, code(.{ ONE, byte(0x03) }), code(.{ ONE, byte(4) })),
                        port("PRT5", 5, code(.{ ZERO, byte(0xFF) }), code(.{ ZERO, byte(5) })),
                        // Its _UPC alone, as names.
                        device("PRT6", code(.{
                            nameOf("_ADR", byte(6)),
                            nameOf("_UPC", aml.package(4, code(.{ ONE, byte(0x0A), ZERO, ZERO }))),
                        })),
                        // A side, and a side said by a round shape.
                        device("PRT7", code(.{
                            nameOf("_ADR", byte(7)),
                            nameOf("_UPC", aml.package(4, code(.{ ONE, byte(0x03), ZERO, ZERO }))),
                            nameOf("_PLD", aml.package(1, aml.buffer(byte(16), &BACK))),
                        })),
                        device("PRT8", code(.{
                            nameOf("_ADR", byte(8)),
                            nameOf("_UPC", aml.package(4, code(.{ ONE, ZERO, ZERO, ZERO }))),
                            nameOf("_PLD", aml.package(1, aml.buffer(byte(16), &ROUND))),
                        })),
                        // Neither.
                        device("PRT9", code(.{nameOf("_ADR", byte(9))})),
                    })),
                })),
                device("NHI0", code(.{
                    nameOf("_ADR", byte(5)),
                    device("RHUB", code(.{
                        nameOf("_ADR", ZERO),
                        port("PRT1", 1, code(.{ ONE, byte(0x09) }), code(.{ ONE, ONE })),
                    })),
                })),
            })),
            // A controller on the host bridge's bus whose root hub
            // describes no port; one the configuration space does not
            // have.
            device("XHC1", code(.{
                nameOf("_ADR", dword(0x0014_0000)),
                device("RHUB", code(.{nameOf("_ADR", ZERO)})),
            })),
            device("XHC2", code(.{
                nameOf("_ADR", dword(0x0015_0000)),
                device("RHUB", code(.{
                    nameOf("_ADR", ZERO),
                    port("PRT1", 1, code(.{ ONE, ZERO }), code(.{ ONE, ONE })),
                })),
            })),
        })),
    })),
}));

/// The configuration space: the root port at 0.8.1, a bridge whose
/// secondary bus is 0x65; the controllers at 0x65.0.3 and 0.0x14.0, an
/// xHCI's class; USB4's host interface at 0x65.0.5.
fn socketsInSpace(test_machine: *TestMachine) !void {
    const space = hardware_acpi.SPACE_PCI_CONFIG;
    const functions = [_]struct { function: u32, class: u32 }{
        .{ .function = 0x00_08_01, .class = 0x06_04_00 },
        .{ .function = 0x65_00_03, .class = 0x0C_03_30 },
        .{ .function = 0x65_00_05, .class = 0x0C_03_40 },
        .{ .function = 0x00_14_00, .class = 0x0C_03_30 },
    };
    for (functions) |function| {
        try test_machine.pokeAt(space, function.function, 0x00, 0x22);
        try test_machine.pokeAt(space, function.function, 0x01, 0x10);
        try test_machine.pokeAt(space, function.function, 0x09, @truncate(function.class));
        try test_machine.pokeAt(space, function.function, 0x0A, @truncate(function.class >> 8));
        try test_machine.pokeAt(space, function.function, 0x0B, @truncate(function.class >> 16));
    }
    try test_machine.pokeAt(space, 0x00_08_01, 0x0E, 0x01);
    try test_machine.pokeAt(space, 0x00_08_01, 0x19, 0x65);
}

/// What the first item of `tag` in `tags` holds; null where it has none.
fn dataOf(tags: [*]const TagItem, tag: utility.Tag) ?usize {
    var at: usize = 0;
    while (tags[at].tag != utility.TAG_DONE) : (at += 1) {
        if (tags[at].tag == tag) return tags[at].data;
    }
    return null;
}

fn socketsOf(tags: [*]const TagItem) []const st.UsbSocket {
    const each: [*]const st.UsbSocket = @ptrFromInt(dataOf(tags, st.PART_UsbSockets) orelse return &.{});
    return each[0 .. dataOf(tags, st.PART_UsbSocketCount) orelse 0];
}

fn expectSocket(socket: st.UsbSocket, number: u8, kind: u8, flags: u8, side: u8, position: u8) !void {
    try testing.expectEqual(number, socket.port);
    try testing.expectEqual(kind, socket.kind);
    try testing.expectEqual(flags, socket.flags);
    try testing.expectEqual(side, socket.side);
    try testing.expectEqual(position, socket.position);
}

const VISIBLE = st.USBSOCKETF_CONNECTABLE | st.USBSOCKETF_VISIBLE;

test "a controller's sockets in its PCI function's part, after its host bridge's: each port's _UPC and _PLD, by methods and by names" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, sockets);
    defer namespace.discard(ab);
    try socketsInSpace(&test_machine);
    ab.pci_config = 0xE000_0000;
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));

    // The host bridge, then its one controller with sockets.
    try testing.expectEqual(@as(u32, 2), test_machine.part_count);
    try testing.expectEqual(@as(?usize, st.PARTKIND_PCI), dataOf(test_machine.parts[0], st.PART_Kind));
    const part = test_machine.parts[1];
    try testing.expectEqual(@as(?usize, st.PARTKIND_PCI_FUNCTION), dataOf(part, st.PART_Kind));
    try testing.expectEqual(@as(?usize, st.CHIP_XHCI), dataOf(part, st.PART_Chip));
    try testing.expectEqual(@as(?usize, st.BUS_PCI), dataOf(part, st.PART_Bus));
    try testing.expectEqual(@as(?usize, 0x65 << 8 | 0 << 3 | 3), dataOf(part, st.PART_PciAddress));
    const label: [*:0]const u8 = @ptrFromInt(dataOf(part, st.PART_Label).?);
    try testing.expectEqualStrings("\\_SB.PCI0.GP17.XHC0", std.mem.span(label));

    const each = socketsOf(part);
    try testing.expectEqual(@as(usize, 7), each.len);
    try expectSocket(each[0], 1, st.USBSOCKET_A, VISIBLE, st.USBSIDE_UNKNOWN, 1);
    try expectSocket(each[1], 3, st.USBSOCKET_C, VISIBLE, st.USBSIDE_UNKNOWN, 3);
    try expectSocket(each[2], 4, st.USBSOCKET_A3, VISIBLE, st.USBSIDE_UNKNOWN, 4);
    try expectSocket(each[3], 5, st.USBSOCKET_INTERNAL, 0, st.USBSIDE_UNKNOWN, 5);
    try expectSocket(each[4], 6, st.USBSOCKET_C, st.USBSOCKETF_CONNECTABLE, st.USBSIDE_UNKNOWN, 0);
    try expectSocket(each[5], 7, st.USBSOCKET_A3, VISIBLE, st.USBSIDE_BACK, 3);
    try expectSocket(each[6], 8, st.USBSOCKET_A, VISIBLE, st.USBSIDE_UNKNOWN, 4);
}

test "a controller whose part could not be added is said, and nothing of it kept" {
    // Room for the host bridge's part alone.
    var test_machine: TestMachine = .{ .parts_room = 1 };
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, sockets);
    defer namespace.discard(ab);
    try socketsInSpace(&test_machine);
    ab.pci_config = 0xE000_0000;
    try testing.expectEqual(acpi.ACPIERR_OK, _start.run(ab, null));
    try testing.expectEqual(@as(u32, 1), test_machine.part_count);
    try testing.expect(ab.bridges != null);
    try testing.expect(ab.functions == null);
}
