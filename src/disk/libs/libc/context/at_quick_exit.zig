// SPDX-License-Identifier: MIT
//! at_quick_exit: a function to be called when the program ends through
//! quick_exit; 0, or not 0 when 32 are kept already.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Keeps a function to be called when the program ends through
/// `quick_exit`.
///
/// SYNOPSIS:
/// ```zig
/// fn at_quick_exit(base: *LibCBase, handler: libc.ExitFn) c_int
/// ```
///
/// SINCE: 1.1. LVO -48.
///
/// INPUTS:
/// - `handler`: the function: called once, with nothing.
///
/// RESULT:
/// 0. -1 when the opener has 32 kept already; the function is then not
/// called.
///
/// BEHAVIOR:
/// `atexit`'s twin for `quick_exit`: a list of its own in the opener's
/// base, called last first. `exit` calls none of these, and `quick_exit`
/// none of `atexit`'s. Closing the library calls none of them either:
/// only `quick_exit` does, which is the SDK's start's and calls
/// `libc_quick_exit_handlers`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the list is the opener's, and has no lock.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `libc_quick_exit_handlers`, `atexit`
pub fn at_quick_exit(base: *LibCBase, handler: libc.ExitFn) callconv(.c) c_int {
    const state = &base.more;
    if (state.quick_count == state.quick_handlers.len) return -1;
    state.quick_handlers[state.quick_count] = handler;
    state.quick_count += 1;
    return 0;
}
