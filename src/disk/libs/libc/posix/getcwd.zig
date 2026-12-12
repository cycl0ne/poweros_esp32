// SPDX-License-Identifier: MIT
//! getcwd: the name of the process's current directory.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");

/// The current directory's whole name.
///
/// SYNOPSIS:
/// ```zig
/// fn getcwd(base: *LibCBase, buffer: ?[*]u8, size: usize) ?[*:0]u8
/// ```
///
/// SINCE: 1.2. LVO -1600.
///
/// INPUTS:
/// - `buffer`: where the name goes; null to have one made on the heap.
/// - `size`: the buffer's bytes; with a null buffer the bytes to make,
///   or 0 for as many as the name needs.
///
/// RESULT:
/// `buffer`, or the heap's block, with the name and its NUL. Null with
/// errno ERANGE when `size` bytes do not hold it, EINVAL for a buffer
/// of no bytes, ENOMEM, or what dos failed with.
///
/// BEHAVIOR:
/// The current directory is locked and named from its volume down
/// (dos's `NameFromLock`): "Work:dir/sub", in the letters the names
/// were made with, whatever assign or link led there. With POSIX's
/// paths on it is "/Work/dir/sub".
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's, for a null buffer.
/// - Process: a process alone has a current directory.
///
/// OWNERSHIP:
/// A block made for a null buffer is the caller's, to be freed with
/// `free`.
///
/// SEE ALSO:
/// `chdir`, `realpath`, `libc_posix_paths`
pub fn getcwd(base: *LibCBase, buffer: ?[*]u8, size: usize) callconv(.c) ?[*:0]u8 {
    const lock = base.dos.Lock("", dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return null;
    };
    var whole: _path.Buffer = undefined;
    const named = base.dos.NameFromLock(lock, &whole, whole.len);
    if (!named) _errno.set(base, _stream.dosError(base));
    base.dos.UnLock(lock);
    if (!named) return null;
    return _path.answer(base, std.mem.sliceTo(&whole, 0), buffer, size);
}
