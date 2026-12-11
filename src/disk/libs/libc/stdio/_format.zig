// SPDX-License-Identifier: MIT
//! printf's formats made into text: what `libc_print_stream` and
//! `libc_print_buffer` have in common.
//!
//! `format` walks a format string once. What stands between two
//! directives goes out as it is; a directive - `%`, flags, a width, a
//! precision, a length, a conversion - is read, its argument asked of
//! the caller's `Arguments` with the kind the directive names, and the
//! text for it made. Arguments are asked for in the order the format
//! names them, a `*` before the value it pads.
//!
//! **The text goes into a `Sink`**: a pair of functions that take
//! bytes, and a count of all the bytes the text has, taken or not. A
//! buffer that is full still counts; a stream that failed stops the
//! walk. Padding is handed over as "this byte so many times", so a
//! width of a million costs a buffer nothing. A text that would be
//! longer than an `int` counts (INT_MAX) is cut there and marked.
//!
//! **Numbers.** Whole numbers are made in a buffer of their digits.
//! Floating-point numbers are printed from their exact decimal value
//! (`_decimal.zig`), rounded where the precision cuts it, so every
//! digit is the true one whatever the precision; digits beyond the
//! last one a double has are zeros handed over as padding. `%a` reads
//! the bits themselves. Nothing here allocates, and nothing calls
//! itself.
//!
//! **Wide characters** (`%lc`, `%ls`; 1.1) go out as their UTF-8. A
//! width and a precision count bytes, as C has it, and a precision
//! never cuts a character in two. A number that is no character stops
//! the walk and marks the sink `illegal`.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Decimal = @import("_decimal.zig").Decimal;
const _wide = @import("../wchar/_wide.zig");

/// Where a format's text goes, and how long it is.
pub const Sink = struct {
    /// Takes bytes of the text.
    write: *const fn (sink: *Sink, bytes: []const u8) void,
    /// Takes one byte `count` times.
    repeat: *const fn (sink: *Sink, byte: u8, count: usize) void,
    /// How many bytes the text has so far, whether the sink kept them
    /// or not.
    count: usize = 0,
    /// The text would have been longer than INT_MAX bytes: what came
    /// after was dropped.
    overflow: bool = false,
    /// The sink could not take bytes: set by its own functions.
    failed: bool = false,
    /// A wide character to be written is none (1.1): what came after
    /// was dropped.
    illegal: bool = false,

    /// The longest text there is: what an `int` can say.
    pub const limit: usize = std.math.maxInt(c_int);

    /// Whether `more` bytes may still go in; counts them when they may.
    fn admit(sink: *Sink, more: usize) bool {
        if (sink.overflow or sink.failed or sink.illegal) return false;
        if (more > limit - sink.count) {
            sink.overflow = true;
            return false;
        }
        sink.count += more;
        return true;
    }

    /// Bytes of the text.
    pub fn text(sink: *Sink, bytes: []const u8) void {
        if (bytes.len != 0 and sink.admit(bytes.len)) sink.write(sink, bytes);
    }

    /// One byte of the text.
    pub fn byte(sink: *Sink, one: u8) void {
        const bytes = [1]u8{one};
        sink.text(&bytes);
    }

    /// One byte `count` times.
    pub fn fill(sink: *Sink, one: u8, count: usize) void {
        if (count != 0 and sink.admit(count)) sink.repeat(sink, one, count);
    }

    /// Whether nothing more will be taken.
    pub fn stopped(sink: *const Sink) bool {
        return sink.overflow or sink.failed or sink.illegal;
    }
};

/// What a directive's length modifier says of its argument.
const Length = enum {
    /// `hh`: a `char`, handed over as an `int`.
    char,
    /// `h`: a `short`, handed over as an `int`.
    short,
    /// None: an `int` or a `double`.
    plain,
    /// `l`, `ll`, `j`, `z`, `t`: 64 bits.
    long,
    /// `L`: a `long double`.
    long_double,
};

/// A directive, read.
const Spec = struct {
    /// `-`: the text at the field's left, spaces after it.
    left: bool = false,
    /// `+`: a sign on a number that is not negative, too.
    plus: bool = false,
    /// ` `: a space where a sign would stand.
    space: bool = false,
    /// `#`: `0x`, a leading `0`, a decimal point kept, zeros kept.
    alternate: bool = false,
    /// `0`: the field filled with zeros after the sign.
    zero: bool = false,
    /// The fewest bytes the field has.
    width: usize = 0,
    /// The precision, when the directive names one.
    precision: ?usize = null,
    length: Length = .plain,
};

/// The largest width or precision kept: past INT_MAX, so that it stops
/// the text as too long, and far from where sums of lengths overflow.
const number_max: usize = 1 << 32;

/// The text a format makes, written into `sink`. Each argument is asked
/// of `arguments` once, in the format's order.
pub fn format(sink: *Sink, text: [*:0]const u8, arguments: *libc.Arguments) void {
    var at: usize = 0;
    while (!sink.stopped()) {
        const run = at;
        while (text[at] != 0 and text[at] != '%') at += 1;
        sink.text(text[run..at]);
        if (text[at] == 0) return;
        const start = at;
        at += 1;

        var spec = Spec{};
        flags: while (true) : (at += 1) {
            switch (text[at]) {
                '-' => spec.left = true,
                '+' => spec.plus = true,
                ' ' => spec.space = true,
                '#' => spec.alternate = true,
                '0' => spec.zero = true,
                else => break :flags,
            }
        }
        if (text[at] == '*') {
            at += 1;
            const width: i32 = @truncate(next(arguments, libc.ARG_INT).integer);
            if (width < 0) spec.left = true;
            spec.width = @abs(width);
        } else {
            spec.width = number(text, &at);
        }
        if (text[at] == '.') {
            at += 1;
            if (text[at] == '*') {
                at += 1;
                const precision: i32 = @truncate(next(arguments, libc.ARG_INT).integer);
                spec.precision = if (precision < 0) null else @intCast(precision);
            } else {
                spec.precision = number(text, &at);
            }
        }
        switch (text[at]) {
            'h' => {
                at += 1;
                spec.length = .short;
                if (text[at] == 'h') {
                    at += 1;
                    spec.length = .char;
                }
            },
            'l' => {
                at += 1;
                spec.length = .long;
                if (text[at] == 'l') at += 1;
            },
            'j', 'z', 't' => {
                at += 1;
                spec.length = .long;
            },
            'L' => {
                at += 1;
                spec.length = .long_double;
            },
            else => {},
        }

        const conversion = text[at];
        switch (conversion) {
            'd', 'i' => {
                const value = signedOf(arguments, spec.length);
                const sign: []const u8 = if (value < 0) "-" else if (spec.plus) "+" else if (spec.space) " " else "";
                whole(sink, spec, @abs(value), sign, 10, false);
            },
            'u' => whole(sink, spec, unsignedOf(arguments, spec.length), "", 10, false),
            'o' => whole(sink, spec, unsignedOf(arguments, spec.length), "", 8, false),
            'x' => whole(sink, spec, unsignedOf(arguments, spec.length), "", 16, false),
            'X' => whole(sink, spec, unsignedOf(arguments, spec.length), "", 16, true),
            'c' => if (spec.length == .long) {
                var bytes: [4]u8 = undefined;
                const length = _wide.encode(@truncate(next(arguments, libc.ARG_INT).unsigned), &bytes);
                if (length == 0) {
                    sink.illegal = true;
                    return;
                }
                field(sink, spec, "", 0, bytes[0..length], false);
            } else {
                const one = [1]u8{@truncate(next(arguments, libc.ARG_INT).unsigned)};
                field(sink, spec, "", 0, &one, false);
            },
            's' => if (spec.length == .long) {
                wideString(sink, spec, @ptrCast(@alignCast(next(arguments, libc.ARG_POINTER).pointer)));
            } else {
                const pointer: ?[*]const u8 = @ptrCast(next(arguments, libc.ARG_POINTER).pointer);
                const string: [*]const u8 = pointer orelse "(null)";
                const most = spec.precision orelse std.math.maxInt(usize);
                var length: usize = 0;
                while (length < most and string[length] != 0) length += 1;
                field(sink, spec, "", 0, string[0..length], false);
            },
            'p' => {
                const address = @intFromPtr(next(arguments, libc.ARG_POINTER).pointer);
                if (address == 0) {
                    field(sink, spec, "", 0, "(nil)", false);
                } else {
                    spec.alternate = true;
                    whole(sink, spec, address, "", 16, false);
                }
            },
            'n' => store(next(arguments, libc.ARG_POINTER).pointer, spec.length, sink.count),
            'e', 'E', 'f', 'F', 'g', 'G', 'a', 'A' => {
                const kind = if (spec.length == .long_double) libc.ARG_LONG_DOUBLE else libc.ARG_DOUBLE;
                floating(sink, spec, next(arguments, kind).number, conversion);
            },
            '%' => sink.byte('%'),
            // The format ends inside a directive: what stands of it.
            0 => {
                sink.text(text[start..at]);
                return;
            },
            // No conversion C knows: the directive as it stands, and no
            // argument asked for it.
            else => sink.text(text[start .. at + 1]),
        }
        at += 1;
    }
}

/// The next argument, asked for as `kind`.
fn next(arguments: *libc.Arguments, kind: c_int) libc.Value {
    var value: libc.Value = .{ .unsigned = 0 };
    arguments.next(arguments, kind, &value);
    return value;
}

/// A decimal number in the format, read; 0 when none stands there.
fn number(text: [*:0]const u8, at: *usize) usize {
    var value: usize = 0;
    while (text[at.*] >= '0' and text[at.*] <= '9') : (at.* += 1) {
        value = @min(value * 10 + (text[at.*] - '0'), number_max);
    }
    return value;
}

/// The next argument as a signed whole number of the length named: an
/// `int` is asked for and cut to a `char` or a `short` where `hh` or
/// `h` says so, as C has the callee do it.
fn signedOf(arguments: *libc.Arguments, length: Length) i64 {
    return switch (length) {
        .char => @as(i8, @truncate(next(arguments, libc.ARG_INT).integer)),
        .short => @as(i16, @truncate(next(arguments, libc.ARG_INT).integer)),
        .plain => @as(i32, @truncate(next(arguments, libc.ARG_INT).integer)),
        .long, .long_double => next(arguments, libc.ARG_LONG).integer,
    };
}

/// The next argument as an unsigned whole number of the length named.
fn unsignedOf(arguments: *libc.Arguments, length: Length) u64 {
    return switch (length) {
        .char => @as(u8, @truncate(next(arguments, libc.ARG_UINT).unsigned)),
        .short => @as(u16, @truncate(next(arguments, libc.ARG_UINT).unsigned)),
        .plain => @as(u32, @truncate(next(arguments, libc.ARG_UINT).unsigned)),
        .long, .long_double => next(arguments, libc.ARG_ULONG).unsigned,
    };
}

/// `%n`: the count so far stored where the argument points, in the type
/// the length names. A null pointer gets nothing.
fn store(pointer: ?*anyopaque, length: Length, count: usize) void {
    const where = pointer orelse return;
    switch (length) {
        .char => @as(*align(1) i8, @ptrCast(where)).* = @truncate(@as(i64, @intCast(count))),
        .short => @as(*align(1) i16, @ptrCast(where)).* = @truncate(@as(i64, @intCast(count))),
        .plain => @as(*align(1) c_int, @ptrCast(where)).* = @intCast(count),
        .long, .long_double => @as(*align(1) i64, @ptrCast(where)).* = @intCast(count),
    }
}

/// A field: its text, made of a prefix (a sign, `0x`), zeros and a
/// body, and around it what fills the width - spaces before it, zeros
/// after the prefix (`zero_pad`), or spaces after it (`-`).
fn field(sink: *Sink, spec: Spec, prefix: []const u8, zeros: usize, body: []const u8, zero_pad: bool) void {
    const pad = spec.width -| (prefix.len + zeros + body.len);
    if (!spec.left and !zero_pad) sink.fill(' ', pad);
    sink.text(prefix);
    if (!spec.left and zero_pad) sink.fill('0', pad);
    sink.fill('0', zeros);
    sink.text(body);
    if (spec.left) sink.fill(' ', pad);
}

/// `%ls`: a wide string's field, each character as its UTF-8 - as many
/// whole characters as the precision's bytes hold. A null string is
/// written `(null)`.
fn wideString(sink: *Sink, spec: Spec, pointer: ?[*:0]const libc.wchar_t) void {
    const string = pointer orelse return field(sink, spec, "", 0, "(null)"[0..@min(6, spec.precision orelse 6)], false);
    const most = spec.precision orelse std.math.maxInt(usize);
    var bytes: [4]u8 = undefined;
    // How many characters go out, and how many bytes they are.
    var count: usize = 0;
    var length: usize = 0;
    while (length < most and string[count] != 0) : (count += 1) {
        const one = _wide.encode(string[count], &bytes);
        if (one == 0) {
            sink.illegal = true;
            return;
        }
        if (one > most - length) break;
        length += one;
    }
    const pad = spec.width -| length;
    if (!spec.left) sink.fill(' ', pad);
    for (string[0..count]) |character| sink.text(bytes[0.._wide.encode(character, &bytes)]);
    if (spec.left) sink.fill(' ', pad);
}

/// A whole number's field: its digits in `radix`, at least as many as
/// the precision says (one, when it says nothing; none for a 0 with a
/// precision of 0), and with `#` a `0` in front of an octal number and
/// `0x` in front of a hexadecimal one that is not 0. The `0` flag fills
/// the width unless a precision is given.
fn whole(sink: *Sink, spec: Spec, magnitude: u64, sign: []const u8, radix: u8, upper: bool) void {
    const letters: []const u8 = if (upper) "0123456789ABCDEF" else "0123456789abcdef";
    // 64 bits are 22 octal digits at most.
    var digits: [22]u8 = undefined;
    var at: usize = digits.len;
    var rest = magnitude;
    while (rest != 0) : (rest /= radix) {
        at -= 1;
        digits[at] = letters[@intCast(rest % radix)];
    }
    const body = digits[at..];
    const least = spec.precision orelse 1;
    var zeros = least -| body.len;
    var prefix = sign;
    if (spec.alternate) {
        if (radix == 8 and zeros == 0) zeros = 1;
        if (radix == 16 and magnitude != 0) prefix = if (upper) "0X" else "0x";
    }
    field(sink, spec, prefix, zeros, body, spec.zero and spec.precision == null);
}

/// A floating-point number's field, by `conversion`: one of
/// `eEfFgGaA`. Infinity and a NaN are words, in the conversion's case,
/// and are never filled with zeros.
fn floating(sink: *Sink, spec: Spec, value: f64, conversion: u8) void {
    const upper = conversion < 'a';
    const sign: []const u8 = if (std.math.signbit(value)) "-" else if (spec.plus) "+" else if (spec.space) " " else "";
    if (std.math.isNan(value)) return field(sink, spec, sign, 0, if (upper) "NAN" else "nan", false);
    if (std.math.isInf(value)) return field(sink, spec, sign, 0, if (upper) "INF" else "inf", false);
    switch (conversion | 0x20) {
        'a' => hexadecimal(sink, spec, value, sign, upper),
        else => decimal(sink, spec, value, sign, conversion | 0x20, upper),
    }
}

/// What stands before a number that is written piece by piece: spaces
/// to the width, the prefix, or the prefix and zeros to the width.
fn lead(sink: *Sink, spec: Spec, prefix: []const u8, pad: usize) void {
    if (!spec.left and !spec.zero) sink.fill(' ', pad);
    sink.text(prefix);
    if (!spec.left and spec.zero) sink.fill('0', pad);
}

/// `%e`, `%f` and `%g` (`style`) of a finite number.
fn decimal(sink: *Sink, spec: Spec, value: f64, sign: []const u8, conversion: u8, upper: bool) void {
    var d: Decimal = undefined;
    d.set(value);
    var style = conversion;
    var precision = spec.precision orelse 6;
    switch (style) {
        'f' => d.round(-@as(i64, @intCast(precision))),
        'e' => d.round(d.exponent() - @as(i64, @intCast(precision))),
        else => {
            // %g: `precision` digits that count, written as %f when the
            // exponent - of the number as rounded - is small enough to,
            // and as %e otherwise.
            if (precision == 0) precision = 1;
            d.round(d.exponent() - @as(i64, @intCast(precision - 1)));
            const exponent = d.exponent();
            if (exponent >= -4 and exponent < precision) {
                style = 'f';
                precision = @intCast(@as(i64, @intCast(precision)) - 1 - exponent);
            } else {
                style = 'e';
                precision -= 1;
            }
            // Without `#` the zeros a fraction ends in are left out.
            if (!spec.alternate) {
                const from: i32 = if (style == 'f') -1 else exponent - 1;
                const digits: usize = @intCast(@max(from - d.lowest() + 1, 0));
                precision = @min(precision, digits);
            }
        },
    }
    const exponent = d.exponent();
    const dot = precision > 0 or spec.alternate;
    if (style == 'f') {
        const first = @max(exponent, 0);
        const before: usize = @intCast(first + 1);
        const pad = spec.width -| (sign.len + before + @intFromBool(dot) + precision);
        lead(sink, spec, sign, pad);
        digitsOf(sink, &d, first, before);
        if (dot) sink.byte('.');
        digitsOf(sink, &d, -1, precision);
        if (spec.left) sink.fill(' ', pad);
        return;
    }
    var buffer: [8]u8 = undefined;
    const tail = exponentText(&buffer, if (upper) 'E' else 'e', exponent, 2);
    const pad = spec.width -| (sign.len + 1 + @intFromBool(dot) + precision + tail.len);
    lead(sink, spec, sign, pad);
    digitsOf(sink, &d, exponent, 1);
    if (dot) sink.byte('.');
    digitsOf(sink, &d, exponent - 1, precision);
    sink.text(tail);
    if (spec.left) sink.fill(' ', pad);
}

/// `count` digits of a number, from the one that stands for ten to the
/// `power` downwards. Those below the last one the number has are
/// zeros, handed over as padding.
fn digitsOf(sink: *Sink, d: *const Decimal, power: i32, count: usize) void {
    var left = count;
    if (!d.isZero()) {
        const lowest = d.lowest();
        var at = power;
        var chunk: [64]u8 = undefined;
        while (left > 0 and at >= lowest) {
            var held: usize = 0;
            while (held < chunk.len and left > 0 and at >= lowest) : (held += 1) {
                chunk[held] = '0' + d.digit(at);
                at -= 1;
                left -= 1;
            }
            sink.text(chunk[0..held]);
        }
    }
    sink.fill('0', left);
}

/// An exponent as text: `letter`, a sign, and at least `least` digits.
fn exponentText(buffer: *[8]u8, letter: u8, exponent: i32, least: usize) []const u8 {
    var at: usize = buffer.len;
    var rest: u32 = @abs(exponent);
    while (rest != 0 or buffer.len - at < least) : (rest /= 10) {
        at -= 1;
        buffer[at] = '0' + @as(u8, @intCast(rest % 10));
    }
    at -= 1;
    buffer[at] = if (exponent < 0) '-' else '+';
    at -= 1;
    buffer[at] = letter;
    return buffer[at..];
}

/// `%a` of a finite number: `0x`, the mantissa's first bit, the other
/// 52 as up to 13 hexadecimal digits, and the power of two in decimal.
/// Without a precision the digits are as many as the number needs; with
/// one, the mantissa is rounded to it, a tie to the even digit.
fn hexadecimal(sink: *Sink, spec: Spec, value: f64, sign: []const u8, upper: bool) void {
    const letters: []const u8 = if (upper) "0123456789ABCDEF" else "0123456789abcdef";
    const bits: u64 = @bitCast(value);
    const biased: i32 = @intCast((bits >> 52) & 0x7FF);
    var fraction: u64 = bits & ((1 << 52) - 1);
    // A subnormal number has no first bit, and the smallest exponent.
    var first: u8 = if (biased != 0) 1 else 0;
    const exponent: i32 = if (biased != 0) biased - 1023 else if (fraction != 0) -1022 else 0;
    // How many of the 13 digits are kept, and how many zeros follow.
    var kept: usize = 13;
    var zeros: usize = 0;
    if (spec.precision) |precision| {
        if (precision < kept) {
            const cut: u6 = @intCast(4 * (kept - precision));
            const rest = fraction & ((@as(u64, 1) << cut) - 1);
            const half = @as(u64, 1) << (cut - 1);
            fraction >>= cut;
            kept = precision;
            const odd = if (kept == 0) first & 1 == 1 else fraction & 1 == 1;
            if (rest > half or (rest == half and odd)) {
                fraction += 1;
                if (fraction >> @intCast(4 * kept) != 0) {
                    fraction = 0;
                    first += 1;
                }
            }
        } else {
            zeros = precision - kept;
        }
    } else {
        while (kept > 0 and fraction & 0xF == 0) {
            fraction >>= 4;
            kept -= 1;
        }
    }
    var head: [15]u8 = undefined;
    head[0] = '0' + first;
    var length: usize = 1;
    if (kept + zeros > 0 or spec.alternate) {
        head[length] = '.';
        length += 1;
    }
    var shift: usize = 4 * kept;
    while (shift > 0) : (length += 1) {
        shift -= 4;
        head[length] = letters[@intCast(fraction >> @intCast(shift) & 0xF)];
    }
    var buffer: [8]u8 = undefined;
    const tail = exponentText(&buffer, if (upper) 'P' else 'p', exponent, 1);
    var prefix: [3]u8 = undefined;
    @memcpy(prefix[0..sign.len], sign);
    prefix[sign.len] = '0';
    prefix[sign.len + 1] = if (upper) 'X' else 'x';
    const pad = spec.width -| (sign.len + 2 + length + zeros + tail.len);
    lead(sink, spec, prefix[0 .. sign.len + 2], pad);
    sink.text(head[0..length]);
    sink.fill('0', zeros);
    sink.text(tail);
    if (spec.left) sink.fill(' ', pad);
}
