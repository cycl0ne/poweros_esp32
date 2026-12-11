// SPDX-License-Identifier: MIT
//! ftell: the place in a stream, in bytes from its start.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");

/// The place in a stream, in bytes from its start; -1 with errno when
/// it has none.
///
/// SYNOPSIS:
/// ```zig
/// fn ftell(base: *LibCBase, stream: *libc.FILE) c_long
/// ```
///
/// SINCE: 1.0. LVO -200.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// How many bytes lie between the file's start and the byte the stream
/// reads or writes next. -1 with errno EBADF for a stream without a
/// handle, ESPIPE for a console and for a handler that knows no
/// seeking; -1 with what dos failed with, the stream's error mark set,
/// when the bytes waiting to be written could not be.
///
/// BEHAVIOR:
/// The place is the handler's, asked by dos's `Seek` with no way to go,
/// which empties the handle's buffer first: so bytes written and still
/// waiting are counted, and bytes read ahead are not. Each byte pushed
/// back takes one off; the answer does not go below 0, which is all
/// that can be said of a byte pushed back before the file's start. The
/// stream's marks and the bytes pushed back are as they were.
///
/// A stream opened by "a" answers 0 until it is written, then the place
/// after its last write.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// NOTES:
/// It costs what a `fflush` costs, and on a stream being read the bytes
/// read ahead as well, which are read again: a loop that asks after
/// every byte is slow.
///
/// SEE ALSO:
/// `fseek`, `ungetc`
pub fn ftell(base: *LibCBase, stream: *libc.FILE) callconv(.c) c_long {
    const one = _stream.of(stream);
    const handle = _stream.settledHandle(base, one) orelse return -1;
    const at = base.dos.Seek(handle, 0, dos.OFFSET_CURRENT);
    if (at < 0) {
        _errno.set(base, _stream.seekError(base));
        return -1;
    }
    return @max(at - one.pushed_count, 0);
}
