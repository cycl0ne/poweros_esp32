// SPDX-License-Identifier: MIT
//! WriteHevcSps: an HEVC sequence parameter set written, its VUI and
//! range extension with it, as the RBSP of a NAL unit.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const hevc = vp.hevc;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an HEVC sequence parameter set's RBSP into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteHevcSps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const hevc.HevcSps) i32
/// ```
///
/// SINCE: 1.5. LVO -60.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the RBSP starts.
/// - `sps`: the sequence as the parser hands it out (`HevcSps`): the
///   fields the syntax codes, `st_rps` its first `num_st_rps` short-term
///   sets, `lt_poc_lsb_sps` its first `num_lt_sps` long-term pictures,
///   `scaling` its lists where `scaling_data_present` is set. `valid` is
///   not read.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits. VPERR_CORRUPT
/// for a value the syntax cannot hold (an id past 15, a size of 0, a
/// short-term set whose pictures are not in order, a latency below the
/// reordering); VPERR_OVERFLOW when the buffer is too small, and
/// `bits.overflow` set. On either, `bits` is as it was.
///
/// BEHAVIOR:
/// seq_parameter_set_rbsp( ) (7.3.2.2) with rbsp_trailing_bits( ):
/// profile_tier_level( ) with the general fields alone; the conformance
/// window where one of its offsets is not 0; the buffering of each
/// sub-layer where `sub_layer_ordering_present` is set, each the same -
/// sps_max_latency_increase_plus1 from `max_latency`; the scaling lists
/// each said once - as the default, a copy of an earlier list, or its
/// coefficients; every short-term set coded on its own, none predicted
/// from another.
///
/// The VUI (annex E) is written where `vui_present` is set or anything
/// it holds differs from its default, the colour description where
/// `colour_description_present` is set or a description is not 2; the
/// timing without HRD parameters. The range extension is written where
/// one of its flags is set.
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
/// A sequence read from a stream is written again as it came, bit for
/// bit, unless the stream had HRD parameters - left out -, short-term
/// sets predicted from one another, sub-layers with buffering of their
/// own, or a list said where it was the default.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteHevcVps`, `WriteHevcPps`, `WriteHevcSlice`, `WriteNalUnit`
///
/// EXAMPLES:
/// ```zig
/// var sps: vp.hevc.HevcSps = .{ .profile_idc = 1, .profile_compat = 0x6, .level_idc = 93,
///     .width = 1920, .height = 1080, .log2_ctb = 5, .log2_max_tb = 5, .conf_bottom = 4 };
/// if (vpb.WriteHevcSps(&bits, &sps) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteHevcSps(_: *VideoParseBase, bits: *vp.VideoBits, sps: *const hevc.HevcSps) i32 {
    var w = Writer.begin(bits);
    w.put(4, sps.vps_id);
    if (sps.max_sub_layers < 1 or sps.max_sub_layers > 7) w.bad = true;
    const sub_layers_minus1: u32 = sps.max_sub_layers -| 1;
    w.put(3, sub_layers_minus1);
    w.flag(sps.temporal_id_nesting);
    _writer.hevcProfileTierLevel(&w, sps, sub_layers_minus1);
    if (sps.sps_id > 15 or sps.chroma_format_idc > 3) w.bad = true;
    w.ue(sps.sps_id);
    w.ue(sps.chroma_format_idc);
    if (sps.chroma_format_idc == 3) w.flag(sps.separate_colour_plane);
    if (sps.width == 0 or sps.height == 0) w.bad = true;
    w.ue(sps.width);
    w.ue(sps.height);
    const window = sps.conf_left != 0 or sps.conf_right != 0 or sps.conf_top != 0 or sps.conf_bottom != 0;
    w.flag(window);
    if (window) {
        w.ue(sps.conf_left);
        w.ue(sps.conf_right);
        w.ue(sps.conf_top);
        w.ue(sps.conf_bottom);
    }
    if (sps.bit_depth_luma < 8 or sps.bit_depth_chroma < 8) w.bad = true;
    w.ue(sps.bit_depth_luma -| 8);
    w.ue(sps.bit_depth_chroma -| 8);
    if (sps.log2_max_poc_lsb < 4 or sps.log2_max_poc_lsb > 16) w.bad = true;
    w.ue(sps.log2_max_poc_lsb -| 4);
    w.flag(sps.sub_layer_ordering_present);
    buffering(&w, sps, sub_layers_minus1);
    if (sps.log2_min_cb < 3 or sps.log2_ctb < sps.log2_min_cb or sps.log2_min_tb < 2 or sps.log2_max_tb < sps.log2_min_tb) w.bad = true;
    w.ue(sps.log2_min_cb -| 3);
    w.ue(sps.log2_ctb -| sps.log2_min_cb);
    w.ue(sps.log2_min_tb -| 2);
    w.ue(sps.log2_max_tb -| sps.log2_min_tb);
    w.ue(sps.max_th_depth_inter);
    w.ue(sps.max_th_depth_intra);
    w.flag(sps.scaling_enabled);
    if (sps.scaling_enabled) {
        w.flag(sps.scaling_data_present);
        if (sps.scaling_data_present) _writer.hevcScalingListData(&w, &sps.scaling);
    }
    w.flag(sps.amp);
    w.flag(sps.sao);
    w.flag(sps.pcm);
    if (sps.pcm) {
        if (sps.pcm_depth_luma < 1 or sps.pcm_depth_chroma < 1 or sps.log2_min_pcm < 3 or sps.log2_max_pcm < sps.log2_min_pcm) w.bad = true;
        w.put(4, sps.pcm_depth_luma -| 1);
        w.put(4, sps.pcm_depth_chroma -| 1);
        w.ue(sps.log2_min_pcm -| 3);
        w.ue(sps.log2_max_pcm -| sps.log2_min_pcm);
        w.flag(sps.pcm_loop_filter_disabled);
    }
    if (sps.num_st_rps > 64) w.bad = true;
    const sets: u32 = @min(sps.num_st_rps, 64);
    w.ue(sets);
    for (0..sets) |idx| _writer.hevcStRefPicSet(&w, &sps.st_rps[idx], @intCast(idx));
    w.flag(sps.long_term_present);
    if (sps.long_term_present) {
        if (sps.num_lt_sps > 32) w.bad = true;
        const pictures: u32 = @min(sps.num_lt_sps, 32);
        w.ue(pictures);
        for (0..pictures) |k| {
            w.put(@intCast(sps.log2_max_poc_lsb), sps.lt_poc_lsb_sps[k]);
            w.flag(sps.lt_used_sps >> @intCast(k) & 1 != 0);
        }
    }
    w.flag(sps.temporal_mvp);
    w.flag(sps.strong_intra_smoothing);
    const vui = vuiWanted(sps);
    w.flag(vui);
    if (vui) writeVui(&w, sps);
    const range = sps.transform_skip_rotation or sps.transform_skip_context or sps.implicit_rdpcm or
        sps.explicit_rdpcm or sps.extended_precision or sps.intra_smoothing_disabled or
        sps.high_precision_offsets or sps.persistent_rice or sps.cabac_bypass_alignment;
    w.flag(range); // sps_extension_present_flag
    if (range) {
        w.flag(true); // sps_range_extension_flag
        w.put(7, 0); // the multilayer, 3D and screen content extensions, sps_extension_4bits
        w.flag(sps.transform_skip_rotation);
        w.flag(sps.transform_skip_context);
        w.flag(sps.implicit_rdpcm);
        w.flag(sps.explicit_rdpcm);
        w.flag(sps.extended_precision);
        w.flag(sps.intra_smoothing_disabled);
        w.flag(sps.high_precision_offsets);
        w.flag(sps.persistent_rice);
        w.flag(sps.cabac_bypass_alignment);
    }
    w.trailing();
    return w.finish();
}

/// sps_max_dec_pic_buffering_minus1, sps_max_num_reorder_pics and
/// sps_max_latency_increase_plus1, for each sub-layer that says them.
fn buffering(w: *Writer, sps: *const hevc.HevcSps, sub_layers_minus1: u32) void {
    if (sps.max_dec_pic_buffering < 1 or sps.max_dec_pic_buffering > 16 or sps.max_num_reorder >= sps.max_dec_pic_buffering) w.bad = true;
    var latency_plus1: u32 = 0;
    if (sps.max_latency != 0) {
        if (sps.max_latency < sps.max_num_reorder) w.bad = true;
        latency_plus1 = sps.max_latency -| sps.max_num_reorder + 1;
    }
    const layers: u32 = if (sps.sub_layer_ordering_present) sub_layers_minus1 + 1 else 1;
    for (0..layers) |_| {
        w.ue(sps.max_dec_pic_buffering -| 1);
        w.ue(sps.max_num_reorder);
        w.ue(latency_plus1);
    }
}

fn colourWanted(sps: *const hevc.HevcSps) bool {
    return sps.colour_description_present or sps.colour_primaries != 2 or sps.transfer != 2 or sps.matrix != 2;
}

fn signalWanted(sps: *const hevc.HevcSps) bool {
    return sps.video_signal_present or sps.full_range or sps.video_format != 5 or colourWanted(sps);
}

fn chromaLocWanted(sps: *const hevc.HevcSps) bool {
    return sps.chroma_loc_present or sps.chroma_loc_top != 0 or sps.chroma_loc_bottom != 0;
}

fn aspectWanted(sps: *const hevc.HevcSps) bool {
    return sps.aspect_ratio_present or sps.aspect_ratio_idc != 0;
}

fn vuiWanted(sps: *const hevc.HevcSps) bool {
    return sps.vui_present or aspectWanted(sps) or sps.overscan_present or signalWanted(sps) or
        chromaLocWanted(sps) or sps.neutral_chroma or sps.field_seq or sps.frame_field_info_present or
        sps.default_display_window or sps.timing or sps.restriction;
}

/// vui_parameters( ) (E.2.1), without HRD parameters.
fn writeVui(w: *Writer, sps: *const hevc.HevcSps) void {
    const aspect = aspectWanted(sps);
    w.flag(aspect);
    if (aspect) {
        w.put(8, sps.aspect_ratio_idc);
        if (sps.aspect_ratio_idc == 255) {
            w.put(16, sps.sar_width);
            w.put(16, sps.sar_height);
        }
    }
    w.flag(sps.overscan_present);
    if (sps.overscan_present) w.flag(sps.overscan_appropriate);
    const signal = signalWanted(sps);
    w.flag(signal);
    if (signal) {
        w.put(3, sps.video_format);
        w.flag(sps.full_range);
        const colour = colourWanted(sps);
        w.flag(colour);
        if (colour) {
            w.put(8, sps.colour_primaries);
            w.put(8, sps.transfer);
            w.put(8, sps.matrix);
        }
    }
    const chroma_loc = chromaLocWanted(sps);
    w.flag(chroma_loc);
    if (chroma_loc) {
        w.ue(sps.chroma_loc_top);
        w.ue(sps.chroma_loc_bottom);
    }
    w.flag(sps.neutral_chroma);
    w.flag(sps.field_seq);
    w.flag(sps.frame_field_info_present);
    w.flag(sps.default_display_window);
    if (sps.default_display_window) {
        w.ue(sps.def_disp_left);
        w.ue(sps.def_disp_right);
        w.ue(sps.def_disp_top);
        w.ue(sps.def_disp_bottom);
    }
    w.flag(sps.timing);
    if (sps.timing) {
        w.put(32, sps.num_units_in_tick);
        w.put(32, sps.time_scale);
        w.flag(sps.poc_proportional_to_timing);
        if (sps.poc_proportional_to_timing) w.ue(sps.num_ticks_poc_diff_one -% 1);
        w.flag(false); // vui_hrd_parameters_present_flag
    }
    w.flag(sps.restriction);
    if (sps.restriction) {
        w.flag(sps.tiles_fixed_structure);
        w.flag(sps.mv_over_pic_boundaries);
        w.flag(sps.restricted_ref_pic_lists);
        w.ue(sps.min_spatial_segmentation);
        w.ue(sps.max_bytes_per_pic_denom);
        w.ue(sps.max_bits_per_min_cu_denom);
        w.ue(sps.log2_max_mv_length_horizontal);
        w.ue(sps.log2_max_mv_length_vertical);
    }
}
