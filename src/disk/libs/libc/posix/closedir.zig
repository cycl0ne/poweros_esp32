// SPDX-License-Identifier: MIT
//! closedir: a directory of `opendir`'s closed.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _dir = @import("_dir.zig");

/// Closes a directory.
///
/// SYNOPSIS:
/// ```zig
/// fn closedir(base: *LibCBase, dir: *libc.DIR) c_int
/// ```
///
/// SINCE: 1.2. LVO -1656.
///
/// INPUTS:
/// - `dir`: a directory of `opendir`'s.
///
/// RESULT:
/// 0. -1 with errno EBADF for a pointer that is no open directory of
/// the opener's, which is not touched.
///
/// BEHAVIOR:
/// The directory's lock is given back, its listing and its memory
/// freed, and the descriptor `dirfd` made for it closed.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `opendir`, `dirfd`
pub fn closedir(base: *LibCBase, dir: *libc.DIR) callconv(.c) c_int {
    const one = _dir.of(dir);
    if (!_dir.isOpen(base, one)) {
        _errno.set(base, libc.EBADF);
        return -1;
    }
    _dir.close(base, one);
    return 0;
}
