// SPDX-License-Identifier: MIT
//! raise: a signal, now.

const libc = @import("sdk").libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _errno = @import("../context/_errno.zig");
const _signal = @import("_signal.zig");

/// Has a signal do what `signal` said it does.
///
/// SYNOPSIS:
/// ```zig
/// fn raise(base: *LibCBase, number: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -1240.
///
/// INPUTS:
/// - `number`: SIGINT (2), SIGILL (4), SIGABRT (6), SIGFPE (8), SIGSEGV
///   (11) or SIGTERM (15).
///
/// RESULT:
/// 0 when the signal was ignored or its handler came back. -1 and errno
/// EINVAL for a number that is none of the six. -1 and errno ENOSYS
/// when the default action is the signal's and the opener has no
/// program to end. With the default action in a program, the call does
/// not come back.
///
/// BEHAVIOR:
/// The signal's handler is called with `number`, before `raise`
/// answers. For a signal that is ignored nothing happens. The default
/// action ends the program through the way out its start handed the
/// library (`libc_way_out`): SIGINT with the line "***Break" and the
/// return code 5, the others with a line on the standard error stream
/// and the code 20 - "aborted" for SIGABRT, which is what `abort` does.
/// The streams are written out; the `atexit` handlers are not called.
///
/// CONTEXT:
/// - Waits: with the default action, for the line it writes.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a Task will do; the default action needs a program.
///
/// SEE ALSO:
/// `signal`, `libc_way_out`
pub fn raise(base: *LibCBase, number: c_int) callconv(.c) c_int {
    if (!_signal.known(number)) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    if (!_signal.deliver(base, number)) {
        _errno.set(base, libc.ENOSYS);
        return -1;
    }
    return 0;
}
