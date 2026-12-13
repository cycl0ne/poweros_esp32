// SPDX-License-Identifier: MIT
//! getpwuid: the user a number stands for.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _user = @import("_user.zig");

/// The user with the number `uid`.
///
/// SYNOPSIS:
/// ```zig
/// fn getpwuid(base: *LibCBase, uid: libc.uid_t) ?*libc.passwd
/// ```
///
/// SINCE: 1.2. LVO -1672.
///
/// INPUTS:
/// - `uid`: the number; 0 is the one user there is.
///
/// RESULT:
/// The user. Null, errno as it was, for any other number; null with
/// errno ENOMEM.
///
/// BEHAVIOR:
/// PowerOS has no users; the library answers one, so that a program
/// that asks for its home directory finds one:
/// - `pw_name`: the variable USER (the process's own or ENV:'s), "root"
///   without one.
/// - `pw_uid`, `pw_gid`: 0, as `getuid` answers.
/// - `pw_dir`: the variable HOME, `SYS:` without one - `/SYS` with
///   POSIX's paths on.
/// - `pw_passwd`, `pw_gecos`, `pw_shell`: empty. The shell is in ROM
///   and is no file.
///
/// CONTEXT:
/// - Waits: yes: for ENV:'s handler, when a variable is looked for
///   there.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the opener's, and filled in anew by the next
/// `getpwuid` or `getpwnam`.
///
/// SEE ALSO:
/// `getpwnam`, `getuid`, `getenv`
pub fn getpwuid(base: *LibCBase, uid: libc.uid_t) callconv(.c) ?*libc.passwd {
    if (uid != _user.id) return null;
    return _user.get(base);
}
