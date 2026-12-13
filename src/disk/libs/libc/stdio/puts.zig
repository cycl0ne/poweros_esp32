// SPDX-License-Identifier: MIT
//! puts: a string and a newline written to the standard output.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");

/// Writes a string and a newline to the standard output.
///
/// SYNOPSIS:
/// ```zig
/// fn puts(base: *LibCBase, text: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.0. LVO -448.
///
/// INPUTS:
/// - `text`: the string.
///
/// RESULT:
/// 0. EOF on an error, the stream's error mark set and errno saying why,
/// as `fputs` has it.
///
/// BEHAVIOR:
/// The string's bytes without the NUL, and a newline after them, as
/// `fputs` and `fputc` write them to the opener's standard output.
///
/// CONTEXT:
/// - Waits: yes, when the buffer goes out: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose output it is.
///
/// SEE ALSO:
/// `fputs`, `putchar`
pub fn puts(base: *LibCBase, text: [*:0]const u8) callconv(.c) c_int {
    const out = &base.streams.standard[1];
    const length = std.mem.len(text);
    if (_stream.write(base, out, text, length) != length) return libc.EOF;
    if (_stream.write(base, out, "\n", 1) != 1) return libc.EOF;
    return 0;
}
