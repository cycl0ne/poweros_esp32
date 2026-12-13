// SPDX-License-Identifier: MIT
//! Host tests of libc.library that a review of 1.1 to 1.3 added: one
//! for each defect it found, written to fail before the fix. Through
//! the jump table, as the tests of the areas are.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const rig_zig = @import("rig.zig");
const Rig = rig_zig.Rig;
const LibCBase = rig_zig.LibCBase;

const testing = std.testing;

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
    var buffer: [256]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expect(count >= 0);
    try testing.expectEqualStrings(want, buffer[0..@intCast(count)]);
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

/// An opener whose output is a file of the RAM disk.
const Output = struct {
    out: *dos.FileHandle,
    lb: *LibCBase,

    fn open(rig: *Rig) !Output {
        const out = rig.dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
        rig.proc.cos = out;
        return .{ .out = out, .lb = try rig.open() };
    }

    fn close(output: *const Output, rig: *Rig) !void {
        hostSys().CloseLibrary(output.lb.lib());
        rig.proc.cos = null;
        try testing.expect(rig.dl.Close(output.out));
    }
};

/// dos's calls on a handle or a lock watched, for what no answer of the
/// library shows: a call made on one after it was closed or given back.
/// `Close` and `UnLock` free their memory, and the host's does not mind
/// being read afterwards; a machine's may have handed it to another
/// task. The watch stands between the library and dos (`SetFunction`),
/// remembers the handles closed and the locks given back, counts every
/// call on one of them and keeps it from dos.
const Watch = struct {
    const DosFn = sdk.interface.dos.Fn;
    const DosLVO = sdk.interface.dos.LVO;
    const DosBase = rig_zig.DosBase;

    var closed: [32]?*dos.FileHandle = @splat(null);
    var count: usize = 0;
    /// Calls made on a closed handle.
    var stale: usize = 0;
    var open_fn: DosFn.Open = undefined;
    var close_fn: DosFn.Close = undefined;
    var flush_fn: DosFn.Flush = undefined;
    var setvbuf_fn: DosFn.SetVBuf = undefined;
    var fwrite_fn: DosFn.FWrite = undefined;
    var write_fn: DosFn.Write = undefined;

    fn isClosed(file: ?*dos.FileHandle) bool {
        const handle = file orelse return false;
        for (closed[0..count]) |one| {
            if (one == handle) return true;
        }
        return false;
    }

    fn open(db: *DosBase, name: [*:0]const u8, mode: i32) callconv(.c) ?*dos.FileHandle {
        const handle = open_fn(db, name, mode);
        // A new handle may have the address of one that was closed.
        for (closed[0..count]) |*one| {
            if (handle != null and one.* == handle) one.* = null;
        }
        return handle;
    }

    fn close(db: *DosBase, file: ?*dos.FileHandle) callconv(.c) bool {
        if (isClosed(file)) {
            stale += 1;
            return false;
        }
        if (count < closed.len) {
            closed[count] = file;
            count += 1;
        }
        return close_fn(db, file);
    }

    fn flush(db: *DosBase, file: ?*dos.FileHandle) callconv(.c) bool {
        if (isClosed(file)) {
            stale += 1;
            return false;
        }
        return flush_fn(db, file);
    }

    fn setvbuf(db: *DosBase, file: ?*dos.FileHandle, buffer: ?[*]u8, mode: i32, size: isize) callconv(.c) i32 {
        if (isClosed(file)) {
            stale += 1;
            return -1;
        }
        return setvbuf_fn(db, file, buffer, mode, size);
    }

    fn fwrite(db: *DosBase, file: ?*dos.FileHandle, bytes: [*]const u8, length: isize) callconv(.c) isize {
        if (isClosed(file)) {
            stale += 1;
            return -1;
        }
        return fwrite_fn(db, file, bytes, length);
    }

    fn write(db: *DosBase, file: ?*dos.FileHandle, bytes: [*]const u8, length: isize) callconv(.c) isize {
        if (isClosed(file)) {
            stale += 1;
            return -1;
        }
        return write_fn(db, file, bytes, length);
    }

    var unlocked: [32]?*dos.FileLock = @splat(null);
    var unlocked_count: usize = 0;
    var lock_fn: DosFn.Lock = undefined;
    var unlock_fn: DosFn.UnLock = undefined;
    var examine_fn: DosFn.Examine = undefined;
    var duplock_fn: DosFn.DupLock = undefined;

    fn isUnlocked(lock: ?*dos.FileLock) bool {
        const one = lock orelse return false;
        for (unlocked[0..unlocked_count]) |other| {
            if (other == one) return true;
        }
        return false;
    }

    /// A new lock may have the address of one that was given back.
    fn locked(lock: ?*dos.FileLock) ?*dos.FileLock {
        for (unlocked[0..unlocked_count]) |*one| {
            if (lock != null and one.* == lock) one.* = null;
        }
        return lock;
    }

    fn lockName(db: *DosBase, name: [*:0]const u8, mode: i32) callconv(.c) ?*dos.FileLock {
        return locked(lock_fn(db, name, mode));
    }

    fn unlock(db: *DosBase, lock: ?*dos.FileLock) callconv(.c) void {
        if (isUnlocked(lock)) {
            stale += 1;
            return;
        }
        if (lock != null and unlocked_count < unlocked.len) {
            unlocked[unlocked_count] = lock;
            unlocked_count += 1;
        }
        unlock_fn(db, lock);
    }

    fn examine(db: *DosBase, lock: ?*dos.FileLock, fib: *dos.FileInfoBlock) callconv(.c) bool {
        if (isUnlocked(lock)) {
            stale += 1;
            return false;
        }
        return examine_fn(db, lock, fib);
    }

    fn duplock(db: *DosBase, lock: ?*dos.FileLock) callconv(.c) ?*dos.FileLock {
        if (isUnlocked(lock)) {
            stale += 1;
            return null;
        }
        return locked(duplock_fn(db, lock));
    }

    fn start(rig: *Rig) void {
        const sys = hostSys();
        const lib = rig.dl.lib();
        closed = @splat(null);
        count = 0;
        stale = 0;
        unlocked = @splat(null);
        unlocked_count = 0;
        lock_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Lock, &lockName)));
        unlock_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.UnLock, &unlock)));
        examine_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Examine, &examine)));
        duplock_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.DupLock, &duplock)));
        open_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Open, &open)));
        close_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Close, &close)));
        flush_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Flush, &flush)));
        setvbuf_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.SetVBuf, &setvbuf)));
        fwrite_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.FWrite, &fwrite)));
        write_fn = @ptrCast(@alignCast(sys.SetFunction(lib, DosLVO.Write, &write)));
    }

    fn stop(rig: *Rig) void {
        const sys = hostSys();
        const lib = rig.dl.lib();
        _ = sys.SetFunction(lib, DosLVO.Lock, lock_fn);
        _ = sys.SetFunction(lib, DosLVO.UnLock, unlock_fn);
        _ = sys.SetFunction(lib, DosLVO.Examine, examine_fn);
        _ = sys.SetFunction(lib, DosLVO.DupLock, duplock_fn);
        _ = sys.SetFunction(lib, DosLVO.Open, open_fn);
        _ = sys.SetFunction(lib, DosLVO.Close, close_fn);
        _ = sys.SetFunction(lib, DosLVO.Flush, flush_fn);
        _ = sys.SetFunction(lib, DosLVO.SetVBuf, setvbuf_fn);
        _ = sys.SetFunction(lib, DosLVO.FWrite, fwrite_fn);
        _ = sys.SetFunction(lib, DosLVO.Write, write_fn);
    }
};

// --- descriptors and streams on one handle -------------------------------------

test "libc review: a second number of a freopen'ed standard stream's file goes with the file" {
    var rig: Rig = undefined;
    try rig.init();
    const output = try Output.open(&rig);
    const lb = output.lb;
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    _ = takeErrno(lb);
    Watch.start(&rig);

    // The file is the stream's to close. Number 1 borrows its handle,
    // and so does every number dup makes of it.
    try testing.expectEqual(stdout, lb.freopen("WORK:log", "w", stdout).?);
    const second = lb.libc_fcntl(1, libc.F_DUPFD, 10);
    try testing.expectEqual(@as(c_int, 10), second);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stdout));
    try expectFails(lb, libc.EBADF, lb.write(1, "x", 1));
    try expectFails(lb, libc.EBADF, lb.write(second, "x", 1));

    // The same when freopen closes the file.
    const stdin = lb.libc_stream(0).?;
    try testing.expectEqual(stdin, lb.freopen("WORK:log", "r", stdin).?);
    const third = lb.libc_fcntl(0, libc.F_DUPFD, 10);
    try testing.expectEqual(@as(c_int, 10), third);
    try testing.expectEqual(stdin, lb.freopen("WORK:out", "r", stdin).?);
    try expectFails(lb, libc.EBADF, lb.lseek(third, 0, libc.SEEK_CUR));

    // 2>&1 after the output was made a file: the error stream is on the
    // output's file, and lets go of it when the output closes it.
    try testing.expectEqual(stderr, lb.freopen("WORK:errors", "w", stderr).?);
    try testing.expectEqual(@as(c_int, 1), lb.dup2(2, 1));
    try testing.expect(lb.fputs("to both", stdout) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stderr));
    try testing.expectEqual(libc.EOF, lb.fputs("x", stdout));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try expectFails(lb, libc.EBADF, lb.write(1, "x", 1));
    try expectFile(&rig, "WORK:errors", "to both");

    try output.close(&rig);
    Watch.stop(&rig);
    try testing.expectEqual(@as(usize, 0), Watch.stale);
    try rig.deinit();
}

test "libc review: the library's close closes a freopen'ed stream's file once, with another standard stream on it" {
    var rig: Rig = undefined;
    try rig.init();
    const output = try Output.open(&rig);
    const lb = output.lb;
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    Watch.start(&rig);

    // The output made a file and the errors sent after it, both left
    // open: the error stream's bytes are written before the file goes.
    try testing.expectEqual(stdout, lb.freopen("WORK:log", "w", stdout).?);
    try testing.expectEqual(@as(c_int, 2), lb.dup2(1, 2));
    try testing.expect(lb.fputs("out ", stdout) >= 0);
    try testing.expect(lb.fputs("err", stderr) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stderr, null, libc._IOFBF, 0));
    try testing.expect(lb.fputs(" more", stderr) >= 0);
    try output.close(&rig);
    Watch.stop(&rig);
    try testing.expectEqual(@as(usize, 0), Watch.stale);
    try expectFile(&rig, "WORK:log", "out err more");
    try rig.deinit();
}

test "libc review: a stream fdopen made on a stream's own descriptor lets go of the handle when the stream closes it" {
    var rig: Rig = undefined;
    try rig.init();
    const output = try Output.open(&rig);
    const lb = output.lb;
    _ = takeErrno(lb);
    Watch.start(&rig);

    const f = lb.fopen("WORK:first", "w") orelse return error.NoStream;
    const fd = lb.dup(lb.fileno(f));
    try testing.expect(fd > 2);
    const g = lb.fdopen(fd, "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("one", g) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    // The handle went with `f`: `g` has none.
    try testing.expectEqual(libc.EOF, lb.fputs("x", g));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(g));
    try expectFile(&rig, "WORK:first", "one");

    // And when freopen closes it.
    const h = lb.fopen("WORK:second", "w") orelse return error.NoStream;
    const i = lb.fdopen(lb.fileno(h), "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("two", i) >= 0);
    try testing.expectEqual(h, lb.freopen("WORK:third", "w", h).?);
    try testing.expectEqual(libc.EOF, lb.fputs("x", i));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try expectFile(&rig, "WORK:second", "two");
    // Both left open: the library closes each once.
    try output.close(&rig);
    Watch.stop(&rig);
    try testing.expectEqual(@as(usize, 0), Watch.stale);
    try rig.deinit();
}

test "libc review: a second number of a DIR's descriptor goes with the directory's lock" {
    var rig: Rig = undefined;
    try rig.init();
    const output = try Output.open(&rig);
    const lb = output.lb;
    _ = takeErrno(lb);

    try testing.expectEqual(@as(c_int, 0), lb.mkdir("WORK:dir", 0o755));
    Watch.start(&rig);
    const dir = lb.opendir("WORK:dir") orelse return error.NoDirectory;
    const fd = lb.dirfd(dir);
    try testing.expect(fd >= 0);
    const second = lb.libc_fcntl(fd, libc.F_DUPFD, 10);
    try testing.expectEqual(@as(c_int, 10), second);
    var info: libc.stat = .{};
    try testing.expectEqual(@as(c_int, 0), lb.fstat(second, &info));
    // closedir gives the lock back: no number is left on it.
    try testing.expectEqual(@as(c_int, 0), lb.closedir(dir));
    try expectFails(lb, libc.EBADF, lb.fstat(fd, &info));
    try expectFails(lb, libc.EBADF, lb.fstat(second, &info));
    try expectFails(lb, libc.EBADF, lb.fchdir(second));
    Watch.stop(&rig);
    try testing.expectEqual(@as(usize, 0), Watch.stale);

    try output.close(&rig);
    try rig.deinit();
}

test "libc review: read and write of no bytes take a null buffer" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    _ = takeErrno(lb);

    const fd = lb.libc_open("WORK:none", libc.O_RDWR | libc.O_CREAT, 0o644);
    try testing.expect(fd >= 0);
    try testing.expectEqual(@as(isize, 3), lb.write(fd, "abc", 3));
    // Nothing asked, nothing looked at: C code probes a descriptor so.
    try testing.expectEqual(@as(isize, 0), lb.write(fd, null, 0));
    try testing.expectEqual(@as(isize, 0), lb.pwrite(fd, null, 0, 0));
    try testing.expectEqual(@as(libc.off_t, 0), lb.lseek(fd, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(isize, 0), lb.read(fd, null, 0));
    try testing.expectEqual(@as(isize, 0), lb.pread(fd, null, 0, 0));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    // Bytes asked of no buffer are refused, and the file is as it was.
    try expectFails(lb, libc.EFAULT, lb.read(fd, null, 1));
    try expectFails(lb, libc.EFAULT, lb.pread(fd, null, 1, 0));
    try expectFails(lb, libc.EFAULT, lb.write(fd, null, 1));
    try expectFails(lb, libc.EFAULT, lb.pwrite(fd, null, 1, 0));
    try testing.expectEqual(@as(c_int, 0), lb.close(fd));
    try expectFile(&rig, "WORK:none", "abc");

    try rig.deinit();
}

test "libc review: a socket is sent no bytes of a null buffer" {
    var rig: Rig = undefined;
    try rig.init();
    const kexec = @import("host_rom").exec;
    const made = kexec.InitResident(kexec.SysBase, &@import("bsdsocket_library").bsdsocket_library_tag, null) orelse return error.NoStack;
    const stack: *sdk.exec.Library = @ptrCast(@alignCast(made));
    const lb = rig.lb;
    _ = takeErrno(lb);

    const server = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    const client = lb.socket(libc.AF_INET, libc.SOCK_DGRAM, 0);
    try testing.expect(server >= 0 and client >= 0);
    var here: libc.sockaddr_in = .{ .sin_port = lb.htons(7300), .sin_addr = .{ .s_addr = lb.htonl(libc.INADDR_LOOPBACK) } };
    try testing.expectEqual(@as(c_int, 0), lb.bind(server, @ptrCast(&here), @sizeOf(libc.sockaddr_in)));

    // Five bytes of no buffer are not five bytes of the library's own
    // memory: the call is refused, and no datagram goes out.
    try expectFails(lb, libc.EFAULT, lb.sendto(client, null, 5, 0, @ptrCast(&here), @sizeOf(libc.sockaddr_in)));
    try testing.expectEqual(@as(c_int, 0), lb.connect(client, @ptrCast(&here), @sizeOf(libc.sockaddr_in)));
    try expectFails(lb, libc.EFAULT, lb.send(client, null, 5, 0));
    try expectFails(lb, libc.EFAULT, lb.write(client, null, 5));
    try expectFails(lb, libc.EFAULT, lb.read(server, null, 5));
    var buffer: [16]u8 = undefined;
    try expectFails(lb, libc.EAGAIN, lb.recv(server, &buffer, buffer.len, libc.MSG_DONTWAIT));

    // No bytes of no buffer is an empty datagram, as it was.
    try testing.expectEqual(@as(libc.ssize_t, 0), lb.send(client, null, 0, 0));
    try testing.expectEqual(@as(libc.ssize_t, 0), lb.recv(server, &buffer, buffer.len, libc.MSG_DONTWAIT));
    try testing.expectEqual(@as(libc.ssize_t, 0), lb.write(client, null, 0));
    try testing.expectEqual(@as(libc.ssize_t, 0), lb.read(server, null, 0));
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));

    try testing.expectEqual(@as(c_int, 0), lb.close(client));
    try testing.expectEqual(@as(c_int, 0), lb.close(server));
    _ = kexec.SysBase.iface().RemLibrary(stack);
    try rig.deinit();
}
