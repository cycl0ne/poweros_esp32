// SPDX-License-Identifier: MIT
//! wcsncpy: at most `count` wide characters of a wide string copied, the
//! rest of `count` filled with NULs; `to`. No NUL when the string is
//! longer.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies at most `count` wide characters of a wide string and fills up
/// with NULs.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsncpy(base: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) [*]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1308.
///
/// INPUTS:
/// - `to`: where the copy goes: `count` wide characters.
/// - `from`: the wide string.
/// - `count`: how many wide characters are written, no more and no fewer.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `strncpy` for wide strings: a string of `count` characters or more
/// leaves `to` without a NUL.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcscpy`, `wcsncat`
pub fn wcsncpy(_: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t, count: usize) callconv(.c) [*]libc.wchar_t {
    var at: usize = 0;
    while (at < count and from[at] != 0) : (at += 1) to[at] = from[at];
    while (at < count) : (at += 1) to[at] = 0;
    return to;
}
