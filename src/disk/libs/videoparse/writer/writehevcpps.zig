// SPDX-License-Identifier: MIT
//! WriteHevcPps: an HEVC picture parameter set written, its range
//! extension with it, as the RBSP of a NAL unit.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const hevc = vp.hevc;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an HEVC picture parameter set's RBSP into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteHevcPps(base: *VideoParseBase, bits: *vp.VideoBits, pps: *const hevc.HevcPps) i32
/// ```
///
/// SINCE: 1.5. LVO -64.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the RBSP starts.
/// - `pps`: the picture parameter set as the parser hands it out
///   (`HevcPps`): `column_width` and `row_height` each tile's but the
///   last where `tiles` is set and `uniform_spacing` is not, `scaling`
///   its lists where `scaling_present` is set. `valid` is not read.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
/// for a value the syntax cannot hold (an id past 63, a sequence id past
/// 15, no references, more than 15, a tile of no width, an odd filter
/// offset); VPERR_OVERFLOW when the buffer is too small, and
/// `bits.overflow` set. On either, `bits` is as it was.
///
/// BEHAVIOR:
/// pic_parameter_set_rbsp( ) (7.3.2.3) with rbsp_trailing_bits( ).
/// deblocking_filter_control_present_flag is set where the deblocking
/// says anything but the defaults - the override enabled, the filter
/// off, an offset. The scaling lists are each said once - as the
/// default, a copy of an earlier list, or their coefficients. The range
/// extension is written where one of its fields is not its default: a
/// largest transform skip size other than 4x4, cross-component
/// prediction, chroma QP offset lists, SAO offset scales.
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
/// The range extension is read only for a sequence of a profile that has
/// it (`HevcSps.profile_idc` 4 or more): a picture parameter set with
/// one belongs with such a sequence.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteHevcSps`, `WriteHevcSlice`, `WriteNalUnit`
///
/// EXAMPLES:
/// ```zig
/// var pps: vp.hevc.HevcPps = .{ .loop_filter_across_slices = true, .cu_qp_delta_enabled = true };
/// if (vpb.WriteHevcPps(&bits, &pps) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteHevcPps(_: *VideoParseBase, bits: *vp.VideoBits, pps: *const hevc.HevcPps) i32 {
    var w = Writer.begin(bits);
    if (pps.pps_id > 63 or pps.sps_id > 15) w.bad = true;
    w.ue(pps.pps_id);
    w.ue(pps.sps_id);
    w.flag(pps.dependent_slice_segments);
    w.flag(pps.output_flag_present);
    w.put(3, pps.num_extra_slice_header_bits);
    w.flag(pps.sign_data_hiding);
    w.flag(pps.cabac_init_present);
    for (pps.num_ref_idx_default) |count| {
        if (count < 1 or count > 15) w.bad = true;
        w.ue(count -| 1);
    }
    w.se(pps.init_qp - 26);
    w.flag(pps.constrained_intra_pred);
    w.flag(pps.transform_skip);
    w.flag(pps.cu_qp_delta_enabled);
    if (pps.cu_qp_delta_enabled) w.ue(pps.diff_cu_qp_delta_depth);
    chromaOffset(&w, pps.cb_qp_offset);
    chromaOffset(&w, pps.cr_qp_offset);
    w.flag(pps.slice_chroma_qp_offsets_present);
    w.flag(pps.weighted_pred);
    w.flag(pps.weighted_bipred);
    w.flag(pps.transquant_bypass);
    w.flag(pps.tiles);
    w.flag(pps.entropy_coding_sync);
    if (pps.tiles) {
        const columns = pps.num_tile_columns;
        const rows = pps.num_tile_rows;
        if (columns < 1 or rows < 1 or columns > hevc.max_tile_columns or rows > hevc.max_tile_rows) {
            w.bad = true;
        } else {
            w.ue(columns - 1);
            w.ue(rows - 1);
            w.flag(pps.uniform_spacing);
            if (!pps.uniform_spacing) {
                for (pps.column_width[0 .. columns - 1]) |width| {
                    if (width == 0) w.bad = true;
                    w.ue(width -| 1);
                }
                for (pps.row_height[0 .. rows - 1]) |height| {
                    if (height == 0) w.bad = true;
                    w.ue(height -| 1);
                }
            }
            w.flag(pps.loop_filter_across_tiles);
        }
    }
    w.flag(pps.loop_filter_across_slices);
    const deblocking = pps.deblocking_override_enabled or pps.deblocking_disabled or pps.beta_offset != 0 or pps.tc_offset != 0;
    w.flag(deblocking);
    if (deblocking) {
        w.flag(pps.deblocking_override_enabled);
        w.flag(pps.deblocking_disabled);
        if (!pps.deblocking_disabled) {
            filterOffset(&w, pps.beta_offset);
            filterOffset(&w, pps.tc_offset);
        }
    }
    w.flag(pps.scaling_present);
    if (pps.scaling_present) _writer.hevcScalingListData(&w, &pps.scaling);
    w.flag(pps.lists_modification_present);
    if (pps.log2_parallel_merge_level < 2) w.bad = true;
    w.ue(pps.log2_parallel_merge_level -| 2);
    w.flag(pps.slice_header_extension_present);
    const range = (pps.transform_skip and pps.log2_max_transform_skip_size != 2) or pps.cross_component_prediction or
        pps.chroma_qp_offset_list_enabled or pps.log2_sao_offset_scale_luma != 0 or pps.log2_sao_offset_scale_chroma != 0;
    w.flag(range); // pps_extension_present_flag
    if (range) {
        w.flag(true); // pps_range_extension_flag
        w.put(7, 0); // the multilayer, 3D and screen content extensions, pps_extension_4bits
        if (pps.transform_skip) {
            if (pps.log2_max_transform_skip_size < 2) w.bad = true;
            w.ue(pps.log2_max_transform_skip_size -| 2);
        }
        w.flag(pps.cross_component_prediction);
        w.flag(pps.chroma_qp_offset_list_enabled);
        if (pps.chroma_qp_offset_list_enabled) {
            w.ue(pps.diff_cu_chroma_qp_offset_depth);
            const len = pps.chroma_qp_offset_list_len;
            if (len < 1 or len > 6) {
                w.bad = true;
            } else {
                w.ue(len - 1);
                for (0..len) |k| {
                    chromaOffset(&w, pps.cb_qp_offset_list[k]);
                    chromaOffset(&w, pps.cr_qp_offset_list[k]);
                }
            }
        }
        w.ue(pps.log2_sao_offset_scale_luma);
        w.ue(pps.log2_sao_offset_scale_chroma);
    }
    w.trailing();
    return w.finish();
}

/// A chroma QP offset: -12 to 12.
fn chromaOffset(w: *Writer, offset: i8) void {
    if (offset < -12 or offset > 12) w.bad = true;
    w.se(offset);
}

/// pps_beta_offset_div2 or pps_tc_offset_div2 of an offset kept doubled:
/// even, -12 to 12.
fn filterOffset(w: *Writer, offset: i8) void {
    if (@rem(offset, 2) != 0 or offset < -12 or offset > 12) w.bad = true;
    w.se(@divTrunc(@as(i32, offset), 2));
}
