// SPDX-License-Identifier: MIT
//! unsetenv: a variable taken out of the program's environment; 0, or -1
//! with errno.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _environment = @import("_environment.zig");
const _errno = @import("../context/_errno.zig");

/// Takes a variable out of the program's environment.
///
/// SYNOPSIS:
/// ```zig
/// fn unsetenv(base: *LibCBase, name: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -360.
///
/// INPUTS:
/// - `name`: the variable's name: not empty, and without a `=`.
///
/// RESULT:
/// 0, also when there was no such variable. -1 with errno EINVAL for a
/// name that is empty or holds a `=`, ENOMEM when there is no memory to
/// note the change.
///
/// BEHAVIOR:
/// The calling process's local variable of that name is deleted (dos's
/// `DeleteVar`), and the name is marked for the opener: `getenv` answers
/// null for it from then on, also when ENV: has a file of that name -
/// which stays, since ENV: is every process's. `setenv` brings the name
/// back.
///
/// What the process's variable held before the opener first changed it is
/// put back when the library is closed, as `setenv` has it.
///
/// CONTEXT:
/// - Waits: for the pool's lock.
/// - Interrupts: no: it allocates.
/// - Locks: the heap's own.
/// - Process: a Process; from a Task that is none the name is marked all
///   the same.
///
/// NOTES:
/// A command started with `system` is handed the process's local
/// variables and looks into ENV: itself: a variable of ENV: taken away
/// here is still there for it.
///
/// SEE ALSO:
/// `setenv`, `getenv`, `putenv`
pub fn unsetenv(base: *LibCBase, name: [*:0]const u8) callconv(.c) c_int {
    if (!_environment.validName(std.mem.span(name))) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    const code = _environment.unset(base, name);
    if (code == 0) return 0;
    _errno.set(base, code);
    return -1;
}
