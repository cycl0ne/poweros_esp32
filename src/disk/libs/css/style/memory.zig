// SPDX-License-Identifier: MIT
//! Memory for the `css` module: what the caller gives - css.library
//! exec's AllocVec and FreeVec and utility.library's SortArray, a host
//! test its allocator and a sort of its own - and a list that grows in
//! that memory.

const Hook = @import("sdk").utility.Hook;

/// Where the module's memory comes from. Every block is aligned to 8
/// bytes, which every type here needs at most.
pub const Memory = struct {
    context: ?*anyopaque = null,
    allocFn: *const fn (context: ?*anyopaque, bytes: usize) ?[*]align(8) u8,
    freeFn: *const fn (context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void,
    /// The sort `sort` goes through. A Memory made on another one hands
    /// its sorter on.
    sorter: Sorter,
    /// What gives the memory itself back once all made in it is gone: a
    /// sheet's heap, when it is disposed of (`sheet.dispose`); none, and
    /// nothing is.
    releaseFn: ?*const fn (context: ?*anyopaque) void = null,

    /// `items` put in order in place, `before(context, a, b)` saying
    /// whether `a` goes before `b`: through the caller's sort, a heap
    /// sort that takes no memory and little stack. Not stable: items
    /// that compare alike end in either order, so a key that must keep
    /// the order items came in ends with that order.
    pub fn sort(memory: Memory, comptime T: type, items: []T, context: anytype, comptime before: fn (@TypeOf(context), T, T) bool) void {
        if (items.len < 2 or @sizeOf(T) == 0) return;
        const Context = @TypeOf(context);
        const Compare = struct {
            fn compare(hook: *Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
                const held: Context = if (@sizeOf(Context) == 0) undefined else @as(*const Context, @ptrCast(@alignCast(hook.data.?))).*;
                const a: *const T = @ptrCast(@alignCast(object.?));
                const b: *const T = @ptrCast(@alignCast(message.?));
                const answer: isize = if (before(held, a.*, b.*)) -1 else 0;
                return @bitCast(answer);
            }
        };
        var held = context;
        var hook: Hook = .{ .entry = Compare.compare, .data = if (@sizeOf(Context) == 0) null else @ptrCast(&held) };
        memory.sorter.sortFn(memory.sorter.context, @ptrCast(items.ptr), items.len, @sizeOf(T), &hook);
    }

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

/// A sort the caller gives: the `count` elements of `size` bytes at
/// `array` put in order in place, `hook` called with one element as its
/// object and another as its message and answering - read as an
/// `isize` - below 0 when the object goes before the message. As
/// utility.library's SortArray takes them.
pub const Sorter = struct {
    context: ?*anyopaque = null,
    sortFn: *const fn (context: ?*anyopaque, array: [*]u8, count: usize, size: usize, hook: *Hook) void,
};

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

        /// Room for `more` past what is there; false without it, and the
        /// list as it was.
        pub fn reserve(list: *Self, memory: Memory, more: usize) bool {
            const wanted = list.len + more;
            if (wanted <= list.room.len) return true;
            var size: usize = @max(list.room.len * 2, 16);
            while (size < wanted) size *= 2;
            const bigger = memory.alloc(T, size) orelse return false;
            @memcpy(bigger[0..list.len], list.room[0..list.len]);
            memory.free(T, list.room);
            list.room = bigger;
            return true;
        }

        /// Room for `count` in all, no more than that taken where there
        /// is less; false without it, and the list as it was.
        pub fn reserveExact(list: *Self, memory: Memory, count: usize) bool {
            if (count <= list.room.len) return true;
            const bigger = memory.alloc(T, count) orelse return false;
            @memcpy(bigger[0..list.len], list.room[0..list.len]);
            memory.free(T, list.room);
            list.room = bigger;
            return true;
        }

        /// One more at the end; false without the room for it.
        pub fn append(list: *Self, memory: Memory, item: T) bool {
            if (!list.reserve(memory, 1)) return false;
            list.room[list.len] = item;
            list.len += 1;
            return true;
        }

        /// `more` at the end; false without the room for them.
        pub fn appendSlice(list: *Self, memory: Memory, more: []const T) bool {
            if (!list.reserve(memory, more.len)) return false;
            @memcpy(list.room[list.len..][0..more.len], more);
            list.len += more.len;
            return true;
        }

        /// The last item, taken off; null when there is none.
        pub fn pop(list: *Self) ?T {
            if (list.len == 0) return null;
            list.len -= 1;
            return list.room[list.len];
        }

        pub fn deinit(list: *Self, memory: Memory) void {
            memory.free(T, list.room);
            list.* = .{};
        }
    };
}

// --- tests ---------------------------------------------------------------------

const std = @import("std");
const testing = std.testing;

/// Memory from the test allocator, which finds what is not given back,
/// and SortArray's heap sort written again.
pub const test_memory = Memory{ .allocFn = testAlloc, .freeFn = testFree, .sorter = .{ .sortFn = testSort } };

/// SortArray for a host test: the elements made a heap with the one that
/// goes last on top, the top swapped to the end and the rest made a heap
/// again.
fn testSort(context: ?*anyopaque, array: [*]u8, count: usize, size: usize, hook: *Hook) void {
    _ = context;
    const Heap = struct {
        array: [*]u8,
        size: usize,
        hook: *Hook,

        fn before(h: @This(), a: usize, b: usize) bool {
            const answer: isize = @bitCast(h.hook.entry.?(h.hook, h.array + a * h.size, h.array + b * h.size));
            return answer < 0;
        }

        fn swap(h: @This(), a: usize, b: usize) void {
            for (h.array[a * h.size ..][0..h.size], h.array[b * h.size ..][0..h.size]) |*x, *y| std.mem.swap(u8, x, y);
        }

        fn siftDown(h: @This(), root: usize, end: usize) void {
            var parent = root;
            while (true) {
                var child = parent * 2 + 1;
                if (child >= end) return;
                if (child + 1 < end and h.before(child, child + 1)) child += 1;
                if (!h.before(parent, child)) return;
                h.swap(parent, child);
                parent = child;
            }
        }
    };
    const h: Heap = .{ .array = array, .size = size, .hook = hook };
    var first = count / 2;
    while (first > 0) {
        first -= 1;
        h.siftDown(first, count);
    }
    var end = count;
    while (end > 1) {
        end -= 1;
        h.swap(0, end);
        h.siftDown(0, end);
    }
}

fn testAlloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    _ = context;
    const block = testing.allocator.alignedAlloc(u8, .@"8", bytes) catch return null;
    return block.ptr;
}

fn testFree(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
    _ = context;
    testing.allocator.free(block[0..bytes]);
}

test "a sort through the caller's sorter, with a context" {
    var items = [_]u32{ 5, 3, 9, 1, 7, 3, 8, 2, 6, 4, 0 };
    const keys = [_]u8{ 'e', 'd', 'c', 'b', 'a', 'f', 'g', 'h', 'i', 'j', 'k' };
    // By the key each item indexes, which runs the other way.
    test_memory.sort(u32, &items, @as([]const u8, &keys), struct {
        fn before(table: []const u8, a: u32, b: u32) bool {
            return table[a] < table[b];
        }
    }.before);
    try testing.expectEqualSlices(u32, &.{ 4, 3, 3, 2, 1, 0, 5, 6, 7, 8, 9 }, &items);
    var none: [0]u64 = .{};
    test_memory.sort(u64, &none, {}, struct {
        fn before(_: void, a: u64, b: u64) bool {
            return a < b;
        }
    }.before);
}

test "a list grows, keeps its items, and keeps its room when emptied" {
    var list: List(u32) = .{};
    defer list.deinit(test_memory);
    for (0..100) |i| try testing.expect(list.append(test_memory, @intCast(i)));
    try testing.expect(list.appendSlice(test_memory, &.{ 100, 101 }));
    try testing.expectEqual(@as(usize, 102), list.len);
    try testing.expectEqual(@as(u32, 57), list.items()[57]);
    try testing.expectEqual(@as(?u32, 101), list.pop());
    const room = list.room.len;
    list.clear();
    try testing.expectEqual(@as(usize, 0), list.items().len);
    try testing.expectEqual(@as(?u32, null), list.pop());
    try testing.expectEqual(room, list.room.len);
}
