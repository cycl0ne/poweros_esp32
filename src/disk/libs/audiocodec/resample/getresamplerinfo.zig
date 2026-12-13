// SPDX-License-Identifier: MIT
//! GetResamplerInfo: what a resampler converts, how closely, and how far
//! its frames out lag behind.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _resample = @import("_resample.zig");

/// Says what a resampler converts and how.
///
/// SYNOPSIS:
/// ```zig
/// fn GetResamplerInfo(base: *AudioCodecBase, resampler: *ac.Resampler, info: *ac.ResamplerInfo) void
/// ```
///
/// SINCE: 1.20. LVO -84.
///
/// INPUTS:
/// - `resampler`: an open resampler.
/// - `info`: where to put it.
///
/// RESULT:
/// None: `info` is filled in.
///
/// BEHAVIOR:
/// The rates, channels, forms and quality it was opened with; its band -
/// flat to `passband` Hz, `attenuation` dB down from `stopband` Hz on,
/// the lower rate's half; the frames in each frame out is made from
/// (`taps`); its `latency`, the frames in a frame out waits for after
/// its moment; its memory; and the frames taken and made since it was
/// opened, or since the last end was let out. Equal rates are a copy:
/// no band, no taps, no latency.
///
/// What the sound is made of does not move: frame 0 out is frame 0 in,
/// and `latency` is how far behind the frames handed in the frames out
/// come, which a program that plays or records as it goes waits for -
/// not a delay in the sound.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do: the one that has the resampler.
///
/// OWNERSHIP:
/// Nothing is allocated.
///
/// NOTES:
/// 44.1 kHz into 48 kHz at ACRS_GOOD: flat to 19845 Hz, 100 dB down from
/// 22050 Hz, 144 taps, a latency of 72 frames in (1.6 ms).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenResampler`, `Resample`
///
/// EXAMPLES:
/// ```zig
/// var info: ac.ResamplerInfo = .{};
/// acb.GetResamplerInfo(resampler, &info);
/// ```
pub fn GetResamplerInfo(_: *AudioCodecBase, resampler: *ac.Resampler, info: *ac.ResamplerInfo) void {
    const state: *const _resample.State = @ptrCast(@alignCast(resampler));
    const plan = &state.plan;
    info.* = .{
        .rate = plan.rate,
        .to_rate = plan.to_rate,
        .channels = plan.channels,
        .form = state.form,
        .to_form = state.to_form,
        .quality = plan.quality,
        .taps = plan.taps,
        .latency = plan.half,
        .memory = @intCast(state.bytes),
        .frames_in = state.taken,
        .frames_out = state.made,
    };
    if (plan.taps != 0) {
        const grade = _resample.grades[plan.quality];
        const half: f64 = @as(f64, @floatFromInt(@min(plan.rate, plan.to_rate))) * 0.5;
        info.passband = @intFromFloat(grade.pass * half);
        info.stopband = @intFromFloat(half);
        info.attenuation = grade.attenuation;
    }
}
