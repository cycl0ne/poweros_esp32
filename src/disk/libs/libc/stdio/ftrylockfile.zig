// SPDX-License-Identifier: MIT
//! ftrylockfile: a stream taken for the calling task if no other has it:
//! always 0 here.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Takes a stream for the calling task if no other has it; here it always
/// can.
///
/// SYNOPSIS:
/// ```zig
/// fn ftrylockfile(base: *LibCBase, stream: *libc.FILE) c_int
/// ```
///
/// SINCE: 1.1. LVO -496.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// 0: the stream is the caller's.
///
/// BEHAVIOR:
/// As `flockfile`: there is no lock, so there is none another task could
/// hold.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe: it does nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `flockfile`, `funlockfile`
pub fn ftrylockfile(_: *LibCBase, stream: *libc.FILE) callconv(.c) c_int {
    _ = stream;
    return 0;
}
