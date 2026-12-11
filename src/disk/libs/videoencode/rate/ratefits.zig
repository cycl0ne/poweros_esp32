// SPDX-License-Identifier: MIT
//! RateFits: whether a picture's bits are in the decoder's buffer when it
//! is due.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// Tells whether the buffer holds a picture of so many bits.
///
/// SYNOPSIS:
/// ```zig
/// fn RateFits(base: *VideoEncodeBase, control: *const VeRateControl, bits: u64) bool
/// ```
///
/// SINCE: 1.0. LVO -52.
///
/// INPUTS:
/// - `control` - after RatePicture for the picture.
/// - `bits` - the picture's bits as coded, all that the decoder's buffer
///   gives up for it.
///
/// RESULT:
/// True under a constant quantiser, and where `bits` are no more than
/// the buffer holds when the picture is due; false where the buffer
/// would run dry.
///
/// BEHAVIOR:
/// A picture that does not fit is coded again, coarser (RateCoarser),
/// until it fits or its quantiser is the coarsest: then it is taken as
/// it is.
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
/// `RateCoarser`, `RateCoded`
///
/// EXAMPLES:
/// ```zig
/// while (!veb.RateFits(&enc.control, coded.bits)) {
///     if (!veb.RateCoarser(&enc.control)) break;
///     coded = try enc.codePicture(enc.control.quantiser);
/// }
/// ```
pub fn RateFits(_: *VideoEncodeBase, control: *const ve.VeRateControl, bits: u64) bool {
    return control.settings.mode == ve.VERATE_CONSTANT or @as(f64, @floatFromInt(bits)) <= control.fill;
}
