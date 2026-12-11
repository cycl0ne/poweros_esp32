// SPDX-License-Identifier: MIT
//! chip.vcodec's encoder: frames in, H.264 or H.265 packets out, coded
//! by the board's chip through video.resource's encoding calls - an AMD
//! graphics device's video block on x86-64 (H.264 and H.265), the
//! VideoCore's firmware on the BCM2711 (H.264). A machine whose
//! video.resource does not encode the codec (or that has none) opens no
//! encoder: VCERR_NOCODEC, and videocodec.library's writer goes on to
//! h264.vcodec or hevc.vcodec, which encode in software. A film the chip
//! refuses - a size outside its limits, a bit rate it does not hold - is
//! VCERR_UNSUPPORTED, and the writer goes on the same way.
//!
//! **Opened**, the settings (`VEncParams`) become the chip's
//! (`VideoEncParams`): a constant QP, a quality made a QP as h264.vcodec
//! makes it, or an average bit rate with its buffer; a key picture every
//! `key_interval` pictures, ten seconds' worth by default and at most
//! 250, as h264.vcodec has it, so a film has the same shape whichever
//! module codes it; the profile, the level and the preset as asked. The
//! chip is fed NV12: an I420 frame's chroma is woven into a buffer of the
//! encoder's first.
//!
//! **The stream's headers** are written here where the chip leaves them
//! to its caller (the AMD device's): the sequence parameter set from what
//! GetVideoEncoderInfo says - the profile, the level, the size it codes
//! at and the cropping back, the references - with a VUI of the rate, of
//! what the numbers mean (BT.709 at 720 rows and more, BT.601 below,
//! unless the settings say) and of the restriction that no picture waits
//! for a later one; the picture parameter set from its quantiser, its
//! CABAC and its deblocking; each picture's slice header, an IDR picture
//! at each key picture and P pictures between, every one a reference,
//! with the marks of the two fields the chip fills in. They are written
//! by videoparse.library (`WriteH264Sps`, `WriteH264Pps`,
//! `WriteH264Slice`), and the avcC for the container made of the sets
//! (`WriteVideoConfig`); the pictures are fed without units, so their
//! packets hold their slices alone.
//!
//! H.265's are written the same way (`WriteHevcVps`, `WriteHevcSps`,
//! `WriteHevcPps`, `WriteHevcSlice`, an hvcC): the video and sequence
//! parameter sets from the profile, the level, the size coded and the
//! cropping back, the samples' bits, the blocks and the coding tools the
//! chip says it uses, with the same VUI but for the restriction, which a
//! sequence of H.265 says in its buffering; the picture parameter set
//! from its quantiser, its transform skipping, its QP per coding unit,
//! its dependent segments and its deblocking; each picture's slice
//! segment an IDR picture (IDR_N_LP) at each key picture and P pictures
//! (TRAIL_R) between, each referring to the one before it, its order
//! count the place in its group, with the marks of the fields the chip
//! fills in.
//!
//! Where the chip writes them itself (VEINFO_OWN_HEADERS, the VideoCore's
//! firmware), it writes them only in front of a key picture, and the
//! container needs them at the open: so a black key picture is fed at
//! once, the stream ended, and the parameter sets taken from its packet
//! for the avcC; what they say - the profile, the level, the colours -
//! is what GetVEncoderInfo says. The next frame is fed as a key picture,
//! which starts the stream again with the same sets. A packet's
//! parameter sets that are the avcC's are left out of it; any that are
//! not stay in it, in front of the picture, so a decoder reads the
//! picture by the sets it was coded with.
//!
//! **A packet** the chip hands out is its picture's units in Annex B;
//! here each is put after its length in four bytes, as an MP4 or a
//! Matroska track holds them, in a buffer of the encoder's that is lent
//! until the next call, and the chip's packet is given back at once. Its
//! times are the frame's - the chip reorders nothing, so a packet's
//! decoding time is its showing time - its length a frame's at the rate,
//! and a key picture's packet is a key packet. A frame the chip has no
//! room for is VCERR_FULL until a packet is taken. The end of the film
//! ends the chip's stream: its packets come out, waited for, then
//! VCERR_END.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const rtg = sdk.rtg;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const vp = sdk.videoparse;
const video = sdk.resources.video;
const VideoBase = video.VideoBase;
const ExecBase = sdk.interface.exec.ExecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;
const h264sets = @import("h264sets");
const h264_nal = h264sets.nal;
const h264_params = h264sets.params;
const h264_bits = h264sets.bits;
const module = @import("../module.zig");
const Base = module.Base;

/// video.resource's first revision with the encoding calls, and
/// videoparse.library's first that writes headers.
const encoding_revision = 14;
const writing_revision = 5;

/// The parameter sets as units in Annex B, and the avcC made of them: an
/// SPS with its VUI and a PPS take less than a hundred bytes.
const headers_room = 512;
const config_room = headers_room + 32;

/// The most pictures between key pictures, and the seconds' worth taken
/// when the settings leave it to the module.
const most_interval = 250;
const interval_seconds = 10;

/// log2(MaxFrameNum) of the H.264 sequences written here, and
/// log2(MaxPicOrderCntLsb) of the H.265 ones: frame_num and the order
/// count count the pictures of a key picture's group, modulo 256.
const log2_frame_num = 8;
const log2_poc_lsb = 8;

/// A packet's first room, grown when a picture needs more.
const first_packet_room = 64 * 1024;

const Encoder = struct {
    sys: *ExecBase,
    vb: *VideoBase,
    vpb: *VideoParseBase,
    encoder: *video.VideoEncoder,
    /// VCODEC_H264 or VCODEC_H265.
    codec: u32,
    /// What the chip codes to, as GetVideoEncoderInfo says it.
    chip: video.VideoEncInfo = .{},
    /// The chip writes the parameter sets and slice headers itself.
    own_headers: bool = false,
    width: u32,
    height: u32,
    /// Pictures a second, and a frame's length at that rate, in
    /// microseconds.
    rate_num: u32,
    rate_den: u32,
    frame_us: u32,
    /// The pictures from one key picture to the next.
    interval: u32,
    /// The sequence the stream has - written here, or read from the
    /// chip's - the picture parameter set and the slice header written
    /// here, the marks of the slice header's two fields the chip fills
    /// in, and the slice NAL unit up to its data: its header byte, then
    /// the slice header, `header_bits` of it.
    sps: vp.h264.H264Sps = .{},
    pps: vp.h264.H264Pps = .{},
    slice: vp.h264.H264SliceHeader = .{},
    marks: vp.h264.H264SliceMarks = .{},
    /// H.265's: the video, sequence and picture parameter sets, the slice
    /// segment header and its marks.
    hevc_vps: vp.hevc.HevcVps = .{},
    hevc_sps: vp.hevc.HevcSps = .{},
    hevc_pps: vp.hevc.HevcPps = .{},
    hevc_slice: vp.hevc.HevcSliceHeader = .{},
    hevc_marks: vp.hevc.HevcSliceMarks = .{},
    header: [128]u8 = undefined,
    header_bits: u32 = 0,
    /// A parameter set's RBSP, written or read.
    rbsp: [headers_room]u8 = undefined,
    /// The parameter sets as NAL units after start codes, the SPS's and
    /// the PPS's bytes among them, and the avcC made of them.
    headers: [headers_room]u8 = undefined,
    headers_size: u32 = 0,
    sps_unit: []const u8 = &.{},
    pps_unit: []const u8 = &.{},
    config: [config_room]u8 = undefined,
    config_size: u32 = 0,
    /// What the stream says its numbers mean (H.273).
    matrix: u8 = 2,
    transfer: u8 = 2,
    primaries: u8 = 2,
    range: u8 = 0,
    /// An I420 frame's chroma woven into NV12's pairs.
    chroma: ?[*]u8 = null,
    chroma_room: usize = 0,
    /// The packet handed out last, its units after their lengths.
    unit: ?[*]u8 = null,
    unit_room: usize = 0,
    /// Pictures fed, IDR pictures fed, packets handed out.
    fed: u32 = 0,
    idr_count: u32 = 0,
    count: u32 = 0,
    /// The next frame is fed as a key picture: the stream starts again.
    next_key: bool = false,
    /// The end of the film was sent.
    ended: bool = false,
};

fn of(encoder: *vcodec.VCodecEncoder) *Encoder {
    return @ptrCast(@alignCast(encoder));
}

/// The chip's encoder opened for H.264 or H.265, and the stream's
/// headers written or taken from the chip.
pub fn OpenVEncoder(base: *Base, params: *const vcodec.VEncParams, err: ?*i32) ?*vcodec.VCodecEncoder {
    var code: i32 = vc.VCERR_OK;
    const encoder = open(base.sys_base, params, &code);
    if (err) |out| out.* = code;
    return encoder;
}

fn failed(code: *i32, why: i32) ?*vcodec.VCodecEncoder {
    code.* = why;
    return null;
}

/// The pictures between key pictures: the settings', or ten seconds'
/// worth, 250 at the most.
fn intervalOf(params: *const vcodec.VEncParams) u32 {
    if (params.key_interval != 0) return params.key_interval;
    const seconds = @as(u64, interval_seconds) * params.rate_num / params.rate_den;
    return @intCast(@max(1, @min(seconds, most_interval)));
}

/// The chip's parameters for the settings, for its codec `chip_codec`
/// (a VDCODEC_*): null for a setting it is not given.
fn paramsOf(params: *const vcodec.VEncParams, chip_codec: u32) ?video.VideoEncParams {
    if (params.rate_num == 0 or params.rate_den == 0 or params.rate_num > 0x7FFF_FFFF) return null;
    if (params.preset > vcodec.VENC_PRESET_SLOWEST) return null;
    var wanted: video.VideoEncParams = .{
        .codec = chip_codec,
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .format = video.VEFMT_NV12,
        .gop = intervalOf(params),
        .profile = params.profile,
        .level = params.level,
        // From the fastest to the slowest, as the settings count them.
        .preset = params.preset,
    };
    switch (params.rate_control) {
        vcodec.VENC_RATE_QP => {
            if (params.qp > 51) return null;
            // 0 is the chip's own choice there: 1 is the finest it is told.
            wanted.rate_control = video.VERC_CQP;
            wanted.qp_i = @max(1, params.qp);
            wanted.qp_p = wanted.qp_i;
        },
        vcodec.VENC_RATE_QUALITY => {
            if (params.quality == 0 or params.quality > 100) return null;
            // 100 is QP 12, 1 is QP 51, as h264.vcodec and hevc.vcodec
            // have it.
            wanted.rate_control = video.VERC_CQP;
            wanted.qp_i = 51 - (params.quality * 39 + 50) / 100;
            wanted.qp_p = wanted.qp_i;
        },
        vcodec.VENC_RATE_AVERAGE => {
            if (params.bit_rate == 0) return null;
            wanted.rate_control = video.VERC_ABR;
            wanted.bit_rate = params.bit_rate;
            wanted.buffer_bits = params.buffer_bits;
        },
        else => return null,
    }
    return wanted;
}

fn open(sys: *ExecBase, params: *const vcodec.VEncParams, code: *i32) ?*vcodec.VCodecEncoder {
    const chip_codec: u32 = switch (params.codec) {
        vc.VCODEC_H264 => video.VDCODEC_H264,
        vc.VCODEC_H265 => video.VDCODEC_H265,
        else => return failed(code, vc.VCERR_NOCODEC),
    };
    const found = sys.OpenResource(video.VIDEONAME) orelse return failed(code, vc.VCERR_NOCODEC);
    const vb: *VideoBase = @ptrCast(@alignCast(found));
    const resource = vb.lib();
    if (resource.version == 1 and resource.revision < encoding_revision) return failed(code, vc.VCERR_NOCODEC);
    if (vb.VideoEncCodecs(chip_codec, null) & chip_codec == 0) return failed(code, vc.VCERR_NOCODEC);
    const wanted = paramsOf(params, chip_codec) orelse return failed(code, vc.VCERR_UNSUPPORTED);

    const lib = sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return failed(code, vc.VCERR_NOCODEC);
    if (lib.version == 1 and lib.revision < writing_revision) {
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOCODEC);
    }
    var refused: u32 = video.VDERR_OK;
    const chip_encoder = vb.OpenVideoEncoder(&wanted, &refused) orelse {
        sys.CloseLibrary(lib);
        return failed(code, openCode(refused));
    };
    const memory = sys.AllocVec(@sizeOf(Encoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        vb.CloseVideoEncoder(chip_encoder);
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOMEMORY);
    };
    const enc: *Encoder = @ptrCast(@alignCast(memory));
    const frame_us = (@as(u64, params.rate_den) * 1_000_000 + params.rate_num / 2) / params.rate_num;
    enc.* = .{
        .sys = sys,
        .vb = vb,
        .vpb = @ptrCast(lib),
        .encoder = chip_encoder,
        .codec = params.codec,
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .frame_us = @intCast(@min(frame_us, 0xFFFF_FFFF)),
        .interval = wanted.gop,
    };
    if (vb.GetVideoEncoderInfo(chip_encoder, &enc.chip) != video.VDERR_OK) {
        close(enc);
        return failed(code, vc.VCERR_CORRUPT);
    }
    enc.own_headers = enc.chip.flags & video.VEINFO_OWN_HEADERS != 0;
    const made = if (enc.own_headers)
        takeHeaders(enc)
    else if (enc.codec == vc.VCODEC_H265)
        writeHevcHeaders(enc, params)
    else
        writeHeaders(enc, params);
    if (made != vc.VCERR_OK) {
        close(enc);
        return failed(code, made);
    }
    return @ptrCast(enc);
}

/// What OpenVideoEncoder's refusal is to the writer: a chip that would
/// not wake is one without an encoder, and the software's module is
/// tried next.
fn openCode(refused: u32) i32 {
    return switch (refused) {
        video.VDERR_NO_ENGINE => vc.VCERR_NOCODEC,
        video.VDERR_UNSUPPORTED => vc.VCERR_UNSUPPORTED,
        video.VDERR_NO_MEMORY => vc.VCERR_NOMEMORY,
        video.VDERR_BUSY => vc.VCERR_BUSY,
        else => vc.VCERR_CORRUPT,
    };
}

/// What a feed or a packet's answer is to the writer.
fn chipCode(answer: u32) i32 {
    return switch (answer) {
        video.VDERR_OK => vc.VCERR_OK,
        video.VDERR_FULL => vc.VCERR_FULL,
        video.VDERR_UNSUPPORTED => vc.VCERR_UNSUPPORTED,
        video.VDERR_NO_MEMORY => vc.VCERR_NOMEMORY,
        else => vc.VCERR_CORRUPT,
    };
}

// --- the headers -------------------------------------------------------------------

/// What the stream says its numbers mean: as the settings give it, or by
/// the size - BT.709 at 720 rows and more, BT.601 below - the primaries
/// and the curve after the matrix where they are not given.
fn describeColours(enc: *Encoder, params: *const vcodec.VEncParams) void {
    const high = params.height >= 720;
    enc.matrix = if (params.matrix != 2) params.matrix else if (high) 1 else 6;
    const family: u8 = switch (enc.matrix) {
        1 => 1,
        5 => 5,
        6 => 6,
        9, 10 => 9,
        else => if (high) 1 else 6,
    };
    enc.primaries = if (params.primaries != 2) params.primaries else family;
    enc.transfer = if (params.transfer != 2) params.transfer else switch (family) {
        5, 6 => 6,
        else => 1,
    };
    enc.range = if (params.range == 2) 2 else 1;
}

/// The sequence and picture parameter sets written from what the chip
/// codes to, made units in Annex B, and the avcC made of them.
fn writeHeaders(enc: *Encoder, params: *const vcodec.VEncParams) i32 {
    const info = &enc.chip;
    if (info.coded_width < enc.width or info.coded_height < enc.height or info.coded_width % 16 != 0 or info.coded_height % 16 != 0)
        return vc.VCERR_CORRUPT;
    describeColours(enc, params);
    const references: u8 = @intCast(@max(1, @min(info.references, 16)));
    enc.sps = .{
        .valid = true,
        .profile_idc = @intCast(info.profile),
        // Constrained Baseline: no slice groups, no redundant pictures.
        .constraint_flags = if (info.profile == 66) 0x40 else 0,
        .level_idc = @intCast(info.level),
        .log2_max_frame_num = log2_frame_num,
        // The order the pictures are shown in is the order they come: no
        // counts in the slice headers.
        .poc_type = 2,
        .max_num_ref_frames = references,
        .frame_mbs_only = true,
        .direct_8x8_inference = true,
        .width_mbs = info.coded_width / 16,
        .height_map_units = info.coded_height / 16,
        .crop_right = (info.coded_width - enc.width) / 2,
        .crop_bottom = (info.coded_height - enc.height) / 2,
        .vui_present = true,
        // A frame is two ticks of the clock.
        .timing = true,
        .num_units_in_tick = enc.rate_den,
        .time_scale = 2 * enc.rate_num,
        .fixed_frame_rate = true,
        .video_signal_present = true,
        .video_format = 5,
        .full_range = enc.range == 2,
        .colour_description_present = true,
        .matrix = enc.matrix,
        .colour_primaries = enc.primaries,
        .transfer = enc.transfer,
        .restriction = true,
        .num_reorder_frames = 0,
        .max_dec_frame_buffering = references,
    };
    enc.pps = .{
        .valid = true,
        .cabac = info.flags & video.VEINFO_CABAC != 0,
        .num_ref_idx_default = .{ 1, 1 },
        .init_qp = info.init_qp,
        .init_qs = 26,
        .chroma_qp_offset = .{ info.chroma_qp_offset, info.chroma_qp_offset },
        .deblocking_control = info.deblocking != 0 or info.alpha_offset != 0 or info.beta_offset != 0,
        .transform_8x8 = info.flags & video.VEINFO_TRANSFORM_8X8 != 0,
    };
    const vpb = enc.vpb;
    var units: vp.VideoBits = .{ .buffer = &enc.headers, .size = headers_room };
    var bits: vp.VideoBits = .{ .buffer = &enc.rbsp, .size = headers_room };
    if (vpb.WriteH264Sps(&bits, &enc.sps) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    if (vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, &enc.rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    bits = .{ .buffer = &enc.rbsp, .size = headers_room };
    if (vpb.WriteH264Pps(&bits, &enc.pps, &enc.sps) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    if (vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_PPS, 3, &enc.rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    enc.headers_size = units.bit_pos / 8;
    return makeConfig(enc);
}

/// H.265's video, sequence and picture parameter sets written from what
/// the chip codes to, made units in Annex B, and the hvcC made of them.
fn writeHevcHeaders(enc: *Encoder, params: *const vcodec.VEncParams) i32 {
    const info = &enc.chip;
    if (info.coded_width < enc.width or info.coded_height < enc.height or info.coded_width % 8 != 0 or info.coded_height % 8 != 0)
        return vc.VCERR_CORRUPT;
    if (info.log2_min_cb < 3 or info.log2_ctb < info.log2_min_cb or info.bit_depth < 8) return vc.VCERR_CORRUPT;
    describeColours(enc, params);
    const profile: u8 = @intCast(info.profile);
    // general_profile_compatibility_flag[ j ]: a Main stream is Main 10's
    // too.
    const compat: u32 = if (profile == 1) 0x6 else @as(u32, 1) << @intCast(profile & 31);
    // Progressive, frames only.
    const constraints = [6]u8{ 0x90, 0, 0, 0, 0, 0 };
    // The picture being coded and the ones it may refer to.
    const buffering = @max(1, @min(info.references, 15)) + 1;
    const flags = info.flags;
    const vps = &enc.hevc_vps;
    vps.* = .{
        .valid = true,
        .profile_idc = profile,
        .profile_compat = compat,
        .constraint_flags = constraints,
        .level_idc = @intCast(info.level),
        .max_dec_pic_buffering = buffering,
        .timing = true,
        .num_units_in_tick = enc.rate_den,
        .time_scale = enc.rate_num,
    };
    const sps = &enc.hevc_sps;
    sps.* = .{
        .valid = true,
        .profile_idc = profile,
        .profile_compat = compat,
        .constraint_flags = constraints,
        .level_idc = @intCast(info.level),
        .chroma_format_idc = 1,
        .bit_depth_luma = info.bit_depth,
        .bit_depth_chroma = info.bit_depth,
        .width = info.coded_width,
        .height = info.coded_height,
        .conf_right = (info.coded_width - enc.width) / 2,
        .conf_bottom = (info.coded_height - enc.height) / 2,
        .log2_max_poc_lsb = log2_poc_lsb,
        .max_dec_pic_buffering = buffering,
        .log2_min_cb = info.log2_min_cb,
        .log2_ctb = info.log2_ctb,
        .log2_min_tb = info.log2_min_tb,
        .log2_max_tb = info.log2_max_tb,
        .max_th_depth_inter = info.depth_inter,
        .max_th_depth_intra = info.depth_intra,
        .amp = flags & video.VEINFO_AMP != 0,
        .sao = flags & video.VEINFO_SAO != 0,
        .strong_intra_smoothing = flags & video.VEINFO_STRONG_SMOOTHING != 0,
        .vui_present = true,
        .timing = true,
        .num_units_in_tick = enc.rate_den,
        .time_scale = enc.rate_num,
        .video_signal_present = true,
        .video_format = 5,
        .full_range = enc.range == 2,
        .colour_description_present = true,
        .matrix = enc.matrix,
        .colour_primaries = enc.primaries,
        .transfer = enc.transfer,
    };
    const pps = &enc.hevc_pps;
    pps.* = .{
        .valid = true,
        .dependent_slice_segments = flags & video.VEINFO_DEPENDENT_SLICES != 0,
        .num_ref_idx_default = .{ 1, 1 },
        .transform_skip = flags & video.VEINFO_TRANSFORM_SKIP != 0,
        .cu_qp_delta_enabled = flags & video.VEINFO_CU_QP_DELTA != 0,
        .cb_qp_offset = @intCast(info.chroma_qp_offset),
        .cr_qp_offset = @intCast(info.chroma_qp_offset),
        .deblocking_disabled = info.deblocking != 0,
        .beta_offset = @intCast(info.beta_offset),
        .tc_offset = @intCast(info.tc_offset),
        .init_qp = info.init_qp,
    };
    pps.column_width = @splat(0);
    pps.row_height = @splat(0);
    const vpb = enc.vpb;
    var units: vp.VideoBits = .{ .buffer = &enc.headers, .size = headers_room };
    const kinds = [3]u32{ vp.hevc.HEVC_NAL_VPS, vp.hevc.HEVC_NAL_SPS, vp.hevc.HEVC_NAL_PPS };
    for (kinds) |kind| {
        var bits: vp.VideoBits = .{ .buffer = &enc.rbsp, .size = headers_room };
        const written = switch (kind) {
            vp.hevc.HEVC_NAL_VPS => vpb.WriteHevcVps(&bits, vps),
            vp.hevc.HEVC_NAL_SPS => vpb.WriteHevcSps(&bits, sps),
            else => vpb.WriteHevcPps(&bits, pps),
        };
        if (written != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
        if (vpb.WriteNalUnit(&units, vp.VPCODEC_HEVC, kind, 0, &enc.rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    }
    enc.headers_size = units.bit_pos / 8;
    return makeConfig(enc);
}

/// The avcC or hvcC made of the parameter sets in `headers`.
fn makeConfig(enc: *Encoder) i32 {
    var record: vp.VideoBits = .{ .buffer = &enc.config, .size = config_room };
    const kind = if (enc.codec == vc.VCODEC_H265) vp.VPCODEC_HEVC else vp.VPCODEC_H264;
    return switch (enc.vpb.WriteVideoConfig(&record, kind, &enc.headers, enc.headers_size)) {
        vp.VPERR_OK => {
            enc.config_size = record.bit_pos / 8;
            return vc.VCERR_OK;
        },
        vp.VPERR_NOMEMORY => vc.VCERR_NOMEMORY,
        else => vc.VCERR_UNSUPPORTED,
    };
}

/// The slice NAL unit of the next picture, up to its data - an IDR
/// picture for a key picture, a P picture otherwise - with the marks of
/// the two fields the chip fills in: false where it cannot be written.
fn writeSlice(enc: *Encoder, key: bool) bool {
    const info = &enc.chip;
    const place = enc.fed % enc.interval;
    enc.slice = .{
        .nal_kind = @intCast(if (key) vp.h264.H264_NAL_IDR else vp.h264.H264_NAL_SLICE),
        .nal_ref_idc = if (key) 3 else 2,
        .idr = key,
        .kind = if (key) .i else .p,
        .num_ref_idx = .{ 1, 1 },
        .cabac_init_idc = @intCast(info.cabac_init_idc),
        .disable_deblocking = @intCast(info.deblocking),
        .alpha_offset = @intCast(info.alpha_offset),
        .beta_offset = @intCast(info.beta_offset),
        .frame_num = place % (1 << log2_frame_num),
        .idr_pic_id = enc.idr_count & 1,
        .qp = info.init_qp,
    };
    enc.header[0] = (enc.slice.nal_ref_idc << 5) | enc.slice.nal_kind;
    var bits: vp.VideoBits = .{ .buffer = &enc.header, .size = enc.header.len, .bit_pos = 8 };
    enc.marks = .{};
    if (enc.vpb.WriteH264Slice(&bits, &enc.slice, &enc.sps, &enc.pps, &enc.marks) != vp.VPERR_OK) return false;
    enc.header_bits = bits.bit_pos;
    return true;
}

/// The H.265 slice segment NAL unit of the next picture, up to its data
/// and with its byte_alignment( ) - an IDR picture for a key picture, a
/// P picture referring to the one before it otherwise - with the marks
/// of the fields the chip fills in: false where it cannot be written.
fn writeHevcSlice(enc: *Encoder, key: bool) bool {
    const place = enc.fed % enc.interval;
    const pps = &enc.hevc_pps;
    const sao = enc.chip.flags & video.VEINFO_SAO != 0;
    const slice = &enc.hevc_slice;
    slice.* = .{
        .nal_type = @intCast(if (key) vp.hevc.HEVC_NAL_IDR_N_LP else vp.hevc.HEVC_NAL_TRAIL_R),
        .first_slice_in_pic = true,
        .slice_type = if (key) .i else .p,
        .poc_lsb = place % (1 << log2_poc_lsb),
        .sao_luma = sao,
        .sao_chroma = sao,
        .num_ref_idx = if (key) .{ 0, 0 } else .{ 1, 0 },
        .max_num_merge_cand = 5,
        .deblocking_disabled = pps.deblocking_disabled,
        .beta_offset = pps.beta_offset,
        .tc_offset = pps.tc_offset,
        .loop_filter_across_slices = pps.loop_filter_across_slices,
        .qp = enc.chip.init_qp,
    };
    if (!key) {
        slice.st_rps = .{ .num_negative = 1, .used_s0 = 1 };
        slice.st_rps.delta_s0[0] = -1;
    }
    // nal_unit_type, nuh_layer_id 0, nuh_temporal_id_plus1 1.
    enc.header[0] = slice.nal_type << 1;
    enc.header[1] = 1;
    var bits: vp.VideoBits = .{ .buffer = &enc.header, .size = enc.header.len, .bit_pos = 16 };
    enc.hevc_marks = .{};
    if (enc.vpb.WriteHevcSlice(&bits, slice, &enc.hevc_sps, pps, &enc.hevc_marks) != vp.VPERR_OK) return false;
    enc.header_bits = bits.bit_pos;
    return true;
}

/// The parameter sets of a chip that writes its own: a black key picture
/// fed, the stream ended, and the sets taken from its packet; the avcC
/// made of them, and what their sequence says read.
fn takeHeaders(enc: *Encoder) i32 {
    const sys = enc.sys;
    const luma = enc.width * enc.height;
    const chroma = enc.width * (enc.height / 2);
    const memory = sys.AllocVec(luma + chroma, exec.MEMF_ANY) orelse return vc.VCERR_NOMEMORY;
    defer sys.FreeVec(memory);
    const black: [*]u8 = @ptrCast(memory);
    @memset(black[0..luma], 16);
    @memset(black[luma..][0..chroma], 128);
    const picture: video.VideoEncPicture = .{
        .planes = .{ black, black + luma, null },
        .pitches = .{ enc.width, enc.width, 0 },
        .kind = video.VEPIC_KEY,
    };
    const vb = enc.vb;
    const fed = vb.FeedVideoEncoder(enc.encoder, &picture);
    if (fed != video.VDERR_OK) return chipCode(fed);
    vb.FlushVideoEncoder(enc.encoder);
    var found = false;
    while (true) {
        var packet: video.VideoEncPacket = .{};
        const got = vb.ReceiveVideoPacket(enc.encoder, &packet);
        if (got == video.VDERR_NEED_DATA) break;
        if (got != video.VDERR_OK) return chipCode(got);
        if (!found) found = keepSets(enc, packet.data.?[0..packet.length]);
        vb.ReleaseVideoPacket(enc.encoder, &packet);
    }
    if (!found) return vc.VCERR_CORRUPT;
    readSequence(enc);
    // The stream starts again, with the same sets, at the first frame.
    enc.next_key = true;
    return makeConfig(enc);
}

/// The first sequence and picture parameter sets of `units` (Annex B)
/// kept in `headers`, each after a start code: false where either is
/// missing or they do not fit.
fn keepSets(enc: *Encoder, units: []const u8) bool {
    var sps: []const u8 = &.{};
    var pps: []const u8 = &.{};
    var each: h264_nal.AnnexB = .{ .data = units };
    while (each.next()) |unit| {
        const kind = unit[0] & 0x1F;
        if (kind == h264_nal.Type.sps and sps.len == 0) sps = unit;
        if (kind == h264_nal.Type.pps and pps.len == 0) pps = unit;
    }
    if (sps.len == 0 or pps.len == 0 or sps.len + pps.len + 8 > headers_room) return false;
    const start = [4]u8{ 0, 0, 0, 1 };
    @memcpy(enc.headers[0..4], &start);
    @memcpy(enc.headers[4..][0..sps.len], sps);
    const pps_at = 8 + sps.len;
    @memcpy(enc.headers[4 + sps.len ..][0..4], &start);
    @memcpy(enc.headers[pps_at..][0..pps.len], pps);
    enc.sps_unit = enc.headers[4..][0..sps.len];
    enc.pps_unit = enc.headers[pps_at..][0..pps.len];
    enc.headers_size = @intCast(pps_at + pps.len);
    return true;
}

/// What the chip's sequence says - its profile, its level, its colours -
/// read into `sps`; left at "unspecified" where it does not read.
fn readSequence(enc: *Encoder) void {
    const unit = enc.sps_unit;
    if (unit.len < 2) return;
    const rbsp = enc.rbsp[0..h264_nal.unescape(unit[1..], &enc.rbsp)];
    var bits = h264_bits.Bits.init(rbsp);
    enc.sps = .{};
    _ = h264_params.parseSps(&bits, &enc.sps, .{}) catch {
        enc.sps = .{};
        return;
    };
    enc.matrix = enc.sps.matrix;
    enc.transfer = enc.sps.transfer;
    enc.primaries = enc.sps.colour_primaries;
    enc.range = if (enc.sps.full_range) 2 else 1;
}

/// The encoder closed on the chip and freed, with its buffers and
/// videoparse.library.
pub fn CloseVEncoder(_: *Base, encoder: ?*vcodec.VCodecEncoder) void {
    close(of(encoder orelse return));
}

fn close(enc: *Encoder) void {
    const sys = enc.sys;
    enc.vb.CloseVideoEncoder(enc.encoder);
    sys.CloseLibrary(enc.vpb.lib());
    sys.FreeVec(enc.chroma);
    sys.FreeVec(enc.unit);
    sys.FreeVec(enc);
}

/// The avcC, the profile and level, the largest packet, the colours: all
/// known once the encoder is open.
pub fn GetVEncoderInfo(_: *Base, encoder: *vcodec.VCodecEncoder, info: *vcodec.VEncInfo) i32 {
    const enc = of(encoder);
    // The chip's largest picture, with the parameter sets that may stay in
    // front of it and a length a unit for its start code.
    const most = @as(u64, enc.chip.largest_packet) + enc.headers_size + 64;
    const hevc = enc.codec == vc.VCODEC_H265;
    info.* = .{
        .config = &enc.config,
        .config_size = enc.config_size,
        .profile = if (hevc) enc.hevc_sps.profile_idc else enc.sps.profile_idc,
        .level = if (hevc) enc.hevc_sps.level_idc else enc.sps.level_idc,
        .max_packet = @intCast(@min(most, 0xFFFF_FFFF)),
        .delay = 0,
        .matrix = enc.matrix,
        .transfer = enc.transfer,
        .primaries = enc.primaries,
        .range = enc.range,
    };
    return vc.VCERR_OK;
}

// --- the frames and the packets ----------------------------------------------------

/// An I420 frame's chroma woven into NV12's pairs, in the encoder's
/// buffer: its rows `width` bytes apart, or null without the memory.
fn weave(enc: *Encoder, picture: *const rtg.RtgYuv) ?[*]const u8 {
    const half = enc.width / 2;
    const rows = enc.height / 2;
    const room: usize = @as(usize, enc.width) * rows;
    if (room > enc.chroma_room) {
        enc.sys.FreeVec(enc.chroma);
        enc.chroma = null;
        enc.chroma_room = 0;
        enc.chroma = @ptrCast(enc.sys.AllocVec(room, exec.MEMF_ANY) orelse return null);
        enc.chroma_room = room;
    }
    const cr = picture.cr orelse return null;
    const into = enc.chroma.?;
    for (0..rows) |row| {
        const blue = picture.cb + row * picture.c_pitch;
        const red = cr + row * picture.c_pitch;
        const pairs = into + row * enc.width;
        for (0..half) |column| {
            pairs[2 * column] = blue[column];
            pairs[2 * column + 1] = red[column];
        }
    }
    return into;
}

/// A frame fed to the chip - with its slice header where the headers are
/// written here - or the end of the film told it.
pub fn SendVEncoderFrame(_: *Base, encoder: *vcodec.VCodecEncoder, frame: ?*const vc.VideoFrame) i32 {
    const enc = of(encoder);
    if (enc.ended) return vc.VCERR_END;
    const given = frame orelse {
        enc.vb.FlushVideoEncoder(enc.encoder);
        enc.ended = true;
        return vc.VCERR_OK;
    };
    if (given.width != enc.width or given.height != enc.height or given.picture.depth != 8) return vc.VCERR_UNSUPPORTED;
    const yuv = &given.picture;
    var picture: video.VideoEncPicture = .{ .time = @bitCast(given.time) };
    switch (yuv.layout) {
        rtg.RTGYUV_NV12 => {
            picture.planes = .{ yuv.y, yuv.cb, null };
            picture.pitches = .{ yuv.y_pitch, yuv.c_pitch, 0 };
        },
        rtg.RTGYUV_I420 => {
            if (yuv.cr == null) return vc.VCERR_UNSUPPORTED;
            const pairs = weave(enc, yuv) orelse return vc.VCERR_NOMEMORY;
            picture.planes = .{ yuv.y, pairs, null };
            picture.pitches = .{ yuv.y_pitch, enc.width, 0 };
        },
        else => return vc.VCERR_UNSUPPORTED,
    }
    const key = if (enc.own_headers) enc.next_key else enc.fed % enc.interval == 0;
    if (enc.own_headers) {
        // The chip decides, at the period it was given.
        picture.kind = if (key) video.VEPIC_KEY else video.VEPIC_AUTO;
    } else {
        const hevc = enc.codec == vc.VCODEC_H265;
        const written = if (hevc) writeHevcSlice(enc, key) else writeSlice(enc, key);
        if (!written) return vc.VCERR_CORRUPT;
        picture.kind = if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY;
        picture.slice = &enc.header;
        picture.slice_bits = enc.header_bits;
        picture.marks = if (hevc) .{ .hevc = enc.hevc_marks } else .{ .h264 = enc.marks };
    }
    const fed = enc.vb.FeedVideoEncoder(enc.encoder, &picture);
    if (fed != video.VDERR_OK) return chipCode(fed);
    enc.fed +%= 1;
    if (key) enc.idr_count +%= 1;
    enc.next_key = false;
    return vc.VCERR_OK;
}

/// Whether `unit` is the parameter set the avcC holds of its kind.
fn inConfig(enc: *const Encoder, unit: []const u8) bool {
    const kept = switch (unit[0] & 0x1F) {
        h264_nal.Type.sps => enc.sps_unit,
        h264_nal.Type.pps => enc.pps_unit,
        else => return false,
    };
    if (kept.len != unit.len) return false;
    for (kept, unit) |ours, theirs| {
        if (ours != theirs) return false;
    }
    return true;
}

/// A chip's packet in Annex B made units after their lengths, in the
/// encoder's buffer: its size, or null without the memory.
fn repack(enc: *Encoder, units: []const u8) ?u32 {
    // A unit takes at least four bytes with its start code, and its
    // length one more than a start code of three.
    const most = units.len + units.len / 4 + 8;
    if (most > enc.unit_room) {
        enc.sys.FreeVec(enc.unit);
        enc.unit = null;
        enc.unit_room = 0;
        const room = @max(most, first_packet_room);
        enc.unit = @ptrCast(enc.sys.AllocVec(room, exec.MEMF_ANY) orelse return null);
        enc.unit_room = room;
    }
    const into = enc.unit.?;
    var size: usize = 0;
    var each: h264_nal.AnnexB = .{ .data = units };
    while (each.next()) |unit| {
        if (enc.own_headers and inConfig(enc, unit)) continue;
        const length: u32 = @intCast(unit.len);
        into[size] = @truncate(length >> 24);
        into[size + 1] = @truncate(length >> 16);
        into[size + 2] = @truncate(length >> 8);
        into[size + 3] = @truncate(length);
        @memcpy(into[size + 4 ..][0..unit.len], unit);
        size += 4 + unit.len;
    }
    return @intCast(size);
}

/// The chip's next packet, its units after their lengths; none, and the
/// encoder wants a frame or has ended.
pub fn ReceiveVEncoderPacket(_: *Base, encoder: *vcodec.VCodecEncoder, packet: *media.MediaPacket) i32 {
    const enc = of(encoder);
    var got: video.VideoEncPacket = .{};
    const answer = enc.vb.ReceiveVideoPacket(enc.encoder, &got);
    switch (answer) {
        video.VDERR_OK => {},
        video.VDERR_NEED_DATA => return if (enc.ended) vc.VCERR_END else vc.VCERR_NEED_DATA,
        video.VDERR_NO_MEMORY => return vc.VCERR_NOMEMORY,
        else => return vc.VCERR_CORRUPT,
    }
    defer enc.vb.ReleaseVideoPacket(enc.encoder, &got);
    const data = got.data orelse return vc.VCERR_CORRUPT;
    const size = repack(enc, data[0..got.length]) orelse return vc.VCERR_NOMEMORY;
    // A picture's packet holds its slices at least.
    if (size == 0) return vc.VCERR_CORRUPT;
    const time: i64 = @bitCast(got.time);
    packet.* = .{
        .data = enc.unit,
        .size = size,
        .flags = if (got.flags & video.VEPKT_KEY != 0) media.MPKT_KEY else 0,
        .pts = time,
        .dts = time,
        .duration = enc.frame_us,
        .index = enc.count,
    };
    enc.count +%= 1;
    return vc.VCERR_OK;
}
