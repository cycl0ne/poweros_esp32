// SPDX-License-Identifier: MIT
//! strndup: a copy of at most `most` bytes of a string on the opener's
//! heap, with a NUL, to be freed; null, errno ENOMEM, when there is no
//! memory.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");
const _errno = @import("../context/_errno.zig");

/// Copies at most `most` bytes of a string onto the opener's heap.
///
/// SYNOPSIS:
/// ```zig
/// fn strndup(base: *LibCBase, text: [*]const u8, most: usize) ?[*:0]u8
/// ```
///
/// SINCE: 1.1. LVO -172.
///
/// INPUTS:
/// - `text`: the string; it need not end in a NUL when it has `most`
///   bytes.
/// - `most`: the most bytes copied.
///
/// RESULT:
/// The copy: the string's bytes up to its NUL or `most` of them,
/// whichever comes first, and a NUL. Null with errno ENOMEM when there is
/// no memory.
///
/// BEHAVIOR:
/// No byte past `most` or past the NUL is read. The block is as long as
/// the copy needs, not `most` + 1 bytes.
///
/// CONTEXT:
/// - Waits: for the pool's lock.
/// - Interrupts: no: it allocates.
/// - Locks: the heap's own.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The copy is the caller's, to give back with `free`; what is left goes
/// with the heap when the library is closed.
///
/// SEE ALSO:
/// `strdup`, `strnlen`, `free`
pub fn strndup(base: *LibCBase, text: [*]const u8, most: usize) callconv(.c) ?[*:0]u8 {
    var length: usize = 0;
    while (length < most and text[length] != 0) length += 1;
    const copy = _heap.alloc(base, length + 1) orelse {
        _errno.set(base, libc.ENOMEM);
        return null;
    };
    @memcpy(copy[0..length], text[0..length]);
    copy[length] = 0;
    return @ptrCast(copy);
}
