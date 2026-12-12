// SPDX-License-Identifier: MIT
//! Host tests of the rate control, SceneCut, PictureCut, QpLambda,
//! QpStep and StepIndex, every call made through the jump table: the
//! control held against the same model written out plainly, in a QP's
//! scale and in a table's, picture by picture over long runs of random
//! pictures, cuts among them and pictures far dearer than expected -
//! every quantiser, every row's, every answer of RateAgain, RateFits
//! and RateCoarser, and the state's real numbers bit for bit -; after a
//! cut, a busy scene's first inter picture not held to a still scene's
//! quantiser, and coded again where it took ten times its bits, kept
//! where it took 1.8 times, once only; SceneCut at its bounds and on
//! what cuts, busy pictures, still noise and still pictures measure;
//! PictureCut on made-up pictures - another scene, the same one moved,
//! lit a little brighter or under new noise, noise alone, flat ones, a
//! white flash and one lit half the way to white; the cut measure's
//! reduction at every shift against each square's mean, and a fast pan
//! it takes for no cut where PictureCut on the whole picture does;
//! lambda and the step against their formulas as the encoders' tables
//! had them at compile time; a table's nearest step against a search of
//! every step; and pictures at times of their own (`VERATEF_TIMES`):
//! the control against the model over runs of random times, stills of a
//! minute and pictures at no distance among them, the buffer filled by
//! the time and not owing what it had no room for, and a sparse
//! desktop - motion, a still second, two pictures a second - kept to
//! the bit rate second by second, the picture after the still second
//! not starved.

const std = @import("std");
const sdk = @import("sdk");
const ve = sdk.videoencode;
const rig_file = @import("rig.zig");
const Rig = rig_file.Rig;
const Random = rig_file.Random;

const testing = std.testing;

// --- the model written out plainly ------------------------------------------

const ip_ratio: f64 = 1.4142135623730951;
const complexity_weight: f64 = 0.4;
const learn: f64 = 0.5;
const blur: f64 = 0.2;
const first_share: f64 = 0.3;
const again_factor: f64 = 2;

fn qstep(qp: f64) f64 {
    return @exp2((qp - 4) / 6);
}

fn qpOf(step: f64) f64 {
    return 4 + 6 * @log2(step);
}

fn pow(base: f64, exponent: f64) f64 {
    return @exp2(exponent * @log2(base));
}

/// The model in a QP's scale.
const QpModel = struct {
    average: bool,
    qp: i32,
    bit_rate: f64,
    buffer: f64,
    rate: f64,
    gop: u32,
    qp_min: i32,
    qp_max: i32,
    rows_on: bool,
    least_complexity: f64,
    picture_bits: f64 = 0,
    fill: f64 = 0,
    least_fill: f64 = 0,
    most_fill: f64 = 0,
    coeff: [2]f64,
    learned: [2]bool = .{ false, false },
    complexity_p: f64 = 0,
    measured_p: bool = false,
    last_qp_p: f64 = 0,
    have_p: bool = false,
    spent: f64 = 0,
    wanted: f64 = 0,
    kind: u32 = 0,
    complexity: f64 = 0,
    expected: f64 = 0,
    rows: u32 = 0,
    mbs: u32 = 0,
    row_qp: i32 = 0,
    after_cut: bool = false,
    times: bool = false,

    fn start(model: *QpModel) void {
        model.row_qp = model.qp;
        if (model.average) {
            model.picture_bits = model.bit_rate / model.rate;
            model.fill = model.buffer * 0.9;
            model.least_fill = model.fill;
            model.most_fill = model.fill;
        }
    }

    fn picture(model: *QpModel, kind: u32, complexity: u64, mbs: u32, rows: u32) i32 {
        model.kind = kind;
        const inter = kind == ve.VERATE_INTER;
        model.rows = rows;
        model.mbs = mbs;
        model.complexity = @as(f64, @floatFromInt(complexity)) + model.least_complexity * @as(f64, @floatFromInt(mbs));
        if (!model.average) {
            model.row_qp = model.qp;
            return model.qp;
        }
        if (kind == ve.VERATE_CUT) {
            model.measured_p = false;
            model.have_p = false;
            model.after_cut = true;
        }
        if (inter) {
            model.complexity_p = if (model.measured_p) model.complexity_p * (1 - blur) + model.complexity * blur else model.complexity;
            model.measured_p = true;
        }
        return model.choose(inter);
    }

    fn elapsed(model: *QpModel, seconds: f64) void {
        if (!model.average or !model.times) return;
        const arrived = model.bit_rate * @max(0, seconds);
        model.picture_bits = @max(arrived, model.bit_rate / model.rate);
        model.fill += arrived;
        model.most_fill = @max(model.most_fill, model.fill);
        const spilled = @max(0, model.fill - model.buffer);
        model.fill -= spilled;
        model.wanted += arrived - spilled;
    }

    fn choose(model: *QpModel, inter: bool) i32 {
        const at_rate = model.bit_rate / model.rate;
        const gop: f64 = @floatFromInt(@max(1, model.gop));
        const complexity_i = if (!inter) model.complexity else model.complexity_p / first_share;
        const complexity_p = if (model.measured_p) model.complexity_p else model.complexity * first_share;
        const gop_bits = gop * at_rate;
        var step = (model.coeff[0] * complexity_i * ip_ratio + (gop - 1) * model.coeff[1] * complexity_p) / gop_bits;
        if (!inter) {
            step /= ip_ratio;
        } else {
            step *= pow(model.complexity / complexity_p, complexity_weight);
        }
        const over = (model.spent - model.wanted) / (2 * model.bit_rate);
        step *= @max(0.5, @min(2.0, 1 + over));
        const coeff = model.coeff[@intFromBool(inter)];
        const most_bits = model.fill - 0.1 * model.buffer;
        const least_bits = if (model.times) 0 else model.fill + model.picture_bits - 0.95 * model.buffer;
        const least_left = 0.1 * at_rate;
        if (model.times and model.picture_bits > at_rate) {
            const allowed = @min(model.picture_bits, most_bits);
            if (allowed > 0) step = @min(step, @max(step / 1.4142135623730951, coeff * model.complexity / allowed));
        }
        var qp = qpOf(step);
        if (inter and model.have_p) qp = @max(model.last_qp_p - 3, @min(model.last_qp_p + 3, qp));
        const bits = coeff * model.complexity / qstep(qp);
        if (bits > most_bits) qp = qpOf(coeff * model.complexity / @max(most_bits, least_left));
        if (bits < least_bits) qp = @min(qp, qpOf(coeff * model.complexity / least_bits));
        const chosen: i32 = @intFromFloat(@round(@max(@as(f64, @floatFromInt(model.qp_min)), @min(@as(f64, @floatFromInt(model.qp_max)), qp))));
        model.qp = chosen;
        model.row_qp = chosen;
        model.expected = coeff * model.complexity / qstep(@floatFromInt(chosen));
        return chosen;
    }

    fn row(model: *QpModel, done: u32, complexity_done: u64, bits: u64) i32 {
        if (!model.average or !model.rows_on or done == 0) return model.row_qp;
        const mbs_done = @as(f64, @floatFromInt(done)) * @as(f64, @floatFromInt(model.mbs)) / @as(f64, @floatFromInt(model.rows));
        const share = (@as(f64, @floatFromInt(complexity_done)) + model.least_complexity * mbs_done) / model.complexity;
        if (share < 0.1) return model.row_qp;
        const projected = @as(f64, @floatFromInt(bits)) / @min(1.0, share);
        const most_bits = model.fill - 0.05 * model.buffer;
        var qp = model.row_qp;
        if (projected > most_bits) {
            qp += 2;
        } else if (projected > model.expected * 1.25) {
            qp += 1;
        } else if (projected < model.expected * 0.75) {
            qp -= 1;
        }
        const lowest = @max(model.qp_min, model.qp - 3);
        const highest = if (projected > most_bits) model.qp_max else @min(model.qp_max, model.qp + 6);
        model.row_qp = @max(lowest, @min(highest, qp));
        return model.row_qp;
    }

    fn again(model: *QpModel, bits: u64, mean_step: f64) bool {
        if (!model.average or model.kind != ve.VERATE_INTER or !model.after_cut) return false;
        model.after_cut = false;
        const taken: f64 = @floatFromInt(bits);
        if (taken <= again_factor * model.expected or taken <= model.picture_bits) return false;
        model.coeff[1] = taken * mean_step / model.complexity;
        model.learned[1] = true;
        const qp = model.qp;
        const row_qp = model.row_qp;
        const expected = model.expected;
        if (model.choose(true) > qp) return true;
        model.qp = qp;
        model.row_qp = row_qp;
        model.expected = expected;
        return false;
    }

    fn fits(model: *const QpModel, bits: u64) bool {
        return !model.average or @as(f64, @floatFromInt(bits)) <= model.fill;
    }

    fn coarser(model: *QpModel) bool {
        if (!model.average or model.qp >= model.qp_max) return false;
        model.qp = @min(model.qp_max, model.qp + 4);
        model.row_qp = model.qp;
        model.expected = model.coeff[@intFromBool(model.kind == ve.VERATE_INTER)] * model.complexity / qstep(@floatFromInt(model.qp));
        return true;
    }

    fn coded(model: *QpModel, bits: u64, mean_step: f64) void {
        const taken: f64 = @floatFromInt(bits);
        if (!model.average) return;
        const coeff = taken * mean_step / model.complexity;
        const index = @intFromBool(model.kind == ve.VERATE_INTER);
        model.coeff[index] = if (model.learned[index]) model.coeff[index] * (1 - learn) + coeff * learn else coeff;
        model.learned[index] = true;
        if (index == 1) {
            model.last_qp_p = qpOf(mean_step);
            model.have_p = true;
            model.after_cut = false;
        }
        model.spent += taken;
        model.fill -= taken;
        model.least_fill = @min(model.least_fill, model.fill);
        if (model.times) return;
        model.wanted += model.picture_bits;
        model.fill += model.picture_bits;
        model.most_fill = @max(model.most_fill, model.fill);
        model.fill = @min(model.fill, model.buffer);
    }
};

/// The model in a table's scale.
const TableModel = struct {
    average: bool,
    qindex: i32,
    bit_rate: f64,
    buffer: f64,
    rate: f64,
    gop: u32,
    qindex_min: i32,
    qindex_max: i32,
    least_complexity: f64,
    table: *const [256]u16,
    frame_bits: f64 = 0,
    fill: f64 = 0,
    least_fill: f64 = 0,
    most_fill: f64 = 0,
    coeff: [2]f64,
    learned: [2]bool = .{ false, false },
    complexity_inter: f64 = 0,
    measured_inter: bool = false,
    last_step_inter: f64 = 0,
    have_inter: bool = false,
    spent: f64 = 0,
    wanted: f64 = 0,
    kind: u32 = 0,
    complexity: f64 = 0,
    expected: f64 = 0,
    after_cut: bool = false,

    fn step(model: *const TableModel, qindex: i32) f64 {
        const q = model.table[@intCast(@max(0, @min(255, qindex)))];
        return @as(f64, @floatFromInt(q)) / 8.0;
    }

    fn qindexOf(model: *const TableModel, wanted: f64) i32 {
        var best: i32 = 0;
        var best_gap: f64 = @abs(@log2(model.step(0) / wanted));
        var qindex: i32 = 1;
        while (qindex < 256) : (qindex += 1) {
            const gap = @abs(@log2(model.step(qindex) / wanted));
            if (gap < best_gap) {
                best = qindex;
                best_gap = gap;
            }
        }
        return best;
    }

    fn start(model: *TableModel) void {
        if (model.average) {
            model.frame_bits = model.bit_rate / model.rate;
            model.fill = model.buffer * 0.9;
            model.least_fill = model.fill;
            model.most_fill = model.fill;
        }
    }

    fn frame(model: *TableModel, kind: u32, complexity: u64, blocks: u32) i32 {
        model.kind = kind;
        const inter = kind == ve.VERATE_INTER;
        model.complexity = @as(f64, @floatFromInt(complexity)) + model.least_complexity * @as(f64, @floatFromInt(blocks));
        if (!model.average) return model.qindex;
        if (kind == ve.VERATE_CUT) {
            model.measured_inter = false;
            model.have_inter = false;
            model.after_cut = true;
        }
        if (inter) {
            model.complexity_inter = if (model.measured_inter) model.complexity_inter * (1 - blur) + model.complexity * blur else model.complexity;
            model.measured_inter = true;
        }
        return model.choose(inter);
    }

    fn choose(model: *TableModel, inter: bool) i32 {
        const gop: f64 = @floatFromInt(@max(1, model.gop));
        const complexity_key = if (!inter) model.complexity else model.complexity_inter / first_share;
        const complexity_inter = if (model.measured_inter) model.complexity_inter else model.complexity * first_share;
        const gop_bits = gop * model.frame_bits;
        var wanted = (model.coeff[0] * complexity_key * ip_ratio + (gop - 1) * model.coeff[1] * complexity_inter) / gop_bits;
        if (!inter) {
            wanted /= ip_ratio;
        } else {
            wanted *= pow(model.complexity / complexity_inter, complexity_weight);
        }
        const over = (model.spent - model.wanted) / (2 * model.bit_rate);
        wanted *= @max(0.5, @min(2.0, 1 + over));
        if (inter and model.have_inter) wanted = @max(model.last_step_inter / 1.4142135623730951, @min(model.last_step_inter * 1.4142135623730951, wanted));
        const coeff = model.coeff[@intFromBool(inter)];
        const most_bits = model.fill - 0.1 * model.buffer;
        const least_bits = model.fill + model.frame_bits - 0.95 * model.buffer;
        const bits = coeff * model.complexity / wanted;
        if (bits > most_bits) wanted = coeff * model.complexity / @max(most_bits, model.frame_bits * 0.1);
        if (bits < least_bits) wanted = @min(wanted, coeff * model.complexity / least_bits);
        model.qindex = @max(model.qindex_min, @min(model.qindex_max, model.qindexOf(wanted)));
        model.expected = coeff * model.complexity / model.step(model.qindex);
        return model.qindex;
    }

    fn again(model: *TableModel, bits: u64) bool {
        if (!model.average or model.kind != ve.VERATE_INTER or !model.after_cut) return false;
        model.after_cut = false;
        const taken: f64 = @floatFromInt(bits);
        if (taken <= again_factor * model.expected or taken <= model.frame_bits) return false;
        model.coeff[1] = taken * model.step(model.qindex) / model.complexity;
        model.learned[1] = true;
        const qindex = model.qindex;
        const expected = model.expected;
        if (model.choose(true) > qindex) return true;
        model.qindex = qindex;
        model.expected = expected;
        return false;
    }

    fn fits(model: *const TableModel, bits: u64) bool {
        return !model.average or @as(f64, @floatFromInt(bits)) <= model.fill;
    }

    fn coarser(model: *TableModel) bool {
        if (!model.average or model.qindex >= model.qindex_max) return false;
        const next = @max(model.qindex + 1, model.qindexOf(model.step(model.qindex) * 1.5));
        model.qindex = @min(model.qindex_max, next);
        model.expected = model.coeff[@intFromBool(model.kind == ve.VERATE_INTER)] * model.complexity / model.step(model.qindex);
        return true;
    }

    fn coded(model: *TableModel, bits: u64) void {
        const taken: f64 = @floatFromInt(bits);
        if (!model.average) return;
        const frame_step = model.step(model.qindex);
        const coeff = taken * frame_step / model.complexity;
        const index = @intFromBool(model.kind == ve.VERATE_INTER);
        model.coeff[index] = if (model.learned[index]) model.coeff[index] * (1 - learn) + coeff * learn else coeff;
        model.learned[index] = true;
        if (index == 1) {
            model.last_step_inter = frame_step;
            model.have_inter = true;
            model.after_cut = false;
        }
        model.spent += taken;
        model.wanted += model.frame_bits;
        model.fill -= taken;
        model.least_fill = @min(model.least_fill, model.fill);
        model.fill += model.frame_bits;
        model.most_fill = @max(model.most_fill, model.fill);
        model.fill = @min(model.fill, model.buffer);
    }

    fn recount(model: *TableModel, extra: f64) void {
        if (!model.average) return;
        model.spent += extra;
        model.fill -= extra;
        model.least_fill = @min(model.least_fill, model.fill);
        model.fill = @min(model.fill, model.buffer);
    }
};

/// The kind of a run's picture `index`: a key picture every `gop`, a cut
/// at random one time in sixteen between, an inter picture otherwise.
fn pictureKind(random: *Random, index: usize, gop: u32) u32 {
    if (index % gop == 0) return ve.VERATE_KEY;
    return if (random.within(0, 15) == 0) ve.VERATE_CUT else ve.VERATE_INTER;
}

/// A table of rising steps, eight times each, as a codec's might be.
fn stepTable() [256]u16 {
    var table: [256]u16 = undefined;
    for (&table, 0..) |*entry, index| entry.* = @intFromFloat(@round(32.0 * @exp2(@as(f64, @floatFromInt(index)) / 40.0)));
    return table;
}

fn expectSame(a: f64, b: f64) !void {
    try testing.expectEqual(@as(u64, @bitCast(a)), @as(u64, @bitCast(b)));
}

test "in a QP's scale the control is the model, picture by picture and row by row" {
    var rig: Rig = .{};
    try rig.init();
    var random: Random = .{ .seed = 0xC0FFEE };
    for (0..16) |run| {
        const average = run % 4 != 3;
        const first_coeff: [2]f64 = if (run % 2 == 0) .{ 1.2, 1.0 } else .{ 0.9, 0.7 };
        const bit_rate: f64 = @floatFromInt(random.within(50, 4000) * 1000);
        const buffer = if (run % 3 == 0) bit_rate else bit_rate / 4;
        const rows_on = run % 2 == 1;
        const gop: u32 = @intCast(random.within(1, 120));
        const qp_max: i32 = random.within(40, 51);
        var model: QpModel = .{ .average = average, .qp = 26, .bit_rate = bit_rate, .buffer = buffer, .rate = 25, .gop = gop, .qp_min = 10, .qp_max = qp_max, .rows_on = rows_on, .least_complexity = 64, .coeff = first_coeff };
        model.start();
        var control: ve.VeRateControl = undefined;
        rig.veb.InitRateControl(&control, &.{
            .mode = if (average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_QP,
            .bit_rate = bit_rate,
            .buffer = buffer,
            .rate = 25,
            .gop = gop,
            .quantiser = 26,
            .least = 10,
            .most = qp_max,
            .flags = if (rows_on) ve.VERATEF_ROWS else 0,
            .first_coeff = first_coeff,
            .least_complexity = 64,
        });
        for (0..300) |index| {
            const kind = pictureKind(&random, index, gop);
            const mbs: u32 = 396;
            const mb_rows: u32 = 18;
            const complexity: u64 = @intCast(random.within(0, 3_000_000));
            const qp = model.picture(kind, complexity, mbs, mb_rows);
            try testing.expectEqual(qp, rig.veb.RatePicture(&control, complexity, kind, mbs, mb_rows));
            try testing.expectEqual(qp, control.quantiser);
            try expectSame(model.expected, control.expected);
            // Its rows, the bits so far near the expected share.
            var bits_so_far: u64 = 0;
            var complexity_done: u64 = 0;
            var step_sum: f64 = 0;
            for (0..mb_rows) |row| {
                const row_qp = model.row(@intCast(row), complexity_done, bits_so_far);
                try testing.expectEqual(row_qp, rig.veb.RateRow(&control, complexity_done, bits_so_far, @intCast(row)));
                step_sum += rig.veb.QpStep(@floatFromInt(row_qp));
                complexity_done += complexity / mb_rows;
                bits_so_far += @intCast(random.within(0, @intFromFloat(@min(4e9, model.expected / 9 + 10))));
            }
            var bits: u64 = bits_so_far;
            var mean_step = step_sum / @as(f64, @floatFromInt(mb_rows));
            // One picture in four far dearer than its rows said: after a
            // cut, coded again where it took much more than expected.
            if (random.within(0, 3) == 0) bits = bits * 4 + @as(u64, @intFromFloat(model.picture_bits));
            const recode = model.again(bits, mean_step);
            try testing.expectEqual(recode, rig.veb.RateAgain(&control, bits, mean_step));
            try testing.expectEqual(model.qp, control.quantiser);
            try testing.expectEqual(model.row_qp, control.row_quantiser);
            try expectSame(model.expected, control.expected);
            try expectSame(model.coeff[1], control.coeff[1]);
            if (recode) {
                bits = @intCast(random.within(0, @intFromFloat(@min(4e9, 2 * model.expected + 10))));
                mean_step = rig.veb.QpStep(@floatFromInt(model.qp));
            }
            while (!model.fits(bits)) {
                try testing.expect(!rig.veb.RateFits(&control, bits));
                const again = model.coarser();
                try testing.expectEqual(again, rig.veb.RateCoarser(&control));
                try testing.expectEqual(model.qp, control.quantiser);
                try testing.expectEqual(model.row_qp, control.row_quantiser);
                try expectSame(model.expected, control.expected);
                if (!again) break;
                bits = bits * 2 / 3;
            }
            try testing.expectEqual(model.fits(bits), rig.veb.RateFits(&control, bits));
            model.coded(bits, mean_step);
            rig.veb.RateCoded(&control, bits, mean_step);
            try expectSame(model.fill, control.fill);
            try expectSame(model.least_fill, control.least_fill);
            try expectSame(model.most_fill, control.most_fill);
            try expectSame(model.coeff[0], control.coeff[0]);
            try expectSame(model.coeff[1], control.coeff[1]);
            try expectSame(model.last_qp_p, control.last_inter);
            try expectSame(model.spent, control.spent);
        }
    }
    try rig.deinit();
}

test "in a table's scale the control is the model, frame by frame, its recounts too" {
    var rig: Rig = .{};
    try rig.init();
    const table = stepTable();
    var random: Random = .{ .seed = 0xBEEF };
    var recoded: u32 = 0;
    for (0..12) |run| {
        const average = run % 4 != 3;
        const bit_rate: f64 = @floatFromInt(random.within(50, 4000) * 1000);
        const buffer = if (run % 3 == 0) bit_rate else bit_rate / 3;
        const gop: u32 = @intCast(random.within(1, 120));
        const most: i32 = random.within(180, 255);
        var model: TableModel = .{ .average = average, .qindex = 100, .bit_rate = bit_rate, .buffer = buffer, .rate = 30, .gop = gop, .qindex_min = 1, .qindex_max = most, .least_complexity = 16, .table = &table, .coeff = .{ 1.0, 0.8 } };
        model.start();
        var control: ve.VeRateControl = undefined;
        rig.veb.InitRateControl(&control, &.{
            .mode = if (average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_TABLE,
            .bit_rate = bit_rate,
            .buffer = buffer,
            .rate = 30,
            .gop = gop,
            .quantiser = 100,
            .least = 1,
            .most = most,
            .first_coeff = .{ 1.0, 0.8 },
            .least_complexity = 16,
            .steps = &table,
            .step_count = 256,
            .step_divisor = 8,
        });
        for (0..300) |index| {
            const kind = pictureKind(&random, index, gop);
            const complexity: u64 = @intCast(random.within(0, 5_000_000));
            const qindex = model.frame(kind, complexity, 1584);
            try testing.expectEqual(qindex, rig.veb.RatePicture(&control, complexity, kind, 1584, 0));
            try expectSame(model.expected, control.expected);
            var bits: u64 = @intCast(random.within(0, @intFromFloat(@min(4e9, 3 * bit_rate / 30 + 100))));
            const recode = model.again(bits);
            try testing.expectEqual(recode, rig.veb.RateAgain(&control, bits, 0));
            try testing.expectEqual(model.qindex, control.quantiser);
            try expectSame(model.expected, control.expected);
            try expectSame(model.coeff[1], control.coeff[1]);
            if (recode) {
                recoded += 1;
                bits = @intCast(random.within(0, @intFromFloat(@min(4e9, 2 * model.expected + 10))));
            }
            while (!model.fits(bits)) {
                try testing.expect(!rig.veb.RateFits(&control, bits));
                const again = model.coarser();
                try testing.expectEqual(again, rig.veb.RateCoarser(&control));
                try testing.expectEqual(model.qindex, control.quantiser);
                try expectSame(model.expected, control.expected);
                if (!again) break;
                bits = bits * 3 / 4;
            }
            model.coded(bits);
            rig.veb.RateCoded(&control, bits, 0);
            const extra: f64 = @floatFromInt(random.within(-800, 800));
            model.recount(extra);
            rig.veb.RateRecount(&control, extra);
            try expectSame(model.fill, control.fill);
            try expectSame(model.least_fill, control.least_fill);
            try expectSame(model.most_fill, control.most_fill);
            try expectSame(model.coeff[0], control.coeff[0]);
            try expectSame(model.coeff[1], control.coeff[1]);
            try expectSame(model.last_step_inter, control.last_inter);
            try expectSame(model.spent, control.spent);
        }
    }
    try testing.expect(recoded > 0);
    try rig.deinit();
}

/// The time from one picture of a run to the next: none at all one time
/// in ten, a still stretch of up to two minutes one in ten, one to four
/// pictures' time at 30 a second otherwise.
fn pictureGap(random: *Random) f64 {
    return switch (random.within(0, 9)) {
        0 => 0,
        1 => @as(f64, @floatFromInt(random.within(1, 120_000))) / 1000,
        else => @as(f64, @floatFromInt(random.within(1, 4))) / 30,
    };
}

test "pictures at times of their own: the control is the model, picture by picture and row by row" {
    var rig: Rig = .{};
    try rig.init();
    var random: Random = .{ .seed = 0x7135 };
    for (0..12) |run| {
        const average = run % 4 != 3;
        const bit_rate: f64 = @floatFromInt(random.within(50, 4000) * 1000);
        const buffer = if (run % 3 == 0) bit_rate else bit_rate / 4;
        const rows_on = run % 2 == 1;
        const gop: u32 = @intCast(random.within(1, 600));
        var model: QpModel = .{ .average = average, .qp = 26, .bit_rate = bit_rate, .buffer = buffer, .rate = 30, .gop = gop, .qp_min = 10, .qp_max = 51, .rows_on = rows_on, .least_complexity = 64, .coeff = .{ 1.2, 1.0 }, .times = true };
        model.start();
        var control: ve.VeRateControl = undefined;
        rig.veb.InitRateControl(&control, &.{
            .mode = if (average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_QP,
            .bit_rate = bit_rate,
            .buffer = buffer,
            .rate = 30,
            .gop = gop,
            .quantiser = 26,
            .least = 10,
            .most = 51,
            .flags = ve.VERATEF_TIMES | if (rows_on) ve.VERATEF_ROWS else 0,
            .first_coeff = .{ 1.2, 1.0 },
            .least_complexity = 64,
        });
        for (0..300) |index| {
            if (index != 0) {
                const gap = pictureGap(&random);
                model.elapsed(gap);
                _ = rig.veb.RateElapsed(&control, gap);
                try expectSame(model.fill, control.fill);
                try expectSame(model.most_fill, control.most_fill);
                try expectSame(model.picture_bits, control.picture_bits);
            }
            const kind = pictureKind(&random, index, @min(gop, 30));
            const complexity: u64 = @intCast(random.within(0, 3_000_000));
            const qp = model.picture(kind, complexity, 396, 18);
            try testing.expectEqual(qp, rig.veb.RatePicture(&control, complexity, kind, 396, 18));
            try expectSame(model.expected, control.expected);
            var bits_so_far: u64 = 0;
            var complexity_done: u64 = 0;
            var step_sum: f64 = 0;
            for (0..18) |row| {
                const row_qp = model.row(@intCast(row), complexity_done, bits_so_far);
                try testing.expectEqual(row_qp, rig.veb.RateRow(&control, complexity_done, bits_so_far, @intCast(row)));
                step_sum += rig.veb.QpStep(@floatFromInt(row_qp));
                complexity_done += complexity / 18;
                bits_so_far += @intCast(random.within(0, @intFromFloat(@min(4e9, model.expected / 9 + 10))));
            }
            var bits = bits_so_far;
            if (random.within(0, 3) == 0) bits = bits * 4 + @as(u64, @intFromFloat(@min(4e9, model.picture_bits)));
            const mean_step = step_sum / 18;
            try testing.expectEqual(model.again(bits, mean_step), rig.veb.RateAgain(&control, bits, mean_step));
            try testing.expectEqual(model.qp, control.quantiser);
            while (!model.fits(bits)) {
                try testing.expect(!rig.veb.RateFits(&control, bits));
                const again = model.coarser();
                try testing.expectEqual(again, rig.veb.RateCoarser(&control));
                try testing.expectEqual(model.qp, control.quantiser);
                if (!again) break;
                bits = bits * 2 / 3;
            }
            model.coded(bits, mean_step);
            rig.veb.RateCoded(&control, bits, mean_step);
            try expectSame(model.fill, control.fill);
            try expectSame(model.least_fill, control.least_fill);
            try expectSame(model.most_fill, control.most_fill);
            try expectSame(model.coeff[0], control.coeff[0]);
            try expectSame(model.coeff[1], control.coeff[1]);
            try expectSame(model.spent, control.spent);
            try expectSame(model.wanted, control.wanted);
        }
    }
    try rig.deinit();
}

/// A control for a second's bits at 1 Mbit/s through a buffer as large,
/// pictures at times of their own, at most 30 a second.
fn timedControl(rig: *Rig, control: *ve.VeRateControl) void {
    rig.veb.InitRateControl(control, &.{
        .mode = ve.VERATE_AVERAGE,
        .scale = ve.VERATE_QP,
        .bit_rate = 1_000_000,
        .buffer = 1_000_000,
        .rate = 30,
        .gop = 300,
        .quantiser = 26,
        .least = 10,
        .most = 51,
        .flags = ve.VERATEF_TIMES,
        .first_coeff = .{ 1.0, 1.0 },
        .least_complexity = 0,
    });
}

test "RateElapsed: the time brings its bits into the buffer, up to its size, and only what it held is owed" {
    var rig: Rig = .{};
    try rig.init();
    var control: ve.VeRateControl = undefined;
    timedControl(&rig, &control);
    try testing.expectEqual(@as(f64, 900_000), control.fill);
    control.fill = 200_000;
    try testing.expect(!rig.veb.RateElapsed(&control, 0.5));
    try testing.expectEqual(@as(f64, 700_000), control.fill);
    try testing.expectEqual(@as(f64, 500_000), control.wanted);
    try testing.expectEqual(@as(f64, 500_000), control.picture_bits);
    // A still minute: the buffer full, what it had room for owed - and a
    // key picture due, 300 pictures' time at 30 a second passed.
    try testing.expect(rig.veb.RateElapsed(&control, 60));
    try testing.expectEqual(@as(f64, 1_000_000), control.fill);
    try testing.expectEqual(@as(f64, 800_000), control.wanted);
    try testing.expectEqual(@as(f64, 60_000_000), control.picture_bits);
    try testing.expectEqual(@as(f64, 60_700_000), control.most_fill);
    // A picture at no distance is budgeted as one at the rate, and so is
    // one said to come before the last.
    _ = rig.veb.RateElapsed(&control, 0);
    try expectSame(1_000_000.0 / 30.0, control.picture_bits);
    _ = rig.veb.RateElapsed(&control, -1);
    try expectSame(1_000_000.0 / 30.0, control.picture_bits);
    // Coded, the picture takes its bits and brings none; a key picture
    // starts the time to the next again.
    _ = rig.veb.RatePicture(&control, 100_000, ve.VERATE_KEY, 396, 18);
    try testing.expectEqual(@as(f64, 0), control.since_key);
    rig.veb.RateCoded(&control, 300_000, rig.veb.QpStep(@floatFromInt(control.quantiser)));
    try testing.expectEqual(@as(f64, 700_000), control.fill);
    try testing.expectEqual(@as(f64, 800_000), control.wanted);
    // A key picture due 300 pictures' time at 30 a second after the
    // last, to half a picture's time: 9.983 s is not yet, 9.984 s is.
    try testing.expect(!rig.veb.RateElapsed(&control, 9.983));
    _ = rig.veb.RatePicture(&control, 100_000, ve.VERATE_INTER, 396, 18);
    try testing.expect(rig.veb.RateElapsed(&control, 0.001));
    _ = rig.veb.RatePicture(&control, 100_000, ve.VERATE_CUT, 396, 18);
    try testing.expect(!rig.veb.RateElapsed(&control, 9.9));
    // Without VERATEF_TIMES the time changes nothing and no key picture
    // is due by it; under a constant quantiser the buffer stays, the key
    // pictures are counted in time all the same.
    const fill = control.fill;
    control.settings.flags = 0;
    try testing.expect(!rig.veb.RateElapsed(&control, 30));
    try testing.expectEqual(fill, control.fill);
    control.settings.flags = ve.VERATEF_TIMES;
    control.settings.mode = ve.VERATE_CONSTANT;
    try testing.expect(rig.veb.RateElapsed(&control, 3));
    try testing.expectEqual(fill, control.fill);
    try rig.deinit();
}

/// What a sparse desktop made of the rate control: each second's bits,
/// the quantiser of the picture after the still second and of the one
/// before it, and the mean quantiser of the pictures at two a second and
/// of those in motion around them.
const Sparse = struct {
    seconds: [20]f64 = @splat(0),
    before_still: i32 = 0,
    after_still: i32 = 0,
    sparse_qp: f64 = 0,
    motion_qp: f64 = 0,
    least_fill: f64 = 0,
    /// The tick of the second key picture.
    second_key: u32 = 0,
};

/// A desktop recorded for 20 s at most 30 pictures a second, a picture
/// only when something changed: motion for 3 s, a still second, motion
/// for 4 s, 4 s of a small change twice a second, motion to the end; a
/// key picture every 10 s of time - by RateElapsed where the control
/// is given the times, by the ticks where not. Each picture takes the bits the
/// model says at its quantiser with coefficients of its own, its detail
/// varying by up to a fifth; a picture too large for the buffer coded
/// again, coarser.
fn sparseDesktop(rig: *Rig, flags: u32) Sparse {
    var control: ve.VeRateControl = undefined;
    timedControl(rig, &control);
    control.settings.flags = flags;
    var random: Random = .{ .seed = 0xDE5C };
    var made: Sparse = .{};
    var last_tick: ?u32 = null;
    var last_key: u32 = 0;
    var sparse: [2]f64 = .{ 0, 0 };
    var motion: [2]f64 = .{ 0, 0 };
    for (0..600) |tick_index| {
        const tick: u32 = @intCast(tick_index);
        const shown = (tick < 90) or (tick >= 120 and tick < 240) or (tick >= 240 and tick < 360 and tick % 15 == 0) or tick >= 360;
        if (!shown) continue;
        var key = last_tick == null;
        if (last_tick) |before| {
            const due = rig.veb.RateElapsed(&control, @as(f64, @floatFromInt(tick - before)) / 30);
            // Counted in time where the pictures' times are the control's.
            key = if (flags & ve.VERATEF_TIMES != 0) due else tick - last_key >= 300;
        }
        const detail: u64 = if (key) 3_000_000 else if (tick >= 240 and tick < 360) 300_000 else 1_500_000;
        const complexity = detail * @as(u64, @intCast(random.within(80, 120))) / 100;
        var qp = rig.veb.RatePicture(&control, complexity, if (key) ve.VERATE_KEY else ve.VERATE_INTER, 396, 18);
        const coeff: f64 = if (key) 1.0 else 0.8;
        var bits: u64 = @intFromFloat(coeff * @as(f64, @floatFromInt(complexity)) / rig.veb.QpStep(@floatFromInt(qp)));
        while (!rig.veb.RateFits(&control, bits) and rig.veb.RateCoarser(&control)) {
            qp = control.quantiser;
            bits = @intFromFloat(coeff * @as(f64, @floatFromInt(complexity)) / rig.veb.QpStep(@floatFromInt(qp)));
        }
        rig.veb.RateCoded(&control, bits, rig.veb.QpStep(@floatFromInt(qp)));
        made.seconds[tick / 30] += @floatFromInt(bits);
        if (tick == 89) made.before_still = qp;
        if (tick == 120) made.after_still = qp;
        if (tick >= 240 and tick < 360) {
            sparse[0] += @floatFromInt(qp);
            sparse[1] += 1;
        } else if (tick >= 150 and tick < 240 or tick >= 390 and tick < 480) {
            motion[0] += @floatFromInt(qp);
            motion[1] += 1;
        }
        last_tick = tick;
        if (key and tick != 0 and made.second_key == 0) made.second_key = tick;
        if (key) last_key = tick;
    }
    made.sparse_qp = sparse[0] / sparse[1];
    made.motion_qp = motion[0] / motion[1];
    made.least_fill = control.least_fill;
    return made;
}

test "a sparse desktop at 1 Mbit/s: each second of motion near the rate, the sparse ones far below, the buffer never dry, the picture after a still second finer" {
    var rig: Rig = .{};
    try rig.init();
    const timed = sparseDesktop(&rig, ve.VERATEF_TIMES);
    const counted = sparseDesktop(&rig, 0);
    // Measured: 1.07, 0.95, 0.98 Mbit in the first seconds, nothing in
    // the still one, 1.04 to 1.00 after it; 0.02 to 0.07 in the sparse
    // seconds but the key picture's; 1.15 in the second motion comes back
    // in - the sparse pictures' fine quantiser climbed out of, three QPs
    // a picture -, 0.97 to 1.01 after it.
    var total: f64 = 0;
    for (timed.seconds, 0..) |bits, second| {
        total += bits;
        switch (second) {
            3 => try testing.expectEqual(@as(f64, 0), bits),
            8, 9, 11 => try testing.expect(bits < 100_000),
            10 => {},
            else => try testing.expect(bits > 900_000 and bits < 1_200_000),
        }
    }
    try testing.expect(total < 20 * 1_000_000);
    try testing.expect(timed.least_fill > 500_000);
    // The picture after the still second: finer than the one before it,
    // which the pictures counted alone give no more bits than any.
    try testing.expectEqual(@as(i32, 36), timed.before_still);
    try testing.expectEqual(@as(i32, 33), timed.after_still);
    try testing.expectEqual(@as(i32, 35), counted.after_still);
    try testing.expect(timed.sparse_qp < timed.motion_qp - 8);
    // The second key picture ten seconds in, by the time.
    try testing.expectEqual(@as(u32, 300), timed.second_key);
    try rig.deinit();
}

test "after a cut a busy scene's first inter picture is not held to a still scene's QP, nor measured with it" {
    var rig: Rig = .{};
    try rig.init();
    // Coded each at the bits it was expected to take: the coefficients
    // stay the first, and only the kind tells the two runs apart.
    var quantisers: [2]i32 = undefined;
    for ([_]u32{ ve.VERATE_KEY, ve.VERATE_CUT }, &quantisers) |cut_kind, *quantiser| {
        var control: ve.VeRateControl = undefined;
        rig.veb.InitRateControl(&control, &.{
            .mode = ve.VERATE_AVERAGE,
            .scale = ve.VERATE_QP,
            .bit_rate = 1_000_000,
            .buffer = 10_000_000,
            .rate = 25,
            .gop = 1000,
            .quantiser = 26,
            .least = 10,
            .most = 51,
            .flags = 0,
            .first_coeff = .{ 1.0, 1.0 },
            .least_complexity = 0,
        });
        // A key picture, then a still scene: the QP comes down to the least.
        var kind: u32 = ve.VERATE_KEY;
        for (0..51) |index| {
            const complexity: u64 = if (index == 0) 2_000_000 else 20_000;
            _ = rig.veb.RatePicture(&control, complexity, kind, 396, 18);
            rig.veb.RateCoded(&control, @intFromFloat(control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser)));
            kind = ve.VERATE_INTER;
        }
        try testing.expectEqual(@as(f64, 10), control.last_inter);
        // The new scene's first picture, a key picture, then its first
        // inter picture, as busy.
        _ = rig.veb.RatePicture(&control, 2_000_000, cut_kind, 396, 18);
        try testing.expectEqual(cut_kind == ve.VERATE_KEY, control.measured_inter);
        rig.veb.RateCoded(&control, @intFromFloat(control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser)));
        quantiser.* = rig.veb.RatePicture(&control, 2_000_000, ve.VERATE_INTER, 396, 18);
        // The busy picture is the inter pictures' complexity after a cut,
        // a fifth of it blurred in after a key picture.
        try expectSame(if (cut_kind == ve.VERATE_CUT) 2_000_000 else 20_000 * 0.8 + 2_000_000 * 0.2, control.complexity_inter);
    }
    // Held to three QPs above the still scene's after a key picture; as
    // the budget says after a cut.
    try testing.expectEqual(@as(i32, 13), quantisers[0]);
    try testing.expect(quantisers[1] > 20);
    try rig.deinit();
}

/// A control after a still scene - a key picture, then fifty inter
/// pictures of little detail, each coded at the bits it was expected to
/// take, the QP at the least - and the new scene's first picture, of
/// `kind`, coded as expected; then its first inter picture of
/// `complexity` planned. Its quantiser.
fn afterStillScene(rig: *Rig, control: *ve.VeRateControl, mode: u32, kind: u32, complexity: u64) i32 {
    rig.veb.InitRateControl(control, &.{
        .mode = mode,
        .scale = ve.VERATE_QP,
        .bit_rate = 1_000_000,
        .buffer = 10_000_000,
        .rate = 25,
        .gop = 1000,
        .quantiser = 26,
        .least = 10,
        .most = 51,
        .flags = 0,
        .first_coeff = .{ 1.0, 1.0 },
        .least_complexity = 0,
    });
    var picture_kind: u32 = ve.VERATE_KEY;
    for (0..51) |index| {
        _ = rig.veb.RatePicture(control, if (index == 0) 2_000_000 else 20_000, picture_kind, 396, 18);
        rig.veb.RateCoded(control, @intFromFloat(control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser)));
        picture_kind = ve.VERATE_INTER;
    }
    _ = rig.veb.RatePicture(control, 2_000_000, kind, 396, 18);
    rig.veb.RateCoded(control, @intFromFloat(control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser)));
    return rig.veb.RatePicture(control, complexity, ve.VERATE_INTER, 396, 18);
}

test "RateAgain: a new scene's first inter picture ten times dearer than expected is coded again at its own quantiser; 1.8 times is kept, and only once" {
    var rig: Rig = .{};
    try rig.init();
    var control: ve.VeRateControl = undefined;
    // Ten times what was expected: the coefficient its bits show, a
    // quantiser near 6 * log2(10) coarser; asked again, kept.
    const first = afterStillScene(&rig, &control, ve.VERATE_AVERAGE, ve.VERATE_CUT, 2_000_000);
    const expected = control.expected;
    const step = rig.veb.QpStep(@floatFromInt(first));
    const coeff = control.coeff[1];
    try testing.expect(control.after_cut);
    try testing.expect(rig.veb.RateAgain(&control, @intFromFloat(10 * expected), step));
    try testing.expect(!control.after_cut);
    try testing.expectApproxEqRel(10 * coeff, control.coeff[1], 1e-4);
    try testing.expect(control.quantiser >= first + 18 and control.quantiser <= first + 22);
    try testing.expectEqual(control.quantiser, control.row_quantiser);
    try expectSame(control.coeff[1] * control.complexity / rig.veb.QpStep(@floatFromInt(control.quantiser)), control.expected);
    const again = control.quantiser;
    try testing.expect(!rig.veb.RateAgain(&control, @intFromFloat(10 * control.expected), rig.veb.QpStep(@floatFromInt(again))));
    try testing.expectEqual(again, control.quantiser);
    // Coded, the next inter picture is no cut's first.
    rig.veb.RateCoded(&control, @intFromFloat(control.expected), rig.veb.QpStep(@floatFromInt(again)));
    _ = rig.veb.RatePicture(&control, 2_000_000, ve.VERATE_INTER, 396, 18);
    try testing.expect(!rig.veb.RateAgain(&control, @intFromFloat(10 * control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser))));

    // 1.8 times what was expected is kept as it is.
    _ = afterStillScene(&rig, &control, ve.VERATE_AVERAGE, ve.VERATE_CUT, 2_000_000);
    const kept = control.quantiser;
    try testing.expect(!rig.veb.RateAgain(&control, @intFromFloat(1.8 * control.expected), rig.veb.QpStep(@floatFromInt(kept))));
    try testing.expectEqual(kept, control.quantiser);
    try expectSame(coeff, control.coeff[1]);
    // So is one dearer than expected but within its share of the bit
    // rate: a still new scene.
    _ = afterStillScene(&rig, &control, ve.VERATE_AVERAGE, ve.VERATE_CUT, 2_000);
    try testing.expect(10 * control.expected < control.picture_bits);
    try testing.expect(!rig.veb.RateAgain(&control, @intFromFloat(10 * control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser))));
    // A key picture that is no cut, and a constant quantiser: nothing is
    // coded again.
    _ = afterStillScene(&rig, &control, ve.VERATE_AVERAGE, ve.VERATE_KEY, 2_000_000);
    try testing.expect(!rig.veb.RateAgain(&control, @intFromFloat(10 * control.expected), rig.veb.QpStep(@floatFromInt(control.quantiser))));
    _ = afterStillScene(&rig, &control, ve.VERATE_CONSTANT, ve.VERATE_CUT, 2_000_000);
    try testing.expect(!rig.veb.RateAgain(&control, 1_000_000_000, 1));
    try testing.expectEqual(@as(i32, 26), control.quantiser);
    try rig.deinit();
}

test "SceneCut: an inter picture as dear as a key picture and further from its reference than noise" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    // A cut; at the bounds; a busy picture; still noise; a still picture;
    // a picture with no detail.
    try testing.expect(veb.SceneCut(1000, 1000, 5000));
    try testing.expect(veb.SceneCut(1000, 986, 2000));
    try testing.expect(!veb.SceneCut(1000, 984, 2000));
    try testing.expect(!veb.SceneCut(1000, 990, 1999));
    try testing.expect(!veb.SceneCut(1000, 975, 2500));
    try testing.expect(!veb.SceneCut(1000, 1000, 1414));
    try testing.expect(!veb.SceneCut(1000, 300, 300));
    try testing.expect(!veb.SceneCut(0, 0, 0));
    try testing.expect(!veb.SceneCut(0, 10, 50));
    try rig.deinit();
}

/// A picture of `size` x `size` samples: a scene's light, brighter in
/// some places than in others, and over it waves of `scale` samples
/// across or so - `scene` choosing both -, moved `shift` samples right,
/// brightened by `lift`, and noise of up to `grain` either way on each
/// sample.
fn madeUp(samples: []u8, size: usize, scene: u32, scale: f64, shift: f64, lift: f64, grain: i32, random: *Random) void {
    for (0..size) |y| {
        for (0..size) |x| {
            const left = @as(f64, @floatFromInt(x)) - shift;
            const top: f64 = @floatFromInt(y);
            const across = left / scale;
            const down = top / scale;
            const wave = if (scene == 0)
                50 * @cos(left / 23) + 14 * @sin(across * 1.3) + 10 * @sin(down * 0.9 + across * 0.4)
            else
                -50 * @cos(top / 19 + left / 31) + 16 * @sin(across * 0.5 + down * 1.7) * @cos(down * 0.8);
            const noise: f64 = if (grain > 0) @floatFromInt(random.within(-grain, grain)) else 0;
            samples[y * size + x] = @intFromFloat(@max(0, @min(255, @round(128 + lift + wave + noise))));
        }
    }
}

test "PictureCut: a new scene is a cut; the same scene moved, brightened a little or under new noise, still noise and a flat picture are not" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    const size = 128;
    var random: Random = .{ .seed = 0x5CE7E };
    var before: [size * size]u8 = undefined;
    var after: [size * size]u8 = undefined;
    madeUp(&before, size, 0, 6, 0, 0, 2, &random);
    // Another scene, sharp or smooth.
    madeUp(&after, size, 1, 6, 0, 0, 2, &random);
    try testing.expect(veb.PictureCut(&after, size, &before, size, size, size));
    madeUp(&after, size, 1, 3, 0, 0, 2, &random);
    try testing.expect(veb.PictureCut(&after, size, &before, size, size, size));
    // The same scene: moved by one and by two samples, a little brighter,
    // its noise new.
    for ([_]f64{ 1, 2 }) |shift| {
        madeUp(&after, size, 0, 6, shift, 0, 2, &random);
        try testing.expect(!veb.PictureCut(&after, size, &before, size, size, size));
    }
    madeUp(&after, size, 0, 6, 0, 4, 2, &random);
    try testing.expect(!veb.PictureCut(&after, size, &before, size, size, size));
    madeUp(&after, size, 0, 6, 0, 0, 2, &random);
    try testing.expect(!veb.PictureCut(&after, size, &before, size, size, size));
    // Noise alone, new in each picture: its reference is no help, but it
    // is no further from it than noise is.
    for (&before) |*sample| sample.* = @intCast(128 + random.within(-40, 40));
    for (&after) |*sample| sample.* = @intCast(128 + random.within(-40, 40));
    try testing.expect(!veb.PictureCut(&after, size, &before, size, size, size));
    // A flat picture after another: nothing to weigh.
    @memset(&before, 60);
    @memset(&after, 200);
    try testing.expect(!veb.PictureCut(&after, size, &before, size, size, size));
    // Only the areas wholly inside are weighed: none in a picture 15
    // samples high.
    madeUp(&before, size, 0, 6, 0, 0, 2, &random);
    madeUp(&after, size, 1, 6, 0, 0, 2, &random);
    try testing.expect(!veb.PictureCut(&after, size, &before, size, size, 15));
    try testing.expect(veb.PictureCut(&after, size, &before, size, 16, 16));
    try rig.deinit();
}

test "PictureCut and a flash: a white picture is no cut, the scene after it one - but none after the picture before the flash; the scene lit half the way to white is one" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    const size = 128;
    var random: Random = .{ .seed = 0xF1A54 };
    var scene: [size * size]u8 = undefined;
    var flash: [size * size]u8 = undefined;
    var back: [size * size]u8 = undefined;
    madeUp(&scene, size, 0, 6, 0, 0, 2, &random);
    madeUp(&back, size, 0, 6, 0, 0, 2, &random);
    @memset(&flash, 235);
    try testing.expect(!veb.PictureCut(&flash, size, &scene, size, size, size));
    try testing.expect(veb.PictureCut(&back, size, &flash, size, size, size));
    try testing.expect(!veb.PictureCut(&back, size, &scene, size, size, size));
    for (&flash, scene) |*sample, lit| sample.* = lit + (255 - lit) / 2;
    try testing.expect(veb.PictureCut(&flash, size, &scene, size, size, size));
    try testing.expect(veb.PictureCut(&back, size, &flash, size, size, size));
    try rig.deinit();
}

test "InitCutMeasure: a picture reduced as far as leaves 480 samples across, by 16 at the most; one too small is not measured" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    var measure: ve.VeCutMeasure = undefined;
    const sizes = [_][4]u32{
        // width, height, shift, the reduced picture's bytes
        .{ 959, 540, 0, 959 * 540 },
        .{ 960, 540, 1, 480 * 270 },
        .{ 1280, 720, 1, 640 * 360 },
        .{ 1920, 1080, 2, 480 * 270 },
        .{ 3840, 2160, 3, 480 * 270 },
        .{ 8192, 4320, 4, 512 * 270 },
    };
    for (sizes) |size| {
        try testing.expectEqual(@as(usize, 2 * size[3]), veb.InitCutMeasure(&measure, size[0], size[1]));
        try testing.expectEqual(size[2], measure.shift);
        try testing.expectEqual(size[0] >> @intCast(size[2]), measure.width);
        try testing.expectEqual(size[1] >> @intCast(size[2]), measure.height);
        try testing.expect(measure.planes == null and !measure.kept);
    }
    // No 16x16 area in the reduced picture: nothing to measure, and no
    // cut where nothing was given.
    try testing.expectEqual(@as(usize, 0), veb.InitCutMeasure(&measure, 1920, 60));
    var flat: [64]u8 = @splat(0);
    try testing.expect(!veb.MeasureCut(&measure, &flat, 0, true));
    veb.KeepCutPicture(&measure);
    try testing.expect(!measure.kept);
    try testing.expectEqual(@as(usize, 0), veb.InitCutMeasure(&measure, 15, 600));
    try rig.deinit();
}

test "MeasureCut: each reduced sample the rounded mean of its square, at every shift, the columns past the last 16 together" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    var random: Random = .{ .seed = 0x5EED };
    for (0..5) |by| {
        const shift: u5 = @intCast(by);
        const side = @as(usize, 1) << shift;
        // 485 reduced samples across, so that the last 5 are past the
        // last 16; and a pitch wider than the picture.
        const width: u32 = @intCast((if (shift == 0) 485 else 485 * side) + side - 1);
        const height: u32 = @intCast(16 * side);
        const pitch = width + 3;
        const source = try testing.allocator.alloc(u8, pitch * height);
        defer testing.allocator.free(source);
        for (source) |*sample| sample.* = @intCast(random.within(0, 255));
        var measure: ve.VeCutMeasure = undefined;
        const bytes = veb.InitCutMeasure(&measure, width, height);
        try testing.expectEqual(@as(u32, shift), measure.shift);
        try testing.expectEqual(@as(u32, 485), measure.width);
        const planes = try testing.allocator.alloc(u8, bytes);
        defer testing.allocator.free(planes);
        measure.planes = planes.ptr;
        // Twice: the second into the other half, the first kept.
        for (0..2) |round| {
            try testing.expect(!veb.MeasureCut(&measure, source.ptr, pitch, false));
            const reduced = planes[measure.current * measure.width * measure.height ..];
            for (0..measure.height) |row| {
                for (0..measure.width) |column| {
                    var sum: u32 = 0;
                    for (0..side) |down| {
                        for (0..side) |across| sum += source[(row * side + down) * pitch + column * side + across];
                    }
                    const mean = (sum + ((@as(u32, 1) << (2 * shift)) >> 1)) >> (2 * shift);
                    try testing.expectEqual(@as(u8, @intCast(mean)), reduced[row * measure.width + column]);
                }
            }
            if (round == 0) veb.KeepCutPicture(&measure);
            try testing.expectEqual(@as(u32, 1), measure.current);
        }
    }
    try rig.deinit();
}

/// A picture `width` x `height` of broad stripes across, 64 samples
/// apart, over waves down and a little grain, moved `pan` samples left;
/// `scene` 1 another picture: slow waves, without the stripes.
fn striped(samples: []u8, width: usize, height: usize, pan: f64, scene: u32, random: *Random) void {
    for (0..height) |y| {
        for (0..width) |x| {
            const across = @as(f64, @floatFromInt(x)) + pan;
            const down: f64 = @floatFromInt(y);
            const wave = if (scene == 0)
                60 * @sin(across * 2 * std.math.pi / 64) + 20 * @sin(down / 9)
            else
                70 * @sin(down / 37 + across / 151) + 25 * @cos(across / 53);
            samples[y * width + x] = @intFromFloat(@max(0, @min(255, @round(128 + wave + @as(f64, @floatFromInt(random.within(-2, 2)))))));
        }
    }
}

test "MeasureCut and KeepCutPicture: a fast pan is no cut reduced, where the whole picture is one; a new scene is; nothing before a picture is kept or where none is asked; a picture measured again is weighed against the same one" {
    var rig: Rig = .{};
    try rig.init();
    const veb = rig.veb;
    const width = 1920;
    const height = 256;
    var random: Random = .{ .seed = 0x9A2 };
    const before = try testing.allocator.alloc(u8, width * height);
    defer testing.allocator.free(before);
    const panned = try testing.allocator.alloc(u8, width * height);
    defer testing.allocator.free(panned);
    const other = try testing.allocator.alloc(u8, width * height);
    defer testing.allocator.free(other);
    striped(before, width, height, 0, 0, &random);
    striped(panned, width, height, 16, 0, &random);
    striped(other, width, height, 0, 1, &random);
    var measure: ve.VeCutMeasure = undefined;
    const planes = try testing.allocator.alloc(u8, veb.InitCutMeasure(&measure, width, height));
    defer testing.allocator.free(planes);
    measure.planes = planes.ptr;
    // Whole, the pan's stripes lie a quarter of their spacing off.
    try testing.expect(veb.PictureCut(panned.ptr, width, before.ptr, width, width, height));
    // Nothing kept yet, then not asked.
    try testing.expect(!veb.MeasureCut(&measure, before.ptr, width, true));
    veb.KeepCutPicture(&measure);
    try testing.expect(!veb.MeasureCut(&measure, other.ptr, width, false));
    // Asked: the other scene is a cut, the pan none - and the other
    // scene, measured again without being kept, a cut again.
    try testing.expect(veb.MeasureCut(&measure, other.ptr, width, true));
    try testing.expect(!veb.MeasureCut(&measure, panned.ptr, width, true));
    try testing.expect(veb.MeasureCut(&measure, other.ptr, width, true));
    veb.KeepCutPicture(&measure);
    try testing.expect(!veb.MeasureCut(&measure, other.ptr, width, true));
    try rig.deinit();
}

test "StepIndex is the nearest step by ratio, the lowest of the nearest" {
    var rig: Rig = .{};
    try rig.init();
    const table = stepTable();
    const model: TableModel = .{ .average = false, .qindex = 0, .bit_rate = 0, .buffer = 0, .rate = 1, .gop = 1, .qindex_min = 0, .qindex_max = 255, .least_complexity = 0, .table = &table, .coeff = .{ 1, 1 } };
    var wanted: f64 = 0.5;
    while (wanted < 20000) : (wanted *= 1.0137) {
        try testing.expectEqual(@as(u32, @intCast(model.qindexOf(wanted))), rig.veb.StepIndex(&table, 256, 8, wanted));
    }
    // Repeated steps: the first of them.
    const repeated = [_]u16{ 8, 16, 16, 16, 32 };
    try testing.expectEqual(@as(u32, 1), rig.veb.StepIndex(&repeated, 5, 8, 2.1));
    try testing.expectEqual(@as(u32, 4), rig.veb.StepIndex(&repeated, 5, 8, 900));
    try testing.expectEqual(@as(u32, 0), rig.veb.StepIndex(&repeated, 5, 8, 0.01));
    try rig.deinit();
}

test "lambda and the step are their formulas: a SATD lambda table in sixteenths as it was made at compile time" {
    var rig: Rig = .{};
    try rig.init();
    const compiled: [52]u32 = comptime blk: {
        var table: [52]u32 = undefined;
        for (&table, 0..) |*entry, qp| {
            const value: f64 = @sqrt(0.85 * @exp2((@as(f64, @floatFromInt(qp)) - 12.0) / 3.0));
            entry.* = @max(1, @as(u32, @intFromFloat(@round(value * 16.0))));
        }
        break :blk table;
    };
    for (compiled, 0..) |entry, qp| {
        const lambda = rig.veb.QpLambda(@floatFromInt(qp), 0.85);
        try testing.expectEqual(entry, @max(1, @as(u32, @intFromFloat(@round(@sqrt(lambda) * 16.0)))));
    }
    var qp: i32 = -12;
    while (qp <= 63) : (qp += 1) {
        const base = 0.57 * @exp2(@as(f64, @floatFromInt(qp - 12)) / 3.0);
        try expectSame(base, rig.veb.QpLambda(@floatFromInt(qp), 0.57));
        try expectSame(@exp2((@as(f64, @floatFromInt(qp)) - 4) / 6), rig.veb.QpStep(@floatFromInt(qp)));
    }
    try testing.expectEqual(@as(f64, 1), rig.veb.QpStep(4));
    try testing.expectEqual(@as(f64, 2), rig.veb.QpStep(10));
    try rig.deinit();
}
