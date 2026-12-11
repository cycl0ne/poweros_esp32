// SPDX-License-Identifier: MIT
//! What `getenv` has handed out: a list on the opener's heap, one entry
//! for each name asked, its head in the base (`environment`).
//!
//! C's `getenv` answers a text that nobody frees, so the library has to
//! keep it, and to keep it where it is: the program may hold on to the
//! address for as long as it runs. Were each call to keep a new copy, a
//! program that asks for the same variable in a loop would fill its
//! heap. So a name has one entry, and asking again writes the value
//! into the entry it has. Only a value that has outgrown its entry gets
//! a new one, with twice the room or more, and the old one is taken off
//! the list and left on the heap, a string still: the rooms a name
//! leaves behind come to less than the room it has now. Everything
//! goes with the heap when the library is closed.

const std = @import("std");
const LibCBase = @import("../libc_base.zig").LibCBase;
const _heap = @import("../memory/_heap.zig");

/// One name's entry. Behind it in the same block: the name with its
/// NUL, then `room` bytes for the value.
const Entry = extern struct {
    next: ?*Entry,
    name_length: usize,
    /// How many bytes the value has room for, its NUL among them.
    room: usize,

    fn name(entry: *Entry) []u8 {
        const bytes: [*]u8 = @ptrCast(entry);
        return bytes[@sizeOf(Entry)..][0..entry.name_length];
    }

    fn value(entry: *Entry) [*:0]u8 {
        const bytes: [*]u8 = @ptrCast(entry);
        return @ptrCast(bytes + @sizeOf(Entry) + entry.name_length + 1);
    }
};

/// The value of `name` kept, and the kept text answered: the entry the
/// name has when the value fits into it, else a new one in its place on
/// the list. Null when there is no memory; the name's entry is then as
/// it was.
pub fn keep(base: *LibCBase, name: []const u8, value: []const u8) ?[*:0]u8 {
    // The link that leads to the name's entry: the head's, or the
    // `next` of the entry before it.
    var link: *?*Entry = @ptrCast(&base.environment);
    while (link.*) |entry| : (link = &entry.next) {
        if (std.mem.eql(u8, entry.name(), name)) break;
    }
    var room = value.len + 1;
    if (link.*) |entry| {
        if (value.len < entry.room) {
            const kept = entry.value();
            // Left alone when it says the same: a reader of the text
            // handed out before sees no byte change under it.
            if (!std.mem.eql(u8, std.mem.span(kept), value)) {
                @memcpy(kept[0..value.len], value);
                kept[value.len] = 0;
            }
            return kept;
        }
        // Twice the room it had, at least: the entries a growing value
        // leaves behind then come to less than the one it has.
        room = @max(room, std.math.mul(usize, entry.room, 2) catch return null);
    }
    const size = std.math.add(usize, @sizeOf(Entry) + name.len + 1, room) catch return null;
    const block = _heap.alloc(base, size) orelse return null;
    const entry: *Entry = @ptrCast(@alignCast(block));
    entry.* = .{ .next = null, .name_length = name.len, .room = room };
    @memcpy(entry.name(), name);
    entry.name().ptr[name.len] = 0;
    const kept = entry.value();
    @memcpy(kept[0..value.len], value);
    kept[value.len] = 0;
    // The entry it had leaves the list and stays on the heap: its text
    // may still be read by whoever was handed it.
    if (link.*) |old| entry.next = old.next;
    link.* = entry;
    return kept;
}
