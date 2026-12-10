// SPDX-License-Identifier: MIT
//! WriteAv1Sequence: an AV1 sequence header written, as the payload of
//! its OBU.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const av1 = vp.av1;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an AV1 sequence header OBU's payload into a bit buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteAv1Sequence(base: *VideoParseBase, bits: *vp.VideoBits, seq: *const av1.Av1Sequence) i32
/// ```
///
/// SINCE: 1.5. LVO -72.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the payload starts.
/// - `seq`: the sequence as the parser hands it out (`Av1Sequence`):
///   its first `operating_points` operating points, the fields the
///   syntax codes. `chosen_operating_point_idc` is not read.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the payload's trailing bits - on a
/// byte. VPERR_CORRUPT for a value the syntax cannot hold (a profile
/// past 2, more than 32 operating points, a bit depth the profile has
/// not, a size wider than its bits, a colour format the profile has
/// not); VPERR_OVERFLOW when the buffer is too small, and
/// `bits.overflow` set. On either, `bits` is as it was.
///
/// BEHAVIOR:
/// sequence_header_obu( ) (5.5) with trailing_bits( ): the timing and
/// decoder model information, the operating points, the sizes, the
/// tools, color_config( ). seq_choose_screen_content_tools and
/// seq_choose_integer_mv are set where the field holds the SELECT
/// value. The colour description is written where
/// `color_description_present_flag` is set or a description is not 2,
/// unspecified. A reduced still picture header is written where
/// `reduced_still_picture_header` is set: then only its first operating
/// point's level.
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
/// A sequence header read from a stream is written again as it came,
/// bit for bit.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteAv1Frame`, `WriteObu`, `WriteVideoConfig`
///
/// EXAMPLES:
/// ```zig
/// var seq: vp.av1.Av1Sequence = .{ .frame_width_bits = 11, .frame_height_bits = 11,
///     .max_frame_width = 1920, .max_frame_height = 1080, .enable_order_hint = true, .order_hint_bits = 7,
///     .enable_cdef = true };
/// seq.seq_level_idx[0] = 8; // level 4.0
/// if (vpb.WriteAv1Sequence(&bits, &seq) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteAv1Sequence(_: *VideoParseBase, bits: *vp.VideoBits, seq: *const av1.Av1Sequence) i32 {
    var w = Writer.begin(bits);
    w.put(3, seq.seq_profile);
    if (seq.seq_profile > 2) w.bad = true;
    w.flag(seq.still_picture);
    w.flag(seq.reduced_still_picture_header);
    if (seq.reduced_still_picture_header) {
        w.put(5, seq.seq_level_idx[0]);
    } else {
        timingAndOperatingPoints(&w, seq);
    }
    if (seq.frame_width_bits < 1 or seq.frame_height_bits < 1 or seq.frame_width_bits > 16 or seq.frame_height_bits > 16) {
        w.bad = true;
    } else {
        w.put(4, seq.frame_width_bits - 1);
        w.put(4, seq.frame_height_bits - 1);
        if (seq.max_frame_width < 1 or seq.max_frame_height < 1) w.bad = true;
        w.put(@intCast(seq.frame_width_bits), seq.max_frame_width -% 1);
        w.put(@intCast(seq.frame_height_bits), seq.max_frame_height -% 1);
    }
    if (!seq.reduced_still_picture_header) {
        w.flag(seq.frame_id_numbers_present_flag);
        if (seq.frame_id_numbers_present_flag) {
            const delta_len = seq.delta_frame_id_length;
            if (delta_len < 2 or seq.frame_id_length < delta_len + 1) w.bad = true;
            w.put(4, delta_len -| 2);
            w.put(3, seq.frame_id_length -| (delta_len + 1));
        }
    }
    w.flag(seq.use_128x128_superblock);
    w.flag(seq.enable_filter_intra);
    w.flag(seq.enable_intra_edge_filter);
    if (!seq.reduced_still_picture_header) {
        w.flag(seq.enable_interintra_compound);
        w.flag(seq.enable_masked_compound);
        w.flag(seq.enable_warped_motion);
        w.flag(seq.enable_dual_filter);
        w.flag(seq.enable_order_hint);
        if (seq.enable_order_hint) {
            w.flag(seq.enable_jnt_comp);
            w.flag(seq.enable_ref_frame_mvs);
        }
        const choose_tools = seq.seq_force_screen_content_tools == av1.SELECT_SCREEN_CONTENT_TOOLS;
        w.flag(choose_tools);
        if (!choose_tools) w.put(1, seq.seq_force_screen_content_tools);
        if (seq.seq_force_screen_content_tools > 0) {
            const choose_mv = seq.seq_force_integer_mv == av1.SELECT_INTEGER_MV;
            w.flag(choose_mv);
            if (!choose_mv) w.put(1, seq.seq_force_integer_mv);
        }
        if (seq.enable_order_hint) {
            if (seq.order_hint_bits < 1) w.bad = true;
            w.put(3, seq.order_hint_bits -| 1);
        }
    }
    w.flag(seq.enable_superres);
    w.flag(seq.enable_cdef);
    w.flag(seq.enable_restoration);
    colorConfig(&w, seq);
    w.flag(seq.film_grain_params_present);
    w.trailing();
    return w.finish();
}

/// From timing_info_present_flag to the last operating point.
fn timingAndOperatingPoints(w: *Writer, seq: *const av1.Av1Sequence) void {
    w.flag(seq.timing_info_present_flag);
    var decoder_model = false;
    if (seq.timing_info_present_flag) {
        w.put(32, seq.num_units_in_display_tick);
        w.put(32, seq.time_scale);
        w.flag(seq.equal_picture_interval);
        if (seq.equal_picture_interval) uvlc(w, seq.num_ticks_per_picture -% 1);
        decoder_model = seq.decoder_model_info_present_flag;
        w.flag(decoder_model);
        if (decoder_model) {
            if (seq.buffer_delay_length < 1 or seq.buffer_removal_time_length < 1 or seq.frame_presentation_time_length < 1) w.bad = true;
            w.put(5, seq.buffer_delay_length -| 1);
            w.put(32, seq.num_units_in_decoding_tick);
            w.put(5, seq.buffer_removal_time_length -| 1);
            w.put(5, seq.frame_presentation_time_length -| 1);
        }
    }
    w.flag(seq.initial_display_delay_present_flag);
    if (seq.operating_points < 1 or seq.operating_points > 32) {
        w.bad = true;
        return;
    }
    w.put(5, seq.operating_points - 1);
    for (0..seq.operating_points) |i| {
        w.put(12, seq.operating_point_idc[i]);
        w.put(5, seq.seq_level_idx[i]);
        if (seq.seq_level_idx[i] > 7) w.flag(seq.seq_tier[i]);
        if (decoder_model) {
            w.flag(seq.decoder_model_present_for_this_op[i]);
            if (seq.decoder_model_present_for_this_op[i]) {
                const len: u6 = @intCast(@min(seq.buffer_delay_length, 32));
                w.put(len, seq.decoder_buffer_delay[i]);
                w.put(len, seq.encoder_buffer_delay[i]);
                w.flag(seq.low_delay_mode_flag[i]);
            }
        }
        if (seq.initial_display_delay_present_flag) {
            w.flag(seq.initial_display_delay_present_for_this_op[i]);
            if (seq.initial_display_delay_present_for_this_op[i]) {
                if (seq.initial_display_delay[i] < 1) w.bad = true;
                w.put(4, seq.initial_display_delay[i] -| 1);
            }
        }
    }
}

/// uvlc( ) (4.10.3): the zeros, a one, then the value's bits after its
/// leading one.
fn uvlc(w: *Writer, value: u32) void {
    if (value == 0xFFFF_FFFF) {
        w.bad = true;
        return;
    }
    const code: u32 = value + 1;
    const len: u6 = @intCast(32 - @clz(code));
    w.put(len - 1, 0);
    w.put(len, code);
}

/// color_config( ) (5.5.2).
fn colorConfig(w: *Writer, seq: *const av1.Av1Sequence) void {
    const depth = seq.bit_depth;
    const profile = seq.seq_profile;
    w.flag(depth > 8);
    if (profile == 2 and depth > 8) {
        w.flag(depth == 12);
        if (depth != 10 and depth != 12) w.bad = true;
    } else if (depth != 8 and depth != 10) w.bad = true;
    if (profile == 1) {
        if (seq.mono_chrome) w.bad = true;
    } else w.flag(seq.mono_chrome);
    const described = seq.color_description_present_flag or seq.color_primaries != 2 or
        seq.transfer_characteristics != 2 or seq.matrix_coefficients != 2;
    w.flag(described);
    if (described) {
        w.put(8, seq.color_primaries);
        w.put(8, seq.transfer_characteristics);
        w.put(8, seq.matrix_coefficients);
    }
    if (seq.mono_chrome) {
        w.flag(seq.color_range);
        return;
    }
    if (seq.color_primaries == av1.CP_BT_709 and seq.transfer_characteristics == av1.TC_SRGB and seq.matrix_coefficients == av1.MC_IDENTITY) {
        // sRGB: full range and 4:4:4, not coded.
        if (!seq.color_range or seq.subsampling_x != 0 or seq.subsampling_y != 0) w.bad = true;
    } else {
        w.flag(seq.color_range);
        if (profile == 0) {
            if (seq.subsampling_x != 1 or seq.subsampling_y != 1) w.bad = true;
        } else if (profile == 1) {
            if (seq.subsampling_x != 0 or seq.subsampling_y != 0) w.bad = true;
        } else if (depth == 12) {
            w.put(1, seq.subsampling_x);
            if (seq.subsampling_x == 1) {
                w.put(1, seq.subsampling_y);
            } else if (seq.subsampling_y != 0) w.bad = true;
        } else if (seq.subsampling_x != 1 or seq.subsampling_y != 0) w.bad = true;
        if (seq.subsampling_x == 1 and seq.subsampling_y == 1) w.put(2, seq.chroma_sample_position);
    }
    w.flag(seq.separate_uv_delta_q);
}
