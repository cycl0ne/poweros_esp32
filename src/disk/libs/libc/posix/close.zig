// SPDX-License-Identifier: MIT
//! close: a descriptor closed.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _fd = @import("_fd.zig");

/// Closes a descriptor.
///
/// SYNOPSIS:
/// ```zig
/// fn close(base: *LibCBase, fd: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1516.
///
/// INPUTS:
/// - `fd`: the descriptor.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, or what
/// dos's `Close` failed with when the file's last bytes could not be
/// written; the descriptor is closed all the same.
///
/// BEHAVIOR:
/// The number is free again. What was open under it - a file, a
/// directory, a socket - is closed when this was its last number
/// (`dup`). The record locks set through the descriptor are given
/// back. A file `unlink` could not delete because it was open is
/// deleted now.
///
/// 0, 1 and 2 are the process's own handles and stay open for it; the
/// number is free, and its standard stream (`stdin`, `stdout`,
/// `stderr`) is written out and fails every call from now on, until a
/// file is put under the number again (`dup2`, the next `open`).
///
/// A stream `fdopen` made on the descriptor has no handle afterwards
/// when the file was closed: every call on it fails.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `libc_open`, `dup`, `dup2`, `fdopen`
pub fn close(base: *LibCBase, fd: c_int) callconv(.c) c_int {
    return if (_fd.close(base, fd)) 0 else -1;
}
