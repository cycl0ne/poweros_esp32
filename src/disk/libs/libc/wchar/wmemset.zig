// SPDX-License-Identifier: MIT
//! wmemset: `count` wide characters set to `character`; `block`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Sets `count` wide characters to `character`.
///
/// SYNOPSIS:
/// ```zig
/// fn wmemset(base: *LibCBase, block: ?[*]libc.wchar_t, character: libc.wchar_t, count: usize) ?[*]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1376.
///
/// INPUTS:
/// - `block`: the wide characters; it may be null when `count` is 0.
/// - `character`: what each is set to.
/// - `count`: how many.
///
/// RESULT:
/// `block`.
///
/// BEHAVIOR:
/// `memset` counted in wide characters, each set to the whole 32 bits of
/// `character`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wmemcpy`
pub fn wmemset(_: *LibCBase, block: ?[*]libc.wchar_t, character: libc.wchar_t, count: usize) callconv(.c) ?[*]libc.wchar_t {
    if (count != 0) @memset(block.?[0..count], character);
    return block;
}
