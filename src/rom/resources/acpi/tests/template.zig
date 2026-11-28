// SPDX-License-Identifier: MPL-2.0
//! The resource templates' tests: a template of every descriptor the
//! specification defines, as the ASL compiler writes it, read and checked
//! against the values its macro was given; the templates refused and
//! those kept with what is not known; and GetAcpiResources over a
//! namespace - a device's `_CRS` as data and as a method, a `_PRS`, and
//! each reason it answers none.
//!
//! The bytes are iasl's (20251212) for the macro above each.

const std = @import("std");
const testing = std.testing;
const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiResource = acpi.AcpiResource;
const AcpiBase = @import("../acpi_base.zig").AcpiBase;
const namespace = @import("../namespace/_namespace.zig");
const decode = @import("../template/decode.zig");
const GetAcpiResources = @import("../template/getacpiresources.zig").GetAcpiResources;
const FreeAcpiResources = @import("../template/freeacpiresources.zig").FreeAcpiResources;
const TestMachine = @import("machine.zig").TestMachine;
const run = @import("run.zig");
const aml = @import("aml.zig");
const code = aml.code;
const method = aml.method;
const name = aml.name;
const byte = aml.byte;
const word = aml.word;
const buffer = aml.buffer;
const nameOf = aml.nameOf;

// --- reading the bytes -----------------------------------------------------------------

/// A template read as GetAcpiResources reads it, both passes, into the
/// test's memory.
const Read = struct {
    memory: []u64,
    items: []const AcpiResource,

    fn deinit(read: Read) void {
        testing.allocator.free(read.memory);
    }
};

fn readOf(bytes: []const u8) !Read {
    var counting: decode.Writer = .{};
    if (decode.read(bytes, &counting)) |_| return error.Broken;
    const items_bytes = @as(usize, counting.count) * @sizeOf(AcpiResource);
    const memory = try testing.allocator.alloc(u64, (items_bytes + counting.used + 7) / 8 + 1);
    const block: [*]u8 = @ptrCast(memory.ptr);
    const items: [*]AcpiResource = @ptrCast(memory.ptr);
    var writing: decode.Writer = .{ .items = items, .tail = block + items_bytes };
    try testing.expectEqual(@as(?u32, null), decode.read(bytes, &writing));
    try testing.expectEqual(counting.count, writing.count);
    try testing.expectEqual(counting.used, writing.used);
    return .{ .memory = memory, .items = items[0..writing.count] };
}

/// The one resource `bytes` holds.
fn only(bytes: []const u8) !struct { Read, AcpiResource } {
    const read = try readOf(bytes);
    errdefer read.deinit();
    try testing.expectEqual(@as(usize, 1), read.items.len);
    return .{ read, read.items[0] };
}

fn expectNumbers(comptime T: type, expected: []const T, numbers: [*]const T, count: u32) !void {
    try testing.expectEqualSlices(T, expected, numbers[0..count]);
}

fn expectName(expected: ?[]const u8, actual: ?[*:0]const u8) !void {
    if (expected) |text| {
        try testing.expectEqualStrings(text, std.mem.span(actual orelse return error.NoName));
    } else try testing.expectEqual(@as(?[*:0]const u8, null), actual);
}

fn expectVendor(expected: []const u8, resource: AcpiResource) !void {
    try testing.expectEqual(@as(u32, @intCast(expected.len)), resource.vendor_length);
    if (expected.len == 0) return testing.expectEqual(@as(?[*]const u8, null), resource.vendor);
    try testing.expectEqualSlices(u8, expected, (resource.vendor orelse return error.NoVendor)[0..expected.len]);
}

fn expectRange(resource: AcpiResource, kind: u8, flags: u32, expected: acpi.AcpiRange) !void {
    try testing.expectEqual(kind, resource.kind);
    try testing.expectEqual(flags, resource.flags);
    const range = resource.data.range;
    try testing.expectEqual(expected.minimum, range.minimum);
    try testing.expectEqual(expected.maximum, range.maximum);
    try testing.expectEqual(expected.length, range.length);
    try testing.expectEqual(expected.alignment, range.alignment);
    try testing.expectEqual(expected.granularity, range.granularity);
    try testing.expectEqual(expected.translation, range.translation);
    try testing.expectEqual(expected.attributes, range.attributes);
    try testing.expectEqual(expected.space, range.space);
    try testing.expectEqual(expected.caching, range.caching);
    try testing.expectEqual(expected.memory_kind, range.memory_kind);
    try testing.expectEqual(expected.io_ranges, range.io_ranges);
    try testing.expectEqual(expected.type_flags, range.type_flags);
}

const ISA = acpi.ACPI_RESF_ISA;
const EDGE = acpi.ACPI_RESF_EDGE;
const LOW = acpi.ACPI_RESF_ACTIVE_LOW;
const BOTH = acpi.ACPI_RESF_ACTIVE_BOTH;
const SHARED = acpi.ACPI_RESF_SHARED;
const WAKE = acpi.ACPI_RESF_WAKE;
const PRODUCER = acpi.ACPI_RESF_PRODUCER;
const WRITABLE = acpi.ACPI_RESF_WRITABLE;
const FIXED = acpi.ACPI_RESF_MIN_FIXED | acpi.ACPI_RESF_MAX_FIXED;
const SUBTRACTIVE = acpi.ACPI_RESF_SUBTRACTIVE;
const TRANSLATE = acpi.ACPI_RESF_TRANSLATE_TYPE;

// --- the small descriptors --------------------------------------------------------------

// IRQ (Level, ActiveLow, Shared, ) {3, 4, 5, 7, 9, 10, 11, 14, 15}
const t00 = [_]u8{ 0x23, 0xB8, 0xCE, 0x18, 0x79, 0x00 };
// IRQNoFlags () {1}
const t01 = [_]u8{ 0x22, 0x02, 0x00, 0x79, 0x00 };
// IRQ (Edge, ActiveHigh, ExclusiveAndWake, ) {8}
const t02 = [_]u8{ 0x23, 0x00, 0x01, 0x21, 0x79, 0x00 };
// DMA (Compatibility, BusMaster, Transfer8_16, ) {1, 3}
const t03 = [_]u8{ 0x2A, 0x0A, 0x05, 0x79, 0x00 };
// DMA (TypeF, NotBusMaster, Transfer16, ) {5, 7}
const t04 = [_]u8{ 0x2A, 0xA0, 0x62, 0x79, 0x00 };
// StartDependentFn (0, 2) { IO (Decode16, 0x03F8, 0x03F8, 0x01, 0x08) IRQNoFlags () {4} }
// StartDependentFnNoPri () { IO (Decode16, 0x02F8, 0x02F8, 0x01, 0x08) IRQNoFlags () {3} }
// EndDependentFn ()
const t05 = [_]u8{ 0x31, 0x08, 0x47, 0x01, 0xF8, 0x03, 0xF8, 0x03, 0x01, 0x08, 0x22, 0x10, 0x00, 0x30, 0x47, 0x01, 0xF8, 0x02, 0xF8, 0x02, 0x01, 0x08, 0x22, 0x08, 0x00, 0x38, 0x79, 0x00 };
// IO (Decode16, 0x0060, 0x0060, 0x00, 0x01)  IO (Decode10, 0x0100, 0x03F8, 0x08, 0x10)
const t06 = [_]u8{ 0x47, 0x01, 0x60, 0x00, 0x60, 0x00, 0x00, 0x01, 0x47, 0x00, 0x00, 0x01, 0xF8, 0x03, 0x08, 0x10, 0x79, 0x00 };
// FixedIO (0x0070, 0x02)
const t07 = [_]u8{ 0x4B, 0x70, 0x00, 0x02, 0x79, 0x00 };
// FixedDMA (0x0005, 0x0002, Width32bit, )
const t08 = [_]u8{ 0x55, 0x05, 0x00, 0x02, 0x00, 0x02, 0x79, 0x00 };
// VendorShort () {0x01, 0x02, 0x03}
const t09 = [_]u8{ 0x73, 0x01, 0x02, 0x03, 0x79, 0x00 };

test "the IRQ descriptor: the ISA bus's interrupts by their mask, the flags byte's trigger, polarity, sharing and wake, or edge and high without it" {
    const level, const shared = try only(&t00);
    defer level.deinit();
    try testing.expectEqual(acpi.ACPI_RES_INTERRUPT, shared.kind);
    try testing.expectEqual(@as(u8, 0x23), shared.descriptor);
    try testing.expectEqual(ISA | LOW | SHARED, shared.flags);
    try expectNumbers(u32, &.{ 3, 4, 5, 7, 9, 10, 11, 14, 15 }, shared.data.interrupt.numbers, shared.data.interrupt.count);

    const plain, const no_flags = try only(&t01);
    defer plain.deinit();
    try testing.expectEqual(@as(u8, 0x22), no_flags.descriptor);
    try testing.expectEqual(ISA | EDGE, no_flags.flags);
    try expectNumbers(u32, &.{1}, no_flags.data.interrupt.numbers, no_flags.data.interrupt.count);

    const waking, const wake = try only(&t02);
    defer waking.deinit();
    try testing.expectEqual(ISA | EDGE | WAKE, wake.flags);
    try expectNumbers(u32, &.{8}, wake.data.interrupt.numbers, wake.data.interrupt.count);
}

test "the DMA descriptors: the ISA bus's channels with their widths, mastering and timing; a fixed channel with its request line" {
    const master, const isa = try only(&t03);
    defer master.deinit();
    try testing.expectEqual(acpi.ACPI_RES_DMA, isa.kind);
    try testing.expectEqual(acpi.ACPI_RESF_BUS_MASTER, isa.flags);
    try expectNumbers(u32, &.{ 1, 3 }, isa.data.dma.channels, isa.data.dma.count);
    try testing.expectEqual(acpi.ACPI_DMAW_8 | acpi.ACPI_DMAW_16, isa.data.dma.widths);
    try testing.expectEqual(acpi.ACPI_DMASPEED_COMPATIBLE, isa.data.dma.speed);

    const fast, const type_f = try only(&t04);
    defer fast.deinit();
    try testing.expectEqual(@as(u32, 0), type_f.flags);
    try expectNumbers(u32, &.{ 5, 7 }, type_f.data.dma.channels, type_f.data.dma.count);
    try testing.expectEqual(acpi.ACPI_DMAW_16, type_f.data.dma.widths);
    try testing.expectEqual(acpi.ACPI_DMASPEED_TYPE_F, type_f.data.dma.speed);

    const read, const fixed = try only(&t08);
    defer read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_DMA, fixed.kind);
    try testing.expectEqual(@as(u8, 0x55), fixed.descriptor);
    try testing.expectEqual(@as(u32, 5), fixed.data.dma.request_line);
    try expectNumbers(u32, &.{2}, fixed.data.dma.channels, fixed.data.dma.count);
    try testing.expectEqual(acpi.ACPI_DMAW_32, fixed.data.dma.widths);
}

test "dependent functions: each set's start with its ratings - acceptable both where it has none - its resources, and the end" {
    const read = try readOf(&t05);
    defer read.deinit();
    const items = read.items;
    try testing.expectEqual(@as(usize, 7), items.len);
    try testing.expectEqual(acpi.ACPI_RES_CHOICE, items[0].kind);
    try testing.expectEqual(acpi.ACPI_CHOICE_GOOD, items[0].data.choice.compatibility);
    try testing.expectEqual(acpi.ACPI_CHOICE_SUBOPTIMAL, items[0].data.choice.performance);
    try expectRange(items[1], acpi.ACPI_RES_IO, acpi.ACPI_RESF_DECODE16, .{ .space = 1, .minimum = 0x3F8, .maximum = 0x3F8, .alignment = 1, .length = 8 });
    try expectNumbers(u32, &.{4}, items[2].data.interrupt.numbers, items[2].data.interrupt.count);
    try testing.expectEqual(acpi.ACPI_RES_CHOICE, items[3].kind);
    try testing.expectEqual(@as(u8, 0x30), items[3].descriptor);
    try testing.expectEqual(acpi.ACPI_CHOICE_ACCEPTABLE, items[3].data.choice.compatibility);
    try testing.expectEqual(acpi.ACPI_CHOICE_ACCEPTABLE, items[3].data.choice.performance);
    try expectRange(items[4], acpi.ACPI_RES_IO, acpi.ACPI_RESF_DECODE16, .{ .space = 1, .minimum = 0x2F8, .maximum = 0x2F8, .alignment = 1, .length = 8 });
    try expectNumbers(u32, &.{3}, items[5].data.interrupt.numbers, items[5].data.interrupt.count);
    try testing.expectEqual(acpi.ACPI_RES_CHOICES_END, items[6].kind);
}

test "the port descriptors: a range decoded on 16 or 10 lines with its alignment, a fixed one on 10, a vendor's bytes" {
    const read = try readOf(&t06);
    defer read.deinit();
    try testing.expectEqual(@as(usize, 2), read.items.len);
    try expectRange(read.items[0], acpi.ACPI_RES_IO, acpi.ACPI_RESF_DECODE16, .{ .space = 1, .minimum = 0x60, .maximum = 0x60, .length = 1 });
    try expectRange(read.items[1], acpi.ACPI_RES_IO, 0, .{ .space = 1, .minimum = 0x100, .maximum = 0x3F8, .alignment = 8, .length = 0x10 });

    const fixed_read, const fixed = try only(&t07);
    defer fixed_read.deinit();
    try testing.expectEqual(@as(u8, 0x4B), fixed.descriptor);
    try expectRange(fixed, acpi.ACPI_RES_IO, 0, .{ .space = 1, .minimum = 0x70, .maximum = 0x70, .length = 2 });

    const vendor_read, const vendor = try only(&t09);
    defer vendor_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_VENDOR, vendor.kind);
    try expectVendor(&.{ 1, 2, 3 }, vendor);
}

// --- the large descriptors --------------------------------------------------------------

// Memory24 (ReadWrite, 0x0010, 0x00FF, 0x0010, 0x0001)
const t10 = [_]u8{ 0x81, 0x09, 0x00, 0x01, 0x10, 0x00, 0xFF, 0x00, 0x10, 0x00, 0x01, 0x00, 0x79, 0x00 };
// Register (SystemIO, 0x08, 0x00, 0x00000000000000B2, 0x01)
const t11 = [_]u8{ 0x82, 0x0C, 0x00, 0x01, 0x08, 0x00, 0x01, 0xB2, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x79, 0x00 };
// VendorLong () {0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99}
const t12 = [_]u8{ 0x84, 0x09, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0x79, 0x00 };
// Memory32 (ReadOnly, 0x000C0000, 0x000FC000, 0x00004000, 0x00004000)
const t13 = [_]u8{ 0x85, 0x11, 0x00, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0xC0, 0x0F, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x79, 0x00 };
// Memory32Fixed (ReadWrite, 0xFED00000, 0x00000400)
const t14 = [_]u8{ 0x86, 0x09, 0x00, 0x01, 0x00, 0x00, 0xD0, 0xFE, 0x00, 0x04, 0x00, 0x00, 0x79, 0x00 };

test "the memory descriptors: 24-bit in units of 256 bytes, 32-bit, fixed, each writable or read-only; a register; a vendor's long one" {
    const read24, const memory24 = try only(&t10);
    defer read24.deinit();
    try expectRange(memory24, acpi.ACPI_RES_MEMORY, WRITABLE, .{ .minimum = 0x1000, .maximum = 0xFF00, .alignment = 0x10, .length = 0x100 });

    const read32, const memory32 = try only(&t13);
    defer read32.deinit();
    try expectRange(memory32, acpi.ACPI_RES_MEMORY, 0, .{ .minimum = 0xC0000, .maximum = 0xFC000, .alignment = 0x4000, .length = 0x4000 });

    const read_fixed, const fixed = try only(&t14);
    defer read_fixed.deinit();
    try testing.expectEqual(@as(u8, 0x86), fixed.descriptor);
    try expectRange(fixed, acpi.ACPI_RES_MEMORY, WRITABLE, .{ .minimum = 0xFED0_0000, .maximum = 0xFED0_0000, .length = 0x400 });

    const read_register, const register = try only(&t11);
    defer read_register.deinit();
    try testing.expectEqual(acpi.ACPI_RES_REGISTER, register.kind);
    try testing.expectEqual(@as(u8, 1), register.data.register.space);
    try testing.expectEqual(@as(u8, 8), register.data.register.bit_width);
    try testing.expectEqual(@as(u8, 0), register.data.register.bit_offset);
    try testing.expectEqual(@as(u8, 1), register.data.register.access_size);
    try testing.expectEqual(@as(u64, 0xB2), register.data.register.address);

    const read_vendor, const vendor = try only(&t12);
    defer read_vendor.deinit();
    try testing.expectEqual(acpi.ACPI_RES_VENDOR, vendor.kind);
    try testing.expectEqual(@as(u8, 0x84), vendor.descriptor);
    try expectVendor(&.{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99 }, vendor);
}

// DWordMemory (ResourceProducer, PosDecode, MinFixed, MaxFixed, Prefetchable, ReadWrite,
//     0x00000000, 0xC0000000, 0xDFFFFFFF, 0x00000000, 0x20000000, , , , AddressRangeMemory, TypeStatic)
const t15 = [_]u8{ 0x87, 0x17, 0x00, 0x00, 0x0C, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xC0, 0xFF, 0xFF, 0xFF, 0xDF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20, 0x79, 0x00 };
// DWordIO (ResourceProducer, MinFixed, MaxFixed, PosDecode, EntireRange,
//     0x00000000, 0x00000D00, 0x0000FFFF, 0x00000000, 0x0000F300, , , , TypeStatic, DenseTranslation)
const t16 = [_]u8{ 0x87, 0x17, 0x00, 0x01, 0x0C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0D, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF3, 0x00, 0x00, 0x79, 0x00 };
// WordBusNumber (ResourceProducer, MinFixed, MaxFixed, PosDecode, 0x0000, 0x0000, 0x00FF, 0x0000, 0x0100, , , )
const t17 = [_]u8{ 0x88, 0x0D, 0x00, 0x02, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x01, 0x79, 0x00 };
// WordIO (ResourceConsumer, MinNotFixed, MaxNotFixed, SubDecode, ISAOnlyRanges,
//     0x0003, 0x1000, 0x1FFF, 0x8000, 0x0100, 0x04, "\\_SB.PCI0", , TypeTranslation, SparseTranslation)
const t18 = [_]u8{ 0x88, 0x18, 0x00, 0x01, 0x03, 0x32, 0x03, 0x00, 0x00, 0x10, 0xFF, 0x1F, 0x00, 0x80, 0x00, 0x01, 0x04, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x50, 0x43, 0x49, 0x30, 0x00, 0x79, 0x00 };
// QWordMemory (ResourceConsumer, SubDecode, MinNotFixed, MaxNotFixed, WriteCombining, ReadOnly,
//     0x0000000000000FFF, 0x0000000100000000, 0x00000007FFFFFFFF, 0x0000001000000000, 0x0000000100000000,
//     , , , AddressRangeNVS, TypeTranslation)
const t19 = [_]u8{ 0x8A, 0x2B, 0x00, 0x00, 0x03, 0x3C, 0xFF, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x79, 0x00 };
// ExtendedMemory (ResourceProducer, PosDecode, MinFixed, MaxFixed, Cacheable, ReadWrite,
//     0x0, 0x10000000, 0x1FFFFFFF, 0x0, 0x10000000, 0x0000000000000008, , AddressRangeReserved, TypeStatic)
const t20 = [_]u8{ 0x8B, 0x35, 0x00, 0x00, 0x0C, 0x0B, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0x1F, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x79, 0x00 };
// WordSpace (0xC0, ResourceConsumer, PosDecode, MinFixed, MaxFixed, 0x5A, 0x0000, 0x1000, 0x1FFF, 0x0000, 0x1000, , , )
const t23 = [_]u8{ 0x88, 0x0D, 0x00, 0xC0, 0x0D, 0x5A, 0x00, 0x00, 0x00, 0x10, 0xFF, 0x1F, 0x00, 0x00, 0x00, 0x10, 0x79, 0x00 };
// QWordIO (ResourceProducer, MinFixed, MaxFixed, PosDecode, NonISAOnlyRanges,
//     0x0, 0x1000, 0xFFFF, 0x100000, 0xF000, , , , TypeTranslation, DenseTranslation)
const t38 = [_]u8{ 0x8A, 0x2B, 0x00, 0x01, 0x0C, 0x11, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x79, 0x00 };
// DWordSpace (0xD0, ResourceProducer, SubDecode, MinNotFixed, MaxNotFixed, 0xA5,
//     0x00000001, 0x00000000, 0x0000FFFF, 0x00000000, 0x00010000, , , )
const t39 = [_]u8{ 0x87, 0x17, 0x00, 0xD0, 0x02, 0xA5, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x79, 0x00 };

test "the address spaces at each width: memory, ports, bus numbers and a vendor's, with their flags, translation and source" {
    const window_read, const window = try only(&t15);
    defer window_read.deinit();
    try expectRange(window, acpi.ACPI_RES_MEMORY, PRODUCER | FIXED | WRITABLE, .{
        .minimum = 0xC000_0000,
        .maximum = 0xDFFF_FFFF,
        .length = 0x2000_0000,
        .caching = acpi.ACPI_CACHE_PREFETCHABLE,
        .memory_kind = acpi.ACPI_MEMKIND_MEMORY,
        .type_flags = 0x07,
    });
    try expectName(null, window.source);

    const ports_read, const ports = try only(&t16);
    defer ports_read.deinit();
    try expectRange(ports, acpi.ACPI_RES_IO, PRODUCER | FIXED, .{
        .space = 1,
        .minimum = 0xD00,
        .maximum = 0xFFFF,
        .length = 0xF300,
        .io_ranges = acpi.ACPI_IORANGE_ALL,
        .type_flags = 0x03,
    });

    const bus_read, const bus = try only(&t17);
    defer bus_read.deinit();
    try expectRange(bus, acpi.ACPI_RES_BUS, PRODUCER | FIXED, .{ .space = 2, .maximum = 0xFF, .length = 0x100 });

    const sparse_read, const sparse = try only(&t18);
    defer sparse_read.deinit();
    try expectRange(sparse, acpi.ACPI_RES_IO, SUBTRACTIVE | TRANSLATE | acpi.ACPI_RESF_SPARSE, .{
        .space = 1,
        .granularity = 3,
        .minimum = 0x1000,
        .maximum = 0x1FFF,
        .translation = 0x8000,
        .length = 0x100,
        .io_ranges = acpi.ACPI_IORANGE_ISA,
        .type_flags = 0x32,
    });
    try expectName("\\_SB.PCI0", sparse.source);
    try testing.expectEqual(@as(u8, 4), sparse.source_index);

    const high_read, const high = try only(&t19);
    defer high_read.deinit();
    try expectRange(high, acpi.ACPI_RES_MEMORY, SUBTRACTIVE | TRANSLATE, .{
        .granularity = 0xFFF,
        .minimum = 0x1_0000_0000,
        .maximum = 0x7_FFFF_FFFF,
        .translation = 0x10_0000_0000,
        .length = 0x1_0000_0000,
        .caching = acpi.ACPI_CACHE_WRITE_COMBINING,
        .memory_kind = acpi.ACPI_MEMKIND_NVS,
        .type_flags = 0x3C,
    });

    const extended_read, const extended = try only(&t20);
    defer extended_read.deinit();
    try testing.expectEqual(@as(u8, 0x8B), extended.descriptor);
    try testing.expectEqual(@as(u8, 1), extended.revision);
    try expectRange(extended, acpi.ACPI_RES_MEMORY, PRODUCER | FIXED | WRITABLE, .{
        .minimum = 0x1000_0000,
        .maximum = 0x1FFF_FFFF,
        .length = 0x1000_0000,
        .attributes = 8,
        .caching = acpi.ACPI_CACHE_CACHEABLE,
        .memory_kind = acpi.ACPI_MEMKIND_RESERVED,
        .type_flags = 0x0B,
    });

    const io64_read, const io64 = try only(&t38);
    defer io64_read.deinit();
    try expectRange(io64, acpi.ACPI_RES_IO, PRODUCER | FIXED | TRANSLATE, .{
        .space = 1,
        .minimum = 0x1000,
        .maximum = 0xFFFF,
        .translation = 0x10_0000,
        .length = 0xF000,
        .io_ranges = acpi.ACPI_IORANGE_NON_ISA,
        .type_flags = 0x11,
    });

    const word_read, const word_space = try only(&t23);
    defer word_read.deinit();
    try expectRange(word_space, acpi.ACPI_RES_SPACE, FIXED, .{ .space = 0xC0, .minimum = 0x1000, .maximum = 0x1FFF, .length = 0x1000, .type_flags = 0x5A });

    const dword_read, const dword_space = try only(&t39);
    defer dword_read.deinit();
    try expectRange(dword_space, acpi.ACPI_RES_SPACE, PRODUCER | SUBTRACTIVE, .{ .space = 0xD0, .granularity = 1, .maximum = 0xFFFF, .length = 0x1_0000, .type_flags = 0xA5 });
}

// Interrupt (ResourceConsumer, Level, ActiveLow, Shared, , , ) {0x10, 0x11, 0x12, 0x13}
const t21 = [_]u8{ 0x89, 0x12, 0x00, 0x0D, 0x04, 0x10, 0x00, 0x00, 0x00, 0x11, 0x00, 0x00, 0x00, 0x12, 0x00, 0x00, 0x00, 0x13, 0x00, 0x00, 0x00, 0x79, 0x00 };
// Interrupt (ResourceProducer, Edge, ActiveHigh, ExclusiveAndWake, 0x01, "\\_SB.GPIO", ) {0x2A}
const t22 = [_]u8{ 0x89, 0x11, 0x00, 0x12, 0x01, 0x2A, 0x00, 0x00, 0x00, 0x01, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x4F, 0x00, 0x79, 0x00 };

test "the extended interrupt: global system interrupts with their flags, and the controller that has them where it names one" {
    const level_read, const level = try only(&t21);
    defer level_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_INTERRUPT, level.kind);
    try testing.expectEqual(LOW | SHARED, level.flags);
    try expectNumbers(u32, &.{ 0x10, 0x11, 0x12, 0x13 }, level.data.interrupt.numbers, level.data.interrupt.count);
    try expectName(null, level.source);

    const edge_read, const edge = try only(&t22);
    defer edge_read.deinit();
    try testing.expectEqual(PRODUCER | EDGE | WAKE, edge.flags);
    try expectNumbers(u32, &.{0x2A}, edge.data.interrupt.numbers, edge.data.interrupt.count);
    try expectName("\\_SB.GPIO", edge.source);
    try testing.expectEqual(@as(u8, 1), edge.source_index);
}

// GpioInt (Edge, ActiveBoth, SharedAndWake, PullUp, 0x0BB8, "\\_SB.GPIO", 0x00, ResourceConsumer, ,
//     RawDataBuffer (0x02) {0xAA, 0xBB}) {0x0007}
const t24 = [_]u8{ 0x8C, 0x22, 0x00, 0x01, 0x00, 0x01, 0x00, 0x1D, 0x00, 0x01, 0x00, 0x00, 0xB8, 0x0B, 0x17, 0x00, 0x00, 0x19, 0x00, 0x23, 0x00, 0x02, 0x00, 0x07, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x4F, 0x00, 0xAA, 0xBB, 0x79, 0x00 };
// GpioIo (Exclusive, PullDown, 0x0000, 0x00C8, IoRestrictionOutputOnly, "\\_SB.GPIO", 0x00, ResourceConsumer, , ) {0x0003}
const t25 = [_]u8{ 0x8C, 0x20, 0x00, 0x01, 0x01, 0x01, 0x00, 0x02, 0x00, 0x02, 0xC8, 0x00, 0x00, 0x00, 0x17, 0x00, 0x00, 0x19, 0x00, 0x23, 0x00, 0x00, 0x00, 0x03, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x4F, 0x00, 0x79, 0x00 };

test "the GPIO connections: an interrupt on both edges, shared and waking, with its debounce and the vendor's bytes; an output with its drive" {
    const interrupt_read, const interrupt = try only(&t24);
    defer interrupt_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_GPIO, interrupt.kind);
    try testing.expectEqual(@as(u8, 1), interrupt.revision);
    try testing.expectEqual(EDGE | BOTH | SHARED | WAKE, interrupt.flags);
    const pin = interrupt.data.gpio;
    try testing.expectEqual(acpi.ACPI_GPIO_INTERRUPT, pin.connection);
    try testing.expectEqual(acpi.ACPI_PULL_UP, pin.pull);
    try testing.expectEqual(@as(u16, 3000), pin.debounce);
    try testing.expectEqual(@as(u16, 0), pin.drive_strength);
    try expectNumbers(u16, &.{7}, pin.pins, pin.count);
    try expectName("\\_SB.GPIO", interrupt.source);
    try expectVendor(&.{ 0xAA, 0xBB }, interrupt);

    const output_read, const output = try only(&t25);
    defer output_read.deinit();
    try testing.expectEqual(@as(u32, 0), output.flags);
    const line = output.data.gpio;
    try testing.expectEqual(acpi.ACPI_GPIO_IO, line.connection);
    try testing.expectEqual(acpi.ACPI_PULL_DOWN, line.pull);
    try testing.expectEqual(acpi.ACPI_GPIOIO_OUTPUT, line.restriction);
    try testing.expectEqual(@as(u16, 200), line.drive_strength);
    try expectNumbers(u16, &.{3}, line.pins, line.count);
    try expectVendor(&.{}, output);
}

// I2cSerialBusV2 (0x0015, ControllerInitiated, 0x00061A80, AddressingMode7Bit, "\\_SB.I2CA", 0x00, ResourceConsumer, , Exclusive, )
const t26 = [_]u8{ 0x8E, 0x19, 0x00, 0x02, 0x00, 0x01, 0x02, 0x00, 0x00, 0x01, 0x06, 0x00, 0x80, 0x1A, 0x06, 0x00, 0x15, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x49, 0x32, 0x43, 0x41, 0x00, 0x79, 0x00 };
// I2cSerialBusV2 (0x0234, DeviceInitiated, 0x000F4240, AddressingMode10Bit, "\\_SB.I2CB", 0x00, ResourceConsumer, , Shared,
//     RawDataBuffer (0x02) {0x01, 0x02})
const t27 = [_]u8{ 0x8E, 0x1B, 0x00, 0x02, 0x00, 0x01, 0x07, 0x01, 0x00, 0x01, 0x08, 0x00, 0x40, 0x42, 0x0F, 0x00, 0x34, 0x02, 0x01, 0x02, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x49, 0x32, 0x43, 0x42, 0x00, 0x79, 0x00 };
// SpiSerialBusV2 (0x0001, PolarityHigh, ThreeWireMode, 0x10, ControllerInitiated, 0x00989680, ClockPolarityHigh,
//     ClockPhaseSecond, "\\_SB.SPI0", 0x00, ResourceConsumer, , Exclusive, )
const t28 = [_]u8{ 0x8E, 0x1C, 0x00, 0x02, 0x00, 0x02, 0x02, 0x03, 0x00, 0x01, 0x09, 0x00, 0x80, 0x96, 0x98, 0x00, 0x10, 0x01, 0x01, 0x01, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x53, 0x50, 0x49, 0x30, 0x00, 0x79, 0x00 };
// UartSerialBusV2 (0x0001C200, DataBitsEight, StopBitsOne, 0xC0, LittleEndian, ParityTypeNone, FlowControlHardware,
//     0x0040, 0x0080, "\\_SB.URT0", 0x00, ResourceConsumer, , Exclusive, )
const t29 = [_]u8{ 0x8E, 0x1D, 0x00, 0x02, 0x00, 0x03, 0x02, 0x35, 0x00, 0x01, 0x0A, 0x00, 0x00, 0xC2, 0x01, 0x00, 0x40, 0x00, 0x80, 0x00, 0x00, 0xC0, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x55, 0x52, 0x54, 0x30, 0x00, 0x79, 0x00 };
// Csi2Bus (DeviceInitiated, 0x01, 0x05, "\\_SB.CSI0", 0x00, ResourceConsumer, , )
const t30 = [_]u8{ 0x8E, 0x13, 0x00, 0x01, 0x00, 0x04, 0x03, 0x15, 0x00, 0x01, 0x00, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x43, 0x53, 0x49, 0x30, 0x00, 0x79, 0x00 };

test "the serial buses: I2C at 7 and 10 bits with the vendor's bytes, SPI, a UART's framing and lines, a CSI-2 link" {
    const i2c_read, const i2c = try only(&t26);
    defer i2c_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_I2C, i2c.kind);
    try testing.expectEqual(@as(u8, 2), i2c.revision);
    try testing.expectEqual(@as(u32, 0), i2c.flags);
    try testing.expectEqual(@as(u32, 400_000), i2c.data.i2c.speed);
    try testing.expectEqual(@as(u16, 0x15), i2c.data.i2c.address);
    try testing.expectEqual(@as(u8, 1), i2c.data.i2c.type_revision);
    try expectName("\\_SB.I2CA", i2c.source);
    try expectVendor(&.{}, i2c);

    const wide_read, const wide = try only(&t27);
    defer wide_read.deinit();
    try testing.expectEqual(acpi.ACPI_RESF_DEVICE_INITIATED | SHARED | acpi.ACPI_RESF_TEN_BIT, wide.flags);
    try testing.expectEqual(@as(u32, 1_000_000), wide.data.i2c.speed);
    try testing.expectEqual(@as(u16, 0x234), wide.data.i2c.address);
    try expectName("\\_SB.I2CB", wide.source);
    try expectVendor(&.{ 1, 2 }, wide);

    const spi_read, const spi = try only(&t28);
    defer spi_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_SPI, spi.kind);
    try testing.expectEqual(acpi.ACPI_RESF_THREE_WIRE | acpi.ACPI_RESF_SELECT_HIGH, spi.flags);
    try testing.expectEqual(@as(u32, 10_000_000), spi.data.spi.speed);
    try testing.expectEqual(@as(u8, 16), spi.data.spi.data_bits);
    try testing.expectEqual(@as(u8, 1), spi.data.spi.phase);
    try testing.expectEqual(@as(u8, 1), spi.data.spi.polarity);
    try testing.expectEqual(@as(u16, 1), spi.data.spi.chip_select);
    try expectName("\\_SB.SPI0", spi.source);

    const uart_read, const uart = try only(&t29);
    defer uart_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_UART, uart.kind);
    try testing.expectEqual(@as(u32, 0), uart.flags);
    try testing.expectEqual(@as(u32, 115_200), uart.data.uart.baud);
    try testing.expectEqual(@as(u8, 8), uart.data.uart.data_bits);
    try testing.expectEqual(acpi.ACPI_STOPBITS_ONE, uart.data.uart.stop_bits);
    try testing.expectEqual(acpi.ACPI_PARITY_NONE, uart.data.uart.parity);
    try testing.expectEqual(acpi.ACPI_FLOW_HARDWARE, uart.data.uart.flow_control);
    try testing.expectEqual(acpi.ACPI_UARTLINE_RTS | acpi.ACPI_UARTLINE_CTS, uart.data.uart.lines);
    try testing.expectEqual(@as(u16, 64), uart.data.uart.rx_fifo);
    try testing.expectEqual(@as(u16, 128), uart.data.uart.tx_fifo);
    try expectName("\\_SB.URT0", uart.source);

    const csi_read, const csi = try only(&t30);
    defer csi_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_CSI2, csi.kind);
    try testing.expectEqual(acpi.ACPI_RESF_DEVICE_INITIATED, csi.flags);
    try testing.expectEqual(acpi.ACPI_CSI2_DPHY, csi.data.csi2.phy);
    try testing.expectEqual(@as(u8, 5), csi.data.csi2.port);
    try expectName("\\_SB.CSI0", csi.source);
}

// PinFunction (Exclusive, PullUp, 0x1234, "\\_SB.GPI0", 0x00, ResourceConsumer, , RawDataBuffer (0x01) {0x10}) {2, 3}
const t31 = [_]u8{ 0x8D, 0x1E, 0x00, 0x01, 0x00, 0x00, 0x01, 0x34, 0x12, 0x12, 0x00, 0x00, 0x16, 0x00, 0x20, 0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x30, 0x00, 0x10, 0x79, 0x00 };
// PinConfig (Shared, 0x01, 0x00002710, "\\_SB.GPI0", 0x00, ResourceConsumer, , ) {5, 6, 7}
const t32 = [_]u8{ 0x8F, 0x21, 0x00, 0x01, 0x03, 0x00, 0x01, 0x10, 0x27, 0x00, 0x00, 0x14, 0x00, 0x00, 0x1A, 0x00, 0x24, 0x00, 0x00, 0x00, 0x05, 0x00, 0x06, 0x00, 0x07, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x30, 0x00, 0x79, 0x00 };
// PinGroup ("GRP0", ResourceProducer, , ) {8, 9}
const t33 = [_]u8{ 0x90, 0x14, 0x00, 0x01, 0x00, 0x00, 0x0E, 0x00, 0x12, 0x00, 0x17, 0x00, 0x00, 0x00, 0x08, 0x00, 0x09, 0x00, 0x47, 0x52, 0x50, 0x30, 0x00, 0x79, 0x00 };
// PinGroupFunction (Exclusive, 0x0005, "\\_SB.GPI0", 0x00, "GRP0", ResourceConsumer, , )
const t34 = [_]u8{ 0x91, 0x1D, 0x00, 0x01, 0x02, 0x00, 0x05, 0x00, 0x00, 0x11, 0x00, 0x1B, 0x00, 0x20, 0x00, 0x00, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x30, 0x00, 0x47, 0x52, 0x50, 0x30, 0x00, 0x79, 0x00 };
// PinGroupConfig (Shared, 0x07, 0x00000000, "\\_SB.GPI0", 0x00, "GRP0", ResourceConsumer, , )
const t35 = [_]u8{ 0x92, 0x20, 0x00, 0x01, 0x03, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x14, 0x00, 0x1E, 0x00, 0x23, 0x00, 0x00, 0x00, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x47, 0x50, 0x49, 0x30, 0x00, 0x47, 0x52, 0x50, 0x30, 0x00, 0x79, 0x00 };
// ClockInput (0x000003E8, 0x0003, KHz, Variable, "\\_SB.CLK0", 0x02)
const t36 = [_]u8{ 0x93, 0x14, 0x00, 0x01, 0x03, 0x00, 0x03, 0x00, 0xE8, 0x03, 0x00, 0x00, 0x02, 0x5C, 0x5F, 0x53, 0x42, 0x2E, 0x43, 0x4C, 0x4B, 0x30, 0x00, 0x79, 0x00 };
// ClockInput (0x0016E360, 0x0001, Hz, Fixed, , )
const t37 = [_]u8{ 0x93, 0x0A, 0x00, 0x01, 0x00, 0x00, 0x01, 0x00, 0x60, 0xE3, 0x16, 0x00, 0x00, 0x79, 0x00 };

test "the pin descriptors - a function, a configuration, a group, a group's function and configuration - and the clock inputs" {
    const function_read, const function = try only(&t31);
    defer function_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_PIN_FUNCTION, function.kind);
    try testing.expectEqual(@as(u32, 0), function.flags);
    try testing.expectEqual(@as(u16, 0x1234), function.data.pins.function);
    try testing.expectEqual(acpi.ACPI_PULL_UP, function.data.pins.config);
    try expectNumbers(u16, &.{ 2, 3 }, function.data.pins.pins, function.data.pins.count);
    try expectName("\\_SB.GPI0", function.source);
    try expectVendor(&.{0x10}, function);

    const config_read, const config = try only(&t32);
    defer config_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_PIN_CONFIG, config.kind);
    try testing.expectEqual(SHARED, config.flags);
    try testing.expectEqual(@as(u8, 1), config.data.pins.config);
    try testing.expectEqual(@as(u32, 10_000), config.data.pins.value);
    try expectNumbers(u16, &.{ 5, 6, 7 }, config.data.pins.pins, config.data.pins.count);
    try expectName("\\_SB.GPI0", config.source);

    const group_read, const group = try only(&t33);
    defer group_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_PIN_GROUP, group.kind);
    try testing.expectEqual(PRODUCER, group.flags);
    try expectNumbers(u16, &.{ 8, 9 }, group.data.pins.pins, group.data.pins.count);
    try expectName("GRP0", group.data.pins.label);
    try expectName(null, group.source);

    const group_function_read, const group_function = try only(&t34);
    defer group_function_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_PIN_GROUP_FUNCTION, group_function.kind);
    try testing.expectEqual(@as(u32, 0), group_function.flags);
    try testing.expectEqual(@as(u16, 5), group_function.data.pins.function);
    try testing.expectEqual(@as(u32, 0), group_function.data.pins.count);
    try expectName("\\_SB.GPI0", group_function.source);
    try expectName("GRP0", group_function.data.pins.label);

    const group_config_read, const group_config = try only(&t35);
    defer group_config_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_PIN_GROUP_CONFIG, group_config.kind);
    try testing.expectEqual(SHARED, group_config.flags);
    try testing.expectEqual(@as(u8, 7), group_config.data.pins.config);
    try expectName("\\_SB.GPI0", group_config.source);
    try expectName("GRP0", group_config.data.pins.label);

    const clock_read, const clock = try only(&t36);
    defer clock_read.deinit();
    try testing.expectEqual(acpi.ACPI_RES_CLOCK, clock.kind);
    try testing.expectEqual(acpi.ACPI_RESF_VARIABLE, clock.flags);
    try testing.expectEqual(@as(u32, 1000), clock.data.clock.numerator);
    try testing.expectEqual(@as(u16, 3), clock.data.clock.divisor);
    try testing.expectEqual(acpi.ACPI_CLOCK_KHZ, clock.data.clock.scale);
    try expectName("\\_SB.CLK0", clock.source);
    try testing.expectEqual(@as(u8, 2), clock.source_index);

    const fixed_read, const fixed = try only(&t37);
    defer fixed_read.deinit();
    try testing.expectEqual(@as(u32, 0), fixed.flags);
    try testing.expectEqual(@as(u32, 1_500_000), fixed.data.clock.numerator);
    try testing.expectEqual(acpi.ACPI_CLOCK_HZ, fixed.data.clock.scale);
    try expectName(null, fixed.source);
}

// --- what is refused, and what is kept ------------------------------------------------

fn expectBrokenAt(at: u32, bytes: []const u8) !void {
    var counting: decode.Writer = .{};
    try testing.expectEqual(@as(?u32, at), decode.read(bytes, &counting));
}

test "a template is refused where a descriptor goes past it, has a length its kind has not, points outside itself, or the end is missing" {
    // An I/O descriptor one byte short, as its length says.
    try expectBrokenAt(0, &.{ 0x46, 0x01, 0x60, 0x00, 0x60, 0x00, 0x00, 0x79, 0x00 });
    // A fixed memory range cut by the end of the buffer, after an IRQ.
    try expectBrokenAt(3, &.{ 0x22, 0x02, 0x00, 0x86, 0x09, 0x00, 0x01 });
    // No end tag after the last descriptor, or none at all.
    try expectBrokenAt(4, t07[0..4]);
    try expectBrokenAt(0, &.{});
    // An end tag without its second byte.
    try expectBrokenAt(0, &.{0x78});
    // A large header cut short.
    try expectBrokenAt(0, &.{ 0x86, 0x09 });
    // A GPIO connection whose name's offset is past its end.
    var far = t25;
    far[17] = 0x40;
    try expectBrokenAt(0, &far);
    // A serial bus whose type data goes past it.
    var long = t26;
    long[10] = 0x40;
    try expectBrokenAt(0, &long);
    // Too little type data for an I2C device.
    var short = t26;
    short[10] = 0x05;
    try expectBrokenAt(0, &short);
}

test "what comes after the end tag is not read; descriptors of kinds not known are kept with their bytes, and so is the rest" {
    const empty = try readOf(&.{ 0x79, 0x00, 0xFF, 0xFF });
    defer empty.deinit();
    try testing.expectEqual(@as(usize, 0), empty.items.len);

    const kept = try readOf(&.{
        0x5A, 0xAB, 0xCD, // a small item 0x0B
        0x94, 0x02, 0x00, 0x12, 0x34, // a large item 0x14
        0x8E, 0x09, 0x00, 0x01, 0x00, 0x09, 0x02, 0x00, 0x00, 0x01, 0x00, 0x00, // a serial bus of type 9
        0x4B, 0x80, 0x00, 0x01, // FixedIO (0x80, 1)
        0x79, 0x00,
    });
    defer kept.deinit();
    try testing.expectEqual(@as(usize, 4), kept.items.len);
    try testing.expectEqual(acpi.ACPI_RES_UNKNOWN, kept.items[0].kind);
    try testing.expectEqual(@as(u8, 0x5A), kept.items[0].descriptor);
    try expectVendor(&.{ 0xAB, 0xCD }, kept.items[0]);
    try testing.expectEqual(acpi.ACPI_RES_UNKNOWN, kept.items[1].kind);
    try expectVendor(&.{ 0x12, 0x34 }, kept.items[1]);
    try testing.expectEqual(acpi.ACPI_RES_UNKNOWN, kept.items[2].kind);
    try testing.expectEqual(@as(u8, 0x8E), kept.items[2].descriptor);
    try expectRange(kept.items[3], acpi.ACPI_RES_IO, 0, .{ .space = 1, .minimum = 0x80, .maximum = 0x80, .length = 1 });
}

// --- GetAcpiResources over a namespace ----------------------------------------------

const devices = aml.table("DSDT", 2, code(.{
    aml.pkg(aml.SCOPE, name("\\_SB") ++ code(.{
        aml.pkg(aml.DEVICE, name("HPET") ++ nameOf("_CRS", buffer(byte(t14.len), &t14))),
        aml.pkg(aml.DEVICE, name("LNKA") ++ code(.{
            // IRQ (Level, ActiveLow, Shared, ) {}, its mask set by _CRS.
            nameOf("BUF0", buffer(byte(6), &.{ 0x23, 0x00, 0x00, 0x18, 0x79, 0x00 })),
            aml.CREATE_WORD_FIELD,
            name("BUF0"),
            aml.ONE,
            name("IRQM"),
            method("_CRS", 0, code(.{ aml.STORE, word(0x0400), name("IRQM"), aml.RETURN, name("BUF0") })),
            nameOf("_PRS", buffer(byte(t05.len), &t05)),
        })),
        aml.pkg(aml.DEVICE, name("NONE")),
        aml.pkg(aml.DEVICE, name("INTG") ++ method("_CRS", 0, code(.{ aml.RETURN, aml.ONE }))),
        aml.pkg(aml.DEVICE, name("FAIL") ++ method("_CRS", 0, code(.{ aml.RETURN, aml.DIVIDE, aml.ONE, aml.ZERO, aml.ZERO, aml.ZERO }))),
        aml.pkg(aml.DEVICE, name("BRKN") ++ nameOf("_CRS", buffer(byte(4), &.{ 0x86, 0x09, 0x00, 0x01 }))),
    })),
}));

fn nodeOf(ab: *AcpiBase, path: [*:0]const u8) !*acpi.AcpiNode {
    return @ptrCast(run.nodeAt(ab, path) orelse return error.NotThere);
}

test "a device's _CRS as data and as a method that sets its template, a _PRS by its name, each freed" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, devices);
    defer namespace.discard(ab);

    var err: u32 = 99;
    const timer = GetAcpiResources(ab, try nodeOf(ab, "\\_SB.HPET"), &err) orelse return error.NoResources;
    defer FreeAcpiResources(ab, timer);
    try testing.expectEqual(acpi.ACPIERR_OK, err);
    try testing.expectEqual(@as(u32, 1), timer.count);
    try expectRange(timer.items[0], acpi.ACPI_RES_MEMORY, WRITABLE, .{ .minimum = 0xFED0_0000, .maximum = 0xFED0_0000, .length = 0x400 });
    try testing.expectEqual(@as(i32, 0), test_machine.held);

    const link = GetAcpiResources(ab, try nodeOf(ab, "\\_SB.LNKA"), &err) orelse return error.NoResources;
    defer FreeAcpiResources(ab, link);
    try testing.expectEqual(@as(u32, 1), link.count);
    try testing.expectEqual(ISA | LOW | SHARED, link.items[0].flags);
    try expectNumbers(u32, &.{10}, link.items[0].data.interrupt.numbers, link.items[0].data.interrupt.count);

    const choices = GetAcpiResources(ab, try nodeOf(ab, "\\_SB.LNKA._PRS"), null) orelse return error.NoResources;
    defer FreeAcpiResources(ab, choices);
    try testing.expectEqual(@as(u32, 7), choices.count);
    try testing.expectEqual(acpi.ACPI_RES_CHOICE, choices.items[0].kind);
    try testing.expectEqual(acpi.ACPI_RES_CHOICES_END, choices.items[6].kind);
    FreeAcpiResources(ab, null);
}

test "no resources, and why: no _CRS, one that answers no buffer, a method's error, bytes that are no template, no node" {
    var test_machine: TestMachine = .{};
    defer test_machine.deinit();
    const ab = try run.loaded(&test_machine, devices);
    defer namespace.discard(ab);

    var err: u32 = 99;
    try testing.expect(GetAcpiResources(ab, try nodeOf(ab, "\\_SB.NONE"), &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NO_TEMPLATE, err);
    try testing.expect(GetAcpiResources(ab, try nodeOf(ab, "\\_SB.INTG"), &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NO_TEMPLATE, err);
    try testing.expect(GetAcpiResources(ab, try nodeOf(ab, "\\_SB.FAIL"), &err) == null);
    try testing.expectEqual(acpi.ACPIERR_FAILED, err);
    const lines = test_machine.lines;
    try testing.expect(GetAcpiResources(ab, try nodeOf(ab, "\\_SB.BRKN"), &err) == null);
    try testing.expectEqual(acpi.ACPIERR_BROKEN, err);
    try testing.expectEqual(lines + 1, test_machine.lines);
    try testing.expect(test_machine.said("broken"));
    try testing.expect(GetAcpiResources(ab, null, &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NO_TEMPLATE, err);
    // A name that holds no template.
    try testing.expect(GetAcpiResources(ab, try nodeOf(ab, "\\_SB.LNKA.IRQM"), &err) == null);
    try testing.expectEqual(acpi.ACPIERR_NO_TEMPLATE, err);
    try testing.expectEqual(@as(i32, 0), test_machine.held);
}
