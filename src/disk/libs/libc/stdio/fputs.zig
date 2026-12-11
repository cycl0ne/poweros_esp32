// SPDX-License-Identifier: MIT
//! fputs: a string written without its NUL.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// A string written without its NUL; 0 or above, or EOF on an error.
///
/// SYNOPSIS:
/// ```zig
/// fn fputs(base: *LibCBase, text: [*:0]const u8, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -188.
///
/// INPUTS:
/// - `text`: the string.
/// - `stream`: a stream that may be written.
///
/// RESULT:
/// 0. EOF on an error, the stream's error mark set and errno saying
/// why: EBADF for a stream that may not be written or has no handle,
/// otherwise what dos failed with.
///
/// BEHAVIOR:
/// The string's bytes are written as `fwrite` writes them, and nothing
/// after them: no newline, as C's `puts` adds one. An empty string
/// writes nothing and answers 0, whatever the stream.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fputc`, `fwrite`, `fgets`, `fflush`
pub fn fputs(base: *LibCBase, text: [*:0]const u8, stream: *libc.FILE) callconv(.c) c_int {
    const length = std.mem.len(text);
    if (_stream.write(base, _stream.of(stream), text, length) != length) return libc.EOF;
    return 0;
}
