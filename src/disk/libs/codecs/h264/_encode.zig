// SPDX-License-Identifier: MIT
//! h264.vcodec's encoder: frames in, H.264 packets out, through the
//! encoder built in as `h264core` (encode/encoder.zig), which weighs its
//! choices with videoencode.library, and the header writers of
//! videoparse.library.
//!
//! **Opened**, the module's settings (`VEncParams`) become the encoder's
//! options: a constant QP, a quality made a QP, or an average bit rate
//! with its buffer; a key picture where the scene changes and at least
//! every `key_interval` pictures, ten seconds' worth by default and at
//! most 250. Frames at times of their own (`VENCF_FRAME_TIMES`) - a
//! screen recorded only when it changed - have the bit rate spent by the
//! time between them and a key picture once that many pictures' time at
//! the rate has passed, however few came; the stream says its rate is
//! not fixed.
//!
//! **The profile** (`profileOf`) is coded as it is asked for: 66 as
//! Constrained Baseline - CAVLC, 4x4 transforms -, 77 as Main - CABAC -,
//! 100 as High - CABAC, and 8x8 transforms and Intra_8x8 besides. 0, the
//! module's choice, is High: its films are the smallest - on two film
//! clips some 12% smaller than Baseline's for the same picture and 1 to
//! 6% smaller than Main's - and every decoder made to play films takes
//! it. The profiles whose decoders take High's streams - High 10, High
//! 4:2:2 and High 4:4:4 Predictive (110, 122, 244) - are coded as High.
//! Extended (88) is coded as Constrained Baseline, the one of the three
//! it contains: it has every tool of Baseline but not CABAC, and its
//! decoders take Baseline's streams. CAVLC 4:4:4 Intra (44), whose
//! decoders take its own streams alone - intra pictures, nothing
//! predicted from another -, and the profile numbers of other formats
//! are refused.
//!
//! **The preset** is the encoder's speed one to one (encode/encoder.zig,
//! `presets`): how far and how finely the motion search looks, which
//! partitions it tries, which intra predictions it weighs in P pictures.
//! FASTEST is for recording as it happens - whole samples alone, a P
//! picture's intra macroblocks Intra_16x16 and its inter ones' residual
//! in 4x4 transforms -: some 45% more bits than MEDIUM in High for twice
//! its speed. FAST some 5% more for a third again its speed; SLOWEST
//! some 1% fewer for two thirds to three quarters of it.
//!
//! **The cores** are lanes the encoder analyses its macroblocks on
//! (`Encoder.useCores`): the caller's, and a worker task on each other
//! core (`module.Team`), a step below the caller's priority - `cores` of
//! them in all, as many as the machine runs where it says 0 or more than
//! there are. The stream is the same on one core as on many; the workers
//! sleep between frames and end with the encoder. Where the lanes' memory
//! cannot be had the encoder is refused (VCERR_NOMEMORY): it may then not
//! have kept even the caller's lane.
//!
//! The encoder says what the stream is - its profile, its level, its size
//! and cropping - and the sequence written is that with a VUI added: the
//! rate as its timing (two ticks a frame, the rate fixed unless the
//! frames come at times of their own), what the
//! numbers mean - BT.709 at 720 rows and more, BT.601 below, unless the
//! settings say - and the bitstream restriction that says no picture
//! waits for a later one. The sequence and picture parameter sets are
//! written by `WriteH264Sps` and `WriteH264Pps`, made units in Annex B
//! by `WriteNalUnit`, and the avcC is made of them (`WriteVideoConfig`)
//! for the container; they go in no packet.
//!
//! **A frame sent** is coded at once: the encoder takes it and decides
//! how it is coded (`begin`), the slice header is written in front by
//! `WriteH264Slice`, the encoder codes the slice data after it in the
//! same buffer (`encode`), and the RBSP is made a unit after its length
//! in four bytes (`WriteNalUnit` with VPNAL_LENGTH) - a packet as an MP4
//! holds it, waiting until it is taken. Its times are the frame's, its
//! length a frame's at the rate; an IDR picture's is a key packet. The
//! encoder holds no picture back, so a frame's packet is out before the
//! next frame goes in, and the end of the film sends nothing more.
//!
//! The memory is the module's base's exec's, made when the encoder is: the
//! encoder's own (`Memory`, as the decoder's), the buffer a slice is coded
//! into - as large as the encoder says a slice can be - and the packet's,
//! made larger whenever a unit needs it.

const sdk = @import("sdk");
const exec = sdk.exec;
const media = sdk.media;
const vc = sdk.videocodec;
const vcodec = sdk.vcodec;
const vp = sdk.videoparse;
const ve = sdk.videoencode;
const ExecBase = sdk.interface.exec.ExecBase;
const VideoParseBase = sdk.interface.videoparse.VideoParseBase;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const h264 = @import("h264core");
const module = @import("../module.zig");
const Base = module.Base;
const Memory = @import("_h264.zig").Memory;

/// The workers on the other cores.
const Team = module.Team(h264.Cores);

/// videoparse.library's first revision that writes headers.
const writing_revision = 5;

/// The parameter sets as units in Annex B, and the avcC made of them: an
/// SPS with its VUI and a PPS take less than a hundred bytes.
const headers_room = 512;
const config_room = headers_room + 32;

/// The most pictures between key pictures, and the seconds' worth taken
/// when the settings leave it to the module.
const most_interval = 250;
const interval_seconds = 10;

/// A packet's first room, grown when a unit needs more.
const first_packet_room = 64 * 1024;

const Encoder = struct {
    sys: *ExecBase,
    vpb: *VideoParseBase,
    veb: *VideoEncodeBase,
    core: *h264.Encoder,
    width: u32,
    height: u32,
    /// A frame's length at the rate, in microseconds.
    frame_us: u32,
    /// The sequence as it is written: the encoder's, with the VUI.
    sps: vp.h264.H264Sps = .{},
    /// The slice's RBSP, coded: as large as `mostBytes` says.
    rbsp: [*]u8,
    rbsp_room: usize,
    /// The packet a unit is made in.
    unit: ?[*]u8 = null,
    unit_room: usize = 0,
    /// The parameter sets in Annex B, and the avcC.
    headers: [headers_room]u8 = undefined,
    config: [config_room]u8 = undefined,
    config_size: u32 = 0,
    /// What the stream says its numbers mean (H.273).
    matrix: u8 = 2,
    transfer: u8 = 2,
    primaries: u8 = 2,
    range: u8 = 0,
    /// A packet coded and not yet taken.
    waiting: bool = false,
    packet: media.MediaPacket = .{},
    /// The end of the film was sent.
    ended: bool = false,
    /// Packets handed out.
    count: u32 = 0,
    /// The workers on the other cores, none on one.
    team: Team = .{},
};

fn of(encoder: *vcodec.VCodecEncoder) *Encoder {
    return @ptrCast(@alignCast(encoder));
}

/// The encoder made, for H.264, and the stream's headers written.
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

/// The profile a stream is coded in for `profile`, as `VEncParams` has
/// it: one the profile contains, whose streams its decoders take; High
/// for the module's choice (0). Null for a profile none of the three is
/// in (CAVLC 4:4:4 Intra's, another format's).
fn profileOf(profile: u32) ?h264.EncoderProfile {
    return switch (profile) {
        66, 88 => .baseline,
        77 => .main,
        0, 100, 110, 122, 244 => .high,
        else => null,
    };
}

/// The levels there are (table A-1).
fn levelKnown(level: u32) bool {
    return switch (level) {
        0, 9, 10, 11, 12, 13, 20, 21, 22, 30, 31, 32, 40, 41, 42, 50, 51, 52, 60, 61, 62 => true,
        else => false,
    };
}

/// The encoder's options for the settings: null for a setting it does
/// not take.
fn optionsOf(params: *const vcodec.VEncParams) ?h264.EncoderOptions {
    if (params.preset > vcodec.VENC_PRESET_SLOWEST) return null;
    var options: h264.EncoderOptions = .{
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .profile = profileOf(params.profile) orelse return null,
        .speed = @intCast(params.preset),
    };
    if (params.rate_num == 0 or params.rate_den == 0 or params.rate_num > 0x7FFF_FFFF) return null;
    const seconds = @as(u64, interval_seconds) * params.rate_num / params.rate_den;
    options.gop = if (params.key_interval != 0) params.key_interval else @intCast(@max(1, @min(seconds, most_interval)));
    options.frame_times = params.flags & vcodec.VENCF_FRAME_TIMES != 0;
    switch (params.rate_control) {
        vcodec.VENC_RATE_QP => {
            if (params.qp > 51) return null;
            options.qp = @intCast(params.qp);
        },
        vcodec.VENC_RATE_QUALITY => {
            if (params.quality == 0 or params.quality > 100) return null;
            // 100 is QP 12, 1 is QP 51: a step of the quality is some
            // 0.4 of a QP's.
            options.qp = @intCast(51 - (params.quality * 39 + 50) / 100);
        },
        vcodec.VENC_RATE_AVERAGE => {
            if (params.bit_rate == 0) return null;
            options.rate_control = .average;
            options.bit_rate = params.bit_rate;
            options.buffer_bits = params.buffer_bits;
            // A buffer of a few pictures - a quarter of a second or less -
            // is met row by row.
            const buffer: u64 = if (params.buffer_bits != 0) params.buffer_bits else params.bit_rate;
            options.row_qp = buffer * 4 <= params.bit_rate;
        },
        else => return null,
    }
    return options;
}

fn open(sys: *ExecBase, params: *const vcodec.VEncParams, code: *i32) ?*vcodec.VCodecEncoder {
    if (params.codec != vc.VCODEC_H264) return failed(code, vc.VCERR_NOCODEC);
    if (!levelKnown(params.level)) return failed(code, vc.VCERR_UNSUPPORTED);
    var options = optionsOf(params) orelse return failed(code, vc.VCERR_UNSUPPORTED);
    const lib = sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse return failed(code, vc.VCERR_NOCODEC);
    if (lib.revision < writing_revision and lib.version == 1) {
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOCODEC);
    }
    const vpb: *VideoParseBase = @ptrCast(lib);
    const encode_lib = sys.OpenLibrary(ve.VIDEOENCODENAME, 1) orelse {
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOCODEC);
    };
    const veb: *VideoEncodeBase = @ptrCast(encode_lib);
    options.veb = veb;
    const env: h264.Env = .{ .ctx = @ptrCast(sys), .alloc = Memory.alloc, .free = Memory.free };
    const core = h264.Encoder.create(env, options) catch |failure| {
        sys.CloseLibrary(encode_lib);
        sys.CloseLibrary(lib);
        return failed(code, if (failure == error.NoMemory) vc.VCERR_NOMEMORY else vc.VCERR_UNSUPPORTED);
    };
    const memory = sys.AllocVec(@sizeOf(Encoder), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        core.destroy();
        sys.CloseLibrary(encode_lib);
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOMEMORY);
    };
    const rbsp_room = core.mostBytes();
    const rbsp = sys.AllocVec(rbsp_room, exec.MEMF_ANY) orelse {
        sys.FreeVec(memory);
        core.destroy();
        sys.CloseLibrary(encode_lib);
        sys.CloseLibrary(lib);
        return failed(code, vc.VCERR_NOMEMORY);
    };
    const enc: *Encoder = @ptrCast(@alignCast(memory));
    const frame_us = (@as(u64, params.rate_den) * 1_000_000 + params.rate_num / 2) / params.rate_num;
    enc.* = .{
        .sys = sys,
        .vpb = vpb,
        .veb = veb,
        .core = core,
        .width = params.width,
        .height = params.height,
        .frame_us = @intCast(@min(frame_us, 0xFFFF_FFFF)),
        .rbsp = @ptrCast(rbsp),
        .rbsp_room = rbsp_room,
    };
    // A lane on each core: the caller's, and a worker on each other.
    const cores = coresFor(sys, params.cores);
    if (cores > 1) {
        enc.team.startWorkers(sys, "h264.vcodec encoder", cores - 1);
        if (enc.team.count != 0) {
            core.useCores(&enc.team.cores) catch {
                close(enc);
                return failed(code, vc.VCERR_NOMEMORY);
            };
        }
    }
    describe(enc, params);
    const written = writeHeaders(enc);
    if (written != vc.VCERR_OK) {
        close(enc);
        return failed(code, written);
    }
    return @ptrCast(enc);
}

/// The cores to code on, the caller's among them: `asked`, or every one
/// the machine runs where that is 0 or more than there are.
fn coresFor(sys: *ExecBase, asked: u32) u32 {
    const machine = module.coresOf(sys);
    return if (asked == 0) machine else @min(asked, machine);
}

/// The sequence as it is written: the encoder's, the level raised to the
/// one asked for, and the VUI - the timing, the colours, and the
/// restriction that no picture waits for a later one.
fn describe(enc: *Encoder, params: *const vcodec.VEncParams) void {
    const sps = &enc.sps;
    sps.* = enc.core.sps;
    if (params.level > sps.level_idc) sps.level_idc = @intCast(params.level);
    const high = params.height >= 720;
    // The matrix as given, or by the size; the primaries and the curve
    // follow the matrix where they are not given.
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
    sps.vui_present = true;
    sps.video_signal_present = true;
    sps.video_format = 5;
    sps.full_range = enc.range == 2;
    sps.colour_description_present = true;
    sps.colour_primaries = enc.primaries;
    sps.transfer = enc.transfer;
    sps.matrix = enc.matrix;
    // A frame is two ticks of the clock; frames at times of their own
    // come at that rate at most.
    sps.timing = true;
    sps.num_units_in_tick = params.rate_den;
    sps.time_scale = params.rate_num * 2;
    sps.fixed_frame_rate = params.flags & vcodec.VENCF_FRAME_TIMES == 0;
    sps.restriction = true;
    sps.mv_over_pic_boundaries = true;
    sps.num_reorder_frames = 0;
    sps.max_dec_frame_buffering = sps.max_num_ref_frames;
}

/// The parameter sets written and made units in Annex B, and the avcC
/// made of them.
fn writeHeaders(enc: *Encoder) i32 {
    const vpb = enc.vpb;
    var units: vp.VideoBits = .{ .buffer = &enc.headers, .size = headers_room };
    var bits: vp.VideoBits = .{ .buffer = enc.rbsp, .size = @intCast(@min(enc.rbsp_room, headers_room)) };
    if (vpb.WriteH264Sps(&bits, &enc.sps) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    if (vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_SPS, 3, enc.rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    bits.bit_pos = 0;
    if (vpb.WriteH264Pps(&bits, &enc.core.pps, &enc.sps) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    if (vpb.WriteNalUnit(&units, vp.VPCODEC_H264, vp.h264.H264_NAL_PPS, 3, enc.rbsp, bits.bit_pos / 8, vp.VPNAL_START_CODE) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    var record: vp.VideoBits = .{ .buffer = &enc.config, .size = config_room };
    return switch (vpb.WriteVideoConfig(&record, vp.VPCODEC_H264, &enc.headers, units.bit_pos / 8)) {
        vp.VPERR_OK => {
            enc.config_size = record.bit_pos / 8;
            return vc.VCERR_OK;
        },
        vp.VPERR_NOMEMORY => vc.VCERR_NOMEMORY,
        else => vc.VCERR_UNSUPPORTED,
    };
}

/// The encoder freed, with its workers, its buffers, videoparse.library
/// and videoencode.library.
pub fn CloseVEncoder(_: *Base, encoder: ?*vcodec.VCodecEncoder) void {
    close(of(encoder orelse return));
}

fn close(enc: *Encoder) void {
    const sys = enc.sys;
    // Between frames no lane works: the workers end before what they
    // worked on goes.
    enc.team.stop();
    enc.core.destroy();
    sys.CloseLibrary(enc.veb.lib());
    sys.CloseLibrary(enc.vpb.lib());
    sys.FreeVec(enc.rbsp);
    sys.FreeVec(enc.unit);
    sys.FreeVec(enc);
}

/// The avcC, the profile and level written, the largest packet a slice
/// makes, the colours: all known once the encoder is open.
pub fn GetVEncoderInfo(_: *Base, encoder: *vcodec.VCodecEncoder, info: *vcodec.VEncInfo) i32 {
    const enc = of(encoder);
    info.* = .{
        .config = &enc.config,
        .config_size = enc.config_size,
        .profile = enc.sps.profile_idc,
        .level = enc.sps.level_idc,
        // An RBSP of `rbsp_room` bytes as a unit: its emulation
        // prevention, its header and its length.
        .max_packet = @intCast(@min(enc.rbsp_room * 3 / 2 + 7, 0xFFFF_FFFF)),
        .delay = 0,
        .matrix = enc.matrix,
        .transfer = enc.transfer,
        .primaries = enc.primaries,
        .range = enc.range,
    };
    return vc.VCERR_OK;
}

/// A frame coded into its packet, which waits to be taken; the end of the
/// film marked.
pub fn SendVEncoderFrame(_: *Base, encoder: *vcodec.VCodecEncoder, frame: ?*const vc.VideoFrame) i32 {
    const enc = of(encoder);
    if (enc.waiting) return vc.VCERR_FULL;
    if (enc.ended) return vc.VCERR_END;
    const given = frame orelse {
        enc.ended = true;
        return vc.VCERR_OK;
    };
    if (given.width != enc.width or given.height != enc.height) return vc.VCERR_UNSUPPORTED;
    enc.core.showAt(given.time);
    const plan = enc.core.begin(&given.picture) catch |failure| return switch (failure) {
        error.NoMemory => vc.VCERR_NOMEMORY,
        else => vc.VCERR_UNSUPPORTED,
    };
    var bits: vp.VideoBits = .{ .buffer = enc.rbsp, .size = @intCast(@min(enc.rbsp_room, 0xFFFF_FFFF)) };
    if (enc.vpb.WriteH264Slice(&bits, &enc.core.slice, &enc.sps, &enc.core.pps, null) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
    const coded = enc.core.encode(enc.rbsp[0..enc.rbsp_room], bits.bit_pos) catch |failure| return switch (failure) {
        error.NoMemory => vc.VCERR_NOMEMORY,
        else => vc.VCERR_CORRUPT,
    };
    const most = coded.bytes * 3 / 2 + 7;
    if (most > enc.unit_room) {
        enc.sys.FreeVec(enc.unit);
        enc.unit = null;
        enc.unit_room = 0;
        const room = @max(most, first_packet_room);
        enc.unit = @ptrCast(enc.sys.AllocVec(room, exec.MEMF_ANY) orelse return vc.VCERR_NOMEMORY);
        enc.unit_room = room;
    }
    var out: vp.VideoBits = .{ .buffer = enc.unit, .size = @intCast(enc.unit_room) };
    const slice = &enc.core.slice;
    if (enc.vpb.WriteNalUnit(&out, vp.VPCODEC_H264, slice.nal_kind, slice.nal_ref_idc, enc.rbsp, @intCast(coded.bytes), vp.VPNAL_LENGTH) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
    enc.packet = .{
        .data = enc.unit,
        .size = out.bit_pos / 8,
        .flags = if (plan.kind == .idr) media.MPKT_KEY else 0,
        .pts = given.time,
        .dts = given.time,
        .duration = enc.frame_us,
        .index = enc.count,
    };
    enc.count += 1;
    enc.waiting = true;
    return vc.VCERR_OK;
}

/// The packet waiting handed out; none, and the encoder wants a frame or
/// has ended.
pub fn ReceiveVEncoderPacket(_: *Base, encoder: *vcodec.VCodecEncoder, packet: *media.MediaPacket) i32 {
    const enc = of(encoder);
    if (enc.waiting) {
        packet.* = enc.packet;
        enc.waiting = false;
        return vc.VCERR_OK;
    }
    return if (enc.ended) vc.VCERR_END else vc.VCERR_NEED_DATA;
}
