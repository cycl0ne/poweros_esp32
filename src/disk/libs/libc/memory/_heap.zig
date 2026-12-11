// SPDX-License-Identifier: MIT
//! An opener's heap: an exec pool, and in front of each block what
//! `free` and `realloc` need to know of it.
//!
//! exec's pool wants a block's size back with the block, and C's `free`
//! is handed none; and a block of `malloc` is aligned for anything - 16
//! bytes on the 64-bit machines - whatever the pool aligns to. So each
//! block is asked of the pool `overhead` bytes longer than wanted, the
//! bytes handed out begin at the first multiple of 16 that leaves room
//! for a `Header`, and the header says where the pool's block begins and
//! how long the caller's is. The pool keeps its own lock, so two tasks of
//! one opener may allocate at once.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// What a base holds of its heap.
pub const Heap = extern struct {
    pool: ?*anyopaque = null,
};

/// What a block of `malloc` is aligned to.
pub const alignment = 16;

/// In front of every block handed out.
const Header = extern struct {
    /// Where the pool's block begins.
    raw: usize,
    /// How many bytes the caller asked for.
    size: usize,
};

/// What a block costs beyond its bytes: the header, and what aligning
/// may skip.
const overhead = @sizeOf(Header) + alignment;

/// How much the pool takes from the system at a time, and the request
/// that gets memory of its own.
const puddle_size = 64 * 1024;
const thresh_size = 16 * 1024;

/// The opener's pool made; false when there is no memory.
pub fn create(base: *LibCBase) bool {
    base.heap.pool = base.sys_base.CreatePool(exec.MEMF_ANY, puddle_size, thresh_size);
    return base.heap.pool != null;
}

/// The pool given back, and every block still out with it.
pub fn destroy(base: *LibCBase) void {
    base.sys_base.DeletePool(base.heap.pool);
    base.heap.pool = null;
}

fn headerOf(block: [*]u8) *Header {
    return @ptrFromInt(@intFromPtr(block) - @sizeOf(Header));
}

/// `size` bytes, aligned to `alignment`, their content whatever it was;
/// null when there are none, or `size` is too large to ask for.
pub fn alloc(base: *LibCBase, size: usize) ?[*]u8 {
    if (size > std.math.maxInt(usize) - overhead) return null;
    const raw = base.sys_base.AllocPooled(base.heap.pool, size + overhead) orelse return null;
    const block: [*]u8 = @ptrFromInt(std.mem.alignForward(usize, @intFromPtr(raw) + @sizeOf(Header), alignment));
    headerOf(block).* = .{ .raw = @intFromPtr(raw), .size = size };
    return block;
}

/// A block of `alloc` or `allocAligned` given back.
pub fn release(base: *LibCBase, block: [*]u8) void {
    const header = headerOf(block).*;
    if (header.raw & aligned_mark != 0) {
        base.sys_base.FreePooled(base.heap.pool, @ptrFromInt(header.raw & ~aligned_mark), lengthOf(block).*);
        return;
    }
    base.sys_base.FreePooled(base.heap.pool, @ptrFromInt(header.raw), header.size + overhead);
}

/// Set in `Header.raw` of a block of `allocAligned`: the pool's block is
/// as long as the word in front of the header says, not `size` and
/// `overhead`. The pool's own blocks begin at even addresses.
const aligned_mark: usize = 1;

/// Where a block of `allocAligned` keeps its pool block's length.
fn lengthOf(block: [*]u8) *usize {
    return @ptrFromInt(@intFromPtr(block) - @sizeOf(Header) - @sizeOf(usize));
}

/// `size` bytes at an address that is a multiple of `to`, a power of
/// two; null when there are none, or the two are too large to ask for.
/// The block is one of the heap's like any other: `release` and `resize`
/// take it, and a block `resize` moves is aligned to `alignment` alone.
pub fn allocAligned(base: *LibCBase, size: usize, to: usize) ?[*]u8 {
    if (to <= alignment) return alloc(base, size);
    const front = @sizeOf(Header) + @sizeOf(usize);
    const length = std.math.add(usize, size, front + to) catch return null;
    const raw = base.sys_base.AllocPooled(base.heap.pool, length) orelse return null;
    const block: [*]u8 = @ptrFromInt(std.mem.alignForward(usize, @intFromPtr(raw) + front, to));
    headerOf(block).* = .{ .raw = @intFromPtr(raw) | aligned_mark, .size = size };
    lengthOf(block).* = length;
    return block;
}

/// How many bytes a block was asked with.
pub fn sizeOf(block: [*]u8) usize {
    return headerOf(block).size;
}

/// A block made `size` bytes long: where it was when it shrinks, in a
/// new place with its bytes copied when it grows. Null, the block as it
/// was, when there is no memory.
pub fn resize(base: *LibCBase, block: [*]u8, size: usize) ?[*]u8 {
    const had = sizeOf(block);
    if (size <= had) {
        // The pool's block stays the length it was asked with: its size
        // is what FreePooled is told, and that is `had`.
        return block;
    }
    const grown = alloc(base, size) orelse return null;
    @memcpy(grown[0..had], block[0..had]);
    release(base, block);
    return grown;
}
