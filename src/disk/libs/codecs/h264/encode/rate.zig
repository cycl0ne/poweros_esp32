// SPDX-License-Identifier: MIT
//! Rate control: the QP of each picture and of each row of its
//! macroblocks.
//!
//! **Constant QP** codes every macroblock at the QP asked for.
//!
//! **An average bit rate** aims at `bit_rate` bits a second over the
//! stream, through a decoder's buffer (the VBV, C.1's coded picture
//! buffer) of `buffer` bits: filled at the bit rate, a picture's bits
//! taken out of it when the picture is due. It must never run dry - a
//! picture's bits not all there when it is due - and should never be
//! full while bits are still coming. It starts nine tenths full.
//!
//! **The model.** A picture of kind k (I or P) takes
//! `coeff[k] * complexity / qstep(QP)` bits: `complexity` is the SATD of
//! the picture's cheapest simple prediction, which the encoder measures
//! before it codes it (encoder.zig's `measure`), `qstep` the quantiser's
//! step, 2^((QP - 4) / 6), and `coeff[k]` is learned from each picture
//! of the kind coded, a running mean. Bits are near enough proportional
//! to the residual's size over the step for the QPs a bit rate is coded
//! at, and the SATD is what the encoder's decisions weigh anyway.
//!
//! **A picture's QP.** The step P pictures are coded at follows from one
//! GOP's budget: `gop` pictures' bits, the IDR's at a step `ip_ratio`
//! finer (three QPs: its picture is the reference of all the others) and
//! the P pictures' at that step. The P pictures' complexity is a running
//! mean, so that the step follows a stretch of the film rather than each
//! picture, and a picture's own complexity moves it only as far as
//! `complexity_weight` says: a busy picture takes more bits and a coarser
//! step both. Then:
//! - what was spent beyond the bit rate so far is made up over the next
//!   two seconds, the step scaled by up to two either way;
//! - a P picture's QP moves at most `most_change` from the last one's;
//! - the buffer comes first: no picture is expected to leave less than a
//!   tenth of it, and none so little that it would be full.
//!
//! A picture that takes more than the buffer holds all the same is coded
//! again (`fits`, `coarser`), and the buffer never runs dry. Bits stop
//! coming while it is full, as they do for a variable bit rate: a full
//! buffer is no fault, only bits the stream could have used.
//!
//! **A row's QP**, unless `rows` is off. After each row of macroblocks
//! the bits so far are held against the picture's expected bits in
//! proportion to the complexity of its rows so far: the rest of the
//! picture is coded a QP coarser when it is on its way to a quarter
//! more, two when past what the buffer holds, a QP finer when to a
//! quarter less - within three QPs finer and six coarser than the
//! picture's.

/// How the QP is chosen.
pub const Mode = enum {
    /// Every macroblock at the QP given.
    constant_qp,
    /// An average bit rate, within a buffer.
    average,
};

/// What the control is set up with.
pub const Settings = struct {
    mode: Mode = .constant_qp,
    /// The QP of constant QP, and the first picture's under an average.
    qp: i32 = 26,
    /// Bits a second, and the buffer's size in bits.
    bit_rate: f64 = 0,
    buffer: f64 = 0,
    /// Pictures a second, and pictures from one IDR to the next.
    rate: f64 = 25,
    gop: u32 = 250,
    /// The QPs an average keeps to.
    qp_min: i32 = 10,
    qp_max: i32 = 51,
    /// Whether an average moves the QP from row to row of a picture.
    rows: bool = false,
};

/// The kinds of picture the model tells apart.
pub const Kind = enum(u1) { i = 0, p = 1 };

/// An I picture's step against a P picture's: three QPs finer.
const ip_ratio: f64 = 1.4142135623730951;
/// How far a P picture's own complexity moves its step from the running
/// mean's: 0 not at all (constant quality), 1 wholly (constant bits).
const complexity_weight: f64 = 0.4;
/// How much a new picture weighs in the running means.
const learn: f64 = 0.5;
const blur: f64 = 0.2;
/// The most a P picture's QP moves from the last one's but for the
/// buffer.
const most_change: f64 = 3;
/// What the model starts from, bits times step over complexity: a first
/// guess, which the first picture of each kind replaces.
const first_coeff = [2]f64{ 1.2, 1.0 };
/// A P picture's complexity against an I picture's, before any P
/// picture was measured.
const first_p_share: f64 = 0.3;
/// A complexity of nothing is still some bits: a floor per macroblock.
const least_complexity: f64 = 64;

/// The quantiser's step of a QP.
pub fn qstep(qp: f64) f64 {
    return @exp2((qp - 4) / 6);
}

fn qpOf(step: f64) f64 {
    return 4 + 6 * @log2(step);
}

pub const Control = struct {
    settings: Settings,
    /// The bits of a picture at the bit rate.
    picture_bits: f64 = 0,
    /// The buffer's bits when the next picture is due; the least it was
    /// left with after a picture, and the most it would have held had
    /// the bits gone on coming.
    fill: f64 = 0,
    least_fill: f64 = 0,
    most_fill: f64 = 0,
    coeff: [2]f64 = first_coeff,
    learned: [2]bool = .{ false, false },
    /// The P pictures' complexity, a running mean, and whether one was
    /// measured.
    complexity_p: f64 = 0,
    measured_p: bool = false,
    /// The last P picture's QP.
    last_qp_p: f64 = 0,
    have_p: bool = false,
    /// Bits spent, and bits the bit rate gave, so far.
    spent: f64 = 0,
    wanted: f64 = 0,

    // The picture being coded.
    kind: Kind = .i,
    qp: i32 = 26,
    complexity: f64 = 0,
    /// The bits it is expected to take at its QP.
    expected: f64 = 0,
    rows: u32 = 0,
    mbs: u32 = 0,
    row_qp: i32 = 26,

    pub fn init(settings: Settings) Control {
        var control: Control = .{ .settings = settings, .qp = settings.qp, .row_qp = settings.qp };
        if (settings.mode == .average) {
            control.picture_bits = settings.bit_rate / settings.rate;
            control.fill = settings.buffer * 0.9;
            control.least_fill = control.fill;
            control.most_fill = control.fill;
        }
        return control;
    }

    /// The QP of a picture of `kind` and `complexity` (the SATD sum of
    /// its `rows` rows of macroblocks, `mbs` of them).
    pub fn picture(control: *Control, kind: Kind, complexity: u64, mbs: u32, rows: u32) i32 {
        control.kind = kind;
        control.rows = rows;
        control.mbs = mbs;
        control.complexity = @as(f64, @floatFromInt(complexity)) + least_complexity * @as(f64, @floatFromInt(mbs));
        if (control.settings.mode == .constant_qp) {
            control.qp = control.settings.qp;
            control.row_qp = control.qp;
            return control.qp;
        }
        const settings = &control.settings;
        if (kind == .p) {
            control.complexity_p = if (control.measured_p) control.complexity_p * (1 - blur) + control.complexity * blur else control.complexity;
            control.measured_p = true;
        }
        // The GOP's budget gives the P pictures' step.
        const gop: f64 = @floatFromInt(@max(1, settings.gop));
        const complexity_i = if (kind == .i) control.complexity else control.complexity_p / first_p_share;
        const complexity_p = if (control.measured_p) control.complexity_p else control.complexity * first_p_share;
        const gop_bits = gop * control.picture_bits;
        var step = (control.coeff[0] * complexity_i * ip_ratio + (gop - 1) * control.coeff[1] * complexity_p) / gop_bits;
        if (kind == .i) {
            step /= ip_ratio;
        } else {
            step *= pow(control.complexity / complexity_p, complexity_weight);
        }
        // What was spent beyond the rate, made up over two seconds.
        const over = (control.spent - control.wanted) / (2 * settings.bit_rate);
        step *= @max(0.5, @min(2.0, 1 + over));
        var qp = qpOf(step);
        if (kind == .p and control.have_p) qp = @max(control.last_qp_p - most_change, @min(control.last_qp_p + most_change, qp));
        // The buffer: neither dry nor full.
        const coeff = control.coeff[@intFromEnum(kind)];
        const most_bits = control.fill - 0.1 * settings.buffer;
        const least_bits = control.fill + control.picture_bits - 0.95 * settings.buffer;
        const bits = coeff * control.complexity / qstep(qp);
        if (bits > most_bits) qp = qpOf(coeff * control.complexity / @max(most_bits, control.picture_bits * 0.1));
        if (bits < least_bits) qp = @min(qp, qpOf(coeff * control.complexity / least_bits));
        const chosen: i32 = @intFromFloat(@round(@max(@as(f64, @floatFromInt(settings.qp_min)), @min(@as(f64, @floatFromInt(settings.qp_max)), qp))));
        control.qp = chosen;
        control.row_qp = chosen;
        control.expected = coeff * control.complexity / qstep(@floatFromInt(chosen));
        return chosen;
    }

    /// The QP of the next row of macroblocks, after `done` rows of
    /// `complexity_done` (the SATD sum of those rows) took `bits`.
    pub fn row(control: *Control, done: u32, complexity_done: u64, bits: u64) i32 {
        if (control.settings.mode == .constant_qp or !control.settings.rows or done == 0) return control.row_qp;
        const settings = &control.settings;
        const mbs_done = @as(f64, @floatFromInt(done)) * @as(f64, @floatFromInt(control.mbs)) / @as(f64, @floatFromInt(control.rows));
        const share = (@as(f64, @floatFromInt(complexity_done)) + least_complexity * mbs_done) / control.complexity;
        // Too little of the picture to tell by.
        if (share < 0.1) return control.row_qp;
        const projected = @as(f64, @floatFromInt(bits)) / @min(1.0, share);
        const most_bits = control.fill - 0.05 * settings.buffer;
        var qp = control.row_qp;
        if (projected > most_bits) {
            qp += 2;
        } else if (projected > control.expected * 1.25) {
            qp += 1;
        } else if (projected < control.expected * 0.75) {
            qp -= 1;
        }
        const lowest = @max(settings.qp_min, control.qp - 3);
        const highest = if (projected > most_bits) settings.qp_max else @min(settings.qp_max, control.qp + 6);
        control.row_qp = @max(lowest, @min(highest, qp));
        return control.row_qp;
    }

    /// Whether the buffer holds a picture of `bits` when it is due.
    pub fn fits(control: *const Control, bits: u64) bool {
        return control.settings.mode == .constant_qp or @as(f64, @floatFromInt(bits)) <= control.fill;
    }

    /// The picture just coded does not fit: its QP made four coarser for
    /// coding it again; false when it is at the coarsest already.
    pub fn coarser(control: *Control) bool {
        const settings = &control.settings;
        if (settings.mode == .constant_qp or control.qp >= settings.qp_max) return false;
        control.qp = @min(settings.qp_max, control.qp + 4);
        control.row_qp = control.qp;
        control.expected = control.coeff[@intFromEnum(control.kind)] * control.complexity / qstep(@floatFromInt(control.qp));
        return true;
    }

    /// The picture coded: `bits` of it, its macroblocks' steps' mean
    /// `mean_step`. The model learns from it and the buffer follows it.
    pub fn coded(control: *Control, bits: u64, mean_step: f64) void {
        const taken: f64 = @floatFromInt(bits);
        if (control.settings.mode == .constant_qp) return;
        const index = @intFromEnum(control.kind);
        const coeff = taken * mean_step / control.complexity;
        control.coeff[index] = if (control.learned[index]) control.coeff[index] * (1 - learn) + coeff * learn else coeff;
        control.learned[index] = true;
        if (control.kind == .p) {
            control.last_qp_p = qpOf(mean_step);
            control.have_p = true;
        }
        control.spent += taken;
        control.wanted += control.picture_bits;
        control.fill -= taken;
        control.least_fill = @min(control.least_fill, control.fill);
        control.fill += control.picture_bits;
        control.most_fill = @max(control.most_fill, control.fill);
        // Bits stop coming while the buffer is full.
        control.fill = @min(control.fill, control.settings.buffer);
    }
};

/// `base` to the power `exponent`, for a positive base.
fn pow(base: f64, exponent: f64) f64 {
    return @exp2(exponent * @log2(base));
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "constant QP stays put; the step doubles every six QPs" {
    var control = Control.init(.{ .qp = 30 });
    try testing.expectEqual(@as(i32, 30), control.picture(.i, 100_000, 99, 9));
    try testing.expectEqual(@as(i32, 30), control.row(3, 30_000, 99_999));
    try testing.expectApproxEqRel(@as(f64, 1), qstep(4), 1e-12);
    try testing.expectApproxEqRel(@as(f64, 2), qstep(10), 1e-12);
    try testing.expectApproxEqRel(@as(f64, 22), qpOf(qstep(22)), 1e-12);
}

test "a model that holds is met: pictures of steady complexity land on the rate, the buffer never dry nor full" {
    // Pictures whose bits follow the model exactly, with other
    // coefficients than the control starts from: it learns them.
    const truth = [2]f64{ 2.5, 1.6 };
    var control = Control.init(.{ .mode = .average, .bit_rate = 400_000, .buffer = 400_000, .rate = 25, .gop = 50 });
    var total: f64 = 0;
    const pictures = 500;
    for (0..pictures) |index| {
        const kind: Kind = if (index % 50 == 0) .i else .p;
        const complexity: u64 = if (kind == .i) 400_000 else 120_000 + (index % 7) * 9_000;
        const qp = control.picture(kind, complexity, 99, 9);
        const step = qstep(@floatFromInt(qp));
        const bits = truth[@intFromEnum(kind)] * control.complexity / step;
        control.coded(@intFromFloat(bits), step);
        total += bits;
    }
    const rate = total / (pictures / 25.0);
    try testing.expectApproxEqRel(@as(f64, 400_000), rate, 0.05);
    try testing.expect(control.least_fill >= 0);
    try testing.expect(control.most_fill <= 400_000);
}

test "a picture larger than the buffer holds is coded again, four QPs coarser at a time, up to the coarsest" {
    var control = Control.init(.{ .mode = .average, .qp = 30, .bit_rate = 100_000, .buffer = 100_000, .rate = 25, .gop = 25, .qp_max = 45 });
    const qp = control.picture(.i, 200_000, 99, 9);
    try testing.expect(control.fits(80_000));
    try testing.expect(!control.fits(95_000));
    var tries: u32 = 0;
    while (control.coarser()) tries += 1;
    try testing.expectEqual(@as(i32, 45), control.qp);
    try testing.expectEqual(@as(u32, @intCast(@divTrunc(45 - qp + 3, 4))), tries);
    var constant = Control.init(.{ .qp = 30 });
    try testing.expect(constant.fits(1 << 40));
    try testing.expect(!constant.coarser());
}
