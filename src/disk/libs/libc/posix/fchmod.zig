// SPDX-License-Identifier: MIT
//! fchmod: an open file's protection set.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");
const _stat = @import("_stat.zig");

/// Sets the protection of the file a descriptor has open.
///
/// SYNOPSIS:
/// ```zig
/// fn fchmod(base: *LibCBase, fd: c_int, mode: libc.mode_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1628.
///
/// INPUTS:
/// - `fd`: the descriptor of a file or a directory.
/// - `mode`: the bits, as `chmod` reads them.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, EINVAL for
/// a socket, a console or a volume's root, or what dos failed with.
///
/// BEHAVIOR:
/// dos sets protection by name: the open file is examined for the name
/// it has (`ExamineFH`), the directory it stands in is locked
/// (`ParentOfFH`), and `SetProtection` called for that name from there
/// - so the file is found whatever became of the path it was opened
/// by. Whether a descriptor that is open goes on writing a file made
/// unwritable is its handler's business: one looks at the bits at each
/// write, another does not.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `chmod`, `fstat`
pub fn fchmod(base: *LibCBase, fd: c_int, mode: libc.mode_t) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    var fib: dos.FileInfoBlock = .{};
    var directory: ?*dos.FileLock = null;
    const found = switch (description.kind) {
        .file => !description.console and base.dos.ExamineFH(description.handle, &fib),
        .directory => base.dos.Examine(description.lock, &fib),
        else => false,
    };
    if (found) directory = if (description.kind == .file) base.dos.ParentOfFH(description.handle) else base.dos.ParentDir(description.lock);
    if (directory == null) {
        // A socket, a console, a volume's root, a task that is no
        // process: nothing dos sets a protection of.
        const code = if (found) 0 else base.dos.IoErr();
        _errno.set(base, if (description.kind == .socket or description.console or code == 0 or code == dos.ERROR_ACTION_NOT_KNOWN) libc.EINVAL else _stream.dosError(base));
        return -1;
    }
    defer base.dos.UnLock(directory);
    const bits = _stat.protectionOf(mode, fib.protection);
    if (bits == fib.protection or _fd.inDirectory(base, directory, @ptrCast(&fib.file_name), bits, .protect)) return 0;
    _errno.set(base, if (base.task.node.type != .process) libc.ENOSYS else _stream.dosError(base));
    return -1;
}
