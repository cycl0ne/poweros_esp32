// SPDX-License-Identifier: MIT
//! creat: a file made or emptied and opened to be written.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _open = @import("_open.zig");

/// Makes or empties a file and opens it for writing.
///
/// SYNOPSIS:
/// ```zig
/// fn creat(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) c_int
/// ```
///
/// SINCE: 1.2. LVO -1512.
///
/// INPUTS:
/// - `path`: the file.
/// - `mode`: the protection it gets when it is made, less `umask`'s
///   bits.
///
/// RESULT:
/// The descriptor, or -1 with errno, as `open` answers.
///
/// BEHAVIOR:
/// `open(path, O_WRONLY | O_CREAT | O_TRUNC, mode)`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `libc_open`, `close`
pub fn creat(base: *LibCBase, path: [*:0]const u8, mode: libc.mode_t) callconv(.c) c_int {
    return _open.openPath(base, path, libc.O_WRONLY | libc.O_CREAT | libc.O_TRUNC, mode);
}
