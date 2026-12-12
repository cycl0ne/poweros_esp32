// SPDX-License-Identifier: MIT
//! libc_posix_paths: whether the paths a program hands the library are
//! POSIX's or PowerOS's own.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Switches POSIX's paths on or off for the opener; what they were.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_posix_paths(base: *LibCBase, on: c_int) c_int
/// ```
///
/// SINCE: 1.2. LVO -1504.
///
/// INPUTS:
/// - `on`: not 0 for POSIX's paths, 0 for PowerOS's own.
///
/// RESULT:
/// 1 when POSIX's paths were on before the call, 0 when they were not.
///
/// BEHAVIOR:
/// An opener starts with PowerOS's paths: a name goes to dos as the
/// program wrote it (`Work:dir/file`). With POSIX's paths on, every
/// call that takes a path translates it first - `/Work/dir/file` is
/// `Work:dir/file`, `/tmp/x` is `T:x`, `/dev/null` is `NIL:`, `.` and
/// `..` and doubled slashes mean what POSIX says - and every call that
/// answers a path (`getcwd`, `realpath`, `getpwuid`'s home directory)
/// answers it in that form. A path with a colon before its first slash
/// is dos's own and still goes through unchanged. `posix/_path.zig`
/// has the rules in full.
///
/// A C program's start calls this before `main` when the program
/// defines `int __posix_paths = 1;` in one of its files; C code calls
/// it as `__libc_posix_paths` (`unistd.h`).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the switch is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The switch is one for the opener: a library of Zig's that carries C
/// code switches it for all of its callers. `argv` is not translated:
/// a name a user typed is dos's, and goes through either way.
///
/// SEE ALSO:
/// `libc_open`, `getcwd`, `realpath`
pub fn libc_posix_paths(base: *LibCBase, on: c_int) callconv(.c) c_int {
    const before = base.posix.posix_paths;
    base.posix.posix_paths = on != 0;
    return @intFromBool(before);
}
