// SPDX-License-Identifier: MIT
//! access: whether a file is there, and may be read, written or run.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Whether a file is there and allows what `mode` asks.
///
/// SYNOPSIS:
/// ```zig
/// fn access(base: *LibCBase, path: [*:0]const u8, mode: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1576.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `mode`: F_OK for whether it is there, or any of R_OK, W_OK and
///   X_OK.
///
/// RESULT:
/// 0 when it is there and allows all that was asked. -1 with errno
/// ENOENT for nothing of that name, EACCES when its protection forbids
/// one of them, EINVAL for a `mode` with other bits.
///
/// BEHAVIOR:
/// The file is locked and examined, and its protection bits compared:
/// R_OK wants reading allowed, W_OK writing, X_OK executing; a
/// directory always allows X_OK. A file somebody has for itself alone
/// (opened by dos's MODE_NEWFILE) cannot be examined: it is there, and
/// is taken to allow everything.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// BUGS:
/// W_OK does not look at whether the disk itself can be written.
///
/// SEE ALSO:
/// `stat`, `chmod`
pub fn access(base: *LibCBase, path: [*:0]const u8, mode: c_int) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    if (mode & ~(libc.R_OK | libc.W_OK | libc.X_OK) != 0) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        if (base.dos.IoErr() == dos.ERROR_OBJECT_IN_USE) return 0;
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    var fib: dos.FileInfoBlock = .{};
    const examined = base.dos.Examine(lock, &fib);
    if (!examined) _errno.set(base, _stream.dosError(base));
    base.dos.UnLock(lock);
    if (!examined) return -1;
    const allowed = _stat.modeOf(fib.protection, dos.isDirectory(fib.dir_entry_type));
    if ((mode & libc.R_OK != 0 and allowed & libc.S_IRUSR == 0) or
        (mode & libc.W_OK != 0 and allowed & libc.S_IWUSR == 0) or
        (mode & libc.X_OK != 0 and allowed & libc.S_IXUSR == 0))
    {
        _errno.set(base, libc.EACCES);
        return -1;
    }
    return 0;
}
