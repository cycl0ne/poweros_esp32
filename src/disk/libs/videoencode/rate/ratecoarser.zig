// SPDX-License-Identifier: MIT
//! RateCoarser: the quantiser of a picture that did not fit made coarser,
//! to code it again.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Makes the picture's quantiser coarser for another try.
///
/// SYNOPSIS:
/// ```zig
/// fn RateCoarser(base: *VideoEncodeBase, control: *VeRateControl) bool
/// ```
///
/// SINCE: 1.0. LVO -56.
///
/// INPUTS:
/// - `control` - after RatePicture for the picture.
///
/// RESULT:
/// True with `control.quantiser` coarser; false under a constant
/// quantiser or where it is `settings.most` already.
///
/// BEHAVIOR:
/// Under `VERATE_QP` the QP goes 4 up; under `VERATE_TABLE` to the index
/// of the step nearest half again the step it had, one up at the least.
/// Either is held to `settings.most`. The next row's quantiser and the
/// bits the picture is expected to take follow it.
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
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RateFits`, `RatePicture`
///
/// EXAMPLES:
/// ```zig
/// while (!veb.RateFits(&enc.control, coded.bits)) {
///     if (!veb.RateCoarser(&enc.control)) break;
///     coded = try enc.codePicture(enc.control.quantiser);
/// }
/// ```
pub fn RateCoarser(_: *VideoEncodeBase, control: *ve.VeRateControl) bool {
    const settings = &control.settings;
    if (settings.mode == ve.VERATE_CONSTANT or control.quantiser >= settings.most) return false;
    if (settings.scale == ve.VERATE_TABLE) {
        const step = _rate.tableStep(settings.steps.?, settings.step_count, settings.step_divisor, control.quantiser);
        const next = @max(control.quantiser + 1, _rate.tableIndex(settings.steps.?, settings.step_count, settings.step_divisor, step * 1.5));
        control.quantiser = @min(settings.most, next);
    } else {
        control.quantiser = @min(settings.most, control.quantiser + 4);
    }
    control.row_quantiser = control.quantiser;
    control.expected = control.coeff[@intFromBool(control.kind == ve.VERATE_INTER)] * control.complexity / _rate.stepOf(settings, control.quantiser);
    return true;
}
