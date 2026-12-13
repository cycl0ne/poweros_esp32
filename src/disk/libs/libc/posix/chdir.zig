// SPDX-License-Identifier: MIT
//! chdir: the process's current directory changed.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");

/// Makes a directory the current one.
///
/// SYNOPSIS:
/// ```zig
/// fn chdir(base: *LibCBase, path: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1592.
///
/// INPUTS:
/// - `path`: the directory.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, ENOTDIR for a
/// file, ENOSYS from a task that is no process and has no current
/// directory.
///
/// BEHAVIOR:
/// The directory is locked and made the process's current directory
/// (dos's `CurrentDir`): every path without a device is from there
/// now, for the library's calls and for every call of dos's the
/// process makes. The lock the process had when the first `chdir` was
/// made is kept, and put back when the library is closed - a command
/// leaves the shell's current directory as it found it.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process alone has a current directory.
///
/// NOTES:
/// The current directory is the process's, not the opener's: a library
/// that carries C code and calls this changes it for the program that
/// called the library.
///
/// SEE ALSO:
/// `fchdir`, `getcwd`
pub fn chdir(base: *LibCBase, path: [*:0]const u8) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    var fib: dos.FileInfoBlock = .{};
    if (!base.dos.Examine(lock, &fib)) {
        _errno.set(base, _stream.dosError(base));
        base.dos.UnLock(lock);
        return -1;
    }
    if (!dos.isDirectory(fib.dir_entry_type)) {
        base.dos.UnLock(lock);
        _errno.set(base, libc.ENOTDIR);
        return -1;
    }
    return if (_path.enter(base, lock)) 0 else -1;
}
