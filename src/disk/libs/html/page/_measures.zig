// SPDX-License-Identifier: MIT
//! What a page's texts measured in its fonts, kept: how far each moves
//! the point, by the face it is in, its letter and word spacing, its
//! direction - and since 1.29 the column it is set down, if any - and
//! its bytes.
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
//!
//! Since 1.40 a text of a line's length is kept - a line across a page,
//! or down a column of vertical text - not only a word's: a layout
//! measures each line it sets, and the next layout, at the same width,
//! the same lines again. Down a column each is shaped in its fonts
//! upright and turned: Kokoro set `vertical-rl` was laid out again in
//! QEMU's q35 in three quarters of the first layout's time, 17.5 s of
//! 22.8, with words alone kept.
//!
//! Since 1.57 the fonts other than its face's own a text is drawn in
//! are kept alike (`Fallbacks`, `_page.fallbacksIn`): a line of text
//! not of ASCII asks them on every layout - its glyphs laid out by
//! `TextGlyphs` once more, a page of CJK or Arabic shaped twice.

const std = @import("std");
const engine = @import("html");

const Memory = engine.memory.Memory;
const Spacing = engine.page_seam.Spacing;
const Line = engine.page_seam.Fonts.Line;

/// The longest text kept, in bytes: a line's (since 1.40; 64 before,
/// a word's or a run of a few).
pub const most_bytes = 512;
/// How many texts are kept at most, and how many bytes of them.
const most_entries = 1 << 16;
const most_text = 1 << 21;
/// The room a table is made with first, in entries: a power of two.
const first_room = 1024;

/// Which way a text is read, as a measure is kept by: 1 where it is
/// read from right to left, and above that bit the `TEXTORIENT_` value
/// of the column it is set down (since 1.29), 0 along a line.
pub fn way(rtl: bool, column: u8) u8 {
    return @intFromBool(rtl) | column << 1;
}

/// How far each text moves the point.
pub const Measures = Kept(i32, first_room);

/// The lines of the fonts other than its face's own a text is drawn in
/// (`seam.Fonts.fallbacks`), as many as `Found.most`; since 1.57.
pub const Fallbacks = Kept(Found, first_room / 4);

/// What `Fallbacks` keeps of a text: its fallback fonts' lines.
pub const Found = struct {
    /// The most kept: a text drawn in more is asked again.
    pub const most = 4;
    count: u8 = 0,
    lines: [most]Line = @splat(.{}),
};

/// A table of `V`s by face, spacing, way and bytes, made with `first`
/// entries of room.
fn Kept(comptime V: type, comptime first: usize) type {
    return struct {
        const Table = @This();

        const Entry = struct {
            /// The face, null for an empty slot.
            face: ?*const anyopaque = null,
            hash: u32 = 0,
            /// Where its bytes are in `text`, and how many.
            at: u32 = 0,
            length: u16 = 0,
            /// Which way it is read (`way`).
            way: u8 = 0,
            letter: i32 = 0,
            word: i32 = 0,
            value: V = undefined,
        };

        /// Open addressing, at most half full; `room` a power of two.
        entries: []Entry = &.{},
        count: usize = 0,
        text: []u8 = &.{},
        text_used: usize = 0,

        pub fn deinit(m: *Table, memory: Memory) void {
            memory.free(Entry, m.entries);
            memory.free(u8, m.text);
            m.* = .{};
        }

        fn hashOf(face: *const anyopaque, text: []const u8, spacing: Spacing, how: u8) u32 {
            var h = std.hash.Wyhash.init(@intFromPtr(face));
            h.update(text);
            h.update(std.mem.asBytes(&spacing.letter));
            h.update(std.mem.asBytes(&spacing.word));
            h.update(&.{how});
            return @truncate(h.final());
        }

        /// What was kept of `text` in `face` - how far it moved the
        /// point -, if it is; read the `way` it was.
        pub fn get(m: *const Table, face: *const anyopaque, text: []const u8, spacing: Spacing, how: u8) ?V {
            if (m.count == 0 or text.len > most_bytes) return null;
            const hash = hashOf(face, text, spacing, how);
            const mask = m.entries.len - 1;
            var at: usize = hash & mask;
            while (true) : (at = (at + 1) & mask) {
                const e = &m.entries[at];
                const f = e.face orelse return null;
                if (e.hash == hash and f == face and e.length == text.len and e.way == how and
                    e.letter == spacing.letter and e.word == spacing.word and
                    std.mem.eql(u8, m.text[e.at..][0..e.length], text)) return e.value;
            }
        }

        /// `value` kept for `text` in `face` - how far it moves the
        /// point -; nothing where there is no memory for it.
        pub fn put(m: *Table, memory: Memory, face: *const anyopaque, text: []const u8, spacing: Spacing, how: u8, value: V) void {
            if (text.len > most_bytes) return;
            if (m.count >= most_entries or m.text_used + text.len > most_text) m.clear();
            if ((m.count + 1) * 2 > m.entries.len and !m.grow(memory)) return;
            if (m.text_used + text.len > m.text.len and !m.growText(memory, text.len)) return;
            const hash = hashOf(face, text, spacing, how);
            m.insert(.{
                .face = face,
                .hash = hash,
                .at = @intCast(m.text_used),
                .length = @intCast(text.len),
                .way = how,
                .letter = spacing.letter,
                .word = spacing.word,
                .value = value,
            });
            @memcpy(m.text[m.text_used..][0..text.len], text);
            m.text_used += text.len;
            m.count += 1;
        }

        fn insert(m: *Table, e: Entry) void {
            const mask = m.entries.len - 1;
            var at: usize = e.hash & mask;
            while (m.entries[at].face != null) at = (at + 1) & mask;
            m.entries[at] = e;
        }

        fn clear(m: *Table) void {
            @memset(m.entries, .{});
            m.count = 0;
            m.text_used = 0;
        }

        fn grow(m: *Table, memory: Memory) bool {
            const room = if (m.entries.len == 0) first else m.entries.len * 2;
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

        fn growText(m: *Table, memory: Memory, more: usize) bool {
            const room = @max(m.text.len * 2, @max(16 * 1024, m.text_used + more));
            const fresh = memory.alloc(u8, room) orelse return false;
            @memcpy(fresh[0..m.text_used], m.text[0..m.text_used]);
            memory.free(u8, m.text);
            m.text = fresh;
            return true;
        }
    };
}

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
    try testing.expectEqual(@as(?i32, null), m.get(&a, "word", .{}, way(false, 0)));
    m.put(memory, &a, "word", .{}, way(false, 0), 640);
    m.put(memory, &a, "word", .{ .letter = 64 }, way(false, 0), 896);
    m.put(memory, &b, "word", .{}, way(false, 0), 512);
    m.put(memory, &a, "word", .{}, way(true, 0), 650);
    // Down a column, kept apart from across (1.29).
    m.put(memory, &a, "word", .{}, way(false, 1), 700);
    try testing.expectEqual(@as(?i32, 640), m.get(&a, "word", .{}, way(false, 0)));
    try testing.expectEqual(@as(?i32, 896), m.get(&a, "word", .{ .letter = 64 }, way(false, 0)));
    try testing.expectEqual(@as(?i32, 512), m.get(&b, "word", .{}, way(false, 0)));
    try testing.expectEqual(@as(?i32, 650), m.get(&a, "word", .{}, way(true, 0)));
    try testing.expectEqual(@as(?i32, 700), m.get(&a, "word", .{}, way(false, 1)));
    try testing.expectEqual(@as(?i32, null), m.get(&a, "word", .{}, way(true, 1)));
    try testing.expectEqual(@as(?i32, null), m.get(&a, "words", .{}, way(false, 0)));
    // Many, through the table's growing, each found.
    var name: [8]u8 = undefined;
    var i: u32 = 0;
    while (i < 5000) : (i += 1) {
        const text = std.fmt.bufPrint(&name, "w{d}", .{i}) catch unreachable;
        m.put(memory, &a, text, .{}, way(false, 0), @intCast(i));
    }
    i = 0;
    while (i < 5000) : (i += 1) {
        const text = std.fmt.bufPrint(&name, "w{d}", .{i}) catch unreachable;
        try testing.expectEqual(@as(?i32, @intCast(i)), m.get(&a, text, .{}, way(false, 0)));
    }
    // A text too long is not kept.
    const long = "x" ** (most_bytes + 1);
    m.put(memory, &a, long, .{}, way(false, 0), 1);
    try testing.expectEqual(@as(?i32, null), m.get(&a, long, .{}, way(false, 0)));
}

test "measures kept: a line's text, past a byte's length, found again whole (1.40)" {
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
    // A column's line of kanji and kana: three bytes a character.
    const line = "私はその人を常に先生と呼んでいた。" ** 6;
    try testing.expect(line.len > 256 and line.len <= most_bytes);
    var other = line.*;
    other[other.len - 1] ^= 1;
    m.put(memory, &a, line, .{}, way(false, 1), 9600);
    m.put(memory, &a, &other, .{}, way(false, 1), 9601);
    const longest = "y" ** most_bytes;
    m.put(memory, &a, longest, .{}, way(false, 0), 4096);
    try testing.expectEqual(@as(?i32, 9600), m.get(&a, line, .{}, way(false, 1)));
    try testing.expectEqual(@as(?i32, 9601), m.get(&a, &other, .{}, way(false, 1)));
    try testing.expectEqual(@as(?i32, null), m.get(&a, line[0 .. line.len - 3], .{}, way(false, 1)));
    try testing.expectEqual(@as(?i32, null), m.get(&a, line, .{}, way(false, 0)));
    try testing.expectEqual(@as(?i32, 4096), m.get(&a, longest, .{}, way(false, 0)));
}

test "fallback fonts kept (1.57): a text's lines found again by its face and bytes" {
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
    var f = Fallbacks{};
    defer f.deinit(memory);
    var a: u8 = 0;
    var b: u8 = 0;
    var two = Found{ .count = 2 };
    two.lines[0] = .{ .ascent = 1100, .descent = 300 };
    two.lines[1] = .{ .ascent = 900, .descent = 250, .line_gap = 64 };
    f.put(memory, &a, "日本 عربي", .{}, 0, two);
    f.put(memory, &b, "日本 عربي", .{}, 0, .{});
    const got = f.get(&a, "日本 عربي", .{}, 0).?;
    try testing.expectEqual(@as(u8, 2), got.count);
    try testing.expectEqual(two.lines, got.lines);
    try testing.expectEqual(@as(u8, 0), f.get(&b, "日本 عربي", .{}, 0).?.count);
    try testing.expectEqual(@as(?Found, null), f.get(&a, "日本", .{}, 0));
}
