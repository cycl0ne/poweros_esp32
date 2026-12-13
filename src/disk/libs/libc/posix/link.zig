// SPDX-License-Identifier: MIT
//! link: a second name for a file.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");

/// Gives a file a second name: a hard link.
///
/// SYNOPSIS:
/// ```zig
/// fn link(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1604.
///
/// INPUTS:
/// - `from`: the file.
/// - `to`: the name it is to have as well, on the same volume.
///
/// RESULT:
/// 0. -1 with errno ENOENT when `from` is not there, EEXIST when `to`
/// is, EXDEV for two volumes, EPERM when the file system has no hard
/// links (the RAM disk, FAT) or none to a directory.
///
/// BEHAVIOR:
/// dos's `MakeLink` with a lock on `from`. Either name opens the file,
/// which stays until its last name is deleted.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `symlink`, `unlink`
pub fn link(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) callconv(.c) c_int {
    var from_buffer: _path.Buffer = undefined;
    var to_buffer: _path.Buffer = undefined;
    const from_name = _path.toDos(base, from, &from_buffer) orelse return -1;
    const to_name = _path.toDos(base, to, &to_buffer) orelse return -1;
    const lock = base.dos.Lock(from_name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    const made = base.dos.MakeLink(to_name, @intFromPtr(lock), false);
    if (!made) _errno.set(base, _path.linkError(base));
    base.dos.UnLock(lock);
    return if (made) 0 else -1;
}
