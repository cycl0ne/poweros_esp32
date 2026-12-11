// SPDX-License-Identifier: MIT
//! Rate control: the qindex of each frame.
//!
//! **A constant qindex** codes every frame at the qindex asked for.
//!
//! **An average bit rate** aims at `bit_rate` bits a second over the
//! stream, through a decoder's buffer of `buffer` bits: filled at the bit
//! rate, a frame's bits taken out of it when the frame is due. It must
//! never run dry - a frame's bits not all there when it is due - and
//! should never be full while bits are still coming. It starts nine
//! tenths full.
//!
//! **The model.** A frame of kind k (key or inter) takes
//! `coeff[k] * complexity / step(qindex)` bits: `complexity` is the SATD
//! of the frame's cheapest simple prediction, which the encoder measures
//! before it codes it (encoder.zig's `measure`), `step` the quantiser's
//! step in samples, the AC quantiser of the qindex over 8 (a level is
//! about 8 times an orthonormal coefficient over it), and `coeff[k]` is
//! learned from each frame of the kind coded, a running mean.
//!
//! **A frame's qindex.** The step inter frames are coded at follows from
//! one key frame interval's budget: `gop` frames' bits, the key frame's
//! at a step `key_ratio` finer (it is the reference of all the others)
//! and the inter frames' at that step. The inter frames' complexity is a
//! running mean, so that the step follows a stretch of the film rather
//! than each frame, and a frame's own complexity moves it only as far as
//! `complexity_weight` says. Then:
//! - what was spent beyond the bit rate so far is made up over the next
//!   two seconds, the step scaled by up to two either way;
//! - an inter frame's step moves at most `most_change` times from the
//!   last one's;
//! - the buffer comes first: no frame is expected to leave less than a
//!   tenth of it, and none so little that it would be full.
//!
//! A frame that takes more than the buffer holds all the same is coded
//! again (`fits`, `coarser`), and the buffer never runs dry. Bits stop
//! coming while it is full. A frame's bits are its tile's and a guess at
//! its headers', made right once they are written (`recount`).

const tables = @import("../tables.zig");

/// How the qindex is chosen.
pub const Mode = enum {
    /// Every frame at the qindex given.
    constant_q,
    /// An average bit rate, within a buffer.
    average,
};

/// What the control is set up with.
pub const Settings = struct {
    mode: Mode = .constant_q,
    /// The qindex of a constant qindex, and the first frame's under an
    /// average.
    qindex: i32 = 100,
    /// Bits a second, and the buffer's size in bits.
    bit_rate: f64 = 0,
    buffer: f64 = 0,
    /// Frames a second, and frames from one key frame to the next.
    rate: f64 = 25,
    gop: u32 = 250,
    /// The qindexes an average keeps to.
    qindex_min: i32 = 1,
    qindex_max: i32 = 255,
};

/// The kinds of frame the model tells apart.
pub const Kind = enum(u1) { key = 0, inter = 1 };

/// A key frame's step against an inter frame's.
const key_ratio: f64 = 1.4142135623730951;
/// How far an inter frame's own complexity moves its step from the
/// running mean's: 0 not at all (constant quality), 1 wholly (constant
/// bits).
const complexity_weight: f64 = 0.4;
/// How much a new frame weighs in the running means.
const learn: f64 = 0.5;
const blur: f64 = 0.2;
/// The most an inter frame's step moves from the last one's, as a
/// factor, but for the buffer.
const most_change: f64 = 1.4142135623730951;
/// What the model starts from, bits times step over complexity: a first
/// guess, which the first frame of each kind replaces.
const first_coeff = [2]f64{ 1.0, 0.8 };
/// An inter frame's complexity against a key frame's, before any inter
/// frame was measured.
const first_inter_share: f64 = 0.3;
/// A complexity of nothing is still some bits: a floor per 8x8.
const least_complexity: f64 = 16;

/// The quantiser's step of a qindex, in samples.
pub fn step(qindex: i32) f64 {
    const q = tables.ac_qlookup[0][@intCast(@max(0, @min(255, qindex)))];
    return @as(f64, @floatFromInt(q)) / 8.0;
}

/// The qindex whose step is nearest `wanted`.
pub fn qindexOf(wanted: f64) i32 {
    var best: i32 = 0;
    var best_gap: f64 = @abs(@log2(step(0) / wanted));
    var qindex: i32 = 1;
    while (qindex < 256) : (qindex += 1) {
        const gap = @abs(@log2(step(qindex) / wanted));
        if (gap < best_gap) {
            best = qindex;
            best_gap = gap;
        }
    }
    return best;
}

pub const Control = struct {
    settings: Settings,
    /// The bits of a frame at the bit rate.
    frame_bits: f64 = 0,
    /// The buffer's bits when the next frame is due; the least it was
    /// left with after a frame, and the most it would have held had the
    /// bits gone on coming.
    fill: f64 = 0,
    least_fill: f64 = 0,
    most_fill: f64 = 0,
    coeff: [2]f64 = first_coeff,
    learned: [2]bool = .{ false, false },
    /// The inter frames' complexity, a running mean, and whether one was
    /// measured.
    complexity_inter: f64 = 0,
    measured_inter: bool = false,
    /// The last inter frame's step.
    last_step_inter: f64 = 0,
    have_inter: bool = false,
    /// Bits spent, and bits the bit rate gave, so far.
    spent: f64 = 0,
    wanted: f64 = 0,

    // The frame being coded.
    kind: Kind = .key,
    qindex: i32 = 100,
    complexity: f64 = 0,

    pub fn init(settings: Settings) Control {
        var control: Control = .{ .settings = settings, .qindex = settings.qindex };
        if (settings.mode == .average) {
            control.frame_bits = settings.bit_rate / settings.rate;
            control.fill = settings.buffer * 0.9;
            control.least_fill = control.fill;
            control.most_fill = control.fill;
        }
        return control;
    }

    /// The qindex of a frame of `kind` and `complexity` (the SATD sum of
    /// its `blocks` 8x8 blocks).
    pub fn frame(control: *Control, kind: Kind, complexity: u64, blocks: u32) i32 {
        control.kind = kind;
        control.complexity = @as(f64, @floatFromInt(complexity)) + least_complexity * @as(f64, @floatFromInt(blocks));
        if (control.settings.mode == .constant_q) {
            control.qindex = control.settings.qindex;
            return control.qindex;
        }
        const settings = &control.settings;
        if (kind == .inter) {
            control.complexity_inter = if (control.measured_inter) control.complexity_inter * (1 - blur) + control.complexity * blur else control.complexity;
            control.measured_inter = true;
        }
        // The interval's budget gives the inter frames' step.
        const gop: f64 = @floatFromInt(@max(1, settings.gop));
        const complexity_key = if (kind == .key) control.complexity else control.complexity_inter / first_inter_share;
        const complexity_inter = if (control.measured_inter) control.complexity_inter else control.complexity * first_inter_share;
        const gop_bits = gop * control.frame_bits;
        var wanted = (control.coeff[0] * complexity_key * key_ratio + (gop - 1) * control.coeff[1] * complexity_inter) / gop_bits;
        if (kind == .key) {
            wanted /= key_ratio;
        } else {
            wanted *= pow(control.complexity / complexity_inter, complexity_weight);
        }
        // What was spent beyond the rate, made up over two seconds.
        const over = (control.spent - control.wanted) / (2 * settings.bit_rate);
        wanted *= @max(0.5, @min(2.0, 1 + over));
        if (kind == .inter and control.have_inter) wanted = @max(control.last_step_inter / most_change, @min(control.last_step_inter * most_change, wanted));
        // The buffer: neither dry nor full.
        const coeff = control.coeff[@intFromEnum(kind)];
        const most_bits = control.fill - 0.1 * settings.buffer;
        const least_bits = control.fill + control.frame_bits - 0.95 * settings.buffer;
        const bits = coeff * control.complexity / wanted;
        if (bits > most_bits) wanted = coeff * control.complexity / @max(most_bits, control.frame_bits * 0.1);
        if (bits < least_bits) wanted = @min(wanted, coeff * control.complexity / least_bits);
        control.qindex = @max(settings.qindex_min, @min(settings.qindex_max, qindexOf(wanted)));
        return control.qindex;
    }

    /// Whether the buffer holds a frame of `bits` when it is due.
    pub fn fits(control: *const Control, bits: u64) bool {
        return control.settings.mode == .constant_q or @as(f64, @floatFromInt(bits)) <= control.fill;
    }

    /// The frame just coded does not fit: its qindex made coarser - its
    /// step half again - for coding it again; false when it is at the
    /// coarsest already.
    pub fn coarser(control: *Control) bool {
        const settings = &control.settings;
        if (settings.mode == .constant_q or control.qindex >= settings.qindex_max) return false;
        const next = @max(control.qindex + 1, qindexOf(step(control.qindex) * 1.5));
        control.qindex = @min(settings.qindex_max, next);
        return true;
    }

    /// The frame coded: `bits` of it. The model learns from it and the
    /// buffer follows it.
    pub fn coded(control: *Control, bits: u64) void {
        const taken: f64 = @floatFromInt(bits);
        if (control.settings.mode == .constant_q) return;
        const index = @intFromEnum(control.kind);
        const frame_step = step(control.qindex);
        const coeff = taken * frame_step / control.complexity;
        control.coeff[index] = if (control.learned[index]) control.coeff[index] * (1 - learn) + coeff * learn else coeff;
        control.learned[index] = true;
        if (control.kind == .inter) {
            control.last_step_inter = frame_step;
            control.have_inter = true;
        }
        control.spent += taken;
        control.wanted += control.frame_bits;
        control.fill -= taken;
        control.least_fill = @min(control.least_fill, control.fill);
        control.fill += control.frame_bits;
        control.most_fill = @max(control.most_fill, control.fill);
        // Bits stop coming while the buffer is full.
        control.fill = @min(control.fill, control.settings.buffer);
    }

    /// The frame just coded took `extra` bits more than `coded` was told
    /// (fewer where negative): spent, and out of the buffer.
    pub fn recount(control: *Control, extra: f64) void {
        if (control.settings.mode == .constant_q) return;
        control.spent += extra;
        control.fill -= extra;
        control.least_fill = @min(control.least_fill, control.fill);
        control.fill = @min(control.fill, control.settings.buffer);
    }
};

/// `base` to the power `exponent`, for a positive base.
fn pow(base: f64, exponent: f64) f64 {
    return @exp2(exponent * @log2(base));
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "a constant qindex stays put; steps grow with the qindex and find their qindex again" {
    var control = Control.init(.{ .qindex = 77 });
    try testing.expectEqual(@as(i32, 77), control.frame(.key, 100000, 100));
    try testing.expectEqual(@as(i32, 77), control.frame(.inter, 1000, 100));
    var qindex: i32 = 1;
    while (qindex < 255) : (qindex += 1) {
        try testing.expect(step(qindex + 1) >= step(qindex));
        try testing.expectApproxEqRel(step(qindex), step(qindexOf(step(qindex))), 1e-9);
    }
}

test "a model that holds is met: frames of steady complexity land on the rate, the buffer never dry" {
    const bit_rate: f64 = 400_000;
    var control = Control.init(.{ .mode = .average, .bit_rate = bit_rate, .buffer = bit_rate, .rate = 25, .gop = 50 });
    var total: f64 = 0;
    for (0..250) |i| {
        const kind: Kind = if (i % 50 == 0) .key else .inter;
        const complexity: u64 = if (kind == .key) 2_000_000 else 400_000;
        _ = control.frame(kind, complexity, 1000);
        // The world: bits are the model's with its first guesses.
        const truth = [2]f64{ 1.0, 0.8 };
        const bits: u64 = @intFromFloat(truth[@intFromEnum(kind)] * control.complexity / step(control.qindex));
        try testing.expect(control.fits(bits));
        control.coded(bits);
        total += @floatFromInt(bits);
    }
    try testing.expect(@abs(total / 10 - bit_rate) / bit_rate < 0.1);
    try testing.expect(control.least_fill > 0);
}

test "a frame larger than the buffer is coded again, coarser, up to the coarsest" {
    var control = Control.init(.{ .mode = .average, .bit_rate = 100_000, .buffer = 100_000, .qindex_max = 200 });
    const first = control.frame(.key, 50_000_000, 1000);
    try testing.expect(!control.fits(10_000_000));
    var last = first;
    while (control.coarser()) {
        try testing.expect(control.qindex > last);
        last = control.qindex;
    }
    try testing.expectEqual(@as(i32, 200), control.qindex);
}
