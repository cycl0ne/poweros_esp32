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
//!   else; `readSingle` the same as a float, the float nearest the text
//!   (`NUMERALPF_SINGLE`).
//! - `shortest`: a double as ECMAScript writes it, the fewest digits that
//!   read back as the same double (HTML's "best representation of the
//!   number as a floating-point number").
//! - `decimal`: a double as the fewest digits that read back as it, never
//!   with an exponent - every zero written out -, minus zero `-0`;
//!   `decimalSingle` a float as the fewest digits that read back as the
//!   same float (`NUMERALF_SINGLE`), in the same form: what Zig's `{d}`
//!   wrote for either.
//! - `fixed`: a number with a number of digits after the point;
//!   `fixedSingle` a float as Zig's `{d:.N}` wrote it, its fewest digits
//!   rounded at the last place.
//! - `significant`: a number's first significant digits, a tie to the
//!   even one, as C's `printf` rounds (css's `%g`; `NUMERALF_TIEEVEN`).
//! - `bufPrint`: `std.fmt.bufPrint` with the floats in it written as Zig
//!   wrote them, by the library.
//!
//! The float forms and `significant` ask for numeral.library 1.3's
//! `NUMERALF_SINGLE`, `NUMERALPF_SINGLE` and `NUMERALF_TIEEVEN`, which
//! an older library passes over: a library that builds this in hands
//! the numeral.library its init opened to `usableBase`, which refuses
//! one before 1.3, and a class that has it opened for it checks it with
//! `usable`.

const std = @import("std");
const builtin = @import("builtin");
const sdk = @import("sdk");
const exec = sdk.exec;
const numeral = sdk.numeral;
const NumeralBase = sdk.interface.numeral.NumeralBase;
const ExecBase = sdk.interface.exec.ExecBase;

/// Whether the calls go through numeral.library's jump table: on the
/// machine. On the host numeral's own code is built in.
pub const through_library = builtin.os.tag == .freestanding;

/// numeral.library, opened by the library that builds this in for as
/// long as that is there: set in its init (or its class's), cleared at
/// its expunge. Not used on the host.
pub var base: ?*NumeralBase = null;

/// The revision of numeral.library (version 1) these calls need: 1.3,
/// whose `NUMERALF_SINGLE`, `NUMERALPF_SINGLE` and `NUMERALF_TIEEVEN`
/// the float forms and `significant` ask for.
pub const revision = 3;

/// Whether `lib`, numeral.library as a class's `opens` opened it, is
/// new enough for these calls: version 1 at `revision` at least, or a
/// later version.
pub fn usable(lib: *const exec.Library) bool {
    return lib.version > 1 or lib.revision >= revision;
}

/// `lib`, numeral.library as an init opened it, as the base for these
/// calls, for the init to put in `base`: null - and `lib` closed again -
/// where it is older than `revision`.
pub fn usableBase(sys: *ExecBase, lib: *exec.Library) ?*NumeralBase {
    if (!usable(lib)) {
        sys.CloseLibrary(lib);
        return null;
    }
    return @ptrCast(lib);
}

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
/// once from its digits, a tie to the even one (`NUMERALPF_SINGLE`).
pub fn readSingle(text: []const u8) ?f32 {
    if (text.len == 0) return null;
    var used: usize = 0;
    const value = parseDouble(text, 10, numeral.NUMERALPF_SINGLE, &used);
    if (used != text.len) return null;
    return @floatCast(value);
}

/// The float nearest the number `text` writes (as `read` takes it),
/// `wide` being the double nearest it, as `read` answered: `wide` itself
/// where it is a float - the text then lies far nearer it than halfway
/// to the next -, else the text read again as a float
/// (`NUMERALPF_SINGLE`): rounding the double again goes wrong where it
/// lies just halfway between two floats and the text does not.
pub fn single(wide: f64, text: []const u8) f32 {
    const narrow: f32 = @floatCast(wide);
    if (@as(f64, narrow) == wide) return narrow;
    return @floatCast(parseDouble(text, 10, numeral.NUMERALPF_SINGLE, null));
}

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
    // The library puts a NUL after the text: written aside, so that a
    // room of the text's length is enough.
    var aside: [single_room]u8 = undefined;
    const text = write(value, 0, numeral.NUMERALF_SHORTEST | numeral.NUMERALF_SINGLE | numeral.NUMERALF_NOEXPONENT | numeral.NUMERALF_MINUSZERO, &aside).?;
    if (text.len > room.len) return null;
    @memcpy(room[0..text.len], text);
    return room[0..text.len];
}

/// The room of `decimalSingle`'s longest text, 48 bytes, and the NUL.
const single_room = 49;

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
    var found = if (size == 0) Scientific.lone('0', 0) else Scientific.fewest(size);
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
/// (`NUMERALF_TIEEVEN`) -: d.ddd times 10^`exponent`, its sign aside.
/// `value` finite and not zero.
pub fn significant(value: f64, count: u8) Scientific {
    var room: [32]u8 = undefined;
    return Scientific.ofText(write(@abs(value), count, numeral.NUMERALF_PRECISION | numeral.NUMERALF_EXPONENT | numeral.NUMERALF_TIEEVEN, &room).?);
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

    /// The fewest significant digits that read back as `size`, a float
    /// above zero (`NUMERALF_SINGLE`).
    fn fewest(size: f32) Scientific {
        var room: [32]u8 = undefined;
        return ofText(write(size, 0, numeral.NUMERALF_SHORTEST | numeral.NUMERALF_SINGLE | numeral.NUMERALF_EXPONENT, &room).?);
    }

    /// The digits of a number the library wrote with an exponent,
    /// `d.ddde+x`, its sign aside.
    fn ofText(written: []const u8) Scientific {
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
};

/// Bytes put into a room, counted past it.
const Out = struct {
    room: []u8,
    len: usize = 0,

    fn put(out: *Out, c: u8) void {
        if (out.len < out.room.len) out.room[out.len] = c;
        out.len += 1;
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
