// SPDX-License-Identifier: MIT
//! InitRateControl: a rate control set up - for a constant quantiser, or
//! for an average bit rate through a decoder's buffer.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// Sets up the control that chooses each picture's quantiser.
///
/// SYNOPSIS:
/// ```zig
/// fn InitRateControl(base: *VideoEncodeBase, control: *VeRateControl, settings: *const VeRateSettings) void
/// ```
///
/// SINCE: 1.0. LVO -40.
///
/// INPUTS:
/// - `control` - the caller's memory for the control's state.
/// - `settings` - what it works with, copied: the mode, the quantiser's
///   scale, the bit rate, the buffer, the pictures a second and between
///   key pictures, the quantisers allowed, the model's first
///   coefficients and least complexity, for `VERATE_TABLE` the table
///   of steps, and the flags: `VERATEF_ROWS`, `VERATEF_TIMES` (SINCE
///   1.4).
///
/// RESULT:
/// Nothing; `control` is ready for RatePicture.
///
/// BEHAVIOR:
/// **A constant quantiser** (`VERATE_CONSTANT`) codes every picture at
/// `settings.quantiser`.
///
/// **An average bit rate** (`VERATE_AVERAGE`) aims at `bit_rate` bits a
/// second over the stream, through a decoder's buffer of `buffer` bits:
/// filled at the bit rate, a picture's bits taken out of it when the
/// picture is due. It must never run dry - a picture's bits not all there
/// when it is due - and should never be full while bits are still
/// coming. It starts nine tenths full.
///
/// **Pictures at times of their own** (`VERATEF_TIMES`, SINCE 1.4) - a
/// screen recorded only when something changed, at most `rate` a second
/// - fill the buffer by the time between them rather than a picture's
/// worth each: the caller says before each picture but the first how
/// long after the one before it comes (`RateElapsed`). `rate` is then
/// the most pictures a second, the rate each is planned at; a picture
/// after a pause may take more of what the pause brought. The bit rate
/// is the most the stream takes: a full buffer is a still stretch, no
/// picture is coded finer to spend it, and what it had no room for is
/// not made up for afterwards.
///
/// **The model.** A picture of kind k (key or inter) takes
/// `coeff[k] * complexity / step` bits: `complexity` is what the encoder
/// measured of the picture before coding it - the SATD of its cheapest
/// simple prediction - plus `least_complexity` for each of its units,
/// `step` its quantiser's step, and `coeff[k]` is learned from each
/// picture of the kind coded, a running mean, starting from
/// `first_coeff[k]`.
///
/// **The quantiser's scale.** Under `VERATE_QP` the quantiser is a QP,
/// its step `2^((QP - 4) / 6)`: a picture's QP is chosen as a real number
/// and rounded, an inter picture's moves at most 3 QPs from the last
/// one's, and RateCoarser adds 4. Under `VERATE_TABLE` it is an index into
/// `steps`, each `step_divisor` times its step: the step is chosen as a
/// real number and the index of the nearest taken, an inter picture's
/// moves at most a factor of the square root of 2 from the last one's,
/// and RateCoarser takes a step half again as coarse.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed: the control is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// `control` is the caller's and stays so; the library keeps no pointer
/// to it. `settings.steps` must stay as long as the control is used.
///
/// NOTES:
/// The calls to come: SceneCut or PictureCut where a picture's kind is
/// decided, RateElapsed under `VERATEF_TIMES` before each picture but
/// the first, RatePicture before it is coded, RateRow after each row of
/// it with `VERATEF_ROWS`, RateFits and RateCoarser when it is coded
/// again, RateCoded after it, RateRecount when its bits turn out other
/// than told.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `RatePicture`, `RateRow`, `RateFits`, `RateCoarser`, `RateCoded`,
/// `RateRecount`, `RateElapsed`, `QpStep`, `SceneCut`, `PictureCut`
///
/// EXAMPLES:
/// ```zig
/// var control: videoencode.VeRateControl = undefined;
/// veb.InitRateControl(&control, &.{
///     .mode = videoencode.VERATE_AVERAGE,
///     .bit_rate = 2_000_000,
///     .buffer = 2_000_000,
///     .rate = 25,
///     .first_coeff = .{ 1.2, 1.0 },
///     .least_complexity = 64,
///     .quantiser = 26,
///     .least = 10,
///     .most = 51,
/// });
/// ```
pub fn InitRateControl(_: *VideoEncodeBase, control: *ve.VeRateControl, settings: *const ve.VeRateSettings) void {
    control.* = .{
        .settings = settings.*,
        .picture_bits = 0,
        .fill = 0,
        .least_fill = 0,
        .most_fill = 0,
        .coeff = settings.first_coeff,
        .complexity_inter = 0,
        .last_inter = 0,
        .spent = 0,
        .wanted = 0,
        .complexity = 0,
        .expected = 0,
        .kind = ve.VERATE_KEY,
        .quantiser = settings.quantiser,
        .row_quantiser = settings.quantiser,
        .rows = 0,
        .units = 0,
        .learned = .{ false, false },
        .measured_inter = false,
        .have_inter = false,
        .after_cut = false,
        .since_key = 0,
    };
    if (settings.mode == ve.VERATE_AVERAGE) {
        control.picture_bits = settings.bit_rate / settings.rate;
        control.fill = settings.buffer * 0.9;
        control.least_fill = control.fill;
        control.most_fill = control.fill;
    }
}
