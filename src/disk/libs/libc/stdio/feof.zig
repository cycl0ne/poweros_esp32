// SPDX-License-Identifier: MIT
//! feof: whether a read came to the stream's end.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// Whether a read came to the stream's end.
///
/// SYNOPSIS:
/// ```zig
/// fn feof(base: *LibCBase, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -204.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// Not 0 when the stream's end mark is set, 0 when it is not.
///
/// BEHAVIOR:
/// The mark is set by the read that found no more bytes, not by the one
/// that took the last: a file read to its last byte answers 0 until the
/// next read. `clearerr`, `fseek` and `ungetc` clear it. While it is
/// set every read answers the end without asking the file. errno is not
/// touched.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `ferror`, `clearerr`, `fgetc`
pub fn feof(base: *LibCBase, stream: *libc.FILE) callconv(.c) c_int {
    _ = base;
    return @intFromBool(_stream.of(stream).flags & _stream.F_EOF != 0);
}
