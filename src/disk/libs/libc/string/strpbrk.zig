// SPDX-License-Identifier: MIT
//! strpbrk: the first byte of a string that is in `set`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Finds the first byte of a string that is in `set`.
///
/// SYNOPSIS:
/// ```zig
/// fn strpbrk(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) ?[*:0]u8
/// ```
///
/// SINCE: 1.0. LVO -108.
///
/// INPUTS:
/// - `text`: the string.
/// - `set`: the bytes looked for, as a string in any order; its NUL is
///   not one of them.
///
/// RESULT:
/// The place of the first byte of `text` that is one of `set`'s: a
/// string itself, the rest of `text` from there. Null when the string
/// has none of them, and for an empty `set`.
///
/// BEHAVIOR:
/// The set is one of bytes, as in `strspn`. The string's NUL is never
/// found. The time taken is the two lengths added.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the string is, as C has it.
///
/// SEE ALSO:
/// `strcspn`, `strchr`, `strtok_r`
pub fn strpbrk(_: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) callconv(.c) ?[*:0]u8 {
    const members = _bytes.Set.of(set);
    var at = text;
    while (at[0] != 0) : (at += 1) {
        if (members.has(at[0])) return @constCast(at);
    }
    return null;
}
