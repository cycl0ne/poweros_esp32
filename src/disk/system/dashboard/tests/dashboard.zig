// SPDX-License-Identifier: MIT
//! Host tests of Dashboard's arithmetic: amounts, rates, link speeds and
//! clock speeds as text, shares of a whole, the time up split, the rings
//! that keep the last looks, a chart's round top, temperatures in
//! either unit, and the drives' order.

const std = @import("std");
const figures = @import("../figures.zig");
const drives = @import("../drives.zig");
const testing = std.testing;
const Line = figures.Line;

fn amountOf(bytes: u64) Line {
    var line = Line{};
    figures.amount(&line, bytes, ".");
    return line;
}

fn rateOf(per_second: u64) Line {
    var line = Line{};
    figures.rate(&line, per_second, ",");
    return line;
}

test "amounts: three digits that count, in steps of 1024" {
    try testing.expectEqualStrings("0 B", amountOf(0).slice());
    try testing.expectEqualStrings("1023 B", amountOf(1023).slice());
    try testing.expectEqualStrings("1.00 KB", amountOf(1024).slice());
    try testing.expectEqualStrings("512 MB", amountOf(512 * 1024 * 1024).slice());
    try testing.expectEqualStrings("31.3 GB", amountOf(33_607_000_000).slice());
    try testing.expectEqualStrings("1.79 TB", amountOf(1_968_000_000_000).slice());
    // 9.996 GB rounds up into the next digit: 10.0, not 10.00.
    try testing.expectEqualStrings("10.0 GB", amountOf(10_733_000_000).slice());
    // 999.7 MB rounds up to the next unit's figure at the same unit.
    try testing.expectEqualStrings("1000 MB", amountOf(1_048_262_000).slice());
}

test "rates: steps of 1000 and the locale's decimal point" {
    try testing.expectEqualStrings("950 B/s", rateOf(950).slice());
    try testing.expectEqualStrings("1,50 kB/s", rateOf(1500).slice());
    try testing.expectEqualStrings("289 kB/s", rateOf(289_400).slice());
    try testing.expectEqualStrings("4,21 MB/s", rateOf(4_210_000).slice());
    try testing.expectEqualStrings("118 MB/s", rateOf(117_900_000).slice());
}

test "link speeds and clock speeds" {
    var line = Line{};
    figures.linkSpeed(&line, 2_500_000_000, ".");
    try testing.expectEqualStrings("2.5 Gbit/s", line.slice());
    line.clear();
    figures.linkSpeed(&line, 1_000_000_000, ".");
    try testing.expectEqualStrings("1 Gbit/s", line.slice());
    line.clear();
    figures.linkSpeed(&line, 100_000_000, ".");
    try testing.expectEqualStrings("100 Mbit/s", line.slice());
    line.clear();
    figures.clock(&line, 3812, ".");
    try testing.expectEqualStrings("3.81 GHz", line.slice());
    line.clear();
    figures.clock(&line, 800, ".");
    try testing.expectEqualStrings("800 MHz", line.slice());
}

test "shares: tenths of a percent, never past the whole" {
    try testing.expectEqual(@as(u32, 0), figures.share(5, 0));
    try testing.expectEqual(@as(u32, 250), figures.share(1, 4));
    try testing.expectEqual(@as(u32, 1000), figures.share(7, 7));
    try testing.expectEqual(@as(u32, 1000), figures.share(9, 7));
    // Counts of cycles past 2^54 do not overflow.
    try testing.expectEqual(@as(u32, 500), figures.share(1 << 62, 1 << 63));
}

test "the time up split into days, hours, minutes and seconds" {
    const up = figures.upOf((3 * 86_400 + 4 * 3600 + 7 * 60 + 9) * 1_000_000 + 999_999);
    try testing.expectEqual(@as(u64, 3), up.days);
    try testing.expectEqual(@as(u64, 4), up.hours);
    try testing.expectEqual(@as(u64, 7), up.minutes);
    try testing.expectEqual(@as(u64, 9), up.seconds);
}

test "a ring keeps the last looks, the oldest first" {
    var ring: figures.Ring(u16) = .{};
    try testing.expectEqual(@as(u16, 0), ring.latest());
    try testing.expectEqual(@as(u16, 0), ring.most());
    ring.push(5);
    ring.push(9);
    try testing.expectEqual(@as(u32, 2), ring.count);
    try testing.expectEqual(@as(u16, 5), ring.at(0));
    try testing.expectEqual(@as(u16, 9), ring.latest());
    // Past its room the oldest go first.
    var value: u16 = 0;
    while (value < figures.max_history + 10) : (value += 1) ring.push(value);
    try testing.expectEqual(@as(u32, figures.max_history), ring.count);
    try testing.expectEqual(@as(u16, 10), ring.at(0));
    try testing.expectEqual(@as(u16, figures.max_history + 9), ring.latest());
    try testing.expectEqual(@as(u16, figures.max_history + 9), ring.most());
}

test "a chart's top: 1, 2 or 5 times a power of ten, at least the floor" {
    try testing.expectEqual(@as(u64, 1000), figures.roundTop(0, 1000));
    try testing.expectEqual(@as(u64, 1000), figures.roundTop(1000, 1000));
    try testing.expectEqual(@as(u64, 2000), figures.roundTop(1001, 1000));
    try testing.expectEqual(@as(u64, 5000), figures.roundTop(4200, 1000));
    try testing.expectEqual(@as(u64, 10_000), figures.roundTop(5001, 1000));
    try testing.expectEqual(@as(u64, 200_000_000), figures.roundTop(117_900_000, 1000));
}

test "temperatures, whole and rounded, in either unit" {
    try testing.expectEqual(@as(i64, 38), figures.degrees(38_400, false));
    try testing.expectEqual(@as(i64, 39), figures.degrees(38_500, false));
    try testing.expectEqual(@as(i64, 101), figures.degrees(38_400, true));
    try testing.expectEqual(@as(i64, -5), figures.degrees(-5_400, false));
    try testing.expectEqual(@as(i64, 32), figures.degrees(0, true));
}

test "a line is cut where it is full, its NUL always there" {
    var line = Line{};
    var count: usize = 0;
    while (count < 200) : (count += 1) line.add("x");
    try testing.expectEqual(@as(usize, 160), line.length);
    try testing.expectEqual(@as(u8, 0), line.text()[160]);
    line.clear();
    line.hundredths(1249, 1, ".");
    try testing.expectEqualStrings("12.5", line.slice());
    line.clear();
    line.hundredths(1249, 0, ".");
    try testing.expectEqualStrings("12", line.slice());
    line.clear();
    line.hundredths(1205, 2, ",");
    try testing.expectEqualStrings("12,05", line.slice());
}

fn driveNamed(name: []const u8, share: bool) drives.Drive {
    var drive = drives.Drive{ .share = share };
    @memcpy(drive.name[0..name.len], name);
    return drive;
}

test "drives: in the order they came, the machine's own before the shares" {
    // As the dos list holds them: the newest first.
    var list = [_]drives.Drive{
        driveNamed("Films", true),
        driveNamed("Work", false),
        driveNamed("Media", true),
        driveNamed("System", false),
        driveNamed("Update", true),
        driveNamed("RAM Disk", false),
    };
    drives.order(&list);
    const expected = [_][]const u8{ "RAM Disk", "System", "Work", "Update", "Media", "Films" };
    for (list, expected) |drive, name| try testing.expectEqualStrings(name, std.mem.sliceTo(&drive.name, 0));
    // Nothing to move, and one to turn round.
    drives.order(list[0..0]);
    drives.order(list[0..1]);
    try testing.expectEqualStrings("RAM Disk", std.mem.sliceTo(&list[0].name, 0));
    drives.order(list[0..2]);
    try testing.expectEqualStrings("System", std.mem.sliceTo(&list[0].name, 0));
    try testing.expectEqualStrings("RAM Disk", std.mem.sliceTo(&list[1].name, 0));
}
