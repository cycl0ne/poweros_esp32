// SPDX-License-Identifier: MIT
//! Resample: frames handed to a resampler, and the frames it makes of
//! them.

const sdk = @import("sdk");
const ac = sdk.audiocodec;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _resample = @import("_resample.zig");

/// Converts frames from one rate to the other, a block at a time.
///
/// SYNOPSIS:
/// ```zig
/// fn Resample(base: *AudioCodecBase, resampler: *ac.Resampler, samples: ?*const anyopaque, frames: *u32, out: *anyopaque, room: u32) u32
/// ```
///
/// SINCE: 1.20. LVO -80.
///
/// INPUTS:
/// - `resampler`: an open resampler.
/// - `samples`: frames in, the channels interleaved, in the form
///   `ACA_Form` said; or null for the end of the sound.
/// - `frames`: going in, how many frames `samples` holds; coming out, how
///   many of them were taken. 0 coming out for the end.
/// - `out`: where the frames out go, the channels interleaved, in the
///   form `ACA_ToForm` said.
/// - `room`: how many frames `out` holds.
///
/// RESULT:
/// How many frames were made into `out`: 0 to `room`.
///
/// BEHAVIOR:
/// Frame n out is the sound at the moment n * rate / to_rate frames in -
/// frame 0 out is frame 0 in - so the sound comes out where it went in,
/// and an encoder adds nothing to its priming for it. A frame out is
/// made once the frames in after its moment that it weighs are in - its
/// `latency` (`GetResamplerInfo`), half the filter - so the frames out
/// lag behind the frames handed in by that many, and the first call
/// makes fewer than the frames it takes would.
///
/// Frames in are taken until a frame out is ready that `room` has no
/// space for: a call that takes `frames` frames makes at most
/// `frames * to_rate / rate + 1` of them, rounded down before the 1 is
/// added, so with that much room every frame is taken - unless an
/// earlier call ran out of room, whose frames come out first. A call
/// short of room takes fewer, and the rest are handed in again.
///
/// The end (`samples` null) lets the last frames out, the sound weighed
/// against silence after it: at most `latency * to_rate / rate + 1`
/// frames, over as many calls with null as the room takes, until a call
/// makes none. `rate` frames in make `to_rate` frames out in all, rounded
/// up. Once the last is out, the resampler starts a new sound with the
/// next frames handed in; frames handed in while the end is still coming
/// out are not taken.
///
/// The frames out do not depend on how the sound was handed in: one
/// frame a call or all at once, they are the same to the bit.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do: the one that has the resampler.
///
/// OWNERSHIP:
/// The samples are copied: they are the caller's again when the call
/// returns.
///
/// NOTES:
/// 44.1 kHz into 48 kHz in 16-bit stereo takes 0.85 ms a second of
/// sound at ACRS_FAST, 1.07 ms at ACRS_GOOD, 2.01 ms at ACRS_BEST - and
/// 48 into 44.1 kHz 1.03 ms at ACRS_GOOD, 22.05 into 48 kHz 1.68 ms,
/// whose frames out fall between rows of weights - on one core of a
/// Ryzen 9 9950X, built ReleaseSafe for x86-64-v2: about 930 times as
/// fast as the sound plays at ACRS_GOOD.
///
/// A sample out in a signed form is rounded to the nearest and held to
/// what the form holds: a sound at full scale may overshoot it by the
/// filter's ripple. Floats are handed out as they are, without dither.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenResampler`, `GetResamplerInfo`, `EncodeAudio`
///
/// EXAMPLES:
/// ```zig
/// var at: u32 = 0;
/// while (at < count) {
///     var frames: u32 = count - at;
///     const made = acb.Resample(resampler, &samples[at * 2], &frames, &out, out.len / 2);
///     at += frames;
///     use(out[0 .. made * 2]);
/// }
/// while (true) {
///     var frames: u32 = 0;
///     const made = acb.Resample(resampler, null, &frames, &out, out.len / 2);
///     if (made == 0) break;
///     use(out[0 .. made * 2]);
/// }
/// ```
pub fn Resample(_: *AudioCodecBase, resampler: *ac.Resampler, samples: ?*const anyopaque, frames: *u32, out: *anyopaque, room: u32) u32 {
    const state: *_resample.State = @ptrCast(@alignCast(resampler));
    var taken: u32 = 0;
    const made = _resample.run(state, @ptrCast(samples), frames.*, @ptrCast(out), room, &taken);
    frames.* = taken;
    return made;
}
