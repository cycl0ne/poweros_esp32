// SPDX-License-Identifier: MIT
//! Dashboard's arithmetic that needs no window: a line of words put
//! together in pieces, amounts and rates as text, shares of a whole, the
//! time up split into days, hours and minutes, and the rings that keep the
//! last looks for the curves. The host's tests run all of it.

/// The most looks a curve keeps: two minutes at one a second.
pub const max_history = 120;

/// A line of words put together in pieces, cut where it is full: what a
/// figure is written into before it is drawn.
pub const Line = struct {
    bytes: [160:0]u8 = @splat(0),
    length: usize = 0,

    pub fn text(line: *const Line) [*:0]const u8 {
        return &line.bytes;
    }

    pub fn slice(line: *const Line) []const u8 {
        return line.bytes[0..line.length];
    }

    pub fn clear(line: *Line) void {
        line.bytes = @splat(0);
        line.length = 0;
    }

    pub fn add(line: *Line, piece: []const u8) void {
        for (piece) |char| {
            if (line.length == line.bytes.len) break;
            line.bytes[line.length] = char;
            line.length += 1;
        }
        line.bytes[line.length] = 0;
    }

    /// A C string added, up to its NUL.
    pub fn addZ(line: *Line, piece: [*:0]const u8) void {
        var length: usize = 0;
        while (piece[length] != 0) length += 1;
        line.add(piece[0..length]);
    }

    /// A text of a fixed buffer added, up to its NUL or the buffer's end.
    pub fn addField(line: *Line, field: []const u8) void {
        var length: usize = 0;
        while (length < field.len and field[length] != 0) length += 1;
        line.add(field[0..length]);
    }

    pub fn number(line: *Line, value: u64) void {
        var digits: [20]u8 = undefined;
        var count: usize = 0;
        var left = value;
        while (true) {
            digits[count] = @intCast('0' + left % 10);
            count += 1;
            left /= 10;
            if (left == 0) break;
        }
        while (count > 0) {
            count -= 1;
            line.add(digits[count .. count + 1]);
        }
    }

    /// A number of at least two digits: "07".
    pub fn twoDigits(line: *Line, value: u64) void {
        if (value < 10) line.add("0");
        line.number(value);
    }

    /// `value` hundredths written with `decimals` of them (0 to 2) after
    /// `point`, rounded.
    pub fn hundredths(line: *Line, value: u64, decimals: u32, point: []const u8) void {
        switch (decimals) {
            0 => line.number((value + 50) / 100),
            1 => {
                const tenths = (value + 5) / 10;
                line.number(tenths / 10);
                line.add(point);
                line.number(tenths % 10);
            },
            else => {
                line.number(value / 100);
                line.add(point);
                line.twoDigits(value % 100);
            },
        }
    }
};

/// An amount of `bytes` as text into `line`: bytes below a kilobyte, then
/// KB, MB, GB and TB of 1024 each, with three digits that count - "512
/// MB", "31.3 GB", "1.79 TB" - and `point` for the decimal point.
pub fn amount(line: *Line, bytes: u64, point: []const u8) void {
    const units = [_][]const u8{ " KB", " MB", " GB", " TB", " PB" };
    if (bytes < 1024) {
        line.number(bytes);
        line.add(" B");
        return;
    }
    var unit: usize = 0;
    var scale: u64 = 1024;
    while (unit + 1 < units.len and bytes / scale >= 1024) {
        unit += 1;
        scale *= 1024;
    }
    threeDigits(line, bytes, scale, point);
    line.add(units[unit]);
}

/// A rate of `per_second` bytes a second as text into `line`, in steps of
/// 1000 as rates are said: "950 B/s", "289 kB/s", "4.21 MB/s".
pub fn rate(line: *Line, per_second: u64, point: []const u8) void {
    const units = [_][]const u8{ " kB/s", " MB/s", " GB/s" };
    if (per_second < 1000) {
        line.number(per_second);
        line.add(" B/s");
        return;
    }
    var unit: usize = 0;
    var scale: u64 = 1000;
    while (unit + 1 < units.len and per_second / scale >= 1000) {
        unit += 1;
        scale *= 1000;
    }
    threeDigits(line, per_second, scale, point);
    line.add(units[unit]);
}

/// `value` over `scale`, with as many decimals as leave three digits that
/// count, and never more than two.
fn threeDigits(line: *Line, value: u64, scale: u64, point: []const u8) void {
    const whole = value / scale;
    const decimals: u32 = if (whole >= 100) 0 else if (whole >= 10) 1 else 2;
    // In thousandths of the unit, rounded at the place that is written.
    const thousandths = @as(u128, value) * 1000 / scale;
    const step: u128 = switch (decimals) {
        0 => 1000,
        1 => 100,
        else => 10,
    };
    const rounded = (thousandths + step / 2) / step * step;
    // Rounding up may carry into the next digit: 9.996 is "10.0", 99.96
    // is "100".
    const again: u32 = if (rounded >= 100_000) 0 else if (rounded >= 10_000) @min(decimals, 1) else decimals;
    line.hundredths(@intCast(rounded / 10), again, point);
}

/// A link's speed as text into `line`: "2.5 Gbit/s", "100 Mbit/s".
pub fn linkSpeed(line: *Line, bits_per_second: u64, point: []const u8) void {
    if (bits_per_second >= 1_000_000_000) {
        const tenths = bits_per_second / 100_000_000;
        line.number(tenths / 10);
        if (tenths % 10 != 0) {
            line.add(point);
            line.number(tenths % 10);
        }
        line.add(" Gbit/s");
    } else if (bits_per_second >= 1_000_000) {
        line.number(bits_per_second / 1_000_000);
        line.add(" Mbit/s");
    } else {
        line.number(bits_per_second / 1000);
        line.add(" kbit/s");
    }
}

/// A clock speed in MHz as text into `line`: "3.81 GHz", "800 MHz".
pub fn clock(line: *Line, mhz: u64, point: []const u8) void {
    if (mhz >= 1000) {
        line.hundredths(mhz / 10, 2, point);
        line.add(" GHz");
    } else {
        line.number(mhz);
        line.add(" MHz");
    }
}

/// `part` of `whole` in tenths of a percent, 0 to 1000; 0 of nothing.
pub fn share(part: u64, whole: u64) u32 {
    if (whole == 0) return 0;
    const tenths = @as(u128, part) * 1000 / whole;
    return @intCast(@min(tenths, 1000));
}

/// The time up, split.
pub const Up = struct {
    days: u64,
    hours: u64,
    minutes: u64,
    seconds: u64,
};

pub fn upOf(microseconds: u64) Up {
    const seconds = microseconds / 1_000_000;
    return .{
        .days = seconds / 86_400,
        .hours = seconds / 3600 % 24,
        .minutes = seconds / 60 % 60,
        .seconds = seconds % 60,
    };
}

/// The last `max_history` values of a figure, the oldest first when read.
pub fn Ring(comptime T: type) type {
    return struct {
        const Self = @This();

        values: [max_history]T = @splat(0),
        /// How many there are, up to `max_history`.
        count: u32 = 0,
        /// Where the next goes.
        next: u32 = 0,

        pub fn push(ring: *Self, value: T) void {
            ring.values[ring.next] = value;
            ring.next = (ring.next + 1) % max_history;
            if (ring.count < max_history) ring.count += 1;
        }

        /// The `index`th of those kept, the oldest 0.
        pub fn at(ring: *const Self, index: u32) T {
            const first = (ring.next + max_history - ring.count) % max_history;
            return ring.values[(first + index) % max_history];
        }

        /// The most of those kept, 0 for none.
        pub fn most(ring: *const Self) T {
            var highest: T = 0;
            var index: u32 = 0;
            while (index < ring.count) : (index += 1) highest = @max(highest, ring.at(index));
            return highest;
        }

        pub fn latest(ring: *const Self) T {
            if (ring.count == 0) return 0;
            return ring.at(ring.count - 1);
        }
    };
}

/// The top of a chart that shows up to `most`: 1, 2 or 5 times a power of
/// ten, so the line at its top reads round, and never less than `floor`.
pub fn roundTop(most: u64, floor: u64) u64 {
    const wanted = @max(most, floor);
    var power: u64 = 1;
    while (power <= wanted / 10) power *= 10;
    for ([_]u64{ 1, 2, 5, 10 }) |times| {
        if (power * times >= wanted) return power * times;
    }
    return power * 10;
}

/// A temperature in thousandths of a degree Celsius as whole degrees in
/// the unit wanted, rounded.
pub fn degrees(millicelsius: i32, fahrenheit: bool) i64 {
    const milli: i64 = millicelsius;
    const in_unit = if (fahrenheit) @divFloor(milli * 9, 5) + 32_000 else milli;
    return @divFloor(in_unit + 500, 1000);
}
