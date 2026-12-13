// SPDX-License-Identifier: MIT
//! putenv: a variable set from a text of the form `name=value`, or taken
//! away by a name alone; 0, or -1 with errno.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _environment = @import("_environment.zig");
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Sets a variable from a text of the form `name=value`.
///
/// SYNOPSIS:
/// ```zig
/// fn putenv(base: *LibCBase, text: [*:0]u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -364.
///
/// INPUTS:
/// - `text`: `name=value`: the name before the first `=`, the value after
///   it. A name alone, with no `=`, takes the variable away.
///
/// RESULT:
/// 0. -1 with errno EINVAL for a text that begins with `=` or is empty,
/// ENOMEM when there is no memory, and otherwise what `setenv` fails
/// with.
///
/// BEHAVIOR:
/// `setenv(name, value, 1)` with the two halves of the text, and
/// `unsetenv` for a text without a `=`. The variable is the calling
/// process's local one, and closing the library puts back what it was.
///
/// CONTEXT:
/// - Waits: for the pool's lock.
/// - Interrupts: no: it allocates.
/// - Locks: the heap's own.
/// - Process: a Process, as `setenv`.
///
/// OWNERSHIP:
/// The text is the caller's, and is only read: the value is copied. POSIX
/// has the text itself become part of the environment, so that writing
/// into it later changes the variable; here it does not.
///
/// SEE ALSO:
/// `setenv`, `unsetenv`, `getenv`
pub fn putenv(base: *LibCBase, text: [*:0]u8) callconv(.c) c_int {
    const whole = std.mem.span(text);
    const equals = std.mem.indexOfScalar(u8, whole, '=') orelse {
        if (whole.len == 0) {
            _errno.set(base, libc.EINVAL);
            return -1;
        }
        const code = _environment.unset(base, text);
        if (code != 0) _errno.set(base, code);
        return if (code == 0) 0 else -1;
    };
    if (equals == 0) {
        _errno.set(base, libc.EINVAL);
        return -1;
    }
    // The name as a string of its own: dos wants its NUL.
    const name = _heap.alloc(base, equals + 1) orelse {
        _errno.set(base, libc.ENOMEM);
        return -1;
    };
    defer _heap.release(base, name);
    @memcpy(name[0..equals], whole[0..equals]);
    name[equals] = 0;
    const code = _environment.set(base, @ptrCast(name), whole[equals + 1 ..]);
    if (code == 0) return 0;
    _errno.set(base, code);
    return -1;
}
