// SPDX-License-Identifier: MIT
//! libc_exit_handlers: every function `atexit` was handed called, the
//! last first.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Calls every function `atexit` was handed, the last first.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_exit_handlers(base: *LibCBase) void
/// ```
///
/// SINCE: 1.0. LVO -360.
///
/// INPUTS:
/// None.
///
/// BEHAVIOR:
/// The functions are called in the opposite order they were handed
/// over, each one taken off the list before it is called: a second call
/// finds none left, and so does `exit` called by one of them, which goes
/// on with the ones still kept. One that a function hands over while it
/// runs is called too, next.
///
/// A function that does not return - it calls `exit` or `longjmp` -
/// leaves this call with it. Nothing of the library's is held while a
/// function runs, so that is safe.
///
/// CONTEXT:
/// - Waits: whatever the functions do.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: the opener's, on the stack the caller is on.
///
/// NOTES:
/// For the SDK's start: `exit` calls it and then leaves the program.
/// Under the C name `__libc_exit_handlers`.
///
/// SEE ALSO:
/// `atexit`
pub fn libc_exit_handlers(base: *LibCBase) callconv(.c) void {
    while (base.exit_count != 0) {
        base.exit_count -= 1;
        const handler = base.exit_handlers[base.exit_count] orelse continue;
        base.exit_handlers[base.exit_count] = null;
        handler();
    }
}
