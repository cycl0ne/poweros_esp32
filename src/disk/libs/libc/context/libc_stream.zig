// SPDX-License-Identifier: MIT
//! libc_stream: one of the opener's three standard streams.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _stream = @import("../stdio/_stream.zig");

/// Answers the opener's standard input, output or error stream.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_stream(base: *LibCBase, which: c_int) ?*libc.FILE
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `which`: 0 for the standard input, 1 for the standard output, 2 for
///   the standard error stream.
///
/// RESULT:
/// The stream; null for another number.
///
/// BEHAVIOR:
/// The three streams are made when the library is opened, from the
/// opening process's `Input()`, `Output()` and `ErrorOutput()` as they
/// are then; a process without an error output has its output as the
/// error stream too. The error stream holds nothing back: each write to
/// it is out before the call returns, until `setvbuf` says otherwise.
/// The C header's `stdin`, `stdout` and `stderr` are these, fetched once
/// by the SDK's start. A task that is no process has no such handles:
/// its three streams are there, and every call on them fails.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The streams are the base's. Their handles are the process's, and are
/// not closed with the library - written out, and left open.
///
/// SEE ALSO:
/// `fopen`, `fflush`
pub fn libc_stream(base: *LibCBase, which: c_int) callconv(.c) ?*libc.FILE {
    if (which < 0 or which > 2) return null;
    return _stream.fileOf(&base.streams.standard[@intCast(which)]);
}
