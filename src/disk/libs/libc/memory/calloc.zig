// SPDX-License-Identifier: MIT
//! calloc: a cleared block for a number of items.

const std = @import("std");
const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Takes a cleared block for `count` items from the opener's heap.
///
/// SYNOPSIS:
/// ```zig
/// fn calloc(base: *LibCBase, count: usize, size: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `count`: how many items.
/// - `size`: the bytes of one.
///
/// RESULT:
/// A block of `count` times `size` bytes, every one 0, aligned to 16
/// bytes. Null, errno ENOMEM, when there is no memory or the product
/// does not fit a `size_t`.
///
/// CONTEXT:
/// - Waits: for the heap's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the heap's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// As `malloc`'s block.
///
/// SEE ALSO:
/// `malloc`, `free`
pub fn calloc(base: *LibCBase, count: usize, size: usize) callconv(.c) ?*anyopaque {
    const bytes = std.math.mul(usize, count, size) catch {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    const block = _heap.alloc(base, bytes) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    @memset(block[0..bytes], 0);
    return block;
}
