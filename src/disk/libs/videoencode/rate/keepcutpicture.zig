// SPDX-License-Identifier: MIT
//! KeepCutPicture: the picture a cut measure reduced last kept as the
//! reference of the next.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// The picture `MeasureCut` reduced last kept as the next one's
/// reference.
///
/// SYNOPSIS:
/// ```zig
/// fn KeepCutPicture(base: *VideoEncodeBase, measure: *VeCutMeasure) void
/// ```
///
/// SINCE: 1.3. LVO -100.
///
/// INPUTS:
/// - `measure` - set up by `InitCutMeasure`, a picture measured since.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The half of `planes` the picture was reduced into becomes the
/// reference, and the other one takes the next picture. Without
/// `planes` nothing changes.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed: the measure is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or freed.
///
/// NOTES:
/// An encoder keeps each picture it codes; one that may be refused a
/// picture keeps it only once it is taken, so that the picture given
/// again is weighed against the same reference.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `MeasureCut`, `InitCutMeasure`
///
/// EXAMPLES:
/// ```zig
/// const cut = veb.MeasureCut(&enc.cuts, source.planes[0], source.stride[0], !due);
/// veb.KeepCutPicture(&enc.cuts);
/// ```
pub fn KeepCutPicture(_: *VideoEncodeBase, measure: *ve.VeCutMeasure) void {
    if (measure.planes == null) return;
    measure.current ^= 1;
    measure.kept = true;
}
