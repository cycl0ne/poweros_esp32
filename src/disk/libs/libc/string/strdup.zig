// SPDX-License-Identifier: MIT
//! strdup: a copy of a string on the opener's heap, to be freed.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");
const _bytes = @import("_bytes.zig");

/// Makes a copy of a string on the opener's heap.
///
/// SYNOPSIS:
/// ```zig
/// fn strdup(base: *LibCBase, text: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -148.
///
/// INPUTS:
/// - `text`: the string to copy.
///
/// RESULT:
/// The copy: a block of the string's length and one byte, holding its
/// bytes and a NUL. Null, errno ENOMEM, when there is no memory.
///
/// BEHAVIOR:
/// The block is taken as `malloc` takes one, and the string copied into
/// it. An empty string gets a block of one byte, the NUL.
///
/// CONTEXT:
/// - Waits: for the pool's lock while another task uses the heap.
/// - Interrupts: no; it allocates.
/// - Locks: the pool's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The copy is the caller's until `free` or `realloc` takes it; one
/// still out when the library is closed goes with the heap.
///
/// SEE ALSO:
/// `malloc`, `free`, `strcpy`
pub fn strdup(base: *LibCBase, text: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    const length = _bytes.lengthOf(text);
    const copy = _heap.alloc(base, length + 1) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    @memcpy(copy[0..length], text[0..length]);
    copy[length] = 0;
    return @ptrCast(copy);
}
