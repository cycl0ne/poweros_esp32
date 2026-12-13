// SPDX-License-Identifier: MIT
//! wcspbrk: the first wide character of a wide string that is in `set`;
//! null for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the first wide character of a wide string that is in `set`.
///
/// SYNOPSIS:
/// ```zig
/// fn wcspbrk(base: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) ?[*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1352.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `set`: the characters looked for.
///
/// RESULT:
/// The address of the first character of `text` that is one of `set`;
/// null when there is none.
///
/// BEHAVIOR:
/// `strpbrk` for wide strings.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The set is looked through for each character of the text: the time
/// grows with the product of the two lengths.
///
/// SEE ALSO:
/// `wcscspn`, `wcschr`
pub fn wcspbrk(_: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) callconv(.c) ?[*:0]libc.wchar_t {
    var at: usize = 0;
    while (text[at] != 0) : (at += 1) {
        if (has(set, text[at])) return @constCast(text + at);
    }
    return null;
}

/// Whether `character` is one of a set's.
fn has(set: [*:0]const libc.wchar_t, character: libc.wchar_t) bool {
    var at: usize = 0;
    while (set[at] != 0) : (at += 1) {
        if (set[at] == character) return true;
    }
    return false;
}
