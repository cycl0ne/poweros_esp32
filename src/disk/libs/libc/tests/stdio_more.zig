// SPDX-License-Identifier: MIT
//! Host tests of what libc.library 1.1 added to `stdio/`, through the
//! jump table: `fopen`'s "x", a stream moved past its file's end,
//! `freopen` on a stream of `fopen` and on a standard one, the temporary
//! files and their names, `setbuf`, and `fgetpos` with `fsetpos`.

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

fn putFile(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
    const written = rig.dl.Write(file, bytes.ptr, @intCast(bytes.len));
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqual(@as(isize, @intCast(bytes.len)), written);
}

fn expectFile(rig: *Rig, name: [*:0]const u8, want: []const u8) !void {
    const file = rig.dl.Open(name, dos.MODE_OLDFILE) orelse return error.NoFile;
    var buffer: [1024]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expect(count >= 0);
    try testing.expectEqualSlices(u8, want, buffer[0..@intCast(count)]);
}

/// Whether anything of that name is there.
fn exists(rig: *Rig, name: [*:0]const u8) bool {
    // A file a stream has for itself cannot be locked, and is there.
    const lock = rig.dl.Lock(name, dos.SHARED_LOCK) orelse return rig.dl.IoErr() == dos.ERROR_OBJECT_IN_USE;
    rig.dl.UnLock(lock);
    return true;
}

fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

/// `T:` made a folder of the RAM disk: the rig has none.
fn makeT(rig: *Rig) !void {
    const folder = rig.dl.CreateDir("WORK:T") orelse return error.NoFolder;
    rig.dl.UnLock(folder);
    try testing.expect(rig.dl.AssignLate("T", "WORK:T"));
}

test "libc: fopen with \"x\" makes a file only where there is none" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const made = lb.fopen("WORK:new", "wx") orelse return error.NoStream;
    try testing.expect(lb.fputs("made", made) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(made));
    // It is there now: no mode with "x" opens it, and it stays as it is.
    for ([_][*:0]const u8{ "wx", "w+x", "wbx", "wxb", "wx+", "w+bx", "wb+x", "wxb+" }) |mode| {
        _ = takeErrno(lb);
        try testing.expect(lb.fopen("WORK:new", mode) == null);
        try testing.expectEqual(libc.EEXIST, takeErrno(lb));
    }
    try expectFile(&rig, "WORK:new", "made");
    // A directory of that name counts as well.
    const folder = rig.dl.CreateDir("WORK:folder") orelse return error.NoFolder;
    rig.dl.UnLock(folder);
    try testing.expect(lb.fopen("WORK:folder", "wx") == null);
    try testing.expectEqual(libc.EEXIST, takeErrno(lb));
    // Every spelling opens a file that is not there, for both ways with "+".
    const both = lb.fopen("WORK:other", "w+bx") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 'a'), lb.fputc('a', both));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(both, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 'a'), lb.fgetc(both));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(both));
    // "x" belongs to "w" alone.
    for ([_][*:0]const u8{ "rx", "ax", "r+x", "a+x", "x", "wxx" }) |mode| {
        try testing.expect(lb.fopen("WORK:fresh", mode) == null);
        try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    }
    try testing.expect(!exists(&rig, "WORK:fresh"));
    try rig.deinit();
}

test "libc: a stream that may be written is moved past its file's end, and the gap reads as zeros" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const f = lb.fopen("WORK:sparse", "w+") orelse return error.NoStream;
    try testing.expect(lb.fputs("abc", f) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 10, libc.SEEK_SET));
    try testing.expectEqual(@as(c_long, 10), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 'Z'), lb.fputc('Z', f));
    // From the end, and from where the stream is.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 2, libc.SEEK_END));
    try testing.expectEqual(@as(c_long, 13), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 'Y'), lb.fputc('Y', f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 16, libc.SEEK_CUR));
    try testing.expectEqual(@as(c_long, 16), lb.ftell(f));
    try testing.expectEqual(@as(c_int, 'X'), lb.fputc('X', f));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try expectFile(&rig, "WORK:sparse", "abc\x00\x00\x00\x00\x00\x00\x00Z\x00\x00Y\x00\x00X");

    // A stream that may only be read stays where it is.
    const r = lb.fopen("WORK:sparse", "r") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.fseek(r, 3, libc.SEEK_SET));
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.fseek(r, 18, libc.SEEK_SET));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.fseek(r, 1, libc.SEEK_END));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_long, 3), lb.ftell(r));
    // The end itself is a place like any other.
    try testing.expectEqual(@as(c_int, 0), lb.fseek(r, 17, libc.SEEK_SET));
    try testing.expectEqual(libc.EOF, lb.fgetc(r));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(r));
    // A place before the start is none, on a stream that may be written too.
    const w = lb.fopen("WORK:sparse", "r+") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, -1), lb.fseek(w, -1, libc.SEEK_SET));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.fseek(w, -18, libc.SEEK_END));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_long, 0), lb.ftell(w));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(w));
    try expectFile(&rig, "WORK:sparse", "abc\x00\x00\x00\x00\x00\x00\x00Z\x00\x00Y\x00\x00X");
    try rig.deinit();
}

test "libc: freopen puts another file under the same stream, and closes the stream when it cannot" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try putFile(&rig, "WORK:second", "second file");
    const f = lb.fopen("WORK:first", "w") orelse return error.NoStream;
    try testing.expect(lb.fputs("first file", f) >= 0);
    lb.libc_errno().* = 0;

    // The same FILE, now reading the other file from its start.
    const again = lb.freopen("WORK:second", "r", f) orelse return error.NoStream;
    try testing.expectEqual(f, again);
    try testing.expectEqual(@as(c_int, 0), lb.libc_errno().*);
    var buffer: [32]u8 = undefined;
    try testing.expectEqualStrings("second file", std.mem.span(lb.fgets(&buffer, buffer.len, f).?));
    // It was opened for reading: a write is refused.
    try testing.expectEqual(libc.EOF, lb.fputc('x', f));
    // The first file was written out and closed: nothing holds it.
    try expectFile(&rig, "WORK:first", "first file");
    try putFile(&rig, "WORK:first", "made anew");

    // The end mark and the bytes pushed back do not outlive the old file.
    try testing.expectEqual(libc.EOF, lb.fgetc(f));
    try testing.expect(lb.feof(f) != 0);
    try testing.expectEqual(@as(c_int, 'q'), lb.ungetc('q', f));
    try testing.expectEqual(f, lb.freopen("WORK:first", "r+", f).?);
    try testing.expectEqual(@as(c_int, 0), lb.feof(f));
    try testing.expectEqual(@as(c_int, 0), lb.ferror(f));
    try testing.expectEqual(@as(c_int, 'm'), lb.fgetc(f));

    // A null name: the file the stream has, by another mode.
    // (dos names a file by its volume, and the rig's RAM disk is known
    // by its device alone: the volume's name is made to lead there.)
    try testing.expect(rig.dl.AssignLate("Ram Disk", "WORK:"));
    try testing.expectEqual(f, lb.freopen(null, "w", f).?);
    try testing.expect(lb.fputs("emptied", f) >= 0);
    try testing.expectEqual(f, lb.freopen(null, "r", f).?);
    try testing.expectEqualStrings("emptied", std.mem.span(lb.fgets(&buffer, buffer.len, f).?));
    try testing.expectEqual(f, lb.freopen(null, "a", f).?);
    try testing.expect(lb.fputs(", added to", f) >= 0);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try expectFile(&rig, "WORK:first", "emptied, added to");

    // A file that is not there: null, and the stream is closed and gone.
    const g = lb.fopen("WORK:first", "r") orelse return error.NoStream;
    _ = takeErrno(lb);
    try testing.expect(lb.freopen("WORK:missing", "r", g) == null);
    try testing.expectEqual(libc.ENOENT, takeErrno(lb));
    try testing.expectEqual(libc.EOF, lb.fclose(g));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    // Nothing holds the file it had.
    try putFile(&rig, "WORK:first", "free again");
    // A mode that is none closes the stream as well.
    const h = lb.fopen("WORK:first", "r") orelse return error.NoStream;
    try testing.expect(lb.freopen("WORK:second", "rw", h) == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(libc.EOF, lb.fclose(h));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try putFile(&rig, "WORK:first", "and again");
    // "x" is fopen's: a name that is there is refused.
    const i = lb.fopen("WORK:first", "r") orelse return error.NoStream;
    try testing.expect(lb.freopen("WORK:second", "wx", i) == null);
    try testing.expectEqual(libc.EEXIST, takeErrno(lb));
    try expectFile(&rig, "WORK:second", "second file");
    // What is no stream of the opener's is not touched.
    var stranger: [64]u8 align(8) = @splat(0);
    try testing.expect(lb.freopen("WORK:second", "r", @ptrCast(&stranger)) == null);
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try rig.deinit();
}

test "libc: freopen makes a standard stream a file, which the library closes" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    const out = dl.Open("WORK:out", dos.MODE_READWRITE) orelse return error.NoFile;
    rig.proc.cos = out;
    const lb = try rig.open();
    const stdout = lb.libc_stream(1).?;
    const stderr = lb.libc_stream(2).?;
    try testing.expect(lb.fputs("to the console\n", stdout) >= 0);

    try testing.expectEqual(stdout, lb.freopen("WORK:log", "a", stdout).?);
    // What the stream held went to the process's handle, which is still
    // open and still the process's output.
    try expectFile(&rig, "WORK:out", "to the console\n");
    try testing.expectEqual(out, dl.Output().?);
    try testing.expectEqual(stdout, lb.libc_stream(1).?);
    try testing.expect(lb.puts("to the log") >= 0);
    try testing.expectEqual(@as(c_int, '!'), lb.putchar('!'));
    try testing.expectEqual(@as(c_int, 0), lb.fflush(stdout));
    try expectFile(&rig, "WORK:log", "to the log\n!");
    // The process's handle is written to by dos as before.
    try testing.expectEqual(@as(isize, 5), dl.Write(out, "plain", 5));

    // The error stream on a file still holds nothing back.
    try testing.expectEqual(stderr, lb.freopen("WORK:errors", "a", stderr).?);
    try testing.expect(lb.fputs("at once", stderr) >= 0);
    try expectFile(&rig, "WORK:errors", "at once");

    // A buffer of the program's is taken for the file now: it is the
    // library's own handle.
    var mine: [64]u8 = @splat('#');
    try testing.expectEqual(@as(c_int, 0), lb.setvbuf(stdout, &mine, libc._IOFBF, mine.len));
    try testing.expect(lb.fputs("held", stdout) >= 0);
    try testing.expectEqualStrings("held#", mine[0..5]);

    // fclose closes the file, and the stream can be opened once more.
    try testing.expectEqual(@as(c_int, 0), lb.fclose(stdout));
    try expectFile(&rig, "WORK:log", "to the log\n!held");
    try putFile(&rig, "WORK:log", "nobody holds it");
    try testing.expectEqual(libc.EOF, lb.fputc('x', stdout));
    try testing.expectEqual(stdout, lb.freopen("WORK:log2", "w", stdout).?);
    try testing.expect(lb.fputs("left open", stdout) >= 0);
    // A null name on a stream that was closed has no file to name.
    const stdin = lb.libc_stream(0).?;
    _ = lb.fclose(stdin);
    _ = takeErrno(lb);
    try testing.expect(lb.freopen(null, "r", stdin) == null);
    try testing.expectEqual(libc.EBADF, takeErrno(lb));

    // Closing the library writes the files out and closes them; the
    // process's handle stays open.
    hostSys().CloseLibrary(lb.lib());
    try expectFile(&rig, "WORK:log2", "left open");
    try expectFile(&rig, "WORK:errors", "at once");
    try putFile(&rig, "WORK:log2", "free");
    try putFile(&rig, "WORK:errors", "free");
    try testing.expectEqual(@as(isize, 1), dl.Write(out, ".", 1));
    rig.proc.cos = null;
    try testing.expect(dl.Close(out));
    try expectFile(&rig, "WORK:out", "to the console\nplain.");
    try rig.deinit();
}

test "libc: tmpnam makes names no file has, and tmpfile a file that goes with its stream" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    // Without T: there is no name to be had... the name is made, and
    // the file is not.
    _ = takeErrno(lb);
    try testing.expect(lb.tmpfile() == null);
    try testing.expect(takeErrno(lb) != 0);
    try makeT(&rig);

    var first: [libc.L_tmpnam]u8 = @splat('#');
    const name = lb.tmpnam(&first) orelse return error.NoName;
    try testing.expectEqual(@intFromPtr(&first), @intFromPtr(name));
    try testing.expect(std.mem.startsWith(u8, std.mem.span(name), "T:tmp"));
    try testing.expect(std.mem.len(name) < libc.L_tmpnam);
    try testing.expect(!exists(&rig, name));
    // The base's own buffer, the same on every call and another name.
    const own = lb.tmpnam(null) orelse return error.NoName;
    try testing.expect(!std.mem.eql(u8, std.mem.span(own), std.mem.span(name)));
    var kept: [libc.L_tmpnam]u8 = undefined;
    @memcpy(kept[0 .. std.mem.len(own) + 1], own[0 .. std.mem.len(own) + 1]);
    try testing.expectEqual(own, lb.tmpnam(null).?);
    try testing.expect(!std.mem.eql(u8, std.mem.span(own), std.mem.span(@as([*:0]u8, @ptrCast(&kept)))));
    // A name can be used as it is.
    const made = lb.fopen(name, "wx") orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.fclose(made));
    try testing.expectEqual(@as(c_int, 0), lb.remove(name));

    // A name that is taken is passed over: the next one's file is made
    // here first.
    var next: [libc.L_tmpnam]u8 = undefined;
    const last = std.mem.span(lb.tmpnam(&next).?);
    const dot = std.mem.lastIndexOfScalar(u8, last, '.').?;
    const serial = try std.fmt.parseInt(u32, last[dot + 1 ..], 16);
    var taken: [libc.L_tmpnam]u8 = undefined;
    const taken_name = try std.fmt.bufPrintZ(&taken, "{s}.{x}", .{ last[0..dot], serial + 1 });
    try putFile(&rig, taken_name, "in the way");
    const after = std.mem.span(lb.tmpnam(&next).?);
    var want: [libc.L_tmpnam]u8 = undefined;
    try testing.expectEqualStrings(try std.fmt.bufPrint(&want, "{s}.{x}", .{ last[0..dot], serial + 2 }), after);

    // tmpfile: there while its stream is open, written and read back,
    // and gone with fclose.
    const temp = lb.tmpfile() orelse return error.NoStream;
    var temp_name: [libc.L_tmpnam]u8 = undefined;
    const temp_text = try std.fmt.bufPrintZ(&temp_name, "{s}.{x}", .{ last[0..dot], serial + 3 });
    try testing.expect(exists(&rig, temp_text));
    try testing.expect(lb.fputs("kept for a while", temp) >= 0);
    lb.rewind(temp);
    var buffer: [32]u8 = undefined;
    try testing.expectEqualStrings("kept for a while", std.mem.span(lb.fgets(&buffer, buffer.len, temp).?));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(temp));
    try testing.expect(!exists(&rig, temp_text));

    // Two at once, closed the first first; and one freopen takes over.
    const a = lb.tmpfile() orelse return error.NoStream;
    const b = lb.tmpfile() orelse return error.NoStream;
    const a_name = try std.fmt.bufPrintZ(&temp_name, "{s}.{x}", .{ last[0..dot], serial + 4 });
    var b_buffer: [libc.L_tmpnam]u8 = undefined;
    const b_name = try std.fmt.bufPrintZ(&b_buffer, "{s}.{x}", .{ last[0..dot], serial + 5 });
    try testing.expect(exists(&rig, a_name) and exists(&rig, b_name));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(a));
    try testing.expect(!exists(&rig, a_name) and exists(&rig, b_name));
    try putFile(&rig, "WORK:plain", "plain");
    try testing.expectEqual(b, lb.freopen("WORK:plain", "r", b).?);
    try testing.expect(!exists(&rig, b_name));
    try testing.expectEqual(@as(c_int, 0), lb.fclose(b));
    try testing.expect(exists(&rig, "WORK:plain"));

    try rig.deinit();
}

test "libc: a file of tmpfile that a program left open goes when the library is closed" {
    var rig: Rig = undefined;
    try rig.init();
    try makeT(&rig);
    const lb = try rig.open();
    const left = lb.tmpfile() orelse return error.NoStream;
    try testing.expect(lb.fputs("never closed", left) >= 0);
    const second = lb.tmpfile() orelse return error.NoStream;
    try testing.expectEqual(@as(c_int, 0), lb.fclose(second));
    const third = lb.tmpfile() orelse return error.NoStream;
    try testing.expect(lb.fputs("nor this", third) >= 0);
    // The opener's names are counted from 1: these are its first and third.
    var buffer: [libc.L_tmpnam]u8 = undefined;
    const pattern = std.mem.span(lb.tmpnam(&buffer).?);
    const dot = std.mem.lastIndexOfScalar(u8, pattern, '.').?;
    try testing.expectEqualStrings("4", pattern[dot + 1 ..]);
    var first_name: [libc.L_tmpnam]u8 = undefined;
    var third_name: [libc.L_tmpnam]u8 = undefined;
    const first_text = try std.fmt.bufPrintZ(&first_name, "{s}.1", .{pattern[0..dot]});
    const third_text = try std.fmt.bufPrintZ(&third_name, "{s}.3", .{pattern[0..dot]});
    try testing.expect(exists(&rig, first_text) and exists(&rig, third_text));
    hostSys().CloseLibrary(lb.lib());
    try testing.expect(!exists(&rig, first_text) and !exists(&rig, third_text));
    try rig.deinit();
}

test "libc: setbuf gives a stream a buffer or none, fgetpos and fsetpos note a place and go back to it" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var mine: [libc.BUFSIZ]u8 = @splat('#');
    const f = lb.fopen("WORK:buffered", "a+") orelse return error.NoStream;
    lb.setbuf(f, &mine);
    try testing.expect(lb.fputs("in my buffer", f) >= 0);
    try testing.expectEqualStrings("in my buffer#", mine[0..13]);
    try expectFile(&rig, "WORK:buffered", "");
    try testing.expectEqual(@as(c_int, 0), lb.fflush(f));
    // No buffer: every write is in the file when the call is back.
    lb.setbuf(f, null);
    try testing.expect(lb.fputs(", then none", f) >= 0);
    try expectFile(&rig, "WORK:buffered", "in my buffer, then none");

    var start: libc.fpos_t = .{};
    var middle: libc.fpos_t = .{};
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 0, libc.SEEK_SET));
    try testing.expectEqual(@as(c_int, 0), lb.fgetpos(f, &start));
    try testing.expectEqual(@as(c_int, 'i'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 'n'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, ' '), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fgetpos(f, &middle));
    try testing.expectEqual(@as(c_int, 'm'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fseek(f, 0, libc.SEEK_END));
    try testing.expectEqual(libc.EOF, lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fsetpos(f, &middle));
    try testing.expectEqual(@as(c_int, 0), lb.feof(f));
    try testing.expectEqual(@as(c_int, 'm'), lb.fgetc(f));
    try testing.expectEqual(@as(c_int, 0), lb.fsetpos(f, &start));
    try testing.expectEqual(@as(c_int, 'i'), lb.fgetc(f));
    // A byte pushed back is a byte less in the place noted.
    try testing.expectEqual(@as(c_int, 'i'), lb.ungetc('i', f));
    var pushed: libc.fpos_t = .{ .place = 99 };
    try testing.expectEqual(@as(c_int, 0), lb.fgetpos(f, &pushed));
    try testing.expectEqual(start.place, pushed.place);
    // A stream without a handle has no place: the note is left alone.
    const closed = lb.libc_stream(0).?;
    _ = lb.fclose(closed);
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.fgetpos(closed, &pushed));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));
    try testing.expectEqual(start.place, pushed.place);
    try testing.expectEqual(@as(c_int, -1), lb.fsetpos(closed, &start));
    try testing.expectEqual(libc.EBADF, takeErrno(lb));

    // A stream has no lock: the three calls are there and do nothing.
    lb.flockfile(f);
    try testing.expectEqual(@as(c_int, 0), lb.ftrylockfile(f));
    lb.funlockfile(f);
    lb.funlockfile(f);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try rig.deinit();
}
