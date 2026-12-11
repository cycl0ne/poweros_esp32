// SPDX-License-Identifier: MIT
//! A STAND-IN, for the encoder's tests only: H.264's headers written as
//! the encoder's stream needs them, until videoparse.library writes them
//! (its calls replace this file). The sequence and picture parameter
//! sets (7.3.2.1, 7.3.2.2) and the slice header (7.3.3) of the kinds of
//! stream the encoder makes - Constrained Baseline, Main or High, frames
//! without a VUI, CAVLC or CABAC, the 8x8 transform or not, flat scaling
//! lists, slices of an IDR picture's I slices or P slices of one
//! reference picture without list modifications and with the sliding
//! window's marking, the order counts of type 2, the deblocking filter
//! on or switched off by each slice - from the `H264Sps`, `H264Pps` and `H264SliceHeader` it says them
//! with; and each RBSP as a NAL unit in Annex B form, its emulation
//! prevention bytes put in (7.4.1).

const std = @import("std");
const sdk = @import("sdk");
const h264 = @import("h264core");
const syntax = sdk.videoparse.h264;
const Writer = h264.Writer;

/// seq_parameter_set_rbsp() of Baseline, Main, Extended or High; High's
/// without scaling matrices.
pub fn sequence(writer: *Writer, sps: *const syntax.H264Sps) void {
    const high = sps.profile_idc == 100;
    std.debug.assert(sps.profile_idc == 66 or sps.profile_idc == 77 or sps.profile_idc == 88 or high);
    std.debug.assert(sps.poc_type == 2 and sps.frame_mbs_only and !sps.timing and !sps.scaling_present);
    writer.put(sps.profile_idc, 8);
    writer.put(sps.constraint_flags, 8);
    writer.put(sps.level_idc, 8);
    writer.ue(sps.sps_id);
    if (high) {
        writer.ue(sps.chroma_format_idc);
        writer.ue(sps.bit_depth_luma - 8);
        writer.ue(sps.bit_depth_chroma - 8);
        writer.flag(sps.transform_bypass);
        // seq_scaling_matrix_present_flag
        writer.flag(false);
    }
    writer.ue(sps.log2_max_frame_num - 4);
    writer.ue(sps.poc_type);
    writer.ue(sps.max_num_ref_frames);
    writer.flag(sps.gaps_allowed);
    writer.ue(sps.width_mbs - 1);
    writer.ue(sps.height_map_units - 1);
    writer.flag(sps.frame_mbs_only);
    writer.flag(sps.direct_8x8_inference);
    const cropped = sps.crop_left != 0 or sps.crop_right != 0 or sps.crop_top != 0 or sps.crop_bottom != 0;
    writer.flag(cropped);
    if (cropped) {
        writer.ue(sps.crop_left);
        writer.ue(sps.crop_right);
        writer.ue(sps.crop_top);
        writer.ue(sps.crop_bottom);
    }
    // vui_parameters_present_flag
    writer.flag(false);
}

/// pic_parameter_set_rbsp() of one slice group, the High profiles' tail
/// when it has the 8x8 transform - without scaling matrices.
pub fn picture(writer: *Writer, pps: *const syntax.H264Pps) void {
    std.debug.assert(pps.num_slice_groups == 1 and !pps.scaling_present);
    writer.ue(pps.pps_id);
    writer.ue(pps.sps_id);
    writer.flag(pps.cabac);
    writer.flag(pps.bottom_field_poc_present);
    writer.ue(pps.num_slice_groups - 1);
    writer.ue(pps.num_ref_idx_default[0] - 1);
    writer.ue(pps.num_ref_idx_default[1] - 1);
    writer.flag(pps.weighted_pred);
    writer.put(pps.weighted_bipred_idc, 2);
    writer.se(pps.init_qp - 26);
    writer.se(pps.init_qs - 26);
    writer.se(pps.chroma_qp_offset[0]);
    writer.flag(pps.deblocking_control);
    writer.flag(pps.constrained_intra_pred);
    writer.flag(pps.redundant_pic_cnt_present);
    if (pps.transform_8x8 or pps.chroma_qp_offset[1] != pps.chroma_qp_offset[0]) {
        writer.flag(pps.transform_8x8);
        // pic_scaling_matrix_present_flag
        writer.flag(false);
        writer.se(pps.chroma_qp_offset[1]);
    }
}

/// slice_header() of an IDR picture's I slice or of a P slice in a
/// stream of `sps` and `pps`.
pub fn slice(writer: *Writer, sps: *const syntax.H264Sps, pps: *const syntax.H264Pps, header: *const syntax.H264SliceHeader) void {
    std.debug.assert((header.idr and header.kind == .i) or (!header.idr and header.kind == .p));
    std.debug.assert(!pps.weighted_pred and !pps.redundant_pic_cnt_present);
    std.debug.assert(header.list_op_count[0] == 0 and !header.adaptive_marking and header.nal_ref_idc != 0);
    writer.ue(header.first_mb);
    writer.ue(@as(u32, @intFromEnum(header.kind)) + (if (header.all_same) @as(u32, 5) else 0));
    writer.ue(header.pps_id);
    writer.put(header.frame_num, @intCast(sps.log2_max_frame_num));
    if (header.idr) writer.ue(header.idr_pic_id);
    if (header.kind == .p) {
        // num_ref_idx_active_override_flag, and the count when it says
        // other than the PPS.
        const override = header.num_ref_idx[0] != pps.num_ref_idx_default[0];
        writer.flag(override);
        if (override) writer.ue(header.num_ref_idx[0] - 1);
        // ref_pic_list_modification_flag_l0: the list as it is made.
        writer.flag(false);
    }
    // dec_ref_pic_marking().
    if (header.idr) {
        writer.flag(header.no_output_of_prior_pics);
        writer.flag(header.long_term_reference);
    } else {
        // adaptive_ref_pic_marking_mode_flag: the sliding window.
        writer.flag(false);
    }
    if (pps.cabac and header.kind != .i) writer.ue(header.cabac_init_idc);
    writer.se(header.qp - pps.init_qp);
    if (pps.deblocking_control) {
        writer.ue(header.disable_deblocking);
        if (header.disable_deblocking != 1) {
            writer.se(@divTrunc(@as(i32, header.alpha_offset), 2));
            writer.se(@divTrunc(@as(i32, header.beta_offset), 2));
        }
    }
}

/// A NAL unit in Annex B form: a start code, its header byte, and the
/// RBSP with an emulation prevention byte after each two zero bytes that
/// a byte of 3 or less follows - and after the last byte when it is zero
/// (cabac_zero_words).
pub fn unit(out: *std.ArrayList(u8), allocator: std.mem.Allocator, ref_idc: u8, kind: u8, rbsp: []const u8) !void {
    try out.appendSlice(allocator, &.{ 0, 0, 0, 1, ref_idc << 5 | kind });
    var zeros: u32 = 0;
    for (rbsp) |byte| {
        if (zeros >= 2 and byte <= 3) {
            try out.append(allocator, 3);
            zeros = 0;
        }
        try out.append(allocator, byte);
        zeros = if (byte == 0) zeros + 1 else 0;
    }
    if (zeros > 0) try out.append(allocator, 3);
}

/// The parameter sets as two NAL units.
pub fn parameterSets(out: *std.ArrayList(u8), allocator: std.mem.Allocator, enc: *const h264.Encoder) !void {
    var buffer: [256]u8 = undefined;
    var writer = Writer.init(&buffer);
    sequence(&writer, &enc.sps);
    try unit(out, allocator, 3, 7, buffer[0..writer.finish()]);
    writer = Writer.init(&buffer);
    picture(&writer, &enc.pps);
    try unit(out, allocator, 3, 8, buffer[0..writer.finish()]);
}

/// A picture coded as its slice's NAL unit - the parameter sets' before
/// an IDR picture's - its header written in front of what the encoder
/// writes; what the encoder made of it.
pub fn codedPicture(out: *std.ArrayList(u8), allocator: std.mem.Allocator, enc: *h264.Encoder, frame: *const sdk.rtg.RtgYuv) !h264.EncoderCoded {
    const plan = try enc.begin(frame);
    if (plan.kind == .idr) try parameterSets(out, allocator, enc);
    const rbsp = try allocator.alloc(u8, enc.mostBytes());
    defer allocator.free(rbsp);
    var writer = Writer.init(rbsp);
    slice(&writer, &enc.sps, &enc.pps, &enc.slice);
    writer.flush();
    const coded = try enc.encode(rbsp, writer.position());
    try unit(out, allocator, enc.slice.nal_ref_idc, enc.slice.nal_kind, rbsp[0..coded.bytes]);
    return coded;
}
