// SPDX-License-Identifier: MIT
//! symlink: a name that stands for a path.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _path = @import("_path.zig");

/// Makes a soft link: a name that leads to `target`.
///
/// SYNOPSIS:
/// ```zig
/// fn symlink(base: *LibCBase, target: [*:0]const u8, path: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.2. LVO -1608.
///
/// INPUTS:
/// - `target`: the path the link holds. It need not lead anywhere.
/// - `path`: the link's name.
///
/// RESULT:
/// 0. -1 with errno EEXIST when `path` is taken, ENOENT for an empty
/// target, ENAMETOOLONG, EPERM when the file system has no soft links
/// (the RAM disk, FAT).
///
/// BEHAVIOR:
/// dos's `MakeLink`. dos follows the link whenever the name is locked
/// or opened, from the link's directory for a target without a device.
/// The target is kept as dos reads paths: with POSIX's paths on it is
/// translated first (`../x` is kept as `/x`), and without a look at
/// whether its device is there.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// SEE ALSO:
/// `readlink`, `link`, `unlink`
pub fn symlink(base: *LibCBase, target: [*:0]const u8, path: [*:0]const u8) callconv(.c) c_int {
    var buffer: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &buffer) orelse return -1;
    var kept: _path.Buffer = undefined;
    var leads: [*:0]const u8 = target;
    if (base.posix.posix_paths) {
        const form = _path.translate(std.mem.span(target), &kept) catch |failure| {
            _errno.set(base, if (failure == error.TooLong) libc.ENAMETOOLONG else libc.ENOENT);
            return -1;
        };
        if (form != .unchanged) leads = @ptrCast(&kept);
    }
    if (base.dos.MakeLink(name, @intFromPtr(leads), true)) return 0;
    _errno.set(base, _path.linkError(base));
    return -1;
}
