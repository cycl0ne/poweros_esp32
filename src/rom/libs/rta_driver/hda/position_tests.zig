// SPDX-License-Identifier: MPL-2.0
//! The ring's position held against the interrupts counted
//! (`position.zig`): each case on its own, then a controller played
//! through for minutes of sound - one as QEMU's, whose late timer moves a
//! stream on by several buffers with one interrupt, one as a machine's,
//! whose link lags what it fetched by its FIFO - with a task filling the
//! buffer each take names. Neither may ever have the task fill a buffer
//! while the controller is taking it; QEMU's, counted without the
//! position, does - which is the splice at every buffer's start that was
//! heard.

const std = @import("std");
const testing = std.testing;
const Ring = @import("position.zig").Ring;

const bytes: u32 = 1024;
const four = 4 * bytes;

test "in step: each take the buffer just finished, none missed" {
    var r = Ring.init(4, bytes, 257);
    // The first end: the controller is a few bytes into the second buffer.
    var t = r.take(1, bytes + 40).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(2, 2 * bytes + 300).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(3, 3 * bytes).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    // Round the ring: the position starts again at 0.
    t = r.take(4, 12).?;
    try testing.expectEqual(@as(u32, 3), t.which);
    t = r.take(5, bytes + 12).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    try testing.expectEqual(@as(u32, 5), t.finished);
}

test "no interrupt since the last take: nothing" {
    var r = Ring.init(4, bytes, 257);
    _ = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(?Ring.Take, null), r.take(1, 2 * bytes + 10));
}

test "two ends under one interrupt: the count moved on to the position, one missed" {
    var r = Ring.init(4, bytes, 257);
    _ = r.take(1, bytes + 10).?;
    // The controller went on past two ends; one interrupt was raised.
    const t = r.take(2, 3 * bytes + 10).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 1), t.missed);
    // And it stays in step from then on.
    const u = r.take(3, 10).?;
    try testing.expectEqual(@as(u32, 3), u.which);
    try testing.expectEqual(@as(u32, 0), u.missed);
    try testing.expectEqual(@as(u32, 4), u.finished);
}

test "three ends under one interrupt, as a ring of four can be three short" {
    var r = Ring.init(4, bytes, 257);
    _ = r.take(1, bytes + 10).?;
    const t = r.take(2, 10).?;
    // The ring went round to its first buffer: the last finished is the
    // fourth, not the one being played.
    try testing.expectEqual(@as(u32, 3), t.which);
    try testing.expectEqual(@as(u32, 2), t.missed);
}

test "a whole ring under one interrupt: back in step within two takes" {
    // QEMU's timer late by a ring or more moves the stream on by four ends
    // and raises one interrupt: the position is where it was, a ring on,
    // and cannot say so. The take hands nothing, or - where the position
    // is in a buffer's tail - the buffer being played, once; the next
    // ends are in step again.
    var r = Ring.init(4, bytes, 257);
    _ = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, bytes + 300));
    var t = r.take(3, 2 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(4, 3 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
}

test "the link in the tail of the buffer just fetched: the count is right" {
    var r = Ring.init(4, bytes, 192);
    // A machine raises the end as the last of the buffer is fetched; its
    // link is still in it, in the last of the FIFO's bytes.
    var t = r.take(1, bytes - 100).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(2, 2 * bytes - 30).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    // Woken later, past the end: the same count.
    t = r.take(3, 3 * bytes + 500).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
}

test "a buffer behind the count, not in its tail: the count moved back" {
    var r = Ring.init(4, bytes, 257);
    _ = r.take(1, bytes + 10).?;
    // The next end's interrupt is on its way: the position is past it.
    var t = r.take(2, 3 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    // Then it is counted, with the controller still where it was: nothing
    // ended since, and nothing is handed out.
    try testing.expectEqual(@as(?Ring.Take, null), r.take(3, 3 * bytes + 60));
    // The next end goes on from there.
    t = r.take(4, 30).?;
    try testing.expectEqual(@as(u32, 3), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    try testing.expectEqual(@as(u32, 4), t.finished);
}

test "a position past the ring: the count alone" {
    var r = Ring.init(4, bytes, 257);
    var t = r.take(1, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    t = r.take(3, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 1), t.missed);
}

test "a position that does not move: the count alone" {
    var r = Ring.init(4, bytes, 257);
    var t = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    // A register stuck where it was would say the controller is a buffer
    // behind the count, then two; it is not believed.
    t = r.take(2, bytes + 10).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(3, bytes + 10).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), r.skew);
}

test "the counts wrap at 2^32" {
    var r = Ring.init(4, bytes, 257);
    r.seen = 0xFFFF_FFFE;
    r.done = 0xFFFF_FFFE;
    var t = r.take(0xFFFF_FFFF, 3 * bytes + 8).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    t = r.take(0, 8).?;
    try testing.expectEqual(@as(u32, 3), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(1, bytes + 8).?;
    try testing.expectEqual(@as(u32, 0), t.which);
}

test "the slack: at least 128 bytes, at most half a buffer" {
    try testing.expectEqual(@as(u32, 128), Ring.init(4, bytes, 0).slack);
    try testing.expectEqual(@as(u32, 257), Ring.init(4, bytes, 257).slack);
    try testing.expectEqual(@as(u32, 512), Ring.init(4, bytes, 4096).slack);
}

/// A controller playing a ring of four, and a task filling the buffer each
/// take names with the next block of sound. What the controller plays is
/// written down a buffer at a time: the block it took, and whether the
/// task wrote into the buffer while it was taking it.
const Played = struct {
    ring: Ring,
    /// The block in each buffer; none yet at the start, which is silence.
    content: [4]u32 = @splat(none),
    /// The bytes the controller has fetched since the start.
    fetched: u64 = 0,
    /// The block the buffer being fetched held as it began, and whether it
    /// was written since.
    began_with: u32 = none,
    written_into: bool = false,
    /// A buffer's end raised and not yet served, and the interrupts the
    /// server counted.
    raised: bool = false,
    interrupts: u32 = 0,
    next_block: u32 = 0,
    /// Buffers played: torn by a write as they were taken, a block played
    /// out of turn (an old one again), and buffers a take said it missed.
    buffers_played: u32 = 0,
    torn: u32 = 0,
    out_of_turn: u32 = 0,
    missed: u32 = 0,
    last_block: u32 = none,

    const none = std.math.maxInt(u32);

    /// The controller moves on by `n` bytes; every end it passes raises
    /// the same bit, so ends passed before the server comes are one
    /// interrupt.
    fn move(p: *Played, n: u64) void {
        var left = n;
        while (left > 0) {
            const into = p.fetched % bytes;
            if (into == 0) {
                p.began_with = p.content[@intCast((p.fetched / bytes) % 4)];
                p.written_into = false;
            }
            const step = @min(left, bytes - into);
            p.fetched += step;
            left -= step;
            if (p.fetched % bytes == 0) p.ended();
        }
    }

    fn ended(p: *Played) void {
        p.buffers_played += 1;
        if (p.written_into) p.torn += 1;
        if (p.began_with != none) {
            if (p.last_block != none and p.began_with != p.last_block + 1) p.out_of_turn += 1;
            if (p.last_block == none or p.began_with > p.last_block) p.last_block = p.began_with;
        }
        p.raised = true;
    }

    /// The server: the bit cleared and counted once, however many ends
    /// raised it.
    fn serve(p: *Played) bool {
        if (!p.raised) return false;
        p.raised = false;
        p.interrupts +%= 1;
        return true;
    }

    /// The task's take, the link `lag` bytes behind what was fetched, and
    /// the block written into the buffer named. `blind` takes the count
    /// alone, as a position that cannot be read does - as the driver did.
    fn take(p: *Played, lag: u64, blind: bool) void {
        const link = (p.fetched - @min(lag, p.fetched)) % four;
        const position: u32 = if (blind) 0xFFFF_FFFF else @intCast(link);
        const t = p.ring.take(p.interrupts, position) orelse return;
        p.missed += t.missed;
        const fetching = (p.fetched / bytes) % 4;
        if (t.which == fetching and p.fetched % bytes != 0) p.written_into = true;
        p.content[t.which] = p.next_block;
        p.next_block += 1;
    }
};

/// QEMU's HDA: its timer moves a stream on by a millisecond's bytes (192
/// at 48 kHz) at a time, and when it comes late by everything it missed at
/// once, raising one interrupt for every end in it. The position is
/// exact, and the task runs as the interrupt is served.
fn playQemu(blind: bool) Played {
    var p: Played = .{ .ring = Ring.init(4, bytes, 257) };
    var prng = std.Random.DefaultPrng.init(0x5eed);
    const random = prng.random();
    var tick: u32 = 0;
    // Five minutes of sound.
    while (tick < 300_000) : (tick += 1) {
        // One tick in 500 comes late by 4 to 14 milliseconds: up to three
        // ends under one interrupt. A whole ring under one is its own case.
        const late: u64 = if (random.uintLessThan(u32, 500) == 0) random.intRangeAtMost(u64, 4, 14) else 0;
        p.move(192 * (1 + late));
        if (p.serve()) p.take(0, blind);
    }
    return p;
}

test "QEMU's late timer: never a buffer filled while it is played, and what is missed is counted" {
    const p = playQemu(false);
    try testing.expectEqual(@as(u32, 0), p.torn);
    // Each late tick that went past two ends misses a buffer, which is
    // played again out of turn - and nothing else is.
    try testing.expect(p.missed > 100);
    try testing.expect(p.out_of_turn <= p.missed);
}

test "QEMU's late timer counted without the position: buffers filled as they are played" {
    // What the driver did: the count falls behind a buffer with each late
    // tick past two ends, and three behind the task fills the buffer the
    // controller is taking - a sliver of the old sound at its start, at
    // every buffer, until the stream starts again.
    const p = playQemu(true);
    try testing.expect(p.torn > p.buffers_played / 10);
}

/// A machine's controller: it fetches ahead of the link by what its FIFO
/// holds - up to `fifo` bytes - and raises a buffer's end as it fetches
/// the last of it; the task takes after a latency of its own, during
/// which the controller goes on. Now and then the server is held off past
/// the next end, which is then under the same interrupt.
fn playMachine(fifo: u32, seed: u64) Played {
    var p: Played = .{ .ring = Ring.init(4, bytes, fifo + 1) };
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var ends: u32 = 0;
    while (ends < 50_000) : (ends += 1) {
        // To the next end, and on through the interrupt's latency - now
        // and then past the end after it.
        p.move(bytes - p.fetched % bytes);
        const held: u64 = if (random.uintLessThan(u32, 200) == 0) bytes + random.uintLessThan(u64, bytes / 2) else random.uintLessThan(u64, bytes / 2);
        p.move(held);
        if (p.serve()) p.take(random.uintLessThan(u64, fifo + 1), false);
    }
    return p;
}

test "a machine's FIFO: the link in the tail of a buffer the controller is done with never makes a take fill one being fetched" {
    for ([_]u32{ 64, 192, 256, 511 }, 0..) |fifo, n| {
        const p = playMachine(fifo, 7 + n);
        try testing.expectEqual(@as(u32, 0), p.torn);
        try testing.expect(p.out_of_turn <= p.missed);
    }
}

test "a machine's server never held off: nothing missed, every block in turn" {
    var p: Played = .{ .ring = Ring.init(4, bytes, 193) };
    var prng = std.Random.DefaultPrng.init(3);
    const random = prng.random();
    var ends: u32 = 0;
    while (ends < 20_000) : (ends += 1) {
        p.move(bytes - p.fetched % bytes);
        p.move(random.uintLessThan(u64, bytes / 2));
        if (p.serve()) p.take(random.uintLessThan(u64, 193), false);
    }
    try testing.expectEqual(@as(u32, 0), p.torn);
    try testing.expectEqual(@as(u32, 0), p.missed);
    try testing.expectEqual(@as(u32, 0), p.out_of_turn);
}

test "an input ring: the buffer before the one filled last is whole, and in turn" {
    // A source hands out the buffer before the last finished; with ends
    // lost under one interrupt it must still be one the controller wrote
    // whole and is not writing now.
    var r = Ring.init(8, bytes, 257);
    var written: u64 = 0;
    var interrupts: u32 = 0;
    var raised = false;
    var handed_last: ?u64 = null;
    var missed: u32 = 0;
    var prng = std.Random.DefaultPrng.init(11);
    const random = prng.random();
    var tick: u32 = 0;
    while (tick < 200_000) : (tick += 1) {
        const late: u64 = if (random.uintLessThan(u32, 400) == 0) random.intRangeAtMost(u64, 4, 30) else 0;
        const before = written / bytes;
        written += 192 * (1 + late);
        if (written / bytes != before) raised = true;
        if (!raised) continue;
        raised = false;
        interrupts +%= 1;
        const t = r.take(interrupts, @intCast(written % (8 * bytes))) orelse continue;
        missed += t.missed;
        if (t.finished < 2) continue;
        // The buffer handed out, as the number of the lap's buffer it is.
        const lap_buffer: u64 = t.finished - 2;
        try testing.expectEqual(@as(u64, (t.which + 7) % 8), lap_buffer % 8);
        // Written whole, and not being written again.
        try testing.expect((lap_buffer + 1) * bytes <= written);
        try testing.expect(written < (lap_buffer + 8) * bytes);
        if (handed_last) |last| try testing.expectEqual(last + 1 + t.missed, lap_buffer);
        handed_last = lap_buffer;
    }
    try testing.expect(missed > 0);
}
