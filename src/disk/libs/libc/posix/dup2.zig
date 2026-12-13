// SPDX-License-Identifier: MIT
//! dup2: a number of the caller's choosing for what a descriptor has
//! open.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");

/// Makes `to` a descriptor for what `fd` has open.
///
/// SYNOPSIS:
/// ```zig
/// fn dup2(base: *LibCBase, fd: c_int, to: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1544.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `to`: the number it is to have as well, 0 to 1023.
///
/// RESULT:
/// `to`. -1 with errno EBADF for an `fd` that names nothing or a `to`
/// out of range, EMFILE when there is no memory for the table.
///
/// BEHAVIOR:
/// What `to` named before is closed first, as `close` closes it; then
/// both numbers name what `fd` has open. When the two are the same
/// number nothing happens.
///
/// With `to` 0, 1 or 2, the standard stream of that number reads or
/// writes the file from now on: `dup2(file, 1)` sends `printf` to the
/// file, and a `dup2` of a number kept by `dup(1)` before brings it
/// back. A socket there leaves the stream without a handle.
///
/// CONTEXT:
/// - Waits: yes, when `to` had a file open: for its handler.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `dup`, `close`, `fileno`
pub fn dup2(base: *LibCBase, fd: c_int, to: c_int) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    if (to == fd) return to;
    if (!_fd.reserve(base, to)) return -1;
    if (_fd.entriesOf(base)[@intCast(to)].description != null) {
        const code = base.errno_value;
        _ = _fd.close(base, to);
        base.errno_value = code;
    }
    _fd.put(base, to, description, 0);
    return to;
}
