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
///   null.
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
/// 1.18 on AV1 from 128 x 128 to 8192 x 4352, likewise.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no.
/// - Locks: none taken. - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `OpenVideoEncoder`, `VideoDecCodecs`
///
/// EXAMPLES:
/// ```zig
/// var limits: video.VideoEncLimits = .{};
/// if (vb.VideoEncCodecs(video.VDCODEC_H264, &limits) & video.VDCODEC_H264 != 0) {
///     // limits.most_width x limits.most_height at the most
/// }
/// ```
pub fn VideoEncCodecs(vb: *VideoBase, codec: u32, limits: ?*types.VideoEncLimits) u32 {
    return Backend.codecs(vb, codec, limits);
}
