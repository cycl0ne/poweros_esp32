// SPDX-License-Identifier: MIT
//! fgetws: a line of a stream read as wide characters: at most `size` - 1
//! of them, up to and with the newline; `buffer`, or null at the end and
//! on an error.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Reads a line of a stream as wide characters.
///
/// SYNOPSIS:
/// ```zig
/// fn fgetws(base: *LibCBase, buffer: [*]libc.wchar_t, size: c_int, stream: *libc.FILE) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1416.
///
/// INPUTS:
/// - `buffer`: where the line goes: `size` wide characters.
/// - `size`: how many wide characters `buffer` has room for, the NUL
///   counted.
/// - `stream`: the stream, opened for reading.
///
/// RESULT:
/// `buffer`, holding a wide string. Null when the stream was at its end
/// before a character was read, `buffer` left as it was; null on an error
/// - of the file's, or errno EILSEQ for bytes that are no character -,
/// `buffer` then holding the characters read before it and a NUL; null
/// for a `size` below 1.
///
/// BEHAVIOR:
/// `fgets` in wide characters: they are read as `fgetwc` reads them until
/// `size` - 1 are stored, a newline is, or the stream ends. A NUL is
/// always put behind them.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, or for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// SEE ALSO:
/// `fgetwc`, `fputws`, `fgets`
pub fn fgetws(base: *LibCBase, buffer: [*]libc.wchar_t, size: c_int, stream: *libc.FILE) callconv(.c) ?[*:0]libc.wchar_t {
    if (size <= 0) return null;
    const one = _stream.of(stream);
    const most: usize = @intCast(size - 1);
    var count: usize = 0;
    while (count < most) {
        switch (_wstream.get(base, one)) {
            .character => |character| {
                buffer[count] = character;
                count += 1;
                if (character == '\n') break;
            },
            .end => {
                if (count == 0) return null;
                break;
            },
            .failed => {
                buffer[count] = 0;
                return null;
            },
        }
    }
    buffer[count] = 0;
    return @ptrCast(buffer);
}
