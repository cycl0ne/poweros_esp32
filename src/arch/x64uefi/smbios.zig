// SPDX-License-Identifier: MPL-2.0
//! The machine as its firmware names it: who made it, what it is called,
//! its board, its firmware's version and date, the kind of case it is in
//! and the memory modules fitted - read from the firmware's SMBIOS tables
//! into the board's description (`SYSTAG_Machine`), once, as the kernel
//! starts.
//!
//! **Where the tables are.** A UEFI firmware lists them in its system
//! table's configuration table, beside the description tables, by one of
//! two identifiers: the 3.x entry point, which is preferred and reaches
//! the structures by a 64-bit address, and the older 2.x one. The entry
//! point is checked - its anchor, its length and its bytes summing to
//! nothing - before anything it points at is read, and the system table
//! is the one the stub handed over, in the firmware's runtime memory,
//! which the kernel keeps.
//!
//! **The structures** follow one another: a type, the length of the part
//! of fixed layout, a handle, that part, and the structure's strings, each
//! ended by a NUL and the whole set by a second one. A field of the fixed
//! part that names a string holds its number in the set, from 1; 0 names
//! none. The walk stops at the end-of-table structure (type 127), at the
//! end the entry point gives the table, or at a structure that does not
//! fit in it; a field past a structure's own length is a field its
//! firmware's version of the tables does not have, and is not read.
//!
//! Five types are read: the firmware (0), the machine (1), its board (2),
//! its case (3) - only its kind - and each memory module (17), whose sizes
//! are added up and whose kind and speed are the first module's that says.
//!
//! **What a maker never filled in** counts as nothing: many boards leave
//! the strings of their firmware's template, "To Be Filled By O.E.M.",
//! "Default string", "System Product Name". A program shows the board's
//! name where the machine's is empty, rather than one of those.

const std = @import("std");
const sdk = @import("sdk");
const st = sdk.expansion.systemtags;

/// The system table's count of configuration entries and where they are,
/// by their offsets; each entry is an identifier and an address.
const SYSTEM_TABLE_ENTRIES = 104;
const SYSTEM_TABLE_CONFIGURATION = 112;
const ENTRY_SIZE = 24;
/// More entries than any firmware lists: a count past it is not believed.
const max_entries = 256;

/// The configuration table's identifiers of the two entry points, as
/// their sixteen bytes stand in memory.
const smbios3_guid = [16]u8{ 0x44, 0x15, 0xfd, 0xf2, 0x94, 0x97, 0x2c, 0x4a, 0x99, 0x2e, 0xe5, 0xbb, 0xcf, 0x20, 0xe3, 0x94 };
const smbios2_guid = [16]u8{ 0x31, 0x2d, 0x9d, 0xeb, 0x88, 0x2d, 0xd3, 0x11, 0x9a, 0x16, 0x00, 0x90, 0x27, 0x3f, 0xc1, 0x4d };

/// The most of the structures read: far more than a firmware's tables
/// take, so that an end given wrongly cannot send the walk far.
const max_table = 64 * 1024;

/// The structures' types read here, and the one that ends them.
const TYPE_FIRMWARE = 0;
const TYPE_SYSTEM = 1;
const TYPE_BOARD = 2;
const TYPE_CASE = 3;
const TYPE_MEMORY = 17;
const TYPE_END = 127;

/// Where the structures are, as an entry point says.
pub const Table = struct {
    address: usize,
    /// How many bytes they take at the most.
    size: usize,
};

/// The machine's tables read into `machine`, through the configuration
/// table of the UEFI system table at `system_table`. False, and `machine`
/// as it was, where the firmware lists no entry point, or none that
/// holds.
pub fn read(system_table: usize, machine: *st.Machine) bool {
    if (system_table == 0) return false;
    const count = quadAt(system_table + SYSTEM_TABLE_ENTRIES);
    const entries = quadAt(system_table + SYSTEM_TABLE_CONFIGURATION);
    if (entries == 0 or count == 0 or count > max_entries) return false;
    if (entries > std.math.maxInt(usize) - max_entries * ENTRY_SIZE) return false;
    // The 3.x entry point where there is one that holds, else the 2.x.
    var found: ?Table = null;
    for ([_]*const [16]u8{ &smbios3_guid, &smbios2_guid }) |wanted| {
        var index: usize = 0;
        while (index < count and found == null) : (index += 1) {
            const at = @as(usize, @intCast(entries)) + index * ENTRY_SIZE;
            const guid: *const [16]u8 = @ptrFromInt(at);
            if (!std.mem.eql(u8, guid, wanted)) continue;
            const point = quadAt(at + 16);
            if (point == 0 or point > std.math.maxInt(usize) - 32) continue;
            const bytes: [*]const u8 = @ptrFromInt(@as(usize, @intCast(point)));
            found = entryPoint(bytes[0..32]);
        }
        if (found != null) break;
    }
    const table = found orelse return false;
    if (table.address == 0) return false;
    const structures: [*]const u8 = @ptrFromInt(table.address);
    machine.* = .{};
    walk(structures[0..@min(table.size, max_table)], machine);
    return true;
}

/// Where an entry point's structures are, where it holds: its anchor, its
/// length and its sum. `bytes` is the entry point and what follows it, 32
/// bytes, more than either entry point is.
pub fn entryPoint(bytes: *const [32]u8) ?Table {
    if (std.mem.eql(u8, bytes[0..5], "_SM3_")) {
        const length = bytes[6];
        if (length < 24 or length > 32 or !sumsToNothing(bytes[0..length])) return null;
        const size = std.mem.readInt(u32, bytes[12..16], .little);
        const address = std.mem.readInt(u64, bytes[16..24], .little);
        if (address > std.math.maxInt(usize)) return null;
        return .{ .address = @intCast(address), .size = size };
    }
    if (std.mem.eql(u8, bytes[0..4], "_SM_")) {
        // 30 is what some firmware says, after a slip in an early
        // version of the tables' description.
        const length = @max(bytes[5], 31);
        if (length > 32 or !sumsToNothing(bytes[0..length])) return null;
        // The part from "_DMI_" on has a sum of its own.
        if (!std.mem.eql(u8, bytes[16..21], "_DMI_") or !sumsToNothing(bytes[16..31])) return null;
        const size = std.mem.readInt(u16, bytes[22..24], .little);
        const address = std.mem.readInt(u32, bytes[24..28], .little);
        return .{ .address = address, .size = size };
    }
    return null;
}

fn sumsToNothing(bytes: []const u8) bool {
    var sum: u8 = 0;
    for (bytes) |byte| sum +%= byte;
    return sum == 0;
}

/// The structures in `table` read into `machine`.
pub fn walk(table: []const u8, machine: *st.Machine) void {
    var at: usize = 0;
    var board_read = false;
    var kind_read = false;
    while (at + 4 <= table.len) {
        const kind = table[at];
        const length = table[at + 1];
        if (length < 4 or at + length > table.len) return;
        const fixed = table[at .. at + length];
        // The strings run from the end of the fixed part to two NULs.
        const strings_at = at + length;
        const end = setEnd(table, strings_at) orelse return;
        const set = table[strings_at..end];
        switch (kind) {
            TYPE_FIRMWARE => {
                text(&machine.firmware_vendor, fixed, set, 0x04);
                text(&machine.firmware_version, fixed, set, 0x05);
                if (stringAt(fixed, set, 0x08)) |date| firmwareDay(machine, date);
            },
            TYPE_SYSTEM => {
                text(&machine.maker, fixed, set, 0x04);
                text(&machine.model, fixed, set, 0x05);
                text(&machine.version, fixed, set, 0x06);
            },
            TYPE_BOARD => if (!board_read) {
                // The first board is the machine's own; others are
                // cards in it. Whether its texts said anything or not.
                text(&machine.board_maker, fixed, set, 0x04);
                text(&machine.board_model, fixed, set, 0x05);
                board_read = true;
            },
            TYPE_CASE => if (!kind_read and fixed.len > 0x05) {
                machine.kind = kindOf(fixed[0x05] & 0x7F);
                kind_read = true;
            },
            TYPE_MEMORY => module(machine, fixed),
            TYPE_END => return,
            else => {},
        }
        // The next structure begins past the second NUL.
        at = end + 2;
    }
}

/// Where the string set from `from` ends: the place of its first NUL of
/// the two that end it. A set with no strings is the two NULs alone.
fn setEnd(table: []const u8, from: usize) ?usize {
    var at = from;
    while (at + 1 < table.len) : (at += 1) {
        if (table[at] == 0 and table[at + 1] == 0) return at;
    }
    return null;
}

/// The string the fixed part's byte at `field` names, where the part
/// reaches that far and the number names one.
fn stringAt(fixed: []const u8, set: []const u8, field: usize) ?[]const u8 {
    if (field >= fixed.len) return null;
    const number = fixed[field];
    if (number == 0) return null;
    var count: u8 = 1;
    var from: usize = 0;
    while (from < set.len) {
        var to = from;
        while (to < set.len and set[to] != 0) to += 1;
        if (count == number) return set[from..to];
        count += 1;
        from = to + 1;
    }
    return null;
}

/// The string at `field` into `into`: its spaces trimmed, cut to fit at a
/// character's start, nothing where it is a placeholder. A byte that is
/// no character - a control - is left out.
fn text(into: *[st.MACHINE_TEXT]u8, fixed: []const u8, set: []const u8, field: usize) void {
    into.* = @splat(0);
    const found = stringAt(fixed, set, field) orelse return;
    const trimmed = std.mem.trim(u8, found, " \t");
    if (placeholder(trimmed)) return;
    var length: usize = 0;
    var cut = false;
    for (trimmed) |byte| {
        if (byte < 0x20 or byte == 0x7F) continue;
        if (length + 1 >= into.len) {
            cut = true;
            break;
        }
        into[length] = byte;
        length += 1;
    }
    // A cut in the middle of a character goes back to its start.
    if (cut) {
        var start = length;
        while (start > 0 and into[start - 1] & 0xC0 == 0x80) start -= 1;
        if (start > 0 and into[start - 1] >= 0xC0) {
            const lead = into[start - 1];
            const wanted: usize = if (lead >= 0xF0) 4 else if (lead >= 0xE0) 3 else 2;
            if (length - (start - 1) < wanted) length = start - 1;
        }
    }
    @memset(into[length..], 0);
}

/// The texts makers leave as their firmware's template had them.
const placeholders = [_][]const u8{
    "to be filled by o.e.m.",
    "to be filled by oem",
    "default string",
    "system product name",
    "system manufacturer",
    "system version",
    "base board product name",
    "base board manufacturer",
    "not specified",
    "not applicable",
    "not available",
    "none",
    "o.e.m.",
    "oem",
    "unknown",
    "invalid",
    "n/a",
};

/// Whether `words` say nothing: empty, one of the templates' texts, or
/// one of the numbered ones ("Type2 - Board Vendor Name1").
pub fn placeholder(words: []const u8) bool {
    if (words.len == 0) return true;
    for (placeholders) |known| {
        if (std.ascii.eqlIgnoreCase(words, known)) return true;
    }
    if (words.len > 6 and std.ascii.startsWithIgnoreCase(words, "type") and std.ascii.isDigit(words[4])) {
        if (std.mem.indexOf(u8, words, " - ") != null) return true;
    }
    return false;
}

/// The firmware's day, from the "mm/dd/yyyy" or "mm/dd/yy" its tables
/// give: a year of two digits is from 2000 on, below 80, else 1900 on.
fn firmwareDay(machine: *st.Machine, date: []const u8) void {
    var parts: [3]u32 = @splat(0);
    var digits: [3]u32 = @splat(0);
    var part: usize = 0;
    for (date) |char| {
        if (char == '/') {
            part += 1;
            if (part == parts.len) return;
            continue;
        }
        if (!std.ascii.isDigit(char)) return;
        parts[part] = parts[part] * 10 + (char - '0');
        digits[part] += 1;
        if (digits[part] > 4) return;
    }
    if (part != 2) return;
    const month = parts[0];
    const day = parts[1];
    var year = parts[2];
    if (digits[2] == 2) year += if (year < 80) 2000 else 1900;
    if (month < 1 or month > 12 or day < 1 or day > 31 or year < 1980 or year > 9999) return;
    machine.firmware_year = @intCast(year);
    machine.firmware_month = @intCast(month);
    machine.firmware_day = @intCast(day);
}

/// The kind of machine a case's type number says.
pub fn kindOf(case_type: u8) u32 {
    return switch (case_type) {
        0x03, 0x04, 0x05, 0x06, 0x07, 0x0F, 0x10, 0x18 => st.MACHINE_DESKTOP,
        0x08, 0x09, 0x0A, 0x0E, 0x1F, 0x20 => st.MACHINE_LAPTOP,
        0x23, 0x24 => st.MACHINE_MINI,
        0x0D => st.MACHINE_ALL_IN_ONE,
        0x0B, 0x1E => st.MACHINE_TABLET,
        0x11, 0x16, 0x17, 0x19, 0x1C, 0x1D => st.MACHINE_SERVER,
        0x21, 0x22 => st.MACHINE_EMBEDDED,
        else => st.MACHINE_UNKNOWN,
    };
}

/// A memory module's structure added in: its size to the others', and
/// its kind and speed where none before said them.
fn module(machine: *st.Machine, fixed: []const u8) void {
    if (fixed.len < 0x0E) return;
    const size = std.mem.readInt(u16, fixed[0x0C..0x0E], .little);
    // No module in that socket.
    if (size == 0) return;
    machine.memory_modules += 1;
    if (size == 0x7FFF) {
        // The size is in the wider field, in mebibytes.
        if (fixed.len >= 0x20) {
            const wider = std.mem.readInt(u32, fixed[0x1C..0x20], .little) & 0x7FFF_FFFF;
            machine.memory_bytes += @as(u64, wider) << 20;
        }
    } else if (size != 0xFFFF) {
        // Kibibytes where the top bit is set, mebibytes where it is not.
        const amount: u64 = size & 0x7FFF;
        machine.memory_bytes += if (size & 0x8000 != 0) amount << 10 else amount << 20;
    }
    if (machine.memory_kind[0] == 0 and fixed.len > 0x12) {
        const name = memoryKind(fixed[0x12]);
        @memcpy(machine.memory_kind[0..name.len], name);
    }
    if (machine.memory_speed == 0) machine.memory_speed = speedOf(fixed);
}

/// A module's speed: as it is set up where its structure says so, else
/// the most it can run at; each in the wider field where the narrow one
/// says to look there.
fn speedOf(fixed: []const u8) u32 {
    const configured = wordSpeed(fixed, 0x20, 0x58);
    if (configured != 0) return configured;
    return wordSpeed(fixed, 0x15, 0x54);
}

fn wordSpeed(fixed: []const u8, narrow: usize, wide: usize) u32 {
    if (fixed.len < narrow + 2) return 0;
    const speed = std.mem.readInt(u16, fixed[narrow..][0..2], .little);
    if (speed != 0xFFFF) return speed;
    if (fixed.len < wide + 4) return 0;
    return std.mem.readInt(u32, fixed[wide..][0..4], .little) & 0x7FFF_FFFF;
}

/// The name of a module's kind, where it is one of those a PC has.
pub fn memoryKind(kind: u8) []const u8 {
    return switch (kind) {
        0x0F => "SDRAM",
        0x12 => "DDR",
        0x13, 0x14 => "DDR2",
        0x18 => "DDR3",
        0x1A => "DDR4",
        0x1B => "LPDDR",
        0x1C => "LPDDR2",
        0x1D => "LPDDR3",
        0x1E => "LPDDR4",
        0x20 => "HBM",
        0x21 => "HBM2",
        0x22 => "DDR5",
        0x23 => "LPDDR5",
        0x24 => "HBM3",
        else => "",
    };
}

fn quadAt(at: usize) u64 {
    return @as(*const volatile u64, @ptrFromInt(at)).*;
}

// --- tests ------------------------------------------------------------------------

const testing = std.testing;

/// A structure for a test: its fixed part (type and length set here, the
/// handle 0) and its strings.
fn put(into: []u8, at: *usize, kind: u8, body: []const u8, strings: []const []const u8) void {
    into[at.*] = kind;
    into[at.* + 1] = @intCast(body.len + 4);
    into[at.* + 2] = 0;
    into[at.* + 3] = 0;
    @memcpy(into[at.* + 4 ..][0..body.len], body);
    at.* += body.len + 4;
    for (strings) |string| {
        @memcpy(into[at.*..][0..string.len], string);
        at.* += string.len;
        into[at.*] = 0;
        at.* += 1;
    }
    if (strings.len == 0) {
        into[at.*] = 0;
        at.* += 1;
    }
    into[at.*] = 0;
    at.* += 1;
}

fn textOf(field: *const [st.MACHINE_TEXT]u8) []const u8 {
    return std.mem.sliceTo(field, 0);
}

test "a mini PC's tables: the machine, its board, its firmware, its modules" {
    var table: [512]u8 = @splat(0);
    var at: usize = 0;
    // The firmware: vendor 1, version 2, date 3.
    put(&table, &at, TYPE_FIRMWARE, &.{ 1, 2, 0, 0, 3, 0 }, &.{ "American Megatrends International, LLC.", "1.07", "03/15/2024" });
    // The machine: maker 1, model 2, version 3, serial 4.
    put(&table, &at, TYPE_SYSTEM, &.{ 1, 2, 3, 4 }, &.{ "GMKtec", "NucBox K6", "Default string", "Default string" });
    put(&table, &at, TYPE_BOARD, &.{ 1, 2, 0, 0 }, &.{ "  GMKtec  ", "Type2 - Board Product Name1" });
    // A second board, a card in it: not the machine's.
    put(&table, &at, TYPE_BOARD, &.{ 1, 2, 0, 0 }, &.{ "Other", "Card" });
    // The case: maker 1, kind 0x23 (a mini PC) with its lock bit set.
    put(&table, &at, TYPE_CASE, &.{ 1, 0x80 | 0x23 }, &.{"GMKtec"});
    // Two modules of 16 GiB, DDR5, 5600 configured; an empty socket.
    var memory: [0x24 - 4]u8 = @splat(0);
    std.mem.writeInt(u16, memory[0x0C - 4 ..][0..2], 16 * 1024, .little);
    memory[0x12 - 4] = 0x22;
    std.mem.writeInt(u16, memory[0x15 - 4 ..][0..2], 6400, .little);
    std.mem.writeInt(u16, memory[0x20 - 4 ..][0..2], 5600, .little);
    put(&table, &at, TYPE_MEMORY, &memory, &.{});
    put(&table, &at, TYPE_MEMORY, &memory, &.{});
    var empty = memory;
    std.mem.writeInt(u16, empty[0x0C - 4 ..][0..2], 0, .little);
    put(&table, &at, TYPE_MEMORY, &empty, &.{});
    put(&table, &at, TYPE_END, &.{}, &.{});
    // Past the end: never read.
    put(&table, &at, TYPE_SYSTEM, &.{ 1, 2, 0, 0 }, &.{ "Wrong", "Wrong" });

    var machine: st.Machine = .{};
    walk(table[0..at], &machine);
    try testing.expectEqualStrings("GMKtec", textOf(&machine.maker));
    try testing.expectEqualStrings("NucBox K6", textOf(&machine.model));
    try testing.expectEqualStrings("", textOf(&machine.version));
    try testing.expectEqualStrings("GMKtec", textOf(&machine.board_maker));
    try testing.expectEqualStrings("", textOf(&machine.board_model));
    try testing.expectEqualStrings("American Megatrends International, LLC.", textOf(&machine.firmware_vendor));
    try testing.expectEqualStrings("1.07", textOf(&machine.firmware_version));
    try testing.expectEqual(@as(u16, 2024), machine.firmware_year);
    try testing.expectEqual(@as(u8, 3), machine.firmware_month);
    try testing.expectEqual(@as(u8, 15), machine.firmware_day);
    try testing.expectEqual(st.MACHINE_MINI, machine.kind);
    try testing.expectEqual(@as(u32, 2), machine.memory_modules);
    try testing.expectEqual(@as(u64, 32) << 30, machine.memory_bytes);
    try testing.expectEqualStrings("DDR5", std.mem.sliceTo(&machine.memory_kind, 0));
    try testing.expectEqual(@as(u32, 5600), machine.memory_speed);
}

test "a structure that runs past the table ends the walk" {
    var table: [64]u8 = @splat(0);
    var at: usize = 0;
    put(&table, &at, TYPE_SYSTEM, &.{ 1, 2, 0, 0 }, &.{ "QEMU", "Standard PC (Q35 + ICH9, 2009)" });
    var machine: st.Machine = .{};
    // Cut inside the strings: no second NUL, nothing read.
    walk(table[0 .. at - 3], &machine);
    try testing.expectEqualStrings("", textOf(&machine.maker));
    // Its fixed part longer than what is left.
    table[1] = 200;
    walk(table[0..at], &machine);
    try testing.expectEqualStrings("", textOf(&machine.model));
}

test "fields past a structure's length are not read, and a string number past the set names none" {
    var table: [128]u8 = @splat(0);
    var at: usize = 0;
    // The firmware's structure of an early version: no date field.
    put(&table, &at, TYPE_FIRMWARE, &.{ 1, 2 }, &.{ "EFI Development Kit II / OVMF", "0.0.0" });
    put(&table, &at, TYPE_SYSTEM, &.{ 1, 7 }, &.{"QEMU"});
    var machine: st.Machine = .{};
    walk(table[0..at], &machine);
    try testing.expectEqualStrings("EFI Development Kit II / OVMF", textOf(&machine.firmware_vendor));
    try testing.expectEqual(@as(u16, 0), machine.firmware_year);
    try testing.expectEqualStrings("QEMU", textOf(&machine.maker));
    try testing.expectEqualStrings("", textOf(&machine.model));
}

test "sizes in kibibytes and in the wider field; an unknown size counts the module only" {
    var machine: st.Machine = .{};
    var memory: [0x5C]u8 = @splat(0);
    std.mem.writeInt(u16, memory[0x0C..0x0E], 0x8000 | 512, .little);
    module(&machine, &memory);
    std.mem.writeInt(u16, memory[0x0C..0x0E], 0x7FFF, .little);
    std.mem.writeInt(u32, memory[0x1C..0x20], 64 * 1024, .little);
    std.mem.writeInt(u16, memory[0x20..0x22], 0xFFFF, .little);
    std.mem.writeInt(u32, memory[0x58..0x5C], 8000, .little);
    module(&machine, &memory);
    std.mem.writeInt(u16, memory[0x0C..0x0E], 0xFFFF, .little);
    module(&machine, &memory);
    try testing.expectEqual(@as(u32, 3), machine.memory_modules);
    try testing.expectEqual((@as(u64, 512) << 10) + (@as(u64, 64) << 30), machine.memory_bytes);
    // The first module said no speed; the second's wider field did.
    try testing.expectEqual(@as(u32, 8000), machine.memory_speed);
}

test "entry points: their anchors, lengths and sums" {
    var point: [32]u8 = @splat(0);
    @memcpy(point[0..5], "_SM3_");
    point[6] = 24;
    point[7] = 3;
    std.mem.writeInt(u32, point[12..16], 0x1234, .little);
    std.mem.writeInt(u64, point[16..24], 0x7F00_0000, .little);
    var sum: u8 = 0;
    for (point[0..24]) |byte| sum +%= byte;
    point[5] = 0 -% sum;
    const three = entryPoint(&point).?;
    try testing.expectEqual(@as(usize, 0x7F00_0000), three.address);
    try testing.expectEqual(@as(usize, 0x1234), three.size);
    point[20] ^= 1;
    try testing.expect(entryPoint(&point) == null);

    var older: [32]u8 = @splat(0);
    @memcpy(older[0..4], "_SM_");
    older[5] = 31;
    @memcpy(older[16..21], "_DMI_");
    std.mem.writeInt(u16, older[22..24], 0x0400, .little);
    std.mem.writeInt(u32, older[24..28], 0x000F_0000, .little);
    var inner: u8 = 0;
    for (older[16..31]) |byte| inner +%= byte;
    older[21] = 0 -% inner;
    var whole: u8 = 0;
    for (older[0..31]) |byte| whole +%= byte;
    older[4] = 0 -% whole;
    const two = entryPoint(&older).?;
    try testing.expectEqual(@as(usize, 0x000F_0000), two.address);
    try testing.expectEqual(@as(usize, 0x0400), two.size);
}

test "placeholders, a long name cut at a character, the firmware's day" {
    try testing.expect(placeholder("To Be Filled By O.E.M."));
    try testing.expect(placeholder("Default String"));
    try testing.expect(placeholder("Type1 - Family"));
    try testing.expect(!placeholder("ThinkPad X280"));
    try testing.expect(!placeholder("Type-C Dock"));

    var table: [160]u8 = @splat(0);
    var at: usize = 0;
    // 62 letters and then a two-byte character, which does not fit.
    const long = "A" ** 62 ++ "\u{E4}";
    put(&table, &at, TYPE_SYSTEM, &.{ 1, 0, 0, 0 }, &.{long});
    var machine: st.Machine = .{};
    walk(table[0..at], &machine);
    try testing.expectEqualStrings("A" ** 62, textOf(&machine.maker));

    var day: st.Machine = .{};
    firmwareDay(&day, "12/01/09");
    try testing.expectEqual(@as(u16, 2009), day.firmware_year);
    firmwareDay(&day, "13/01/2009");
    try testing.expectEqual(@as(u8, 12), day.firmware_month);
}
