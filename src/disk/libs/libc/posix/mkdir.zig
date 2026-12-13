// SPDX-License-Identifier: MIT
//! mkdir: a directory made.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Makes a directory.
///
/// SYNOPSIS:
/// ```zig
/// fn mkdir(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1588.
///
/// INPUTS:
/// - `path`: the directory to make. The one it is to stand in must be
///   there.
/// - `mode`: its protection, less `umask`'s bits: the user's r and w.
///
/// RESULT:
/// 0. -1 with errno EEXIST when the name is taken, ENOENT when the
/// directory above is not there, EROFS, ENOSPC.
///
/// BEHAVIOR:
/// dos's `CreateDir`. A mode that takes the user's r or w away sets
/// the directory's protection to say so (`SetProtection`); x means
/// nothing for a directory of dos's, which is always entered.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `rmdir`, `umask`, `chmod`
pub fn mkdir(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    const lock = base.dos.CreateDir(name) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    base.dos.UnLock(lock);
    const bits = _stat.protectionOf(mode & ~base.posix.mask, 0) & ~dos.FIBF_EXECUTE;
    if (bits != 0) _ = base.dos.SetProtection(name, bits);
    return 0;
}
