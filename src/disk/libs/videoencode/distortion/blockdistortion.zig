// SPDX-License-Identifier: MIT
//! BlockDistortion: a block of the source against one prediction of it,
//! by SAD or by SATD in 4x4 or 8x8 parts.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _distortion = @import("_distortion.zig");

/// Measures how far a prediction is from the block it predicts.
///
/// SYNOPSIS:
/// ```zig
/// fn BlockDistortion(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u32
/// ```
///
/// SINCE: 1.0. LVO -20.
///
/// INPUTS:
/// - `metric` - `VEDIST_SAD`, `VEDIST_SATD4`, `VEDIST_SATD8` or
///   `VEDIST_SATD`, with `VEDISTF_HALVED` or not.
/// - `source`, `source_stride` - the block's first sample in the picture
///   being coded, and the bytes from one row to the next.
/// - `prediction`, `prediction_stride` - the prediction's, likewise.
/// - `width`, `height` - the block's size in samples: multiples of 4 for
///   the SATDs, of 8 for `VEDIST_SATD8`; any for `VEDIST_SAD`.
///
/// RESULT:
/// The distortion; ~0 for a metric not listed.
///
/// BEHAVIOR:
/// `VEDIST_SAD` adds up the absolute differences of the samples. The
/// SATDs cut the block's differences into 4x4 or 8x8 parts, take each
/// part's 2-D Hadamard transform, and add up the magnitudes of its
/// coefficients: a 4x4 part's sum halved, an 8x8 part's a quarter, each
/// rounded to the nearest - and with `VEDISTF_HALVED` halved once more,
/// a 4x4's a quarter and an 8x8's an eighth. That keeps them near the
/// SAD of a residual of detail; on a smooth one they are less, as the
/// transform takes it in fewer coefficients - closer to the bits it will
/// take. `VEDIST_SATD` takes 8x8 parts where the block's width and height
/// are both multiples of 8, else 4x4 ones.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: yes - it touches nothing but the two blocks.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The blocks stay the caller's; nothing is kept.
///
/// NOTES:
/// A width or height that is not a multiple of the parts measures the
/// last part whole, past the block: the samples there must be there to
/// read. A part's coefficients are at most 16320 apart, so any 8-bit
/// samples are measured exactly. A SATD is at most 510 a sample and a
/// SAD 255, so a block of up to 2^23 samples (4096 x 2048) is measured
/// within the 32 bits of the result; a larger one is not checked, and
/// its sum wraps.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CandidateDistortions`, `BlockSse`, `MotionSearch`
///
/// EXAMPLES:
/// ```zig
/// const sad = veb.BlockDistortion(videoencode.VEDIST_SAD, source, stride, pred, 16, 16, 16);
/// const satd = veb.BlockDistortion(videoencode.VEDIST_SATD4, source, stride, pred, 16, 16, 16);
/// ```
pub fn BlockDistortion(_: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u32 {
    return _distortion.measure(metric, source, source_stride, prediction, prediction_stride, width, height);
}
