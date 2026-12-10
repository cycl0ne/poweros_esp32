// SPDX-License-Identifier: MIT
//! A heap for what one object holds - an html.library page, a
//! css.library cascade: blocks of a few sizes cut from large pieces of
//! exec's memory, all given back with the object.
//!
//! A page's layout takes and gives back memory all the time - the lists
//! a line is built in, a grid's tracks, each element's style -, and
//! exec's `AllocMem` and `FreeMem` go through a region's free chunks in
//! the order of their addresses: the more blocks the page and its style
//! sheets hold, the further each call goes. On the machines that was
//! nine tenths of a layout's time (the html and css plan's row 12:
//! GitHub's page in QEMU's q35).
//!
//! So such an object has a heap of its own. A block up to `most_class`
//! bytes is of a size class - sixteen bytes apart up to 128, four
//! classes a doubling above that - and comes from the class's list of
//! blocks given back, or is cut from the piece of exec's memory being
//! cut from; the pieces grow from 8 KB to 64 KB, so a small sheet
//! takes little, and are as small as a block where exec has no more. A
//! block given back goes
//! on its class's list - the size it is given back with says which -, so
//! taking and giving back are each a few steps whatever the object
//! holds. A larger block is exec's own (`AllocVec`). The pieces go back
//! to exec only with the object (`deinit`): it keeps the most it held at
//! once.
//!
//! An object is used by one task at a time, so the heap takes no lock.
//! `alloc` and `free` are the `allocFn` and `freeFn` of the engines'
//! memories, the heap their context.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;

/// The largest block of a class: a chunk of html.library's pools
/// (`engine.memory.Pool`) is one.
pub const most_class = 32 * 1024;
const class_count = classOf(most_class) + 1;
/// The pieces cut from: the first, and the largest one grows to.
const first_piece = 8 * 1024;
const most_piece = 64 * 1024;

/// A size class's index: 16, 32, ... 128 bytes, then four classes a
/// doubling - 160, 192, 224, 256, 320, ...
fn classOf(bytes: usize) usize {
    if (bytes <= 128) return (@max(bytes, 1) + 15) / 16 - 1;
    // Above 128: the doubling it is in, and its quarter of it.
    const less = bytes - 1;
    const bits: usize = @bitSizeOf(usize) - @clz(less); // 2^(bits-1) <= less < 2^bits
    const quarter = (less >> @intCast(bits - 3)) & 3;
    return 8 + (bits - 8) * 4 + quarter;
}

/// A class's size in bytes.
fn sizeOf(class: usize) usize {
    if (class < 8) return (class + 1) * 16;
    const k = class - 8;
    const doubling = k / 4;
    const quarter = k % 4;
    const base = @as(usize, 128) << @intCast(doubling);
    return base + (base / 4) * (quarter + 1);
}

const Free = struct { next: ?*Free };

/// A piece of exec's memory blocks are cut from; the pieces are kept in
/// a list through their heads.
const Piece = struct {
    next: ?*Piece,
    size: usize,
};

pub const Heap = struct {
    sys: *ExecBase,
    lists: [class_count]?*Free = @splat(null),
    pieces: ?*Piece = null,
    /// Where the piece being cut from is cut next, and its end.
    at: usize = 0,
    end: usize = 0,
    /// The size of the next piece.
    next_piece: usize = first_piece,

    /// Every piece given back to exec; what was taken from it with it.
    pub fn deinit(heap: *Heap) void {
        var piece = heap.pieces;
        while (piece) |p| {
            piece = p.next;
            heap.sys.FreeVec(p);
        }
        heap.* = .{ .sys = heap.sys };
    }

    /// `bytes` of the heap `context`; null without memory.
    pub fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        const heap: *Heap = @ptrCast(@alignCast(context.?));
        if (bytes > most_class) return @ptrCast(@alignCast(heap.sys.AllocVec(bytes, exec.MEMF_ANY) orelse return null));
        const class = classOf(bytes);
        if (heap.lists[class]) |block| {
            heap.lists[class] = block.next;
            // Every block is cut at a multiple of 16 from a piece.
            return @ptrCast(@alignCast(block));
        }
        const size = sizeOf(class);
        if (heap.end - heap.at < size and !heap.newPiece(size)) return null;
        const block: [*]align(8) u8 = @ptrFromInt(heap.at);
        heap.at += size;
        return block;
    }

    /// `block` given back to the heap `context`, `bytes` the size it was
    /// taken with.
    pub fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        const heap: *Heap = @ptrCast(@alignCast(context.?));
        if (bytes > most_class) return heap.sys.FreeVec(block);
        const class = classOf(bytes);
        const f: *Free = @ptrCast(block);
        f.next = heap.lists[class];
        heap.lists[class] = f;
    }

    /// A piece of at least `least` bytes to cut from. What is left of
    /// the one before is cut into blocks of the classes it holds.
    fn newPiece(heap: *Heap, least: usize) bool {
        const smallest = least + @sizeOf(Piece) + 16;
        var want = @max(heap.next_piece, smallest);
        const raw = heap.sys.AllocVec(want, exec.MEMF_ANY) orelse raw: {
            want = smallest;
            break :raw heap.sys.AllocVec(want, exec.MEMF_ANY) orelse return false;
        };
        heap.keepRest();
        const piece: *Piece = @ptrCast(@alignCast(raw));
        piece.* = .{ .next = heap.pieces, .size = want };
        heap.pieces = piece;
        heap.at = std.mem.alignForward(usize, @intFromPtr(raw) + @sizeOf(Piece), 16);
        heap.end = @intFromPtr(raw) + want;
        heap.next_piece = @min(most_piece, heap.next_piece * 2);
        return true;
    }

    /// The rest of the piece being cut from put on the lists, the largest
    /// blocks first.
    fn keepRest(heap: *Heap) void {
        var class: usize = class_count;
        while (class > 0) {
            class -= 1;
            const size = sizeOf(class);
            while (heap.end - heap.at >= size) {
                const f: *Free = @ptrFromInt(heap.at);
                f.next = heap.lists[class];
                heap.lists[class] = f;
                heap.at += size;
            }
        }
    }
};

test "the heap's classes: each size in the least class that holds it" {
    const testing = std.testing;
    try testing.expectEqual(@as(usize, 0), classOf(1));
    try testing.expectEqual(@as(usize, 0), classOf(16));
    try testing.expectEqual(@as(usize, 1), classOf(17));
    try testing.expectEqual(@as(usize, 7), classOf(128));
    var bytes: usize = 1;
    var last: usize = 0;
    while (bytes <= most_class) : (bytes += 1) {
        const class = classOf(bytes);
        try testing.expect(sizeOf(class) >= bytes);
        if (class > 0) try testing.expect(sizeOf(class - 1) < bytes);
        try testing.expect(class >= last);
        try testing.expectEqual(@as(usize, 0), sizeOf(class) % 16);
        last = class;
    }
    try testing.expectEqual(most_class, sizeOf(class_count - 1));
}
