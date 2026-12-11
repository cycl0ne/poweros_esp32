// SPDX-License-Identifier: MIT
//! strcspn: how many bytes at the start of a string are none of `set`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Counts the bytes at the start of a string that are none of `set`.
///
/// SYNOPSIS:
/// ```zig
/// fn strcspn(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) usize
/// ```
///
/// SINCE: 1.0. LVO -104.
///
/// INPUTS:
/// - `text`: the string.
/// - `set`: the bytes that end the count, as a string in any order; its
///   NUL is not one of them.
///
/// RESULT:
/// How many bytes of `text`, from its first, are none of `set`'s: the
/// index of the first byte that is one of them, the string's length when
/// none is - and so for an empty `set`.
///
/// BEHAVIOR:
/// The set is one of bytes, as in `strspn`. `text[strcspn(text, "\n")] =
/// 0` cuts a line at its newline, and leaves one without a newline as it
/// was. The time taken is the two lengths added.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strspn`, `strpbrk`, `strchr`
pub fn strcspn(_: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) callconv(.c) usize {
    const members = _bytes.Set.of(set);
    var count: usize = 0;
    while (text[count] != 0 and !members.has(text[count])) count += 1;
    return count;
}
