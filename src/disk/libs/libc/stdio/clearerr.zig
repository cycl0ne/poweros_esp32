// SPDX-License-Identifier: MIT
//! clearerr: the stream's end and error marks cleared.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// The stream's end and error marks cleared.
///
/// SYNOPSIS:
/// ```zig
/// fn clearerr(base: *LibCBase, stream: *libc.FILE) void
/// ```
///
/// SINCE: 1.0. LVO -212.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// BEHAVIOR:
/// `feof` and `ferror` answer 0 after it. The next read asks the file
/// again: a console that gave an end of input is read on, and a file
/// that has grown since gives its new bytes. Nothing else of the stream
/// changes - not its place, not the bytes pushed back - and what made a
/// call fail is not mended by it. errno is not touched.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe, on a stream no other code is using.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `feof`, `ferror`
pub fn clearerr(base: *LibCBase, stream: *libc.FILE) callconv(.c) void {
    _ = base;
    _stream.of(stream).flags &= ~(_stream.F_EOF | _stream.F_ERROR);
}
