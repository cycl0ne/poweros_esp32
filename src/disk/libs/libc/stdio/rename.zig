// SPDX-License-Identifier: MIT
//! rename: a file given another name.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");
const _path = @import("../posix/_path.zig");

/// A file given another name; 0, or -1 with errno.
///
/// SYNOPSIS:
/// ```zig
/// fn rename(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.0. LVO -436.
///
/// INPUTS:
/// - `from`: the file or directory, as dos.library names one.
/// - `to`: the name it is to have, which may be in another directory of
///   the same disk.
///
/// RESULT:
/// 0. -1, everything as it was, with errno from what dos's `Rename`
/// failed with: ENOENT when `from` is not there, EEXIST when `to` is,
/// EXDEV when the two are on different disks, EBUSY for a file another
/// has for itself, EROFS for a disk that cannot be written.
///
/// BEHAVIOR:
/// dos's `Rename`: the file keeps its content and its place on the
/// disk, and has another name, or stands in another directory.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do. dos keeps the reason a call failed for a
///   process alone, though: from a task that is none errno is EIO,
///   whatever went wrong.
///
/// NOTES:
/// A file that has the new name already is not replaced, as POSIX's
/// `rename` replaces it: the call fails with EEXIST, which C allows.
/// `remove` it first.
///
/// SEE ALSO:
/// `remove`
pub fn rename(base: *LibCBase, from: [*:0]const u8, to: [*:0]const u8) callconv(.c) c_int {
    var from_buffer: _path.Buffer = undefined;
    var to_buffer: _path.Buffer = undefined;
    const from_name = _path.toDos(base, from, &from_buffer) orelse return -1;
    const to_name = _path.toDos(base, to, &to_buffer) orelse return -1;
    if (base.dos.Rename(from_name, to_name)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
