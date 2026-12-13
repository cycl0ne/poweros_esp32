// SPDX-License-Identifier: MIT
//! select: waiting for descriptors, told as sets.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _fd = @import("../posix/_fd.zig");
const _wait = @import("_wait.zig");

/// Waits until one of the descriptors in three sets is ready, or a
/// time has passed.
///
/// SYNOPSIS:
/// ```zig
/// fn select(base: *LibCBase, count: c_int, readers: ?*libc.fd_set, writers: ?*libc.fd_set, exceptions: ?*libc.fd_set,
///     timeout: ?*libc.timeval) c_int
/// ```
///
/// SINCE: 1.3. LVO -1816.
///
/// INPUTS:
/// - `count`: one more than the highest descriptor in any set; at
///   most FD_SETSIZE (1024).
/// - `readers`: the descriptors to wait for until reading them would not
///   wait, or null.
/// - `writers`: until writing them would not wait, or null.
/// - `exceptions`: until something exceptional comes, or null.
/// - `timeout`: how long to wait at most; zero only looks; null waits
///   for ever.
///
/// RESULT:
/// How many descriptors are ready, counted once for each set they are
/// ready in; the sets then hold only those. 0 when the time passed:
/// the sets are empty. -1 with errno EBADF for a number in a set that
/// names nothing, EINVAL for a `count` or a time that is none, EINTR
/// for a break, ENOMEM; the sets are then as they were.
///
/// BEHAVIOR:
/// Sockets, files and consoles may stand in the same sets, and what
/// "ready" means depends on which a descriptor is
/// (`socket/_wait.zig`):
/// - a socket is ready when the stack says so: data or a connection
///   to accept or the stream's end to read, room to send or a
///   connection begun without waiting that now stands to write,
///   urgent data as the exception;
/// - a file is always ready to read and to write, whether or not
///   anything is left in it, and so is NIL:;
/// - a console is always ready to write, and ready to read once a
///   line was typed (dos's `WaitForChar`);
/// - only a socket is ever exceptional.
///
/// Sockets alone are waited for in one call of the stack's. A console
/// among sockets is asked every 50 ms while the sockets are waited
/// for, so a line typed is noticed up to that much late. With no
/// descriptor in any set the call sleeps for the time, to dos's tick
/// of 20 ms.
///
/// `timeout` is left as it was: the time that was left is not written
/// back.
///
/// CONTEXT:
/// - Waits: yes, unless something is ready or the time is zero.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process for a console or the plain sleep; a Task will
///   do for sockets: the one the opener's socket calls belong to.
///
/// NOTES:
/// A socket's connection that failed is told as readable, as the
/// stack tells it; `recv` then says why.
///
/// SEE ALSO:
/// `poll`, `recv`, `accept`, `connect`, bsdsocket.library's
/// `WaitSelect`
pub fn select(base: *LibCBase, count: c_int, readers: ?*libc.fd_set, writers: ?*libc.fd_set, exceptions: ?*libc.fd_set, timeout: ?*libc.timeval) callconv(.c) c_int {
    if (count < 0 or count > libc.FD_SETSIZE) return invalid(base);
    var micros: ?u64 = null;
    if (timeout) |time| {
        if (time.tv_sec < 0 or time.tv_usec < 0 or time.tv_usec >= 1_000_000) return invalid(base);
        micros = @as(u64, @intCast(time.tv_sec)) *| 1_000_000 +| @as(u64, @intCast(time.tv_usec));
    }
    const sets = [3]?*libc.fd_set{ readers, writers, exceptions };
    const bits = [3]u8{ _wait.readable, _wait.writable, _wait.exceptional };

    // Every descriptor named must be one, before anything is waited for.
    const entries = _fd.entriesOf(base);
    var named: usize = 0;
    var fd: usize = 0;
    while (fd < @as(usize, @intCast(count))) : (fd += 1) {
        if (wanted(&sets, &bits, fd) == 0) continue;
        if (fd >= entries.len or entries[fd].description == null) {
            _errno.set(base, libc.EBADF);
            return -1;
        }
        named += 1;
    }

    var local: [_wait.on_stack]_wait.Query = undefined;
    const queries = _wait.room(base, &local, named) orelse return -1;
    defer _wait.done(base, &local, queries);
    var at: usize = 0;
    fd = 0;
    while (fd < @as(usize, @intCast(count))) : (fd += 1) {
        const want = wanted(&sets, &bits, fd);
        if (want == 0) continue;
        queries[at] = .{ .fd = @intCast(fd), .want = want };
        at += 1;
    }

    if (_wait.wait(base, queries, micros) < 0) return -1;
    for (sets) |set| {
        if (set) |one| one.fds_bits = @splat(0);
    }
    var ready: c_int = 0;
    for (queries) |query| {
        for (sets, bits) |set, bit| {
            if (query.got & bit == 0) continue;
            const one = set.?;
            const number: usize = @intCast(query.fd);
            one.fds_bits[number / word] |= @as(c_ulong, 1) << @intCast(number % word);
            ready += 1;
        }
    }
    return ready;
}

/// The bits in one word of an fd_set.
const word = @bitSizeOf(c_ulong);

/// What the sets ask of descriptor `fd`.
fn wanted(sets: *const [3]?*libc.fd_set, bits: *const [3]u8, fd: usize) u8 {
    var want: u8 = 0;
    for (sets, bits) |set, bit| {
        const one = set orelse continue;
        if (one.fds_bits[fd / word] & (@as(c_ulong, 1) << @intCast(fd % word)) != 0) want |= bit;
    }
    return want;
}

fn invalid(base: *LibCBase) c_int {
    _errno.set(base, libc.EINVAL);
    return -1;
}
