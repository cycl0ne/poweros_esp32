// SPDX-License-Identifier: MIT
//! rewinddir: a directory read from its first name again.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _dir = @import("_dir.zig");

/// Sets a directory back to its first entry.
///
/// SYNOPSIS:
/// ```zig
/// fn rewinddir(base: *LibCBase, dir: *libc.DIR) void
/// ```
///
/// SINCE: 1.2. LVO -1652.
///
/// INPUTS:
/// - `dir`: a directory of `opendir`'s.
///
/// BEHAVIOR:
/// The listing `readdir` made is dropped: the next `readdir` has dos
/// list the directory again, as it is then.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: the heap's.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `readdir`, `opendir`
pub fn rewinddir(base: *LibCBase, dir: *libc.DIR) callconv(.c) void {
    _dir.forget(base, _dir.of(dir));
}
