// SPDX-License-Identifier: MPL-2.0
//! Which buffers of a stream's ring the controller has finished: what
//! the interrupts counted say, held to where the controller's own
//! position says it is - and which of them a caller may still have, one
//! at a time, oldest first.
//!
//! **The interrupts are a count that can fall behind.** A stream raises
//! its interrupt at the end of every buffer, and the end is one bit of the
//! stream's status: two ends that come before the server has cleared the
//! first are one interrupt, and the count is a buffer short from then on.
//! On a machine that is a server held off for a buffer's time; in QEMU it
//! happens whenever its audio timer comes late, as it does on a loaded
//! host - the timer then moves the stream on by everything it missed in
//! one transfer, across two ends or more, and raises one interrupt for
//! them. Three short of a ring of four, the count names the buffer being
//! played, which the task then fills while the controller reads it -
//! every buffer begins with a sliver of what it held a ring ago, until
//! the stream is started again.
//!
//! **So the position has the last word.** The controller counts the bytes
//! it has moved over the link since the start of the ring (the link
//! position in buffer), and the buffer that is in is the one being played.
//! At each interrupt the count is checked against it, and where the
//! controller is past what the count says the count is moved on to it. A
//! count a buffer ahead is moved back: an interrupt the position had
//! already been followed past, counted after it.
//!
//! **The link lags the fetch.** A controller raises a buffer's end when it
//! has fetched the last of it, while some of that is still in its FIFO on
//! the way out; so at the interrupt the link may still be in the tail of
//! the buffer just finished - a buffer behind the count. Within `slack`
//! bytes of a buffer's end that is taken as the count being right - as
//! Linux's snd-hda-intel takes an interrupt whose position is still short
//! of the period's end as early (azx_position_ok, bdl_pos_adj). QEMU's
//! position is exact and moves past the end before the interrupt, so
//! there it is never early. The same FIFO fetches the start of the next
//! buffer while the link is in the last `slack` bytes of the one being
//! played: that one is being played too.
//!
//! **A position that does not count is not followed.** One that has not
//! moved since the last interrupt though a buffer ended leaves the count
//! alone, and so does one past the ring - a controller that is not there
//! to read: the interrupts are counted alone. The count is held back now
//! and then - an interrupt counted after the position was followed past
//! it, which in QEMU comes several times in a row while its timer is
//! late - and that is not a position to stop following: a count left to
//! the interrupts alone falls behind, and hands out the buffer being
//! played.
//!
//! **Every buffer a caller can still have, it gets, in turn.** A caller
//! woken late - more than one buffer finished since it was last here -
//! takes the oldest it has not had, then the next, until there is none:
//! a sink's (`out`) as long as the controller is not playing it again,
//! nor fetching it, a source's (`in`) once it is whole - a buffer after
//! it finished, for the bytes that are still on their way to memory - and
//! as long as the controller is not writing it again. Only the buffers a
//! ring behind are lost, and counted: the controller has come round to
//! them. So a caller late by up to a ring less two buffers - ten
//! milliseconds on a ring of four buffers of 256 frames at 48 kHz, 32 on
//! one of eight - loses nothing. A ring whose position is not followed
//! keeps one more back: the count alone does not see an end whose
//! interrupt is still on its way, and the buffer after the one it says is
//! played may be being played - or written - already.
//!
//! A whole ring under one interrupt - QEMU's timer late by four buffers -
//! leaves the position where it was and cannot be seen; the take after it
//! hands what it can, and the next ones are in step again. The ring's
//! length is a power of two: the counts wrap at 2^32 and stay in step
//! with the ring.

const std = @import("std");

pub const Ring = struct {
    /// How many buffers the ring has, and the bytes of each.
    buffers: u32,
    bytes: u32,
    /// The bytes before a buffer's end within which a position that is a
    /// buffer behind the count is the link lagging the fetch, and a
    /// position in the buffer being played has the next one fetched.
    slack: u32,
    /// Which way the stream goes, which says which buffers are safe.
    way: Way,
    /// The interrupts counted at the last one followed.
    seen: u32 = 0,
    /// What the position has moved the count by, wrapping: buffers that
    /// ended without an interrupt of their own, less interrupts counted
    /// after the position was followed past them.
    skew: u32 = 0,
    /// The buffers finished, as the count held to the position had them
    /// at the last interrupt.
    finished: u32 = 0,
    /// The buffers handed out or lost: the next one to hand out is the
    /// one of this count.
    done: u32 = 0,
    /// The position read at the last interrupt followed.
    last_position: u32 = std.math.maxInt(u32),
    /// Whether the last interrupt was held to the position: one that has
    /// not moved, or is past the ring, is not read between interrupts
    /// either.
    followed: bool = false,

    pub const Way = enum {
        /// A sink's ring, which the controller plays.
        out,
        /// A source's ring, which the controller writes.
        in,
    };

    pub const Take = struct {
        /// The buffer to fill or to read, counted from the ring's first.
        which: u32,
        /// How many the ring came round to before the caller had them,
        /// since the last take - buffers lost.
        missed: u32,
        /// The buffers finished since the stream started.
        finished: u32,
    };

    /// A ring of `buffers` buffers of `bytes` bytes going `way`, the
    /// controller's FIFO `fifo` bytes (its FIFOS register and one): the
    /// slack is that, at least 128 bytes - Linux's 32 frames - and at most
    /// half a buffer.
    pub fn init(buffers: u32, bytes: u32, fifo: u32, way: Way) Ring {
        std.debug.assert(std.math.isPowerOfTwo(buffers) and buffers >= 4);
        return .{ .buffers = buffers, .bytes = bytes, .slack = @min(@max(fifo, 128), bytes / 2), .way = way };
    }

    /// The next buffer a caller may have: the oldest of those finished it
    /// has not had that is still safe. `interrupts` is every buffer end
    /// the server has counted since the start, `position` the link
    /// position read now. Null where there is none - nothing finished
    /// since the last take, or nothing more: call again until null.
    pub fn take(r: *Ring, interrupts: u32, position: u32) ?Take {
        if (interrupts != r.seen) r.follow(interrupts, position);
        // Which count the controller is in: by the position where the
        // last interrupt followed it - as far as a ring less one past the
        // count, or in the tail of the buffer just finished, which is the
        // count's - else the count's next. Where the position is not
        // followed the count alone cannot see an end whose interrupt is
        // still on its way: the controller may be in the buffer after the
        // count's already, so that one is left alone too.
        var in_play = r.finished;
        var fetching_next = true;
        if (r.followed and position < r.buffers * r.bytes) {
            const lead = (position / r.bytes + r.buffers - r.finished % r.buffers) % r.buffers;
            fetching_next = false;
            if (lead != r.buffers - 1) {
                in_play = r.finished +% lead;
                fetching_next = r.way == .out and position % r.bytes + r.slack >= r.bytes;
            }
        }
        // What may be handed out: every count before the one in play, a
        // source's newest finished left until it is whole.
        const held: u32 = if (r.way == .in) 1 else 0;
        const last = in_play -% held;
        if (behind(last, r.done)) {
            // Handed past it: only where the count was moved back after a
            // take, or the position stopped being followed. Nothing until
            // the controller is past them again - unless that is further
            // than a ring, which no controller is.
            if (r.done -% last > r.buffers) r.done = last;
            return null;
        }
        // The oldest count the controller has not come round to - played,
        // fetched or written now, or a ring ago. One past a ring less two
        // is always left to hand out.
        const oldest = in_play +% @intFromBool(fetching_next) -% (r.buffers - 1);
        var missed: u32 = 0;
        if (behind(r.done, oldest)) {
            missed = oldest -% r.done;
            r.done = oldest;
        }
        if (!behind(r.done, last)) return null;
        const which = r.done % r.buffers;
        r.done +%= 1;
        return .{ .which = which, .missed = missed, .finished = r.finished };
    }

    /// The count after an interrupt, held to the position: moved on to a
    /// controller that is past it, back by one where it is a buffer behind
    /// and not in that buffer's tail. A position that has not moved, one
    /// past the ring leaves it alone.
    fn follow(r: *Ring, interrupts: u32, position: u32) void {
        r.seen = interrupts;
        var finished = interrupts +% r.skew;
        const moved = position != r.last_position;
        r.last_position = position;
        r.followed = moved and position < r.buffers * r.bytes;
        if (r.followed) {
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
        r.finished = finished;
    }

    /// Whether count `a` is before count `b`, the counts wrapping.
    fn behind(a: u32, b: u32) bool {
        return @as(i32, @bitCast(a -% b)) < 0;
    }
};
