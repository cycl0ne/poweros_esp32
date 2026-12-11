// SPDX-License-Identifier: MIT
//! libc_h_errno: where the opener's h_errno is.

const LibCBase = @import("../libc_base.zig").LibCBase;

/// Answers the address of the opener's `h_errno`.
///
/// SYNOPSIS:
/// ```zig
/// fn libc_h_errno(base: *LibCBase) *c_int
/// ```
///
/// SINCE: 1.3. LVO -1808.
///
/// RESULT:
/// Where the number is: HOST_NOT_FOUND, TRY_AGAIN, NO_RECOVERY or
/// NO_DATA after a `gethostbyname` that found nothing, 0 before the
/// first.
///
/// BEHAVIOR:
/// `netdb.h`'s `h_errno` is this call, followed: a number of the
/// opener's own, as errno is. Only `gethostbyname` sets it.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The number is in the opener's base, there for as long as the
/// library is open.
///
/// SEE ALSO:
/// `gethostbyname`, `libc_errno`
pub fn libc_h_errno(base: *LibCBase) callconv(.c) *c_int {
    return &base.posix.sockets.host_error;
}
