// SPDX-License-Identifier: MIT
//! rewind: a stream set back to its start.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const fseek = @import("fseek.zig").fseek;

/// Sets a stream back to its start.
///
/// SYNOPSIS:
/// ```zig
/// fn rewind(base: *LibCBase, stream: *libc.FILE) void
/// ```
///
/// SINCE: 1.0. LVO -348.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// BEHAVIOR:
/// `fseek(stream, 0, SEEK_SET)`, and then the stream's end and error
/// marks cleared, whether the seek worked or not. What was waiting to be
/// written is written first, and bytes pushed back are forgotten.
///
/// There is no answer: a caller that has to know whether the stream is
/// at its start sets errno to 0 before and reads it after, or calls
/// `fseek`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fseek`, `ftell`, `clearerr`
pub fn rewind(base: *LibCBase, stream: *libc.FILE) callconv(.c) void {
    const one = _stream.of(stream);
    _ = fseek(base, stream, 0, libc.SEEK_SET);
    one.flags &= ~(_stream.F_EOF | _stream.F_ERROR);
}
