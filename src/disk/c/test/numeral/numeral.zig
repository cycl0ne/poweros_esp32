// SPDX-License-Identifier: MIT
//! Numeral: numeral.library tried on the machine. Built against the SDK
//! only.
//!
//!   Numeral NUMBER,RADIX/K/N,DIGITS/K/N,PRECISION/S,FRACTION/S,EXPONENT/S,NOEXPONENT/S,SINGLE/S,TIEEVEN/S,CHECK/S
//!
//! NUMBER is read - in RADIX, or without one in radix 10 or after `0x`,
//! `0o` or `0b` in theirs, a `_` between digits passed over -, and the
//! bytes it took and the double are printed, as few digits as read back
//! as it. Then it is written in RADIX, 10 without one: as few digits
//! again, or with PRECISION DIGITS significant digits, with FRACTION
//! DIGITS digits after the point; EXPONENT always with an exponent,
//! NOEXPONENT never. SINGLE reads and writes it as a float (f32), the
//! float nearest the text and its fewest digits; TIEEVEN rounds a tie
//! of PRECISION and FRACTION to the even digit (both numeral.library
//! 1.3's). Each with the time it took.
//!
//! CHECK writes numbers in every format and reads texts of every form,
//! holding each against the host tests' answers, reads decimal numbers
//! longer than the 38 digits read the first time, and writes numbers
//! that look random as few digits as read back - 20000 in radix 10, 300
//! in each other radix - and reads them back as themselves; then it
//! writes whole numbers of 64 bits, signed and not, against known texts
//! and against its own digit-by-digit writing - 300 in each radix. From
//! numeral.library 1.3 on it also writes floats and ties against the
//! host tests' answers, reads texts as floats, and writes floats that
//! look random - 20000 in radix 10, 300 in each other radix - as few
//! digits as read back and reads them back as themselves. It prints a
//! line for each that fails, a count, and the time each part took.
//!
//! The return code is 0, 10 when a check fails or NUMBER is no number,
//! 20 when the library cannot be opened.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const numeral = sdk.numeral;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const NumeralBase = sdk.interface.numeral.NumeralBase;
const TimerBase = sdk.interface.timer.TimerBase;
const timer = sdk.devices.timer;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "Numeral";
const VERSION_STRING = "\x00$VER: Numeral 1.2 (10.12.2026)\r\n";

const template = "NUMBER,RADIX/K/N,DIGITS/K/N,PRECISION/S,FRACTION/S,EXPONENT/S,NOEXPONENT/S,SINGLE/S,TIEEVEN/S,CHECK/S";
const arg_number = 0;
const arg_radix = 1;
const arg_digits = 2;
const arg_precision = 3;
const arg_fraction = 4;
const arg_exponent = 5;
const arg_noexponent = 6;
const arg_single = 7;
const arg_tieeven = 8;
const arg_check = 9;

/// The revision of numeral.library that knows `NUMERALF_SINGLE`,
/// `NUMERALF_TIEEVEN` and `NUMERALPF_SINGLE`.
const single_revision = 3;

/// The room of the longest text the library writes, and more.
const text_room = 1200;

/// What the command works with, in one block of memory.
const Run = struct {
    sys: *ExecBase,
    dl: *DosBase,
    nb: *NumeralBase,
    clock: ?*TimerBase,
    passed: u32,
    failed: u32,
    text: [text_room]u8,
    other: [text_room]u8,

    fn check(run: *Run, good: bool) bool {
        if (good) run.passed += 1 else run.failed += 1;
        return good;
    }

    /// The E-clock in microseconds; 0 without timer.device.
    fn micros(run: *Run) u64 {
        const clock = run.clock orelse return 0;
        var value: timer.EClockVal = .{};
        const rate_hz = clock.ReadEClock(&value);
        const count = @as(u64, value.hi) << 32 | value.lo;
        return count / rate_hz * 1_000_000 + count % rate_hz * 1_000_000 / rate_hz;
    }

    /// `value` written into `text`; its NUL-ended start.
    fn format(run: *Run, value: f64, radix: u32, digits: u32, flags: u32) [*:0]const u8 {
        _ = run.nb.FormatDouble(value, radix, digits, flags, &run.text, run.text.len);
        return @ptrCast(&run.text);
    }
};

fn lengthOf(text: [*:0]const u8) usize {
    var length: usize = 0;
    while (text[length] != 0) length += 1;
    return length;
}

fn same(text: [*:0]const u8, want: []const u8) bool {
    for (want, 0..) |character, index| {
        if (text[index] != character) return false;
    }
    return text[want.len] == 0;
}

// --- NUMBER: one number read and written -----------------------------------------

fn tryNumber(run: *Run, text: [*:0]const u8, radix: ?u32, digits: u32, flags: u32) bool {
    const length = lengthOf(text);
    var used: usize = 0;
    const read_flags: u32 = if (flags & numeral.NUMERALF_SINGLE != 0) numeral.NUMERALPF_SINGLE else 0;
    const start = run.micros();
    const value = run.nb.ParseDouble(text, length, radix orelse 0, numeral.NUMERALPF_PREFIXES | numeral.NUMERALPF_UNDERSCORES | read_flags, &used);
    const read_time = run.micros() - start;
    if (used == 0) {
        _ = Printf(run.dl, "%s: no number\n", .{COMMAND_NAME});
        return false;
    }
    _ = Printf(run.dl, "read %lu of %lu bytes in %lu us: %s\n", .{ @as(u64, used), @as(u64, length), read_time, run.format(value, 10, 0, numeral.NUMERALF_MINUSZERO | (flags & numeral.NUMERALF_SINGLE)) });
    const again = run.micros();
    const written = run.nb.FormatDouble(value, radix orelse 10, digits, flags, &run.text, run.text.len);
    const write_time = run.micros() - again;
    if (written == 0) {
        _ = Printf(run.dl, "%s: the library writes nothing for that radix, DIGITS and switches\n", .{COMMAND_NAME});
        return false;
    }
    _ = Printf(run.dl, "written in %lu us, %lu bytes: %s\n", .{ write_time, @as(u64, written), @as([*:0]const u8, @ptrCast(&run.text)) });
    return true;
}

// --- CHECK -----------------------------------------------------------------------------

const shortest = numeral.NUMERALF_SHORTEST;
const precision = numeral.NUMERALF_PRECISION;
const fraction = numeral.NUMERALF_FRACTION;
const exponent = numeral.NUMERALF_EXPONENT;
const noexponent = numeral.NUMERALF_NOEXPONENT;
const minuszero = numeral.NUMERALF_MINUSZERO;
const single = numeral.NUMERALF_SINGLE;
const tieeven = numeral.NUMERALF_TIEEVEN;

const Written = struct { bits: u64, radix: u32, digits: u32, flags: u32, want: []const u8 };

/// Numbers written, from the host tests.
const written_cases = [_]Written{
    .{ .bits = 0x8000000000000000, .radix = 10, .digits = 0, .flags = shortest | minuszero, .want = "-0" },
    .{ .bits = 0x3FD3333333333334, .radix = 10, .digits = 0, .flags = shortest, .want = "0.30000000000000004" },
    .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 0, .flags = shortest, .want = "1e+21" },
    .{ .bits = 0x441AC53A7E04BCDA, .radix = 10, .digits = 0, .flags = shortest, .want = "123456789012345680000" },
    .{ .bits = 0x3E8421F5F40D8376, .radix = 10, .digits = 0, .flags = shortest, .want = "1.5e-7" },
    .{ .bits = 0x0000000000000001, .radix = 10, .digits = 0, .flags = shortest, .want = "5e-324" },
    .{ .bits = 0xFFEFFFFFFFFFFFFF, .radix = 10, .digits = 0, .flags = shortest, .want = "-1.7976931348623157e+308" },
    .{ .bits = 0x0010000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "2.2250738585072014e-308" },
    .{ .bits = 0xBEB4B66DC01EC6F8, .radix = 10, .digits = 0, .flags = shortest, .want = "-0.000001234567890123456" },
    .{ .bits = 0x7FF8000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "NaN" },
    .{ .bits = 0xFFF0000000000000, .radix = 10, .digits = 0, .flags = shortest, .want = "-Infinity" },
    .{ .bits = 0x3FB999999999999A, .radix = 2, .digits = 0, .flags = shortest, .want = "0.0001100110011001100110011001100110011001100110011001101" },
    .{ .bits = 0x444B1AE4D6E2EF50, .radix = 16, .digits = 0, .flags = shortest, .want = "3635c9adc5dea00000" },
    .{ .bits = 0x405EDD2F1A9FBE77, .radix = 36, .digits = 0, .flags = shortest, .want = "3f.gez4w97ry" },
    .{ .bits = 0x54B249AD2594C37D, .radix = 7, .digits = 0, .flags = shortest, .want = "1.6201341553122251064@+118" },
    .{ .bits = 0xFE37E43C8800759C, .radix = 16, .digits = 0, .flags = shortest, .want = "-1.7e43c8800759cp+996" },
    .{ .bits = 0x3FF7333333333333, .radix = 10, .digits = 2, .flags = precision, .want = "1.4" },
    .{ .bits = 0x0000000000000001, .radix = 10, .digits = 3, .flags = precision, .want = "4.94e-324" },
    .{ .bits = 0x3FD5555555555555, .radix = 10, .digits = 30, .flags = precision, .want = "0.333333333333333314829616256247" },
    .{ .bits = 0x408F3FEB851EB852, .radix = 10, .digits = 3, .flags = precision, .want = "1.00e+3" },
    .{ .bits = 0x3FF0147AE147AE14, .radix = 10, .digits = 2, .flags = fraction, .want = "1.00" },
    .{ .bits = 0xC004000000000000, .radix = 10, .digits = 0, .flags = fraction, .want = "-3" },
    .{ .bits = 0x444B1AE4D6E2EF50, .radix = 10, .digits = 2, .flags = fraction, .want = "1000000000000000000000.00" },
    .{ .bits = 0x3FA999999999999A, .radix = 10, .digits = 1, .flags = fraction, .want = "0.1" },
    .{ .bits = 0x40FE240000000000, .radix = 10, .digits = 3, .flags = precision | exponent, .want = "1.23e+5" },
    .{ .bits = 0x3E7AD7F29ABCAF48, .radix = 10, .digits = 2, .flags = precision | noexponent, .want = "0.00000010" },
    .{ .bits = 0x3FB999999999999A, .radix = 3, .digits = 0, .flags = shortest | exponent, .want = "2.2002200220022002200220022002201@-3" },
};

/// Floats and ties written (numeral.library 1.3), from the host tests.
const written_cases_13 = [_]Written{
    .{ .bits = 0x3FB99999A0000000, .radix = 10, .digits = 0, .flags = single, .want = "0.1" },
    .{ .bits = 0x47EFFFFFE0000000, .radix = 10, .digits = 0, .flags = single, .want = "3.4028235e+38" },
    .{ .bits = 0x36A0000000000000, .radix = 10, .digits = 0, .flags = single, .want = "1e-45" },
    .{ .bits = 0x41D0000000000000, .radix = 10, .digits = 0, .flags = single, .want = "1073741800" },
    .{ .bits = 0x3E70000000000000, .radix = 10, .digits = 0, .flags = single, .want = "5.9604645e-8" },
    .{ .bits = 0x4140000020000000, .radix = 10, .digits = 0, .flags = single, .want = "2097152.2" },
    .{ .bits = 0x3FB99999A0000000, .radix = 16, .digits = 0, .flags = single, .want = "0.199999a" },
    .{ .bits = 0x3FB999999999999A, .radix = 10, .digits = 0, .flags = single, .want = "0.1" },
    .{ .bits = 0x3FC0000000000000, .radix = 10, .digits = 2, .flags = fraction | tieeven, .want = "0.12" },
    .{ .bits = 0x3FC0000000000000, .radix = 10, .digits = 2, .flags = fraction, .want = "0.13" },
    .{ .bits = 0x4004000000000000, .radix = 10, .digits = 0, .flags = fraction | tieeven, .want = "2" },
    .{ .bits = 0x4132D68500000000, .radix = 10, .digits = 6, .flags = precision | tieeven, .want = "1.23456e+6" },
    .{ .bits = 0x4023000000000000, .radix = 10, .digits = 1, .flags = precision | tieeven, .want = "1e+1" },
};

const Read = struct { text: []const u8, radix: u32, flags: u32, bits: u64, used: usize };

/// Texts read, from the host tests.
const read_cases = [_]Read{
    .{ .text = "-1.5e+2", .radix = 10, .flags = 0, .bits = 0xC062C00000000000, .used = 7 },
    .{ .text = "12.5px", .radix = 10, .flags = 0, .bits = 0x4029000000000000, .used = 4 },
    .{ .text = "1ex", .radix = 10, .flags = 0, .bits = 0x3FF0000000000000, .used = 1 },
    .{ .text = "-Infinity", .radix = 10, .flags = 0, .bits = 0xFFF0000000000000, .used = 9 },
    .{ .text = " 1", .radix = 10, .flags = 0, .bits = 0x7FF8000000000000, .used = 0 },
    .{ .text = "0x1F", .radix = 0, .flags = 0, .bits = 0x403F000000000000, .used = 4 },
    .{ .text = "0b101", .radix = 0, .flags = numeral.NUMERALPF_PREFIXES, .bits = 0x4014000000000000, .used = 5 },
    .{ .text = "017", .radix = 0, .flags = numeral.NUMERALPF_LEGACYOCTAL, .bits = 0x402E000000000000, .used = 3 },
    .{ .text = "1_000", .radix = 10, .flags = numeral.NUMERALPF_UNDERSCORES, .bits = 0x408F400000000000, .used = 5 },
    .{ .text = "123.5", .radix = 10, .flags = numeral.NUMERALPF_INTEGER, .bits = 0x405EC00000000000, .used = 3 },
    .{ .text = "-1e-400", .radix = 10, .flags = 0, .bits = 0x8000000000000000, .used = 7 },
    .{ .text = "2.4703282292062328e-324", .radix = 10, .flags = 0, .bits = 0x0000000000000001, .used = 23 },
    .{ .text = "2.2250738585072011e-308", .radix = 10, .flags = 0, .bits = 0x000FFFFFFFFFFFFF, .used = 23 },
    .{ .text = "1.7976931348623159e308", .radix = 10, .flags = 0, .bits = 0x7FF0000000000000, .used = 22 },
    .{ .text = "1e-99999999999", .radix = 10, .flags = 0, .bits = 0x0000000000000000, .used = 14 },
    .{ .text = "1.6201341553122251064@+118", .radix = 7, .flags = 0, .bits = 0x54B249AD2594C37D, .used = 26 },
    .{ .text = "-1.7e43c8800759cp+996", .radix = 16, .flags = 0, .bits = 0xFE37E43C8800759C, .used = 21 },
    .{ .text = "123456789012345678901234567890", .radix = 10, .flags = 0, .bits = 0x45F8EE90FF6C373E, .used = 30 },
    .{ .text = "9007199254740993.0000000000000000000000000000000000001", .radix = 10, .flags = 0, .bits = 0x4340000000000001, .used = 54 },
};

/// Texts read as floats (numeral.library 1.3), from the host tests: the
/// bits of the double the float widens to.
const read_cases_13 = [_]Read{
    .{ .text = "0.1", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x3FB99999A0000000, .used = 3 },
    .{ .text = "1.000000059604644775390625", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x3FF0000000000000, .used = 26 },
    .{ .text = "1.00000005960464477539062501", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x3FF0000020000000, .used = 28 },
    .{ .text = "3.4028235677973366e38", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x47EFFFFFE0000000, .used = 21 },
    .{ .text = "340282356779733661637539395458142568448", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x7FF0000000000000, .used = 39 },
    .{ .text = "7.0064923216240854e-46", .radix = 10, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x36A0000000000000, .used = 22 },
    .{ .text = "1.000001", .radix = 16, .flags = numeral.NUMERALPF_SINGLE, .bits = 0x3FF0000000000000, .used = 8 },
};

/// A run of 64-bit numbers that look random.
const Random = struct {
    state: u64,

    fn next(random: *Random) u64 {
        random.state ^= random.state << 13;
        random.state ^= random.state >> 7;
        random.state ^= random.state << 17;
        return random.state;
    }
};

fn checkWritten(run: *Run) void {
    for (written_cases) |case| {
        const text = run.format(@bitCast(case.bits), case.radix, case.digits, case.flags);
        if (!run.check(same(text, case.want))) {
            _ = Printf(run.dl, "%s: FAIL writing 0x%016lx in radix %lu: %s\n", .{ COMMAND_NAME, case.bits, @as(u64, case.radix), text });
        }
    }
}

fn checkRead(run: *Run) void {
    for (read_cases) |case| {
        var used: usize = 12345;
        const bits: u64 = @bitCast(run.nb.ParseDouble(case.text.ptr, case.text.len, case.radix, case.flags, &used));
        if (!run.check(bits == case.bits and used == case.used)) {
            @memcpy(run.other[0..case.text.len], case.text);
            run.other[case.text.len] = 0;
            _ = Printf(run.dl, "%s: FAIL reading \"%s\": 0x%016lx, %lu bytes\n", .{ COMMAND_NAME, @as([*:0]const u8, @ptrCast(&run.other)), bits, @as(u64, used) });
        }
    }
}

/// 2^53 + 1, halfway between two doubles, and far below it a digit:
/// past the 38 digits read the first time, past the 800 of the second.
fn checkLong(run: *Run) void {
    const halfway = "9007199254740993.";
    for ([_]usize{ 30, 783, 900 }) |zeros| {
        @memcpy(run.other[0..halfway.len], halfway);
        @memset(run.other[halfway.len..][0..zeros], '0');
        const length = halfway.len + zeros;
        run.other[length] = '1';
        var used: usize = 0;
        const on: u64 = @bitCast(run.nb.ParseDouble(&run.other, length, 10, 0, &used));
        const above: u64 = @bitCast(run.nb.ParseDouble(&run.other, length + 1, 10, 0, &used));
        if (!run.check(on == 0x4340000000000000 and above == 0x4340000000000001 and used == length + 1)) {
            _ = Printf(run.dl, "%s: FAIL reading 2^53 + 1 with %lu zeros: 0x%016lx, 0x%016lx\n", .{ COMMAND_NAME, @as(u64, zeros), on, above });
        }
    }
}

fn checkSingle(run: *Run) void {
    for (written_cases_13) |case| {
        const text = run.format(@bitCast(case.bits), case.radix, case.digits, case.flags);
        if (!run.check(same(text, case.want))) {
            _ = Printf(run.dl, "%s: FAIL writing 0x%016lx in radix %lu, flags 0x%lx: %s\n", .{ COMMAND_NAME, case.bits, @as(u64, case.radix), @as(u64, case.flags), text });
        }
    }
    for (read_cases_13) |case| {
        var used: usize = 12345;
        const bits: u64 = @bitCast(run.nb.ParseDouble(case.text.ptr, case.text.len, case.radix, case.flags, &used));
        if (!run.check(bits == case.bits and used == case.used)) {
            @memcpy(run.other[0..case.text.len], case.text);
            run.other[case.text.len] = 0;
            _ = Printf(run.dl, "%s: FAIL reading \"%s\" as a float: 0x%016lx, %lu bytes\n", .{ COMMAND_NAME, @as([*:0]const u8, @ptrCast(&run.other)), bits, @as(u64, used) });
        }
    }
    // Floats that look random, as few digits as read back as floats, read
    // back as themselves.
    var random: Random = .{ .state = 0x2F6B7A51C3D84E9D };
    var radix: u32 = 2;
    while (radix <= 36) : (radix += 1) {
        const count: u32 = if (radix == 10) 20000 else 300;
        var index: u32 = 0;
        var failed_here: u32 = 0;
        while (index < count) : (index += 1) {
            const float_bits: u32 = @truncate(random.next());
            if (float_bits >> 23 & 0xFF == 0xFF and float_bits & 0x7FFFFF != 0) continue; // NaN
            const value: f32 = @bitCast(float_bits);
            const length = run.nb.FormatDouble(value, radix, 0, minuszero | single, &run.text, run.text.len);
            var used: usize = 0;
            const back: f32 = @floatCast(run.nb.ParseDouble(&run.text, length, radix, numeral.NUMERALPF_SINGLE, &used));
            if (!run.check(@as(u32, @bitCast(back)) == float_bits and used == length)) {
                failed_here += 1;
                if (failed_here <= 3) _ = Printf(run.dl, "%s: FAIL the float 0x%08lx in radix %lu as \"%s\" read back as 0x%08lx\n", .{ COMMAND_NAME, @as(u64, float_bits), @as(u64, radix), @as([*:0]const u8, @ptrCast(&run.text)), @as(u64, @as(u32, @bitCast(back))) });
            }
        }
    }
}

fn checkRoundTrips(run: *Run) void {
    var random: Random = .{ .state = 0x9E3779B97F4A7C15 };
    var radix: u32 = 2;
    while (radix <= 36) : (radix += 1) {
        const count: u32 = if (radix == 10) 20000 else 300;
        var index: u32 = 0;
        var failed_here: u32 = 0;
        while (index < count) : (index += 1) {
            var bits = random.next();
            if (index % 4 == 1) bits = bits & 0x800FFFFFFFFFFFFF | @as(u64, 1023 + bits % 64) << 52;
            if (index % 4 == 3) bits &= 0x800FFFFFFFFFFFFF;
            if (bits >> 52 & 0x7FF == 0x7FF and bits & 0xFFFFFFFFFFFFF != 0) continue; // NaN
            const length = run.nb.FormatDouble(@bitCast(bits), radix, 0, minuszero, &run.text, run.text.len);
            var used: usize = 0;
            const back: u64 = @bitCast(run.nb.ParseDouble(&run.text, length, radix, 0, &used));
            if (!run.check(back == bits and used == length)) {
                failed_here += 1;
                if (failed_here <= 3) _ = Printf(run.dl, "%s: FAIL 0x%016lx in radix %lu as \"%s\" read back as 0x%016lx\n", .{ COMMAND_NAME, bits, @as(u64, radix), @as([*:0]const u8, @ptrCast(&run.text)), back });
            }
        }
    }
}

const Whole = struct { value: u64, radix: u32, flags: u32, want: []const u8 };

/// Whole numbers written, from the host tests.
const whole_cases = [_]Whole{
    .{ .value = 0, .radix = 10, .flags = 0, .want = "0" },
    .{ .value = 35, .radix = 36, .flags = 0, .want = "z" },
    .{ .value = 0xDEADBEEF, .radix = 16, .flags = 0, .want = "deadbeef" },
    .{ .value = 0x100000000, .radix = 10, .flags = 0, .want = "4294967296" },
    .{ .value = 0xFFFFFFFFFFFFFFFF, .radix = 10, .flags = 0, .want = "18446744073709551615" },
    .{ .value = 0xFFFFFFFFFFFFFFFF, .radix = 10, .flags = numeral.NUMERALIF_SIGNED, .want = "-1" },
    .{ .value = 0xFFFFFFFFFFFFFFFF, .radix = 36, .flags = 0, .want = "3w5e11264sgsf" },
    .{ .value = 0x8000000000000000, .radix = 10, .flags = numeral.NUMERALIF_SIGNED, .want = "-9223372036854775808" },
    .{ .value = 0x7FFFFFFFFFFFFFFF, .radix = 10, .flags = numeral.NUMERALIF_SIGNED, .want = "9223372036854775807" },
    .{ .value = 0xFFFFFFFFFFFFFF01, .radix = 16, .flags = numeral.NUMERALIF_SIGNED, .want = "-ff" },
    .{ .value = 9007199254740993, .radix = 10, .flags = 0, .want = "9007199254740993" },
};

/// `value`'s digits in `radix` the slow way, one 64-bit division each,
/// into `run.other`; its NUL-ended start.
fn slowWhole(run: *Run, value: u64, radix: u32, negative: bool) [*:0]const u8 {
    var digits: [64]u8 = undefined;
    var count: usize = 0;
    var left = if (negative) 0 -% value else value;
    while (true) {
        const digit: u8 = @intCast(left % radix);
        digits[count] = if (digit < 10) '0' + digit else 'a' + digit - 10;
        count += 1;
        left /= radix;
        if (left == 0) break;
    }
    var at: usize = 0;
    if (negative) {
        run.other[0] = '-';
        at = 1;
    }
    while (count > 0) {
        count -= 1;
        run.other[at] = digits[count];
        at += 1;
    }
    run.other[at] = 0;
    return @ptrCast(&run.other);
}

fn checkWhole(run: *Run) void {
    for (whole_cases) |case| {
        _ = run.nb.FormatInteger(case.value, case.radix, case.flags, &run.text, run.text.len);
        const text: [*:0]const u8 = @ptrCast(&run.text);
        if (!run.check(same(text, case.want))) {
            _ = Printf(run.dl, "%s: FAIL writing the whole 0x%016lx in radix %lu: %s\n", .{ COMMAND_NAME, case.value, @as(u64, case.radix), text });
        }
    }
    var random: Random = .{ .state = 0x2545F4914F6CDD1D };
    var radix: u32 = 2;
    while (radix <= 36) : (radix += 1) {
        var failed_here: u32 = 0;
        for (0..300) |index| {
            // Every width of number, not only the long ones; half signed.
            const value = random.next() >> @intCast(index % 64);
            const flags: u32 = if (index & 1 != 0) numeral.NUMERALIF_SIGNED else 0;
            const negative = flags != 0 and value >> 63 != 0;
            const length = run.nb.FormatInteger(value, radix, flags, &run.text, run.text.len);
            const want = slowWhole(run, value, radix, negative);
            const text: [*:0]const u8 = @ptrCast(&run.text);
            if (!run.check(length == lengthOf(want) and same(text, want[0..lengthOf(want)]))) {
                failed_here += 1;
                if (failed_here <= 3) _ = Printf(run.dl, "%s: FAIL the whole 0x%016lx in radix %lu as \"%s\", not \"%s\"\n", .{ COMMAND_NAME, value, @as(u64, radix), text, want });
            }
        }
    }
}

fn timed(run: *Run, comptime part: fn (*Run) void, what: [*:0]const u8) void {
    const passed = run.passed;
    const failed = run.failed;
    const start = run.micros();
    part(run);
    const took = run.micros() - start;
    _ = Printf(run.dl, "%s: %lu passed, %lu failed, %lu us\n", .{ what, @as(u64, run.passed - passed), @as(u64, run.failed - failed), took });
}

fn checks(run: *Run) void {
    timed(run, checkWritten, "numbers written");
    timed(run, checkRead, "texts read");
    timed(run, checkLong, "long numbers read");
    timed(run, checkRoundTrips, "numbers written and read back");
    timed(run, checkWhole, "whole numbers written");
    const lib = run.nb.lib();
    if (lib.version > 1 or lib.revision >= single_revision) {
        timed(run, checkSingle, "floats and ties (1.3)");
    } else _ = Printf(run.dl, "floats and ties: not checked, %s is %lu.%lu (1.3 has them)\n", .{ numeral.NUMERALNAME, @as(u64, lib.version), @as(u64, lib.revision) });
    _ = Printf(run.dl, "%s: %lu passed, %lu failed\n", .{ COMMAND_NAME, @as(u64, run.passed), @as(u64, run.failed) });
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [10]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const numeral_lib = sys.OpenLibrary(numeral.NUMERALNAME, 1) orelse {
        _ = Printf(dl, "%s: cannot open %s\n", .{ COMMAND_NAME, numeral.NUMERALNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(numeral_lib);

    const memory = sys.AllocVec(@sizeOf(Run), exec.MEMF_ANY) orelse {
        _ = dl.PrintFault(dos.ERROR_NO_FREE_STORE, COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const run: *Run = @ptrCast(@alignCast(memory));
    run.sys = sys;
    run.dl = dl;
    run.nb = @ptrCast(numeral_lib);
    run.clock = null;
    run.passed = 0;
    run.failed = 0;

    var request: timer.TimeRequest = .{};
    const clock_open = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &request.node, 0) == 0;
    defer if (clock_open) sys.CloseDevice(&request.node);
    if (clock_open) run.clock = @ptrCast(@alignCast(request.node.device.?));

    var good = true;
    if (argv[arg_number] != 0) {
        const radix: ?u32 = if (argv[arg_radix] != 0) @as(*const u32, @ptrFromInt(argv[arg_radix])).* else null;
        const digits: u32 = if (argv[arg_digits] != 0) @as(*const u32, @ptrFromInt(argv[arg_digits])).* else 0;
        var flags: u32 = shortest;
        if (argv[arg_precision] != 0) flags = precision;
        if (argv[arg_fraction] != 0) flags = fraction;
        if (argv[arg_exponent] != 0) flags |= exponent;
        if (argv[arg_noexponent] != 0) flags |= noexponent;
        if (argv[arg_single] != 0) flags |= single;
        if (argv[arg_tieeven] != 0) flags |= tieeven;
        const lib = run.nb.lib();
        if (flags & (single | tieeven) != 0 and lib.version == 1 and lib.revision < single_revision) {
            _ = Printf(dl, "%s: SINGLE and TIEEVEN need %s 1.3\n", .{ COMMAND_NAME, numeral.NUMERALNAME });
            return dos.RETURN_ERROR;
        }
        good = tryNumber(run, @ptrFromInt(argv[arg_number]), radix, digits, flags | minuszero);
    }
    if (argv[arg_check] != 0) checks(run);
    if (argv[arg_number] == 0 and argv[arg_check] == 0) {
        _ = Printf(dl, "%s: a NUMBER or CHECK\n", .{COMMAND_NAME});
        return dos.RETURN_WARN;
    }
    return if (good and run.failed == 0) dos.RETURN_OK else dos.RETURN_ERROR;
}

/// The "$VER:" string, which `Version <file>` looks for. Nothing refers to
/// it, so it needs an export and a section of its own that program.ld KEEPs.
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
