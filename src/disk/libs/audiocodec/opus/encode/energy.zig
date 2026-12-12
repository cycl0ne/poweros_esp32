// SPDX-License-Identifier: MIT
//! A CELT frame's band energies written (RFC 6716 4.3.2), in log2 units,
//! as celt_energy.zig reads them back.
//!
//! **Coarse**: each band's energy less what the frame before and the band
//! below predict, rounded to 6 dB steps and coded with the Laplace-like
//! model of its band. A fall is held to what the band can lose in a frame,
//! so a band of one coefficient does not drop out at once; near the end
//! of the bits the steps are held to -1..1, then 0..-1. Two passes - with
//! the prediction from the frame before (inter) and without it (intra) -
//! and the one that had to clamp less, or costs less, is kept; intra is
//! tried only when the inter frames have drifted far enough (a decaying
//! sum of the distortion a lost frame would leave).
//!
//! **Fine**: the error left in each band in the bits the allocation gives,
//! and at the end one more bit for each band that has room - those that
//! rounded down first - the error carried on to the next.

const tables = @import("../celt_tables.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const alloc = @import("../celt_alloc.zig");

const nb = tables.bands;

/// The Laplace-like distribution's value `value` written (`fs` the
/// probability of 0 in 1/32768, `decay` how fast the rest falls, Q14);
/// one past its last representable value is clamped there, which is what
/// it returns.
fn laplace(enc: *RangeEncoder, value: i32, fs_in: u32, decay: u32) i32 {
    var fl: u32 = 0;
    var fs = fs_in;
    var result = value;
    if (value != 0) {
        const s: i32 = if (value < 0) -1 else 0;
        const val: u32 = @intCast((value + s) ^ s);
        fl = fs;
        fs = ((32768 - 2 * 16 - fs) * (16384 - decay)) >> 15;
        // The decaying part.
        var i: u32 = 1;
        while (fs > 0 and i < val) : (i += 1) {
            fs *= 2;
            fl += fs + 2;
            fs = (fs * decay) >> 15;
        }
        if (fs == 0) {
            // Past that every value has the least probability.
            const ndi_max: i32 = (@as(i32, @intCast(32768 - fl)) - s) >> 1;
            const di: i32 = @min(@as(i32, @intCast(val - i)), ndi_max - 1);
            fl = @intCast(@as(i32, @intCast(fl)) + (2 * di + 1 + s));
            fs = @min(1, 32768 - fl);
            result = (@as(i32, @intCast(i)) + di + s) ^ s;
        } else {
            fs += 1;
            if (s == 0) fl += fs;
        }
    }
    enc.encodeBin(fl, fl + fs, 15);
    return result;
}

/// The distortion of the energies against the frame before, in
/// (6 dB)^2/64 steps, at most 200: what a lost frame would leave.
fn lossDistortion(band_log_e: *const [2 * nb]f32, old: *const [2 * nb]f32, start: u32, end: u32, channels: u32) f32 {
    var dist: f32 = 0;
    for (0..channels) |c| {
        for (start..end) |i| {
            const d = band_log_e[i + c * nb] - old[i + c * nb];
            dist += d * d;
        }
    }
    return @min(200, dist);
}

/// One pass over the coarse energies, with the prediction or without
/// (`intra`): `old` becomes what the decoder will have, `err` the error
/// left. How much the steps had to be clamped to fit the bits.
fn coarsePass(start: u32, end: u32, band_log_e: *const [2 * nb]f32, old: *[2 * nb]f32, budget: i32, tell_in: i32, err: *[2 * nb]f32, enc: *RangeEncoder, channels: u32, lm: u32, intra: bool, max_decay: f32) i32 {
    var tell = tell_in;
    var badness: i32 = 0;
    var prev = [2]f32{ 0, 0 };
    if (tell + 3 <= budget) enc.bitLogp(intra, 3);
    const model = &tables.e_prob_model[lm][@intFromBool(intra)];
    const coef: f32 = if (intra) 0 else tables.pred_coef[lm];
    const beta: f32 = if (intra) tables.beta_intra else tables.beta_coef[lm];
    for (start..end) |i| {
        for (0..channels) |c| {
            const at = i + c * nb;
            const x = band_log_e[at];
            const old_e = @max(-9.0, old[at]);
            const f = x - coef * old_e - prev[c];
            var qi: i32 = @intFromFloat(@floor(0.5 + f));
            const decay_bound = @max(-28.0, old[at]) - max_decay;
            // Held from falling faster than a band can.
            if (qi < 0 and x < decay_bound) {
                qi += @intFromFloat(decay_bound - x);
                if (qi > 0) qi = 0;
            }
            const qi0 = qi;
            tell = enc.tell();
            const bits_left = budget - tell - 3 * @as(i32, @intCast(channels * (end - i)));
            if (i != start and bits_left < 30) {
                if (bits_left < 24) qi = @min(1, qi);
                if (bits_left < 16) qi = @max(-1, qi);
            }
            if (budget - tell >= 15) {
                const pi = 2 * @as(usize, @min(i, 20));
                qi = laplace(enc, qi, @as(u32, model[pi]) << 7, @as(u32, model[pi + 1]) << 6);
            } else if (budget - tell >= 2) {
                qi = @max(-1, @min(qi, 1));
                const symbol: u32 = @intCast((2 * qi) ^ -@as(i32, @intFromBool(qi < 0)));
                enc.icdf(symbol, &tables.small_energy_icdf, 2);
            } else if (budget - tell >= 1) {
                qi = @min(0, qi);
                enc.bitLogp(qi != 0, 1);
            } else {
                qi = -1;
            }
            const q: f32 = @floatFromInt(qi);
            err[at] = f - q;
            badness += @intCast(@abs(qi0 - qi));
            old[at] = coef * old_e + prev[c] + q;
            prev[c] = prev[c] + q - beta * q;
        }
    }
    return badness;
}

/// What the coarse energies keep from frame to frame.
pub const CoarseState = struct {
    /// The distortion a lost frame would leave, decaying.
    delayed_intra: f32,
};

/// Room the second pass works in.
pub const CoarseScratch = struct {
    old_intra: [2 * nb]f32,
    err_intra: [2 * nb]f32,
    bytes: [1275]u8,
};

/// The coarse energies of bands start to end written; `old` becomes the
/// decoder's, `err` what is left for the fine energies. `two_pass` tries
/// intra too and keeps the better; `force_intra` codes intra whatever it
/// costs, for a frame that must not lean on the one before.
pub fn coarse(start: u32, end: u32, eff_end: u32, band_log_e: *const [2 * nb]f32, old: *[2 * nb]f32, budget: i32, err: *[2 * nb]f32, enc: *RangeEncoder, channels: u32, lm: u32, available_bytes: i32, two_pass_in: bool, force_intra: bool, state: *CoarseState, scratch: *CoarseScratch) void {
    var two_pass = two_pass_in;
    const span: f32 = @floatFromInt(channels * (end - start));
    var intra = force_intra or (!two_pass and state.delayed_intra > 2 * span and available_bytes > @as(i32, @intCast(channels * (end - start))));
    const new_distortion = lossDistortion(band_log_e, old, start, eff_end, channels);
    const tell = enc.tell();
    if (tell + 3 > budget) {
        two_pass = false;
        intra = false;
    }
    var max_decay: f32 = 16.0;
    if (end - start > 10) max_decay = @min(max_decay, 0.125 * @as(f32, @floatFromInt(available_bytes)));
    const start_state = enc.*;
    scratch.old_intra = old.*;
    var badness1: i32 = 0;
    if (two_pass or intra) {
        badness1 = coarsePass(start, end, band_log_e, &scratch.old_intra, budget, tell, &scratch.err_intra, enc, channels, lm, true, max_decay);
    }
    if (!intra) {
        const tell_intra = enc.tellFrac();
        const intra_state = enc.*;
        const nstart_bytes = start_state.offs;
        const nintra_bytes = intra_state.offs;
        const saved = nintra_bytes - nstart_bytes;
        @memcpy(scratch.bytes[0..saved], (intra_state.buf + nstart_bytes)[0..saved]);
        enc.* = start_state;
        const badness2 = coarsePass(start, end, band_log_e, old, budget, tell, err, enc, channels, lm, false, max_decay);
        if (two_pass and (badness1 < badness2 or (badness1 == badness2 and enc.tellFrac() > tell_intra))) {
            enc.* = intra_state;
            @memcpy((intra_state.buf + nstart_bytes)[0..saved], scratch.bytes[0..saved]);
            old.* = scratch.old_intra;
            err.* = scratch.err_intra;
            intra = true;
        }
    } else {
        old.* = scratch.old_intra;
        err.* = scratch.err_intra;
    }
    if (intra) {
        state.delayed_intra = new_distortion;
    } else {
        const p = tables.pred_coef[lm];
        state.delayed_intra = p * p * state.delayed_intra + new_distortion;
    }
}

/// The fine energies: `fine_quant[i]` raw bits a band and channel, of the
/// error left.
pub fn fine(start: u32, end: u32, old: *[2 * nb]f32, err: *[2 * nb]f32, fine_quant: *const [nb]i32, enc: *RangeEncoder, channels: u32) void {
    for (start..end) |i| {
        if (fine_quant[i] <= 0) continue;
        const frac: i32 = @as(i32, 1) << @intCast(fine_quant[i]);
        for (0..channels) |c| {
            const at = i + c * nb;
            var q2: i32 = @intFromFloat(@floor((err[at] + 0.5) * @as(f32, @floatFromInt(frac))));
            q2 = @max(0, @min(frac - 1, q2));
            enc.bits(@intCast(q2), @intCast(fine_quant[i]));
            const offset = (@as(f32, @floatFromInt(q2)) + 0.5) * @as(f32, @floatFromInt(@as(u32, 1) << @intCast(14 - fine_quant[i]))) * (1.0 / 16384.0) - 0.5;
            old[at] += offset;
            err[at] -= offset;
        }
    }
}

/// The bits left after the shapes: one more fine bit for each band and
/// channel that has room, those that rounded down first.
pub fn finalise(start: u32, end: u32, old: *[2 * nb]f32, err: *[2 * nb]f32, fine_quant: *const [nb]i32, fine_priority: *const [nb]i32, bits_left_in: i32, enc: *RangeEncoder, channels: u32) void {
    var bits_left = bits_left_in;
    const c_bits: i32 = @intCast(channels);
    for (0..2) |prio| {
        var i = start;
        while (i < end and bits_left >= c_bits) : (i += 1) {
            if (fine_quant[i] >= alloc.max_fine_bits or fine_priority[i] != prio) continue;
            for (0..channels) |c| {
                const at = i + c * nb;
                const q2: u32 = if (err[at] < 0) 0 else 1;
                enc.bits(q2, 1);
                const offset = (@as(f32, @floatFromInt(q2)) - 0.5) * @as(f32, @floatFromInt(@as(u32, 1) << @intCast(14 - fine_quant[i] - 1))) * (1.0 / 16384.0);
                old[at] += offset;
                err[at] -= offset;
                bits_left -= 1;
            }
        }
    }
}
