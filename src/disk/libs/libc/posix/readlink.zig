// SPDX-License-Identifier: MIT
//! readlink: the path a soft link holds.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _path = @import("_path.zig");

/// Reads the path a soft link leads to.
///
/// SYNOPSIS:
/// ```zig
/// fn readlink(base: *LibCBase, path: [*:0]const u8, buffer: [*]u8, size: usize) libc.ssize_t
/// ```
///
/// SINCE: 1.2. LVO -1612.
///
/// INPUTS:
/// - `path`: the link.
/// - `buffer`: where its path goes, without a NUL.
/// - `size`: the buffer's bytes.
///
/// RESULT:
/// How many bytes were put in the buffer: the link's path, cut to
/// `size`. -1 with errno EINVAL for a name that is no soft link or a
/// file system that has none, ENOENT for nothing of that name.
///
/// BEHAVIOR:
/// dos's `ReadLink`, asked of the name's handler. The path is dos's
/// own form; with POSIX's paths on, one with a device comes back as
/// `/Device/...`, and each `/` at the front of one without as `../`.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Task will do; errno is EIO for whatever fails from one
///   that is no process.
///
/// BUGS:
/// dos resolves the first soft link on the way to the name: when a
/// directory in `path` is a link itself, the answer is `path` with
/// that link's target in its place, and not what the last name holds.
///
/// SEE ALSO:
/// `symlink`, `realpath`
pub fn readlink(base: *LibCBase, path: [*:0]const u8, buffer: [*]u8, size: usize) callconv(.c) libc.ssize_t {
    var translated: _path.Buffer = undefined;
    const name = _path.toDos(base, path, &translated) orelse return -1;
    var target: _path.Buffer = undefined;
    const length = _path.readLink(base, name, &target, target.len);
    if (length < 0) {
        const code = base.dos.IoErr();
        const reason: c_int = switch (code) {
            dos.ERROR_OBJECT_WRONG_TYPE, dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED => libc.EINVAL,
            else => _errno.fromDos(code),
        };
        _errno.set(base, if (reason == 0) libc.EIO else reason);
        return -1;
    }
    const text = target[0..@intCast(length)];
    var shown: [2 * dos.path_max]u8 = undefined;
    var count: usize = 0;
    if (!base.posix.posix_paths) {
        @memcpy(shown[0..text.len], text);
        count = text.len;
    } else if (std.mem.indexOfScalar(u8, text, ':') != null) {
        count = _path.fromDos(base, text, &shown, shown.len) orelse 0;
    } else {
        var at: usize = 0;
        while (at < text.len and text[at] == '/' and count + 3 <= shown.len) : (at += 1) {
            @memcpy(shown[count..][0..3], "../");
            count += 3;
        }
        const rest = @min(text.len - at, shown.len - count);
        @memcpy(shown[count..][0..rest], text[at..][0..rest]);
        count += rest;
    }
    const given = @min(count, size);
    @memcpy(buffer[0..given], shown[0..given]);
    return @intCast(given);
}
