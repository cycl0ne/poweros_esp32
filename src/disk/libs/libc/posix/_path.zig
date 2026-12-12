// SPDX-License-Identifier: MIT
//! Paths: the one place a name a program hands the library becomes
//! the name dos is asked for. Every call that takes a path goes
//! through `toDos`, and every call that answers one through `fromDos`.
//!
//! **A path is PowerOS's own** (`Work:dir/file`, `T:x`, `/` for the
//! parent directory) and goes to dos as it is - until the program
//! switches POSIX's paths on for itself (`libc_posix_paths`, which the
//! SDK's start calls before `main` for a program that defines `int
//! __posix_paths = 1;`). From then on:
//!
//! - `/Work/dir/file` is `Work:dir/file`: the first name of a path
//!   from the root is a device, a volume or an assign. A name nothing
//!   answers to fails at once with ENOENT - dos is not asked, since it
//!   would ask the user to insert the volume "usr".
//! - `/` alone is `SYS:`, `/tmp` is `T:`, `/dev/null` is `NIL:`,
//!   `/dev/tty` and `/dev/console` are `*`, the process's console.
//!   Nothing else is in `/dev`.
//! - `.` is the directory it stands in and `..` the one above: both
//!   are taken out of the path before dos sees it, a name and the `..`
//!   after it together. `..` at the front of a path that does not start
//!   at the root becomes dos's `/`; at the root it is the root.
//! - Slashes doubled, and one at the end, mean nothing.
//! - A path with a colon before its first slash (`Work:dir/file`) is
//!   dos's own and goes through unchanged: what a user types as an
//!   argument still works.
//! - A name with a colon further in starts the path anew, as dos's own:
//!   no name of dos's has a colon, so `/Work/here/DH0:dir/file` can only
//!   be a path of dos's that a program made "absolute" by putting its
//!   current directory in front. It is `DH0:dir/file`.
//!
//! What the library answers (`getcwd`, `realpath`, the home directory
//! of `getpwuid`) is then in the same form: `Work:dir/file` comes back
//! as `/Work/dir/file`.
//!
//! **Using it.** A call that takes a path has a `Buffer` of its own
//! and asks before it calls dos:
//!
//! ```zig
//! var buffer: _path.Buffer = undefined;
//! const name = _path.toDos(base, path, &buffer) orelse return -1; // errno is set
//! ```
//!
//! `name` is `path` itself while POSIX's paths are off, and no byte is
//! copied.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");

/// Room for the longest path dos takes, and its NUL.
pub const Buffer = [dos.path_max + 1]u8;

/// How many names a path may have.
const max_parts = 128;

/// What `translate` made of a path.
pub const Form = enum {
    /// A path of dos's own: nothing was written.
    unchanged,
    /// A path from the current directory.
    relative,
    /// A path from a device, a volume or an assign, which is to be
    /// looked for before dos is asked.
    absolute,
    /// NIL: or the console, which are always there, or a path of dos's
    /// own that had something in front of it: dos is asked as it is.
    device,
};

pub const Error = error{ Missing, TooLong };

/// A POSIX path made into dos's in `out`, with its NUL. `Missing` for
/// an empty path and for a name in `/dev` that is none, `TooLong` when
/// it does not fit or has more than 128 names.
pub fn translate(path: []const u8, out: *Buffer) Error!Form {
    if (path.len == 0) return error.Missing;
    for (path) |byte| {
        if (byte == '/') break;
        if (byte == ':') return .unchanged;
    }
    const absolute = path[0] == '/';
    var names: [max_parts][]const u8 = undefined;
    var count: usize = 0;
    var parents: usize = 0;
    var parts = std.mem.tokenizeScalar(u8, path, '/');
    while (parts.next()) |part| {
        if (std.mem.indexOfScalar(u8, part, ':') != null) {
            // A path of dos's own with something put in front of it.
            const tail = path[@intFromPtr(part.ptr) - @intFromPtr(path.ptr) ..];
            var length: usize = 0;
            try add(out, &length, tail);
            out[length] = 0;
            return .device;
        }
        if (std.mem.eql(u8, part, ".")) continue;
        if (std.mem.eql(u8, part, "..")) {
            if (count > 0) {
                count -= 1;
            } else if (!absolute) {
                parents += 1;
            }
            continue;
        }
        if (count == names.len) return error.TooLong;
        names[count] = part;
        count += 1;
    }
    var length: usize = 0;
    var rest: []const []const u8 = names[0..count];
    var form: Form = .relative;
    if (absolute) {
        form = .absolute;
        if (count == 0) {
            try add(out, &length, "SYS:");
        } else if (std.mem.eql(u8, names[0], "tmp")) {
            try add(out, &length, "T:");
            rest = rest[1..];
        } else if (std.mem.eql(u8, names[0], "dev")) {
            if (count != 2) return error.Missing;
            if (std.mem.eql(u8, names[1], "null")) {
                try add(out, &length, "NIL:");
            } else if (std.mem.eql(u8, names[1], "tty") or std.mem.eql(u8, names[1], "console")) {
                try add(out, &length, "*");
            } else {
                return error.Missing;
            }
            form = .device;
            rest = rest[2..];
        } else {
            try add(out, &length, names[0]);
            try add(out, &length, ":");
            rest = rest[1..];
        }
    } else {
        for (0..parents) |_| try add(out, &length, "/");
    }
    for (rest, 0..) |name, index| {
        if (index != 0) try add(out, &length, "/");
        try add(out, &length, name);
    }
    out[length] = 0;
    return form;
}

fn add(out: *Buffer, length: *usize, text: []const u8) Error!void {
    if (text.len > dos.path_max - length.*) return error.TooLong;
    @memcpy(out[length.*..][0..text.len], text);
    length.* += text.len;
}

/// Whether the name in front of a path's colon is a device, a volume
/// or an assign dos knows.
fn mounted(base: *LibCBase, path: *const Buffer) bool {
    var name: [dos.MAX_DEVICE_NAME + 1]u8 = undefined;
    const colon = std.mem.indexOfScalar(u8, path, ':') orelse return true;
    if (colon > dos.MAX_DEVICE_NAME) return false;
    @memcpy(name[0..colon], path[0..colon]);
    name[colon] = 0;
    const flags = dos.LDF_ALL | dos.LDF_READ;
    const list = base.dos.LockDosList(flags) orelse return true;
    defer base.dos.UnLockDosList(flags);
    return base.dos.FindDosEntry(list, @ptrCast(&name), dos.LDF_ALL) != null;
}

/// The name dos is to be asked for a path a program handed over:
/// `path` itself while POSIX's paths are off or the path is dos's own,
/// otherwise its translation in `buffer`. Null with errno ENOENT for
/// an empty path, a device nobody knows or a name in `/dev` that is
/// none, and ENAMETOOLONG for one that does not fit.
pub fn toDos(base: *LibCBase, path: [*:0]const u8, buffer: *Buffer) ?[*:0]const u8 {
    if (!base.posix.posix_paths) return path;
    const form = translate(std.mem.span(path), buffer) catch |failure| {
        _errno.set(base, if (failure == error.TooLong) libc.ENAMETOOLONG else libc.ENOENT);
        return null;
    };
    switch (form) {
        .unchanged => return path,
        .relative, .device => {},
        .absolute => if (!mounted(base, buffer)) {
            _errno.set(base, libc.ENOENT);
            return null;
        },
    }
    return @ptrCast(buffer);
}

/// A name of dos's (`Work:dir/file`) as the program is to see it, in
/// `out` with its NUL: as it is while POSIX's paths are off, otherwise
/// `/Work/dir/file`. The length without the NUL; null when `size`
/// bytes do not hold it.
pub fn fromDos(base: *LibCBase, name: []const u8, out: [*]u8, size: usize) ?usize {
    const colon = if (base.posix.posix_paths) std.mem.indexOfScalar(u8, name, ':') else null;
    const volume = colon orelse {
        if (name.len + 1 > size) return null;
        @memcpy(out[0..name.len], name);
        out[name.len] = 0;
        return name.len;
    };
    const rest = name[volume + 1 ..];
    const length = 1 + volume + (if (rest.len != 0) 1 + rest.len else 0);
    if (length + 1 > size) return null;
    out[0] = '/';
    @memcpy(out[1..][0..volume], name[0..volume]);
    if (rest.len != 0) {
        out[1 + volume] = '/';
        @memcpy(out[2 + volume ..][0..rest.len], rest);
    }
    out[length] = 0;
    return length;
}

/// The path the first soft link on the way to `name` leads to, in
/// `out`: its length, or below 0 with IoErr() saying why - the name
/// meets no soft link, its handler has none, nothing has the name.
pub fn readLink(base: *LibCBase, name: [*:0]const u8, out: [*]u8, size: usize) i32 {
    const place = base.dos.GetDeviceProc(name, null) orelse return -1;
    defer base.dos.FreeDeviceProc(place);
    const port = place.port orelse return -1;
    return base.dos.ReadLink(port, place.lock, name, out, @intCast(size));
}

/// The errno value for a `MakeLink` that failed just now: EPERM where
/// the file system has no links of that kind.
pub fn linkError(base: *LibCBase) c_int {
    const code = base.dos.IoErr();
    const reason: c_int = switch (code) {
        dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED, dos.ERROR_OBJECT_WRONG_TYPE => libc.EPERM,
        dos.ERROR_REQUIRED_ARG_MISSING => libc.ENOENT,
        else => _errno.fromDos(code),
    };
    return if (reason == 0) libc.EIO else reason;
}

/// A lock on a directory made the process's current directory; the
/// lock is the library's from now on. The lock the process had before
/// the first change is kept, to be put back when the library is
/// closed. False with errno ENOSYS, the lock given back, from a task
/// that is no process.
pub fn enter(base: *LibCBase, lock: *dos.FileLock) bool {
    if (base.task.node.type != .process) {
        base.dos.UnLock(lock);
        _errno.set(base, libc.ENOSYS);
        return false;
    }
    const before = base.dos.CurrentDir(lock);
    if (base.posix.moved) {
        base.dos.UnLock(before);
    } else {
        base.posix.start_dir = before;
        base.posix.moved = true;
    }
    return true;
}

/// A whole name of dos's handed to a program as `getcwd` and
/// `realpath` hand one: in `buffer` when there is one, `size` bytes
/// of it, otherwise in a block of the heap's - `size` bytes, or as
/// many as the name needs for 0. Null with errno EINVAL for a buffer
/// of no bytes, ERANGE when the name does not fit, ENOMEM.
pub fn answer(base: *LibCBase, name: []const u8, buffer: ?[*]u8, size: usize) ?[*:0]u8 {
    const _heap = @import("../memory/_heap.zig");
    if (buffer) |out| {
        if (size == 0) {
            _errno.set(base, libc.EINVAL);
            return null;
        }
        _ = fromDos(base, name, out, size) orelse {
            _errno.set(base, libc.ERANGE);
            return null;
        };
        return @ptrCast(out);
    }
    const room = if (size != 0) size else name.len + 2;
    const block = _heap.alloc(base, room) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    _ = fromDos(base, name, block, room) orelse {
        _heap.release(base, block);
        _errno.set(base, libc.ERANGE);
        return null;
    };
    return @ptrCast(block);
}
