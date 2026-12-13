// SPDX-License-Identifier: MIT
//! Record locks: fcntl's F_SETLK, F_SETLKW and F_GETLK on dos's
//! `LockRecord` and `UnLockRecord`.
//!
//! **The two do not mean the same**, and this file is what stands
//! between them.
//! - dos's locks belong to a handle: two handles of one program on one
//!   file keep each other out. POSIX's belong to the process: a second
//!   descriptor of the same file is never in the way of the first. So
//!   every lock an opener holds on one file is held through one handle,
//!   the one of the descriptor that locked first (`File.owner`), and a
//!   lock call through another descriptor of that file - told by the
//!   file's whole name, as `st_ino` is - goes through it too.
//! - dos gives a lock back by exactly the offset and length it was
//!   taken with. POSIX unlocks any range, cuts a lock in two and
//!   changes its kind in place. So the ranges held are kept here
//!   (`Segment`, none overlapping another, each one lock of dos's), and
//!   a call that changes a part of one takes the new locks first and
//!   gives the old one back after: a handle is never in its own way, so
//!   the bytes are never free in between.
//!
//! Where a new lock has the offset and length of one held already (a
//! read lock made a write lock), dos holds two with the same range for
//! a moment, and `UnLockRecord` gives back the older: that is how
//! `sdk.dos.record.Records` answers, which every handler in the tree
//! keeps its locks with.
//!
//! **When the locks go.** With the descriptor they are held through,
//! and with any descriptor a lock call was made through: POSIX gives
//! back all of a process's locks on a file when any descriptor of it is
//! closed, and this is as much of that as costs nothing - a descriptor
//! of the same file that never made a lock call closes without a look
//! at the file's name.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _stream = @import("../stdio/_stream.zig");
const _fd = @import("_fd.zig");
const _stat = @import("_stat.zig");
const Description = _fd.Description;

/// The end of a range that has none.
pub const forever: u64 = std.math.maxInt(u64);

/// A range held: one lock of dos's, [start, end).
const Segment = struct {
    next: ?*Segment = null,
    start: u64,
    end: u64,
    exclusive: bool,
};

/// A file the opener holds record locks on.
pub const File = struct {
    next: ?*File = null,
    /// The description whose handle holds the locks.
    owner: *Description,
    segments: ?*Segment = null,
};

fn first(base: *LibCBase) ?*File {
    return @ptrCast(@alignCast(base.posix.records));
}

fn create(base: *LibCBase, comptime T: type) ?*T {
    const block = _heap.alloc(base, @sizeOf(T)) orelse return null;
    return @ptrCast(@alignCast(block));
}

/// The locks held on the file a description has open: through the
/// description itself, or through another of the same file. Null when
/// there are none.
fn find(base: *LibCBase, description: *Description) ?*File {
    if (description.records) |known| return @ptrCast(@alignCast(known));
    var next = first(base);
    while (next) |file| : (next = file.next) {
        if (file.owner == description) return file;
    }
    if (first(base) == null) return null;
    _stat.identify(base, description);
    next = first(base);
    while (next) |file| : (next = file.next) {
        _stat.identify(base, file.owner);
        if (file.owner.dev == description.dev and file.owner.ino == description.ino) {
            description.records = file;
            return file;
        }
    }
    return null;
}

/// dos's length for [start, end).
fn span(start: u64, end: u64) u64 {
    return end - start;
}

/// A lock of dos's taken on [start, end). False with IoErr() saying
/// why.
fn take(base: *LibCBase, handle: ?*dos.FileHandle, start: u64, end: u64, exclusive: bool, wait: bool) bool {
    const mode: u32 = if (exclusive)
        (if (wait) dos.record.REC_EXCLUSIVE else dos.record.REC_EXCLUSIVE_IMMED)
    else
        (if (wait) dos.record.REC_SHARED else dos.record.REC_SHARED_IMMED);
    return base.dos.LockRecord(handle, start, span(start, end), mode, if (wait) std.math.maxInt(u32) else 0);
}

fn give(base: *LibCBase, handle: ?*dos.FileHandle, start: u64, end: u64) void {
    _ = base.dos.UnLockRecord(handle, start, span(start, end));
}

/// The errno value for a `LockRecord` that failed just now.
fn lockError(base: *LibCBase) c_int {
    return switch (base.dos.IoErr()) {
        dos.ERROR_LOCK_COLLISION, dos.ERROR_LOCK_TIMEOUT => libc.EAGAIN,
        dos.ERROR_ACTION_NOT_KNOWN, dos.ERROR_NOT_IMPLEMENTED => libc.ENOLCK,
        dos.ERROR_NO_FREE_STORE => libc.ENOLCK,
        else => _stream.dosError(base),
    };
}

/// A piece of an older segment kept: locked anew as [start, end) and
/// put in front of `at`.
fn keep(base: *LibCBase, handle: ?*dos.FileHandle, at: *?*Segment, start: u64, end: u64, exclusive: bool) void {
    const piece = create(base, Segment) orelse return;
    if (!take(base, handle, start, end, exclusive, false)) {
        _heap.release(base, @ptrCast(piece));
        return;
    }
    piece.* = .{ .next = at.*, .start = start, .end = end, .exclusive = exclusive };
    at.* = piece;
}

/// Every segment's part inside [start, end) given back; what of a
/// segment lies outside stays locked, as segments of its own.
fn clear(base: *LibCBase, file: *File, start: u64, end: u64) void {
    const handle = file.owner.handle;
    var link: *?*Segment = &file.segments;
    while (link.*) |segment| {
        if (segment.end <= start or segment.start >= end) {
            link = &segment.next;
            continue;
        }
        if (segment.start < start) {
            keep(base, handle, link, segment.start, start, segment.exclusive);
            if (link.* != segment) link = &link.*.?.next;
        }
        if (segment.end > end) {
            keep(base, handle, link, end, segment.end, segment.exclusive);
            if (link.* != segment) link = &link.*.?.next;
        }
        give(base, handle, segment.start, segment.end);
        link.* = segment.next;
        _heap.release(base, @ptrCast(segment));
    }
}

/// A file without a segment left is forgotten, and no description
/// remembers it.
fn drop(base: *LibCBase, file: *File) void {
    var link: *?*File = @ptrCast(@alignCast(&base.posix.records));
    while (link.*) |one| : (link = &one.next) {
        if (one != file) continue;
        link.* = one.next;
        break;
    }
    for (_fd.entriesOf(base)) |entry| {
        const description = entry.description orelse continue;
        if (description.records == @as(?*anyopaque, @ptrCast(file))) description.records = null;
    }
    _heap.release(base, @ptrCast(file));
}

/// F_SETLK and F_SETLKW: [start, end) of a file locked for reading
/// (`kind` F_RDLCK) or writing (F_WRLCK), or given back (F_UNLCK).
/// False with errno EAGAIN when another holds a lock in the way and
/// `wait` is false, ENOLCK when the file's handler keeps no record
/// locks or there is no memory.
pub fn set(base: *LibCBase, description: *Description, kind: c_short, start: u64, end: u64, wait: bool) bool {
    if (kind == libc.F_UNLCK) {
        const file = find(base, description) orelse return true;
        clear(base, file, start, end);
        if (file.segments == null) drop(base, file);
        return true;
    }
    const exclusive = kind == libc.F_WRLCK;
    const file = find(base, description) orelse made: {
        const new = create(base, File) orelse {
            _errno.set(base, libc.ENOLCK);
            return false;
        };
        new.* = .{ .next = first(base), .owner = description };
        base.posix.records = new;
        break :made new;
    };
    // One segment of the same kind over the whole range: held already.
    var next = file.segments;
    while (next) |segment| : (next = segment.next) {
        if (segment.exclusive == exclusive and segment.start <= start and segment.end >= end) return true;
    }
    const segment = create(base, Segment) orelse {
        if (file.segments == null) drop(base, file);
        _errno.set(base, libc.ENOLCK);
        return false;
    };
    if (!take(base, file.owner.handle, start, end, exclusive, wait)) {
        _errno.set(base, lockError(base));
        _heap.release(base, @ptrCast(segment));
        if (file.segments == null) drop(base, file);
        return false;
    }
    // The new lock is dos's youngest on these bytes: what older
    // segments held of them goes, the oldest lock of a range first.
    clear(base, file, start, end);
    segment.* = .{ .next = file.segments, .start = start, .end = end, .exclusive = exclusive };
    file.segments = segment;
    return true;
}

/// A lock taken to see whether it can be had is given back. Where a
/// segment of the other kind has the same range, dos gave that one
/// back as the older: it is taken again, and the probe goes.
fn undo(base: *LibCBase, file: ?*File, handle: ?*dos.FileHandle, start: u64, end: u64, exclusive: bool) void {
    give(base, handle, start, end);
    var next = if (file) |one| one.segments else null;
    while (next) |segment| : (next = segment.next) {
        if (segment.start != start or segment.end != end or segment.exclusive == exclusive) continue;
        if (take(base, handle, start, end, segment.exclusive, false)) {
            give(base, handle, start, end);
        } else {
            segment.exclusive = exclusive;
        }
    }
}

/// F_GETLK: what stands in the way of a lock on [start, end), for
/// writing (`exclusive`) or reading. F_UNLCK when nothing does, F_RDLCK
/// or F_WRLCK for another's lock of that kind; null with errno ENOLCK
/// when the file's handler keeps no record locks. The opener's own
/// locks are never in the way.
pub fn probe(base: *LibCBase, description: *Description, exclusive: bool, start: u64, end: u64) ?c_short {
    const file = find(base, description);
    const handle = if (file) |one| one.owner.handle else description.handle;
    if (take(base, handle, start, end, exclusive, false)) {
        undo(base, file, handle, start, end, exclusive);
        return libc.F_UNLCK;
    }
    const code = lockError(base);
    if (code != libc.EAGAIN) {
        _errno.set(base, code);
        return null;
    }
    // A reading lock is kept out by a writing one alone.
    if (!exclusive) return libc.F_WRLCK;
    if (take(base, handle, start, end, false, false)) {
        undo(base, file, handle, start, end, false);
        return libc.F_RDLCK;
    }
    return libc.F_WRLCK;
}

/// A descriptor of a file is being closed: when the opener's locks on
/// the file are held through its description, or a lock call was made
/// through it, they are all given back.
pub fn closing(base: *LibCBase, description: *Description) void {
    if (base.posix.records == null) return;
    var found: ?*File = @ptrCast(@alignCast(description.records));
    var next = first(base);
    while (next) |file| : (next = file.next) {
        if (file.owner == description) found = file;
    }
    const file = found orelse return;
    clear(base, file, 0, forever);
    drop(base, file);
}
