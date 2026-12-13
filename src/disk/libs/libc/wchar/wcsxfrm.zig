// SPDX-License-Identifier: MIT
//! wcsxfrm: a wide string made into one that wcscmp orders as wcscoll
//! orders the first: a copy, at most `count` wide characters with the
//! NUL; the length the whole has.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Makes a wide string into one that `wcscmp` orders as `wcscoll` orders
/// the first.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsxfrm(base: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) usize
/// ```
///
/// SINCE: 1.1. LVO -1328.
///
/// INPUTS:
/// - `to`: where the result goes; it may be null when `count` is 0.
/// - `from`: the wide string.
/// - `count`: how many wide characters `to` has room for, the NUL
///   counted.
///
/// RESULT:
/// The length of the whole result, the NUL not counted: it was cut when
/// the answer is `count` or more, and `to` is then not to be used.
///
/// BEHAVIOR:
/// In the "C" locale, the only one, `wcscoll` is `wcscmp`, so the result
/// is the string itself: at most `count` - 1 characters of it and a NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcscmp`, `strxfrm`
pub fn wcsxfrm(_: *LibCBase, to: ?[*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) callconv(.c) usize {
    const length = _wide.lengthOf(from);
    if (count != 0) {
        const out = to.?;
        const copied = @min(length, count - 1);
        @memcpy(out[0..copied], from[0..copied]);
        out[copied] = 0;
    }
    return length;
}
