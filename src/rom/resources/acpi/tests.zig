// SPDX-License-Identifier: MPL-2.0
//! acpi.resource working as a whole, on the host: made from its ROM tag
//! on the ROM's exec, its memory exec's pool, its calls made through the
//! jump table. These tests are apart from acpi.zig because that file is
//! tools/acpicheck's root as well and holds nothing but the SDK; the
//! interpreter's own tests, which need no exec, are with its code.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const acpi = sdk.resources.acpi;

const acpi_base = @import("acpi_base.zig");
const acpi_init = @import("acpi_init.zig");
const AcpiBase = acpi_base.AcpiBase;
const namespace = @import("namespace/_namespace.zig");
const Node = namespace.Node;
const load = @import("aml/load.zig");
const builder = @import("tests/builder.zig");

const testing = std.testing;
const kexec = @import("../../libs/exec/exec.zig");

test {
    _ = @import("acpi.zig");
    _ = @import("acpi_lvo.zig");
    _ = @import("object/_object.zig");
    _ = @import("namespace/_namespace.zig");
    _ = @import("namespace/findacpinode.zig");
    _ = @import("namespace/nextacpidevice.zig");
    _ = @import("namespace/nextacpizone.zig");
    _ = @import("aml/_aml.zig");
    _ = @import("aml/opcodes.zig");
    _ = @import("aml/load.zig");
    _ = @import("tables/_tables.zig");
    _ = @import("interpreter/convert.zig");
    _ = @import("interpreter/store.zig");
    _ = @import("interpreter/operators.zig");
    _ = @import("region/_region.zig");
    _ = @import("tests/executor.zig");
    _ = @import("tests/fields.zig");
    _ = @import("tests/template.zig");
    _ = @import("tests/start.zig");
    _ = @import("tests/idle.zig");
    _ = @import("tests/speed.zig");
    _ = @import("tests/events.zig");
    _ = @import("tests/sleep.zig");
    _ = @import("tests/ec.zig");
    _ = @import("tests/bridges.zig");
    _ = @import("tests/sockets.zig");
    _ = @import("tests/resolve.zig");
}

fn setUp() !*AcpiBase {
    try kexec.setUp();
    const made = kexec.InitResident(kexec.SysBase, &acpi_init.acpi_resource_tag, null) orelse return error.NoResource;
    return @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));
}

/// The namespace given back name by name, so that a block it forgets is
/// a leak, then the pool, then the resource.
fn tearDown(ab: *AcpiBase) !void {
    namespace.discard(ab);
    ab.sys_base.DeletePool(ab.pool);
    kexec.RemResource(kexec.SysBase, @ptrCast(&ab.lib));
    kexec.freeLibraryMemory(kexec.SysBase, &ab.lib);
    try kexec.expectNoLeaks();
}

/// The resource as a program calls it, through its jump table.
fn call(ab: *AcpiBase) *sdk.interface.acpi.AcpiBase {
    return @ptrCast(ab);
}

test "made on a machine without the firmware's tables: the names it starts with, and nothing loaded" {
    const ab = try setUp();
    defer kexec.deinit();
    try testing.expect(ab.root != null);
    try testing.expectEqual(@as(u16, 0), ab.tables);
    try testing.expect(call(ab).FindAcpiNode(null, "\\_SB") != null);
    try testing.expect(call(ab).FindAcpiNode(null, "_OSI") != null);
    try testing.expect(call(ab).FindAcpiNode(null, "\\_SB.PCI0") == null);
    // \_SB and \_TZ are the only devices: the scopes the namespace has
    // from the start.
    const first = call(ab).NextAcpiDevice(null, null) orelse return error.NoDevice;
    try testing.expectEqual(namespace.nameOf("_SB"), @as(*Node, @ptrCast(@alignCast(first))).name);
    const second = call(ab).NextAcpiDevice(first, null) orelse return error.NoDevice;
    try testing.expectEqual(namespace.nameOf("_TZ"), @as(*Node, @ptrCast(@alignCast(second))).name);
    try testing.expect(call(ab).NextAcpiDevice(second, null) == null);
    try tearDown(ab);
}

test "IsAcpiStarted: not before a start, nor after one that found no tables; true once a start has started the machine" {
    const ab = try setUp();
    defer kexec.deinit();
    try testing.expect(!call(ab).IsAcpiStarted());
    try testing.expectEqual(acpi.ACPIERR_NO_TABLES, call(ab).StartAcpi());
    try testing.expect(!call(ab).IsAcpiStarted());
    // What StartAcpi sets as its last step where the start went through:
    // the host has no firmware to start.
    ab.started = true;
    try testing.expect(call(ab).IsAcpiStarted());
    try testing.expectEqual(acpi.ACPIERR_OK, call(ab).StartAcpi());
    try tearDown(ab);
}

test "GetAcpiTableRoot: none on a machine without the firmware's tables, the root kept where there is one; FormatAcpiValue through the jump table" {
    const ab = try setUp();
    defer kexec.deinit();
    try testing.expectEqual(@as(usize, 0), call(ab).GetAcpiTableRoot());
    // What init keeps where the board's part names a root that holds: the
    // host has no such part.
    ab.firmware = 0x7FB7_E014;
    try testing.expectEqual(@as(usize, 0x7FB7_E014), call(ab).GetAcpiTableRoot());
    ab.firmware = 0;
    var text: [16]u8 = undefined;
    const identity: acpi.AcpiValue = .{ .kind = acpi.ACPI_VALUE_INTEGER, .integer = 0x080AD041 };
    try testing.expectEqual(@as(u32, 7), call(ab).FormatAcpiValue(&identity, acpi.ACPI_FORMATF_IDENTITY, &text, text.len));
    try testing.expectEqualStrings("PNP0A08", std.mem.sliceTo(&text, 0));
    try testing.expectEqual(@as(u32, 9), call(ab).FormatAcpiValue(&identity, acpi.ACPI_FORMATF_DECIMAL, &text, text.len));
    try testing.expectEqualStrings("134926401", std.mem.sliceTo(&text, 0));
    try tearDown(ab);
}

test "a table loaded into exec's pool, its devices found through the jump table, all of it given back" {
    const ab = try setUp();
    defer kexec.deinit();
    var table = builder.Table.init(testing.allocator, "DSDT", 2);
    defer table.deinit();
    try table.scope("\\_SB", struct {
        fn body(sb: *builder.Table) anyerror!void {
            try sb.device("PWRB", struct {
                fn body(button: *builder.Table) anyerror!void {
                    try button.nameInteger("_HID", 0x0C0CD041); // EisaId ("PNP0C0C")
                    try button.method("_STA", 0, &.{ 0xA4, 0x0A, 0x0F }); // Return (0x0F)
                }
            }.body);
            try sb.device("PCI0", struct {
                fn body(pci: *builder.Table) anyerror!void {
                    try pci.nameText("_HID", "PNP0A08");
                    try pci.nameOf("_CRS", struct {
                        fn data(crs: *builder.Table) anyerror!void {
                            try crs.buffer(4, &.{ 0x79, 0x00 });
                        }
                    }.data);
                    try pci.region("PCFG", 2, 0, 0x100);
                    try pci.field("PCFG", 0x01, &.{
                        .{ .name = "VID", .bits = 16 },
                        .{ .name = "DID", .bits = 16 },
                    });
                }
            }.body);
        }
    }.body);
    const loaded = load.loadTable(ab, .{ .code = try table.finish(), .index = 1 });
    try testing.expectEqual(@as(u32, 0), loaded.unknown + loaded.broken + loaded.missing + loaded.again);
    try testing.expectEqual(@as(u32, 9), loaded.names);
    const button = call(ab).NextAcpiDevice(null, "PNP0C0C") orelse return error.NoButton;
    try testing.expect(call(ab).FindAcpiNode(button, "_STA") != null);
    const pci = call(ab).NextAcpiDevice(null, "PNP0A08") orelse return error.NoBus;
    try testing.expectEqual(pci, call(ab).FindAcpiNode(null, "\\_SB.PCI0").?);
    try testing.expect(call(ab).FindAcpiNode(pci, "DID") != null);
    try tearDown(ab);
}

test "a device's resources read through the jump table, and the block given back to exec's pool" {
    const ab = try setUp();
    defer kexec.deinit();
    var table = builder.Table.init(testing.allocator, "DSDT", 2);
    defer table.deinit();
    try table.scope("\\_SB", struct {
        fn body(sb: *builder.Table) anyerror!void {
            try sb.device("HPET", struct {
                fn body(timer: *builder.Table) anyerror!void {
                    try timer.nameInteger("_HID", 0x0301D041); // EisaId ("PNP0103")
                    try timer.nameOf("_CRS", struct {
                        fn data(crs: *builder.Table) anyerror!void {
                            // Memory32Fixed (ReadOnly, 0xFED00000, 0x400)  IRQNoFlags () {0, 8}
                            try crs.buffer(17, &.{ 0x86, 0x09, 0x00, 0x00, 0x00, 0x00, 0xD0, 0xFE, 0x00, 0x04, 0x00, 0x00, 0x22, 0x01, 0x01, 0x79, 0x00 });
                        }
                    }.data);
                }
            }.body);
            try sb.device("NULL", struct {
                fn body(empty: *builder.Table) anyerror!void {
                    try empty.nameOf("_CRS", struct {
                        fn data(crs: *builder.Table) anyerror!void {
                            try crs.buffer(2, &.{ 0x79, 0x00 });
                        }
                    }.data);
                }
            }.body);
        }
    }.body);
    const loaded = load.loadTable(ab, .{ .code = try table.finish(), .index = 1 });
    try testing.expectEqual(@as(u32, 0), loaded.unknown + loaded.broken + loaded.missing + loaded.again);
    const timer = call(ab).NextAcpiDevice(null, "PNP0103") orelse return error.NoTimer;
    var err: u32 = 99;
    const resources = call(ab).GetAcpiResources(timer, &err) orelse return error.NoResources;
    try testing.expectEqual(acpi.ACPIERR_OK, err);
    try testing.expectEqual(@as(u32, 2), resources.count);
    try testing.expectEqual(acpi.ACPI_RES_MEMORY, resources.items[0].kind);
    try testing.expectEqual(@as(u32, 0), resources.items[0].flags);
    try testing.expectEqual(@as(u64, 0xFED0_0000), resources.items[0].data.range.minimum);
    try testing.expectEqual(@as(u64, 0x400), resources.items[0].data.range.length);
    const interrupt = resources.items[1].data.interrupt;
    try testing.expectEqualSlices(u32, &.{ 0, 8 }, interrupt.numbers[0..interrupt.count]);
    call(ab).FreeAcpiResources(resources);
    // A template of nothing but its end tag: no resources, which is not
    // none to read.
    const empty = call(ab).FindAcpiNode(null, "\\_SB.NULL") orelse return error.NoDevice;
    const nothing = call(ab).GetAcpiResources(empty, &err) orelse return error.NoResources;
    try testing.expectEqual(@as(u32, 0), nothing.count);
    call(ab).FreeAcpiResources(nothing);
    try testing.expect(call(ab).GetAcpiResources(null, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NO_TEMPLATE, err);
    try tearDown(ab);
}

test "StartAcpi on a machine without the firmware's tables; a value evaluated, its path read and the block given back through the jump table" {
    const ab = try setUp();
    defer kexec.deinit();
    try testing.expectEqual(acpi.ACPIERR_NO_TABLES, call(ab).StartAcpi());
    var table = builder.Table.init(testing.allocator, "DSDT", 2);
    defer table.deinit();
    try table.scope("\\_SB", struct {
        fn body(sb: *builder.Table) anyerror!void {
            try sb.device("DEV1", struct {
                fn body(dev: *builder.Table) anyerror!void {
                    try dev.nameText("_HID", "ABCD0001");
                    try dev.method("_STA", 0, &.{ 0xA4, 0x0A, 0x0F }); // Return (0x0F)
                    try dev.nameOf("_PRW", struct {
                        fn data(prw: *builder.Table) anyerror!void {
                            try prw.packageOf(2, struct {
                                fn elements(list: *builder.Table) anyerror!void {
                                    try list.integer(0x0D);
                                    try list.integer(3);
                                }
                            }.elements);
                        }
                    }.data);
                }
            }.body);
        }
    }.body);
    const loaded = load.loadTable(ab, .{ .code = try table.finish(), .index = 1 });
    try testing.expectEqual(@as(u32, 0), loaded.unknown + loaded.broken + loaded.missing + loaded.again);
    const device = call(ab).NextAcpiDevice(null, "ABCD0001") orelse return error.NoDevice;
    var err: u32 = 99;
    const status = call(ab).EvaluateAcpi(device, "_STA", null, 0, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPIERR_OK, err);
    try testing.expectEqual(@as(u64, 0x0F), status.integer);
    call(ab).FreeAcpiValue(status);
    const wake = call(ab).EvaluateAcpi(null, "\\_SB.DEV1._PRW", null, 0, &err) orelse return error.NoValue;
    try testing.expectEqual(acpi.ACPI_VALUE_PACKAGE, wake.kind);
    try testing.expectEqual(@as(u32, 2), wake.count);
    try testing.expectEqual(@as(u64, 3), wake.to.elements[1].integer);
    call(ab).FreeAcpiValue(wake);
    var path: [namespace.PATH_ROOM]u8 = undefined;
    try testing.expectEqual(@as(u32, 9), call(ab).GetAcpiPath(device, &path, path.len));
    try testing.expectEqualStrings("\\_SB.DEV1", std.mem.sliceTo(&path, 0));
    try tearDown(ab);
}
