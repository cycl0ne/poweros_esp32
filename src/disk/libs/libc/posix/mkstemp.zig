// SPDX-License-Identifier: MIT
//! mkstemp: a file of a name nobody has, made and opened.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _open = @import("_open.zig");

/// Makes and opens a file whose name is made from a template.
///
/// SYNOPSIS:
/// ```zig
/// fn mkstemp(base: *LibCBase, template: [*:0]u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1664.
///
/// INPUTS:
/// - `template`: a path that ends in "XXXXXX". The six are written
///   over with the letters and digits that make the name.
///
/// RESULT:
/// The descriptor of the new file, opened for reading and writing.
/// -1 with errno EINVAL for a template that does not end in six X,
/// EEXIST when a hundred names were all taken, or what `open` failed
/// with; the six bytes are then whatever was tried last.
///
/// BEHAVIOR:
/// Six small letters and digits are drawn - dos does not tell capital
/// letters from small ones in a name - and the file opened with
/// O_RDWR, O_CREAT and O_EXCL, mode 0600, until a name is free. The
/// sequence is the opener's own, begun from the time since the system
/// started.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// NOTES:
/// The file stays when the program ends. A program that wants it gone
/// calls `unlink` with the name at once: the file is then deleted when
/// its descriptor is closed.
///
/// SEE ALSO:
/// `libc_open`, `unlink`
pub fn mkstemp(base: *LibCBase, template: [*:0]u8) callconv(.c) c_int {
    const name = std.mem.span(template);
    if (name.len < 6 or !std.mem.eql(u8, name[name.len - 6 ..], "XXXXXX")) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const letters = "abcdefghijklmnopqrstuvwxyz0123456789";
    if (base.posix.names == 0) base.posix.names = (base.sys_base.UptimeUs() ^ @intFromPtr(base)) | 1;
    for (0..100) |_| {
        for (name[name.len - 6 ..]) |*byte| {
            var state = base.posix.names;
            state ^= state << 13;
            state ^= state >> 7;
            state ^= state << 17;
            base.posix.names = state;
            byte.* = letters[@intCast(state % letters.len)];
        }
        const fd = _open.openPath(base, template, libc.O_RDWR | libc.O_CREAT | libc.O_EXCL, 0o600);
        if (fd >= 0 or base.errno_value != libc.EEXIST) return fd;
    }
    return -1;
}
