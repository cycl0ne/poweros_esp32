// SPDX-License-Identifier: MIT
//! fsync: what was written to a descriptor made to last.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// Has a file's handler write out what it holds.
///
/// SYNOPSIS:
/// ```zig
/// fn fsync(base: *LibCBase, fd: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1556.
///
/// INPUTS:
/// - `fd`: the descriptor of a file or a directory.
///
/// RESULT:
/// 0. -1 with errno EBADF for a number that names nothing, EINVAL for
/// a socket, or what the writing failed with (ENOSPC, EIO).
///
/// BEHAVIOR:
/// What a stream on the same handle holds to be written goes to the
/// handler (dos's `Flush`), and the handler is told to write out what
/// it holds itself (ACTION_FLUSH): a file system writes its blocks to
/// the medium, as far as the medium's device lets it. A handler that
/// does not know the packet has nothing to write. For a directory's
/// descriptor nothing is done.
///
/// `fdatasync` is this call under a second name: dos does not tell a
/// file's bytes from what it keeps about the file.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler and its medium.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// BUGS:
/// ACTION_FLUSH is asked of the handler as a whole: it writes out all
/// its files, not this one alone.
///
/// SEE ALSO:
/// `write`, `fflush`, `close`
pub fn fsync(base: *LibCBase, fd: c_int) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    switch (description.kind) {
        .directory => return 0,
        .file => {},
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    }
    const handle = description.handle orelse return 0;
    if (!base.dos.Flush(handle)) {
        _errno.set(base, _stream.dosError(base));
        return -1;
    }
    const port = handle.task orelse return 0;
    if (base.dos.DoPkt(port, @intFromEnum(dos.ActionCode.flush), 0, 0, 0, 0, 0) == dos.DOSFALSE) {
        const code = base.dos.IoErr();
        if (code != 0 and code != dos.ERROR_ACTION_NOT_KNOWN and code != dos.ERROR_NOT_IMPLEMENTED and code != dos.ERROR_NO_PROCESS) {
            _errno.set(base, _stream.dosError(base));
            return -1;
        }
    }
    return 0;
}
