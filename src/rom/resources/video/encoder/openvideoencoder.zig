// SPDX-License-Identifier: MPL-2.0
//! OpenVideoEncoder: an encoder for a codec, a size and a rate.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Opens an encoder for a stream of pictures.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenVideoEncoder(vb: *VideoBase, params: *const VideoEncParams,
///     err: ?*u32) ?*VideoEncoder
/// ```
///
/// SINCE: 1.14. LVO -40.
///
/// INPUTS:
/// - `params` - what to encode: the codec, the pictures' size, frame
///   rate and format, the way of spending bits, the GOP, the profile and
///   level wished for, the preset (see VideoEncParams).
/// - `err` - where the reason goes when the call fails; may be null.
///
/// RESULT:
/// The encoder, its packets to come in the order its pictures are fed;
/// null when it cannot be had, with `err` set to: VDERR_UNSUPPORTED for
/// a codec the chip does not encode or parameters it does not take - a
/// size outside VideoEncCodecs' limits or odd, a format it does not
/// read, a frame rate of 0, VERC_ABR or VERC_CBR without a bit rate, a
/// profile or a level the codec's encoder does not code, or a size and
/// rate the highest level does not hold; VDERR_NO_ENGINE when the chip
/// would not wake, its firmware is missing or its firmware's encoder
/// speaks an older interface; VDERR_NO_MEMORY; VDERR_BUSY when the chip
/// runs as many sessions as it can. `err` is VDERR_OK on success.
///
/// BEHAVIOR:
/// The parameters are checked against what VideoEncCodecs says of the
/// codec. The first encoder or decoder opened wakes the chip and starts
/// its firmware, read from the disk as a decoder's first open does. The
/// encoder's memory on the chip's side - its pictures, its packets, its
/// reference pictures - is taken here, and the session begun on the
/// chip, its rate control with it; the call waits for the chip to take
/// it.
///
/// Unless `profile` and `level` are given, the encoder chooses them:
/// H.264's main profile, and the lowest level whose limits hold the size
/// and the frame rate. GetVideoEncoderInfo says what was chosen, and
/// what else the stream's headers must say.
///
/// CONTEXT:
/// - Waits: yes, for the disk and the chip. - Interrupts: no.
/// - Locks: the resource's, around the chip. - Process: yes, where the
///   chip still has to be woken - its firmware is read from the disk.
///
/// OWNERSHIP:
/// The encoder is the caller's until CloseVideoEncoder; `params` is
/// copied.
///
/// NOTES:
/// One task uses an encoder at a time. Several may be open at once, and
/// decoders beside them: the chip takes their work in turn.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `VideoEncCodecs`, `GetVideoEncoderInfo`, `FeedVideoEncoder`,
/// `CloseVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// const params: video.VideoEncParams = .{ .width = 1920, .height = 1080, .rate_num = 60 };
/// var err: u32 = 0;
/// const enc = vb.OpenVideoEncoder(&params, &err) orelse return fail(err);
/// defer vb.CloseVideoEncoder(enc);
/// ```
pub fn OpenVideoEncoder(vb: *VideoBase, params: *const types.VideoEncParams, err: ?*u32) ?*types.VideoEncoder {
    var limits: types.VideoEncLimits = .{};
    const codec = params.codec;
    if (codec == 0 or codec & (codec - 1) != 0 or Backend.codecs(vb, codec, &limits) & codec == 0)
        return failed(err, types.VDERR_UNSUPPORTED);
    if (!encoding.fits(params, &limits)) return failed(err, types.VDERR_UNSUPPORTED);
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    const session = Backend.open(vb, params) catch |why| return failed(err, encoding.code(why));
    if (err) |e| e.* = types.VDERR_OK;
    return encoding.handle(session);
}

fn failed(err: ?*u32, why: u32) ?*types.VideoEncoder {
    if (err) |e| e.* = why;
    return null;
}
