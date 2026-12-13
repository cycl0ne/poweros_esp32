// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `sys/resource.h` calls, through the jump
//! table.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

test "libc: getrusage tells the time gone by as user time, zeros for the rest, and refuses another who" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;

    // BSD's layout: two timevals and fourteen longs.
    try testing.expectEqual(@as(usize, 144), @sizeOf(libc.rusage));
    try testing.expectEqual(@as(usize, 16), @offsetOf(libc.rusage, "ru_stime"));
    try testing.expectEqual(@as(usize, 32), @offsetOf(libc.rusage, "ru_maxrss"));

    var usage: libc.rusage = undefined;
    @memset(std.mem.asBytes(&usage), 0x55);
    const before = lb.clock();
    try testing.expectEqual(@as(c_int, 0), lb.getrusage(libc.RUSAGE_SELF, &usage));
    const after = lb.clock();
    const micros = usage.ru_utime.tv_sec * 1_000_000 + usage.ru_utime.tv_usec;
    try testing.expect(usage.ru_utime.tv_usec >= 0 and usage.ru_utime.tv_usec < 1_000_000);
    try testing.expect(micros >= before and micros <= after);
    // Everything after the user time is written, with zeros.
    for (std.mem.asBytes(&usage)[@offsetOf(libc.rusage, "ru_stime")..]) |byte| try testing.expectEqual(@as(u8, 0), byte);

    var later: libc.rusage = .{};
    try testing.expectEqual(@as(c_int, 0), lb.getrusage(libc.RUSAGE_SELF, &later));
    try testing.expect(later.ru_utime.tv_sec * 1_000_000 + later.ru_utime.tv_usec >= micros);

    @memset(std.mem.asBytes(&usage), 0x55);
    try testing.expectEqual(@as(c_int, 0), lb.getrusage(libc.RUSAGE_CHILDREN, &usage));
    for (std.mem.asBytes(&usage)) |byte| try testing.expectEqual(@as(u8, 0), byte);

    @memset(std.mem.asBytes(&usage), 0x55);
    for ([_]c_int{ 1, -2, 77 }) |who| {
        lb.libc_errno().* = 0;
        try testing.expectEqual(@as(c_int, -1), lb.getrusage(who, &usage));
        try testing.expectEqual(libc.EINVAL, lb.libc_errno().*);
    }
    for (std.mem.asBytes(&usage)) |byte| try testing.expectEqual(@as(u8, 0x55), byte);
    try rig.deinit();
}
