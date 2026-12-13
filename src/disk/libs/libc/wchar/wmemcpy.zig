// SPDX-License-Identifier: MIT
//! wmemcpy: `count` wide characters copied; `to`. The two must not
//! overlap.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies `count` wide characters.
///
/// SYNOPSIS:
/// ```zig
/// fn wmemcpy(base: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) ?[*]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1368.
///
/// INPUTS:
/// - `to`: where they go; it may be null when `count` is 0.
/// - `from`: the wide characters; likewise.
/// - `count`: how many.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `memcpy` counted in wide characters. The two blocks must not overlap;
/// `wmemmove` copies ones that do.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wmemmove`, `wcscpy`
pub fn wmemcpy(_: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) callconv(.c) ?[*]libc.wchar_t {
    if (count != 0) @memcpy(to.?[0..count], from.?[0..count]);
    return to;
}
