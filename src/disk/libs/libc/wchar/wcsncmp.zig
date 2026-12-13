// SPDX-License-Identifier: MIT
//! wcsncmp: at most `count` wide characters of two wide strings compared
//! by their code points.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares at most `count` wide characters of two wide strings.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsncmp(base: *LibCBase, a: [*]const libc.wchar_t, b: [*]const libc.wchar_t, count: usize) c_int
/// ```
///
/// SINCE: 1.1. LVO -1324.
///
/// INPUTS:
/// - `a`: the first wide string; it need not end in a NUL when it has
///   `count` characters.
/// - `b`: the second, likewise.
/// - `count`: the most characters compared.
///
/// RESULT:
/// 0 when the first `count` characters are the same or both strings end
/// before a difference; else -1 or 1, as `wcscmp`.
///
/// BEHAVIOR:
/// `strncmp` for wide strings: nothing past `count` or past a NUL is
/// read.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcscmp`, `wmemcmp`
pub fn wcsncmp(_: *LibCBase, a: [*]const libc.wchar_t, b: [*]const libc.wchar_t, count: usize) callconv(.c) c_int {
    var at: usize = 0;
    while (at < count) : (at += 1) {
        if (a[at] != b[at]) return if (a[at] < b[at]) -1 else 1;
        if (a[at] == 0) return 0;
    }
    return 0;
}
