// SPDX-License-Identifier: MIT
//! atexit: a function kept to be called when the program ends.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Keeps a function to be called when the program ends through `exit`.
///
/// SYNOPSIS:
/// ```zig
/// fn atexit(base: *LibCBase, handler: libc.ExitFn) c_int
/// ```
///
/// SINCE: 1.0. LVO -356.
///
/// INPUTS:
/// - `handler`: the function.
///
/// RESULT:
/// 0 when it is kept. Not 0 when the opener has 32 kept already
/// (`sdk.libc.ATEXIT_MAX`), which is what C asks for at least.
///
/// BEHAVIOR:
/// The function is put behind the ones kept before it;
/// `libc_exit_handlers` calls them from the last one back. A function
/// handed over twice is called twice.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the list is the opener's, and nothing guards it.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The function has to be there as long as the opener's base: a program
/// must not hand over one of a library it closes before it ends.
///
/// NOTES:
/// Closing the library calls none of them: only `exit` does, which is
/// the SDK's start's and calls `libc_exit_handlers`.
///
/// SEE ALSO:
/// `libc_exit_handlers`
pub fn atexit(base: *LibCBase, handler: libc.ExitFn) callconv(.c) c_int {
    if (base.exit_count == base.exit_handlers.len) return -1;
    base.exit_handlers[base.exit_count] = handler;
    base.exit_count += 1;
    return 0;
}
