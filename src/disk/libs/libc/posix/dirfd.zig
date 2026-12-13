// SPDX-License-Identifier: MIT
//! dirfd: a descriptor for a directory of `opendir`'s.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _dir = @import("_dir.zig");
const _fd = @import("_fd.zig");

/// The descriptor of an open directory.
///
/// SYNOPSIS:
/// ```zig
/// fn dirfd(base: *LibCBase, dir: *libc.DIR) c_int
/// ```
///
/// SINCE: 1.2. LVO -1660.
///
/// INPUTS:
/// - `dir`: a directory of `opendir`'s.
///
/// RESULT:
/// The descriptor. -1 with errno EMFILE or ENOMEM.
///
/// BEHAVIOR:
/// The first call makes a descriptor that borrows the directory's
/// lock, for `fstat` and `fchdir`; later calls answer the same number.
/// `closedir` closes it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `opendir`, `closedir`, `fchdir`, `fstat`
pub fn dirfd(base: *LibCBase, dir: *libc.DIR) callconv(.c) c_int {
    const one = _dir.of(dir);
    if (_dir.descriptor(base, one)) |fd| return fd;
    one.fd = _fd.open(base, .{ .kind = .directory, .lock = one.lock, .status = libc.O_RDONLY }, 0);
    return one.fd;
}
