// SPDX-License-Identifier: MIT
//! umask: the bits a new file is made without.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Sets the bits `open` and `mkdir` take out of a new file's mode;
/// what they were.
///
/// SYNOPSIS:
/// ```zig
/// fn umask(base: *LibCBase, mask: libc.mode_t) libc.mode_t
/// ```
///
/// SINCE: 1.2. LVO -1632.
///
/// INPUTS:
/// - `mask`: the bits; its low nine are kept.
///
/// RESULT:
/// The mask before the call. An opener starts with 022.
///
/// BEHAVIOR:
/// The mask is the opener's own, kept in its base. Of a mode, dos
/// keeps the user's three bits alone, so a mask matters only where it
/// takes one of those: 0200 makes every new file one that cannot be
/// written.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: the mask is the opener's.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `libc_open`, `mkdir`, `chmod`
pub fn umask(base: *LibCBase, mask: libc.mode_t) callconv(.c) libc.mode_t {
    const before = base.posix.mask;
    base.posix.mask = mask & 0o777;
    return before;
}
