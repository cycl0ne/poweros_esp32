// SPDX-License-Identifier: MIT
//! What dos says of a file, as POSIX has it: `struct stat` from a
//! FileInfoBlock, protection bits made into mode bits and back, a
//! DateStamp into seconds from 1970, and the numbers that stand for a
//! file (`st_dev`, `st_ino`).
//!
//! **Protection.** dos has one set of bits, and its low four forbid
//! where they are set. A file that may be read has r for user, group
//! and others; one that may be written has w for the user alone; one
//! that may be executed, and every directory, has x for all three. So
//! a file as dos makes it is 0755, and one protected from writing 0555.
//! `chmod` and `open` look at the user's three bits and at nothing
//! else: taking w away forbids writing and deleting, giving it allows
//! both.
//!
//! **Dates.** dos keeps one date for a file, in the local time the
//! system clock keeps. utility.library's `DateToUtc` and `UtcToDate`
//! turn it into UTC and back by the system's zone; the library is
//! opened for the opener when the first date is asked for.
//!
//! **A file's numbers.** No handler has a number for a file that every
//! other has too (a FileInfoBlock's `disk_key` is the handler's own, 0
//! on some). So `st_ino` is made from the file's whole name as dos
//! spells it (`NameFromLock`: the volume's name, every directory, the
//! name, each in the letters it was made with), and `st_dev` from the
//! volume's name: the same file answers the same numbers by whatever
//! path it is reached, and two files different ones. A description
//! keeps its numbers once they were made, so a file renamed while it
//! is open keeps them until it is closed.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");

/// The mode bits dos's protection bits stand for.
pub fn modeOf(protection: u32, directory: bool) libc.mode_t {
    var mode: libc.mode_t = 0;
    if (protection & dos.FIBF_READ == 0) mode |= libc.S_IRUSR | libc.S_IRGRP | libc.S_IROTH;
    if (protection & dos.FIBF_WRITE == 0) mode |= libc.S_IWUSR;
    if (directory or protection & dos.FIBF_EXECUTE == 0) mode |= libc.S_IXUSR | libc.S_IXGRP | libc.S_IXOTH;
    return mode;
}

/// dos's protection bits for a mode: the user's r, w and x, with the
/// bits of `old` that say something else (archived, pure, script) as
/// they are.
pub fn protectionOf(mode: libc.mode_t, old: u32) u32 {
    var bits = old & ~(dos.FIBF_READ | dos.FIBF_WRITE | dos.FIBF_EXECUTE | dos.FIBF_DELETE);
    if (mode & libc.S_IRUSR == 0) bits |= dos.FIBF_READ;
    if (mode & libc.S_IWUSR == 0) bits |= dos.FIBF_WRITE | dos.FIBF_DELETE;
    if (mode & libc.S_IXUSR == 0) bits |= dos.FIBF_EXECUTE;
    return bits;
}

/// utility.library for this opener, opened when first asked for; null
/// when it cannot be.
fn utility(base: *LibCBase) ?*sdk.interface.utility.UtilityBase {
    if (base.posix.utility == null) {
        const library = base.sys_base.OpenLibrary(sdk.interface.utility.NAME, 1) orelse return null;
        base.posix.utility = @ptrCast(library);
    }
    return base.posix.utility;
}

const seconds_per_day = 24 * 60 * 60;
const ticks_per_second = 50;

/// A DateStamp of dos's - local time - as seconds from 1.1.1970, UTC.
/// Without utility.library the local time is taken for UTC.
pub fn timeOf(base: *LibCBase, date: *const dos.DateStamp) libc.timespec {
    if (utility(base)) |library| {
        var nanoseconds: u32 = 0;
        const seconds = library.DateToUtc(date, &nanoseconds);
        return .{ .tv_sec = seconds, .tv_nsec = nanoseconds };
    }
    const seconds = dos.timezone.datestamp_epoch + @as(i64, date.days) * seconds_per_day + @as(i64, date.minute) * 60 + @divFloor(@as(i64, date.tick), ticks_per_second);
    return .{ .tv_sec = seconds, .tv_nsec = @as(c_long, @mod(date.tick, ticks_per_second)) * (1_000_000_000 / ticks_per_second) };
}

/// Seconds from 1.1.1970, UTC, as a DateStamp in the system's zone.
pub fn stampOf(base: *LibCBase, seconds: i64) dos.DateStamp {
    var stamp: dos.DateStamp = .{};
    if (utility(base)) |library| {
        library.UtcToDate(seconds, &stamp);
        return stamp;
    }
    const since = seconds - dos.timezone.datestamp_epoch;
    if (since < 0) return stamp;
    const days = @divFloor(since, seconds_per_day);
    const into = since - days * seconds_per_day;
    return .{
        .days = @intCast(@min(days, std.math.maxInt(i32))),
        .minute = @intCast(@divFloor(into, 60)),
        .tick = @intCast(@mod(into, 60) * ticks_per_second),
    };
}

/// The numbers that stand for a file.
pub const Identity = struct { dev: u64, ino: u64 };

/// A file's numbers from its whole name, "Volume:dir/file": `ino` from
/// all of it, `dev` from the volume's part. Neither is 0.
pub fn identity(name: []const u8) Identity {
    var hash: u64 = 0xcbf2_9ce4_8422_2325;
    var dev: u64 = 0;
    for (name) |byte| {
        if (byte == ':' and dev == 0) dev = hash | 1;
        hash = (hash ^ byte) *% 0x0000_0100_0000_01b3;
    }
    return .{ .dev = if (dev == 0) 1 else dev, .ino = if (hash == 0) 1 else hash };
}

/// A description's numbers made, when they are not yet: from the name
/// of its file or directory, or from the address of its handle where
/// dos knows no name for it (a console, NIL:).
pub fn identify(base: *LibCBase, description: *_fd.Description) void {
    if (description.ino != 0) return;
    var name: [dos.path_max + 1]u8 = undefined;
    const named = switch (description.kind) {
        .file => base.dos.NameFromFH(description.handle, &name, name.len),
        .directory => base.dos.NameFromLock(description.lock, &name, name.len),
        else => false,
    };
    const numbers: Identity = if (named) identity(std.mem.sliceTo(&name, 0)) else .{
        .dev = 1,
        .ino = @intFromPtr(description.handle) | @intFromPtr(description.lock) | 1,
    };
    description.dev = numbers.dev;
    description.ino = numbers.ino;
}

/// `info` filled in from a FileInfoBlock and the file's numbers.
pub fn fill(base: *LibCBase, info: *libc.stat, fib: *const dos.FileInfoBlock, numbers: Identity) void {
    const directory = dos.isDirectory(fib.dir_entry_type);
    const kind: libc.mode_t = if (directory) libc.S_IFDIR else if (fib.dir_entry_type == dos.ST_SOFTLINK) libc.S_IFLNK else libc.S_IFREG;
    const when = timeOf(base, &fib.date);
    const size: u64 = fib.size;
    info.* = .{
        .st_dev = numbers.dev,
        .st_ino = numbers.ino,
        .st_mode = kind | modeOf(fib.protection, directory),
        .st_uid = fib.owner_uid,
        .st_gid = fib.owner_gid,
        .st_size = @intCast(@min(size, std.math.maxInt(i64))),
        .st_blocks = @intCast(@min((size +| 511) / 512, std.math.maxInt(i64))),
        .st_atim = when,
        .st_mtim = when,
        .st_ctim = when,
    };
}

/// `info` filled in for what a lock is on. False with errno.
pub fn ofLock(base: *LibCBase, lock: ?*dos.FileLock, info: *libc.stat) bool {
    var fib: dos.FileInfoBlock = .{};
    if (!base.dos.Examine(lock, &fib)) {
        _errno.set(base, _stream.dosError(base));
        return false;
    }
    var name: [dos.path_max + 1]u8 = undefined;
    const numbers: Identity = if (base.dos.NameFromLock(lock, &name, name.len))
        identity(std.mem.sliceTo(&name, 0))
    else
        .{ .dev = 1, .ino = @intFromPtr(lock) | 1 };
    fill(base, info, &fib, numbers);
    return true;
}

/// `info` filled in for what a description has open. A console, and a
/// handle whose handler examines nothing (NIL:), is a character device
/// that anyone may read and write. False with errno.
pub fn ofDescription(base: *LibCBase, description: *_fd.Description, info: *libc.stat) bool {
    switch (description.kind) {
        .directory => {
            if (!ofLock(base, description.lock, info)) return false;
            identify(base, description);
        },
        .file => {
            var fib: dos.FileInfoBlock = .{};
            const examined = !description.console and base.dos.ExamineFH(description.handle, &fib);
            if (!examined) {
                const code = if (description.console) dos.ERROR_ACTION_NOT_KNOWN else base.dos.IoErr();
                if (code != dos.ERROR_ACTION_NOT_KNOWN and code != dos.ERROR_NOT_IMPLEMENTED) {
                    _errno.set(base, _stream.dosError(base));
                    return false;
                }
                identify(base, description);
                info.* = .{ .st_mode = libc.S_IFCHR | 0o666, .st_rdev = 1 };
            } else {
                identify(base, description);
                fill(base, info, &fib, .{ .dev = description.dev, .ino = description.ino });
            }
        },
        .socket => info.* = .{ .st_mode = libc.S_IFSOCK | 0o666, .st_dev = 2, .st_ino = @intCast(description.socket + 1) },
        .gone => {
            _errno.set(base, libc.EBADF);
            return false;
        },
    }
    info.st_dev = if (description.kind == .socket) info.st_dev else description.dev;
    info.st_ino = if (description.kind == .socket) info.st_ino else description.ino;
    return true;
}

/// What dos says of the object `name` (dos's own form of a path).
/// False with errno: ENOENT for none, EBUSY for a file somebody has
/// for itself alone, which dos lets nobody else look at.
pub fn examine(base: *LibCBase, name: [*:0]const u8, fib: *dos.FileInfoBlock) bool {
    const lock = base.dos.Lock(name, dos.SHARED_LOCK) orelse {
        _errno.set(base, _stream.dosError(base));
        return false;
    };
    defer base.dos.UnLock(lock);
    if (!base.dos.Examine(lock, fib)) {
        _errno.set(base, _stream.dosError(base));
        return false;
    }
    return true;
}

/// The owner a FileInfoBlock tells of, as `SetOwner` takes one: the
/// user's number above the group's.
pub fn ownerIn(fib: *const dos.FileInfoBlock) u32 {
    return @as(u32, fib.owner_uid) << 16 | fib.owner_gid;
}

/// What `SetOwner` is to be handed for `chown`'s two numbers, each of
/// which may be -1 for the one the file has. Null with errno EINVAL
/// for a number dos has no room for.
pub fn ownerOf(base: *LibCBase, fib: *const dos.FileInfoBlock, owner: libc.uid_t, group: libc.gid_t) ?u32 {
    const keep = ~@as(c_uint, 0);
    const user: c_uint = if (owner == keep) fib.owner_uid else owner;
    const its_group: c_uint = if (group == keep) fib.owner_gid else group;
    if (user > 0xFFFF or its_group > 0xFFFF) {
        _errno.set(base, libc.EINVAL);
        return null;
    }
    return @as(u32, @intCast(user)) << 16 | @as(u32, @intCast(its_group));
}

/// Whether the `SetOwner` that failed just now failed because the file
/// system keeps no owner: that is no error for `chown`.
pub fn ownerIgnored(base: *LibCBase) bool {
    const code = base.dos.IoErr();
    return code == dos.ERROR_ACTION_NOT_KNOWN or code == dos.ERROR_NOT_IMPLEMENTED;
}
