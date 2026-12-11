// SPDX-License-Identifier: MIT
//! WriteAv1Frame: an AV1 frame's uncompressed header written, and where
//! the parts of it a chip's encoder writes itself went.
//!
//! The header says some things as changes to what its primary reference
//! frame left - the loop filter's deltas, the global motion - so the
//! writer takes that frame's header to write them against. Global motion
//! parameters are coded relative to the primary's with the
//! sub-exponential code of 5.9.26 and 5.9.27, here in reverse:
//! `encodeSubexp` is the code `decode_subexp` reads, `recenter` the
//! inverse of `inverse_recenter`.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const av1 = vp.av1;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// The loop filter deltas a frame starts from without a primary
/// reference frame (setup_past_independence), and the global motion.
const default_ref_deltas = [8]i8{ 1, 0, 0, 0, -1, 0, -1, -1 };
const identity_gm = [6]i32{ 0, 0, 1 << av1.WARPEDMODEL_PREC_BITS, 0, 0, 1 << av1.WARPEDMODEL_PREC_BITS };

/// Segmentation_Feature_Bits, _Signed and _Max (5.9.14).
const feature_bits = [8]u8{ 8, 6, 6, 6, 6, 3, 0, 0 };
const feature_signed = [8]bool{ true, true, true, true, true, false, false, false };
const feature_max = [8]i16{ 255, 63, 63, 63, 63, 7, 0, 0 };

/// Writes an AV1 frame's uncompressed header into a bit buffer, and says
/// where the parts a chip's encoder writes itself went.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteAv1Frame(base: *VideoParseBase, bits: *vp.VideoBits, header: *const av1.Av1FrameHeader,
///     seq: *const av1.Av1Sequence, primary: ?*const av1.Av1FrameHeader, marks: ?*av1.Av1FrameMarks) i32
/// ```
///
/// SINCE: 1.5. LVO -76.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the header starts - after the
///   OBU's header and size.
/// - `header`: the frame as the parser hands it out (`Av1FrameHeader`).
///   Besides the fields the syntax codes, these are read: `ref_order_hint`
///   for an error resilient frame that names its references' order hints;
///   `order_hints` (each reference's order hint, from LAST_FRAME on) for
///   skip_mode_present; `upscaled_width`, `frame_height` and the render
///   size; `mi_col_starts`, `mi_row_starts`, `tile_cols` and `tile_rows`
///   for the tiles.
/// - `seq`: the sequence header the frame belongs to.
/// - `primary`: the header of the frame `primary_ref_frame` names - what
///   the loop filter deltas and the global motion are said against -, or
///   null where `primary_ref_frame` is PRIMARY_REF_NONE.
/// - `marks`: where the parts went, or null.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the header's last field - not on a
/// byte. VPERR_CORRUPT for a value the syntax cannot hold (a size past
/// the sequence's bits or a size of a frame that does not override the
/// sequence's, a layout of tiles the syntax cannot say, a quantiser
/// delta past -64 to 63, chroma deltas that differ without
/// `separate_uv_delta_q`, a global motion parameter off its precision, a
/// primary reference frame without `primary`, a reference's
/// `delta_frame_id` of 0); VPERR_UNSUPPORTED for what the writer leaves
/// out: the presentation times of a decoder model; VPERR_OVERFLOW when
/// the buffer is too small, and `bits.overflow` set. On any of them
/// `bits` is as it was and `marks` is not written.
///
/// BEHAVIOR:
/// uncompressed_header( ) (5.9.2), without the trailing bits of a frame
/// header OBU or the byte alignment before a frame OBU's tile group,
/// which are the caller's. What is derived is written from the fields:
/// `frame_is_intra` from `frame_type`; a frame's lossless segments from
/// its quantisers; render_and_frame_size_different where the render
/// size is not the frame's; diff_uv_delta where V's deltas are not U's;
/// loop_filter_delta_update where `loop_filter_delta_update` is set or a
/// delta differs from the primary frame's (the defaults without one),
/// each delta's update flag where it differs; the global motion types.
///
/// An inter frame names its seven references by `ref_frame_idx`, never
/// by frame_refs_short_signaling, and says its size itself, never as a
/// reference's (found_ref 0). The tiles are written as uniform where
/// `mi_col_starts` and `mi_row_starts` are the uniform layout of
/// `tile_cols_log2` and `tile_rows_log2`, and each tile's size
/// otherwise. Where the sequence has frame ids, `current_frame_id`,
/// `display_frame_id` of a frame shown again and each reference's
/// `delta_frame_id` are written. A decoder model's
/// buffer_removal_time_present_flag is written as 0, and an intra
/// frame's force_integer_mv, which is 1 whatever it says, as 0. The film
/// grain is said whole where it is applied, never loaded from a
/// reference frame (update_grain 1).
///
/// `marks` are each part's first bit, counted as `bits.bit_pos` counts
/// them, and its length: allow_high_precision_mv, the interpolation
/// filter (is_filter_switchable and interpolation_filter),
/// tile_info( ), quantization_params( ), delta_q_params( ),
/// delta_lf_params( ), loop_filter_params( ), cdef_params( ) and
/// read_tx_mode( ). A part the frame does not have is marked where it
/// would have been, its length 0.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated. The buffer and `marks` stay the caller's.
///
/// NOTES:
/// A header read from a stream is written again with the same fields;
/// the bits differ where the stream named its references by short
/// signaling, took its size or its film grain from a reference, or coded
/// a flag the fields cannot tell from its default - diff_uv_delta with
/// equal deltas, a delta update of no change.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteAv1Sequence`, `WriteObu`, `NextVideoEvent`
///
/// EXAMPLES:
/// ```zig
/// var frame: vp.av1.Av1FrameHeader = .{ .frame_type = vp.av1.KEY_FRAME, .show_frame = true,
///     .refresh_frame_flags = 0xFF, .base_q_idx = 120 };
/// var marks: vp.av1.Av1FrameMarks = .{};
/// if (vpb.WriteAv1Frame(&bits, &frame, &seq, null, &marks) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteAv1Frame(_: *VideoParseBase, bits: *vp.VideoBits, header: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence, primary: ?*const av1.Av1FrameHeader, marks: ?*av1.Av1FrameMarks) i32 {
    var w = Writer.begin(bits);
    var found: av1.Av1FrameMarks = .{};
    frame(&w, header, seq, primary, &found);
    const result = w.finish();
    if (result == vp.VPERR_OK) {
        if (marks) |out| out.* = found;
    }
    return result;
}

fn planes(seq: *const av1.Av1Sequence) u32 {
    return if (seq.mono_chrome) 1 else 3;
}

/// get_relative_dist (7.12.3).
fn dist(seq: *const av1.Av1Sequence, a: u32, b: u32) i32 {
    if (!seq.enable_order_hint) return 0;
    const diff: i32 = @as(i32, @intCast(a)) - @as(i32, @intCast(b));
    const m = @as(i32, 1) << @intCast(seq.order_hint_bits - 1);
    return (diff & (m - 1)) - (diff & m);
}

const all_frames: u8 = 0xFF;

/// What a frame header's syntax implies where it does not code it, and
/// what decides which fields it codes.
const Implied = struct {
    reduced: bool,
    intra: bool,
    switch_frame: bool,
    key_shown: bool,
    timed: bool,
    error_resilient: bool,
    refresh: u8,
    size_override: bool,
    allow_sct: bool,
    force_integer_mv: bool,
    has_primary: bool,
};

/// The values of `Implied` for `h` in `seq`: worked out apart from the
/// writing, each once.
fn implied(h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) Implied {
    const reduced = seq.reduced_still_picture_header;
    const intra = h.frame_type == av1.INTRA_ONLY_FRAME or h.frame_type == av1.KEY_FRAME;
    const switch_frame = h.frame_type == av1.SWITCH_FRAME;
    const key_shown = h.frame_type == av1.KEY_FRAME and h.show_frame;
    const error_resilient = reduced or switch_frame or key_shown or h.error_resilient_mode;
    const allow_sct = if (seq.seq_force_screen_content_tools == av1.SELECT_SCREEN_CONTENT_TOOLS)
        h.allow_screen_content_tools
    else
        seq.seq_force_screen_content_tools == 1;
    const integer_mv = if (seq.seq_force_integer_mv == av1.SELECT_INTEGER_MV)
        h.force_integer_mv
    else
        seq.seq_force_integer_mv == 1;
    return .{
        .reduced = reduced,
        .intra = intra,
        .switch_frame = switch_frame,
        .key_shown = key_shown,
        .timed = seq.decoder_model_info_present_flag and !seq.equal_picture_interval,
        .error_resilient = error_resilient,
        .refresh = if (switch_frame or key_shown) all_frames else h.refresh_frame_flags,
        .size_override = switch_frame or (!reduced and h.frame_size_override_flag),
        .allow_sct = allow_sct,
        .force_integer_mv = intra or (allow_sct and integer_mv),
        .has_primary = !(intra or error_resilient) and h.primary_ref_frame != av1.PRIMARY_REF_NONE,
    };
}

fn frame(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence, primary: ?*const av1.Av1FrameHeader, found: *av1.Av1FrameMarks) void {
    const im = implied(h, seq);
    const reduced = im.reduced;
    const intra = im.intra;
    const switch_frame = im.switch_frame;
    const key_shown = im.key_shown;
    const timed = im.timed;
    const error_resilient = im.error_resilient;
    const refresh = im.refresh;
    const size_override = im.size_override;
    const allow_sct = im.allow_sct;
    const force_integer_mv = im.force_integer_mv;
    const has_primary = im.has_primary;
    if (has_primary and primary == null) w.bad = true;
    const base: ?*const av1.Av1FrameHeader = if (has_primary) primary else null;

    if (reduced) {
        if (!key_shown or h.show_existing_frame) w.bad = true;
    } else {
        w.flag(h.show_existing_frame);
        if (h.show_existing_frame) {
            w.put(3, h.frame_to_show_map_idx);
            if (timed) w.unsupported = true;
            if (seq.frame_id_numbers_present_flag) w.put(@intCast(seq.frame_id_length), h.display_frame_id);
            return;
        }
        w.put(2, h.frame_type);
        w.flag(h.show_frame);
        if (h.show_frame and timed) w.unsupported = true;
        if (!h.show_frame) w.flag(h.showable_frame);
        if (!(switch_frame or key_shown)) w.flag(h.error_resilient_mode);
    }
    w.flag(h.disable_cdf_update);
    if (seq.seq_force_screen_content_tools == av1.SELECT_SCREEN_CONTENT_TOOLS) w.flag(h.allow_screen_content_tools);
    // An intra frame's force_integer_mv is 1 whatever it says: said 0.
    if (allow_sct and seq.seq_force_integer_mv == av1.SELECT_INTEGER_MV) w.flag(!intra and h.force_integer_mv);
    if (seq.frame_id_numbers_present_flag) w.put(@intCast(seq.frame_id_length), h.current_frame_id);
    if (!switch_frame and !reduced) w.flag(h.frame_size_override_flag);
    w.put(@intCast(seq.order_hint_bits), h.order_hint);
    if (!(intra or error_resilient)) {
        if (h.primary_ref_frame > av1.PRIMARY_REF_NONE) w.bad = true;
        w.put(3, h.primary_ref_frame);
    }
    if (seq.decoder_model_info_present_flag) w.flag(false); // buffer_removal_time_present_flag
    if (!(switch_frame or key_shown)) w.put(8, h.refresh_frame_flags);
    if ((!intra or refresh != all_frames) and error_resilient and seq.enable_order_hint) {
        for (h.ref_order_hint) |hint| w.put(@intCast(seq.order_hint_bits), hint);
    }
    if (intra) {
        frameSize(w, h, seq, size_override);
        renderSize(w, h);
        if (allow_sct and h.upscaled_width == h.frame_width) {
            w.flag(h.allow_intrabc);
        } else if (h.allow_intrabc) w.bad = true;
        // Neither is there: each marked where it would be.
        found.allow_high_precision_mv = .{ .bit = w.pos() };
        found.interpolation_filter = .{ .bit = w.pos() };
    } else {
        if (h.allow_intrabc) w.bad = true;
        if (seq.enable_order_hint) w.flag(false); // frame_refs_short_signaling
        for (h.ref_frame_idx, h.delta_frame_id) |idx, delta| {
            w.put(3, idx);
            if (seq.frame_id_numbers_present_flag) {
                if (delta < 1) w.bad = true;
                w.put(@intCast(seq.delta_frame_id_length), delta -% 1);
            }
        }
        if (size_override and !error_resilient) {
            for (0..7) |_| w.flag(false); // found_ref
        }
        frameSize(w, h, seq, size_override);
        renderSize(w, h);
        var from = w.pos();
        if (!force_integer_mv) w.flag(h.allow_high_precision_mv);
        found.allow_high_precision_mv = w.markFrom(from);
        from = w.pos();
        const switchable = h.interpolation_filter == av1.SWITCHABLE;
        w.flag(switchable);
        if (!switchable) w.put(2, h.interpolation_filter);
        found.interpolation_filter = w.markFrom(from);
        w.flag(h.is_motion_mode_switchable);
        if (!(error_resilient or !seq.enable_ref_frame_mvs)) w.flag(h.use_ref_frame_mvs);
    }
    if (!(reduced or h.disable_cdf_update)) w.flag(h.disable_frame_end_update_cdf);
    var from = w.pos();
    tileInfo(w, h, seq);
    found.tile_info = w.markFrom(from);
    from = w.pos();
    quantization(w, h, seq);
    found.quantization_params = w.markFrom(from);
    segmentation(w, h, has_primary);
    from = w.pos();
    if (h.base_q_idx > 0) {
        w.flag(h.delta_q_present);
    } else if (h.delta_q_present) w.bad = true;
    if (h.delta_q_present) w.put(2, h.delta_q_res);
    found.delta_q_params = w.markFrom(from);
    from = w.pos();
    if (h.delta_q_present) {
        if (!h.allow_intrabc) {
            w.flag(h.delta_lf_present);
        } else if (h.delta_lf_present) w.bad = true;
        if (h.delta_lf_present) {
            w.put(2, h.delta_lf_res);
            w.flag(h.delta_lf_multi);
        }
    } else if (h.delta_lf_present) w.bad = true;
    found.delta_lf_params = w.markFrom(from);

    const coded_lossless = codedLossless(h);
    const all_lossless = coded_lossless and h.frame_width == h.upscaled_width;
    from = w.pos();
    if (!(coded_lossless or h.allow_intrabc)) loopFilter(w, h, seq, base);
    found.loop_filter_params = w.markFrom(from);
    from = w.pos();
    if (!(coded_lossless or h.allow_intrabc or !seq.enable_cdef)) cdef(w, h, seq);
    found.cdef_params = w.markFrom(from);
    if (!(all_lossless or h.allow_intrabc or !seq.enable_restoration)) restoration(w, h, seq);
    from = w.pos();
    if (!coded_lossless) w.flag(h.tx_mode == av1.TX_MODE_SELECT);
    found.tx_mode = w.markFrom(from);
    if (!intra) w.flag(h.reference_select);
    if (skipModeAllowed(h, seq, intra)) w.flag(h.skip_mode_present);
    if (!(intra or error_resilient or !seq.enable_warped_motion)) w.flag(h.allow_warped_motion);
    w.flag(h.reduced_tx_set);
    if (!intra) globalMotion(w, h, if (base) |p| &p.gm_params else null);
    if (seq.film_grain_params_present and (h.show_frame or h.showable_frame)) filmGrain(w, h, seq);
}

/// Points of a scaling function: each a value above the one before and
/// its scaling.
fn grainPoints(w: *Writer, count: u8, most: u8, values: []const u8, scalings: []const u8) void {
    if (count > most) {
        w.bad = true;
        return;
    }
    w.put(4, count);
    for (0..count) |i| {
        if (i > 0 and values[i] <= values[i - 1]) w.bad = true;
        w.put(8, values[i]);
        w.put(8, scalings[i]);
    }
}

/// film_grain_params( ) (5.9.30), each said whole: update_grain 1.
fn filmGrain(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) void {
    const grain = &h.film_grain;
    w.flag(grain.apply_grain);
    if (!grain.apply_grain) return;
    w.put(16, grain.grain_seed);
    if (h.frame_type == av1.INTER_FRAME) w.flag(true); // update_grain
    grainPoints(w, grain.num_y_points, 14, &grain.point_y_value, &grain.point_y_scaling);
    if (seq.mono_chrome) {
        if (grain.chroma_scaling_from_luma) w.bad = true;
    } else w.flag(grain.chroma_scaling_from_luma);
    if (seq.mono_chrome or grain.chroma_scaling_from_luma or (seq.subsampling_x == 1 and seq.subsampling_y == 1 and grain.num_y_points == 0)) {
        if (grain.num_cb_points != 0 or grain.num_cr_points != 0) w.bad = true;
    } else {
        grainPoints(w, grain.num_cb_points, 10, &grain.point_cb_value, &grain.point_cb_scaling);
        grainPoints(w, grain.num_cr_points, 10, &grain.point_cr_value, &grain.point_cr_scaling);
    }
    w.put(2, grain.grain_scaling_minus_8);
    w.put(2, grain.ar_coeff_lag);
    const lag: u32 = @min(grain.ar_coeff_lag, 3);
    const num_pos_luma: u32 = 2 * lag * (lag + 1);
    const num_pos_chroma = if (grain.num_y_points > 0) num_pos_luma + 1 else num_pos_luma;
    if (grain.num_y_points > 0) {
        for (grain.ar_coeffs_y_plus_128[0..num_pos_luma]) |coeff| w.put(8, coeff);
    }
    if (grain.chroma_scaling_from_luma or grain.num_cb_points > 0) {
        for (grain.ar_coeffs_cb_plus_128[0..num_pos_chroma]) |coeff| w.put(8, coeff);
    }
    if (grain.chroma_scaling_from_luma or grain.num_cr_points > 0) {
        for (grain.ar_coeffs_cr_plus_128[0..num_pos_chroma]) |coeff| w.put(8, coeff);
    }
    w.put(2, grain.ar_coeff_shift_minus_6);
    w.put(2, grain.grain_scale_shift);
    if (grain.num_cb_points > 0) {
        w.put(8, grain.cb_mult);
        w.put(8, grain.cb_luma_mult);
        w.put(9, grain.cb_offset);
    }
    if (grain.num_cr_points > 0) {
        w.put(8, grain.cr_mult);
        w.put(8, grain.cr_luma_mult);
        w.put(9, grain.cr_offset);
    }
    w.flag(grain.overlap_flag);
    w.flag(grain.clip_to_restricted_range);
}

/// frame_size( ) with superres_params( ): the size where the frame
/// overrides the sequence's, the superres denominator where the
/// sequence allows it.
fn frameSize(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence, size_override: bool) void {
    if (size_override) {
        if (h.upscaled_width < 1 or h.frame_height < 1) w.bad = true;
        w.put(@intCast(seq.frame_width_bits), h.upscaled_width -% 1);
        w.put(@intCast(seq.frame_height_bits), h.frame_height -% 1);
    } else if (h.upscaled_width != seq.max_frame_width or h.frame_height != seq.max_frame_height) w.bad = true;
    if (seq.enable_superres) w.flag(h.use_superres) else if (h.use_superres) w.bad = true;
    if (h.use_superres) {
        if (h.superres_denom < 9 or h.superres_denom > 16) w.bad = true;
        w.put(3, h.superres_denom -% 9);
    }
    const scaled = (h.upscaled_width * 8 + h.superres_denom / 2) / @max(h.superres_denom, 1);
    if (scaled != h.frame_width) w.bad = true;
}

/// render_size( ).
fn renderSize(w: *Writer, h: *const av1.Av1FrameHeader) void {
    const different = h.render_width != h.upscaled_width or h.render_height != h.frame_height;
    w.flag(different);
    if (different) {
        if (h.render_width < 1 or h.render_height < 1) w.bad = true;
        w.put(16, h.render_width -% 1);
        w.put(16, h.render_height -% 1);
    }
}

/// tile_log2( blkSize, target ).
fn tileLog2(blk: u32, target: u32) u5 {
    var k: u5 = 0;
    while ((blk << k) < target) k += 1;
    return k;
}

/// ns( n ): `value` below `n` in as few bits as it takes.
fn ns(w: *Writer, n: u32, value: u32) void {
    if (n <= 1) {
        if (value != 0) w.bad = true;
        return;
    }
    if (value >= n) w.bad = true;
    const width: u6 = @intCast(32 - @clz(n));
    const m: u32 = (@as(u32, 1) << @intCast(width)) - n;
    if (value < m) {
        w.put(width - 1, value);
    } else {
        w.put(width - 1, (value + m) >> 1);
        w.put(1, (value + m) & 1);
    }
}

/// The starts of a uniform layout of 2^log2 tiles over `count` superblocks,
/// as `starts` (in mode info units) holds them; whether `starts` and
/// `tiles` are that layout.
fn uniform(starts: []const u32, tiles: u32, count: u32, log2: u5, shift: u5, mi_end: u32) bool {
    const size = (count + (@as(u32, 1) << log2) - 1) >> log2;
    if (size == 0) return false;
    var i: u32 = 0;
    var start: u32 = 0;
    while (start < count) : (start += size) {
        if (i >= tiles or starts[i] != start << shift) return false;
        i += 1;
    }
    return i == tiles and starts[i] == mi_end;
}

/// tile_info( ) (5.9.15).
fn tileInfo(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) void {
    const big = seq.use_128x128_superblock;
    const sb_cols = if (big) (h.mi_cols + 31) >> 5 else (h.mi_cols + 15) >> 4;
    const sb_rows = if (big) (h.mi_rows + 31) >> 5 else (h.mi_rows + 15) >> 4;
    const sb_shift: u5 = if (big) 5 else 4;
    const sb_size: u5 = sb_shift + 2;
    const max_tile_width_sb = @as(u32, 4096) >> sb_size;
    var max_tile_area_sb = @as(u32, 4096 * 2304) >> (2 * sb_size);
    const min_log2_tile_cols = tileLog2(max_tile_width_sb, sb_cols);
    const max_log2_tile_cols = tileLog2(1, @min(sb_cols, av1.MAX_TILE_COLS));
    const max_log2_tile_rows = tileLog2(1, @min(sb_rows, av1.MAX_TILE_ROWS));
    const min_log2_tiles = @max(min_log2_tile_cols, tileLog2(max_tile_area_sb, sb_rows * sb_cols));
    const cols = h.tile_cols;
    const rows = h.tile_rows;
    if (cols < 1 or rows < 1 or cols > av1.MAX_TILE_COLS or rows > av1.MAX_TILE_ROWS or h.tile_cols_log2 > 6 or h.tile_rows_log2 > 6) {
        w.bad = true;
        return;
    }
    const cols_log2: u5 = @intCast(h.tile_cols_log2);
    const rows_log2: u5 = @intCast(h.tile_rows_log2);
    const min_log2_tile_rows: u5 = if (min_log2_tiles > cols_log2) min_log2_tiles - cols_log2 else 0;
    const is_uniform = cols_log2 >= min_log2_tile_cols and cols_log2 <= max_log2_tile_cols and
        rows_log2 >= min_log2_tile_rows and rows_log2 <= max_log2_tile_rows and
        uniform(&h.mi_col_starts, cols, sb_cols, cols_log2, sb_shift, h.mi_cols) and
        uniform(&h.mi_row_starts, rows, sb_rows, rows_log2, sb_shift, h.mi_rows);
    w.flag(is_uniform);
    if (is_uniform) {
        var log2 = min_log2_tile_cols;
        while (log2 < max_log2_tile_cols) : (log2 += 1) {
            w.flag(log2 < cols_log2); // increment_tile_cols_log2
            if (log2 >= cols_log2) break;
        }
        log2 = min_log2_tile_rows;
        while (log2 < max_log2_tile_rows) : (log2 += 1) {
            w.flag(log2 < rows_log2); // increment_tile_rows_log2
            if (log2 >= rows_log2) break;
        }
    } else {
        if (cols_log2 != tileLog2(1, cols) or rows_log2 != tileLog2(1, rows)) w.bad = true;
        var widest: u32 = 0;
        for (0..cols) |i| {
            const start = h.mi_col_starts[i] >> sb_shift;
            const end = if (i + 1 == cols) sb_cols else h.mi_col_starts[i + 1] >> sb_shift;
            if (h.mi_col_starts[i] != start << sb_shift or end <= start or start >= sb_cols) {
                w.bad = true;
                return;
            }
            const size = end - start;
            ns(w, @min(sb_cols - start, max_tile_width_sb), size - 1);
            widest = @max(widest, size);
        }
        if (h.mi_col_starts[cols] != h.mi_cols) w.bad = true;
        if (min_log2_tiles > 0) {
            max_tile_area_sb = (sb_rows * sb_cols) >> (min_log2_tiles + 1);
        } else {
            max_tile_area_sb = sb_rows * sb_cols;
        }
        const max_tile_height_sb = @max(max_tile_area_sb / widest, 1);
        for (0..rows) |i| {
            const start = h.mi_row_starts[i] >> sb_shift;
            const end = if (i + 1 == rows) sb_rows else h.mi_row_starts[i + 1] >> sb_shift;
            if (h.mi_row_starts[i] != start << sb_shift or end <= start or start >= sb_rows) {
                w.bad = true;
                return;
            }
            ns(w, @min(sb_rows - start, max_tile_height_sb), end - start - 1);
        }
        if (h.mi_row_starts[rows] != h.mi_rows) w.bad = true;
    }
    if (cols_log2 > 0 or rows_log2 > 0) {
        if (h.context_update_tile_id >= cols * rows or h.tile_size_bytes < 1 or h.tile_size_bytes > 4) w.bad = true;
        w.put(@as(u6, cols_log2) + rows_log2, h.context_update_tile_id);
        w.put(2, h.tile_size_bytes -% 1);
    }
}

/// delta_q( ): a flag, and where it is set the delta in su(1 + 6).
fn deltaQ(w: *Writer, delta: i8) void {
    w.flag(delta != 0);
    if (delta != 0) su(w, 7, delta);
}

/// su( n ): `value` in `n` bits, two's complement.
fn su(w: *Writer, n: u6, value: i32) void {
    const half = @as(i32, 1) << @intCast(n - 1);
    if (value < -half or value >= half) w.bad = true;
    w.put(n, @as(u32, @bitCast(value)) & ((@as(u32, 1) << @intCast(n)) - 1));
}

/// quantization_params( ) (5.9.12).
fn quantization(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) void {
    w.put(8, h.base_q_idx);
    deltaQ(w, h.delta_q_y_dc);
    if (planes(seq) > 1) {
        const diff_uv = h.delta_q_v_dc != h.delta_q_u_dc or h.delta_q_v_ac != h.delta_q_u_ac;
        if (seq.separate_uv_delta_q) {
            w.flag(diff_uv);
        } else if (diff_uv) w.bad = true;
        deltaQ(w, h.delta_q_u_dc);
        deltaQ(w, h.delta_q_u_ac);
        if (diff_uv) {
            deltaQ(w, h.delta_q_v_dc);
            deltaQ(w, h.delta_q_v_ac);
        }
    }
    w.flag(h.using_qmatrix);
    if (h.using_qmatrix) {
        w.put(4, h.qm_y);
        w.put(4, h.qm_u);
        if (seq.separate_uv_delta_q) {
            w.put(4, h.qm_v);
        } else if (h.qm_v != h.qm_u) w.bad = true;
    }
}

/// segmentation_params( ) (5.9.14).
fn segmentation(w: *Writer, h: *const av1.Av1FrameHeader, has_primary: bool) void {
    w.flag(h.segmentation_enabled);
    if (!h.segmentation_enabled) return;
    var update_data = true;
    if (has_primary) {
        w.flag(h.segmentation_update_map);
        if (h.segmentation_update_map) w.flag(h.segmentation_temporal_update);
        w.flag(h.segmentation_update_data);
        update_data = h.segmentation_update_data;
    }
    if (!update_data) return;
    for (0..av1.MAX_SEGMENTS) |segment| {
        for (0..av1.SEG_LVL_MAX) |feature| {
            const enabled = h.feature_enabled[segment][feature];
            w.flag(enabled);
            const value = h.feature_data[segment][feature];
            if (!enabled) {
                if (value != 0) w.bad = true;
                continue;
            }
            const limit = feature_max[feature];
            const value_bits: u6 = @intCast(feature_bits[feature]);
            if (feature_signed[feature]) {
                if (value < -limit or value > limit) w.bad = true;
                su(w, 1 + value_bits, value);
            } else {
                if (value < 0 or value > limit) w.bad = true;
                w.put(value_bits, @intCast(@max(value, 0)));
            }
        }
    }
}

/// CodedLossless: every segment's quantiser 0, and every delta (7.12.2).
fn codedLossless(h: *const av1.Av1FrameHeader) bool {
    if (h.delta_q_y_dc != 0 or h.delta_q_u_ac != 0 or h.delta_q_u_dc != 0 or h.delta_q_v_ac != 0 or h.delta_q_v_dc != 0) return false;
    for (0..av1.MAX_SEGMENTS) |segment| {
        var q: i32 = h.base_q_idx;
        if (h.segmentation_enabled and h.feature_enabled[segment][av1.SEG_LVL_ALT_Q]) {
            q = @max(0, @min(255, q + h.feature_data[segment][av1.SEG_LVL_ALT_Q]));
        }
        if (q != 0) return false;
    }
    return true;
}

/// loop_filter_params( ) (5.9.11): the deltas each said where it
/// differs from what the frame starts from.
fn loopFilter(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence, base: ?*const av1.Av1FrameHeader) void {
    w.put(6, h.loop_filter_level[0]);
    w.put(6, h.loop_filter_level[1]);
    if (planes(seq) > 1) {
        if (h.loop_filter_level[0] != 0 or h.loop_filter_level[1] != 0) {
            w.put(6, h.loop_filter_level[2]);
            w.put(6, h.loop_filter_level[3]);
        } else if (h.loop_filter_level[2] != 0 or h.loop_filter_level[3] != 0) w.bad = true;
    }
    w.put(3, h.loop_filter_sharpness);
    w.flag(h.loop_filter_delta_enabled);
    if (!h.loop_filter_delta_enabled) return;
    const ref_from: [8]i8 = if (base) |p| p.loop_filter_ref_deltas else default_ref_deltas;
    const mode_from: [2]i8 = if (base) |p| p.loop_filter_mode_deltas else .{ 0, 0 };
    var changed = false;
    for (h.loop_filter_ref_deltas, ref_from) |delta, from| changed = changed or delta != from;
    for (h.loop_filter_mode_deltas, mode_from) |delta, from| changed = changed or delta != from;
    const update = h.loop_filter_delta_update or changed;
    w.flag(update);
    if (!update) return;
    for (h.loop_filter_ref_deltas, ref_from) |delta, from| {
        w.flag(delta != from);
        if (delta != from) su(w, 7, delta);
    }
    for (h.loop_filter_mode_deltas, mode_from) |delta, from| {
        w.flag(delta != from);
        if (delta != from) su(w, 7, delta);
    }
}

/// A CDEF secondary strength as cdef_*_sec_strength codes it: 4 as 3.
fn secondary(w: *Writer, strength: u8) void {
    if (strength == 3 or strength > 4) w.bad = true;
    w.put(2, if (strength == 4) 3 else strength);
}

/// cdef_params( ) (5.9.19).
fn cdef(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) void {
    if (h.cdef_damping < 3 or h.cdef_damping > 6 or h.cdef_bits > 3) {
        w.bad = true;
        return;
    }
    w.put(2, h.cdef_damping - 3);
    w.put(2, h.cdef_bits);
    for (0..(@as(u32, 1) << @intCast(h.cdef_bits))) |i| {
        w.put(4, h.cdef_y_pri_strength[i]);
        secondary(w, h.cdef_y_sec_strength[i]);
        if (planes(seq) > 1) {
            w.put(4, h.cdef_uv_pri_strength[i]);
            secondary(w, h.cdef_uv_sec_strength[i]);
        }
    }
}

/// lr_params( ) (5.9.20).
fn restoration(w: *Writer, h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence) void {
    var uses_lr = false;
    var uses_chroma_lr = false;
    for (0..planes(seq)) |plane| {
        // lr_type, the inverse of Remap_Lr_Type.
        const code: u32 = switch (h.frame_restoration_type[plane]) {
            av1.RESTORE_NONE => 0,
            av1.RESTORE_SWITCHABLE => 1,
            av1.RESTORE_WIENER => 2,
            av1.RESTORE_SGRPROJ => 3,
            else => blk: {
                w.bad = true;
                break :blk 0;
            },
        };
        w.put(2, code);
        if (code != 0) {
            uses_lr = true;
            if (plane > 0) uses_chroma_lr = true;
        }
    }
    if (!uses_lr) return;
    // LoopRestorationSize[ 0 ] is 64 << shift.
    const shift: u32 = switch (h.loop_restoration_size[0]) {
        64 => 0,
        128 => 1,
        256 => 2,
        else => blk: {
            w.bad = true;
            break :blk 0;
        },
    };
    if (seq.use_128x128_superblock) {
        if (shift == 0) w.bad = true;
        w.put(1, shift -| 1);
    } else {
        w.put(1, @intFromBool(shift != 0));
        if (shift != 0) w.put(1, shift - 1);
    }
    var uv_shift: u32 = 0;
    if (h.loop_restoration_size[1] != h.loop_restoration_size[0]) uv_shift = 1;
    if (h.loop_restoration_size[1] != h.loop_restoration_size[0] >> @intCast(uv_shift) or h.loop_restoration_size[2] != h.loop_restoration_size[1]) w.bad = true;
    if (seq.subsampling_x == 1 and seq.subsampling_y == 1 and uses_chroma_lr) {
        w.put(1, uv_shift);
    } else if (uv_shift != 0) w.bad = true;
}

/// Whether skip_mode_present is coded (5.9.22): a forward reference and
/// a backward one, or two forward ones.
fn skipModeAllowed(h: *const av1.Av1FrameHeader, seq: *const av1.Av1Sequence, intra: bool) bool {
    if (intra or !h.reference_select or !seq.enable_order_hint) return false;
    var forward: ?u32 = null;
    var backward: ?u32 = null;
    for (0..7) |i| {
        const hint = h.order_hints[i + 1];
        const relative = dist(seq, hint, h.order_hint);
        if (relative < 0) {
            if (forward == null or dist(seq, hint, forward.?) > 0) forward = hint;
        } else if (relative > 0) {
            if (backward == null or dist(seq, hint, backward.?) < 0) backward = hint;
        }
    }
    const nearest = forward orelse return false;
    if (backward != null) return true;
    for (0..7) |i| {
        if (dist(seq, h.order_hints[i + 1], nearest) < 0) return true;
    }
    return false;
}

/// recenter: the inverse of inverse_recenter( r, v ) (5.9.28).
fn recenter(r: i32, x: i32) i32 {
    if (x > 2 * r) return x;
    if (x >= r) return (x - r) << 1;
    return ((r - x) << 1) - 1;
}

/// The code decode_subexp( numSyms ) reads (5.9.27).
fn encodeSubexp(w: *Writer, value: i32, num_syms: i32) void {
    var i: u5 = 0;
    var mk: i32 = 0;
    const k: u5 = 3;
    while (true) {
        const b2: u5 = if (i != 0) k + i - 1 else k;
        const a = @as(i32, 1) << b2;
        if (num_syms <= mk + 3 * a) {
            ns(w, @intCast(num_syms - mk), @intCast(@max(value - mk, 0)));
            return;
        }
        if (value >= mk + a) {
            w.flag(true);
            i += 1;
            mk += a;
        } else {
            w.flag(false);
            w.put(b2, @intCast(value - mk));
            return;
        }
    }
}

/// decode_signed_subexp_with_ref( low, high, r ) in reverse (5.9.26).
fn encodeSignedSubexpWithRef(w: *Writer, value: i32, low: i32, high: i32, r: i32) void {
    const mx = high - low;
    const x = value - low;
    const ref = r - low;
    if (x < 0 or x >= mx) {
        w.bad = true;
        return;
    }
    const v = if ((ref << 1) <= mx) recenter(ref, x) else recenter(mx - 1 - ref, mx - 1 - x);
    encodeSubexp(w, v, mx);
}

/// read_global_param( type, ref, idx ) in reverse (5.9.25).
fn globalParam(w: *Writer, h: *const av1.Av1FrameHeader, prev: *const [8][6]i32, kind: u8, ref: usize, idx: usize) void {
    var abs_bits: u5 = 12;
    var prec_bits: u5 = 15;
    if (idx < 2) {
        if (kind == av1.TRANSLATION) {
            const hp: u5 = @intFromBool(!h.allow_high_precision_mv);
            abs_bits = 9 - hp;
            prec_bits = 3 - hp;
        } else {
            abs_bits = 12;
            prec_bits = 6;
        }
    }
    const prec_diff: u5 = av1.WARPEDMODEL_PREC_BITS - prec_bits;
    const round: i32 = if (idx % 3 == 2) 1 << av1.WARPEDMODEL_PREC_BITS else 0;
    const sub: i32 = if (idx % 3 == 2) @as(i32, 1) << prec_bits else 0;
    const mx = @as(i32, 1) << abs_bits;
    const r = (prev[ref][idx] >> prec_diff) - sub;
    const param = h.gm_params[ref][idx] - round;
    const coded = param >> prec_diff;
    if (coded << prec_diff != param) w.bad = true;
    encodeSignedSubexpWithRef(w, coded, -mx, mx + 1, r);
}

/// global_motion_params( ) (5.9.24).
fn globalMotion(w: *Writer, h: *const av1.Av1FrameHeader, base: ?*const [8][6]i32) void {
    const identity: [8][6]i32 = @splat(identity_gm);
    const prev = base orelse &identity;
    for (1..8) |ref| {
        const kind = h.gm_type[ref];
        w.flag(kind != av1.IDENTITY); // is_global
        if (kind != av1.IDENTITY) {
            w.flag(kind == av1.ROTZOOM); // is_rot_zoom
            if (kind != av1.ROTZOOM) w.flag(kind == av1.TRANSLATION); // is_translation
        }
        if (kind > av1.AFFINE) w.bad = true;
        if (kind >= av1.ROTZOOM) {
            globalParam(w, h, prev, kind, ref, 2);
            globalParam(w, h, prev, kind, ref, 3);
            if (kind == av1.AFFINE) {
                globalParam(w, h, prev, kind, ref, 4);
                globalParam(w, h, prev, kind, ref, 5);
            } else if (h.gm_params[ref][4] != -h.gm_params[ref][3] or h.gm_params[ref][5] != h.gm_params[ref][2]) w.bad = true;
        }
        if (kind >= av1.TRANSLATION) {
            globalParam(w, h, prev, kind, ref, 0);
            globalParam(w, h, prev, kind, ref, 1);
        }
    }
}
