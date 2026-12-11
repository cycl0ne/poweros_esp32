// SPDX-License-Identifier: MIT
//! Values kept once: a group of `css.Style` that two elements compute
//! the same is one group, a string or a list the same is one copy - so a
//! page of ten thousand elements keeps a few hundred groups (the plan's
//! §3.3).
//!
//! Values are compared field by field, not byte by byte, as the groups'
//! padding is anything: a number by its bits, a pointer by its address.
//! Strings and lists are kept here before a group points to them, so
//! two groups with the same text point to the same copy and compare the
//! same.
//!
//! **Several tasks** (1.30): while a cascade styles on several cores, its
//! walks keep their values in the same tables. A table is looked up
//! without a lock and added to under one (`Lock`): an entry is made
//! whole - in the walk's arena - before its address is put in a slot,
//! and a slot is written once, its hash before its address; a task that
//! reads an address reads what it points to after it, as every machine
//! these run on orders a load by the address it was loaded from. A task
//! that misses looks again under the lock before it adds, so two tasks
//! never keep two copies of one value. A table that grows is copied
//! into a larger one made before the lock is taken, and published whole;
//! the old one stays until the table is cleared, as another task may
//! still be reading it. Nothing is allocated under the lock.

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;

pub const Error = error{OutOfMemory};

/// A hash being worked out: each field's bits mixed in as a word, which
/// takes a few instructions where a byte stream's hasher takes a call.
pub const Hasher = struct {
    state: u64 = 0,

    fn word(h: *Hasher, x: u64) void {
        h.state = (std.math.rotl(u64, h.state, 5) ^ x) *% 0x517cc1b727220a95;
    }

    /// The words mixed once more, so that the low bits, which a table's
    /// slot is chosen by, depend on every bit of every word.
    pub fn final(h: Hasher) u64 {
        var x = h.state;
        x ^= x >> 33;
        x *%= 0xff51afd7ed558ccd;
        x ^= x >> 33;
        x *%= 0xc4ceb9fe1a85ec53;
        x ^= x >> 33;
        return x;
    }
};

/// A value's fields hashed: what `equal` compares.
pub fn hash(comptime T: type, value: *const T, hasher: *Hasher) void {
    switch (@typeInfo(T)) {
        .int => hashBits(T, value.*, hasher),
        .bool => hasher.word(@intFromBool(value.*)),
        .@"enum" => |e| hashBits(e.tag_type, @intFromEnum(value.*), hasher),
        .float => {
            const bits: std.meta.Int(.unsigned, @bitSizeOf(T)) = @bitCast(value.*);
            hashBits(@TypeOf(bits), bits, hasher);
        },
        .pointer => |p| {
            if (p.size == .slice) {
                hasher.word(@intFromPtr(value.ptr));
                hasher.word(value.len);
            } else {
                hasher.word(@intFromPtr(value.*));
            }
        },
        .optional => |o| switch (@typeInfo(o.child)) {
            .pointer => hasher.word(if (value.*) |v| @intFromPtr(v) else 0),
            else => {
                if (value.*) |v| {
                    hasher.word(1);
                    hash(o.child, &v, hasher);
                } else hasher.word(0);
            },
        },
        .@"struct" => |s| {
            if (s.layout == .@"packed") {
                const bits: s.backing_integer.? = @bitCast(value.*);
                hashBits(s.backing_integer.?, bits, hasher);
            } else inline for (s.fields) |f| hash(f.type, &@field(value.*, f.name), hasher);
        },
        .array => |a| if (a.child == u8) {
            hasher.word(std.hash.Wyhash.hash(0, value));
        } else for (value) |*item| hash(a.child, item, hasher),
        else => @compileError("intern: no hash for " ++ @typeName(T)),
    }
}

/// An integer's value mixed in, a word at a time.
fn hashBits(comptime T: type, value: T, hasher: *Hasher) void {
    const bits = @bitSizeOf(T);
    if (bits == 0) return;
    const U = std.meta.Int(.unsigned, bits);
    const u: U = @bitCast(value);
    if (bits <= 64) return hasher.word(u);
    var shift: usize = 0;
    while (shift < bits) : (shift += 64) hasher.word(@truncate(u >> @intCast(shift)));
}

/// Whether two values' fields are the same.
pub fn equal(comptime T: type, a: *const T, b: *const T) bool {
    switch (@typeInfo(T)) {
        .int, .bool, .@"enum" => return a.* == b.*,
        .float => {
            const Bits = std.meta.Int(.unsigned, @bitSizeOf(T));
            return @as(Bits, @bitCast(a.*)) == @as(Bits, @bitCast(b.*));
        },
        .pointer => |p| {
            if (p.size == .slice) return a.ptr == b.ptr and a.len == b.len;
            return a.* == b.*;
        },
        .optional => |o| switch (@typeInfo(o.child)) {
            .pointer => return a.* == b.*,
            else => {
                if (a.* == null or b.* == null) return a.* == null and b.* == null;
                return equal(o.child, &a.*.?, &b.*.?);
            },
        },
        .@"struct" => |s| {
            if (s.layout == .@"packed") {
                const Bits = s.backing_integer.?;
                return @as(Bits, @bitCast(a.*)) == @as(Bits, @bitCast(b.*));
            }
            inline for (s.fields) |f| {
                if (!equal(f.type, &@field(a.*, f.name), &@field(b.*, f.name))) return false;
            }
            return true;
        },
        .array => |arr| {
            for (a, b) |*x, *y| if (!equal(arr.child, x, y)) return false;
            return true;
        },
        else => @compileError("intern: no comparison for " ++ @typeName(T)),
    }
}

fn hashOf(comptime T: type, value: *const T) u64 {
    var hasher: Hasher = .{};
    hash(T, value, &hasher);
    return hasher.final();
}

fn hashSlice(comptime T: type, items: []const T) u64 {
    var hasher: Hasher = .{};
    hasher.word(items.len);
    for (items) |*item| hash(T, item, &hasher);
    return hasher.final();
}

// --- several tasks ----------------------------------------------------------------------

/// What a table's additions are taken under while several tasks style
/// (1.30): exec's spinlock in the library, the host's in a test.
pub const Lock = struct {
    context: ?*anyopaque = null,
    acquireFn: *const fn (context: ?*anyopaque) void,
    releaseFn: *const fn (context: ?*anyopaque) void,

    pub fn acquire(lock: *const Lock) void {
        lock.acquireFn(lock.context);
    }

    pub fn release(lock: *const Lock) void {
        lock.releaseFn(lock.context);
    }
};

/// A lock of the module's own: a word taken by an atomic exchange, tried
/// again while another task holds it.
pub const SpinLock = struct {
    state: u32 = 0,

    pub fn lock(s: *SpinLock) Lock {
        return .{ .context = s, .acquireFn = acquire, .releaseFn = release };
    }

    fn acquire(context: ?*anyopaque) void {
        const s: *SpinLock = @ptrCast(@alignCast(context.?));
        while (@cmpxchgWeak(u32, &s.state, 0, 1, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
    }

    fn release(context: ?*anyopaque) void {
        const s: *SpinLock = @ptrCast(@alignCast(context.?));
        @atomicStore(u32, &s.state, 0, .release);
    }
};

/// The slots of a kept table, by the hash of what each entry holds: an
/// entry's address and the low half of its hash, both 0 for an empty
/// slot. Looked up without a lock, added to under one (`put`); grown by
/// a copy, the old slots kept until the table is cleared.
pub fn Table(comptime E: type) type {
    // Extern: its fields where they are written, the lines apart.
    return extern struct {
        const Self = @This();

        pub const Slot = extern struct {
            hash: u32 = 0,
            entry: ?*const E = null,
        };

        /// A block of slots: this, then `len` slots.
        const Block = struct {
            len: usize,
            /// The blocks it was grown from, kept for the tasks that may
            /// still read them.
            previous: ?*Block = null,

            const header = std.mem.alignForward(usize, @sizeOf(Block), @alignOf(Slot));

            fn slots(b: *Block) [*]Slot {
                const base: [*]u8 = @ptrCast(b);
                return @ptrCast(@alignCast(base + header));
            }

            fn bytes(len: usize) usize {
                return header + len * @sizeOf(Slot);
            }
        };

        /// The slots, published whole: read by every lookup, so a cache
        /// line away from `count`, which every addition writes, and from
        /// the next table's - while several walks style (1.30).
        block: ?*Block = null,
        apart: [56]u8 = @splat(0),
        /// How many entries it holds: written under the lock.
        count: usize = 0,
        apart_too: [56]u8 = @splat(0),

        fn newBlock(table: Memory, len: usize) ?*Block {
            const raw = table.allocFn(table.context, Block.bytes(len)) orelse return null;
            const b: *Block = @ptrCast(@alignCast(raw));
            b.* = .{ .len = len };
            @memset(b.slots()[0..len], .{});
            return b;
        }

        fn freeBlock(table: Memory, b: *Block) void {
            table.freeFn(table.context, @ptrCast(@alignCast(b)), Block.bytes(b.len));
        }

        fn freeChain(table: Memory, first: ?*Block) void {
            var at = first;
            while (at) |b| {
                at = b.previous;
                freeBlock(table, b);
            }
        }

        pub fn deinit(t: *Self, table: Memory) void {
            freeChain(table, t.block);
            t.* = .{};
        }

        /// Every entry forgotten (what they are in is emptied too), the
        /// slots kept, the old ones given back: no task reads them now.
        pub fn clear(t: *Self, table: Memory) void {
            const b = t.block orelse return;
            freeChain(table, b.previous);
            b.previous = null;
            @memset(b.slots()[0..b.len], .{});
            t.count = 0;
        }

        /// The entry of hash `h` that `same(context, entry)` says is the
        /// one looked for; null where there is none yet. Without a lock.
        pub fn find(t: *const Self, h: u64, context: anytype, comptime same: fn (@TypeOf(context), *const E) bool) ?*const E {
            const b = @atomicLoad(?*Block, &t.block, .monotonic) orelse return null;
            const slots = b.slots();
            const mask = b.len - 1;
            const low: u32 = @truncate(h);
            var at: usize = @intCast(h & mask);
            while (true) : (at = (at + 1) & mask) {
                const entry = @atomicLoad(?*const E, &slots[at].entry, .monotonic) orelse return null;
                if (@atomicLoad(u32, &slots[at].hash, .monotonic) == low and same(context, entry)) return entry;
            }
        }

        /// `entry`, of hash `h`, put in - under `lock`, where several tasks
        /// add - unless another task has put in one `same` meanwhile: the
        /// one there. A table that would be more than three quarters
        /// full grows to twice its slots, `initial` at first, the larger
        /// one made before the lock is taken.
        pub fn put(t: *Self, table: Memory, lock: ?*const Lock, h: u64, entry: *const E, context: anytype, comptime same: fn (@TypeOf(context), *const E) bool, initial: usize) Error!*const E {
            var spare: ?*Block = null;
            defer if (spare) |b| freeBlock(table, b);
            while (true) {
                const current = @atomicLoad(?*Block, &t.block, .monotonic);
                const len = if (current) |b| b.len else 0;
                const count = @atomicLoad(usize, &t.count, .monotonic);
                if ((count + 1) * 4 > len * 3) {
                    const wanted = @max(len * 2, initial);
                    if (spare == null or spare.?.len < wanted) {
                        if (spare) |b| freeBlock(table, b);
                        spare = null;
                        spare = newBlock(table, wanted) orelse return error.OutOfMemory;
                    }
                }
                if (lock) |l| l.acquire();
                // Another task may have added it, or grown the table,
                // since it was looked up.
                if (lock != null) {
                    if (t.find(h, context, same)) |found| {
                        lock.?.release();
                        return found;
                    }
                }
                const now = t.block;
                const room = if (now) |b| b.len else 0;
                if ((t.count + 1) * 4 > room * 3) {
                    const grown = spare orelse {
                        if (lock) |l| l.release();
                        continue;
                    };
                    if (grown.len <= room) {
                        if (lock) |l| l.release();
                        continue;
                    }
                    spare = null;
                    if (now) |old| {
                        const mask = grown.len - 1;
                        const to = grown.slots();
                        for (old.slots()[0..old.len]) |slot| {
                            if (slot.entry == null) continue;
                            // The slot's low hash bits are those the
                            // larger table places it by.
                            var at: usize = slot.hash & mask;
                            while (to[at].entry != null) at = (at + 1) & mask;
                            to[at] = slot;
                        }
                        if (lock == null) {
                            // No other task reads the old slots.
                            grown.previous = old.previous;
                            freeBlock(table, old);
                        } else grown.previous = old;
                    }
                    @atomicStore(?*Block, &t.block, grown, .release);
                }
                const b = t.block.?;
                const slots = b.slots();
                const mask = b.len - 1;
                var at: usize = @intCast(h & mask);
                while (slots[at].entry != null) at = (at + 1) & mask;
                @atomicStore(u32, &slots[at].hash, @truncate(h), .monotonic);
                @atomicStore(?*const E, &slots[at].entry, entry, .release);
                @atomicStore(usize, &t.count, t.count + 1, .monotonic);
                if (lock) |l| l.release();
                return entry;
            }
        }
    };
}

/// One copy of each value of type `T` given: what the values are kept
/// in is `values` (a walk's arena); the table is in `table` memory.
pub fn Set(comptime T: type) type {
    return struct {
        const Self = @This();

        table: Table(T) = .{},

        pub fn deinit(set: *Self, table: Memory) void {
            set.table.deinit(table);
        }

        /// Forgets every value (the arena they are in is emptied too).
        pub fn clear(set: *Self, table: Memory) void {
            set.table.clear(table);
        }

        /// How many values it keeps.
        pub fn count(set: *const Self) usize {
            return set.table.count;
        }

        /// The value kept with the fields of `value`, kept now if it is
        /// new. `last` is the one a walk was given back last - the next
        /// is often the same, as an element's group often is its parent's
        /// or sibling's -, set to this one.
        pub fn intern(set: *Self, table: Memory, lock: ?*const Lock, values: Memory, last: ?*?*const T, value: *const T) Error!*const T {
            if (last) |l| if (l.*) |known| if (equal(T, known, value)) return known;
            const h = hashOf(T, value);
            const kept = set.table.find(h, value, same) orelse kept: {
                const copy = values.create(T) orelse return error.OutOfMemory;
                copy.* = value.*;
                break :kept try set.table.put(table, lock, h, copy, value, same, 64);
            };
            if (last) |l| l.* = kept;
            return kept;
        }

        fn same(value: *const T, kept: *const T) bool {
            return equal(T, kept, value);
        }
    };
}

/// A list or a text as it is kept: its length, then its items.
const Head = extern struct {
    len: u64,

    fn itemsOf(head: *const Head, comptime T: type) [*]const T {
        const base: [*]const u8 = @ptrCast(head);
        return @ptrCast(@alignCast(base + @sizeOf(Head)));
    }
};

/// One copy of each list of `T`.
pub fn Lists(comptime T: type) type {
    comptime std.debug.assert(@alignOf(T) <= @alignOf(Head));
    return struct {
        const Self = @This();

        table: Table(Head) = .{},

        pub fn deinit(set: *Self, table: Memory) void {
            set.table.deinit(table);
        }

        pub fn clear(set: *Self, table: Memory) void {
            set.table.clear(table);
        }

        pub fn intern(set: *Self, table: Memory, lock: ?*const Lock, values: Memory, items: []const T) Error![]const T {
            const h = hashSlice(T, items);
            if (set.table.find(h, items, same)) |found| return found.itemsOf(T)[0..items.len];
            // At least one item's room: a list's pointer is never null.
            const size = @sizeOf(Head) + @max(items.len, 1) * @sizeOf(T);
            const raw = values.allocFn(values.context, size) orelse return error.OutOfMemory;
            const head: *Head = @ptrCast(raw);
            head.* = .{ .len = items.len };
            const copy: [*]T = @constCast(head.itemsOf(T));
            @memcpy(copy[0..items.len], items);
            const kept = try set.table.put(table, lock, h, head, items, same, 64);
            return kept.itemsOf(T)[0..items.len];
        }

        fn same(items: []const T, head: *const Head) bool {
            if (head.len != items.len) return false;
            for (head.itemsOf(T)[0..items.len], items) |*x, *y| {
                if (!equal(T, x, y)) return false;
            }
            return true;
        }
    };
}

/// Text kept once, each with a zero after it.
pub const Strings = struct {
    table: Table(Head) = .{},

    pub fn deinit(set: *Strings, table: Memory) void {
        set.table.deinit(table);
    }

    pub fn clear(set: *Strings, table: Memory) void {
        set.table.clear(table);
    }

    pub fn intern(set: *Strings, table: Memory, lock: ?*const Lock, values: Memory, text: []const u8) Error![*:0]const u8 {
        const h = std.hash.Wyhash.hash(1, text);
        if (set.table.find(h, text, same)) |found| return @ptrCast(found.itemsOf(u8));
        const raw = values.allocFn(values.context, @sizeOf(Head) + text.len + 1) orelse return error.OutOfMemory;
        const head: *Head = @ptrCast(raw);
        head.* = .{ .len = text.len };
        const copy: [*]u8 = @constCast(head.itemsOf(u8));
        @memcpy(copy[0..text.len], text);
        copy[text.len] = 0;
        const kept = try set.table.put(table, lock, h, head, text, same, 64);
        return @ptrCast(kept.itemsOf(u8));
    }

    fn same(text: []const u8, head: *const Head) bool {
        return head.len == text.len and std.mem.eql(u8, head.itemsOf(u8)[0..text.len], text);
    }
};

// --- an arena ---------------------------------------------------------------------------

/// Memory given out in blocks and given back all at once: what a
/// cascade's styles are kept in until it is reset.
pub const Arena = struct {
    /// Where the blocks come from.
    backing: Memory,
    /// The blocks, each with the one before it at its start.
    last: ?*Chunk = null,
    used: usize = 0,

    const Chunk = struct {
        previous: ?*Chunk,
        size: usize,
    };

    const chunk_size = 64 * 1024;

    pub fn memory(arena: *Arena) Memory {
        return .{ .context = arena, .allocFn = alloc, .freeFn = free, .sorter = arena.backing.sorter };
    }

    /// Everything given back.
    pub fn reset(arena: *Arena) void {
        var chunk = arena.last;
        while (chunk) |c| {
            chunk = c.previous;
            const block: [*]align(8) u8 = @ptrCast(@alignCast(c));
            arena.backing.freeFn(arena.backing.context, block, c.size);
        }
        arena.last = null;
        arena.used = 0;
    }

    fn alloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
        const arena: *Arena = @ptrCast(@alignCast(context.?));
        const size = std.mem.alignForward(usize, bytes, 8);
        if (arena.last) |chunk| {
            if (arena.used + size <= chunk.size) {
                const base: [*]align(8) u8 = @ptrCast(@alignCast(chunk));
                const at = base + arena.used;
                arena.used += size;
                return @alignCast(at);
            }
        }
        const header = std.mem.alignForward(usize, @sizeOf(Chunk), 8);
        if (size > chunk_size / 4) {
            // A block of its own, kept behind the one being filled, which
            // goes on being filled: what is left of it is not lost.
            const block = arena.backing.allocFn(arena.backing.context, header + size) orelse return null;
            const chunk: *Chunk = @ptrCast(block);
            if (arena.last) |current| {
                chunk.* = .{ .previous = current.previous, .size = header + size };
                current.previous = chunk;
            } else {
                chunk.* = .{ .previous = null, .size = header + size };
                arena.last = chunk;
                arena.used = header + size;
            }
            return @alignCast(block + header);
        }
        const chunk_bytes = chunk_size;
        const block = arena.backing.allocFn(arena.backing.context, chunk_bytes) orelse return null;
        const chunk: *Chunk = @ptrCast(block);
        chunk.* = .{ .previous = arena.last, .size = chunk_bytes };
        arena.last = chunk;
        arena.used = header + size;
        return @alignCast(block + header);
    }

    fn free(context: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
        _ = context;
        _ = block;
        _ = bytes;
    }
};

// --- tests ----------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

test "values kept once" {
    var arena = Arena{ .backing = test_memory };
    defer arena.reset();
    const values = arena.memory();
    const Point = extern struct { x: f32, kind: u8, y: f32, name: ?[*:0]const u8 = null };
    var set: Set(Point) = .{};
    defer set.deinit(test_memory);
    var last: ?*const Point = null;
    const a = try set.intern(test_memory, null, values, &last, &.{ .x = 1, .kind = 2, .y = 3 });
    const b = try set.intern(test_memory, null, values, null, &.{ .x = 1, .kind = 2, .y = 3 });
    const c = try set.intern(test_memory, null, values, &last, &.{ .x = 1, .kind = 2, .y = 4 });
    try testing.expectEqual(a, b);
    try testing.expect(a != c);
    try testing.expectEqual(c, last.?);
    for (0..500) |i| _ = try set.intern(test_memory, null, values, &last, &.{ .x = @floatFromInt(i), .kind = 0, .y = 0 });
    try testing.expectEqual(a, try set.intern(test_memory, null, values, &last, &.{ .x = 1, .kind = 2, .y = 3 }));

    var strings: Strings = .{};
    defer strings.deinit(test_memory);
    const s1 = try strings.intern(test_memory, null, values, "Helvetica");
    const s2 = try strings.intern(test_memory, null, values, "Helvetica");
    try testing.expectEqual(s1, s2);
    try testing.expectEqualStrings("Helvetica", std.mem.span(s1));
    const n1 = try set.intern(test_memory, null, values, null, &.{ .x = 0, .kind = 0, .y = 0, .name = s1 });
    const n2 = try set.intern(test_memory, null, values, null, &.{ .x = 0, .kind = 0, .y = 0, .name = s2 });
    try testing.expectEqual(n1, n2);

    var lists: Lists(u32) = .{};
    defer lists.deinit(test_memory);
    const l1 = try lists.intern(test_memory, null, values, &.{ 1, 2, 3 });
    const l2 = try lists.intern(test_memory, null, values, &.{ 1, 2, 3 });
    try testing.expectEqual(l1.ptr, l2.ptr);
    const empty = try lists.intern(test_memory, null, values, &.{});
    try testing.expectEqual(@as(usize, 0), empty.len);
    const empty_again = try lists.intern(test_memory, null, values, &.{});
    try testing.expectEqual(empty.ptr, empty_again.ptr);

    // Cleared, the slots kept, and filled again.
    set.clear(test_memory);
    try testing.expectEqual(@as(usize, 0), set.count());
    const d = try set.intern(test_memory, null, values, null, &.{ .x = 1, .kind = 2, .y = 3 });
    try testing.expectEqual(d, try set.intern(test_memory, null, values, null, &.{ .x = 1, .kind = 2, .y = 3 }));

    // Packed flags and nested structs.
    const Flags = packed struct(u8) { a: bool = false, b: bool = false, _: u6 = 0 };
    const Outer = extern struct { flags: Flags, inner: Point, list: [2]f32 };
    try testing.expect(equal(Outer, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }));
    try testing.expect(!equal(Outer, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }, &.{ .flags = .{ .b = true }, .inner = a.*, .list = .{ 1, 2 } }));
}

/// What each task of the test below kept: the same values all of them
/// keep, and values of its own.
const Kept = struct {
    const shared = 3000;
    const own = 1000;
    points: [shared + own]*const TestPoint = undefined,
    texts: [shared + own][*:0]const u8 = undefined,
    lists: [shared + own][]const u32 = undefined,
    failed: bool = false,
};

const TestPoint = extern struct { x: u32, y: u32 };

const Shared = struct {
    points: Set(TestPoint) = .{},
    strings: Strings = .{},
    lists: Lists(u32) = .{},
    spin: SpinLock = .{},
};

fn keepMany(shared: *Shared, task: u32, kept: *Kept) void {
    var arena = Arena{ .backing = test_memory };
    // The values are the table's until it is deinited: the arena is
    // given back by the test after.
    const values = arena.memory();
    const lock = shared.spin.lock();
    var last: ?*const TestPoint = null;
    var text_room: [32]u8 = undefined;
    for (0..Kept.shared + Kept.own) |i| {
        const n: u32 = if (i < Kept.shared) @intCast(i) else @intCast(100_000 * (task + 1) + i);
        kept.points[i] = shared.points.intern(test_memory, &lock, values, &last, &.{ .x = n, .y = n *% 7 }) catch {
            kept.failed = true;
            return;
        };
        const text = std.fmt.bufPrint(&text_room, "text {d}", .{n}) catch unreachable;
        kept.texts[i] = shared.strings.intern(test_memory, &lock, values, text) catch {
            kept.failed = true;
            return;
        };
        kept.lists[i] = shared.lists.intern(test_memory, &lock, values, &.{ n, n + 1, n % 5 }) catch {
            kept.failed = true;
            return;
        };
    }
    // Each task its own: read once they are joined.
    arenas[task] = arena;
}

var arenas: [8]Arena = undefined;

test "values kept once by eight tasks at once (1.30): the same values the same copy, each task's own its own" {
    var shared = Shared{};
    defer {
        shared.points.deinit(test_memory);
        shared.strings.deinit(test_memory);
        shared.lists.deinit(test_memory);
    }
    const kept = try testing.allocator.alloc(Kept, 8);
    defer testing.allocator.free(kept);
    for (kept) |*k| k.* = .{};
    var threads: [8]std.Thread = undefined;
    for (&threads, 0..) |*t, task| t.* = try std.Thread.spawn(.{}, keepMany, .{ &shared, @as(u32, @intCast(task)), &kept[task] });
    for (threads) |t| t.join();
    defer for (&arenas) |*a| a.reset();
    for (kept) |*k| try testing.expect(!k.failed);
    // The values all of them kept: one copy.
    for (0..Kept.shared) |i| for (kept[1..]) |*k| {
        try testing.expectEqual(kept[0].points[i], k.points[i]);
        try testing.expectEqual(kept[0].texts[i], k.texts[i]);
        try testing.expectEqual(kept[0].lists[i].ptr, k.lists[i].ptr);
    };
    try testing.expectEqual(@as(usize, Kept.shared + 8 * Kept.own), shared.points.count());
    try testing.expectEqual(@as(usize, Kept.shared + 8 * Kept.own), shared.strings.table.count);
    try testing.expectEqual(@as(usize, Kept.shared + 8 * Kept.own), shared.lists.table.count);
    // Each found again as it was kept, and holding what it was kept with.
    for (kept, 0..) |*k, task| for (0..Kept.shared + Kept.own) |i| {
        const n: u32 = if (i < Kept.shared) @intCast(i) else @intCast(100_000 * (task + 1) + i);
        try testing.expectEqual(n, k.points[i].x);
        try testing.expectEqual(k.points[i], try shared.points.intern(test_memory, null, test_memory, null, &.{ .x = n, .y = n *% 7 }));
        try testing.expectEqual(n + 1, k.lists[i][1]);
    };
}
