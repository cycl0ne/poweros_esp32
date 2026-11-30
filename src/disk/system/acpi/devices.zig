// SPDX-License-Identifier: MIT
//! The Devices page: the devices the firmware's code describes that are
//! there (NextAcpiDevice), as a tree in the namespace's order, a device
//! below the device it is in - each with what it is, its identity
//! (`_HID`) and the identities it is compatible with (`_CID`), its
//! address on its bus (`_ADR`), its unit (`_UID`) and its state by its
//! `_STA` - and the resources of the one picked, as its `_CRS` gives
//! them (GetAcpiResources): what each is, where it is, and what holds for
//! it. An identity the firmware gives as a number is shown as the seven
//! characters it stands for ("PNP0A08"). Reading them runs the firmware's
//! methods - `_STA`, `_HID`, `_CRS` - as the system's own start does.

const sdk = @import("sdk");
const acpi = sdk.resources.acpi;
const lb = sdk.gadgets.listbrowser;
const ExecBase = sdk.interface.exec.ExecBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const line_file = @import("line.zig");
const Line = line_file.Line;
const Rows = line_file.Rows;
const Text = line_file.Text;
const Id = line_file.Id;
const spanOf = line_file.spanOf;
const same = line_file.same;

/// Room for a path, as acpi.resource writes one.
pub const path_room = 160;
/// As many devices as the list holds; the rest are left out.
pub const devices_most = 512;
/// As deep as the tree goes; a device deeper is shown at that depth.
const depth_most = 16;

/// The devices' list: its columns.
pub const column_count = 7;
pub const column_titles = [column_count]Id{
    .MSG_COLUMN_DEVICE,      .MSG_COLUMN_DEVICE_KIND, .MSG_COLUMN_IDENTITY, .MSG_COLUMN_COMPATIBLE,
    .MSG_COLUMN_BUS_ADDRESS, .MSG_COLUMN_UNIT,        .MSG_COLUMN_STATE,
};
pub const column_weights = [column_count]u16{ 16, 26, 10, 16, 10, 12, 8 };
pub const column_flags = [column_count]u16{ 0, 0, 0, 0, 0, 0, 0 };

/// The resources' list: its columns.
pub const resource_column_count = 3;
pub const resource_column_titles = [resource_column_count]Id{ .MSG_COLUMN_RESOURCE, .MSG_COLUMN_WHERE, .MSG_COLUMN_DETAILS };
pub const resource_column_weights = [resource_column_count]u16{ 18, 36, 46 };
pub const resource_column_flags = [resource_column_count]u16{ lb.COLUMN_NOSORT, lb.COLUMN_NOSORT, lb.COLUMN_NOSORT };

/// A device as the list was made from it.
pub const Device = struct {
    node: *acpi.AcpiNode = undefined,
    path: [path_room]u8 = @splat(0),
};

/// The devices the list shows, in its order.
pub const Table = struct {
    devices: [devices_most]Device = undefined,
    count: usize = 0,
};

/// What a device is, by an identity it has.
const Kind = struct { id: []const u8, word: Id };
const kinds = [_]Kind{
    .{ .id = "PNP0A03", .word = .MSG_KIND_PCI_HOST },         .{ .id = "PNP0A08", .word = .MSG_KIND_PCIE_HOST },
    .{ .id = "PNP0A00", .word = .MSG_KIND_ISA_BUS },          .{ .id = "PNP0A05", .word = .MSG_KIND_CONTAINER },
    .{ .id = "PNP0A06", .word = .MSG_KIND_CONTAINER },        .{ .id = "PNP0C09", .word = .MSG_KIND_EC },
    .{ .id = "PNP0C0C", .word = .MSG_KIND_POWER_BUTTON },     .{ .id = "PNP0C0E", .word = .MSG_KIND_SLEEP_BUTTON },
    .{ .id = "PNP0C0D", .word = .MSG_KIND_LID },              .{ .id = "PNP0C0A", .word = .MSG_KIND_BATTERY },
    .{ .id = "ACPI0003", .word = .MSG_KIND_MAINS },           .{ .id = "PNP0C0B", .word = .MSG_KIND_FAN },
    .{ .id = "PNP0C14", .word = .MSG_KIND_WMI },              .{ .id = "PNP0B00", .word = .MSG_KIND_CLOCK },
    .{ .id = "PNP0103", .word = .MSG_KIND_EVENT_TIMER },      .{ .id = "PNP0100", .word = .MSG_KIND_TIMER },
    .{ .id = "PNP0200", .word = .MSG_KIND_DMA },              .{ .id = "PNP0000", .word = .MSG_KIND_PIC },
    .{ .id = "PNP0C01", .word = .MSG_KIND_SYSTEM_BOARD },     .{ .id = "PNP0C02", .word = .MSG_KIND_BOARD_RESOURCES },
    .{ .id = "PNP0303", .word = .MSG_KIND_KEYBOARD },         .{ .id = "PNP030B", .word = .MSG_KIND_KEYBOARD },
    .{ .id = "PNP0F13", .word = .MSG_KIND_MOUSE },            .{ .id = "PNP0501", .word = .MSG_KIND_SERIAL },
    .{ .id = "PNP0400", .word = .MSG_KIND_PRINTER_PORT },     .{ .id = "PNP0401", .word = .MSG_KIND_PRINTER_PORT },
    .{ .id = "PNP0700", .word = .MSG_KIND_FLOPPY },           .{ .id = "PNP0800", .word = .MSG_KIND_SPEAKER },
    .{ .id = "PNP0C04", .word = .MSG_KIND_FPU },              .{ .id = "ACPI0007", .word = .MSG_KIND_PROCESSOR },
    .{ .id = "ACPI0010", .word = .MSG_KIND_PROCESSORS },      .{ .id = "ACPI0006", .word = .MSG_KIND_GPE_BLOCK },
    .{ .id = "ACPI000E", .word = .MSG_KIND_TIME_ALARM },      .{ .id = "ACPI000D", .word = .MSG_KIND_POWER_METER },
    .{ .id = "ACPI0004", .word = .MSG_KIND_MODULE },          .{ .id = "ACPI0013", .word = .MSG_KIND_EVENT_DEVICE },
    .{ .id = "PNP0C50", .word = .MSG_KIND_HID_I2C },          .{ .id = "PNP0C40", .word = .MSG_KIND_BUTTONS },
    .{ .id = "MSFT0101", .word = .MSG_KIND_TPM },             .{ .id = "PNP0C31", .word = .MSG_KIND_TPM },
    .{ .id = "AMDI0030", .word = .MSG_KIND_GPIO },            .{ .id = "AMDI0031", .word = .MSG_KIND_GPIO },
    .{ .id = "AMDI0010", .word = .MSG_KIND_I2C },             .{ .id = "AMDI0019", .word = .MSG_KIND_I2C },
    .{ .id = "AMDI0020", .word = .MSG_KIND_UART },            .{ .id = "AMDI0040", .word = .MSG_KIND_SD },
    .{ .id = "AMDI0009", .word = .MSG_KIND_POWER_ENGINE },    .{ .id = "AMDI0005", .word = .MSG_KIND_POWER_ENGINE },
    .{ .id = "QEMU0002", .word = .MSG_KIND_FIRMWARE_CONFIG }, .{ .id = "PNP0C0F", .word = .MSG_KIND_LINK },
    .{ .id = "PNP0C80", .word = .MSG_KIND_MEMORY },           .{ .id = "PNP0D80", .word = .MSG_KIND_S0_IDLE },
};

/// The devices that are there, read again into `table` and the rows.
/// The depth of each is how many of the devices before it it is in.
pub fn read(sys: *ExecBase, ab: *AcpiBase, words: *const Text, table: *Table, rows: *Rows, cells: []Line) void {
    rows.begin(sys);
    table.count = 0;
    var ancestors: [depth_most]usize = undefined;
    var depth: usize = 0;
    var at: ?*acpi.AcpiNode = null;
    while (ab.NextAcpiDevice(at, null)) |node| : (at = node) {
        if (table.count == devices_most) break;
        const index = table.count;
        const device = &table.devices[index];
        device.* = .{ .node = node };
        _ = ab.GetAcpiPath(node, &device.path, path_room);
        const path = spanOf(@ptrCast(&device.path));
        while (depth > 0 and !isBelow(path, spanOf(@ptrCast(&table.devices[ancestors[depth - 1]].path)))) depth -= 1;
        table.count += 1;
        cellsOf(sys, ab, words, node, path, depth, cells);
        _ = rows.add(sys, cells, @intCast(depth), index, 0);
        if (depth < depth_most) {
            ancestors[depth] = index;
            depth += 1;
        }
    }
}

/// Whether `path` is of a name below `above`'s.
fn isBelow(path: []const u8, above: []const u8) bool {
    if (path.len <= above.len + 1) return false;
    if (path[above.len] != '.') return false;
    return same(path[0..above.len], above);
}

fn cellsOf(sys: *ExecBase, ab: *AcpiBase, words: *const Text, node: *acpi.AcpiNode, path: []const u8, depth: usize, cells: []Line) void {
    for (cells) |*cell| cell.clear();
    // The whole path at the top of the tree; below, the name alone.
    if (depth == 0) {
        cells[0].put(path);
    } else {
        var last: usize = path.len;
        while (last > 0 and path[last - 1] != '.') last -= 1;
        cells[0].put(path[last..]);
    }
    idText(sys, ab, node, "_HID", &cells[2]);
    idText(sys, ab, node, "_CID", &cells[3]);
    if (kindOf(cells[2].slice()) orelse kindOfAny(cells[3].slice())) |word| cells[1].word(words, word);
    numberText(sys, ab, node, "_ADR", &cells[4]);
    unitText(sys, ab, node, &cells[5]);
    stateText(ab, words, node, &cells[6]);
}

fn kindOf(id: []const u8) ?Id {
    if (id.len == 0) return null;
    for (kinds) |kind| {
        if (same(kind.id, id)) return kind.word;
    }
    return null;
}

/// The kind of the first of `ids`, a space between each, that has one.
fn kindOfAny(ids: []const u8) ?Id {
    var start: usize = 0;
    while (start < ids.len) {
        var end = start;
        while (end < ids.len and ids[end] != ' ') end += 1;
        if (kindOf(ids[start..end])) |word| return word;
        start = end + 1;
    }
    return null;
}

/// What `name` of `node` answers as a number, in hexadecimal; nothing
/// where it has none, a question mark where it is no number.
fn numberText(sys: *ExecBase, ab: *AcpiBase, node: *acpi.AcpiNode, name: [*:0]const u8, into: *Line) void {
    const value = ab.EvaluateAcpi(node, name, null, 0, null) orelse return;
    defer ab.FreeAcpiValue(value);
    if (value.kind != acpi.ACPI_VALUE_INTEGER) return into.put("?");
    into.add(sys, "0x%lx", .{value.integer});
}

/// What `_UID` answers: a number in decimal, or its text.
fn unitText(sys: *ExecBase, ab: *AcpiBase, node: *acpi.AcpiNode, into: *Line) void {
    const value = ab.EvaluateAcpi(node, "_UID", null, 0, null) orelse return;
    defer ab.FreeAcpiValue(value);
    switch (value.kind) {
        acpi.ACPI_VALUE_INTEGER => into.add(sys, "%lu", .{value.integer}),
        acpi.ACPI_VALUE_STRING => putShown(into, value.to.text[0..value.count]),
        else => into.put("?"),
    }
}

/// What `name` of `node` answers as identities - a number as its EISA
/// text, a string as it is, a package's each with a space between them.
fn idText(sys: *ExecBase, ab: *AcpiBase, node: *acpi.AcpiNode, name: [*:0]const u8, into: *Line) void {
    const value = ab.EvaluateAcpi(node, name, null, 0, null) orelse return;
    defer ab.FreeAcpiValue(value);
    if (value.kind != acpi.ACPI_VALUE_PACKAGE) return putId(sys, into, value);
    for (value.to.elements[0..value.count], 0..) |*element, index| {
        if (index > 0) into.put(" ");
        putId(sys, into, element);
    }
}

pub fn putId(sys: *ExecBase, into: *Line, value: *const acpi.AcpiValue) void {
    switch (value.kind) {
        acpi.ACPI_VALUE_STRING => putShown(into, value.to.text[0..value.count]),
        acpi.ACPI_VALUE_INTEGER => {
            var eisa: [7]u8 = undefined;
            if (eisaText(value.integer, &eisa)) into.put(&eisa) else into.add(sys, "0x%lx", .{value.integer});
        },
        else => into.put("?"),
    }
}

/// The device's state by its `_STA`: on, off - there, but not decoding
/// its resources - or failing; on where it has no `_STA`.
fn stateText(ab: *AcpiBase, words: *const Text, node: *acpi.AcpiNode, into: *Line) void {
    var status: u64 = acpi.ACPI_STA_PRESENT | acpi.ACPI_STA_ENABLED | acpi.ACPI_STA_SHOWN | acpi.ACPI_STA_FUNCTIONING;
    if (ab.EvaluateAcpi(node, "_STA", null, 0, null)) |value| {
        defer ab.FreeAcpiValue(value);
        if (value.kind == acpi.ACPI_VALUE_INTEGER) status = value.integer;
    }
    if (status & acpi.ACPI_STA_ENABLED == 0) return into.word(words, .MSG_STATE_OFF);
    if (status & acpi.ACPI_STA_FUNCTIONING == 0) return into.word(words, .MSG_STATE_FAILING);
    into.word(words, .MSG_STATE_ON);
}

/// An EISA identity, as the number `_HID` and `_CID` give it, as its
/// seven characters: three letters of five bits each in its first two
/// bytes, the first byte highest, and the four hexadecimal digits of the
/// next two. False where the number is not one.
pub fn eisaText(value: u64, into: *[7]u8) bool {
    if (value > 0xFFFF_FFFF) return false;
    const maker: u16 = @as(u16, @as(u8, @truncate(value))) << 8 | @as(u8, @truncate(value >> 8));
    if (maker & 0x8000 != 0) return false;
    for (0..3) |index| {
        const letter: u8 = @truncate((maker >> @intCast(10 - 5 * index)) & 0x1F);
        if (letter < 1 or letter > 26) return false;
        into[index] = '@' + letter;
    }
    const digits = "0123456789ABCDEF";
    const product = [2]u8{ @truncate(value >> 16), @truncate(value >> 24) };
    into[3] = digits[product[0] >> 4];
    into[4] = digits[product[0] & 0x0F];
    into[5] = digits[product[1] >> 4];
    into[6] = digits[product[1] & 0x0F];
    return true;
}

/// The firmware's text, a byte that is no printable character shown as
/// "?".
fn putShown(into: *Line, text: []const u8) void {
    var chunk: [32]u8 = undefined;
    var at: usize = 0;
    while (at < text.len) {
        const count = @min(chunk.len, text.len - at);
        for (text[at..][0..count], 0..) |char, index| chunk[index] = if (char >= 0x20 and char < 0x7F) char else '?';
        into.put(chunk[0..count]);
        at += count;
    }
}

// --- a device's resources ------------------------------------------------------------

/// The resources of `node`'s `_CRS`, a row each, read into the rows; a
/// row that says why where there are none.
pub fn readResources(sys: *ExecBase, ab: *AcpiBase, words: *const Text, node: *acpi.AcpiNode, rows: *Rows, cells: []Line) void {
    rows.begin(sys);
    var err: u32 = 0;
    const resources = ab.GetAcpiResources(node, &err) orelse {
        for (cells) |*cell| cell.clear();
        cells[0].word(words, switch (err) {
            acpi.ACPIERR_NO_TEMPLATE => .MSG_RES_NONE,
            acpi.ACPIERR_BROKEN => .MSG_RES_BROKEN,
            acpi.ACPIERR_FAILED => .MSG_RES_FAILED,
            acpi.ACPIERR_NO_MEMORY => .MSG_RES_NO_MEMORY,
            else => .MSG_RES_NONE,
        });
        _ = rows.add(sys, cells, 0, 0, 0);
        return;
    };
    defer ab.FreeAcpiResources(resources);
    var depth: u16 = 0;
    for (resources.items[0..resources.count], 0..) |*item, index| {
        resourceCells(sys, words, item, cells);
        // The resources of a choice are below it; its end is not.
        if (item.kind == acpi.ACPI_RES_CHOICES_END) depth = 0;
        _ = rows.add(sys, cells, if (item.kind == acpi.ACPI_RES_CHOICE) 0 else depth, index, 0);
        if (item.kind == acpi.ACPI_RES_CHOICE) depth = 1;
    }
}

fn resourceCells(sys: *ExecBase, words: *const Text, item: *const acpi.AcpiResource, cells: []Line) void {
    for (cells) |*cell| cell.clear();
    const kind = &cells[0];
    const where = &cells[1];
    const details = &cells[2];
    switch (item.kind) {
        acpi.ACPI_RES_MEMORY => {
            kind.word(words, .MSG_RES_MEMORY);
            rangeCells(sys, words, item, where, details);
            memoryDetails(words, item, details);
        },
        acpi.ACPI_RES_IO => {
            kind.word(words, .MSG_RES_IO);
            rangeCells(sys, words, item, where, details);
            if (item.flags & acpi.ACPI_RESF_DECODE16 != 0) {
                details.comma();
                details.word(words, .MSG_RES_DECODE16);
            }
        },
        acpi.ACPI_RES_BUS => {
            kind.word(words, .MSG_RES_BUS);
            rangeCells(sys, words, item, where, details);
        },
        acpi.ACPI_RES_SPACE => {
            kind.say(words, .MSG_RES_SPACE, .{@as(u32, item.data.range.space)});
            rangeCells(sys, words, item, where, details);
        },
        acpi.ACPI_RES_INTERRUPT => {
            kind.word(words, .MSG_RES_INTERRUPT);
            const interrupt = item.data.interrupt;
            for (interrupt.numbers[0..interrupt.count], 0..) |number, index| {
                if (index > 0) where.put(", ");
                where.add(sys, "%u", .{number});
            }
            if (item.source) |source| {
                where.put(" ");
                where.say(words, .MSG_RES_THROUGH, .{source});
            }
            triggerDetails(words, item, details);
        },
        acpi.ACPI_RES_DMA => {
            kind.word(words, .MSG_RES_DMA);
            const dma = item.data.dma;
            for (dma.channels[0..dma.count], 0..) |channel, index| {
                if (index > 0) where.put(", ");
                where.add(sys, "%u", .{channel});
            }
            if (item.flags & acpi.ACPI_RESF_BUS_MASTER != 0) details.word(words, .MSG_RES_BUS_MASTER);
        },
        acpi.ACPI_RES_REGISTER => {
            kind.word(words, .MSG_RES_REGISTER);
            const register = item.data.register;
            where.add(sys, "0x%lx", .{register.address});
            where.put(" ");
            where.word(words, spaceWord(register.space));
            details.say(words, .MSG_RES_BITS, .{ @as(u32, register.bit_width), @as(u32, register.bit_offset) });
        },
        acpi.ACPI_RES_GPIO => gpioCells(sys, words, item, kind, where, details),
        acpi.ACPI_RES_I2C => {
            kind.word(words, .MSG_RES_I2C);
            const bus = item.data.i2c;
            where.add(sys, "0x%x", .{@as(u32, bus.address)});
            onSource(words, item, where);
            details.add(sys, "%u kHz", .{bus.speed / 1000});
            if (item.flags & acpi.ACPI_RESF_TEN_BIT != 0) {
                details.comma();
                details.word(words, .MSG_RES_TEN_BIT);
            }
        },
        acpi.ACPI_RES_SPI => {
            kind.word(words, .MSG_RES_SPI);
            const bus = item.data.spi;
            where.say(words, .MSG_RES_CHIP_SELECT, .{@as(u32, bus.chip_select)});
            onSource(words, item, where);
            details.add(sys, "%u kHz", .{bus.speed / 1000});
            details.comma();
            details.say(words, .MSG_RES_WORD_BITS, .{@as(u32, bus.data_bits)});
        },
        acpi.ACPI_RES_UART => {
            kind.word(words, .MSG_RES_UART);
            const bus = item.data.uart;
            if (item.source) |source| where.putZ(source);
            details.add(sys, "%u baud", .{bus.baud});
            details.comma();
            details.say(words, .MSG_RES_WORD_BITS, .{@as(u32, bus.data_bits)});
        },
        acpi.ACPI_RES_CSI2 => {
            kind.word(words, .MSG_RES_CSI2);
            where.say(words, .MSG_RES_PORT, .{@as(u32, item.data.csi2.port)});
            onSource(words, item, where);
            details.put(if (item.data.csi2.phy == acpi.ACPI_CSI2_CPHY) "C-PHY" else "D-PHY");
        },
        acpi.ACPI_RES_PIN_FUNCTION, acpi.ACPI_RES_PIN_CONFIG, acpi.ACPI_RES_PIN_GROUP, acpi.ACPI_RES_PIN_GROUP_FUNCTION, acpi.ACPI_RES_PIN_GROUP_CONFIG => {
            kind.word(words, .MSG_RES_PINS);
            const pins = item.data.pins;
            if (pins.label) |label| {
                where.putZ(label);
            } else {
                pinList(sys, pins.pins[0..pins.count], where);
            }
            onSource(words, item, where);
            switch (item.kind) {
                acpi.ACPI_RES_PIN_FUNCTION, acpi.ACPI_RES_PIN_GROUP_FUNCTION => details.say(words, .MSG_RES_FUNCTION, .{@as(u32, pins.function)}),
                acpi.ACPI_RES_PIN_CONFIG, acpi.ACPI_RES_PIN_GROUP_CONFIG => details.say(words, .MSG_RES_CONFIG, .{ @as(u32, pins.config), pins.value }),
                else => {},
            }
        },
        acpi.ACPI_RES_CLOCK => {
            kind.word(words, .MSG_RES_CLOCK);
            if (item.source) |source| where.putZ(source);
            const clock = item.data.clock;
            const unit: [*:0]const u8 = switch (clock.scale) {
                acpi.ACPI_CLOCK_KHZ => "kHz",
                acpi.ACPI_CLOCK_MHZ => "MHz",
                else => "Hz",
            };
            if (clock.divisor > 1) {
                details.add(sys, "%u/%u %s", .{ clock.numerator, @as(u32, clock.divisor), unit });
            } else {
                details.add(sys, "%u %s", .{ clock.numerator, unit });
            }
        },
        acpi.ACPI_RES_CHOICE => {
            kind.word(words, .MSG_RES_CHOICE);
            const choice = item.data.choice;
            details.say(words, .MSG_RES_RATED, .{ words.get(ratingWord(choice.compatibility)), words.get(ratingWord(choice.performance)) });
        },
        acpi.ACPI_RES_CHOICES_END => kind.word(words, .MSG_RES_CHOICES_END),
        acpi.ACPI_RES_VENDOR => {
            kind.word(words, .MSG_RES_VENDOR);
            details.say(words, .MSG_RES_BYTES, .{item.vendor_length});
        },
        else => {
            kind.word(words, .MSG_RES_UNKNOWN);
            where.add(sys, "0x%02x", .{@as(u32, item.descriptor)});
            details.say(words, .MSG_RES_BYTES, .{item.vendor_length});
        },
    }
    if (item.flags & acpi.ACPI_RESF_PRODUCER != 0 and isRange(item.kind)) {
        details.comma();
        details.word(words, .MSG_RES_PRODUCER);
    }
}

fn isRange(kind: u8) bool {
    return kind == acpi.ACPI_RES_MEMORY or kind == acpi.ACPI_RES_IO or kind == acpi.ACPI_RES_BUS or kind == acpi.ACPI_RES_SPACE;
}

/// Whether the descriptor is an address space's - a Word, a DWord, a
/// QWord or an extended one - whose bounds are its first and last address
/// where both are fixed; the others' bounds are where it may start.
fn isAddressSpace(descriptor: u8) bool {
    return descriptor == 0x87 or descriptor == 0x88 or descriptor == 0x8A or descriptor == 0x8B;
}

/// Where a range is - its first and last address where it does not move,
/// the bounds it is placed in where it does - and how long it is.
fn rangeCells(sys: *ExecBase, words: *const Text, item: *const acpi.AcpiResource, where: *Line, details: *Line) void {
    const range = item.data.range;
    const both_fixed = acpi.ACPI_RESF_MIN_FIXED | acpi.ACPI_RESF_MAX_FIXED;
    if (range.length == 0) {
        where.add(sys, "0x%lx - 0x%lx", .{ range.minimum, range.maximum });
        details.word(words, .MSG_RES_NO_LENGTH);
        return;
    }
    const moves = if (isAddressSpace(item.descriptor)) item.flags & both_fixed != both_fixed else range.minimum != range.maximum;
    if (!moves) {
        const first = range.minimum;
        where.add(sys, "0x%lx - 0x%lx", .{ first, first +% (range.length - 1) });
    } else {
        where.add(sys, "0x%lx - 0x%lx", .{ range.minimum, range.maximum });
        details.say(words, .MSG_RES_MOVES, .{range.length});
    }
    if (range.translation != 0) {
        details.comma();
        details.say(words, .MSG_RES_TRANSLATED, .{range.translation});
    }
}

fn memoryDetails(words: *const Text, item: *const acpi.AcpiResource, details: *Line) void {
    details.comma();
    details.word(words, if (item.flags & acpi.ACPI_RESF_WRITABLE != 0) .MSG_RES_WRITABLE else .MSG_RES_READ_ONLY);
    switch (item.data.range.caching) {
        acpi.ACPI_CACHE_CACHEABLE => {
            details.comma();
            details.word(words, .MSG_RES_CACHEABLE);
        },
        acpi.ACPI_CACHE_WRITE_COMBINING => {
            details.comma();
            details.word(words, .MSG_RES_WRITE_COMBINING);
        },
        acpi.ACPI_CACHE_PREFETCHABLE => {
            details.comma();
            details.word(words, .MSG_RES_PREFETCHABLE);
        },
        else => {},
    }
}

/// An interrupt's trigger and polarity, whether it is shared and whether
/// it wakes the machine.
fn triggerDetails(words: *const Text, item: *const acpi.AcpiResource, details: *Line) void {
    details.comma();
    details.word(words, if (item.flags & acpi.ACPI_RESF_EDGE != 0) .MSG_RES_EDGE else .MSG_RES_LEVEL);
    details.comma();
    details.word(words, if (item.flags & acpi.ACPI_RESF_ACTIVE_BOTH != 0)
        .MSG_RES_ACTIVE_BOTH
    else if (item.flags & acpi.ACPI_RESF_ACTIVE_LOW != 0)
        .MSG_RES_ACTIVE_LOW
    else
        .MSG_RES_ACTIVE_HIGH);
    if (item.flags & acpi.ACPI_RESF_SHARED != 0) {
        details.comma();
        details.word(words, .MSG_RES_SHARED);
    }
    if (item.flags & acpi.ACPI_RESF_WAKE != 0) {
        details.comma();
        details.word(words, .MSG_RES_WAKES);
    }
}

fn gpioCells(sys: *ExecBase, words: *const Text, item: *const acpi.AcpiResource, kind: *Line, where: *Line, details: *Line) void {
    const gpio = item.data.gpio;
    const interrupt = gpio.connection == acpi.ACPI_GPIO_INTERRUPT;
    kind.word(words, if (interrupt) .MSG_RES_GPIO_INTERRUPT else .MSG_RES_GPIO);
    pinList(sys, gpio.pins[0..gpio.count], where);
    onSource(words, item, where);
    if (interrupt) {
        triggerDetails(words, item, details);
        if (gpio.debounce != 0) {
            details.comma();
            details.say(words, .MSG_RES_DEBOUNCE, .{ @as(u32, gpio.debounce / 100), @as(u32, gpio.debounce % 100) });
        }
    } else {
        details.comma();
        details.word(words, switch (gpio.restriction) {
            acpi.ACPI_GPIOIO_INPUT => .MSG_RES_INPUT,
            acpi.ACPI_GPIOIO_OUTPUT => .MSG_RES_OUTPUT,
            acpi.ACPI_GPIOIO_PRESERVE => .MSG_RES_PRESERVE,
            else => .MSG_RES_IN_OUT,
        });
        if (gpio.drive_strength != 0) {
            details.comma();
            details.add(sys, "%u.%02u mA", .{ @as(u32, gpio.drive_strength / 100), @as(u32, gpio.drive_strength % 100) });
        }
    }
    switch (gpio.pull) {
        acpi.ACPI_PULL_UP => {
            details.comma();
            details.word(words, .MSG_RES_PULL_UP);
        },
        acpi.ACPI_PULL_DOWN => {
            details.comma();
            details.word(words, .MSG_RES_PULL_DOWN);
        },
        else => {},
    }
}

/// The pins' numbers, a comma between them.
fn pinList(sys: *ExecBase, pins: []const u16, where: *Line) void {
    if (pins.len == 1) {
        where.add(sys, "%u", .{@as(u32, pins[0])});
        return;
    }
    for (pins, 0..) |pin, index| {
        if (index > 0) where.put(", ");
        where.add(sys, "%u", .{@as(u32, pin)});
    }
}

/// "of" the controller the resource names, after where it is.
fn onSource(words: *const Text, item: *const acpi.AcpiResource, where: *Line) void {
    const source = item.source orelse return;
    where.put(" ");
    where.say(words, .MSG_RES_OF, .{source});
}

fn spaceWord(space: u8) Id {
    return switch (space) {
        0 => .MSG_SPACE_MEMORY,
        1 => .MSG_SPACE_IO,
        2 => .MSG_SPACE_PCI,
        3 => .MSG_SPACE_EC,
        0x7F => .MSG_SPACE_FIXED,
        else => .MSG_SPACE_OTHER,
    };
}

fn ratingWord(rating: u8) Id {
    return switch (rating) {
        acpi.ACPI_CHOICE_GOOD => .MSG_RATING_GOOD,
        acpi.ACPI_CHOICE_ACCEPTABLE => .MSG_RATING_ACCEPTABLE,
        else => .MSG_RATING_SUBOPTIMAL,
    };
}
