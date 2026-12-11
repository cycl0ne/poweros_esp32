// SPDX-License-Identifier: MIT
//! wmemcmp: `count` wide characters of two blocks compared by their code
//! points: below 0, 0 or above.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares `count` wide characters of two blocks.
///
/// SYNOPSIS:
/// ```zig
/// fn wmemcmp(base: *LibCBase, a: ?[*]const libc.wchar_t, b: ?[*]const libc.wchar_t, count: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -1364.
///
/// INPUTS:
/// - `a`: the first block; it may be null when `count` is 0.
/// - `b`: the second; likewise.
/// - `count`: how many wide characters are compared.
///
/// RESULT:
/// 0 when they are the same, and for a `count` of 0; -1 when `a` stands
/// first, 1 when `b` does, by the first two that differ.
///
/// BEHAVIOR:
/// `memcmp` for wide characters: a NUL ends nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcsncmp`, `wmemchr`
pub fn wmemcmp(_: *LibCBase, a: ?[*]const libc.wchar_t, b: ?[*]const libc.wchar_t, count: usize) callconv(.c) c_int {
    if (count == 0) return 0;
    for (a.?[0..count], b.?[0..count]) |x, y| {
        if (x != y) return if (x < y) -1 else 1;
    }
    return 0;
}
