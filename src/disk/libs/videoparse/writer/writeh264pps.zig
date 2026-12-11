// SPDX-License-Identifier: MIT
//! WriteH264Pps: an H.264 picture parameter set written, as the RBSP of
//! a NAL unit.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const h264 = vp.h264;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an H.264 picture parameter set's RBSP into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteH264Pps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const h264.H264Pps, sps: *const h264.H264Sps) i32
/// ```
///
/// SINCE: 1.5. LVO -48.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the RBSP starts.
/// - `pps`: the picture parameter set as the parser hands it out
///   (`H264Pps`). `valid` is not read; `group_ids`, of a slice group map
///   of type 6, holds one id for each of the sequence's map units.
/// - `sps`: the sequence parameter set it names: its scaling lists are
///   what a picture's fall back to, its chroma format says how many 8x8
///   lists there are, its size how many map units.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
/// for a value the syntax cannot hold (an id past 255, more than eight
/// slice groups, more than 32 references, a weighted_bipred_idc of 3, a
/// type 6 map without its ids); VPERR_OVERFLOW when the buffer is too
/// small, and `bits.overflow` set. On either, `bits` is as it was.
///
/// BEHAVIOR:
/// pic_parameter_set_rbsp( ) (7.3.2.2) with rbsp_trailing_bits( ). The
/// slice groups are written for each map type. `deblocking_control` is
/// written as the structure holds it. The fields after
/// redundant_pic_cnt_present_flag - the 8x8 transform, the picture's
/// scaling lists, the second chroma QP offset - are written where one of
/// them says something: the 8x8 transform on, scaling lists of the
/// picture's own, or a second offset other than the first. A list is
/// said only where it differs from what the fall-back rule gives (Table
/// 7-2: the sequence's lists where it has its own, the defaults
/// otherwise).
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
/// A picture parameter set read from a stream is written again as it
/// came, bit for bit, unless it said its last three fields with nothing
/// in them.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteH264Sps`, `WriteH264Slice`, `WriteNalUnit`
///
/// EXAMPLES:
/// ```zig
/// var pps: vp.h264.H264Pps = .{ .deblocking_control = true };
/// if (vpb.WriteH264Pps(&bits, &pps, &sps) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteH264Pps(_: *VideoParseBase, bits: *vp.VideoBits, pps: *const h264.H264Pps, sps: *const h264.H264Sps) i32 {
    var w = Writer.begin(bits);
    if (pps.sps_id > 31) w.bad = true;
    w.ue(pps.pps_id);
    w.ue(pps.sps_id);
    w.flag(pps.cabac);
    w.flag(pps.bottom_field_poc_present);
    if (pps.num_slice_groups < 1 or pps.num_slice_groups > 8) w.bad = true;
    w.ue(pps.num_slice_groups -| 1);
    if (pps.num_slice_groups > 1 and pps.num_slice_groups <= 8) sliceGroups(&w, pps, sps);
    for (pps.num_ref_idx_default) |count| {
        if (count < 1 or count > 32) w.bad = true;
        w.ue(count -| 1);
    }
    w.flag(pps.weighted_pred);
    if (pps.weighted_bipred_idc > 2) w.bad = true;
    w.put(2, pps.weighted_bipred_idc);
    w.se(pps.init_qp - 26);
    w.se(pps.init_qs - 26);
    w.se(pps.chroma_qp_offset[0]);
    w.flag(pps.deblocking_control);
    w.flag(pps.constrained_intra_pred);
    w.flag(pps.redundant_pic_cnt_present);
    if (pps.transform_8x8 or pps.scaling_present or pps.chroma_qp_offset[1] != pps.chroma_qp_offset[0]) {
        w.flag(pps.transform_8x8);
        w.flag(pps.scaling_present);
        if (pps.scaling_present) {
            const lists8: u32 = if (pps.transform_8x8) (if (sps.chroma_format_idc == 3) 6 else 2) else 0;
            _writer.h264ScalingLists(&w, &pps.scaling, lists8, if (sps.scaling_present) &sps.scaling else null);
        }
        w.se(pps.chroma_qp_offset[1]);
    }
    w.trailing();
    return w.finish();
}

/// The slice groups' map (7.3.2.2), of a picture with more than one.
fn sliceGroups(w: *Writer, pps: *const h264.H264Pps, sps: *const h264.H264Sps) void {
    if (pps.slice_group_map_type > 6) w.bad = true;
    w.ue(pps.slice_group_map_type);
    switch (pps.slice_group_map_type) {
        0 => for (pps.run_length[0..pps.num_slice_groups]) |run| {
            if (run == 0) w.bad = true;
            w.ue(run -| 1);
        },
        2 => for (0..pps.num_slice_groups - 1) |group| {
            w.ue(pps.top_left[group]);
            w.ue(pps.bottom_right[group]);
        },
        3, 4, 5 => {
            w.flag(pps.change_direction);
            if (pps.change_rate == 0) w.bad = true;
            w.ue(pps.change_rate -| 1);
        },
        6 => {
            const map_units = sps.width_mbs * sps.height_map_units;
            const ids = pps.group_ids orelse {
                w.bad = true;
                return;
            };
            if (map_units == 0) {
                w.bad = true;
                return;
            }
            w.ue(map_units - 1);
            const width = _writer.ceilLog2(pps.num_slice_groups);
            for (ids[0..map_units]) |group| w.put(width, group);
        },
        else => {},
    }
}
