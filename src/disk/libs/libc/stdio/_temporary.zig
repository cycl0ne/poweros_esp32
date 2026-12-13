// SPDX-License-Identifier: MIT
//! Temporary files: the names `tmpnam` and `tmpfile` make, and the files
//! of `tmpfile`, which go when their stream is closed.
//!
//! **Names** are in `T:`, where the system keeps what need not outlive
//! its run: `T:tmp` and two numbers in hexadecimal, the opener's task -
//! its address, which no other task has while it lives - and a count of
//! the opener's own. A name is handed out when no file has it: it is
//! looked for first (`Lock`), and the count goes on until one is free.
//!
//! **A file of `tmpfile`** cannot be deleted while it is open - dos
//! refuses that -, so the library keeps its name on a list in the
//! opener's base and deletes it when the stream is closed: by `fclose`,
//! by `freopen`, or with the library, when the program left it open.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const _heap = @import("../memory/_heap.zig");

/// A name as these calls make one, its NUL counted.
pub const Name = [libc.L_tmpnam]u8;

/// One file of `tmpfile` whose stream is open.
pub const Entry = extern struct {
    next: ?*Entry = null,
    stream: *_stream.Stream,
    name: Name,
};

/// What a base holds of its temporary files.
pub const State = extern struct {
    /// The files of `tmpfile` not yet closed, the newest first.
    files: ?*Entry = null,
    /// How many names were made: the next name's second number.
    serial: u32 = 0,
    /// Where `tmpnam` writes when it is handed no buffer.
    name: Name = @splat(0),
};

/// How many names are tried before a call gives up: the folder would
/// have to hold that many files of this very task's.
const tries = 4096;

/// A name in `T:` that no file has, written into `name` as a string.
/// False when none was found.
pub fn makeName(base: *LibCBase, name: *Name) bool {
    const state = &base.more.temporary;
    var tried: usize = 0;
    while (tried < tries) : (tried += 1) {
        state.serial +%= 1;
        const task: u32 = @truncate(@intFromPtr(base.task));
        const text = std.fmt.bufPrint(name[0 .. name.len - 1], "T:tmp{x:0>8}.{x}", .{ task, state.serial }) catch unreachable;
        name[text.len] = 0;
        const lock = base.dos.Lock(@ptrCast(name), dos.SHARED_LOCK) orelse {
            // A file another has for itself is there all the same.
            if (base.dos.IoErr() == dos.ERROR_OBJECT_IN_USE) continue;
            return true;
        };
        base.dos.UnLock(lock);
    }
    return false;
}

/// A stream of `tmpfile` put on the list with its file's name. False when
/// there is no memory.
pub fn note(base: *LibCBase, stream: *_stream.Stream, name: *const Name) bool {
    const block = _heap.alloc(base, @sizeOf(Entry)) orelse return false;
    const entry: *Entry = @ptrCast(@alignCast(block));
    entry.* = .{ .next = base.more.temporary.files, .stream = stream, .name = name.* };
    base.more.temporary.files = entry;
    return true;
}

/// The entry of a stream that is about to be closed, taken off the list;
/// null for a stream that is no temporary file's. `remove` deletes the
/// file once the stream is closed.
pub fn take(base: *LibCBase, stream: *const _stream.Stream) ?*Entry {
    var link: *?*Entry = &base.more.temporary.files;
    while (link.*) |entry| : (link = &entry.next) {
        if (entry.stream == stream) {
            link.* = entry.next;
            return entry;
        }
    }
    return null;
}

/// The file of an entry `take` answered deleted, and the entry freed.
pub fn remove(base: *LibCBase, entry: *Entry) void {
    _ = base.dos.DeleteFile(@ptrCast(&entry.name));
    _heap.release(base, @ptrCast(entry));
}

/// Every file of `tmpfile` still on the list deleted: the library is
/// being closed, and its streams are closed already. The entries go with
/// the heap.
pub fn removeAll(base: *LibCBase) void {
    while (base.more.temporary.files) |entry| {
        base.more.temporary.files = entry.next;
        _ = base.dos.DeleteFile(@ptrCast(&entry.name));
    }
}
