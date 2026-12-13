// SPDX-License-Identifier: MIT
//! poll: waiting for descriptors, told as a list.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _wait = @import("_wait.zig");

/// Waits until one of a list of descriptors is ready, or a time has
/// passed.
///
/// SYNOPSIS:
/// ```zig
/// fn poll(base: *LibCBase, fds: ?[*]libc.pollfd, count: libc.nfds_t, timeout: c_int) c_int
/// ```
///
/// SINCE: 1.3. LVO -1820.
///
/// INPUTS:
/// - `fds`: the list: for each, `fd` and in `events` what is waited
///   for - POLLIN, POLLOUT, POLLPRI or'ed. An entry with a negative
///   `fd` is skipped. Null with a `count` of 0.
/// - `count`: how many entries; at most OPEN_MAX (1024).
/// - `timeout`: how long to wait at most, in thousandths of a second;
///   0 only looks; negative waits for ever.
///
/// RESULT:
/// How many entries have something in `revents`; 0 when the time
/// passed. -1 with errno EINVAL for a `count` too large, EINTR for a
/// break, ENOMEM.
///
/// BEHAVIOR:
/// Each entry's `revents` is written: POLLIN, POLLOUT and POLLPRI as
/// they were asked for and came true, POLLNVAL alone for a number
/// that names nothing - which counts as ready. What "ready" means is
/// what it means to `select`, descriptor by descriptor
/// (`socket/_wait.zig`): the stack's word for a socket, always for a
/// file, a typed line for a console to read. POLLRDNORM and
/// POLLWRNORM are POLLIN and POLLOUT.
///
/// CONTEXT:
/// - Waits: yes, unless something is ready or the time is zero.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a process for a console or the plain sleep; a Task will
///   do for sockets: the one the opener's socket calls belong to.
///
/// NOTES:
/// POLLHUP and POLLERR are never answered: the stack tells a
/// connection that ended or failed as readable, so POLLIN comes, and
/// the `recv` after it answers 0 or says why.
///
/// SEE ALSO:
/// `select`, `recv`, bsdsocket.library's `WaitSelect`
pub fn poll(base: *LibCBase, fds: ?[*]libc.pollfd, count: libc.nfds_t, timeout: c_int) callconv(.c) c_int {
    if (count > libc.OPEN_MAX or (fds == null and count != 0)) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    var none: [0]libc.pollfd = .{};
    const list: []libc.pollfd = if (fds) |first| first[0..count] else &none;
    var local: [_wait.on_stack]_wait.Query = undefined;
    const queries = _wait.room(base, &local, list.len) orelse return -1;
    defer _wait.done(base, &local, queries);
    for (list, queries) |entry, *query| {
        var want: u8 = 0;
        if (entry.events & (libc.POLLIN | libc.POLLRDNORM) != 0) want |= _wait.readable;
        if (entry.events & (libc.POLLOUT | libc.POLLWRNORM) != 0) want |= _wait.writable;
        if (entry.events & libc.POLLPRI != 0) want |= _wait.exceptional;
        query.* = .{ .fd = entry.fd, .want = want };
    }
    const micros: ?u64 = if (timeout < 0) null else @as(u64, @intCast(timeout)) * 1000;
    const ready = _wait.wait(base, queries, micros);
    if (ready < 0) return -1;
    for (list, queries) |*entry, query| {
        var came: c_short = 0;
        if (query.got & _wait.invalid != 0) came = libc.POLLNVAL;
        if (query.got & _wait.readable != 0) came |= entry.events & (libc.POLLIN | libc.POLLRDNORM);
        if (query.got & _wait.writable != 0) came |= entry.events & (libc.POLLOUT | libc.POLLWRNORM);
        if (query.got & _wait.exceptional != 0) came |= libc.POLLPRI;
        entry.revents = came;
    }
    return ready;
}
