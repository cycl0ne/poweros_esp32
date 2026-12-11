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
/// The block goes back to the base's pool. A block of another base, one
/// freed before, or an address `malloc` never answered is not noticed:
/// the pool is handed whatever stands in front of it.
///
/// CONTEXT:
/// - Waits: for the pool's lock while another task uses the heap.
/// - Interrupts: no.
/// - Locks: the pool's own.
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
