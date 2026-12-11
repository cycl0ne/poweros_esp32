// SPDX-License-Identifier: MIT
//! perror: what errno means, written to the standard error stream.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("_stream.zig");
const strerror = @import("../string/strerror.zig").strerror;

/// Writes what errno means to the standard error stream.
///
/// SYNOPSIS:
/// ```zig
/// fn perror(base: *LibCBase, text: ?[*:0]const u8) void
/// ```
///
/// SINCE: 1.0. LVO -352.
///
/// INPUTS:
/// - `text`: what to say in front - what the program was doing - or
///   null.
///
/// BEHAVIOR:
/// One line on the opener's standard error stream: `text`, a colon and
/// a space, unless `text` is null or empty; then errno's meaning in the
/// words `strerror` has for it; then a newline. errno is read before
/// anything is written, and a write that fails is not reported.
///
/// CONTEXT:
/// - Waits: yes: for the file's handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it, since it waits.
/// - Process: a Process, whose error output it is.
///
/// SEE ALSO:
/// `strerror`, `libc_errno`
pub fn perror(base: *LibCBase, text: ?[*:0]const u8) callconv(.c) void {
    const code = base.errno_value;
    const err = &base.streams.standard[2];
    if (text) |own| if (own[0] != 0) {
        _ = _stream.write(base, err, own, std.mem.len(own));
        _ = _stream.write(base, err, ": ", 2);
    };
    const meaning = strerror(base, code);
    _ = _stream.write(base, err, meaning, std.mem.len(meaning));
    _ = _stream.write(base, err, "\n", 1);
}
