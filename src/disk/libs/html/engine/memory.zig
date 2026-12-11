// SPDX-License-Identifier: MIT
//! Memory for the `html` module: what the caller gives - html.library
//! exec's AllocVec and FreeVec, a host test its allocator -, a list that
//! grows in it, and the pool a document's nodes and strings come from.

/// Where the module's memory comes from. Every block is aligned to 8
/// bytes, which every type here needs at most.
pub const Memory = struct {
    context: ?*anyopaque = null,
    allocFn: *const fn (context: ?*anyopaque, bytes: usize) ?[*]align(8) u8,
    freeFn: *const fn (context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void,

    /// Room for `n` of `T`, not cleared; null without it.
    pub fn alloc(memory: Memory, comptime T: type, n: usize) ?[]T {
        comptime if (@alignOf(T) > 8) @compileError("memory: a type aligned past 8 bytes");
        if (n == 0) return &.{};
        const bytes = @mulWithOverflow(n, @sizeOf(T));
        if (bytes[1] != 0) return null;
        const block = memory.allocFn(memory.context, bytes[0]) orelse return null;
        const items: [*]T = @ptrCast(block);
        return items[0..n];
    }

    pub fn free(memory: Memory, comptime T: type, items: []T) void {
        if (items.len == 0) return;
        memory.freeFn(memory.context, @ptrCast(@alignCast(items.ptr)), items.len * @sizeOf(T));
    }

    /// One `T`, not cleared.
    pub fn create(memory: Memory, comptime T: type) ?*T {
        const one = memory.alloc(T, 1) orelse return null;
        return &one[0];
    }

    pub fn destroy(memory: Memory, comptime T: type, item: *T) void {
        memory.free(T, @as([*]T, @ptrCast(item))[0..1]);
    }
};

pub const Error = error{OutOfMemory};

/// What styling and laying out a page fail with: memory ran out, or the
/// program stopped it (`AbortLayout`, html.library 1.17).
pub const PageError = Error || error{Aborted};

/// Items kept in a row, the room doubled each time it runs out, and kept
/// when the list is emptied.
pub fn List(comptime T: type) type {
    return struct {
        const Self = @This();

        room: []T = &.{},
        len: usize = 0,

        pub fn items(list: *const Self) []T {
            return list.room[0..list.len];
        }

        pub fn clear(list: *Self) void {
            list.len = 0;
        }

        /// Room for `more` past what is there; the list as it was without
        /// it.
        pub fn reserve(list: *Self, memory: Memory, more: usize) Error!void {
            const wanted = list.len + more;
            if (wanted <= list.room.len) return;
            var size: usize = @max(list.room.len * 2, 16);
            while (size < wanted) size *= 2;
            const bigger = memory.alloc(T, size) orelse return error.OutOfMemory;
            @memcpy(bigger[0..list.len], list.room[0..list.len]);
            memory.free(T, list.room);
            list.room = bigger;
        }

        pub fn append(list: *Self, memory: Memory, item: T) Error!void {
            if (list.len == list.room.len) try list.reserve(memory, 1);
            list.room[list.len] = item;
            list.len += 1;
        }

        pub fn appendSlice(list: *Self, memory: Memory, more: []const T) Error!void {
            try list.reserve(memory, more.len);
            @memcpy(list.room[list.len..][0..more.len], more);
            list.len += more.len;
        }

        /// The last item, taken off; null when there is none.
        pub fn pop(list: *Self) ?T {
            if (list.len == 0) return null;
            list.len -= 1;
            return list.room[list.len];
        }

        pub fn last(list: *const Self) ?T {
            return if (list.len == 0) null else list.room[list.len - 1];
        }

        /// The item at `index` taken out, those after it moved up.
        pub fn orderedRemove(list: *Self, index: usize) void {
            var i = index;
            while (i + 1 < list.len) : (i += 1) list.room[i] = list.room[i + 1];
            list.len -= 1;
        }

        /// `item` put at `index`, those from it moved down.
        pub fn insert(list: *Self, memory: Memory, index: usize, item: T) Error!void {
            try list.reserve(memory, 1);
            var i = list.len;
            while (i > index) : (i -= 1) list.room[i] = list.room[i - 1];
            list.room[index] = item;
            list.len += 1;
        }

        pub fn deinit(list: *Self, memory: Memory) void {
            memory.free(T, list.room);
            list.* = .{};
        }
    };
}

/// `items` sorted by `less(context, a, b)`, those alike kept in their
/// order, in O(n log n): already sorted - as what is gathered mostly
/// is - left so; few by insertion; else merged by runs through a buffer
/// from `memory`. Not by `std.mem.sort`, whose block sort keeps 512 of
/// them on the stack - frames of 4 to 30 KB, deep in a layout or a
/// repaint on a program's 32 KB stack, which the library runs on -
/// nor by insertion alone, which takes the square of how many there
/// are out of order (html.library 1.56's review: 2,000 flex items in a
/// `wrap-reverse` row laid out in 95 ms rather than 7). Shared by the
/// engine since 1.57.
pub fn sortStable(comptime T: type, memory: Memory, items: []T, context: anytype, comptime less: fn (@TypeOf(context), T, T) bool) Error!void {
    var i: usize = 1;
    while (i < items.len and !less(context, items[i], items[i - 1])) i += 1;
    if (i >= items.len) return;
    const run = 16;
    if (items.len <= run) return std.sort.insertion(T, items, context, less);
    const buffer = memory.alloc(T, items.len) orelse return error.OutOfMemory;
    defer memory.free(T, buffer);
    var lo: usize = 0;
    while (lo < items.len) : (lo += run) std.sort.insertion(T, items[lo..@min(lo + run, items.len)], context, less);
    var from: []T = items;
    var into: []T = buffer;
    var width: usize = run;
    while (width < items.len) : (width *= 2) {
        lo = 0;
        while (lo < items.len) : (lo += 2 * width) {
            const mid = @min(lo + width, items.len);
            const hi = @min(lo + 2 * width, items.len);
            var a = lo;
            var b = mid;
            var k = lo;
            while (a < mid and b < hi) : (k += 1) {
                if (less(context, from[b], from[a])) {
                    into[k] = from[b];
                    b += 1;
                } else {
                    into[k] = from[a];
                    a += 1;
                }
            }
            while (a < mid) : (a += 1) {
                into[k] = from[a];
                k += 1;
            }
            while (b < hi) : (b += 1) {
                into[k] = from[b];
                k += 1;
            }
        }
        const was = from;
        from = into;
        into = was;
    }
    if (from.ptr != items.ptr) @memcpy(items, from);
}

/// What a pointer has, looked up by the pointer: open addressing, the
/// room doubled when half of it is used. Entries are not taken out.
pub fn PointerMap(comptime V: type) type {
    return struct {
        const Self = @This();
        const Entry = struct { key: usize = 0, value: V = undefined };

        room: []Entry = &.{},
        count: usize = 0,

        fn slot(room_len: usize, key: usize) usize {
            // Fibonacci hashing of the pointer without its zero low bits.
            const golden: usize = @truncate(0x9E3779B97F4A7C15);
            return ((key >> 3) *% golden) & (room_len - 1);
        }

        pub fn get(map: *const Self, key: *const anyopaque) ?*V {
            if (map.room.len == 0) return null;
            const k = @intFromPtr(key);
            var i = slot(map.room.len, k);
            while (true) : (i = (i + 1) & (map.room.len - 1)) {
                const e = &map.room[i];
                if (e.key == k) return &e.value;
                if (e.key == 0) return null;
            }
        }

        /// `value` kept for `key`, replacing what was there.
        pub fn put(map: *Self, memory: Memory, key: *const anyopaque, value: V) Error!void {
            if (map.get(key)) |v| {
                v.* = value;
                return;
            }
            if ((map.count + 1) * 2 > map.room.len) try map.grow(memory);
            map.place(@intFromPtr(key), value);
            map.count += 1;
        }

        fn place(map: *Self, k: usize, value: V) void {
            var i = slot(map.room.len, k);
            while (map.room[i].key != 0) i = (i + 1) & (map.room.len - 1);
            map.room[i] = .{ .key = k, .value = value };
        }

        fn grow(map: *Self, memory: Memory) Error!void {
            const old = map.room;
            const size = @max(old.len * 2, 16);
            const bigger = memory.alloc(Entry, size) orelse return error.OutOfMemory;
            for (bigger) |*e| e.* = .{};
            map.room = bigger;
            for (old) |e| if (e.key != 0) map.place(e.key, e.value);
            memory.free(Entry, old);
        }

        pub fn deinit(map: *Self, memory: Memory) void {
            memory.free(Entry, map.room);
            map.* = .{};
        }

        /// Every entry taken out, the room kept.
        pub fn clear(map: *Self) void {
            for (map.room) |*e| e.* = .{};
            map.count = 0;
        }
    };
}

/// Blocks handed out one after another from chunks of the caller's
/// memory and given back all at once: a document's nodes, attributes and
/// strings. A request larger than a chunk's quarter gets a chunk of its
/// own, so a page's long text wastes nothing.
pub const Pool = struct {
    memory: Memory,
    /// The chunk blocks come from, the ones filled before it behind it.
    chunk: ?*Chunk = null,
    used: usize = 0,

    /// A chunk's room: with its head, 32 KB - the largest block of a
    /// class of the heap html.library gives a page (libs/heap's
    /// `most_class`).
    const chunk_bytes = 32 * 1024 - @sizeOf(Chunk);

    const Chunk = extern struct {
        next: ?*Chunk,
        /// The bytes after the header.
        size: usize,
    };

    pub fn init(memory: Memory) Pool {
        return .{ .memory = memory };
    }

    /// The bytes its chunks take of the caller's memory.
    pub fn held(pool: *const Pool) usize {
        var sum: usize = 0;
        var chunk = pool.chunk;
        while (chunk) |c| : (chunk = c.next) sum += @sizeOf(Chunk) + c.size;
        return sum;
    }

    /// Every block given back.
    pub fn deinit(pool: *Pool) void {
        var chunk = pool.chunk;
        while (chunk) |c| {
            chunk = c.next;
            const block: [*]align(8) u8 = @ptrCast(c);
            pool.memory.freeFn(pool.memory.context, block, @sizeOf(Chunk) + c.size);
        }
        pool.chunk = null;
        pool.used = 0;
    }

    fn newChunk(pool: *Pool, size: usize) ?*Chunk {
        const block = pool.memory.allocFn(pool.memory.context, @sizeOf(Chunk) + size) orelse return null;
        const chunk: *Chunk = @ptrCast(block);
        chunk.size = size;
        return chunk;
    }

    fn bytes(pool: *Pool, n: usize) ?[*]align(8) u8 {
        const size = (n + 7) & ~@as(usize, 7);
        if (pool.chunk) |c| {
            if (pool.used + size <= c.size) {
                const base: [*]align(8) u8 = @ptrCast(c);
                const at = base + @sizeOf(Chunk) + pool.used;
                pool.used += size;
                return @alignCast(at);
            }
        }
        if (size > chunk_bytes / 4) {
            // A chunk of its own, put behind the one blocks come from.
            const own = pool.newChunk(size) orelse return null;
            if (pool.chunk) |c| {
                own.next = c.next;
                c.next = own;
            } else {
                own.next = null;
                pool.chunk = own;
                pool.used = size;
            }
            const base: [*]align(8) u8 = @ptrCast(own);
            return @alignCast(base + @sizeOf(Chunk));
        }
        const fresh = pool.newChunk(chunk_bytes) orelse return null;
        fresh.next = pool.chunk;
        pool.chunk = fresh;
        pool.used = size;
        const base: [*]align(8) u8 = @ptrCast(fresh);
        return @alignCast(base + @sizeOf(Chunk));
    }

    /// Room for `n` of `T`, not cleared; null without it.
    pub fn alloc(pool: *Pool, comptime T: type, n: usize) ?[]T {
        comptime if (@alignOf(T) > 8) @compileError("pool: a type aligned past 8 bytes");
        if (n == 0) return &.{};
        const size = @mulWithOverflow(n, @sizeOf(T));
        if (size[1] != 0) return null;
        const block = pool.bytes(size[0]) orelse return null;
        const items: [*]T = @ptrCast(block);
        return items[0..n];
    }

    pub fn create(pool: *Pool, comptime T: type) ?*T {
        const one = pool.alloc(T, 1) orelse return null;
        return &one[0];
    }

    /// `text` copied, with a NUL after it.
    pub fn dupeZ(pool: *Pool, text: []const u8) ?[:0]u8 {
        const room = pool.alloc(u8, text.len + 1) orelse return null;
        @memcpy(room[0..text.len], text);
        room[text.len] = 0;
        return room[0..text.len :0];
    }
};

// --- tests ---------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;

/// Memory from the test allocator, which finds what is not given back.
pub const test_memory = Memory{ .allocFn = testAlloc, .freeFn = testFree };

fn testAlloc(context: ?*anyopaque, n: usize) ?[*]align(8) u8 {
    _ = context;
    const block = testing.allocator.alignedAlloc(u8, .@"8", n) catch return null;
    return block.ptr;
}

fn testFree(context: ?*anyopaque, block: [*]align(8) u8, n: usize) void {
    _ = context;
    testing.allocator.free(@as([]align(8) u8, block[0..n]));
}

test "a pool's blocks: small ones share chunks, a large one has its own, all given back at once" {
    var pool = Pool.init(test_memory);
    defer pool.deinit();
    const a = pool.alloc(u8, 3).?;
    const b = pool.alloc(u64, 2).?;
    try testing.expect(@intFromPtr(b.ptr) % 8 == 0);
    try testing.expect(@intFromPtr(b.ptr) >= @intFromPtr(a.ptr) + 8);
    const big = pool.alloc(u8, 100_000).?;
    big[99_999] = 1;
    const c = pool.alloc(u8, 5).?;
    // Still from the first chunk: the large one went behind it.
    try testing.expect(@intFromPtr(c.ptr) < @intFromPtr(a.ptr) + Pool.chunk_bytes);
    const s = pool.dupeZ("text").?;
    try testing.expectEqualStrings("text", s);
    try testing.expectEqual(@as(u8, 0), s.ptr[4]);
}

test "a list grows and keeps its items in order" {
    var list: List(u32) = .{};
    defer list.deinit(test_memory);
    for (0..100) |i| try list.append(test_memory, @intCast(i));
    try list.insert(test_memory, 0, 1000);
    list.orderedRemove(1);
    try testing.expectEqual(@as(usize, 100), list.len);
    try testing.expectEqual(@as(u32, 1000), list.items()[0]);
    try testing.expectEqual(@as(u32, 1), list.items()[1]);
    try testing.expectEqual(@as(?u32, 99), list.pop());
}

test "a pointer map finds what each pointer has, past growing" {
    var map: PointerMap(u32) = .{};
    defer map.deinit(test_memory);
    var things: [100]u64 = undefined;
    for (&things, 0..) |*t, i| try map.put(test_memory, t, @intCast(i));
    for (&things, 0..) |*t, i| try testing.expectEqual(@as(u32, @intCast(i)), map.get(t).?.*);
    try map.put(test_memory, &things[7], 700);
    try testing.expectEqual(@as(u32, 700), map.get(&things[7]).?.*);
    try testing.expectEqual(@as(usize, 100), map.count);
    var other: u64 = 0;
    try testing.expect(map.get(&other) == null);
}

test "a stable sort orders as std.mem.sort does, those alike in their order, at every length" {
    const Pair = struct { key: u8, at: u32 };
    const Less = struct {
        fn less(bound: u8, a: Pair, b: Pair) bool {
            return a.key % bound < b.key % bound;
        }
    };
    var prng = std.Random.DefaultPrng.init(57);
    const random = prng.random();
    var mine: [300]Pair = undefined;
    var theirs: [300]Pair = undefined;
    for ([_]usize{ 0, 1, 2, 15, 16, 17, 33, 100, 300 }) |n| {
        for (0..n) |i| mine[i] = .{ .key = random.int(u8), .at = @intCast(i) };
        // Sorted already, a run at the end out of order, and shuffled.
        for (0..3) |round| {
            if (round == 0) std.mem.sort(Pair, mine[0..n], @as(u8, 7), Less.less);
            if (round == 1 and n > 4) mine[n - 1].key = 0;
            if (round == 2) random.shuffle(Pair, mine[0..n]);
            @memcpy(theirs[0..n], mine[0..n]);
            try sortStable(Pair, test_memory, mine[0..n], @as(u8, 7), Less.less);
            std.mem.sort(Pair, theirs[0..n], @as(u8, 7), Less.less);
            for (mine[0..n], theirs[0..n]) |x, y| try testing.expectEqual(y, x);
        }
    }
}
