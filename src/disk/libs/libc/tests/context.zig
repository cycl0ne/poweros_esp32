// SPDX-License-Identifier: MIT
//! Host tests of libc.library's contexts and heap: a base for each
//! opener, with an errno and a heap of its own; blocks taken, grown and
//! given back; an argument line made into argv.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const Rig = @import("rig.zig").Rig;

const testing = std.testing;

test "libc: each opener has a base, an errno and standard streams of its own" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const other = try rig.open();
    try testing.expect(@intFromPtr(other) != @intFromPtr(lb));
    try testing.expect(lb.libc_errno() != other.libc_errno());
    lb.libc_errno().* = libc.ERANGE;
    try testing.expectEqual(@as(c_int, 0), other.libc_errno().*);
    try testing.expectEqual(libc.ERANGE, lb.libc_errno().*);
    try testing.expect(lb.libc_stream(0) != null);
    try testing.expect(lb.libc_stream(1) != lb.libc_stream(2));
    try testing.expect(lb.libc_stream(1) != other.libc_stream(1));
    try testing.expect(lb.libc_stream(3) == null);
    try testing.expect(lb.libc_stream(-1) == null);
    host_sys().CloseLibrary(other.lib());
    try rig.deinit();
}

fn host_sys() *sdk.interface.exec.ExecBase {
    return @import("host_rom").exec.SysBase.iface();
}

test "libc: blocks of the heap are aligned, keep their bytes as they grow, and go with the base" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const sizes = [_]usize{ 0, 1, 15, 16, 17, 4000, 17_000 };
    var blocks: [sizes.len][*]u8 = undefined;
    for (sizes, &blocks) |size, *block| {
        block.* = @ptrCast(lb.malloc(size) orelse return error.NoMemory);
        try testing.expectEqual(@as(usize, 0), @intFromPtr(block.*) % 16);
        @memset(block.*[0..size], @truncate(size));
    }
    // Each block has an address of its own, the empty one too.
    for (blocks, 0..) |a, i| for (blocks[i + 1 ..]) |b| try testing.expect(a != b);

    const grown: [*]u8 = @ptrCast(lb.realloc(blocks[4], 5_000) orelse return error.NoMemory);
    for (grown[0..17]) |byte| try testing.expectEqual(@as(u8, 17), byte);
    const shrunk: [*]u8 = @ptrCast(lb.realloc(grown, 8) orelse return error.NoMemory);
    try testing.expectEqual(grown, shrunk);
    try testing.expect(lb.realloc(shrunk, 0) == null);
    try testing.expect(lb.realloc(null, 32) != null);

    const cleared: [*]u8 = @ptrCast(lb.calloc(100, 8) orelse return error.NoMemory);
    for (cleared[0..800]) |byte| try testing.expectEqual(@as(u8, 0), byte);
    lb.libc_errno().* = 0;
    try testing.expect(lb.calloc(std.math.maxInt(usize), 2) == null);
    try testing.expectEqual(libc.ENOMEM, lb.libc_errno().*);

    lb.free(blocks[0]);
    lb.free(null);
    // The rest is left out: closing the library gives the heap back
    // whole, and the rig's exec finds nothing leaked.
    try rig.deinit();
}

test "libc: an argument line is cut at spaces, quotes keep them, and the array ends in a null" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const line = "one  \"two words\"\tthree \"a *\"quote*\" and *n*e**\" last\n";
    var count: c_int = 0;
    const argv = lb.libc_arguments(line, line.len, &count) orelse return error.NoMemory;
    try testing.expectEqual(@as(c_int, 6), count);
    try testing.expectEqualStrings("one", std.mem.span(argv[1].?));
    try testing.expectEqualStrings("two words", std.mem.span(argv[2].?));
    try testing.expectEqualStrings("three", std.mem.span(argv[3].?));
    try testing.expectEqualStrings("a \"quote\" and \n\x1b*", std.mem.span(argv[4].?));
    try testing.expectEqualStrings("last", std.mem.span(argv[5].?));
    try testing.expect(argv[6] == null);

    count = -1;
    const none = lb.libc_arguments("\n", 1, &count) orelse return error.NoMemory;
    try testing.expectEqual(@as(c_int, 1), count);
    try testing.expect(none[0] != null);
    try testing.expect(none[1] == null);
    try rig.deinit();
}

/// What the handlers of the `atexit` test leave behind.
const Handlers = struct {
    var order: [40]u8 = undefined;
    var count: usize = 0;
    var base: *sdk.interface.libc.LibCBase = undefined;

    fn note(mark: u8) void {
        order[count] = mark;
        count += 1;
    }

    fn a() callconv(.c) void {
        note('a');
    }
    fn b() callconv(.c) void {
        note('b');
    }
    fn c() callconv(.c) void {
        note('c');
    }
    /// Hands over another while the handlers run.
    fn late() callconv(.c) void {
        note('l');
        _ = base.atexit(&a);
    }
    /// Runs the handlers itself, as one that calls `exit` does.
    fn again() callconv(.c) void {
        note('<');
        base.libc_exit_handlers();
        note('>');
    }
};

test "libc: atexit keeps 32 functions for an opener, and they are called last first, once" {
    var rig: Rig = undefined;
    try rig.init();
    const lb = rig.lb;
    const other = try rig.open();
    Handlers.base = lb;
    Handlers.count = 0;
    lb.libc_exit_handlers(); // none kept: nothing
    try testing.expectEqual(@as(usize, 0), Handlers.count);

    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.a));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.b));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.b));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.c));
    // Another opener's are its own.
    try testing.expectEqual(@as(c_int, 0), other.atexit(&Handlers.c));
    lb.libc_exit_handlers();
    try testing.expectEqualStrings("cbba", Handlers.order[0..Handlers.count]);
    lb.libc_exit_handlers(); // called once
    try testing.expectEqualStrings("cbba", Handlers.order[0..Handlers.count]);
    Handlers.count = 0;
    other.libc_exit_handlers();
    try testing.expectEqualStrings("c", Handlers.order[0..Handlers.count]);

    // One handed over by a handler is called next; one that runs the
    // handlers itself goes on with the ones left.
    Handlers.count = 0;
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.b));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.late));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.again));
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.c));
    lb.libc_exit_handlers();
    try testing.expectEqualStrings("c<lab>", Handlers.order[0..Handlers.count]);

    // 32, and no more.
    Handlers.count = 0;
    for (0..libc.ATEXIT_MAX) |_| try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.a));
    try testing.expect(lb.atexit(&Handlers.b) != 0);
    lb.libc_exit_handlers();
    try testing.expectEqual(libc.ATEXIT_MAX, Handlers.count);
    try testing.expectEqual(@as(c_int, 0), lb.atexit(&Handlers.b)); // room again
    // Closing the library calls none.
    Handlers.count = 0;
    host_sys().CloseLibrary(other.lib());
    try rig.deinit();
    try testing.expectEqual(@as(usize, 0), Handlers.count);
}

/// A command as dos runs one, that makes its line into `argv` as a C
/// program's start does and then reads its input.
const ArgumentCommand = struct {
    var base: *sdk.interface.libc.LibCBase = undefined;
    var count: c_int = 0;
    var second: [16]u8 = @splat(0);
    var first_read: c_int = 0;
    var lent_before = false;
    var lent_after = true;

    fn run(sys: *sdk.interface.exec.ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
        const dl: *sdk.interface.dos.DosBase = @ptrCast(sys.OpenLibrary(sdk.dos.DOSNAME, 0).?);
        defer sys.CloseLibrary(dl.lib());
        lent_before = dl.Input().?.lent;
        const argv = base.libc_arguments(args, len, &count) orelse return 20;
        lent_after = dl.Input().?.lent;
        const word = std.mem.span(argv[2].?);
        @memcpy(second[0..word.len], word);
        second[word.len] = 0;
        // What the program reads is its input, not its arguments again.
        first_read = dl.FGetC(dl.Input());
        return 0;
    }
};

test "libc: libc_arguments takes the argument line out of the standard input" {
    var rig: Rig = undefined;
    try rig.init();
    const dl = rig.dl;
    const made = dl.Open("WORK:in", sdk.dos.MODE_NEWFILE) orelse return error.NoFile;
    try testing.expectEqual(@as(isize, 6), dl.Write(made, "input\n", 6));
    try testing.expect(dl.Close(made));
    const in = dl.Open("WORK:in", sdk.dos.MODE_OLDFILE) orelse return error.NoFile;
    const before = dl.SelectInput(in);
    ArgumentCommand.base = rig.lb;
    const code: sdk.dos.SegCode = .{ .command = &ArgumentCommand.run };
    const line = "first second\n";
    try testing.expectEqual(@as(i32, 0), dl.RunCommand(&code, 8192, line, line.len));
    try testing.expect(ArgumentCommand.lent_before);
    try testing.expect(!ArgumentCommand.lent_after);
    try testing.expectEqual(@as(c_int, 3), ArgumentCommand.count);
    try testing.expectEqualStrings("second", std.mem.sliceTo(&ArgumentCommand.second, 0));
    try testing.expectEqual(@as(c_int, 'i'), ArgumentCommand.first_read);
    _ = dl.SelectInput(before);
    try testing.expect(dl.Close(in));
    try rig.deinit();
}
