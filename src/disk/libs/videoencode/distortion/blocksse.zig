// SPDX-License-Identifier: MIT
//! BlockSse: the sum of squared differences of a block against its
//! prediction or its reconstruction - what a decision between codings
//! carried out whole weighs.

const sdk = @import("sdk");
const VideoEncodeBase = @import("../videoencode_base.zig").VideoEncodeBase;
const _distortion = @import("_distortion.zig");

/// Adds up the squared differences of two blocks.
///
/// SYNOPSIS:
/// ```zig
/// fn BlockSse(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u64
/// ```
///
/// SINCE: 1.0. LVO -28.
///
/// INPUTS:
/// - `source`, `source_stride` - the block in the picture being coded.
/// - `prediction`, `prediction_stride` - what it is held against: a
///   prediction, a reconstruction, a filtered picture.
/// - `width`, `height` - the block's size in samples, any; a row at most
///   66051 samples.
///
/// RESULT:
/// The sum of the squares of the samples' differences.
///
/// BEHAVIOR:
/// Each row's squares are added up in 32 bits and the rows' sums in 64,
/// so a whole picture's is measured as well as a block's.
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
/// It returns 64 bits: on the 32-bit chips in two registers.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `BlockDistortion`
///
/// EXAMPLES:
/// ```zig
/// const squared = veb.BlockSse(source, stride, reconstructed, store_stride, 32, 32);
/// const j = @as(f64, @floatFromInt(squared)) + lambda * bits;
/// ```
pub fn BlockSse(_: *VideoEncodeBase, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u64 {
    return _distortion.sse(source, source_stride, prediction, prediction_stride, width, height);
}
