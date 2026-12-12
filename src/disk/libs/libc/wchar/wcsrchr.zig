// SPDX-License-Identifier: MIT
//! wcsrchr: the last `character` in a wide string, its NUL counted; null
//! for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the last `character` in a wide string.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsrchr(base: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1336.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `character`: the character looked for; the NUL one finds the
///   string's end.
///
/// RESULT:
/// The address of the last such character in `text`; null when there is
/// none.
///
/// BEHAVIOR:
/// `strrchr` for wide strings.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcschr`
pub fn wcsrchr(_: *LibCBase, text: [*:0]const libc.wchar_t, character: libc.wchar_t) callconv(.c) ?[*:0]libc.wchar_t {
    var found: ?[*:0]libc.wchar_t = null;
    var at: usize = 0;
    while (true) : (at += 1) {
        if (text[at] == character) found = @constCast(text + at);
        if (text[at] == 0) return found;
    }
}
