// SPDX-License-Identifier: MIT
//! WriteH264Sps: an H.264 sequence parameter set written, its VUI with
//! it, as the RBSP of a NAL unit.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const h264 = vp.h264;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an H.264 sequence parameter set's RBSP into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteH264Sps(base: *VideoParseBase, bits: *vp.VideoBits, sps: *const h264.H264Sps) i32
/// ```
///
/// SINCE: 1.5. LVO -44.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the RBSP starts - most often
///   at 0 of a buffer of its own; `WriteNalUnit` makes the unit of it.
/// - `sps`: the sequence as the parser hands it out (`H264Sps`): the
///   fields the syntax codes, `sps_id` to the VUI's. `valid` is not
///   read.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the RBSP's trailing bits - on a byte.
/// VPERR_CORRUPT for a value the syntax cannot hold (an id past 31, a
/// size of 0, a frame number of more than 16 bits); VPERR_OVERFLOW
/// when the buffer is too small, and `bits.overflow` set. On either,
/// `bits` is as it was.
///
/// BEHAVIOR:
/// seq_parameter_set_rbsp( ) (7.3.2.1.1) with rbsp_trailing_bits( ). The
/// chroma format, the bit depths and the scaling lists are written for
/// the profiles that have them (High and those after it). A scaling
/// list is said only where it differs from what the fall-back rule
/// gives (Table 7-2), as the default list where it is that one, and
/// with its last repeated values left out where that is shorter.
/// The cropping is written where one of its four offsets is not 0.
///
/// The VUI (annex E) is written where `vui_present` is set or anything
/// it holds differs from its default: the aspect ratio, the overscan,
/// the video signal type - with the colour description where
/// `colour_description_present` is set or a description is not 2,
/// unspecified -, the chroma location, the timing, `pic_struct_present`
/// and the bitstream restriction. No HRD parameters are written.
///
/// What `WriteH264Sps` writes, the parser reads back into the same
/// fields.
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
/// bit, unless the stream had HRD parameters - left out - or a cropping
/// flag set with four offsets of 0.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteH264Pps`, `WriteH264Slice`, `WriteNalUnit`, `WriteVideoConfig`
///
/// EXAMPLES:
/// ```zig
/// var rbsp: [256]u8 = undefined;
/// var bits: vp.VideoBits = .{ .buffer = &rbsp, .size = rbsp.len };
/// var sps: vp.h264.H264Sps = .{ .profile_idc = 66, .constraint_flags = 0xC0, .level_idc = 31,
///     .width_mbs = 80, .height_map_units = 45, .poc_type = 2, .max_num_ref_frames = 1 };
/// if (vpb.WriteH264Sps(&bits, &sps) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteH264Sps(_: *VideoParseBase, bits: *vp.VideoBits, sps: *const h264.H264Sps) i32 {
    var w = Writer.begin(bits);
    w.put(8, sps.profile_idc);
    w.put(8, sps.constraint_flags);
    w.put(8, sps.level_idc);
    if (sps.sps_id > 31) w.bad = true;
    w.ue(sps.sps_id);
    if (highFields(sps.profile_idc)) {
        if (sps.chroma_format_idc > 3) w.bad = true;
        w.ue(sps.chroma_format_idc);
        if (sps.chroma_format_idc == 3) w.flag(sps.separate_colour_plane);
        if (sps.bit_depth_luma < 8 or sps.bit_depth_chroma < 8 or sps.bit_depth_luma > 14 or sps.bit_depth_chroma > 14) w.bad = true;
        w.ue(sps.bit_depth_luma -| 8);
        w.ue(sps.bit_depth_chroma -| 8);
        w.flag(sps.transform_bypass);
        w.flag(sps.scaling_present);
        if (sps.scaling_present) _writer.h264ScalingLists(&w, &sps.scaling, if (sps.chroma_format_idc == 3) 6 else 2, null);
    }
    if (sps.log2_max_frame_num < 4 or sps.log2_max_frame_num > 16) w.bad = true;
    w.ue(sps.log2_max_frame_num -| 4);
    if (sps.poc_type > 2) w.bad = true;
    w.ue(sps.poc_type);
    if (sps.poc_type == 0) {
        if (sps.log2_max_poc_lsb < 4 or sps.log2_max_poc_lsb > 16) w.bad = true;
        w.ue(sps.log2_max_poc_lsb -| 4);
    } else if (sps.poc_type == 1) {
        w.flag(sps.delta_pic_order_always_zero);
        w.se(sps.offset_for_non_ref_pic);
        w.se(sps.offset_for_top_to_bottom_field);
        w.ue(sps.num_ref_frames_in_poc_cycle);
        for (sps.offset_for_ref_frame[0..sps.num_ref_frames_in_poc_cycle]) |offset| w.se(offset);
    }
    w.ue(sps.max_num_ref_frames);
    w.flag(sps.gaps_allowed);
    if (sps.width_mbs == 0 or sps.height_map_units == 0) w.bad = true;
    w.ue(sps.width_mbs -| 1);
    w.ue(sps.height_map_units -| 1);
    w.flag(sps.frame_mbs_only);
    if (!sps.frame_mbs_only) w.flag(sps.mbaff);
    w.flag(sps.direct_8x8_inference);
    const cropped = sps.crop_left != 0 or sps.crop_right != 0 or sps.crop_top != 0 or sps.crop_bottom != 0;
    w.flag(cropped);
    if (cropped) {
        w.ue(sps.crop_left);
        w.ue(sps.crop_right);
        w.ue(sps.crop_top);
        w.ue(sps.crop_bottom);
    }
    const vui = vuiWanted(sps);
    w.flag(vui);
    if (vui) writeVui(&w, sps);
    w.trailing();
    return w.finish();
}

/// The profiles whose SPS says the chroma format, the bit depths and
/// the scaling lists (7.3.2.1.1).
fn highFields(profile: u8) bool {
    return switch (profile) {
        100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135 => true,
        else => false,
    };
}

fn signalWanted(sps: *const h264.H264Sps) bool {
    return sps.video_signal_present or sps.full_range or sps.video_format != 5 or colourWanted(sps);
}

fn colourWanted(sps: *const h264.H264Sps) bool {
    return sps.colour_description_present or sps.colour_primaries != 2 or sps.transfer != 2 or sps.matrix != 2;
}

fn chromaLocWanted(sps: *const h264.H264Sps) bool {
    return sps.chroma_loc_present or sps.chroma_loc_top != 0 or sps.chroma_loc_bottom != 0;
}

fn aspectWanted(sps: *const h264.H264Sps) bool {
    return sps.aspect_ratio_present or sps.aspect_ratio_idc != 0;
}

fn vuiWanted(sps: *const h264.H264Sps) bool {
    return sps.vui_present or aspectWanted(sps) or sps.overscan_present or signalWanted(sps) or
        chromaLocWanted(sps) or sps.timing or sps.pic_struct_present or sps.restriction;
}

/// vui_parameters( ) (E.1.1), without HRD parameters.
fn writeVui(w: *Writer, sps: *const h264.H264Sps) void {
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
    w.flag(sps.timing);
    if (sps.timing) {
        w.put(32, sps.num_units_in_tick);
        w.put(32, sps.time_scale);
        w.flag(sps.fixed_frame_rate);
    }
    w.flag(false); // nal_hrd_parameters_present_flag
    w.flag(false); // vcl_hrd_parameters_present_flag
    w.flag(sps.pic_struct_present);
    w.flag(sps.restriction);
    if (sps.restriction) {
        w.flag(sps.mv_over_pic_boundaries);
        w.ue(sps.max_bytes_per_pic_denom);
        w.ue(sps.max_bits_per_mb_denom);
        w.ue(sps.log2_max_mv_length_horizontal);
        w.ue(sps.log2_max_mv_length_vertical);
        w.ue(sps.num_reorder_frames);
        w.ue(sps.max_dec_frame_buffering);
    }
}
