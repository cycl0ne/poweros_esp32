// SPDX-License-Identifier: MIT
//! Rate control: the QP of each picture and of each row of its CTUs.
//!
//! **Constant QP** codes every CTU at the QP asked for.
//!
//! **An average bit rate** aims at `bit_rate` bits a second through a
//! decoder's buffer of `buffer` bits (C.1's coded picture buffer): it
//! fills at the bit rate and gives up a picture's bits when the picture
//! is due; it must never run dry, and is not meant to run full while
//! bits are still coming. It starts nine tenths full.
//!
//! **The model**: a picture of kind k (I or P) takes `coeff[k] *
//! complexity / qstep(QP)` bits, `complexity` the SATD of a simple
//! prediction of the picture measured before it is coded (the encoder's
//! `measure`), `qstep` 2^((QP - 4) / 6), and `coeff[k]` learned from the
//! pictures of its kind coded so far, a running mean.
//!
//! **A picture's QP**: a GOP's bits at the bit rate are shared out, the
//! IDR picture's at a step `ip_ratio` finer (three QPs: every picture of
//! the GOP is predicted from it, through the others); the P pictures'
//! step follows from what is left, their complexity a running mean, a
//! picture's own complexity weighing in as far as `complexity_weight`
//! says. What was spent beyond the rate so far is made up over two
//! seconds; a P picture's QP moves no more than `most_change` from the
//! last one's; and the buffer has the last word - no picture is to leave
//! less than a tenth of it, nor so little room that it runs full.
//!
//! A picture larger than the buffer holds is coded again four QPs
//! coarser (`fits`, `coarser`), until it fits or the QP is the coarsest.
//!
//! **A row's QP**, with `rows` on: after each CTU row the bits so far are
//! held against the picture's expected bits by the share of its
//! complexity coded; the rest is coded a QP coarser on its way to a
//! quarter more, two past what the buffer holds, a QP finer on its way to
//! a quarter less - from three QPs finer to six coarser than the
//! picture's.

/// How the QP is chosen.
pub const Mode = enum {
    constant_qp,
    average,
};

/// What the control works with.
pub const Settings = struct {
    mode: Mode = .constant_qp,
    /// Constant QP's QP, and the first picture's under an average.
    qp: i32 = 26,
    /// Bits a second; the buffer's bits.
    bit_rate: f64 = 0,
    buffer: f64 = 0,
    /// Pictures a second; pictures from one IDR picture to the next.
    rate: f64 = 25,
    gop: u32 = 250,
    qp_min: i32 = 10,
    qp_max: i32 = 51,
    rows: bool = false,
};

pub const Kind = enum(u1) { i = 0, p = 1 };

const ip_ratio: f64 = 1.4142135623730951;
const complexity_weight: f64 = 0.4;
const learn: f64 = 0.5;
const blur: f64 = 0.2;
const most_change: f64 = 3;
/// Bits times step over complexity before a picture of the kind taught
/// better.
const first_coeff = [2]f64{ 0.9, 0.7 };
const first_p_share: f64 = 0.3;
/// The least complexity of a 16x16 area.
const least_complexity: f64 = 64;

/// The quantiser's step of a QP.
pub fn qstep(qp: f64) f64 {
    return @exp2((qp - 4) / 6);
}

fn qpOf(step: f64) f64 {
    return 4 + 6 * @log2(step);
}

fn pow(base: f64, exponent: f64) f64 {
    return @exp2(exponent * @log2(base));
}

pub const Control = struct {
    settings: Settings,
    picture_bits: f64 = 0,
    /// The buffer's bits when the next picture is due; the least it was
    /// left with and the most it would have held.
    fill: f64 = 0,
    least_fill: f64 = 0,
    most_fill: f64 = 0,
    coeff: [2]f64 = first_coeff,
    learned: [2]bool = .{ false, false },
    complexity_p: f64 = 0,
    measured_p: bool = false,
    last_qp_p: f64 = 0,
    have_p: bool = false,
    spent: f64 = 0,
    wanted: f64 = 0,
    // The picture being coded.
    kind: Kind = .i,
    qp: i32 = 26,
    complexity: f64 = 0,
    expected: f64 = 0,
    rows: u32 = 0,
    areas: u32 = 0,
    row_qp: i32 = 26,

    pub fn init(settings: Settings) Control {
        var control: Control = .{ .settings = settings, .qp = settings.qp, .row_qp = settings.qp };
        if (settings.mode == .average) {
            control.picture_bits = settings.bit_rate / settings.rate;
            control.fill = 0.9 * settings.buffer;
            control.least_fill = control.fill;
            control.most_fill = control.fill;
        }
        return control;
    }

    /// The QP of a picture of `kind` and `complexity`, `areas` 16x16
    /// areas in `rows` CTU rows.
    pub fn picture(control: *Control, kind: Kind, complexity: u64, areas: u32, rows: u32) i32 {
        control.kind = kind;
        control.rows = rows;
        control.areas = areas;
        control.complexity = @as(f64, @floatFromInt(complexity)) + least_complexity * @as(f64, @floatFromInt(areas));
        const settings = &control.settings;
        if (settings.mode == .constant_qp) {
            control.qp = settings.qp;
            control.row_qp = settings.qp;
            return settings.qp;
        }
        if (kind == .p) {
            control.complexity_p = if (control.measured_p) control.complexity_p * (1 - blur) + control.complexity * blur else control.complexity;
            control.measured_p = true;
        }
        const gop: f64 = @floatFromInt(@max(1, settings.gop));
        const complexity_i = if (kind == .i) control.complexity else control.complexity_p / first_p_share;
        const complexity_p = if (control.measured_p) control.complexity_p else control.complexity * first_p_share;
        var step = (control.coeff[0] * complexity_i * ip_ratio + (gop - 1) * control.coeff[1] * complexity_p) / (gop * control.picture_bits);
        if (kind == .i) step /= ip_ratio else step *= pow(control.complexity / complexity_p, complexity_weight);
        step *= @max(0.5, @min(2.0, 1 + (control.spent - control.wanted) / (2 * settings.bit_rate)));
        var qp = qpOf(step);
        if (kind == .p and control.have_p) qp = @max(control.last_qp_p - most_change, @min(control.last_qp_p + most_change, qp));
        const coeff = control.coeff[@intFromEnum(kind)];
        const most_bits = control.fill - 0.1 * settings.buffer;
        const least_bits = control.fill + control.picture_bits - 0.95 * settings.buffer;
        const bits = coeff * control.complexity / qstep(qp);
        if (bits > most_bits) qp = qpOf(coeff * control.complexity / @max(most_bits, 0.1 * control.picture_bits));
        if (bits < least_bits) qp = @min(qp, qpOf(coeff * control.complexity / least_bits));
        const limited = @max(@as(f64, @floatFromInt(settings.qp_min)), @min(@as(f64, @floatFromInt(settings.qp_max)), qp));
        control.qp = @intFromFloat(@round(limited));
        control.row_qp = control.qp;
        control.expected = coeff * control.complexity / qstep(@floatFromInt(control.qp));
        return control.qp;
    }

    /// The QP of the next CTU row, after `done` rows of `complexity_done`
    /// took `bits`.
    pub fn row(control: *Control, done: u32, complexity_done: u64, bits: u64) i32 {
        const settings = &control.settings;
        if (settings.mode == .constant_qp or !settings.rows or done == 0) return control.row_qp;
        const areas_done = @as(f64, @floatFromInt(done)) * @as(f64, @floatFromInt(control.areas)) / @as(f64, @floatFromInt(control.rows));
        const share = (@as(f64, @floatFromInt(complexity_done)) + least_complexity * areas_done) / control.complexity;
        if (share < 0.1) return control.row_qp;
        const projected = @as(f64, @floatFromInt(bits)) / @min(1.0, share);
        const most_bits = control.fill - 0.05 * settings.buffer;
        var qp = control.row_qp;
        if (projected > most_bits) {
            qp += 2;
        } else if (projected > 1.25 * control.expected) {
            qp += 1;
        } else if (projected < 0.75 * control.expected) qp -= 1;
        const lowest = @max(settings.qp_min, control.qp - 3);
        const highest = if (projected > most_bits) settings.qp_max else @min(settings.qp_max, control.qp + 6);
        control.row_qp = @max(lowest, @min(highest, qp));
        return control.row_qp;
    }

    /// Whether the buffer holds a picture of `bits` when it is due.
    pub fn fits(control: *const Control, bits: u64) bool {
        return control.settings.mode == .constant_qp or @as(f64, @floatFromInt(bits)) <= control.fill;
    }

    /// The picture made four QPs coarser to be coded again; false at the
    /// coarsest.
    pub fn coarser(control: *Control) bool {
        const settings = &control.settings;
        if (settings.mode == .constant_qp or control.qp >= settings.qp_max) return false;
        control.qp = @min(settings.qp_max, control.qp + 4);
        control.row_qp = control.qp;
        control.expected = control.coeff[@intFromEnum(control.kind)] * control.complexity / qstep(@floatFromInt(control.qp));
        return true;
    }

    /// The picture coded in `bits`, its CTUs' steps' mean `mean_step`:
    /// the model learns, the buffer follows.
    pub fn coded(control: *Control, bits: u64, mean_step: f64) void {
        if (control.settings.mode == .constant_qp) return;
        const taken: f64 = @floatFromInt(bits);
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
        control.fill = @min(control.fill, control.settings.buffer);
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "pictures that follow a model are met at the rate, the buffer never dry" {
    const truth = [2]f64{ 1.8, 1.1 };
    var control = Control.init(.{ .mode = .average, .bit_rate = 300_000, .buffer = 300_000, .rate = 25, .gop = 50 });
    var total: f64 = 0;
    const pictures = 500;
    for (0..pictures) |index| {
        const kind: Kind = if (index % 50 == 0) .i else .p;
        const complexity: u64 = if (kind == .i) 500_000 else 140_000 + (index % 5) * 11_000;
        const qp = control.picture(kind, complexity, 80, 5);
        const step = qstep(@floatFromInt(qp));
        const bits = truth[@intFromEnum(kind)] * control.complexity / step;
        control.coded(@intFromFloat(bits), step);
        total += bits;
    }
    try testing.expectApproxEqRel(@as(f64, 300_000), total / (pictures / 25.0), 0.05);
    try testing.expect(control.least_fill >= 0);
    try testing.expect(control.most_fill <= 300_000);
}

test "a row ahead of its picture's bits is coded coarser, one behind finer; constant QP never moves" {
    var control = Control.init(.{ .mode = .average, .qp = 30, .bit_rate = 1_000_000, .buffer = 1_000_000, .rate = 25, .gop = 25, .rows = true });
    const qp = control.picture(.i, 400_000, 80, 8);
    const expected: u64 = @intFromFloat(control.expected);
    // Half the complexity coded, half the bits: as expected.
    try testing.expectEqual(qp, control.row(4, 200_000 - 64 * 40, expected / 2));
    try testing.expectEqual(qp + 1, control.row(4, 200_000 - 64 * 40, expected * 7 / 10));
    var constant = Control.init(.{ .qp = 30 });
    try testing.expectEqual(@as(i32, 30), constant.picture(.p, 1_000, 80, 8));
    try testing.expectEqual(@as(i32, 30), constant.row(3, 500, 99_999));
    try testing.expect(!constant.coarser());
}
