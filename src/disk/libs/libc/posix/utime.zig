// SPDX-License-Identifier: MIT
//! utime: a file's date set.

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
/// fn utime(base: *LibCBase, path: [*:0]const u8, times: ?*const libc.utimbuf) c_int
/// ```
///
/// SINCE: 1.2. LVO -1636.
///
/// INPUTS:
/// - `path`: the file or directory.
/// - `times`: `modtime` is the date, in seconds from 1.1.1970 UTC; null
///   for now.
///
/// RESULT:
/// 0. -1 with errno ENOENT for nothing of that name, EROFS, ENOSYS for
/// a file system that keeps no dates.
///
/// BEHAVIOR:
/// dos's `SetFileDate`, with the date made local time by the system's
/// zone. dos keeps one date for a file: `actime` is not looked at, and
/// `stat` answers the date set here for all three of its times. A date
/// before 1978 is 1.1.1978, dos's first day.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `utimes`, `stat`
pub fn utime(base: *LibCBase, path: [*:0]const u8, times: ?*const libc.utimbuf) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var stamp: dos.DateStamp = .{};
    if (times) |given| {
        stamp = _stat.stampOf(base, given.modtime);
    } else {
        _ = base.dos.DateStamp(&stamp);
    }
    if (base.dos.SetFileDate(name, &stamp)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
