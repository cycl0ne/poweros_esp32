// SPDX-License-Identifier: MIT
//! fstat: what a descriptor has open.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _fd = @import("_fd.zig");
const _stat = @import("_stat.zig");

/// Fills in what dos says of the file a descriptor has open.
///
/// SYNOPSIS:
/// ```zig
/// fn fstat(base: *LibCBase, fd: c_int, info: *libc.stat) c_int
/// ```
///
/// SINCE: 1.2. LVO -1620.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `info`: what is filled in.
///
/// RESULT:
/// 0. -1, `info` as it was, with errno EBADF for a number that names
/// nothing, or what dos's `ExamineFH` failed with.
///
/// BEHAVIOR:
/// A file is examined through its handle (dos's `ExamineFH`), a
/// directory through its lock, and `info` filled in as `stat` fills
/// it; the size counts what a stream on the handle has written and not
/// yet handed on. `st_dev` and `st_ino` are made from the file's name
/// the first time they are asked for and kept with the descriptor: the
/// same numbers `stat` answers for that name.
///
/// A console, and a handle whose handler examines nothing (NIL:), is a
/// character device: S_IFCHR, 0666, no size. A socket is S_IFSOCK.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `stat`, `fileno`, `isatty`
pub fn fstat(base: *LibCBase, fd: c_int, info: *libc.stat) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    var filled: libc.stat = .{};
    if (!_stat.ofDescription(base, description, &filled)) return -1;
    info.* = filled;
    return 0;
}
