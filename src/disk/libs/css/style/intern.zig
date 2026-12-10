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

/// One copy of each value of type `T` given: what the values are kept
/// in is `values` (the cascade's arena); the table is in `table` memory.
pub fn Set(comptime T: type) type {
    return struct {
        const Self = @This();
        const Slot = struct { hash: u64, value: *const T };

        slots: []?Slot = &.{},
        count: usize = 0,
        /// The value given back last: the next is often the same, as an
        /// element's group often is its parent's or sibling's.
        last: ?*const T = null,

        pub fn deinit(set: *Self, table: Memory) void {
            table.free(?Slot, set.slots);
            set.* = .{};
        }

        /// Forgets every value (the arena they are in is emptied too).
        pub fn clear(set: *Self) void {
            @memset(set.slots, null);
            set.count = 0;
            set.last = null;
        }

        pub fn intern(set: *Self, table: Memory, values: Memory, value: *const T) Error!*const T {
            if (set.last) |last| if (equal(T, last, value)) return last;
            const h = hashOf(T, value);
            if (set.find(h, value)) |found| {
                set.last = found;
                return found;
            }
            if ((set.count + 1) * 4 > set.slots.len * 3) try set.grow(table);
            const copy = values.create(T) orelse return error.OutOfMemory;
            copy.* = value.*;
            set.put(.{ .hash = h, .value = copy });
            set.last = copy;
            return copy;
        }

        fn find(set: *const Self, h: u64, value: *const T) ?*const T {
            if (set.slots.len == 0) return null;
            const mask = set.slots.len - 1;
            var at: usize = @intCast(h & mask);
            while (set.slots[at]) |slot| : (at = (at + 1) & mask) {
                if (slot.hash == h and equal(T, slot.value, value)) return slot.value;
            }
            return null;
        }

        fn put(set: *Self, slot: Slot) void {
            const mask = set.slots.len - 1;
            var at: usize = @intCast(slot.hash & mask);
            while (set.slots[at] != null) at = (at + 1) & mask;
            set.slots[at] = slot;
            set.count += 1;
        }

        fn grow(set: *Self, table: Memory) Error!void {
            const size = @max(set.slots.len * 2, 64);
            const slots = table.alloc(?Slot, size) orelse return error.OutOfMemory;
            @memset(slots, null);
            const old = set.slots;
            set.slots = slots;
            set.count = 0;
            for (old) |slot| if (slot) |s| set.put(s);
            table.free(?Slot, old);
        }
    };
}

/// One copy of each list of `T`.
pub fn Lists(comptime T: type) type {
    return struct {
        const Self = @This();
        const Slot = struct { hash: u64, items: []const T };

        slots: []?Slot = &.{},
        count: usize = 0,

        pub fn deinit(set: *Self, table: Memory) void {
            table.free(?Slot, set.slots);
            set.* = .{};
        }

        pub fn clear(set: *Self) void {
            @memset(set.slots, null);
            set.count = 0;
        }

        pub fn intern(set: *Self, table: Memory, values: Memory, items: []const T) Error![]const T {
            const h = hashSlice(T, items);
            if (set.find(h, items)) |found| return found;
            if ((set.count + 1) * 4 > set.slots.len * 3) try set.grow(table);
            // At least one item's room: a list's pointer is never null.
            const copy = values.alloc(T, @max(items.len, 1)) orelse return error.OutOfMemory;
            @memcpy(copy[0..items.len], items);
            const kept = copy[0..items.len];
            set.put(.{ .hash = h, .items = kept });
            return kept;
        }

        fn find(set: *const Self, h: u64, items: []const T) ?[]const T {
            if (set.slots.len == 0) return null;
            const mask = set.slots.len - 1;
            var at: usize = @intCast(h & mask);
            while (set.slots[at]) |slot| : (at = (at + 1) & mask) {
                if (slot.hash != h or slot.items.len != items.len) continue;
                const same = for (slot.items, items) |*x, *y| {
                    if (!equal(T, x, y)) break false;
                } else true;
                if (same) return slot.items;
            }
            return null;
        }

        fn put(set: *Self, slot: Slot) void {
            const mask = set.slots.len - 1;
            var at: usize = @intCast(slot.hash & mask);
            while (set.slots[at] != null) at = (at + 1) & mask;
            set.slots[at] = slot;
            set.count += 1;
        }

        fn grow(set: *Self, table: Memory) Error!void {
            const size = @max(set.slots.len * 2, 64);
            const slots = table.alloc(?Slot, size) orelse return error.OutOfMemory;
            @memset(slots, null);
            const old = set.slots;
            set.slots = slots;
            set.count = 0;
            for (old) |slot| if (slot) |s| set.put(s);
            table.free(?Slot, old);
        }
    };
}

/// Text kept once, each with a zero after it.
pub const Strings = struct {
    const Slot = struct { hash: u64, text: [*:0]const u8, len: usize };

    slots: []?Slot = &.{},
    count: usize = 0,

    pub fn deinit(set: *Strings, table: Memory) void {
        table.free(?Slot, set.slots);
        set.* = .{};
    }

    pub fn clear(set: *Strings) void {
        @memset(set.slots, null);
        set.count = 0;
    }

    pub fn intern(set: *Strings, table: Memory, values: Memory, text: []const u8) Error![*:0]const u8 {
        const h = std.hash.Wyhash.hash(1, text);
        if (set.slots.len > 0) {
            const mask = set.slots.len - 1;
            var at: usize = @intCast(h & mask);
            while (set.slots[at]) |slot| : (at = (at + 1) & mask) {
                if (slot.hash == h and slot.len == text.len and std.mem.eql(u8, slot.text[0..slot.len], text)) return slot.text;
            }
        }
        if ((set.count + 1) * 4 > set.slots.len * 3) try set.grow(table);
        const copy = values.alloc(u8, text.len + 1) orelse return error.OutOfMemory;
        @memcpy(copy[0..text.len], text);
        copy[text.len] = 0;
        const kept: [*:0]const u8 = @ptrCast(copy.ptr);
        set.put(.{ .hash = h, .text = kept, .len = text.len });
        return kept;
    }

    fn put(set: *Strings, slot: Slot) void {
        const mask = set.slots.len - 1;
        var at: usize = @intCast(slot.hash & mask);
        while (set.slots[at] != null) at = (at + 1) & mask;
        set.slots[at] = slot;
        set.count += 1;
    }

    fn grow(set: *Strings, table: Memory) Error!void {
        const size = @max(set.slots.len * 2, 64);
        const slots = table.alloc(?Slot, size) orelse return error.OutOfMemory;
        @memset(slots, null);
        const old = set.slots;
        set.slots = slots;
        set.count = 0;
        for (old) |slot| if (slot) |s| set.put(s);
        table.free(?Slot, old);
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
    const a = try set.intern(test_memory, values, &.{ .x = 1, .kind = 2, .y = 3 });
    const b = try set.intern(test_memory, values, &.{ .x = 1, .kind = 2, .y = 3 });
    const c = try set.intern(test_memory, values, &.{ .x = 1, .kind = 2, .y = 4 });
    try testing.expectEqual(a, b);
    try testing.expect(a != c);
    for (0..500) |i| _ = try set.intern(test_memory, values, &.{ .x = @floatFromInt(i), .kind = 0, .y = 0 });
    try testing.expectEqual(a, try set.intern(test_memory, values, &.{ .x = 1, .kind = 2, .y = 3 }));

    var strings: Strings = .{};
    defer strings.deinit(test_memory);
    const s1 = try strings.intern(test_memory, values, "Helvetica");
    const s2 = try strings.intern(test_memory, values, "Helvetica");
    try testing.expectEqual(s1, s2);
    try testing.expectEqualStrings("Helvetica", std.mem.span(s1));
    const n1 = try set.intern(test_memory, values, &.{ .x = 0, .kind = 0, .y = 0, .name = s1 });
    const n2 = try set.intern(test_memory, values, &.{ .x = 0, .kind = 0, .y = 0, .name = s2 });
    try testing.expectEqual(n1, n2);

    var lists: Lists(u32) = .{};
    defer lists.deinit(test_memory);
    const l1 = try lists.intern(test_memory, values, &.{ 1, 2, 3 });
    const l2 = try lists.intern(test_memory, values, &.{ 1, 2, 3 });
    try testing.expectEqual(l1.ptr, l2.ptr);
    const empty = try lists.intern(test_memory, values, &.{});
    try testing.expectEqual(@as(usize, 0), empty.len);

    // Packed flags and nested structs.
    const Flags = packed struct(u8) { a: bool = false, b: bool = false, _: u6 = 0 };
    const Outer = extern struct { flags: Flags, inner: Point, list: [2]f32 };
    try testing.expect(equal(Outer, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }));
    try testing.expect(!equal(Outer, &.{ .flags = .{ .a = true }, .inner = a.*, .list = .{ 1, 2 } }, &.{ .flags = .{ .b = true }, .inner = a.*, .list = .{ 1, 2 } }));
}
