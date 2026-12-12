// SPDX-License-Identifier: MIT
//! Host tests of what libc.library 1.1 added to `stdlib.h`, through the
//! jump table: the variables a program sets and takes away, and what is
//! left of them when it ends; blocks at an address of the caller's
//! choosing; the handlers of `quick_exit`; and `system`, as far as a
//! host without a shell goes.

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

fn takeErrno(lb: *LibCBase) c_int {
    const code = lb.libc_errno().*;
    lb.libc_errno().* = 0;
    return code;
}

const local = dos.LV_VAR | dos.GVF_LOCAL_ONLY;

/// The process's own variable, as dos has it; null for none.
fn localVar(rig: *Rig, name: [*:0]const u8) ?[]const u8 {
    const found = rig.dl.FindVar(name, dos.LV_VAR) orelse return null;
    return found.value[0..found.len];
}

fn expectVar(lb: *LibCBase, name: [*:0]const u8, want: ?[]const u8) !void {
    const got = lb.getenv(name);
    if (want) |text| {
        try testing.expect(got != null);
        try testing.expectEqualStrings(text, std.mem.span(got.?));
    } else {
        try testing.expect(got == null);
    }
}

test "libc: setenv, unsetenv and putenv change the process's variables, and getenv follows" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqual(@as(c_int, 0), lb.setenv("editor", "ed", 1));
    try expectVar(lb, "editor", "ed");
    try testing.expectEqualStrings("ed", localVar(&rig, "editor").?);
    // Not overwritten unless asked to be.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("editor", "vi", 0));
    try expectVar(lb, "editor", "ed");
    try testing.expectEqual(@as(c_int, 0), lb.setenv("editor", "vi", 1));
    try expectVar(lb, "editor", "vi");
    // dos knows no case in a name, and neither do these.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("EDITOR", "emacs", 0));
    try expectVar(lb, "editor", "vi");
    try testing.expectEqual(@as(c_int, 0), lb.setenv("Editor", "emacs", 1));
    try expectVar(lb, "editor", "emacs");
    // An empty value is a value.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("empty", "", 1));
    try expectVar(lb, "empty", "");
    try testing.expectEqual(@as(c_int, 0), lb.setenv("empty", "now full", 0));
    try expectVar(lb, "empty", "");

    try testing.expectEqual(@as(c_int, 0), lb.unsetenv("editor"));
    try expectVar(lb, "editor", null);
    try testing.expect(localVar(&rig, "editor") == null);
    // One that was never there is taken away just as well.
    try testing.expectEqual(@as(c_int, 0), lb.unsetenv("never"));
    try expectVar(lb, "never", null);
    // And comes back by setenv, also without overwrite.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("editor", "back", 0));
    try expectVar(lb, "editor", "back");

    var text = "shell=PowerShell".*;
    try testing.expectEqual(@as(c_int, 0), lb.putenv(&text));
    try expectVar(lb, "shell", "PowerShell");
    // The text is not the variable: writing into it changes nothing.
    text[6] = 'X';
    try expectVar(lb, "shell", "PowerShell");
    var equals = "path=a=b=c".*;
    try testing.expectEqual(@as(c_int, 0), lb.putenv(&equals));
    try expectVar(lb, "path", "a=b=c");
    var hollow = "hollow=".*;
    try testing.expectEqual(@as(c_int, 0), lb.putenv(&hollow));
    try expectVar(lb, "hollow", "");
    // A name alone takes the variable away.
    var bare = "shell".*;
    try testing.expectEqual(@as(c_int, 0), lb.putenv(&bare));
    try expectVar(lb, "shell", null);

    // Names that are none.
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.setenv("", "x", 1));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.setenv("a=b", "x", 1));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.unsetenv(""));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expectEqual(@as(c_int, -1), lb.unsetenv("a=b"));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    var no_name = "=value".*;
    try testing.expectEqual(@as(c_int, -1), lb.putenv(&no_name));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    var nothing = "".*;
    try testing.expectEqual(@as(c_int, -1), lb.putenv(&nothing));
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try rig.deinit();
}

test "libc: a variable of ENV: is hidden by unsetenv and left in ENV:, and overwrite 0 sees it" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expect(rig.dl.AssignLate("ENV", "WORK:ENV"));
    try testing.expect(rig.dl.SetVar("global", "of ENV:", -1, dos.GVF_GLOBAL_ONLY));
    try expectVar(lb, "global", "of ENV:");
    // It is there: setenv without overwrite leaves it.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("global", "mine", 0));
    try expectVar(lb, "global", "of ENV:");
    try testing.expect(localVar(&rig, "global") == null);
    // With overwrite the process's own stands in front of it.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("global", "mine", 1));
    try expectVar(lb, "global", "mine");
    // Taken away, the program sees neither; ENV: still has its file.
    try testing.expectEqual(@as(c_int, 0), lb.unsetenv("GLOBAL"));
    try expectVar(lb, "global", null);
    var buffer: [32]u8 = undefined;
    try testing.expectEqual(@as(isize, 7), rig.dl.GetVar("global", &buffer, buffer.len, dos.GVF_GLOBAL_ONLY));
    // setenv brings the name back, overwrite or not: it is not there.
    try testing.expectEqual(@as(c_int, 0), lb.setenv("global", "back", 0));
    try expectVar(lb, "global", "back");
    try rig.deinit();
}

test "libc: closing the library puts the process's variables back as they were" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    try testing.expect(dl.SetVar("kept", "the shell's own", -1, local));
    try testing.expect(dl.SetVar("gone", "to be taken away", -1, local));
    try testing.expect(dl.SetVar("lines", "one\ntwo\x00three", 13, local | dos.GVF_BINARY_VAR));
    try testing.expect(dl.SetVar("untouched", "as it is", -1, local));

    const lb = try rig.open();
    try testing.expectEqual(@as(c_int, 0), lb.setenv("kept", "the program's", 1));
    try testing.expectEqual(@as(c_int, 0), lb.setenv("kept", "changed twice", 1));
    try testing.expectEqual(@as(c_int, 0), lb.setenv("new", "made by the program", 1));
    try testing.expectEqual(@as(c_int, 0), lb.unsetenv("gone"));
    try testing.expectEqual(@as(c_int, 0), lb.setenv("lines", "flat", 1));
    try testing.expectEqual(@as(c_int, 0), lb.unsetenv("never there"));
    var text = "put=by putenv".*;
    try testing.expectEqual(@as(c_int, 0), lb.putenv(&text));
    // While the program runs the process has what it set: a command it
    // starts is handed these.
    try testing.expectEqualStrings("changed twice", localVar(&rig, "kept").?);
    try testing.expectEqualStrings("made by the program", localVar(&rig, "new").?);
    try testing.expectEqualStrings("by putenv", localVar(&rig, "put").?);
    try testing.expect(localVar(&rig, "gone") == null);

    hostSys().CloseLibrary(lb.lib());
    try testing.expectEqualStrings("the shell's own", localVar(&rig, "kept").?);
    try testing.expectEqualStrings("to be taken away", localVar(&rig, "gone").?);
    try testing.expectEqualSlices(u8, "one\ntwo\x00three", localVar(&rig, "lines").?);
    try testing.expect(@as(u32, dl.FindVar("lines", dos.LV_VAR).?.flags) & dos.GVF_BINARY_VAR != 0);
    try testing.expectEqualStrings("as it is", localVar(&rig, "untouched").?);
    try testing.expect(localVar(&rig, "new") == null);
    try testing.expect(localVar(&rig, "put") == null);
    try testing.expect(localVar(&rig, "never there") == null);
    for ([_][*:0]const u8{ "kept", "gone", "lines", "untouched" }) |name| try testing.expect(dl.DeleteVar(name, local));
    try rig.deinit();
}

test "libc: aligned_alloc and posix_memalign answer blocks at the address asked for, which free and realloc take" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var blocks: [9]?*anyopaque = @splat(null);
    for (&blocks, 0..) |*block, power| {
        const alignment = @as(usize, 8) << @intCast(power);
        const size = 24 + power * 7;
        block.* = lb.aligned_alloc(alignment, size) orelse return error.NoMemory;
        try testing.expectEqual(@as(usize, 0), @intFromPtr(block.*) % alignment);
        const bytes: [*]u8 = @ptrCast(block.*);
        @memset(bytes[0..size], @intCast(0x40 + power));
    }
    // Each still holds what was written into it: none lies in another.
    for (blocks, 0..) |block, power| {
        const bytes: [*]u8 = @ptrCast(block.?);
        for (bytes[0 .. 24 + power * 7]) |byte| try testing.expectEqual(@as(u8, @intCast(0x40 + power)), byte);
    }
    // realloc keeps the bytes; the new block is malloc's.
    const grown: [*]u8 = @ptrCast(lb.realloc(blocks[6], 600) orelse return error.NoMemory);
    for (grown[0 .. 24 + 6 * 7]) |byte| try testing.expectEqual(@as(u8, 0x46), byte);
    blocks[6] = grown;
    const shrunk = lb.realloc(blocks[7], 8) orelse return error.NoMemory;
    try testing.expectEqual(blocks[7].?, shrunk);
    for (blocks) |block| lb.free(block);

    _ = takeErrno(lb);
    try testing.expect(lb.aligned_alloc(0, 16) == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expect(lb.aligned_alloc(24, 16) == null);
    try testing.expectEqual(libc.EINVAL, takeErrno(lb));
    try testing.expect(lb.aligned_alloc(64, std.math.maxInt(usize) - 8) == null);
    try testing.expectEqual(libc.ENOMEM, takeErrno(lb));
    // Small alignments are malloc's own.
    const small = lb.aligned_alloc(1, 5) orelse return error.NoMemory;
    try testing.expectEqual(@as(usize, 0), @intFromPtr(small) % 16);
    lb.free(small);

    var block: ?*anyopaque = @ptrFromInt(0x1234);
    try testing.expectEqual(libc.EINVAL, lb.posix_memalign(&block, 3, 16));
    try testing.expectEqual(libc.EINVAL, lb.posix_memalign(&block, 4, 16));
    try testing.expectEqual(libc.EINVAL, lb.posix_memalign(&block, 24, 16));
    try testing.expectEqual(libc.EINVAL, lb.posix_memalign(&block, 0, 16));
    try testing.expectEqual(libc.ENOMEM, lb.posix_memalign(&block, 64, std.math.maxInt(usize) - 8));
    try testing.expectEqual(@as(usize, 0x1234), @intFromPtr(block));
    // The number is the answer; errno is not the call's.
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expectEqual(@as(c_int, 0), lb.posix_memalign(&block, 256, 100));
    try testing.expectEqual(@as(usize, 0), @intFromPtr(block) % 256);
    lb.free(block);
    try testing.expectEqual(@as(c_int, 0), lb.posix_memalign(&block, 8, 1));
    lb.free(block);
    // What a program leaves out goes with the heap.
    _ = lb.aligned_alloc(1024, 3000) orelse return error.NoMemory;
    try rig.deinit();
}

const Quick = struct {
    var order: [8]u8 = @splat(0);
    var count: usize = 0;
    var lb: *LibCBase = undefined;

    fn note(letter: u8) void {
        order[count] = letter;
        count += 1;
    }
    fn a() callconv(.c) void {
        note('a');
    }
    fn b() callconv(.c) void {
        note('b');
        // One kept while the others run is called too, before the rest.
        _ = lb.at_quick_exit(&d);
    }
    fn c() callconv(.c) void {
        note('c');
    }
    fn d() callconv(.c) void {
        note('d');
    }
    fn plain() callconv(.c) void {
        note('x');
    }
};

test "libc: at_quick_exit keeps a list of its own, called last first and once" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    Quick.lb = lb;
    Quick.count = 0;
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Quick.plain));
    try testing.expectEqual(@as(c_int, 0), lb.at_quick_exit(&Quick.a));
    try testing.expectEqual(@as(c_int, 0), lb.at_quick_exit(&Quick.b));
    try testing.expectEqual(@as(c_int, 0), lb.at_quick_exit(&Quick.c));
    lb.libc_quick_exit_handlers();
    try testing.expectEqualStrings("cbda", Quick.order[0..Quick.count]);
    // Forgotten: a second call has none left, and atexit's were not its.
    lb.libc_quick_exit_handlers();
    try testing.expectEqual(@as(usize, 4), Quick.count);
    lb.libc_exit_handlers();
    try testing.expectEqualStrings("cbdax", Quick.order[0..Quick.count]);
    // Thirty-two are kept, and no more.
    for (0..libc.QUICK_EXIT_MAX) |_| try testing.expectEqual(@as(c_int, 0), lb.at_quick_exit(&Quick.a));
    try testing.expect(lb.at_quick_exit(&Quick.a) != 0);
    // Closing the library calls none of them.
    Quick.count = 0;
    try rig.deinit();
    try testing.expectEqual(@as(usize, 0), Quick.count);
}

test "libc: system says a shell is there, and fails with errno when none can be started" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    try testing.expectEqual(@as(c_int, 1), lb.system(null));
    // The host has no shell to start: the call says so, and what the
    // opener's streams held was written out before it tried.
    const f = lb.fopen("WORK:before", "a") orelse return error.NoStream;
    try testing.expect(lb.fputs("written first", f) >= 0);
    _ = takeErrno(lb);
    try testing.expectEqual(@as(c_int, -1), lb.system("Echo hello"));
    try testing.expect(takeErrno(lb) != 0);
    const file = rig.dl.Open("WORK:before", dos.MODE_OLDFILE) orelse return error.NoFile;
    var buffer: [32]u8 = undefined;
    const count = rig.dl.Read(file, &buffer, buffer.len);
    try testing.expect(rig.dl.Close(file));
    try testing.expectEqualStrings("written first", buffer[0..@intCast(count)]);
    try testing.expectEqual(@as(c_int, 0), lb.fclose(f));
    try rig.deinit();
}

test "libc: strtof rounds a decimal number once, from its digits" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    var end: ?[*:0]u8 = null;
    // Just below the middle of two floats: the double nearest it is the
    // middle itself, from where a second rounding goes up to the even
    // float.
    const below: [*:0]const u8 = " 1.00000017881393432617187499f";
    try testing.expectEqual(@as(f32, 1.00000011920928955078125), lb.strtof(below, &end));
    try testing.expectEqual(@as(u8, 'f'), end.?[0]);
    try testing.expectEqual(@as(f32, -1.00000011920928955078125), lb.strtof("-1.00000017881393432617187499", null));
    try testing.expectEqual(@as(f32, 1.0000002384185791015625), lb.strtof("1.00000017881393432617187501", null));
    // The middle itself goes to the even one.
    try testing.expectEqual(@as(f32, 1.0000002384185791015625), lb.strtof("1.000000178813934326171875", null));
    try testing.expectEqual(@as(f32, 16777216), lb.strtof("16777217", null));
    // What it read before is read as before.
    try testing.expectEqual(@as(f32, 0.1), lb.strtof("0.1", null));
    try testing.expectEqual(@as(f32, 3), lb.strtof("0x1.8p1", &end));
    try testing.expectEqual(@as(u8, 0), end.?[0]);
    try testing.expectEqual(@as(f32, 0), lb.strtof("0x", &end));
    try testing.expectEqual(@as(u8, 'x'), end.?[0]);
    try testing.expect(std.math.isNegativeInf(lb.strtof("-inf", null)));
    try testing.expect(std.math.isNan(lb.strtof("nan", null)));
    const none: [*:0]const u8 = "  x";
    try testing.expectEqual(@as(f32, 0), lb.strtof(none, &end));
    try testing.expectEqual(@as(?[*:0]u8, @constCast(none)), end);
    try testing.expectEqual(@as(c_int, 0), takeErrno(lb));
    try testing.expect(std.math.isPositiveInf(lb.strtof("1e39", null)));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try testing.expectEqual(@as(f32, 0), lb.strtof("1e-50", null));
    try testing.expectEqual(libc.ERANGE, takeErrno(lb));
    try rig.deinit();
}
