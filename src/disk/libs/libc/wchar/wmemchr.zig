// SPDX-License-Identifier: MIT
//! wmemchr: the first wide character equal to `character` among `count`;
//! null for none.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the first `character` among `count` wide characters.
///
/// SYNOPSIS:
/// ```zig
/// fn wmemchr(base: *LibCBase, block: ?[*]const libc.wchar_t, character: libc.wchar_t, count: usize) ?[*]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1360.
///
/// INPUTS:
/// - `block`: the wide characters; it may be null when `count` is 0.
/// - `character`: the character looked for.
/// - `count`: how many wide characters are looked at.
///
/// RESULT:
/// The address of the first such character; null when none of the `count`
/// is it.
///
/// BEHAVIOR:
/// `memchr` for wide characters: a NUL ends nothing.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcschr`, `wmemcmp`
pub fn wmemchr(_: *LibCBase, block: ?[*]const libc.wchar_t, character: libc.wchar_t, count: usize) callconv(.c) ?[*]libc.wchar_t {
    const items = block orelse return null;
    for (items[0..count], 0..) |one, at| {
        if (one == character) return @constCast(items + at);
    }
    return null;
}
