// SPDX-License-Identifier: MIT
//! WriteHevcVps: an HEVC video parameter set written, of a stream of one
//! layer, as the RBSP of a NAL unit.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const hevc = vp.hevc;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an HEVC video parameter set's RBSP into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteHevcVps(base: *VideoParseBase, bits: *vp.VideoBits, vps: *const hevc.HevcVps) i32
/// ```
///
/// SINCE: 1.5. LVO -56.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the RBSP starts.
/// - `vps`: the video parameter set (`HevcVps`): its id, the layers and
///   sub-layers, the general profile, tier and level, the highest
///   sub-layer's buffering, the timing. `valid` is not read.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
/// for a value the syntax cannot hold (an id past 15, more than 7
/// sub-layers, a buffer of no pictures or of fewer than it reorders);
/// VPERR_OVERFLOW when the buffer is too small, and `bits.overflow`
/// set. On either, `bits` is as it was.
///
/// BEHAVIOR:
/// video_parameter_set_rbsp( ) (7.3.2.1) with rbsp_trailing_bits( ):
/// profile_tier_level( ) with the general fields alone, no sub-layer
/// saying a profile or level of its own; the buffering of each
/// sub-layer where `sub_layer_ordering_present` is set, each the same;
/// one layer set (vps_num_layer_sets_minus1 0); the timing without HRD
/// parameters; no extension.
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
/// The decoder of the base layer reads nothing of it, but a stream
/// needs it before its first sequence parameter set.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteHevcSps`, `WriteNalUnit`, `WriteVideoConfig`
///
/// EXAMPLES:
/// ```zig
/// var vps: vp.hevc.HevcVps = .{ .profile_idc = 1, .profile_compat = 0x6, .level_idc = 93 };
/// if (vpb.WriteHevcVps(&bits, &vps) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteHevcVps(_: *VideoParseBase, bits: *vp.VideoBits, vps: *const hevc.HevcVps) i32 {
    var w = Writer.begin(bits);
    w.put(4, vps.vps_id);
    w.flag(vps.base_layer_internal);
    w.flag(vps.base_layer_available);
    if (vps.max_layers < 1 or vps.max_sub_layers < 1 or vps.max_sub_layers > 7) w.bad = true;
    w.put(6, vps.max_layers -| 1);
    const sub_layers_minus1: u32 = vps.max_sub_layers -| 1;
    w.put(3, sub_layers_minus1);
    w.flag(vps.temporal_id_nesting);
    w.put(16, 0xFFFF);
    _writer.hevcProfileTierLevel(&w, vps, sub_layers_minus1);
    w.flag(vps.sub_layer_ordering_present);
    if (vps.max_dec_pic_buffering < 1 or vps.max_dec_pic_buffering > 16 or vps.max_num_reorder >= vps.max_dec_pic_buffering) w.bad = true;
    const layers: u32 = if (vps.sub_layer_ordering_present) sub_layers_minus1 + 1 else 1;
    for (0..layers) |_| {
        w.ue(vps.max_dec_pic_buffering -| 1);
        w.ue(vps.max_num_reorder);
        w.ue(vps.max_latency_increase_plus1);
    }
    w.put(6, vps.max_layer_id);
    w.ue(0); // vps_num_layer_sets_minus1
    w.flag(vps.timing);
    if (vps.timing) {
        w.put(32, vps.num_units_in_tick);
        w.put(32, vps.time_scale);
        w.flag(vps.poc_proportional_to_timing);
        if (vps.poc_proportional_to_timing) w.ue(vps.num_ticks_poc_diff_one -% 1);
        w.ue(0); // vps_num_hrd_parameters
    }
    w.flag(false); // vps_extension_flag
    w.trailing();
    return w.finish();
}
