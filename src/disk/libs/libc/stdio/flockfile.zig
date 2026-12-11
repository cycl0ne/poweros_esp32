// SPDX-License-Identifier: MIT
//! flockfile: a stream taken for the calling task alone: nothing here,
//! where one opener's streams are one task's.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Takes a stream for the calling task alone; here it does nothing.
///
/// SYNOPSIS:
/// ```zig
/// fn flockfile(base: *LibCBase, stream: *libc.FILE) void
/// ```
///
/// SINCE: 1.1. LVO -492.
///
/// INPUTS:
/// - `stream`: the stream.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// POSIX's lock around several calls on one stream. An opener's streams
/// have no lock: they are one task's at a time, which is the caller's to
/// see to. So there is nothing to take, and the call is here for the
/// programs that make it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe: it does nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `getc_unlocked`, `putc_unlocked`, `getchar_unlocked` and
/// `putchar_unlocked` are `fgetc`, `fputc`, `getchar` and `putchar` under
/// a second name, for the same reason.
///
/// SEE ALSO:
/// `funlockfile`, `ftrylockfile`
pub fn flockfile(_: *LibCBase, stream: *libc.FILE) callconv(.c) void {
    _ = stream;
}
