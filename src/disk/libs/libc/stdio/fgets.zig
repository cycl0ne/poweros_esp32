// SPDX-License-Identifier: MIT
//! fgets: a line read into `buffer`, at most `size` - 1 bytes, its
//! newline kept.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// A line read into `buffer`, at most `size` - 1 bytes, its newline
/// kept; null at the end before any byte.
///
/// SYNOPSIS:
/// ```zig
/// fn fgets(base: *LibCBase, buffer: [*]u8, size: c_int, stream: *libc.FILE) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -392.
///
/// INPUTS:
/// - `buffer`: where the line goes.
/// - `size`: how many bytes `buffer` has, the NUL counted.
/// - `stream`: a stream that may be read.
///
/// RESULT:
/// `buffer`, holding the bytes read and a NUL after them. Null when the
/// stream ends before any byte, its end mark set and `buffer` as it
/// was; null on an error, the error mark set, errno saying why, and
/// `buffer` holding what came before it; null, nothing touched, for a
/// `size` of 0 or less.
///
/// BEHAVIOR:
/// Bytes are read until a newline, which is kept, until `size` - 1 of
/// them are in the buffer, or until the stream ends. A line longer than
/// the buffer comes in pieces: the next call reads on where this one
/// stopped. A line the stream's end cuts short is answered as it is,
/// with the end mark set. With a `size` of 1 the buffer gets its NUL
/// and the stream is not read. A NUL in the file is a byte like any
/// other, and hides what follows it in the buffer from C's strings.
///
/// CONTEXT:
/// - Waits: yes, when dos's buffer is empty: for the file's handler,
///   and at a console for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// Reading a console writes the opener's standard output and error
/// stream out first, so that what was asked can be seen.
///
/// SEE ALSO:
/// `fgetc`, `fputs`, `feof`, `ferror`
pub fn fgets(base: *LibCBase, buffer: [*]u8, size: c_int, stream: *libc.FILE) callconv(.c) ?[*:0]u8 {
    if (size <= 0) return null;
    const one = _stream.of(stream);
    const most: usize = @intCast(size - 1);
    var count: usize = 0;
    while (count < most) {
        const byte = _stream.readByte(base, one);
        if (byte < 0) {
            // The end mark is what stops a read short of an error: the
            // error mark may stand from a call before this one.
            if (one.flags & _stream.F_EOF == 0) {
                buffer[count] = 0;
                return null;
            }
            if (count == 0) return null;
            break;
        }
        buffer[count] = @intCast(byte);
        count += 1;
        if (byte == '\n') break;
    }
    buffer[count] = 0;
    return @ptrCast(buffer);
}
