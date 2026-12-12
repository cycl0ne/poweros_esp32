// SPDX-License-Identifier: MIT
//! free: a block given back to the opener's heap.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");

/// Gives a block back to the opener's heap.
///
/// SYNOPSIS:
/// ```zig
/// fn free(base: *LibCBase, block: ?*anyopaque) void
/// ```
///
/// SINCE: 1.0. LVO -68.
///
/// INPUTS:
/// - `block`: a block of `malloc`, `calloc`, `realloc` or `strdup`, of
///   this base; null does nothing.
///
/// BEHAVIOR:
/// The block is the heap's again, made one with the free bytes in front
/// of it and behind it. A block of 32 KiB or more goes back to the
/// system at once; a region of the heap does when nothing of it is in
/// use any more, but for one that is kept for the next `malloc`. A
/// block of another base, one freed before, or an address `malloc`
/// never answered is not noticed: the heap takes what stands in front
/// of it for a block's header.
///
/// CONTEXT:
/// - Waits: for the heap's lock while another task uses the heap.
/// - Interrupts: no.
/// - Locks: the heap's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block is the heap's again; nothing of it may be used.
///
/// SEE ALSO:
/// `malloc`, `realloc`
pub fn free(base: *LibCBase, block: ?*anyopaque) callconv(.c) void {
    _heap.release(base, @ptrCast(block orelse return));
}
