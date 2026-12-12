// SPDX-License-Identifier: MIT
//! funlockfile: a stream given up again after flockfile: nothing here.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Gives a stream up again after `flockfile`; here it does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn funlockfile(base: *LibCBase, stream: *libc.FILE) void
/// ```
///
/// SINCE: 1.1. LVO -500.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// As `flockfile`: there is no lock to give back.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe: it does nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `flockfile`, `ftrylockfile`
pub fn funlockfile(_: *LibCBase, stream: *libc.FILE) callconv(.c) void {
    _ = stream;
}
