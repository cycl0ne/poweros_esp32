// SPDX-License-Identifier: MIT
//! wmemmove: `count` wide characters copied, also when the two blocks
//! overlap; `to`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Copies `count` wide characters that may overlap.
///
/// SYNOPSIS:
/// ```zig
/// fn wmemmove(base: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) ?[*]libc.wchar_t
/// ```
///
/// SINCE: 1.1. LVO -1372.
///
/// INPUTS:
/// - `to`: where they go; it may be null when `count` is 0.
/// - `from`: the wide characters; likewise.
/// - `count`: how many.
///
/// RESULT:
/// `to`.
///
/// BEHAVIOR:
/// `memmove` counted in wide characters: the copy is right whichever of
/// the two blocks begins first.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `wmemcpy`
pub fn wmemmove(_: *LibCBase, to: ?[*]libc.wchar_t, from: ?[*]const libc.wchar_t, count: usize) callconv(.c) ?[*]libc.wchar_t {
    if (count == 0) return to;
    const out = to.?;
    const in = from.?;
    if (@intFromPtr(out) <= @intFromPtr(in)) {
        var at: usize = 0;
        while (at < count) : (at += 1) out[at] = in[at];
    } else {
        var at: usize = count;
        while (at > 0) {
            at -= 1;
            out[at] = in[at];
        }
    }
    return to;
}
