// SPDX-License-Identifier: MIT
//! getenv: a variable's value, the process's own or ENV:'s.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");
const _environment = @import("_environment.zig");

/// The buffer a value is first read into, on the stack: most values fit.
const first_size = 256;

/// How far below the buffer's size a value's length has to stay for it
/// to be known whole: dos keeps one byte for the NUL, and cuts a value
/// that does not fit up to three bytes earlier, where a UTF-8 character
/// starts.
const margin = 4;

/// Answers a variable's value, the process's own or ENV:'s.
///
/// SYNOPSIS:
/// ```zig
/// fn getenv(base: *LibCBase, name: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -312.
///
/// INPUTS:
/// - `name`: the variable's name, as dos has it: capitals and small
///   letters are the same variable.
///
/// RESULT:
/// The value as a string; empty for a variable that is there and holds
/// nothing. Null when there is no variable of that name. Null, errno
/// ENOMEM, when there is no memory to keep the value in.
///
/// BEHAVIOR:
/// The value is asked of dos on every call (`GetVar`): the calling
/// process's local variable of that name comes first - what the shell's
/// `Set` makes -, then the file `ENV:name`, which `SetEnv` makes. It is
/// read as text: it ends at its first newline. The library keeps a copy
/// for each name asked and answers that. A name asked again gets the
/// same address when its value fits where the last one was, the bytes
/// rewritten when the value has changed. A value that has outgrown it
/// gets a new copy with twice the room or more, and the old one stays
/// on the heap as it is: asking for one name again and again takes no
/// more memory than a few times its longest value. A variable that has
/// gone since answers null, and its copy stays as it was. So does one
/// the opener took away with `unsetenv`, also when ENV: has a file of
/// that name; what `setenv` set is the process's local variable, and is
/// answered as any is.
///
/// CONTEXT:
/// - Waits: yes, for a variable in ENV: (the file system's packets);
///   and for the pool's lock.
/// - Interrupts: no.
/// - Locks: the heap's own for the copy. The list of copies has none:
///   two tasks that share a base do not call `getenv` at once.
/// - Process: a Process, for its local variables; a Task gets ENV:'s
///   alone.
///
/// OWNERSHIP:
/// The text is the base's: read it, and neither write into it nor free
/// it. It is a string at that address until the library is closed. What
/// it says may change when the same name is asked again, and by nothing
/// else: who needs the value as it was keeps a copy (`strdup`).
///
/// NOTES:
/// Names written in different cases are one variable to dos and
/// separate copies here. errno is not touched when the variable is
/// simply not there.
///
/// SEE ALSO:
/// `setenv`, `unsetenv`, `strdup`
pub fn getenv(base: *LibCBase, name: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    // What the opener took away with `unsetenv` is not there for it,
    // whatever ENV: holds.
    if (_environment.isUnset(base, std.mem.span(name))) return null;
    var first: [first_size]u8 = undefined;
    var buffer: [*]u8 = &first;
    var size: usize = first.len;
    // A value too long for the stack's buffer is read into one of the
    // heap's, which goes again once the value is kept.
    var large: ?[*]u8 = null;
    defer if (large) |block| _heap.release(base, block);
    while (true) {
        const got = base.dos.GetVar(name, buffer, @intCast(size), dos.LV_VAR);
        if (got < 0) return null;
        const length: usize = @intCast(got);
        if (length + margin < size) {
            return _environment.keep(base, std.mem.span(name), buffer[0..length]) orelse noMemory(base);
        }
        // It may have been cut. dos says how long the whole is (IoErr,
        // to a process): room for that, and twice the last at least, so
        // that the sizes grow whatever it says.
        const whole: usize = @intCast(@max(base.dos.IoErr(), 0));
        if (large) |block| _heap.release(base, block);
        large = null;
        if (size > std.math.maxInt(isize) / 2) return noMemory(base);
        size = @max(size * 2, whole + margin + 1);
        large = _heap.alloc(base, size) orelse return noMemory(base);
        buffer = large.?;
    }
}

fn noMemory(base: *LibCBase) ?[*:0]u8 {
    _errno.set(base, libc.ENOMEM);
    return null;
}
