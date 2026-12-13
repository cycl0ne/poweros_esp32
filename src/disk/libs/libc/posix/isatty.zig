// SPDX-License-Identifier: MIT
//! isatty: whether a descriptor is a console.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");

/// Whether a descriptor is a console.
///
/// SYNOPSIS:
/// ```zig
/// fn isatty(base: *LibCBase, fd: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1552.
///
/// INPUTS:
/// - `fd`: the descriptor.
///
/// RESULT:
/// 1 for a console. 0 with errno ENOTTY for a file, a directory or a
/// socket, EBADF for a number that names nothing.
///
/// BEHAVIOR:
/// What dos's `IsInteractive` said of the handle when the descriptor
/// was made: a console window, the serial console, a telnet or SSH
/// session's console.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the table is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `fileno`, `fstat`
pub fn isatty(base: *LibCBase, fd: c_int) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return 0;
    if (description.kind == .file and description.console) return 1;
    _errno.set(base, libc.ENOTTY);
    return 0;
}
