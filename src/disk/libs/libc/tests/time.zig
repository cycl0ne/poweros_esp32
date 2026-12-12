// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `time/` calls, through the jump table.
//!
//! The calendar and the zones are held to what another C library says of
//! the same moments (`time_vectors.zig`); what the library decides for
//! itself - the hour the clocks skip, a year of two digits, a zone
//! without a name, a year no `tm` holds - to what its contracts say.
//!
//! The host has no timer.device and no clock that moves: the time of
//! day is looked at for its shape alone here, and the C test `ctime`
//! looks at it on a machine.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;
const LibCBase = @import("rig.zig").LibCBase;
const vectors = @import("time_vectors.zig");

const testing = std.testing;

const cet = "CET-1CEST,M3.5.0,M10.5.0/3";
const est = "EST5EDT,M3.2.0,M11.1.0";
const aus = "AEST-10AEDT,M10.1.0,M4.1.0/3";

/// The variable TZ of the test's process set, or taken away with null,
/// and the opener's zone read again.
fn setZone(rig: *Rig, rule: ?[]const u8) !void {
    if (rule) |text| {
        try testing.expect(rig.dl.SetVar("TZ", text.ptr, @intCast(text.len), dos.LV_VAR | dos.GVF_LOCAL_ONLY));
    } else {
        _ = rig.dl.DeleteVar("TZ", dos.LV_VAR | dos.GVF_LOCAL_ONLY);
    }
    rig.lb.tzset();
}

/// The test's end: the variable goes with it, as everything does.
fn done(rig: *Rig) !void {
    _ = rig.dl.DeleteVar("TZ", dos.LV_VAR | dos.GVF_LOCAL_ONLY);
    try rig.deinit();
}

fn errno(lb: *LibCBase) c_int {
    return lb.libc_errno().*;
}

fn fieldsOf(tm: *const libc.tm) [9]c_int {
    return .{ tm.tm_sec, tm.tm_min, tm.tm_hour, tm.tm_mday, tm.tm_mon, tm.tm_year, tm.tm_wday, tm.tm_yday, tm.tm_isdst };
}

/// A `tm` of a date and a time of day, the rest 0.
fn at(year: c_int, month: c_int, day: c_int, hour: c_int, minute: c_int, second: c_int, is_summer: c_int) libc.tm {
    return .{ .tm_year = year - 1900, .tm_mon = month - 1, .tm_mday = day, .tm_hour = hour, .tm_min = minute, .tm_sec = second, .tm_isdst = is_summer };
}

fn format(lb: *LibCBase, buffer: []u8, text: [*:0]const u8, tm: *const libc.tm) []const u8 {
    const length = lb.strftime(buffer.ptr, buffer.len, text, tm);
    return buffer[0..length];
}

test "libc: localtime_r and strftime say of every moment what another C library says" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var zone: []const u8 = "";
    for (vectors.moments) |moment| {
        if (!std.mem.eql(u8, zone, moment.zone)) {
            zone = moment.zone;
            try setZone(&rig, zone);
        }
        var tm: libc.tm = .{};
        const when: libc.time_t = moment.at;
        try testing.expect(lb.localtime_r(&when, &tm) == &tm);
        testing.expectEqualSlices(c_int, &moment.fields, &fieldsOf(&tm)) catch |err| {
            std.debug.print("{s} at {d}\n", .{ moment.zone, moment.at });
            return err;
        };
        try testing.expectEqual(moment.offset, tm.tm_gmtoff);
        for (vectors.formats, moment.texts) |conversion, wanted| {
            var buffer: [64]u8 = undefined;
            testing.expectEqualStrings(wanted, format(lb, &buffer, conversion, &tm)) catch |err| {
                std.debug.print("{s} of {d} in {s}\n", .{ conversion, moment.at, moment.zone });
                return err;
            };
        }
        // And back: the moment a `tm` of localtime's names is the one it
        // was made from, in the hour the clocks show twice as well.
        var back = tm;
        try testing.expectEqual(when, lb.mktime(&back));
        try testing.expectEqualSlices(c_int, &fieldsOf(&tm), &fieldsOf(&back));
        // In UTC the same moment is gmtime's, and timegm's way back.
        var utc: libc.tm = .{};
        try testing.expect(lb.gmtime_r(&when, &utc) == &utc);
        try testing.expectEqual(@as(c_int, 0), utc.tm_isdst);
        try testing.expectEqual(@as(c_long, 0), utc.tm_gmtoff);
        try testing.expectEqualStrings("UTC", std.mem.span(utc.tm_zone.?));
        try testing.expectEqual(when, lb.timegm(&utc));
        if (std.mem.eql(u8, zone, "UTC0")) try testing.expectEqualSlices(c_int, &moment.fields, &fieldsOf(&utc));
    }
    try done(&rig);
}

test "libc: gmtime_r at the calendar's edges, and timegm back" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Case = struct { at: i64, fields: [9]c_int };
    const cases = [_]Case{
        .{ .at = 0, .fields = .{ 0, 0, 0, 1, 0, 70, 4, 0, 0 } },
        .{ .at = -1, .fields = .{ 59, 59, 23, 31, 11, 69, 3, 364, 0 } },
        .{ .at = 86399, .fields = .{ 59, 59, 23, 1, 0, 70, 4, 0, 0 } },
        // 29 February: in 2000, and not in 1900 or 2100.
        .{ .at = 951782400, .fields = .{ 0, 0, 0, 29, 1, 100, 2, 59, 0 } },
        .{ .at = -2203891200, .fields = .{ 0, 0, 0, 1, 2, 0, 4, 59, 0 } },
        .{ .at = 4107542400, .fields = .{ 0, 0, 0, 1, 2, 200, 1, 59, 0 } },
        // The year 1, the year 0 and one before it.
        .{ .at = -62135596800, .fields = .{ 0, 0, 0, 1, 0, -1899, 1, 0, 0 } },
        .{ .at = -62167219200, .fields = .{ 0, 0, 0, 1, 0, -1900, 6, 0, 0 } },
        .{ .at = -62167219201, .fields = .{ 59, 59, 23, 31, 11, -1901, 5, 364, 0 } },
        .{ .at = 253402300799, .fields = .{ 59, 59, 23, 31, 11, 8099, 5, 364, 0 } },
        .{ .at = 253402300800, .fields = .{ 0, 0, 0, 1, 0, 8100, 6, 0, 0 } },
    };
    for (cases) |case| {
        var tm: libc.tm = .{};
        const when: libc.time_t = case.at;
        try testing.expect(lb.gmtime_r(&when, &tm) == &tm);
        testing.expectEqualSlices(c_int, &case.fields, &fieldsOf(&tm)) catch |err| {
            std.debug.print("gmtime_r of {d}\n", .{case.at});
            return err;
        };
        try testing.expectEqual(when, lb.timegm(&tm));
    }
    // gmtime answers the opener's one tm, which localtime shares.
    var when: libc.time_t = 86400;
    const shared = lb.gmtime(&when).?;
    try testing.expectEqual(@as(c_int, 2), shared.tm_mday);
    when = 0;
    try testing.expect(lb.localtime(&when).? == shared);
    try testing.expectEqual(@as(c_int, 1), shared.tm_mday);

    // The last year a tm holds - 1900 years past what an int counts -,
    // and the first it does not.
    const last_year: c_int = std.math.maxInt(c_int);
    var last = libc.tm{ .tm_year = last_year, .tm_mon = 11, .tm_mday = 31, .tm_hour = 23, .tm_min = 59, .tm_sec = 59 };
    lb.libc_errno().* = 0;
    const end = lb.timegm(&last);
    try testing.expect(end > 0);
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    var tm: libc.tm = .{ .tm_mday = 77 };
    try testing.expect(lb.gmtime_r(&end, &tm) != null);
    try testing.expectEqual(last_year, tm.tm_year);
    try testing.expectEqual(@as(c_int, 31), tm.tm_mday);
    try testing.expectEqual(@as(c_int, 11), tm.tm_mon);
    try testing.expectEqual(@as(c_int, 364), tm.tm_yday);
    // 2147485547 is 400 years times a whole number, and 347: the days
    // of the week fall as in 2347, whose last day is a Wednesday.
    try testing.expectEqual(@as(c_int, 3), tm.tm_wday);
    try testing.expectEqual(@as(libc.time_t, 67768036191676799), end);
    // The year an int still counts, and the one after it, a day apart.
    var plain = libc.tm{ .tm_year = std.math.maxInt(c_int) - 1900, .tm_mon = 11, .tm_mday = 31 };
    const plain_end = lb.timegm(&plain);
    var next = libc.tm{ .tm_year = std.math.maxInt(c_int) - 1899, .tm_mon = 0, .tm_mday = 1 };
    try testing.expectEqual(plain_end + 86400, lb.timegm(&next));
    try testing.expectEqual(@as(c_int, 0), next.tm_yday);
    try testing.expectEqual(@mod(plain.tm_wday + 1, 7), next.tm_wday);
    const beyond = end + 1;
    tm = .{ .tm_mday = 77 };
    try testing.expect(lb.gmtime_r(&beyond, &tm) == null);
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    try testing.expectEqual(@as(c_int, 77), tm.tm_mday);
    lb.libc_errno().* = 0;
    try testing.expect(lb.gmtime(&beyond) == null);
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    lb.libc_errno().* = 0;
    try testing.expect(lb.localtime(&beyond) == null);
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    for ([_]libc.time_t{ std.math.maxInt(i64), std.math.minInt(i64) }) |far| {
        lb.libc_errno().* = 0;
        try testing.expect(lb.gmtime_r(&far, &tm) == null);
        try testing.expectEqual(libc.EOVERFLOW, errno(lb));
        try testing.expect(lb.localtime_r(&far, &tm) == null);
        var text: [26]u8 = undefined;
        try testing.expect(lb.ctime_r(&far, &text) == null);
        try testing.expect(lb.ctime(&far) == null);
    }
    // A year beyond it, asked of timegm and mktime: -1, and the tm as it
    // was.
    var past = libc.tm{ .tm_year = std.math.maxInt(c_int), .tm_mon = 12, .tm_mday = 1 };
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(libc.time_t, -1), lb.timegm(&past));
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    try testing.expectEqual(@as(c_int, std.math.maxInt(c_int)), past.tm_year);
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(libc.time_t, -1), lb.mktime(&past));
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    past = .{ .tm_year = std.math.minInt(c_int), .tm_mon = std.math.minInt(c_int), .tm_mday = std.math.minInt(c_int), .tm_hour = std.math.minInt(c_int), .tm_min = std.math.minInt(c_int), .tm_sec = std.math.minInt(c_int) };
    try testing.expectEqual(@as(libc.time_t, -1), lb.timegm(&past));
    try testing.expectEqual(@as(libc.time_t, -1), lb.mktime(&past));

    // Any moment a tm holds goes there and back.
    var prng = std.Random.DefaultPrng.init(3);
    const random = prng.random();
    var round: usize = 0;
    while (round < 3000) : (round += 1) {
        const shift: u6 = random.intRangeAtMost(u6, 8, 60);
        const moment: libc.time_t = random.int(i64) >> shift;
        if (moment > end or moment < -end) continue;
        try testing.expect(lb.gmtime_r(&moment, &tm) != null);
        try testing.expect(tm.tm_mon >= 0 and tm.tm_mon <= 11 and tm.tm_mday >= 1 and tm.tm_mday <= 31);
        try testing.expect(tm.tm_wday >= 0 and tm.tm_wday <= 6 and tm.tm_yday >= 0 and tm.tm_yday <= 365);
        var back = tm;
        back.tm_wday = 9;
        back.tm_yday = 999;
        try testing.expectEqual(moment, lb.timegm(&back));
        try testing.expectEqualSlices(c_int, &fieldsOf(&tm), &fieldsOf(&back));
    }
    try done(&rig);
}

test "libc: mktime and timegm carry a field outside its range into the next" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // 32 January, 25:61:61: the 2nd of February, 02:02:01.
    var tm = at(2023, 1, 32, 25, 61, 61, 0);
    try testing.expectEqual(@as(libc.time_t, 1675303321), lb.timegm(&tm));
    try testing.expectEqualSlices(c_int, &.{ 1, 2, 2, 2, 1, 123, 4, 32, 0 }, &fieldsOf(&tm));
    // Month 14 is the next year's February, its day 0 the last of
    // January, and an hour, a minute and a second before that.
    tm = at(2023, 14, 0, -1, -1, -1, 0);
    try testing.expectEqual(@as(libc.time_t, 1706655539), lb.timegm(&tm));
    try testing.expectEqualSlices(c_int, &.{ 59, 58, 22, 30, 0, 124, 2, 29, 0 }, &fieldsOf(&tm));
    // Month -1 is the December before.
    tm = at(2023, 0, 25, 0, 0, 0, 0);
    _ = lb.timegm(&tm);
    try testing.expectEqualSlices(c_int, &.{ 0, 0, 0, 25, 11, 122, 0, 358, 0 }, &fieldsOf(&tm));
    // How a program adds to a date: 100 days after 1 January 2024.
    tm = at(2024, 1, 1 + 100, 0, 0, 0, 0);
    _ = lb.timegm(&tm);
    try testing.expectEqual(@as(c_int, 3), tm.tm_mon);
    try testing.expectEqual(@as(c_int, 10), tm.tm_mday);
    // A billion seconds after 1970.
    tm = at(1970, 1, 1, 0, 0, 1_000_000_000, 0);
    try testing.expectEqual(@as(libc.time_t, 1_000_000_000), lb.timegm(&tm));
    try testing.expectEqual(@as(c_int, 101), tm.tm_year);

    // The same in a zone, as another C library answers it.
    try setZone(&rig, cet);
    tm = at(2023, 1, 32, 25, 61, 61, -1);
    try testing.expectEqual(@as(libc.time_t, 1675299721), lb.mktime(&tm));
    try testing.expectEqualSlices(c_int, &.{ 1, 2, 2, 2, 1, 123, 4, 32, 0 }, &fieldsOf(&tm));
    try testing.expectEqual(@as(c_long, 3600), tm.tm_gmtoff);
    try testing.expectEqualStrings("CET", std.mem.span(tm.tm_zone.?));
    tm = at(2023, 14, 0, -1, -1, -1, -1);
    try testing.expectEqual(@as(libc.time_t, 1706651939), lb.mktime(&tm));
    try testing.expectEqualSlices(c_int, &.{ 59, 58, 22, 30, 0, 124, 2, 29, 0 }, &fieldsOf(&tm));
    try done(&rig);
}

test "libc: mktime in the hours the clocks skip and show twice, and with summer time said or not" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const Case = struct { zone: []const u8, tm: libc.tm, at: i64, hour: c_int, is_summer: c_int };
    const cases = [_]Case{
        // Not said: the zone decides.
        .{ .zone = cet, .tm = at(2023, 1, 15, 12, 0, 0, -1), .at = 1673780400, .hour = 12, .is_summer = 0 },
        .{ .zone = cet, .tm = at(2023, 7, 15, 12, 0, 0, -1), .at = 1689415200, .hour = 12, .is_summer = 1 },
        // 02:30 on the night summer time starts is no time: counted on
        // in standard time it is 03:30.
        .{ .zone = cet, .tm = at(2023, 3, 26, 2, 30, 0, -1), .at = 1679794200, .hour = 3, .is_summer = 1 },
        // 02:30 on the night it ends is two times: the second, unless
        // summer time is said.
        .{ .zone = cet, .tm = at(2023, 10, 29, 2, 30, 0, -1), .at = 1698543000, .hour = 2, .is_summer = 0 },
        .{ .zone = cet, .tm = at(2023, 10, 29, 2, 30, 0, 0), .at = 1698543000, .hour = 2, .is_summer = 0 },
        .{ .zone = cet, .tm = at(2023, 10, 29, 2, 30, 0, 1), .at = 1698539400, .hour = 2, .is_summer = 1 },
        // Said, against the date: read as said, and told as it is.
        .{ .zone = cet, .tm = at(2023, 1, 15, 12, 0, 0, 1), .at = 1673776800, .hour = 11, .is_summer = 0 },
        .{ .zone = cet, .tm = at(2023, 7, 15, 12, 0, 0, 0), .at = 1689418800, .hour = 13, .is_summer = 1 },
        .{ .zone = est, .tm = at(2023, 3, 12, 2, 30, 0, -1), .at = 1678606200, .hour = 3, .is_summer = 1 },
        .{ .zone = est, .tm = at(2023, 11, 5, 1, 30, 0, -1), .at = 1699165800, .hour = 1, .is_summer = 0 },
        // South of the equator January is in summer time.
        .{ .zone = aus, .tm = at(2023, 1, 15, 12, 0, 0, -1), .at = 1673744400, .hour = 12, .is_summer = 1 },
        .{ .zone = aus, .tm = at(2023, 7, 15, 12, 0, 0, -1), .at = 1689386400, .hour = 12, .is_summer = 0 },
        // A zone without summer time takes no notice of what is said.
        .{ .zone = "JST-9", .tm = at(2023, 7, 15, 12, 0, 0, 1), .at = 1689390000, .hour = 12, .is_summer = 0 },
        .{ .zone = "JST-9", .tm = at(2023, 7, 15, 12, 0, 0, -1), .at = 1689390000, .hour = 12, .is_summer = 0 },
    };
    for (cases) |case| {
        try setZone(&rig, case.zone);
        var tm = case.tm;
        testing.expectEqual(@as(libc.time_t, case.at), lb.mktime(&tm)) catch |err| {
            std.debug.print("mktime in {s}, {d}.{d}. {d}:{d}, tm_isdst {d}\n", .{ case.zone, case.tm.tm_mday, case.tm.tm_mon + 1, case.tm.tm_hour, case.tm.tm_min, case.tm.tm_isdst });
            return err;
        };
        try testing.expectEqual(case.hour, tm.tm_hour);
        try testing.expectEqual(case.is_summer, tm.tm_isdst);
    }
    try done(&rig);
}

test "libc: tzset reads TZ, then ENV:Sys/timezone, then the system clock's zone, and tells tzname, timezone and daylight" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // Nothing set anywhere: the host's clock keeps UTC. The three are
    // there without a tzset.
    const zone = lb.libc_timezone();
    try testing.expectEqualStrings("UTC", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("UTC", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, 0), zone.timezone);
    try testing.expectEqual(@as(c_int, 0), zone.daylight);
    try testing.expect(lb.libc_timezone() == zone);

    try setZone(&rig, cet);
    try testing.expect(lb.libc_timezone() == zone);
    try testing.expectEqualStrings("CET", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("CEST", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, -3600), zone.timezone);
    try testing.expectEqual(@as(c_int, 1), zone.daylight);

    try setZone(&rig, est);
    try testing.expectEqualStrings("EST", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("EDT", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, 18000), zone.timezone);
    try testing.expectEqual(@as(c_int, 1), zone.daylight);

    // No summer time: the one name twice.
    try setZone(&rig, "JST-9");
    try testing.expectEqualStrings("JST", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("JST", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, -32400), zone.timezone);
    try testing.expectEqual(@as(c_int, 0), zone.daylight);

    // A name between < and >, a colon in front, and a name cut to 11
    // characters.
    try setZone(&rig, ":<+0530>-5:30");
    try testing.expectEqualStrings("+0530", std.mem.span(zone.tzname[0].?));
    try testing.expectEqual(@as(c_long, -19800), zone.timezone);
    try setZone(&rig, "<-03>3<-02>,M10.3.0/0,M2.3.0/0");
    try testing.expectEqualStrings("-03", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("-02", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, 10800), zone.timezone);
    try setZone(&rig, "Abcdefghijklmnopqrstuvwxyz-2");
    try testing.expectEqualStrings("Abcdefghijk", std.mem.span(zone.tzname[0].?));
    try testing.expectEqual(@as(c_long, -7200), zone.timezone);

    // What is no rule is as good as nothing.
    for ([_][]const u8{ "Europe/Berlin", "X", "CET", "CET-1CEST,M3", "  " }) |text| {
        try setZone(&rig, text);
        try testing.expectEqualStrings("UTC", std.mem.span(zone.tzname[0].?));
        try testing.expectEqual(@as(c_long, 0), zone.timezone);
        try testing.expectEqual(@as(c_int, 0), zone.daylight);
    }

    // The system's rule: the first line of ENV:Sys/timezone that is no
    // comment. TZ comes before it when it holds a rule.
    try testing.expect(rig.dl.AssignLate("ENV", "WORK:ENV"));
    const lock = rig.dl.CreateDir("WORK:ENV");
    try testing.expect(lock != null);
    _ = rig.dl.UnLock(lock);
    const sys_lock = rig.dl.CreateDir("WORK:ENV/Sys");
    try testing.expect(sys_lock != null);
    _ = rig.dl.UnLock(sys_lock);
    const file = rig.dl.Open(dos.timezone.zone_file, dos.MODE_NEWFILE).?;
    const text = dos.timezone.header ++ "\n   \n# one more comment, as long as a line may be: " ++ "x" ** 400 ++ "\n" ++ "  NZST-12NZDT,M9.5.0,M4.1.0/3  \nCET-1\n";
    try testing.expectEqual(@as(isize, text.len), rig.dl.Write(file, text.ptr, text.len));
    try testing.expect(rig.dl.Close(file));
    try setZone(&rig, null);
    try testing.expectEqualStrings("NZST", std.mem.span(zone.tzname[0].?));
    try testing.expectEqualStrings("NZDT", std.mem.span(zone.tzname[1].?));
    try testing.expectEqual(@as(c_long, -43200), zone.timezone);
    try testing.expectEqual(@as(c_int, 1), zone.daylight);
    try setZone(&rig, "Europe/Berlin");
    try testing.expectEqualStrings("NZST", std.mem.span(zone.tzname[0].?));
    try setZone(&rig, cet);
    try testing.expectEqualStrings("CET", std.mem.span(zone.tzname[0].?));

    // A zone is an opener's own, and is read when tzset says so: another
    // opener reads the variable as it is now, and this one keeps what it
    // read.
    const other = try rig.open();
    try testing.expect(rig.dl.SetVar("TZ", est.ptr, est.len, dos.LV_VAR | dos.GVF_LOCAL_ONLY));
    try testing.expectEqualStrings("EST", std.mem.span(other.libc_timezone().tzname[0].?));
    try testing.expectEqualStrings("CET", std.mem.span(zone.tzname[0].?));
    const noon: libc.time_t = 1700000000;
    var here: libc.tm = .{};
    var there: libc.tm = .{};
    _ = lb.localtime_r(&noon, &here);
    _ = other.localtime_r(&noon, &there);
    try testing.expectEqual(@as(c_int, 23), here.tm_hour);
    try testing.expectEqual(@as(c_int, 17), there.tm_hour);
    try testing.expect(other.localtime(&noon).? != lb.localtime(&noon).?);
    @import("host_rom").exec.SysBase.iface().CloseLibrary(other.lib());
    try testing.expect(rig.dl.AssignLock("ENV", null));
    try done(&rig);
}

test "libc: strftime where the library goes its own way, and at the buffer's end" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [128]u8 = undefined;
    var tm = at(2023, 11, 14, 22, 13, 20, 0);
    tm.tm_wday = 2;
    tm.tm_yday = 317;

    // Text between the conversions, a lone % at the end, and what is no
    // conversion as it stands.
    try testing.expectEqualStrings("at 22:13 on 14 November 2023.", format(lb, &buffer, "at %H:%M on %d %B %Y.", &tm));
    try testing.expectEqualStrings("", format(lb, &buffer, "", &tm));
    try testing.expectEqualStrings("100%", format(lb, &buffer, "100%", &tm));
    try testing.expectEqualStrings("%q %! %", format(lb, &buffer, "%q %! %", &tm));
    try testing.expectEqualStrings("a\tb\nc%d", format(lb, &buffer, "a%tb%nc%%d", &tm));
    // E and O change nothing; before what is no conversion they stay.
    try testing.expectEqualStrings("Tue Nov 14 22:13:20 2023|2023|23|14|11/14/23", format(lb, &buffer, "%Ec|%EY|%Oy|%Od|%Ex", &tm));
    try testing.expectEqualStrings("%Eq %O", format(lb, &buffer, "%Eq %O", &tm));

    // The buffer: the text and its NUL fit, or 0.
    const wanted = "2023-11-14 22:13:20";
    for (0..wanted.len + 3) |size| {
        @memset(&buffer, 0xAA);
        const length = lb.strftime(&buffer, size, "%F %T", &tm);
        if (size > wanted.len) {
            try testing.expectEqual(wanted.len, length);
            try testing.expectEqualStrings(wanted, buffer[0..length]);
            try testing.expectEqual(@as(u8, 0), buffer[length]);
        } else {
            try testing.expectEqual(@as(usize, 0), length);
        }
        // Nothing is written past the size given.
        for (buffer[size..]) |byte| try testing.expectEqual(@as(u8, 0xAA), byte);
    }

    // A year of fewer than four digits is filled with zeros, one of
    // more is written whole, one below 0 has its sign.
    tm.tm_year = 99 - 1900;
    try testing.expectEqualStrings("0099 00 99 0099-11-14", format(lb, &buffer, "%Y %C %y %F", &tm));
    tm.tm_year = 12345 - 1900;
    try testing.expectEqualStrings("12345 123 45", format(lb, &buffer, "%Y %C %y", &tm));
    tm.tm_year = -1 - 1900;
    try testing.expectEqualStrings("-001 -1 99", format(lb, &buffer, "%Y %C %y", &tm));
    tm.tm_year = std.math.maxInt(c_int);
    try testing.expectEqualStrings("2147485547", format(lb, &buffer, "%Y", &tm));
    tm.tm_year = 123;

    // %z and %Z: nothing when it is not known whether summer time
    // holds; the opener's names otherwise, and UTC for gmtime's tm.
    try setZone(&rig, cet);
    tm.tm_isdst = -1;
    try testing.expectEqualStrings("[][]", format(lb, &buffer, "[%z][%Z]", &tm));
    tm.tm_isdst = 0;
    tm.tm_gmtoff = 3600;
    try testing.expectEqualStrings("[+0100][CET]", format(lb, &buffer, "[%z][%Z]", &tm));
    tm.tm_isdst = 1;
    tm.tm_gmtoff = 7200;
    try testing.expectEqualStrings("[+0200][CEST]", format(lb, &buffer, "[%z][%Z]", &tm));
    tm.tm_gmtoff = -(3 * 3600 + 30 * 60);
    try testing.expectEqualStrings("-0330", format(lb, &buffer, "%z", &tm));
    tm.tm_gmtoff = 45 * 60;
    try testing.expectEqualStrings("+0045", format(lb, &buffer, "%z", &tm));
    const when: libc.time_t = 1700000000;
    var utc: libc.tm = .{};
    _ = lb.gmtime_r(&when, &utc);
    try testing.expectEqualStrings("+0000 UTC", format(lb, &buffer, "%z %Z", &utc));

    // Fields that are no day, no month and no hour: written as what
    // they are, and nothing read outside the tm.
    var odd = libc.tm{ .tm_sec = 75, .tm_min = -3, .tm_hour = 31, .tm_mday = 0, .tm_mon = 12, .tm_year = 0, .tm_wday = 7, .tm_yday = 400 };
    try testing.expectEqualStrings("? ? ? ? 75 -3 31 00 13 401", format(lb, &buffer, "%a %A %b %B %S %M %H %d %m %j", &odd));
    odd.tm_wday = -1;
    odd.tm_mon = -1;
    try testing.expectEqualStrings("? ?", format(lb, &buffer, "%a %b", &odd));
    // Whatever the fields hold, no conversion stops the library.
    var prng = std.Random.DefaultPrng.init(5);
    const random = prng.random();
    var all: [vectors.formats.len * 3 + 1]u8 = undefined;
    var length: usize = 0;
    for (vectors.formats) |conversion| {
        @memcpy(all[length..][0..2], conversion[0..2]);
        all[length + 2] = ' ';
        length += 3;
    }
    all[length] = 0;
    var large: [1024]u8 = undefined;
    var round: usize = 0;
    while (round < 2000) : (round += 1) {
        var any: libc.tm = .{};
        const ints: *[9]c_int = @ptrCast(&any);
        for (ints) |*field| field.* = if (random.boolean()) random.int(c_int) else random.intRangeAtMost(c_int, -70, 70);
        any.tm_gmtoff = random.int(c_long);
        try testing.expect(lb.strftime(&large, large.len, @ptrCast(&all), &any) > 0);
        var text: [26]u8 = undefined;
        _ = lb.asctime_r(&any, &text);
        _ = lb.timegm(&any);
        for (ints) |*field| field.* = random.int(c_int);
        _ = lb.mktime(&any);
    }
    try done(&rig);
}

test "libc: asctime and ctime write the one line, and fail for a year that does not fit" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var when: libc.time_t = 0;
    var tm: libc.tm = .{};
    _ = lb.gmtime_r(&when, &tm);
    var text: [27]u8 = @splat(0xAA);
    try testing.expect(lb.asctime_r(&tm, text[0..26]).? == @as([*:0]u8, @ptrCast(&text)));
    try testing.expectEqualStrings("Thu Jan  1 00:00:00 1970\n", std.mem.span(@as([*:0]u8, @ptrCast(&text))));
    try testing.expectEqual(@as(u8, 0xAA), text[26]);
    const kept = lb.asctime(&tm).?;
    try testing.expectEqualStrings("Thu Jan  1 00:00:00 1970\n", std.mem.span(kept));

    when = 1700000000;
    _ = lb.gmtime_r(&when, &tm);
    try testing.expectEqualStrings("Tue Nov 14 22:13:20 2023\n", std.mem.span(lb.asctime(&tm).?));
    // The opener's one text: asctime and ctime share it.
    try testing.expect(lb.asctime(&tm).? == kept);
    try setZone(&rig, cet);
    try testing.expect(lb.ctime(&when).? == kept);
    try testing.expectEqualStrings("Tue Nov 14 23:13:20 2023\n", std.mem.span(kept));
    try testing.expectEqualStrings("Tue Nov 14 23:13:20 2023\n", std.mem.span(lb.ctime_r(&when, text[0..26]).?));
    when = 1688212800;
    try testing.expectEqualStrings("Sat Jul  1 14:00:00 2023\n", std.mem.span(lb.ctime(&when).?));

    // The year 9999 fits and 10000 does not; a year of three digits is
    // shorter.
    tm = at(9999, 12, 31, 23, 59, 59, 0);
    tm.tm_wday = 5;
    try testing.expectEqualStrings("Fri Dec 31 23:59:59 9999\n", std.mem.span(lb.asctime(&tm).?));
    tm.tm_year += 1;
    lb.libc_errno().* = 0;
    try testing.expect(lb.asctime(&tm) == null);
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    lb.libc_errno().* = 0;
    try testing.expect(lb.asctime_r(&tm, text[0..26]) == null);
    try testing.expectEqual(libc.EOVERFLOW, errno(lb));
    try testing.expectEqual(@as(u8, 0xAA), text[26]);
    when = 253402300800;
    try testing.expect(lb.ctime(&when) == null);
    tm = at(476, 9, 4, 1, 2, 3, 0);
    try testing.expectEqualStrings("Sun Sep  4 01:02:03 476\n", std.mem.span(lb.asctime(&tm).?));
    tm.tm_wday = 9;
    tm.tm_mon = 12;
    try testing.expectEqualStrings("? ?  4 01:02:03 476\n", std.mem.span(lb.asctime(&tm).?));
    try done(&rig);
}

test "libc: the clocks - time, gettimeofday, clock_gettime, timespec_get, clock, clock_getres - and difftime" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // The host's clock stands at the start of the system's count:
    // 1.1.1978, a day that is 2922 days after 1.1.1970.
    var told: libc.time_t = -5;
    const now = lb.time(&told);
    try testing.expectEqual(now, told);
    try testing.expect(now >= 2922 * 86400);
    try testing.expectEqual(now, lb.time(null));
    var tv: libc.timeval = .{ .tv_sec = -1, .tv_usec = -1 };
    try testing.expectEqual(@as(c_int, 0), lb.gettimeofday(&tv, null));
    try testing.expect(tv.tv_sec >= now and tv.tv_sec <= now + 1);
    try testing.expect(tv.tv_usec >= 0 and tv.tv_usec < 1_000_000);
    var ignored: [16]u8 = @splat(0x55);
    try testing.expectEqual(@as(c_int, 0), lb.gettimeofday(&tv, &ignored));
    for (ignored) |byte| try testing.expectEqual(@as(u8, 0x55), byte);
    try testing.expectEqual(@as(c_int, 0), lb.gettimeofday(null, null));

    var ts: libc.timespec = .{ .tv_sec = -1, .tv_nsec = -1 };
    try testing.expectEqual(@as(c_int, 0), lb.clock_gettime(libc.CLOCK_REALTIME, &ts));
    try testing.expect(ts.tv_sec >= now and ts.tv_sec <= now + 1);
    try testing.expect(ts.tv_nsec >= 0 and ts.tv_nsec < 1_000_000_000);
    try testing.expectEqual(@as(c_long, 0), @rem(ts.tv_nsec, 1000));
    ts = .{ .tv_sec = -1, .tv_nsec = -1 };
    try testing.expectEqual(@as(c_int, 0), lb.clock_gettime(libc.CLOCK_MONOTONIC, &ts));
    try testing.expect(ts.tv_sec >= 0 and ts.tv_nsec >= 0 and ts.tv_nsec < 1_000_000_000);
    var later: libc.timespec = .{};
    try testing.expectEqual(@as(c_int, 0), lb.clock_gettime(libc.CLOCK_MONOTONIC, &later));
    try testing.expect(later.tv_sec > ts.tv_sec or (later.tv_sec == ts.tv_sec and later.tv_nsec >= ts.tv_nsec));
    ts = .{ .tv_sec = 7, .tv_nsec = 7 };
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(c_int, -1), lb.clock_gettime(2, &ts));
    try testing.expectEqual(libc.EINVAL, errno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.clock_gettime(-1, &ts));
    try testing.expectEqual(@as(libc.time_t, 7), ts.tv_sec);

    try testing.expectEqual(@as(c_int, 0), lb.clock_getres(libc.CLOCK_MONOTONIC, &ts));
    try testing.expectEqual(@as(libc.time_t, 0), ts.tv_sec);
    try testing.expectEqual(@as(c_long, 1000), ts.tv_nsec);
    try testing.expectEqual(@as(c_int, 0), lb.clock_getres(libc.CLOCK_REALTIME, &ts));
    try testing.expect(ts.tv_sec == 0 and ts.tv_nsec > 0);
    try testing.expectEqual(@as(c_int, 0), lb.clock_getres(libc.CLOCK_REALTIME, null));
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(c_int, -1), lb.clock_getres(9, &ts));
    try testing.expectEqual(libc.EINVAL, errno(lb));

    ts = .{ .tv_sec = -1, .tv_nsec = -1 };
    try testing.expectEqual(libc.TIME_UTC, lb.timespec_get(&ts, libc.TIME_UTC));
    try testing.expect(ts.tv_sec >= now and ts.tv_nsec >= 0 and ts.tv_nsec < 1_000_000_000);
    ts = .{ .tv_sec = 7, .tv_nsec = 7 };
    try testing.expectEqual(@as(c_int, 0), lb.timespec_get(&ts, 0));
    try testing.expectEqual(@as(c_int, 0), lb.timespec_get(&ts, 2));
    try testing.expectEqual(@as(libc.time_t, 7), ts.tv_sec);

    const ticks = lb.clock();
    try testing.expect(ticks >= 0);
    try testing.expect(lb.clock() >= ticks);
    try testing.expectEqual(@as(libc.clock_t, 1_000_000), libc.CLOCKS_PER_SEC);

    try testing.expectEqual(@as(f64, 60.0), lb.difftime(160, 100));
    try testing.expectEqual(@as(f64, -60.0), lb.difftime(100, 160));
    try testing.expectEqual(@as(f64, 0.0), lb.difftime(now, now));
    try testing.expectEqual(@as(f64, 2.0), lb.difftime(1, -1));
    // Exact where two doubles subtracted would not be: both times are
    // past 2^53, and one second apart.
    const far: libc.time_t = (1 << 60) + 1;
    try testing.expectEqual(@as(f64, 1.0), lb.difftime(far, far - 1));
    try testing.expectEqual(@as(f64, 0x1p64), lb.difftime(std.math.maxInt(i64), std.math.minInt(i64)));
    try done(&rig);
}

test "libc: nanosleep takes a time that is one, and waits" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var left: libc.timespec = .{ .tv_sec = 7, .tv_nsec = 7 };
    for ([_]libc.timespec{
        .{ .tv_sec = -1, .tv_nsec = 0 },
        .{ .tv_sec = 0, .tv_nsec = -1 },
        .{ .tv_sec = 0, .tv_nsec = 1_000_000_000 },
        .{ .tv_sec = 1, .tv_nsec = std.math.maxInt(c_long) },
    }) |bad| {
        lb.libc_errno().* = 0;
        try testing.expectEqual(@as(c_int, -1), lb.nanosleep(&bad, &left));
        try testing.expectEqual(libc.EINVAL, errno(lb));
    }
    // No time at all, and a time: both whole, and `left` not written.
    lb.libc_errno().* = 0;
    try testing.expectEqual(@as(c_int, 0), lb.nanosleep(&.{ .tv_sec = 0, .tv_nsec = 0 }, &left));
    try testing.expectEqual(@as(c_int, 0), lb.nanosleep(&.{ .tv_sec = 0, .tv_nsec = 1 }, &left));
    try testing.expectEqual(@as(c_int, 0), lb.nanosleep(&.{ .tv_sec = 0, .tv_nsec = 2_000_000 }, null));
    try testing.expectEqual(@as(c_int, 0), errno(lb));
    try testing.expectEqual(@as(libc.time_t, 7), left.tv_sec);
    try testing.expectEqual(@as(c_long, 7), left.tv_nsec);
    try done(&rig);
}
