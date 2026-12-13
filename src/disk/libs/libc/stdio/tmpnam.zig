// SPDX-License-Identifier: MIT
//! tmpnam: a name in T: that no file has, written into `buffer` (L_tmpnam
//! bytes) or into the opener's own; null when none was found.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _temporary = @import("_temporary.zig");

/// Makes a name in `T:` that no file has.
///
/// SYNOPSIS:
/// ```zig
/// fn tmpnam(base: *LibCBase, buffer: ?[*]u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -476.
///
/// INPUTS:
/// - `buffer`: where the name goes: `L_tmpnam` (40) bytes at least. Null
///   to have it in a buffer of the opener's base.
///
/// RESULT:
/// The name, a string: `buffer`, or the base's own buffer when `buffer`
/// is null. Null when no free name was found.
///
/// BEHAVIOR:
/// The name is `T:tmp`, the opener's task and a count in hexadecimal: no
/// file had it when the call looked (dos's `Lock`), and no other call of
/// this opener will make it again. Nothing is created.
///
/// CONTEXT:
/// - Waits: yes: for `T:`'s handler.
/// - Interrupts: no.
/// - Locks: none taken; none may be held around it.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The base's own buffer is written anew by the next call with a null
/// `buffer`; it is there until the library is closed.
///
/// BUGS:
/// Between the call and the `fopen` that uses the name another program
/// may make a file of that name. `tmpfile` makes and opens its file in
/// one step of the library's, and `fopen` with "wx" refuses a name that
/// is there.
///
/// SEE ALSO:
/// `tmpfile`, `fopen`
pub fn tmpnam(base: *LibCBase, buffer: ?[*]u8) callconv(.c) ?[*:0]u8 {
    const name: *_temporary.Name = if (buffer) |given| @ptrCast(given) else &base.more.temporary.name;
    if (!_temporary.makeName(base, name)) return null;
    return @ptrCast(name);
}
