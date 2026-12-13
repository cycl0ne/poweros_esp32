// SPDX-License-Identifier: MIT
//! A source of sound kept in step with the pictures' clock.
//!
//! A source - the mix audio.device plays, a microphone - hands its frames
//! over at its own pace, a read at a time, on its own clock: an output's
//! crystal, a USB microphone's. The film's sound is one stream from the
//! first picture, frame `p` of it heard at `p / rate` seconds after that
//! picture, by the system's clock. A `Keeper` says which of a source's
//! frames is film frame `p` - `first + shift + p` - and keeps that true:
//!
//! - **The start.** Each read that comes in says: frame `delivered - 1`
//!   was heard about now (`now + offset`, the offset an output's latency
//!   - the mix is read as it is handed to the output, and heard that much
//!   later). Its *lead* is how far that frame is ahead of the frame the
//!   clock says: never more than the truth, as a read is answered a
//!   little after its last frame came. The first read after the film
//!   began sets `first`; the highest lead in the `settle_us` after it -
//!   the read answered closest to its last frame - moves it by that much,
//!   and only then is the source heard.
//! - **The clocks apart.** From then on the highest lead of each second
//!   says how far the source is from the clock now. Half of it is put
//!   right over the next second, a frame at a time - one frame dropped,
//!   or repeated, at each read that comes - and at most `catch_frames` in
//!   a second: a source whose crystal runs 100 parts in a million fast
//!   gains about five frames a second and stays within a few frames, a
//!   fifth of a millisecond, of the clock. Past `jump_frames` - reads
//!   lost, a source that stalled - the whole lead goes at once, once the
//!   next window says so too, by what that one says: a second in which
//!   every read was answered late, or an output that fell behind and
//!   caught up again, moves nothing, where a jump there and back would
//!   cut the sound twice.
//!
//! The arithmetic alone: no exec, no device, so the host tests drive it
//! with clocks of their own.

/// The film's sound's frames a second.
pub const rate: u64 = 48_000;

/// How long after its first read a source's start is settled.
pub const settle_us: u64 = 300_000;
/// How long a second of leads is - the window whose highest counts.
pub const window_us: u64 = 1_000_000;
/// The most frames put right in a second a frame at a time - 1 ms, a
/// clock 1000 parts in a million off - and the lead put right at once:
/// 10 ms, a read or two lost.
pub const catch_frames: i64 = 48;
pub const jump_frames: i64 = 480;

pub const Keeper = struct {
    /// The frames the source handed over so far.
    delivered: u64 = 0,
    /// The source's frame that is film frame 0; null until the first read
    /// after the film began.
    first: ?i64 = null,
    /// Whether the start is settled - the source is heard - and when the
    /// settling ends.
    settled: bool = false,
    settle_end_us: u64 = 0,
    /// The frames dropped (more) and repeated (fewer) so far.
    shift: i64 = 0,
    /// The highest lead in the window that ends at `window_end_us`,
    /// counted from the shift as the window began (`window_shift`).
    best: ?i64 = null,
    window_end_us: u64 = 0,
    window_shift: i64 = 0,
    /// The frames still to be put right, a frame at each read.
    pending: i64 = 0,
    /// A window's lead past `jump_frames`, waiting for the next window to
    /// say the same; 0 for none.
    held: i64 = 0,
    /// What was put right, for the record: frames dropped and repeated
    /// one at a time, and the frames a lead put right at once came to.
    dropped: u64 = 0,
    repeated: u64 = 0,
    jumped: u64 = 0,

    /// The film frame the clock says at `time_us`, the film having started
    /// at `start_us`; below the start, negative.
    pub fn filmFrame(time_us: u64, start_us: u64) i64 {
        const since: i64 = @as(i64, @intCast(time_us)) - @as(i64, @intCast(start_us));
        return @divFloor(since * @as(i64, @intCast(rate)), 1_000_000);
    }

    /// `frames` more handed over, the last of them heard at `heard_us`;
    /// the film started at `start_us`, or has not (null).
    pub fn came(keeper: *Keeper, frames: u64, heard_us: u64, start_us: ?u64) void {
        keeper.delivered += frames;
        const start = start_us orelse return;
        if (keeper.delivered == 0) return;
        const last: i64 = @intCast(keeper.delivered - 1);
        const clock_frame = filmFrame(heard_us, start);
        const first = keeper.first orelse {
            keeper.first = last - clock_frame;
            keeper.settle_end_us = heard_us + settle_us;
            keeper.best = 0;
            return;
        };
        if (!keeper.settled) {
            const lead = last - (first + clock_frame);
            keeper.best = @max(keeper.best orelse lead, lead);
            if (heard_us < keeper.settle_end_us) return;
            keeper.first = first + (keeper.best orelse 0);
            keeper.settled = true;
            keeper.best = null;
            keeper.window_end_us = heard_us + window_us;
            keeper.window_shift = keeper.shift;
            return;
        }
        // A frame of what is due put right.
        if (keeper.pending != 0) {
            const step: i64 = if (keeper.pending > 0) 1 else -1;
            keeper.move(step);
            keeper.pending -= step;
        }
        const lead = last - (first + keeper.window_shift + clock_frame);
        keeper.best = @max(keeper.best orelse lead, lead);
        if (heard_us < keeper.window_end_us) return;
        keeper.window_end_us += window_us;
        if (keeper.window_end_us <= heard_us) keeper.window_end_us = heard_us + window_us;
        // How far off the source is now: the window's lead less what was
        // put right in it.
        const now_lead = keeper.best.? - (keeper.shift - keeper.window_shift);
        keeper.best = null;
        if (now_lead > jump_frames or now_lead < -jump_frames) {
            if (keeper.held != 0 and (keeper.held > 0) == (now_lead > 0)) {
                keeper.shift += now_lead;
                keeper.jumped += @abs(now_lead);
                keeper.held = 0;
            } else {
                keeper.held = now_lead;
            }
            keeper.pending = 0;
        } else {
            keeper.held = 0;
            keeper.pending = @max(-catch_frames, @min(@divTrunc(now_lead, 2), catch_frames));
        }
        keeper.window_shift = keeper.shift;
    }

    /// A frame dropped (`step` 1) or repeated (-1).
    fn move(keeper: *Keeper, step: i64) void {
        keeper.shift += step;
        if (step > 0) keeper.dropped += 1 else keeper.repeated += 1;
    }

    /// The source's frame that is film frame `film`, or null while the
    /// source is not heard yet.
    pub fn frameOf(keeper: *const Keeper, film: u64) ?i64 {
        if (!keeper.settled) return null;
        return keeper.first.? + keeper.shift + @as(i64, @intCast(film));
    }
};
