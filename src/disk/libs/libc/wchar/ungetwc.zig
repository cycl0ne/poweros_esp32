// SPDX-License-Identifier: MIT
//! ungetwc: a wide character pushed back onto a stream, to be read next;
//! the character, or WEOF.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");
const _wstream = @import("_wstream.zig");

/// Pushes a wide character back onto a stream.
///
/// SYNOPSIS:
/// ```zig
/// fn ungetwc(base: *LibCBase, character: libc.wint_t, stream: *libc.FILE) libc.wint_t
/// ```
///
/// SINCE: 1.1. LVO -1424.
///
/// INPUTS:
/// - `character`: the character; `WEOF` pushes nothing back and is
///   answered.
/// - `stream`: the stream, opened for reading.
///
/// RESULT:
/// The character. `WEOF` when it is `WEOF`; with errno EBADF for a stream
/// that may not be read; with errno EILSEQ for a number that is no
/// character; and when there is no room for its bytes.
///
/// BEHAVIOR:
/// The character's UTF-8 is pushed back, where `ungetc` pushes its bytes:
/// the stream has room for eight, so one wide character always goes back
/// after a read, two of any kind do, and eight of ASCII. The end mark is
/// cleared. A call that moves the stream - `fseek`, `rewind`, `fsetpos` -
/// drops what was pushed back.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe on a stream no other task uses.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fgetwc`, `ungetc`
pub fn ungetwc(base: *LibCBase, character: libc.wint_t, stream: *libc.FILE) callconv(.c) libc.wint_t {
    return _wstream.unget(base, _stream.of(stream), character);
}
