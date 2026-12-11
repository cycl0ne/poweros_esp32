// SPDX-License-Identifier: MIT
//! RateAgain: whether a new scene's first inter picture, as coded, took
//! so much more than the model expected that it is coded again - at the
//! quantiser its own bits call for.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Whether the picture just coded is coded again, at the quantiser set.
///
/// SYNOPSIS:
/// ```zig
/// fn RateAgain(base: *VideoEncodeBase, control: *VeRateControl, bits: u64, mean_step: f64) bool
/// ```
///
/// SINCE: 1.2. LVO -88.
///
/// INPUTS:
/// - `control` - after RatePicture for the picture, before RateCoded.
/// - `bits` - the picture's bits as coded.
/// - `mean_step` - under `VERATE_QP` the mean of its units' steps, as
///   RateCoded takes it; under `VERATE_TABLE` not read.
///
/// RESULT:
/// True where the picture is to be coded again, at `control.quantiser`
/// (and `control.row_quantiser`, `control.expected` with it); false
/// where it is kept as it is.
///
/// BEHAVIOR:
/// Only the first inter picture after a cut (`VERATE_CUT`) is weighed,
/// and once: it is planned with the inter coefficient learned on the
/// scene before, which may say nothing of the new one. Where it took
/// more than twice the bits expected and more than its share of the
/// bit rate, the inter coefficient becomes the one its bits show -
/// `bits * step / complexity` - and its quantiser is chosen again as
/// RatePicture chooses it, with that coefficient. A quantiser no
/// coarser than the one it was coded at is no reason to code it again:
/// the picture is kept and the quantiser left as it was, the
/// coefficient its bits show kept with them.
///
/// A still scene - its inter pictures coded mostly skipped, a few bits
/// each - teaches a coefficient a fourth (H.264) to a thirteenth (H.265)
/// of what a busy scene's inter pictures take: coded at the still
/// scene's quantiser, the busy scene's first inter picture took up to
/// half the buffer, and the pictures after it were starved. Measured on
/// a 1080p film and two 720p clips, the first inter pictures after a cut
/// took 0.1 to 1.4 times what was expected, and are kept; those of a
/// busy scene after a quiet one 1.9 to 13 times. Kept as well: every
/// picture under a constant quantiser, every key picture, and every
/// inter picture but a cut's first.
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
/// It is asked before RateFits: the picture coded again is then held to
/// the buffer as any other is, and told to RateCoded once, as it is
/// kept.
///
/// BUGS:
/// The picture coded again teaches RateCoded the coefficient of its
/// coarser quantiser, which runs higher: where the buffer held enough
/// anyway, the pictures after it come out coarser than they need to.
/// After the film's last cut H.264 at MEDIUM coded the first three 6 QPs
/// coarser, the worst of the ten 2.7 dB worse, where H.265 and AV1,
/// their buffers near empty, kept 9 and 12 dB more in theirs.
///
/// Where the cut was a flash and the first inter picture after it is
/// the old scene back, predicted from the flash alone, it is coded again
/// coarse, and the still pictures that copy it stay so: H.264, whose P
/// pictures code it almost all in Intra_16x16 macroblocks, took 3.5
/// times what was expected for it, and coded again it was 5.6 dB worse
/// at FASTEST and 5.5 at MEDIUM than kept. H.265 and AV1 coded it within
/// what was expected. Of H.264's film the worst picture gained 0.5 and
/// 0.7 dB: h264.vcodec does not ask it.
///
/// SEE ALSO:
/// `RatePicture`, `RateFits`, `RateCoded`, `SceneCut`
///
/// EXAMPLES:
/// ```zig
/// var coded = try enc.codePicture(enc.control.quantiser);
/// if (veb.RateAgain(&enc.control, coded.bits, coded.mean_step)) coded = try enc.codePicture(enc.control.quantiser);
/// while (!veb.RateFits(&enc.control, coded.bits)) {
///     if (!veb.RateCoarser(&enc.control)) break;
///     coded = try enc.codePicture(enc.control.quantiser);
/// }
/// veb.RateCoded(&enc.control, coded.bits, coded.mean_step);
/// ```
pub fn RateAgain(_: *VideoEncodeBase, control: *ve.VeRateControl, bits: u64, mean_step: f64) bool {
    const settings = &control.settings;
    if (settings.mode == ve.VERATE_CONSTANT or control.kind != ve.VERATE_INTER or !control.after_cut) return false;
    control.after_cut = false;
    const taken: f64 = @floatFromInt(bits);
    if (taken <= _rate.again_factor * control.expected or taken <= _rate.again_pictures * control.picture_bits) return false;
    const step = if (settings.scale == ve.VERATE_TABLE) _rate.stepOf(settings, control.quantiser) else mean_step;
    control.coeff[1] = taken * step / control.complexity;
    control.learned[1] = true;
    const quantiser = control.quantiser;
    const row_quantiser = control.row_quantiser;
    const expected = control.expected;
    if (_rate.plan(control, true) > quantiser) return true;
    control.quantiser = quantiser;
    control.row_quantiser = row_quantiser;
    control.expected = expected;
    return false;
}
