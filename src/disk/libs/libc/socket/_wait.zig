// SPDX-License-Identifier: MIT
//! Waiting for descriptors: what `select` and `poll` both do, once each
//! has put what it was asked into a list of `Query`.
//!
//! **What "ready" means** depends on what the descriptor is:
//!
//! - A **socket** is ready when the stack says so (`WaitSelect`): to
//!   read with data, a connection to accept, the end of the stream or a
//!   connection gone; to write when a send would not wait, and when a
//!   connection begun without waiting stands; exceptional while urgent
//!   data is announced.
//! - A **file** is always ready to read and to write, as POSIX has it:
//!   reading it never waits for anyone. That says nothing of whether
//!   there is anything left to read. So is a directory's descriptor, to
//!   read; and NIL:.
//! - A **console** is always ready to write. It is ready to read when
//!   dos's `WaitForChar` says so: a whole line typed, in a console that
//!   hands out lines. A console with O_NONBLOCK is asked the same.
//! - Nothing but a socket is ever exceptional.
//!
//! **How the wait is done.** Sockets alone are one `WaitSelect` for the
//! whole time. One console alone is `WaitForChar`. dos and the stack
//! have no wait in common, so a console among sockets, or several
//! consoles, are looked at in turns of `turn` microseconds: the sockets
//! are waited for that long, then the consoles are asked. A line typed
//! is noticed up to that much late; a socket never is. With nothing
//! that could become ready, the call only lets the time pass.
//!
//! **A break** (Ctrl-C) ends a wait that has a socket in it: -1 with
//! errno EINTR. A wait on consoles and time alone is not ended by one.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const libc = sdk.libc;
const bsd = sdk.bsdsocket;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _heap = @import("../memory/_heap.zig");
const _fd = @import("../posix/_fd.zig");
const _socket = @import("_socket.zig");

/// What is asked of a descriptor, and answered.
pub const readable: u8 = 1;
pub const writable: u8 = 2;
pub const exceptional: u8 = 4;
/// Answered alone: the number names nothing that can be waited for.
pub const invalid: u8 = 8;

/// One descriptor waited for. A negative `fd` is skipped.
pub const Query = extern struct {
    fd: c_int = -1,
    want: u8 = 0,
    got: u8 = 0,
};

/// How long a console among sockets goes unasked, in microseconds.
pub const turn: u64 = 50_000;

/// How many queries a call keeps on its stack before it asks the heap.
pub const on_stack = 32;

/// Room for `count` queries: `local` when they fit, a block of the
/// heap's otherwise. Null with errno ENOMEM.
pub fn room(base: *LibCBase, local: *[on_stack]Query, count: usize) ?[]Query {
    if (count <= on_stack) return local[0..count];
    const block = _heap.alloc(base, count * @sizeOf(Query)) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    return @as([*]Query, @ptrCast(@alignCast(block)))[0..count];
}

/// `room`'s queries given back.
pub fn done(base: *LibCBase, local: *[on_stack]Query, queries: []Query) void {
    if (queries.ptr != @as([*]Query, local)) _heap.release(base, @ptrCast(queries.ptr));
}

fn description(base: *LibCBase, fd: c_int) ?*_fd.Description {
    const entries = _fd.entriesOf(base);
    if (fd < 0 or @as(usize, @intCast(fd)) >= entries.len) return null;
    return entries[@intCast(fd)].description;
}

fn tally(queries: []const Query) c_int {
    var ready: c_int = 0;
    for (queries) |query| ready += @intFromBool(query.got != 0);
    return ready;
}

/// Waits until one of `queries` is ready, or for `timeout` microseconds
/// (null: for ever, 0: only looks). Each query's `got` says what it is
/// ready for; the answer is how many have one, 0 when the time passed,
/// or -1 with errno EINTR or what the stack failed with.
pub fn wait(base: *LibCBase, queries: []Query, timeout: ?u64) c_int {
    var read: bsd.fd_set = .{};
    var write: bsd.fd_set = .{};
    var except: bsd.fd_set = .{};
    var top: i32 = 0;
    var consoles: usize = 0;
    var console: ?*dos.FileHandle = null;

    for (queries) |*query| {
        query.got = 0;
        if (query.fd < 0) continue;
        const what = description(base, query.fd) orelse {
            query.got = invalid;
            continue;
        };
        switch (what.kind) {
            .gone => query.got = invalid,
            .directory => query.got = query.want & readable,
            .file => if (what.console) {
                query.got = query.want & writable;
                if (query.want & readable != 0) {
                    consoles += 1;
                    console = what.handle;
                }
            } else {
                query.got = query.want & (readable | writable);
            },
            .socket => {
                if (what.socket < 0 or what.socket >= bsd.FD_SETSIZE) {
                    query.got = invalid;
                    continue;
                }
                if (query.want & readable != 0) read.set(what.socket);
                if (query.want & writable != 0) write.set(what.socket);
                if (query.want & exceptional != 0) except.set(what.socket);
                if (query.want != 0) top = @max(top, what.socket + 1);
            },
        }
    }

    const sys = base.sys_base;
    const stack = if (top > 0) base.posix.sockets.stack else null;
    const deadline: ?u64 = if (timeout) |micros| sys.UptimeUs() +| micros else null;
    while (true) {
        if (consoles != 0) {
            for (queries) |*query| {
                if (query.fd < 0 or query.want & readable == 0 or query.got & (readable | invalid) != 0) continue;
                const what = description(base, query.fd) orelse continue;
                if (what.kind != .file or !what.console) continue;
                if (base.dos.WaitForChar(what.handle, 0)) query.got |= readable;
            }
        }
        var ready = tally(queries);
        // How long this turn may wait: not at all with something ready.
        var patience: ?u64 = 0;
        if (ready == 0) {
            patience = null;
            if (deadline) |end| {
                const now = sys.UptimeUs();
                patience = if (now >= end) 0 else end - now;
            }
        }
        const last = patience != null and patience.? == 0;

        if (stack) |sb| {
            if (consoles != 0) patience = @min(patience orelse turn, turn);
            var r = read;
            var w = write;
            var x = except;
            var time: bsd.timeval = .{};
            if (patience) |micros| {
                time = .{ .secs = @intCast(@min(micros / 1_000_000, std.math.maxInt(u32))), .micro = @intCast(micros % 1_000_000) };
            }
            const found = sb.WaitSelect(top, &r, &w, &x, if (patience != null) &time else null, null);
            if (found < 0) {
                _socket.fail(base, sb);
                return -1;
            }
            if (found > 0) {
                for (queries) |*query| {
                    if (query.fd < 0 or query.got & invalid != 0) continue;
                    const what = description(base, query.fd) orelse continue;
                    if (what.kind != .socket) continue;
                    if (query.want & readable != 0 and r.isSet(what.socket)) query.got |= readable;
                    if (query.want & writable != 0 and w.isSet(what.socket)) query.got |= writable;
                    if (query.want & exceptional != 0 and x.isSet(what.socket)) query.got |= exceptional;
                }
                ready = tally(queries);
            }
        } else if (ready == 0 and !last) {
            const micros = patience orelse std.math.maxInt(u64);
            if (consoles == 1) {
                // One console and nothing else: dos waits for it.
                _ = base.dos.WaitForChar(console, @intCast(@min(micros, 1_000_000)));
            } else if (consoles != 0) {
                base.dos.Delay(@intCast(@min(micros, turn) / 20_000 + 1));
            } else if (patience != null) {
                // Nothing that could become ready: the time passes.
                base.dos.Delay(@intCast(@min(micros, 10_000_000) / 20_000 + 1));
            } else {
                // Nothing to wait for, and for ever: until a break.
                _ = sys.Wait(exec.SIGBREAKF_CTRL_C);
                _errno.set(base, libc.EINTR);
                return -1;
            }
            continue;
        }
        if (ready != 0 or last) return ready;
    }
}
