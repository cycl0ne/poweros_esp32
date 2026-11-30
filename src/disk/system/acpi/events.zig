// SPDX-License-Identifier: MIT
//! The Events page: the machine's events acpi.resource serves
//! (GetAcpiEvents) - the fixed ones by name, then each general event by
//! its number - each with its method (`_L19`, `_E02`; `_Qxx` for the
//! embedded controller's, which runs the method each of the controller's
//! answers names), whether it wakes the machine and is left off while it
//! runs, whether it is on, and how many times it was raised since the
//! start; and the notifications the firmware's code sends, as they come
//! (AddAcpiNotify for every node), the newest first: when, about which
//! device, the value, and what it means - for a button, a lid, a battery,
//! the mains, a thermal zone or a processor what such a device means by
//! it, for the rest what every kind of device does.

const sdk = @import("sdk");
const dos = sdk.dos;
const acpi = sdk.resources.acpi;
const lb = sdk.gadgets.listbrowser;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const line_file = @import("line.zig");
const Line = line_file.Line;
const Rows = line_file.Rows;
const Text = line_file.Text;
const Id = line_file.Id;
const same = line_file.same;
const devices = @import("devices.zig");

/// The most events listed: both blocks of a machine with as many general
/// events as their numbers reach, and the three fixed ones.
pub const events_most = 259;
/// The most notifications kept in the list; the oldest goes first.
pub const notices_most = 100;

pub const column_count = 5;
pub const column_titles = [column_count]Id{ .MSG_COLUMN_EVENT, .MSG_COLUMN_METHOD, .MSG_COLUMN_WAKES, .MSG_COLUMN_ON, .MSG_COLUMN_RAISED };
pub const column_weights = [column_count]u16{ 40, 12, 18, 10, 14 };
pub const column_flags = [column_count]u16{ 0, 0, 0, 0, lb.COLUMN_NUMBER | lb.COLUMN_RIGHT };

pub const notice_column_count = 4;
pub const notice_column_titles = [notice_column_count]Id{ .MSG_COLUMN_TIME, .MSG_COLUMN_NODE, .MSG_COLUMN_VALUE, .MSG_COLUMN_MEANING };
pub const notice_column_weights = [notice_column_count]u16{ 10, 30, 8, 46 };
pub const notice_column_flags = [notice_column_count]u16{ lb.COLUMN_NOSORT, lb.COLUMN_NOSORT, lb.COLUMN_NOSORT, lb.COLUMN_NOSORT };

/// The events, read again into the rows; how many there are.
pub fn read(sys: *ExecBase, ab: *AcpiBase, words: *const Text, list: []acpi.AcpiEvent, rows: *Rows, cells: []Line) u32 {
    rows.begin(sys);
    const total = ab.GetAcpiEvents(list.ptr, @intCast(list.len));
    for (list[0..@min(total, list.len)], 0..) |event, index| {
        for (cells) |*cell| cell.clear();
        if (event.kind == acpi.ACPI_EVENT_FIXED) {
            switch (event.number) {
                acpi.ACPI_FIXED_GLOBAL_LOCK => cells[0].word(words, .MSG_EVENT_LOCK),
                acpi.ACPI_FIXED_SLEEP_BUTTON => cells[0].word(words, .MSG_EVENT_SLEEP_BUTTON),
                acpi.ACPI_FIXED_RTC => cells[0].word(words, .MSG_EVENT_ALARM),
                else => cells[0].say(words, .MSG_EVENT_FIXED, .{@as(u32, event.number)}),
            }
            cells[1].put("-");
        } else {
            if (event.flags & acpi.ACPI_EVENTF_CONTROLLER != 0) {
                cells[0].say(words, .MSG_EVENT_CONTROLLER, .{@as(u32, event.number)});
            } else {
                cells[0].say(words, .MSG_EVENT_GENERAL, .{@as(u32, event.number)});
            }
            const method = methodName(event);
            cells[1].putZ(&method);
        }
        if (event.flags & acpi.ACPI_EVENTF_WAKE != 0) cells[2].word(words, .MSG_EVENT_WAKES);
        cells[3].word(words, if (event.flags & acpi.ACPI_EVENTF_ENABLED != 0) .MSG_EVENT_ON else .MSG_EVENT_OFF);
        cells[4].add(sys, "%u", .{event.raised});
        _ = rows.add(sys, cells, 0, index, 0);
    }
    return total;
}

/// The method's name, as the firmware names it after the event: `_L`
/// for a level one, `_E` for an edge one, then its number in two
/// hexadecimal digits; `_Qxx` for the embedded controller's; a dash where
/// it has none.
fn methodName(event: acpi.AcpiEvent) [4:0]u8 {
    if (event.flags & acpi.ACPI_EVENTF_CONTROLLER != 0) return .{ '_', 'Q', 'x', 'x' };
    if (event.flags & acpi.ACPI_EVENTF_METHOD == 0 or event.number > 0xFF) return .{ '-', 0, 0, 0 };
    const kind: u8 = if (event.flags & acpi.ACPI_EVENTF_LEVEL != 0) 'L' else 'E';
    return .{ '_', kind, hexDigit(@intCast(event.number >> 4)), hexDigit(@intCast(event.number & 0x0F)) };
}

fn hexDigit(value: u4) u8 {
    return "0123456789ABCDEF"[value];
}

// --- the notifications ---------------------------------------------------------------

/// A notification's cells: the time it was taken, the node's path, the
/// value and its meaning; `missed` before it say how many were not kept.
pub fn noticeCells(sys: *ExecBase, dl: *DosBase, ab: *AcpiBase, words: *const Text, notice: *const acpi.AcpiNotice, cells: []Line) void {
    for (cells) |*cell| cell.clear();
    var stamp: dos.DateStamp = .{};
    _ = dl.DateStamp(&stamp);
    const seconds: u32 = @intCast(@divTrunc(stamp.tick, 50));
    const minute: u32 = @intCast(stamp.minute);
    cells[0].add(sys, "%02u:%02u:%02u", .{ minute / 60, minute % 60, seconds });
    var path: [devices.path_room]u8 = @splat(0);
    if (notice.node) |node| _ = ab.GetAcpiPath(node, &path, devices.path_room);
    cells[1].putZ(@ptrCast(&path));
    cells[2].add(sys, "0x%02x", .{notice.value});
    meaning(ab, words, notice, &cells[3]);
}

/// What the value means: for a value of the node's kind's own, what the
/// kind means by it where it is one of those the window knows.
fn meaning(ab: *AcpiBase, words: *const Text, notice: *const acpi.AcpiNotice, into: *Line) void {
    const word: Id = switch (notice.value) {
        acpi.ACPI_NOTIFY_BUS_CHECK => .MSG_NOTIFY_BUS_CHECK,
        acpi.ACPI_NOTIFY_DEVICE_CHECK => .MSG_NOTIFY_DEVICE_CHECK,
        acpi.ACPI_NOTIFY_DEVICE_WAKE => .MSG_NOTIFY_WAKE,
        acpi.ACPI_NOTIFY_EJECT_REQUEST => .MSG_NOTIFY_EJECT,
        acpi.ACPI_NOTIFY_DEVICE_CHECK_LIGHT => .MSG_NOTIFY_CHECK_LIGHT,
        acpi.ACPI_NOTIFY_FREQUENCY_MISMATCH => .MSG_NOTIFY_FREQUENCY,
        acpi.ACPI_NOTIFY_BUS_MODE_MISMATCH => .MSG_NOTIFY_BUS_MODE,
        acpi.ACPI_NOTIFY_POWER_FAULT => .MSG_NOTIFY_POWER_FAULT,
        acpi.ACPI_NOTIFY_CAPABILITIES_CHECK => .MSG_NOTIFY_CAPABILITIES,
        acpi.ACPI_NOTIFY_LOCATION_CHECK => .MSG_NOTIFY_LOCATION,
        acpi.ACPI_NOTIFY_LOCALITY_UPDATE => .MSG_NOTIFY_LOCALITY,
        acpi.ACPI_NOTIFY_SHUTDOWN_REQUEST => .MSG_NOTIFY_SHUTDOWN,
        acpi.ACPI_NOTIFY_AFFINITY_UPDATE => .MSG_NOTIFY_AFFINITY,
        acpi.ACPI_NOTIFY_MEMORY_UPDATE => .MSG_NOTIFY_MEMORY,
        acpi.ACPI_NOTIFY_DISCONNECT_RECOVER => .MSG_NOTIFY_RECOVER,
        acpi.ACPI_NOTIFY_STARTED => .MSG_NOTIFY_STARTED,
        else => if (notice.value >= acpi.ACPI_NOTIFY_DEVICE_SPECIFIC and notice.value < acpi.ACPI_NOTIFY_STARTED)
            ownMeaning(ab, notice)
        else
            .MSG_NOTIFY_RESERVED,
    };
    into.word(words, word);
}

/// What a kind of device means by a value from 0x80 on.
const Own = struct { id: []const u8, value: u32, word: Id };
const owns = [_]Own{
    .{ .id = "PNP0C0C", .value = 0x80, .word = .MSG_NOTIFY_PRESSED },
    .{ .id = "PNP0C0E", .value = 0x80, .word = .MSG_NOTIFY_PRESSED },
    .{ .id = "PNP0C0D", .value = 0x80, .word = .MSG_NOTIFY_LID },
    .{ .id = "PNP0C0A", .value = 0x80, .word = .MSG_NOTIFY_BATTERY_STATE },
    .{ .id = "PNP0C0A", .value = 0x81, .word = .MSG_NOTIFY_BATTERY_INFO },
    .{ .id = "ACPI0003", .value = 0x80, .word = .MSG_NOTIFY_MAINS },
    .{ .id = "ACPI0007", .value = 0x80, .word = .MSG_NOTIFY_SPEEDS },
    .{ .id = "ACPI0007", .value = 0x81, .word = .MSG_NOTIFY_IDLE },
};

fn ownMeaning(ab: *AcpiBase, notice: *const acpi.AcpiNotice) Id {
    const node = notice.node orelse return .MSG_NOTIFY_OWN;
    // A thermal zone, and a processor made as one, are no devices: their
    // kind says what they are.
    if (ab.EvaluateAcpi(node, null, null, 0, null)) |value| {
        defer ab.FreeAcpiValue(value);
        if (value.kind == acpi.ACPI_VALUE_OTHER) {
            if (value.integer == acpi.ACPI_TYPE_THERMAL) {
                if (notice.value == 0x80) return .MSG_NOTIFY_TEMPERATURE;
                if (notice.value == 0x81) return .MSG_NOTIFY_TRIP_POINTS;
            }
            if (value.integer == acpi.ACPI_TYPE_PROCESSOR) {
                if (notice.value == 0x80) return .MSG_NOTIFY_SPEEDS;
                if (notice.value == 0x81) return .MSG_NOTIFY_IDLE;
            }
        }
    }
    const identity = ab.EvaluateAcpi(node, "_HID", null, 0, null) orelse return .MSG_NOTIFY_OWN;
    defer ab.FreeAcpiValue(identity);
    var id: [16]u8 = @splat(0);
    var length: usize = 0;
    switch (identity.kind) {
        acpi.ACPI_VALUE_INTEGER => {
            var eisa: [7]u8 = undefined;
            if (!devices.eisaText(identity.integer, &eisa)) return .MSG_NOTIFY_OWN;
            @memcpy(id[0..7], &eisa);
            length = 7;
        },
        acpi.ACPI_VALUE_STRING => {
            length = @min(identity.count, id.len);
            @memcpy(id[0..length], identity.to.text[0..length]);
        },
        else => return .MSG_NOTIFY_OWN,
    }
    for (owns) |own| {
        if (own.value == notice.value and same(own.id, id[0..length])) return own.word;
    }
    return .MSG_NOTIFY_OWN;
}
