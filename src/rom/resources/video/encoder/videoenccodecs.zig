// SPDX-License-Identifier: MPL-2.0
//! VideoEncCodecs: which codecs the chip encodes, and within what.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const Backend = @import("_encoder.zig").Backend;

/// Says which codecs the chip's encoder takes, and what one of them
/// takes.
///
/// SYNOPSIS:
/// ```zig
/// fn VideoEncCodecs(vb: *VideoBase, codec: u32,
///     limits: ?*VideoEncLimits) u32
/// ```
///
/// SINCE: 1.14. LVO -36.
///
/// INPUTS:
/// - `codec` - a VDCODEC_* bit whose limits are wanted, or 0.
/// - `limits` - filled in for `codec` where the chip encodes it; may be
///   null. Its `formats`, where not 0, names the picture formats the
///   most size is wanted for (`1 << VEFMT_*` each); 0 asks for the size
///   every format the encoder takes holds.
///
/// RESULT:
/// A VDCODEC_* bit for each codec the chip encodes; 0 when the machine
/// has no encoder, or its chip would not wake or its firmware would not
/// start.
///
/// BEHAVIOR:
/// Answered from what the chip is, without waking it: whether its
/// firmware speaks to the encoder is found by the first
/// OpenVideoEncoder. Where `codec` is one of the bits answered and
/// `limits` is not null, `limits` says the least and the most size that
/// codec's encoder takes, the size it rounds a picture up to, and the
/// picture formats it takes (`1 << VEFMT_*` each); otherwise `limits` is
/// left as it was.
///
/// On the BCM2711 the VideoCore's firmware encodes H.264 where the board
/// lists its queue - from 32 x 32 to 1920 x 1920, in whole macroblocks,
/// from NV12 or I420; the BCM2712 has no encoder. On x86-64 an AMD
/// graphics device's encodes H.264 from 128 x 128 to 4096 x 2304, from
/// NV12, I420 and 32-bit RGB, and from 1.17 on H.265 from 130 x 128 to
/// 4096 x 2304, 64 columns at a time across, from P010 as well; from
/// 1.18 on AV1 from 128 x 128 to 8192 x 4352, likewise - each as far as
/// the device's memory holds it. From 1.23 on the most size is the
/// largest whose session - its pictures, its packets, its reconstructed
/// pictures - fits the largest piece of the device's memory free
/// (amdgpu.resource's AvailGPUMemory) in each format asked about: where
/// the codec's most does not, it is shrunk, width and height in
/// proportion, to a multiple of the alignment, and both are 0 where not
/// even the least size fits. AV1 at 8192 x 4352 takes 307 MiB from NV12
/// and I420, 477 from 32-bit RGB and 511 from P010; of the 384 MiB a
/// Radeon 780M's 512 have to hand out, P010 holds 7040 x 3728.
///
/// CONTEXT:
/// - Waits: on an AMD graphics device, for amdgpu.resource's memory
///   lock. - Interrupts: no.
/// - Locks: amdgpu.resource's memory lock, on an AMD graphics device.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing.
///
/// NOTES:
/// What the device's memory holds changes as decoders, encoders and
/// screens take it and give it back: the limits are those of the moment
/// they are asked for, which an OpenVideoEncoder just after holds to.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoEncoder`, `VideoDecCodecs`
///
/// EXAMPLES:
/// ```zig
/// var limits: video.VideoEncLimits = .{ .formats = 1 << video.VEFMT_NV12 };
/// if (vb.VideoEncCodecs(video.VDCODEC_AV1, &limits) & video.VDCODEC_AV1 != 0) {
///     // NV12 pictures up to limits.most_width x limits.most_height
/// }
/// ```
pub fn VideoEncCodecs(vb: *VideoBase, codec: u32, limits: ?*types.VideoEncLimits) u32 {
    return Backend.codecs(vb, codec, limits);
}
