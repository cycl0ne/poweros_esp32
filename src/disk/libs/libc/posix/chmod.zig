// SPDX-License-Identifier: MIT
//! chmod: a file's protection set.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Sets a file's protection from mode bits.
///
/// SYNOPSIS:
/// ```zig
/// fn chmod(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1624.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `mode`: the bits; the user's three (S_IRUSR, S_IWUSR, S_IXUSR) are
///   what is looked at.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, EBUSY for a file
/// somebody has for itself alone, EROFS, ENOSYS for a file system that
/// keeps no protection.
///
/// BEHAVIOR:
/// dos has one set of protection bits. The user's r, w and x say
/// whether reading, writing and executing are allowed; w also says
/// whether the file may be deleted. The group's and the others' bits
/// are not kept, and neither are S_ISUID, S_ISGID and S_ISVTX. dos's
/// other bits (archived, pure, script) stay as they are. The umask is
/// not applied, as POSIX has it.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `fchmod`, `stat`, `umask`
pub fn chmod(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var fib: dos.FileInfoBlock = .{};
    if (!_stat.examine(base, name, &fib)) return -1;
    const bits = _stat.protectionOf(mode, fib.protection);
    if (bits == fib.protection or base.dos.SetProtection(name, bits)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
