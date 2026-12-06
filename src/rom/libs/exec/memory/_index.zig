// SPDX-License-Identifier: MPL-2.0
//! The free space of a region on exec's memory list, kept by size (since
//! exec 1.51): two-level segregated fit (TLSF), the allocator real-time
//! systems use, and what AROS's exec keeps its memory in.
//!
//! Until 1.50 a region's free chunks were one chain in address order:
//! `AllocMem` went along it to the first chunk that was large enough, and
//! `FreeMem` went along it to the block's place to find the free space
//! beside it. The more blocks a region held, the further each call went -
//! nine tenths of a page's layout in QEMU's q35 (the html and css plan's
//! row 12) - and all the while exec's memory lock was held, every core
//! waiting on it.
//!
//! **The lists.** Each free chunk is on a list by its size: below
//! `small` bytes a list for each MEM_BLOCKSIZE, above it the sizes from
//! one power of two to the next cut in `sl_count` lists of the same width.
//! A bit for each list says it has a chunk, and a bit for each power of
//! two says one of its lists has: a chunk large enough for a block is
//! found with two of the processor's count-the-zeros, and taken off its
//! list at once - every chunk is linked both ways. A request is rounded up
//! to the next list's start, so whatever chunk is first there fits; only
//! where none is there does the list the size itself falls in get walked
//! for one that does (`fitting`).
//!
//! **The free space beside a block.** The word right below each block -
//! its MemBlock's size, a free chunk's MemChunk's - says MEMBF_INUSE for a
//! block and not for free space: the stretch above a block given back is
//! read there. A free chunk's size is also its last word, and a block
//! right after free space says MEMBF_PREVFREE: the stretch below is found
//! by going back that size. So a block given back is joined with the free
//! space on either side in a few steps, and the region stays as before -
//! never two free chunks side by side, an emptied region one chunk again.
//!
//!   free chunk ─► ┌──────────────────────┐
//!                 │ MemChunk: next, bytes│  `next` on its list
//!                 │ free ...             │
//!                 ├──────────────────────┤
//!                 │ Tail: prev, bytes    │  the link back, the size again
//!                 └──────────────────────┘
//!
//! A chunk of a single MEM_BLOCKSIZE has no room for both: a **crumb**, on
//! no list, its MemChunk its own tail - what is left of a chunk cut for a
//! block one MEM_BLOCKSIZE smaller. It is free space all the same, and
//! goes into the chunk the next block given back beside it makes.
//!
//! **The index** is in the region, right behind its MemHeader, sized to
//! the region: the bitmaps and a list head for every size the region could
//! hold (some 1.5 KiB for 128 KiB, 3.8 KiB for 8 GiB). The MemHeader keeps
//! mh_Lower, mh_Upper and mh_Free as before; mh_First is null.
//!
//! Everything here runs under exec's memory lock. While memory debugging
//! is on, free memory holds MEM_PATTERN_FREED but for the chunks' own
//! words - a MemChunk, a Tail (`interior`) - and what a block takes or
//! gives back is filled to keep it that way.

const std = @import("std");
const sdk = @import("sdk");

const MemHeader = sdk.exec.MemHeader;
const MemBlock = sdk.exec.MemBlock;
const MEM_BLOCKSIZE = sdk.exec.MEM_BLOCKSIZE;
const MEMBF_INUSE = sdk.exec.MEMBF_INUSE;
const MEMBF_PREVFREE = sdk.exec.MEMBF_PREVFREE;

const word = @sizeOf(usize);
const align_log = std.math.log2_int(usize, MEM_BLOCKSIZE);
const sl_log = 4;
/// The lists a power of two is cut in.
const sl_count = 1 << sl_log;
/// Below this a size has a list of its own every MEM_BLOCKSIZE.
const small = 1 << (sl_log + align_log);
/// The least a chunk on a list is: its MemChunk and its Tail.
pub const least = 2 * MEM_BLOCKSIZE;

/// A free chunk's start: the MemChunk every free chunk has.
const Chunk = extern struct {
    next: ?*Chunk,
    bytes: usize,
};

/// A free chunk's last MEM_BLOCKSIZE: the link back on its list and its
/// size, which the block after it goes back by.
const Tail = extern struct {
    prev: ?*Chunk,
    bytes: usize,
};

comptime {
    if (@sizeOf(Chunk) != MEM_BLOCKSIZE or @sizeOf(Tail) != MEM_BLOCKSIZE) @compileError("a chunk's ends are a MEM_BLOCKSIZE each");
    if (@offsetOf(Chunk, "bytes") != @offsetOf(MemBlock, "size")) @compileError("a chunk's size is where a MemBlock's is");
}

/// The index, behind the MemHeader; the bitmaps and the list heads follow
/// it.
const Index = extern struct {
    /// A bit for each power of two one of whose lists has a chunk.
    fl_map: usize,
    /// The lists, and the powers of two they are in.
    lists: u32,
    classes: u32,
    // [classes]u32: a bit for each of a power's lists that has a chunk.
    // [lists]?*Chunk: the first chunk of each list.

    fn slMaps(index: *Index) [*]u32 {
        return @ptrFromInt(@intFromPtr(index) + @sizeOf(Index));
    }

    fn heads(index: *Index) [*]?*Chunk {
        return @ptrFromInt(alignUp(@intFromPtr(index) + @sizeOf(Index) + 4 * @as(usize, index.classes), word));
    }

    /// The bytes an index with `lists` lists takes.
    fn sizeFor(lists: usize) usize {
        const classes = (lists - 1) / sl_count + 1;
        return alignUp(@sizeOf(Index) + 4 * classes, word) + lists * word;
    }
};

fn alignUp(value: usize, alignment: usize) usize {
    return (value + alignment - 1) & ~(alignment - 1);
}

fn alignDown(value: usize, alignment: usize) usize {
    return value & ~(alignment - 1);
}

/// The list a free chunk of `bytes` is on.
fn listOf(bytes: usize) usize {
    if (bytes < small) return bytes >> align_log;
    const power = std.math.log2_int(usize, bytes);
    const sl = (bytes >> @intCast(power - sl_log)) - sl_count;
    const fl = @as(usize, power) - (sl_log + align_log) + 1;
    return fl * sl_count + sl;
}

/// The first list whose every chunk has `bytes`: the size rounded up to a
/// list's start. Null past what a machine word holds.
fn listFor(bytes: usize) ?usize {
    if (bytes < small) return bytes >> align_log;
    const power = std.math.log2_int(usize, bytes);
    const rounded = @addWithOverflow(bytes, (@as(usize, 1) << @intCast(power - sl_log)) - 1);
    if (rounded[1] != 0) return null;
    return listOf(rounded[0]);
}

/// The index of a region on exec's list.
fn indexOf(mh: *const MemHeader) *Index {
    return @ptrFromInt(alignUp(@intFromPtr(mh) + @sizeOf(MemHeader), @alignOf(Index)));
}

fn tailOf(chunk: *Chunk) *Tail {
    return @ptrFromInt(@intFromPtr(chunk) + chunk.bytes - @sizeOf(Tail));
}

/// A region for exec's memory list over `size` bytes at `region`: its
/// MemHeader at the start, the index behind it, and the rest one free
/// chunk. Null when there is no room for a chunk behind the index.
pub fn create(size: usize, attributes: u32, pri: i8, region: *anyopaque, name: ?[*:0]const u8) ?*MemHeader {
    const start = @intFromPtr(region);
    const header = alignUp(start, @alignOf(MemHeader));
    const upper = alignDown(start +| size, MEM_BLOCKSIZE);
    const at = alignUp(header + @sizeOf(MemHeader), @alignOf(Index));
    if (upper <= at + @sizeOf(Index) + least) return null;
    // Lists for the largest chunk there could be: all behind the index's
    // own header.
    const lists = listOf(upper - at) + 1;
    const lower = alignUp(at + Index.sizeFor(lists), MEM_BLOCKSIZE);
    if (lower >= upper or upper - lower < least) return null;

    const index: *Index = @ptrFromInt(at);
    index.* = .{ .fl_map = 0, .lists = @intCast(lists), .classes = @intCast((lists - 1) / sl_count + 1) };
    @memset(index.slMaps()[0..index.classes], 0);
    @memset(index.heads()[0..lists], null);
    const mh: *MemHeader = @ptrFromInt(header);
    mh.* = .{
        .node = .{ .type = .memory, .pri = pri, .name = name },
        .attributes = @truncate(attributes),
        .first = null,
        .lower = @ptrFromInt(lower),
        .upper = @ptrFromInt(upper),
        .free = upper - lower,
    };
    insert(index, lower, upper - lower);
    return mh;
}

/// A free chunk of `bytes` at `at` put on its list - or a crumb, of one
/// MEM_BLOCKSIZE, on none.
fn insert(index: *Index, at: usize, bytes: usize) void {
    const chunk: *Chunk = @ptrFromInt(at);
    if (bytes < least) {
        chunk.* = .{ .next = null, .bytes = bytes };
        return;
    }
    const list = listOf(bytes);
    const heads = index.heads();
    chunk.* = .{ .next = heads[list], .bytes = bytes };
    tailOf(chunk).* = .{ .prev = null, .bytes = bytes };
    if (heads[list]) |first| tailOf(first).prev = chunk;
    heads[list] = chunk;
    const fl = list / sl_count;
    index.slMaps()[fl] |= @as(u32, 1) << @intCast(list % sl_count);
    index.fl_map |= @as(usize, 1) << @intCast(fl);
}

/// A free chunk taken off its list; a crumb is on none.
fn remove(index: *Index, chunk: *Chunk) void {
    if (chunk.bytes < least) return;
    const list = listOf(chunk.bytes);
    const heads = index.heads();
    const prev = tailOf(chunk).prev;
    if (prev) |before| {
        before.next = chunk.next;
    } else {
        heads[list] = chunk.next;
    }
    if (chunk.next) |after| tailOf(after).prev = prev;
    if (heads[list] != null) return;
    const fl = list / sl_count;
    const maps = index.slMaps();
    maps[fl] &= ~(@as(u32, 1) << @intCast(list % sl_count));
    if (maps[fl] == 0) index.fl_map &= ~(@as(usize, 1) << @intCast(fl));
}

/// The first list from `from` on that has a chunk, or null.
fn found(index: *Index, from: usize) ?usize {
    if (from >= index.lists) return null;
    const fl = from / sl_count;
    const maps = index.slMaps();
    const here = maps[fl] & (~@as(u32, 0) << @intCast(from % sl_count));
    if (here != 0) return fl * sl_count + @ctz(here);
    if (fl + 1 >= @bitSizeOf(usize)) return null;
    const above = index.fl_map & (~@as(usize, 0) << @intCast(fl + 1));
    if (above == 0) return null;
    const next_fl: usize = @ctz(above);
    return next_fl * sl_count + @ctz(maps[next_fl]);
}

/// A free chunk of `whole` bytes or more: the first on the first list
/// whose every chunk is that large, else the first large enough on the
/// list `whole` itself falls in.
fn fitting(index: *Index, whole: usize) ?*Chunk {
    const heads = index.heads();
    if (listFor(whole)) |from| {
        if (found(index, from)) |list| return heads[list];
    }
    const list = listOf(whole);
    if (list >= index.lists) return null;
    var chunk = heads[list];
    while (chunk) |candidate| : (chunk = candidate.next) {
        if (candidate.bytes >= whole) return candidate;
    }
    return null;
}

/// `bytes` at `at` filled with MEM_PATTERN_FREED.
fn fill(at: usize, bytes: usize) void {
    const words: [*]u32 = @ptrFromInt(at);
    for (0..bytes / 4) |k| words[k] = sdk.exec.MEM_PATTERN_FREED;
}

/// The word right below a stretch at `at`: a MemBlock's size or a
/// MemChunk's.
fn sizeWord(at: usize) *usize {
    return @ptrFromInt(at + @offsetOf(MemBlock, "size"));
}

/// A block of `whole` bytes taken from the region: the start of a free
/// chunk large enough, the rest of the chunk left free above it. Where
/// its MemBlock goes - the block before it is one in use, never free
/// space. Null when no chunk is that large.
///
/// INPUTS:
/// - `mh` - a region on exec's list.
/// - `whole` - what the block takes, its MemBlock included: a multiple
///   of MEM_BLOCKSIZE, two at least.
/// - `debug` - memory debugging is on: the chunk's own words in the block
///   are filled, so it is MEM_PATTERN_FREED throughout but for its start.
pub fn take(mh: *MemHeader, whole: usize, debug: bool) ?usize {
    if (whole == 0 or whole > mh.free) return null;
    const index = indexOf(mh);
    const chunk = fitting(index, whole) orelse return null;
    remove(index, chunk);
    const start = @intFromPtr(chunk);
    const end = start + chunk.bytes;
    const rest = chunk.bytes - whole;
    if (rest == 0) {
        if (debug) fill(end - MEM_BLOCKSIZE, MEM_BLOCKSIZE);
        // The stretch above has a block in use before it now.
        if (end < @intFromPtr(mh.upper)) sizeWord(end).* &= ~MEMBF_PREVFREE;
    } else {
        insert(index, start + whole, rest);
    }
    mh.free -= whole;
    return start;
}

/// What `takeTop` answers: where the block's MemBlock goes, and whether
/// free space is right below it (MEMBF_PREVFREE).
pub const Top = struct {
    at: usize,
    prev_free: bool,
};

/// A block of `whole` bytes taken from the top of the free chunk highest
/// in the region that is large enough: what MEMF_REVERSE asks. It goes
/// through every chunk that is large enough - MEMF_REVERSE is seldom
/// asked for.
///
/// INPUTS:
/// - `mh`, `whole`, `debug` - as `take`.
pub fn takeTop(mh: *MemHeader, whole: usize, debug: bool) ?Top {
    if (whole == 0 or whole > mh.free) return null;
    const index = indexOf(mh);
    const heads = index.heads();
    var highest: ?*Chunk = null;
    var list = listOf(whole);
    while (found(index, list)) |next_list| : (list = next_list + 1) {
        var chunk = heads[next_list];
        while (chunk) |candidate| : (chunk = candidate.next) {
            if (candidate.bytes < whole) continue;
            if (highest == null or @intFromPtr(candidate) > @intFromPtr(highest.?)) highest = candidate;
        }
    }
    const chunk = highest orelse return null;
    remove(index, chunk);
    const start = @intFromPtr(chunk);
    const end = start + chunk.bytes;
    const rest = chunk.bytes - whole;
    if (debug) fill(end - MEM_BLOCKSIZE, MEM_BLOCKSIZE);
    if (rest > 0) insert(index, start, rest);
    if (end < @intFromPtr(mh.upper)) sizeWord(end).* &= ~MEMBF_PREVFREE;
    mh.free -= whole;
    return .{ .at = end - whole, .prev_free = rest > 0 };
}

/// A block given back to the region, joined with the free space on either
/// side. Its MemBlock still says MEMBF_PREVFREE as it was kept; the rest
/// of its size word may be gone.
///
/// INPUTS:
/// - `mh` - a region on exec's list, the block's.
/// - `start` - the block's MemBlock.
/// - `whole` - what the block takes, its MemBlock and its wall included.
/// - `debug` - memory debugging is on: what was the block's and the free
///   space's own words inside the new chunk are filled.
pub fn give(mh: *MemHeader, start: usize, whole: usize, debug: bool) void {
    const index = indexOf(mh);
    const prev_free = sizeWord(start).* & MEMBF_PREVFREE != 0;
    var from = start;
    var to = start + whole;
    mh.free += whole;
    if (debug) fill(start, whole);
    if (prev_free) {
        const below_bytes = @as(*const usize, @ptrFromInt(start - word)).*;
        const below: *Chunk = @ptrFromInt(start - below_bytes);
        remove(index, below);
        if (debug) fill(start - MEM_BLOCKSIZE, MEM_BLOCKSIZE);
        from = @intFromPtr(below);
    }
    if (to < @intFromPtr(mh.upper)) {
        const next_size = sizeWord(to);
        if (next_size.* & MEMBF_INUSE == 0) {
            const above: *Chunk = @ptrFromInt(to);
            const above_bytes = above.bytes;
            remove(index, above);
            if (debug) fill(to, MEM_BLOCKSIZE);
            to += above_bytes;
        } else {
            next_size.* |= MEMBF_PREVFREE;
        }
    }
    insert(index, from, to - from);
}

/// The largest free chunk's bytes, 0 for none: the last list there is a
/// chunk on, gone through.
pub fn largest(mh: *const MemHeader) usize {
    const index = indexOf(mh);
    if (index.fl_map == 0) return 0;
    const fl: usize = @bitSizeOf(usize) - 1 - @clz(index.fl_map);
    const sl: usize = 31 - @clz(index.slMaps()[fl]);
    var most: usize = 0;
    var chunk = index.heads()[fl * sl_count + sl];
    while (chunk) |candidate| : (chunk = candidate.next) most = @max(most, candidate.bytes);
    return most;
}

/// Where free space at `start`, `bytes` long, holds MEM_PATTERN_FREED
/// while memory debugging is on: between its MemChunk and its Tail. A
/// crumb has none.
pub fn interior(start: usize, bytes: usize) struct { at: usize, bytes: usize } {
    if (bytes < least) return .{ .at = start, .bytes = 0 };
    return .{ .at = start + MEM_BLOCKSIZE, .bytes = bytes - 2 * MEM_BLOCKSIZE };
}

/// The index's bytes for a region of `size` bytes: what `create` keeps
/// behind the MemHeader, alignment aside.
pub fn indexBytes(size: usize) usize {
    return Index.sizeFor(listOf(size) + 1);
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

/// Asserts that a region on exec's list is whole: walked end to end,
/// free space where its lists say and nowhere else, its bitmaps true,
/// its links both ways, mh_Free the free space's sum. For exec's tests.
pub fn expectConsistent(mh: *MemHeader) !void {
    const index = indexOf(mh);
    var walk = sdk.exec.RegionWalk.init(mh);
    var free: usize = 0;
    var listed: usize = 0;
    while (walk.next()) |stretch| {
        if (!stretch.free) continue;
        free += stretch.bytes;
        const chunk: *Chunk = @ptrFromInt(stretch.start);
        if (stretch.bytes < least) continue;
        listed += 1;
        try testing.expectEqual(stretch.bytes, tailOf(chunk).bytes);
        // On the list its size says.
        var on = index.heads()[listOf(stretch.bytes)];
        while (on) |candidate| : (on = candidate.next) {
            if (candidate == chunk) break;
        } else return error.TestUnexpectedResult;
    }
    try testing.expectEqual(@as(?usize, null), walk.damaged);
    try testing.expectEqual(mh.free, free);
    // Every list: linked both ways, each chunk on the right one, the bits
    // set where there is one.
    var counted: usize = 0;
    for (0..index.lists) |list| {
        var prev: ?*Chunk = null;
        var chunk = index.heads()[list];
        const fl = list / sl_count;
        const bit = index.slMaps()[fl] & (@as(u32, 1) << @intCast(list % sl_count)) != 0;
        try testing.expectEqual(chunk != null, bit);
        while (chunk) |candidate| : (chunk = candidate.next) {
            try testing.expectEqual(list, listOf(candidate.bytes));
            try testing.expectEqual(prev, tailOf(candidate).prev);
            prev = candidate;
            counted += 1;
        }
    }
    for (0..index.classes) |fl| {
        try testing.expectEqual(index.slMaps()[fl] != 0, index.fl_map & (@as(usize, 1) << @intCast(fl)) != 0);
    }
    try testing.expectEqual(listed, counted);
}

/// Asserts that a region on exec's list is wholly free: one chunk from
/// mh_Lower to mh_Upper.
pub fn expectWhole(mh: *MemHeader) !void {
    try expectConsistent(mh);
    try testing.expectEqual(@intFromPtr(mh.upper) - @intFromPtr(mh.lower), mh.free);
    try testing.expectEqual(mh.free, largest(mh));
}

/// A block as AllocMem makes one from what `take` answered: its MemBlock
/// written. For the tests here.
fn mark(at: usize, whole: usize, prev_free: bool) usize {
    const header: *MemBlock = @ptrFromInt(at);
    header.* = .{ .size = (whole - MEM_BLOCKSIZE) | MEMBF_INUSE | if (prev_free) MEMBF_PREVFREE else 0 };
    return at;
}

/// A block given back as FreeMem gives one back: not in use from here.
fn unmark(at: usize) usize {
    const header: *MemBlock = @ptrFromInt(at);
    const whole = header.bytes() + MEM_BLOCKSIZE;
    header.size &= MEMBF_PREVFREE;
    return whole;
}

test "the lists: a size's list, and the first whose every chunk fits" {
    try testing.expectEqual(@as(usize, 2), listOf(2 * MEM_BLOCKSIZE));
    try testing.expectEqual(@as(usize, sl_count - 1), listOf(small - MEM_BLOCKSIZE));
    try testing.expectEqual(@as(usize, sl_count), listOf(small));
    try testing.expectEqual(@as(usize, 2 * sl_count), listOf(2 * small));
    // Each list holds a range; a size inside one is looked for in the next.
    try testing.expectEqual(listOf(small), listFor(small).?);
    try testing.expectEqual(listOf(small) + 1, listFor(small + MEM_BLOCKSIZE).?);
    var bytes: usize = 2 * MEM_BLOCKSIZE;
    while (bytes < 1 << 20) : (bytes += MEM_BLOCKSIZE) {
        const from = listFor(bytes).?;
        // The lists from `from` on start at `bytes` or above; the one
        // before ends below it, or is `bytes`' own.
        try testing.expect(from >= listOf(bytes));
        try testing.expect(from <= listOf(bytes) + 1);
    }
    try testing.expect(listFor(std.math.maxInt(usize) - 7) == null);
}

test "take and give: blocks off the front, joined on both sides, crumbs, the top" {
    var buf: [16 * 1024]u8 align(16) = undefined;
    const mh = create(buf.len, 0, 0, &buf, "index").?;
    try expectWhole(mh);
    const all = mh.free;
    try testing.expect(@intFromPtr(mh.lower) - @intFromPtr(&buf) <= @sizeOf(MemHeader) + indexBytes(buf.len) + 2 * MEM_BLOCKSIZE);

    const a = mark(take(mh, 4 * MEM_BLOCKSIZE, false).?, 4 * MEM_BLOCKSIZE, false);
    const b = mark(take(mh, 6 * MEM_BLOCKSIZE, false).?, 6 * MEM_BLOCKSIZE, false);
    const c = mark(take(mh, 2 * MEM_BLOCKSIZE, false).?, 2 * MEM_BLOCKSIZE, false);
    try testing.expectEqual(@intFromPtr(mh.lower), a);
    try testing.expectEqual(a + 4 * MEM_BLOCKSIZE, b);
    try testing.expectEqual(b + 6 * MEM_BLOCKSIZE, c);
    try expectConsistent(mh);

    // b back: free space between two blocks, and c says so.
    give(mh, b, unmark(b), false);
    try expectConsistent(mh);
    try testing.expect(@as(*MemBlock, @ptrFromInt(c)).prevFree());
    // Five blocks' worth from b's six: a crumb is left, c still after
    // free space.
    const d = mark(take(mh, 5 * MEM_BLOCKSIZE, false).?, 5 * MEM_BLOCKSIZE, false);
    try testing.expectEqual(b, d);
    try expectConsistent(mh);
    try testing.expect(@as(*MemBlock, @ptrFromInt(c)).prevFree());
    // d back: joined with the crumb above it.
    give(mh, d, unmark(d), false);
    try expectConsistent(mh);
    // a back: joined with the chunk above.
    give(mh, a, unmark(a), false);
    try expectConsistent(mh);
    try testing.expect(@as(*MemBlock, @ptrFromInt(c)).prevFree());
    // From the top: the region's end.
    const top = takeTop(mh, 3 * MEM_BLOCKSIZE, false).?;
    try testing.expectEqual(@intFromPtr(mh.upper) - 3 * MEM_BLOCKSIZE, top.at);
    try testing.expect(top.prev_free);
    _ = mark(top.at, 3 * MEM_BLOCKSIZE, true);
    try expectConsistent(mh);
    give(mh, top.at, unmark(top.at), false);
    // c back: everything one chunk again.
    give(mh, c, unmark(c), false);
    try expectWhole(mh);
    try testing.expectEqual(all, mh.free);

    // The whole region in one block, then nothing is left.
    const whole = mark(take(mh, all, false).?, all, false);
    try testing.expectEqual(@as(usize, 0), mh.free);
    try testing.expect(take(mh, 2 * MEM_BLOCKSIZE, false) == null);
    give(mh, whole, unmark(whole), false);
    try expectWhole(mh);
}

test "a chunk that fits is found in the list its size falls in" {
    var buf: [16 * 1024]u8 align(16) = undefined;
    const mh = create(buf.len, 0, 0, &buf, "fit").?;
    // A hole of 37 blocks between two blocks, the rest taken: a block of
    // 37 is rounded up past its list, and found in it all the same.
    const a = mark(take(mh, 37 * MEM_BLOCKSIZE, false).?, 37 * MEM_BLOCKSIZE, false);
    const rest_bytes = mh.free - 2 * MEM_BLOCKSIZE;
    const b = mark(take(mh, 2 * MEM_BLOCKSIZE, false).?, 2 * MEM_BLOCKSIZE, false);
    const rest = mark(take(mh, rest_bytes, false).?, rest_bytes, false);
    give(mh, a, unmark(a), false);
    try testing.expectEqual(37 * MEM_BLOCKSIZE, largest(mh));
    const again = take(mh, 37 * MEM_BLOCKSIZE, false).?;
    try testing.expectEqual(a, again);
    _ = mark(again, 37 * MEM_BLOCKSIZE, false);
    give(mh, again, unmark(again), false);
    give(mh, b, unmark(b), false);
    give(mh, rest, unmark(rest), false);
    try expectWhole(mh);
}

test "many blocks taken and given back at random: the region stays whole" {
    var buf: [256 * 1024]u8 align(16) = undefined;
    const mh = create(buf.len, 0, 0, &buf, "random").?;
    const all = mh.free;
    var prng = std.Random.DefaultPrng.init(0x51_0f_1e55);
    const random = prng.random();
    var held: [400]usize = @splat(0);
    var rounds: usize = 0;
    while (rounds < 20000) : (rounds += 1) {
        const slot = &held[random.uintLessThan(usize, held.len)];
        if (slot.* != 0) {
            give(mh, slot.*, unmark(slot.*), false);
            slot.* = 0;
        } else {
            const whole = (2 + random.uintLessThan(usize, if (random.boolean()) 8 else 200)) * MEM_BLOCKSIZE;
            if (random.uintLessThan(u8, 16) == 0) {
                const top = takeTop(mh, whole, false) orelse continue;
                slot.* = mark(top.at, whole, top.prev_free);
            } else {
                slot.* = mark(take(mh, whole, false) orelse continue, whole, false);
            }
        }
        if (rounds % 97 == 0) try expectConsistent(mh);
    }
    try expectConsistent(mh);
    for (&held) |*slot| if (slot.* != 0) {
        give(mh, slot.*, unmark(slot.*), false);
        slot.* = 0;
    };
    try expectWhole(mh);
    try testing.expectEqual(all, mh.free);
}

test "while memory debugging is on, free memory keeps its pattern" {
    var buf: [8 * 1024]u8 align(16) = undefined;
    const mh = create(buf.len, 0, 0, &buf, "debug").?;
    const span = interior(@intFromPtr(mh.lower), mh.free);
    fill(span.at, span.bytes);
    const a = mark(take(mh, 8 * MEM_BLOCKSIZE, true).?, 8 * MEM_BLOCKSIZE, false);
    const b = mark(take(mh, 4 * MEM_BLOCKSIZE, true).?, 4 * MEM_BLOCKSIZE, false);
    give(mh, a, unmark(a), true);
    const top = takeTop(mh, 3 * MEM_BLOCKSIZE, true).?;
    _ = mark(top.at, 3 * MEM_BLOCKSIZE, top.prev_free);
    // Every free chunk holds the pattern between its own words.
    var walk = sdk.exec.RegionWalk.init(mh);
    while (walk.next()) |stretch| {
        if (!stretch.free) continue;
        const inside = interior(stretch.start, stretch.bytes);
        const words: [*]const u32 = @ptrFromInt(inside.at);
        for (words[0 .. inside.bytes / 4]) |w| try testing.expectEqual(sdk.exec.MEM_PATTERN_FREED, w);
    }
    give(mh, top.at, unmark(top.at), true);
    give(mh, b, unmark(b), true);
    try expectWhole(mh);
    const inside = interior(@intFromPtr(mh.lower), mh.free);
    const words: [*]const u32 = @ptrFromInt(inside.at);
    for (words[0 .. inside.bytes / 4]) |w| try testing.expectEqual(sdk.exec.MEM_PATTERN_FREED, w);
}
