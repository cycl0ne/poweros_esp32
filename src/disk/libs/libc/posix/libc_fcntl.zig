// SPDX-License-Identifier: MIT
//! libc_fcntl: what C's `fcntl` is - a descriptor's flags, another
//! number for it, and record locks.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("_fd.zig");
const _record = @import("_record.zig");
const _socket = @import("../socket/_socket.zig");

/// Asks or changes what a descriptor is, by `command`.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_fcntl(base: *LibCBase, fd: c_int, command: c_int, argument: usize) c_int
/// ```
///
/// SINCE: 1.2. LVO -1548.
///
/// INPUTS:
/// - `fd`: the descriptor.
/// - `command`: F_DUPFD, F_DUPFD_CLOEXEC, F_GETFD, F_SETFD, F_GETFL,
///   F_SETFL, F_GETLK, F_SETLK or F_SETLKW.
/// - `argument`: an `int` for F_DUPFD, F_SETFD and F_SETFL, the address
///   of a `struct flock` for the three lock commands, nothing for the
///   others.
///
/// RESULT:
/// What the command answers, below; -1 with errno EBADF for a number
/// that names nothing, EINVAL for a command that is none.
///
/// BEHAVIOR:
/// - F_DUPFD: another number for what `fd` has open, the lowest free
///   one from `argument` on; the number. F_DUPFD_CLOEXEC sets the new
///   number's FD_CLOEXEC as well. EINVAL for an `argument` out of
///   range, EMFILE when none is free.
/// - F_GETFD, F_SETFD: the number's own flag, FD_CLOEXEC. It is kept
///   and answered and does nothing: no call here puts another program
///   in this one's place.
/// - F_GETFL: the way the file was opened (O_RDONLY, O_WRONLY, O_RDWR)
///   and O_APPEND, O_NONBLOCK, O_SYNC, O_DSYNC. F_SETFL sets O_APPEND
///   and O_NONBLOCK from `argument` and leaves the rest; on a socket
///   O_NONBLOCK is told to bsdsocket.library.
/// - F_SETLK: the range of the file the `flock` names locked for
///   reading (`l_type` F_RDLCK: others may lock it for reading too) or
///   for writing (F_WRLCK: nobody else may lock it), or given back
///   (F_UNLCK); 0. EAGAIN when another holds a lock in the way. A range
///   is `l_len` bytes from `l_start`, counted from `l_whence`; `l_len`
///   0 is to the file's end, however it grows.
/// - F_SETLKW: as F_SETLK, but it waits until the range is free.
/// - F_GETLK: whether the lock the `flock` names could be set. If so
///   its `l_type` becomes F_UNLCK; if not, `l_type` says what kind of
///   lock is in the way, and `l_whence`, `l_start` and `l_len` the range
///   that was asked about.
///
/// The locks are dos's record locks (`LockRecord`), and keep out other
/// record locks alone: nobody is kept from reading or writing. They
/// are the opener's, as POSIX's are a process's: a second descriptor
/// of the same file is not in the first's way, a range may be locked
/// again in another kind, cut or given back in parts. They go when the
/// descriptor they were set through is closed, and with the library.
/// `posix/_record.zig` says how.
///
/// C's `fcntl` is in the program (`sdk/libc/variadic.c`), since it
/// takes `...`.
///
/// CONTEXT:
/// - Waits: yes for the lock commands: for the file's handler, and
///   F_SETLKW for whoever holds the range.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// BUGS:
/// - F_GETLK cannot say who holds the lock in the way, nor which bytes
///   of the range it covers: `l_pid` is 0 and the range is the one
///   asked about. dos tells neither.
/// - A handler that keeps no record locks (a console, NIL:, FAT)
///   answers the three lock commands with ENOLCK.
/// - F_SETLKW does not notice two programs waiting for each other
///   (EDEADLK).
/// - POSIX gives back every lock of a process on a file when any
///   descriptor of that file is closed. Here they go with the
///   descriptor they are held through and with one a lock call was
///   made through; another descriptor of the same file closes without
///   touching them.
///
/// SEE ALSO:
/// `libc_open`, `dup`, `close`
pub fn libc_fcntl(base: *LibCBase, fd: c_int, command: c_int, argument: usize) callconv(.c) c_int {
    const description = _fd.get(base, fd) orelse return -1;
    const entry = &_fd.entriesOf(base)[@intCast(fd)];
    const value: c_int = @truncate(@as(isize, @bitCast(argument)));
    switch (command) {
        libc.F_DUPFD => return _fd.attach(base, description, value, 0) orelse -1,
        libc.F_DUPFD_CLOEXEC => return _fd.attach(base, description, value, libc.FD_CLOEXEC) orelse -1,
        libc.F_GETFD => return entry.flags,
        libc.F_SETFD => {
            entry.flags = value & libc.FD_CLOEXEC;
            return 0;
        },
        libc.F_GETFL => return description.status,
        libc.F_SETFL => {
            const settable = libc.O_APPEND | libc.O_NONBLOCK;
            const status = (description.status & ~settable) | (value & settable);
            if (description.kind == .socket and (status ^ description.status) & libc.O_NONBLOCK != 0) {
                if (!_socket.setNonBlocking(base, description, status & libc.O_NONBLOCK != 0)) return -1;
            }
            description.status = status;
            return 0;
        },
        libc.F_GETLK, libc.F_SETLK, libc.F_SETLKW => return record(base, fd, command, @ptrFromInt(argument)),
        else => {},
    }
    _errno.set(base, libc.EINVAL);
    return -1;
}

fn fail(base: *LibCBase, code: c_int) c_int {
    _errno.set(base, code);
    return -1;
}

/// The three lock commands: the `flock`'s range made into bytes from
/// the file's start, and handed to `_record.zig`.
fn record(base: *LibCBase, fd: c_int, command: c_int, given: ?*libc.flock) c_int {
    const description = _fd.fileOf(base, fd, libc.EINVAL) orelse return -1;
    const lock = given orelse return fail(base, libc.EFAULT);
    const kind = lock.l_type;
    if (kind != libc.F_RDLCK and kind != libc.F_WRLCK and (kind != libc.F_UNLCK or command == libc.F_GETLK)) return fail(base, libc.EINVAL);
    if (command != libc.F_GETLK) {
        if (kind == libc.F_RDLCK and !_fd.readable(description)) return fail(base, libc.EBADF);
        if (kind == libc.F_WRLCK and !_fd.writable(description)) return fail(base, libc.EBADF);
    }
    var from: i64 = 0;
    if (lock.l_whence != libc.SEEK_SET) {
        const was = _fd.position(base, description);
        if (was < 0) return -1;
        from = was;
        if (lock.l_whence == libc.SEEK_END) {
            from = _fd.length(base, description);
            _ = _fd.moveTo(base, description, was);
            if (from < 0) return -1;
        } else if (lock.l_whence != libc.SEEK_CUR) {
            return fail(base, libc.EINVAL);
        }
    }
    var first = std.math.add(i64, from, lock.l_start) catch return fail(base, libc.EOVERFLOW);
    var last: i64 = 0;
    if (lock.l_len < 0) {
        last = first;
        first = std.math.add(i64, first, lock.l_len) catch return fail(base, libc.EOVERFLOW);
    } else {
        last = std.math.add(i64, first, lock.l_len) catch return fail(base, libc.EOVERFLOW);
    }
    if (first < 0) return fail(base, libc.EINVAL);
    const start: u64 = @intCast(first);
    const end: u64 = if (lock.l_len == 0) _record.forever else @intCast(last);
    if (command == libc.F_GETLK) {
        const held = _record.probe(base, description, kind == libc.F_WRLCK, start, end) orelse return -1;
        lock.l_type = held;
        if (held != libc.F_UNLCK) {
            lock.l_whence = @intCast(libc.SEEK_SET);
            lock.l_start = first;
            lock.l_len = if (lock.l_len == 0) 0 else last - first;
            lock.l_pid = 0;
        }
        return 0;
    }
    return if (_record.set(base, description, kind, start, end, command == libc.F_SETLKW)) 0 else -1;
}
