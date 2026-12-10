// SPDX-License-Identifier: MIT
//! numeral.library's calls for the code other modules build in -
//! css.library's and html.library's modules (`css`, `html`),
//! json.library, obj.datatype and svg.datatype -, imported as `numeral`:
//! one source on the machine and on the host.
//!
//! On the machine (`through_library`) a call goes through numeral.library's
//! jump table, to the base the module's library opened in its init and
//! keeps until its expunge (`base`): css.library, html.library and
//! json.library open it themselves and set `base`, obj.datatype and
//! svg.datatype open it as one of the libraries their class needs
//! (`ClassLibrary`'s `opens`) and set `base` before each method. On the
//! host - the modules' tests, htmlcompare, svgcompare -, where no exec
//! stands behind a tool, numeral's own code is built in and called as it
//! is, so both write and read the same digits.
//!
//! Besides the calls themselves (`formatDouble`, `parseDouble`,
//! `formatInteger`), the forms their users need, each from the library's
//! digits:
//!
//! - `read`: a whole text as one decimal number - a sign, digits with a
//!   point among them, an exponent, or `Infinity` -, null for anything
//!   else; `readSingle` the same as a float, the float nearest the text.
//! - `shortest`: a double as ECMAScript writes it, the fewest digits that
//!   read back as the same double (HTML's "best representation of the
//!   number as a floating-point number").
//! - `decimal`: a double as the fewest digits that read back as it, never
//!   with an exponent - every zero written out -, minus zero `-0`;
//!   `decimalSingle` a float as the fewest digits that read back as the
//!   same float, in the same form: what Zig's `{d}` wrote for either.
//! - `fixed`: a number with a number of digits after the point;
//!   `fixedSingle` a float as Zig's `{d:.N}` wrote it.
//! - `significant`: a number's first significant digits, a tie to the
//!   even one, as C's `printf` rounds (css's `%g`).
//! - `bufPrint`: `std.fmt.bufPrint` with the floats in it written as Zig
//!   wrote them, by the library.
//!
//! What the library rounds to a double, `readSingle` rounds once more to
//! a float, and decides the one case that rounding twice gets wrong - a
//! double halfway between two floats - by the text's own digits; the
//! fewest digits of a float are found by asking for one significant digit
//! after another until they read back as the float (`decimalSingle`).

const std = @import("std");
const builtin = @import("builtin");
const sdk = @import("sdk");
const numeral = sdk.numeral;
const NumeralBase = sdk.interface.numeral.NumeralBase;

/// Whether the calls go through numeral.library's jump table: on the
/// machine. On the host numeral's own code is built in.
pub const through_library = builtin.os.tag == .freestanding;

/// numeral.library, opened by the library that builds this in for as
/// long as that is there: set in its init (or its class's), cleared at
/// its expunge. Not used on the host.
pub var base: ?*NumeralBase = null;

/// numeral's own code, on the host.
const own = if (through_library) struct {} else struct {
    const format = @import("format/formatdouble.zig");
    const parse = @import("parse/parsedouble.zig");
    const integer = @import("format/formatinteger.zig");
    /// The calls keep nothing in their base: any will do.
    var unused: @import("numeral_base.zig").NumeralBase = undefined;
};

// --- the calls ---------------------------------------------------------------

/// `FormatDouble`: `value` written into `into`, cut to its room with a
/// NUL; the length the whole text takes, which fitted where it is below
/// `into.len`.
pub fn formatDouble(value: f64, radix: u32, digits: u32, flags: u32, into: []u8) usize {
    if (through_library) return base.?.FormatDouble(value, radix, digits, flags, into.ptr, into.len);
    return own.format.FormatDouble(&own.unused, value, radix, digits, flags, into.ptr, into.len);
}

/// `ParseDouble`: the double nearest the number `text` starts with; NaN,
/// with 0 in `used`, when it starts with none.
pub fn parseDouble(text: []const u8, radix: u32, flags: u32, used: ?*usize) f64 {
    if (through_library) return base.?.ParseDouble(text.ptr, text.len, radix, flags, used);
    return own.parse.ParseDouble(&own.unused, text.ptr, text.len, radix, flags, used);
}

/// `FormatInteger`: a whole number of 64 bits, signed with
/// `NUMERALIF_SIGNED`, written into `into`, cut to its room with a NUL;
/// the length the whole text takes.
pub fn formatInteger(value: u64, radix: u32, flags: u32, into: []u8) usize {
    if (through_library) return base.?.FormatInteger(value, radix, flags, into.ptr, into.len);
    return own.integer.FormatInteger(&own.unused, value, radix, flags, into.ptr, into.len);
}

/// `value` as `formatDouble` writes it with `digits` and `flags`, in
/// `room`; null when it does not fit.
pub fn write(value: f64, digits: u32, flags: u32, room: []u8) ?[]const u8 {
    const length = formatDouble(value, 10, digits, flags, room);
    if (length >= room.len) return null;
    return room[0..length];
}

// --- reading -----------------------------------------------------------------

/// `text`, all of it, as a decimal number - an optional sign, digits with
/// or without a point among them, an exponent after `e` or `E`, or
/// `Infinity` -, the double nearest it; null for an empty text or one
/// with anything else in it. Past the largest double it is an infinity,
/// below half the smallest a zero.
pub fn read(text: []const u8) ?f64 {
    if (text.len == 0) return null;
    var used: usize = 0;
    const value = parseDouble(text, 10, 0, &used);
    if (used != text.len) return null;
    return value;
}

/// `text`, all of it, as `read` takes it, the float nearest it: rounded
/// once, a tie to the even one.
pub fn readSingle(text: []const u8) ?f32 {
    return single(read(text) orelse return null, text);
}

/// The float nearest the number `text` writes (as `read` takes it),
/// `wide` being the double nearest it, as `read` answered. Rounding the
/// double again is right but where the double lies exactly halfway
/// between two floats and the text does not: then the text's digits say
/// which way.
pub fn single(wide: f64, text: []const u8) f32 {
    const narrow: f32 = @floatCast(wide);
    const halfway = halfwayOf(wide) orelse return narrow;
    const below: f32 = @floatCast(halfway[0]);
    const above: f32 = if (halfway[1] > std.math.floatMax(f32)) std.math.inf(f32) else @floatCast(halfway[1]);
    return switch (compareText(text, @abs(wide))) {
        .lt => if (wide < 0) -below else below,
        .gt => if (wide < 0) -above else above,
        .eq => narrow,
    };
}

/// The two floats `wide` lies halfway between, in its size - the one above
/// the largest float being 2^128 -; null when it does not.
fn halfwayOf(wide: f64) ?[2]f64 {
    const size = @abs(wide);
    if (!std.math.isFinite(size) or size == 0) return null;
    // The float nearest, toward zero.
    var low: f32 = @floatCast(@min(size, std.math.floatMax(f32)));
    if (@as(f64, low) > size) low = std.math.nextAfter(f32, low, 0);
    if (@as(f64, low) == size) return null;
    const next = std.math.nextAfter(f32, low, std.math.inf(f32));
    const high: f64 = if (std.math.isInf(next)) 0x1p128 else next;
    // Exact: both have 24 bits, and their halves fit a double's 53.
    if ((@as(f64, low) + high) / 2 != size) return null;
    return .{ low, high };
}

/// How the number `text` writes (as `read` takes it) stands to `value`,
/// a double halfway between two floats, both without their sign: by
/// their decimal digits, every one of `value`'s (`exactText`).
fn compareText(text: []const u8, value: f64) std.math.Order {
    var room: [exact_room]u8 = undefined;
    const exact = exactText(value, &room) orelse return .eq;
    var a = Digits.ofText(text);
    var b = Digits.ofText(exact);
    a.trim();
    b.trim();
    if (a.count == 0 or b.count == 0) return std.math.order(a.count, b.count);
    if (a.point != b.point) return std.math.order(a.point, b.point);
    var at: usize = 0;
    while (at < @max(a.count, b.count)) : (at += 1) {
        const x = a.digit(at);
        const y = b.digit(at);
        if (x != y) return std.math.order(x, y);
    }
    return .eq;
}

/// The room `exactText` needs: the 113 digits of the longest double
/// halfway between two floats (below 2^25 * 5^150) and its exponent.
const exact_room = 128;

/// Every decimal digit of `value`, a double halfway between two floats,
/// and the power of ten after them - `<digits>` or `<digits>e-<n>`, as
/// `Digits.ofText` reads them -, worked out here: below 2^-109 such a
/// double has more than the `numeral.NUMERAL_MAXDIGITS` the library
/// writes. A mantissa m times 2^-n is m times 5^n over 10^n. Null where
/// they do not fit `room`, which no such double needs.
fn exactText(value: f64, room: *[exact_room]u8) ?[]const u8 {
    const bits: u64 = @bitCast(@abs(value));
    const exponent_bits: i32 = @intCast(bits >> 52);
    var mantissa = bits & ((1 << 52) - 1);
    var exponent: i32 = exponent_bits - 1075;
    if (exponent_bits == 0) exponent = -1074 else mantissa |= 1 << 52;
    if (mantissa == 0) {
        room[0] = '0';
        return room[0..1];
    }
    const zeros: u6 = @intCast(@ctz(mantissa));
    mantissa >>= zeros;
    exponent += zeros;
    // The digits, the lowest first, multiplied by 5 (or 2) once for each
    // power of two below (above) 1.
    var digits: [exact_room]u8 = undefined;
    var count: usize = 0;
    while (mantissa > 0) : (mantissa /= 10) {
        digits[count] = @intCast(mantissa % 10);
        count += 1;
    }
    const factor: u32 = if (exponent < 0) 5 else 2;
    var times = @abs(exponent);
    while (times > 0) : (times -= 1) {
        var carry: u32 = 0;
        for (digits[0..count]) |*digit| {
            const product = @as(u32, digit.*) * factor + carry;
            digit.* = @intCast(product % 10);
            carry = product / 10;
        }
        if (carry == 0) continue;
        if (count == digits.len) return null;
        digits[count] = @intCast(carry);
        count += 1;
    }
    var out = Out{ .room = room };
    var at = count;
    while (at > 0) {
        at -= 1;
        out.put('0' + digits[at]);
    }
    if (exponent < 0) {
        var power: [8]u8 = undefined;
        out.text(std.fmt.bufPrint(&power, "e-{d}", .{-exponent}) catch return null);
    }
    return out.done();
}

/// A decimal number's significant digits as written: 0.`digits` times
/// 10^`point`.
const Digits = struct {
    text: []const u8 = "",
    /// Where in `text` each digit is: the digits are the text's bytes
    /// from `first` on, a point passed over.
    first: usize = 0,
    count: usize = 0,
    point: i64 = 0,
    /// The index in `text` of the point; past the digits for none.
    dot: usize = 0,

    /// The digits of a text `read` takes, or the library wrote: a sign,
    /// digits and a point, an exponent.
    fn ofText(written: []const u8) Digits {
        var d = Digits{ .text = written };
        var at: usize = 0;
        if (at < written.len and (written[at] == '+' or written[at] == '-')) at += 1;
        // Leading zeros, before and after the point, are no digits.
        var point: i64 = 0;
        var seen_point = false;
        while (at < written.len) : (at += 1) {
            if (written[at] == '0') {
                if (seen_point) point -= 1;
            } else if (written[at] == '.' and !seen_point) {
                seen_point = true;
            } else break;
        }
        d.first = at;
        d.dot = written.len;
        while (at < written.len) : (at += 1) {
            const c = written[at];
            if (c >= '0' and c <= '9') {
                d.count += 1;
                if (!seen_point) point += 1;
            } else if (c == '.' and !seen_point) {
                seen_point = true;
                d.dot = at;
            } else break;
        }
        if (at < written.len and (written[at] == 'e' or written[at] == 'E')) {
            at += 1;
            var negative = false;
            if (at < written.len and (written[at] == '+' or written[at] == '-')) {
                negative = written[at] == '-';
                at += 1;
            }
            var exponent: i64 = 0;
            while (at < written.len and written[at] >= '0' and written[at] <= '9') : (at += 1) {
                exponent = @min(exponent * 10 + (written[at] - '0'), 1 << 40);
            }
            point += if (negative) -exponent else exponent;
        }
        if (d.count == 0) point = 0;
        d.point = point;
        return d;
    }

    /// Digit `n`, '0' past the last.
    fn digit(d: *const Digits, n: usize) u8 {
        if (n >= d.count) return '0';
        const index = d.first + n + @intFromBool(d.dot < d.first + n + 1);
        return d.text[index];
    }

    /// The zeros at the end taken off.
    fn trim(d: *Digits) void {
        while (d.count > 0 and d.digit(d.count - 1) == '0') d.count -= 1;
        if (d.count == 0) d.point = 0;
    }
};

// --- writing -----------------------------------------------------------------

/// The room `shortest` needs: `-0.0000012345678901234567` and the NUL
/// the library puts after it.
pub const shortest_room = 26;

/// A double as ECMAScript writes it: the fewest digits that read back as
/// it, plainly from 10^-6 up to 10^21, with an exponent outside
/// (`1e+21`, `1.5e-7`); minus zero `0`, `NaN`, `Infinity`.
pub fn shortest(value: f64, room: *[shortest_room]u8) []const u8 {
    return write(value, 0, numeral.NUMERALF_SHORTEST, room).?;
}

/// A double as the fewest digits that read back as it, never with an
/// exponent - every zero written out -, minus zero `-0`; `nan`, `inf`
/// and `-inf`: as Zig's `{d}` writes a double. Null where it does not
/// fit `room` (the longest is 327 bytes).
pub fn decimal(value: f64, room: []u8) ?[]const u8 {
    if (!std.math.isFinite(value)) return special(std.math.isNan(value), std.math.signbit(value), room);
    return write(value, 0, numeral.NUMERALF_SHORTEST | numeral.NUMERALF_NOEXPONENT | numeral.NUMERALF_MINUSZERO, room);
}

/// A number with `places` digits after the point - none, and no point,
/// for 0 -, a tie rounded away from zero, never an exponent; null where
/// it does not fit `room`.
pub fn fixed(value: f64, places: u32, room: []u8) ?[]const u8 {
    return write(value, places, numeral.NUMERALF_FRACTION, room);
}

/// `nan`, `inf` or `-inf`, as Zig writes them.
fn special(nan: bool, negative: bool, room: []u8) ?[]const u8 {
    const word: []const u8 = if (nan) (if (negative) "-nan" else "nan") else if (negative) "-inf" else "inf";
    if (word.len > room.len) return null;
    @memcpy(room[0..word.len], word);
    return room[0..word.len];
}

/// A float as the fewest digits that read back as the same float - the
/// nearest such, a tie to the even one -, never with an exponent, minus
/// zero `-0`; `nan`, `inf` and `-inf`: as Zig's `{d}` writes a float.
/// Null where it does not fit `room` (the longest is 48 bytes).
pub fn decimalSingle(value: f32, room: []u8) ?[]const u8 {
    if (!std.math.isFinite(value)) return special(std.math.isNan(value), std.math.signbit(value), room);
    var out = Out{ .room = room };
    if (std.math.signbit(value)) out.put('-');
    const size = @abs(value);
    if (size == 0) {
        out.put('0');
        return out.done();
    }
    const found = fewest(size);
    out.plain(found.digits[0..found.count], found.exponent);
    return out.done();
}

/// A float with `places` digits after the point - none, and no point,
/// for 0 -, as Zig's `{d:.N}` writes a float: its fewest digits
/// (`decimalSingle`'s) rounded at the last place, a 5 after it up; minus
/// zero and what rounds to zero below it with its minus. Null where it
/// does not fit `room`.
pub fn fixedSingle(value: f32, places: u32, room: []u8) ?[]const u8 {
    if (!std.math.isFinite(value)) return special(std.math.isNan(value), std.math.signbit(value), room);
    var out = Out{ .room = room };
    if (std.math.signbit(value)) out.put('-');
    const size = @abs(value);
    var found = if (size == 0) Scientific.lone('0', 0) else fewest(size);
    // The digits kept: those down to the last place.
    const kept: i64 = @as(i64, found.exponent) + 1 + places;
    if (kept < found.count) {
        const first_dropped: u8 = if (kept < 0) '0' else found.digits[@intCast(kept)];
        if (kept <= 0) {
            found = if (first_dropped >= '5') Scientific.lone('1', -@as(i32, @intCast(places))) else Scientific.lone('0', 0);
        } else {
            found.count = @intCast(kept);
            if (first_dropped >= '5') found = found.up();
        }
    }
    out.places(found.digits[0..found.count], found.exponent, places);
    return out.done();
}

/// `std.fmt.bufPrint`, the floats in it written by numeral.library as
/// Zig's own writing wrote them: `{d}` of a float or a double
/// (`decimalSingle`, `decimal`), `{d:.N}` of a float (`fixedSingle`).
/// Everything else - texts (`{s}`), whole numbers, `{{` and `}}` - as
/// std writes it. Null where it does not fit `room`.
pub fn bufPrint(room: []u8, comptime format: []const u8, args: anytype) ?[]const u8 {
    var out = Out{ .room = room };
    comptime var at: usize = 0;
    inline for (args) |arg| {
        const open = comptime placeholder(format, at);
        if (open == format.len) @compileError("more arguments than placeholders in \"" ++ format ++ "\"");
        const close = comptime std.mem.indexOfScalarPos(u8, format, open, '}').?;
        out.text(comptime unescaped(format[at..open]));
        out.value(format[open + 1 .. close], arg);
        at = close + 1;
    }
    if (comptime placeholder(format, at) != format.len) @compileError("more placeholders than arguments in \"" ++ format ++ "\"");
    out.text(comptime unescaped(format[at..]));
    return out.done();
}

/// Where `format`'s next placeholder starts from `from`, past `{{`; its
/// length for none.
fn placeholder(comptime format: []const u8, comptime from: usize) usize {
    var i = from;
    while (i < format.len) : (i += 1) {
        if (format[i] != '{' and format[i] != '}') continue;
        if (i + 1 < format.len and format[i + 1] == format[i]) {
            i += 1;
            continue;
        }
        if (format[i] == '{') return i;
    }
    return format.len;
}

/// `text` with its `{{` and `}}` single.
fn unescaped(comptime text: []const u8) []const u8 {
    comptime {
        var made: []const u8 = "";
        var i = 0;
        while (i < text.len) : (i += 1) {
            made = made ++ text[i..][0..1];
            if ((text[i] == '{' or text[i] == '}') and i + 1 < text.len and text[i + 1] == text[i]) i += 1;
        }
        return made;
    }
}

/// `value`'s first `count` significant digits (1 to 17) rounded once
/// from its exact value, a tie to the even one - as C's `printf` rounds
/// -: d.ddd times 10^`exponent`, its sign aside. `value` finite and not
/// zero.
pub fn significant(value: f64, count: u8) Scientific {
    const nearest = Scientific.of(@abs(value), count);
    // The library rounds a tie away from zero.
    if (tieAt(value, count) and !nearest.even()) return nearest.down();
    return nearest;
}

/// A number's significant digits: d.ddd times 10^`exponent`.
pub const Scientific = struct {
    digits: [17]u8 = undefined,
    count: u8 = 0,
    exponent: i32 = 0,

    /// One digit times 10^`exponent`.
    fn lone(digit: u8, exponent: i32) Scientific {
        var s = Scientific{ .count = 1, .exponent = exponent };
        s.digits[0] = digit;
        return s;
    }

    /// `count` significant digits of `value`, rounded once, a tie away
    /// from zero.
    fn of(value: f64, count: u8) Scientific {
        var room: [32]u8 = undefined;
        const written = write(value, count, numeral.NUMERALF_PRECISION | numeral.NUMERALF_EXPONENT, &room).?;
        var s = Scientific{};
        var at: usize = 0;
        while (at < written.len and written[at] != 'e') : (at += 1) {
            if (written[at] == '.') continue;
            s.digits[s.count] = written[at];
            s.count += 1;
        }
        s.exponent = std.fmt.parseInt(i32, written[at + 1 ..], 10) catch 0;
        return s;
    }

    /// One more in the last digit, carried.
    fn up(s: Scientific) Scientific {
        var next = s;
        var at: usize = next.count;
        while (at > 0) {
            at -= 1;
            if (next.digits[at] != '9') {
                next.digits[at] += 1;
                return next;
            }
            next.digits[at] = '0';
        }
        // All nines: a 1, a power of ten higher.
        next.digits[0] = '1';
        next.exponent += 1;
        return next;
    }

    /// One less in the last digit; the digits stay as many.
    fn down(s: Scientific) Scientific {
        var next = s;
        var at: usize = next.count;
        while (at > 0) {
            at -= 1;
            if (next.digits[at] != '0') {
                next.digits[at] -= 1;
                break;
            }
            next.digits[at] = '9';
        }
        if (next.digits[0] == '0') {
            // 1000 less one: 9999 of a power of ten lower, one digit fewer
            // kept as many by a 9 more.
            std.mem.copyForwards(u8, next.digits[0 .. next.count - 1], next.digits[1..next.count]);
            next.digits[next.count - 1] = '9';
            next.exponent -= 1;
        }
        return next;
    }

    /// The float the digits read as.
    fn single(s: *const Scientific) f32 {
        var room: [32]u8 = undefined;
        room[0] = s.digits[0];
        room[1] = '.';
        @memcpy(room[2..][0 .. s.count - 1], s.digits[1..s.count]);
        const written = std.fmt.bufPrint(room[s.count + 1 ..], "e{d}", .{s.exponent}) catch unreachable;
        return readSingle(room[0 .. s.count + 1 + written.len]).?;
    }

    fn even(s: *const Scientific) bool {
        return (s.digits[s.count - 1] - '0') % 2 == 0;
    }
};

/// The fewest significant digits that read back as `size`, a float above
/// zero: one, two, ... of its exact value, rounded, until they do - nine
/// always do. Where the value lies just halfway between two such, the
/// even one; at a power of two, whose float below is nearer than the one
/// above, the digits above where those below are too far.
fn fewest(size: f32) Scientific {
    const value: f64 = size;
    var count: u8 = 1;
    while (count < 9) : (count += 1) {
        var nearest = Scientific.of(value, count);
        var other: ?Scientific = null;
        if (tieAt(value, count)) {
            // Rounded away from zero; the even one first.
            const toward = nearest.down();
            if (nearest.even()) {
                other = toward;
            } else {
                other = nearest;
                nearest = toward;
            }
        }
        const back = nearest.single();
        if (back == size) return nearest;
        if (other) |o| {
            if (o.single() == size) return o;
        }
        if (@as(u32, @bitCast(size)) & 0x7FFFFF == 0 and back < size) {
            const above = nearest.up();
            if (above.single() == size) return above;
        }
    }
    return Scientific.of(value, 9);
}

/// Whether `value`'s exact digits are `count` and a 5 after them, so
/// that it lies just halfway between two numbers of `count` significant
/// digits.
fn tieAt(value: f64, count: u32) bool {
    const bits: u64 = @bitCast(@abs(value));
    const exponent_bits: i32 = @intCast(bits >> 52);
    var mantissa = bits & ((1 << 52) - 1);
    var exponent: i32 = exponent_bits - 1075;
    if (exponent_bits == 0) exponent = -1074 else mantissa |= 1 << 52;
    if (mantissa == 0) return false;
    const zeros: u6 = @intCast(@ctz(mantissa));
    mantissa >>= zeros;
    exponent += zeros;
    // The digits before the zeros the value ends in, no more than `count`
    // and the 5: below 1, mantissa * 2^exponent is mantissa *
    // 5^-exponent / 10^-exponent; a whole number, an odd mantissa times
    // 2^exponent, ends in a 5 after its zeros only where the mantissa
    // holds 5^exponent - each 2 a 10 with one -, and is mantissa /
    // 5^exponent times 10^exponent.
    var limit: u128 = 1;
    for (0..count + 1) |_| limit *= 10;
    var product: u128 = mantissa;
    if (exponent > 0) {
        // An odd mantissa below 2^53 holds 5 no more than 22 times.
        if (exponent > 22) return false;
        var fives: u64 = 1;
        for (0..@intCast(exponent)) |_| fives *= 5;
        if (mantissa % fives != 0) return false;
        product = mantissa / fives;
    }
    if (product >= limit) return false;
    var left = @max(-exponent, 0);
    while (left > 0) : (left -= 1) {
        product *= 5;
        if (product >= limit) return false;
    }
    if (product % 10 != 5) return false;
    var length: u32 = 0;
    while (product > 0) : (product /= 10) length += 1;
    return length == count + 1;
}

/// Bytes put into a room, counted past it.
const Out = struct {
    room: []u8,
    len: usize = 0,

    fn put(out: *Out, c: u8) void {
        if (out.len < out.room.len) out.room[out.len] = c;
        out.len += 1;
    }

    fn zeros(out: *Out, n: i64) void {
        var left = n;
        while (left > 0) : (left -= 1) out.put('0');
    }

    /// Digits d.ddd times 10^`exponent`, without an exponent.
    fn plain(out: *Out, digits: []const u8, exponent: i32) void {
        const whole: i64 = @as(i64, exponent) + 1;
        if (whole <= 0) {
            out.put('0');
            out.put('.');
            out.zeros(-whole);
            for (digits) |c| out.put(c);
            return;
        }
        for (digits, 0..) |c, i| {
            if (i == whole) out.put('.');
            out.put(c);
        }
        out.zeros(whole - @as(i64, @intCast(digits.len)));
    }

    /// Digits d.ddd times 10^`exponent` with `count` digits after the
    /// point, none and no point for 0; those past the digits zeros.
    fn places(out: *Out, digits: []const u8, exponent: i32, count: u32) void {
        var place: i64 = @max(exponent, 0);
        while (place >= -@as(i64, count)) : (place -= 1) {
            if (place == -1) out.put('.');
            const index = @as(i64, exponent) - place;
            out.put(if (index >= 0 and index < digits.len) digits[@intCast(index)] else '0');
        }
    }

    fn text(out: *Out, part: []const u8) void {
        for (part) |c| out.put(c);
    }

    /// `arg` as `bufPrint`'s placeholder `{spec}` has it.
    fn value(out: *Out, comptime spec: []const u8, arg: anytype) void {
        const T = @TypeOf(arg);
        if (T == f32 or T == f64) {
            // The longest: a double's every digit, 327 bytes.
            var digits: [330]u8 = undefined;
            if (comptime std.mem.eql(u8, spec, "d")) {
                out.text((if (T == f32) decimalSingle(arg, &digits) else decimal(arg, &digits)).?);
            } else if (comptime T == f32 and std.mem.startsWith(u8, spec, "d:.")) {
                const count = comptime std.fmt.parseInt(u32, spec[3..], 10) catch unreachable;
                out.text(fixedSingle(arg, count, &digits).?);
            } else @compileError("a " ++ @typeName(T) ++ "'s {" ++ spec ++ "}");
        } else if (comptime std.mem.eql(u8, spec, "s")) {
            out.text(arg);
        } else {
            var digits: [64]u8 = undefined;
            out.text(std.fmt.bufPrint(&digits, "{" ++ spec ++ "}", .{arg}) catch unreachable);
        }
    }

    fn done(out: *const Out) ?[]const u8 {
        if (out.len > out.room.len) return null;
        return out.room[0..out.len];
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

test {
    _ = @import("tests/numbers.zig");
    // numeral.library's own, made from its ROM tag: its files are this
    // module's on the host, and a file is in one module.
    _ = @import("tests/format.zig");
    _ = @import("tests/parse.zig");
}
