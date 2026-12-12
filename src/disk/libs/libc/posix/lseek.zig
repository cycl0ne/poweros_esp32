// SPDX-License-Identifier: MIT
//! lseek: where a descriptor stands in its file, set.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");

/// Moves a descriptor in its file; where it stands then.
///
/// SYNOPSIS:
/// ```zig
/// fn lseek(base: *LibCBase, fd: c_int, offset: libc.off_t, whence: c_int) libc.off_t
/// ```
///
/// SINCE: 1.2. LVO -1528.
///
/// INPUTS:
/// - `fd`: a file's descriptor.
/// - `offset`: the bytes to count, which may be negative.
/// - `whence`: from the file's start (SEEK_SET), from where the
///   descriptor stands (SEEK_CUR) or from the file's end (SEEK_END).
///
/// RESULT:
/// The place, in bytes from the file's start. -1 with errno EBADF for
/// no descriptor, ESPIPE for a console, a socket or a handler that
/// knows no places, EISDIR for a directory, EINVAL for a `whence` that
/// is none or a place before the file's start, EOVERFLOW for one no
/// `off_t` holds. The descriptor stands where it stood then.
///
/// BEHAVIOR:
/// dos's `Seek`. A place past the file's end is allowed, as POSIX has
/// it, though dos has none: the descriptor remembers it, a `read`
/// there answers 0, and the next `write` grows the file to it first,
/// the gap filled with zeros. `lseek(fd, 0, SEEK_CUR)` asks the place
/// and moves nothing.
///
/// A stream on the same handle moves with the descriptor, and gives
/// back what it read ahead first.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `read`, `write`, `pread`, `ftruncate`
pub fn lseek(base: *LibCBase, fd: c_int, offset: libc.off_t, whence: c_int) callconv(.c) libc.off_t {
    const description = _fd.fileOf(base, fd, libc.ESPIPE) orelse return -1;
    const was = _fd.position(base, description);
    if (was < 0) return -1;
    const from: i64 = switch (whence) {
        libc.SEEK_SET => 0,
        libc.SEEK_CUR => was,
        libc.SEEK_END => _fd.length(base, description),
        else => {
            _errno.set(base, libc.EINVAL);
            return -1;
        },
    };
    if (from < 0) return -1;
    if (whence == libc.SEEK_CUR and offset == 0) return was;
    const target = std.math.add(i64, from, offset) catch {
        if (whence == libc.SEEK_END) _ = _fd.moveTo(base, description, was);
        _errno.set(base, libc.EOVERFLOW);
        return -1;
    };
    if (_fd.moveTo(base, description, target)) return target;
    if (whence == libc.SEEK_END) {
        const code = base.errno_value;
        _ = _fd.moveTo(base, description, was);
        base.errno_value = code;
    }
    return -1;
}
