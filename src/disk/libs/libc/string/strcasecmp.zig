// SPDX-License-Identifier: MIT
//! strcasecmp: two strings compared with ASCII's capitals taken as small
//! letters: below 0, 0 or above.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Compares two strings with ASCII's capitals taken as small letters.
///
/// SYNOPSIS:
/// ```zig
/// fn strcasecmp(base: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) c_int
/// ```
///
/// SINCE: 1.1. LVO -164.
///
/// INPUTS:
/// - `a`: the first string.
/// - `b`: the second.
///
/// RESULT:
/// 0 when the strings are the same but for the case of ASCII's letters.
/// Otherwise the difference of the first two bytes that differ, each as
/// an unsigned byte and a capital as its small letter: below 0 when `a`
/// stands first, above when `b` does.
///
/// BEHAVIOR:
/// `strcmp` on the bytes as `tolower` would make them: `A` to `Z` are
/// compared as `a` to `z`, every other byte as it is. So the order is
/// that of the small letters - `_` stands before `a`, and `Z` after it. A
/// byte above 127 has no case here: `Ä` and `ä`, two bytes each in UTF-8,
/// are different strings.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The "C" locale is the only one, so the folding is ASCII's. For names
/// as dos compares them - by Unicode's folding - there is
/// utility.library's `Stricmp`.
///
/// SEE ALSO:
/// `strncasecmp`, `strcasestr`, `strcmp`
pub fn strcasecmp(_: *LibCBase, a: [*:0]const u8, b: [*:0]const u8) callconv(.c) c_int {
    var at: usize = 0;
    while (true) : (at += 1) {
        const x = _bytes.lowerOf(a[at]);
        const y = _bytes.lowerOf(b[at]);
        if (x != y or x == 0) return @as(c_int, x) - @as(c_int, y);
    }
}
