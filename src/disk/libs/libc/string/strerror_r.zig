// SPDX-License-Identifier: MIT
//! strerror_r: what an errno value means, copied into `buffer`; 0, EINVAL
//! for a number that is no errno value, ERANGE when the text was cut.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");
const strerror = @import("strerror.zig").strerror;

/// Copies what an errno value means into a buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn strerror_r(base: *LibCBase, code: c_int, buffer: [*]u8, size: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -208.
///
/// INPUTS:
/// - `code`: an errno value, one of `E*`, or 0.
/// - `buffer`: where the text goes.
/// - `size`: how many bytes the buffer has, the NUL counted.
///
/// RESULT:
/// 0. EINVAL for a number that is none of the library's errno values: the
/// buffer then says "Unknown error". ERANGE when the text did not fit:
/// the buffer holds its beginning, with a NUL when `size` is not 0. errno
/// itself is left as it is.
///
/// BEHAVIOR:
/// POSIX's `strerror_r`, the one that answers a number: the text is
/// `strerror`'s, copied.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// `strerror`'s own texts are constants of the library, so it is as safe
/// from several tasks as this call is. GNU's `strerror_r`, which answers
/// a `char *`, is not here.
///
/// SEE ALSO:
/// `strerror`
pub fn strerror_r(base: *LibCBase, code: c_int, buffer: [*]u8, size: usize) callconv(.c) c_int {
    const text = strerror(base, code);
    const length = _bytes.lengthOf(text);
    const unknown = code != 0 and text == strerror(base, -1);
    if (size != 0) {
        const count = @min(length, size - 1);
        @memcpy(buffer[0..count], text[0..count]);
        buffer[count] = 0;
    }
    if (length >= size) return libc.ERANGE;
    return if (unknown) libc.EINVAL else 0;
}
