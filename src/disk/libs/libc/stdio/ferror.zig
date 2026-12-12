// SPDX-License-Identifier: MIT
//! ferror: whether a read or a write of the stream failed.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// Whether a read or a write of the stream failed.
///
/// SYNOPSIS:
/// ```zig
/// fn ferror(base: *LibCBase, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.0. LVO -420.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// Not 0 when the stream's error mark is set, 0 when it is not.
///
/// BEHAVIOR:
/// The mark is set by a read or a write that failed - the handler's
/// refusal, a full disk, a stream used the way it was not opened for,
/// a stream without a handle - and by an `fflush`, `fseek` or `ftell`
/// that could not write the waiting bytes out. It stays until
/// `clearerr` clears it; a call that goes well does not. errno, which
/// said why at the time, is not touched here.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `feof`, `clearerr`
pub fn ferror(base: *LibCBase, stream: *libc.FILE) callconv(.c) c_int {
    _ = base;
    return @intFromBool(_stream.of(stream).flags & _stream.F_ERROR != 0);
}
