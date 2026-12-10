// SPDX-License-Identifier: MIT
//! WriteH264Slice: an H.264 slice header written, where the slice's data
//! goes on from.

const sdk = @import("sdk");
const vp = sdk.videoparse;
const h264 = vp.h264;
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;
const _writer = @import("_writer.zig");
const Writer = _writer.Writer;

/// Writes an H.264 slice header into a bit buffer, and says where two
/// of its fields went.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteH264Slice(base: *VideoParseBase, bits: *vp.VideoBits, header: *const h264.H264SliceHeader,
///     sps: *const h264.H264Sps, pps: *const h264.H264Pps, marks: ?*h264.H264SliceMarks) i32
/// ```
///
/// SINCE: 1.5. LVO -52.
///
/// INPUTS:
/// - `bits`: the buffer, and where in it the header starts - the
///   start of the slice's RBSP.
/// - `header`: the slice as the parser hands it out (`H264SliceHeader`).
///   `idr` says whether it is of an IDR picture and `nal_ref_idc`
///   whether it is a reference: they decide which fields there are,
///   and the NAL unit `WriteNalUnit` makes of the slice is to say the
///   same. `nal_kind` is not read. `qp` and `qs` are the slice's
///   quantisers, `num_ref_idx` the references it uses of each list.
/// - `sps`, `pps`: the parameter sets the slice names (`header.pps_id`).
/// - `marks`: where the positions of first_mb_in_slice and
///   slice_qp_delta go, or null.
///
/// RESULT:
/// VPERR_OK, `bits.bit_pos` past slice_group_change_cycle, the header's
/// last field - not on a byte. VPERR_CORRUPT for a value the syntax
/// cannot hold (a first macroblock outside the picture, an IDR slice
/// that is not I or SI, more references than the slice may use, a
/// quantiser outside 0 to 51, an odd filter offset);
/// VPERR_UNSUPPORTED for a list change of the multiview extension
/// (`idc` 4 or 5); VPERR_OVERFLOW when the buffer is too small, and
/// `bits.overflow` set. On any of them `bits` is as it was and `marks`
/// is not written.
///
/// BEHAVIOR:
/// slice_header( ) (7.3.3) with ref_pic_list_modification( ),
/// pred_weight_table( ) and dec_ref_pic_marking( ). slice_type is
/// written as `kind`, plus 5 where `all_same` is set.
/// num_ref_idx_active_override_flag is set where the slice's counts
/// differ from the picture parameter set's defaults (or a frame's
/// default is more than 16). A list's modification flag is set where
/// it has changes (`list_op_count`), and the end code follows them.
/// The weight table is written where the picture parameter set says
/// the slice has one - `weighted_pred` for P and SP slices,
/// `weighted_bipred_idc` 1 for B slices - each index with its own
/// weights where `luma_flag` and `chroma_flag` say so. The marking is
/// written for a reference slice: `no_output_of_prior_pics` and
/// `long_term_reference` of an IDR one, the operations of `mmco` where
/// `adaptive_marking` is set.
///
/// `marks.first_mb_in_slice` and `marks.slice_qp_delta` are the fields'
/// first bits, counted as `bits.bit_pos` counts them, and their lengths.
/// A chip's encoder that writes a slice of its own from this header as a
/// template finds them there.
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
/// What follows the header is the caller's: for CABAC slices
/// cabac_alignment_one_bit up to the byte, then the slice data and its
/// rbsp_slice_trailing_bits( ).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteH264Sps`, `WriteH264Pps`, `WriteNalUnit`, `NextVideoEvent`
///
/// EXAMPLES:
/// ```zig
/// var header: vp.h264.H264SliceHeader = .{ .idr = true, .nal_ref_idc = 3, .kind = .i, .all_same = true, .qp = 30 };
/// var marks: vp.h264.H264SliceMarks = .{};
/// if (vpb.WriteH264Slice(&bits, &header, &sps, &pps, &marks) != vp.VPERR_OK) return error.Header;
/// ```
pub fn WriteH264Slice(_: *VideoParseBase, bits: *vp.VideoBits, header: *const h264.H264SliceHeader, sps: *const h264.H264Sps, pps: *const h264.H264Pps, marks: ?*h264.H264SliceMarks) i32 {
    var w = Writer.begin(bits);
    var found: h264.H264SliceMarks = .{};
    const mbs = sps.width_mbs * sps.heightMbs();
    if (header.first_mb * @as(u32, if (header.mbaff(sps)) 2 else 1) >= (if (header.field_pic) mbs / 2 else mbs)) w.bad = true;
    var from = w.pos();
    w.ue(header.first_mb);
    found.first_mb_in_slice = w.markFrom(from);
    w.ue(@as(u32, @intFromEnum(header.kind)) + @as(u32, if (header.all_same) 5 else 0));
    w.ue(header.pps_id);
    if (sps.separate_colour_plane) w.put(2, header.colour_plane);
    w.put(@intCast(sps.log2_max_frame_num), header.frame_num);
    if (!sps.frame_mbs_only) {
        w.flag(header.field_pic);
        if (header.field_pic) w.flag(header.bottom_field);
    }
    if (header.idr) {
        if (header.kind != .i and header.kind != .si) w.bad = true;
        if (header.idr_pic_id > 65535) w.bad = true;
        w.ue(header.idr_pic_id);
    }
    if (sps.poc_type == 0) {
        w.put(@intCast(sps.log2_max_poc_lsb), header.poc_lsb);
        if (pps.bottom_field_poc_present and !header.field_pic) w.se(header.delta_poc_bottom);
    } else if (sps.poc_type == 1 and !sps.delta_pic_order_always_zero) {
        w.se(header.delta_poc[0]);
        if (pps.bottom_field_poc_present and !header.field_pic) w.se(header.delta_poc[1]);
    }
    if (pps.redundant_pic_cnt_present) {
        if (header.redundant_pic_cnt > 127) w.bad = true;
        w.ue(header.redundant_pic_cnt);
    }
    if (header.kind == .b) w.flag(header.direct_spatial);
    if (header.kind == .p or header.kind == .sp or header.kind == .b) referenceCounts(&w, header, pps);
    const lists: u32 = if (header.kind == .b) 2 else if (header.kind == .i or header.kind == .si) 0 else 1;
    for (0..lists) |list| {
        const count = header.list_op_count[list];
        w.flag(count != 0);
        if (count == 0) continue;
        if (count > header.list_ops[list].len) {
            w.bad = true;
            continue;
        }
        for (header.list_ops[list][0..count]) |op| {
            if (op.idc == 4 or op.idc == 5) w.unsupported = true;
            if (op.idc > 2) w.bad = true;
            w.ue(op.idc);
            w.ue(op.value);
        }
        w.ue(3);
    }
    if ((pps.weighted_pred and (header.kind == .p or header.kind == .sp)) or (pps.weighted_bipred_idc == 1 and header.kind == .b)) {
        weightTable(&w, header, sps);
    }
    if (header.nal_ref_idc != 0) marking(&w, header);
    if (pps.cabac and header.kind != .i and header.kind != .si) {
        if (header.cabac_init_idc > 2) w.bad = true;
        w.ue(header.cabac_init_idc);
    }
    const qp_offset: i32 = 6 * (@as(i32, sps.bit_depth_luma) - 8);
    if (header.qp < -qp_offset or header.qp > 51) w.bad = true;
    from = w.pos();
    w.se(header.qp - pps.init_qp);
    found.slice_qp_delta = w.markFrom(from);
    if (header.kind == .sp or header.kind == .si) {
        if (header.kind == .sp) w.flag(header.sp_for_switch);
        if (header.qs < 0 or header.qs > 51) w.bad = true;
        w.se(header.qs - pps.init_qs);
    }
    if (pps.deblocking_control) {
        if (header.disable_deblocking > 2) w.bad = true;
        w.ue(header.disable_deblocking);
        if (header.disable_deblocking != 1) {
            filterOffset(&w, header.alpha_offset);
            filterOffset(&w, header.beta_offset);
        }
    }
    if (pps.num_slice_groups > 1 and pps.slice_group_map_type >= 3 and pps.slice_group_map_type <= 5) {
        const units = sps.width_mbs * sps.height_map_units;
        const rate = @max(pps.change_rate, 1);
        w.put(_writer.ceilLog2((units + rate - 1) / rate + 1), header.slice_group_change_cycle);
    }
    const result = w.finish();
    if (result == vp.VPERR_OK) {
        if (marks) |out| out.* = found;
    }
    return result;
}

/// num_ref_idx_active_override_flag and the counts it brings.
fn referenceCounts(w: *Writer, header: *const h264.H264SliceHeader, pps: *const h264.H264Pps) void {
    const b_slice = header.kind == .b;
    const most: u32 = if (header.field_pic) 32 else 16;
    const lists: usize = if (b_slice) 2 else 1;
    var override = false;
    for (0..lists) |list| {
        const count = header.num_ref_idx[list];
        if (count < 1 or count > most) w.bad = true;
        if (count != pps.num_ref_idx_default[list]) override = true;
        if (!header.field_pic and pps.num_ref_idx_default[list] > 16) override = true;
    }
    w.flag(override);
    if (!override) return;
    w.ue(header.num_ref_idx[0] -| 1);
    if (b_slice) w.ue(header.num_ref_idx[1] -| 1);
}

/// pred_weight_table( ) (7.3.3.2).
fn weightTable(w: *Writer, header: *const h264.H264SliceHeader, sps: *const h264.H264Sps) void {
    const chroma = sps.chromaArrayType() != 0;
    const first = &header.weights[0];
    if (first.luma_denom > 7 or first.chroma_denom > 7) w.bad = true;
    w.ue(first.luma_denom);
    if (chroma) w.ue(first.chroma_denom);
    const lists: usize = if (header.kind == .b) 2 else 1;
    for (0..lists) |list| {
        const table = &header.weights[list];
        const count = @min(header.num_ref_idx[list], 32);
        for (0..count) |index| {
            w.flag(table.luma_flag[index]);
            if (table.luma_flag[index]) {
                weight(w, table.luma[index][0]);
                weight(w, table.luma[index][1]);
            }
            if (!chroma) continue;
            w.flag(table.chroma_flag[index]);
            if (table.chroma_flag[index]) {
                for (0..2) |plane| {
                    weight(w, table.chroma[index][plane][0]);
                    weight(w, table.chroma[index][plane][1]);
                }
            }
        }
    }
}

/// A weight or an offset: -128 to 127.
fn weight(w: *Writer, value: i16) void {
    if (value < -128 or value > 127) w.bad = true;
    w.se(value);
}

/// dec_ref_pic_marking( ) (7.3.3.3).
fn marking(w: *Writer, header: *const h264.H264SliceHeader) void {
    if (header.idr) {
        w.flag(header.no_output_of_prior_pics);
        w.flag(header.long_term_reference);
        return;
    }
    w.flag(header.adaptive_marking);
    if (!header.adaptive_marking) return;
    if (header.mmco_count > header.mmco.len) {
        w.bad = true;
        return;
    }
    for (header.mmco[0..header.mmco_count]) |op| {
        if (op.op == 0 or op.op > 6) w.bad = true;
        w.ue(op.op);
        if (op.op == 1 or op.op == 3) w.ue(op.a);
        if (op.op == 2) w.ue(op.a);
        if (op.op == 3 or op.op == 6) {
            if (op.b > 31) w.bad = true;
            w.ue(op.b);
        }
        if (op.op == 4) {
            if (op.a > 16) w.bad = true;
            w.ue(op.a);
        }
    }
    w.ue(0);
}

/// slice_alpha_c0_offset_div2 or slice_beta_offset_div2 of an offset
/// kept doubled: even, -12 to 12.
fn filterOffset(w: *Writer, offset: i8) void {
    if (@rem(offset, 2) != 0 or offset < -12 or offset > 12) w.bad = true;
    w.se(@divTrunc(@as(i32, offset), 2));
}
