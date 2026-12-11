// SPDX-License-Identifier: MIT
//! libc_print_buffer: text made by a printf format into `buffer`, cut
//! to `size` with a NUL, each argument asked of `arguments`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _format = @import("_format.zig");
const _errno = @import("../context/_errno.zig");

/// Text made by a printf format into `buffer`, cut to `size` with a
/// NUL, each argument asked of `arguments`; the bytes the whole text
/// has.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_print_buffer(base: *LibCBase, buffer: ?[*]u8, size: usize, format: [*:0]const u8, arguments: *libc.Arguments) c_int
/// ```
///
/// SINCE: 1.0. LVO -444.
///
/// INPUTS:
/// - `buffer`: where the text goes; it may be null when `size` is 0,
///   and null with any `size` is written nothing.
/// - `size`: how many bytes `buffer` has, the NUL counted.
/// - `format`: the format, as C's `printf` reads one.
/// - `arguments`: where the format's arguments come from: its `next`
///   is called once for each, in the format's order, with the kind
///   wanted.
///
/// RESULT:
/// How many bytes the whole text has, the NUL not counted, whether they
/// fitted or not: a text was cut when the answer is `size` or more. -1
/// with errno EOVERFLOW for a text longer than INT_MAX bytes; `buffer`
/// then holds its beginning. -1 with errno EILSEQ when `%lc` or `%ls`
/// is handed a number that is no character (1.1); `buffer` then holds
/// what stands before that directive.
///
/// BEHAVIOR:
/// C's `vsnprintf`. At most `size` - 1 bytes of the text are written
/// and a NUL after them, so the buffer holds a string whenever `size`
/// is not 0; with a `size` of 0 nothing is written, and the answer says
/// how long a buffer the text wants. The arguments are all asked for,
/// those of the part cut off too.
///
/// A directive is `%`, then flags, a width, a precision, a length and
/// a conversion, all but the last left out at will:
/// - flags: `-` the text at the field's left; `+` a sign on a number
///   that is not negative too; a space in the sign's place; `#` a `0`
///   before an octal number, `0x` before a hexadecimal one that is not
///   0, the decimal point always, and `%g`'s zeros kept; `0` the field
///   filled with zeros after the sign, unless `-` is there or a whole
///   number has a precision.
/// - width: the fewest bytes the field has, a number or `*`, which
///   asks an `int` (ARG_INT): a negative one is `-` and its magnitude.
/// - precision: `.` and a number, nothing (0) or `*`, a negative one
///   of which is none at all: the fewest digits of a whole number, the
///   digits after the point for `%e`, `%f` and `%a`, the digits that
///   count for `%g`, the most bytes of a string.
/// - length: `hh` and `h` ask an `int` (ARG_INT, ARG_UINT) and cut it
///   to a `char` or a `short`; none asks an `int`; `l`, `ll`, `j`, `z`
///   and `t` ask 64 bits (ARG_LONG, ARG_ULONG). A floating-point number
///   is asked as ARG_DOUBLE, with `L` as ARG_LONG_DOUBLE.
/// - conversions: `d` `i` a signed number in decimal; `u` `o` `x` `X`
///   an unsigned one in decimal, octal and hexadecimal; `c` a byte
///   (ARG_INT); `s` a string (ARG_POINTER), null written `(null)`;
///   with `l`, from 1.1, `c` a wide character (a `wint_t`, ARG_INT)
///   and `s` a wide string (ARG_POINTER), written as UTF-8 - width and
///   precision count its bytes, and the precision cuts between two
///   characters, never inside one; `p`
///   a pointer (ARG_POINTER) as `0x` and hexadecimal digits, null
///   written `(nil)`; `n` stores the bytes so far where its argument
///   points (ARG_POINTER), in the type the length names, and writes
///   nothing; `f` `F` a number with all its digits before the point;
///   `e` `E` one digit, the rest and a power of ten of at least two
///   digits; `g` `G` whichever of the two suits the number, its
///   trailing zeros left out; `a` `A` the number's bits in hexadecimal
///   with a power of two; `%` a percent sign.
///
/// Floating-point digits are the number's own: a double's exact decimal
/// value rounded at the precision, to the nearest and a tie to the even
/// digit, however large the precision. Infinity is `inf` and a NaN
/// `nan`, in capitals for the conversions written in capitals, with a
/// `-` when their sign bit is set.
///
/// CONTEXT:
/// - Waits: no, unless `arguments.next` does.
/// - Interrupts: safe as far as `arguments.next` is; errno is the
///   opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// - A conversion C does not know is written as it stands, percent
///   sign and all, and asks no argument; so is a directive the format
///   ends in the middle of.
/// - It uses under two kilobytes of stack, most of it for a
///   floating-point number, and no memory beyond it.
///
/// BUGS:
/// A `long double` is printed from the double it was handed over as,
/// and `%La` in a double's shape. (Until 1.1 `%lc` and `%ls` took a
/// byte and a string of bytes, as `%c` and `%s` do.)
///
/// SEE ALSO:
/// `libc_print_stream`
pub fn libc_print_buffer(base: *LibCBase, buffer: ?[*]u8, size: usize, format: [*:0]const u8, arguments: *libc.Arguments) callconv(.c) c_int {
    var into = Buffer{ .out = buffer, .room = if (buffer != null and size > 0) size - 1 else 0 };
    _format.format(&into.sink, format, arguments);
    if (buffer) |out| {
        if (size > 0) out[into.used] = 0;
    }
    if (into.sink.illegal) {
        _errno.set(base, libc.EILSEQ);
        return -1;
    }
    if (into.sink.overflow) {
        _errno.set(base, libc.EOVERFLOW);
        return -1;
    }
    return @intCast(into.sink.count);
}

/// A sink that keeps what fits a buffer.
const Buffer = struct {
    sink: _format.Sink = .{ .write = write, .repeat = repeat },
    out: ?[*]u8,
    /// How many bytes of text the buffer holds, a NUL after them.
    room: usize,
    used: usize = 0,

    fn write(sink: *_format.Sink, bytes: []const u8) void {
        const into: *Buffer = @fieldParentPtr("sink", sink);
        const count = @min(bytes.len, into.room - into.used);
        if (count == 0) return;
        @memcpy(into.out.?[into.used..][0..count], bytes[0..count]);
        into.used += count;
    }

    fn repeat(sink: *_format.Sink, byte: u8, times: usize) void {
        const into: *Buffer = @fieldParentPtr("sink", sink);
        const count = @min(times, into.room - into.used);
        if (count == 0) return;
        @memset(into.out.?[into.used..][0..count], byte);
        into.used += count;
    }
};
