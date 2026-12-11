// SPDX-License-Identifier: MIT
//! A band's shape (RFC 6716 4.3.4): K pulses over its N coefficients,
//! the vector's index read as one uint below V(N,K) and unfolded
//! dimension by dimension (the CWRS enumeration), scaled to unit energy,
//! then spread by rotations so few pulses do not sound tonal.
//!
//! **Encoding** (`quant`) turns the shape the other way first, then looks
//! for the K pulses closest to it in angle: a first guess by projecting it
//! onto the pyramid of K - with K + 0.8 so it never takes too many - and
//! the rest one at a time where each raises the correlation over the
//! length the most. The vector's index (`fold`) is the sum of the counts
//! of the vectors before it, dimension by dimension from the last.
//!
//! `stereoItheta` is the angle between two halves of a band, or between a
//! stereo band's mid and side, that the split in celt_bands.zig codes.

const tables = @import("celt_tables.zig");
const range = @import("range.zig");
const Range = range.Range;
const RangeEncoder = range.RangeEncoder;

pub const spread_none = 0;
pub const spread_light = 1;
pub const spread_normal = 2;
pub const spread_aggressive = 3;

/// U(a, b) for a no larger than b, from the stored row a.
inline fn row(a: u32, b: u32) u32 {
    return tables.pvq_u[tables.pvq_rows[a] + b];
}

/// The pulse vector of index `index` among those of `n` dimensions and
/// `k` pulses into `y`; the sum of its squares.
fn unfold(n_in: u32, k_in: u32, index: u32, y: []i32) f32 {
    var n = n_in;
    var k = k_in;
    var i = index;
    var yy: i32 = 0;
    var at: usize = 0;
    while (n > 2) : (n -= 1) {
        var val: i32 = undefined;
        if (k >= n) {
            // Many pulses: how many in this dimension, and their sign.
            var p = row(n, k + 1);
            const s: i32 = if (i >= p) -1 else 0;
            if (s != 0) i -= p;
            const k0 = k;
            const q = row(n, n);
            if (q > i) {
                k = n;
                while (true) {
                    k -= 1;
                    p = row(k, n);
                    if (p <= i) break;
                }
            } else {
                p = row(n, k);
                while (p > i) {
                    k -= 1;
                    p = row(n, k);
                }
            }
            i -= p;
            val = (@as(i32, @intCast(k0 - k)) + s) ^ s;
        } else {
            // Many dimensions: whether this one has any pulse at all.
            var p = row(k, n);
            const q = row(k + 1, n);
            if (p <= i and i < q) {
                i -= p;
                val = 0;
            } else {
                const s: i32 = if (i >= q) -1 else 0;
                if (s != 0) i -= q;
                const k0 = k;
                while (true) {
                    k -= 1;
                    p = row(k, n);
                    if (p <= i) break;
                }
                i -= p;
                val = (@as(i32, @intCast(k0 - k)) + s) ^ s;
            }
        }
        y[at] = val;
        at += 1;
        yy += val * val;
    }
    // Two dimensions left.
    const p = 2 * k + 1;
    const s: i32 = if (i >= p) -1 else 0;
    if (s != 0) i -= p;
    const k0 = k;
    k = (i + 1) >> 1;
    if (k != 0) i -= 2 * k - 1;
    var val = (@as(i32, @intCast(k0 - k)) + s) ^ s;
    y[at] = val;
    yy += val * val;
    // And the last.
    const s1: i32 = -@as(i32, @intCast(i));
    val = (@as(i32, @intCast(k)) + s1) ^ s1;
    y[at + 1] = val;
    yy += val * val;
    return @floatFromInt(yy);
}

/// A band of `n` coefficients with `k` pulses decoded into `x`, its
/// energy `gain` squared, spread; which of its `b` blocks have a pulse.
pub fn unquant(x: []f32, n: u32, k: u32, spread: u32, b: u32, dec: *Range, gain: f32) u32 {
    var iy: [176]i32 = undefined;
    const ryy = unfold(n, k, dec.uint(tables.pvqV(n, k)), iy[0..n]);
    const g = gain / @sqrt(ryy);
    for (0..n) |i| x[i] = g * @as(f32, @floatFromInt(iy[i]));
    rotate(x, n, -1, b, k, spread);
    return collapseMask(iy[0..n], b);
}

/// The index of the pulse vector `y` of `n` dimensions among those of as
/// many pulses: what `unfold` takes.
fn fold(n: u32, y: []const i32) u32 {
    var j = n - 1;
    var index: u32 = @intFromBool(y[j] < 0);
    var k: u32 = @abs(y[j]);
    while (true) {
        j -= 1;
        index +%= tables.pvqU(n - j, k);
        k += @abs(y[j]);
        if (y[j] < 0) index +%= tables.pvqU(n - j, k + 1);
        if (j == 0) break;
    }
    return index;
}

/// Room the pulse search works in, for a band of up to 176 coefficients:
/// kept off the stack.
pub const SearchScratch = struct {
    y: [176]f32,
    iy: [176]i32,
    negative: [176]bool,
};

/// The `k` pulses over `n` coefficients nearest in angle to `x` (which it
/// takes the signs out of) into `scratch.iy`; the sum of their squares.
fn search(x: []f32, n: u32, k: u32, scratch: *SearchScratch) f32 {
    const y = &scratch.y;
    const iy = &scratch.iy;
    const negative = &scratch.negative;
    for (0..n) |j| {
        negative[j] = x[j] < 0;
        x[j] = @abs(x[j]);
        iy[j] = 0;
        y[j] = 0;
    }
    var xy: f32 = 0;
    var yy: f32 = 0;
    var pulses_left: i32 = @intCast(k);
    if (k > n >> 1) {
        // A first guess: the shape projected onto the pyramid.
        var sum: f32 = 0;
        for (0..n) |j| sum += x[j];
        if (!(sum > 1e-15 and sum < 64)) {
            // Nothing there, or something wrong: one pulse at the start.
            x[0] = 1.0;
            for (1..n) |j| x[j] = 0;
            sum = 1.0;
        }
        const rcp = (@as(f32, @floatFromInt(k)) + 0.8) * (1.0 / sum);
        for (0..n) |j| {
            iy[j] = @intFromFloat(@floor(rcp * x[j]));
            y[j] = @floatFromInt(iy[j]);
            yy += y[j] * y[j];
            xy += x[j] * y[j];
            y[j] *= 2;
            pulses_left -= iy[j];
        }
    }
    if (pulses_left > @as(i32, @intCast(n)) + 3) {
        const tmp: f32 = @floatFromInt(pulses_left);
        yy += tmp * tmp;
        yy += tmp * y[0];
        iy[0] += pulses_left;
        pulses_left = 0;
    }
    var left: i32 = 0;
    while (left < pulses_left) : (left += 1) {
        // The pulse where it raises xy/sqrt(yy) the most; y holds twice
        // each count, so (y + 1)^2 - y^2 is yy + 1 + y[j].
        yy += 1;
        var best_id: usize = 0;
        var rxy = xy + x[0];
        var best_num = rxy * rxy;
        var best_den = yy + y[0];
        for (1..n) |j| {
            rxy = xy + x[j];
            const ryy = yy + y[j];
            const num = rxy * rxy;
            if (best_den * num > ryy * best_num) {
                best_den = ryy;
                best_num = num;
                best_id = j;
            }
        }
        xy += x[best_id];
        yy += y[best_id];
        y[best_id] += 2;
        iy[best_id] += 1;
    }
    for (0..n) |j| {
        if (negative[j]) iy[j] = -iy[j];
    }
    return yy;
}

/// A band of `n` coefficients coded with `k` pulses: turned, searched,
/// its index written. With `resynth` `x` becomes what the decoder will
/// make of it. Which of its `b` blocks have a pulse.
pub fn quant(x: []f32, n: u32, k: u32, spread: u32, b: u32, enc: *RangeEncoder, gain: f32, resynth: bool, scratch: *SearchScratch) u32 {
    rotate(x, n, 1, b, k, spread);
    const yy = search(x, n, k, scratch);
    const iy = scratch.iy[0..n];
    enc.uint(fold(n, iy), tables.pvqV(n, k));
    if (resynth) {
        const g = gain / @sqrt(yy);
        for (0..n) |i| x[i] = g * @as(f32, @floatFromInt(iy[i]));
        rotate(x, n, -1, b, k, spread);
    }
    return collapseMask(iy, b);
}

/// atan2(y, x) within 1e-4 or so, 0 near the origin.
fn atan2(y: f32, x: f32) f32 {
    const ca: f32 = 0.43157974;
    const cb: f32 = 0.67848403;
    const cc: f32 = 0.08595542;
    const ce: f32 = 3.14159265 / 2.0;
    const x2 = x * x;
    const y2 = y * y;
    if (x2 + y2 < 1e-18) return 0;
    if (x2 < y2) {
        const den = (y2 + cb * x2) * (y2 + cc * x2);
        return -x * y * (y2 + ca * x2) / den + (if (y < 0) -ce else ce);
    }
    const den = (x2 + cb * y2) * (x2 + cc * y2);
    return x * y * (x2 + ca * y2) / den + (if (y < 0) -ce else ce) - (if (x * y < 0) -ce else ce);
}

/// The angle between `x` and `y` - or, `stereo`, between their mid and
/// side - in Q14 of a quarter turn: 0 all x (mid), 16384 all y (side).
pub fn stereoItheta(x: [*]const f32, y: [*]const f32, stereo: bool, n: usize) i32 {
    var e_mid: f32 = 1e-15;
    var e_side: f32 = 1e-15;
    if (stereo) {
        for (0..n) |i| {
            const m = x[i] + y[i];
            const s = x[i] - y[i];
            e_mid += m * m;
            e_side += s * s;
        }
    } else {
        for (0..n) |i| {
            e_mid += x[i] * x[i];
            e_side += y[i] * y[i];
        }
    }
    const mid = @sqrt(e_mid);
    const side = @sqrt(e_side);
    return @intFromFloat(@floor(0.5 + 16384.0 * 0.63662 * atan2(side, mid)));
}

/// Which of `b` blocks of the vector have a pulse: a bit each.
fn collapseMask(iy: []const i32, b: u32) u32 {
    if (b <= 1) return 1;
    const n0 = iy.len / b;
    var mask: u32 = 0;
    for (0..b) |i| {
        var any: i32 = 0;
        for (0..n0) |j| any |= iy[i * n0 + j];
        if (any != 0) mask |= @as(u32, 1) << @intCast(i);
    }
    return mask;
}

/// The vector scaled to the energy `gain` squared.
pub fn renormalise(x: []f32, gain: f32) void {
    var e: f32 = 1e-15;
    for (x) |v| e += v * v;
    const g = gain / @sqrt(e);
    for (x) |*v| v.* *= g;
}

fn rotateOnce(x: []f32, stride: usize, c: f32, s: f32) void {
    const len = x.len;
    const ms = -s;
    var i: usize = 0;
    while (i + stride < len) : (i += 1) {
        const x1 = x[i];
        const x2 = x[i + stride];
        x[i + stride] = c * x2 + s * x1;
        x[i] = c * x1 + ms * x2;
    }
    if (len < 2 * stride + 1) return;
    var j: isize = @as(isize, @intCast(len)) - 2 * @as(isize, @intCast(stride)) - 1;
    while (j >= 0) : (j -= 1) {
        const at: usize = @intCast(j);
        const x1 = x[at];
        const x2 = x[at + stride];
        x[at + stride] = c * x2 + s * x1;
        x[at] = c * x1 + ms * x2;
    }
}

/// The spreading rotation, `dir` -1 undoing what the encoder did, over
/// each of `stride` blocks.
pub fn rotate(x: []f32, len_all: u32, dir: i32, stride: u32, k: u32, spread: u32) void {
    const factors = [3]u32{ 15, 10, 5 };
    if (2 * k >= len_all or spread == spread_none) return;
    const factor = factors[spread - 1];
    const gain = @as(f32, @floatFromInt(len_all)) / @as(f32, @floatFromInt(len_all + factor * k));
    const theta = 0.5 * (gain * gain);
    const half_pi: f32 = 0.5 * 3.141592653;
    const c: f32 = @cos(half_pi * theta);
    const s: f32 = @cos(half_pi * (1.0 - theta));
    var stride2: u32 = 0;
    if (len_all >= 8 * stride) {
        stride2 = 1;
        while ((stride2 * stride2 + stride2) * stride + (stride >> 2) < len_all) stride2 += 1;
    }
    const len = len_all / stride;
    for (0..stride) |i| {
        const block = x[i * len ..][0..len];
        if (dir < 0) {
            if (stride2 != 0) rotateOnce(block, stride2, s, c);
            rotateOnce(block, 1, c, s);
        } else {
            rotateOnce(block, 1, c, -s);
            if (stride2 != 0) rotateOnce(block, stride2, s, -c);
        }
    }
}
