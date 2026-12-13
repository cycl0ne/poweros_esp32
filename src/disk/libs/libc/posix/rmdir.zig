// SPDX-License-Identifier: MIT
//! rmdir: an empty directory deleted.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Deletes a directory that holds nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn rmdir(base: *LibCBase, path: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1584.
///
/// INPUTS:
/// - `path`: the directory.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, ENOTDIR for a
/// file, ENOTEMPTY for a directory that holds something, EBUSY for one
/// that is somebody's current directory or locked, EACCES for one
/// protected from deleting.
///
/// BEHAVIOR:
/// The object is examined, and dos's `DeleteFile` deletes it when it
/// is a directory.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `mkdir`, `unlink`, `remove`
pub fn rmdir(base: *LibCBase, path: [*:0]const u8) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var fib: dos.FileInfoBlock = .{};
    if (!_stat.examine(base, name, &fib)) return -1;
    if (!dos.isDirectory(fib.dir_entry_type)) {
        _errno.set(base, libc.ENOTDIR);
        return -1;
    }
    if (base.dos.DeleteFile(name)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
