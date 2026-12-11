// SPDX-License-Identifier: MIT
//! What the rate control's calls share: the model's constants, the step
//! of a QP and the QP of a step, and a table's step of an index and the
//! index of a step.

const sdk = @import("sdk");
const ve = sdk.videoencode;

/// A key picture's step against an inter picture's: three QPs finer.
pub const key_ratio: f64 = 1.4142135623730951;
/// How far an inter picture's own complexity moves its step from the
/// running mean's: 0 not at all (constant quality), 1 wholly (constant
/// bits).
pub const complexity_weight: f64 = 0.4;
/// How much a new picture weighs in the coefficients' running means,
/// and in the inter pictures' complexity's.
pub const learn: f64 = 0.5;
pub const blur: f64 = 0.2;
/// The most an inter picture's quantiser moves from the last one's but
/// for the buffer: three QPs, or a step's factor of the same.
pub const most_change_qp: f64 = 3;
pub const most_change_factor: f64 = 1.4142135623730951;
/// An inter picture's complexity against a key picture's, before any
/// inter picture was measured.
pub const first_inter_share: f64 = 0.3;
/// A picture starts a new scene (SceneCut) where its reference predicts
/// it hardly better than its areas' own means do - its complexity as an
/// inter picture at least this share of its complexity as a key
/// picture -
pub const cut_inter_share: f64 = 0.985;
/// - and where it lies at least this many times its complexity as a key
/// picture from the reference: further than noise does, some 1.4 times.
pub const cut_difference: f64 = 2;

/// The first inter picture after a cut is coded again (RateAgain) where
/// it took more than this many times the bits it was expected to take -
/// the first inter pictures after the cuts measured took 0.1 to 1.4
/// times, but for those of a busy scene after a quiet one: 1.9 to 13 -
pub const again_factor: f64 = 2;
/// - and more than this many pictures' share of the bit rate.
pub const again_pictures: f64 = 1;

/// The most a cut measure reduces a picture: a square of 16 x 16
/// samples to one, whose sum with its rounding half still fits 16 bits.
pub const cut_most_shift = 4;

/// The quantiser's step of a QP.
pub fn qstep(qp: f64) f64 {
    return @exp2((qp - 4) / 6);
}

/// The QP of a step.
pub fn qpOf(step: f64) f64 {
    return 4 + 6 * @log2(step);
}

/// `base` to the power `exponent`, for a positive base.
pub fn pow(base: f64, exponent: f64) f64 {
    return @exp2(exponent * @log2(base));
}

/// The step of a table's index, the index held within the table.
pub fn tableStep(steps: [*]const u16, count: u32, divisor: u32, index: i32) f64 {
    const at: usize = @intCast(@max(0, @min(@as(i32, @intCast(count)) - 1, index)));
    return @as(f64, @floatFromInt(steps[at])) / @as(f64, @floatFromInt(divisor));
}

/// The index of the table's step nearest `wanted`, by their ratio; the
/// lowest of those as near.
pub fn tableIndex(steps: [*]const u16, count: u32, divisor: u32, wanted: f64) i32 {
    var best: i32 = 0;
    var best_gap: f64 = @abs(@log2(tableStep(steps, count, divisor, 0) / wanted));
    var index: i32 = 1;
    while (index < count) : (index += 1) {
        const gap = @abs(@log2(tableStep(steps, count, divisor, index) / wanted));
        if (gap < best_gap) {
            best = index;
            best_gap = gap;
        }
    }
    return best;
}

/// The step of a control's quantiser `quantiser`.
pub fn stepOf(settings: *const ve.VeRateSettings, quantiser: i32) f64 {
    if (settings.scale == ve.VERATE_TABLE) return tableStep(settings.steps.?, settings.step_count, settings.step_divisor, quantiser);
    return qstep(@floatFromInt(quantiser));
}

/// The picture's quantiser from one interval's budget, what was spent so
/// far and the buffer, by the model as it stands - RatePicture's choice,
/// and RateAgain's once more -, into `control.quantiser`,
/// `control.row_quantiser` and `control.expected`.
pub fn plan(control: *ve.VeRateControl, inter: bool) i32 {
    const settings = &control.settings;
    // The interval's budget gives the inter pictures' step.
    const gop: f64 = @floatFromInt(@max(1, settings.gop));
    const complexity_key = if (!inter) control.complexity else control.complexity_inter / first_inter_share;
    const complexity_inter = if (control.measured_inter) control.complexity_inter else control.complexity * first_inter_share;
    const gop_bits = gop * control.picture_bits;
    var step = (control.coeff[0] * complexity_key * key_ratio + (gop - 1) * control.coeff[1] * complexity_inter) / gop_bits;
    if (!inter) {
        step /= key_ratio;
    } else {
        step *= pow(control.complexity / complexity_inter, complexity_weight);
    }
    // What was spent beyond the rate, made up over two seconds.
    const over = (control.spent - control.wanted) / (2 * settings.bit_rate);
    step *= @max(0.5, @min(2.0, 1 + over));
    // The buffer: neither dry nor full.
    const coeff = control.coeff[@intFromBool(inter)];
    const most_bits = control.fill - 0.1 * settings.buffer;
    const least_bits = control.fill + control.picture_bits - 0.95 * settings.buffer;
    if (settings.scale == ve.VERATE_TABLE) {
        if (inter and control.have_inter) step = @max(control.last_inter / most_change_factor, @min(control.last_inter * most_change_factor, step));
        const bits = coeff * control.complexity / step;
        if (bits > most_bits) step = coeff * control.complexity / @max(most_bits, control.picture_bits * 0.1);
        if (bits < least_bits) step = @min(step, coeff * control.complexity / least_bits);
        const index = tableIndex(settings.steps.?, settings.step_count, settings.step_divisor, step);
        control.quantiser = @max(settings.least, @min(settings.most, index));
    } else {
        var qp = qpOf(step);
        if (inter and control.have_inter) qp = @max(control.last_inter - most_change_qp, @min(control.last_inter + most_change_qp, qp));
        const bits = coeff * control.complexity / qstep(qp);
        if (bits > most_bits) qp = qpOf(coeff * control.complexity / @max(most_bits, control.picture_bits * 0.1));
        if (bits < least_bits) qp = @min(qp, qpOf(coeff * control.complexity / least_bits));
        control.quantiser = @intFromFloat(@round(@max(@as(f64, @floatFromInt(settings.least)), @min(@as(f64, @floatFromInt(settings.most)), qp))));
    }
    control.row_quantiser = control.quantiser;
    control.expected = coeff * control.complexity / stepOf(settings, control.quantiser);
    return control.quantiser;
}
