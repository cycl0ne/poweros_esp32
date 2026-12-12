// SPDX-License-Identifier: MIT
//! Host tests of libc.library's sockets: `socket/`, through the jump
//! table, on the rig's exec and dos and on bsdsocket.library made from
//! its ROM tag beside them. The stack talks over its loopback
//! interface, which needs no device - with datagrams, which need no
//! task of the stack's either. A stream socket needs that task, and the
//! rig runs none: connections are the C test program's business
//! (`c/test/chttp`), on the machines.
//!
//! Nothing here waits: every receive finds what was sent before it, or
//! is told not to wait.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const libc = sdk.libc;
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;
const kexec = @import("host_rom").exec;
const bsdsocket_library = @import("bsdsocket_library");

const testing = std.testing;

// --- what the tests stand on ---------------------------------------------------

/// bsdsocket.library on exec's list, for libc.library to open.
const Stack = struct {
    lib: *exec.Library,

    fn make() !Stack {
        const made = kexec.InitResident(kexec.SysBase, &bsdsocket_library.bsdsocket_library_tag, null) orelse return error.NoStack;
        return .{ .lib = @ptrCast(@alignCast(made)) };
    }

    /// Marked to go with its last opener, which is libc.library's base:
    /// closing that expunges the stack, and the rig then finds nothing
    /// left.
    fn leave(stack: *Stack) void {
        _ = kexec.SysBase.iface().RemLibrary(stack.lib);
    }
};

/// errno, read and cleared.
fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

/// A call that is to fail with -1 and this errno.
fn expectFails(lb: *LibCBase, code: c_int, answer: anytype) !void {
    try testing.expectEqual(@as(@TypeOf(answer), -1), answer);
    try testing.expectEqual(code, takeErrno(lb));
}

fn loopback(lb: *LibCBase, port: u16) libc.sockaddr_in {
    return .{ .sin_port = lb.htons(port), .sin_addr = .{ .s_addr = lb.htonl(libc.INADDR_LOOPBACK) } };
}

fn any(address: anytype) *libc.sockaddr {
    return @ptrCast(address);
}

fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    _ = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
}

// --- the tests -----------------------------------------------------------------

test "libc: without bsdsocket.library the socket calls say so, and what needs no stack works" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    _ = takeErrno(lb);

    try expectFails(lb, libc.ENETDOWN, lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0));
    var address: libc.in_addr = .{};
    try expectFails(lb, libc.ENETDOWN, lb.inet_pton(libc.AF_INET, "10.0.2.2", &address));
    var text: [libc.INET_ADDRSTRLEN]u8 = undefined;
    try testing.expect(lb.inet_ntop(libc.AF_INET, &address, &text, text.len) == null);
    try testing.expectEqual(libc.ENETDOWN, takeErrno(lb));
    try testing.expectEqual(libc.INADDR_NONE, lb.inet_addr("10.0.2.2"));
    try testing.expectEqualStrings("", std.mem.span(lb.libc_inet_ntoa(address.s_addr)));
    _ = takeErrno(lb);

    var list: ?*libc.addrinfo = @ptrFromInt(8);
    try testing.expectEqual(@as(c_int, libc.EAI_SYSTEM), lb.getaddrinfo("127.0.0.1", "80", null, &list));
    try testing.expectEqual(libc.ENETDOWN, takeErrno(lb));
    try testing.expect(list == null);
    lb.freeaddrinfo(null);
    try testing.expect(lb.gethostbyname("localhost") == null);
    try testing.expectEqual(libc.NO_RECOVERY, lb.libc_h_errno().*);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));

    // A name there always is.
    var name: [32]u8 = undefined;
    try testing.expectEqual(@as(c_int, 0), lb.gethostname(&name, name.len));
    try testing.expectEqualStrings("localhost", std.mem.span(@as([*:0]u8, @ptrCast(&name))));
    try expectFails(lb, libc.ENAMETOOLONG, lb.gethostname(&name, 9));

    // The byte order is the library's own business.
    try testing.expectEqual(@as(u16, 0x5000), lb.htons(80));
    try testing.expectEqual(@as(u32, 0x0100007F), lb.htonl(0x7F000001));
    try testing.expectEqual(@as(u32, 0x7F000001), lb.htonl(lb.htonl(0x7F000001)));

    // Words for every code, and for none.
    inline for (.{ libc.EAI_AGAIN, libc.EAI_BADFLAGS, libc.EAI_FAIL, libc.EAI_FAMILY, libc.EAI_MEMORY, libc.EAI_NONAME, libc.EAI_SERVICE, libc.EAI_SOCKTYPE, libc.EAI_SYSTEM, libc.EAI_OVERFLOW }) |code| {
        const words = std.mem.span(lb.gai_strerror(code));
        try testing.expect(words.len > 0 and !std.mem.eql(u8, words, "Unknown error"));
    }
    try testing.expectEqualStrings("Unknown error", std.mem.span(lb.gai_strerror(-7)));
    try testing.expectEqualStrings("No error", std.mem.span(lb.gai_strerror(0)));

    // A file is no socket.
    try putFile(&rig, "WORK:file", "0123456789");
    const fd = lb.libc_open("WORK:file", libc.O_RDWR, 0);
    try testing.expect(fd >= 0);
    var peer = loopback(lb, 80);
    try expectFails(lb, libc.ENOTSOCK, lb.connect(fd, any(&peer), @sizeOf(libc.sockaddr_in)));
    try expectFails(lb, libc.ENOTSOCK, lb.send(fd, "x", 1, 0));
    try expectFails(lb, libc.EBADF, lb.listen(77, 1));

    // select and poll need no stack for files: always ready, both ways.
    var readers: libc.fd_set = .{};
    var writers: libc.fd_set = .{};
    var exceptions: libc.fd_set = .{};
    readers.set(fd);
    writers.set(fd);
    exceptions.set(fd);
    var now: libc.timeval = .{};
    try testing.expectEqual(@as(c_int, 2), lb.select(fd + 1, &readers, &writers, &exceptions, &now));
    try testing.expect(readers.isSet(fd) and writers.isSet(fd) and !exceptions.isSet(fd));
    // Nothing in the sets, and no time: nothing.
    readers = .{};
    try testing.expectEqual(@as(c_int, 0), lb.select(fd + 1, &readers, null, null, &now));
    try testing.expectEqual(@as(c_int, 0), lb.select(0, null, null, null, &now));
    // A number that names nothing, a count and a time that are none.
    readers.set(fd + 5);
    try expectFails(lb, libc.EBADF, lb.select(fd + 6, &readers, null, null, &now));
    try testing.expect(readers.isSet(fd + 5));
    try expectFails(lb, libc.EINVAL, lb.select(-1, null, null, null, &now));
    try expectFails(lb, libc.EINVAL, lb.select(libc.FD_SETSIZE + 1, null, null, null, &now));
    now.tv_usec = 1_000_000;
    try expectFails(lb, libc.EINVAL, lb.select(0, null, null, null, &now));

    var fds = [_]libc.pollfd{
        .{ .fd = fd, .events = libc.POLLIN | libc.POLLOUT | libc.POLLPRI },
        .{ .fd = -1, .events = libc.POLLIN, .revents = 0x7F },
        .{ .fd = fd + 5, .events = libc.POLLIN },
        .{ .fd = fd, .events = 0 },
    };
    try testing.expectEqual(@as(c_int, 2), lb.poll(&fds, fds.len, 0));
    try testing.expectEqual(libc.POLLIN | libc.POLLOUT, fds[0].revents);
    try testing.expectEqual(@as(c_short, 0), fds[1].revents);
    try testing.expectEqual(libc.POLLNVAL, fds[2].revents);
    try testing.expectEqual(@as(c_short, 0), fds[3].revents);
    try testing.expectEqual(@as(c_int, 0), lb.poll(null, 0, 0));
    try expectFails(lb, libc.EINVAL, lb.poll(null, 1, 0));
    try expectFails(lb, libc.EINVAL, lb.poll(&fds, libc.OPEN_MAX + 1, 0));

    // ioctl on a file: what is left to read, and O_NONBLOCK.
    var count: c_int = -1;
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(fd, libc.FIONREAD, &count));
    try testing.expectEqual(@as(c_int, 10), count);
    try testing.expectEqual(@as(libc.off_t, 4), lb.lseek(fd, 4, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(fd, libc.FIONREAD, &count));
    try testing.expectEqual(@as(c_int, 6), count);
    try testing.expectEqual(@as(libc.off_t, 4), lb.lseek(fd, 0, libc.SEEK_CUR));
    count = 1;
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(fd, libc.FIONBIO, &count));
    try testing.expect(lb.libc_fcntl(fd, libc.F_GETFL, 0) & libc.O_NONBLOCK != 0);
    count = 0;
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(fd, libc.FIONBIO, &count));
    try testing.expect(lb.libc_fcntl(fd, libc.F_GETFL, 0) & libc.O_NONBLOCK == 0);
    try expectFails(lb, libc.ENOTTY, lb.libc_ioctl(fd, 0x5413, &count));
    try expectFails(lb, libc.EINVAL, lb.libc_ioctl(fd, libc.FIONREAD, null));
    try expectFails(lb, libc.EBADF, lb.libc_ioctl(77, libc.FIONREAD, &count));

    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try rig.deinit();
}

test "libc: datagrams over the loopback interface, by the socket calls and by read and write" {
    var rig: Rig = undefined;
    try rig.init();
    var stack = try Stack.make();
    const lb = rig.lb;
    _ = takeErrno(lb);
    var buffer: [64]u8 = undefined;

    // Two sockets, each the lowest free number of the table.
    const server = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    const client = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, sdk.bsdsocket.IPPROTO_UDP);
    try testing.expect(server >= 0 and client == server + 1);
    var here = loopback(lb, 7001);
    try testing.expectEqual(@as(c_int, 0), lb.bind(server, any(&here), @sizeOf(libc.sockaddr_in)));
    var bound: libc.sockaddr_in = .{};
    var bound_length: libc.socklen_t = @sizeOf(libc.sockaddr_in);
    try testing.expectEqual(@as(c_int, 0), lb.getsockname(server, any(&bound), &bound_length));
    try testing.expectEqual(lb.htons(7001), bound.sin_port);
    try testing.expectEqual(@as(u8, @intCast(libc.AF_INET)), bound.sin_family);

    // A datagram to an address, and where it came from.
    try testing.expectEqual(@as(libc.ssize_t, 5), lb.sendto(client, "hello", 5, 0, any(&here), @sizeOf(libc.sockaddr_in)));
    var count: c_int = 0;
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(server, libc.FIONREAD, &count));
    try testing.expectEqual(@as(c_int, 5), count);
    try testing.expectEqual(@as(libc.ssize_t, 5), lb.recv(server, &buffer, buffer.len, libc.MSG_PEEK));
    var from: libc.sockaddr_in = .{};
    var from_length: libc.socklen_t = @sizeOf(libc.sockaddr_in);
    try testing.expectEqual(@as(libc.ssize_t, 5), lb.recvfrom(server, &buffer, buffer.len, 0, any(&from), &from_length));
    try testing.expectEqualStrings("hello", buffer[0..5]);
    try testing.expectEqual(lb.htonl(libc.INADDR_LOOPBACK), from.sin_addr.s_addr);
    var own: libc.sockaddr_in = .{};
    var own_length: libc.socklen_t = @sizeOf(libc.sockaddr_in);
    try testing.expectEqual(@as(c_int, 0), lb.getsockname(client, any(&own), &own_length));
    try testing.expectEqual(own.sin_port, from.sin_port);

    // Nothing there, and told not to wait: EAGAIN, by the flag and by
    // the descriptor's own.
    try expectFails(lb, libc.EAGAIN, lb.recv(server, &buffer, buffer.len, libc.MSG_DONTWAIT));
    const flags = lb.libc_fcntl(server, libc.F_GETFL, 0);
    try testing.expectEqual(libc.O_RDWR, flags);
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(server, libc.F_SETFL, @intCast(flags | libc.O_NONBLOCK)));
    try expectFails(lb, libc.EAGAIN, lb.read(server, &buffer, buffer.len));
    try expectFails(lb, libc.EAGAIN, lb.recv(server, &buffer, buffer.len, 0));

    // Connected, a datagram socket is written and read as a file is.
    try expectFails(lb, libc.ENOTCONN, lb.getpeername(client, any(&from), &from_length));
    try expectFails(lb, libc.EDESTADDRREQ, lb.send(client, "x", 1, 0));
    try testing.expectEqual(@as(c_int, 0), lb.connect(client, any(&here), @sizeOf(libc.sockaddr_in)));
    try testing.expectEqual(@as(c_int, 0), lb.getpeername(client, any(&from), &from_length));
    try testing.expectEqual(lb.htons(7001), from.sin_port);
    try testing.expectEqual(@as(libc.ssize_t, 3), lb.write(client, "one", 3));
    try testing.expectEqual(@as(libc.ssize_t, 3), lb.send(client, "two", 3, 0));
    try testing.expectEqual(@as(libc.ssize_t, 3), lb.read(server, &buffer, buffer.len));
    try testing.expectEqualStrings("one", buffer[0..3]);
    try testing.expectEqual(@as(libc.ssize_t, 3), lb.recv(server, &buffer, buffer.len, 0));
    try testing.expectEqualStrings("two", buffer[0..3]);
    try testing.expectEqual(@as(libc.ssize_t, 0), lb.read(server, &buffer, 0));
    try expectFails(lb, libc.EISCONN, lb.sendto(client, "x", 1, 0, any(&here), @sizeOf(libc.sockaddr_in)));

    // The answer goes back, to a socket that waits no longer than told.
    var back = loopback(lb, 0);
    back.sin_port = own.sin_port;
    try testing.expectEqual(@as(libc.ssize_t, 2), lb.sendto(server, "ok", 2, 0, any(&back), @sizeOf(libc.sockaddr_in)));
    try testing.expectEqual(@as(libc.ssize_t, 2), lb.read(client, &buffer, buffer.len));
    try testing.expectEqualStrings("ok", buffer[0..2]);

    // What a descriptor is asked of a socket.
    var info: libc.stat = .{};
    try testing.expectEqual(@as(c_int, 0), lb.fstat(server, &info));
    try testing.expectEqual(@as(libc.mode_t, libc.S_IFSOCK), info.st_mode & libc.S_IFMT);
    try expectFails(lb, libc.ESPIPE, lb.lseek(server, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 0), lb.isatty(server));
    try testing.expectEqual(libc.ENOTTY, takeErrno(lb));
    try testing.expect(lb.fdopen(server, "r+") == null);
    try testing.expectEqual(libc.EOPNOTSUPP, takeErrno(lb));

    // A second number for the same socket: either reads what the other
    // was sent, and the socket lives until both are closed.
    const twin = lb.dup(server);
    try testing.expect(twin > client);
    try testing.expect(lb.libc_fcntl(twin, libc.F_GETFL, 0) & libc.O_NONBLOCK != 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(server));
    try testing.expectEqual(@as(libc.ssize_t, 4), lb.write(client, "twin", 4));
    try testing.expectEqual(@as(libc.ssize_t, 4), lb.read(twin, &buffer, buffer.len));
    try testing.expectEqualStrings("twin", buffer[0..4]);
    try expectFails(lb, libc.EBADF, lb.recv(server, &buffer, buffer.len, 0));

    // The stack's refusals, as errno.h names them.
    try expectFails(lb, libc.EAFNOSUPPORT, lb.socket(99, libc.SOCK_DGRAM, 0));
    try expectFails(lb, libc.EADDRINUSE, bindAgain(lb, 7001));
    try expectFails(lb, libc.EOPNOTSUPP, lb.shutdown(client, libc.SHUT_WR));
    try expectFails(lb, libc.EOPNOTSUPP, lb.listen(client, 1));

    // SOCK_NONBLOCK and SOCK_CLOEXEC from the start.
    const quick = lb.socket(libc.AF_INET, libc.SOCK_DGRAM | libc.SOCK_NONBLOCK | libc.SOCK_CLOEXEC, 0);
    try testing.expectEqual(server, quick);
    try testing.expect(lb.libc_fcntl(quick, libc.F_GETFL, 0) & libc.O_NONBLOCK != 0);
    try testing.expectEqual(libc.FD_CLOEXEC, lb.libc_fcntl(quick, libc.F_GETFD, 0));
    try expectFails(lb, libc.EAGAIN, lb.read(quick, &buffer, buffer.len));
    count = 0;
    try testing.expectEqual(@as(c_int, 0), lb.libc_ioctl(quick, libc.FIONBIO, &count));
    try testing.expect(lb.libc_fcntl(quick, libc.F_GETFL, 0) & libc.O_NONBLOCK == 0);

    // What is still open - quick, client and twin - closes with the
    // library, and the stack with it.
    stack.leave();
    try rig.deinit();
}

/// A second socket bound to a port that is taken; what `bind` said.
fn bindAgain(lb: *LibCBase, port: u16) c_int {
    const other = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    var here = loopback(lb, port);
    const result = lb.bind(other, any(&here), @sizeOf(libc.sockaddr_in));
    const kept = lb.libc_errno().*;
    _ = lb.close(other);
    lb.libc_errno().* = kept;
    return result;
}

test "libc: select and poll tell which sockets are ready, among files" {
    var rig: Rig = undefined;
    try rig.init();
    var stack = try Stack.make();
    const lb = rig.lb;
    _ = takeErrno(lb);
    var buffer: [16]u8 = undefined;

    try putFile(&rig, "WORK:file", "abc");
    const file = lb.libc_open("WORK:file", libc.O_RDONLY, 0);
    const quiet = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    const busy = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    try testing.expect(file >= 0 and quiet > file and busy > quiet);
    var here = loopback(lb, 7002);
    try testing.expectEqual(@as(c_int, 0), lb.bind(busy, any(&here), @sizeOf(libc.sockaddr_in)));
    try testing.expectEqual(@as(libc.ssize_t, 1), lb.sendto(quiet, "x", 1, 0, any(&here), @sizeOf(libc.sockaddr_in)));

    // The file, always; the socket that has a datagram; the socket
    // that can send.
    var readers: libc.fd_set = .{};
    var writers: libc.fd_set = .{};
    readers.set(file);
    readers.set(quiet);
    readers.set(busy);
    writers.set(quiet);
    var now: libc.timeval = .{};
    try testing.expectEqual(@as(c_int, 3), lb.select(busy + 1, &readers, &writers, null, &now));
    try testing.expect(readers.isSet(file) and readers.isSet(busy) and !readers.isSet(quiet));
    try testing.expect(writers.isSet(quiet));
    try testing.expectEqual(@as(libc.suseconds_t, 0), now.tv_usec);

    var fds = [_]libc.pollfd{
        .{ .fd = quiet, .events = libc.POLLIN | libc.POLLOUT },
        .{ .fd = busy, .events = libc.POLLIN | libc.POLLRDNORM | libc.POLLPRI },
        .{ .fd = file, .events = libc.POLLIN },
        .{ .fd = busy + 9, .events = libc.POLLIN },
    };
    try testing.expectEqual(@as(c_int, 4), lb.poll(&fds, fds.len, 0));
    try testing.expectEqual(libc.POLLOUT, fds[0].revents);
    try testing.expectEqual(libc.POLLIN | libc.POLLRDNORM, fds[1].revents);
    try testing.expectEqual(libc.POLLIN, fds[2].revents);
    try testing.expectEqual(libc.POLLNVAL, fds[3].revents);

    // Read, the socket is quiet again: only looked at, nothing is ready.
    try testing.expectEqual(@as(libc.ssize_t, 1), lb.read(busy, &buffer, buffer.len));
    readers = .{};
    readers.set(quiet);
    readers.set(busy);
    try testing.expectEqual(@as(c_int, 0), lb.select(busy + 1, &readers, null, null, &now));
    try testing.expect(!readers.isSet(busy) and !readers.isSet(quiet));
    fds[0].events = libc.POLLIN;
    fds[2].fd = -1;
    fds[3].fd = -1;
    try testing.expectEqual(@as(c_int, 0), lb.poll(&fds, fds.len, 0));
    try testing.expectEqual(@as(c_short, 0), fds[0].revents | fds[1].revents | fds[2].revents);

    // More descriptors than a call keeps on its stack.
    var many: [40]libc.pollfd = @splat(.{ .fd = file, .events = libc.POLLIN });
    many[39] = .{ .fd = quiet, .events = libc.POLLOUT };
    try testing.expectEqual(@as(c_int, 40), lb.poll(&many, many.len, 0));
    try testing.expectEqual(libc.POLLOUT, many[39].revents);

    stack.leave();
    try rig.deinit();
}

test "libc: a socket's options, and addresses and names as text" {
    var rig: Rig = undefined;
    try rig.init();
    var stack = try Stack.make();
    const lb = rig.lb;
    _ = takeErrno(lb);

    const socket = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    try testing.expect(socket >= 0);
    var kind: c_int = 0;
    var size: libc.socklen_t = @sizeOf(c_int);
    try testing.expectEqual(@as(c_int, 0), lb.getsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_TYPE, &kind, &size));
    try testing.expectEqual(libc.SOCK_DGRAM, kind);
    var on: c_int = 1;
    try testing.expectEqual(@as(c_int, 0), lb.setsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_REUSEADDR, &on, @sizeOf(c_int)));
    on = 0;
    try testing.expectEqual(@as(c_int, 0), lb.getsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_REUSEADDR, &on, &size));
    try testing.expect(on != 0);

    // A time is C's struct timeval going in and coming out.
    var time: libc.timeval = .{ .tv_sec = 2, .tv_usec = 250_000 };
    try testing.expectEqual(@as(c_int, 0), lb.setsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_RCVTIMEO, &time, @sizeOf(libc.timeval)));
    time = .{};
    size = @sizeOf(libc.timeval);
    try testing.expectEqual(@as(c_int, 0), lb.getsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_RCVTIMEO, &time, &size));
    try testing.expectEqual(@as(libc.time_t, 2), time.tv_sec);
    try testing.expectEqual(@as(libc.suseconds_t, 250_000), time.tv_usec);
    try testing.expectEqual(@as(libc.socklen_t, @sizeOf(libc.timeval)), size);
    try expectFails(lb, libc.EINVAL, lb.setsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_RCVTIMEO, &time, 8));
    time.tv_usec = -1;
    try expectFails(lb, libc.EINVAL, lb.setsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_RCVTIMEO, &time, @sizeOf(libc.timeval)));
    try expectFails(lb, libc.ENOPROTOOPT, lb.setsockopt(socket, libc.SOL_SOCKET, 0x7777, &on, @sizeOf(c_int)));
    try expectFails(lb, libc.EINVAL, lb.setsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_REUSEADDR, null, 0));
    try expectFails(lb, libc.EINVAL, lb.getsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_TYPE, null, &size));
    // No error waits on it.
    on = 5;
    size = @sizeOf(c_int);
    try testing.expectEqual(@as(c_int, 0), lb.getsockopt(socket, libc.SOL_SOCKET, sdk.bsdsocket.SO_ERROR, &on, &size));
    try testing.expectEqual(@as(c_int, 0), on);

    // Addresses as text, both families, both ways.
    var four: libc.in_addr = .{};
    try testing.expectEqual(@as(c_int, 1), lb.inet_pton(libc.AF_INET, "10.0.2.2", &four));
    try testing.expectEqual(lb.htonl(0x0A000202), four.s_addr);
    try testing.expectEqual(@as(c_int, 0), lb.inet_pton(libc.AF_INET, "10.0.2", &four));
    try expectFails(lb, libc.EAFNOSUPPORT, lb.inet_pton(99, "10.0.2.2", &four));
    var text: [libc.INET6_ADDRSTRLEN]u8 = undefined;
    try testing.expectEqualStrings("10.0.2.2", std.mem.span(lb.inet_ntop(libc.AF_INET, &four, &text, text.len).?));
    try testing.expect(lb.inet_ntop(libc.AF_INET, &four, &text, 4) == null);
    try testing.expectEqual(libc.ENOSPC, takeErrno(lb));
    var six: libc.in6_addr = .{};
    try testing.expectEqual(@as(c_int, 1), lb.inet_pton(libc.AF_INET6, "fe80::1", &six));
    try testing.expectEqual(@as(u8, 0xFE), six.s6_addr[0]);
    try testing.expectEqual(@as(u8, 1), six.s6_addr[15]);
    try testing.expectEqualStrings("fe80::1", std.mem.span(lb.inet_ntop(libc.AF_INET6, &six, &text, text.len).?));
    try testing.expectEqual(four.s_addr, lb.inet_addr("10.0.2.2"));
    try testing.expectEqual(libc.INADDR_NONE, lb.inet_addr("ten"));
    try testing.expectEqualStrings("10.0.2.2", std.mem.span(lb.libc_inet_ntoa(four.s_addr)));

    // An address as text and a port, into a list for connect; nobody
    // is asked.
    var hints: libc.addrinfo = .{ .ai_family = libc.AF_INET, .ai_socktype = libc.SOCK_STREAM };
    var list: ?*libc.addrinfo = null;
    try testing.expectEqual(@as(c_int, 0), lb.getaddrinfo("10.0.2.2", "8080", &hints, &list));
    const first = list.?;
    try testing.expectEqual(@as(i32, libc.AF_INET), first.ai_family);
    try testing.expectEqual(@as(i32, libc.SOCK_STREAM), first.ai_socktype);
    try testing.expectEqual(@as(u32, @sizeOf(libc.sockaddr_in)), first.ai_addrlen);
    const found: *const libc.sockaddr_in = @ptrCast(@alignCast(first.ai_addr.?));
    try testing.expectEqual(lb.htons(8080), found.sin_port);
    try testing.expectEqual(four.s_addr, found.sin_addr.s_addr);

    // And back, as numbers.
    var host: [64]u8 = undefined;
    var service: [16]u8 = undefined;
    try testing.expectEqual(@as(c_int, 0), lb.getnameinfo(first.ai_addr.?, first.ai_addrlen, &host, host.len, &service, service.len, sdk.bsdsocket.NI_NUMERICHOST | sdk.bsdsocket.NI_NUMERICSERV));
    try testing.expectEqualStrings("10.0.2.2", std.mem.span(@as([*:0]u8, @ptrCast(&host))));
    try testing.expectEqualStrings("8080", std.mem.span(@as([*:0]u8, @ptrCast(&service))));
    try testing.expectEqual(@as(c_int, libc.EAI_OVERFLOW), lb.getnameinfo(first.ai_addr.?, first.ai_addrlen, &host, 4, null, 0, sdk.bsdsocket.NI_NUMERICHOST));
    lb.freeaddrinfo(list);

    hints.ai_flags = sdk.bsdsocket.AI_NUMERICHOST;
    try testing.expectEqual(@as(c_int, libc.EAI_NONAME), lb.getaddrinfo("no.such.host", "80", &hints, &list));
    try testing.expect(list == null);
    hints.ai_family = 99;
    try testing.expectEqual(@as(c_int, libc.EAI_FAMILY), lb.getaddrinfo("10.0.2.2", "80", &hints, &list));

    // The old call, for dotted text, which is its own answer.
    const entry = lb.gethostbyname("10.0.2.2").?;
    try testing.expectEqual(@as(i32, 4), entry.h_length);
    try testing.expectEqualSlices(u8, &.{ 10, 0, 2, 2 }, entry.h_addr_list.?[0].?[0..4]);

    stack.leave();
    try rig.deinit();
}
