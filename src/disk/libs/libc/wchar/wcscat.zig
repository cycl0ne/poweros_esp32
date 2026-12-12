// SPDX-License-Identifier: MIT
//! wcscat: a wide string added to the end of another; `to`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Adds a wide string to the end of another.
///
/// SYNOPSIS:
/// ```zig
/// fn wcscat(base: *LibCBase, to: [*:0]libc.wchar_t, from: [*:0]const libc.wchar_t) [*:0]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1312.
///
/// INPUTS:
/// - `to`: a wide string, with room behind it for `from` and a NUL.
/// - `from`: the wide string to add.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `strcat` for wide strings. The two must not overlap.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcsncat`, `wcscpy`
pub fn wcscat(_: *LibCBase, to: [*:0]libc.wchar_t, from: [*:0]const libc.wchar_t) callconv(.c) [*:0]libc.wchar_t {
    const end = to + _wide.lengthOf(to);
    var at: usize = 0;
    while (from[at] != 0) : (at += 1) end[at] = from[at];
    end[at] = 0;
    return to;
}
