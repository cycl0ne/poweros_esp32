// SPDX-License-Identifier: MIT
//! CloseResampler: a resampler given back.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;

/// Closes a resampler.
///
/// SYNOPSIS:
/// ```zig
/// fn CloseResampler(base: *AudioCodecBase, resampler: ?*ac.Resampler) void
/// ```
///
/// SINCE: 1.20. LVO -76.
///
/// INPUTS:
/// - `resampler`: what OpenResampler made, or null.
///
/// RESULT:
/// None.
///
/// BEHAVIOR:
/// The resampler's memory is freed - its weights and the frames it held,
/// whether the end was handed in or not: frames taken and not yet made
/// into frames out are dropped.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do: the one that has the resampler.
///
/// OWNERSHIP:
/// The resampler is gone after the call.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenResampler`
///
/// EXAMPLES:
/// ```zig
/// acb.CloseResampler(resampler);
/// ```
pub fn CloseResampler(base: *AudioCodecBase, resampler: ?*ac.Resampler) void {
    const memory = resampler orelse return;
    base.sys_base.FreeVec(memory);
}
