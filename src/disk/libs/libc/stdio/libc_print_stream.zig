// SPDX-License-Identifier: MIT
//! libc_print_stream: text made by a printf format and written to a
//! stream, each argument asked of `arguments`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _format = @import("_format.zig");
const _errno = @import("../context/_errno.zig");

/// Text made by a printf format and written to a stream, each argument
/// asked of `arguments`; the bytes written, or below 0 on an error.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_print_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) c_int
/// ```
///
/// SINCE: 1.0. LVO -440.
///
/// INPUTS:
/// - `stream`: a stream that may be written.
/// - `format`: the format, as C's `printf` reads one; `libc_print_buffer`
///   says what a directive may be.
/// - `arguments`: where the format's arguments come from: its `next`
///   is called once for each, in the format's order, with the kind
///   wanted.
///
/// RESULT:
/// How many bytes were written. -1 on an error, the stream's error
/// mark set and errno saying why: EBADF for a stream that may not be
/// written or has no handle - no argument is asked for then -,
/// otherwise what dos failed with. -1 with errno EOVERFLOW for a text
/// longer than INT_MAX bytes, of which the beginning was written. -1
/// with errno EILSEQ when `%lc` or `%ls` is handed a number that is no
/// character (1.1); what stands before that directive was written, and
/// the stream's error mark is not set.
///
/// BEHAVIOR:
/// C's `vfprintf`. The text is what `libc_print_buffer` makes of the
/// same format and arguments, written as `fwrite` writes: into dos's
/// buffer for the handle, at the file's end on a stream opened by "a".
/// It goes there in pieces as it is made, so a write that fails leaves
/// the beginning of the text in the stream; the rest of the format is
/// then left unread, and its arguments unasked.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// It uses under two kilobytes of stack, most of it for a
/// floating-point number, and no memory beyond it.
///
/// BUGS:
/// That of `libc_print_buffer`: a `long double` is printed as the
/// double it was handed over as. (Until 1.1 `%lc` and `%ls` were `%c`
/// and `%s`.)
///
/// SEE ALSO:
/// `libc_print_buffer`, `fwrite`, `fflush`
pub fn libc_print_stream(base: *LibCBase, stream: *libc.FILE, format: [*:0]const u8, arguments: *libc.Arguments) callconv(.c) c_int {
    const one = _stream.of(stream);
    if (_stream.writeHandle(base, one) == null) return -1;
    var out = Writer{ .base = base, .stream = one };
    _format.format(&out.sink, format, arguments);
    out.flush();
    if (out.sink.failed) return -1;
    if (out.sink.illegal) {
        _errno.set(base, libc.EILSEQ);
        return -1;
    }
    if (out.sink.overflow) {
        _errno.set(base, libc.EOVERFLOW);
        return -1;
    }
    return @intCast(out.sink.count);
}

/// A sink that writes to a stream, the small pieces a format is made of
/// gathered into larger ones first.
const Writer = struct {
    sink: _format.Sink = .{ .write = write, .repeat = repeat },
    base: *LibCBase,
    stream: *_stream.Stream,
    held: [128]u8 = undefined,
    used: usize = 0,

    fn write(sink: *_format.Sink, bytes: []const u8) void {
        const out: *Writer = @fieldParentPtr("sink", sink);
        if (bytes.len > out.held.len - out.used) out.flush();
        if (bytes.len >= out.held.len) return out.put(bytes);
        @memcpy(out.held[out.used..][0..bytes.len], bytes);
        out.used += bytes.len;
    }

    fn repeat(sink: *_format.Sink, byte: u8, times: usize) void {
        const out: *Writer = @fieldParentPtr("sink", sink);
        var left = times;
        while (left > 0 and !sink.failed) {
            const count = @min(left, out.held.len - out.used);
            @memset(out.held[out.used..][0..count], byte);
            out.used += count;
            left -= count;
            if (out.used == out.held.len) out.flush();
        }
    }

    /// What is gathered, written.
    fn flush(out: *Writer) void {
        if (out.used == 0) return;
        const count = out.used;
        out.used = 0;
        out.put(out.held[0..count]);
    }

    fn put(out: *Writer, bytes: []const u8) void {
        if (out.sink.failed) return;
        if (_stream.write(out.base, out.stream, bytes.ptr, bytes.len) != bytes.len) out.sink.failed = true;
    }
};
