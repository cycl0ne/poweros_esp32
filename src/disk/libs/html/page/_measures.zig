// SPDX-License-Identifier: MIT
//! What a page's texts measured in its fonts, kept: how far each moves
//! the point, by the face it is in, its letter and word spacing, its
//! direction and its bytes.
//!
//! A page's layout measures the same words over and over - every layout
//! of a box measures its text again, a flex in a flex lays its items out
//! several times, and the next layout, for another width or a state,
//! measures them all again - and each measure is graphics.library's
//! `TextLength`, which lays the text out in its fonts and takes memory
//! for it from exec. On the machines that was most of a layout's time
//! (the html and css plan's row 12: GitHub's page in QEMU's q35, nine
//! tenths of its layout in exec's `Allocate` and `Deallocate`). A
//! measure kept is not asked again.
//!
//! Only the faces the page keeps until it is disposed of (`Face.kept`)
//! are keyed: their pointers name one font for as long as the page
//! lives. The texts are copied in, so what they were cut from may go.
//! At `most_entries` texts, or `most_text` bytes of them, all are let
//! go and the keeping begins again.

const std = @import("std");
const engine = @import("html");

const Memory = engine.memory.Memory;
const Spacing = engine.page_seam.Spacing;

/// The longest text kept, in bytes: a word, or a run of a few.
pub const most_bytes = 64;
/// How many texts are kept at most, and how many bytes of them.
const most_entries = 1 << 16;
const most_text = 1 << 21;
/// The room the table is made with first, in entries: a power of two.
const first_room = 1024;

const Entry = struct {
    /// The face, null for an empty slot.
    face: ?*const anyopaque = null,
    hash: u32 = 0,
    /// Where its bytes are in `text`, and how many.
    at: u32 = 0,
    length: u8 = 0,
    rtl: bool = false,
    letter: i32 = 0,
    word: i32 = 0,
    width: i32 = 0,
};

pub const Measures = struct {
    /// Open addressing, at most half full; `room` a power of two.
    entries: []Entry = &.{},
    count: usize = 0,
    text: []u8 = &.{},
    text_used: usize = 0,

    pub fn deinit(m: *Measures, memory: Memory) void {
        memory.free(Entry, m.entries);
        memory.free(u8, m.text);
        m.* = .{};
    }

    fn hashOf(face: *const anyopaque, text: []const u8, spacing: Spacing, rtl: bool) u32 {
        var h = std.hash.Wyhash.init(@intFromPtr(face));
        h.update(text);
        h.update(std.mem.asBytes(&spacing.letter));
        h.update(std.mem.asBytes(&spacing.word));
        h.update(&.{@intFromBool(rtl)});
        return @truncate(h.final());
    }

    /// How far `text` moved the point in `face`, if it is kept.
    pub fn get(m: *const Measures, face: *const anyopaque, text: []const u8, spacing: Spacing, rtl: bool) ?i32 {
        if (m.count == 0 or text.len > most_bytes) return null;
        const hash = hashOf(face, text, spacing, rtl);
        const mask = m.entries.len - 1;
        var at: usize = hash & mask;
        while (true) : (at = (at + 1) & mask) {
            const e = &m.entries[at];
            const f = e.face orelse return null;
            if (e.hash == hash and f == face and e.length == text.len and e.rtl == rtl and
                e.letter == spacing.letter and e.word == spacing.word and
                std.mem.eql(u8, m.text[e.at..][0..e.length], text)) return e.width;
        }
    }

    /// `width` kept as how far `text` moves the point in `face`; nothing
    /// where there is no memory for it.
    pub fn put(m: *Measures, memory: Memory, face: *const anyopaque, text: []const u8, spacing: Spacing, rtl: bool, width: i32) void {
        if (text.len > most_bytes) return;
        if (m.count >= most_entries or m.text_used + text.len > most_text) m.clear();
        if ((m.count + 1) * 2 > m.entries.len and !m.grow(memory)) return;
        if (m.text_used + text.len > m.text.len and !m.growText(memory, text.len)) return;
        const hash = hashOf(face, text, spacing, rtl);
        m.insert(.{
            .face = face,
            .hash = hash,
            .at = @intCast(m.text_used),
            .length = @intCast(text.len),
            .rtl = rtl,
            .letter = spacing.letter,
            .word = spacing.word,
            .width = width,
        });
        @memcpy(m.text[m.text_used..][0..text.len], text);
        m.text_used += text.len;
        m.count += 1;
    }

    fn insert(m: *Measures, e: Entry) void {
        const mask = m.entries.len - 1;
        var at: usize = e.hash & mask;
        while (m.entries[at].face != null) at = (at + 1) & mask;
        m.entries[at] = e;
    }

    fn clear(m: *Measures) void {
        @memset(m.entries, .{});
        m.count = 0;
        m.text_used = 0;
    }

    fn grow(m: *Measures, memory: Memory) bool {
        const room = if (m.entries.len == 0) first_room else m.entries.len * 2;
        const fresh = memory.alloc(Entry, room) orelse return false;
        @memset(fresh, .{});
        const old = m.entries;
        m.entries = fresh;
        for (old) |e| {
            if (e.face != null) m.insert(e);
        }
        memory.free(Entry, old);
        return true;
    }

    fn growText(m: *Measures, memory: Memory, more: usize) bool {
        const room = @max(m.text.len * 2, @max(16 * 1024, m.text_used + more));
        const fresh = memory.alloc(u8, room) orelse return false;
        @memcpy(fresh[0..m.text_used], m.text[0..m.text_used]);
        memory.free(u8, m.text);
        m.text = fresh;
        return true;
    }
};

test "measures kept: found again by face, spacing, direction and bytes; let go at the most" {
    const testing = std.testing;
    const T = struct {
        fn alloc(_: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
            const block = testing.allocator.alignedAlloc(u8, .@"8", bytes) catch return null;
            return block.ptr;
        }
        fn free(_: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
            testing.allocator.free(block[0..bytes]);
        }
    };
    const memory = Memory{ .allocFn = T.alloc, .freeFn = T.free };
    var m = Measures{};
    defer m.deinit(memory);
    var a: u8 = 0;
    var b: u8 = 0;
    try testing.expectEqual(@as(?i32, null), m.get(&a, "word", .{}, false));
    m.put(memory, &a, "word", .{}, false, 640);
    m.put(memory, &a, "word", .{ .letter = 64 }, false, 896);
    m.put(memory, &b, "word", .{}, false, 512);
    m.put(memory, &a, "word", .{}, true, 650);
    try testing.expectEqual(@as(?i32, 640), m.get(&a, "word", .{}, false));
    try testing.expectEqual(@as(?i32, 896), m.get(&a, "word", .{ .letter = 64 }, false));
    try testing.expectEqual(@as(?i32, 512), m.get(&b, "word", .{}, false));
    try testing.expectEqual(@as(?i32, 650), m.get(&a, "word", .{}, true));
    try testing.expectEqual(@as(?i32, null), m.get(&a, "words", .{}, false));
    // Many, through the table's growing, each found.
    var name: [8]u8 = undefined;
    var i: u32 = 0;
    while (i < 5000) : (i += 1) {
        const text = std.fmt.bufPrint(&name, "w{d}", .{i}) catch unreachable;
        m.put(memory, &a, text, .{}, false, @intCast(i));
    }
    i = 0;
    while (i < 5000) : (i += 1) {
        const text = std.fmt.bufPrint(&name, "w{d}", .{i}) catch unreachable;
        try testing.expectEqual(@as(?i32, @intCast(i)), m.get(&a, text, .{}, false));
    }
    // A text too long is not kept.
    const long = "x" ** (most_bytes + 1);
    m.put(memory, &a, long, .{}, false, 1);
    try testing.expectEqual(@as(?i32, null), m.get(&a, long, .{}, false));
}
