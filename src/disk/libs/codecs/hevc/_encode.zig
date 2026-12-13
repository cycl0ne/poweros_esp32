// SPDX-License-Identifier: MIT
//! hevc.vcodec's encoder: frames in, H.265 packets out, through the
//! encoder built in as `hevccore` (encode/encoder.zig), which weighs its
//! decisions with videoencode.library, and the header writers of
//! videoparse.library.
//!
//! **Opened**, the module's settings (`VEncParams`) become the encoder's
//! options: a constant QP, a quality made a QP, or an average bit rate
//! with its buffer - one of a quarter of a second or less met row by
//! row -; an IDR picture where the scene changes and at least every
//! `key_interval` pictures, ten seconds' worth by default and at most
//! 250 - frames at times of their own (`VENCF_FRAME_TIMES`), a screen
//! recorded only when it changed, have the bit rate spent by the time
//! between them and an IDR picture once that many pictures' time at the
//! rate has passed, however few came -; the preset - the fastest two the
//! encoder's fast one, medium its medium, the slowest its slow; Main as
//! the profile, which is what the encoder codes. The encoder has no
//! lanes to spread a picture over - it codes on the caller's task - so
//! `cores` is not read. The encoder says what the stream is - Main, its
//! level, its size and its conformance window, the rate as the VUI's
//! timing - and the sequence written is that with the level raised to the
//! one asked for, and what the numbers mean added to the VUI: BT.709 at
//! 720 rows and more, BT.601 below, unless the settings say. The video,
//! sequence and picture parameter sets are written by `WriteHevcVps`,
//! `WriteHevcSps` and `WriteHevcPps`, made units by `WriteNalUnit`, and
//! the hvcC is made of them (`WriteVideoConfig`) for the container; they
//! go in no packet.
//!
//! **A frame sent** is coded at once: the encoder takes it and decides
//! how it is coded (`begin`), the slice segment header is written in
//! front by `WriteHevcSlice`, the encoder codes the slice data after it
//! in the same buffer (`encode`), and the RBSP is made a unit after its
//! length in four bytes (`WriteNalUnit` with VPNAL_LENGTH) - a packet as
//! an MP4 holds it, waiting until it is taken. Its times are the frame's,
//! its length a frame's at the rate; an IDR picture's is a key packet.
//! The encoder holds no picture back, so a frame's packet is out before
//! the next frame goes in, and the end of the film sends nothing more.
//!
//! The memory is the module's base's exec's, made when the encoder is:
//! the encoder's own (`Memory`, as the decoder's), the buffer a slice
//! segment is coded into - as large as the encoder says one can be, and
//! the scratch the parameter sets are made in - and the packet's, made
//! larger whenever a unit needs it.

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
const hevc = @import("hevccore");
const module = @import("../module.zig");
const Base = module.Base;
const Memory = @import("_hevc.zig").Memory;

/// videoparse.library's first revision that writes headers.
const writing_revision = 5;

/// The hvcC: the parameter sets as units, and its own fields and
/// arrays' heads, some 30 bytes.
const config_room = hevc.stream.most_sets_bytes + 64;

/// The most pictures between IDR pictures, and the seconds' worth taken
/// when the settings leave it to the module.
const most_interval = 250;
const interval_seconds = 10;

/// A packet's first room, grown when a unit needs more.
const first_packet_room = 64 * 1024;

/// general_profile_idc of Main, which the encoder codes.
const profile_main = 1;

const Encoder = struct {
    sys: *ExecBase,
    vpb: *VideoParseBase,
    veb: *VideoEncodeBase,
    core: *hevc.Encoder,
    width: u32,
    height: u32,
    /// A frame's length at the rate, in microseconds.
    frame_us: u32,
    /// The slice segment's RBSP, coded - as large as `mostBytes` says -
    /// and before the first, the scratch the parameter sets are made in.
    rbsp: [*]u8,
    rbsp_room: usize,
    /// The packet a unit is made in.
    unit: ?[*]u8 = null,
    unit_room: usize = 0,
    /// The hvcC.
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
};

fn of(encoder: *vcodec.VCodecEncoder) *Encoder {
    return @ptrCast(@alignCast(encoder));
}

/// The encoder made, for H.265, and the stream's headers written.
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

/// The profiles taken: Main, which the encoder codes, asked for or left
/// to the module.
fn profileTaken(profile: u32) bool {
    return profile == 0 or profile == profile_main;
}

/// The levels there are, as general_level_idc numbers them - thirty
/// times the level (Table A.8).
fn levelKnown(level: u32) bool {
    return switch (level) {
        0, 30, 60, 63, 90, 93, 120, 123, 150, 153, 156, 180, 183, 186 => true,
        else => false,
    };
}

/// The encoder's preset for the settings' one; null past the slowest.
fn presetOf(preset: u32) ?hevc.EncoderPreset {
    return switch (preset) {
        vcodec.VENC_PRESET_FASTEST, vcodec.VENC_PRESET_FAST => .fast,
        vcodec.VENC_PRESET_MEDIUM => .medium,
        vcodec.VENC_PRESET_SLOWEST => .slow,
        else => null,
    };
}

/// The encoder's options for the settings: null for a setting it does
/// not take.
fn optionsOf(params: *const vcodec.VEncParams) ?hevc.EncoderOptions {
    var options: hevc.EncoderOptions = .{
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .preset = presetOf(params.preset) orelse return null,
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
    if (params.codec != vc.VCODEC_H265) return failed(code, vc.VCERR_NOCODEC);
    if (!profileTaken(params.profile) or !levelKnown(params.level)) return failed(code, vc.VCERR_UNSUPPORTED);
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
    const env: hevc.Env = .{ .ctx = @ptrCast(sys), .alloc = Memory.alloc, .free = Memory.free };
    const core = hevc.Encoder.create(env, options) catch |failure| {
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
    const rbsp_room = @max(core.mostBytes(), hevc.stream.config_scratch);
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
    describe(enc, params);
    var record: vp.VideoBits = .{ .buffer = &enc.config, .size = config_room };
    hevc.stream.config(vpb, core, enc.rbsp[0..rbsp_room], &record) catch {
        close(enc);
        return failed(code, vc.VCERR_UNSUPPORTED);
    };
    enc.config_size = record.bit_pos / 8;
    return @ptrCast(enc);
}

/// The sequence as it is written: the encoder's, the level raised to the
/// one asked for, and what the numbers mean in its VUI.
fn describe(enc: *Encoder, params: *const vcodec.VEncParams) void {
    const sps = &enc.core.sps;
    if (params.level > sps.level_idc) {
        sps.level_idc = @intCast(params.level);
        enc.core.vps.level_idc = @intCast(params.level);
    }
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
}

/// The encoder freed, with its buffers, videoparse.library and
/// videoencode.library.
pub fn CloseVEncoder(_: *Base, encoder: ?*vcodec.VCodecEncoder) void {
    close(of(encoder orelse return));
}

fn close(enc: *Encoder) void {
    const sys = enc.sys;
    enc.core.destroy();
    sys.CloseLibrary(enc.veb.lib());
    sys.CloseLibrary(enc.vpb.lib());
    sys.FreeVec(enc.rbsp);
    sys.FreeVec(enc.unit);
    sys.FreeVec(enc);
}

/// The hvcC, the profile and level, the largest packet a slice segment
/// makes, the colours: all known once the encoder is open.
pub fn GetVEncoderInfo(_: *Base, encoder: *vcodec.VCodecEncoder, info: *vcodec.VEncInfo) i32 {
    const enc = of(encoder);
    const sps = &enc.core.sps;
    info.* = .{
        .config = &enc.config,
        .config_size = enc.config_size,
        .profile = sps.profile_idc,
        .level = sps.level_idc,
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
    const core = enc.core;
    core.showAt(given.time);
    const plan = core.begin(&given.picture) catch |failure| return switch (failure) {
        error.NoMemory => vc.VCERR_NOMEMORY,
        else => vc.VCERR_UNSUPPORTED,
    };
    var bits: vp.VideoBits = .{ .buffer = enc.rbsp, .size = @intCast(@min(enc.rbsp_room, 0xFFFF_FFFF)) };
    if (enc.vpb.WriteHevcSlice(&bits, &core.slice, &core.sps, &core.pps, null) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
    const nal_type: u32 = core.slice.nal_type;
    const coded = core.encode(enc.rbsp[0..enc.rbsp_room], bits.bit_pos) catch |failure| return switch (failure) {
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
    if (enc.vpb.WriteNalUnit(&out, vp.VPCODEC_HEVC, nal_type, 0, enc.rbsp, @intCast(coded.bytes), vp.VPNAL_LENGTH) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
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
