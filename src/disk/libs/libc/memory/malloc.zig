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
/// The heap is the base's own (`memory/_heap.zig`): a block is cut out
/// of a region - 64 KiB the first, later ones up to 1 MiB - taken from
/// an exec pool the base was opened with, and one of 32 KiB or more is
/// memory of its own. A free block that is long enough is found in a
/// time that does not grow with the heap: a program may keep hundreds
/// of thousands of blocks.
///
/// CONTEXT:
/// - Waits: for the heap's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the heap's own, so two tasks may share a base's heap.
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
