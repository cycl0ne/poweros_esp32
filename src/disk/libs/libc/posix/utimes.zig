// SPDX-License-Identifier: MIT
//! utimes: a file's date set, to the microsecond it is given in.

const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _path = @import("_path.zig");
const _stat = @import("_stat.zig");

/// Sets the date a file was last changed.
///
/// SYNOPSIS:
/// ```zig
/// fn utimes(base: *LibCBase, path: [*:0]const u8, times: ?[*]const libc.timeval) c_int
/// ```
///
/// SINCE: 1.2. LVO -1640.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `times`: two times, when it was last read and when it was last
///   changed, in seconds and microseconds from 1.1.1970 UTC; null for
///   now.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, EINVAL for
/// microseconds that are no part of a second, EROFS, ENOSYS for a file
/// system that keeps no dates.
///
/// BEHAVIOR:
/// As `utime`: the second of the two times is set (dos's
/// `SetFileDate`), to the fiftieth of a second dos keeps; the first is
/// not looked at beyond its microseconds being in range.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `utime`, `stat`
pub fn utimes(base: *LibCBase, path: [*:0]const u8, times: ?[*]const libc.timeval) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var stamp: dos.DateStamp = .{};
    if (times) |given| {
        for (given[0..2]) |one| {
            if (one.tv_usec < 0 or one.tv_usec >= 1_000_000) {
                _errno.set(base, libc.EINVAL);
                return -1;
            }
        }
        stamp = _stat.stampOf(base, given[1].tv_sec);
        stamp.tick += @intCast(@divFloor(given[1].tv_usec, 20_000));
    } else {
        _ = base.dos.DateStamp(&stamp);
    }
    if (base.dos.SetFileDate(name, &stamp)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
