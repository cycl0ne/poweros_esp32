// SPDX-License-Identifier: MIT
//! qsort: `count` items of `size` bytes sorted in place by `compare`.
//!
//! The sort is a heapsort: the items are made a heap, the highest on
//! top, and then the top is put behind the rest again and again, the
//! heap mended each time. It needs no memory beyond a few numbers and no
//! stack that grows with the count - a task's stack is small - and it
//! takes `count` times its logarithm in comparisons whatever order the
//! items come in: no input makes it slow.

const sdk = @import("sdk");
const libc = sdk.libc;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// Sorts `count` items of `size` bytes in place by `compare`.
///
/// SYNOPSIS:
/// ```zig
/// fn qsort(base: *LibCBase, items: ?*anyopaque, count: usize, size: usize, compare: libc.CompareFn) void
/// ```
///
/// SINCE: 1.0. LVO -136.
///
/// INPUTS:
/// - `items`: the first item of the array; null is allowed with a
///   `count` of 0 alone.
/// - `count`: how many items there are.
/// - `size`: how many bytes each one has, any number; they stand one
///   behind the other with nothing between.
/// - `compare`: called with the addresses of two items, answers below 0,
///   0 or above as the first is to stand before, with or after the
///   second.
///
/// BEHAVIOR:
/// Afterwards the items stand in rising order by `compare`. Items that
/// compare as equal come out in any order: the sort is not stable.
/// Fewer than two items, or items of no bytes, are left as they are and
/// `compare` is not called. Items change places byte for byte, whatever
/// they are aligned to. `compare` is called about 2 × `count` × log2 of
/// `count` times at most, on the caller's task, with addresses inside
/// the array; it may not change the items. A `compare` that contradicts
/// itself leaves the items in some order, each of them still there:
/// nothing is read or written outside the array.
///
/// CONTEXT:
/// - Waits: not in itself; `compare` is the caller's.
/// - Interrupts: safe in itself; nothing is allocated, and the stack
///   used does not grow with `count`.
/// - Locks: none taken; the caller keeps other tasks off the array.
/// - Process: a Task will do.
///
/// NOTES:
/// A heapsort, not a quicksort: C asks for the order, not the method.
/// It compares more often than a quicksort does on most inputs, and in
/// exchange has no input it is slow on.
///
/// SEE ALSO:
/// `bsearch`
pub fn qsort(_: *LibCBase, items: ?*anyopaque, count: usize, size: usize, compare: libc.CompareFn) callconv(.c) void {
    if (count < 2 or size == 0) return;
    const bytes: [*]u8 = @ptrCast(items orelse return);
    // Every item that has one below it, from the last such up to the
    // top, is let down to where it belongs: then the whole is a heap.
    var parent = count / 2;
    while (parent > 0) {
        parent -= 1;
        sink(bytes, parent, count, size, compare);
    }
    // The top is the highest of what is left: it goes behind the rest,
    // and the item that stood there is let down from the top.
    var left = count - 1;
    while (left > 0) : (left -= 1) {
        swap(bytes, bytes + left * size, size);
        sink(bytes, 0, left, size, compare);
    }
}

/// The item at `from` let down the heap of the first `count` items
/// until neither of the two below it is higher.
fn sink(bytes: [*]u8, from: usize, count: usize, size: usize, compare: libc.CompareFn) void {
    var parent = from;
    // An item has one below it while it stands in the first half.
    while (parent < count / 2) {
        var child = 2 * parent + 1;
        if (child + 1 < count and compare(bytes + child * size, bytes + (child + 1) * size) < 0) child += 1;
        if (compare(bytes + parent * size, bytes + child * size) >= 0) return;
        swap(bytes + parent * size, bytes + child * size, size);
        parent = child;
    }
}

/// Two items that are not the same one change places.
fn swap(a: [*]u8, b: [*]u8, size: usize) void {
    var held: [64]u8 = undefined;
    var done: usize = 0;
    while (done < size) {
        const part = @min(size - done, held.len);
        @memcpy(held[0..part], a[done..][0..part]);
        @memcpy(a[done..][0..part], b[done..][0..part]);
        @memcpy(b[done..][0..part], held[0..part]);
        done += part;
    }
}
