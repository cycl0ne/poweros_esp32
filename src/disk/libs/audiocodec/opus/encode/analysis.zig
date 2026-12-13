// SPDX-License-Identifier: MIT
//! What the CELT encoder decides about a frame before it codes it, from
//! the signal and its spectrum.
//!
//! **Tones** (`toneDetect`): a two-pole predictor fitted to the frame,
//! forwards and backwards; poles close to the unit circle are a single
//! tone, their angle its frequency. A tone near DC is fitted again on
//! every second sample, every fourth and so on, so its poles stand
//! clear of each other. A pure tone misleads the pitch search, looks
//! like an attack when it is low, and takes more bits in its band than
//! the follower of the spectrum gives it: the pre-filter, the transient
//! test and the boosts below take it from here instead.
//!
//! **Transients** (`transientAnalysis`): the signal high-passed, its
//! energy smoothed forward (the masking that follows a sound, 6.7 dB/ms)
//! and backward (that before it, 13.9 dB/ms); the frame's energy over the
//! harmonic mean of that is a noise-to-mask ratio, and a frame above 200
//! is coded in short blocks - but for a pure tone below 200 Hz, whose
//! partial cycle would pass for one. `patchTransient` catches a jump in
//! the band energies over the frame before that the time signal hid.
//!
//! **Time-frequency resolution** (`tfAnalysis`): for each band the Haar
//! steps that make its coefficients sparsest (the L1 norm, biased towards
//! frequency resolution), then a Viterbi path over the bands that changes
//! its choice only where that pays for the bits, each band weighed by its
//! importance.
//!
//! **Spreading** (`spreadingDecision`): how peaky the normalised bands
//! are - how many coefficients lie well below the mean - averaged over
//! frames with hysteresis; peaky bands are spread less. The high bands
//! choose the pitch filter's taps the same way.
//!
//! **Dynamic allocation** (`dynalloc`): bands that stand above a smoothed
//! follower of the spectrum (and a median filter, so a single band does
//! not) get extra bits, a pure tone's band and its neighbours more;
//! every band's importance for the time-frequency choice; the depth
//! above a noise floor the VBR target is held to.
//!
//! **Trim and stereo**: the allocation tilted towards the low bands for a
//! falling spectrum and for correlated channels (`allocTrim`); dual stereo
//! where left and right cost less than mid and side (`stereoAnalysis`).

const tables = @import("../celt_tables.zig");
const RangeEncoder = @import("../range.zig").RangeEncoder;
const pvq = @import("../celt_pvq.zig");
const alloc = @import("../celt_alloc.zig");

const nb = tables.bands;
const e = &tables.e_bands;
const bitres = alloc.bitres;
/// The bands the signal analysis says leak (`dynalloc`'s `leak_boost`).
pub const leak_bands = 19;

/// The first `i` whose threshold `value` is below, held at `prev` while
/// within its hysteresis.
pub fn hysteresisDecision(value: f32, thresholds: []const f32, hysteresis: []const f32, prev: u32) u32 {
    var i: u32 = 0;
    while (i < thresholds.len) : (i += 1) {
        if (value < thresholds[i]) break;
    }
    if (i > prev and value < thresholds[prev] + hysteresis[prev]) i = prev;
    if (i < prev and value > thresholds[prev - 1] - hysteresis[prev - 1]) i = prev;
    return i;
}

/// What `toneDetect` finds.
pub const Tone = struct {
    /// The tone's frequency in radians a sample (pi is 24 kHz), or -1
    /// when the frame holds none.
    freq: f32 = -1,
    /// How pure the tone is, 0 to 1: the squared radius of the poles.
    /// Above 0.98 the frame is taken for a tone.
    toneishness: f32 = 0,
};

/// The predictor x[i] = a0 x[i-delay] + a1 x[i-2 delay] that fits the
/// `len` samples of `x` best, forwards and backwards together, or null
/// when they are too nearly a line for a fit.
fn toneLpc(x: [*]const f32, len: usize, delay: usize) ?[2]f32 {
    var r00: f32 = 0;
    var r01: f32 = 0;
    var r02: f32 = 0;
    for (0..len - 2 * delay) |i| {
        r00 += x[i] * x[i];
        r01 += x[i] * x[i + delay];
        r02 += x[i] * x[i + 2 * delay];
    }
    // The other sums differ from these only at the edges.
    var edges: f32 = 0;
    for (0..delay) |i| edges += x[len + i - 2 * delay] * x[len + i - 2 * delay] - x[i] * x[i];
    const r11 = r00 + edges;
    edges = 0;
    for (0..delay) |i| edges += x[len + i - delay] * x[len + i - delay] - x[i + delay] * x[i + delay];
    const r22 = r11 + edges;
    edges = 0;
    for (0..delay) |i| edges += x[len + i - 2 * delay] * x[len + i - delay] - x[i] * x[i + delay];
    const r12 = r01 + edges;
    // The backward prediction's sums added to the forward's.
    const a00 = r00 + r22;
    const a01 = r01 + r12;
    const a11 = 2 * r11;
    const b0 = 2 * r02;
    const b1 = r12 + r01;
    const den = a00 * a11 - a01 * a01;
    if (den < 0.001 * a00 * a11) return null;
    const num1 = b0 * a11 - a01 * b1;
    const lpc1: f32 = if (num1 >= den) 1 else if (num1 <= -den) -1 else num1 / den;
    const num0 = a00 * b1 - b0 * a01;
    const lpc0: f32 = if (0.5 * num0 >= den) 1.999999 else if (0.5 * num0 <= -den) -1.999999 else num0 / den;
    return .{ lpc0, lpc1 };
}

/// arccos(x) for x in -1..1, to well within a float's precision: the
/// arcsine's series on an argument no larger than 1/2.
fn acos(x: f32) f32 {
    const half_pi: f64 = 1.5707963267948966;
    const v: f64 = x;
    if (v > 0.5) return @floatCast(2 * asinSeries(@sqrt(@max(0, (1 - v) / 2))));
    if (v < -0.5) return @floatCast(2 * half_pi - 2 * asinSeries(@sqrt(@max(0, (1 + v) / 2))));
    return @floatCast(half_pi - asinSeries(v));
}

/// arcsin(z) for |z| <= 1/2, its series to within 1e-10.
fn asinSeries(z: f64) f64 {
    const z2 = z * z;
    var power = z;
    var coefficient: f64 = 1;
    var sum = z;
    var k: f64 = 1;
    while (k <= 16) : (k += 1) {
        power *= z2;
        coefficient *= (2 * k - 1) / (2 * k);
        sum += coefficient * power / (2 * k + 1);
    }
    return sum;
}

/// Whether the `len` samples of each of `channels` (`len` apart in `in`)
/// are a single tone, and which: the channels' average looked at. `x`
/// holds `len` floats.
pub fn toneDetect(in: [*]const f32, channels: u32, len: usize, x: [*]f32) Tone {
    if (channels == 2) {
        for (0..len) |i| x[i] = 0.5 * in[i] + 0.5 * in[i + len];
    } else {
        @memcpy(x[0..len], in[0..len]);
    }
    var delay: usize = 1;
    var lpc = toneLpc(x, len, delay);
    // Poles too near DC for the fit: again on every second sample, up to
    // every 32nd (1.5 kHz).
    while (delay <= 16) {
        if (lpc) |found| {
            if (!(found[0] > 1 and found[1] < 0)) break;
        }
        delay *= 2;
        lpc = toneLpc(x, len, delay);
    }
    const found = lpc orelse return .{};
    // Complex poles: a resonance, at their angle.
    if (found[0] * found[0] + 3.999999 * found[1] >= 0) return .{};
    return .{ .freq = acos(0.5 * found[0]) / @as(f32, @floatFromInt(delay)), .toneishness = -found[1] };
}

/// What `transientAnalysis` finds.
pub const Transient = struct {
    transient: bool,
    /// How sharp the attack is, 0 to about 1: more bits for it in VBR.
    tf_estimate: f32,
    /// The channel with the sharpest attack.
    tf_chan: u32,
    /// An attack too mild for short blocks at the few bits it has: coded
    /// in a long block with its time resolution raised instead.
    weak: bool = false,
};

/// 6*64/x, trained on real data to minimise the average error.
const inv_table = [128]u8{
    255, 255, 156, 110, 86, 70, 59, 51, 45, 40, 37, 33, 31, 28, 26, 25,
    23,  22,  21,  20,  19, 18, 17, 16, 16, 15, 15, 14, 13, 13, 12, 12,
    12,  12,  11,  11,  11, 10, 10, 10, 9,  9,  9,  9,  9,  9,  8,  8,
    8,   8,   8,   7,   7,  7,  7,  7,  7,  6,  6,  6,  6,  6,  6,  6,
    6,   6,   6,   6,   6,  6,  6,  6,  6,  5,  5,  5,  5,  5,  5,  5,
    5,   5,   5,   5,   5,  4,  4,  4,  4,  4,  4,  4,  4,  4,  4,  4,
    4,   4,   4,   4,   4,  4,  4,  4,  4,  4,  4,  4,  4,  4,  3,  3,
    3,   3,   3,   3,   3,  3,  3,  3,  3,  3,  3,  3,  3,  3,  3,  2,
};

/// Whether the `len` samples of each of `channels` (`len` apart in `in`)
/// hold an attack that needs short blocks. `tmp` holds `len` floats.
/// `allow_weak` (a hybrid frame of few bytes) lets the masking after a
/// sound decay more slowly and calls a mild attack weak rather than a
/// transient, so the energy of a fricative does not waver. A pure `tone`
/// below 200 Hz has no attack.
pub fn transientAnalysis(in: [*]const f32, len: usize, channels: u32, tmp: [*]f32, allow_weak: bool, tone: Tone) Transient {
    const forward_decay: f32 = if (allow_weak) 0.03125 else 0.0625;
    const len2 = len / 2;
    var mask_metric: i32 = 0;
    var tf_chan: u32 = 0;
    for (0..channels) |c| {
        var mem0: f32 = 0;
        var mem1: f32 = 0;
        // High-passed: (1 - 2z^-1 + z^-2) / (1 - z^-1 + .5z^-2).
        for (0..len) |i| {
            const x = in[i + c * len];
            const y = mem0 + x;
            const mem00 = mem0;
            mem0 = mem0 - x + 0.5 * mem1;
            mem1 = x - mem00;
            tmp[i] = y;
        }
        // The filter's first samples are not yet settled.
        @memset(tmp[0..12], 0);
        var mean: f32 = 0;
        mem0 = 0;
        // Forward: the threshold after a sound.
        for (0..len2) |i| {
            const x2 = tmp[2 * i] * tmp[2 * i] + tmp[2 * i + 1] * tmp[2 * i + 1];
            mean += x2;
            mem0 = x2 + (1.0 - forward_decay) * mem0;
            tmp[i] = forward_decay * mem0;
        }
        mem0 = 0;
        var max_e: f32 = 0;
        // Backward: the threshold before it.
        var i = len2;
        while (i > 0) {
            i -= 1;
            mem0 = tmp[i] + 0.875 * mem0;
            tmp[i] = 0.125 * mem0;
            max_e = @max(max_e, 0.125 * mem0);
        }
        // The frame's energy (the geometric mean of the energy and half
        // the peak) over the harmonic mean, a quarter of the samples.
        mean = @sqrt(mean * max_e * 0.5 * @as(f32, @floatFromInt(len2)));
        const norm = @as(f32, @floatFromInt(len2)) / (1e-15 + mean);
        var unmask: i32 = 0;
        var k: usize = 12;
        while (k < len2 - 5) : (k += 4) {
            const id: usize = @intFromFloat(@max(0, @min(127, @floor(64 * norm * (tmp[k] + 1e-15)))));
            unmask += inv_table[id];
        }
        unmask = @divTrunc(64 * unmask * 4, @as(i32, @intCast(6 * (len2 - 17))));
        if (unmask > mask_metric) {
            tf_chan = @intCast(c);
            mask_metric = unmask;
        }
    }
    var transient = mask_metric > 200;
    // The partial cycle of a very low tone is no attack.
    if (tone.toneishness > 0.98 and tone.freq < 0.026) {
        transient = false;
        mask_metric = 0;
    }
    var weak = false;
    if (allow_weak and transient and mask_metric < 600) {
        transient = false;
        weak = true;
    }
    const tf_max = @max(0, @sqrt(27 * @as(f32, @floatFromInt(mask_metric))) - 42);
    return .{
        .transient = transient,
        .tf_estimate = @sqrt(@max(0, 0.0069 * @min(163, tf_max) - 0.139)),
        .tf_chan = tf_chan,
        .weak = weak,
    };
}

/// Whether the bands rose by more than 6 dB on average over the frame
/// before's - spread 6 dB a band so a band that only moved does not count.
pub fn patchTransient(new_e: *const [2 * nb]f32, old_e: *const [2 * nb]f32, start: u32, end: u32, channels: u32) bool {
    var spread_old: [nb]f32 = undefined;
    if (channels == 1) {
        spread_old[start] = old_e[start];
        for (start + 1..end) |i| spread_old[i] = @max(spread_old[i - 1] - 1.0, old_e[i]);
    } else {
        spread_old[start] = @max(old_e[start], old_e[start + nb]);
        for (start + 1..end) |i| spread_old[i] = @max(spread_old[i - 1] - 1.0, @max(old_e[i], old_e[i + nb]));
    }
    var i: usize = end - 1;
    while (i > start) {
        i -= 1;
        spread_old[i] = @max(spread_old[i], spread_old[i + 1] - 1.0);
    }
    var mean_diff: f32 = 0;
    const first = @max(2, start);
    for (0..channels) |c| {
        for (first..end - 1) |b| {
            const x1 = @max(0, new_e[b + c * nb]);
            const x2 = @max(0, spread_old[b]);
            mean_diff += @max(0, x1 - x2);
        }
    }
    mean_diff /= @floatFromInt(channels * (end - 1 - first));
    return mean_diff > 1.0;
}

fn haar1(x: [*]f32, n0_in: usize, stride: usize) void {
    const n0 = n0_in >> 1;
    const c: f32 = 0.70710678;
    for (0..stride) |i| {
        for (0..n0) |j| {
            const tmp1 = c * x[stride * 2 * j + i];
            const tmp2 = c * x[stride * (2 * j + 1) + i];
            x[stride * 2 * j + i] = tmp1 + tmp2;
            x[stride * (2 * j + 1) + i] = tmp1 - tmp2;
        }
    }
}

fn l1Metric(tmp: [*]const f32, n: usize, lm: u32, bias: f32) f32 {
    var l1: f32 = 0;
    for (0..n) |i| l1 += @abs(tmp[i]);
    return l1 + @as(f32, @floatFromInt(lm)) * bias * l1;
}

/// Room for two copies of the largest band.
pub const TfScratch = struct {
    tmp: [176]f32,
    tmp_1: [176]f32,
};

/// The time-frequency change of each of the first `len` bands into
/// `tf_res` (0 or 1, as tf_select_table reads them), and tf_select. `x`
/// holds the normalised spectrum, a channel `n0` long.
pub fn tfAnalysis(len: u32, transient: bool, tf_res: *[nb]i32, lambda: i32, x: [*]const f32, n0: usize, lm: u32, tf_estimate: f32, tf_chan: u32, importance: *const [nb]i32, scratch: *TfScratch) u32 {
    const bias = 0.04 * @max(-0.25, 0.5 - tf_estimate);
    var metric: [nb]i32 = undefined;
    var path0: [nb]u8 = undefined;
    var path1: [nb]u8 = undefined;
    const tmp = &scratch.tmp;
    const tmp_1 = &scratch.tmp_1;
    const it: usize = @intFromBool(transient);
    const lms: u5 = @intCast(lm);
    for (0..len) |i| {
        const n: usize = @as(usize, @intCast(e[i + 1] - e[i])) << lms;
        const narrow = e[i + 1] - e[i] == 1;
        @memcpy(tmp[0..n], (x + tf_chan * n0 + (@as(usize, @intCast(e[i])) << lms))[0..n]);
        var best_l1 = l1Metric(tmp, n, if (transient) lm else 0, bias);
        var best_level: i32 = 0;
        // The -1 case, for transients.
        if (transient and !narrow) {
            @memcpy(tmp_1[0..n], tmp[0..n]);
            haar1(tmp_1, n >> lms, @as(usize, 1) << lms);
            const l1 = l1Metric(tmp_1, n, lm + 1, bias);
            if (l1 < best_l1) {
                best_l1 = l1;
                best_level = -1;
            }
        }
        const levels = lm + @intFromBool(!(transient or narrow));
        for (0..levels) |k| {
            const b: u32 = if (transient) lm - @as(u32, @intCast(k)) - 1 else @as(u32, @intCast(k)) + 1;
            haar1(tmp, n >> @intCast(k), @as(usize, 1) << @intCast(k));
            const l1 = l1Metric(tmp, n, b, bias);
            if (l1 < best_l1) {
                best_l1 = l1;
                best_level = @as(i32, @intCast(k)) + 1;
            }
        }
        // In Q1, so a narrow band can sit half-way.
        metric[i] = if (transient) 2 * best_level else -2 * best_level;
        if (narrow and (metric[i] == 0 or metric[i] == -2 * @as(i32, @intCast(lm)))) metric[i] -= 1;
    }
    const table = &tables.tf_select_table[lm];
    var selcost: [2]i32 = undefined;
    for (0..2) |sel| {
        const t0: i32 = 2 * @as(i32, table[4 * it + 2 * sel]);
        const t1: i32 = 2 * @as(i32, table[4 * it + 2 * sel + 1]);
        var cost0: i32 = importance[0] * @as(i32, @intCast(@abs(metric[0] - t0)));
        var cost1: i32 = importance[0] * @as(i32, @intCast(@abs(metric[0] - t1))) + (if (transient) 0 else lambda);
        for (1..len) |i| {
            const curr0 = @min(cost0, cost1 + lambda);
            const curr1 = @min(cost0 + lambda, cost1);
            cost0 = curr0 + importance[i] * @as(i32, @intCast(@abs(metric[i] - t0)));
            cost1 = curr1 + importance[i] * @as(i32, @intCast(@abs(metric[i] - t1)));
        }
        selcost[sel] = @min(cost0, cost1);
    }
    // tf_select only for transients.
    const tf_select: u32 = if (selcost[1] < selcost[0] and transient) 1 else 0;
    const t0: i32 = 2 * @as(i32, table[4 * it + 2 * tf_select]);
    const t1: i32 = 2 * @as(i32, table[4 * it + 2 * tf_select + 1]);
    var cost0: i32 = importance[0] * @as(i32, @intCast(@abs(metric[0] - t0)));
    var cost1: i32 = importance[0] * @as(i32, @intCast(@abs(metric[0] - t1))) + (if (transient) 0 else lambda);
    for (1..len) |i| {
        var from0 = cost0;
        var from1 = cost1 + lambda;
        var curr0: i32 = undefined;
        if (from0 < from1) {
            curr0 = from0;
            path0[i] = 0;
        } else {
            curr0 = from1;
            path0[i] = 1;
        }
        from0 = cost0 + lambda;
        from1 = cost1;
        var curr1: i32 = undefined;
        if (from0 < from1) {
            curr1 = from0;
            path1[i] = 0;
        } else {
            curr1 = from1;
            path1[i] = 1;
        }
        cost0 = curr0 + importance[i] * @as(i32, @intCast(@abs(metric[i] - t0)));
        cost1 = curr1 + importance[i] * @as(i32, @intCast(@abs(metric[i] - t1)));
    }
    tf_res[len - 1] = if (cost0 < cost1) 0 else 1;
    var i: usize = len - 1;
    while (i > 0) {
        i -= 1;
        tf_res[i] = if (tf_res[i + 1] == 1) path1[i + 1] else path0[i + 1];
    }
    return tf_select;
}

/// The time-frequency flags written - each as a change from the band
/// before - and tf_select where it makes a difference; `tf_res` becomes
/// each band's change, as the decoder reads it.
pub fn tfEncode(start: u32, end: u32, transient: bool, tf_res: *[nb]i32, lm: u32, tf_select_in: u32, enc: *RangeEncoder) void {
    var budget: u32 = enc.storage * 8;
    var tell: u32 = @intCast(enc.tell());
    var logp: u32 = if (transient) 2 else 4;
    const it: usize = @intFromBool(transient);
    const tf_select_rsv = lm > 0 and tell + logp + 1 <= budget;
    budget -= @intFromBool(tf_select_rsv);
    var curr: i32 = 0;
    var tf_changed: usize = 0;
    for (start..end) |i| {
        if (tell + logp <= budget) {
            enc.bitLogp((tf_res[i] ^ curr) != 0, @intCast(logp));
            tell = @intCast(enc.tell());
            curr = tf_res[i];
            tf_changed |= @intCast(curr);
        } else {
            tf_res[i] = curr;
        }
        logp = if (transient) 4 else 5;
    }
    var tf_select = tf_select_in;
    const table = &tables.tf_select_table[lm];
    if (tf_select_rsv and table[4 * it + tf_changed] != table[4 * it + 2 + tf_changed]) {
        enc.bitLogp(tf_select != 0, 1);
    } else {
        tf_select = 0;
    }
    for (start..end) |i| tf_res[i] = table[4 * it + 2 * tf_select + @as(usize, @intCast(tf_res[i]))];
}

/// What spreading keeps from frame to frame.
pub const SpreadState = struct {
    tonal_average: i32,
    hf_average: i32,
    tapset_decision: u32,
};

/// How much the shapes are spread, from how peaky the normalised bands
/// `x` (a channel `n0` long) are; with `update_hf` the pitch filter's
/// taps chosen from the high bands too.
pub fn spreadingDecision(x: [*]const f32, state: *SpreadState, last_decision: u32, update_hf: bool, end: u32, channels: u32, m: u32, spread_weight: *const [nb]i32) u32 {
    const n0 = m * tables.short_mdct;
    if (m * @as(u32, @intCast(e[end] - e[end - 1])) <= 8) return pvq.spread_none;
    var sum: i32 = 0;
    var nb_bands: i32 = 0;
    var hf_sum: i32 = 0;
    for (0..channels) |c| {
        for (0..end) |i| {
            const n: usize = m * @as(u32, @intCast(e[i + 1] - e[i]));
            if (n <= 8) continue;
            const band = x + m * @as(usize, @intCast(e[i])) + c * n0;
            var tcount = [3]i32{ 0, 0, 0 };
            const nf: f32 = @floatFromInt(n);
            for (0..n) |j| {
                const x2n = band[j] * band[j] * nf;
                if (x2n < 0.25) tcount[0] += 1;
                if (x2n < 0.0625) tcount[1] += 1;
                if (x2n < 0.015625) tcount[2] += 1;
            }
            const ni: i32 = @intCast(n);
            // Only the four last bands (8 kHz up) for the taps.
            if (i > nb - 4) hf_sum += @divTrunc(32 * (tcount[1] + tcount[0]), ni);
            const tmp: i32 = @as(i32, @intFromBool(2 * tcount[2] >= ni)) + @intFromBool(2 * tcount[1] >= ni) + @intFromBool(2 * tcount[0] >= ni);
            sum += tmp * spread_weight[i];
            nb_bands += spread_weight[i];
        }
    }
    if (update_hf) {
        if (hf_sum != 0) hf_sum = @divTrunc(hf_sum, @as(i32, @intCast(channels)) * (4 - nb + @as(i32, @intCast(end))));
        state.hf_average = (state.hf_average + hf_sum) >> 1;
        hf_sum = state.hf_average;
        if (state.tapset_decision == 2) {
            hf_sum += 4;
        } else if (state.tapset_decision == 0) {
            hf_sum -= 4;
        }
        state.tapset_decision = if (hf_sum > 22) 2 else if (hf_sum > 18) 1 else 0;
    }
    sum = @divTrunc(sum << 8, nb_bands);
    sum = (sum + state.tonal_average) >> 1;
    state.tonal_average = sum;
    sum = (3 * sum + (((3 - @as(i32, @intCast(last_decision))) << 7) + 64) + 2) >> 2;
    if (sum < 80) return pvq.spread_aggressive;
    if (sum < 256) return pvq.spread_normal;
    if (sum < 384) return pvq.spread_light;
    return pvq.spread_none;
}

/// The allocation trim, 0 to 10: lower gives the low bands more. `x` the
/// normalised spectrum (a channel `n0` long), `stereo_saving` carried
/// from frame to frame.
pub fn allocTrim(x: [*]const f32, band_log_e: *const [2 * nb]f32, end: u32, lm: u32, channels: u32, n0: usize, stereo_saving: *f32, tf_estimate: f32, intensity: u32, equiv_rate: i32, tonality_slope: ?f32) u32 {
    const lms: u5 = @intCast(lm);
    var trim: f32 = 5.0;
    // Lower at low rates.
    if (equiv_rate < 64000) {
        trim = 4.0;
    } else if (equiv_rate < 80000) {
        const frac = (equiv_rate - 64000) >> 10;
        trim = 4.0 + (1.0 / 16.0) * @as(f32, @floatFromInt(frac));
    }
    if (channels == 2) {
        // The correlation of the channels: the less, the more the low
        // bands' stereo costs.
        var sum: f32 = 0;
        for (0..8) |i| {
            const at = @as(usize, @intCast(e[i])) << lms;
            const n = @as(usize, @intCast(e[i + 1] - e[i])) << lms;
            sum += innerProduct(x + at, x + n0 + at, n);
        }
        sum = @min(1.0, @abs(sum / 8.0));
        var min_xc = sum;
        var i: usize = 8;
        while (i < intensity) : (i += 1) {
            const at = @as(usize, @intCast(e[i])) << lms;
            const n = @as(usize, @intCast(e[i + 1] - e[i])) << lms;
            min_xc = @min(min_xc, @abs(innerProduct(x + at, x + n0 + at, n)));
        }
        min_xc = @min(1.0, @abs(min_xc));
        const log_xc = @log2(1.001 - sum * sum);
        const log_xc2 = @max(0.5 * log_xc, @log2(1.001 - min_xc * min_xc));
        trim += @max(-4.0, 0.75 * log_xc);
        stereo_saving.* = @min(stereo_saving.* + 0.25, -0.5 * log_xc2);
    }
    // The spectrum's tilt.
    var diff: f32 = 0;
    for (0..channels) |c| {
        for (0..end - 1) |i| {
            diff += band_log_e[i + c * nb] * @as(f32, @floatFromInt(2 + 2 * @as(i32, @intCast(i)) - @as(i32, @intCast(end))));
        }
    }
    diff /= @floatFromInt(channels * (end - 1));
    trim -= @max(-2.0, @min(2.0, (diff + 1.0) / 6.0));
    trim -= 2 * tf_estimate;
    // Tonality rising towards the highs wants the bits there.
    if (tonality_slope) |slope| trim -= @max(-2.0, @min(2.0, 2.0 * (slope + 0.05)));
    const index: i32 = @intFromFloat(@floor(0.5 + trim));
    return @intCast(@max(0, @min(10, index)));
}

fn innerProduct(x: [*]const f32, y: [*]const f32, n: usize) f32 {
    var sum: f32 = 0;
    for (0..n) |i| sum += x[i] * y[i];
    return sum;
}

/// Dual stereo - left and right coded apart - when they cost less than
/// mid and side over the first 13 bands.
pub fn stereoAnalysis(x: [*]const f32, lm: u32, n0: usize) bool {
    const lms: u5 = @intCast(lm);
    var sum_lr: f32 = 1e-15;
    var sum_ms: f32 = 1e-15;
    for (0..13) |i| {
        var j = @as(usize, @intCast(e[i])) << lms;
        while (j < @as(usize, @intCast(e[i + 1])) << lms) : (j += 1) {
            const l = x[j];
            const r = x[n0 + j];
            const mid = l + r;
            const side = l - r;
            sum_lr += @abs(l) + @abs(r);
            sum_ms += @abs(mid) + @abs(side);
        }
    }
    sum_ms = 0.707107 * sum_ms;
    var thetas: i32 = 13;
    if (lm <= 1) thetas -= 8;
    const bins: i32 = @as(i32, e[13]) << (lms + 1);
    return @as(f32, @floatFromInt(bins + thetas)) * sum_ms > @as(f32, @floatFromInt(bins)) * sum_lr;
}

fn medianOf5(x: [*]const f32) f32 {
    var t0: f32 = undefined;
    var t1: f32 = undefined;
    var t3: f32 = undefined;
    var t4: f32 = undefined;
    const t2 = x[2];
    if (x[0] > x[1]) {
        t0 = x[1];
        t1 = x[0];
    } else {
        t0 = x[0];
        t1 = x[1];
    }
    if (x[3] > x[4]) {
        t3 = x[4];
        t4 = x[3];
    } else {
        t3 = x[3];
        t4 = x[4];
    }
    if (t0 > t3) {
        const a = t0;
        t0 = t3;
        t3 = a;
        const b = t1;
        t1 = t4;
        t4 = b;
    }
    if (t2 > t1) {
        if (t1 < t3) return @min(t2, t3);
        return @min(t4, t1);
    }
    if (t2 < t3) return @min(t1, t3);
    return @min(t2, t4);
}

fn medianOf3(x: [*]const f32) f32 {
    var t0: f32 = undefined;
    var t1: f32 = undefined;
    if (x[0] > x[1]) {
        t0 = x[1];
        t1 = x[0];
    } else {
        t0 = x[0];
        t1 = x[1];
    }
    const t2 = x[2];
    if (t1 < t2) return t1;
    if (t0 < t2) return t2;
    return t0;
}

/// What `dynalloc` finds.
pub const Dynalloc = struct {
    /// The loudest band's depth above the noise floor, in log2 units.
    max_depth: f32,
    /// The boosts' bits, in eighths.
    tot_boost: i32,
};

/// The bands' boosts into `offsets` (in eighths of a band's quanta, as
/// the bitstream counts them), each band's `importance` for the time-
/// frequency choice and its `spread_weight` for the spreading. A pure
/// `tone` raises its band's boost and its neighbours'.
pub fn dynalloc(band_log_e: *const [2 * nb]f32, band_log_e2: *const [2 * nb]f32, old_band_e: *const [2 * nb]f32, start: u32, end: u32, channels: u32, offsets: *[nb]i32, lsb_depth: i32, transient: bool, vbr: bool, constrained_vbr: bool, lm: u32, effective_bytes: i32, importance: *[nb]i32, spread_weight: *[nb]i32, leak_boost: ?*const [leak_bands]u8, tone: Tone) Dynalloc {
    var follower: [2 * nb]f32 = undefined;
    var noise_floor: [nb]f32 = undefined;
    var band_log_e3: [nb]f32 = undefined;
    var tot_boost: i32 = 0;
    offsets.* = @splat(0);
    var max_depth: f32 = -31.9;
    for (0..end) |i| {
        // The depth, the band's width and the pre-emphasis.
        const fi: f32 = @floatFromInt(i + 5);
        noise_floor[i] = 0.0625 * @as(f32, @floatFromInt(tables.log_n[i])) + 0.5 + @as(f32, @floatFromInt(9 - lsb_depth)) - tables.e_means[i] + 0.0062 * fi * fi;
    }
    for (0..channels) |c| {
        for (0..end) |i| max_depth = @max(max_depth, band_log_e[c * nb + i] - noise_floor[i]);
    }
    {
        // A simple masking model, so masked bands do not count for the
        // spreading.
        var mask: [nb]f32 = undefined;
        var sig: [nb]f32 = undefined;
        for (0..end) |i| mask[i] = band_log_e[i] - noise_floor[i];
        if (channels == 2) {
            for (0..end) |i| mask[i] = @max(mask[i], band_log_e[nb + i] - noise_floor[i]);
        }
        sig = mask;
        for (1..end) |i| mask[i] = @max(mask[i], mask[i - 1] - 2.0);
        var i: usize = end - 1;
        while (i > 0) {
            i -= 1;
            mask[i] = @max(mask[i], mask[i + 1] - 3.0);
        }
        for (0..end) |b| {
            const smr = sig[b] - @max(@max(0, max_depth - 12.0), mask[b]);
            const shift: i32 = @min(5, @max(0, -@as(i32, @intFromFloat(@floor(0.5 + smr)))));
            spread_weight[b] = @as(i32, 32) >> @intCast(shift);
        }
    }
    // From 24 kbit/s at 20 ms, 96 at 2.5 ms.
    if (effective_bytes >= 30 + 5 * @as(i32, @intCast(lm))) {
        var last: usize = 0;
        for (0..channels) |c| {
            @memcpy(band_log_e3[0..end], band_log_e2[c * nb ..][0..end]);
            if (lm == 0) {
                // A 2.5 ms frame's first bands are a single coefficient:
                // the frame before's taken too.
                for (0..@min(8, end)) |i| band_log_e3[i] = @max(band_log_e2[c * nb + i], old_band_e[c * nb + i]);
            }
            const f = follower[c * nb ..];
            f[0] = band_log_e3[0];
            for (1..end) |i| {
                // The last band 3 dB above the one before is the last
                // considered.
                if (band_log_e3[i] > band_log_e3[i - 1] + 0.5) last = i;
                f[i] = @min(f[i - 1] + 1.5, band_log_e3[i]);
            }
            var i: usize = last;
            while (i > 0) {
                i -= 1;
                f[i] = @min(f[i], @min(f[i + 1] + 2.0, band_log_e3[i]));
            }
            // A median filter, so one band alone does not trigger it.
            const offset: f32 = 1.0;
            for (2..end - 2) |b| f[b] = @max(f[b], medianOf5(@as([*]const f32, &band_log_e3) + b - 2) - offset);
            var tmp = medianOf3(&band_log_e3) - offset;
            f[0] = @max(f[0], tmp);
            f[1] = @max(f[1], tmp);
            tmp = medianOf3(@as([*]const f32, &band_log_e3) + end - 3) - offset;
            f[end - 2] = @max(f[end - 2], tmp);
            f[end - 1] = @max(f[end - 1], tmp);
            for (0..end) |b| f[b] = @max(f[b], noise_floor[b]);
        }
        if (channels == 2) {
            for (start..end) |i| {
                follower[nb + i] = @max(follower[nb + i], follower[i] - 4.0);
                follower[i] = @max(follower[i], follower[nb + i] - 4.0);
                follower[i] = 0.5 * (@max(0, band_log_e[i] - follower[i]) + @max(0, band_log_e[nb + i] - follower[nb + i]));
            }
        } else {
            for (start..end) |i| follower[i] = @max(0, band_log_e[i] - follower[i]);
        }
        for (start..end) |i| importance[i] = @intFromFloat(@floor(0.5 + 13 * @exp2(@min(follower[i], 4.0))));
        if ((!vbr or constrained_vbr) and !transient) {
            for (start..end) |i| follower[i] = 0.5 * follower[i];
        }
        for (start..end) |i| {
            if (i < 8) follower[i] *= 2;
            if (i >= 12) follower[i] = 0.5 * follower[i];
        }
        // A tone needs more than its level above the follower says: its
        // band and those up to three bins away, the nearest the most.
        if (tone.toneishness > 0.98) {
            const bin: i32 = @intFromFloat(@floor(0.5 + @as(f64, tone.freq) * 120.0 / 3.141592653589793));
            for (start..end) |i| {
                const low: i32 = e[i];
                const high: i32 = e[i + 1];
                if (bin >= low and bin <= high) follower[i] += 2.0;
                if (bin >= low - 1 and bin <= high + 1) follower[i] += 1.0;
                if (bin >= low - 2 and bin <= high + 2) follower[i] += 1.0;
                if (bin >= low - 3 and bin <= high + 3) follower[i] += 0.5;
            }
            // Above the bands coded: the last two.
            if (bin >= e[end]) {
                follower[end - 1] += 2.0;
                follower[end - 2] += 1.0;
            }
        }
        // The bands the signal analysis finds leaking into their
        // neighbours, or drowned by them, in 64ths of a step.
        if (leak_boost) |leak| {
            for (start..@min(leak_bands, end)) |i| follower[i] += (1.0 / 64.0) * @as(f32, @floatFromInt(leak[i]));
        }
        for (start..end) |i| {
            follower[i] = @min(follower[i], 4.0);
            const width: i32 = @as(i32, @intCast(channels)) * (e[i + 1] - e[i]) << @intCast(lm);
            var boost: i32 = undefined;
            var boost_bits: i32 = undefined;
            if (width < 6) {
                boost = @intFromFloat(follower[i]);
                boost_bits = boost * width << bitres;
            } else if (width > 48) {
                boost = @intFromFloat(follower[i] * 8);
                boost_bits = @divTrunc(boost * width << bitres, 8);
            } else {
                boost = @intFromFloat(follower[i] * @as(f32, @floatFromInt(width)) / 6);
                boost_bits = boost * 6 << bitres;
            }
            if ((!vbr or (constrained_vbr and !transient)) and (tot_boost + boost_bits) >> bitres >> 3 > @divTrunc(2 * effective_bytes, 3)) {
                const cap: i32 = (@divTrunc(2 * effective_bytes, 3)) << bitres << 3;
                offsets[i] = cap - tot_boost;
                tot_boost = cap;
                break;
            }
            offsets[i] = boost;
            tot_boost += boost_bits;
        }
    } else {
        for (start..end) |i| importance[i] = 13;
    }
    return .{ .max_depth = max_depth, .tot_boost = tot_boost };
}
