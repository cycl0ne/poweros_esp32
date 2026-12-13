// SPDX-License-Identifier: MIT
//! stat: what a file is, by its name.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Fills in what dos says of a file or directory.
///
/// SYNOPSIS:
/// ```zig
/// fn stat(base: *LibCBase, path: [*:0]const u8, info: *libc.stat) c_int
/// ```
///
/// SINCE: 1.2. LVO -1616.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `info`: what is filled in.
///
/// RESULT:
/// 0. -1, `info` as it was, with errno ENOENT for nothing of that
/// name, EBUSY for a file somebody has for itself alone, ENODEV for a
/// device nobody knows.
///
/// BEHAVIOR:
/// The object is locked and examined (dos's `Lock`, `Examine`).
/// - `st_mode`: S_IFDIR or S_IFREG, and the protection as mode bits: r
///   for all when reading is allowed, w for the user when writing is,
///   x for all when executing is - and always for a directory. A file
///   as dos makes it is 0755.
/// - `st_size`, and `st_blocks` counted from it in units of 512.
/// - `st_mtim`, `st_atim`, `st_ctim`: the one date dos keeps, when the
///   file was last changed, as seconds from 1.1.1970 UTC by the
///   system's time zone, to a fiftieth of a second.
/// - `st_dev`, `st_ino`: numbers made from the volume's name and from
///   the file's whole name. Two names for one file - through an assign,
///   in other letters - answer the same numbers; a file renamed
///   answers others.
/// - `st_uid`, `st_gid`: what the file system keeps as the owner, 0
///   where it keeps none. `st_nlink` is 1.
///
/// `lstat` is this call under a second name: dos follows a soft link
/// whenever a name is locked, so the link itself is never what is
/// examined.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// BUGS:
/// - A file a stream opened by "w" has for itself alone cannot be
///   locked by anyone else: EBUSY until the stream is closed. `fstat`
///   of `fileno` answers for it.
/// - `lstat` never answers S_IFLNK. `readlink` tells a link, and
///   `readdir` names one as DT_LNK.
/// - Two hard links to one file answer two `st_ino`.
///
/// SEE ALSO:
/// `fstat`, `access`, `chmod`, `utime`
pub fn stat(base: *LibCBase, path: [*:0]const u8, info: *libc.stat) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return -1;
    };
    var filled: libc.stat = .{};
    const examined = _stat.ofLock(base, lock, &filled);
    base.dos.UnLock(lock);
    if (!examined) return -1;
    info.* = filled;
    return 0;
}
