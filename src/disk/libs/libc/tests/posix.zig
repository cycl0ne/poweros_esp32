// SPDX-License-Identifier: MIT
//! Host tests of libc.library's `posix/` calls, through the jump table:
//! descriptors on files of the rig's RAM disk - opened by O_* flags,
//! read, written, moved past their file's end, doubled, locked -, the
//! three standard descriptors beside the three standard streams,
//! `fileno` and `fdopen` between the two, what dos says of a file as
//! `stat` has it, directories listed, the current directory, and
//! POSIX's paths switched on.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;

const testing = std.testing;

// --- what the tests stand on ---------------------------------------------------

fn hostSys() *sdk.interface.exec.ExecBase {
    return @import("host_rom").exec.SysBase.iface();
}

/// A file made through dos, beside the library.
fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    const written = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqual(@as(isize, @intCast(bytes.len)), written);
}

/// What a file holds, read through dos, beside the library.
fn expectFile(rig: *Rig, name: [*:0]const u8, want: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    var buffer: [1024]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expect(count >= 0);
    try testing.expectEqualStrings(want, buffer[0..@intCast(count)]);
}

/// Whether dos finds something under a name.
fn isThere(rig: *Rig, name: [*:0]const u8) bool {
    const lock = rig.dl.Lock(name, dos.SHARED_LOCK) orelse return false;
    rig.dl.UnLock(lock);
    return true;
}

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

/// The three handles a process is started with, on files of the RAM
/// disk, and an opener that has them: its descriptors 0, 1 and 2.
const Standard = struct {
    in: *dos.FileHandle,
    out: *dos.FileHandle,
    err: *dos.FileHandle,
    lb: *LibCBase,

    fn open(rig: *Rig, typed: []const u8) !Standard {
        try putFile(rig, "WORK:in", typed);
        const in = rig.dl.Open("WORK:in", dos.MODE_OLDFILE) orelse return error.NoFile;
        const out = rig.dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
        const err = rig.dl.Open("WORK:err", dos.MODE_READWRITE) orelse return error.NoFile;
        rig.proc.cis = in;
        rig.proc.cos = out;
        rig.proc.ces = err;
        return .{ .in = in, .out = out, .err = err, .lb = try rig.open() };
    }

    /// The opener's base closed, and the process's handles after it.
    fn close(standard: *const Standard, rig: *Rig) !void {
        hostSys().CloseLibrary(standard.lb.lib());
        rig.proc.cis = null;
        rig.proc.cos = null;
        rig.proc.ces = null;
        try testing.expect(rig.dl.Close(standard.in));
        try testing.expect(rig.dl.Close(standard.out));
        try testing.expect(rig.dl.Close(standard.err));
    }
};

const rw = libc.O_RDWR;
const creat_rw = libc.O_RDWR | libc.O_CREAT;

// --- descriptors ---------------------------------------------------------------

test "libc: open makes, finds, empties and refuses a file by its flags, and a descriptor reads and writes it" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [64]u8 = undefined;
    _ = takeErrno(lb);

    // The lowest free number: 0, 1 and 2 are the process's.
    try expectFails(lb, libc.ENOENT, lb.libc_open("WORK:new", libc.O_RDONLY, 0));
    const fd = lb.libc_open("WORK:new", libc.O_WRONLY | libc.O_CREAT, 0o644);
    try testing.expectEqual(@as(c_int, 3), fd);
    try testing.expectEqual(@as(isize, 5), lb.write(fd, "hello", 5));
    try testing.expectEqual(@as(isize, 0), lb.write(fd, "x", 0));
    // Nothing is held back: the bytes are in the file.
    try expectFile(&rig, "WORK:new", "hello");
    // Opened to be written alone.
    try expectFails(lb, libc.EBADF, lb.read(fd, &buffer, 4));
    // The file is shared: a second descriptor reads what the first wrote.
    const reader = lb.libc_open("WORK:new", libc.O_RDONLY, 0);
    try testing.expectEqual(@as(c_int, 4), reader);
    try testing.expectEqual(@as(isize, 5), lb.read(reader, &buffer, buffer.len));
    try testing.expectEqualStrings("hello", buffer[0..5]);
    try testing.expectEqual(@as(isize, 0), lb.read(reader, &buffer, buffer.len));
    try expectFails(lb, libc.EBADF, lb.write(reader, "x", 1));
    try testing.expectEqual(@as(isize, 6), lb.write(fd, ", more", 6));
    try testing.expectEqual(@as(isize, 6), lb.read(reader, &buffer, buffer.len));
    try testing.expectEqualStrings(", more", buffer[0..6]);
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try testing.expectEqual(@as(c_int, 0), lb.close(reader));
    try expectFails(lb, libc.EBADF, lb.close(fd));
    try expectFails(lb, libc.EBADF, lb.read(fd, &buffer, 1));
    try expectFails(lb, libc.EBADF, lb.write(-1, "x", 1));
    try expectFails(lb, libc.EBADF, lb.close(4000));

    // O_CREAT on a file that is there opens it as it is; O_EXCL
    // refuses; O_TRUNC empties.
    const again = lb.libc_open("WORK:new", creat_rw, 0o644);
    try testing.expectEqual(@as(c_int, 3), again);
    try testing.expectEqual(@as(isize, 11), lb.read(again, &buffer, buffer.len));
    try testing.expectEqual(@as(c_int, 0), lb.close(again));
    try expectFails(lb, libc.EEXIST, lb.libc_open("WORK:new", creat_rw | libc.O_EXCL, 0o644));
    const only = lb.libc_open("WORK:only", creat_rw | libc.O_EXCL, 0o644);
    try testing.expectEqual(@as(c_int, 3), only);
    try testing.expectEqual(@as(c_int, 0), lb.close(only));
    const cut = lb.libc_open("WORK:new", libc.O_WRONLY | libc.O_TRUNC, 0);
    try testing.expectEqual(@as(c_int, 3), cut);
    try expectFile(&rig, "WORK:new", "");
    try testing.expectEqual(@as(isize, 3), lb.write(cut, "new", 3));
    try testing.expectEqual(@as(c_int, 0), lb.close(cut));
    try expectFile(&rig, "WORK:new", "new");
    // O_TRUNC with O_RDONLY leaves the file.
    const kept = lb.libc_open("WORK:new", libc.O_RDONLY | libc.O_TRUNC, 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(kept));
    try expectFile(&rig, "WORK:new", "new");
    // Flags that name no way of opening.
    try expectFails(lb, libc.EINVAL, lb.libc_open("WORK:new", libc.O_ACCMODE, 0));

    // creat: made or emptied, for writing.
    const made = lb.creat("WORK:new", 0o644);
    try testing.expectEqual(@as(c_int, 3), made);
    try testing.expectEqual(@as(isize, 2), lb.write(made, "cr", 2));
    try expectFails(lb, libc.EBADF, lb.read(made, &buffer, 1));
    try testing.expectEqual(@as(c_int, 0), lb.close(made));
    try expectFile(&rig, "WORK:new", "cr");

    // O_APPEND writes at the end, wherever the descriptor was moved to.
    const add = lb.libc_open("WORK:new", libc.O_RDWR | libc.O_APPEND, 0);
    try testing.expectEqual(@as(i64, 0), lb.lseek(add, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 3), lb.write(add, "eat", 3));
    try testing.expectEqual(@as(i64, 5), lb.lseek(add, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(c_int, 0), lb.close(add));
    try expectFile(&rig, "WORK:new", "creat");

    // A mode without the user's w makes a file that is not written.
    const locked = lb.libc_open("WORK:readonly", libc.O_WRONLY | libc.O_CREAT, 0o444);
    try testing.expect(locked >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(locked));
    var fib: dos.FileInfoBlock = .{};
    const lock = rig.dl.Lock("WORK:readonly", dos.SHARED_LOCK).?;
    try testing.expect(rig.dl.Examine(lock, &fib));
    rig.dl.UnLock(lock);
    try testing.expect(fib.protection & dos.FIBF_WRITE != 0);
    try testing.expect(fib.protection & dos.FIBF_READ == 0);

    try standard.close(&rig);
    try rig.deinit();
}

test "libc: lseek moves a descriptor, past the end as well, and pread and pwrite leave it where it stands" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var buffer: [64]u8 = undefined;
    try putFile(&rig, "WORK:seek", "0123456789");
    _ = takeErrno(lb);

    // An opener without handles has 0 free: the first open answers it.
    const fd = lb.libc_open("WORK:seek", rw, 0);
    try testing.expectEqual(@as(c_int, 0), fd);
    try testing.expectEqual(@as(i64, 0), lb.lseek(fd, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(i64, 4), lb.lseek(fd, 4, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 2), lb.read(fd, &buffer, 2));
    try testing.expectEqualStrings("45", buffer[0..2]);
    try testing.expectEqual(@as(i64, 6), lb.lseek(fd, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(i64, 5), lb.lseek(fd, -1, libc.SEEK_CUR));
    try testing.expectEqual(@as(i64, 10), lb.lseek(fd, 0, libc.SEEK_END));
    try testing.expectEqual(@as(i64, 7), lb.lseek(fd, -3, libc.SEEK_END));
    try testing.expectEqual(@as(isize, 3), lb.read(fd, &buffer, 10));
    try testing.expectEqualStrings("789", buffer[0..3]);
    // Before the start, and a whence that is none: the place stays.
    try expectFails(lb, libc.EINVAL, lb.lseek(fd, -1, libc.SEEK_SET));
    try expectFails(lb, libc.EINVAL, lb.lseek(fd, -11, libc.SEEK_END));
    try expectFails(lb, libc.EINVAL, lb.lseek(fd, 0, 7));
    try testing.expectEqual(@as(i64, 10), lb.lseek(fd, 0, libc.SEEK_CUR));
    try expectFails(lb, libc.EBADF, lb.lseek(9, 0, libc.SEEK_SET));

    // Past the end: nothing to read there, and a write fills the gap
    // with zeros.
    try testing.expectEqual(@as(i64, 14), lb.lseek(fd, 4, libc.SEEK_END));
    try testing.expectEqual(@as(i64, 14), lb.lseek(fd, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(isize, 0), lb.read(fd, &buffer, 4));
    try expectFile(&rig, "WORK:seek", "0123456789");
    try testing.expectEqual(@as(isize, 2), lb.write(fd, "AB", 2));
    try testing.expectEqual(@as(i64, 16), lb.lseek(fd, 0, libc.SEEK_CUR));
    try expectFile(&rig, "WORK:seek", "0123456789\x00\x00\x00\x00AB");
    // Moved past the end and back without a write: the file stays.
    try testing.expectEqual(@as(i64, 100), lb.lseek(fd, 100, libc.SEEK_SET));
    try testing.expectEqual(@as(i64, 1), lb.lseek(fd, 1, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 1), lb.read(fd, &buffer, 1));
    try testing.expectEqual(@as(u8, '1'), buffer[0]);
    try testing.expectEqual(@as(i64, 16), lb.lseek(fd, 0, libc.SEEK_END));

    // pread and pwrite: at a place, the descriptor where it was.
    try testing.expectEqual(@as(i64, 2), lb.lseek(fd, 2, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 3), lb.pread(fd, &buffer, 3, 7));
    try testing.expectEqualStrings("789", buffer[0..3]);
    try testing.expectEqual(@as(i64, 2), lb.lseek(fd, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(isize, 0), lb.pread(fd, &buffer, 3, 16));
    try testing.expectEqual(@as(isize, 0), lb.pread(fd, &buffer, 3, 400));
    try testing.expectEqual(@as(isize, 2), lb.pwrite(fd, "xy", 2, 0));
    try testing.expectEqual(@as(isize, 1), lb.pwrite(fd, "Z", 1, 18));
    try testing.expectEqual(@as(i64, 2), lb.lseek(fd, 0, libc.SEEK_CUR));
    try expectFile(&rig, "WORK:seek", "xy23456789\x00\x00\x00\x00AB\x00\x00Z");
    try expectFails(lb, libc.EINVAL, lb.pread(fd, &buffer, 1, -1));
    try expectFails(lb, libc.EINVAL, lb.pwrite(fd, "x", 1, -1));

    // ftruncate cuts and grows, the descriptor where it stood;
    // truncate does it by name.
    try testing.expectEqual(@as(c_int, 0), lb.ftruncate(fd, 4));
    try expectFile(&rig, "WORK:seek", "xy23");
    try testing.expectEqual(@as(i64, 2), lb.lseek(fd, 0, libc.SEEK_CUR));
    try testing.expectEqual(@as(c_int, 0), lb.ftruncate(fd, 6));
    try expectFile(&rig, "WORK:seek", "xy23\x00\x00");
    try expectFails(lb, libc.EINVAL, lb.ftruncate(fd, -1));
    try testing.expectEqual(@as(c_int, 0), lb.fsync(fd));
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try testing.expectEqual(@as(c_int, 0), lb.truncate("WORK:seek", 1));
    try expectFile(&rig, "WORK:seek", "x");
    try expectFails(lb, libc.ENOENT, lb.truncate("WORK:none", 1));
    try expectFails(lb, libc.EINVAL, lb.truncate("WORK:seek", -1));
    const reader = lb.libc_open("WORK:seek", libc.O_RDONLY, 0);
    try expectFails(lb, libc.EINVAL, lb.ftruncate(reader, 0));
    try expectFails(lb, libc.EBADF, lb.fsync(77));
    try testing.expectEqual(@as(c_int, 0), lb.close(reader));
    try rig.deinit();
}

test "libc: dup, dup2 and fcntl give one open file more numbers, and its flags are asked and set" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [16]u8 = undefined;
    try putFile(&rig, "WORK:shared", "abcdefgh");
    _ = takeErrno(lb);

    const fd = lb.libc_open("WORK:shared", rw, 0);
    try testing.expectEqual(@as(c_int, 3), fd);
    const twin = lb.dup(fd);
    try testing.expectEqual(@as(c_int, 4), twin);
    // One place in the file for both.
    try testing.expectEqual(@as(isize, 2), lb.read(fd, &buffer, 2));
    try testing.expectEqual(@as(isize, 2), lb.read(twin, &buffer, 2));
    try testing.expectEqualStrings("cd", buffer[0..2]);
    try testing.expectEqual(@as(i64, 4), lb.lseek(fd, 0, libc.SEEK_CUR));
    // The file stays open until the last number is closed.
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try testing.expectEqual(@as(isize, 2), lb.read(twin, &buffer, 2));
    try testing.expectEqualStrings("ef", buffer[0..2]);

    // dup2: a number of the caller's choosing, past the table's first
    // sixteen too; what was open there is closed.
    try testing.expectEqual(@as(c_int, 40), lb.dup2(twin, 40));
    try testing.expectEqual(@as(c_int, 40), lb.dup2(twin, 40));
    const other = lb.libc_open("WORK:other", creat_rw, 0o644);
    try testing.expectEqual(@as(c_int, 3), other);
    try testing.expectEqual(@as(isize, 1), lb.write(other, "o", 1));
    try testing.expectEqual(@as(c_int, 3), lb.dup2(40, other));
    try testing.expectEqual(@as(isize, 2), lb.read(3, &buffer, 2));
    try testing.expectEqualStrings("gh", buffer[0..2]);
    // Nothing holds WORK:other any more: dos opens it for itself alone.
    try putFile(&rig, "WORK:other", "again");
    try expectFails(lb, libc.EBADF, lb.dup(17));
    try expectFails(lb, libc.EBADF, lb.dup2(17, 5));
    try expectFails(lb, libc.EBADF, lb.dup2(3, -1));
    try expectFails(lb, libc.EBADF, lb.dup2(3, libc.OPEN_MAX));

    // F_DUPFD: the lowest free number from the one named.
    try testing.expectEqual(@as(c_int, 10), lb.libc_fcntl(3, libc.F_DUPFD, 10));
    try testing.expectEqual(@as(c_int, 11), lb.libc_fcntl(3, libc.F_DUPFD_CLOEXEC, 10));
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(10, libc.F_GETFD, 0));
    try testing.expectEqual(libc.FD_CLOEXEC, lb.libc_fcntl(11, libc.F_GETFD, 0));
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(10, libc.F_SETFD, @intCast(libc.FD_CLOEXEC)));
    try testing.expectEqual(libc.FD_CLOEXEC, lb.libc_fcntl(10, libc.F_GETFD, 0));
    // The flag is the number's own.
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(3, libc.F_GETFD, 0));
    try expectFails(lb, libc.EINVAL, lb.libc_fcntl(3, libc.F_DUPFD, @bitCast(@as(isize, -1))));
    try expectFails(lb, libc.EINVAL, lb.libc_fcntl(3, 99, 0));
    try expectFails(lb, libc.EBADF, lb.libc_fcntl(17, libc.F_GETFD, 0));
    // O_CLOEXEC at open sets it.
    const cloexec = lb.libc_open("WORK:shared", libc.O_RDONLY | libc.O_CLOEXEC, 0);
    try testing.expectEqual(libc.FD_CLOEXEC, lb.libc_fcntl(cloexec, libc.F_GETFD, 0));
    try testing.expectEqual(libc.O_RDONLY, lb.libc_fcntl(cloexec, libc.F_GETFL, 0));
    try testing.expectEqual(@as(c_int, 0), lb.close(cloexec));

    // F_GETFL and F_SETFL: the way of opening stays, O_APPEND and
    // O_NONBLOCK change - for every number of the open file.
    try testing.expectEqual(libc.O_RDWR, lb.libc_fcntl(3, libc.F_GETFL, 0));
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(3, libc.F_SETFL, @intCast(libc.O_APPEND | libc.O_NONBLOCK | libc.O_WRONLY)));
    try testing.expectEqual(libc.O_RDWR | libc.O_APPEND | libc.O_NONBLOCK, lb.libc_fcntl(40, libc.F_GETFL, 0));
    try testing.expectEqual(@as(i64, 0), lb.lseek(3, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 1), lb.write(40, "i", 1));
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(3, libc.F_SETFL, 0));
    try testing.expectEqual(libc.O_RDWR, lb.libc_fcntl(40, libc.F_GETFL, 0));
    try expectFile(&rig, "WORK:shared", "abcdefghi");

    // The standard three say how they are opened.
    try testing.expectEqual(libc.O_RDONLY, lb.libc_fcntl(0, libc.F_GETFL, 0));
    try testing.expectEqual(libc.O_WRONLY, lb.libc_fcntl(1, libc.F_GETFL, 0));
    try testing.expectEqual(libc.O_WRONLY, lb.libc_fcntl(2, libc.F_GETFL, 0));
    try testing.expectEqual(@as(c_int, 0), lb.isatty(1));
    try testing.expectEqual(libc.ENOTTY, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.isatty(55));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));

    try standard.close(&rig);
    // Closing the library closed 3, 4, 10, 11 and 40.
    try putFile(&rig, "WORK:shared", "free");
    try rig.deinit();
}

test "libc: 0, 1 and 2 are the process's handles, and each standard stream follows its number" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "first line\nsecond line\n");
    const lb = standard.lb;
    const stdin = lb.libc_stream(0).?;
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    var buffer: [64]u8 = undefined;
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.fileno(stdin));
    try testing.expectEqual(@as(c_int, 1), lb.fileno(stdout));
    try testing.expectEqual(@as(c_int, 2), lb.fileno(stderr));

    // A stream and its descriptor share the handle: what the stream
    // holds goes out before the descriptor writes, and the descriptor
    // reads on where the stream stopped.
    try testing.expect(lb.fputs("stream, ", stdout) >= 0);
    try expectFile(&rig, "WORK:out", "");
    try testing.expectEqual(@as(isize, 11), lb.write(1, "descriptor\n", 11));
    try expectFile(&rig, "WORK:out", "stream, descriptor\n");
    try testing.expectEqualStrings("first line\n", std.mem.span(lb.fgets(&buffer, buffer.len, stdin).?));
    try testing.expectEqual(@as(isize, 6), lb.read(0, &buffer, 6));
    try testing.expectEqualStrings("second", buffer[0..6]);
    try testing.expectEqual(@as(c_int, ' '), lb.fgetc(stdin));
    try testing.expectEqual(@as(isize, 6), lb.write(2, "error\n", 6));
    try expectFile(&rig, "WORK:err", "error\n");
    try expectFails(lb, libc.EBADF, lb.write(0, "x", 1));
    try expectFails(lb, libc.EBADF, lb.read(1, &buffer, 1));

    // printf sent to a file, and back: dup keeps 1, dup2 puts the file
    // there, dup2 of the kept number brings the output back.
    const kept = lb.dup(1);
    try testing.expectEqual(@as(c_int, 3), kept);
    const file = lb.libc_open("WORK:redirected", libc.O_WRONLY | libc.O_CREAT | libc.O_TRUNC, 0o644);
    try testing.expectEqual(@as(c_int, 4), file);
    try testing.expect(lb.fputs("before, ", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 1), lb.dup2(file, 1));
    try testing.expectEqual(@as(c_int, 0), lb.close(file));
    try testing.expectEqual(@as(c_int, 1), lb.fileno(stdout));
    try testing.expect(lb.fputs("into the file\n", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(stdout));
    try expectFile(&rig, "WORK:redirected", "into the file\n");
    try testing.expect(lb.fputs("held", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 1), lb.dup2(kept, 1));
    try testing.expectEqual(@as(c_int, 0), lb.close(kept));
    // The file was written out and closed when 1 was given back.
    try expectFile(&rig, "WORK:redirected", "into the file\nheld");
    try putFile(&rig, "WORK:redirected", "free");
    try testing.expect(lb.fputs("after\n", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fflush(stdout));
    try expectFile(&rig, "WORK:out", "stream, descriptor\nbefore, after\n");

    // close(1): the stream is written out and has no file; the handle
    // is the process's and stays open.
    try testing.expect(lb.fputs("last", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(1));
    try expectFile(&rig, "WORK:out", "stream, descriptor\nbefore, after\nlast");
    try testing.expectEqual(libc.EOF, lb.fputs("x", stdout));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    lb.clearerr(stdout);
    try expectFails(lb, libc.EBADF, lb.fileno(stdout));
    try expectFails(lb, libc.EBADF, lb.write(1, "x", 1));
    try testing.expectEqual(@as(isize, 1), rig.dl.Write(standard.out, "!", 1));
    // The next open lands on 1, and the stream writes that file.
    const landed = lb.libc_open("WORK:landed", libc.O_WRONLY | libc.O_CREAT, 0o644);
    try testing.expectEqual(@as(c_int, 1), landed);
    try testing.expect(lb.fputs("on one", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 1), lb.fileno(stdout));
    // fclose of a standard stream closes its number with it.
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stdout));
    try expectFile(&rig, "WORK:landed", "on one");
    try putFile(&rig, "WORK:landed", "free");
    try expectFails(lb, libc.EBADF, lb.close(1));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stderr));
    try expectFails(lb, libc.EBADF, lb.write(2, "x", 1));

    try standard.close(&rig);
    try expectFile(&rig, "WORK:out", "stream, descriptor\nbefore, after\nlast!");
    try rig.deinit();
}

test "libc: fileno gives a stream a descriptor on its handle, and fdopen a descriptor a stream" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [64]u8 = undefined;
    var info: libc.stat = .{};
    _ = takeErrno(lb);

    // A stream fopen made: a descriptor at the first asking, the same
    // one afterwards.
    const stream = lb.fopen("WORK:stream", "w+") orelse return error.NoStream;
    const fd = lb.fileno(stream);
    try testing.expectEqual(@as(c_int, 3), fd);
    try testing.expectEqual(@as(c_int, 3), lb.fileno(stream));
    try testing.expectEqual(libc.O_RDWR, lb.libc_fcntl(fd, libc.F_GETFL, 0));
    try testing.expect(lb.fputs("buffered", stream) >= 0);
    // The descriptor sees what the stream wrote, written out or not.
    try testing.expectEqual(@as(c_int, 0), lb.fstat(fd, &info));
    try testing.expectEqual(@as(i64, 8), info.st_size);
    try testing.expectEqual(@as(isize, 6), lb.write(fd, " bytes", 6));
    try testing.expectEqual(@as(c_long, 14), lb.ftell(stream));
    try testing.expectEqual(@as(c_int, 0), lb.ftruncate(fd, 10));
    try testing.expectEqual(@as(c_int, 0), lb.fsync(fd));
    // fclose closes the handle, and the descriptor with it.
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stream));
    try expectFile(&rig, "WORK:stream", "buffered b");
    try expectFails(lb, libc.EBADF, lb.write(fd, "x", 1));
    try expectFails(lb, libc.EBADF, lb.close(fd));

    // The borrowed descriptor closed by hand leaves the stream as it
    // is; the next fileno makes another.
    const reader = lb.fopen("WORK:stream", "r") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 3), lb.fileno(reader));
    try testing.expectEqual(libc.O_RDONLY, lb.libc_fcntl(3, libc.F_GETFL, 0));
    try testing.expectEqual(@as(c_int, 0), lb.close(3));
    try testing.expectEqual(@as(c_int, 'b'), lb.fgetc(reader));
    try testing.expectEqual(@as(c_int, 3), lb.fileno(reader));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(reader));
    try expectFails(lb, libc.EBADF, lb.read(3, &buffer, 1));

    // fdopen: a stream on a descriptor's file, from where it stands.
    const made = lb.libc_open("WORK:made", creat_rw, 0o644);
    try testing.expectEqual(@as(c_int, 3), made);
    try testing.expectEqual(@as(isize, 4), lb.write(made, "fd, ", 4));
    try testing.expect(lb.fdopen(made, "x") == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expect(lb.fdopen(99, "r") == null);
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    const on = lb.fdopen(made, "r+") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 3), lb.fileno(on));
    try testing.expect(lb.fputs("then a stream", on) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(on, 0, libc.SEEK_SET));
    try testing.expectEqualStrings("fd, then a stream", std.mem.span(lb.fgets(&buffer, buffer.len, on).?));
    // fclose writes it out and closes the descriptor, and the file with
    // its last number.
    try testing.expect(lb.fputs("!", on) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(on));
    try expectFails(lb, libc.EBADF, lb.close(made));
    try expectFile(&rig, "WORK:made", "fd, then a stream!");
    try putFile(&rig, "WORK:made", "free");

    // A mode that asks for more than the descriptor was opened for.
    const read_only = lb.libc_open("WORK:made", libc.O_RDONLY, 0);
    try testing.expect(lb.fdopen(read_only, "w") == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expect(lb.fdopen(read_only, "r+") == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    // A descriptor with a second number: fclose closes the one the
    // stream was made of, and the file stays open under the other.
    const second = lb.dup(read_only);
    const shared = lb.fdopen(read_only, "r") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 'f'), lb.fgetc(shared));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(shared));
    try expectFails(lb, libc.EBADF, lb.close(read_only));
    try testing.expectEqual(@as(i64, 0), lb.lseek(second, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 4), lb.read(second, &buffer, 8));
    try testing.expectEqualStrings("free", buffer[0..4]);
    try testing.expectEqual(@as(c_int, 0), lb.close(second));

    // The descriptor closed under its stream: the stream has no file.
    const under = lb.libc_open("WORK:made", rw, 0);
    const orphan = lb.fdopen(under, "a") orelse return error.NoStream;
    try testing.expect(lb.fputs(" and on", orphan) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(under));
    try expectFile(&rig, "WORK:made", "free and on");
    try testing.expectEqual(libc.EOF, lb.fputs("x", orphan));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(orphan));

    // Left open: a stream of fdopen's with bytes in it, and a
    // descriptor of fileno's. Closing the library writes and closes.
    const left_fd = lb.libc_open("WORK:left", creat_rw, 0o644);
    const left = lb.fdopen(left_fd, "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("left open", left) >= 0);
    const also = lb.fopen("WORK:also", "w") orelse return error.NoStream;
    try testing.expect(lb.fileno(also) > 0);
    try testing.expect(lb.fputs("also", also) >= 0);
    try standard.close(&rig);
    try expectFile(&rig, "WORK:left", "left open");
    try expectFile(&rig, "WORK:also", "also");
    try putFile(&rig, "WORK:left", "free");
    try putFile(&rig, "WORK:also", "free");
    try rig.deinit();
}

// --- names -----------------------------------------------------------------------

test "libc: stat and fstat say what dos says of a file, and chmod, access, umask and utime change and ask it" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var info: libc.stat = .{};
    var other: libc.stat = .{};
    try putFile(&rig, "WORK:file", "twelve bytes");
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(libc.S_IFREG | 0o755, info.st_mode);
    try testing.expectEqual(@as(i64, 12), info.st_size);
    try testing.expectEqual(@as(c_long, 1), info.st_blocks);
    try testing.expectEqual(@as(c_ulong, 1), info.st_nlink);
    try testing.expect(info.st_ino != 0 and info.st_dev != 0);
    try testing.expectEqual(info.st_mtim.tv_sec, info.st_atim.tv_sec);
    try testing.expectEqual(info.st_mtim.tv_sec, info.st_ctim.tv_sec);
    // The same file by another spelling: the same numbers. Another
    // file: the same volume, another number.
    try testing.expectEqual(@as(c_int, 0), lb.stat("work:FILE", &other));
    try testing.expectEqual(info.st_ino, other.st_ino);
    try testing.expectEqual(info.st_dev, other.st_dev);
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:in", &other));
    try testing.expect(info.st_ino != other.st_ino);
    try testing.expectEqual(info.st_dev, other.st_dev);
    // Nothing of the name: the structure is not touched.
    other.st_size = 77;
    try expectFails(lb, libc.ENOENT, lb.stat("WORK:none", &other));
    try testing.expectEqual(@as(i64, 77), other.st_size);

    // fstat of a descriptor on it: the same answer.
    const fd = lb.libc_open("WORK:file", rw, 0);
    try testing.expectEqual(@as(c_int, 0), lb.fstat(fd, &other));
    try testing.expectEqual(info.st_mode, other.st_mode);
    try testing.expectEqual(info.st_size, other.st_size);
    try testing.expectEqual(info.st_ino, other.st_ino);
    try testing.expectEqual(info.st_dev, other.st_dev);
    try testing.expectEqual(info.st_mtim.tv_sec, other.st_mtim.tv_sec);
    try expectFails(lb, libc.EBADF, lb.fstat(31, &other));

    // chmod: the user's bits are what is kept.
    try testing.expectEqual(@as(c_int, 0), lb.chmod("WORK:file", 0o444));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(libc.S_IFREG | 0o444, info.st_mode);
    try testing.expectEqual(@as(c_int, 0), lb.access("WORK:file", libc.F_OK));
    try testing.expectEqual(@as(c_int, 0), lb.access("WORK:file", libc.R_OK));
    try expectFails(lb, libc.EACCES, lb.access("WORK:file", libc.W_OK));
    // open looks at the bits itself, whatever the handler does.
    try expectFails(lb, libc.EACCES, lb.libc_open("WORK:file", libc.O_WRONLY, 0));
    try expectFails(lb, libc.EACCES, lb.libc_open("WORK:file", libc.O_RDWR | libc.O_CREAT, 0o644));
    const allowed = lb.libc_open("WORK:file", libc.O_RDONLY, 0);
    try testing.expect(allowed >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(allowed));
    try testing.expect(rig.dl.SetProtection("WORK:file", dos.FIBF_READ));
    try expectFails(lb, libc.EACCES, lb.libc_open("WORK:file", libc.O_RDONLY, 0));
    try testing.expectEqual(@as(c_int, 0), lb.chmod("WORK:file", 0o444));
    try expectFails(lb, libc.EACCES, lb.access("WORK:file", libc.R_OK | libc.X_OK));
    try expectFails(lb, libc.ENOENT, lb.access("WORK:none", libc.F_OK));
    try expectFails(lb, libc.EINVAL, lb.access("WORK:file", 8));
    try testing.expectEqual(@as(c_int, 0), lb.fchmod(fd, 0o700));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(libc.S_IFREG | 0o755, info.st_mode);
    try testing.expectEqual(@as(c_int, 0), lb.access("WORK:file", libc.R_OK | libc.W_OK | libc.X_OK));
    try testing.expectEqual(@as(c_int, 0), lb.chmod("WORK:file", 0o600));
    try testing.expectEqual(@as(c_int, 0), lb.fstat(fd, &info));
    try testing.expectEqual(libc.S_IFREG | 0o644, info.st_mode);
    try expectFails(lb, libc.ENOENT, lb.chmod("WORK:none", 0o600));
    try expectFails(lb, libc.EBADF, lb.fchmod(31, 0o600));
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));

    // chown: the two numbers the file system keeps, which stat answers.
    try testing.expectEqual(@as(c_int, 0), lb.chown("WORK:file", 7, 9));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(@as(libc.uid_t, 7), info.st_uid);
    try testing.expectEqual(@as(libc.gid_t, 9), info.st_gid);
    const none = ~@as(c_uint, 0);
    const owned = lb.libc_open("WORK:file", libc.O_RDONLY, 0);
    try testing.expectEqual(@as(c_int, 0), lb.fchown(owned, none, 11));
    try testing.expectEqual(@as(c_int, 0), lb.fstat(owned, &info));
    try testing.expectEqual(@as(libc.uid_t, 7), info.st_uid);
    try testing.expectEqual(@as(libc.gid_t, 11), info.st_gid);
    try testing.expectEqual(@as(c_int, 0), lb.close(owned));
    try testing.expectEqual(@as(c_int, 0), lb.chown("WORK:file", 0, 0));
    try expectFails(lb, libc.EINVAL, lb.chown("WORK:file", 70000, 0));
    try expectFails(lb, libc.ENOENT, lb.chown("WORK:none", 0, 0));
    try expectFails(lb, libc.EBADF, lb.fchown(31, 0, 0));

    // umask: taken out of the mode of what open and mkdir make.
    try testing.expectEqual(@as(libc.mode_t, 0o022), lb.umask(0o277));
    const masked = lb.libc_open("WORK:masked", libc.O_WRONLY | libc.O_CREAT, 0o666);
    try testing.expectEqual(@as(c_int, 0), lb.fstat(masked, &info));
    try testing.expectEqual(libc.S_IFREG | 0o444, info.st_mode);
    try testing.expectEqual(@as(c_int, 0), lb.close(masked));
    try testing.expectEqual(@as(libc.mode_t, 0o277), lb.umask(0o022));

    // utime and utimes set the one date dos keeps; stat answers it.
    const then: libc.time_t = 1_000_000_000;
    var times: libc.utimbuf = .{ .actime = 5, .modtime = then };
    try testing.expectEqual(@as(c_int, 0), lb.utime("WORK:file", &times));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(then, info.st_mtim.tv_sec);
    try testing.expectEqual(then, info.st_atim.tv_sec);
    const pair = [2]libc.timeval{ .{ .tv_sec = 1, .tv_usec = 0 }, .{ .tv_sec = then + 60, .tv_usec = 500_000 } };
    try testing.expectEqual(@as(c_int, 0), lb.utimes("WORK:file", &pair));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &info));
    try testing.expectEqual(then + 60, info.st_mtim.tv_sec);
    try testing.expectEqual(@as(c_long, 500_000_000), info.st_mtim.tv_nsec);
    const bad = [2]libc.timeval{ .{ .tv_sec = 1, .tv_usec = 0 }, .{ .tv_sec = then, .tv_usec = 1_000_000 } };
    try expectFails(lb, libc.EINVAL, lb.utimes("WORK:file", &bad));
    try testing.expectEqual(@as(c_int, 0), lb.utime("WORK:file", null));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:file", &other));
    try testing.expect(other.st_mtim.tv_sec != then + 60);
    try expectFails(lb, libc.ENOENT, lb.utime("WORK:none", &times));

    // A directory, and what a descriptor on one answers.
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:dir", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.stat("WORK:dir", &info));
    try testing.expectEqual(libc.S_IFDIR | 0o755, info.st_mode);
    try testing.expectEqual(@as(c_int, 0), lb.access("WORK:dir", libc.X_OK));
    const dir = lb.libc_open("WORK:dir", libc.O_RDONLY | libc.O_DIRECTORY, 0);
    try testing.expect(dir >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fstat(dir, &other));
    try testing.expectEqual(info.st_mode, other.st_mode);
    try testing.expectEqual(info.st_ino, other.st_ino);
    var byte: [1]u8 = undefined;
    try expectFails(lb, libc.EISDIR, lb.read(dir, &byte, 1));
    try expectFails(lb, libc.EISDIR, lb.lseek(dir, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 0), lb.fsync(dir));
    try testing.expectEqual(@as(c_int, 0), lb.close(dir));
    try expectFails(lb, libc.EISDIR, lb.libc_open("WORK:dir", libc.O_WRONLY, 0));
    try expectFails(lb, libc.ENOTDIR, lb.libc_open("WORK:file", libc.O_RDONLY | libc.O_DIRECTORY, 0));

    // The standard output is a file here, and says so.
    try testing.expectEqual(@as(c_int, 0), lb.fstat(1, &info));
    try testing.expect(info.st_mode & libc.S_IFMT == libc.S_IFREG);

    try standard.close(&rig);
    try rig.deinit();
}

test "libc: mkdir, rmdir, unlink, link and symlink make and delete names, and unlink of an open file waits for its close" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [64]u8 = undefined;
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:top", 0o755));
    try expectFails(lb, libc.EEXIST, lb.mkdir("WORK:top", 0o755));
    try expectFails(lb, libc.ENOENT, lb.mkdir("WORK:none/below", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:top/below", 0o755));
    try putFile(&rig, "WORK:top/file", "x");
    try expectFails(lb, libc.ENOTEMPTY, lb.rmdir("WORK:top"));
    try expectFails(lb, libc.ENOTDIR, lb.rmdir("WORK:top/file"));
    try expectFails(lb, libc.ENOENT, lb.rmdir("WORK:top/none"));
    try expectFails(lb, libc.EISDIR, lb.unlink("WORK:top/below"));
    try testing.expect(isThere(&rig, "WORK:top/below"));
    try testing.expectEqual(@as(c_int, 0), lb.rmdir("WORK:top/below"));
    try testing.expectEqual(@as(c_int, 0), lb.unlink("WORK:top/file"));
    try expectFails(lb, libc.ENOENT, lb.unlink("WORK:top/file"));
    try testing.expectEqual(@as(c_int, 0), lb.rmdir("WORK:top"));
    try testing.expect(!isThere(&rig, "WORK:top"));

    // A file made, opened and unlinked: dos keeps it while it is open,
    // and it goes with the last descriptor.
    const fd = lb.libc_open("WORK:temporary", creat_rw | libc.O_EXCL, 0o600);
    try testing.expect(fd >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.unlink("WORK:temporary"));
    try testing.expectEqual(@as(isize, 4), lb.write(fd, "data", 4));
    const twin = lb.dup(fd);
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try testing.expectEqual(@as(isize, 4), lb.pread(twin, &buffer, 8, 0));
    try testing.expectEqualStrings("data", buffer[0..4]);
    try testing.expect(isThere(&rig, "WORK:temporary"));
    try testing.expectEqual(@as(c_int, 0), lb.close(twin));
    try testing.expect(!isThere(&rig, "WORK:temporary"));
    // Two descriptors that opened it each for itself: the last close
    // deletes.
    const one = lb.libc_open("WORK:both", creat_rw, 0o600);
    const two = lb.libc_open("WORK:both", rw, 0);
    try testing.expectEqual(@as(c_int, 0), lb.unlink("WORK:both"));
    try testing.expectEqual(@as(c_int, 0), lb.close(one));
    try testing.expect(isThere(&rig, "WORK:both"));
    try testing.expectEqual(@as(c_int, 0), lb.close(two));
    try testing.expect(!isThere(&rig, "WORK:both"));
    // One left open when the library is closed goes then.
    const left = lb.libc_open("WORK:left", creat_rw, 0o600);
    try testing.expect(left >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.unlink("WORK:left"));
    // A file somebody else has open is not the opener's to doom.
    const theirs = rig.dl.Open("WORK:theirs", dos.MODE_NEWFILE) orelse return error.NoFile;
    try expectFails(lb, libc.EBUSY, lb.unlink("WORK:theirs"));
    try testing.expect(rig.dl.Close(theirs));
    try testing.expectEqual(@as(c_int, 0), lb.unlink("WORK:theirs"));

    // The RAM disk has no links: EPERM, and readlink finds none.
    try putFile(&rig, "WORK:target", "t");
    try expectFails(lb, libc.EPERM, lb.link("WORK:target", "WORK:second"));
    try expectFails(lb, libc.EPERM, lb.symlink("WORK:target", "WORK:soft"));
    try expectFails(lb, libc.EINVAL, lb.readlink("WORK:target", &buffer, buffer.len));
    try expectFails(lb, libc.ENOENT, lb.link("WORK:none", "WORK:second"));

    try standard.close(&rig);
    try testing.expect(!isThere(&rig, "WORK:left"));
    try rig.deinit();
}

test "libc: opendir lists a directory's names once, rewinddir lists it anew, and dirfd is its descriptor" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:list", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:list/sub", 0o755));
    try putFile(&rig, "WORK:list/one", "1");
    try putFile(&rig, "WORK:list/two", "22");
    try putFile(&rig, "WORK:list/Three with spaces", "333");

    try testing.expect(lb.opendir("WORK:none") == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try testing.expect(lb.opendir("WORK:list/one") == null);
    try testing.expectEqual(libc.ENOTDIR, takeErrno(lb));

    const dir = lb.opendir("WORK:list") orelse return error.NoDirectory;
    var seen = [_]bool{false} ** 4;
    const names = [_][]const u8{ "sub", "one", "two", "Three with spaces" };
    var count: usize = 0;
    while (lb.readdir(dir)) |entry| {
        const name = std.mem.sliceTo(&entry.d_name, 0);
        const index = for (names, 0..) |want, n| {
            if (std.mem.eql(u8, want, name)) break n;
        } else return error.UnknownName;
        try testing.expect(!seen[index]);
        seen[index] = true;
        try testing.expectEqual(if (index == 0) libc.DT_DIR else libc.DT_REG, entry.d_type);
        count += 1;
        // What is deleted while the names are read changes nothing.
        if (count == 1) try testing.expect(rig.dl.DeleteFile("WORK:list/two"));
    }
    try testing.expectEqual(@as(usize, 4), count);
    // The end is no error, and stays the end.
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expect(lb.readdir(dir) == null);

    // rewinddir: listed as it is now.
    lb.rewinddir(dir);
    count = 0;
    while (lb.readdir(dir)) |entry| {
        try testing.expect(!std.mem.eql(u8, "two", std.mem.sliceTo(&entry.d_name, 0)));
        count += 1;
    }
    try testing.expectEqual(@as(usize, 3), count);

    // dirfd: one descriptor for the directory, which closedir closes.
    const fd = lb.dirfd(dir);
    try testing.expectEqual(@as(c_int, 3), fd);
    try testing.expectEqual(@as(c_int, 3), lb.dirfd(dir));
    var info: libc.stat = .{};
    try testing.expectEqual(@as(c_int, 0), lb.fstat(fd, &info));
    try testing.expect(info.st_mode & libc.S_IFMT == libc.S_IFDIR);
    // An open directory is locked: it cannot be deleted.
    try testing.expect(!rig.dl.DeleteFile("WORK:list"));
    try testing.expectEqual(@as(c_int, 0), lb.closedir(dir));
    try expectFails(lb, libc.EBADF, lb.close(fd));
    try expectFails(lb, libc.EBADF, lb.closedir(dir));

    // An empty directory has no names, and a volume's root is one.
    const empty = lb.opendir("WORK:list/sub") orelse return error.NoDirectory;
    try testing.expect(lb.readdir(empty) == null);
    try testing.expectEqual(@as(c_int, 0), lb.closedir(empty));
    const root = lb.opendir("WORK:") orelse return error.NoDirectory;
    var found = false;
    while (lb.readdir(root)) |entry| {
        if (std.mem.eql(u8, "list", std.mem.sliceTo(&entry.d_name, 0))) found = true;
    }
    try testing.expect(found);
    // Left open, with its descriptor: closing the library unlocks it.
    try testing.expect(lb.dirfd(root) >= 0);
    const left = lb.opendir("WORK:list/sub") orelse return error.NoDirectory;
    _ = left;

    try standard.close(&rig);
    try testing.expect(rig.dl.DeleteFile("WORK:list/sub"));
    try rig.deinit();
}

test "libc: chdir and fchdir change the process's directory, getcwd and realpath name it, and closing puts it back" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [128]u8 = undefined;
    var resolved: [libc.PATH_MAX]u8 = undefined;
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:home", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:home/deep", 0o755));
    try putFile(&rig, "WORK:home/file", "here");
    const start = rig.proc.current_dir;

    try expectFails(lb, libc.ENOENT, lb.chdir("WORK:none"));
    try expectFails(lb, libc.ENOTDIR, lb.chdir("WORK:home/file"));
    try testing.expectEqual(start, rig.proc.current_dir);
    try testing.expectEqual(@as(c_int, 0), lb.chdir("WORK:home"));
    try testing.expectEqualStrings("Ram Disk:home", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    // A path without a device is from there now.
    const fd = lb.libc_open("file", libc.O_RDONLY, 0);
    try testing.expect(fd >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try testing.expectEqual(@as(c_int, 0), lb.chdir("deep"));
    try testing.expectEqualStrings("Ram Disk:home/deep", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    // dos's own way up.
    try testing.expectEqual(@as(c_int, 0), lb.chdir("/"));
    try testing.expectEqualStrings("Ram Disk:home", std.mem.span(lb.getcwd(&buffer, buffer.len).?));

    // getcwd: a buffer too small, none, and one of the heap's.
    try testing.expect(lb.getcwd(&buffer, 13) == null);
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqualStrings("Ram Disk:home", std.mem.span(lb.getcwd(&buffer, 14).?));
    try testing.expect(lb.getcwd(&buffer, 0) == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    const made = lb.getcwd(null, 0) orelse return error.NoMemory;
    try testing.expectEqualStrings("Ram Disk:home", std.mem.span(made));
    lb.free(made);
    try testing.expect(lb.getcwd(null, 5) == null);
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));

    // fchdir: back to a directory kept open.
    const kept = lb.libc_open("deep", libc.O_RDONLY, 0);
    try testing.expect(kept >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.chdir("WORK:"));
    try testing.expectEqualStrings("Ram Disk:", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    try testing.expectEqual(@as(c_int, 0), lb.fchdir(kept));
    try testing.expectEqualStrings("Ram Disk:home/deep", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    try testing.expectEqual(@as(c_int, 0), lb.close(kept));
    try expectFails(lb, libc.EBADF, lb.fchdir(kept));
    try expectFails(lb, libc.ENOTDIR, lb.fchdir(1));

    // realpath: the whole name as the volume has it.
    try testing.expectEqualStrings("Ram Disk:home/file", std.mem.span(lb.realpath("/file", &resolved).?));
    try testing.expectEqualStrings("Ram Disk:home/deep", std.mem.span(lb.realpath("work:HOME/Deep", &resolved).?));
    const whole = lb.realpath("", null) orelse return error.NoMemory;
    try testing.expectEqualStrings("Ram Disk:home/deep", std.mem.span(whole));
    lb.free(whole);
    try testing.expect(lb.realpath("WORK:none", &resolved) == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));

    // The library closed: the process is where it was.
    try standard.close(&rig);
    try testing.expectEqual(start, rig.proc.current_dir);
    try testing.expect(rig.dl.DeleteFile("WORK:home/deep"));
    try rig.deinit();
}

test "libc: with POSIX's paths on, a path from the root names a device, and what comes back is in that form" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    var buffer: [128]u8 = undefined;
    var info: libc.stat = .{};
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:usr", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:usr/lib", 0o755));
    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:t", 0o755));
    try putFile(&rig, "WORK:usr/lib/file", "posix");
    const t = rig.dl.Lock("WORK:t", dos.SHARED_LOCK) orelse return error.NoLock;
    try testing.expect(rig.dl.AssignLock("T", t));

    // Off: a path from the root is dos's, which knows no such thing.
    try testing.expect(lb.libc_open("/WORK/usr/lib/file", libc.O_RDONLY, 0) < 0);
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, 0), lb.libc_posix_paths(1));
    try testing.expectEqual(@as(c_int, 1), lb.libc_posix_paths(1));

    const plain = [_][*:0]const u8{
        "/WORK/usr/lib/file",
        "//WORK//usr///lib/file",
        "/WORK/usr/./lib/./file",
        "/WORK/usr/lib/../lib/file",
        "/WORK/none/../usr/lib/file",
        "/../WORK/usr/lib/file",
        "/work/USR/lib/file",
        // A path of dos's own still goes through, and so does one a
        // program put its current directory in front of.
        "WORK:usr/lib/file",
        "/Ram Disk/usr/WORK:usr/lib/file",
        "lib/../WORK:usr/lib/file",
    };
    for (plain) |path| {
        errdefer std.debug.print("the path was \"{s}\"\n", .{path});
        try testing.expectEqual(@as(c_int, 0), lb.stat(path, &info));
        try testing.expectEqual(@as(i64, 5), info.st_size);
    }
    try testing.expectEqual(@as(c_int, 0), lb.stat("/WORK", &info));
    try testing.expect(info.st_mode & libc.S_IFMT == libc.S_IFDIR);
    try testing.expectEqual(@as(c_int, 0), lb.stat("/WORK/usr/lib/", &info));
    try testing.expect(info.st_mode & libc.S_IFMT == libc.S_IFDIR);
    // A first name nothing answers to: no such file, and nobody is
    // asked to insert a volume.
    try expectFails(lb, libc.ENOENT, lb.stat("/usr/lib/file", &info));
    try expectFails(lb, libc.ENOENT, lb.stat("/nowhere", &info));
    try expectFails(lb, libc.ENOENT, lb.stat("", &info));
    try expectFails(lb, libc.ENOENT, lb.stat("/dev/sda", &info));
    try expectFails(lb, libc.ENOENT, lb.stat("/dev", &info));

    // /tmp is T:.
    const temporary = lb.libc_open("/tmp/scratch", creat_rw, 0o600);
    try testing.expect(temporary >= 0);
    try testing.expectEqual(@as(isize, 3), lb.write(temporary, "tmp", 3));
    try testing.expectEqual(@as(c_int, 0), lb.close(temporary));
    try expectFile(&rig, "WORK:t/scratch", "tmp");
    const directory = lb.opendir("/tmp") orelse return error.NoDirectory;
    try testing.expectEqualStrings("scratch", std.mem.sliceTo(&lb.readdir(directory).?.d_name, 0));
    try testing.expectEqual(@as(c_int, 0), lb.closedir(directory));
    try testing.expectEqual(@as(c_int, 0), lb.unlink("/tmp/scratch"));
    // /dev/null is NIL:, whose handler the rig does not have: dos is
    // asked for it all the same, and says so (cposix opens it).
    try expectFails(lb, libc.ENOENT, lb.libc_open("/dev/null", rw, 0));
    try expectFails(lb, libc.ENOENT, lb.libc_open("/dev/null/below", rw, 0));

    // The current directory, and paths from it.
    try testing.expectEqual(@as(c_int, 0), lb.chdir("/WORK/usr"));
    try testing.expectEqualStrings("/Ram Disk/usr", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    try testing.expectEqual(@as(c_int, 0), lb.stat("lib/file", &info));
    try testing.expectEqual(@as(c_int, 0), lb.stat("./lib/../lib/file", &info));
    try testing.expectEqual(@as(c_int, 0), lb.stat(".", &info));
    try testing.expect(info.st_mode & libc.S_IFMT == libc.S_IFDIR);
    try testing.expectEqual(@as(c_int, 0), lb.chdir("lib"));
    try testing.expectEqual(@as(c_int, 0), lb.stat("../lib/file", &info));
    try testing.expectEqual(@as(c_int, 0), lb.stat("../../usr/lib/file", &info));
    try testing.expectEqual(@as(c_int, 0), lb.chdir(".."));
    try testing.expectEqualStrings("/Ram Disk/usr", std.mem.span(lb.getcwd(&buffer, buffer.len).?));
    try testing.expectEqualStrings("/Ram Disk/usr/lib/file", std.mem.span(lb.realpath("lib/file", &buffer).?));
    try testing.expectEqualStrings("/Ram Disk", std.mem.span(lb.realpath("/WORK", &buffer).?));
    try testing.expectEqualStrings("/Ram Disk", std.mem.span(lb.realpath("..", &buffer).?));
    try testing.expect(lb.getcwd(&buffer, 13) == null);
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));

    // 1.0's three calls that take a path go the same way.
    const stream = lb.fopen("/WORK/usr/lib/stream", "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("s", stream) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stream));
    try expectFile(&rig, "WORK:usr/lib/stream", "s");
    try testing.expectEqual(@as(c_int, 0), lb.rename("/WORK/usr/lib/stream", "lib/renamed"));
    try expectFile(&rig, "WORK:usr/lib/renamed", "s");
    try testing.expectEqual(@as(c_int, 0), lb.remove("/WORK/usr/lib/renamed"));
    try testing.expect(!isThere(&rig, "WORK:usr/lib/renamed"));
    try testing.expect(lb.fopen("/nowhere/file", "r") == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try expectFails(lb, libc.ENOENT, lb.remove("/nowhere/file"));
    try expectFails(lb, libc.ENOENT, lb.rename("/WORK/usr/lib/file", "/nowhere/file"));

    // A name longer than dos takes.
    var long: [1400]u8 = @splat('a');
    long[0] = '/';
    long[long.len - 1] = 0;
    try expectFails(lb, libc.ENAMETOOLONG, lb.stat(@ptrCast(&long), &info));

    // Off again: what was a path is none.
    try testing.expectEqual(@as(c_int, 1), lb.libc_posix_paths(0));
    try testing.expectEqualStrings("Ram Disk:usr", std.mem.span(lb.getcwd(&buffer, buffer.len).?));

    try standard.close(&rig);
    try testing.expect(rig.dl.AssignLock("T", null));
    try rig.deinit();
}

// --- record locks ----------------------------------------------------------------

fn lockOf(kind: c_short, start: i64, len: i64) libc.flock {
    return .{ .l_type = kind, .l_whence = @intCast(libc.SEEK_SET), .l_start = start, .l_len = len };
}

fn setLock(lb: *LibCBase, fd: c_int, kind: c_short, start: i64, len: i64) c_int {
    var lock = lockOf(kind, start, len);
    return lb.libc_fcntl(fd, libc.F_SETLK, @intFromPtr(&lock));
}

/// What F_GETLK says of a lock another would want.
fn getLock(lb: *LibCBase, fd: c_int, kind: c_short, start: i64, len: i64) !c_short {
    var lock = lockOf(kind, start, len);
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(fd, libc.F_GETLK, @intFromPtr(&lock)));
    return lock.l_type;
}

/// The other party: a handle of dos's own on the file, locked beside
/// the library as another program would lock it.
fn theyLock(rig: *Rig, file: *dos.FileHandle, exclusive: bool, start: u64, len: u64) bool {
    const mode = if (exclusive) dos.record.REC_EXCLUSIVE_IMMED else dos.record.REC_SHARED_IMMED;
    return rig.dl.LockRecord(file, start, len, mode, 0);
}

/// Whether the other party could lock a range: taken and given back.
fn theyCould(rig: *Rig, file: *dos.FileHandle, exclusive: bool, start: u64, len: u64) bool {
    if (!theyLock(rig, file, exclusive, start, len)) return false;
    return rig.dl.UnLockRecord(file, start, len);
}

const to_the_end: u64 = 1 << 40;

test "libc: record locks are the opener's, keep another program out, and are cut, changed and given back in parts" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = try rig.open();
    try putFile(&rig, "WORK:locked", "0123456789012345678901234567890123456789");
    _ = takeErrno(lb);

    const mine = lb.libc_open("WORK:locked", rw, 0);
    try testing.expect(mine >= 0);
    const theirs = rig.dl.Open("WORK:locked", dos.MODE_OLDFILE) orelse return error.NoFile;

    // Free: the lock could be set.
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, mine, libc.F_WRLCK, 0, 0));
    // Bytes 10 to 19 for writing: the other is kept out of them, for
    // reading as well, and not out of what is beside them.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_WRLCK, 10, 10));
    try testing.expect(!theyCould(&rig, theirs, true, 15, 1));
    try testing.expect(!theyCould(&rig, theirs, false, 0, 11));
    try testing.expect(!theyCould(&rig, theirs, false, 19, 5));
    try testing.expect(theyCould(&rig, theirs, true, 20, 5));
    try testing.expect(theyLock(&rig, theirs, true, 0, 10));
    try testing.expect(theyLock(&rig, theirs, true, 20, to_the_end));
    // Theirs keep the opener out: EAGAIN, and F_GETLK says what kind is
    // in the way. The opener's own lock is not in its own way.
    try expectFails(lb, libc.EAGAIN, setLock(lb, mine, libc.F_RDLCK, 5000, 1));
    try testing.expectEqual(libc.F_WRLCK, try getLock(lb, mine, libc.F_RDLCK, 5000, 1));
    try testing.expectEqual(libc.F_WRLCK, try getLock(lb, mine, libc.F_WRLCK, 0, 0));
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, mine, libc.F_WRLCK, 10, 10));
    var asked = lockOf(libc.F_WRLCK, 0, 12);
    asked.l_pid = 77;
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(mine, libc.F_GETLK, @intFromPtr(&asked)));
    try testing.expectEqual(libc.F_WRLCK, asked.l_type);
    try testing.expectEqual(@as(i64, 0), asked.l_start);
    try testing.expectEqual(@as(i64, 12), asked.l_len);
    try testing.expectEqual(@as(libc.pid_t, 0), asked.l_pid);
    try testing.expect(rig.dl.UnLockRecord(theirs, 0, 10));
    try testing.expect(rig.dl.UnLockRecord(theirs, 20, to_the_end));
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, mine, libc.F_WRLCK, 0, 0));
    // The probe left the lock held as it was.
    try testing.expect(!theyCould(&rig, theirs, false, 10, 10));
    try testing.expect(theyCould(&rig, theirs, true, 0, 10));
    // To the file's end, however it grows.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_RDLCK, 5000, 0));
    try testing.expect(!theyCould(&rig, theirs, true, 1 << 30, 1));
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_UNLCK, 5000, 0));
    try testing.expect(theyCould(&rig, theirs, true, 1 << 30, 1));

    // The opener's own locks are not in its own way: a second
    // descriptor of the same file, and the same range again.
    const second = lb.libc_open("WORK:locked", rw, 0);
    try testing.expectEqual(@as(c_int, 0), setLock(lb, second, libc.F_WRLCK, 12, 4));
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_WRLCK, 10, 10));
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, second, libc.F_WRLCK, 10, 10));
    try testing.expect(!theyCould(&rig, theirs, false, 10, 10));
    try testing.expect(theyCould(&rig, theirs, true, 0, 10));

    // Cut in two: the middle given back, the ends still held.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_UNLCK, 13, 4));
    try testing.expect(theyCould(&rig, theirs, true, 13, 4));
    try testing.expect(!theyCould(&rig, theirs, false, 12, 1));
    try testing.expect(!theyCould(&rig, theirs, false, 17, 1));
    try testing.expect(!theyCould(&rig, theirs, false, 19, 1));
    try testing.expect(theyCould(&rig, theirs, true, 20, 1));

    // Changed in kind: a lock for reading lets the other lock for
    // reading, and the rest of the old lock is as it was.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_RDLCK, 10, 3));
    try testing.expect(!theyCould(&rig, theirs, true, 10, 3));
    try testing.expect(theyLock(&rig, theirs, false, 10, 3));
    try testing.expectEqual(libc.F_RDLCK, try getLock(lb, mine, libc.F_WRLCK, 10, 1));
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, mine, libc.F_RDLCK, 10, 1));
    // The probe for a reading lock, on the very range of one held for
    // reading, left that one held.
    try testing.expectEqual(libc.F_UNLCK, try getLock(lb, mine, libc.F_RDLCK, 10, 3));
    try testing.expect(rig.dl.UnLockRecord(theirs, 10, 3));
    try testing.expect(!theyCould(&rig, theirs, true, 10, 3));
    try testing.expect(theyLock(&rig, theirs, false, 10, 3));
    // And back to one for writing, which theirs keeps out now.
    try expectFails(lb, libc.EAGAIN, setLock(lb, mine, libc.F_WRLCK, 10, 3));
    try testing.expect(rig.dl.UnLockRecord(theirs, 10, 3));
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_WRLCK, 10, 3));
    try testing.expect(!theyCould(&rig, theirs, false, 10, 3));
    // Given back in one piece.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, mine, libc.F_UNLCK, 0, 0));
    try testing.expect(theyCould(&rig, theirs, true, 0, to_the_end));

    // A range counted from where the descriptor stands, and from the
    // end; a negative length is the bytes before.
    try testing.expectEqual(@as(i64, 30), lb.lseek(mine, 30, libc.SEEK_SET));
    var relative: libc.flock = .{ .l_type = libc.F_WRLCK, .l_whence = @intCast(libc.SEEK_CUR), .l_start = 2, .l_len = -4 };
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(mine, libc.F_SETLK, @intFromPtr(&relative)));
    try testing.expect(!theyCould(&rig, theirs, true, 28, 1));
    try testing.expect(!theyCould(&rig, theirs, true, 31, 1));
    try testing.expect(theyCould(&rig, theirs, true, 32, 1));
    try testing.expect(theyCould(&rig, theirs, true, 27, 1));
    relative = .{ .l_type = libc.F_WRLCK, .l_whence = @intCast(libc.SEEK_END), .l_start = -2, .l_len = 2 };
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(mine, libc.F_SETLK, @intFromPtr(&relative)));
    try testing.expectEqual(@as(i64, 30), lb.lseek(mine, 0, libc.SEEK_CUR));
    try testing.expect(!theyCould(&rig, theirs, true, 39, 1));
    try testing.expect(!theyCould(&rig, theirs, true, 38, 1));
    try testing.expect(theyCould(&rig, theirs, true, 40, 1));

    // What is refused.
    var bad = lockOf(7, 0, 1);
    try expectFails(lb, libc.EINVAL, lb.libc_fcntl(mine, libc.F_SETLK, @intFromPtr(&bad)));
    bad = lockOf(libc.F_WRLCK, -1, 1);
    try expectFails(lb, libc.EINVAL, lb.libc_fcntl(mine, libc.F_SETLK, @intFromPtr(&bad)));
    bad = lockOf(libc.F_UNLCK, 0, 1);
    try expectFails(lb, libc.EINVAL, lb.libc_fcntl(mine, libc.F_GETLK, @intFromPtr(&bad)));
    try expectFails(lb, libc.EFAULT, lb.libc_fcntl(mine, libc.F_SETLK, 0));
    const reader = lb.libc_open("WORK:locked", libc.O_RDONLY, 0);
    try expectFails(lb, libc.EBADF, setLock(lb, reader, libc.F_WRLCK, 0, 1));
    try testing.expectEqual(@as(c_int, 0), setLock(lb, reader, libc.F_RDLCK, 0, 1));
    // Closing a descriptor a lock call was made through gives the
    // opener's locks on the file back.
    try testing.expectEqual(@as(c_int, 0), lb.close(reader));
    try testing.expect(theyCould(&rig, theirs, true, 0, to_the_end));

    // F_SETLKW on a free range does not wait.
    var waited = lockOf(libc.F_WRLCK, 100, 5);
    try testing.expectEqual(@as(c_int, 0), lb.libc_fcntl(mine, libc.F_SETLKW, @intFromPtr(&waited)));
    try testing.expect(!theyCould(&rig, theirs, false, 104, 1));

    // The locks go with the descriptor they are held through.
    try testing.expectEqual(@as(c_int, 0), lb.close(mine));
    try testing.expect(theyCould(&rig, theirs, true, 0, to_the_end));
    // And with the library, for one left open.
    try testing.expectEqual(@as(c_int, 0), setLock(lb, second, libc.F_WRLCK, 0, 0));
    try testing.expect(!theyCould(&rig, theirs, false, 3, 1));
    hostSys().CloseLibrary(lb.lib());
    try testing.expect(theyCould(&rig, theirs, true, 0, to_the_end));
    try testing.expect(rig.dl.Close(theirs));
    try rig.deinit();
}

// --- the user, the process, the system ------------------------------------------

test "libc: mkstemp makes a file of a new name, and the user, the process and the system answer for themselves" {
    var rig: Rig = undefined;
    try rig.init();
    var standard = try Standard.open(&rig, "");
    const lb = standard.lb;
    _ = takeErrno(lb);

    // mkstemp: the six X written over, the file made and opened.
    var first = "WORK:tmp-XXXXXX".*;
    var second = "WORK:tmp-XXXXXX".*;
    const one = lb.mkstemp(&first);
    const two = lb.mkstemp(&second);
    try testing.expect(one >= 0 and two >= 0);
    try testing.expect(!std.mem.eql(u8, &first, &second));
    try testing.expect(std.mem.startsWith(u8, &first, "WORK:tmp-"));
    for (first[9..]) |byte| try testing.expect(std.ascii.isLower(byte) or std.ascii.isDigit(byte));
    try testing.expect(isThere(&rig, &first));
    try testing.expectEqual(libc.O_RDWR, lb.libc_fcntl(one, libc.F_GETFL, 0));
    try testing.expectEqual(@as(isize, 1), lb.write(one, "x", 1));
    try testing.expectEqual(@as(c_int, 0), lb.close(one));
    try testing.expectEqual(@as(c_int, 0), lb.close(two));
    var bad = "WORK:tmp-XXXXX".*;
    try expectFails(lb, libc.EINVAL, lb.mkstemp(&bad));
    var nowhere = "WORK:none/XXXXXX".*;
    try expectFails(lb, libc.ENOENT, lb.mkstemp(&nowhere));

    // One user, number 0.
    try testing.expectEqual(@as(libc.uid_t, 0), lb.getuid());
    const user = lb.getpwuid(0) orelse return error.NoUser;
    try testing.expectEqualStrings("root", std.mem.span(user.pw_name.?));
    try testing.expectEqualStrings("SYS:", std.mem.span(user.pw_dir.?));
    try testing.expectEqualStrings("", std.mem.span(user.pw_shell.?));
    try testing.expectEqual(@as(libc.uid_t, 0), user.pw_uid);
    try testing.expect(lb.getpwuid(1) == null);
    try testing.expect(lb.getpwnam("root") == user);
    try testing.expect(lb.getpwnam("nobody") == null);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    // The variables USER and HOME name it.
    try testing.expect(rig.dl.SetVar("USER", "guest", -1, dos.GVF_LOCAL_ONLY));
    try testing.expect(rig.dl.SetVar("HOME", "WORK:home", -1, dos.GVF_LOCAL_ONLY));
    const named = lb.getpwnam("guest") orelse return error.NoUser;
    try testing.expectEqualStrings("guest", std.mem.span(named.pw_name.?));
    try testing.expectEqualStrings("WORK:home", std.mem.span(named.pw_dir.?));
    try testing.expect(lb.getpwnam("root") == null);
    _ = lb.libc_posix_paths(1);
    try testing.expectEqualStrings("/WORK/home", std.mem.span(lb.getpwuid(0).?.pw_dir.?));
    _ = lb.libc_posix_paths(0);
    try testing.expect(rig.dl.DeleteVar("USER", dos.GVF_LOCAL_ONLY));
    try testing.expect(rig.dl.DeleteVar("HOME", dos.GVF_LOCAL_ONLY));

    // A number for the process: the same each time, above 0.
    const pid = lb.getpid();
    try testing.expect(pid > 0);
    try testing.expectEqual(pid, lb.getpid());

    try testing.expectEqual(@as(c_long, 4096), lb.sysconf(libc._SC_PAGESIZE));
    try testing.expectEqual(@as(c_long, 1024), lb.sysconf(libc._SC_OPEN_MAX));
    try testing.expectEqual(@as(c_long, 50), lb.sysconf(libc._SC_CLK_TCK));
    try testing.expect(lb.sysconf(libc._SC_NPROCESSORS_ONLN) >= 1);
    try testing.expect(lb.sysconf(libc._SC_PHYS_PAGES) >= lb.sysconf(libc._SC_AVPHYS_PAGES));
    try testing.expect(lb.sysconf(libc._SC_AVPHYS_PAGES) > 0);
    // No limit is -1 without an error; a name that is none is EINVAL.
    try testing.expectEqual(@as(c_long, -1), lb.sysconf(libc._SC_ARG_MAX));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try expectFails(lb, libc.EINVAL, lb.sysconf(9999));

    // No time is no wait.
    try testing.expectEqual(@as(c_uint, 0), lb.sleep(0));
    try testing.expectEqual(@as(c_int, 0), lb.usleep(0));

    try standard.close(&rig);
    try rig.deinit();
}

test "libc: the table grows to 1024 descriptors and no further, and closing the library closes them all" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = try rig.open();
    try putFile(&rig, "WORK:many", "m");
    _ = takeErrno(lb);

    const first = lb.libc_open("WORK:many", libc.O_RDONLY, 0);
    try testing.expectEqual(@as(c_int, 0), first);
    var at: c_int = 1;
    while (at < libc.OPEN_MAX) : (at += 1) try testing.expectEqual(at, lb.dup(first));
    try expectFails(lb, libc.EMFILE, lb.dup(first));
    try expectFails(lb, libc.EMFILE, lb.libc_open("WORK:many", libc.O_RDONLY, 0));
    try expectFails(lb, libc.EMFILE, lb.libc_fcntl(first, libc.F_DUPFD, 5));
    // One given back is the next handed out.
    try testing.expectEqual(@as(c_int, 0), lb.close(700));
    try testing.expectEqual(@as(c_int, 700), lb.libc_open("WORK:many", libc.O_RDONLY, 0));
    var byte: [1]u8 = undefined;
    try testing.expectEqual(@as(isize, 1), lb.read(1023, &byte, 1));
    try testing.expectEqual(@as(isize, 0), lb.read(5, &byte, 1));
    try testing.expectEqual(@as(isize, 1), lb.read(700, &byte, 1));

    hostSys().CloseLibrary(lb.lib());
    try putFile(&rig, "WORK:many", "free");
    try rig.deinit();
}
