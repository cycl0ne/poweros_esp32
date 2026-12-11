// SPDX-License-Identifier: MIT
//! wcscspn: how many wide characters at the start of a wide string are
//! none of `set`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Counts the wide characters at the start of a wide string that are none
/// of `set`.
///
/// SYNOPSIS:
/// ```zig
/// fn wcscspn(base: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1348.
///
/// INPUTS:
/// - `text`: the wide string.
/// - `set`: the characters that end the count.
///
/// RESULT:
/// The length of the longest beginning of `text` that holds no character
/// of `set`: the string's length when it holds none.
///
/// BEHAVIOR:
/// `strcspn` for wide strings.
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
/// `wcsspn`, `wcspbrk`
pub fn wcscspn(_: *LibCBase, text: [*:0]const libc.wchar_t, set: [*:0]const libc.wchar_t) callconv(.c) usize {
    var at: usize = 0;
    while (text[at] != 0 and !has(set, text[at])) at += 1;
    return at;
}

/// Whether `character` is one of a set's.
fn has(set: [*:0]const libc.wchar_t, character: libc.wchar_t) bool {
    var at: usize = 0;
    while (set[at] != 0) : (at += 1) {
        if (set[at] == character) return true;
    }
    return false;
}
