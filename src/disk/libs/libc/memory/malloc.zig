// SPDX-License-Identifier: MIT
//! malloc: a block from the opener's heap.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Takes a block of memory from the opener's heap.
///
/// SYNOPSIS:
/// ```zig
/// fn malloc(base: *LibCBase, size: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `size`: how many bytes; 0 gets a block of no bytes, with an address
///   of its own.
///
/// RESULT:
/// The block, aligned to 16 bytes, its content whatever it was. Null,
/// errno ENOMEM, when there is no memory.
///
/// BEHAVIOR:
/// The heap is an exec pool the base was opened with: a block comes out
/// of a puddle of 64 KiB, and one of 16 KiB or more is memory of its own.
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
/// `calloc`, `realloc`, `free`
pub fn malloc(base: *LibCBase, size: usize) callconv(.c) ?*anyopaque {
    return _heap.alloc(base, size) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
}
