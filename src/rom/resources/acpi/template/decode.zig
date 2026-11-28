// SPDX-License-Identifier: MPL-2.0
//! A resource template read: the bytes a `_CRS`, `_PRS` or `_AEI`
//! answers, a list of small and large descriptors up to the end tag, each
//! checked against the length its kind has and made an AcpiResource, its
//! arrays and names copied out.
//!
//! **Two passes.** `read` is called twice over the same bytes: first with
//! a Writer that has nowhere to write, to count the resources and the
//! bytes their arrays and names take, then with the one block that was
//! asked for that many, to write them there - the entries first, then
//! the arrays and names they point at. The counting pass's pointers are
//! the Writer's `nothing`, which nobody reads.
//!
//! **What is refused.** A descriptor that goes past the bytes, one of a
//! known kind whose length that kind does not have, offsets of a
//! connection's pins, names or vendor data outside its descriptor, a
//! serial bus whose type data goes past it, and a list without its end
//! tag. A descriptor of a kind not known, or a serial bus of a type not
//! known, is kept as ACPI_RES_UNKNOWN with its bytes: a newer
//! specification's, which costs the device none of the rest.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const AcpiResource = acpi.AcpiResource;

/// Where a pass writes: nowhere in the one that counts.
pub const Writer = struct {
    /// The entries, and the bytes after them; null while counting.
    items: ?[*]AcpiResource = null,
    tail: ?[*]u8 = null,
    count: u32 = 0,
    /// The tail's bytes taken so far.
    used: usize = 0,
    /// What the counting pass's arrays and names point at: zeros, never
    /// read.
    nothing: [3:0]u8 align(4) = .{ 0, 0, 0 },

    /// `bytes` of the tail at a multiple of `alignment`; null while
    /// counting, which only adds them up.
    fn take(writer: *Writer, bytes: usize, alignment: usize) ?[*]u8 {
        writer.used = (writer.used + alignment - 1) & ~(alignment - 1);
        const at = writer.used;
        writer.used += bytes;
        const tail = writer.tail orelse return null;
        return tail + at;
    }

    fn add(writer: *Writer, resource: AcpiResource) void {
        if (writer.items) |items| items[writer.count] = resource;
        writer.count += 1;
    }

    /// The numbers whose bits are set in `mask`, lowest first.
    fn maskNumbers(writer: *Writer, mask: u16) struct { [*]const u32, u32 } {
        const count: u32 = @popCount(mask);
        const at = writer.take(count * 4, 4) orelse return .{ @ptrCast(&writer.nothing), count };
        const into: [*]u32 = @ptrCast(@alignCast(at));
        var index: u32 = 0;
        for (0..16) |line| {
            if (mask & (@as(u16, 1) << @intCast(line)) != 0) {
                into[index] = @intCast(line);
                index += 1;
            }
        }
        return .{ into, count };
    }

    /// One number.
    fn one(writer: *Writer, value: u32) [*]const u32 {
        const at = writer.take(4, 4) orelse return @ptrCast(&writer.nothing);
        const into: [*]u32 = @ptrCast(@alignCast(at));
        into[0] = value;
        return into;
    }

    /// An array of none, in the block all the same.
    fn none(writer: *Writer, comptime T: type) [*]const T {
        return writer.numbers(&.{}, T, 0);
    }

    /// `count` numbers of `T` from `bytes`, each its lowest byte first.
    fn numbers(writer: *Writer, bytes: []const u8, comptime T: type, count: u32) [*]const T {
        const at = writer.take(count * @sizeOf(T), @alignOf(T)) orelse return @ptrCast(&writer.nothing);
        const into: [*]T = @ptrCast(@alignCast(at));
        for (0..count) |index| into[index] = little(T, bytes[index * @sizeOf(T) ..]);
        return into;
    }

    /// The name in `bytes`, which ends at its first zero or at the end of
    /// `bytes`; null for none.
    fn name(writer: *Writer, bytes: []const u8) ?[*:0]const u8 {
        var length: usize = 0;
        while (length < bytes.len and bytes[length] != 0) length += 1;
        if (length == 0) return null;
        const at = writer.take(length + 1, 1) orelse return @ptrCast(&writer.nothing);
        @memcpy(at[0..length], bytes[0..length]);
        at[length] = 0;
        return @ptrCast(at);
    }

    /// `bytes` copied; null for none.
    fn copy(writer: *Writer, bytes: []const u8) ?[*]const u8 {
        if (bytes.len == 0) return null;
        const at = writer.take(bytes.len, 1) orelse return @ptrCast(&writer.nothing);
        @memcpy(at[0..bytes.len], bytes);
        return at;
    }
};

fn little(comptime T: type, bytes: []const u8) T {
    var value: T = 0;
    for (0..@sizeOf(T)) |index| value |= @as(T, bytes[index]) << @intCast(8 * index);
    return value;
}

/// The template in `bytes` read through `writer`: null when it holds, or
/// the offset of the descriptor that does not - or of its end, where the
/// end tag is missing.
pub fn read(bytes: []const u8, writer: *Writer) ?u32 {
    var at: usize = 0;
    while (at < bytes.len) {
        const first = bytes[at];
        const large = first & 0x80 != 0;
        const header: usize = if (large) 3 else 1;
        if (bytes.len - at < header) return @intCast(at);
        const length: usize = if (large) little(u16, bytes[at + 1 ..]) else first & 0x07;
        if (bytes.len - at - header < length) return @intCast(at);
        const item: Item = .{ .bytes = bytes[at..][0 .. header + length], .large = large };
        if (!large and first >> 3 == SMALL_END) return if (length == 1) null else @intCast(at);
        if (!readItem(item, writer)) return @intCast(at);
        at += header + length;
    }
    return @intCast(at);
}

const SMALL_END = 0x0F;

/// One descriptor, its header with it.
const Item = struct {
    bytes: []const u8,
    large: bool,

    fn byte(item: Item, at: usize) u8 {
        return item.bytes[at];
    }
    fn half(item: Item, at: usize) u16 {
        return little(u16, item.bytes[at..]);
    }
    fn word(item: Item, at: usize) u32 {
        return little(u32, item.bytes[at..]);
    }
    fn quad(item: Item, at: usize) u64 {
        return little(u64, item.bytes[at..]);
    }
    /// The bytes after the header.
    fn body(item: Item) []const u8 {
        return item.bytes[if (item.large) 3 else 1..];
    }
    /// The bytes from `from` to `to`, where both are inside the
    /// descriptor and in order; null where they are not.
    fn span(item: Item, from: usize, to: usize) ?[]const u8 {
        if (from > to or to > item.bytes.len) return null;
        return item.bytes[from..to];
    }
};

fn start(item: Item, kind: u8) AcpiResource {
    return .{ .kind = kind, .descriptor = item.bytes[0] };
}

fn bit(value: u32, comptime at: u5, comptime flag: u32) u32 {
    return if (value & (@as(u32, 1) << at) != 0) flag else 0;
}

fn readItem(item: Item, writer: *Writer) bool {
    if (!item.large) return switch (item.bytes[0] >> 3) {
        0x04 => irq(item, writer),
        0x05 => dma(item, writer),
        0x06 => choice(item, writer),
        0x07 => fixedLength(item, 1) and added(writer, start(item, acpi.ACPI_RES_CHOICES_END)),
        0x08 => io(item, writer),
        0x09 => fixedIo(item, writer),
        0x0A => fixedDma(item, writer),
        0x0E => vendor(item, writer),
        else => unknown(item, writer),
    };
    return switch (item.bytes[0] & 0x7F) {
        0x01 => memory24(item, writer),
        0x02 => register(item, writer),
        0x04 => vendor(item, writer),
        0x05 => memory32(item, writer),
        0x06 => fixedMemory32(item, writer),
        0x07 => address(item, writer, u32),
        0x08 => address(item, writer, u16),
        0x09 => extendedIrq(item, writer),
        0x0A => address(item, writer, u64),
        0x0B => extendedAddress(item, writer),
        0x0C => gpio(item, writer),
        0x0D => pinFunction(item, writer),
        0x0E => serialBus(item, writer),
        0x0F => pinConfig(item, writer, acpi.ACPI_RES_PIN_CONFIG),
        0x10 => pinGroup(item, writer),
        0x11 => pinGroupFunction(item, writer),
        0x12 => pinConfig(item, writer, acpi.ACPI_RES_PIN_GROUP_CONFIG),
        0x13 => clockInput(item, writer),
        else => unknown(item, writer),
    };
}

fn added(writer: *Writer, resource: AcpiResource) bool {
    writer.add(resource);
    return true;
}

/// Whether the descriptor is `bytes` long, its header with it.
fn fixedLength(item: Item, bytes: usize) bool {
    return item.bytes.len == bytes;
}

// --- the small descriptors ------------------------------------------------------------

/// IRQ: a mask of the ISA bus's interrupts, and the flags where the third
/// byte is there - without it, edge-triggered, active high, exclusive.
fn irq(item: Item, writer: *Writer) bool {
    if (item.bytes.len != 3 and item.bytes.len != 4) return false;
    var resource = start(item, acpi.ACPI_RES_INTERRUPT);
    resource.flags = acpi.ACPI_RESF_ISA | acpi.ACPI_RESF_EDGE;
    if (item.bytes.len == 4) {
        const flags = item.byte(3);
        resource.flags = acpi.ACPI_RESF_ISA | bit(flags, 0, acpi.ACPI_RESF_EDGE) | bit(flags, 3, acpi.ACPI_RESF_ACTIVE_LOW) |
            bit(flags, 4, acpi.ACPI_RESF_SHARED) | bit(flags, 5, acpi.ACPI_RESF_WAKE);
    }
    const numbers, const count = writer.maskNumbers(item.half(1));
    resource.data = .{ .interrupt = .{ .numbers = numbers, .count = count } };
    return added(writer, resource);
}

/// DMA: a mask of the ISA bus's channels, and their transfer size, bus
/// mastering and timing.
fn dma(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 3)) return false;
    var resource = start(item, acpi.ACPI_RES_DMA);
    const flags = item.byte(2);
    resource.flags = bit(flags, 2, acpi.ACPI_RESF_BUS_MASTER);
    const channels, const count = writer.maskNumbers(item.byte(1));
    resource.data = .{ .dma = .{
        .channels = channels,
        .count = count,
        .widths = switch (flags & 0x03) {
            0 => acpi.ACPI_DMAW_8,
            1 => acpi.ACPI_DMAW_8 | acpi.ACPI_DMAW_16,
            2 => acpi.ACPI_DMAW_16,
            else => 0,
        },
        .speed = (flags >> 5) & 0x03,
    } };
    return added(writer, resource);
}

/// Start of dependent functions: the set's ratings where the byte is
/// there, "acceptable" both where it is not.
fn choice(item: Item, writer: *Writer) bool {
    if (item.bytes.len != 1 and item.bytes.len != 2) return false;
    var resource = start(item, acpi.ACPI_RES_CHOICE);
    resource.data = .{ .choice = .{ .compatibility = acpi.ACPI_CHOICE_ACCEPTABLE, .performance = acpi.ACPI_CHOICE_ACCEPTABLE } };
    if (item.bytes.len == 2) {
        const priority = item.byte(1);
        resource.data = .{ .choice = .{ .compatibility = priority & 0x03, .performance = (priority >> 2) & 0x03 } };
    }
    return added(writer, resource);
}

/// I/O port range: where it may start, its alignment and length, decoded
/// on 10 or 16 address lines.
fn io(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 8)) return false;
    var resource = start(item, acpi.ACPI_RES_IO);
    resource.flags = bit(item.byte(1), 0, acpi.ACPI_RESF_DECODE16);
    resource.data = .{ .range = .{
        .space = 1,
        .minimum = item.half(2),
        .maximum = item.half(4),
        .alignment = item.byte(6),
        .length = item.byte(7),
    } };
    return added(writer, resource);
}

/// Fixed I/O port range, decoded on 10 address lines.
fn fixedIo(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 4)) return false;
    var resource = start(item, acpi.ACPI_RES_IO);
    const base = item.half(1);
    resource.data = .{ .range = .{ .space = 1, .minimum = base, .maximum = base, .length = item.byte(3) } };
    return added(writer, resource);
}

/// Fixed DMA: a controller's channel and the request line the device is
/// wired to, at one transfer width.
fn fixedDma(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 6)) return false;
    var resource = start(item, acpi.ACPI_RES_DMA);
    const width = item.byte(5);
    resource.data = .{ .dma = .{
        .channels = writer.one(item.half(3)),
        .count = 1,
        .request_line = item.half(1),
        .widths = if (width <= 5) @as(u32, 1) << @intCast(width) else 0,
    } };
    return added(writer, resource);
}

/// A vendor's descriptor, small or large: its bytes.
fn vendor(item: Item, writer: *Writer) bool {
    var resource = start(item, acpi.ACPI_RES_VENDOR);
    const body = item.body();
    resource.vendor = writer.copy(body);
    resource.vendor_length = @intCast(body.len);
    return added(writer, resource);
}

fn unknown(item: Item, writer: *Writer) bool {
    var resource = start(item, acpi.ACPI_RES_UNKNOWN);
    const body = item.body();
    resource.vendor = writer.copy(body);
    resource.vendor_length = @intCast(body.len);
    return added(writer, resource);
}

// --- the large descriptors ------------------------------------------------------------

/// 24-bit memory range: its addresses and length in units of 256 bytes,
/// its alignment in bytes - 0 for 64 KiB.
fn memory24(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 12)) return false;
    var resource = start(item, acpi.ACPI_RES_MEMORY);
    resource.flags = bit(item.byte(3), 0, acpi.ACPI_RESF_WRITABLE);
    const alignment = item.half(8);
    resource.data = .{ .range = .{
        .minimum = @as(u64, item.half(4)) << 8,
        .maximum = @as(u64, item.half(6)) << 8,
        .alignment = if (alignment == 0) 0x10000 else alignment,
        .length = @as(u64, item.half(10)) << 8,
    } };
    return added(writer, resource);
}

fn register(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 15)) return false;
    var resource = start(item, acpi.ACPI_RES_REGISTER);
    resource.data = .{ .register = .{
        .space = item.byte(3),
        .bit_width = item.byte(4),
        .bit_offset = item.byte(5),
        .access_size = item.byte(6),
        .address = item.quad(7),
    } };
    return added(writer, resource);
}

fn memory32(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 20)) return false;
    var resource = start(item, acpi.ACPI_RES_MEMORY);
    resource.flags = bit(item.byte(3), 0, acpi.ACPI_RESF_WRITABLE);
    resource.data = .{ .range = .{
        .minimum = item.word(4),
        .maximum = item.word(8),
        .alignment = item.word(12),
        .length = item.word(16),
    } };
    return added(writer, resource);
}

fn fixedMemory32(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 12)) return false;
    var resource = start(item, acpi.ACPI_RES_MEMORY);
    resource.flags = bit(item.byte(3), 0, acpi.ACPI_RESF_WRITABLE);
    const base = item.word(4);
    resource.data = .{ .range = .{ .minimum = base, .maximum = base, .length = item.word(8) } };
    return added(writer, resource);
}

/// What an address space's descriptor's general and type-specific flags
/// say, for a range of the space `space`.
fn addressFlags(space: u8, general: u8, specific: u8, range: *acpi.AcpiRange) u32 {
    var flags: u32 = (if (general & 0x01 == 0) acpi.ACPI_RESF_PRODUCER else 0) |
        bit(general, 1, acpi.ACPI_RESF_SUBTRACTIVE) | bit(general, 2, acpi.ACPI_RESF_MIN_FIXED) |
        bit(general, 3, acpi.ACPI_RESF_MAX_FIXED);
    range.space = space;
    range.type_flags = specific;
    switch (space) {
        0 => {
            flags |= bit(specific, 0, acpi.ACPI_RESF_WRITABLE) | bit(specific, 5, acpi.ACPI_RESF_TRANSLATE_TYPE);
            range.caching = (specific >> 1) & 0x03;
            range.memory_kind = (specific >> 3) & 0x03;
        },
        1 => {
            flags |= bit(specific, 4, acpi.ACPI_RESF_TRANSLATE_TYPE) | bit(specific, 5, acpi.ACPI_RESF_SPARSE);
            range.io_ranges = specific & 0x03;
        },
        else => {},
    }
    return flags;
}

fn spaceKind(space: u8) u8 {
    return switch (space) {
        0 => acpi.ACPI_RES_MEMORY,
        1 => acpi.ACPI_RES_IO,
        2 => acpi.ACPI_RES_BUS,
        else => acpi.ACPI_RES_SPACE,
    };
}

/// The source an optional part from `at` on gives: its index, and the
/// name after it.
fn optionalSource(item: Item, writer: *Writer, at: usize, resource: *AcpiResource) void {
    if (item.bytes.len <= at + 1) return;
    resource.source = writer.name(item.bytes[at + 1 ..]);
    if (resource.source != null) resource.source_index = item.byte(at);
}

/// Word, DWord and QWord address space: its granularity, bounds,
/// translation and length at the width `T`, and the source where the
/// descriptor goes on.
fn address(item: Item, writer: *Writer, comptime T: type) bool {
    const width = @sizeOf(T);
    const fixed = 6 + 5 * width;
    if (item.bytes.len < fixed) return false;
    const space = item.byte(3);
    var resource = start(item, spaceKind(space));
    var range: acpi.AcpiRange = .{
        .granularity = little(T, item.bytes[6..]),
        .minimum = little(T, item.bytes[6 + width ..]),
        .maximum = little(T, item.bytes[6 + 2 * width ..]),
        .translation = little(T, item.bytes[6 + 3 * width ..]),
        .length = little(T, item.bytes[6 + 4 * width ..]),
    };
    resource.flags = addressFlags(space, item.byte(4), item.byte(5), &range);
    resource.data = .{ .range = range };
    optionalSource(item, writer, fixed, &resource);
    return added(writer, resource);
}

/// Extended address space: 64-bit, with its revision and the memory's
/// attributes, and no source.
fn extendedAddress(item: Item, writer: *Writer) bool {
    if (!fixedLength(item, 56)) return false;
    const space = item.byte(3);
    var resource = start(item, spaceKind(space));
    resource.revision = item.byte(6);
    var range: acpi.AcpiRange = .{
        .granularity = item.quad(8),
        .minimum = item.quad(16),
        .maximum = item.quad(24),
        .translation = item.quad(32),
        .length = item.quad(40),
        .attributes = item.quad(48),
    };
    resource.flags = addressFlags(space, item.byte(4), item.byte(5), &range);
    resource.data = .{ .range = range };
    return added(writer, resource);
}

/// Extended interrupt: its flags, a list of global system interrupts,
/// and the controller that has them where it is not the system's.
fn extendedIrq(item: Item, writer: *Writer) bool {
    if (item.bytes.len < 5) return false;
    const count: u32 = item.byte(4);
    const end = 5 + 4 * @as(usize, count);
    if (item.bytes.len < end) return false;
    var resource = start(item, acpi.ACPI_RES_INTERRUPT);
    const flags = item.byte(3);
    resource.flags = (if (flags & 0x01 == 0) acpi.ACPI_RESF_PRODUCER else 0) | bit(flags, 1, acpi.ACPI_RESF_EDGE) |
        bit(flags, 2, acpi.ACPI_RESF_ACTIVE_LOW) | bit(flags, 3, acpi.ACPI_RESF_SHARED) | bit(flags, 4, acpi.ACPI_RESF_WAKE);
    resource.data = .{ .interrupt = .{ .numbers = writer.numbers(item.bytes[5..end], u32, count), .count = count } };
    optionalSource(item, writer, end, &resource);
    return added(writer, resource);
}

/// The end of a connection's name: its vendor data's offset where it has
/// vendor data, the descriptor's end where it has none.
fn nameEnd(item: Item, vendor_offset: u16, vendor_length: u16) usize {
    return if (vendor_length != 0) vendor_offset else item.bytes.len;
}

/// A connection's vendor data, where its offset and length stay inside
/// the descriptor; false where they do not.
fn vendorData(item: Item, writer: *Writer, offset: u16, length: u16, resource: *AcpiResource) bool {
    if (length == 0) return true;
    const bytes = item.span(offset, @as(usize, offset) + length) orelse return false;
    resource.vendor = writer.copy(bytes);
    resource.vendor_length = length;
    return true;
}

/// The pins from `from` to `to`, two bytes each.
fn pinTable(item: Item, writer: *Writer, from: u16, to: usize) ?struct { [*]const u16, u32 } {
    const bytes = item.span(from, to) orelse return null;
    const count: u32 = @intCast(bytes.len / 2);
    return .{ writer.numbers(bytes, u16, count), count };
}

/// GPIO connection: as an interrupt or for input and output, its pins,
/// bias, drive strength and debounce, the controller, the vendor's data.
fn gpio(item: Item, writer: *Writer) bool {
    const fixed = 23;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, acpi.ACPI_RES_GPIO);
    resource.revision = item.byte(3);
    const connection = item.byte(4);
    const general = item.half(5);
    const specific = item.half(7);
    const pin_offset = item.half(14);
    const source_offset = item.half(17);
    const vendor_offset = item.half(19);
    const vendor_length = item.half(21);
    if (pin_offset < fixed) return false;
    resource.flags = if (general & 0x01 == 0) acpi.ACPI_RESF_PRODUCER else 0;
    var restriction: u8 = 0;
    switch (connection) {
        acpi.ACPI_GPIO_INTERRUPT => resource.flags |= bit(specific, 0, acpi.ACPI_RESF_EDGE) |
            bit(specific, 1, acpi.ACPI_RESF_ACTIVE_LOW) | bit(specific, 2, acpi.ACPI_RESF_ACTIVE_BOTH) |
            bit(specific, 3, acpi.ACPI_RESF_SHARED) | bit(specific, 4, acpi.ACPI_RESF_WAKE),
        acpi.ACPI_GPIO_IO => {
            resource.flags |= bit(specific, 3, acpi.ACPI_RESF_SHARED);
            restriction = @intCast(specific & 0x03);
        },
        else => {},
    }
    const pins, const count = pinTable(item, writer, pin_offset, source_offset) orelse return false;
    const source = item.span(source_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
    resource.source = writer.name(source);
    resource.source_index = item.byte(16);
    if (!vendorData(item, writer, vendor_offset, vendor_length, &resource)) return false;
    resource.data = .{ .gpio = .{
        .pins = pins,
        .count = count,
        .connection = connection,
        .pull = item.byte(9),
        .restriction = restriction,
        .drive_strength = item.half(10),
        .debounce = item.half(12),
    } };
    return added(writer, resource);
}

fn pinFunction(item: Item, writer: *Writer) bool {
    const fixed = 18;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, acpi.ACPI_RES_PIN_FUNCTION);
    resource.revision = item.byte(3);
    resource.flags = bit(item.half(4), 0, acpi.ACPI_RESF_SHARED);
    const pin_offset = item.half(9);
    const source_offset = item.half(12);
    const vendor_offset = item.half(14);
    const vendor_length = item.half(16);
    if (pin_offset < fixed) return false;
    const pins, const count = pinTable(item, writer, pin_offset, source_offset) orelse return false;
    const source = item.span(source_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
    resource.source = writer.name(source);
    resource.source_index = item.byte(11);
    if (!vendorData(item, writer, vendor_offset, vendor_length, &resource)) return false;
    resource.data = .{ .pins = .{ .pins = pins, .count = count, .function = item.half(7), .config = item.byte(6) } };
    return added(writer, resource);
}

/// Pin configuration, and a group's: the configuration's type and value,
/// the pins or the group, the controller.
fn pinConfig(item: Item, writer: *Writer, kind: u8) bool {
    const fixed = 20;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, kind);
    resource.revision = item.byte(3);
    const flags = item.half(4);
    resource.flags = bit(flags, 0, acpi.ACPI_RESF_SHARED) | (if (flags & 0x02 == 0) acpi.ACPI_RESF_PRODUCER else 0);
    var pins: acpi.AcpiPins = .{ .pins = undefined, .count = 0, .config = item.byte(6), .value = item.word(7) };
    var vendor_offset: u16 = undefined;
    var vendor_length: u16 = undefined;
    if (kind == acpi.ACPI_RES_PIN_CONFIG) {
        const pin_offset = item.half(11);
        const source_offset = item.half(14);
        vendor_offset = item.half(16);
        vendor_length = item.half(18);
        if (pin_offset < fixed) return false;
        pins.pins, pins.count = pinTable(item, writer, pin_offset, source_offset) orelse return false;
        const source = item.span(source_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
        resource.source = writer.name(source);
        resource.source_index = item.byte(13);
    } else {
        const source_offset = item.half(12);
        const label_offset = item.half(14);
        vendor_offset = item.half(16);
        vendor_length = item.half(18);
        if (source_offset < fixed) return false;
        const source = item.span(source_offset, label_offset) orelse return false;
        const label = item.span(label_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
        resource.source = writer.name(source);
        resource.source_index = item.byte(11);
        pins.pins = writer.none(u16);
        pins.label = writer.name(label);
    }
    if (!vendorData(item, writer, vendor_offset, vendor_length, &resource)) return false;
    resource.data = .{ .pins = pins };
    return added(writer, resource);
}

fn pinGroup(item: Item, writer: *Writer) bool {
    const fixed = 14;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, acpi.ACPI_RES_PIN_GROUP);
    resource.revision = item.byte(3);
    resource.flags = if (item.half(4) & 0x01 == 0) acpi.ACPI_RESF_PRODUCER else 0;
    const pin_offset = item.half(6);
    const label_offset = item.half(8);
    const vendor_offset = item.half(10);
    const vendor_length = item.half(12);
    if (pin_offset < fixed) return false;
    const pins, const count = pinTable(item, writer, pin_offset, label_offset) orelse return false;
    const label = item.span(label_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
    if (!vendorData(item, writer, vendor_offset, vendor_length, &resource)) return false;
    resource.data = .{ .pins = .{ .pins = pins, .count = count, .label = writer.name(label) } };
    return added(writer, resource);
}

fn pinGroupFunction(item: Item, writer: *Writer) bool {
    const fixed = 17;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, acpi.ACPI_RES_PIN_GROUP_FUNCTION);
    resource.revision = item.byte(3);
    const flags = item.half(4);
    resource.flags = bit(flags, 0, acpi.ACPI_RESF_SHARED) | (if (flags & 0x02 == 0) acpi.ACPI_RESF_PRODUCER else 0);
    const source_offset = item.half(9);
    const label_offset = item.half(11);
    const vendor_offset = item.half(13);
    const vendor_length = item.half(15);
    if (source_offset < fixed) return false;
    const source = item.span(source_offset, label_offset) orelse return false;
    const label = item.span(label_offset, nameEnd(item, vendor_offset, vendor_length)) orelse return false;
    resource.source = writer.name(source);
    resource.source_index = item.byte(8);
    if (!vendorData(item, writer, vendor_offset, vendor_length, &resource)) return false;
    resource.data = .{ .pins = .{ .pins = writer.none(u16), .count = 0, .function = item.half(6), .label = writer.name(label) } };
    return added(writer, resource);
}

/// Serial bus connection: the bus's type, its common flags, the type's
/// own fields, the vendor's data after them, and the controller.
fn serialBus(item: Item, writer: *Writer) bool {
    const fixed = 12;
    if (item.bytes.len < fixed) return false;
    const type_length = item.half(10);
    const end = fixed + @as(usize, type_length);
    if (item.bytes.len < end) return false;
    // Each type's own fields, which its type data has at least.
    const Shape = struct { least: usize, kind: u8 };
    const shape: Shape = switch (item.byte(5)) {
        1 => .{ .least = 6, .kind = acpi.ACPI_RES_I2C },
        2 => .{ .least = 9, .kind = acpi.ACPI_RES_SPI },
        3 => .{ .least = 10, .kind = acpi.ACPI_RES_UART },
        4 => .{ .least = 0, .kind = acpi.ACPI_RES_CSI2 },
        else => return unknown(item, writer),
    };
    const least = shape.least;
    const kind = shape.kind;
    if (type_length < least) return false;
    var resource = start(item, kind);
    resource.revision = item.byte(3);
    const general = item.byte(6);
    const specific = item.half(7);
    const type_revision = item.byte(9);
    resource.flags = bit(general, 0, acpi.ACPI_RESF_DEVICE_INITIATED) |
        (if (general & 0x02 == 0) acpi.ACPI_RESF_PRODUCER else 0) | bit(general, 2, acpi.ACPI_RESF_SHARED);
    resource.source = writer.name(item.bytes[end..]);
    resource.source_index = item.byte(4);
    const vendor_bytes = item.bytes[fixed + least .. end];
    resource.vendor = writer.copy(vendor_bytes);
    resource.vendor_length = @intCast(vendor_bytes.len);
    resource.data = switch (kind) {
        acpi.ACPI_RES_I2C => data: {
            resource.flags |= bit(specific, 0, acpi.ACPI_RESF_TEN_BIT);
            break :data .{ .i2c = .{ .speed = item.word(12), .address = item.half(16), .type_revision = type_revision } };
        },
        acpi.ACPI_RES_SPI => data: {
            resource.flags |= bit(specific, 0, acpi.ACPI_RESF_THREE_WIRE) | bit(specific, 1, acpi.ACPI_RESF_SELECT_HIGH);
            break :data .{ .spi = .{
                .speed = item.word(12),
                .data_bits = item.byte(16),
                .phase = item.byte(17),
                .polarity = item.byte(18),
                .chip_select = item.half(19),
                .type_revision = type_revision,
            } };
        },
        acpi.ACPI_RES_UART => data: {
            resource.flags |= bit(specific, 7, acpi.ACPI_RESF_BIG_ENDIAN);
            break :data .{ .uart = .{
                .baud = item.word(12),
                .rx_fifo = item.half(16),
                .tx_fifo = item.half(18),
                .parity = item.byte(20),
                .lines = item.byte(21),
                .flow_control = @intCast(specific & 0x03),
                .stop_bits = @intCast((specific >> 2) & 0x03),
                .data_bits = @as(u8, @intCast((specific >> 4) & 0x07)) + 5,
                .type_revision = type_revision,
            } };
        },
        else => .{ .csi2 = .{ .phy = @intCast(specific & 0x03), .port = @intCast((specific >> 2) & 0x3F), .type_revision = type_revision } },
    };
    return added(writer, resource);
}

/// Clock input: its frequency as a fraction in a unit, fixed or not, and
/// the clock's controller where the descriptor names one.
fn clockInput(item: Item, writer: *Writer) bool {
    const fixed = 13;
    if (item.bytes.len < fixed) return false;
    var resource = start(item, acpi.ACPI_RES_CLOCK);
    resource.revision = item.byte(3);
    const flags = item.half(4);
    resource.flags = bit(flags, 0, acpi.ACPI_RESF_VARIABLE);
    resource.source = writer.name(item.bytes[fixed..]);
    if (resource.source != null) resource.source_index = item.byte(12);
    resource.data = .{ .clock = .{ .divisor = item.half(6), .numerator = item.word(8), .scale = @intCast((flags >> 1) & 0x03) } };
    return added(writer, resource);
}
