// SPDX-License-Identifier: MIT
//! `text-wrap-style: balance` and `pretty` (CSS Text 4's 6.2.3): where a
//! paragraph's lines break when they are to come out even, or to end
//! with more than one short word - chosen as Blink chooses them, by
//! scores, Knuth and Plass's way, as Android's Minikin scores them.
//!
//! **The candidates** are the places the greedy lines could break at,
//! along the paragraph as if it were one line: where a line would end
//! there - its spaces off, a hyphen on - and where the next would
//! begin, each with a penalty: a soft hyphen's, and a large one at the
//! last place, so that a word is not left alone on the last line.
//!
//! **A line's score** is the room it leaves squared - none for the last
//! line of `pretty`, where the penalty it starts at counts four times
//! instead -, and one that overflows is all but endless; each line
//! costs as much again, so fewer lines win. The best breaks are
//! followed back from the end. They are taken only where they make as
//! many lines as the greedy ones did, which Blink holds to as well.
//!
//! Which lines are scored is `line.zig`'s: for `pretty` a paragraph's
//! last four, where the last is a single short word, or the two before
//! it end with hyphens; for `balance` all of a block's first paragraph,
//! where it has six lines at most.

const std = @import("std");
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const Error = memory_mod.Error;

/// A place a line may break at, in pixels from the start of the first
/// line scored.
pub const Candidate = struct {
    /// Where the next line would begin.
    no_break: f32,
    /// Where the line would end if it broke here.
    if_break: f32,
    penalty: f32 = 0,
    /// It breaks at a soft hyphen.
    hyphenated: bool = false,
};

pub const Mode = enum { pretty, balance };

pub const Options = struct {
    mode: Mode,
    /// `text-align: justify`: a line may come out short or long by its
    /// spaces, and lines cost nothing of themselves.
    justified: bool = false,
    /// The block's font size, in pixels.
    font_size: f32,
    /// The room of a line, in pixels, before its `text-indent`.
    width: f32,
    /// The room of each line scored, its `text-indent` off; the last
    /// for any after it.
    rooms: []const f32,
};

/// The most lines `balance` scores, and `pretty` at a paragraph's end.
pub const most_balanced = 6;
pub const most_optimal = 4;

const Score = struct { score: f32, prev: u32, line: u32 };

const infinity = std.math.floatMax(f32);
const overfull: f32 = 1e12;
const last_line_multiplier: f32 = 4;
const orphans_penalty: f32 = 10000;
/// What a line may hold past its room and still fit: Blink's one 64th.
const epsilon: f32 = 1.0 / 64.0;

/// The penalty of a break at a soft hyphen, for `options`.
pub fn hyphenPenalty(options: Options) f32 {
    const width_times_size = @max(options.width, 0) * options.font_size;
    return if (options.justified) width_times_size / 2 else width_times_size * 2;
}

/// The best places to break at: `candidates` from the paragraph's start
/// (the first) to its end (the last), into `lines` lines - written into
/// `out`, `lines` long, as the indices of the places each line ends at,
/// the end's last. False where there are fewer than three places to
/// break at, or the best breaks make another number of lines: the
/// greedy ones stand. The penalties of `candidates` are changed.
pub fn optimize(memory: Memory, candidates: []Candidate, options: Options, lines: usize, out: []u32) Error!bool {
    const n = candidates.len;
    // The two ends and three places between them at least.
    if (n < 5) return false;
    // A word left alone on the last line costs much; and so does each
    // hyphen just before it.
    var at = n - 1;
    while (at > 0) {
        at -= 1;
        candidates[at].penalty += orphans_penalty;
        if (!candidates[at].hyphenated) break;
    }

    const scores = memory.alloc(Score, n) orelse return error.OutOfMemory;
    defer memory.free(Score, scores);
    const line_penalty: f32 = if (options.justified) 0 else hyphenPenalty(options) * 2;
    scoreAll(candidates, scores, options, line_penalty);

    // Followed back from the end.
    var count: usize = 0;
    var i: usize = n - 1;
    while (i > 0) : (i = scores[i].prev) count += 1;
    if (count != lines or out.len < lines) return false;
    i = n - 1;
    var k = count;
    while (i > 0) : (i = scores[i].prev) {
        k -= 1;
        out[k] = @intCast(i);
    }
    return true;
}

/// The room of line `line`, and what it may hold past it.
fn fitOf(options: Options, line: u32) f32 {
    const rooms = options.rooms;
    const room = if (rooms.len == 0) options.width else rooms[@min(line, rooms.len - 1)];
    return @max(room, 0) + epsilon;
}

/// Each candidate's best score as the end of a line, and the place its
/// line begins at: Blink's `ComputeScores`, its shortcuts with it - a
/// start a line overflows from is left for the later ends too, and one
/// that cannot beat the best found is not tried.
fn scoreAll(candidates: []const Candidate, scores: []Score, options: Options, line_penalty: f32) void {
    const n = candidates.len;
    scores[0] = .{ .score = 0, .prev = 0, .line = 0 };
    var active: usize = 0;
    var end: usize = 1;
    while (end < n) : (end += 1) {
        const e = candidates[end];
        const last = end == n - 1;
        var best = infinity;
        var best_prev: usize = 0;
        var last_line = scores[active].line;
        var available = fitOf(options, last_line);
        var start_edge = e.if_break - available;
        var best_hope: f32 = 0;
        var start = active;
        while (start < end) : (start += 1) {
            const s = scores[start];
            if (s.line != last_line) {
                last_line = s.line;
                const room = fitOf(options, last_line);
                if (room != available) {
                    available = room;
                    start_edge = e.if_break - available;
                    best_hope = 0;
                }
            }
            if (s.score + best_hope >= best) continue;
            const from = candidates[start];
            const delta = from.no_break - start_edge;
            var width_score: f32 = 0;
            var additional: f32 = 0;
            if ((last or !options.justified) and delta < 0) {
                width_score = overfull;
            } else if (last and options.mode != .balance) {
                additional = last_line_multiplier * from.penalty;
            } else if (delta < 0) {
                width_score = overfull;
            } else {
                width_score = delta * delta;
            }
            if (delta < 0) active = start + 1 else best_hope = width_score;
            const score = s.score + width_score + additional;
            if (score <= best) {
                best = score;
                best_prev = start;
            }
        }
        scores[end] = .{ .score = best + e.penalty + line_penalty, .prev = @intCast(best_prev), .line = scores[best_prev].line + 1 };
    }
}

/// Candidates for words of `lengths` characters `advance` pixels apart,
/// a space after each but the last.
fn wordsOf(lengths: []const u32, advance: f32, into: []Candidate) []Candidate {
    into[0] = .{ .no_break = 0, .if_break = 0 };
    var x: f32 = 0;
    for (lengths, 1..) |length, i| {
        x += @as(f32, @floatFromInt(length)) * advance;
        const last = i == lengths.len;
        into[i] = .{ .if_break = x, .no_break = if (last) x else x + advance };
        if (!last) x += advance;
    }
    return into[0 .. lengths.len + 1];
}

test "pretty moves a word down to the last one, balance evens the lines" {
    const memory = memory_mod.test_memory;
    var buf: [16]Candidate = undefined;
    var out: [4]u32 = undefined;
    // "aaa bbb ccc ddd e", 15 characters to a line of 6 pixels: greedy
    // ends with "e" alone; pretty takes "ddd" down to it.
    var words = wordsOf(&.{ 3, 3, 3, 3, 1 }, 6, &buf);
    try std.testing.expect(try optimize(memory, words, .{ .mode = .pretty, .font_size = 10, .width = 90.5, .rooms = &.{90.5} }, 2, &out));
    try std.testing.expectEqualSlices(u32, &.{ 3, 5 }, out[0..2]);
    // "The quick brown fox jumps" in 20 characters: balanced as "The quick
    // brown / fox jumps", the later of two as good.
    words = wordsOf(&.{ 3, 5, 5, 3, 5 }, 6, &buf);
    try std.testing.expect(try optimize(memory, words, .{ .mode = .balance, .font_size = 10, .width = 120.5, .rooms = &.{120.5} }, 2, &out));
    try std.testing.expectEqualSlices(u32, &.{ 3, 5 }, out[0..2]);
    // Two places to break at are too few.
    words = wordsOf(&.{ 4, 4, 4 }, 6, &buf);
    try std.testing.expect(!try optimize(memory, words, .{ .mode = .balance, .font_size = 10, .width = 60.5, .rooms = &.{60.5} }, 2, &out));
}
