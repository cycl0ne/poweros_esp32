// SPDX-License-Identifier: MIT
//! libc_quick_exit_handlers: every function at_quick_exit was handed
//! called, the last first, and forgotten.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Calls every function `at_quick_exit` was handed, the last first.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_quick_exit_handlers(base: *LibCBase) void
/// ```
///
/// SINCE: 1.1. LVO -52.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// Each function is taken off the list before it is called, so one that
/// calls `quick_exit` itself has the rest called and is not called again;
/// a function kept while the others run is called too.
///
/// CONTEXT:
/// - Waits: whatever the functions do.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: the opener's, on the stack the caller is on.
///
/// NOTES:
/// For the SDK's start: `quick_exit` calls it and then leaves the program
/// as `_Exit` does. Under the C name `__libc_quick_exit_handlers`.
///
/// SEE ALSO:
/// `at_quick_exit`, `libc_exit_handlers`
pub fn libc_quick_exit_handlers(base: *LibCBase) callconv(.c) void {
    const state = &base.more;
    while (state.quick_count != 0) {
        state.quick_count -= 1;
        const handler = state.quick_handlers[state.quick_count] orelse continue;
        state.quick_handlers[state.quick_count] = null;
        handler();
    }
}
