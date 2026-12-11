// SPDX-License-Identifier: MIT
//! WriteVideoDelimiter: what starts an access unit or a temporal unit -
//! H.264's or HEVC's access unit delimiter, AV1's temporal delimiter.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const _base = @import("../videoparse_base.zig");
const VideoParseBase = _base.VideoParseBase;

/// Writes the delimiter that starts an access unit or a temporal unit
/// into a byte buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteVideoDelimiter(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, pic_type: u32, flags: u32) i32
/// ```
///
/// SINCE: 1.5. LVO -88.
///
/// INPUTS:
/// - `out`: the buffer, `bit_pos` on a byte: where the delimiter goes.
/// - `codec`: VPCODEC_H264, VPCODEC_HEVC or VPCODEC_AV1.
/// - `pic_type`: the slice types the access unit's picture has - H.264's
///   primary_pic_type, 0 to 7 (0 I, 1 I and P, 2 I, P and B, ...);
///   HEVC's pic_type, 0 to 2. Not read for AV1.
/// - `flags`: for H.264 and HEVC what goes before the unit, as
///   `WriteNalUnit` takes it (VPNAL_*); for AV1 VPOBU_EXTENSION or 0.
///
/// RESULT:
/// VPERR_OK, `out.bit_pos` past the delimiter. VPERR_CORRUPT for a
/// picture type past the codec's, a flag `WriteNalUnit` or `WriteObu`
/// refuses, a buffer not on a byte; VPERR_UNSUPPORTED for another codec;
/// VPERR_OVERFLOW when the buffer is too small, and `out.overflow` set.
/// On any of them `out` is as it was.
///
/// BEHAVIOR:
/// H.264: access_unit_delimiter_rbsp( ) (7.3.2.4) in a NAL unit of type
/// 9, nal_ref_idc 0. HEVC: access_unit_delimiter_rbsp( ) (7.3.2.5) in a
/// unit of type 35, TemporalId 0. AV1: a temporal delimiter OBU (5.6),
/// of size 0 - its layer 0 where VPOBU_EXTENSION asks for the
/// extension. Each is made by `WriteNalUnit` or `WriteObu`.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. The buffer stays the caller's.
///
/// NOTES:
/// None.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteNalUnit`, `WriteObu`
///
/// EXAMPLES:
/// ```zig
/// _ = vpb.WriteVideoDelimiter(&out, vp.VPCODEC_H264, 0, vp.VPNAL_LENGTH);
/// ```
pub fn WriteVideoDelimiter(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, pic_type: u32, flags: u32) i32 {
    const vpb = _base.iface(base);
    switch (codec) {
        vp.VPCODEC_H264, vp.VPCODEC_HEVC => {
            const hevc = codec == vp.VPCODEC_HEVC;
            if (pic_type > @as(u32, if (hevc) 2 else 7)) return vp.VPERR_CORRUPT;
            // pic_type or primary_pic_type in three bits, then the stop bit.
            const rbsp = [1]u8{@intCast(pic_type << 5 | 0x10)};
            const nal_type = if (hevc) vp.hevc.HEVC_NAL_AUD else vp.h264.H264_NAL_AUD;
            return vpb.WriteNalUnit(out, codec, nal_type, 0, &rbsp, 1, flags);
        },
        vp.VPCODEC_AV1 => return vpb.WriteObu(out, vp.av1.OBU_TEMPORAL_DELIMITER, 0, 0, null, 0, flags),
        else => return vp.VPERR_UNSUPPORTED,
    }
}
