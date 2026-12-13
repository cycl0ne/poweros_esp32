// SPDX-License-Identifier: MIT
//! truncate: a file cut or grown to a length, by its name.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");

/// Makes a file `length` bytes long.
///
/// SYNOPSIS:
/// ```zig
/// fn truncate(base: *LibCBase, path: [*:0]const u8, length: libc.off_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1564.
///
/// INPUTS:
/// - `path`: the file.
/// - `length`: the bytes it is to have.
///
/// RESULT:
/// 0. -1 with errno EINVAL for a negative length, ENOENT for no such
/// file, EISDIR for a directory, EBUSY for a file somebody has for
/// itself alone, EACCES for one protected from writing, ENOSPC.
///
/// BEHAVIOR:
/// The file is opened (dos's MODE_OLDFILE), sized with `SetFileSize`
/// and closed. A file made longer gains zeros.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `ftruncate`
pub fn truncate(base: *LibCBase, path: [*:0]const u8, length: libc.off_t) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    if (length < 0) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const handle = base.dos.Open(name, dos.MODE_OLDFILE) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    var done = true;
    if (base.dos.SetFileSize(handle, length, dos.OFFSET_BEGINNING) < 0) {
        _errno.set(base, _stream.dosError(base));
        done = false;
    }
    if (!base.dos.Close(handle) and done) {
        _errno.set(base, _stream.dosError(base));
        done = false;
    }
    return if (done) 0 else -1;
}
