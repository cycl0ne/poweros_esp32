// SPDX-License-Identifier: MPL-2.0
//! The ring's position held against the interrupts counted
//! (`position.zig`): each case on its own, then a controller played
//! through for minutes of sound - one as QEMU's, whose late timer moves a
//! stream on by several buffers with one interrupt, one as a machine's,
//! whose link lags what it fetched by its FIFO - with a task filling every
//! buffer the takes name, in turn, until there is none. Neither may ever
//! have the task fill a buffer while the controller is taking it; QEMU's,
//! counted without the position, does - which is the splice at every
//! buffer's start that was heard.

const std = @import("std");
const testing = std.testing;
const Ring = @import("position.zig").Ring;

const bytes: u32 = 1024;
const four = 4 * bytes;

test "in step: each take the buffer just finished, none missed" {
    var r = Ring.init(4, bytes, 257, .out);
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

test "no interrupt since the last take: nothing; an end the position shows before its interrupt is handed, once" {
    var r = Ring.init(4, bytes, 257, .out);
    _ = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(?Ring.Take, null), r.take(1, bytes + 300));
    // The controller is past the next end, its interrupt on its way.
    const t = r.take(1, 2 * bytes + 10).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(1, 2 * bytes + 20));
    // Counted: nothing more ended, nothing more to hand.
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, 2 * bytes + 40));
    try testing.expectEqual(@as(u32, 2), r.take(3, 3 * bytes + 8).?.which);
}

test "two ends under one interrupt: the count moved on to the position, both handed in turn" {
    var r = Ring.init(4, bytes, 257, .out);
    _ = r.take(1, bytes + 10).?;
    // The controller went on past two ends; one interrupt was raised.
    var t = r.take(2, 3 * bytes + 10).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(2, 3 * bytes + 12).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, 3 * bytes + 14));
    // And it stays in step from then on.
    const u = r.take(3, 10).?;
    try testing.expectEqual(@as(u32, 3), u.which);
    try testing.expectEqual(@as(u32, 0), u.missed);
    try testing.expectEqual(@as(u32, 4), u.finished);
}

test "three ends under one interrupt, as a ring of four can be three short: all three, none being played" {
    var r = Ring.init(4, bytes, 257, .out);
    _ = r.take(1, bytes + 10).?;
    // The ring went round to its first buffer, which is being played: the
    // three before it are handed, the oldest first.
    for ([_]u32{ 1, 2, 3 }) |want| {
        const t = r.take(2, 10).?;
        try testing.expectEqual(want, t.which);
        try testing.expectEqual(@as(u32, 0), t.missed);
    }
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, 12));
}

test "a whole ring under one interrupt: back in step within two takes" {
    // QEMU's timer late by a ring or more moves the stream on by four ends
    // and raises one interrupt: the position is where it was, a ring on,
    // and cannot say so. The take hands nothing, or - where the position
    // is in a buffer's tail - the buffer being played, once; the next
    // ends are in step again.
    var r = Ring.init(4, bytes, 257, .out);
    _ = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, bytes + 300));
    var t = r.take(3, 2 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(4, 3 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
}

test "the link in the tail of the buffer just fetched: the count is right" {
    var r = Ring.init(4, bytes, 192, .out);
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
    var r = Ring.init(4, bytes, 257, .out);
    _ = r.take(1, bytes + 10).?;
    // The next end's interrupt is on its way: the position is past it.
    // Both buffers ended are handed, in turn.
    var t = r.take(2, 3 * bytes + 20).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(2, 3 * bytes + 30).?;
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
    var r = Ring.init(4, bytes, 257, .out);
    var t = r.take(1, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    t = r.take(3, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(3, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(3, 0xFFFF_FFFF));
}

test "a position that does not move: the count alone" {
    var r = Ring.init(4, bytes, 257, .out);
    var t = r.take(1, bytes + 10).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    // A register stuck where it was would say the controller is a buffer
    // behind the count, then two; it is not followed.
    t = r.take(2, bytes + 10).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    t = r.take(3, bytes + 10).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), r.skew);
}

test "a position that does not move and a task three buffers late: the buffer after the count's is left, its end may be on its way" {
    var r = Ring.init(4, bytes, 257, .out);
    try testing.expectEqual(@as(u32, 0), r.take(1, bytes + 10).?.which);
    // Stuck where it was: the count says the first buffer is played again
    // now, and the controller may be in the second already, its end not
    // yet counted - that one is not handed to be filled.
    var t = r.take(4, bytes + 10).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 1), t.missed);
    t = r.take(4, bytes + 10).?;
    try testing.expectEqual(@as(u32, 3), t.which);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(4, bytes + 10));
    // A way in, the same: the buffer the controller may be writing is not
    // handed to be read.
    var in = Ring.init(8, bytes, 257, .in);
    try testing.expectEqual(@as(?Ring.Take, null), in.take(1, 0xFFFF_FFFF));
    t = in.take(8, 0xFFFF_FFFF).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 2), t.missed);
}

test "a way in whose position reads 0 for good: handed by the count alone, a buffer later than it could be, none lost" {
    var r = Ring.init(8, bytes, 257, .in);
    // The first end, the position at the ring's start: taken as nothing
    // finished yet, and the count goes on a buffer behind from there.
    try testing.expectEqual(@as(?Ring.Take, null), r.take(1, 0));
    try testing.expectEqual(@as(?Ring.Take, null), r.take(2, 0));
    var t = r.take(3, 0).?;
    try testing.expectEqual(@as(u32, 0), t.which);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(3, 0));
    // Two more ends while the caller was away: both handed, in turn.
    t = r.take(5, 0).?;
    try testing.expectEqual(@as(u32, 1), t.which);
    t = r.take(5, 0).?;
    try testing.expectEqual(@as(u32, 2), t.which);
    try testing.expectEqual(@as(u32, 0), t.missed);
    try testing.expectEqual(@as(?Ring.Take, null), r.take(5, 0));
}

test "the counts wrap at 2^32" {
    var r = Ring.init(4, bytes, 257, .out);
    r.seen = 0xFFFF_FFFE;
    r.finished = 0xFFFF_FFFE;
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
    try testing.expectEqual(@as(u32, 128), Ring.init(4, bytes, 0, .out).slack);
    try testing.expectEqual(@as(u32, 257), Ring.init(4, bytes, 257, .out).slack);
    try testing.expectEqual(@as(u32, 512), Ring.init(4, bytes, 4096, .out).slack);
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
        while (p.ring.take(p.interrupts, position)) |t| {
            p.missed += t.missed;
            const fetching = (p.fetched / bytes) % 4;
            if (t.which == fetching and p.fetched % bytes != 0) p.written_into = true;
            p.content[t.which] = p.next_block;
            p.next_block += 1;
        }
    }
};

/// QEMU's HDA: its timer moves a stream on by a millisecond's bytes (192
/// at 48 kHz) at a time, and when it comes late by everything it missed at
/// once, raising one interrupt for every end in it. The position is
/// exact, and the task runs as the interrupt is served.
fn playQemu(blind: bool) Played {
    var p: Played = .{ .ring = Ring.init(4, bytes, 257, .out) };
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

test "QEMU's late timer: never a buffer filled while it is played, and every one filled in turn" {
    const p = playQemu(false);
    try testing.expectEqual(@as(u32, 0), p.torn);
    // Each late tick that went past two or three ends: every buffer that
    // ended is filled, the oldest first - none played again, no block out
    // of turn. Only one late past the ring less the buffer in play loses.
    try testing.expect(p.missed * 1000 < p.buffers_played);
    try testing.expect(p.out_of_turn <= p.missed);
}

/// QEMU's HDA as `playQemu`, and a task that takes a while after the
/// interrupt to come - up to `most_ticks` of the timer's ticks, as a
/// loaded host lets it -, the controller going on meanwhile: the position
/// it reads is past what the count says, and the interrupt after it comes
/// counted after the position was followed past it, again and again.
fn playQemuLate(most_ticks: u32, seed: u64) Played {
    var p: Played = .{ .ring = Ring.init(4, bytes, 257, .out) };
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var waiting: u32 = 0;
    var tick: u32 = 0;
    while (tick < 300_000) : (tick += 1) {
        const late: u64 = if (random.uintLessThan(u32, 200) == 0) random.intRangeAtMost(u64, 2, 9) else 0;
        p.move(192 * (1 + late));
        if (p.serve() and waiting == 0) waiting = 1 + random.uintLessThan(u32, most_ticks);
        if (waiting != 0) {
            waiting -= 1;
            if (waiting == 0) p.take(0, false);
        }
    }
    return p;
}

test "QEMU's late timer and a task that comes late: the count stays held to the position, never a buffer filled while it is played" {
    for ([_]u32{ 2, 4, 8 }, 0..) |most, n| {
        const p = playQemuLate(most, 21 + n);
        try testing.expectEqual(@as(u32, 0), p.torn);
        try testing.expect(p.out_of_turn <= p.missed);
    }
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
    var p: Played = .{ .ring = Ring.init(4, bytes, fifo + 1, .out) };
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
    var p: Played = .{ .ring = Ring.init(4, bytes, 193, .out) };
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

/// An input ring of eight written by a controller whose timer comes late
/// by up to `most_late` ticks of 192 bytes now and then, every buffer the
/// takes name checked: whole, not being written again, and the next in
/// turn after the ones lost. The buffers lost.
fn recordQemu(most_late: u64, seed: u64) !u32 {
    var r = Ring.init(8, bytes, 257, .in);
    var written: u64 = 0;
    var interrupts: u32 = 0;
    var raised = false;
    var next: u64 = 0;
    var missed: u32 = 0;
    var prng = std.Random.DefaultPrng.init(seed);
    const random = prng.random();
    var tick: u32 = 0;
    while (tick < 200_000) : (tick += 1) {
        const late: u64 = if (random.uintLessThan(u32, 400) == 0) random.intRangeAtMost(u64, 4, most_late) else 0;
        const before = written / bytes;
        written += 192 * (1 + late);
        if (written / bytes != before) raised = true;
        if (!raised) continue;
        raised = false;
        interrupts +%= 1;
        while (r.take(interrupts, @intCast(written % (8 * bytes)))) |t| {
            missed += t.missed;
            // The buffer handed out, as the number of the buffer it is
            // since the start: the next after the last, past those lost.
            const handed = next + t.missed;
            try testing.expectEqual(@as(u64, t.which), handed % 8);
            // Written whole a buffer before, and not being written again.
            try testing.expect((handed + 2) * bytes <= written);
            try testing.expect(written < (handed + 8) * bytes);
            next = handed + 1;
        }
    }
    return missed;
}

test "an input ring: every buffer whole, in turn, none lost to a task late by up to six of them" {
    // Late by up to 4.7 buffers: nothing lost.
    try testing.expectEqual(@as(u32, 0), try recordQemu(24, 11));
}

test "an input ring nearly a ring late: the buffers being written over are lost and counted, the rest whole and in turn" {
    // Late by up to 6.9 buffers, short of the ring the position can see.
    try testing.expect(try recordQemu(36, 12) > 0);
}
