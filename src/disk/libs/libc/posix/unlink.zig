// SPDX-License-Identifier: MIT
//! unlink: a file deleted.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _path = @import("_path.zig");

/// Deletes a file.
///
/// SYNOPSIS:
/// ```zig
/// fn unlink(base: *LibCBase, path: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1580.
///
/// INPUTS:
/// - `path`: the file, or a link.
///
/// RESULT:
/// 0. -1 with errno ENOENT for no such file, EISDIR for a directory,
/// EACCES for a file protected from deleting, EBUSY for one another
/// program has open, EROFS for a disk that cannot be written.
///
/// BEHAVIOR:
/// dos's `DeleteFile`, which a directory is kept from: `rmdir` deletes
/// those. A soft link is deleted itself, not what it leads to.
///
/// dos deletes no file that is open. POSIX does, and programs count on
/// it - a file made, opened and unlinked at once is the temporary file
/// nobody else can find. So a file one of the opener's own descriptors
/// has open is marked, the call answers 0, and the file is deleted
/// when the last of those descriptors is closed, or with the library.
/// Until then it is still to be seen under its name.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// BUGS:
/// - A file a stream has open (`fopen`) is not marked: EBUSY, as
///   `remove` answers. Close the stream first.
/// - A file marked and still open keeps its name: `stat` finds it and
///   `open` with O_EXCL is refused.
///
/// SEE ALSO:
/// `remove`, `rmdir`, `close`
pub fn unlink(base: *LibCBase, path: [*:0]const u8) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    if (base.dos.Lock(name, dos.SHARED_LOCK)) |lock| {
        var fib: dos.FileInfoBlock = .{};
        const examined = base.dos.Examine(lock, &fib);
        base.dos.UnLock(lock);
        // A lock follows a soft link: one that leads to a directory is
        // still a link, and is deleted.
        var target: _path.Buffer = undefined;
        if (examined and dos.isDirectory(fib.dir_entry_type) and _path.readLink(base, name, &target, target.len) < 0) {
            _errno.set(base, libc.EISDIR);
            return -1;
        }
    }
    if (base.dos.DeleteFile(name)) return 0;
    const code = base.dos.IoErr();
    if (code == dos.ERROR_OBJECT_IN_USE and _fd.doom(base, name)) return 0;
    const reason = _errno.fromDos(code);
    _errno.set(base, if (reason == 0) libc.EIO else reason);
    return -1;
}
