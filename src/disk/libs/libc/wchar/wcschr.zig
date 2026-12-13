// SPDX-License-Identifier: MIT
//! wcschr: the first `character` in a wide string, its NUL counted; null
//! for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the first `character` in a wide string.
///
/// SYNOPSIS:
/// ```zig
/// fn wcschr(base: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1332.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `character`: the character looked for; the NUL one finds the
///   string's end.
///
/// RESULT:
/// The address of the first such character in `text`; null when there is
/// none.
///
/// BEHAVIOR:
/// `strchr` for wide strings.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcsrchr`, `wmemchr`, `wcsstr`
pub fn wcschr(_: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) callconv(.c) ?[*:0]libc.wchar_t {
    var at: usize = 0;
    while (true) : (at += 1) {
        if (text[at] == character) return @constCast(text + at);
        if (text[at] == 0) return null;
    }
}
