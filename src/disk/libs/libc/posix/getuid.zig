// SPDX-License-Identifier: MIT
//! getuid: the number of the user.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _user = @import("_user.zig");

/// The number of the user the program runs as.
///
/// SYNOPSIS:
/// ```zig
/// fn getuid(base: *LibCBase) libc.uid_t
/// ```
///
/// SINCE: 1.2. LVO -1684.
///
/// RESULT:
/// 0.
///
/// BEHAVIOR:
/// PowerOS has no users and keeps nobody from anything: everyone is
/// the one user `getpwuid(0)` describes. `geteuid`, `getgid` and
/// `getegid` are this call under other names, and answer 0 as well.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// A program that refuses to run as user 0 refuses to run here.
///
/// SEE ALSO:
/// `getpwuid`, `getpid`
pub fn getuid(base: *LibCBase) callconv(.c) libc.uid_t {
    _ = base;
    return _user.id;
}
