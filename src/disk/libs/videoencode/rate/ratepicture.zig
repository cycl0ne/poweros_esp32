// SPDX-License-Identifier: MIT
//! RatePicture: the quantiser of the next picture, from one interval's
//! budget, what was spent so far, and the buffer.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Chooses the quantiser of a picture about to be coded.
///
/// SYNOPSIS:
/// ```zig
/// fn RatePicture(base: *VideoEncodeBase, control: *VeRateControl, complexity: u64, kind: u32, units: u32, rows: u32) i32
/// ```
///
/// SINCE: 1.0. LVO -44.
///
/// INPUTS:
/// - `control` - from InitRateControl.
/// - `complexity` - what the encoder measured of the picture: the SATD
///   of its cheapest simple prediction - for a key picture without the
///   reference's.
/// - `kind` - `VERATE_KEY`, `VERATE_INTER`, or `VERATE_CUT` (since
///   1.1) for a key picture where the scene changes (SceneCut).
/// - `units` - the units `least_complexity` counts: 16x16 areas, 8x8
///   blocks, as the codec chose.
/// - `rows` - the rows RateRow is asked after.
///
/// RESULT:
/// The picture's quantiser - a QP, or an index into the table of steps -
/// also in `control.quantiser` and `control.row_quantiser`.
///
/// BEHAVIOR:
/// Under a constant quantiser it is `settings.quantiser`. Under an
/// average bit rate the step inter pictures are coded at follows from
/// one interval's budget: `gop` pictures' bits, the key picture's at a
/// step the square root of 2 finer (three QPs: its picture is the
/// reference of all the others) and the inter pictures' at that step.
/// The inter pictures' complexity is a running mean, so that the step
/// follows a stretch of the film rather than each picture, and a
/// picture's own complexity moves it as far as its weight of 0.4 says: a
/// busy picture takes more bits and a coarser step both. Then:
/// - what was spent beyond the bit rate so far is made up over the next
///   two seconds, the step scaled by up to two either way;
/// - an inter picture's quantiser moves at most three QPs, or a factor
///   of the square root of 2, from the last one's;
/// - the buffer comes first: no picture is expected to leave less than a
///   tenth of it, and none so little that it would be full;
/// - the quantiser is held within `settings.least` and `settings.most`.
///
/// **A cut** (`VERATE_CUT`) is a key picture that ends the scene before
/// it as well: the inter pictures' running complexity is dropped - the
/// first inter picture after the cut sets it afresh, as at the stream's
/// start - and that picture's quantiser is not held to the last inter
/// picture's. The scene before says nothing of the one after: held to a
/// still scene's fine quantiser, three QPs a picture, the busy pictures
/// after a cut would take the buffer in a few pictures and starve those
/// after them. The coefficients the model learned are kept: they say
/// what a picture's complexity costs, whatever its scene.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed: the control is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or kept.
///
/// NOTES:
/// The bits a picture is expected to take at its quantiser are kept in
/// `control.expected`, which RateRow holds a picture's rows against.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `InitRateControl`, `RateRow`, `RateCoded`, `SceneCut`
///
/// EXAMPLES:
/// ```zig
/// const qp = veb.RatePicture(&enc.control, complexity, videoencode.VERATE_INTER, mbs, mb_rows);
/// ```
pub fn RatePicture(_: *VideoEncodeBase, control: *ve.VeRateControl, complexity: u64, kind: u32, units: u32, rows: u32) i32 {
    const settings = &control.settings;
    control.kind = kind;
    control.rows = rows;
    control.units = units;
    control.complexity = @as(f64, @floatFromInt(complexity)) + settings.least_complexity * @as(f64, @floatFromInt(units));
    if (settings.mode == ve.VERATE_CONSTANT) {
        control.quantiser = settings.quantiser;
        control.row_quantiser = settings.quantiser;
        return settings.quantiser;
    }
    const inter = kind == ve.VERATE_INTER;
    if (kind == ve.VERATE_CUT) {
        // A new scene: the inter pictures before it are no guide to the
        // step of those after it, nor to how far it may move.
        control.measured_inter = false;
        control.have_inter = false;
    }
    if (inter) {
        control.complexity_inter = if (control.measured_inter) control.complexity_inter * (1 - _rate.blur) + control.complexity * _rate.blur else control.complexity;
        control.measured_inter = true;
    }
    // The interval's budget gives the inter pictures' step.
    const gop: f64 = @floatFromInt(@max(1, settings.gop));
    const complexity_key = if (!inter) control.complexity else control.complexity_inter / _rate.first_inter_share;
    const complexity_inter = if (control.measured_inter) control.complexity_inter else control.complexity * _rate.first_inter_share;
    const gop_bits = gop * control.picture_bits;
    var step = (control.coeff[0] * complexity_key * _rate.key_ratio + (gop - 1) * control.coeff[1] * complexity_inter) / gop_bits;
    if (!inter) {
        step /= _rate.key_ratio;
    } else {
        step *= _rate.pow(control.complexity / complexity_inter, _rate.complexity_weight);
    }
    // What was spent beyond the rate, made up over two seconds.
    const over = (control.spent - control.wanted) / (2 * settings.bit_rate);
    step *= @max(0.5, @min(2.0, 1 + over));
    // The buffer: neither dry nor full.
    const coeff = control.coeff[@intFromBool(inter)];
    const most_bits = control.fill - 0.1 * settings.buffer;
    const least_bits = control.fill + control.picture_bits - 0.95 * settings.buffer;
    if (settings.scale == ve.VERATE_TABLE) {
        if (inter and control.have_inter) step = @max(control.last_inter / _rate.most_change_factor, @min(control.last_inter * _rate.most_change_factor, step));
        const bits = coeff * control.complexity / step;
        if (bits > most_bits) step = coeff * control.complexity / @max(most_bits, control.picture_bits * 0.1);
        if (bits < least_bits) step = @min(step, coeff * control.complexity / least_bits);
        const index = _rate.tableIndex(settings.steps.?, settings.step_count, settings.step_divisor, step);
        control.quantiser = @max(settings.least, @min(settings.most, index));
    } else {
        var qp = _rate.qpOf(step);
        if (inter and control.have_inter) qp = @max(control.last_inter - _rate.most_change_qp, @min(control.last_inter + _rate.most_change_qp, qp));
        const bits = coeff * control.complexity / _rate.qstep(qp);
        if (bits > most_bits) qp = _rate.qpOf(coeff * control.complexity / @max(most_bits, control.picture_bits * 0.1));
        if (bits < least_bits) qp = @min(qp, _rate.qpOf(coeff * control.complexity / least_bits));
        control.quantiser = @intFromFloat(@round(@max(@as(f64, @floatFromInt(settings.least)), @min(@as(f64, @floatFromInt(settings.most)), qp))));
    }
    control.row_quantiser = control.quantiser;
    control.expected = coeff * control.complexity / _rate.stepOf(settings, control.quantiser);
    return control.quantiser;
}
