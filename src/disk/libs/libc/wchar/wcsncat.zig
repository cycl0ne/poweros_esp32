// SPDX-License-Identifier: MIT
//! wcsncat: at most `count` wide characters of a wide string added to the
//! end of another, and a NUL; `to`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Adds at most `count` wide characters of a wide string to the end of
/// another.
///
/// SYNOPSIS:
/// ```zig
/// fn wcsncat(base: *LibCBase, to: [*:0]libc.wchar_t, from: [*]const libc.wchar_t, count: usize) [*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1316.
///
/// INPUTS:
/// - `to`: a wide string, with room behind it for `count` characters and
///   a NUL.
/// - `from`: the wide string to add; it need not end in a NUL when it has
///   `count` characters.
/// - `count`: the most characters added.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `strncat` for wide strings: a NUL is always written, so up to `count`
/// + 1 characters are.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcscat`, `wcsncpy`
pub fn wcsncat(_: *LibCBase, to: [*:0]libc.wchar_t, from: [*]const libc.wchar_t, count: usize) callconv(.c) [*:0]libc.wchar_t {
    const end = to + _wide.lengthOf(to);
    var at: usize = 0;
    while (at < count and from[at] != 0) : (at += 1) end[at] = from[at];
    end[at] = 0;
    return to;
}
