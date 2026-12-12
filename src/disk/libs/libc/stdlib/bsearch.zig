// SPDX-License-Identifier: MIT
//! bsearch: the item equal to `key` among `count` sorted items, by
//! `compare`.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Finds the item equal to `key` among `count` sorted items, by
/// `compare`.
///
/// SYNOPSIS:
/// ```zig
/// fn bsearch(base: *LibCBase, key: *const anyopaque, items: ?*const anyopaque, count: usize, size: usize, compare: libc.CompareFn) ?*anyopaque
/// ```
///
/// SINCE: 1.0. LVO -300.
///
/// INPUTS:
/// - `key`: what is looked for. It need not be an item: `compare` is all
///   that looks at it.
/// - `items`: the first item of the array, sorted in rising order by
///   `compare`; null is allowed with a `count` of 0 alone.
/// - `count`: how many items there are.
/// - `size`: how many bytes each one has.
/// - `compare`: called with `key` first and the address of an item
///   second, answers below 0, 0 or above as the key stands before, with
///   or after that item.
///
/// RESULT:
/// The address of an item `compare` answers 0 for; null when there is
/// none, and for a `count` of 0.
///
/// BEHAVIOR:
/// The array is halved until the item is found or nothing is left:
/// `compare` is called at most once more than log2 of `count`. Of
/// several items equal to the key, any one may be the one found, not
/// the first of them by rule. An array that is not in the order
/// `compare` gives is searched all the same and may hide an item that
/// is in it.
///
/// CONTEXT:
/// - Waits: not in itself; `compare` is the caller's.
/// - Interrupts: safe in itself; nothing is allocated.
/// - Locks: none taken; the caller keeps other tasks off the array.
/// - Process: a Task will do.
///
/// NOTES:
/// The result is not `const` though the array is, as C has it.
///
/// SEE ALSO:
/// `qsort`
pub fn bsearch(_: *LibCBase, key: *const anyopaque, items: ?*const anyopaque, count: usize, size: usize, compare: libc.CompareFn) callconv(.c) ?*anyopaque {
    const bytes: [*]const u8 = @ptrCast(items orelse return null);
    // The item, if there is one, stands from `low` up to before `high`.
    var low: usize = 0;
    var high = count;
    while (low < high) {
        const middle = low + (high - low) / 2;
        const item = bytes + middle * size;
        const order = compare(key, item);
        if (order == 0) return @constCast(item);
        if (order < 0) high = middle else low = middle + 1;
    }
    return null;
}
