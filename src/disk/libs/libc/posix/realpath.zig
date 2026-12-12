// SPDX-License-Identifier: MIT
//! realpath: a file's whole name, as its volume has it.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");

/// The whole name of a file or directory that is there.
///
/// SYNOPSIS:
/// ```zig
/// fn realpath(base: *LibCBase, path: [*:0]const u8, resolved: ?[*]u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.2. LVO -1668.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `resolved`: where the name goes, PATH_MAX (1024) bytes; null to
///   have a block made on the heap.
///
/// RESULT:
/// `resolved`, or the heap's block, with the name and its NUL. Null
/// with errno ENOENT for nothing of that name, EBUSY for a file
/// somebody has for itself alone, ERANGE for a name PATH_MAX bytes do
/// not hold, ENOMEM.
///
/// BEHAVIOR:
/// The object is locked and named from its volume down (dos's
/// `NameFromLock`): "Work:dir/file", whatever assign, link or current
/// directory the path went through, each name in the letters it was
/// made with. With POSIX's paths on it is "/Work/dir/file".
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's, for a null `resolved`.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// OWNERSHIP:
/// A block made for a null `resolved` is the caller's, to be freed
/// with `free`.
///
/// SEE ALSO:
/// `getcwd`, `readlink`, `libc_posix_paths`
pub fn realpath(base: *LibCBase, path: [*:0]const u8, resolved: ?[*]u8) callconv(.c) ?[*:0]u8 {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return null;
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return null;
    };
    var whole: _path.Buffer = undefined;
    const named = base.dos.NameFromLock(lock, &whole, whole.len);
    if (!named) _errno.set(base, _stream.dosError(base));
    base.dos.UnLock(lock);
    if (!named) return null;
    return _path.answer(base, std.mem.sliceTo(&whole, 0), resolved, if (resolved != null) libc.PATH_MAX else 0);
}
