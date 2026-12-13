// SPDX-License-Identifier: MIT
//! A signal's pitch period, as CELT's loss concealment and its encoder's
//! pitch pre-filter find it.
//!
//! **Downsampling**: the channels summed at half the rate through a
//! [1 2 1]/4 filter, then whitened by a 4th order LPC fitted to them (with
//! a little noise floor and lag window) and a zero at 0.8, so the
//! formants do not pass for a pitch.
//!
//! **The search** correlates a stretch of that with the signal before it,
//! first at a quarter of the rate over every lag, then at half the rate
//! near the two best, the score of a lag its correlation squared over the
//! energy it is measured against; a parabola's lean through the best and
//! its neighbours moves it half a step.
//!
//! **Doubling** (`removeDoubling`): a period found may be a multiple of
//! the true one, so each fraction T/k - checked against a second multiple
//! of it - takes its place when its gain is near enough the period's, more
//! readily near the period of the frame before. The gain returned is the
//! normalised correlation at the period chosen.

/// Room the search works in: the signals at a quarter of the rate, the
/// correlations, the energies a lag at a time - for up to 2048 samples
/// searched over 1024 lags.
pub const Scratch = extern struct {
    x_lp4: [332]f32,
    y_lp4: [512]f32,
    xcorr: [512]f32,
    yy_lookup: [513]f32,
};

pub fn innerProduct(x: [*]const f32, y: [*]const f32, n: usize) f32 {
    var sum: f32 = 0;
    for (0..n) |i| sum += x[i] * y[i];
    return sum;
}

/// The autocorrelation of `x` up to `lag`.
pub fn autocorr(x: []const f32, ac: []f32, lag: usize) void {
    const n = x.len;
    for (0..lag + 1) |k| {
        var d: f32 = 0;
        for (k..n) |i| d += x[i] * x[i - k];
        ac[k] = d;
    }
}

/// LPC coefficients from an autocorrelation (Levinson-Durbin), stopping
/// at 30 dB of prediction gain.
pub fn lpcFromAutocorr(lpc: []f32, ac: []const f32) void {
    const p = lpc.len;
    @memset(lpc, 0);
    var err = ac[0];
    if (ac[0] <= 1e-10) return;
    for (0..p) |i| {
        var rr: f32 = 0;
        for (0..i) |j| rr += lpc[j] * ac[i - j];
        rr += ac[i + 1];
        const r = -rr / err;
        lpc[i] = r;
        for (0..(i + 1) >> 1) |j| {
            const tmp1 = lpc[j];
            const tmp2 = lpc[i - 1 - j];
            lpc[j] = tmp1 + r * tmp2;
            lpc[i - 1 - j] = tmp2 + r * tmp1;
        }
        err = err - r * r * err;
        if (err <= 0.001 * ac[0]) break;
    }
}

/// The `len` samples of each channel in `channels` at half the rate,
/// summed and whitened, into `x_lp` (len/2).
pub fn downsample(channels: []const [*]const f32, x_lp: [*]f32, len: usize) void {
    const half = len >> 1;
    for (channels, 0..) |x, c| {
        for (1..half) |i| {
            const v = 0.25 * x[2 * i - 1] + 0.25 * x[2 * i + 1] + 0.5 * x[2 * i];
            if (c == 0) x_lp[i] = v else x_lp[i] += v;
        }
        const v0 = 0.25 * x[1] + 0.5 * x[0];
        if (c == 0) x_lp[0] = v0 else x_lp[0] += v0;
    }
    var ac: [5]f32 = undefined;
    autocorr(x_lp[0..half], &ac, 4);
    ac[0] *= 1.0001;
    for (1..5) |i| {
        const fi: f32 = @floatFromInt(i);
        ac[i] -= ac[i] * (0.008 * fi) * (0.008 * fi);
    }
    var lpc: [4]f32 = undefined;
    lpcFromAutocorr(&lpc, &ac);
    var tmp: f32 = 1.0;
    for (0..4) |i| {
        tmp *= 0.9;
        lpc[i] *= tmp;
    }
    const c1: f32 = 0.8;
    const lpc2 = [5]f32{ lpc[0] + 0.8, lpc[1] + c1 * lpc[0], lpc[2] + c1 * lpc[1], lpc[3] + c1 * lpc[2], c1 * lpc[3] };
    var mem = [5]f32{ 0, 0, 0, 0, 0 };
    for (0..half) |i| {
        const sum = x_lp[i] + lpc2[0] * mem[0] + lpc2[1] * mem[1] + lpc2[2] * mem[2] + lpc2[3] * mem[3] + lpc2[4] * mem[4];
        mem[4] = mem[3];
        mem[3] = mem[2];
        mem[2] = mem[1];
        mem[1] = mem[0];
        mem[0] = x_lp[i];
        x_lp[i] = sum;
    }
}

fn findBestPitch(xcorr: [*]const f32, y: [*]const f32, len: usize, max_pitch: usize, best_pitch: *[2]i32) void {
    var syy: f32 = 1;
    var best_num = [2]f32{ -1, -1 };
    var best_den = [2]f32{ 0, 0 };
    best_pitch.* = .{ 0, 1 };
    for (0..len) |j| syy += y[j] * y[j];
    for (0..max_pitch) |i| {
        if (xcorr[i] > 0) {
            var xcorr16 = xcorr[i];
            xcorr16 *= 1e-12;
            const num = xcorr16 * xcorr16;
            if (num * best_den[1] > best_num[1] * syy) {
                if (num * best_den[0] > best_num[0] * syy) {
                    best_num[1] = best_num[0];
                    best_den[1] = best_den[0];
                    best_pitch[1] = best_pitch[0];
                    best_num[0] = num;
                    best_den[0] = syy;
                    best_pitch[0] = @intCast(i);
                } else {
                    best_num[1] = num;
                    best_den[1] = syy;
                    best_pitch[1] = @intCast(i);
                }
            }
        }
        syy += y[i + len] * y[i + len] - y[i] * y[i];
        syy = @max(1, syy);
    }
}

/// The lag, in samples at half the rate, at which `len` samples of `x_lp`
/// best match `y` (which reaches `max_pitch` further).
pub fn search(x_lp: [*]const f32, y: [*]const f32, len: usize, max_pitch: usize, scratch: *Scratch) i32 {
    const lag = len + max_pitch;
    const x_lp4 = &scratch.x_lp4;
    const y_lp4 = &scratch.y_lp4;
    const xcorr = &scratch.xcorr;
    for (0..len >> 2) |j| x_lp4[j] = x_lp[2 * j];
    for (0..lag >> 2) |j| y_lp4[j] = y[2 * j];
    // Coarse, at a quarter of the rate.
    for (0..max_pitch >> 2) |i| xcorr[i] = innerProduct(x_lp4, @as([*]const f32, y_lp4) + i, len >> 2);
    var best_pitch = [2]i32{ 0, 0 };
    findBestPitch(xcorr, y_lp4, len >> 2, max_pitch >> 2, &best_pitch);
    // Finer, at half, near the two best.
    for (0..max_pitch >> 1) |i| {
        xcorr[i] = 0;
        const ii: i32 = @intCast(i);
        if (@abs(ii - 2 * best_pitch[0]) > 2 and @abs(ii - 2 * best_pitch[1]) > 2) continue;
        const sum = innerProduct(x_lp, y + i, len >> 1);
        xcorr[i] = @max(-1, sum);
    }
    findBestPitch(xcorr, y, len >> 1, max_pitch >> 1, &best_pitch);
    var offset: i32 = 0;
    if (best_pitch[0] > 0 and best_pitch[0] < @as(i32, @intCast(max_pitch >> 1)) - 1) {
        const bp: usize = @intCast(best_pitch[0]);
        const a = xcorr[bp - 1];
        const b = xcorr[bp];
        const c = xcorr[bp + 1];
        if ((c - a) > 0.7 * (b - a)) {
            offset = 1;
        } else if ((a - c) > 0.7 * (b - c)) {
            offset = -1;
        }
    }
    return 2 * best_pitch[0] - offset;
}

fn pitchGain(xy: f32, xx: f32, yy: f32) f32 {
    return xy / @sqrt(1 + xx * yy);
}

const second_check = [16]u32{ 0, 0, 3, 2, 3, 2, 5, 2, 3, 2, 3, 2, 5, 2, 3, 2 };

/// The period `t0` (at the full rate) replaced by the fraction of it
/// that is the true period, if one is; `x` the signal at half the rate,
/// `max_period` before the `n` samples measured. The gain at the period
/// chosen, no more than the correlation's.
pub fn removeDoubling(x_in: [*]const f32, max_period_in: u32, min_period_in: u32, n_in: u32, t0: *i32, prev_period_in: i32, prev_gain: f32, scratch: *Scratch) f32 {
    const min_period0: i32 = @intCast(min_period_in);
    const max_period = max_period_in / 2;
    const min_period = min_period_in / 2;
    t0.* = @divTrunc(t0.*, 2);
    const prev_period = @divTrunc(prev_period_in, 2);
    const n = n_in / 2;
    const x = x_in + max_period;
    if (t0.* >= @as(i32, @intCast(max_period))) t0.* = @as(i32, @intCast(max_period)) - 1;
    const period0: u32 = @intCast(t0.*);
    var period = period0;
    const yy_lookup = &scratch.yy_lookup;
    const xx = innerProduct(x, x, n);
    var xy = innerProduct(x, x - period0, n);
    yy_lookup[0] = xx;
    var yy = xx;
    // The energies of the lags: the stretch slid back a sample at a time,
    // its end reaching back before its own start.
    const x_end = x + n;
    for (1..max_period + 1) |i| {
        yy = yy + (x - i)[0] * (x - i)[0] - (x_end - i)[0] * (x_end - i)[0];
        yy_lookup[i] = @max(0, yy);
    }
    yy = yy_lookup[period0];
    var best_xy = xy;
    var best_yy = yy;
    const g0 = pitchGain(xy, xx, yy);
    var g = g0;
    // Any period at T/k.
    var k: u32 = 2;
    while (k <= 15) : (k += 1) {
        const t1 = (2 * period0 + k) / (2 * k);
        if (t1 < min_period) break;
        // Another strong correlation at a second multiple.
        var t1b: u32 = undefined;
        if (k == 2) {
            t1b = if (t1 + period0 > max_period) period0 else period0 + t1;
        } else {
            t1b = (2 * second_check[k] * period0 + k) / (2 * k);
        }
        xy = 0.5 * (innerProduct(x, x - t1, n) + innerProduct(x, x - t1b, n));
        yy = 0.5 * (yy_lookup[t1] + yy_lookup[t1b]);
        const g1 = pitchGain(xy, xx, yy);
        const distance = @abs(@as(i32, @intCast(t1)) - prev_period);
        var cont: f32 = 0;
        if (distance <= 1) {
            cont = prev_gain;
        } else if (distance <= 2 and 5 * k * k < period0) {
            cont = 0.5 * prev_gain;
        }
        var thresh = @max(0.3, 0.7 * g0 - cont);
        // Very short periods are held to more: short-term correlation
        // passes for them.
        if (t1 < 3 * min_period) {
            thresh = @max(0.4, 0.85 * g0 - cont);
        } else if (t1 < 2 * min_period) {
            thresh = @max(0.5, 0.9 * g0 - cont);
        }
        if (g1 > thresh) {
            best_xy = xy;
            best_yy = yy;
            period = t1;
            g = g1;
        }
    }
    best_xy = @max(0, best_xy);
    var pg: f32 = if (best_yy <= best_xy) 1.0 else best_xy / (best_yy + 1);
    var xcorr: [3]f32 = undefined;
    for (0..3) |j| xcorr[j] = innerProduct(x, x - (period + j - 1), n);
    var offset: i32 = 0;
    if ((xcorr[2] - xcorr[0]) > 0.7 * (xcorr[1] - xcorr[0])) {
        offset = 1;
    } else if ((xcorr[0] - xcorr[2]) > 0.7 * (xcorr[1] - xcorr[2])) {
        offset = -1;
    }
    if (pg > g) pg = g;
    t0.* = 2 * @as(i32, @intCast(period)) + offset;
    if (t0.* < min_period0) t0.* = min_period0;
    return pg;
}
