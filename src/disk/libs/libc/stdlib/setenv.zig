// SPDX-License-Identifier: MIT
//! setenv: a variable of the process set to a value, or left alone when
//! it is there and `overwrite` is 0; 0, or -1 with errno.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _environment = @import("_environment.zig");
const _errno = @import("../context/_errno.zig");

/// Sets a variable of the calling process.
///
/// SYNOPSIS:
/// ```zig
/// fn setenv(base: *LibCBase, name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) c_int
/// ```
///
/// SINCE: 1.1. LVO -356.
///
/// INPUTS:
/// - `name`: the variable's name: not empty, and without a `=`. Capitals
///   and small letters are the same variable, as dos has it.
/// - `value`: what it is to hold.
/// - `overwrite`: 0 to leave a variable that is there - the process's own
///   or ENV:'s - as it is.
///
/// RESULT:
/// 0: the variable holds `value`, or was there and `overwrite` is 0. -1
/// with errno EINVAL for a name that is empty or holds a `=`, ENOMEM when
/// there is no memory, and otherwise what dos's `SetVar` failed with.
///
/// BEHAVIOR:
/// The variable is the calling process's local one - what the shell's
/// `Set` makes (dos's `SetVar` with LV_VAR and GVF_LOCAL_ONLY). `getenv`
/// answers it before anything ENV: holds, and every command started with
/// `system` is handed a copy. ENV: itself, which every process sees, is
/// not written to.
///
/// The first time the opener changes a name, what the process's variable
/// held is noted, and closing the library puts it back - or takes the
/// variable away again, when there was none. A program runs on the
/// process of the shell that started it: without that, what it set would
/// stay in that shell after it.
///
/// CONTEXT:
/// - Waits: for the pool's lock.
/// - Interrupts: no: it allocates.
/// - Locks: the heap's own.
/// - Process: a Process: a Task that is none has no variables, and the
///   call fails with ENOENT.
///
/// NOTES:
/// `getenv` reads a value as text, up to its first newline: a value set
/// with a newline in it comes back cut there. A text `getenv` handed out
/// for the name before keeps its bytes until the name is asked again.
///
/// SEE ALSO:
/// `getenv`, `unsetenv`, `putenv`, `system`
pub fn setenv(base: *LibCBase, name: [*:0]const u8, value: [*:0]const u8, overwrite: c_int) callconv(.c) c_int {
    if (!_environment.validName(std.mem.span(name))) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    if (overwrite == 0 and _environment.isSet(base, name)) return 0;
    const code = _environment.set(base, name, std.mem.span(value));
    if (code == 0) return 0;
    _errno.set(base, code);
    return -1;
}
