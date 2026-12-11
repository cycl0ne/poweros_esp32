// SPDX-License-Identifier: MIT
//! fflush: what a stream holds written out.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// What a stream holds written out; null: every stream of the opener.
/// 0, or EOF with errno.
///
/// SYNOPSIS:
/// ```zig
/// fn fflush(base: *LibCBase, stream: ?*libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -164.
///
/// INPUTS:
/// - `stream`: the stream; null for every stream the opener has, the
///   standard three among them.
///
/// RESULT:
/// 0. EOF when the bytes could not be written, the stream's error mark
/// set and errno saying why (ENOSPC for a full disk); EOF with errno
/// EBADF for a stream without a handle. With null, EOF when any stream
/// failed; the others are written out all the same.
///
/// BEHAVIOR:
/// The bytes dos holds for the stream go to the file's handler (dos's
/// `Flush`); what could not be written stays in the buffer for the next
/// try. A stream opened for reading alone is left as it is, and answers
/// 0. On a stream opened for both, what was read ahead is handed back
/// too: the handler then stands where the stream does, and a read may
/// follow a write, or a write a read. Bytes pushed back stay.
///
/// With null, a standard stream that has no handle is passed over.
///
/// CONTEXT:
/// - Waits: yes, when there is something to write: for the file's
///   handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// The bytes are with the handler after it, which is as far as dos's
/// `Flush` reaches: whether they are on the disk is the file system's
/// business.
///
/// SEE ALSO:
/// `fclose`, `setvbuf`, `fseek`
pub fn fflush(base: *LibCBase, stream: ?*libc.FILE) callconv(.c) c_int {
    const file = stream orelse return if (_stream.flushAll(base)) 0 else libc.EOF;
    return if (_stream.flush(base, _stream.of(file))) 0 else libc.EOF;
}
