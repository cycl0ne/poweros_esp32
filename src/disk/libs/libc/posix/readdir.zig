// SPDX-License-Identifier: MIT
//! readdir: the next name of a directory.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _dir = @import("_dir.zig");

/// The next entry of a directory.
///
/// SYNOPSIS:
/// ```zig
/// fn readdir(base: *LibCBase, dir: *libc.DIR) ?*libc.dirent
/// ```
///
/// SINCE: 1.2. LVO -1648.
///
/// INPUTS:
/// - `dir`: a directory of `opendir`'s.
///
/// RESULT:
/// The entry: `d_name`, its name, and `d_type` - DT_DIR, DT_REG, or
/// DT_LNK for a soft link. Null after the last, errno as it was; null
/// with errno ENOMEM or dos's error when the directory cannot be
/// listed.
///
/// BEHAVIOR:
/// The first call has dos list the whole directory (`ExAll`) into the
/// opener's heap; every call answers the next name of that listing, in
/// the order the file system gave them, which is no order to count on.
/// What is made in the directory or deleted from it afterwards changes
/// nothing until `rewinddir`: a program may delete every name it is
/// handed. "." and ".." are not among the names. `d_ino` is 1 for
/// every entry: dos lists names without a number (`stat` has the
/// file's).
///
/// CONTEXT:
/// - Waits: yes at the first call: for the file's handler.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The entry is the directory's, and written over by the next call on
/// that directory.
///
/// SEE ALSO:
/// `opendir`, `rewinddir`, `closedir`, `stat`
pub fn readdir(base: *LibCBase, dir: *libc.DIR) callconv(.c) ?*libc.dirent {
    const one = _dir.of(dir);
    if (!one.listed and !_dir.list(base, one)) return null;
    return _dir.advance(one);
}
