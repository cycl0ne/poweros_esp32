// SPDX-License-Identifier: MIT
//! aligned_alloc: `size` bytes from the opener's heap at an address that
//! is a multiple of `alignment`, a power of two; null with errno EINVAL
//! or ENOMEM.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Takes `size` bytes from the opener's heap at an address that is a
/// multiple of `alignment`.
///
/// SYNOPSIS:
/// ```zig
/// fn aligned_alloc(base: *LibCBase, alignment: usize, size: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -72.
///
/// INPUTS:
/// - `alignment`: what the address is to be a multiple of: a power of
///   two.
/// - `size`: how many bytes; it need not be a multiple of `alignment`.
///
/// RESULT:
/// The block, its content whatever it was. Null with errno EINVAL for an
/// `alignment` that is 0 or no power of two, ENOMEM when there is no
/// memory.
///
/// BEHAVIOR:
/// A block of `malloc` with its address chosen: every block is aligned to
/// 16 bytes already, and one that wants more is cut out of a pool block
/// that much longer. `free` takes it as any block. `realloc` takes it
/// too, and a block it has to move is then aligned as `malloc`'s are - to
/// 16 bytes, not to `alignment`.
///
/// CONTEXT:
/// - Waits: for the pool's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the pool's own, so two tasks may share a base's heap.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The caller's until `free` or `realloc` takes it; what is still out
/// when the library is closed goes with the heap.
///
/// SEE ALSO:
/// `posix_memalign`, `malloc`, `free`
pub fn aligned_alloc(base: *LibCBase, alignment: usize, size: usize) callconv(.c) ?*anyopaque {
    if (alignment == 0 or !std.math.isPowerOfTwo(alignment)) {
        _errno.set(base, libc.EINVAL);
        return null;
    }
    return _heap.allocAligned(base, size, alignment) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
}
