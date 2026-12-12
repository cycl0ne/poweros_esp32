// SPDX-License-Identifier: MIT
//! An opener's heap: regions of memory taken from an exec pool, cut
//! into blocks whose free ones are found in a time that does not grow
//! with the heap.
//!
//! **Why not the pool's own blocks.** exec's `AllocPooled` looks through
//! every puddle for room, and `FreePooled` for the puddle a block is in:
//! what each call costs grows with the heap, and a C program that keeps
//! some hundred thousand blocks (an interpreter's objects) waits seconds
//! for what should take microseconds. So the pool is asked only for
//! whole stretches - a region, or a large block - each a puddle of its
//! own, and `DeletePool` still gives everything back at once when the
//! library is closed.
//!
//! **A block** begins with a `Block` (16 bytes): where the block in
//! front of it in its region begins, and how long it is, its header
//! counted, with three marks in the low bits. The bytes handed out
//! follow, at a multiple of 16; every length is a multiple of 16, and no
//! block is shorter than 32 bytes. A free block keeps its place on a
//! list in the first 16 of those bytes. Two free blocks never lie side
//! by side: a block that is freed is made one with a free one before
//! and behind it.
//!
//! **A region** is a stretch of the pool's: a `Region` at its start, on
//! the heap's list, then blocks that fill it, then a `Block` of the
//! length 0 that ends it. The first region is 64 KiB; later ones are a
//! quarter of what the heap holds by then, 1 MiB at most. A region that
//! is one free block again goes back to the pool, but for one that is
//! kept for the next request.
//!
//! **The free lists** are TLSF's (Masmano, Ripoll, Crespo, Real: "TLSF:
//! a new dynamic memory allocator for real-time systems", 2004; written
//! here from the paper): a list for each class of lengths - every 16
//! bytes below 256, and from there sixteen classes for each doubling -,
//! and two levels of bits that say which lists hold a block. A request
//! is rounded up to its class's lower end, and the first bit at or above
//! that names a list whose every block is long enough: finding a block,
//! taking it off its list and putting one on are a handful of steps
//! each, whatever the heap holds.
//!
//! **A large block**, of 32 KiB or more, is a stretch of the pool's to
//! itself (`Large` in front of its `Block`), and goes back to the system
//! when it is freed.
//!
//! **A block aligned to more than 16** is cut out of a longer one: in
//! front of its bytes is a `Block` that says where the longer one's
//! bytes begin.
//!
//! One lock (`Heap.lock`) is held around every change, so two tasks of
//! one opener may allocate at once.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const LibCBase = @import("../libc_base.zig").LibCBase;

/// What a block of `malloc` is aligned to.
pub const alignment = 16;

/// How many lists a doubling of the length has, as a power of two.
const second_log = 4;
const second_count = 1 << second_log;
/// Below this length every multiple of 16 has a list of its own.
const small_log = 8;
const small_limit = 1 << small_log;
/// How many doublings have lists: lengths below 8 MiB.
const first_count = 16;

/// The first region's length, and what a later one's is a multiple of.
const region_min = 64 * 1024;
/// The longest region asked for.
const region_max = 1024 * 1024;
/// A block of this length or more, its header counted, is a stretch of
/// the pool's to itself.
const large_min = 32 * 1024;
/// The longest request: what leaves room for a header and for aligning.
const request_max = std.math.maxInt(usize) - 4096;

comptime {
    // What stands in front of a block's bytes keeps them aligned: true of
    // the 64-bit chips the library is built for, and to be seen to
    // before it is built for another.
    std.debug.assert(@sizeOf(Block) % alignment == 0);
    std.debug.assert(@sizeOf(Region) % alignment == 0);
    std.debug.assert(@sizeOf(Large) % alignment == 0);
    // A region's one free block has a list.
    std.debug.assert(std.math.log2_int(usize, region_max) - (small_log - 1) < first_count);
    std.debug.assert(large_min < region_min - @sizeOf(Region) - 2 * @sizeOf(Block));
}

/// What a base holds of its heap.
pub const Heap = extern struct {
    /// exec's pool every region and every large block is a puddle of.
    pool: ?*anyopaque = null,
    /// Held around every change of what follows.
    lock: exec.SignalSemaphore = .{},
    /// Bit n: a list of doubling n holds a block.
    first: u32 = 0,
    /// For each doubling, bit n: its list n holds a block.
    second: [first_count]u32 = @splat(0),
    /// The free blocks, by the class of their length.
    lists: [first_count][second_count]?*Free = @splat(@splat(null)),
    /// Every region, the newest first.
    regions: ?*Region = null,
    /// How many bytes the regions are long together.
    held: usize = 0,
    /// How many regions are one free block.
    spares: u32 = 0,
};

/// The block is free, and on a list.
const flag_free: usize = 1;
/// The block is a stretch of the pool's to itself: a `Large` begins 16
/// bytes in front of it.
const flag_large: usize = 2;
/// Not a block of its own: `before` is where the bytes of the block it
/// was cut out of begin.
const flag_aligned: usize = 4;
const flag_mask: usize = alignment - 1;

/// In front of every block's bytes.
const Block = extern struct {
    /// Where the block in front of this one begins, 0 for a region's
    /// first. An aligned block's: where the bytes of the block it is cut
    /// out of begin.
    before: usize,
    /// How long the block is, this header counted, and the marks.
    info: usize,

    fn length(block: *const Block) usize {
        return block.info & ~flag_mask;
    }

    fn isFree(block: *const Block) bool {
        return block.info & flag_free != 0;
    }

    /// The block behind this one: another block, or the region's end.
    fn behind(block: *Block) *Block {
        return @ptrFromInt(@intFromPtr(block) + block.length());
    }

    fn bytes(block: *Block) [*]u8 {
        return @ptrFromInt(@intFromPtr(block) + @sizeOf(Block));
    }

    /// Whether the block is its region from end to end.
    fn isRegion(block: *Block) bool {
        return block.before == 0 and block.behind().length() == 0;
    }
};

/// A free block: its place on the list of its class is in its bytes.
const Free = extern struct {
    block: Block,
    next: ?*Free,
    prev: ?*Free,
};

/// The shortest block: a header, and room for a free block's links.
const block_min = @sizeOf(Free);

/// At a region's start.
const Region = extern struct {
    next: ?*Region,
    prev: ?*Region,
    /// What the pool handed out, and how long: what it is told again.
    raw: usize,
    length: usize,

    fn firstBlock(region: *Region) *Block {
        return @ptrFromInt(@intFromPtr(region) + @sizeOf(Region));
    }
};

/// In front of a large block's bytes.
const Large = extern struct {
    /// What the pool handed out, and how long.
    raw: usize,
    length: usize,
    block: Block,
};

/// The opener's pool made; false when there is no memory.
pub fn create(base: *LibCBase) bool {
    base.heap = .{};
    base.sys_base.InitSemaphore(&base.heap.lock);
    // A threshold of one byte: everything asked of the pool is a puddle
    // of its own, taken from the system and given back to it whole.
    base.heap.pool = base.sys_base.CreatePool(exec.MEMF_ANY, 4096, 1);
    return base.heap.pool != null;
}

/// The pool given back, and every block still out with it.
pub fn destroy(base: *LibCBase) void {
    base.sys_base.DeletePool(base.heap.pool);
    base.heap = .{};
}

fn blockOf(bytes: [*]u8) *Block {
    return @ptrFromInt(@intFromPtr(bytes) - @sizeOf(Block));
}

/// The list a block of `length` is on.
const Class = struct { first: u5, second: u5 };

fn classOf(length: usize) Class {
    if (length < small_limit) return .{ .first = 0, .second = @intCast(length / alignment) };
    const log = std.math.log2_int(usize, length);
    return .{
        .first = @intCast(@as(usize, log) - (small_log - 1)),
        .second = @intCast((length >> (log - second_log)) & (second_count - 1)),
    };
}

/// A free block put on the list of its class.
fn link(heap: *Heap, block: *Block) void {
    const class = classOf(block.length());
    const free: *Free = @ptrCast(block);
    const head = &heap.lists[class.first][class.second];
    free.prev = null;
    free.next = head.*;
    if (head.*) |next| next.prev = free;
    head.* = free;
    heap.first |= @as(u32, 1) << class.first;
    heap.second[class.first] |= @as(u32, 1) << class.second;
}

/// A free block taken off its list.
fn unlink(heap: *Heap, block: *Block) void {
    const class = classOf(block.length());
    const free: *Free = @ptrCast(block);
    if (free.next) |next| next.prev = free.prev;
    if (free.prev) |prev| {
        prev.next = free.next;
        return;
    }
    heap.lists[class.first][class.second] = free.next;
    if (free.next != null) return;
    heap.second[class.first] &= ~(@as(u32, 1) << class.second);
    if (heap.second[class.first] == 0) heap.first &= ~(@as(u32, 1) << class.first);
}

/// A length rounded up to where a class of lengths begins: the lists
/// from that class on hold no shorter block.
fn classStart(length: usize) usize {
    if (length < small_limit) return length;
    return std.mem.alignForward(usize, length, @as(usize, 1) << (std.math.log2_int(usize, length) - second_log));
}

/// A free block of `need` bytes or more, still on its list; null when
/// the lists that hold no shorter block are empty.
fn find(heap: *Heap, need: usize) ?*Block {
    const class = classOf(classStart(need));
    var first: usize = class.first;
    var map = heap.second[first] & (~@as(u32, 0) << class.second);
    if (map == 0) {
        const above = heap.first & ~((@as(u32, 2) << class.first) - 1);
        if (above == 0) return null;
        first = @ctz(above);
        map = heap.second[first];
    }
    return &heap.lists[first][@ctz(map)].?.block;
}

/// A block in use cut to `need` bytes, what is left behind it made a
/// free block - one with the free block behind that, if there is one.
/// Nothing is cut off that is too short to be a block.
fn trim(heap: *Heap, block: *Block, need: usize) void {
    const left = block.length() - need;
    if (left < block_min) return;
    block.info = need;
    const rest = block.behind();
    var length = left;
    const next: *Block = @ptrFromInt(@intFromPtr(rest) + left);
    if (next.isFree()) {
        unlink(heap, next);
        length += next.length();
    }
    rest.* = .{ .before = @intFromPtr(block), .info = length | flag_free };
    rest.behind().before = @intFromPtr(rest);
    link(heap, rest);
}

/// Another region, with room for a block of `need` bytes, its one free
/// block on its list; false when the system has no memory for it.
fn grow(base: *LibCBase, need: usize) bool {
    const heap = &base.heap;
    // A block `find` finds for the request, the region's start, the
    // block that ends it, and what aligning the two may skip.
    const least = classStart(need) + @sizeOf(Region) + @sizeOf(Block) + 2 * alignment;
    const usual = std.mem.alignForward(usize, std.math.clamp(heap.held / 4, region_min, region_max), region_min);
    var length = @max(least, usual);
    const raw = base.sys_base.AllocPooled(heap.pool, length) orelse small: {
        // Not that much in one piece: what the request needs, then.
        if (length == least) return false;
        length = least;
        break :small base.sys_base.AllocPooled(heap.pool, length) orelse return false;
    };
    const start = std.mem.alignForward(usize, @intFromPtr(raw), alignment);
    const end = std.mem.alignBackward(usize, @intFromPtr(raw) + length, alignment);
    const region: *Region = @ptrFromInt(start);
    region.* = .{ .next = heap.regions, .prev = null, .raw = @intFromPtr(raw), .length = length };
    if (heap.regions) |next| next.prev = region;
    heap.regions = region;
    heap.held += length;
    const block = region.firstBlock();
    const last: *Block = @ptrFromInt(end - @sizeOf(Block));
    block.* = .{ .before = 0, .info = (@intFromPtr(last) - @intFromPtr(block)) | flag_free };
    last.* = .{ .before = @intFromPtr(block), .info = 0 };
    heap.spares += 1;
    link(heap, block);
    return true;
}

/// A region that is one free block, off every list, handed back to the
/// pool.
fn shrink(base: *LibCBase, block: *Block) void {
    const heap = &base.heap;
    const region: *Region = @ptrFromInt(@intFromPtr(block) - @sizeOf(Region));
    if (region.next) |next| next.prev = region.prev;
    if (region.prev) |prev| prev.next = region.next else heap.regions = region.next;
    heap.held -= region.length;
    base.sys_base.FreePooled(heap.pool, @ptrFromInt(region.raw), region.length);
}

/// How long the block for a request of `size` bytes is, its header
/// counted.
fn lengthFor(size: usize) usize {
    return @max(block_min, std.mem.alignForward(usize, size, alignment) + @sizeOf(Block));
}

/// A large block: a stretch of the pool's to itself.
fn allocLarge(base: *LibCBase, size: usize) ?[*]u8 {
    const length = std.mem.alignForward(usize, size, alignment) + @sizeOf(Large) + alignment;
    const raw = base.sys_base.AllocPooled(base.heap.pool, length) orelse return null;
    const large: *Large = @ptrFromInt(std.mem.alignForward(usize, @intFromPtr(raw), alignment));
    large.* = .{
        .raw = @intFromPtr(raw),
        .length = length,
        .block = .{ .before = 0, .info = (std.mem.alignForward(usize, size, alignment) + @sizeOf(Block)) | flag_large },
    };
    return large.block.bytes();
}

/// `size` bytes, aligned to `alignment`, their content whatever it was;
/// null when there are none, or `size` is too large to ask for.
pub fn alloc(base: *LibCBase, size: usize) ?[*]u8 {
    if (size > request_max) return null;
    const need = lengthFor(size);
    if (need >= large_min) return allocLarge(base, size);
    const heap = &base.heap;
    base.sys_base.ObtainSemaphore(&heap.lock);
    defer base.sys_base.ReleaseSemaphore(&heap.lock);
    const block = find(heap, need) orelse grown: {
        if (!grow(base, need)) return null;
        break :grown find(heap, need).?;
    };
    if (block.isRegion()) heap.spares -= 1;
    unlink(heap, block);
    block.info = block.length();
    trim(heap, block, need);
    return block.bytes();
}

/// A block of `alloc` or `allocAligned` given back.
pub fn release(base: *LibCBase, bytes: [*]u8) void {
    var block = blockOf(bytes);
    if (block.info & flag_aligned != 0) block = blockOf(@ptrFromInt(block.before));
    if (block.info & flag_large != 0) {
        const large: *Large = @fieldParentPtr("block", block);
        base.sys_base.FreePooled(base.heap.pool, @ptrFromInt(large.raw), large.length);
        return;
    }
    const heap = &base.heap;
    base.sys_base.ObtainSemaphore(&heap.lock);
    defer base.sys_base.ReleaseSemaphore(&heap.lock);
    // One block with the free ones behind and in front of it.
    var length = block.length();
    const next = block.behind();
    if (next.isFree()) {
        unlink(heap, next);
        length += next.length();
    }
    if (block.before != 0) {
        const before: *Block = @ptrFromInt(block.before);
        if (before.isFree()) {
            unlink(heap, before);
            length += before.length();
            block = before;
        }
    }
    block.info = length | flag_free;
    block.behind().before = @intFromPtr(block);
    if (block.isRegion()) {
        // One empty region is kept for the next request; a second one
        // is the system's again.
        if (heap.spares > 0) return shrink(base, block);
        heap.spares += 1;
    }
    link(heap, block);
}

/// `size` bytes at an address that is a multiple of `to`, a power of
/// two; null when there are none, or the two are too large to ask for.
/// The block is one of the heap's like any other: `release` and `resize`
/// take it, and a block `resize` moves is aligned to `alignment` alone.
pub fn allocAligned(base: *LibCBase, size: usize, to: usize) ?[*]u8 {
    if (to <= alignment) return alloc(base, size);
    const length = std.math.add(usize, size, to + @sizeOf(Block)) catch return null;
    const whole = alloc(base, length) orelse return null;
    const bytes: [*]u8 = @ptrFromInt(std.mem.alignForward(usize, @intFromPtr(whole) + @sizeOf(Block), to));
    blockOf(bytes).* = .{
        .before = @intFromPtr(whole),
        .info = (std.mem.alignForward(usize, size, alignment) + @sizeOf(Block)) | flag_aligned,
    };
    return bytes;
}

/// How many bytes a block has: what it was asked with, or a few more.
pub fn sizeOf(bytes: [*]u8) usize {
    return blockOf(bytes).length() - @sizeOf(Block);
}

/// A block of a region made `need` bytes long where it is: cut, or
/// grown into the free block behind it. False when it cannot grow there.
fn resizeInPlace(base: *LibCBase, block: *Block, need: usize) bool {
    const heap = &base.heap;
    base.sys_base.ObtainSemaphore(&heap.lock);
    defer base.sys_base.ReleaseSemaphore(&heap.lock);
    if (need > block.length()) {
        const next = block.behind();
        if (!next.isFree() or block.length() + next.length() < need) return false;
        unlink(heap, next);
        block.info = block.length() + next.length();
        block.behind().before = @intFromPtr(block);
    }
    trim(heap, block, need);
    return true;
}

/// A block made `size` bytes long: where it was when it can be - made
/// shorter, or longer into free bytes behind it -, else in a new place
/// with its bytes copied. Null, the block as it was, when there is no
/// memory.
pub fn resize(base: *LibCBase, bytes: [*]u8, size: usize) ?[*]u8 {
    if (size > request_max) return null;
    const block = blockOf(bytes);
    const had = sizeOf(bytes);
    if (block.info & (flag_large | flag_aligned) == 0) {
        const need = lengthFor(size);
        if (need < large_min and resizeInPlace(base, block, need)) return bytes;
    } else if (size <= had and (block.info & flag_aligned != 0 or size >= had / 2)) {
        // A block cut out of another stays where it is; a stretch of
        // its own too, unless half of it or more would come back.
        return bytes;
    }
    const moved = alloc(base, size) orelse return if (size <= had) bytes else null;
    const keep = @min(had, size);
    @memcpy(moved[0..keep], bytes[0..keep]);
    release(base, bytes);
    return moved;
}

/// For the tests: whether the heap is as this file says it is - every
/// region filled by its blocks, each block knowing the one in front of
/// it, no two free blocks side by side, every free block on the list of
/// its class and no other, and the bits saying which lists hold one.
/// `in_use` is told how many bytes of blocks in use the regions hold,
/// their headers counted.
pub fn check(base: *LibCBase, in_use: ?*usize) bool {
    const heap = &base.heap;
    base.sys_base.ObtainSemaphore(&heap.lock);
    defer base.sys_base.ReleaseSemaphore(&heap.lock);
    var free_blocks: usize = 0;
    var used: usize = 0;
    var held: usize = 0;
    var spares: u32 = 0;
    var region = heap.regions;
    var region_before: ?*Region = null;
    while (region) |r| : (region = r.next) {
        if (r.prev != region_before) return false;
        region_before = r;
        held += r.length;
        var block = r.firstBlock();
        var before: usize = 0;
        var was_free = false;
        if (block.isFree() and block.isRegion()) spares += 1;
        while (block.length() != 0) : (block = block.behind()) {
            if (block.before != before) return false;
            if (block.length() < block_min or block.length() % alignment != 0) return false;
            if (block.info & (flag_large | flag_aligned) != 0) return false;
            if (block.isFree()) {
                if (was_free) return false;
                free_blocks += 1;
            } else used += block.length();
            was_free = block.isFree();
            before = @intFromPtr(block);
        }
        if (block.before != before or block.isFree()) return false;
        if (@intFromPtr(block) + @sizeOf(Block) > r.raw + r.length) return false;
    }
    if (held != heap.held or spares != heap.spares) return false;
    var listed: usize = 0;
    for (&heap.lists, 0..) |*lists, first| {
        if ((heap.first >> @intCast(first)) & 1 != @intFromBool(heap.second[first] != 0)) return false;
        for (lists, 0..) |head, second| {
            if ((heap.second[first] >> @intCast(second)) & 1 != @intFromBool(head != null)) return false;
            var free = head;
            var prev: ?*Free = null;
            while (free) |f| : (free = f.next) {
                const class = classOf(f.block.length());
                if (!f.block.isFree() or class.first != first or class.second != second or f.prev != prev) return false;
                prev = f;
                listed += 1;
            }
        }
    }
    if (in_use) |out| out.* = used;
    return listed == free_blocks;
}
