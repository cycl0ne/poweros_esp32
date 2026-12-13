// SPDX-License-Identifier: MIT
//! signal: what a signal is to do.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _signal = @import("_signal.zig");

/// Says what a signal does from now on: call a function, nothing, or
/// the default action.
///
/// SYNOPSIS:
/// ```zig
/// fn signal(base: *LibCBase, number: c_int, handler: libc.SignalHandler) libc.SignalHandler
/// ```
///
/// SINCE: 1.1. LVO -1236.
///
/// INPUTS:
/// - `number`: SIGINT (2), SIGILL (4), SIGABRT (6), SIGFPE (8), SIGSEGV
///   (11) or SIGTERM (15).
/// - `handler`: the address of a `fn (c_int) callconv(.c) void`, which
///   is called with the signal's number; SIG_IGN (1), and the signal
///   does nothing; or SIG_DFL (0), the default action.
///
/// RESULT:
/// What the signal did before: a handler's address, SIG_IGN or SIG_DFL.
/// SIG_ERR (all bits set) and errno EINVAL for a number that is none of
/// the six.
///
/// BEHAVIOR:
/// Every signal starts with the default action, which ends the program:
/// for SIGINT as dos's own commands end at Ctrl-C, with the line
/// "***Break" and the return code 5; for the others with a line on the
/// standard error stream ("aborted" for SIGABRT) and the code 20. The
/// `atexit` handlers are not called; the streams are written out.
///
/// A signal happens in two ways. The program raises it (`raise`,
/// `abort`). And Ctrl-C at the console is SIGINT: exec's break signal,
/// which the library looks at before a stream is read or written, while
/// a read waits at the console for a line (since 1.5), and when
/// `nanosleep` waits. Nothing else sends one: there is no SIGSEGV from a
/// bad pointer and no SIGFPE from a division by 0.
///
/// A handler is called by the library where it looked, as any function
/// is called: on the program's task and stack, between two of the
/// program's own steps, never in the middle of one. It may call any
/// function of the library and may leave by `longjmp`. It stays the
/// signal's handler while it runs and after: it is not put back to the
/// default, and the signal is not held off meanwhile.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The handlers are the opener's, kept in its base: another opener of
/// the library has its own six.
///
/// NOTES:
/// A program that waits at the console for a line sees Ctrl-C at once:
/// the console gives the read back (dos.library 1.32, its AbortPkt), and
/// when the program goes on - SIGINT handled or ignored - the read waits
/// again, what was typed of the line kept. On an older dos the read
/// waits for its line first. One that computes without reading, writing
/// or sleeping does not see Ctrl-C until it does.
///
/// C code without a program of its own - part of a library that opened
/// libc.library for itself - has no default action, since there is no
/// program for it to end, and its task's Ctrl-C is left alone until it
/// sets a handler for SIGINT.
///
/// SEE ALSO:
/// `raise`, `libc_way_out`, `nanosleep`
pub fn signal(base: *LibCBase, number: c_int, handler: libc.SignalHandler) callconv(.c) libc.SignalHandler {
    if (!_signal.known(number) or handler == libc.SIG_ERR) {
        _errno.set(base, libc.EINVAL);
        return libc.SIG_ERR;
    }
    const slot = &base.signals.handlers[@intCast(number)];
    const before = slot.*;
    slot.* = handler;
    return before;
}
