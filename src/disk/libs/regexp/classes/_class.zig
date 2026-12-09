// SPDX-License-Identifier: MIT
//! A class's members: its characters as runs (_ranges.zig), and the
//! strings of no character or of two and more a class of the `v` flag
//! may hold - `\q{...}`, the emoji sequences - in a table by their hash,
//! each string in a block of its own. A string of one character is that
//! character, kept with the runs. Two classes are joined, intersected or
//! subtracted run by run and string by string, and a class's members are
//! mapped through the case a match without care for it compares by
//! (_case.zig). The table doubles when it holds as many strings as it
//! has slots.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _ranges = @import("_ranges.zig");
const _case = @import("_case.zig");
const Ranges = _ranges.Ranges;
pub const Op = _ranges.Op;
pub const Error = _ranges.Error;

/// A string of the class: its characters follow it in its block.
pub const Entry = extern struct {
    next: ?*Entry,
    hash: u32,
    len: u32,

    /// The string's characters.
    pub fn chars(entry: *Entry) []u32 {
        const after: [*]u8 = @as([*]u8, @ptrCast(entry)) + @sizeOf(Entry);
        const first: [*]u32 = @ptrCast(@alignCast(after));
        return first[0..entry.len];
    }
};

/// The hash a string is filed under.
fn hashOf(chars: []const u32) u32 {
    var hash: u32 = 1;
    for (chars) |char| hash = hash *% 263 +% char;
    return hash *% 0x61C8_8647;
}

/// Whether two strings are the same characters.
fn same(one: []const u32, other: []const u32) bool {
    if (one.len != other.len) return false;
    for (one, other) |a_char, b_char| {
        if (a_char != b_char) return false;
    }
    return true;
}

/// A class: empty as it is made; `free` gives back all it took.
pub const Class = struct {
    ranges: Ranges = .{},
    /// How many strings the table holds.
    strings: u32 = 0,
    table: ?[*]?*Entry = null,
    /// The table's slots, a power of two; 0 before the first string.
    slots: u32 = 0,
    /// The bits of a hash that pick its slot.
    bits: u5 = 0,

    /// Everything given back; the class is empty again.
    pub fn free(class: *Class, sys: *ExecBase) void {
        class.freeStrings(sys);
        class.ranges.free(sys);
    }

    fn freeStrings(class: *Class, sys: *ExecBase) void {
        if (class.table) |table| {
            for (table[0..class.slots]) |head| {
                var entry = head;
                while (entry) |one| {
                    entry = one.next;
                    sys.FreeVec(one);
                }
            }
            sys.FreeVec(@ptrCast(table));
        }
        class.strings = 0;
        class.table = null;
        class.slots = 0;
        class.bits = 0;
    }

    fn slotOf(class: *const Class, hash: u32) u32 {
        return hash >> @intCast(@as(u6, 32) - class.bits);
    }

    /// The string's entry, if the class holds it.
    fn find(class: *const Class, chars: []const u32, hash: u32) ?*Entry {
        if (class.strings == 0) return null;
        var entry = class.table.?[class.slotOf(hash)];
        while (entry) |one| : (entry = one.next) {
            if (one.hash == hash and same(one.chars(), chars)) return one;
        }
        return null;
    }

    /// Whether the class holds `chars` as a string.
    pub fn hasString(class: *const Class, chars: []const u32) bool {
        return class.find(chars, hashOf(chars)) != null;
    }

    /// A string the class does not hold yet, filed.
    fn insert(class: *Class, sys: *ExecBase, chars: []const u32, hash: u32) Error!void {
        if (class.strings + 1 > class.slots) try class.grow(sys);
        const bytes = @sizeOf(Entry) + chars.len * @sizeOf(u32);
        const entry: *Entry = @ptrCast(@alignCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return error.NoMemory));
        entry.* = .{ .next = null, .hash = hash, .len = @intCast(chars.len) };
        @memcpy(entry.chars(), chars);
        const slot = class.slotOf(hash);
        entry.next = class.table.?[slot];
        class.table.?[slot] = entry;
        class.strings += 1;
    }

    /// The table made twice the size, at least 16 slots, every string
    /// filed again.
    fn grow(class: *Class, sys: *ExecBase) Error!void {
        const bits: u5 = @max(class.bits + 1, 4);
        const slots = @as(u32, 1) << bits;
        const table: [*]?*Entry = @ptrCast(@alignCast(sys.AllocVec(@as(usize, slots) * @sizeOf(?*Entry), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return error.NoMemory));
        if (class.table) |old| {
            for (old[0..class.slots]) |head| {
                var entry = head;
                while (entry) |one| {
                    entry = one.next;
                    const slot = one.hash >> @intCast(@as(u6, 32) - bits);
                    one.next = table[slot];
                    table[slot] = one;
                }
            }
            sys.FreeVec(@ptrCast(old));
        }
        class.table = table;
        class.slots = slots;
        class.bits = bits;
    }

    /// `chars` a member: one character with the runs, any other string
    /// in the table once.
    pub fn add(class: *Class, sys: *ExecBase, chars: []const u32) Error!void {
        if (chars.len == 1) return class.ranges.joinRun(sys, chars[0], chars[0]);
        const hash = hashOf(chars);
        if (class.find(chars, hash) == null) try class.insert(sys, chars, hash);
    }

    /// The class made what `op` makes of it and `other`.
    pub fn apply(class: *Class, sys: *ExecBase, other: *const Class, op: Op) Error!void {
        try class.ranges.apply(sys, other.ranges.slice(), op);
        switch (op) {
            .join => {
                if (other.strings == 0) return;
                for (other.table.?[0..other.slots]) |head| {
                    var entry = head;
                    while (entry) |one| : (entry = one.next) {
                        if (class.find(one.chars(), one.hash) == null) try class.insert(sys, one.chars(), one.hash);
                    }
                }
            },
            .intersect, .subtract => {
                const table = class.table orelse return;
                for (table[0..class.slots]) |*head| {
                    var link: *?*Entry = head;
                    while (link.*) |one| {
                        const in_other = other.find(one.chars(), one.hash) != null;
                        const keep = if (op == .intersect) in_other else !in_other;
                        if (keep) {
                            link = &one.next;
                        } else {
                            link.* = one.next;
                            class.strings -= 1;
                            sys.FreeVec(one);
                        }
                    }
                }
            },
        }
    }

    /// Every member made what it stands for in a match without care for
    /// case: the runs mapped as a whole, each string character by
    /// character - two strings may become one.
    pub fn mapCase(class: *Class, sys: *ExecBase, ub: *UnicodeBase, unicode_rule: bool) Error!void {
        try _case.mapRanges(&class.ranges, sys, ub, unicode_rule);
        if (class.strings == 0) return;
        // The strings taken out of the class, mapped, and filed again.
        var old = class.*;
        old.ranges = .{};
        class.strings = 0;
        class.table = null;
        class.slots = 0;
        class.bits = 0;
        defer old.freeStrings(sys);
        for (old.table.?[0..old.slots]) |head| {
            var entry = head;
            while (entry) |one| : (entry = one.next) {
                const chars = one.chars();
                for (chars) |*char| char.* = _case.canonical(ub, char.*, unicode_rule);
                try class.add(sys, chars);
            }
        }
    }

    /// The strings one after another, from the first for null; null after
    /// the last.
    pub fn nextString(class: *const Class, after: ?*Entry) ?*Entry {
        const table = class.table orelse return null;
        var slot: u32 = 0;
        if (after) |one| {
            if (one.next) |next| return next;
            slot = class.slotOf(one.hash) + 1;
        }
        while (slot < class.slots) : (slot += 1) {
            if (table[slot]) |head| return head;
        }
        return null;
    }
};
