// SPDX-License-Identifier: MPL-2.0
//! Which buffer of a stream's ring the controller finished last: what
//! the interrupts counted say, held to where the controller's own
//! position says it is.
//!
//! **The interrupts are a count that can fall behind.** A stream raises
//! its interrupt at the end of every buffer, and the end is one bit of the
//! stream's status: two ends that come before the server has cleared the
//! first are one interrupt, and the count is a buffer short from then on.
//! On a machine that is a server held off for a buffer's time; in QEMU it
//! happens whenever its audio timer comes late, as it does on a loaded
//! host - the timer then moves the stream on by everything it missed in
//! one transfer, across two ends or more, and raises one interrupt for
//! them. A count a buffer or two short still names a buffer
//! the controller is done with, nearer to it; three short of a ring of
//! four it names the buffer being played, which the task then fills while
//! the controller reads it - every buffer begins with a sliver of what it
//! held a ring ago, until the stream is started again.
//!
//! **So the position has the last word.** The controller counts the bytes
//! it has moved over the link since the start of the ring (the link
//! position in buffer), and the buffer that is in is the one being played.
//! At each take the count is checked against it, and where the controller
//! is past what the count says the count is moved on to it - the buffers
//! that ended unseen are the ones a caller woken late missed, and counted
//! as such. A count a buffer ahead is moved back: an interrupt the
//! position had already been followed past, counted after it.
//!
//! **The link lags the fetch.** A controller raises a buffer's end when it
//! has fetched the last of it, while some of that is still in its FIFO on
//! the way out; so at the interrupt the link may still be in the tail of
//! the buffer just finished - a buffer behind the count. Within `slack`
//! bytes of a buffer's end that is taken as the count being right - as
//! Linux's snd-hda-intel takes an interrupt whose position is still short
//! of the period's end as early (azx_position_ok, bdl_pos_adj). QEMU's
//! position is exact and moves past the end before the interrupt, so
//! there it is never early.
//!
//! A whole ring under one interrupt - QEMU's timer late by four buffers -
//! leaves the position where it was and cannot be seen; the take after it
//! hands nothing or, once, the buffer in play, and the next ones are in
//! step again. The ring's length is a power of two: the counts wrap at
//! 2^32 and stay in step with the ring.

const std = @import("std");

pub const Ring = struct {
    /// How many buffers the ring has, and the bytes of each.
    buffers: u32,
    bytes: u32,
    /// The bytes before a buffer's end within which a position that is a
    /// buffer behind the count is the link lagging the fetch.
    slack: u32,
    /// The interrupts counted at the last take.
    seen: u32 = 0,
    /// What the position has moved the count by, wrapping: buffers that
    /// ended without an interrupt of their own, less interrupts counted
    /// after the position was followed past them.
    skew: u32 = 0,
    /// The buffers finished at the last take.
    done: u32 = 0,
    /// The position read at the last take.
    last_position: u32 = std.math.maxInt(u32),

    pub const Take = struct {
        /// The buffer finished last, counted from the ring's first.
        which: u32,
        /// How many finished as well since the last take, before it -
        /// buffers the caller did not get.
        missed: u32,
        /// The buffers finished since the stream started.
        finished: u32,
    };

    /// A ring of `buffers` buffers of `bytes` bytes, the controller's FIFO
    /// `fifo` bytes (its FIFOS register and one): the slack is that, at
    /// least 128 bytes - Linux's 32 frames - and at most half a buffer.
    pub fn init(buffers: u32, bytes: u32, fifo: u32) Ring {
        std.debug.assert(std.math.isPowerOfTwo(buffers));
        return .{ .buffers = buffers, .bytes = bytes, .slack = @min(@max(fifo, 128), bytes / 2) };
    }

    /// The take after an interrupt: `interrupts` is every buffer end the
    /// server has counted since the start, `position` the link position
    /// read now. Null where nothing has ended since the last take: no
    /// interrupt since, or only one the position had already been
    /// followed past. A position past the ring - a controller that is not
    /// there to read - leaves the count alone, and so does one that has
    /// not moved since the last take though a buffer ended: a register
    /// that does not count, which some controllers have (Linux checks its
    /// position source the same way before it trusts it).
    pub fn take(r: *Ring, interrupts: u32, position: u32) ?Take {
        if (interrupts == r.seen) return null;
        r.seen = interrupts;
        var finished = interrupts +% r.skew;
        const moved = position != r.last_position;
        r.last_position = position;
        if (moved and position < r.buffers * r.bytes) {
            const at = position / r.bytes;
            const into = position % r.bytes;
            const off = (at + r.buffers - finished % r.buffers) % r.buffers;
            const behind_one = off == r.buffers - 1;
            const early = behind_one and into + r.slack >= r.bytes;
            if (off != 0 and !early) {
                const step: u32 = if (behind_one) std.math.maxInt(u32) else off;
                r.skew +%= step;
                finished +%= step;
            }
        }
        const since = finished -% r.done;
        if (since == 0) return null;
        // Behind the last take: only where the count was moved back past
        // it. Taken as the place to go on from, with nothing to hand out.
        if (since > std.math.maxInt(u32) / 2) {
            r.done = finished;
            return null;
        }
        r.done = finished;
        return .{ .which = (finished -% 1) % r.buffers, .missed = since - 1, .finished = finished };
    }
};
