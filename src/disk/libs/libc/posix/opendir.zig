// SPDX-License-Identifier: MIT
//! opendir: a directory opened to have its names read.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _dir = @import("_dir.zig");
const _path = @import("_path.zig");

/// Opens a directory for `readdir`.
///
/// SYNOPSIS:
/// ```zig
/// fn opendir(base: *LibCBase, path: [*:0]const u8) ?*libc.DIR
/// ```
///
/// SINCE: 1.2. LVO -1644.
///
/// INPUTS:
/// - `path`: the directory; a volume's root (`Work:`) is one.
///
/// RESULT:
/// The directory. Null with errno ENOENT for nothing of that name,
/// ENOTDIR for a file, ENOMEM.
///
/// BEHAVIOR:
/// The directory is locked (dos's `Lock`, shared) and stays locked
/// until `closedir`: it cannot be deleted meanwhile. Its names are
/// listed at the first `readdir`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// OWNERSHIP:
/// The directory is the opener's until `closedir`; one left open is
/// unlocked when the library is closed.
///
/// SEE ALSO:
/// `readdir`, `rewinddir`, `closedir`, `dirfd`
pub fn opendir(base: *LibCBase, path: [*:0]const u8) callconv(.c) ?*libc.DIR {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return null;
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return null;
    };
    var fib: dos.FileInfoBlock = .{};
    if (!base.dos.Examine(lock, &fib)) {
        _errno.set(base, _stream.dosError(base));
        base.dos.UnLock(lock);
        return null;
    }
    if (!dos.isDirectory(fib.dir_entry_type)) {
        base.dos.UnLock(lock);
        _errno.set(base, libc.ENOTDIR);
        return null;
    }
    const dir = _dir.open(base, lock) orelse {
        base.dos.UnLock(lock);
        return null;
    };
    return @ptrCast(dir);
}
