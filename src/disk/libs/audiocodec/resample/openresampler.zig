// SPDX-License-Identifier: MIT
//! OpenResampler: a converter of sound from one rate to another, its
//! filter's table computed.

const sdk = @import("sdk");
const exec = sdk.exec;
const ac = sdk.audiocodec;
const utility = sdk.utility;
const AudioCodecBase = @import("../audiocodec_base.zig").AudioCodecBase;
const _resample = @import("_resample.zig");

/// Opens a converter of sound from one rate to another.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenResampler(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.Resampler
/// ```
///
/// SINCE: 1.20. LVO -72.
///
/// INPUTS:
/// - `tags`: `ACA_Rate` and `ACA_ToRate`, the frames a second in and
///   out, each from 1000 to 768000 - neither has a default;
///   `ACA_Channels`, 1 to 8, 2 when not given; `ACA_Form` and
///   `ACA_ToForm`, the forms in and out (ACFORM_S16, ACFORM_S32,
///   ACFORM_F32), 16 bits in when not given and out as in;
///   `ACA_Quality`, ACRS_FAST, ACRS_GOOD or ACRS_BEST, ACRS_GOOD when not
///   given.
/// - `err`: where to say why it failed (ACERR_*), or null.
///
/// RESULT:
/// The resampler, ready for the sound's first frames; or null, with `err`
/// set: ACERR_UNSUPPORTED for a rate or a channel count out of range, a
/// form or quality it does not know, a rate missing; ACERR_NOMEMORY.
///
/// BEHAVIOR:
/// A frame out is made from the frames in around its moment by a
/// low-pass filter - a sinc under a Kaiser window, as long before the
/// moment as after it - so the sound is not shifted: frame 0 out is
/// frame 0 in (`Resample`). The quality says how flat the passband is
/// kept, as a share of the lower rate's half, and how far down
/// everything is from that half on, so that nothing folds back into the
/// sound going down and no image of it is left above going up:
///
/// | Quality    | Flat to | Within    | From the half on |
/// |------------|---------|-----------|------------------|
/// | ACRS_FAST  | 0.80    | 0.003 dB  | 70 dB down       |
/// | ACRS_GOOD  | 0.90    | 0.0001 dB | 100 dB down      |
/// | ACRS_BEST  | 0.95    | 0.0001 dB | 120 dB down      |
///
/// 44.1 kHz into 48 kHz at ACRS_GOOD is flat to 19845 Hz and 100 dB down
/// from 22050 Hz on. The filter weighs as many frames in as its band
/// needs at the lower rate - 144 at ACRS_GOOD going up, more going down,
/// where the frames come faster: 160 for 48 kHz into 44.1, 416 for 48
/// into 16. Its weights are computed here, once: a row for each moment
/// between two frames in that a frame out falls on - `to_rate` / the
/// rates' greatest common divisor of them, 160 for 44.1 into 48 - and
/// where that is more than the quality keeps (64, 256, 1024), that many
/// rows and a frame between two of them made from both. Equal rates are
/// a copy from one form into the other.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// The resampler is the caller's, given back with `CloseResampler`. It
/// may be handed to another task; two never use it at once.
///
/// NOTES:
/// What it takes for 44.1 kHz into 48 kHz in stereo: 20 KiB at
/// ACRS_FAST, 99 KiB at ACRS_GOOD, 220 KiB at ACRS_BEST, and as long as
/// 0.11, 0.78 and 1.88 ms to compute its weights on one core of a
/// Ryzen 9 9950X (built ReleaseSafe for x86-64-v2). A ratio of more rows
/// than the quality keeps takes the most: 44.1 into 47.999 kHz 153 KiB
/// at ACRS_GOOD, 1.3 MiB at ACRS_BEST. The weights are computed in
/// double precision, which the 32-bit chips work in software: not
/// measured there.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `Resample`, `GetResamplerInfo`, `CloseResampler`, `OpenAudioEncoder`
///
/// EXAMPLES:
/// ```zig
/// var err: i32 = 0;
/// const resampler = acb.OpenResampler(&[_]utility.TagItem{
///     .{ .tag = ac.ACA_Rate, .data = 44100 },
///     .{ .tag = ac.ACA_ToRate, .data = 48000 },
///     .{ .tag = ac.ACA_Channels, .data = 2 },
///     .{},
/// }, &err) orelse return;
/// defer acb.CloseResampler(resampler);
/// ```
pub fn OpenResampler(base: *AudioCodecBase, tags: ?[*]const utility.TagItem, err: ?*i32) ?*ac.Resampler {
    const sys = base.sys_base;
    const ub = base.utility_base;
    const rate: u32 = @truncate(ub.GetTagData(ac.ACA_Rate, 0, tags));
    const to_rate: u32 = @truncate(ub.GetTagData(ac.ACA_ToRate, 0, tags));
    const channels: u32 = @truncate(ub.GetTagData(ac.ACA_Channels, 2, tags));
    const form: u32 = @truncate(ub.GetTagData(ac.ACA_Form, ac.ACFORM_S16, tags));
    const to_form: u32 = @truncate(ub.GetTagData(ac.ACA_ToForm, form, tags));
    const quality: u32 = @truncate(ub.GetTagData(ac.ACA_Quality, ac.ACRS_GOOD, tags));
    if (!_resample.knownForm(form) or !_resample.knownForm(to_form)) return failed(err, ac.ACERR_UNSUPPORTED);
    const plan = _resample.planFor(rate, to_rate, channels, quality) orelse return failed(err, ac.ACERR_UNSUPPORTED);
    const bytes = _resample.bytesFor(&plan);
    const memory = sys.AllocVec(bytes, exec.MEMF_ANY) orelse return failed(err, ac.ACERR_NOMEMORY);
    const state = _resample.make(@ptrCast(memory), bytes, &plan, form, to_form);
    if (err) |out| out.* = ac.ACERR_OK;
    return @ptrCast(state);
}

fn failed(err: ?*i32, code: i32) ?*ac.Resampler {
    if (err) |out| out.* = code;
    return null;
}
