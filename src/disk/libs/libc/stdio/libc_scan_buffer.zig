// SPDX-License-Identifier: MIT
//! libc_scan_buffer: a string read by a scanf format, each item stored
//! where the next of `arguments` points.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _scan = @import("_scan.zig");

/// Reads a string by a scanf format, each item stored where the next of
/// `arguments` points.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_scan_buffer(base: *LibCBase, text: [*:0]const u8, format: [*:0]const u8, arguments: *libc.Arguments) c_int
/// ```
///
/// SINCE: 1.1. LVO -504.
///
/// INPUTS:
/// - `text`: the string read.
/// - `format`: the format, as C's `scanf` reads one.
/// - `arguments`: where the format's arguments come from: its `next` is
///   called once for each directive that stores, in the format's order,
///   always for a pointer (ARG_POINTER).
///
/// RESULT:
/// How many items were stored: fewer than the format has directives when
/// the input did not match one of them (the walk ends at the first that
/// fails, the byte that did not fit left unread), and 0 when the first
/// did not. `EOF` when the input ended, or could not be read, before any
/// item was stored.
///
/// BEHAVIOR:
/// C's `vsscanf`. The format is walked once: as well; percent sign, with
/// white space before it passed over; asked for), a width (the most bytes
/// of input the item may take), a length and a conversion, all but the
/// last left out at will.
/// - white space in it passes over all the white space the input has
///   next, none
/// - any other byte must be the input's next byte, which is taken; `%%`
///   is a
/// - a directive is `%`, then a `*` (read and store nothing: no argument
///   is
///
/// The conversions, each storing where the next argument points
/// (ARG_POINTER): `0` 8, else 10); `u` decimal, `o` octal, `x` `X`
/// hexadecimal with `0x` or without - into an `int`, or by the length a
/// `char` (`hh`), a `short` (`h`), a `long` (`l`) or 64 bits (`ll`, `j`,
/// `z`, `t`, `L`). A sign may stand in front of each. A number too large
/// is stored as the largest of its sign, cut to the width asked for. or
/// hexadecimal, `inf`, `infinity`, `nan`, `nan(...)` - into a `float`,
/// with `l` a `double`, with `L` a `long double`; rounded once, to the
/// nearest. array of `char`; no NUL is added. `s` a run of bytes that are
/// no white space, and a NUL. `[` a run of the bytes named up to the `]`,
/// and a NUL: `^` first names the bytes not wanted, a `]` first of the
/// names is one of them, and `a-z` is every byte from `a` to `z`. as
/// UTF-8, the width still counts bytes, and a scanset still names bytes.
/// length names; it reads nothing and is not counted in the answer.
/// - `d` a decimal whole number; `i` one in the base its prefix names
///   (`0x` 16,
/// - `a` `e` `f` `g`, and their capitals: a number as `strtod` reads one
///   - decimal
/// - `c` exactly as many bytes as the width says, one without a width,
///   into an
/// - with `l`, `c`, `s` and `[` store wide characters: the bytes taken
///   are read
/// - `p` a pointer as printf's `%p` writes one: hexadecimal, or `(nil)`.
/// - `n` stores how many bytes of input were taken so far, in the type
///   the
///
/// White space of the input is passed over before every conversion but
/// `c`, `[` and `n`. An item is the longest run of input that is what the
/// conversion reads, or the beginning of it; one byte past it is looked
/// at and no more, so `1e+x` under `%f` and `0xg` under `%x` are no
/// numbers - the walk ends there with the `x` and the `g` unread, where
/// `strtod` and `strtol` would step back and read a `1` and a `0`.
///
/// The string's NUL is the input's end. With "%s" and "%[" the caller
/// says how much room there is by a width: without one a long input
/// writes past the array.
///
/// CONTEXT:
/// - Waits: no, unless `arguments.next` does.
/// - Interrupts: safe as far as `arguments.next` is; errno is the
///   opener's, and a floating-point number of more than 127 bytes takes a
///   block of the opener's heap for the time of the call.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// - A conversion C does not know, `%` and a width alone, and a scanset
///   without its `]` end the walk as input that does not match does.
/// - A null pointer among the arguments is stored nothing, and its item
///   is counted all the same.
/// - POSIX's `%m...` (a buffer allocated by the call) and `%1$...`
///   (arguments by number) are not read: both end the walk.
/// - It uses under a kilobyte of stack.
///
/// BUGS:
/// - A `long double` (`%Lf`) is computed as a double: digits past a
///   double's precision are lost.
/// - A whole number that does not fit sets no errno, and neither does a
///   floating-point number out of range: it is stored as `strtod` answers
///   it, an infinity or 0.
///
/// SEE ALSO:
/// `libc_scan_stream`, `libc_print_buffer`, `strtol`, `strtod`
pub fn libc_scan_buffer(base: *LibCBase, text: [*:0]const u8, format: [*:0]const u8, arguments: *libc.Arguments) callconv(.c) c_int {
    var from = Text{ .at = text };
    return _scan.scan(base, &from.source, format, arguments);
}

/// A source that is a string.
const Text = struct {
    source: _scan.Source = .{ .read = read },
    at: [*:0]const u8,

    fn read(source: *_scan.Source) c_int {
        const from: *Text = @fieldParentPtr("source", source);
        const byte = from.at[0];
        if (byte == 0) return -1;
        from.at += 1;
        return byte;
    }
};
