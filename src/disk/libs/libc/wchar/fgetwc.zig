// SPDX-License-Identifier: MIT
//! fgetwc: the next wide character of a stream, read as UTF-8; WEOF at
//! its end, and with errno EILSEQ for bytes that are no character.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Reads the next wide character of a stream.
///
/// SYNOPSIS:
/// ```zig
/// fn fgetwc(base: *LibCBase, stream: *libc.FILE) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1400.
///
/// INPUTS:
/// - `stream`: the stream, opened for reading.
///
/// RESULT:
/// The character. `WEOF` at the stream's end, the end mark set; on an
/// error of the file's, the error mark set and errno saying which; and
/// with the error mark and errno EILSEQ when the bytes are no character,
/// or the file ends inside one.
///
/// BEHAVIOR:
/// Bytes are read until they are one character of UTF-8, one to four of
/// them. A byte that cannot go on a character begun is left to be read
/// again, so the call after an EILSEQ begins at it; a byte that can begin
/// none is passed over. The stream becomes a wide one if it had no
/// orientation. `getwc` is this call under a second name.
///
/// A wide character on a stream is its UTF-8: the stream is the same one
/// the calls of bytes read and write, and the two may be mixed on it.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler, or for someone to type.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do for a stream of `fopen`; a standard stream
///   is a Process's.
///
/// SEE ALSO:
/// `getwchar`, `fgetws`, `ungetwc`, `fputwc`, `fgetc`
pub fn fgetwc(base: *LibCBase, stream: *libc.FILE) callconv(.c) libc.wint_t {
    return _wstream.getOrWeof(base, _stream.of(stream));
}
