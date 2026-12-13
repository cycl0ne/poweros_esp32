// SPDX-License-Identifier: MIT
//! chown: the owner a file system keeps for a file, set.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Sets the user and group numbers kept with a file.
///
/// SYNOPSIS:
/// ```zig
/// fn chown(base: *LibCBase, path: [*:0]const u8, owner: libc.uid_t, group: libc.gid_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1700.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `owner`: the user's number, 0 to 65535; `(uid_t)-1` to leave it.
/// - `group`: the group's number, 0 to 65535; `(gid_t)-1` to leave it.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, EINVAL for a
/// number above 65535, EROFS.
///
/// BEHAVIOR:
/// dos's `SetOwner`: the two numbers are kept with the file where its
/// file system keeps them, and `stat` answers them as `st_uid` and
/// `st_gid`. They mean nothing to PowerOS, which has no users: nobody
/// is let in or kept out by them. A file system that keeps no owner
/// answers 0 and keeps nothing. `lchown` is this call under a second
/// name: dos follows links.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `fchown`, `stat`, `getuid`
pub fn chown(base: *LibCBase, path: [*:0]const u8, owner: libc.uid_t, group: libc.gid_t) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var fib: dos.FileInfoBlock = .{};
    if (!_stat.examine(base, name, &fib)) return -1;
    const info = _stat.ownerOf(base, &fib, owner, group) orelse return -1;
    if (info == _stat.ownerIn(&fib) or base.dos.SetOwner(name, info)) return 0;
    if (_stat.ownerIgnored(base)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
