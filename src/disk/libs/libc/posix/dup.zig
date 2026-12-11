// SPDX-License-Identifier: MIT
//! dup: a second number for what a descriptor has open.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _fd = @import("_fd.zig");

/// Makes a second descriptor for what `fd` has open.
///
/// SYNOPSIS:
/// ```zig
/// fn dup(base: *LibCBase, fd: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1540.
///
/// INPUTS:
/// - `fd`: the descriptor.
///
/// RESULT:
/// The new descriptor: the lowest number that is free. -1 with errno
/// EBADF for a number that names nothing, EMFILE when 1024 are open.
///
/// BEHAVIOR:
/// Both numbers name one open file, directory or socket: one place in
/// the file, one set of flags (O_APPEND, O_NONBLOCK). It is closed
/// when the last of its numbers is. The new number's own flag
/// (FD_CLOEXEC) is clear.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the table is the opener's.
/// - Locks: the heap's, when the table grows.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `dup2`, `libc_fcntl`, `close`
pub fn dup(base: *LibCBase, fd: c_int) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    return _fd.attach(base, description, 0, 0) orelse -1;
}
