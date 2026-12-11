// SPDX-License-Identifier: MIT
//! CandidateDistortions: a block of the source against several
//! predictions of it at once - an intra block's modes - in one call.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _distortion = @import("_distortion.zig");

/// Measures one block against a set of candidate predictions.
///
/// SYNOPSIS:
/// ```zig
/// fn CandidateDistortions(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, predictions: [*]const u8, prediction_stride: usize, prediction_step: usize, count: u32, mask: u32, width: u32, height: u32, results: [*]u32) void
/// ```
///
/// SINCE: 1.0. LVO -24.
///
/// INPUTS:
/// - `metric` - as BlockDistortion's.
/// - `source`, `source_stride` - the block in the picture being coded.
/// - `predictions` - the first candidate's first sample; candidate n's
///   is `prediction_step * n` bytes on, each `prediction_stride` a row.
/// - `count` - the candidates, at most 32.
/// - `mask` - bit n set for candidate n to be measured.
/// - `width`, `height` - as BlockDistortion's.
/// - `results` - room for `count` distortions.
///
/// RESULT:
/// `results[n]` is candidate n's distortion where its bit is set in
/// `mask`, else ~0.
///
/// BEHAVIOR:
/// Each candidate is measured as BlockDistortion measures it, in turn:
/// the predictions of a block's modes made side by side, in one array,
/// cost one call instead of one each.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it touches nothing but the blocks and `results`.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Everything stays the caller's; nothing is kept.
///
/// NOTES:
/// A candidate whose bit is clear is not read at all: its samples need
/// not be made.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BlockDistortion`
///
/// EXAMPLES:
/// ```zig
/// // Nine 4x4 predictions, 16 bytes each, the allowed ones in `allowed`.
/// var satds: [9]u32 = undefined;
/// veb.CandidateDistortions(videoencode.VEDIST_SATD4, source, stride, &pred4[0], 4, 16, 9, allowed, 4, 4, &satds);
/// ```
pub fn CandidateDistortions(_: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, predictions: [*]const u8, prediction_stride: usize, prediction_step: usize, count: u32, mask: u32, width: u32, height: u32, results: [*]u32) void {
    for (0..@min(count, 32)) |index| {
        results[index] = if (mask >> @intCast(index) & 1 != 0)
            _distortion.measure(metric, source, source_stride, predictions + index * prediction_step, prediction_stride, width, height)
        else
            0xFFFF_FFFF;
    }
}
