// SPDX-License-Identifier: MIT
//! MotionSearch: a block's vector into a reference picture - whole
//! samples by SAD from the starts given, in the stages given, then the
//! fractions by the metric given - weighed with what the vector costs.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _motion = @import("_motion.zig");

/// Searches the vector that predicts a block for the least cost.
///
/// SYNOPSIS:
/// ```zig
/// fn MotionSearch(base: *VideoEncodeBase, search: *const VeMotionSearch, found: *VeMotionFound) void
/// ```
///
/// SINCE: 1.0. LVO -72.
///
/// INPUTS:
/// - `search` - the block, the reference, the starts, the stages, the
///   bounds, how the fractions are predicted and what a vector costs
///   (`VeMotionSearch`).
/// - `found` - where the vector found goes, and its cost.
///
/// RESULT:
/// `found.mv`, the vector in `1 << unit_shift` to a sample, and - where
/// the rates are tables - `found.cost`: its distortion by the fine
/// metric (by SAD without fine stages) times `weight` plus its rate.
///
/// BEHAVIOR:
/// **The cost** of a vector is its distortion times `weight` plus its
/// rate: `(lambda * bits) >> shift` by `rates`, the bits those of its
/// difference from the nearer predictor; or the real number `rate_hook`
/// answers, the costs then real numbers too. A vector is better only
/// when it costs strictly less, so of those that cost the same the one
/// weighed first stays.
///
/// **The starts.** Each is rounded to the nearest whole sample. The
/// first is the best so far, whatever it costs; each other is passed
/// over where it is the best so far already, and weighed, by SAD, where
/// not. A start beyond the bounds is moved to the nearest whole sample
/// inside them - or passed over with `VEMF_SKIP_OUTSIDE`, the first
/// excepted.
///
/// **The whole-sample stages**, in order: each round weighs the stage's
/// points around the best so far, `scale` vector units a unit, by SAD -
/// those inside the bounds, and with `VEMSF_RANGE` within `range` of the
/// vector the stages began from - and the round is repeated while it
/// finds a better one, `rounds` times at most.
///
/// **The fine stages** begin with the best whole sample weighed again by
/// `fine_metric`, then go as the whole-sample ones, by `fine_metric`. A
/// fraction's prediction is the lattice's point, or the rounded mean of
/// two of them, at the vector's whole sample (`lattice`, quarter samples,
/// the means made in `work`); with `VEMSF_EXACT` a position between the
/// half samples is the `predict` hook's instead, and without a lattice
/// every one is. With `VEMSF_CONFIRM` a stage that moved has its new
/// best weighed again through the hook, and goes back where that costs
/// no less than where it moved from. `VEMSF_UNBOUNDED` weighs points
/// beyond the bounds too, as the hook allows.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes, its hooks too.
/// - Locks: none needed: everything is the caller's.
/// - Process: a task will do; the hooks run on the caller's stack.
///
/// OWNERSHIP:
/// Everything stays the caller's; nothing is kept. The hooks' samples
/// need last only until the next call of the hook.
///
/// NOTES:
/// The reference's planes reach past the picture's edge as far as the
/// bounds let a block go, the fractions' second point and the hook's
/// filters included: the search reads them without a check.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BlockDistortion`, `QpLambda`
///
/// EXAMPLES:
/// ```zig
/// // A hexagon of two samples while it moves, then the diamond of one,
/// // then the eight half and the eight quarter samples around the best.
/// const hexagon = [_][2]i8{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
/// const diamond = [_][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
/// const square = [_][2]i8{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };
/// const stages = [_]videoencode.VeMotionStage{
///     .{ .points = &hexagon, .count = 6, .scale = 4, .rounds = 16, .flags = 0 },
///     .{ .points = &diamond, .count = 4, .scale = 4, .rounds = videoencode.VEROUNDS_UNTIL_STILL, .flags = 0 },
/// };
/// const fine = [_]videoencode.VeMotionStage{
///     .{ .points = &square, .count = 8, .scale = 2, .rounds = 1, .flags = 0 },
///     .{ .points = &square, .count = 8, .scale = 1, .rounds = 1, .flags = 0 },
/// };
/// var found: videoencode.VeMotionFound = .{};
/// veb.MotionSearch(&.{ ...the block, &stages, &fine... }, &found);
/// ```
pub fn MotionSearch(_: *VideoEncodeBase, search: *const ve.VeMotionSearch, found: *ve.VeMotionFound) void {
    _motion.run(search, found);
}
