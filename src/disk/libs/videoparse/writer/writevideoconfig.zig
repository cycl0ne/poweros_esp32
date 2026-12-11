// SPDX-License-Identifier: MIT
//! WriteVideoConfig: a track's configuration record made of its
//! headers - the avcC, hvcC or av1C a container keeps for a track.
//!
//! The record's fields come from the parameter sets or the sequence
//! header it holds, read with the parser's own readers: an SPS's first
//! fields for an avcC; the whole of the SPS, the first PPS and the VPS's
//! sub-layers for an hvcC; the sequence header for an av1C. The units
//! themselves go in as they came.

const sdk = @import("sdk");
const exec = sdk.exec;
const vp = sdk.videoparse;
const h264sets = @import("h264sets");
const hevcsets = @import("hevcsets");
const av1header = @import("av1header");
const VideoParseBase = @import("../videoparse_base.zig").VideoParseBase;

/// Writes the configuration record of a track whose headers are given
/// into a byte buffer.
///
/// SYNOPSIS:
/// ```zig
/// fn WriteVideoConfig(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, headers: ?[*]const u8, bytes: u32) i32
/// ```
///
/// SINCE: 1.5. LVO -92.
///
/// INPUTS:
/// - `out`: the buffer, `bit_pos` on a byte: where the record goes.
/// - `codec`: VPCODEC_H264, VPCODEC_HEVC or VPCODEC_AV1.
/// - `headers`, `bytes`: the track's headers. For H.264 and HEVC NAL
///   units in Annex B, each after a start code: the parameter sets, as
///   `WriteNalUnit` makes them or an encoder hands them out, SEI units
///   for HEVC; units of other types are left out. For AV1 OBUs, each
///   with its size but the last: the sequence header, metadata OBUs;
///   others are left out.
///
/// RESULT:
/// VPERR_OK, `out.bit_pos` past the record. VPERR_CORRUPT for headers
/// without a sequence parameter set or sequence header, one that does
/// not read, a unit too long for the record, more units than it counts,
/// a buffer not on a byte; VPERR_UNSUPPORTED for another codec, or a
/// sequence the parser does not read; VPERR_NOMEMORY; VPERR_OVERFLOW
/// when the buffer is too small, and `out.overflow` set. On any of them
/// `out.bit_pos` is as it was.
///
/// BEHAVIOR:
/// The record a track's sample entry holds, without its box header -
/// what a container keeps as the track's setup and `OpenVideoParser`
/// reads:
///
/// - `avcC` (ISO 14496-15 5.3.3.1): the profile, its compatibility byte
///   and the level of the first SPS, four-byte lengths, the SPSs and the
///   PPSs in the order given, and for the High profiles (100, 110, 122,
///   144) the chroma format, the bit depths and the SPS extensions.
/// - `hvcC` (8.3.3.1): the general profile, tier, compatibility,
///   constraints and level of the first SPS; its min_spatial_segmentation_idc;
///   the parallelism the first PPS allows - 0 where the segmentation is
///   0 -; its chroma format and bit depths; no frame rate; the most
///   sub-layers the VPS or the SPS has; the SPS's temporal id nesting;
///   four-byte lengths; then an array each of the VPSs, SPSs, PPSs -
///   complete -, the prefix and the suffix SEI units - not complete -,
///   each in the order given.
/// - `av1C` (AV1 in ISO BMFF 2.3.3): the profile, the first operating
///   point's level and tier, the bit depth, the colour format of the
///   sequence header, its first operating point's initial display delay
///   where it says one, then the sequence header and metadata OBUs as
///   they came.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// What it allocates to read an HEVC sequence it frees. The headers and
/// the buffer stay the caller's.
///
/// NOTES:
/// The record is at most `bytes + 32` bytes long for H.264 and HEVC,
/// `bytes + 4` for AV1.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `WriteNalUnit`, `WriteObu`, `OpenVideoParser`
///
/// EXAMPLES:
/// ```zig
/// var record: [256]u8 = undefined;
/// var out: vp.VideoBits = .{ .buffer = &record, .size = record.len };
/// if (vpb.WriteVideoConfig(&out, vp.VPCODEC_H264, &headers, headers_len) == vp.VPERR_OK)
///     track.config_bytes = out.bit_pos / 8;
/// ```
pub fn WriteVideoConfig(base: *VideoParseBase, out: *vp.VideoBits, codec: u32, headers: ?[*]const u8, bytes: u32) i32 {
    if (out.bit_pos & 7 != 0) return vp.VPERR_CORRUPT;
    if (bytes != 0 and headers == null) return vp.VPERR_CORRUPT;
    const data: []const u8 = if (bytes == 0) &.{} else headers.?[0..bytes];
    var record: Record = .{ .out = out, .pos = out.bit_pos >> 3 };
    const result = switch (codec) {
        vp.VPCODEC_H264 => avcC(&record, data),
        vp.VPCODEC_HEVC => hvcC(base, &record, data),
        vp.VPCODEC_AV1 => av1C(&record, data),
        else => vp.VPERR_UNSUPPORTED,
    };
    if (result != vp.VPERR_OK) return result;
    if (record.pos > out.size or record.pos * 8 > 0xFFFF_FFFF) {
        out.overflow = true;
        return vp.VPERR_OVERFLOW;
    }
    out.bit_pos = @intCast(record.pos * 8);
    return vp.VPERR_OK;
}

/// The bytes of the record, each written where the buffer has room:
/// `pos` past its end says the buffer was too small.
const Record = struct {
    out: *vp.VideoBits,
    pos: u64,

    fn byte(r: *Record, value: u8) void {
        if (r.out.buffer) |buffer| {
            if (r.pos < r.out.size) buffer[@intCast(r.pos)] = value;
        }
        r.pos += 1;
    }
    fn short(r: *Record, value: u16) void {
        r.byte(@intCast(value >> 8));
        r.byte(@truncate(value));
    }
    fn word(r: *Record, value: u32) void {
        r.short(@intCast(value >> 16));
        r.short(@truncate(value));
    }
    fn all(r: *Record, data: []const u8) void {
        for (data) |value| r.byte(value);
    }
    /// A unit with its 16-bit length: false where it is longer.
    fn unit(r: *Record, data: []const u8) bool {
        if (data.len > 0xFFFF) return false;
        r.short(@intCast(data.len));
        r.all(data);
        return true;
    }
};

// --- avcC ----------------------------------------------------------------------

fn avcC(record: *Record, data: []const u8) i32 {
    const nal = h264sets.nal;
    var sps_count: u32 = 0;
    var pps_count: u32 = 0;
    var ext_count: u32 = 0;
    var first: ?[]const u8 = null;
    var units = nal.AnnexB{ .data = data };
    while (units.next()) |unit| {
        switch (unit[0] & 31) {
            nal.Type.sps => {
                if (first == null) first = unit;
                sps_count += 1;
            },
            nal.Type.pps => pps_count += 1,
            nal.Type.sps_ext => ext_count += 1,
            else => {},
        }
    }
    const sps = first orelse return vp.VPERR_CORRUPT;
    if (sps_count > 31 or pps_count > 255 or ext_count > 255) return vp.VPERR_CORRUPT;
    // The fields the record says: in the first bytes of the RBSP.
    var rbsp: [32]u8 = @splat(0);
    const prefix = sps[1..@min(sps.len, 28)];
    const len = nal.unescape(prefix, &rbsp);
    if (len < 3) return vp.VPERR_CORRUPT;
    const profile = rbsp[0];
    var chroma_format: u32 = 1;
    var depth_luma: u32 = 0;
    var depth_chroma: u32 = 0;
    const high = profile == 100 or profile == 110 or profile == 122 or profile == 144;
    if (high) {
        var b = h264sets.bits.Bits.init(rbsp[3..len]);
        _ = b.ue() catch return vp.VPERR_CORRUPT; // seq_parameter_set_id
        chroma_format = b.ue() catch return vp.VPERR_CORRUPT;
        if (chroma_format == 3) _ = b.flag();
        depth_luma = b.ue() catch return vp.VPERR_CORRUPT;
        depth_chroma = b.ue() catch return vp.VPERR_CORRUPT;
        if (b.overrun() or chroma_format > 3 or depth_luma > 6 or depth_chroma > 6) return vp.VPERR_CORRUPT;
    }
    record.byte(1); // configurationVersion
    record.byte(profile);
    record.byte(rbsp[1]);
    record.byte(rbsp[2]);
    record.byte(0xFF); // lengthSizeMinusOne 3
    record.byte(@intCast(0xE0 | sps_count));
    if (!unitsOf(record, data, nal.Type.sps)) return vp.VPERR_CORRUPT;
    record.byte(@intCast(pps_count));
    if (!unitsOf(record, data, nal.Type.pps)) return vp.VPERR_CORRUPT;
    if (high) {
        record.byte(@intCast(0xFC | chroma_format));
        record.byte(@intCast(0xF8 | depth_luma));
        record.byte(@intCast(0xF8 | depth_chroma));
        record.byte(@intCast(ext_count));
        if (!unitsOf(record, data, nal.Type.sps_ext)) return vp.VPERR_CORRUPT;
    }
    return vp.VPERR_OK;
}

/// The H.264 units of one type, each with its length.
fn unitsOf(record: *Record, data: []const u8, kind: u5) bool {
    var units = h264sets.nal.AnnexB{ .data = data };
    while (units.next()) |unit| {
        if (unit[0] & 31 == kind and !record.unit(unit)) return false;
    }
    return true;
}

// --- hvcC ----------------------------------------------------------------------

/// What an hvcC is read from, allocated: a sequence and a picture
/// parameter set are too large for a caller's stack.
const Scratch = struct {
    sps: hevcsets.params.Sps,
    pps: hevcsets.params.Pps,
};

/// The hvcC arrays, in their order, and whether each is complete.
const arrays = [_]struct { kind: u6, complete: bool }{
    .{ .kind = hevcsets.nal.Type.vps, .complete = true },
    .{ .kind = hevcsets.nal.Type.sps, .complete = true },
    .{ .kind = hevcsets.nal.Type.pps, .complete = true },
    .{ .kind = hevcsets.nal.Type.prefix_sei, .complete = false },
    .{ .kind = hevcsets.nal.Type.suffix_sei, .complete = false },
};

fn hvcC(base: *VideoParseBase, record: *Record, data: []const u8) i32 {
    const nal = hevcsets.nal;
    var counts: [arrays.len]u32 = @splat(0);
    var first_vps: ?[]const u8 = null;
    var first_sps: ?[]const u8 = null;
    var first_pps: ?[]const u8 = null;
    var longest: usize = 0;
    var units = nal.AnnexB{ .data = data };
    while (units.next()) |unit| {
        if (unit.len < 2) continue;
        const kind: u6 = @intCast((unit[0] >> 1) & 63);
        for (arrays, 0..) |array, i| {
            if (array.kind == kind) counts[i] += 1;
        }
        if (kind == nal.Type.vps and first_vps == null) first_vps = unit;
        if (kind == nal.Type.sps and first_sps == null) first_sps = unit;
        if (kind == nal.Type.pps and first_pps == null) first_pps = unit;
        longest = @max(longest, unit.len);
    }
    const sps_unit = first_sps orelse return vp.VPERR_CORRUPT;
    for (counts) |count| {
        if (count > 0xFFFF) return vp.VPERR_CORRUPT;
    }

    const sys = base.sys_base;
    const size = @sizeOf(Scratch) + longest + 64;
    const memory = sys.AllocVec(size, exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return vp.VPERR_NOMEMORY;
    defer sys.FreeVec(memory);
    const scratch: *Scratch = @ptrCast(@alignCast(memory));
    const rbsp = @as([*]u8, @ptrCast(memory))[@sizeOf(Scratch)..size];

    const sps = &scratch.sps;
    var len = nal.unescape(sps_unit[2..], rbsp);
    var b = hevcsets.bits.Bits.init(rbsp[0..len]);
    _ = hevcsets.params.parseSps(&b, sps, .{}) catch |err| return if (err == error.Unsupported) vp.VPERR_UNSUPPORTED else vp.VPERR_CORRUPT;
    // parallelismType: what the picture parameter set allows (0 mixed or
    // unknown, 1 slices, 2 tiles, 3 wavefronts).
    var parallelism: u8 = 0;
    if (first_pps) |pps_unit| {
        len = nal.unescape(pps_unit[2..], rbsp);
        b = hevcsets.bits.Bits.init(rbsp[0..len]);
        _ = hevcsets.params.parsePps(&b, &scratch.pps, sps) catch return vp.VPERR_CORRUPT;
        const pps = &scratch.pps;
        parallelism = if (pps.tiles and pps.entropy_coding_sync) 0 else if (pps.entropy_coding_sync) 3 else if (pps.tiles) 2 else 1;
    }
    if (sps.min_spatial_segmentation == 0) parallelism = 0;
    var sub_layers: u32 = sps.max_sub_layers;
    if (first_vps) |vps_unit| {
        // vps_max_sub_layers_minus1: bits 3 to 1 of the payload's second byte.
        if (vps_unit.len >= 4) sub_layers = @max(sub_layers, ((vps_unit[3] >> 1) & 7) + 1);
    }

    record.byte(1); // configurationVersion
    record.byte(@intCast(@as(u32, sps.profile_space) << 6 | @as(u32, @intFromBool(sps.tier)) << 5 | sps.profile_idc));
    record.word(@bitReverse(sps.profile_compat));
    record.all(&sps.constraint_flags);
    record.byte(sps.level_idc);
    record.short(0xF000 | @as(u16, sps.min_spatial_segmentation));
    record.byte(0xFC | parallelism);
    record.byte(0xFC | sps.chroma_format_idc);
    record.byte(0xF8 | (sps.bit_depth_luma - 8));
    record.byte(0xF8 | (sps.bit_depth_chroma - 8));
    record.short(0); // avgFrameRate
    // constantFrameRate 0, numTemporalLayers, temporalIdNested,
    // lengthSizeMinusOne 3.
    record.byte(@intCast(@as(u32, @min(sub_layers, 7)) << 3 | @as(u32, @intFromBool(sps.temporal_id_nesting)) << 2 | 3));
    var present: u8 = 0;
    for (counts) |count| present += @intFromBool(count != 0);
    record.byte(present);
    for (arrays, counts) |array, count| {
        if (count == 0) continue;
        record.byte(@as(u8, @intFromBool(array.complete)) << 7 | array.kind);
        record.short(@intCast(count));
        var again = nal.AnnexB{ .data = data };
        while (again.next()) |unit| {
            if (unit.len < 2 or (unit[0] >> 1) & 63 != array.kind) continue;
            if (!record.unit(unit)) return vp.VPERR_CORRUPT;
        }
    }
    return vp.VPERR_OK;
}

// --- av1C ----------------------------------------------------------------------

fn av1C(record: *Record, data: []const u8) i32 {
    var seq: ?vp.av1.Av1Sequence = null;
    var at: usize = 0;
    while (at < data.len) {
        const obu = av1header.obu(data[at..]) catch return vp.VPERR_CORRUPT;
        if (obu.kind == av1header.OBU_SEQUENCE_HEADER and seq == null) {
            seq = av1header.sequence(obu.payload) catch |err| return if (err == error.Unsupported) vp.VPERR_UNSUPPORTED else vp.VPERR_CORRUPT;
        }
        at += obu.len;
    }
    const found = seq orelse return vp.VPERR_CORRUPT;
    const s = &found;
    record.byte(0x81); // marker, version 1
    record.byte(s.seq_profile << 5 | s.seq_level_idx[0]);
    record.byte(@as(u8, @intFromBool(s.seq_tier[0])) << 7 | @as(u8, @intFromBool(s.bit_depth > 8)) << 6 |
        @as(u8, @intFromBool(s.bit_depth == 12)) << 5 | @as(u8, @intFromBool(s.mono_chrome)) << 4 |
        s.subsampling_x << 3 | s.subsampling_y << 2 | s.chroma_sample_position);
    if (s.initial_display_delay_present_for_this_op[0] and s.initial_display_delay[0] >= 1) {
        record.byte(0x10 | (s.initial_display_delay[0] - 1));
    } else record.byte(0);
    at = 0;
    while (at < data.len) {
        const obu = av1header.obu(data[at..]) catch return vp.VPERR_CORRUPT;
        if (obu.kind == av1header.OBU_SEQUENCE_HEADER or obu.kind == av1header.OBU_METADATA) record.all(data[at .. at + obu.len]);
        at += obu.len;
    }
    return vp.VPERR_OK;
}
