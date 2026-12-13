// SPDX-License-Identifier: MIT
//! posix_memalign: `size` bytes from the opener's heap at a multiple of
//! `alignment` into `block`; 0, or EINVAL or ENOMEM as the answer.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");

/// Takes `size` bytes from the opener's heap at an address that is a
/// multiple of `alignment`, POSIX's way.
///
/// SYNOPSIS:
/// ```zig
/// fn posix_memalign(base: *LibCBase, block: *?*anyopaque, alignment: usize, size: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -76.
///
/// INPUTS:
/// - `block`: told the block's address; left as it was when the call
///   fails.
/// - `alignment`: what the address is to be a multiple of: a power of
///   two, and a multiple of a pointer's size.
/// - `size`: how many bytes.
///
/// RESULT:
/// 0, and `block` holds the address. EINVAL for an `alignment` that is no
/// power of two or smaller than a pointer, ENOMEM when there is no
/// memory: the number is the answer, and errno is left as it was.
///
/// BEHAVIOR:
/// `aligned_alloc`, with the error as the answer and the block through a
/// pointer.
///
/// CONTEXT:
/// - Waits: for the heap's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the heap's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the caller's until `free` or `realloc` takes it.
///
/// SEE ALSO:
/// `aligned_alloc`, `malloc`, `free`
pub fn posix_memalign(base: *LibCBase, block: *?*anyopaque, alignment: usize, size: usize) callconv(.c) c_int {
    if (alignment < @sizeOf(usize) or !std.math.isPowerOfTwo(alignment)) return libc.EINVAL;
    block.* = _heap.allocAligned(base, size, alignment) orelse return libc.ENOMEM;
    return 0;
}
