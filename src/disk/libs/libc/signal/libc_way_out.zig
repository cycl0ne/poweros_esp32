// SPDX-License-Identifier: MIT
//! libc_way_out: the program's way out, handed to the library.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Hands the library the function that ends the opener's program, for a
/// signal's default action to end it through.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_way_out(base: *LibCBase, way: ?libc.LeaveFn) void
/// ```
///
/// SINCE: 1.1. LVO -1244.
///
/// INPUTS:
/// - `way`: a function that is called with the program's return code
///   and does not come back; null takes the way out away again.
///
/// BEHAVIOR:
/// A library cannot leave a program: that is a jump back to where the
/// program's `main` was called, which only the program's start can
/// make. The start of a C program (`sdk/libc/start.zig`) hands its
/// `_Exit` over with this call before `main` runs. From then on the
/// default action of a signal ends the program through it - `raise`,
/// `abort`, and Ctrl-C, which the library looks for in this opener's
/// stream reads and writes and in its waits once it has a way out.
///
/// The library calls `way` on the task that raised the signal, with
/// nothing of its own held, and at most once.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The function stays the opener's. It has to be there to call until
/// the library is closed or another is handed over.
///
/// NOTES:
/// Not a call of C's: the SDK's start makes it. An opener that makes
/// none - C code inside a library - keeps its task's Ctrl-C to itself
/// and has no default action: `raise` answers -1 there.
///
/// SEE ALSO:
/// `signal`, `raise`
pub fn libc_way_out(base: *LibCBase, way: ?libc.LeaveFn) callconv(.c) void {
    base.signals.leave = way;
}
