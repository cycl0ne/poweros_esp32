// SPDX-License-Identifier: MIT
//! wcslen: how many wide characters a wide string has before its NUL.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;
const _wide = @import("_wide.zig");

/// Counts the wide characters of a wide string.
///
/// SYNOPSIS:
/// ```zig
/// fn wcslen(base: *LibCBase, text: [*:0]const libc.wchar_t) usize
/// ```
///
/// SINCE: 1.1. LVO -1300.
///
/// INPUTS:
/// - `text`: the wide string.
///
/// RESULT:
/// How many wide characters stand before the NUL one: characters, not
/// bytes - each is four bytes wide.
///
/// BEHAVIOR:
/// `strlen` for a string of `wchar_t`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wcscpy`, `wmemchr`
pub fn wcslen(_: *LibCBase, text: [*:0]const libc.wchar_t) callconv(.c) usize {
    return _wide.lengthOf(text);
}
