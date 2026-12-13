// SPDX-License-Identifier: MIT
//! libc_errno: where the opener's errno is.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers the address of the opener's errno.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_errno(base: *LibCBase) *c_int
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// RESULT:
/// The address, the same for as long as the base is open.
///
/// BEHAVIOR:
/// errno is one number for each opener of the library, 0 when the base
/// is made. The calls of this library set it when they fail and leave it
/// alone when they do not, as C has it; nothing sets it back to 0. The C
/// header's `errno` is what this address points at, fetched once by the
/// SDK's start.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The number is the base's, and goes with it at `CloseLibrary`.
///
/// NOTES:
/// One errno for an opener, not for each of its tasks: two tasks that
/// share a base share it.
///
/// SEE ALSO:
/// `strerror`
pub fn libc_errno(base: *LibCBase) callconv(.c) *c_int {
    return &base.errno_value;
}
