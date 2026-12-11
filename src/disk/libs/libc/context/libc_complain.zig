// SPDX-License-Identifier: MIT
//! libc_complain: a line of the program's own on the standard error
//! stream.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");

/// Writes a line of the program's own to the standard error stream.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_complain(base: *LibCBase, text: [*:0]const u8) void
/// ```
///
/// SINCE: 1.0. LVO -364.
///
/// INPUTS:
/// - `text`: what to say, without a newline.
///
/// BEHAVIOR:
/// One line on the opener's standard error stream: the program's name
/// as dos knows it (`GetProgramName`), a colon and a space, where it
/// knows one; then `text`; then a newline. A write that fails is not
/// reported, and errno is not touched by anything but such a write.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose name and error output it is.
///
/// NOTES:
/// For the SDK's start, which says with it why a program ended that did
/// not end by itself: `abort`, and a `main` that could not be run. Under
/// the C name `__libc_complain`.
///
/// SEE ALSO:
/// `libc_assertion`, `perror`
pub fn libc_complain(base: *LibCBase, text: [*:0]const u8) callconv(.c) void {
    const err = &base.streams.standard[2];
    var name: [256]u8 = @splat(0);
    if (base.dos.GetProgramName(&name, name.len)) {
        const length = std.mem.indexOfScalar(u8, &name, 0) orelse name.len;
        if (length != 0) {
            _ = _stream.write(base, err, &name, length);
            _ = _stream.write(base, err, ": ", 2);
        }
    }
    _ = _stream.write(base, err, text, std.mem.len(text));
    _ = _stream.write(base, err, "\n", 1);
}
