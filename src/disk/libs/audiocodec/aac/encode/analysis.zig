// SPDX-License-Identifier: MIT
//! The encoder's analysis: a frame's samples windowed and turned into its
//! spectrum - the filter bank the decoder undoes (`../filterbank.zig`),
//! with its windows and transforms - and the attacks that decide where
//! short windows go.
//!
//! **A frame** is 2048 samples: the 1024 the frame before coded and the
//! 1024 it codes, whose second half the frame after codes again. A long
//! window weighs all of them; one that starts a run of short windows ends
//! with a short slope in the middle of its second half, and one that stops
//! a run begins the same way round. Eight short windows of 256 lie at
//! 448 + 128 w. The spectrum is AAC's forward transform: twice the sum
//! the decoder's inverse undoes with its 2/N, so a line is what the
//! decoder's dequantised value is. Short windows' lines are kept window
//! after window, 128 each.
//!
//! **An attack** is found in the samples high-passed - each less the one
//! before - in blocks of 64: a block ten times as loud as the eight before
//! it on average, and loud enough to hear. A sound that stops dead is one
//! too - a block a hundred times quieter than the one before, as the end
//! of a recording that is not faded out is - since a long window would
//! spread the noise of the stop over the sound before it. Frame k's short
//! windows cover the samples from 576 before 1024 k to 576 after, so an
//! attack in the first 576 samples of a chunk of 1024 makes the frame
//! centred on the chunk's start short, and one from 448 on the next
//! frame: one between the two makes both short, as it lies in the slope
//! a long window that started or stopped short ones would have there.

const ics = @import("../ics.zig");
const filterbank = @import("../filterbank.zig");
const imdct = @import("../../vorbis/imdct.zig");

/// What the attack search keeps from one chunk to the next: the last
/// sample, the high-passed loudness of the last eight blocks, and the
/// plain loudness of the last.
pub const Attack = struct {
    last: f32 = 0,
    blocks: [8]f32 = @splat(0),
    plain: f32 = 0,
};

/// Where a chunk's attacks are: before sample 576, and from 448 on.
pub const Found = struct {
    early: bool = false,
    late: bool = false,

    /// An attack in block `place` of 64 samples: blocks 7 and 8, from 448
    /// to 576, are both.
    fn at(found: *Found, place: usize) void {
        if (place < 9) found.early = true;
        if (place >= 7) found.late = true;
    }
};

/// A block this much louder than those before it is an attack...
const attack_ratio: f32 = 10.0;
/// ...if its high-passed energy is above this: a step of about 40 a
/// sample, well above the noise of a recording's last bits.
const attack_floor: f32 = 64.0 * 40.0 * 40.0;
/// A block this much quieter than the one before it is a stop, if the one
/// before was above the floor.
const stop_ratio: f32 = 100.0;

/// The attacks of `chunk`, 1024 samples, after those `state` saw.
pub fn attacks(state: *Attack, chunk: [*]const f32) Found {
    var found: Found = .{};
    for (0..16) |block| {
        var energy: f32 = 0;
        var plain: f32 = 0;
        for (chunk[block * 64 ..][0..64]) |sample| {
            const step = sample - state.last;
            state.last = sample;
            energy += step * step;
            plain += sample * sample;
        }
        var before: f32 = 0;
        for (state.blocks) |one| before += one;
        before /= 8.0;
        const attack = energy > attack_floor and energy > attack_ratio * before;
        const stop = state.plain > attack_floor and plain * stop_ratio < state.plain;
        state.plain = plain;
        // An attack is in its block; a stop in the block before the quiet
        // one - for the first, the chunk before's last, which is early
        // for this chunk's frame.
        if (attack) found.at(block);
        if (stop) found.at(if (block == 0) 0 else block - 1);
        for (0..7) |i| state.blocks[i] = state.blocks[i + 1];
        state.blocks[7] = energy;
    }
    return found;
}

/// The window sequence of a frame: short where an attack is, a start or a
/// stop before and after a run of short windows. A frame between two runs
/// stays short: there is no window that stops one run and starts another.
pub fn sequenceOf(short_now: bool, short_next: bool, previous: u8) u8 {
    // A start's second half is a short window's slope: what follows it is
    // short.
    if (short_now or previous == ics.LONG_START) return ics.EIGHT_SHORT;
    if (short_next) return if (previous == ics.EIGHT_SHORT) ics.EIGHT_SHORT else ics.LONG_START;
    return if (previous == ics.EIGHT_SHORT) ics.LONG_STOP else ics.ONLY_LONG;
}

/// A frame of one channel, `input` its 2048 samples, windowed for
/// `sequence` and turned into its 1024 lines in `spectrum`. `shape` is the
/// frame's window shape and `previous_shape` the frame before's.
/// `bank.block` is the windowed samples' room.
pub fn transform(bank: *const filterbank.Bank, sequence: u8, shape: u8, previous_shape: u8, input: [*]const f32, spectrum: [*]f32) void {
    const block = bank.block;
    if (sequence == ics.EIGHT_SHORT) {
        for (0..8) |w| {
            const rising = bank.short_windows[if (w == 0) previous_shape else shape];
            const falling = bank.short_windows[shape];
            const at = input + 448 + 128 * w;
            for (0..128) |n| block[n] = at[n] * rising[n];
            for (0..128) |n| block[128 + n] = at[128 + n] * falling[127 - n];
            imdct.forward(&bank.short, block, spectrum + 128 * w);
        }
        for (spectrum[0..1024]) |*line| line.* *= 2.0;
        return;
    }
    if (sequence == ics.LONG_STOP) {
        const rising = bank.short_windows[previous_shape];
        @memset(block[0..448], 0);
        for (448..576) |n| block[n] = input[n] * rising[n - 448];
        for (576..1024) |n| block[n] = input[n];
    } else {
        const rising = bank.long_windows[previous_shape];
        for (0..1024) |n| block[n] = input[n] * rising[n];
    }
    const tail = input + 1024;
    const out = block + 1024;
    if (sequence == ics.LONG_START) {
        const falling = bank.short_windows[shape];
        for (0..448) |n| out[n] = tail[n];
        for (448..576) |n| out[n] = tail[n] * falling[575 - n];
        @memset(out[576..1024], 0);
    } else {
        const falling = bank.long_windows[shape];
        for (0..1024) |n| out[n] = tail[n] * falling[1023 - n];
    }
    imdct.forward(&bank.long, block, spectrum);
    for (spectrum[0..1024]) |*line| line.* *= 2.0;
}
