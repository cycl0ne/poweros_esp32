// SPDX-License-Identifier: MIT
//! realloc: a block made longer or shorter.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Makes a block of the opener's heap `size` bytes long.
///
/// SYNOPSIS:
/// ```zig
/// fn realloc(base: *LibCBase, block: ?*anyopaque, size: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -64.
///
/// INPUTS:
/// - `block`: a block of `malloc`, `calloc` or `realloc`; null makes a
///   new one, as `malloc` does.
/// - `size`: how long it is to be; 0 gives the block back.
///
/// RESULT:
/// The block, where it was or moved, its bytes kept up to the shorter of
/// the two lengths. Null, errno ENOMEM, when there is no memory: the
/// block is then as it was, and still the caller's. Null, errno
/// untouched, for a `size` of 0: the block is freed.
///
/// BEHAVIOR:
/// A block made shorter stays where it is, and what it gives up is
/// free again. One made longer stays too when the bytes behind it are
/// free; else it moves: a new block, the bytes copied, the old one
/// freed. A block of 32 KiB or more is memory of its own: it moves
/// when it grows, and when it is made shorter than half of what it
/// was, so that the rest goes back to the system. A block of
/// `aligned_alloc` made shorter stays as it is.
///
/// CONTEXT:
/// - Waits: for the heap's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the heap's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The block answered is the caller's; the one handed in is not any
/// more, unless null came back for want of memory.
///
/// SEE ALSO:
/// `malloc`, `free`
pub fn realloc(base: *LibCBase, block: ?*anyopaque, size: usize) callconv(.c) ?*anyopaque {
    const had: [*]u8 = @ptrCast(block orelse {
        return _heap.alloc(base, size) orelse {
            _errno.set(base, libc.ENOMEM);
            return null;
        };
    });
    if (size == 0) {
        _heap.release(base, had);
        return null;
    }
    return _heap.resize(base, had, size) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
}
