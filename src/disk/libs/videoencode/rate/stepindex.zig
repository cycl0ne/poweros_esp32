// SPDX-License-Identifier: MIT
//! StepIndex: the index of a quantiser's table whose step is nearest a
//! step wanted.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Finds the quantiser whose step is nearest the one wanted.
///
/// SYNOPSIS:
/// ```zig
/// fn StepIndex(base: *VideoEncodeBase, steps: [*]const u16, count: u32, divisor: u32, wanted: f64) u32
/// ```
///
/// SINCE: 1.0. LVO -68.
///
/// INPUTS:
/// - `steps` - the steps by index, `count` of them (1 at least), each
///   `divisor` times its step.
/// - `wanted` - the step wanted, above 0.
///
/// RESULT:
/// The index whose step is nearest `wanted` by their ratio - the lowest
/// of those as near.
///
/// BEHAVIOR:
/// Near by ratio, as a step's worth is: twice and half a step are as far
/// from it. The table need not be in order. It is the index a rate
/// control under `VERATE_TABLE` takes for a step.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The table stays the caller's; nothing is kept.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `InitRateControl`, `QpStep`
///
/// EXAMPLES:
/// ```zig
/// // The qindex whose AC step is H.264's at `qp`.
/// const wanted = 0.625 * @exp2(@as(f64, @floatFromInt(qp)) / 6.0);
/// const qindex = veb.StepIndex(&tables.ac_qlookup[0], 256, 8, wanted);
/// ```
pub fn StepIndex(_: *VideoEncodeBase, steps: [*]const u16, count: u32, divisor: u32, wanted: f64) u32 {
    return @intCast(_rate.tableIndex(steps, count, divisor, wanted));
}
