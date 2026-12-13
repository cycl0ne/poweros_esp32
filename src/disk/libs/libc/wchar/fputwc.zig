// SPDX-License-Identifier: MIT
//! fputwc: a wide character written to a stream as UTF-8; the character,
//! or WEOF with errno.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Writes a wide character to a stream.
///
/// SYNOPSIS:
/// ```zig
/// fn fputwc(base: *LibCBase, character: libc.wchar_t, stream: *libc.FILE) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1408.
///
/// INPUTS:
/// - `character`: the character: a Unicode code point.
/// - `stream`: the stream, opened for writing.
///
/// RESULT:
/// The character. `WEOF` with the stream's error mark set: errno EILSEQ
/// for a number that is no character, of which nothing is written, and
/// else what the write failed with.
///
/// BEHAVIOR:
/// The character's UTF-8 is written, one to four bytes in one piece. The
/// stream becomes a wide one if it had no orientation. `putwc` is this
/// call under a second name.
///
/// A wide character on a stream is its UTF-8: the stream is the same one
/// the calls of bytes read and write, and the two may be mixed on it.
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
/// `putwchar`, `fputws`, `fgetwc`, `fputc`
pub fn fputwc(base: *LibCBase, character: libc.wchar_t, stream: *libc.FILE) callconv(.c) libc.wint_t {
    return _wstream.put(base, _stream.of(stream), character);
}
