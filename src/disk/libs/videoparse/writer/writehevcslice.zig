// SPDX-License-Identifier: MIT
//! WriteHevcSlice: an HEVC slice segment header written, up to the byte
//! its data starts on.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const hevc = vp.hevc;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;
const ceilLog2 = _writer.ceilLog2;

/// Writes an HEVC slice segment header into a bit buffer, and says
/// where the fields a chip's encoder fills in went.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteHevcSlice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const hevc.HevcSliceHeader,
///     sps: *const hevc.HevcSps, pps: *const hevc.HevcPps, marks: ?*hevc.HevcSliceMarks) i32
/// ```
///
/// SINCE: 1.5. LVO -68.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the header starts - the start
///   of the segment's RBSP.
/// - `header`: the segment as the parser hands it out
///   (`HevcSliceHeader`). `nal_type` is the type of the unit it goes in,
///   which decides fields of the header; `WriteNalUnit` is to make the
///   unit of that type. `qp` is the slice's quantiser, `num_ref_idx`
///   the references it uses of each list, `st_rps` its own short-term
///   set where `st_rps_sps` is not set, `lt_poc_lsb`, `lt_used`,
///   `lt_msb_present` and `lt_msb_cycle` its `num_lt` long-term
///   pictures, `entry_points` its `num_entry_points` substreams' sizes.
///   `slice_addr`, `st_rps_bits` and `data_offset` are not read.
/// - `sps`, `pps`: the parameter sets the segment names.
/// - `marks`: where the fields a chip's encoder fills in went, or null.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past the header's byte_alignment( ) - on a
/// byte, where the segment's data starts. VPERR_CORRUPT for a value the
/// syntax cannot hold (an address outside the picture, a set index past
/// the sequence's sets, more references than 15, a list entry past the
/// pictures the slice may use, a quantiser outside its range, an odd
/// filter offset, entry points without their sizes, long-term pictures
/// whose most significant bits go backwards); VPERR_OVERFLOW when the
/// buffer is too small, and `bits.overflow` set. On any of them `bits`
/// is as it was and `marks` is not written.
///
/// BEHAVIOR:
/// slice_segment_header( ) (7.3.6.1) with pred_weight_table( ) and
/// byte_alignment( ). A dependent segment (`dependent`) is its address
/// and entry points; an independent one is all the rest. The slice's
/// own short-term set is coded on its own, not predicted from the
/// sequence's; its long-term pictures are each said in the header
/// (num_long_term_sps 0). num_ref_idx_active_override_flag is set where
/// the counts differ from the picture parameter set's defaults, a
/// list's modification flag where `list_modified` says so. The weight
/// table is written where the picture parameter set says the slice has
/// one, each index's flag set where its weight or offset is not the
/// default. deblocking_filter_override_flag is set where the slice's
/// deblocking differs from the picture parameter set's. The extra
/// header bits are written as 0, the entry points' offsets each in as
/// many bits as the largest size takes, the header extension as empty.
///
/// The marks are each field's first bit, counted as `bits.bit_pos`
/// counts them, and its length; a field the header does not have is
/// marked where it would have been, its length 0.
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
/// A header read from a stream is written again with the same fields,
/// but where the stream predicted the slice's short-term set or named
/// the sequence's long-term pictures, the bits differ.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteHevcSps`, `WriteHevcPps`, `WriteNalUnit`, `NextVideoEvent`
///
/// EXAMPLES:
/// ```zig
/// var header: vp.hevc.HevcSliceHeader = .{ .nal_type = vp.hevc.HEVC_NAL_IDR_W_RADL, .first_slice_in_pic = true, .qp = 30 };
/// var marks: vp.hevc.HevcSliceMarks = .{};
/// if (vpb.WriteHevcSlice(&bits, &header, &sps, &pps, &marks) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteHevcSlice(_: *VideoParseBase, bits: *vp.VideoBits, header: *const hevc.HevcSliceHeader, sps: *const hevc.HevcSps, pps: *const hevc.HevcPps, marks: ?*hevc.HevcSliceMarks) i32 {
    var w = Writer.begin(bits);
    var found: hevc.HevcSliceMarks = .{};
    const nal_type = header.nal_type;
    const irap = nal_type >= 16 and nal_type <= 23;
    var from = w.pos();
    w.flag(header.first_slice_in_pic);
    found.first_slice_segment_in_pic_flag = w.markFrom(from);
    if (irap) w.flag(header.no_output_of_prior_pics);
    if (header.pps_id > 63) w.bad = true;
    w.ue(header.pps_id);
    const ctbs = sps.widthCtbs() * sps.heightCtbs();
    from = w.pos();
    if (!header.first_slice_in_pic and pps.dependent_slice_segments) w.flag(header.dependent);
    found.dependent_slice_segment_flag = w.markFrom(from);
    if (header.first_slice_in_pic and (header.dependent or header.segment_address != 0)) w.bad = true;
    if (header.dependent and !pps.dependent_slice_segments) w.bad = true;
    from = w.pos();
    if (!header.first_slice_in_pic) {
        if (header.segment_address >= ctbs) w.bad = true;
        w.put(ceilLog2(ctbs), header.segment_address);
    }
    found.slice_segment_address = w.markFrom(from);
    const marks_from = w.pos();
    if (!header.dependent) {
        independent(&w, header, sps, pps, &found);
    } else {
        // A dependent segment has none of them: each marked here, empty.
        const none = w.markFrom(marks_from);
        found.slice_sao_luma_flag = none;
        found.slice_sao_chroma_flag = none;
        found.slice_qp_delta = none;
        found.slice_loop_filter_across_slices_enabled_flag = none;
    }
    if (pps.tiles or pps.entropy_coding_sync) entryPoints(&w, header, ctbs);
    if (pps.slice_header_extension_present) w.ue(0);
    w.trailing(); // byte_alignment( )
    const result = w.finish();
    if (result == vp.VPERR_OK) {
        if (marks) |out| out.* = found;
    }
    return result;
}

/// The fields of an independent segment, from slice_reserved_flag to
/// slice_loop_filter_across_slices_enabled_flag.
fn independent(w: *Writer, header: *const hevc.HevcSliceHeader, sps: *const hevc.HevcSps, pps: *const hevc.HevcPps, found: *hevc.HevcSliceMarks) void {
    const nal_type = header.nal_type;
    const idr = nal_type == hevc.HEVC_NAL_IDR_W_RADL or nal_type == hevc.HEVC_NAL_IDR_N_LP;
    w.put(@intCast(pps.num_extra_slice_header_bits), 0);
    w.ue(@intFromEnum(header.slice_type));
    if (pps.output_flag_present) w.flag(header.pic_output);
    if (!idr) {
        w.put(@intCast(sps.log2_max_poc_lsb), header.poc_lsb);
        w.flag(header.st_rps_sps);
        if (!header.st_rps_sps) {
            _writer.hevcStRefPicSet(w, &header.st_rps, sps.num_st_rps);
        } else {
            if (header.st_rps_idx >= sps.num_st_rps) w.bad = true;
            if (sps.num_st_rps > 1) w.put(ceilLog2(sps.num_st_rps), header.st_rps_idx);
        }
        if (sps.long_term_present) longTerms(w, header, sps);
        if (sps.temporal_mvp) w.flag(header.temporal_mvp);
    }
    var from = w.pos();
    if (sps.sao) w.flag(header.sao_luma);
    found.slice_sao_luma_flag = w.markFrom(from);
    from = w.pos();
    if (sps.sao and sps.chromaArrayType() != 0) w.flag(header.sao_chroma);
    found.slice_sao_chroma_flag = w.markFrom(from);
    if (header.slice_type != .i) inter(w, header, sps, pps);
    const qp_bd_offset: i32 = 6 * (@as(i32, sps.bit_depth_luma) - 8);
    if (header.qp < -qp_bd_offset or header.qp > 51) w.bad = true;
    from = w.pos();
    w.se(header.qp - pps.init_qp);
    found.slice_qp_delta = w.markFrom(from);
    if (pps.slice_chroma_qp_offsets_present) {
        sliceChromaOffset(w, header.cb_qp_offset, pps.cb_qp_offset);
        sliceChromaOffset(w, header.cr_qp_offset, pps.cr_qp_offset);
    }
    if (pps.chroma_qp_offset_list_enabled) w.flag(header.cu_chroma_qp_offset);
    const override = header.deblocking_disabled != pps.deblocking_disabled or
        (!header.deblocking_disabled and (header.beta_offset != pps.beta_offset or header.tc_offset != pps.tc_offset));
    if (override and !pps.deblocking_override_enabled) w.bad = true;
    if (pps.deblocking_override_enabled) w.flag(override);
    if (override) {
        w.flag(header.deblocking_disabled);
        if (!header.deblocking_disabled) {
            filterOffset(w, header.beta_offset);
            filterOffset(w, header.tc_offset);
        }
    }
    from = w.pos();
    if (pps.loop_filter_across_slices and (header.sao_luma or header.sao_chroma or !header.deblocking_disabled)) {
        w.flag(header.loop_filter_across_slices);
    } else if (header.loop_filter_across_slices != pps.loop_filter_across_slices) w.bad = true;
    found.slice_loop_filter_across_slices_enabled_flag = w.markFrom(from);
}

/// The long-term pictures, each said in the header.
fn longTerms(w: *Writer, header: *const hevc.HevcSliceHeader, sps: *const hevc.HevcSps) void {
    if (sps.num_lt_sps > 0) w.ue(0); // num_long_term_sps
    if (header.num_lt > 32) {
        w.bad = true;
        return;
    }
    w.ue(header.num_lt);
    var cycle: u32 = 0;
    for (0..header.num_lt) |i| {
        const bit = @as(u32, 1) << @intCast(i);
        w.put(@intCast(sps.log2_max_poc_lsb), header.lt_poc_lsb[i]);
        w.flag(header.lt_used & bit != 0);
        const present = header.lt_msb_present & bit != 0;
        w.flag(present);
        // DeltaPocMsbCycleLt is summed: each says what it adds.
        const total = header.lt_msb_cycle[i];
        if (total < cycle or (!present and total != cycle)) w.bad = true;
        if (present) w.ue(total -% cycle);
        cycle = total;
    }
}

/// From num_ref_idx_active_override_flag to five_minus_max_num_merge_cand.
fn inter(w: *Writer, header: *const hevc.HevcSliceHeader, sps: *const hevc.HevcSps, pps: *const hevc.HevcPps) void {
    const b_slice = header.slice_type == .b;
    const lists: usize = if (b_slice) 2 else 1;
    var override = false;
    for (0..lists) |list| {
        const count = header.num_ref_idx[list];
        if (count < 1 or count > 15) w.bad = true;
        if (count != pps.num_ref_idx_default[list]) override = true;
    }
    w.flag(override);
    if (override) {
        w.ue(header.num_ref_idx[0] -| 1);
        if (b_slice) w.ue(header.num_ref_idx[1] -| 1);
    }
    const total = header.numPicTotalCurr(sps);
    if (total == 0) w.bad = true;
    if (pps.lists_modification_present and total > 1) {
        const len = ceilLog2(total);
        for (0..lists) |list| {
            w.flag(header.list_modified[list]);
            if (!header.list_modified[list]) continue;
            for (header.list_entry[list][0..@min(header.num_ref_idx[list], hevc.max_refs)]) |entry| {
                if (entry >= total) w.bad = true;
                w.put(len, entry);
            }
        }
    }
    if (b_slice) w.flag(header.mvd_l1_zero);
    if (pps.cabac_init_present) w.flag(header.cabac_init);
    if (header.temporal_mvp) {
        if (b_slice) w.flag(header.collocated_from_l0);
        const list: usize = if (header.collocated_from_l0 or !b_slice) 0 else 1;
        if (header.num_ref_idx[list] > 1) {
            if (header.collocated_ref_idx >= header.num_ref_idx[list]) w.bad = true;
            w.ue(header.collocated_ref_idx);
        }
    }
    if ((pps.weighted_pred and header.slice_type == .p) or (pps.weighted_bipred and b_slice)) weightTable(w, header, sps);
    if (header.max_num_merge_cand < 1 or header.max_num_merge_cand > 5) w.bad = true;
    w.ue(5 -| @as(u32, header.max_num_merge_cand));
}

/// pred_weight_table( ) (7.3.6.3) from the weights as they are used:
/// each the default where its flag is not set.
fn weightTable(w: *Writer, header: *const hevc.HevcSliceHeader, sps: *const hevc.HevcSps) void {
    const weights = &header.weights;
    const chroma = sps.chromaArrayType() != 0;
    const luma_denom: i32 = weights.luma_log2_denom;
    const chroma_denom: i32 = weights.chroma_log2_denom;
    if (luma_denom > 7 or chroma_denom > 7) {
        w.bad = true;
        return;
    }
    w.ue(@intCast(luma_denom));
    if (chroma) w.se(chroma_denom - luma_denom);
    const half_c: i32 = @as(i32, 1) << @intCast(if (sps.high_precision_offsets) sps.bit_depth_chroma - 1 else 7);
    const lists: usize = if (header.slice_type == .b) 2 else 1;
    for (0..lists) |list| {
        const count = @min(header.num_ref_idx[list], hevc.max_refs);
        for (0..count) |i| w.flag(lumaSaid(weights, list, i));
        if (chroma) for (0..count) |i| w.flag(chromaSaid(weights, list, i));
        for (0..count) |i| {
            if (lumaSaid(weights, list, i)) {
                weightDelta(w, weights.luma_weight[list][i] - (@as(i32, 1) << @intCast(luma_denom)));
                w.se(weights.luma_offset[list][i]);
            }
            if (!chroma or !chromaSaid(weights, list, i)) continue;
            for (0..2) |plane| {
                const weight: i32 = weights.chroma_weight[list][i][plane];
                weightDelta(w, weight - (@as(i32, 1) << @intCast(chroma_denom)));
                // delta_chroma_offset_lX (7-56) of the offset as it is used.
                const offset: i32 = weights.chroma_offset[list][i][plane];
                const delta = offset - half_c + ((half_c * weight) >> @intCast(chroma_denom));
                if (delta < -4 * half_c or delta >= 4 * half_c) w.bad = true;
                w.se(delta);
            }
        }
    }
}

fn lumaSaid(weights: *const hevc.HevcWeights, list: usize, i: usize) bool {
    return weights.luma_weight[list][i] != @as(i32, 1) << @intCast(weights.luma_log2_denom) or weights.luma_offset[list][i] != 0;
}

fn chromaSaid(weights: *const hevc.HevcWeights, list: usize, i: usize) bool {
    const default = @as(i32, 1) << @intCast(weights.chroma_log2_denom);
    for (0..2) |plane| {
        if (weights.chroma_weight[list][i][plane] != default or weights.chroma_offset[list][i][plane] != 0) return true;
    }
    return false;
}

/// delta_luma_weight_lX or delta_chroma_weight_lX: -128 to 127.
fn weightDelta(w: *Writer, delta: i32) void {
    if (delta < -128 or delta > 127) w.bad = true;
    w.se(delta);
}

/// slice_cb_qp_offset or slice_cr_qp_offset: -12 to 12, and so with the
/// picture's.
fn sliceChromaOffset(w: *Writer, offset: i8, picture: i8) void {
    const sum = @as(i32, offset) + picture;
    if (offset < -12 or offset > 12 or sum < -12 or sum > 12) w.bad = true;
    w.se(offset);
}

/// slice_beta_offset_div2 or slice_tc_offset_div2 of an offset kept
/// doubled: even, -12 to 12.
fn filterOffset(w: *Writer, offset: i8) void {
    if (@rem(offset, 2) != 0 or offset < -12 or offset > 12) w.bad = true;
    w.se(@divTrunc(@as(i32, offset), 2));
}

/// num_entry_point_offsets, offset_len_minus1 and the offsets.
fn entryPoints(w: *Writer, header: *const hevc.HevcSliceHeader, ctbs: u32) void {
    const count = header.num_entry_points;
    if (count > ctbs) w.bad = true;
    w.ue(count);
    if (count == 0) return;
    const points = header.entry_points orelse {
        w.bad = true;
        return;
    };
    var largest: u32 = 1;
    for (points[0..count]) |size| {
        if (size == 0) w.bad = true;
        largest = @max(largest, size);
    }
    // offset_len_minus1: as many bits as the largest size takes - the
    // size itself, not the size less one that is coded - as encoders
    // commonly count them, so that their slices are written again bit
    // for bit.
    const len: u6 = @intCast(32 - @clz(largest));
    w.ue(len - 1);
    for (points[0..count]) |size| w.put(len, size -| 1);
}
