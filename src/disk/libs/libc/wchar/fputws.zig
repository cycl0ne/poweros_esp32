// SPDX-License-Identifier: MIT
//! fputws: a wide string written to a stream as UTF-8, without its NUL;
//! not below 0, or -1 with errno.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");
const _wide = @import("_wide.zig");

/// Writes a wide string to a stream.
///
/// SYNOPSIS:
/// ```zig
/// fn fputws(base: *LibCBase, text: [*:0]const libc.wchar_t, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.1. LVO -1420.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `stream`: the stream, opened for writing.
///
/// RESULT:
/// 0 when all of it was written. -1 with the stream's error mark set:
/// errno EILSEQ when the string holds a number that is no character -
/// what stands before it was written -, and else what the write failed
/// with.
///
/// BEHAVIOR:
/// Each character's UTF-8 is written, the string's NUL not; no newline is
/// added. The stream becomes a wide one if it had no orientation.
///
/// CONTEXT:
/// - Waits: yes, when dos's buffer is written out: for the file's
///   handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// SEE ALSO:
/// `fputwc`, `fgetws`, `fputs`
pub fn fputws(base: *LibCBase, text: [*:0]const libc.wchar_t, stream: *libc.FILE) callconv(.c) c_int {
    const one = _stream.of(stream);
    _wstream.orient(one);
    // Gathered, so that a stream that holds nothing back is handed
    // pieces of some length.
    var bytes: [256]u8 = undefined;
    var held: usize = 0;
    var at = text;
    while (at[0] != 0) : (at += 1) {
        if (held + 4 > bytes.len) {
            if (_stream.write(base, one, &bytes, held) != held) return -1;
            held = 0;
        }
        const length = _wide.encode(at[0], bytes[held..][0..4]);
        if (length == 0) {
            _ = _stream.write(base, one, &bytes, held);
            _stream.fail(base, one, libc.EILSEQ);
            return -1;
        }
        held += length;
    }
    if (_stream.write(base, one, &bytes, held) != held) return -1;
    return 0;
}
