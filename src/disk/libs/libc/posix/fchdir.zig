// SPDX-License-Identifier: MIT
//! fchdir: the process's current directory changed to an open one.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");
const _path = @import("_path.zig");

/// Makes the directory a descriptor has open the current one.
///
/// SYNOPSIS:
/// ```zig
/// fn fchdir(base: *LibCBase, fd: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1596.
///
/// INPUTS:
/// - `fd`: a directory's descriptor, from `open` or `dirfd`.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, ENOTDIR for
/// a file or a socket, ENOSYS from a task that is no process.
///
/// BEHAVIOR:
/// As `chdir`, with a copy of the descriptor's lock (dos's `DupLock`):
/// the descriptor stays open. A program keeps where it is with
/// `open(".", O_RDONLY)` and comes back with this.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process alone has a current directory.
///
/// SEE ALSO:
/// `chdir`, `getcwd`, `dirfd`
pub fn fchdir(base: *LibCBase, fd: c_int) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    if (description.kind != .directory) {
        _errno.set(base, libc.ENOTDIR);
        return -1;
    }
    const lock = base.dos.DupLock(description.lock) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    return if (_path.enter(base, lock)) 0 else -1;
}
