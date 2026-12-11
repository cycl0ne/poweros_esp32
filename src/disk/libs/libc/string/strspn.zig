// SPDX-License-Identifier: MIT
//! strspn: how many bytes at the start of a string are all in `set`.

const LibCBase = @import("../libc_base.zig").LibCBase;
const _bytes = @import("_bytes.zig");

/// Counts the bytes at the start of a string that are all in `set`.
///
/// SYNOPSIS:
/// ```zig
/// fn strspn(base: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) usize
/// ```
///
/// SINCE: 1.0. LVO -132.
///
/// INPUTS:
/// - `text`: the string.
/// - `set`: the bytes counted, as a string in any order; its NUL is not
///   one of them.
///
/// RESULT:
/// How many bytes of `text`, from its first, are each one of `set`'s:
/// the index of the first byte that is none of them, the string's length
/// when every byte is one. 0 for an empty `set`.
///
/// BEHAVIOR:
/// The set is one of bytes: a UTF-8 character of several bytes in it
/// puts each of its bytes in, not the character. A byte named twice is
/// in it once. The time taken is the two lengths added.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads only its inputs and allocates nothing.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strcspn`, `strpbrk`, `strtok_r`
pub fn strspn(_: *LibCBase, text: [*:0]const u8, set: [*:0]const u8) callconv(.c) usize {
    const members = _bytes.Set.of(set);
    var count: usize = 0;
    // The NUL is in no set, so the string's end ends the count.
    while (members.has(text[count])) count += 1;
    return count;
}
