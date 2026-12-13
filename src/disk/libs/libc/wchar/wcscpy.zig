// SPDX-License-Identifier: MIT
//! wcscpy: a wide string copied with its NUL; `to`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies a wide string with its NUL.
///
/// SYNOPSIS:
/// ```zig
/// fn wcscpy(base: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t) [*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1304.
///
/// INPUTS:
/// - `to`: where the copy goes: room for the string and its NUL.
/// - `from`: the wide string.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `strcpy` for wide strings. The two must not overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcsncpy`, `wcscat`, `wmemcpy`
pub fn wcscpy(_: *LibCBase, to: [*]libc.wchar_t, from: [*:0]const libc.wchar_t) callconv(.c) [*:0]libc.wchar_t {
    var at: usize = 0;
    while (from[at] != 0) : (at += 1) to[at] = from[at];
    to[at] = 0;
    return @ptrCast(to);
}
