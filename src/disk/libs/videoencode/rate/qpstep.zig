// SPDX-License-Identifier: MIT
//! QpStep: the quantiser's step of a QP, on the scale whose step doubles
//! every six QPs.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// The quantiser's step of a QP.
///
/// SYNOPSIS:
/// ```zig
/// fn QpStep(base: *VideoEncodeBase, qp: f64) f64
/// ```
///
/// SINCE: 1.0. LVO -36.
///
/// INPUTS:
/// - `qp` - the QP, whole or not.
///
/// RESULT:
/// `2^((qp - 4) / 6)`: 1 at QP 4, doubling every 6.
///
/// BEHAVIOR:
/// The step H.264's and H.265's quantisers divide a coefficient by, in
/// the scale of the samples. A rate control under `VERATE_QP` works in
/// it, and a picture's mean step - what RateCoded learns from - is the
/// mean of its units' steps.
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
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `QpLambda`, `RateCoded`
///
/// EXAMPLES:
/// ```zig
/// step_sum += veb.QpStep(@floatFromInt(unit_qp));
/// ```
pub fn QpStep(_: *VideoEncodeBase, qp: f64) f64 {
    return _rate.qstep(qp);
}
