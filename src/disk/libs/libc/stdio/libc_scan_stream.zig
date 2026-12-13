// SPDX-License-Identifier: MIT
//! libc_scan_stream: a stream read by a scanf format, each item stored
//! where the next of `arguments` points.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _scan = @import("_scan.zig");
const _stream = @import("_stream.zig");

/// Reads a stream by a scanf format, each item stored where the next of
/// `arguments` points.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_scan_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) c_int
/// ```
///
/// SINCE: 1.1. LVO -508.
///
/// INPUTS:
/// - `stream`: a stream that may be read.
/// - `format`: the format, as C's `scanf` reads one; `libc_scan_buffer`
///   says what a directive may be.
/// - `arguments`: where the format's arguments come from: its `next` is
///   called once for each directive that stores, in the format's order,
///   always for a pointer (ARG_POINTER).
///
/// RESULT:
/// How many items were stored: fewer than the format has directives when
/// the input did not match one of them (the walk ends at the first that
/// fails, the byte that did not fit left unread), and 0 when the first
/// did not. `EOF` when the input ended, or could not be read, before any
/// item was stored. `EOF` with the stream's error mark and errno EBADF
/// for a stream that may not be read or has no handle; no argument is
/// asked for then.
///
/// BEHAVIOR:
/// C's `vfscanf`. The stream's bytes are read as `fgetc` reads them and
/// matched against the format as `libc_scan_buffer` matches a string's.
/// The one byte looked at past the last item is pushed back as by
/// `ungetc`, so the next read begins at it: after "%d" has read `42` from
/// a line, the newline is still to come. At the stream's end its end mark
/// is set, on an error of the file's its error mark; bytes that are no
/// UTF-8 under `%lc`, `%ls` or `%l[` set errno EILSEQ and no mark.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, or for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// NOTES:
/// - White space at a format's end reads on until a byte that is none
///   comes: on a console, `scanf("%d\n", ...)` waits for the line after
///   the number.
/// - It uses under a kilobyte of stack.
///
/// BUGS:
/// Those of `libc_scan_buffer`.
///
/// SEE ALSO:
/// `libc_scan_buffer`, `libc_print_stream`, `fgetc`, `ungetc`
pub fn libc_scan_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) callconv(.c) c_int {
    const one = _stream.of(stream);
    if (_stream.readHandle(base, one) == null) return libc.EOF;
    var from = Reader{ .base = base, .stream = one };
    const count = _scan.scan(base, &from.source, format, arguments);
    // The byte looked at and not taken goes back. There is room for it:
    // it came off the stack of bytes pushed back, or that was empty.
    if (from.source.held >= 0) {
        one.pushed[one.pushed_count] = @intCast(from.source.held);
        one.pushed_count += 1;
    }
    return count;
}

/// A source that is a stream.
const Reader = struct {
    source: _scan.Source = .{ .read = read },
    base: *LibCBase,
    stream: *_stream.Stream,

    fn read(source: *_scan.Source) c_int {
        const from: *Reader = @fieldParentPtr("source", source);
        return _stream.readByte(from.base, from.stream);
    }
};
