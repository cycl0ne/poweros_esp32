// SPDX-License-Identifier: MIT
//! RateCoded: a picture coded - the model learns from its bits, and the
//! buffer follows them.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Tells the control what the picture took.
///
/// SYNOPSIS:
/// ```zig
/// fn RateCoded(base: *VideoEncodeBase, control: *VeRateControl, bits: u64, mean_step: f64) void
/// ```
///
/// SINCE: 1.0. LVO -60.
///
/// INPUTS:
/// - `control` - after RatePicture for the picture.
/// - `bits` - the picture's bits as coded.
/// - `mean_step` - under `VERATE_QP` the mean of its units' steps
///   (QpStep of each unit's QP), as rows may have moved them; under
///   `VERATE_TABLE` not read: the picture's index gives the step.
///
/// RESULT:
/// Nothing.
///
/// BEHAVIOR:
/// The model's coefficient of the picture's kind becomes the mean of
/// the one before and `bits * step / complexity` - the first picture of
/// a kind's alone. An inter picture's quantiser is what the next one
/// moves from. The buffer gives up the picture's bits and takes a
/// picture's worth of the bit rate; it keeps the least it was left with
/// and the most it would have held, and stops filling while it is full:
/// a full buffer is no fault, only bits the stream could have used.
/// Under `VERATEF_TIMES` it takes nothing here: `RateElapsed` brings each
/// picture's bits before it is planned.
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
/// Under a constant quantiser nothing changes.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RatePicture`, `RateRecount`, `RateElapsed`, `QpStep`
///
/// EXAMPLES:
/// ```zig
/// veb.RateCoded(&enc.control, coded.bits, step_sum / @as(f64, @floatFromInt(units)));
/// ```
pub fn RateCoded(_: *VideoEncodeBase, control: *ve.VeRateControl, bits: u64, mean_step: f64) void {
    const settings = &control.settings;
    if (settings.mode == ve.VERATE_CONSTANT) return;
    const taken: f64 = @floatFromInt(bits);
    const inter = control.kind == ve.VERATE_INTER;
    const index = @intFromBool(inter);
    const step = if (settings.scale == ve.VERATE_TABLE) _rate.stepOf(settings, control.quantiser) else mean_step;
    const coeff = taken * step / control.complexity;
    control.coeff[index] = if (control.learned[index]) control.coeff[index] * (1 - _rate.learn) + coeff * _rate.learn else coeff;
    control.learned[index] = true;
    if (inter) {
        control.last_inter = if (settings.scale == ve.VERATE_TABLE) step else _rate.qpOf(step);
        control.have_inter = true;
        control.after_cut = false;
    }
    control.spent += taken;
    control.fill -= taken;
    control.least_fill = @min(control.least_fill, control.fill);
    // Pictures at times of their own have their bits brought by
    // RateElapsed, before each.
    if (settings.flags & ve.VERATEF_TIMES != 0) return;
    control.wanted += control.picture_bits;
    control.fill += control.picture_bits;
    control.most_fill = @max(control.most_fill, control.fill);
    // Bits stop coming while the buffer is full.
    control.fill = @min(control.fill, settings.buffer);
}
