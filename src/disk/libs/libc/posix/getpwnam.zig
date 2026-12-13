// SPDX-License-Identifier: MIT
//! getpwnam: the user a name stands for.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _user = @import("_user.zig");

/// The user called `name`.
///
/// SYNOPSIS:
/// ```zig
/// fn getpwnam(base: *LibCBase, name: [*:0]const u8) ?*libc.passwd
/// ```
///
/// SINCE: 1.2. LVO -1676.
///
/// INPUTS:
/// - `name`: the user's name, letter for letter.
///
/// RESULT:
/// The user, as `getpwuid(0)` answers it, when `name` is its name
/// (the variable USER, or "root"). Null, errno as it was, for any
/// other name; null with errno ENOMEM.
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
/// `getpwuid`
pub fn getpwnam(base: *LibCBase, name: [*:0]const u8) callconv(.c) ?*libc.passwd {
    const user = _user.get(base) orelse return null;
    if (!std.mem.eql(u8, std.mem.span(name), std.mem.span(user.pw_name.?))) return null;
    return user;
}
