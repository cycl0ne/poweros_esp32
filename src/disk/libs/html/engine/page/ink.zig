// SPDX-License-Identifier: MIT
//! Where texts' glyphs cross the bands of the lines that skip their ink
//! (`text-decoration-skip-ink`, `paint.zig`'s `Painter.inkCuts`), kept
//! by the fonts (since 1.73): html.library's (`page/_page.zig`'s
//! `interceptsIn`, `Held.crossed`) in the faces the page keeps till it
//! is disposed of, htmlcompare's alike. A piece of text in a face, its
//! spacing and direction, against a band, from a point that fraction
//! of a pixel along, crosses it in the same places each time the page
//! is painted, so its glyphs are laid out once, not again for each
//! paint - a page painted again as a link is hovered, its styles made
//! again, or laid out again at another width keeps most of its lines'
//! texts. Blink keeps no such list, but finds the crossings in the
//! glyphs its layout shaped; html.library lays them out again for it.
//!
//! Four slots a text may be kept in, the one the text names given up
//! where all four hold others; all forgotten where they hold too many
//! places.

const std = @import("std");
const memory_mod = @import("../memory.zig");
const seam = @import("seam.zig");

const Memory = memory_mod.Memory;
const List = memory_mod.List;

/// How many texts are kept: one in each slot; the slots a text may be
/// kept in.
const slot_count = 8192;
const ways = 4;

/// How many places are kept at most before all are forgotten: 2 MiB.
const most_places = 1 << 18;

/// What names a text's cuts (`keyOf`), and where they are kept.
const Slot = struct {
    key: u64 = 0,
    length: u32 = 0,
    start: u32 = 0,
    count: u32 = 0,
    used: bool = false,
};

pub const Cuts = struct {
    slots: ?[]Slot = null,
    places: List([2]i32) = .{},

    /// The cuts kept for `key`, of a text `length` bytes long; null
    /// where none are.
    pub fn find(c: *const Cuts, key: u64, length: usize) ?[]const [2]i32 {
        const all = c.slots orelse return null;
        const first: usize = @intCast(key % slot_count);
        for (0..ways) |k| {
            const s = all[(first + k) % slot_count];
            if (!s.used) return null;
            if (s.key == key and s.length == length) return c.places.items()[s.start..][0..s.count];
        }
        return null;
    }

    /// `cuts` kept for `key`, in place of what its slot held; nothing
    /// where there is not the memory.
    pub fn keep(c: *Cuts, memory: Memory, key: u64, length: usize, cuts: []const [2]i32) void {
        if (length > std.math.maxInt(u32)) return;
        const all = c.slots orelse made: {
            const made = memory.alloc(Slot, slot_count) orelse return;
            @memset(made, .{});
            c.slots = made;
            break :made made;
        };
        if (c.places.len + cuts.len > most_places) {
            @memset(all, .{});
            c.places.clear();
        }
        const start: u32 = @intCast(c.places.len);
        c.places.appendSlice(memory, cuts) catch return;
        const first: usize = @intCast(key % slot_count);
        var at = first;
        for (0..ways) |k| {
            const s = all[(first + k) % slot_count];
            if (!s.used or s.key == key) {
                at = (first + k) % slot_count;
                break;
            }
        }
        all[at] = .{ .key = key, .length = @intCast(length), .start = start, .count = @intCast(cuts.len), .used = true };
    }

    pub fn deinit(c: *Cuts, memory: Memory) void {
        if (c.slots) |all| memory.free(Slot, all);
        c.slots = null;
        c.places.deinit(memory);
    }
};

/// What names a text's cuts: its bytes, its face, its spacing and
/// direction, the band below its baseline, the line's thickness, the
/// value of `text-decoration-skip-ink`, the fraction of a pixel it
/// starts at, and the length of a column it is read up.
pub fn keyOf(face: *const anyopaque, auto: bool, text: []const u8, spacing: seam.Spacing, rtl: bool, high: i32, low: i32, thickness: i32, fraction: i32, up: ?i32) u64 {
    var h = std.hash.Wyhash.init(0x1e8c_0f3a_5d27_b469);
    h.update(text);
    const numbers = [_]i64{
        @intCast(@intFromPtr(face)),    spacing.letter,                                                  spacing.word, high, low, thickness, fraction,
        up orelse std.math.minInt(i64), @as(i64, @intFromBool(auto)) | @as(i64, @intFromBool(rtl)) << 1,
    };
    h.update(std.mem.asBytes(&numbers));
    return h.final();
}
