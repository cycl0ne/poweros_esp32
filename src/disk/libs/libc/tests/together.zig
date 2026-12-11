// SPDX-License-Identifier: MIT
//! Host tests of what libc.library's areas do together: a stream that
//! `freopen` puts on another file and the descriptors on it, and a name
//! `freopen` takes when the program has POSIX's paths.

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

test "libc: freopen takes a stream's descriptors along - a standard stream's number follows it, one of fileno or fdopen is closed" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cos = out;
    const lb = try rig.open();
    const stdout = lb.libc_stream(1).?;
    _ = takeErrno(lb);

    // Number 1 is the process's output, and after freopen the file.
    try testing.expectEqual(@as(libc.ssize_t, 2), lb.write(1, "a\n", 2));
    try testing.expectEqual(stdout, lb.freopen("WORK:log", "a", stdout).?);
    try testing.expectEqual(@as(c_int, 1), lb.fileno(stdout));
    try testing.expect(lb.fputs("printf ", stdout) >= 0);
    try testing.expectEqual(@as(libc.ssize_t, 5), lb.write(1, "write", 5));
    try testing.expectEqual(@as(c_int, 0), lb.fflush(stdout));
    try expectFile(&rig, "WORK:log", "printf write");
    try expectFile(&rig, "WORK:out", "a\n");
    // Once more: the number leaves the first file with the stream.
    try testing.expectEqual(stdout, lb.freopen("WORK:log2", "a", stdout).?);
    try testing.expectEqual(@as(libc.ssize_t, 1), lb.write(1, "x", 1));
    try expectFile(&rig, "WORK:log2", "x");
    // The number closed closes the stream's file.
    try testing.expectEqual(@as(c_int, 0), lb.close(1));
    try testing.expectEqual(libc.EOF, lb.fputc('x', stdout));
    _ = takeErrno(lb);
    try expectFails(lb, libc.EBADF, lb.write(1, "x", 1));

    // A descriptor fileno made on a stream's handle goes with the handle.
    const f = lb.fopen("WORK:first", "w") orelse return error.NoStream;
    const borrowed = lb.fileno(f);
    try testing.expect(borrowed >= 0);
    try testing.expectEqual(f, lb.freopen("WORK:second", "w", f).?);
    try expectFails(lb, libc.EBADF, lb.write(borrowed, "x", 1));
    const again = lb.fileno(f);
    try testing.expect(again >= 0);
    try testing.expectEqual(@as(libc.ssize_t, 1), lb.write(again, "y", 1));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try expectFails(lb, libc.EBADF, lb.write(again, "x", 1));
    try expectFile(&rig, "WORK:second", "y");
    try expectFile(&rig, "WORK:first", "");

    // A stream fdopen made closes its descriptor, and is a stream of
    // fopen's from then on.
    const made = lb.libc_open("WORK:third", libc.O_WRONLY | libc.O_CREAT, 0o644);
    try testing.expect(made >= 0);
    const g = lb.fdopen(made, "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("3", g) >= 0);
    try testing.expectEqual(g, lb.freopen("WORK:fourth", "w", g).?);
    try expectFails(lb, libc.EBADF, lb.close(made));
    try testing.expect(lb.fputs("4", g) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(g));
    try expectFile(&rig, "WORK:third", "3");
    try expectFile(&rig, "WORK:fourth", "4");

    hostSys().CloseLibrary(lb.lib());
    rig.proc.cos = null;
    try testing.expect(dl.Close(out));
    try rig.deinit();
}

test "libc: freopen takes a POSIX path when the program has those" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    _ = takeErrno(lb);
    const f = lb.fopen("WORK:plain", "w") orelse return error.NoStream;
    _ = lb.libc_posix_paths(1);
    try testing.expectEqual(f, lb.freopen("/WORK/./dir/../named", "w", f).?);
    try testing.expect(lb.fputs("by a path", f) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    _ = lb.libc_posix_paths(0);
    try expectFile(&rig, "WORK:named", "by a path");
    try rig.deinit();
}
