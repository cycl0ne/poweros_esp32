// SPDX-License-Identifier: MIT
//! libc_arguments: a program's argument line made into `argv`.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");
const _errno = @import("_errno.zig");

/// The longest program name `argv[0]` holds, its NUL counted.
const name_size = 256;

/// Makes an argument line into `argv`.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_arguments(base: *LibCBase, line: [*]const u8, length: usize, count: *c_int) ?[*]?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `line`: the argument line as the shell handed it to the program:
///   what stood after the command's name.
/// - `length`: its bytes, a newline at its end among them or not.
/// - `count`: told how many strings the array holds, the program's name
///   counted: C's `argc`.
///
/// RESULT:
/// The array: the program's name, the arguments in their order, and a
/// null after the last. Null, errno ENOMEM, when there is no memory.
///
/// BEHAVIOR:
/// The line is cut at spaces and tabs, and ends at its first newline or
/// NUL. An argument in double quotes keeps its spaces and loses the
/// quotes; in it `*"` is a quote, `**` an asterisk, `*n` a newline and
/// `*e` an escape, as dos's own reader of arguments has them. A quote
/// that is never closed ends with the line. The first string is the
/// program's name as dos knows it (`GetProgramName`), empty when it
/// knows none.
///
/// The line is then taken out of the standard input. dos hands a command
/// its arguments a second time, as what `Input()` has read ahead, where
/// `ReadArgs` looks for them; a C program has them as `argv` and would
/// read them again as its first line of input. `DropArgStr` drops what
/// is left of them there - whether or not the array could be made.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no; it allocates.
/// - Locks: the heap's.
/// - Process: a Process, for the program's name and its input; a Task
///   gets an empty name.
///
/// OWNERSHIP:
/// The array and its strings are one block of the opener's heap, which
/// `free` takes, and which goes with the heap at `CloseLibrary`. The
/// strings may be written into, as C lets a program write into `argv`.
///
/// NOTES:
/// The SDK's start calls it once, before `main`.
///
/// SEE ALSO:
/// `malloc`, dos.library's `DropArgStr`
pub fn libc_arguments(base: *LibCBase, line: [*]const u8, length: usize, count: *c_int) callconv(.c) ?[*]?[*:0]u8 {
    var name: [name_size]u8 = @splat(0);
    if (!base.dos.GetProgramName(&name, name.len)) name[0] = 0;
    const name_length = std.mem.indexOfScalar(u8, &name, 0) orelse name.len - 1;
    // The arguments are read from `line`: what Input() gives from here on
    // is the program's input.
    _ = base.dos.DropArgStr(base.dos.Input());

    const text = line[0..length];
    // Once to count the arguments and their bytes, once to write them.
    const sized = cut(text, null, null);
    const strings = 1 + sized.arguments;
    const table_bytes = (strings + 1) * @sizeOf(?[*:0]u8);
    const block = _heap.alloc(base, table_bytes + name_length + 1 + sized.bytes) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const table: [*]?[*:0]u8 = @ptrCast(@alignCast(block));
    const bytes = block + table_bytes;
    @memcpy(bytes[0..name_length], name[0..name_length]);
    bytes[name_length] = 0;
    table[0] = @ptrCast(bytes);
    _ = cut(text, table + 1, bytes + name_length + 1);
    table[strings] = null;
    count.* = @intCast(strings);
    return table;
}

const Cut = struct { arguments: usize, bytes: usize };

/// The line cut into arguments: how many, and how many bytes they take
/// with their NULs. With `table` and `out` they are written too, each
/// string's address into the table.
fn cut(text: []const u8, table: ?[*]?[*:0]u8, out: ?[*]u8) Cut {
    var arguments: usize = 0;
    var bytes: usize = 0;
    var at: usize = 0;
    while (true) {
        while (at < text.len and (text[at] == ' ' or text[at] == '\t')) at += 1;
        if (at >= text.len or text[at] == '\n' or text[at] == 0) break;
        if (table) |t| t[arguments] = @ptrCast(out.? + bytes);
        arguments += 1;
        var quoted = false;
        while (at < text.len and text[at] != '\n' and text[at] != 0) : (at += 1) {
            var byte = text[at];
            if (byte == '"') {
                quoted = !quoted;
                continue;
            }
            if (!quoted and (byte == ' ' or byte == '\t')) break;
            if (quoted and byte == '*' and at + 1 < text.len and text[at + 1] != '\n' and text[at + 1] != 0) {
                at += 1;
                byte = switch (text[at]) {
                    'n', 'N' => '\n',
                    'e', 'E' => 0x1B,
                    else => text[at],
                };
            }
            if (out) |o| o[bytes] = byte;
            bytes += 1;
        }
        if (out) |o| o[bytes] = 0;
        bytes += 1;
    }
    return .{ .arguments = arguments, .bytes = bytes };
}
