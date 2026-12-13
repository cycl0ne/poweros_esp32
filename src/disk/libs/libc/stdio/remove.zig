// SPDX-License-Identifier: MIT
//! remove: a file deleted.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _errno = @import("../context/_errno.zig");
const _path = @import("../posix/_path.zig");

/// A file deleted; 0, or -1 with errno.
///
/// SYNOPSIS:
/// ```zig
/// fn remove(base: *LibCBase, name: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.0. LVO -432.
///
/// INPUTS:
/// - `name`: the file, as dos.library names one.
///
/// RESULT:
/// 0. -1 with errno from what dos's `DeleteFile` failed with: ENOENT
/// for a file that is not there, EBUSY for one that is open or locked,
/// EACCES for one protected from deleting, ENOTEMPTY for a directory
/// that holds something, EROFS for a disk that cannot be written.
///
/// BEHAVIOR:
/// dos's `DeleteFile`, which deletes an empty directory as it deletes a
/// file. A file that a stream has open is not deleted (EBUSY): close
/// the stream first.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do. dos keeps the reason a call failed for a
///   process alone, though: from a task that is none errno is EIO,
///   whatever went wrong.
///
/// SEE ALSO:
/// `rename`, `fclose`
pub fn remove(base: *LibCBase, name: [*:0]const u8) callconv(.c) c_int {
    var translated: _path.Buffer = undefined;
    const dos_name = _path.toDos(base, name, &translated) orelse return -1;
    if (base.dos.DeleteFile(dos_name)) return 0;
    _errno.set(base, _stream.dosError(base));
    return -1;
}
