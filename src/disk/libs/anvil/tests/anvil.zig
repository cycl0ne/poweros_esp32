// SPDX-License-Identifier: MIT
//! Host tests of anvil.library's parts that need no window: icons placed
//! in the first free cell, the ground's geometry, the title's figures,
//! the tool types as Information writes them, the startup drawer's order
//! and waits, how far the wheel scrolls a drawer, a list's rows sorted
//! and the heading under a point, a drawer's ribbon - its buttons, what
//! they show - the Window menu's items where their numbers say, a
//! window's history for Back and Forward, a copy's rate, and the jump
//! table.

const std = @import("std");
const sdk = @import("sdk");
const graphics = sdk.graphics;
const place = @import("../icons/place.zig");
const ground = @import("../desktop/ground.zig");
const title = @import("../desktop/title.zig");
const drawer_path = @import("../drawer/path.zig");
const textview = @import("../drawer/textview.zig");
const drawer = @import("../drawer/_drawer.zig");
const ribbon = @import("../drawer/ribbon.zig");
const menus = @import("../desktop/menus.zig");
const history = @import("../drawer/history.zig");
const leaveout = @import("../desktop/leaveout.zig");
const information = @import("../info/information.zig");
const startup = @import("../desktop/startup.zig");
const work = @import("../desktop/work.zig");
const icons = @import("../icons/_icons.zig");
const volumes = @import("../desktop/volumes.zig");
const kexec = @import("host_rom").exec;
const anvil_prefs = sdk.prefs.anvil;
const Rect = graphics.Rect;

const testing = std.testing;

comptime {
    _ = @import("../anvil_lvo.zig");
}

test "placing: down the right edge a column at a time, around what is there" {
    const area = Rect{ .min_x = 0, .min_y = 0, .max_x = 300, .max_y = 200 };
    const cell = place.Cell{ .width = 100, .height = 100 };
    try testing.expectEqual(place.Point{ .x = 200, .y = 0 }, place.firstFree(area, cell, &.{}, .columns_from_right));
    const one = [_]Rect{.{ .min_x = 210, .min_y = 10, .max_x = 260, .max_y = 60 }};
    try testing.expectEqual(place.Point{ .x = 200, .y = 100 }, place.firstFree(area, cell, &one, .columns_from_right));
    const column = [_]Rect{ one[0], .{ .min_x = 220, .min_y = 120, .max_x = 280, .max_y = 180 } };
    try testing.expectEqual(place.Point{ .x = 100, .y = 0 }, place.firstFree(area, cell, &column, .columns_from_right));
    // A drawer fills rows from the top left.
    try testing.expectEqual(place.Point{ .x = 100, .y = 0 }, place.firstFree(area, cell, &.{.{ .min_x = 0, .min_y = 0, .max_x = 50, .max_y = 50 }}, .rows_from_left));
    // Every cell taken: the first, rather than off the ground.
    const all = [_]Rect{area};
    try testing.expectEqual(place.Point{ .x = 200, .y = 0 }, place.firstFree(area, cell, &all, .columns_from_right));
}

test "the ground: a picture scaled to cover, centred, and which colours are light" {
    // Wider than the ground: as high as it, cut equally left and right.
    try testing.expectEqual(Rect{ .min_x = -100, .min_y = 0, .max_x = 1100, .max_y = 600 }, ground.cover(800, 400, 1000, 600));
    // Taller: as wide as it, cut at top and bottom.
    try testing.expectEqual(Rect{ .min_x = 0, .min_y = -200, .max_x = 1000, .max_y = 800 }, ground.cover(500, 500, 1000, 600));
    try testing.expectEqual(Rect{ .min_x = 450, .min_y = 250, .max_x = 550, .max_y = 350 }, ground.centred(100, 100, 1000, 600));
    try testing.expect(ground.isLight(0xFFAAAAAA));
    try testing.expect(!ground.isLight(0xFF3A5F8A));
    try testing.expect(!ground.isLight(0xFF000000));
}

test "the title: free memory in the unit that suits it, PSRAM only when there is some" {
    var text: [96]u8 = undefined;
    const n = title.memoryTitle(&text, 123 * 1024 + 500, 4_620_288, false, null, &.{});
    try testing.expectEqualStrings("Anvil   Internal 123 KB free   PSRAM 4.4 MB free", text[0..n]);
    try testing.expectEqual(@as(u8, 0), text[n]);
    const m = title.memoryTitle(&text, 1_000 * 1024, 0, false, null, &.{});
    try testing.expectEqualStrings("Anvil   Internal 1,000 KB free", text[0..m]);
    // Rounded down: a megabyte short of a gigabyte is not one.
    const k = title.memoryTitle(&text, 1023 * 1024 * 1024 + 1023 * 1024, 1024 * 1024, false, null, &.{});
    try testing.expectEqualStrings("Anvil   Internal 1023.9 MB free   PSRAM 1.0 MB free", text[0..k]);
}

test "the title: one figure where the RAM is one kind" {
    var text: [96]u8 = undefined;
    const n = title.memoryTitle(&text, 8_373_475 * 1024, 123, true, null, &.{});
    try testing.expectEqualStrings("Anvil   Memory 7.98 GB free", text[0..n]);
    const m = title.memoryTitle(&text, 508_548 * 1024, 0, true, null, &.{});
    try testing.expectEqualStrings("Anvil   Memory 496.6 MB free", text[0..m]);
    // A hundredth below ten keeps its nought.
    const k = title.memoryTitle(&text, 2 * 1024 * 1024 * 1024 + 64 * 1024 * 1024, 0, true, null, &.{});
    try testing.expectEqualStrings("Anvil   Memory 2.06 GB free", text[0..k]);
    // In a German locale's words and numbers.
    const german = title.Words{ .memory = "Speicher", .free = "frei", .group = ".", .point = "," };
    const tenths = title.memoryTitle(&text, 508_548 * 1024, 0, true, null, &german);
    try testing.expectEqualStrings("Anvil   Speicher 496,6 MB frei", text[0..tenths]);
    const hundredths = title.memoryTitle(&text, 2 * 1024 * 1024 * 1024 + 64 * 1024 * 1024, 0, true, null, &german);
    try testing.expectEqualStrings("Anvil   Speicher 2,06 GB frei", text[0..hundredths]);
    const thousands = title.memoryTitle(&text, 1_000 * 1024, 0, false, null, &.{ .internal = "Intern", .free = "frei", .group = "." });
    try testing.expectEqualStrings("Anvil   Intern 1.000 KB frei", text[0..thousands]);
}

test "the title: the battery's charge where a cell is measured" {
    const battery = @import("sdk").resources.battery;
    var text: [96]u8 = undefined;
    var state = battery.BatteryState{ .flags = battery.BATTF_MEASURED | battery.BATTF_PRESENT, .percent = 70 };
    var n = title.memoryTitle(&text, 446 * 1024, 32_747 * 1024, false, &state, &.{});
    try testing.expectEqualStrings("Anvil   Internal 446 KB free   PSRAM 31.9 MB free   Battery 70%", text[0..n]);
    state.flags |= battery.BATTF_KNOWS_EXTERNAL | battery.BATTF_EXTERNAL;
    n = title.memoryTitle(&text, 446 * 1024, 0, false, &state, &.{});
    try testing.expectEqualStrings("Anvil   Internal 446 KB free   Battery 70%, external power", text[0..n]);
    state.flags |= battery.BATTF_CHARGING;
    state.percent = 100;
    n = title.memoryTitle(&text, 446 * 1024, 32_747 * 1024, false, &state, &.{});
    try testing.expectEqualStrings("Anvil   Internal 446 KB free   PSRAM 31.9 MB free   Battery 100%, charging", text[0..n]);
    // Measured, but no cell: nothing said.
    state.flags = battery.BATTF_MEASURED;
    n = title.memoryTitle(&text, 446 * 1024, 0, false, &state, &.{});
    try testing.expectEqualStrings("Anvil   Internal 446 KB free", text[0..n]);
}

test "a drawer's path: its parent, a name joined on, its last part" {
    try testing.expectEqualStrings("Work:Pictures", drawer_path.parent("Work:Pictures/Holiday").?);
    try testing.expectEqualStrings("Work:", drawer_path.parent("Work:Pictures").?);
    try testing.expect(drawer_path.parent("Work:") == null);
    var into: [32]u8 = undefined;
    try testing.expectEqualStrings("Work:Pictures", into[0..drawer_path.join(&into, "Work:", "Pictures").?]);
    try testing.expectEqualStrings("Work:Pictures/One", into[0..drawer_path.join(&into, "Work:Pictures", "One").?]);
    try testing.expectEqual(@as(u8, 0), into[17]);
    try testing.expect(drawer_path.join(into[0..8], "Work:", "Pictures") == null);
    try testing.expectEqualStrings("Holiday", drawer_path.lastPart("Work:Pictures/Holiday"));
    try testing.expectEqualStrings("Work", drawer_path.lastPart("Work:"));
}

test "the desktop made another size: an icon keeps its distance from the edge it is nearer, and stays on the ground" {
    const look = icons.Look{ .font_height = 10 };
    var pixels: [16]u8 = @splat(0);
    const image = sdk.icon.IconImage{ .width = 40, .height = 40, .pixels = &pixels };

    // 1024 by 768 made 1280 by 1024: a disk at the right edge keeps its
    // distance from it, one at the bottom from the bottom, one at the top
    // left stays.
    var disk = icons.Icon{ .picture = &image, .x = 950, .y = 30 };
    try testing.expect(volumes.keepWithEdges(&disk, &look, 1024, 768, 1280, 1024));
    try testing.expectEqual([2]i32{ 1206, 30 }, [2]i32{ disk.x, disk.y });
    var low = icons.Icon{ .picture = &image, .x = 100, .y = 700 };
    try testing.expect(volumes.keepWithEdges(&low, &look, 1024, 768, 1280, 1024));
    try testing.expectEqual([2]i32{ 100, 956 }, [2]i32{ low.x, low.y });
    var corner = icons.Icon{ .picture = &image, .x = 20, .y = 30 };
    try testing.expect(!volumes.keepWithEdges(&corner, &look, 1024, 768, 1280, 1024));
    try testing.expectEqual([2]i32{ 20, 30 }, [2]i32{ corner.x, corner.y });

    // And back: where they were.
    try testing.expect(volumes.keepWithEdges(&disk, &look, 1280, 1024, 1024, 768));
    try testing.expectEqual([2]i32{ 950, 30 }, [2]i32{ disk.x, disk.y });
    try testing.expect(volumes.keepWithEdges(&low, &look, 1280, 1024, 1024, 768));
    try testing.expectEqual([2]i32{ 100, 700 }, [2]i32{ low.x, low.y });

    // 2560 wide made 1024: an icon on the left half past the new width is
    // moved in until all of it is on the ground.
    var far = icons.Icon{ .picture = &image, .x = 1200, .y = 30 };
    try testing.expect(volumes.keepWithEdges(&far, &look, 2560, 1440, 1024, 768));
    try testing.expectEqual(@as(i32, 1024), far.box(&look).max_x);
    try testing.expectEqual(@as(i32, 30), far.y);
}

test "snapping: the free cell nearest where an icon was let go, counted from the ground's own edge" {
    const area = Rect{ .min_x = 0, .min_y = 0, .max_x = 300, .max_y = 200 };
    const cell = place.Cell{ .width = 100, .height = 100 };
    // A drawer's grid from the left: the cell nearest, rounded.
    try testing.expectEqual(place.Point{ .x = 100, .y = 0 }, place.nearestFree(area, cell, &.{}, .{ .x = 90, .y = 10 }, .rows_from_left));
    try testing.expectEqual(place.Point{ .x = 200, .y = 100 }, place.nearestFree(area, cell, &.{}, .{ .x = 160, .y = 70 }, .rows_from_left));
    // Past the ground's edge: the last cell inside it.
    try testing.expectEqual(place.Point{ .x = 200, .y = 100 }, place.nearestFree(area, cell, &.{}, .{ .x = 900, .y = 900 }, .rows_from_left));
    try testing.expectEqual(place.Point{ .x = 0, .y = 0 }, place.nearestFree(area, cell, &.{}, .{ .x = -50, .y = -50 }, .rows_from_left));
    // That cell taken: the free one nearest of the ring round it.
    const there = [_]Rect{.{ .min_x = 110, .min_y = 10, .max_x = 160, .max_y = 60 }};
    try testing.expectEqual(place.Point{ .x = 0, .y = 0 }, place.nearestFree(area, cell, &there, .{ .x = 90, .y = 10 }, .rows_from_left));
    try testing.expectEqual(place.Point{ .x = 200, .y = 0 }, place.nearestFree(area, cell, &there, .{ .x = 140, .y = 0 }, .rows_from_left));
    // The desktop's grid from the right edge: an area not a whole number
    // of cells wide still has its first column at the edge.
    const wide = Rect{ .min_x = 0, .min_y = 0, .max_x = 350, .max_y = 200 };
    try testing.expectEqual(place.Point{ .x = 250, .y = 100 }, place.nearestFree(wide, cell, &.{}, .{ .x = 240, .y = 110 }, .columns_from_right));
    try testing.expectEqual(place.Point{ .x = 150, .y = 0 }, place.nearestFree(wide, cell, &.{}, .{ .x = 170, .y = 20 }, .columns_from_right));
    // Every cell taken: the nearest, rather than off the ground.
    const all = [_]Rect{area};
    try testing.expectEqual(place.Point{ .x = 100, .y = 0 }, place.nearestFree(area, cell, &all, .{ .x = 90, .y = 10 }, .rows_from_left));
}

test "a disk's title: how full, free and used, in K, then M, G, T and P past 9,999 of each" {
    var text: [96]u8 = undefined;
    const n = drawer_path.diskTitle(&text, "Work", 1000, 450, 1024, &.{});
    try testing.expectEqualStrings("Work  45% full, 550K free, 450K in use", text[0..n]);
    const m = drawer_path.diskTitle(&text, "Card", 4_000_000, 1_000_000, 512, &.{});
    try testing.expectEqualStrings("Card  25% full, 1,464M free, 488M in use", text[0..m]);
    // A 2 TB disk a quarter full, in 4 KiB blocks.
    const g = drawer_path.diskTitle(&text, "Big", 488_281_250, 122_070_312, 4096, &.{});
    try testing.expectEqualStrings("Big  25% full, 1,396G free, 465G in use", text[0..g]);
    try testing.expectEqualStrings("Gone", text[0..drawer_path.diskTitle(&text, "Gone", 0, 0, 0, &.{})]);
    // Each unit up to 9,999, the next past it; P as far as a u64 goes.
    var size: [24]u8 = undefined;
    try testing.expectEqualStrings("9,999M", size[0..drawer_path.amount(&size, 9999 << 20, ",")]);
    try testing.expectEqualStrings("9G", size[0..drawer_path.amount(&size, 10000 << 20, ",")]);
    try testing.expectEqualStrings("12T", size[0..drawer_path.amount(&size, 12 << 40, ",")]);
    try testing.expectEqualStrings("10P", size[0..drawer_path.amount(&size, 10 << 50, ",")]);
    try testing.expectEqualStrings("16,383P", size[0..drawer_path.amount(&size, ~@as(u64, 0), ",")]);
    // In a German locale's numbers, the thousands parted by points.
    try testing.expectEqualStrings("9.999M", size[0..drawer_path.amount(&size, 9999 << 20, ".")]);
    const german = drawer_path.Words{ .full = "voll", .free = "frei", .in_use = "belegt", .group = "." };
    const card = drawer_path.diskTitle(&text, "Card", 4_000_000, 1_000_000, 512, &german);
    try testing.expectEqualStrings("Card  25% voll, 1.464M frei, 488M belegt", text[0..card]);
    // Cut where `into` ends, a separator too.
    try testing.expectEqual(@as(usize, 2), drawer_path.number(size[0..2], 12_345, "."));
    try testing.expectEqualStrings("12", size[0..2]);
}

test "rows: names in order case aside, the protection as hsparwed" {
    const folding: textview.Order = .{ .unicode_base = try @import("host_rom").unicode.setUpForTests() };
    defer kexec.deinit();
    try testing.expect(textview.nameBefore(&folding, "apple", "Banana"));
    try testing.expect(!textview.nameBefore(&folding, "Banana", "apple"));
    try testing.expect(textview.nameBefore(&folding, "Note", "notes"));
    var bits: [8]u8 = undefined;
    textview.protectionText(&bits, 0);
    try testing.expectEqualStrings("----rwed", &bits);
    textview.protectionText(&bits, sdk.dos.FIBF_SCRIPT | sdk.dos.FIBF_DELETE | sdk.dos.FIBF_WRITE);
    try testing.expectEqualStrings("-s--r-e-", &bits);
}

/// The rows' names in their order, a space between each.
fn rowNames(list: *sdk.exec.List, into: []u8) []const u8 {
    var length: usize = 0;
    var it = list.iterator();
    while (it.next()) |node| {
        const row: *icons.Icon = @alignCast(@fieldParentPtr("node", node));
        if (length > 0) {
            into[length] = ' ';
            length += 1;
        }
        @memcpy(into[length..][0..row.label_len], row.name());
        length += row.label_len;
    }
    return into[0..length];
}

test "rows: sorted where they are by name, date or size, and turned over - drawers first either way" {
    try kexec.setUp();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    const Given = struct { name: []const u8, drawer: bool, size: u64, days: i32 };
    const given = [_]Given{
        .{ .name = "beta", .drawer = false, .size = 300, .days = 2 },
        .{ .name = "Zeta", .drawer = true, .size = 0, .days = 1 },
        .{ .name = "alpha", .drawer = false, .size = 100, .days = 3 },
        .{ .name = "gamma", .drawer = false, .size = 200, .days = 1 },
        .{ .name = "Apps", .drawer = true, .size = 0, .days = 5 },
        .{ .name = "delta", .drawer = false, .size = 50, .days = 4 },
    };
    var rows: [given.len]icons.Icon = @splat(.{});
    var list: sdk.exec.List = .{};
    list.init(.unknown);
    for (&rows, given) |*row, each| {
        @memcpy(row.label[0..each.name.len], each.name);
        row.label_len = @intCast(each.name.len);
        row.entry = .{ .kind = if (each.drawer) sdk.dos.ST_USERDIR else sdk.dos.ST_FILE, .size = each.size, .date = .{ .days = each.days } };
        sys.AddTail(&list, &row.node);
    }
    var text: [64]u8 = undefined;
    textview.sort(sys, &.{}, &list, .name, false);
    try testing.expectEqualStrings("Apps Zeta alpha beta delta gamma", rowNames(&list, &text));
    textview.sort(sys, &.{}, &list, .name, true);
    try testing.expectEqualStrings("Zeta Apps gamma delta beta alpha", rowNames(&list, &text));
    textview.sort(sys, &.{}, &list, .date, false);
    try testing.expectEqualStrings("Apps Zeta delta alpha beta gamma", rowNames(&list, &text));
    textview.sort(sys, &.{}, &list, .date, true);
    try testing.expectEqualStrings("Zeta Apps gamma beta alpha delta", rowNames(&list, &text));
    // Drawers are all the same size: by name, then turned over with the rest.
    textview.sort(sys, &.{}, &list, .size, false);
    try testing.expectEqualStrings("Apps Zeta beta gamma alpha delta", rowNames(&list, &text));
    textview.sort(sys, &.{}, &list, .size, true);
    try testing.expectEqualStrings("Zeta Apps delta alpha gamma beta", rowNames(&list, &text));
    // A row read later goes where the order puts it.
    var late: icons.Icon = .{};
    @memcpy(late.label[0..3], "eta");
    late.label_len = 3;
    late.entry = .{ .size = 75 };
    textview.insert(sys, &.{}, &list, &late, .size, true);
    try testing.expectEqualStrings("Zeta Apps delta eta alpha gamma beta", rowNames(&list, &text));
    while (sys.RemHead(&list)) |_| {}
}

test "the headings: under a point, the last reaching the view's edge; which sort" {
    const look = icons.Look{ .font_height = 10 };
    const cols = textview.columns(&look, 800);
    try testing.expectEqual(textview.Heading.name, textview.headingAt(cols, 0, 800).?);
    try testing.expectEqual(textview.Heading.name, textview.headingAt(cols, cols.size_left - 1, 800).?);
    try testing.expectEqual(textview.Heading.size, textview.headingAt(cols, cols.size_left, 800).?);
    try testing.expectEqual(textview.Heading.date, textview.headingAt(cols, cols.date_x, 800).?);
    try testing.expectEqual(textview.Heading.protection, textview.headingAt(cols, cols.protection_x, 800).?);
    try testing.expectEqual(textview.Heading.protection, textview.headingAt(cols, 1199, 1200).?);
    try testing.expect(textview.headingAt(cols, 1200, 1200) == null);
    try testing.expect(textview.sortsBy(.protection) == null);
    try testing.expectEqual(textview.View.date, textview.sortsBy(.date).?);
}

test "a drawer's cells: one after another along the rows, past what lies where its file says" {
    const area = Rect{ .min_x = 8, .min_y = 8, .max_x = 308, .max_y = 1000 };
    const cell = place.Cell{ .width = 100, .height = 60 };
    var found = place.nextFree(area, cell, &.{}, 0);
    try testing.expectEqual(place.Point{ .x = 8, .y = 8 }, found.at);
    found = place.nextFree(area, cell, &.{}, found.index + 1);
    try testing.expectEqual(place.Point{ .x = 108, .y = 8 }, found.at);
    // The third cell taken by an icon of its own: the fourth, on the next row.
    const own = [_]Rect{.{ .min_x = 220, .min_y = 10, .max_x = 260, .max_y = 50 }};
    found = place.nextFree(area, cell, &own, found.index + 1);
    try testing.expectEqual(place.Point{ .x = 8, .y = 68 }, found.at);
}

test "the wheel in a drawer: an eighth of the view a notch, at least a step, never past either end" {
    // 20 steps show of 100: 2 a notch, down and back.
    try testing.expectEqual(@as(i32, 2), drawer.wheelTop(0, 1, 20, 100));
    try testing.expectEqual(@as(i32, 16), drawer.wheelTop(10, 3, 20, 100));
    try testing.expectEqual(@as(i32, 6), drawer.wheelTop(10, -2, 20, 100));
    try testing.expectEqual(@as(i32, 0), drawer.wheelTop(1, -1, 20, 100));
    // The last top shows the end: 80, and no further.
    try testing.expectEqual(@as(i32, 80), drawer.wheelTop(79, 1, 20, 100));
    try testing.expectEqual(@as(i32, 80), drawer.wheelTop(80, 5, 20, 100));
    // Fewer than 8 steps show: still one a notch.
    try testing.expectEqual(@as(i32, 2), drawer.wheelTop(0, 2, 5, 100));
    // All of it shows: nowhere to go.
    try testing.expectEqual(@as(i32, 0), drawer.wheelTop(0, 3, 20, 12));
}

test ".backdrop: a line per file left out, from the volume's root after a colon" {
    const text = ":Work/Notes\n:Readme\r\n\nnot a line\n:\n:Pictures/Sea Side.png";
    var seen: [4][]const u8 = undefined;
    var count: usize = 0;
    const Gather = struct {
        seen: *[4][]const u8,
        count: *usize,
        fn each(gather: @This(), rest: []const u8) void {
            gather.seen[gather.count.*] = rest;
            gather.count.* += 1;
        }
    };
    leaveout.lines(text, Gather{ .seen = &seen, .count = &count }, Gather.each);
    try testing.expectEqual(@as(usize, 3), count);
    try testing.expectEqualStrings("Work/Notes", seen[0]);
    try testing.expectEqualStrings("Readme", seen[1]);
    try testing.expectEqualStrings("Pictures/Sea Side.png", seen[2]);
    const parts = leaveout.split("Work:Pictures/One").?;
    try testing.expectEqualStrings("Work", parts.volume);
    try testing.expectEqualStrings("Pictures/One", parts.rest);
    try testing.expect(leaveout.split("NoColon") == null);
}

test "tool types: a line each, empty lines left out, as many as fit" {
    var text = "DONOTWAIT\n\nTABS=4\nLAST?".*;
    var into: [4]?[*:0]const u8 = undefined;
    try testing.expectEqual(@as(usize, 3), information.splitLines(&text, &into));
    try testing.expectEqualStrings("DONOTWAIT", std.mem.span(into[0].?));
    try testing.expectEqualStrings("TABS=4", std.mem.span(into[1].?));
    try testing.expectEqualStrings("LAST", std.mem.span(into[2].?));
    try testing.expectEqual(@as(?[*:0]const u8, null), into[3]);

    var more = "A\nB\nC\n?".*;
    var two: [3]?[*:0]const u8 = undefined;
    try testing.expectEqual(@as(usize, 2), information.splitLines(&more, &two));
    try testing.expectEqual(@as(?[*:0]const u8, null), two[2]);

    var none = "\n\n?".*;
    try testing.expectEqual(@as(usize, 0), information.splitLines(&none, &two));
    try testing.expectEqual(@as(?[*:0]const u8, null), two[0]);
}

test "the startup drawer: highest STARTPRI first, equals in the drawer's order; WAIT in seconds" {
    var order: startup.Startup = .{};
    const given = [_]struct { name: []const u8, priority: i32 }{
        .{ .name = "Clock", .priority = 0 },
        .{ .name = "Mail", .priority = 10 },
        .{ .name = "Notes", .priority = 0 },
        .{ .name = "Last", .priority = -5 },
        .{ .name = "First", .priority = 127 },
    };
    for (given) |one| {
        var entry = startup.Entry{ .priority = one.priority };
        @memcpy(entry.name[0..one.name.len], one.name);
        startup.insert(&order, entry);
    }
    const wanted = [_][]const u8{ "First", "Mail", "Clock", "Notes", "Last" };
    try testing.expectEqual(wanted.len, order.count);
    for (wanted, order.entries[0..order.count]) |name, entry| {
        try testing.expectEqualStrings(name, std.mem.sliceTo(&entry.name, 0));
    }
    try testing.expectEqual(@as(?u32, 10), startup.seconds("10"));
    try testing.expectEqual(@as(?u32, 0), startup.seconds("0"));
    try testing.expectEqual(@as(?u32, 3600), startup.seconds("9999"));
    try testing.expectEqual(@as(?u32, null), startup.seconds("5s"));
    try testing.expectEqual(@as(?u32, null), startup.seconds(""));
}

test "a copy's rate in the unit that suits it, rounded down" {
    var text: [24]u8 = undefined;
    const cases = [_]struct { per_second: u64, shown: []const u8 }{
        .{ .per_second = 0, .shown = "0 B/s" },
        .{ .per_second = 1023, .shown = "1023 B/s" },
        .{ .per_second = 1024, .shown = "1.0 KB/s" },
        .{ .per_second = 12 * 1024 + 512, .shown = "12.5 KB/s" },
        .{ .per_second = 1024 * 1024 - 1, .shown = "1023.9 KB/s" },
        .{ .per_second = 45 * 1024 * 1024 + 629_146, .shown = "45.6 MB/s" },
        .{ .per_second = 1024 * 1024 * 1024 - 1, .shown = "1023.9 MB/s" },
        .{ .per_second = 2 * 1024 * 1024 * 1024 + 53_687_092, .shown = "2.05 GB/s" },
        .{ .per_second = 3 * 1024 * 1024 * 1024, .shown = "3.00 GB/s" },
    };
    for (cases) |case| try testing.expectEqualStrings(case.shown, text[0..work.rateText(&text, case.per_second)]);
    // The most there is still fits.
    try testing.expect(work.rateText(&text, std.math.maxInt(u64)) <= text.len);
}

test "a drawer's ribbon: a button for each command, found by its ID; off and checked as the drawer and the picked are" {
    const rb = sdk.gadgets.ribbon;
    const tb = sdk.gadgets.toolbutton;
    // Each command has one button, of the kind it is; nothing else has an
    // ID the ribbon's commands answer to.
    var seen: u32 = 0;
    for (ribbon.table) |row| {
        const line = row.entry;
        if (line.type != rb.RB_LARGE and line.type != rb.RB_MEDIUM and line.type != rb.RB_SMALL) continue;
        const which = ribbon.commandOf(line.id) orelse return error.NoCommand;
        try testing.expect(seen & ribbon.bit(which) == 0);
        seen |= ribbon.bit(which);
        try testing.expectEqual(ribbon.isToggle(which), line.kind == tb.TBKIND_TOGGLE);
        try testing.expect(line.glyph != sdk.images.command.CMD_NONE);
    }
    try testing.expectEqual(@as(u32, (1 << @typeInfo(ribbon.Command).@"enum".fields.len) - 1), seen);
    try testing.expect(ribbon.commandOf(drawer.ID_VERT) == null);
    try testing.expect(ribbon.commandOf(drawer.ID_HORIZ) == null);
    try testing.expect(ribbon.commandOf(ribbon.ID_RIBBON) == null);

    // A disk's root as icons, all files, the grid snapped to, nothing
    // picked: Parent off, the Icons commands off, Icons, All Files and
    // Snap to Grid checked.
    const root = ribbon.stateOf(.icon, true, true, .{ .snap = true }, .{}, .{});
    for ([_]ribbon.Command{ .back, .forward, .parent, .open, .copy, .rename, .information, .delete }) |which| try testing.expect(root.off & ribbon.bit(which) != 0);
    for ([_]ribbon.Command{ .new_drawer, .update, .shell, .clean_up, .snapshot }) |which| try testing.expect(root.off & ribbon.bit(which) == 0);
    try testing.expectEqual(ribbon.bit(.by_icon) | ribbon.bit(.all_files) | ribbon.bit(.snap), root.on);

    // A drawer as a list by date, only icons, a file picked that can be
    // opened and renamed but not deleted, gone back to: Clean Up and Back
    // off, Forward on, Date alone checked.
    const list = ribbon.stateOf(.date, false, false, .{}, .{ .open = true, .rename = true, .information = true }, .{ .forward = true });
    try testing.expect(list.off & ribbon.bit(.parent) == 0);
    try testing.expect(list.off & ribbon.bit(.back) != 0);
    try testing.expect(list.off & ribbon.bit(.forward) == 0);
    try testing.expect(list.off & ribbon.bit(.clean_up) != 0);
    try testing.expect(list.off & ribbon.bit(.open) == 0);
    try testing.expect(list.off & ribbon.bit(.delete) != 0);
    try testing.expectEqual(ribbon.bit(.by_date), list.on);

    // Arranged as the window is sized: its toggle checked, and nothing else
    // changed by it.
    const arranged = ribbon.stateOf(.icon, true, true, .{ .arrange = true }, .{}, .{});
    try testing.expectEqual(root.off, arranged.off);
    try testing.expectEqual(ribbon.bit(.by_icon) | ribbon.bit(.all_files) | ribbon.bit(.arrange), arranged.on);
}

/// The item `number` of the menu `menu` in the desktop's table.
fn menuItem(menu: u32, number: u32) ?sdk.intuition.menus.NewMenu {
    const mn = sdk.intuition.menus;
    var menu_at: i32 = -1;
    var item_at: i32 = -1;
    for (menus.table) |entry| {
        const line = entry.menu;
        switch (line.type) {
            mn.NM_TITLE => {
                menu_at += 1;
                item_at = -1;
            },
            mn.NM_ITEM => {
                item_at += 1;
                if (menu_at == menu and item_at == number) return line;
            },
            else => {},
        }
    }
    return null;
}

test "the Window menu: each item where its number says, Ribbon and Arrange on Resize marks that turn over" {
    const mn = sdk.intuition.menus;
    const named = [_]struct { number: u32, label: []const u8 }{
        .{ .number = menus.ITEM_NEW_DRAWER, .label = "New Drawer" },
        .{ .number = menus.ITEM_OPEN_PARENT, .label = "Open Parent" },
        .{ .number = menus.ITEM_BACK, .label = "Back" },
        .{ .number = menus.ITEM_FORWARD, .label = "Forward" },
        .{ .number = menus.ITEM_CLOSE, .label = "Close" },
        .{ .number = menus.ITEM_UPDATE, .label = "Update" },
        .{ .number = menus.ITEM_SHELL, .label = "Shell" },
        .{ .number = menus.ITEM_SELECT_CONTENTS, .label = "Select Contents" },
        .{ .number = menus.ITEM_CLEAN_UP, .label = "Clean Up" },
        .{ .number = menus.ITEM_CLEAN_UP_BY, .label = "Clean Up By" },
        .{ .number = menus.ITEM_SNAP_TO_GRID, .label = "Snap to Grid" },
        .{ .number = menus.ITEM_ARRANGE, .label = "Arrange on Resize" },
        .{ .number = menus.ITEM_SNAPSHOT_WINDOW, .label = "Snapshot" },
        .{ .number = menus.ITEM_SHOW, .label = "Show" },
        .{ .number = menus.ITEM_VIEW_BY, .label = "View By" },
        .{ .number = menus.ITEM_RIBBON, .label = "Ribbon" },
    };
    for (named) |each| {
        const found = menuItem(menus.MENU_WINDOW, each.number) orelse return error.NoItem;
        try testing.expectEqualStrings(each.label, std.mem.span(found.label.?));
    }
    try testing.expectEqual(@as(u32, mn.CHECKIT | mn.MENUTOGGLE), menuItem(menus.MENU_WINDOW, menus.ITEM_RIBBON).?.flags);
    // Arrange on Resize a mark too, set as the prefs' own is.
    try testing.expectEqual(@as(u32, mn.CHECKIT | mn.MENUTOGGLE | mn.CHECKED), menuItem(menus.MENU_WINDOW, menus.ITEM_ARRANGE).?.flags);
    try testing.expect((anvil_prefs.Settings{}).arrange);
}

test "a window's history: back and on again, a step elsewhere forgetting what was ahead, the oldest let go" {
    try kexec.setUp();
    defer kexec.deinit();
    const sys = kexec.SysBase.iface();
    var kept: history.History = .{};
    kept.init();
    var into: [64]u8 = undefined;
    try testing.expect(!kept.canGoBack());
    try testing.expect(kept.stepBack(sys, "Work:", &into) == null);

    // Work: -> Work:a -> Work:a/b, then back twice and forward once.
    kept.left(sys, "Work:");
    kept.left(sys, "Work:a");
    try testing.expectEqualStrings("Work:a", kept.stepBack(sys, "Work:a/b", &into).?);
    try testing.expect(kept.canGoForward());
    try testing.expectEqualStrings("Work:", kept.stepBack(sys, "Work:a", &into).?);
    try testing.expect(!kept.canGoBack());
    try testing.expectEqualStrings("Work:a", kept.stepForward(sys, "Work:", &into).?);
    try testing.expect(kept.canGoBack());
    try testing.expect(kept.canGoForward());

    // From Work:a elsewhere: Work:a/b ahead is forgotten, Work:a kept.
    kept.left(sys, "Work:a");
    try testing.expect(!kept.canGoForward());
    try testing.expectEqualStrings("Work:a", kept.stepBack(sys, "Work:c", &into).?);
    try testing.expectEqualStrings("Work:", kept.stepBack(sys, "Work:a", &into).?);
    try testing.expect(kept.stepBack(sys, "Work:", &into) == null);
    kept.free(sys);

    // Past the most kept, the oldest go: the last `kept_most` are left.
    var name: [16]u8 = undefined;
    for (0..history.kept_most + 5) |n| {
        name[0] = 'D';
        name[1] = ':';
        name[2] = @intCast('a' + n / 26);
        name[3] = @intCast('a' + n % 26);
        kept.left(sys, name[0..4]);
    }
    var steps: usize = 0;
    var last: []const u8 = "";
    while (kept.stepBack(sys, "D:zz", &into)) |there| : (steps += 1) last = there;
    try testing.expectEqual(@as(usize, history.kept_most), steps);
    try testing.expectEqualStrings("D:af", last);
    kept.free(sys);
    try kexec.expectNoLeaks();
}
