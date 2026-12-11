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
