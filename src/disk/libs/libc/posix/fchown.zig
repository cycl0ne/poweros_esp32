// SPDX-License-Identifier: MIT
//! fchown: the owner a file system keeps for an open file, set.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");
const _stat = @import("_stat.zig");

/// Sets the user and group numbers kept with the file a descriptor
/// has open.
///
/// SYNOPSIS:
/// ```zig
/// fn fchown(base: *LibCBase, fd: c_int, owner: libc.uid_t, group: libc.gid_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1704.
///
/// INPUTS:
/// - `fd`: a file's descriptor.
/// - `owner`, `group`: the numbers, as `chown` takes them.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, EINVAL for
/// a number above 65535.
///
/// BEHAVIOR:
/// As `chown`, for the name the open file has in its directory
/// (`ExamineFH`, `ParentOfFH`). What has no name to set an owner by -
/// a console, NIL:, a socket, a directory's descriptor - answers 0 and
/// keeps nothing, and so does a file system that keeps no owner: the
/// numbers mean nothing here, and a program that hands a file it made
/// to the user it runs as is not stopped for it.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `chown`, `fstat`
pub fn fchown(base: *LibCBase, fd: c_int, owner: libc.uid_t, group: libc.gid_t) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    var fib: dos.FileInfoBlock = .{};
    const examined = description.kind == .file and !description.console and base.dos.ExamineFH(description.handle, &fib);
    const info = _stat.ownerOf(base, &fib, owner, group) orelse return -1;
    if (!examined or info == _stat.ownerIn(&fib)) return 0;
    const directory = base.dos.ParentOfFH(description.handle) orelse return 0;
    defer base.dos.UnLock(directory);
    if (_fd.inDirectory(base, directory, @ptrCast(&fib.file_name), info, .own)) return 0;
    if (base.task.node.type != .process or _stat.ownerIgnored(base)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
