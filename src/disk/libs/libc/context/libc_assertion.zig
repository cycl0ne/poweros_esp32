// SPDX-License-Identifier: MIT
//! libc_assertion: a failed assertion written to the standard error
//! stream.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");

/// Writes a failed assertion to the standard error stream.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_assertion(base: *LibCBase, expression: [*:0]const u8, file: [*:0]const u8, line: c_uint, function: ?[*:0]const u8) void
/// ```
///
/// SINCE: 1.0. LVO -368.
///
/// INPUTS:
/// - `expression`: the expression that was false, as the source has it.
/// - `file`: the source file's name.
/// - `line`: the line in it.
/// - `function`: the function it stands in, or null where the compiler
///   says none.
///
/// BEHAVIOR:
/// One line on the opener's standard error stream:
///
/// ```
/// file:line: function: assertion failed: expression
/// ```
///
/// without the function's part when there is none. A write that fails
/// is not reported. The program is not ended here: that is the caller's.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose error output it is.
///
/// NOTES:
/// For `assert.h`: a failed `assert` calls the SDK's start, which calls
/// this and ends the program with `EXIT_FAILURE`. Under the C name
/// `__libc_assertion`.
///
/// SEE ALSO:
/// `libc_complain`
pub fn libc_assertion(base: *LibCBase, expression: [*:0]const u8, file: [*:0]const u8, line: c_uint, function: ?[*:0]const u8) callconv(.c) void {
    const err = &base.streams.standard[2];
    // The line's number in decimal, from its last digit back.
    var digits: [10]u8 = undefined;
    var at: usize = digits.len;
    var left = line;
    while (true) {
        at -= 1;
        digits[at] = '0' + @as(u8, @intCast(left % 10));
        left /= 10;
        if (left == 0) break;
    }
    _ = _stream.write(base, err, file, std.mem.len(file));
    _ = _stream.write(base, err, ":", 1);
    _ = _stream.write(base, err, digits[at..].ptr, digits.len - at);
    _ = _stream.write(base, err, ": ", 2);
    if (function) |name| {
        _ = _stream.write(base, err, name, std.mem.len(name));
        _ = _stream.write(base, err, ": ", 2);
    }
    _ = _stream.write(base, err, "assertion failed: ", 18);
    _ = _stream.write(base, err, expression, std.mem.len(expression));
    _ = _stream.write(base, err, "\n", 1);
}
