// SPDX-License-Identifier: MIT
//! QpLambda: the Lagrange multiplier of a QP - what a bit costs in
//! distortion when a choice is weighed as distortion plus lambda times
//! its bits.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;

/// The multiplier that turns bits into distortion at a QP.
///
/// SYNOPSIS:
/// ```zig
/// fn QpLambda(base: *VideoEncodeBase, qp: f64, weight: f64) f64
/// ```
///
/// SINCE: 1.0. LVO -32.
///
/// INPUTS:
/// - `qp` - the QP, on the scale whose step doubles every 6.
/// - `weight` - the codec's own factor.
///
/// RESULT:
/// `weight * 2^((qp - 12) / 3)`.
///
/// BEHAVIOR:
/// Lambda grows with the square of the quantiser's step: a bit is worth
/// more of the picture's detail the coarser it is quantised. The result
/// is lambda for distortions measured as squared errors; for sums of
/// differences - a SATD - its square root serves.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated or kept.
///
/// NOTES:
/// The weight is the codec's choice: 0.85 is the usual one for H.264's
/// mode decision, 0.57 for H.265's.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `QpStep`
///
/// EXAMPLES:
/// ```zig
/// // A table in sixteenths for costs measured as SATDs.
/// for (&table, 0..) |*entry, qp| {
///     const lambda = veb.QpLambda(@floatFromInt(qp), 0.85);
///     entry.* = @max(1, @as(u32, @intFromFloat(@round(@sqrt(lambda) * 16.0))));
/// }
/// ```
pub fn QpLambda(_: *VideoEncodeBase, qp: f64, weight: f64) f64 {
    return weight * @exp2((qp - 12.0) / 3.0);
}
