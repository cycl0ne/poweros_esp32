// SPDX-License-Identifier: MIT
//! wcscmp: two wide strings compared by their code points: below 0, 0 or
//! above.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Compares two wide strings by their code points.
///
/// SYNOPSIS:
/// ```zig
/// fn wcscmp(base: *LibCBase, a: [*:0]const libc.wchar_t, b: [*:0]const libc.wchar_t) c_int
/// ```
///
/// SINCE: 1.1. LVO -1320.
///
/// INPUTS:
/// - `a`: the first wide string.
/// - `b`: the second.
///
/// RESULT:
/// 0 when the strings are the same, -1 when `a` stands first and 1 when
/// `b` does: by the first two characters that differ, each as the number
/// of its code point.
///
/// BEHAVIOR:
/// `strcmp` for wide strings. The order is that of Unicode's code points,
/// which is also the order of the strings' UTF-8 bytes. `wcscoll` is this
/// call under a second name: the only locale is "C".
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcsncmp`, `wmemcmp`, `wcsxfrm`
pub fn wcscmp(_: *LibCBase, a: [*:0]const libc.wchar_t, b: [*:0]const libc.wchar_t) callconv(.c) c_int {
    var at: usize = 0;
    while (a[at] == b[at]) : (at += 1) {
        if (a[at] == 0) return 0;
    }
    return if (a[at] < b[at]) -1 else 1;
}
