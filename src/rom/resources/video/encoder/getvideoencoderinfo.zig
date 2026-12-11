// SPDX-License-Identifier: MPL-2.0
//! GetVideoEncoderInfo: what an encoder codes to.

const sdk = @import("sdk");
const types = sdk.resources.video;
const VideoBase = @import("../video_base.zig").VideoBase;
const encoding = @import("_encoder.zig");
const Backend = encoding.Backend;

/// Says what an encoder codes to: what its stream's headers must say.
///
/// SYNOPSIS:
/// ```zig
/// fn GetVideoEncoderInfo(vb: *VideoBase, encoder: *VideoEncoder,
///     info: *VideoEncInfo) u32
/// ```
///
/// SINCE: 1.14. LVO -60.
///
/// INPUTS:
/// - `encoder` - the encoder.
/// - `info` - filled in.
///
/// RESULT:
/// VDERR_OK, with `info` filled in (see VideoEncInfo).
///
/// BEHAVIOR:
/// Answered from what OpenVideoEncoder set up: the profile and level
/// the chip codes to, the size it codes at, how many pictures a picture
/// refers to, the GOP, the largest packet, whether the chip writes the
/// headers itself (VEINFO_OWN_HEADERS) and whether it codes with CABAC
/// (VEINFO_CABAC), and what the picture parameter set and the slice
/// headers say of the quantiser, the deblocking and the CABAC tables.
/// Where the caller writes the headers, it writes them from these: a
/// parameter set that says otherwise makes a stream a decoder reads
/// wrong. The VideoCore's firmware writes its own (VEINFO_OWN_HEADERS):
/// what a header the caller writes would say is 0 there, and its
/// parameter sets come with each key picture's packet. For AV1 the
/// profile and level are seq_profile and seq_level_idx, and the parts
/// of a frame header that depend on the coding are the chip's: the
/// rest is 0.
///
/// CONTEXT:
/// - Waits: no. - Interrupts: no.
/// - Locks: the resource's. - Process: a Task will do.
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
/// `OpenVideoEncoder`, `FeedVideoEncoder`
///
/// EXAMPLES:
/// ```zig
/// var info: video.VideoEncInfo = .{};
/// _ = vb.GetVideoEncoderInfo(enc, &info);
/// sps.profile_idc = @intCast(info.profile);
/// sps.level_idc = @intCast(info.level);
/// ```
pub fn GetVideoEncoderInfo(vb: *VideoBase, encoder: *types.VideoEncoder, info: *types.VideoEncInfo) u32 {
    const sys = vb.sys_base;
    sys.ObtainSemaphore(&vb.lock);
    defer sys.ReleaseSemaphore(&vb.lock);
    return Backend.info(encoding.of(encoder), info);
}
