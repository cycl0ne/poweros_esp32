// SPDX-License-Identifier: MIT
//! Host tests of `numbers.zig`, the calls other modules build in, held
//! against what those modules did before them: Zig's own `parseFloat`
//! for a whole text read as a double and as a float - at random, at every
//! length of the characters a number is made of, and around each float's
//! halfway points, where a double rounded again goes wrong -, and Zig's
//! `{d}` for a double and a float written - every power of two and those
//! beside it, at random, and halfway between two numbers of the fewest
//! digits -; ECMAScript's forms of the same numbers; a number's first
//! significant digits as C's `printf` rounds them; and numeral.library
//! refused before 1.3, whose flags the float forms ask for.

const std = @import("std");
const numbers = @import("../numbers.zig");

const testing = std.testing;

/// Zig's `{d}` of `value`.
fn zigDecimal(value: anytype, room: []u8) []const u8 {
    return std.fmt.bufPrint(room, "{d}", .{value}) catch unreachable;
}

fn expectDecimal(value: anytype) !void {
    var old_room: [400]u8 = undefined;
    var new_room: [400]u8 = undefined;
    const old = zigDecimal(value, &old_room);
    const new = switch (@TypeOf(value)) {
        f32 => numbers.decimalSingle(value, &new_room),
        f64 => numbers.decimal(value, &new_room),
        else => @compileError("a float"),
    } orelse return error.NoRoom;
    testing.expectEqualStrings(old, new) catch |failure| {
        std.debug.print("{s}: bits {x}\n", .{ @typeName(@TypeOf(value)), @as(std.meta.Int(.unsigned, @bitSizeOf(@TypeOf(value))), @bitCast(value)) });
        return failure;
    };
}

test "a float written as Zig's {d} wrote it: every power of two and its neighbours, a tie at the fewest digits, the edges, and at random" {
    var e: i32 = -149;
    while (e <= 127) : (e += 1) {
        const p = std.math.ldexp(@as(f32, 1), e);
        try expectDecimal(p);
        try expectDecimal(-p);
        try expectDecimal(std.math.nextAfter(f32, p, 0));
        try expectDecimal(std.math.nextAfter(f32, p, std.math.inf(f32)));
    }
    // 2097152.25 lies halfway between 2097152.2 and 2097152.3, both of
    // which read back as it: the even one.
    var quarter: u32 = 0;
    while (quarter < 20000) : (quarter += 1) try expectDecimal(@as(f32, @floatFromInt(8388608 + quarter)) / 4);
    for ([_]f32{ 0, -0.0, 1, 0.1, 0.5, 1.5, 100, 1e21, 1e-7, 123.456, std.math.floatMax(f32), std.math.floatMin(f32), std.math.floatTrueMin(f32), std.math.inf(f32), -std.math.inf(f32), std.math.nan(f32) }) |v| try expectDecimal(v);
    var prng = std.Random.DefaultPrng.init(0x5EED);
    const r = prng.random();
    for (0..200_000) |_| try expectDecimal(@as(f32, @bitCast(r.int(u32))));
}

test "a double written as Zig's {d} wrote it: every power of two and its neighbours, the edges, and at random" {
    var e: i32 = -1074;
    while (e <= 1023) : (e += 1) {
        const p = std.math.ldexp(@as(f64, 1), e);
        try expectDecimal(p);
        try expectDecimal(std.math.nextAfter(f64, p, 0));
        try expectDecimal(std.math.nextAfter(f64, p, std.math.inf(f64)));
    }
    for ([_]f64{ 0, -0.0, 1, 0.1, 0.3, 1e21, 1e22, 1e-7, 5e-324, std.math.floatMax(f64), std.math.inf(f64), -std.math.inf(f64), std.math.nan(f64) }) |v| try expectDecimal(v);
    var prng = std.Random.DefaultPrng.init(0xD0B1E);
    const r = prng.random();
    for (0..100_000) |_| try expectDecimal(@as(f64, @bitCast(r.int(u64))));
    for (0..100_000) |_| try expectDecimal((r.float(f64) - 0.5) * std.math.pow(f64, 10, @floatFromInt(r.intRangeAtMost(i32, -30, 30))));
}

test "a double written as ECMAScript writes it, and with a number of places" {
    var room: [numbers.shortest_room]u8 = undefined;
    const cases = [_]struct { f64, []const u8 }{
        .{ 0, "0" },                                     .{ -0.0, "0" },        .{ 1, "1" },                          .{ -1.5, "-1.5" },
        .{ 0.30000000000000004, "0.30000000000000004" }, .{ 1e21, "1e+21" },    .{ 1e20, "100000000000000000000" },   .{ 0.000001, "0.000001" },
        .{ 1e-7, "1e-7" },                               .{ 5e-324, "5e-324" }, .{ 0x1p-24, "5.960464477539063e-8" }, .{ 1.7976931348623157e308, "1.7976931348623157e+308" },
        // The longest: seventeen digits after five zeros, and a minus.
        .{ -0.0000012345678901234567, "-0.0000012345678901234567" },
    };
    for (cases) |case| try testing.expectEqualStrings(case[1], numbers.shortest(case[0], &room));
    var wide: [64]u8 = undefined;
    try testing.expectEqualStrings("81.25", numbers.fixed(81.25, 2, &wide).?);
    try testing.expectEqualStrings("0.0040", numbers.fixed(0.004, 4, &wide).?);
    try testing.expectEqualStrings("3", numbers.fixed(2.5, 0, &wide).?);
    try testing.expect(numbers.fixed(1e30, 2, wide[0..8]) == null);
}

/// What Zig's `parseFloat` makes of `text`, null for an error.
fn zigRead(comptime T: type, text: []const u8) ?T {
    return std.fmt.parseFloat(T, text) catch null;
}

fn expectRead(text: []const u8) !void {
    const old = zigRead(f64, text);
    const new = numbers.read(text);
    if (old == null or new == null) {
        testing.expectEqual(old == null, new == null) catch |failure| {
            std.debug.print("\"{s}\": {any} against {any}\n", .{ text, old, new });
            return failure;
        };
        return;
    }
    try testing.expectEqual(@as(u64, @bitCast(old.?)), @as(u64, @bitCast(new.?)));
}

fn expectReadSingle(text: []const u8) !void {
    const old = zigRead(f32, text);
    const new = numbers.readSingle(text);
    testing.expectEqual(old == null, new == null) catch |failure| {
        std.debug.print("\"{s}\"\n", .{text});
        return failure;
    };
    if (old == null) return;
    testing.expectEqual(@as(u32, @bitCast(old.?)), @as(u32, @bitCast(new.?))) catch |failure| {
        std.debug.print("\"{s}\": {e} against {e}\n", .{ text, old.?, new.? });
        return failure;
    };
}

test "a whole text read as Zig's parseFloat read it: every text of the characters of a number up to five long, long digits, the edges" {
    // Every text of up to five of the characters a number is made of:
    // the same numbers, and the same texts that are none.
    const alphabet = "0159.eE+-";
    var length: usize = 1;
    while (length <= 5) : (length += 1) {
        var text: [5]u8 = undefined;
        var index: usize = 0;
        const total = std.math.pow(usize, alphabet.len, length);
        while (index < total) : (index += 1) {
            var left = index;
            for (text[0..length]) |*c| {
                c.* = alphabet[left % alphabet.len];
                left /= alphabet.len;
            }
            try expectRead(text[0..length]);
            try expectReadSingle(text[0..length]);
        }
    }
    for ([_][]const u8{
        "",                             "Infinity",                "-Infinity",               "1e400",                   "-1e400",                                "1e-400",
        "2.2250738585072011e-308",      "4.9406564584124654e-324", "2.4703282292062327e-324", "2.4703282292062328e-324", "179769313486231580793728971405301e276", "0.1000000000000000055511151231257827021181583404541015625",
        "3.4028235677973366e38",        "3.4028235677973362e38",   "1.4012984643248170e-45",  "7.0064923216240854e-46",  "7.006492321624085e-46",                 "1.00000017881393432617187499",
        "1.00000017881393432617187501",
    }) |text| {
        try expectRead(text);
        try expectReadSingle(text);
    }
}

test "a text read as a float as Zig's parseFloat read it: halfway between two floats, a little either side of it, and at random" {
    var prng = std.Random.DefaultPrng.init(0xF10A7);
    const r = prng.random();
    for (0..20_000) |_| {
        // Halfway between a float and the next, its exact digits - all of
        // them, as far as 101 reach -, and those a little below and above.
        const exponent = r.intRangeAtMost(i32, -60, 100);
        const low: f32 = std.math.ldexp(@as(f32, @floatFromInt(r.intRangeAtMost(u32, 1 << 23, (1 << 24) - 1))), exponent - 23);
        const high = std.math.nextAfter(f32, low, std.math.inf(f32));
        if (std.math.isInf(high)) continue;
        const half = (@as(f64, low) + @as(f64, high)) / 2;
        var room: [128]u8 = undefined;
        const exact = numbers.write(half, 101, @import("sdk").numeral.NUMERALF_PRECISION | @import("sdk").numeral.NUMERALF_EXPONENT, &room).?;
        try expectReadSingle(exact);
        const e_at = std.mem.indexOfScalar(u8, exact, 'e').?;
        var above: [128]u8 = undefined;
        @memcpy(above[0..exact.len], exact);
        above[e_at - 1] = '1';
        try expectReadSingle(above[0..exact.len]);
        // Below: the last digit that is not 0 one less, nines after it.
        var below: [128]u8 = undefined;
        @memcpy(below[0..exact.len], exact);
        var at = e_at - 1;
        while (below[at] == '0') : (at -= 1) below[at] = '9';
        below[at] -= 1;
        try expectReadSingle(below[0..exact.len]);
    }
    for (0..100_000) |_| {
        var room: [64]u8 = undefined;
        const digits = r.intRangeAtMost(u64, 0, 99_999_999_999_999_999);
        const text = std.fmt.bufPrint(&room, "{d}e{d}", .{ digits, r.intRangeAtMost(i32, -60, 30) }) catch unreachable;
        try expectRead(text);
        try expectReadSingle(text);
    }
}

/// The exact decimal digits of `mantissa` times 2^-`shift`, as
/// `mantissa` times 5^`shift` over 10^`shift`, worked out with std's
/// big integers, into `into`.
fn exactDecimal(mantissa: u64, shift: u32, into: []u8) ![]const u8 {
    var five = try std.math.big.int.Managed.initSet(testing.allocator, 5);
    defer five.deinit();
    var power = try std.math.big.int.Managed.init(testing.allocator);
    defer power.deinit();
    try power.pow(&five, shift);
    var whole = try std.math.big.int.Managed.initSet(testing.allocator, mantissa);
    defer whole.deinit();
    try whole.mul(&whole, &power);
    const digits = try whole.toString(testing.allocator, 10, .lower);
    defer testing.allocator.free(digits);
    if (digits.len > shift) return std.fmt.bufPrint(into, "{s}.{s}", .{ digits[0 .. digits.len - shift], digits[digits.len - shift ..] });
    var at: usize = 0;
    for ("0.") |c| {
        into[at] = c;
        at += 1;
    }
    for (0..shift - digits.len) |_| {
        into[at] = '0';
        at += 1;
    }
    @memcpy(into[at..][0..digits.len], digits);
    return into[0 .. at + digits.len];
}

test "a text read as a float as Zig's parseFloat read it: halfway between two of the smallest floats, every digit written, more than numeral.library writes" {
    var prng = std.Random.DefaultPrng.init(0x7A1F);
    const r = prng.random();
    var room: [400]u8 = undefined;
    for (0..3000) |n| {
        // Halfway between a float and the next one up, below 2^-109: a
        // subnormal one's or a small normal one's - 2m + 1 times 2^-(e+1)
        // for the float m times 2^-e.
        const shift: u32 = r.intRangeAtMost(u32, 110 + 23, 149);
        const low: u64 = if (shift == 149) r.intRangeAtMost(u64, 0, 1 << 23) else r.intRangeAtMost(u64, 1 << 23, (1 << 24) - 1);
        const half = try exactDecimal(2 * low + 1, shift + 1, &room);
        const text = switch (n % 3) {
            0 => half,
            // A little above: a 1 far past its last digit.
            1 => try std.fmt.bufPrint(room[half.len..], "{s}0000001", .{half}),
            // A little below: its last digit one less.
            else => below: {
                room[half.len - 1] -= 1;
                break :below half;
            },
        };
        try expectReadSingle(text);
    }
    // 3 times 2^-150, halfway between the two smallest floats above 0:
    // the even one, 2^-148.
    try testing.expectEqual(@as(f32, 0x1p-148), numbers.readSingle(try exactDecimal(3, 150, &room)).?);
}

test "floats with a number of digits after the point as Zig's {d:.N} wrote them, and bufPrint as std's" {
    var prng = std.Random.DefaultPrng.init(0xF1CED);
    const random = prng.random();
    var ours: [400]u8 = undefined;
    var theirs: [400]u8 = undefined;
    var n: usize = 0;
    while (n < 300_000) : (n += 1) {
        // Random bits, and numbers of a size that rounds at the places.
        const value: f32 = switch (n % 3) {
            0 => @bitCast(random.int(u32)),
            1 => @as(f32, @floatFromInt(random.intRangeAtMost(i32, -100000, 100000))) / @as(f32, @floatFromInt(random.intRangeAtMost(i32, 1, 1000))),
            else => @floatCast(std.math.ldexp(random.float(f64) - 0.5, random.intRangeAtMost(i32, -30, 30))),
        };
        if (std.math.isNan(value)) continue;
        inline for (.{ 0, 1, 2, 4, 6 }) |places| {
            const want = try std.fmt.bufPrint(&theirs, "{d:." ++ std.fmt.comptimePrint("{d}", .{places}) ++ "}", .{value});
            const got = numbers.fixedSingle(value, places, &ours).?;
            testing.expectEqualStrings(want, got) catch |failure| {
                std.debug.print("{e} to {d} places\n", .{ value, places });
                return failure;
            };
        }
    }
    // Every alpha a colour can have, at four places; a monospace font's
    // share of the document's at two.
    for (0..256) |a| {
        const alpha = @as(f32, @floatFromInt(a)) / 255;
        try testing.expectEqualStrings(try std.fmt.bufPrint(&theirs, "{d:.4}", .{alpha}), numbers.fixedSingle(alpha, 4, &ours).?);
    }
    for (1..200) |m| for (1..200) |f| {
        const share = @as(f32, @floatFromInt(m)) / @as(f32, @floatFromInt(f)) * 100;
        try testing.expectEqualStrings(try std.fmt.bufPrint(&theirs, "{d:.2}", .{share}), numbers.fixedSingle(share, 2, &ours).?);
    };
    try testing.expectEqualStrings("-0.00", numbers.fixedSingle(-0.001, 2, &ours).?);
    try testing.expectEqualStrings("1", numbers.fixedSingle(0.5, 0, &ours).?);
    try testing.expectEqualStrings("10.0", numbers.fixedSingle(9.96, 1, &ours).?);
    try testing.expectEqualStrings("inf", numbers.fixedSingle(std.math.inf(f32), 2, &ours).?);
    try testing.expectEqual(@as(?[]const u8, null), numbers.fixedSingle(123.5, 2, ours[0..5]));

    // bufPrint: the same text as std's, every kind of placeholder.
    const formats = .{
        .{ "M {d} {d} L {d} {d}", .{ @as(f32, 1.5), @as(f32, -0.0), @as(f32, 1e-10), @as(f32, 3.4028235e38) } },
        .{ "{s} {d} {d} ", .{ "M", @as(f32, 0.1), @as(f32, 1e7) } },
        .{ "A {d} {d} {d} {d} {d} {d} {d} ", .{ @as(f32, 2), @as(f32, 2), @as(f32, 45), @as(u1, 1), @as(u1, 0), @as(f32, 7.25), @as(f32, 8) } },
        .{ "rgba({d},{d},{d},{d:.4})", .{ @as(u8, 255), @as(u8, 0), @as(u8, 17), @as(f32, 128) / 255 } },
        .{ "#{x:0>2}{x:0>2}{x:0>2}", .{ @as(u8, 10), @as(u8, 0), @as(u8, 255) } },
        .{ ", monospace; font-size: {d:.2}%; }}\n", .{@as(f32, 13) / 16 * 100} },
        .{ "{{ {d} }}", .{@as(f64, 0.30000000000000004)} },
        .{ "nothing", .{} },
    };
    inline for (formats) |case| {
        const want = try std.fmt.bufPrint(&theirs, case[0], case[1]);
        try testing.expectEqualStrings(want, numbers.bufPrint(&ours, case[0], case[1]).?);
        // Cut short: null where std's has no room.
        try testing.expectEqual(@as(?[]const u8, null), numbers.bufPrint(ours[0 .. want.len - 1], case[0], case[1]));
        try testing.expectEqualStrings(want, numbers.bufPrint(ours[0..want.len], case[0], case[1]).?);
    }
}

test "a number's first significant digits as C's printf rounds them: a tie to the even digit" {
    const Case = struct { value: f64, count: u8, digits: []const u8, exponent: i32 };
    for ([_]Case{
        .{ .value = 1234565, .count = 6, .digits = "123456", .exponent = 6 },
        .{ .value = 1234575, .count = 6, .digits = "123458", .exponent = 6 },
        .{ .value = -0.125, .count = 2, .digits = "12", .exponent = -1 },
        .{ .value = 0.375, .count = 2, .digits = "38", .exponent = -1 },
        .{ .value = 2.5, .count = 1, .digits = "2", .exponent = 0 },
        // 9.5 to one digit: 9 is odd, so up, to 1e1, as printf's "%.0e"
        // writes it (before numeral.library 1.3 this was 9).
        .{ .value = 9.5, .count = 1, .digits = "1", .exponent = 1 },
        .{ .value = 999999.5, .count = 6, .digits = "100000", .exponent = 6 },
        .{ .value = 0.1, .count = 17, .digits = "10000000000000001", .exponent = -1 },
        .{ .value = 1.005, .count = 3, .digits = "100", .exponent = 0 },
        .{ .value = 5e-324, .count = 1, .digits = "5", .exponent = -324 },
    }) |case| {
        const got = numbers.significant(case.value, case.count);
        testing.expectEqualStrings(case.digits, got.digits[0..got.count]) catch |failure| {
            std.debug.print("{e} to {d} digits\n", .{ case.value, case.count });
            return failure;
        };
        try testing.expectEqual(case.exponent, got.exponent);
    }
}

test "numeral.library opened for these calls: 1.3 or later, an older one refused and closed again" {
    const Rig = @import("format.zig").Rig;
    const kexec = @import("host_rom").exec;
    var rig: Rig = .{};
    try rig.init();
    const sys = kexec.SysBase.iface();
    const name = @import("sdk").numeral.NUMERALNAME;
    const opened = rig.library.open_cnt;
    const nb = numbers.usableBase(sys, sys.OpenLibrary(name, 1).?) orelse return error.NotOpened;
    try testing.expect(numbers.usable(nb.lib()));
    try testing.expectEqual(opened + 1, rig.library.open_cnt);
    sys.CloseLibrary(nb.lib());
    // As numeral.library 1.2 would be.
    rig.library.revision = 2;
    try testing.expect(!numbers.usable(rig.library));
    try testing.expect(numbers.usableBase(sys, sys.OpenLibrary(name, 1).?) == null);
    try testing.expectEqual(opened, rig.library.open_cnt);
    // A later version, whatever its revision.
    rig.library.version = 2;
    try testing.expect(numbers.usable(rig.library));
    rig.library.version = 1;
    rig.library.revision = 3;
    try rig.deinit();
}
