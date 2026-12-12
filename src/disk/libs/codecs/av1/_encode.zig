// SPDX-License-Identifier: MIT
//! av1.vcodec's encoder: frames in, AV1 packets out, through the encoder
//! built in as `av1core` (encode/encoder.zig), which weighs its choices
//! with videoencode.library, and the header writers of
//! videoparse.library.
//!
//! **Opened**, the module's settings (`VEncParams`) become the encoder's
//! options. A QP is H.264's, 0 to 51: the qindex coded is the one whose
//! quantiser step is that QP's (22 is qindex 56, 28 is 107, 34 is 150),
//! so that a QP asks for the same quality of either codec; a quality from
//! 1 to 100 is made a QP as h264.vcodec makes it, and an average bit rate
//! is met with its buffer. A key frame comes where the scene changes
//! and at least every `key_interval` frames, ten seconds' worth by
//! default and at most 250; frames at times of their own
//! (`VENCF_FRAME_TIMES`) - a screen recorded only when it changed - have
//! the bit rate spent by the time between them and a key frame once that
//! many frames' time at the rate has passed, however few came. The presets
//! are the encoder's: the fastest two its fast one, the slowest its slow
//! one. The encoder says what the stream is - Main, 4:2:0 in 8 bits, its
//! level - and the sequence written is that with the level raised to the
//! one asked for, the rate as its timing (a tick a frame, each frame one
//! unless the frames come at times of their own), and what the
//! numbers mean: BT.709 at 720 rows and more, BT.601 below, unless the
//! settings say. The sequence header is written by `WriteAv1Sequence`,
//! made an OBU by `WriteObu`, and the av1C made of it
//! (`WriteVideoConfig`) for the container.
//!
//! **A frame sent** is coded at once: the encoder takes it and decides
//! how it is coded (`begin`), codes its tile (`encode`), and the frame's
//! header is written by `WriteAv1Frame` in front of the tile in a frame
//! OBU. The packet is a temporal unit as an MP4 sample or a Matroska
//! block holds it: the sequence header OBU before a key frame, then the
//! frame OBU - no temporal delimiter, which the containers leave out. Its
//! times are the frame's, its length a frame's at the rate; a key frame's
//! is a key packet. Rate control is told how long the packet came out
//! (`wrapped`), headers and all. The encoder holds no frame back, so a
//! frame's packet is out before the next frame goes in, and the end of
//! the film sends nothing more.
//!
//! The memory is the module's base's exec's, made when the encoder is:
//! the encoder's own (`Memory`, as the decoder's), the frame OBU's
//! payload - the tile is coded into it, as large as the encoder says a
//! tile can be, after room for the frame header, which goes in front of
//! it once it is written - and the packet's, as large as a tile and its
//! headers.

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
const av1 = @import("av1core");
const module = @import("../module.zig");
const Base = module.Base;
const Memory = @import("_av1.zig").Memory;

/// videoparse.library's first revision that writes headers.
const writing_revision = 5;

/// A sequence header OBU takes some 20 bytes, its av1C four more.
const sequence_room = 128;
const config_room = sequence_room + 32;

/// A frame header takes at most some 40 bytes here.
const header_room = 128;

/// What goes around a tile in a packet: the sequence header OBU, the
/// frame header and the frame OBU's header and size.
const around_tile = sequence_room + header_room + 16;

/// The most frames between key frames, and the seconds' worth taken when
/// the settings leave it to the module.
const most_interval = 250;
const interval_seconds = 10;

/// The levels AV1 defines (seq_level_idx, Annex A), and 31: none.
fn levelKnown(level: u32) bool {
    return switch (level) {
        0, 1, 4, 5, 8, 9, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 31 => true,
        else => false,
    };
}

const Encoder = struct {
    sys: *ExecBase,
    vpb: *VideoParseBase,
    veb: *VideoEncodeBase,
    core: *av1.Encoder,
    width: u32,
    height: u32,
    /// A frame's length at the rate, in microseconds.
    frame_us: u32,
    /// The sequence as it is written: the encoder's, with the level, the
    /// timing and the colours.
    sequence: vp.av1.Av1Sequence = .{},
    /// The frame OBU's payload: room for the frame header, then the tile
    /// - as large as `mostBytes` says.
    payload: [*]u8,
    tile_room: usize,
    /// The packet.
    unit: [*]u8,
    unit_room: usize,
    /// The sequence header OBU, and the av1C.
    sequence_obu: [sequence_room]u8 = undefined,
    sequence_size: u32 = 0,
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

/// The encoder made, for AV1, and the stream's sequence header written.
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

/// The encoder's options for the settings, a QP made a qindex by `veb`:
/// null for a setting it does not take.
fn optionsOf(veb: *VideoEncodeBase, params: *const vcodec.VEncParams) ?av1.EncoderOptions {
    var options: av1.EncoderOptions = .{
        .width = params.width,
        .height = params.height,
        .rate_num = params.rate_num,
        .rate_den = params.rate_den,
        .preset = switch (params.preset) {
            vcodec.VENC_PRESET_FASTEST, vcodec.VENC_PRESET_FAST => .fast,
            vcodec.VENC_PRESET_MEDIUM => .medium,
            vcodec.VENC_PRESET_SLOWEST => .slow,
            else => return null,
        },
    };
    if (params.rate_num == 0 or params.rate_den == 0 or params.rate_num > 0x7FFF_FFFF) return null;
    const seconds = @as(u64, interval_seconds) * params.rate_num / params.rate_den;
    options.gop = if (params.key_interval != 0) params.key_interval else @intCast(@max(1, @min(seconds, most_interval)));
    options.frame_times = params.flags & vcodec.VENCF_FRAME_TIMES != 0;
    switch (params.rate_control) {
        vcodec.VENC_RATE_QP => {
            if (params.qp > 51) return null;
            options.qindex = av1.qindexOfQp(veb, params.qp);
        },
        vcodec.VENC_RATE_QUALITY => {
            if (params.quality == 0 or params.quality > 100) return null;
            // 100 is QP 12, 1 is QP 51, as h264.vcodec has it.
            options.qindex = av1.qindexOfQp(veb, 51 - (params.quality * 39 + 50) / 100);
        },
        vcodec.VENC_RATE_AVERAGE => {
            if (params.bit_rate == 0) return null;
            options.rate_control = .average;
            options.bit_rate = params.bit_rate;
            options.buffer_bits = params.buffer_bits;
        },
        else => return null,
    }
    options.veb = veb;
    return options;
}

fn open(sys: *ExecBase, params: *const vcodec.VEncParams, code: *i32) ?*vcodec.VCodecEncoder {
    if (params.codec != vc.VCODEC_AV1) return failed(code, vc.VCERR_NOCODEC);
    // Main is coded, which High and Professional contain.
    if (params.profile > 2 or !levelKnown(params.level)) return failed(code, vc.VCERR_UNSUPPORTED);
    const encode_lib = sys.OpenLibrary(ve.VIDEOENCODENAME, 1) orelse return failed(code, vc.VCERR_NOCODEC);
    const veb: *VideoEncodeBase = @ptrCast(encode_lib);
    const options = optionsOf(veb, params) orelse {
        sys.CloseLibrary(encode_lib);
        return failed(code, vc.VCERR_UNSUPPORTED);
    };
    const lib = sys.OpenLibrary(vp.VIDEOPARSENAME, 1) orelse {
        sys.CloseLibrary(encode_lib);
        return failed(code, vc.VCERR_NOCODEC);
    };
    if (lib.revision < writing_revision and lib.version == 1) {
        sys.CloseLibrary(lib);
        sys.CloseLibrary(encode_lib);
        return failed(code, vc.VCERR_NOCODEC);
    }
    const vpb: *VideoParseBase = @ptrCast(lib);
    const env: av1.Env = .{ .ctx = @ptrCast(sys), .alloc = Memory.alloc, .free = Memory.free };
    const core = av1.Encoder.create(env, options) catch |failure| {
        sys.CloseLibrary(lib);
        sys.CloseLibrary(encode_lib);
        return failed(code, if (failure == error.NoMemory) vc.VCERR_NOMEMORY else vc.VCERR_UNSUPPORTED);
    };
    const tile_room = core.mostBytes();
    const unit_room = tile_room + around_tile;
    const memory = sys.AllocVec(@sizeOf(Encoder), exec.MEMF_ANY | exec.MEMF_CLEAR);
    const payload = sys.AllocVec(header_room + tile_room, exec.MEMF_ANY);
    const unit = sys.AllocVec(unit_room, exec.MEMF_ANY);
    if (memory == null or payload == null or unit == null) {
        sys.FreeVec(unit);
        sys.FreeVec(payload);
        sys.FreeVec(memory);
        core.destroy();
        sys.CloseLibrary(lib);
        sys.CloseLibrary(encode_lib);
        return failed(code, vc.VCERR_NOMEMORY);
    }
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
        .payload = @ptrCast(payload),
        .tile_room = tile_room,
        .unit = @ptrCast(unit),
        .unit_room = unit_room,
    };
    describe(enc, params);
    const written = writeHeaders(enc);
    if (written != vc.VCERR_OK) {
        close(enc);
        return failed(code, written);
    }
    return @ptrCast(enc);
}

/// The sequence as it is written: the encoder's, the level raised to the
/// one asked for, the timing - a tick a frame, the rate fixed unless the
/// frames come at times of their own - and the colours.
fn describe(enc: *Encoder, params: *const vcodec.VEncParams) void {
    const seq = &enc.sequence;
    seq.* = enc.core.sequence;
    if (params.level > seq.seq_level_idx[0]) seq.seq_level_idx[0] = @intCast(params.level);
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
    seq.color_primaries = enc.primaries;
    seq.transfer_characteristics = enc.transfer;
    seq.matrix_coefficients = enc.matrix;
    seq.color_range = enc.range == 2;
    seq.timing_info_present_flag = true;
    seq.num_units_in_display_tick = params.rate_den;
    seq.time_scale = params.rate_num;
    seq.equal_picture_interval = params.flags & vcodec.VENCF_FRAME_TIMES == 0;
    seq.num_ticks_per_picture = 1;
}

/// The sequence header written and made an OBU, and the av1C made of it.
fn writeHeaders(enc: *Encoder) i32 {
    const vpb = enc.vpb;
    var bits: vp.VideoBits = .{ .buffer = enc.payload, .size = sequence_room };
    @memset(enc.payload[0..sequence_room], 0);
    if (vpb.WriteAv1Sequence(&bits, &enc.sequence) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    var obu: vp.VideoBits = .{ .buffer = &enc.sequence_obu, .size = sequence_room };
    if (vpb.WriteObu(&obu, vp.av1.OBU_SEQUENCE_HEADER, 0, 0, enc.payload, (bits.bit_pos + 7) / 8, 0) != vp.VPERR_OK) return vc.VCERR_UNSUPPORTED;
    enc.sequence_size = obu.bit_pos / 8;
    var record: vp.VideoBits = .{ .buffer = &enc.config, .size = config_room };
    return switch (vpb.WriteVideoConfig(&record, vp.VPCODEC_AV1, &enc.sequence_obu, enc.sequence_size)) {
        vp.VPERR_OK => {
            enc.config_size = record.bit_pos / 8;
            return vc.VCERR_OK;
        },
        vp.VPERR_NOMEMORY => vc.VCERR_NOMEMORY,
        else => vc.VCERR_UNSUPPORTED,
    };
}

/// The encoder freed, with its buffers, videoparse.library and
/// videoencode.library.
pub fn CloseVEncoder(_: *Base, encoder: ?*vcodec.VCodecEncoder) void {
    close(of(encoder orelse return));
}

fn close(enc: *Encoder) void {
    const sys = enc.sys;
    enc.core.destroy();
    sys.CloseLibrary(enc.vpb.lib());
    sys.CloseLibrary(enc.veb.lib());
    sys.FreeVec(enc.payload);
    sys.FreeVec(enc.unit);
    sys.FreeVec(enc);
}

/// The av1C, the profile and level, the largest packet a frame makes, the
/// colours: all known once the encoder is open.
pub fn GetVEncoderInfo(_: *Base, encoder: *vcodec.VCodecEncoder, info: *vcodec.VEncInfo) i32 {
    const enc = of(encoder);
    info.* = .{
        .config = &enc.config,
        .config_size = enc.config_size,
        .profile = enc.sequence.seq_profile,
        .level = enc.sequence.seq_level_idx[0],
        .max_packet = @intCast(@min(enc.unit_room, 0xFFFF_FFFF)),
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
    const tile = enc.payload + header_room;
    const coded = core.encode(tile[0..enc.tile_room]) catch |failure| return switch (failure) {
        error.NoMemory => vc.VCERR_NOMEMORY,
        else => vc.VCERR_CORRUPT,
    };
    const key = plan.kind == .key;
    var out: vp.VideoBits = .{ .buffer = enc.unit, .size = @intCast(@min(enc.unit_room, 0xFFFF_FFFF)) };
    if (key) {
        @memcpy(enc.unit[0..enc.sequence_size], enc.sequence_obu[0..enc.sequence_size]);
        out.bit_pos = enc.sequence_size * 8;
    }
    // The frame header, on a byte - its trailing bits are the frame
    // OBU's byte_alignment( ) - right in front of the tile group: one
    // tile, all of it.
    var header: [header_room]u8 = @splat(0);
    var bits: vp.VideoBits = .{ .buffer = &header, .size = header_room };
    if (enc.vpb.WriteAv1Frame(&bits, &core.frame, &enc.sequence, core.primary(), null) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
    const header_bytes = (bits.bit_pos + 7) / 8;
    const start = tile - header_bytes;
    @memcpy(start[0..header_bytes], header[0..header_bytes]);
    if (enc.vpb.WriteObu(&out, vp.av1.OBU_FRAME, 0, 0, start, @intCast(header_bytes + coded.bytes), 0) != vp.VPERR_OK) return vc.VCERR_CORRUPT;
    const bytes = out.bit_pos / 8;
    core.wrapped(bytes);
    enc.packet = .{
        .data = enc.unit,
        .size = bytes,
        .flags = if (key) media.MPKT_KEY else 0,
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
