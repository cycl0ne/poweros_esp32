// SPDX-License-Identifier: MIT
//! scanf's formats read: what `libc_scan_stream` and `libc_scan_buffer`
//! have in common.
//!
//! `scan` walks a format string once, against bytes that come from a
//! `Source` one at a time. White space in the format passes over any
//! white space of the input; any other byte must be the input's next;
//! a directive - `%`, a `*`, a width, a length, a conversion - reads
//! an input item and stores it where its argument points. Arguments are
//! pointers all, asked of the caller's `Arguments` in the format's
//! order; a directive with `*` asks for none.
//!
//! **One byte is looked at ahead, and no more.** An input item is, as C
//! has it, the longest run of input that is a number, or the beginning
//! of one; the byte that ends it is looked at and left. So `1e+x` read
//! by `%f` is no number - the `1e+` is taken before the `x` shows that
//! it leads nowhere -, and `0xg` read by `%x` is none either. A stream
//! is left with that one byte pushed back, as by `ungetc`.
//!
//! **A walk ends** with the format, or at the first directive that
//! cannot be done: because the input does not match (a *matching
//! failure*), or because it is at its end, cannot be read, or is no
//! UTF-8 where wide characters are asked for (an *input failure*). The
//! answer is how many items were stored - or EOF, when an input failure
//! came before any was.
//!
//! **Numbers.** A whole number is gathered as `strtol` gathers it, and
//! one too large is the largest there is of its sign, cut to the
//! width its argument has. A floating-point number is gathered into a
//! buffer - on the stack, in the opener's heap past 128 bytes - and made
//! a number by `strtof`, `strtod` or `strtold`, so it is rounded as
//! theirs is: correctly, and once.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _number = @import("../stdlib/_number.zig");
const _wide = @import("../wchar/_wide.zig");
const strtod = @import("../stdlib/strtod.zig").strtod;
const strtof = @import("../stdlib/strtof.zig").strtof;
const strtold = @import("../stdlib/strtold.zig").strtold;

/// Where the input comes from, and how much of it was taken.
pub const Source = struct {
    /// The next byte, 0 to 255, or -1 when there is none: at the end,
    /// or on an error. After a -1 it is not called again.
    read: *const fn (source: *Source) c_int,
    /// The byte looked at and not taken: `nothing`, a byte, or -1.
    held: c_int = nothing,
    /// How many bytes were taken.
    taken: usize = 0,

    pub const nothing: c_int = -2;

    /// The next byte without taking it; -1 at the end.
    pub fn peek(source: *Source) c_int {
        if (source.held == nothing) source.held = source.read(source);
        return source.held;
    }

    /// The byte `peek` answered, taken.
    pub fn take(source: *Source) void {
        source.held = nothing;
        source.taken += 1;
    }
};

/// How a walk ended.
const End = enum { done, mismatch, input };

/// What a directive's length modifier says of where its argument points.
const Length = enum {
    /// `hh`: a `char`.
    char,
    /// `h`: a `short`.
    short,
    /// None: an `int`, a `float`, bytes.
    plain,
    /// `l`: a `long`, a `double`, wide characters.
    long,
    /// `ll`, `j`, `z`, `t`: 64 bits.
    longer,
    /// `L`: a `long double`; before a whole number, `ll`.
    long_double,
};

const unlimited: usize = std.math.maxInt(usize);

/// The input read by `format`, each item stored where the next of
/// `arguments` points. How many were stored; EOF when the input failed
/// before the first was.
pub fn scan(base: *LibCBase, source: *Source, format: [*:0]const u8, arguments: *libc.Arguments) c_int {
    var assigned: c_int = 0;
    var at: usize = 0;
    const end: End = walk: while (true) {
        const plain = format[at];
        if (plain == 0) break :walk .done;
        if (_number.isSpace(plain)) {
            while (_number.isSpace(format[at])) at += 1;
            skipSpace(source);
            continue;
        }
        if (plain != '%') {
            const byte = source.peek();
            if (byte < 0) break :walk .input;
            if (byte != plain) break :walk .mismatch;
            source.take();
            at += 1;
            continue;
        }
        at += 1;

        const suppress = format[at] == '*';
        if (suppress) at += 1;
        var width: usize = 0;
        while (format[at] >= '0' and format[at] <= '9') : (at += 1) {
            width = @min(width * 10 + (format[at] - '0'), unlimited / 16);
        }
        var length: Length = .plain;
        switch (format[at]) {
            'h' => {
                at += 1;
                length = .short;
                if (format[at] == 'h') {
                    at += 1;
                    length = .char;
                }
            },
            'l' => {
                at += 1;
                length = .long;
                if (format[at] == 'l') {
                    at += 1;
                    length = .longer;
                }
            },
            'j', 'z', 't' => {
                at += 1;
                length = .longer;
            },
            'L' => {
                at += 1;
                length = .long_double;
            },
            else => {},
        }
        const conversion = format[at];
        // The format ends inside a directive: nothing more is read.
        if (conversion == 0) break :walk .mismatch;
        at += 1;

        switch (conversion) {
            '%' => {
                skipSpace(source);
                const byte = source.peek();
                if (byte < 0) break :walk .input;
                if (byte != '%') break :walk .mismatch;
                source.take();
            },
            'n' => if (!suppress) storeWhole(next(arguments), length, source.taken),
            'd', 'i', 'u', 'o', 'x', 'X', 'p' => {
                const target = if (suppress) null else next(arguments);
                skipSpace(source);
                if (source.peek() < 0) break :walk .input;
                const most = if (width == 0) unlimited else width;
                const value = switch (conversion) {
                    'd' => whole(source, 10, most, true),
                    'i' => whole(source, 0, most, true),
                    'u' => whole(source, 10, most, false),
                    'o' => whole(source, 8, most, false),
                    'p' => pointer(source, most),
                    else => whole(source, 16, most, false),
                } orelse break :walk .mismatch;
                if (!suppress) {
                    storeWhole(target, if (conversion == 'p') .longer else length, value);
                    assigned += 1;
                }
            },
            'a', 'A', 'e', 'E', 'f', 'F', 'g', 'G' => {
                const target = if (suppress) null else next(arguments);
                skipSpace(source);
                if (source.peek() < 0) break :walk .input;
                var digits = Gather{ .base = base };
                defer digits.free();
                gatherNumber(source, &digits, if (width == 0) unlimited else width);
                if (digits.failed) {
                    _errno.set(base, libc.ENOMEM);
                    break :walk .input;
                }
                if (!storeNumber(base, &digits, target, length)) break :walk .mismatch;
                if (!suppress) assigned += 1;
            },
            'c', 's', '[' => {
                var set: Set = undefined;
                if (conversion == '[') {
                    at = set.read(format, at) orelse break :walk .mismatch;
                } else if (conversion == 's') {
                    set = Set.notSpace();
                    skipSpace(source);
                } else {
                    set = Set.all();
                }
                const target = if (suppress) null else next(arguments);
                if (source.peek() < 0) break :walk .input;
                const exactly = conversion == 'c';
                const most = if (width != 0) width else if (exactly) 1 else unlimited;
                const outcome = text(base, source, &set, most, exactly, length == .long, target);
                if (outcome != .done) break :walk outcome;
                if (!suppress) assigned += 1;
            },
            // No conversion C knows: the walk ends here.
            else => break :walk .mismatch,
        }
    };
    return if (end == .input and assigned == 0) libc.EOF else assigned;
}

/// The next argument: a pointer.
fn next(arguments: *libc.Arguments) ?*anyopaque {
    var value: libc.Value = .{ .unsigned = 0 };
    arguments.next(arguments, libc.ARG_POINTER, &value);
    return value.pointer;
}

/// The input's white space passed over.
fn skipSpace(source: *Source) void {
    while (true) {
        const byte = source.peek();
        if (byte < 0 or !_number.isSpace(@intCast(byte))) return;
        source.take();
    }
}

/// The input's next byte when the item may still grow by one; null at
/// the input's end and when `left` is used up.
fn ahead(source: *Source, left: usize) ?u8 {
    if (left == 0) return null;
    const byte = source.peek();
    return if (byte < 0) null else @intCast(byte);
}

/// A whole number of at most `most` bytes in base `radix`, or in the
/// base its prefix names for a `radix` of 0. Null when what stood there
/// is none - bytes of it may have been taken all the same. One that
/// does not fit is the largest of its sign (`signed`), or the largest
/// there is.
fn whole(source: *Source, radix: u8, most: usize, signed: bool) ?u64 {
    var left = most;
    var negative = false;
    if (ahead(source, left)) |byte| {
        if (byte == '+' or byte == '-') {
            negative = byte == '-';
            source.take();
            left -= 1;
        }
    }
    var base = radix;
    var digits: usize = 0;
    if ((base == 0 or base == 16) and ahead(source, left) == '0') {
        source.take();
        left -= 1;
        digits = 1;
        const after = ahead(source, left) orelse 0;
        if (after == 'x' or after == 'X') {
            // The 0 was a prefix's: a digit has to follow.
            source.take();
            left -= 1;
            digits = 0;
            base = 16;
        } else if (base == 0) {
            base = 8;
        }
    } else if (base == 0) {
        base = 10;
    }
    var magnitude: u64 = 0;
    var overflow = false;
    while (ahead(source, left)) |byte| {
        const digit = _number.digitIn(byte, base) orelse break;
        source.take();
        left -= 1;
        digits += 1;
        if (overflow) continue;
        const scaled = @mulWithOverflow(magnitude, @as(u64, base));
        const summed = @addWithOverflow(scaled[0], @as(u64, digit));
        if (scaled[1] != 0 or summed[1] != 0) overflow = true else magnitude = summed[0];
    }
    if (digits == 0) return null;
    if (signed) {
        const highest: u64 = std.math.maxInt(i64);
        const limit = if (negative) highest + 1 else highest;
        if (overflow or magnitude > limit) magnitude = limit;
    } else if (overflow) {
        return std.math.maxInt(u64);
    }
    return if (negative) 0 -% magnitude else magnitude;
}

/// `%p`: what printf's `%p` writes - a hexadecimal number, with `0x` or
/// without, or `(nil)`.
fn pointer(source: *Source, most: usize) ?u64 {
    if (source.peek() != '(') return whole(source, 16, most, false);
    var left = most;
    for ("(nil)") |letter| {
        if (ahead(source, left) != letter) return null;
        source.take();
        left -= 1;
    }
    return 0;
}

/// A whole number stored in the width the length names; a null pointer
/// gets nothing.
fn storeWhole(target: ?*anyopaque, length: Length, value: u64) void {
    const where = target orelse return;
    switch (length) {
        .char => @as(*align(1) u8, @ptrCast(where)).* = @truncate(value),
        .short => @as(*align(1) u16, @ptrCast(where)).* = @truncate(value),
        .plain => @as(*align(1) c_uint, @ptrCast(where)).* = @truncate(value),
        .long, .longer, .long_double => @as(*align(1) u64, @ptrCast(where)).* = value,
    }
}

/// The bytes of a floating-point number, gathered: on the stack while
/// they are few, in the heap when they are many. A NUL always fits.
const Gather = struct {
    base: *LibCBase,
    small: [128]u8 = undefined,
    block: ?[*]u8 = null,
    room: usize = 128,
    used: usize = 0,
    /// The heap had no room for more.
    failed: bool = false,

    fn bytes(gather: *Gather) [*]u8 {
        return gather.block orelse &gather.small;
    }

    fn add(gather: *Gather, byte: u8) void {
        if (gather.failed) return;
        if (gather.used + 1 == gather.room) {
            const larger = _heap.alloc(gather.base, gather.room * 2) orelse {
                gather.failed = true;
                return;
            };
            @memcpy(larger[0..gather.used], gather.bytes()[0..gather.used]);
            gather.free();
            gather.block = larger;
            gather.room *= 2;
        }
        gather.bytes()[gather.used] = byte;
        gather.used += 1;
    }

    fn free(gather: *Gather) void {
        if (gather.block) |block| _heap.release(gather.base, block);
        gather.block = null;
    }
};

/// The longest run of input, `most` bytes at most, that is a
/// floating-point number as `strtod` reads one or the beginning of one,
/// taken into `out`.
fn gatherNumber(source: *Source, out: *Gather, most: usize) void {
    var left = most;
    const reader = struct {
        fn accept(from: *Source, to: *Gather, room: *usize) void {
            to.add(@intCast(from.peek()));
            from.take();
            room.* -= 1;
        }
        fn lower(byte: ?u8) u8 {
            return (byte orelse 0) | 0x20;
        }
        fn digit(byte: ?u8, hex: bool) bool {
            const one = byte orelse return false;
            return _number.digitIn(one, if (hex) 16 else 10) != null;
        }
    };
    if (ahead(source, left)) |byte| {
        if (byte == '+' or byte == '-') reader.accept(source, out, &left);
    }
    const first = reader.lower(ahead(source, left));
    if (first == 'i' or first == 'n') {
        const word: []const u8 = if (first == 'i') "infinity" else "nan";
        for (word) |letter| {
            if (reader.lower(ahead(source, left)) != letter) return;
            reader.accept(source, out, &left);
        }
        if (first == 'n' and ahead(source, left) == '(') {
            reader.accept(source, out, &left);
            while (ahead(source, left)) |byte| {
                if (_number.digitOf(byte) == null and byte != '_') break;
                reader.accept(source, out, &left);
            }
            if (ahead(source, left) == ')') reader.accept(source, out, &left);
        }
        return;
    }
    var hex = false;
    var digits: usize = 0;
    if (ahead(source, left) == '0') {
        reader.accept(source, out, &left);
        digits = 1;
        if (reader.lower(ahead(source, left)) == 'x') {
            reader.accept(source, out, &left);
            hex = true;
            digits = 0;
        }
    }
    while (reader.digit(ahead(source, left), hex)) : (digits += 1) reader.accept(source, out, &left);
    if (ahead(source, left) == '.') {
        reader.accept(source, out, &left);
        while (reader.digit(ahead(source, left), hex)) : (digits += 1) reader.accept(source, out, &left);
    }
    if (digits == 0) return;
    if (reader.lower(ahead(source, left)) != @as(u8, if (hex) 'p' else 'e')) return;
    reader.accept(source, out, &left);
    if (ahead(source, left)) |byte| {
        if (byte == '+' or byte == '-') reader.accept(source, out, &left);
    }
    while (reader.digit(ahead(source, left), false)) reader.accept(source, out, &left);
}

/// What was gathered made a number and stored as the length says. False
/// when it is none: the beginning of one that never came. errno is left
/// as it was.
fn storeNumber(base: *LibCBase, digits: *Gather, target: ?*anyopaque, length: Length) bool {
    const bytes = digits.bytes();
    bytes[digits.used] = 0;
    const string: [*:0]const u8 = @ptrCast(bytes);
    const errno_before = base.errno_value;
    defer base.errno_value = errno_before;
    var end: ?[*:0]u8 = null;
    switch (length) {
        .long => {
            const value = strtod(base, string, &end);
            if (!allRead(digits, end)) return false;
            if (target) |where| @as(*align(1) f64, @ptrCast(where)).* = value;
        },
        .long_double => {
            const value = strtold(base, string, &end);
            if (!allRead(digits, end)) return false;
            if (target) |where| @as(*align(1) c_longdouble, @ptrCast(where)).* = value;
        },
        else => {
            const value = strtof(base, string, &end);
            if (!allRead(digits, end)) return false;
            if (target) |where| @as(*align(1) f32, @ptrCast(where)).* = value;
        },
    }
    return true;
}

/// Whether a number was read from all that was gathered, and something
/// was.
fn allRead(digits: *Gather, end: ?[*:0]u8) bool {
    return digits.used != 0 and @intFromPtr(end.?) == @intFromPtr(digits.bytes()) + digits.used;
}

/// The bytes a `%c`, `%s` or `%[` takes: a bit for each byte there is.
const Set = struct {
    bits: [32]u8,

    fn all() Set {
        return .{ .bits = @splat(0xFF) };
    }

    fn notSpace() Set {
        var set = all();
        for ([_]u8{ ' ', '\t', '\n', 0x0B, 0x0C, '\r' }) |byte| set.bits[byte >> 3] &= ~(@as(u8, 1) << @intCast(byte & 7));
        return set;
    }

    fn add(set: *Set, byte: u8) void {
        set.bits[byte >> 3] |= @as(u8, 1) << @intCast(byte & 7);
    }

    fn has(set: *const Set, byte: u8) bool {
        return set.bits[byte >> 3] & (@as(u8, 1) << @intCast(byte & 7)) != 0;
    }

    /// A scanset read from the format, `at` behind its `[`: the place
    /// behind its `]`, or null when the format ends before one. A `^`
    /// first takes the bytes not named; a `]` first of the names is a
    /// byte of the set; `a-z` is every byte from `a` to `z`, and a `-`
    /// that is first or last is itself.
    fn read(set: *Set, format: [*:0]const u8, start: usize) ?usize {
        set.bits = @splat(0);
        var at = start;
        const negate = format[at] == '^';
        if (negate) at += 1;
        var first = true;
        while (true) {
            const byte = format[at];
            if (byte == 0) return null;
            if (byte == ']' and !first) break;
            first = false;
            set.add(byte);
            at += 1;
            if (format[at] == '-' and format[at + 1] != ']' and format[at + 1] != 0) {
                const last = format[at + 1];
                var between: usize = byte;
                while (between < last) : (between += 1) set.add(@intCast(between));
                set.add(last);
                at += 2;
            }
        }
        if (negate) {
            for (&set.bits) |*bits| bits.* = ~bits.*;
        }
        return at + 1;
    }
};

/// `%c`, `%s` and `%[`: the bytes of `set` taken, `most` at most, and
/// stored where `target` points - as they are, or with `wide` as the
/// wide characters their UTF-8 is. A NUL is put behind them unless
/// `exactly`, which wants all `most` to be there.
fn text(base: *LibCBase, source: *Source, set: *const Set, most: usize, exactly: bool, wide: bool, target: ?*anyopaque) End {
    const bytes: ?[*]u8 = @ptrCast(target);
    const characters: ?[*]align(1) libc.wchar_t = @ptrCast(target);
    var state: libc.mbstate_t = .{};
    var stored: usize = 0;
    var left = most;
    while (ahead(source, left)) |byte| {
        if (!set.has(byte)) break;
        source.take();
        left -= 1;
        if (!wide) {
            if (bytes) |out| out[stored] = byte;
            stored += 1;
            continue;
        }
        switch (_wide.feed(&state, byte)) {
            .character => |character| {
                if (characters) |out| out[stored] = character;
                stored += 1;
            },
            .more => {},
            .invalid => {
                _errno.set(base, libc.EILSEQ);
                return .input;
            },
        }
    }
    // The item ends inside a character.
    if (wide and state.state != 0) {
        _errno.set(base, libc.EILSEQ);
        return .input;
    }
    if (left == most) return .mismatch;
    if (exactly) return if (left == 0) .done else .mismatch;
    if (wide) {
        if (characters) |out| out[stored] = 0;
    } else {
        if (bytes) |out| out[stored] = 0;
    }
    return .done;
}
