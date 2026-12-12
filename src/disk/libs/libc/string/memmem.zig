// SPDX-License-Identifier: MIT
//! memmem: the first place the bytes of `part` stand in a block; null for
//! none, the block itself for an empty part.

const LibCBase = @import("../libc_base.zig").LibCBase;
const find = @import("strstr.zig").find;

/// Finds the first place a run of bytes stands in a block.
///
/// SYNOPSIS:
/// ```zig
/// fn memmem(base: *LibCBase, block: ?*const anyopaque, length: usize, part: ?*const anyopaque, part_length: usize) ?*anyopaque
/// ```
///
/// SINCE: 1.1. LVO -188.
///
/// INPUTS:
/// - `block`: the bytes searched; it may be null when `length` is 0.
/// - `length`: how many they are.
/// - `part`: the bytes looked for; it may be null when `part_length` is
///   0.
/// - `part_length`: how many they are.
///
/// RESULT:
/// The address in `block` where the first run equal to `part` begins.
/// `block` for a `part_length` of 0. Null when there is none, or the part
/// is longer than the block.
///
/// BEHAVIOR:
/// `strstr` for bytes that may hold NULs, by the same two-way search: the
/// time grows with the two lengths and not with their product, and no
/// memory is taken.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: safe. It reads and writes only what it is handed.
/// - Locks: none.
/// - Process: a Task will do.
///
/// SEE ALSO:
/// `strstr`, `memchr`
pub fn memmem(_: *LibCBase, block: ?*const anyopaque, length: usize, part: ?*const anyopaque, part_length: usize) callconv(.c) ?*anyopaque {
    if (part_length == 0) return @constCast(block);
    if (length < part_length) return null;
    const text: [*]const u8 = @ptrCast(block.?);
    const wanted: [*]const u8 = @ptrCast(part.?);
    if (part_length == 1) {
        for (text[0..length], 0..) |one, at| {
            if (one == wanted[0]) return @constCast(text + at);
        }
        return null;
    }
    const at = find(text[0..length], wanted[0..part_length]) orelse return null;
    return @constCast(text + at);
}
