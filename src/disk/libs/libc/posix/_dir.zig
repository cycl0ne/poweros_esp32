// SPDX-License-Identifier: MIT
//! A directory being read: what a `DIR *` points at.
//!
//! `opendir` takes a lock on the directory. The first `readdir` has
//! dos list the whole of it (`ExAll`, each entry's name and kind) into
//! one block of the opener's heap, and every `readdir` answers the next
//! name from that block. So what a program does to the directory while
//! it reads it - `unlink` each name it is handed, as a program that
//! empties a directory does - never disturbs the reading, and an entry
//! made after the listing is seen at the next `rewinddir`. "." and ".."
//! are not among the names: dos has neither.
//!
//! The directories an opener has open are on a list in its base, so
//! that closing the library gives their locks back.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

pub const Dir = struct {
    /// The next directory open, on the opener's list.
    next: ?*Dir = null,
    lock: *dos.FileLock,
    /// The listing: for each entry a byte for its kind (DT_*), its name
    /// and a NUL. Null until the first `readdir`.
    names: ?[*]u8 = null,
    /// How many bytes of the listing are filled, and how many it holds.
    used: usize = 0,
    room: usize = 0,
    /// Where the next entry to answer starts.
    at: usize = 0,
    listed: bool = false,
    /// `dirfd`'s descriptor, or -1.
    fd: c_int = -1,
    /// What `readdir` answers.
    entry: libc.dirent = .{},
};

/// The directory a `DIR *` is.
pub fn of(dir: *libc.DIR) *Dir {
    return @ptrCast(@alignCast(dir));
}

/// A directory opened on a lock, which is its own from now on. Null
/// with errno ENOMEM, the lock still the caller's.
pub fn open(base: *LibCBase, lock: *dos.FileLock) ?*Dir {
    const block = _heap.alloc(base, @sizeOf(Dir)) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const dir: *Dir = @ptrCast(@alignCast(block));
    dir.* = .{ .next = @ptrCast(@alignCast(base.posix.dirs)), .lock = lock };
    base.posix.dirs = dir;
    return dir;
}

/// Whether `dir` is a directory the opener has open.
pub fn isOpen(base: *LibCBase, dir: *const Dir) bool {
    var next: ?*Dir = @ptrCast(@alignCast(base.posix.dirs));
    while (next) |one| : (next = one.next) {
        if (one == dir) return true;
    }
    return false;
}

/// A directory closed: its descriptor, its lock and its memory given
/// back.
pub fn close(base: *LibCBase, dir: *Dir) void {
    var link: *?*Dir = @ptrCast(@alignCast(&base.posix.dirs));
    while (link.*) |one| : (link = &one.next) {
        if (one != dir) continue;
        link.* = one.next;
        break;
    }
    // The numbers that borrow the lock go before it does: `dirfd`'s,
    // and every one `dup` made of it.
    for (_fd.entriesOf(base), 0..) |entry, fd| {
        const description = entry.description orelse continue;
        if (description.kind != .directory or description.owned or description.lock != dir.lock) continue;
        _ = _fd.close(base, @intCast(fd));
    }
    base.dos.UnLock(dir.lock);
    forget(base, dir);
    _heap.release(base, @ptrCast(dir));
}

/// The locks of every directory left open given back: the library is
/// being closed, and the memory goes with the heap.
pub fn closeAll(base: *LibCBase) void {
    var next: ?*Dir = @ptrCast(@alignCast(base.posix.dirs));
    while (next) |dir| : (next = dir.next) base.dos.UnLock(dir.lock);
    base.posix.dirs = null;
}

/// The descriptor `dirfd` made for a directory, while it still names
/// the directory's lock.
pub fn descriptor(base: *LibCBase, dir: *const Dir) ?c_int {
    const entries = _fd.entriesOf(base);
    if (dir.fd < 0 or @as(usize, @intCast(dir.fd)) >= entries.len) return null;
    const description = entries[@intCast(dir.fd)].description orelse return null;
    if (description.kind != .directory or description.owned or description.lock != dir.lock) return null;
    return dir.fd;
}

/// The listing dropped: the next `readdir` asks dos again.
pub fn forget(base: *LibCBase, dir: *Dir) void {
    if (dir.names) |names| _heap.release(base, names);
    dir.names = null;
    dir.used = 0;
    dir.room = 0;
    dir.at = 0;
    dir.listed = false;
}

/// One entry added to the listing. False when there is no memory.
fn append(base: *LibCBase, dir: *Dir, kind: u8, name: []const u8) bool {
    const need = dir.used + 1 + name.len + 1;
    if (need > dir.room) {
        const room = @max(need, dir.room * 2, 512);
        const block = (if (dir.names) |names| _heap.resize(base, names, room) else _heap.alloc(base, room)) orelse return false;
        dir.names = block;
        dir.room = room;
    }
    const names = dir.names.?;
    names[dir.used] = kind;
    @memcpy(names[dir.used + 1 ..][0..name.len], name);
    names[dir.used + 1 + name.len] = 0;
    dir.used = need;
    return true;
}

/// The whole directory listed into the heap. False with errno, and no
/// listing, when dos fails or there is no memory.
pub fn list(base: *LibCBase, dir: *Dir) bool {
    forget(base, dir);
    const object = base.dos.AllocDosObject(dos.DOS_EXALLCONTROL, null) orelse {
        _errno.set(base, libc.ENOMEM);
        return false;
    };
    const control: *dos.ExAllControl = @ptrCast(@alignCast(object));
    defer base.dos.FreeDosObject(dos.DOS_EXALLCONTROL, control);
    var buffer: [2048]u8 align(@alignOf(dos.ExAllData)) = undefined;
    while (true) {
        control.entries = 0;
        const more = base.dos.ExAll(dir.lock, &buffer, buffer.len, dos.ED_TYPE, control);
        const code = if (more) 0 else base.dos.IoErr();
        if (!more and code != dos.ERROR_NO_MORE_ENTRIES) {
            _errno.set(base, _stream.dosError(base));
            forget(base, dir);
            return false;
        }
        var record: ?*dos.ExAllData = if (control.entries != 0) @ptrCast(@alignCast(&buffer)) else null;
        while (record) |one| : (record = one.next) {
            const name = one.name orelse continue;
            const kind: u8 = if (dos.isDirectory(one.type)) libc.DT_DIR else if (one.type == dos.ST_SOFTLINK) libc.DT_LNK else libc.DT_REG;
            if (!append(base, dir, kind, std.mem.span(name))) {
                if (more) base.dos.ExAllEnd(dir.lock, &buffer, buffer.len, dos.ED_TYPE, control);
                _errno.set(base, libc.ENOMEM);
                forget(base, dir);
                return false;
            }
        }
        if (!more) break;
    }
    dir.listed = true;
    return true;
}

/// The next entry of the listing in `dir.entry`; null after the last.
pub fn advance(dir: *Dir) ?*libc.dirent {
    if (dir.at >= dir.used) return null;
    const names = dir.names.?;
    const name = std.mem.sliceTo(names[dir.at + 1 .. dir.used], 0);
    dir.entry = .{ .d_type = names[dir.at] };
    const length = @min(name.len, libc.NAME_MAX);
    @memcpy(dir.entry.d_name[0..length], name[0..length]);
    dir.at += 1 + name.len + 1;
    return &dir.entry;
}
