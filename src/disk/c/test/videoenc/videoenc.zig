// SPDX-License-Identifier: MIT
//! VideoEnc: pictures encoded by the chip's encoder into an H.264, H.265
//! or AV1 file, timed and checked. Built against the SDK only.
//!
//!   VideoEnc TO/A,FROM/K,WIDTH/K/N,HEIGHT/K/N,FRAMES/K/N,RATE/K/N,FORMAT/K,
//!            QP/K/N,BITRATE/K/N,CBR/S,GOP/K/N,PROFILE/K/N,LEVEL/K/N,
//!            PRESET/K/N,GRADIENT/S,WATCHDOG/K/N,CODEC/K
//!
//! The pictures go to video.resource's encoder one at a time, and the
//! packets it hands out into TO as they come: a stream in Annex B form
//! of the CODEC asked for - H264 (the default) or H265 - or AV1's OBUs,
//! each temporal unit after a temporal delimiter (the low overhead
//! format, `-f obu`), which `ffprobe TO` and `ffmpeg -xerror -i TO -f
//! null -` read on the PC. A machine whose chip does not encode it is
//! told so, and nothing is written.
//!
//! The pictures are made here - WIDTH x HEIGHT (1280 x 720 unless given),
//! FRAMES of them (300), RATE a second (30): eight colour bars moving
//! four pixels a picture, or with GRADIENT a ramp of brightness across
//! and of colour down that changes with each picture. FORMAT says how
//! they are laid out for the encoder: NV12 (the default), I420, BGRA,
//! RGBA, or P010 - NV12's planes in 16 bits a sample, the pictures'
//! 8-bit samples at the top, which H.265 codes as Main 10 and AV1 in 10
//! bits. FROM takes
//! them from a film instead - its pictures as videocodec.library decodes
//! them, at the film's size and rate, FRAMES of them at the most; a
//! film's 10-bit pictures go in as P010, and FORMAT P010 has its 8-bit
//! ones go in so too.
//!
//! The encoder codes at a quantiser (QP for every picture, or its own
//! two; AV1's a qindex, 8 to 255), or at BITRATE kilobits a second on
//! average - a constant rate with CBR - with a key picture every GOP
//! pictures (two seconds' worth), the PROFILE and LEVEL asked for
//! (H.264's numbers: 66, 77, 100; 31, 40, 51, ...; H.265's: 1 Main, 2
//! Main 10; 93, 120, 153, ...; AV1's: 0 Main; seq_level_idx 8 for 4.0,
//! 12 for 5.0, ...) and PRESET 0 (speed) to 3 (quality). The headers are
//! written here with videoparse.library from what GetVideoEncoderInfo
//! says: the parameter sets in front of each key picture (H.265's video
//! parameter set first), each picture's slice header; AV1's sequence
//! header in front of each key frame, each frame's header. Every picture
//! is a reference: an IDR picture each GOP, P pictures between - AV1's
//! key frames, and inter frames each from the frame before it. A chip
//! that writes its own headers (the VideoCore's firmware) is fed the
//! pictures alone, its key pictures every GOP pictures by its own count,
//! and its packets carry the parameter sets.
//!
//! What the encoder codes to is printed, then the first eight packets'
//! sizes as its feedback gave them, then the pictures, the bytes and
//! the speed, and the packets' sizes - the key pictures' and the
//! others' - and whether the packets came in order: their numbers one
//! after another, their times rising. Ctrl-C stops it, and the file
//! written so far ends with the pictures received.
//!
//! WATCHDOG arms the watchdog for that many milliseconds before the
//! encoder is opened, feeds it with each picture, and disarms it at the
//! end: an encoder that stops the machine has it reset.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const video = sdk.resources.video;
const videoparse = sdk.videoparse;
const h264 = videoparse.h264;
const hevc = videoparse.hevc;
const av1 = videoparse.av1;
const videocodec = sdk.videocodec;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const VideoBase = video.VideoBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;
const VideoCodecBase = sdk.interface.videocodec.VideoCodecBase;
const watchdog = sdk.resources.watchdog;
const WatchdogBase = sdk.interface.watchdog.WatchdogBase;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "VideoEnc";
const VERSION_STRING = "\x00$VER: VideoEnc 1.3 (11.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "TO/A,FROM/K,WIDTH/K/N,HEIGHT/K/N,FRAMES/K/N,RATE/K/N,FORMAT/K,QP/K/N,BITRATE/K/N,CBR/S,GOP/K/N,PROFILE/K/N,LEVEL/K/N,PRESET/K/N,GRADIENT/S,WATCHDOG/K/N,CODEC/K";
const arg_to = 0;
const arg_from = 1;
const arg_width = 2;
const arg_height = 3;
const arg_frames = 4;
const arg_rate = 5;
const arg_format = 6;
const arg_qp = 7;
const arg_bitrate = 8;
const arg_cbr = 9;
const arg_gop = 10;
const arg_profile = 11;
const arg_level = 12;
const arg_preset = 13;
const arg_gradient = 14;
const arg_watchdog = 15;
const arg_codec = 16;
const arg_count = 17;

/// videoparse.library's revision that writes headers.
const writing_revision = 5;

/// How many packets' sizes are printed one by one.
const listed_packets = 8;

/// log2 of MaxFrameNum the H.264 sequence parameter set gives, and of
/// MaxPicOrderCntLsb the H.265 one gives.
const log2_frame_num = 8;
const log2_poc_lsb = 8;

/// The qindex of AV1's frame headers before the encoder writes its own
/// quantisers: any but 0, which would make the frame lossless and leave
/// out the parts it writes.
const av1_header_qindex = 128;

/// What is encoded, its headers and what came out.
const State = struct {
    sys: *ExecBase,
    dl: *DosBase,
    vb: *VideoBase,
    vpb: *VideoParseBase,
    encoder: ?*video.VideoEncoder = null,
    file: ?*dos.FileHandle = null,
    info: video.VideoEncInfo = .{},
    /// VDCODEC_H264, VDCODEC_H265 or VDCODEC_AV1.
    codec: u32 = video.VDCODEC_H264,
    width: u32 = 0,
    height: u32 = 0,
    rate_num: u32 = 30,
    rate_den: u32 = 1,
    /// Whether the sequence says the pictures are BT.709's at video's
    /// range - the ones made here are.
    colour: bool = true,
    sps: h264.H264Sps = .{},
    pps: h264.H264Pps = .{},
    slice: h264.H264SliceHeader = .{},
    /// H.265's parameter sets and slice segment header.
    hevc_vps: hevc.HevcVps = .{},
    hevc_sps: hevc.HevcSps = .{},
    hevc_pps: hevc.HevcPps = .{},
    hevc_slice: hevc.HevcSliceHeader = .{},
    /// AV1's sequence header, the frame header written last - the next
    /// inter frame's primary reference frame - and the next one.
    av1_seq: av1.Av1Sequence = .{},
    av1_frame: av1.Av1FrameHeader = .{},
    av1_last: av1.Av1FrameHeader = .{},
    /// The parameter sets as NAL units after start codes, given with each
    /// key picture; AV1's temporal delimiter (`delimiter_bytes`, given
    /// with every frame) and sequence header OBU.
    units: [384]u8 = undefined,
    unit_bytes: u32 = 0,
    delimiter_bytes: u32 = 0,
    /// A parameter set's RBSP on its way.
    rbsp: [256]u8 = undefined,
    /// The picture's slice NAL unit up to its data: its header, then the
    /// slice header; `header_bits` of it.
    header: [128]u8 = undefined,
    header_bits: u32 = 0,
    marks: video.VideoEncMarks = .{ .h264 = .{} },
    /// The pictures go in as P010 (`deep`), made so in `p010`: rows
    /// `p010_pitch` bytes apart, the colour pairs `p010_chroma` bytes
    /// in.
    deep: bool = false,
    p010: ?[*]u8 = null,
    p010_pitch: u32 = 0,
    p010_chroma: usize = 0,
    /// IDR pictures begun, for idr_pic_id.
    idr_count: u32 = 0,
    /// The chip writes the parameter sets and slice headers itself.
    own_headers: bool = false,
    /// What came out.
    received: u32 = 0,
    bytes: u64 = 0,
    key_count: u32 = 0,
    key_bytes: u64 = 0,
    key_most: u32 = 0,
    other_count: u32 = 0,
    other_bytes: u64 = 0,
    other_least: u32 = 0xFFFF_FFFF,
    other_most: u32 = 0,
    out_of_order: u32 = 0,
    last_time: u64 = 0,
    write_failed: bool = false,
    watchdog: ?*WatchdogBase = null,
};

/// The pictures made here: their layout and memory.
const Maker = struct {
    format: u32,
    gradient: bool,
    width: u32,
    height: u32,
    /// The planes, `pitch` bytes a luma (or RGB) row; NV12's second plane
    /// and I420's two after it.
    memory: [*]u8,
    bytes: usize,
    pitch: u32,
    chroma_pitch: u32,
    planes: [3]?[*]u8 = .{ null, null, null },
    /// One row of colour or of brightness, made once and copied down.
    row: [*]u8,
    row_bytes: usize,
};

// --- the pictures -----------------------------------------------------------------

/// Eight colour bars at three quarters, as red, green and blue.
const bars = [8][3]u8{
    .{ 191, 191, 191 }, .{ 191, 191, 0 }, .{ 0, 191, 191 }, .{ 0, 191, 0 },
    .{ 191, 0, 191 },   .{ 191, 0, 0 },   .{ 0, 0, 191 },   .{ 16, 16, 16 },
};

/// BT.709 at video's range: Y from 16 to 235, Cb and Cr from 16 to 240.
fn yuvOf(colour: [3]u8) [3]u8 {
    const red: i32 = colour[0];
    const green: i32 = colour[1];
    const blue: i32 = colour[2];
    const luma = 16 + ((47 * red + 157 * green + 16 * blue + 128) >> 8);
    const cb = 128 + ((-26 * red - 87 * green + 112 * blue + 128) >> 8);
    const cr = 128 + ((112 * red - 102 * green - 10 * blue + 128) >> 8);
    return .{ clampByte(luma), clampByte(cb), clampByte(cr) };
}

fn clampByte(value: i32) u8 {
    return @intCast(@max(0, @min(255, value)));
}

fn isRgb(format: u32) bool {
    return format == video.VEFMT_BGRA32 or format == video.VEFMT_RGBA32;
}

/// The memory for pictures of `width` x `height` in `format`: false
/// where there is none.
fn makerOpen(sys: *ExecBase, maker: *Maker, format: u32, gradient: bool, width: u32, height: u32) bool {
    const rgb = isRgb(format);
    const pitch = if (rgb) width * 4 else width;
    const chroma_pitch: u32 = if (format == video.VEFMT_I420) width / 2 else width;
    const luma_bytes = @as(usize, pitch) * height;
    const chroma_bytes: usize = if (rgb) 0 else if (format == video.VEFMT_I420) @as(usize, chroma_pitch) * (height / 2) * 2 else @as(usize, chroma_pitch) * (height / 2);
    const bytes = luma_bytes + chroma_bytes;
    const memory: [*]u8 = @ptrCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return false);
    const row_bytes = @as(usize, pitch);
    const row: [*]u8 = @ptrCast(sys.AllocVec(row_bytes, exec.MEMF_ANY) orelse {
        sys.FreeVec(memory);
        return false;
    });
    maker.* = .{
        .format = format,
        .gradient = gradient,
        .width = width,
        .height = height,
        .memory = memory,
        .bytes = bytes,
        .pitch = pitch,
        .chroma_pitch = chroma_pitch,
        .row = row,
        .row_bytes = row_bytes,
    };
    maker.planes[0] = memory;
    if (!rgb) maker.planes[1] = memory + luma_bytes;
    if (format == video.VEFMT_I420) maker.planes[2] = memory + luma_bytes + @as(usize, chroma_pitch) * (height / 2);
    return true;
}

fn makerClose(sys: *ExecBase, maker: *Maker) void {
    sys.FreeVec(maker.memory);
    sys.FreeVec(maker.row);
}

/// A row copied into `rows` rows of a plane, `pitch` apart.
fn copyDown(plane: [*]u8, pitch: u32, rows: u32, row: []const u8) void {
    for (0..rows) |y| @memcpy((plane + y * pitch)[0..row.len], row);
}

/// The colour of bar picture `number` at column `x`: the bars move four
/// pixels a picture.
fn barAt(maker: *const Maker, number: u32, x: u32) [3]u8 {
    const moved = (x + number * 4) % maker.width;
    return bars[moved * 8 / maker.width];
}

/// Picture `number` made.
fn makePicture(maker: *Maker, number: u32) void {
    const width = maker.width;
    const height = maker.height;
    const row = maker.row[0..maker.row_bytes];
    if (isRgb(maker.format)) {
        const red_at: usize = if (maker.format == video.VEFMT_BGRA32) 2 else 0;
        const blue_at: usize = 2 - red_at;
        const plane = maker.planes[0].?;
        for (0..height) |y| {
            // Bars are the same each row: one made and copied.
            if (!maker.gradient and y > 0) {
                @memcpy((plane + y * maker.pitch)[0..row.len], row);
                continue;
            }
            for (0..width) |x| {
                const colour: [3]u8 = if (maker.gradient) .{
                    @intCast(x * 255 / width),
                    @intCast(y * 255 / height),
                    @truncate(number * 2),
                } else barAt(maker, number, @intCast(x));
                row[x * 4 + red_at] = colour[0];
                row[x * 4 + 1] = colour[1];
                row[x * 4 + blue_at] = colour[2];
                row[x * 4 + 3] = 255;
            }
            @memcpy((plane + y * maker.pitch)[0..row.len], row);
        }
        return;
    }
    // Brightness: the same each row.
    for (0..width) |x| {
        row[x] = if (maker.gradient) @intCast(16 + x * 219 / width) else yuvOf(barAt(maker, number, @intCast(x)))[0];
    }
    copyDown(maker.planes[0].?, maker.pitch, height, row);
    // Colour: the same each row for the bars, down the picture for the
    // ramp.
    const chroma_width = width / 2;
    for (0..height / 2) |y| {
        if (!maker.gradient and y > 0) break;
        for (0..chroma_width) |x| {
            const pair: [2]u8 = if (maker.gradient) .{
                @intCast(16 + y * 2 * 224 / height),
                @intCast(16 + (number * 2) % 224),
            } else blk: {
                const yuv = yuvOf(barAt(maker, number, @intCast(x * 2)));
                break :blk .{ yuv[1], yuv[2] };
            };
            if (maker.format == video.VEFMT_I420) {
                row[x] = pair[0];
                row[chroma_width + x] = pair[1];
            } else {
                row[x * 2] = pair[0];
                row[x * 2 + 1] = pair[1];
            }
        }
        const rows: u32 = if (maker.gradient) 1 else height / 2;
        const from: u32 = @intCast(y);
        if (maker.format == video.VEFMT_I420) {
            copyDown(maker.planes[1].? + from * maker.chroma_pitch, maker.chroma_pitch, rows, row[0..chroma_width]);
            copyDown(maker.planes[2].? + from * maker.chroma_pitch, maker.chroma_pitch, rows, row[chroma_width..width]);
        } else {
            copyDown(maker.planes[1].? + from * maker.chroma_pitch, maker.chroma_pitch, rows, row[0..width]);
        }
    }
}

/// The memory for P010 pictures of the size: false where there is none.
fn deepOpen(s: *State) bool {
    s.p010_pitch = s.width * 2;
    s.p010_chroma = @as(usize, s.p010_pitch) * s.height;
    const bytes = s.p010_chroma + @as(usize, s.p010_pitch) * (s.height / 2);
    s.p010 = @ptrCast(s.sys.AllocVec(bytes, exec.MEMF_ANY) orelse return false);
    return true;
}

/// One 4:2:0 picture - NV12, or I420 where `cr` is given - of `depth`
/// bits made P010 in `s.p010`: each sample moved to the top of its 16
/// bits, I420's colour woven into pairs.
fn makeDeep(s: *State, planes: [3]?[*]const u8, pitches: [3]u32, depth: u8) void {
    const into = s.p010.?;
    const width = s.width;
    const shift: u4 = if (depth > 8) 6 else 8;
    const wide = depth > 8;
    for (0..s.height) |y| {
        const from = planes[0].? + y * pitches[0];
        const row: [*]u16 = @ptrCast(@alignCast(into + y * s.p010_pitch));
        for (0..width) |x| row[x] = sampleAt(from, x, wide) << shift;
    }
    for (0..s.height / 2) |y| {
        const row: [*]u16 = @ptrCast(@alignCast(into + s.p010_chroma + y * s.p010_pitch));
        if (planes[2]) |cr| {
            const blue = planes[1].? + y * pitches[1];
            const red = cr + y * pitches[2];
            for (0..width / 2) |x| {
                row[2 * x] = sampleAt(blue, x, wide) << shift;
                row[2 * x + 1] = sampleAt(red, x, wide) << shift;
            }
        } else {
            const pairs = planes[1].? + y * pitches[1];
            for (0..width) |x| row[x] = sampleAt(pairs, x, wide) << shift;
        }
    }
}

/// Sample `x` of a row: a byte, or 16 bits little endian.
fn sampleAt(row: [*]const u8, x: usize, wide: bool) u16 {
    if (!wide) return row[x];
    return @as(u16, row[2 * x]) | @as(u16, row[2 * x + 1]) << 8;
}

// --- the headers -------------------------------------------------------------------

/// The parameter sets for the codec: false where they cannot be written.
fn makeHeaders(s: *State) bool {
    return switch (s.codec) {
        video.VDCODEC_H265 => makeHevcHeaders(s),
        video.VDCODEC_AV1 => makeAv1Headers(s),
        else => makeH264Headers(s),
    };
}

/// The sequence and picture parameter sets made from what the encoder
/// codes to, and written as NAL units: false where they cannot be.
fn makeH264Headers(s: *State) bool {
    const info = &s.info;
    s.sps = .{
        .valid = true,
        .profile_idc = @intCast(info.profile),
        // Constrained baseline: no slice groups, no redundant pictures.
        .constraint_flags = if (info.profile == 66) 0x40 else 0,
        .level_idc = @intCast(info.level),
        .log2_max_frame_num = log2_frame_num,
        // The order the pictures are shown in is the order they come:
        // no counts in the slice headers.
        .poc_type = 2,
        .max_num_ref_frames = @intCast(@max(1, info.references)),
        .frame_mbs_only = true,
        .direct_8x8_inference = true,
        .width_mbs = info.coded_width / 16,
        .height_map_units = info.coded_height / 16,
        .crop_right = (info.coded_width - s.width) / 2,
        .crop_bottom = (info.coded_height - s.height) / 2,
        .vui_present = true,
        .timing = true,
        .num_units_in_tick = s.rate_den,
        .time_scale = 2 * s.rate_num,
        .fixed_frame_rate = true,
        .video_signal_present = s.colour,
        .colour_description_present = s.colour,
        .matrix = if (s.colour) 1 else 2,
        .colour_primaries = if (s.colour) 1 else 2,
        .transfer = if (s.colour) 1 else 2,
        .restriction = true,
        .num_reorder_frames = 0,
        .max_dec_frame_buffering = @max(1, info.references),
    };
    s.pps = .{
        .valid = true,
        .cabac = info.flags & video.VEINFO_CABAC != 0,
        .num_ref_idx_default = .{ 1, 1 },
        .init_qp = info.init_qp,
        .init_qs = 26,
        .chroma_qp_offset = .{ info.chroma_qp_offset, info.chroma_qp_offset },
        .deblocking_control = info.deblocking != 0 or info.alpha_offset != 0 or info.beta_offset != 0,
        .transform_8x8 = info.flags & video.VEINFO_TRANSFORM_8X8 != 0,
    };
    var out: videoparse.VideoBits = .{ .buffer = &s.units, .size = s.units.len };
    var rbsp: videoparse.VideoBits = .{ .buffer = &s.rbsp, .size = s.rbsp.len };
    if (s.vpb.WriteH264Sps(&rbsp, &s.sps) != videoparse.VPERR_OK) return false;
    if (s.vpb.WriteNalUnit(&out, videoparse.VPCODEC_H264, 7, 3, &s.rbsp, rbsp.bit_pos / 8, videoparse.VPNAL_START_CODE) != videoparse.VPERR_OK) return false;
    rbsp = .{ .buffer = &s.rbsp, .size = s.rbsp.len };
    if (s.vpb.WriteH264Pps(&rbsp, &s.pps, &s.sps) != videoparse.VPERR_OK) return false;
    if (s.vpb.WriteNalUnit(&out, videoparse.VPCODEC_H264, 8, 3, &s.rbsp, rbsp.bit_pos / 8, videoparse.VPNAL_START_CODE) != videoparse.VPERR_OK) return false;
    s.unit_bytes = out.bit_pos / 8;
    return true;
}

/// H.265's video, sequence and picture parameter sets made from what the
/// encoder codes to - its profile, level, size and bits, its blocks and
/// coding tools - and written as NAL units: false where they cannot be.
fn makeHevcHeaders(s: *State) bool {
    const info = &s.info;
    const profile: u8 = @intCast(info.profile);
    // general_profile_compatibility_flag[ j ]: a Main stream is Main 10's
    // too. Progressive frames.
    const compat: u32 = if (profile == 1) 0x6 else @as(u32, 1) << @intCast(profile & 31);
    const constraints = [6]u8{ 0x90, 0, 0, 0, 0, 0 };
    const buffering = @max(1, @min(info.references, 15)) + 1;
    const flags = info.flags;
    const vps = &s.hevc_vps;
    vps.* = .{
        .valid = true,
        .profile_idc = profile,
        .profile_compat = compat,
        .constraint_flags = constraints,
        .level_idc = @intCast(info.level),
        .max_dec_pic_buffering = buffering,
        .timing = true,
        .num_units_in_tick = s.rate_den,
        .time_scale = s.rate_num,
    };
    const sps = &s.hevc_sps;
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
        .conf_right = (info.coded_width - s.width) / 2,
        .conf_bottom = (info.coded_height - s.height) / 2,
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
        .num_units_in_tick = s.rate_den,
        .time_scale = s.rate_num,
        .video_signal_present = s.colour,
        .colour_description_present = s.colour,
        .matrix = if (s.colour) 1 else 2,
        .colour_primaries = if (s.colour) 1 else 2,
        .transfer = if (s.colour) 1 else 2,
    };
    const pps = &s.hevc_pps;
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
    var out: videoparse.VideoBits = .{ .buffer = &s.units, .size = s.units.len };
    const kinds = [3]u32{ hevc.HEVC_NAL_VPS, hevc.HEVC_NAL_SPS, hevc.HEVC_NAL_PPS };
    for (kinds) |kind| {
        var rbsp: videoparse.VideoBits = .{ .buffer = &s.rbsp, .size = s.rbsp.len };
        const written = switch (kind) {
            hevc.HEVC_NAL_VPS => s.vpb.WriteHevcVps(&rbsp, vps),
            hevc.HEVC_NAL_SPS => s.vpb.WriteHevcSps(&rbsp, sps),
            else => s.vpb.WriteHevcPps(&rbsp, pps),
        };
        if (written != videoparse.VPERR_OK) return false;
        if (s.vpb.WriteNalUnit(&out, videoparse.VPCODEC_HEVC, kind, 0, &s.rbsp, rbsp.bit_pos / 8, videoparse.VPNAL_START_CODE) != videoparse.VPERR_OK) return false;
    }
    s.unit_bytes = out.bit_pos / 8;
    return true;
}

/// AV1's temporal delimiter and sequence header made from what the
/// encoder codes to - its profile, level, size and bits, 64 x 64
/// superblocks and CDEF, none of the tools it does not code, no order
/// hints - and written as OBUs: false where they cannot be.
fn makeAv1Headers(s: *State) bool {
    const info = &s.info;
    const seq = &s.av1_seq;
    seq.* = .{
        .seq_profile = @intCast(info.profile),
        .timing_info_present_flag = true,
        .num_units_in_display_tick = s.rate_den,
        .time_scale = s.rate_num,
        .equal_picture_interval = true,
        .num_ticks_per_picture = 1,
        .operating_points = 1,
        .frame_width_bits = bitsFor(info.coded_width - 1),
        .frame_height_bits = bitsFor(info.coded_height - 1),
        .max_frame_width = info.coded_width,
        .max_frame_height = info.coded_height,
        .seq_force_screen_content_tools = 0,
        .enable_cdef = true,
        .bit_depth = info.bit_depth,
        .color_description_present_flag = s.colour,
        .color_primaries = if (s.colour) 1 else 2,
        .transfer_characteristics = if (s.colour) 1 else 2,
        .matrix_coefficients = if (s.colour) 1 else 2,
    };
    seq.seq_level_idx[0] = @intCast(info.level);
    var out: videoparse.VideoBits = .{ .buffer = &s.units, .size = s.units.len };
    if (s.vpb.WriteVideoDelimiter(&out, videoparse.VPCODEC_AV1, 0, 0) != videoparse.VPERR_OK) return false;
    s.delimiter_bytes = out.bit_pos / 8;
    var payload: videoparse.VideoBits = .{ .buffer = &s.rbsp, .size = s.rbsp.len };
    if (s.vpb.WriteAv1Sequence(&payload, seq) != videoparse.VPERR_OK) return false;
    if (s.vpb.WriteObu(&out, av1.OBU_SEQUENCE_HEADER, 0, 0, &s.rbsp, payload.bit_pos / 8, 0) != videoparse.VPERR_OK) return false;
    s.unit_bytes = out.bit_pos / 8;
    return true;
}

/// The bits that hold `value`, 1 at the least.
fn bitsFor(value: u32) u8 {
    if (value == 0) return 1;
    return @intCast(32 - @clz(value));
}

/// The slice NAL unit for the codec, or AV1's frame header: false where
/// it cannot be written.
fn makeSlice(s: *State, place: u32) bool {
    return switch (s.codec) {
        video.VDCODEC_H265 => makeHevcSlice(s, place),
        video.VDCODEC_AV1 => makeAv1Frame(s, place),
        else => makeH264Slice(s, place),
    };
}

/// The OBU of frame `place` of its GOP up to its tile group: the OBU's
/// header byte - a frame OBU with its size - and its uncompressed
/// header, a key frame for the first, into every reference slot, an
/// inter frame from the frame before it after, into slot 0, each shown
/// at the size it is coded at and the pictures' render size; with the
/// marks of the parts the encoder writes: false where it cannot be.
fn makeAv1Frame(s: *State, place: u32) bool {
    const key = place == 0;
    const info = &s.info;
    const frame = &s.av1_frame;
    frame.* = .{
        .frame_type = if (key) av1.KEY_FRAME else av1.INTER_FRAME,
        .frame_is_intra = key,
        .show_frame = true,
        .error_resilient_mode = key,
        // LAST_FRAME's slot, whose CDFs the encoder starts from.
        .primary_ref_frame = if (key) av1.PRIMARY_REF_NONE else 0,
        .refresh_frame_flags = if (key) 0xFF else 0x01,
        .allow_high_precision_mv = !key,
        .interpolation_filter = av1.EIGHTTAP,
        .disable_frame_end_update_cdf = false,
        .frame_width = info.coded_width,
        .frame_height = info.coded_height,
        .upscaled_width = info.coded_width,
        .render_width = s.width,
        .render_height = s.height,
        .mi_cols = 2 * ((info.coded_width + 7) >> 3),
        .mi_rows = 2 * ((info.coded_height + 7) >> 3),
        .base_q_idx = av1_header_qindex,
        .tx_mode = av1.TX_MODE_SELECT,
    };
    av1Tiles(frame);
    // obu_type OBU_FRAME, obu_has_size_field.
    s.header[0] = @intCast(av1.OBU_FRAME << 3 | 0x02);
    var bits: videoparse.VideoBits = .{ .buffer = &s.header, .size = s.header.len, .bit_pos = 8 };
    var marks: av1.Av1FrameMarks = .{};
    const primary: ?*const av1.Av1FrameHeader = if (key) null else &s.av1_last;
    if (s.vpb.WriteAv1Frame(&bits, frame, &s.av1_seq, primary, &marks) != videoparse.VPERR_OK) return false;
    s.av1_last = frame.*;
    s.marks = .{ .av1 = marks };
    s.header_bits = bits.bit_pos;
    return true;
}

/// The uniform layout of the fewest tiles a frame of 64 x 64 superblocks
/// may have (tile_info, 5.9.15) in `frame`'s fields, from its size in
/// 4 x 4 units: what its header says before the encoder writes its own.
fn av1Tiles(frame: *av1.Av1FrameHeader) void {
    const sb_cols = (frame.mi_cols + 15) >> 4;
    const sb_rows = (frame.mi_rows + 15) >> 4;
    // A tile 4096 samples across at the most, 4096 x 2304 in all.
    const cols_log2 = tileLog2(4096 >> 6, sb_cols);
    const tiles_log2 = @max(cols_log2, tileLog2((4096 * 2304) >> 12, sb_cols * sb_rows));
    frame.tile_cols_log2 = cols_log2;
    frame.tile_rows_log2 = tiles_log2 - cols_log2;
    frame.tile_cols = tileStarts(&frame.mi_col_starts, sb_cols, cols_log2, frame.mi_cols);
    frame.tile_rows = tileStarts(&frame.mi_row_starts, sb_rows, tiles_log2 - cols_log2, frame.mi_rows);
}

/// tile_log2: the least k with `size` << k at least `target`.
fn tileLog2(size: u32, target: u32) u8 {
    var k: u8 = 0;
    while ((size << @intCast(k)) < target) k += 1;
    return k;
}

/// The starts of 2^`log2` tiles of even size over `count` superblocks,
/// in 4 x 4 units, `mi_end` after the last: how many tiles they are.
fn tileStarts(starts: []u32, count: u32, log2: u8, mi_end: u32) u32 {
    const size = (count + (@as(u32, 1) << @intCast(log2)) - 1) >> @intCast(log2);
    var tiles: u32 = 0;
    var start: u32 = 0;
    while (start < count) : (start += size) {
        starts[tiles] = start << 4;
        tiles += 1;
    }
    starts[tiles] = mi_end;
    return tiles;
}

/// The H.265 slice segment NAL unit of picture `place` of its GOP, up to
/// its data and with its byte_alignment( ) - an IDR picture for the
/// first, a P picture referring to the one before it after - with the
/// marks of the fields the encoder fills in: false where it cannot be.
fn makeHevcSlice(s: *State, place: u32) bool {
    const key = place == 0;
    const pps = &s.hevc_pps;
    const sao = s.info.flags & video.VEINFO_SAO != 0;
    const slice = &s.hevc_slice;
    slice.* = .{
        .nal_type = @intCast(if (key) hevc.HEVC_NAL_IDR_N_LP else hevc.HEVC_NAL_TRAIL_R),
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
        .qp = s.info.init_qp,
    };
    if (!key) {
        slice.st_rps = .{ .num_negative = 1, .used_s0 = 1 };
        slice.st_rps.delta_s0[0] = -1;
    }
    // nal_unit_type, nuh_layer_id 0, nuh_temporal_id_plus1 1.
    s.header[0] = slice.nal_type << 1;
    s.header[1] = 1;
    var bits: videoparse.VideoBits = .{ .buffer = &s.header, .size = s.header.len, .bit_pos = 16 };
    var marks: hevc.HevcSliceMarks = .{};
    if (s.vpb.WriteHevcSlice(&bits, slice, &s.hevc_sps, pps, &marks) != videoparse.VPERR_OK) return false;
    s.marks = .{ .hevc = marks };
    s.header_bits = bits.bit_pos;
    return true;
}

/// The slice NAL unit of picture `place` of its GOP, up to its data -
/// an IDR picture for the first, a P picture after - with the marks of
/// the two fields the encoder fills in: false where it cannot be.
fn makeH264Slice(s: *State, place: u32) bool {
    const key = place == 0;
    if (key) s.idr_count +%= 1;
    const info = &s.info;
    s.slice = .{
        .nal_kind = if (key) 5 else 1,
        .nal_ref_idc = if (key) 3 else 2,
        .idr = key,
        .kind = if (key) .i else .p,
        .num_ref_idx = .{ 1, 1 },
        .cabac_init_idc = @intCast(info.cabac_init_idc),
        .disable_deblocking = @intCast(info.deblocking),
        .alpha_offset = @intCast(info.alpha_offset),
        .beta_offset = @intCast(info.beta_offset),
        .frame_num = place % (1 << log2_frame_num),
        .idr_pic_id = (s.idr_count -% 1) & 1,
        .qp = info.init_qp,
    };
    s.header[0] = (s.slice.nal_ref_idc << 5) | s.slice.nal_kind;
    var bits: videoparse.VideoBits = .{ .buffer = &s.header, .size = s.header.len, .bit_pos = 8 };
    var marks: h264.H264SliceMarks = .{};
    if (s.vpb.WriteH264Slice(&bits, &s.slice, &s.sps, &s.pps, &marks) != videoparse.VPERR_OK) return false;
    s.marks = .{ .h264 = marks };
    s.header_bits = bits.bit_pos;
    return true;
}

// --- the packets -------------------------------------------------------------------

/// A packet written into TO, counted, and given back.
fn take(s: *State, packet: *video.VideoEncPacket) void {
    const dl = s.dl;
    if (packet.number != s.received or (s.received > 0 and packet.time <= s.last_time)) {
        if (s.out_of_order < 4) {
            _ = Printf(dl, "packet %u: number %u, time %lu after %lu\n", .{ s.received, packet.number, packet.time, s.last_time });
        }
        s.out_of_order += 1;
    }
    const key = packet.flags & video.VEPKT_KEY != 0;
    if (s.received < listed_packets) {
        _ = Printf(dl, "packet %u: %u bytes coded, %u in all%s\n", .{ packet.number, packet.coded, packet.length, if (key) " (key)" else "" });
    }
    if (key) {
        s.key_count += 1;
        s.key_bytes += packet.coded;
        s.key_most = @max(s.key_most, packet.coded);
    } else {
        s.other_count += 1;
        s.other_bytes += packet.coded;
        s.other_least = @min(s.other_least, packet.coded);
        s.other_most = @max(s.other_most, packet.coded);
    }
    if (!s.write_failed) {
        const length: isize = @intCast(packet.length);
        if (dl.Write(s.file, packet.data.?, length) != length) s.write_failed = true;
    }
    s.bytes += packet.length;
    s.last_time = packet.time;
    s.received += 1;
    s.vb.ReleaseVideoPacket(s.encoder.?, packet);
}

/// Every packet there is taken: VDERR_NEED_DATA once none is ready, or
/// what stopped it.
fn takeReady(s: *State) u32 {
    var packet: video.VideoEncPacket = .{};
    while (true) {
        const got = s.vb.ReceiveVideoPacket(s.encoder.?, &packet);
        if (got != video.VDERR_OK) return got;
        take(s, &packet);
    }
}

/// One picture fed, packets taken while the encoder is full: VDERR_OK
/// or what stopped it.
fn feed(s: *State, picture: *const video.VideoEncPicture) u32 {
    while (true) {
        const fed = s.vb.FeedVideoEncoder(s.encoder.?, picture);
        if (fed != video.VDERR_FULL) return fed;
        var packet: video.VideoEncPacket = .{};
        const got = s.vb.ReceiveVideoPacket(s.encoder.?, &packet);
        if (got == video.VDERR_OK) {
            take(s, &packet);
        } else if (got != video.VDERR_NEED_DATA) return got;
    }
}

/// A picture of `planes` and `pitches` - number `number`, its samples
/// `depth` bits - fed with its headers, or alone to a chip that writes
/// its own: VDERR_OK or what stopped it. Where the pictures go in as
/// P010 it is made so first.
fn encodePicture(s: *State, given_planes: [3]?[*]const u8, given_pitches: [3]u32, depth: u8, number: u32) u32 {
    var planes = given_planes;
    var pitches = given_pitches;
    if (s.deep) {
        makeDeep(s, given_planes, given_pitches, depth);
        planes = .{ s.p010.?, s.p010.? + s.p010_chroma, null };
        pitches = .{ s.p010_pitch, s.p010_pitch, 0 };
    }
    const place = number % s.info.gop;
    const key = place == 0;
    if (s.own_headers) {
        // The chip's own count of pictures decides its key pictures.
        const alone: video.VideoEncPicture = .{
            .planes = planes,
            .pitches = pitches,
            .time = @as(u64, number) * 1_000_000 * s.rate_den / s.rate_num,
        };
        if (s.watchdog) |wb| wb.FeedWatchdog();
        const fed = feed(s, &alone);
        if (fed != video.VDERR_OK) return fed;
        const got = takeReady(s);
        return if (got == video.VDERR_NEED_DATA) video.VDERR_OK else got;
    }
    if (!makeSlice(s, place)) return video.VDERR_UNSUPPORTED;
    // The parameter sets in front of a key picture; AV1's temporal
    // delimiter in front of every frame, its sequence header too in front
    // of a key frame.
    const unit_bytes = if (key) s.unit_bytes else s.delimiter_bytes;
    const picture: video.VideoEncPicture = .{
        .planes = planes,
        .pitches = pitches,
        .time = @as(u64, number) * 1_000_000 * s.rate_den / s.rate_num,
        .kind = if (key) video.VEPIC_KEY else video.VEPIC_NOT_KEY,
        .units = if (unit_bytes != 0) &s.units else null,
        .unit_bytes = unit_bytes,
        .slice = &s.header,
        .slice_bits = s.header_bits,
        .marks = s.marks,
    };
    if (s.watchdog) |wb| wb.FeedWatchdog();
    const fed = feed(s, &picture);
    if (fed != video.VDERR_OK) return fed;
    const got = takeReady(s);
    return if (got == video.VDERR_NEED_DATA) video.VDERR_OK else got;
}

/// The rest of the packets, once every picture was fed.
fn finish(s: *State) u32 {
    s.vb.FlushVideoEncoder(s.encoder.?);
    const got = takeReady(s);
    return if (got == video.VDERR_NEED_DATA) video.VDERR_OK else got;
}

fn errorName(code: u32) [*:0]const u8 {
    return switch (code) {
        video.VDERR_OK => "ok",
        video.VDERR_NEED_DATA => "needs data",
        video.VDERR_END => "ended",
        video.VDERR_FULL => "full",
        video.VDERR_CORRUPT => "refused, or the chip stopped",
        video.VDERR_NO_ENGINE => "no encoder (or no firmware in DEVS:firmware/, or too old a one)",
        video.VDERR_UNSUPPORTED => "not supported",
        video.VDERR_NO_MEMORY => "no memory",
        video.VDERR_BUSY => "every encoder in use",
        else => "?",
    };
}

fn formatName(format: u32) [*:0]const u8 {
    return switch (format) {
        video.VEFMT_I420 => "I420",
        video.VEFMT_BGRA32 => "BGRA",
        video.VEFMT_RGBA32 => "RGBA",
        video.VEFMT_P010 => "P010",
        else => "NV12",
    };
}

fn codecName(codec: u32) [*:0]const u8 {
    return switch (codec) {
        video.VDCODEC_H265 => "H.265",
        video.VDCODEC_AV1 => "AV1",
        else => "H.264",
    };
}

/// Whether `name` is `word`, the letters' case aside.
fn sameWord(name: [*:0]const u8, word: []const u8) bool {
    for (word, 0..) |letter, n| {
        if (lower(name[n]) != letter) return false;
    }
    return name[word.len] == 0;
}

/// The VDCODEC_* CODEC names, or 0 for none.
fn codecOf(name: [*:0]const u8) u32 {
    if (sameWord(name, "h264") or sameWord(name, "avc")) return video.VDCODEC_H264;
    if (sameWord(name, "h265") or sameWord(name, "hevc")) return video.VDCODEC_H265;
    if (sameWord(name, "av1")) return video.VDCODEC_AV1;
    return 0;
}

fn lower(letter: u8) u8 {
    return if (letter >= 'A' and letter <= 'Z') letter + 32 else letter;
}

/// The VEFMT_* FORMAT names, or 0 for none.
fn formatOf(name: [*:0]const u8) u32 {
    const names = [_]struct { []const u8, u32 }{
        .{ "nv12", video.VEFMT_NV12 },   .{ "i420", video.VEFMT_I420 },
        .{ "bgra", video.VEFMT_BGRA32 }, .{ "rgba", video.VEFMT_RGBA32 },
        .{ "p010", video.VEFMT_P010 },
    };
    for (names) |entry| {
        if (sameWord(name, entry[0])) return entry[1];
    }
    return 0;
}

fn argNumber(argv: []const usize, at: usize, otherwise: u32) u32 {
    if (argv[at] == 0) return otherwise;
    return @intCast(@max(0, @as(*const i32, @ptrFromInt(argv[at])).*));
}

fn stopAsked(sys: *ExecBase) bool {
    return sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0;
}

// --- the run -----------------------------------------------------------------------

/// The pictures fed - made here, or a film's through `film` - and what
/// came out said.
fn run(s: *State, maker: ?*Maker, film: ?Film, frames: u32) i32 {
    const sys = s.sys;
    const dl = s.dl;
    var fed: u32 = 0;
    var making_us: u64 = 0;
    var failure: u32 = video.VDERR_OK;
    var stopped = false;
    const started = sys.UptimeUs();
    while (fed < frames) : (fed += 1) {
        if (stopAsked(sys)) {
            stopped = true;
            break;
        }
        if (maker) |pictures| {
            const made = sys.UptimeUs();
            makePicture(pictures, fed);
            making_us += sys.UptimeUs() - made;
            const pitches = [3]u32{ pictures.pitch, pictures.chroma_pitch, pictures.chroma_pitch };
            failure = encodePicture(s, .{ pictures.planes[0], pictures.planes[1], pictures.planes[2] }, pitches, 8, fed);
        } else {
            const source = film.?;
            var frame: videocodec.VideoFrame = .{};
            const made = sys.UptimeUs();
            const got = source.vcb.DecodeVideoFrame(source.stream, &frame);
            making_us += sys.UptimeUs() - made;
            if (got == videocodec.VCERR_END) break;
            if (got != videocodec.VCERR_OK) {
                _ = Printf(dl, "the film: %s\n", .{source.vcb.VideoErrorText(got)});
                break;
            }
            const yuv = &frame.picture;
            const planes = [3]?[*]const u8{ yuv.y, yuv.cb, if (yuv.layout == rtg.RTGYUV_I420) yuv.cr else null };
            failure = encodePicture(s, planes, .{ yuv.y_pitch, yuv.c_pitch, yuv.c_pitch }, yuv.depth, fed);
            source.vcb.ReleaseVideoFrame(source.stream, &frame);
        }
        if (failure != video.VDERR_OK) break;
    }
    if (failure == video.VDERR_OK) failure = finish(s);
    const took = sys.UptimeUs() - started;
    const coding = took -| making_us;

    _ = Printf(dl, "%u pictures fed, %u packets, %lu bytes in %lu ms", .{ fed, s.received, s.bytes, took / 1000 });
    if (coding > 0 and s.received > 0) {
        const per_100s = @as(u64, s.received) * 100_000_000 / coding;
        _ = Printf(dl, ": %lu.%02lu pictures a second (%lu ms making them)", .{ per_100s / 100, per_100s % 100, making_us / 1000 });
    }
    _ = Printf(dl, "\n", .{});
    if (s.received > 0) {
        const kbits = s.bytes * 8 * s.rate_num / (@as(u64, s.received) * s.rate_den) / 1000;
        _ = Printf(dl, "%lu kbit/s at %u/%u pictures a second\n", .{ kbits, s.rate_num, s.rate_den });
    }
    if (s.key_count > 0) {
        _ = Printf(dl, "%u key pictures: %lu bytes each, %u at the most\n", .{ s.key_count, s.key_bytes / s.key_count, s.key_most });
    }
    if (s.other_count > 0) {
        _ = Printf(dl, "%u others: %lu bytes each, %u to %u\n", .{ s.other_count, s.other_bytes / s.other_count, s.other_least, s.other_most });
    }
    if (s.out_of_order > 0) _ = Printf(dl, "%u packets out of order\n", .{s.out_of_order});
    if (s.write_failed) _ = Printf(dl, "the file could not be written whole\n", .{});
    if (stopped) _ = Printf(dl, "stopped before the end\n", .{});
    if (failure != video.VDERR_OK) {
        _ = Printf(dl, "stopped: %s\n", .{errorName(failure)});
        return dos.RETURN_ERROR;
    }
    if (s.write_failed) return dos.RETURN_ERROR;
    return if (s.out_of_order == 0) dos.RETURN_OK else dos.RETURN_WARN;
}

/// A film the pictures come from.
const Film = struct {
    vcb: *VideoCodecBase,
    stream: *videocodec.VideoStream,
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const to: [*:0]const u8 = @ptrFromInt(argv[arg_to]);

    var codec: u32 = video.VDCODEC_H264;
    if (argv[arg_codec] != 0) {
        codec = codecOf(@ptrFromInt(argv[arg_codec]));
        if (codec == 0) {
            _ = Printf(dl, "CODEC is H264, H265 or AV1\n", .{});
            return dos.RETURN_ERROR;
        }
    }
    const found = sys.OpenResource(video.VIDEONAME) orelse {
        _ = Printf(dl, "No %s on this machine: no encoder\n", .{video.VIDEONAME});
        return dos.RETURN_WARN;
    };
    const vb: *VideoBase = @ptrCast(found);
    var limits: video.VideoEncLimits = .{};
    if (vb.VideoEncCodecs(codec, &limits) & codec == 0) {
        _ = Printf(dl, "No %s encoder on this machine's video block\n", .{codecName(codec)});
        return dos.RETURN_WARN;
    }
    _ = Printf(dl, "%s encoder: %u x %u to %u x %u, in steps of %u x %u\n", .{
        codecName(codec),    limits.least_width, limits.least_height, limits.most_width, limits.most_height, limits.align_width,
        limits.align_height,
    });

    const vp_lib = sys.OpenLibrary(videoparse.VIDEOPARSENAME, 1) orelse {
        _ = Printf(dl, "No %s\n", .{videoparse.VIDEOPARSENAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(vp_lib);
    if (vp_lib.revision < writing_revision) {
        _ = Printf(dl, "%s 1.%u writes no headers; 1.%u does\n", .{ videoparse.VIDEOPARSENAME, @as(u32, vp_lib.revision), @as(u32, writing_revision) });
        return dos.RETURN_FAIL;
    }

    const memory = sys.AllocVec(@sizeOf(State), exec.MEMF_ANY) orelse {
        _ = Printf(dl, "No memory\n", .{});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const s: *State = @ptrCast(@alignCast(memory));
    s.* = .{ .sys = sys, .dl = dl, .vb = vb, .vpb = @ptrCast(vp_lib), .codec = codec };
    defer if (s.p010) |deep| sys.FreeVec(deep);

    var params: video.VideoEncParams = .{
        .codec = codec,
        .format = video.VEFMT_NV12,
        .qp_i = argNumber(&argv, arg_qp, 0),
        .qp_p = argNumber(&argv, arg_qp, 0),
        .gop = argNumber(&argv, arg_gop, 0),
        .profile = argNumber(&argv, arg_profile, 0),
        .level = argNumber(&argv, arg_level, 0),
        .preset = argNumber(&argv, arg_preset, video.VEPRESET_SPEED),
    };
    const kbits = argNumber(&argv, arg_bitrate, 0);
    if (kbits != 0) {
        params.rate_control = if (argv[arg_cbr] != 0) video.VERC_CBR else video.VERC_ABR;
        params.bit_rate = kbits *| 1000;
    }
    var frames = argNumber(&argv, arg_frames, 300);

    // The pictures: a film's, or made here.
    var vc_lib: ?*exec.Library = null;
    var film: ?Film = null;
    var maker: Maker = undefined;
    var making = false;
    defer {
        if (film) |source| source.vcb.CloseVideoStream(source.stream);
        if (vc_lib) |opened| sys.CloseLibrary(opened);
        if (making) makerClose(sys, &maker);
    }
    if (argv[arg_from] != 0) {
        const name: [*:0]const u8 = @ptrFromInt(argv[arg_from]);
        vc_lib = sys.OpenLibrary(videocodec.VIDEOCODECNAME, 1) orelse {
            _ = Printf(dl, "No %s\n", .{videocodec.VIDEOCODECNAME});
            return dos.RETURN_FAIL;
        };
        const vcb: *VideoCodecBase = @ptrCast(vc_lib.?);
        var err: i32 = 0;
        const stream = vcb.OpenVideoStream(&[_]TagItem{
            .{ .tag = videocodec.VCA_Name, .data = @intFromPtr(name) },
            .{ .tag = videocodec.VCA_Sound, .data = 0 },
            .{},
        }, &err) orelse {
            _ = Printf(dl, "%s: %s\n", .{ name, vcb.VideoErrorText(err) });
            return dos.RETURN_ERROR;
        };
        film = .{ .vcb = vcb, .stream = stream };
        var info: videocodec.VideoStreamInfo = .{};
        vcb.GetVideoStreamInfo(stream, &info);
        // The film's frames as they come out decide the format: a first
        // one decoded and looked at, then the film started over.
        var frame: videocodec.VideoFrame = .{};
        const got = vcb.DecodeVideoFrame(stream, &frame);
        if (got != videocodec.VCERR_OK) {
            _ = Printf(dl, "%s: %s\n", .{ name, vcb.VideoErrorText(got) });
            return dos.RETURN_ERROR;
        }
        const layout = frame.picture.layout;
        const depth = frame.picture.depth;
        s.width = frame.width & ~@as(u32, 1);
        s.height = frame.height & ~@as(u32, 1);
        s.colour = frame.picture.matrix == rtg.RTGYUV_BT709 and frame.picture.range == rtg.RTGYUV_LIMITED and frame.picture.transfer == rtg.RTGYUV_SDR;
        vcb.ReleaseVideoFrame(stream, &frame);
        const asked_deep = argv[arg_format] != 0 and formatOf(@ptrFromInt(argv[arg_format])) == video.VEFMT_P010;
        if (depth != 8 and depth != 10) {
            _ = Printf(dl, "%s: %u-bit pictures; the encoder takes 8 or 10\n", .{ name, @as(u32, depth) });
            return dos.RETURN_ERROR;
        }
        _ = vcb.SeekVideo(stream, 0);
        params.format = if (layout == rtg.RTGYUV_I420) video.VEFMT_I420 else video.VEFMT_NV12;
        // 10-bit pictures, and 8-bit ones asked for so, go in as P010.
        if (depth == 10 or asked_deep) {
            params.format = video.VEFMT_P010;
            s.deep = true;
        }
        if (info.rate_num != 0 and info.rate_den != 0) {
            s.rate_num = info.rate_num;
            s.rate_den = info.rate_den;
        } else {
            s.rate_num = 25;
            s.rate_den = 1;
        }
        _ = Printf(dl, "%s: %u x %u, %u/%u pictures a second, %u pictures\n", .{ name, s.width, s.height, s.rate_num, s.rate_den, info.frames });
        if (argv[arg_frames] == 0 and info.frames != 0) frames = info.frames;
        if (argv[arg_frames] == 0 and info.frames == 0) frames = 0xFFFF_FFFF;
    } else {
        s.width = argNumber(&argv, arg_width, 1280) & ~@as(u32, 1);
        s.height = argNumber(&argv, arg_height, 720) & ~@as(u32, 1);
        s.rate_num = @max(1, argNumber(&argv, arg_rate, 30));
        s.rate_den = 1;
        if (argv[arg_format] != 0) {
            params.format = formatOf(@ptrFromInt(argv[arg_format]));
            if (params.format == 0) {
                _ = Printf(dl, "FORMAT is NV12, I420, BGRA, RGBA or P010\n", .{});
                return dos.RETURN_ERROR;
            }
        }
        // P010 pictures are made as NV12, then moved to 16 bits.
        s.deep = params.format == video.VEFMT_P010;
        const made_format = if (s.deep) video.VEFMT_NV12 else params.format;
        if (s.width == 0 or s.height == 0 or !makerOpen(sys, &maker, made_format, argv[arg_gradient] != 0, s.width, s.height)) {
            _ = Printf(dl, "No memory for %u x %u pictures\n", .{ s.width, s.height });
            return dos.RETURN_FAIL;
        }
        making = true;
    }
    params.width = s.width;
    params.height = s.height;
    params.rate_num = s.rate_num;
    params.rate_den = s.rate_den;
    if (s.deep and !deepOpen(s)) {
        _ = Printf(dl, "No memory for %u x %u P010 pictures\n", .{ s.width, s.height });
        return dos.RETURN_FAIL;
    }

    if (argv[arg_watchdog] != 0) {
        const millis: u32 = @max(1, argNumber(&argv, arg_watchdog, 1));
        const wb: *WatchdogBase = @ptrCast(sys.OpenResource(watchdog.WATCHDOGNAME) orelse {
            _ = Printf(dl, "No %s\n", .{watchdog.WATCHDOGNAME});
            return dos.RETURN_FAIL;
        });
        if (!wb.ArmWatchdog(millis, watchdog.WATCHDOG_RESET_SYSTEM)) {
            _ = Printf(dl, "The watchdog refuses %u ms\n", .{millis});
            return dos.RETURN_FAIL;
        }
        _ = Printf(dl, "Watchdog armed: %u ms\n", .{millis});
        s.watchdog = wb;
    }
    defer if (s.watchdog) |wb| wb.DisarmWatchdog();

    var err: u32 = 0;
    const opened = sys.UptimeUs();
    s.encoder = vb.OpenVideoEncoder(&params, &err) orelse {
        _ = Printf(dl, "OpenVideoEncoder (%u x %u, %s): %s\n", .{ s.width, s.height, formatName(params.format), errorName(err) });
        return dos.RETURN_FAIL;
    };
    defer vb.CloseVideoEncoder(s.encoder);
    _ = Printf(dl, "opened in %lu us\n", .{sys.UptimeUs() - opened});
    if (vb.GetVideoEncoderInfo(s.encoder.?, &s.info) != video.VDERR_OK or s.info.gop == 0) {
        _ = Printf(dl, "GetVideoEncoderInfo answers nothing\n", .{});
        return dos.RETURN_FAIL;
    }
    const info = &s.info;
    const coding: [*:0]const u8 = switch (codec) {
        video.VDCODEC_H265 => if (info.flags & video.VEINFO_SAO != 0) "SAO" else "no SAO",
        video.VDCODEC_AV1 => "CDEF",
        else => if (info.flags & video.VEINFO_CABAC != 0) "CABAC" else "CAVLC",
    };
    _ = Printf(dl, "%u x %u (coded %u x %u), %s, %s profile %u, level %u, %u bits, %s, a key picture every %u, %u bytes a packet at the most\n", .{
        s.width,                   s.height,         info.coded_width, info.coded_height,
        formatName(params.format), codecName(codec), info.profile,     info.level,
        @as(u32, info.bit_depth),  coding,           info.gop,         info.largest_packet,
    });
    s.own_headers = info.flags & video.VEINFO_OWN_HEADERS != 0;
    if (s.own_headers) {
        _ = Printf(dl, "The encoder writes its own headers\n", .{});
    } else if (!makeHeaders(s)) {
        _ = Printf(dl, "The parameter sets cannot be written\n", .{});
        return dos.RETURN_FAIL;
    }

    s.file = dl.Open(to, dos.MODE_NEWFILE) orelse {
        _ = Printf(dl, "%s: cannot be written\n", .{to});
        return dos.RETURN_ERROR;
    };
    defer _ = dl.Close(s.file);
    const result = run(s, if (making) &maker else null, film, frames);
    _ = Printf(dl, "%s: %lu bytes of %s\n", .{ to, s.bytes, codecName(codec) });
    return result;
}
