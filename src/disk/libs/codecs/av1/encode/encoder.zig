// SPDX-License-Identifier: MIT
//! The AV1 encoder: pictures in, each coded as one frame of one tile - a
//! key frame where the scene changes and `gop` frames after the last,
//! inter frames from the frame before between them - the tile's bytes
//! out; and the frame a decoder makes of it kept, filtered, as the next
//! frame's reference.
//!
//! **What the stream says** is in `sequence` and `frame`, the sequence
//! header and the frame header as videoparse.library reads them: Main
//! profile, 4:2:0 at 8 bits, 64x64 superblocks, no order hints, the
//! intra edge filter and CDEF, no loop restoration, no superres; a frame
//! of one tile, its transform blocks as large as its blocks
//! (TX_MODE_LARGEST), EIGHTTAP interpolation, every reference slot
//! refreshed by every frame and an inter frame's seven references all
//! the frame before, its CDFs those that frame left. Writing the headers
//! is the header writer's: `begin` takes a picture and decides its kind
//! and qindex; `encode` codes it into its tile's bytes and fills in the
//! rest of `frame` - the loop filter's levels and CDEF's strengths -
//! which the header writer then writes before the tile, in a frame OBU.
//!
//! **A picture** is copied first, into planes whole superblocks wide and
//! high, its last column and row repeated into the rest; it may come in
//! NV12 or I420. `begin` measures it for rate control (`measure`) and
//! asks videoencode.library's rate control (RatePicture) for its qindex. The frame is then coded in three passes,
//! through the decoder's own records (search.zig): each superblock is
//! chosen and put together into the frame in decoding order; the loop
//! filter's level and CDEF's strengths are chosen by filtering the frame
//! with a few and measuring what comes out against the picture, and the
//! frame is filtered with the best; then the tile is written from the
//! records (syntax.zig), its CDFs adapting as the decoder's do. Under an
//! average bit rate a frame that takes more than the decoder's buffer
//! holds is coded again, coarser, and so is a new scene's first inter
//! frame that took far more than the rate control expected, at the
//! qindex its own bits call for (`encode`, RateAgain).
//!
//! Memory is the caller's (`Env`), most of it made when the encoder is:
//! two frames - the one being coded and its reference, which swap - the
//! source, a copy of the frame before it is filtered, the reference's
//! brightness edged for the motion search; the records grow as frames
//! need them.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const av1 = sdk.videoparse.av1;
const common = @import("../common.zig");
const tables = @import("../tables.zig");
const header = @import("../header.zig");
const cdf = @import("../cdf.zig");
const parse = @import("../parse.zig");
const recon = @import("../recon.zig");
const post = @import("../post.zig");
const forward = @import("forward.zig");
const cost = @import("cost.zig");
const coeffs = @import("coeffs.zig");
const motion = @import("motion.zig");
const search_mod = @import("search.zig");
const syntax = @import("syntax.zig");
const Writer = @import("symbol.zig").Writer;
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const Env = common.Env;
const Frame = common.Frame;
const Cdfs = cdf.Cdfs;

pub const Error = error{
    /// Memory ran out.
    NoMemory,
    /// The buffer is too small for the frame's tile.
    NoRoom,
    /// A size, a picture format or a setting the encoder does not take.
    Unsupported,
    /// `encode` without a picture `begin` took.
    NoPicture,
};

/// How the qindex is chosen: every frame at the qindex given, or an
/// average bit rate within a buffer (videoencode.library's rate
/// control, the qindex an index into the AC quantiser's steps).
pub const RateControl = enum { constant_q, average };

/// What a frame's model of bits starts from, bits times step over
/// complexity, for key and for inter frames: a first guess, which the
/// first frame of each kind replaces.
const first_coeff = [2]f64{ 1.0, 0.8 };
/// A complexity of nothing is still some bits: a floor per 8x8.
const least_complexity: f64 = 16;

/// The quantiser's step of a qindex in samples: its AC quantiser over 8
/// (a level is about 8 times an orthonormal coefficient over it).
fn stepOf(qindex: u8) f64 {
    return @as(f64, @floatFromInt(tables.ac_qlookup[0][qindex])) / 8.0;
}

/// The qindex whose quantiser step is H.264's at `qp`, 0 to 51: 0.625
/// times 2 to the QP over 6 against the AC step over 8 (`stepOf`), the
/// nearest found by `veb`'s StepIndex. QP 22 is qindex 56, 28 is 107,
/// 34 is 150; a QP asks for the same quality of either codec.
pub fn qindexOfQp(veb: *VideoEncodeBase, qp: u32) u8 {
    const wanted = 0.625 * @exp2(@as(f64, @floatFromInt(@min(qp, 51))) / 6.0);
    return @intCast(veb.StepIndex(&tables.ac_qlookup[0], tables.ac_qlookup[0].len, 8, wanted));
}

/// How hard the encoder tries: the search's settings and the filters'
/// trials.
pub const Preset = enum { fast, medium, slow };

/// What an encoder is made for.
pub const Options = struct {
    /// The picture's size as shown, each even (4:2:0), at most 8192.
    width: u32,
    height: u32,
    /// The qindex every frame is coded at under `constant_q`, 1 to 255;
    /// the first frame's under `average` until the bit rate says more.
    qindex: u8 = 100,
    /// A key frame at least every `gop` frames - and where the scene
    /// changes -, inter frames between: 1 codes every frame as a key
    /// frame.
    gop: u32 = 250,
    /// Frames a second, as `rate_num / rate_den`: what a bit rate is
    /// spread over, and what the level is chosen for.
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    rate_control: RateControl = .constant_q,
    /// Under `average`: the bits a second aimed at, and the decoder's
    /// buffer in bits - 0 for a second's worth of the bit rate.
    bit_rate: u32 = 0,
    buffer_bits: u32 = 0,
    /// The qindexes `average` keeps to.
    qindex_min: u8 = 20,
    qindex_max: u8 = 255,
    /// The pictures come at times of their own, each told by `showAt` before
    /// `begin` - a screen recorded only when it changed -, at most
    /// `rate_num / rate_den` a second: under `average` the bit rate is
    /// spent by the time between them, and a key frame comes once
    /// `gop` pictures' time has passed as well (videoencode.library's
    /// VERATEF_TIMES).
    frame_times: bool = false,
    preset: Preset = .medium,
    /// What the choices are weighed with and the qindex chosen by:
    /// needed, and open as long as the encoder is.
    veb: ?*VideoEncodeBase = null,
};

/// The kind of a coded frame.
pub const Kind = enum {
    /// A key frame: intra blocks alone, a new start for the decoder.
    key,
    /// An inter frame predicted from the frame before.
    inter,
};

/// What `begin` decided for a picture.
pub const Plan = struct {
    kind: Kind,
    qindex: u8,
};

/// What `encode` made of a picture.
pub const Coded = struct {
    kind: Kind,
    /// The tile's bytes, at the start of the buffer `encode` was given.
    bytes: usize,
    /// The qindex the frame was coded at.
    qindex: u8,
    /// Its blocks by kind.
    intra: u32 = 0,
    inter: u32 = 0,
    skipped: u32 = 0,
    /// Blocks or transform blocks the tile says otherwise than the
    /// search chose them: 0, unless the encoder is wrong.
    mismatches: u32 = 0,
};

/// The bits a frame takes around its tile, a key frame's and an inter
/// frame's, as first guessed: the frame header, a frame OBU's header and
/// size, a key frame's sequence header OBU. Rate control counts them with
/// the tile's; `wrapped` says what they took, and the next frame of the
/// kind is counted with that.
const first_framing = [2]u32{ 8 * 32, 8 * 12 };

/// The loop filter's levels and CDEF's strengths a frame is filtered
/// with.
const Filters = struct {
    level: u8,
    cdef: Strength,
};

/// CDEF's strengths: the brightness's primary and secondary, the
/// colour's, and the damping.
const Strength = struct { y_pri: u8, y_sec: u8, uv_pri: u8, uv_sec: u8 };

/// CDEF's strengths tried, from none to strong; secondary strengths are
/// 0, 1, 2 or 4.
const strengths = [_]Strength{
    .{ .y_pri = 0, .y_sec = 0, .uv_pri = 0, .uv_sec = 0 },
    .{ .y_pri = 1, .y_sec = 0, .uv_pri = 1, .uv_sec = 0 },
    .{ .y_pri = 2, .y_sec = 1, .uv_pri = 1, .uv_sec = 0 },
    .{ .y_pri = 4, .y_sec = 1, .uv_pri = 2, .uv_sec = 1 },
    .{ .y_pri = 6, .y_sec = 2, .uv_pri = 3, .uv_sec = 1 },
    .{ .y_pri = 8, .y_sec = 2, .uv_pri = 4, .uv_sec = 2 },
    .{ .y_pri = 11, .y_sec = 4, .uv_pri = 6, .uv_sec = 2 },
};

pub const Encoder = struct {
    env: Env,
    /// What the stream says: the sequence header and the frame header,
    /// for the header writer; and the frame header before, which an
    /// inter frame's is written against.
    sequence: av1.Av1Sequence = .{},
    frame: av1.Av1FrameHeader = .{},
    previous: av1.Av1FrameHeader = .{},
    /// The same as the decoder works from them.
    seq: header.Sequence = .{},
    h: header.Frame = .{},
    width: u32,
    height: u32,
    /// The source's planes: whole superblocks.
    padded_w: u32,
    padded_h: u32,
    mi_cols: u32,
    mi_rows: u32,
    gop: u32,
    preset: Preset,
    /// The two frames: `current` is coded into, the other is its
    /// reference once a frame was coded.
    frames: [2]Frame = .{ .{}, .{} },
    current: u1 = 0,
    coded_any: bool = false,
    /// The frame put together, before it is filtered: what each trial
    /// of the filters starts from.
    unfiltered: []u8 = &.{},
    source_memory: []u8 = &.{},
    source: search_mod.Source = undefined,
    /// The reference's brightness, edged, for the motion search.
    reference: motion.Padded = .{},
    /// The CDFs the frame starts from, and those the frame before left.
    start: Cdfs = undefined,
    saved: Cdfs = undefined,
    /// The decoder's records of the frame, and what the encoder keeps
    /// beside them: the levels beside the coefficients, ref_mv_idx
    /// beside the blocks.
    ps: parse.Parse = undefined,
    out: parse.Out = .{},
    levels: []i32 = &.{},
    drl: []u8 = &.{},
    info: [8]parse.RefInfo = @splat(.{}),
    rc: recon.Recon = .{},
    filters: post.Scratch = .{},
    bases: forward.Bases = undefined,
    lv: coeffs.Levels = undefined,
    search: search_mod.Search = undefined,
    /// What the choices are weighed with: the distortions, the motion
    /// search, the rate control.
    veb: *VideoEncodeBase,
    control: ve.VeRateControl = undefined,
    /// Each frame's brightness reduced, the one before kept, for the
    /// scene cuts (MeasureCut), and the memory of the two: none where
    /// every frame is a key frame.
    cuts: ve.VeCutMeasure = .{},
    cut_planes: []u8 = &.{},
    /// Frames coded since the last key frame.
    since_key: u32 = 0,
    /// Under `frame_times`: when the next picture is shown (`showAt`), and
    /// when the last one planned was, in microseconds.
    shown_us: i64 = 0,
    planned_us: i64 = 0,
    /// The bits around a key frame's and an inter frame's tile, and the
    /// last frame's kind and tile bits, until `wrapped` says how many
    /// there were.
    framing: [2]u32 = first_framing,
    last_kind: Kind = .key,
    last_tile_bits: u64 = 0,
    /// The picture `begin` took and `encode` codes.
    plan: ?Plan = null,

    /// An encoder for pictures of `options`' size, in memory `env`
    /// gives.
    pub fn create(env: Env, options: Options) Error!*Encoder {
        if (options.width == 0 or options.height == 0 or options.width & 1 != 0 or options.height & 1 != 0 or
            options.width > 8192 or options.height > 8192 or options.qindex == 0 or options.gop == 0 or
            options.rate_num == 0 or options.rate_den == 0 or options.qindex_min == 0 or options.qindex_min > options.qindex_max) return error.Unsupported;
        if (options.rate_control == .average and options.bit_rate == 0) return error.Unsupported;
        const veb = options.veb orelse return error.Unsupported;
        const enc = env.create(Encoder) orelse return error.NoMemory;
        const frames_per_second = @as(f64, @floatFromInt(options.rate_num)) / @as(f64, @floatFromInt(options.rate_den));
        const bit_rate: f64 = @floatFromInt(options.bit_rate);
        enc.* = .{
            .env = env,
            .width = options.width,
            .height = options.height,
            .padded_w = (options.width + 63) & ~@as(u32, 63),
            .padded_h = (options.height + 63) & ~@as(u32, 63),
            .mi_cols = 2 * ((options.width + 7) >> 3),
            .mi_rows = 2 * ((options.height + 7) >> 3),
            .gop = options.gop,
            .preset = options.preset,
            .veb = veb,
        };
        veb.InitRateControl(&enc.control, &.{
            .mode = if (options.rate_control == .average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_TABLE,
            .steps = &tables.ac_qlookup[0],
            .step_count = tables.ac_qlookup[0].len,
            .step_divisor = 8,
            .quantiser = options.qindex,
            .bit_rate = bit_rate,
            .buffer = if (options.buffer_bits != 0) @floatFromInt(options.buffer_bits) else bit_rate,
            .rate = frames_per_second,
            .gop = options.gop,
            .least = options.qindex_min,
            .most = options.qindex_max,
            .flags = if (options.frame_times) ve.VERATEF_TIMES else 0,
            .first_coeff = first_coeff,
            .least_complexity = least_complexity,
        });
        enc.ps = parse.Parse.init(env);
        enc.bases.make();
        enc.search.init(env, veb, &enc.ps, &enc.levels, &enc.drl, &enc.bases, settingsOf(options.preset));
        enc.describe(options);
        enc.allocate() catch |failure| {
            enc.destroy();
            return failure;
        };
        return enc;
    }

    /// The search's settings of a preset.
    fn settingsOf(preset: Preset) search_mod.Settings {
        return switch (preset) {
            .fast => .{
                .rect = false,
                .modes = &search_mod.fewest_modes,
                .inter_modes = &search_mod.fewest_modes,
                .uv_modes = &search_mod.fewest_modes,
                .finalists = 1,
                .tx_types = .dct,
                .range = 32,
                .intra_after_skip = false,
            },
            .medium => .{
                .modes = &search_mod.all_modes,
                .inter_modes = &search_mod.few_modes,
                .uv_modes = &search_mod.few_modes,
                .finalists = 2,
                .tx_types = .adst,
                .rect_after_split = true,
                .intra_after_skip = false,
            },
            .slow => .{
                .modes = &search_mod.all_modes,
                .inter_modes = &search_mod.all_modes,
                .uv_modes = &search_mod.all_modes,
                .finalists = 3,
                .angles = true,
                .tx_types = .all,
                .range = 96,
                .finest = 1,
                .split_skipped = true,
            },
        };
    }

    /// What the stream says, as the header writer is to write it.
    fn describe(enc: *Encoder, options: Options) void {
        const s = &enc.sequence;
        s.* = .{
            .seq_profile = 0,
            .operating_points = 1,
            .frame_width_bits = bitsFor(options.width - 1),
            .frame_height_bits = bitsFor(options.height - 1),
            .max_frame_width = options.width,
            .max_frame_height = options.height,
            .enable_intra_edge_filter = true,
            .seq_force_screen_content_tools = 0,
            .seq_force_integer_mv = av1.SELECT_INTEGER_MV,
            .enable_cdef = true,
            .bit_depth = 8,
            .subsampling_x = 1,
            .subsampling_y = 1,
        };
        const per_second = @as(u64, options.width) * options.height * options.rate_num / options.rate_den;
        const average = options.rate_control == .average;
        s.seq_level_idx[0] = levelOf(options.width, options.height, per_second, if (average) options.bit_rate else 0);
        enc.seq = header.sequenceOf(s);
    }

    /// The bits that hold `value`, at least 1.
    fn bitsFor(value: u32) u8 {
        if (value == 0) return 1;
        return @intCast(32 - @clz(value));
    }

    /// The level (Annex A, Main tier) of a stream of `width` by `height`
    /// frames at `per_second` samples a second and `bit_rate` bits a
    /// second (0 when not known): the first whose largest picture, sizes,
    /// display rate and bit rate hold it; 31, no level, past all.
    fn levelOf(width: u32, height: u32, per_second: u64, bit_rate: u64) u8 {
        const levels = [_]struct { idx: u8, pic: u32, w: u32, h: u32, rate: u64, mbps: u64 }{
            .{ .idx = 0, .pic = 147456, .w = 2048, .h = 1152, .rate = 4423680, .mbps = 1_500_000 },
            .{ .idx = 1, .pic = 278784, .w = 2816, .h = 1584, .rate = 8363520, .mbps = 3_000_000 },
            .{ .idx = 4, .pic = 665856, .w = 4352, .h = 2448, .rate = 19975680, .mbps = 6_000_000 },
            .{ .idx = 5, .pic = 1065024, .w = 5504, .h = 3096, .rate = 31950720, .mbps = 10_000_000 },
            .{ .idx = 8, .pic = 2359296, .w = 6144, .h = 3456, .rate = 70778880, .mbps = 12_000_000 },
            .{ .idx = 9, .pic = 2359296, .w = 6144, .h = 3456, .rate = 141557760, .mbps = 20_000_000 },
            .{ .idx = 12, .pic = 8912896, .w = 8192, .h = 4352, .rate = 267386880, .mbps = 30_000_000 },
            .{ .idx = 13, .pic = 8912896, .w = 8192, .h = 4352, .rate = 534773760, .mbps = 40_000_000 },
            .{ .idx = 14, .pic = 8912896, .w = 8192, .h = 4352, .rate = 1069547520, .mbps = 60_000_000 },
        };
        for (levels) |entry| {
            if (@as(u64, width) * height > entry.pic or width > entry.w or height > entry.h) continue;
            if (per_second > entry.rate or bit_rate > entry.mbps) continue;
            return entry.idx;
        }
        return 31;
    }

    fn allocate(enc: *Encoder) Error!void {
        const env = enc.env;
        for (&enc.frames) |*f| {
            const alloc_w = (enc.width + 127) & ~@as(u32, 127);
            const alloc_h = (enc.height + 127) & ~@as(u32, 127);
            const luma: usize = @as(usize, alloc_w) * alloc_h;
            const chroma = luma / 4;
            const memory = env.slice(u8, luma + 2 * chroma) orelse return error.NoMemory;
            f.* = .{
                .planes = .{ memory.ptr, memory.ptr + luma, memory.ptr + luma + chroma },
                .stride = .{ alloc_w, alloc_w / 2, alloc_w / 2 },
                .memory = memory,
                .alloc_w = alloc_w,
                .alloc_h = alloc_h,
                .alloc_bytes = 1,
                .width = enc.width,
                .height = enc.height,
            };
        }
        enc.unfiltered = env.slice(u8, enc.frames[0].memory.len) orelse return error.NoMemory;
        const luma = @as(usize, enc.padded_w) * enc.padded_h;
        enc.source_memory = env.slice(u8, luma + luma / 2) orelse return error.NoMemory;
        const source = enc.source_memory.ptr;
        enc.source = .{
            .planes = .{ source, source + luma, source + luma + luma / 4 },
            .stride = .{ enc.padded_w, enc.padded_w / 2, enc.padded_w / 2 },
        };
        try enc.reference.make(env, enc.width, enc.height);
        enc.rc.prepare(env) catch return error.NoMemory;
        if (enc.gop > 1) {
            enc.cut_planes = env.slice(u8, enc.veb.InitCutMeasure(&enc.cuts, enc.width, enc.height)) orelse return error.NoMemory;
            if (enc.cut_planes.len != 0) enc.cuts.planes = enc.cut_planes.ptr;
        }
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        for (&enc.frames) |*f| env.freeSlice(u8, f.memory);
        env.freeSlice(u8, enc.unfiltered);
        env.freeSlice(u8, enc.source_memory);
        env.freeSlice(u8, enc.cut_planes);
        enc.reference.free(env);
        enc.ps.deinit();
        enc.out.free(env);
        env.freeSlice(i32, enc.levels);
        env.freeSlice(u8, enc.drl);
        enc.rc.deinit(env);
        enc.filters.deinit(env);
        env.destroy(Encoder, enc);
    }

    /// The bytes `encode` needs in its buffer at most.
    pub fn mostBytes(enc: *const Encoder) usize {
        return @as(usize, enc.padded_w) * enc.padded_h * 4 + 65536;
    }

    /// The frame as the decoder of the stream has it, filtered: the last
    /// one `encode` coded, valid until the next `encode`.
    pub fn reconstruction(enc: *const Encoder) *const Frame {
        return &enc.frames[enc.current ^ 1];
    }

    /// The header the frame `frame` says things against: the frame
    /// before's, for an inter frame; null for a key frame.
    pub fn primary(enc: *const Encoder) ?*const av1.Av1FrameHeader {
        if (enc.frame.primary_ref_frame == av1.PRIMARY_REF_NONE) return null;
        return &enc.previous;
    }

    /// The buffer's state under an average bit rate (the rate control):
    /// the least it was left with after a frame and the most it would
    /// have held, in bits.
    pub fn bufferRange(enc: *const Encoder) [2]f64 {
        return .{ enc.control.least_fill, enc.control.most_fill };
    }

    /// The last frame's temporal unit was `bytes` long, all of it: rate
    /// control counts the bits around its tile as they were, and the next
    /// frame of its kind with as many.
    pub fn wrapped(enc: *Encoder, bytes: usize) void {
        const around = (@as(u64, bytes) * 8) -| enc.last_tile_bits;
        const index = @intFromEnum(enc.last_kind);
        enc.veb.RateRecount(&enc.control, @as(f64, @floatFromInt(around)) - @as(f64, @floatFromInt(enc.framing[index])));
        enc.framing[index] = @intCast(@min(around, 0xFFFF_FFFF));
    }

    /// The picture `begin` takes next is shown at `time_us`, in
    /// microseconds, under `frame_times`: its time from the one before
    /// brings its bits, and decides with the pictures counted whether a
    /// key frame is due.
    pub fn showAt(enc: *Encoder, time_us: i64) void {
        enc.shown_us = time_us;
    }

    /// `picture` taken to be coded next: its kind decided - a key frame
    /// first, where the scene changes (MeasureCut, on its brightness
    /// reduced) and `gop` frames after the last - or under `frame_times`
    /// `gop` frames' time (`showAt`) -, an inter frame between - and its
    /// qindex. `picture` is
    /// the encoder's size, 8 bits deep, NV12 or I420; it is copied.
    pub fn begin(enc: *Encoder, picture: *const rtg.RtgYuv) Error!Plan {
        if (picture.depth != 8) return error.Unsupported;
        if (picture.layout != rtg.RTGYUV_NV12 and picture.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(picture);
        var due = !enc.coded_any or enc.since_key >= enc.gop;
        if (enc.control.settings.flags & ve.VERATEF_TIMES != 0) {
            if (enc.coded_any and enc.veb.RateElapsed(&enc.control, @as(f64, @floatFromInt(enc.shown_us - enc.planned_us)) / 1e6)) due = true;
            enc.planned_us = enc.shown_us;
        }
        const cut = enc.veb.MeasureCut(&enc.cuts, enc.source.planes[0], enc.source.stride[0], !due);
        enc.veb.KeepCutPicture(&enc.cuts);
        const kind: Kind = if (due or cut) .key else .inter;
        const complexity = enc.measure(kind);
        const rate_kind = if (cut) ve.VERATE_CUT else if (kind == .key) ve.VERATE_KEY else ve.VERATE_INTER;
        const blocks = (enc.padded_w / 8) * (enc.padded_h / 8);
        // One row: no row moves the qindex.
        const qindex = enc.veb.RatePicture(&enc.control, complexity, rate_kind, blocks, 1);
        const plan: Plan = .{ .kind = kind, .qindex = @intCast(qindex) };
        enc.plan = plan;
        return plan;
    }

    /// The picture `begin` took coded into `out`: its tile's bytes, and
    /// `frame` the header to write before them. The frame is then the
    /// next one's reference.
    ///
    /// Under an average bit rate the first inter frame after a cut that
    /// took far more bits than expected is coded once more, at the qindex
    /// its bits call for (RateAgain), and a frame that takes more bits than
    /// the buffer holds is coded again, coarser, until it fits or is at
    /// the coarsest qindex.
    pub fn encode(enc: *Encoder, out: []u8) Error!Coded {
        const plan = enc.plan orelse return error.NoPicture;
        enc.plan = null;
        const framing = enc.framing[@intFromEnum(plan.kind)];
        var coded = try enc.codeFrame(plan.kind, @intCast(enc.control.quantiser), out);
        if (enc.veb.RateAgain(&enc.control, coded.bytes * 8 + framing, stepOf(@intCast(enc.control.quantiser)))) coded = try enc.codeFrame(plan.kind, @intCast(enc.control.quantiser), out);
        while (!enc.veb.RateFits(&enc.control, coded.bytes * 8 + framing)) {
            if (!enc.veb.RateCoarser(&enc.control)) break;
            coded = try enc.codeFrame(plan.kind, @intCast(enc.control.quantiser), out);
        }
        enc.veb.RateCoded(&enc.control, coded.bytes * 8 + framing, stepOf(@intCast(enc.control.quantiser)));
        enc.last_kind = plan.kind;
        enc.last_tile_bits = coded.bytes * 8;
        // The CDFs the tile left, and the frame, for the frame after.
        enc.saved = enc.ps.c;
        enc.previous = enc.frame;
        enc.current ^= 1;
        enc.coded_any = true;
        enc.since_key = if (plan.kind == .key) 1 else enc.since_key + 1;
        return coded;
    }

    /// The frame header of a frame of `kind` at `qindex`, as far as it is
    /// known before the frame is coded; its filters are the search's to
    /// say.
    fn describeFrame(enc: *Encoder, kind: Kind, qindex: u8) void {
        const key = kind == .key;
        const f = &enc.frame;
        f.* = .{
            .frame_type = if (key) av1.KEY_FRAME else av1.INTER_FRAME,
            .frame_is_intra = key,
            .show_frame = true,
            .showable_frame = !key,
            .error_resilient_mode = key,
            .force_integer_mv = key,
            .primary_ref_frame = if (key) av1.PRIMARY_REF_NONE else 0,
            .refresh_frame_flags = 0xFF,
            // High precision vectors pay at fine steps only.
            .allow_high_precision_mv = !key and qindex < 128,
            .interpolation_filter = av1.EIGHTTAP,
            .disable_frame_end_update_cdf = false,
            .frame_width = enc.width,
            .frame_height = enc.height,
            .upscaled_width = enc.width,
            .render_width = enc.width,
            .render_height = enc.height,
            .mi_cols = enc.mi_cols,
            .mi_rows = enc.mi_rows,
            .base_q_idx = qindex,
            .enable_cdef = true,
            .tx_mode = av1.TX_MODE_LARGEST,
        };
        f.mi_col_starts[1] = enc.mi_cols;
        f.mi_row_starts[1] = enc.mi_rows;
        enc.h = header.frameOf(f);
    }

    /// The frame coded at `qindex` into `out`, once.
    fn codeFrame(enc: *Encoder, kind: Kind, qindex: u8, out: []u8) Error!Coded {
        const env = enc.env;
        enc.describeFrame(kind, qindex);
        const h = &enc.h;
        const ps = &enc.ps;
        const cur = &enc.frames[enc.current];
        const ref = &enc.frames[enc.current ^ 1];

        // The CDFs the frame starts from.
        if (kind == .key) {
            enc.start.initNonCoeff();
            enc.start.initCoeff(qindex);
        } else {
            enc.start = enc.saved;
            enc.start.clearCounts();
        }

        // What the frame reads of its references.
        var refs: [8]?*const Frame = @splat(null);
        if (kind == .inter) {
            for (1..8) |i| refs[i] = ref;
            for (&enc.info) |*info| info.* = .{
                .mi_cols = enc.mi_cols,
                .mi_rows = enc.mi_rows,
                .frame_type = enc.previous.frame_type,
                .upscaled_width = enc.width,
                .frame_height = enc.height,
            };
            enc.reference.fill(ref.planes[0], ref.stride[0]);
        }
        var no_segments: [0]u8 = .{};
        ps.begin(&enc.out, &enc.seq, h, &enc.info, &no_segments, &no_segments) catch return error.NoMemory;
        enc.startTile();

        // The search, superblock by superblock, into the frame.
        const put: search_mod.Put = .{
            .w = enc.rc.work.?,
            .master = enc.rc.master.?,
            .seq = &enc.seq,
            .h = h,
            .out = &enc.out,
            .f = cur,
            .refs = refs,
            .wait = null,
            .bd = 8,
        };
        const s = &enc.search;
        s.frame(put, enc.source, qindex, h.allow_high_precision_mv, enc.width, enc.height, if (kind == .inter) &enc.reference else null);
        const o = &enc.out;
        var r: u32 = 0;
        while (r < o.mi_rows) : (r += 16) {
            for (0..3) |p| {
                @memset(ps.left_level[p], 0);
                @memset(ps.left_dc[p], 0);
            }
            var c: u32 = 0;
            while (c < o.mi_cols) : (c += 16) {
                const sb = (r >> 4) * o.sb_cols + (c >> 4);
                o.sb_first[sb] = o.nblocks;
                ps.clearDecoded(r, c);
                s.superblock(r, c) catch |failure| return switch (failure) {
                    error.NoMemory => error.NoMemory,
                    else => error.Unsupported,
                };
                o.sb_count[sb] = o.nblocks - o.sb_first[sb];
                // CDEF filters a superblock with a block that is not a
                // skip block: its index is read with the first.
                var coded_block = false;
                for (o.blocks[o.sb_first[sb]..o.nblocks]) |*b| {
                    if (!b.skip) coded_block = true;
                }
                o.cdef_idx[(r >> 4) * o.cdef_stride + (c >> 4)] = if (coded_block) 0 else -1;
            }
        }

        // The filters.
        post.prepare(&enc.filters, env, h, cur, cur) catch return error.NoMemory;
        const filters = enc.chooseFilters(cur, kind);
        enc.setFilters(filters);
        _ = enc.filter(cur);

        var coded: Coded = .{ .kind = kind, .bytes = 0, .qindex = qindex };
        for (o.blocks[0..o.nblocks]) |*b| {
            if (b.is_inter) coded.inter += 1 else coded.intra += 1;
            if (b.skip) coded.skipped += 1;
        }

        // The tile.
        enc.startTile();
        var w = Writer.init(out, !h.disable_cdf_update);
        coded.mismatches = syntax.tile(&w, ps, enc.levels, enc.drl, &enc.lv);
        coded.bytes = w.finish();
        if (w.overflow) return error.NoRoom;
        return coded;
    }

    /// The tile's start: its bounds, its CDFs, its contexts cleared.
    fn startTile(enc: *Encoder) void {
        const ps = &enc.ps;
        ps.row_start = 0;
        ps.row_end = enc.mi_rows;
        ps.col_start = 0;
        ps.col_end = enc.mi_cols;
        ps.current_q = enc.h.base_q_idx;
        ps.c = enc.start;
        ps.c.intra_frame_y_mode = av1.cdfs.default_intra_frame_y_mode_cdf;
        for (0..3) |p| {
            @memset(ps.above_level[p], 0);
            @memset(ps.above_dc[p], 0);
            @memset(ps.left_level[p], 0);
            @memset(ps.left_dc[p], 0);
        }
    }

    // --- the filters ------------------------------------------------------------

    /// The loop filter's level and CDEF's strengths for the frame put
    /// together in `cur`: the level first, from a guess by the step and
    /// the levels around it, then CDEF's strengths on the frame filtered
    /// at it - each the one that leaves the frame nearest the picture.
    fn chooseFilters(enc: *Encoder, cur: *Frame, kind: Kind) Filters {
        @memcpy(enc.unfiltered, cur.memory);
        const delta = stepOf(enc.h.base_q_idx);
        const guess: i32 = @intFromFloat(@round(delta * 0.6 + 4.0 - (if (kind == .key) @as(f64, 2) else 0)));
        const fixed: Strength = strengths[@min(strengths.len - 1, enc.h.base_q_idx / 40)];
        var best: Filters = .{ .level = clampLevel(guess), .cdef = fixed };
        const level_steps: []const i32 = switch (enc.preset) {
            .fast => &.{},
            .medium => &.{ -3, 3 },
            .slow => &.{ -6, -3, 3, 6 },
        };
        if (level_steps.len > 0) {
            var best_error = enc.trial(cur, .{ .level = best.level, .cdef = strengths[0] });
            for (level_steps) |offset| {
                const level = clampLevel(guess + offset);
                if (level == best.level) continue;
                const err = enc.trial(cur, .{ .level = level, .cdef = strengths[0] });
                if (err < best_error) {
                    best_error = err;
                    best.level = level;
                }
            }
            const tried: []const Strength = switch (enc.preset) {
                .fast => &.{},
                .medium => &.{ strengths[0], strengths[2], strengths[4], strengths[6] },
                .slow => &strengths,
            };
            best_error = 0xFFFF_FFFF_FFFF_FFFF;
            for (tried) |strength| {
                const err = enc.trial(cur, .{ .level = best.level, .cdef = strength });
                if (err < best_error) {
                    best_error = err;
                    best.cdef = strength;
                }
            }
        }
        @memcpy(cur.memory, enc.unfiltered);
        return best;
    }

    fn clampLevel(level: i32) u8 {
        return @intCast(@max(0, @min(63, level)));
    }

    /// The squared error against the picture of the frame filtered with
    /// `filters`; the frame then as it was before.
    fn trial(enc: *Encoder, cur: *Frame, filters: Filters) u64 {
        @memcpy(cur.memory, enc.unfiltered);
        enc.setFilters(filters);
        return enc.filter(cur);
    }

    /// `filters` said in the frame's headers.
    fn setFilters(enc: *Encoder, filters: Filters) void {
        const damping: u8 = @intCast(@min(6, 3 + enc.h.base_q_idx / 64));
        for ([_]*[4]u8{ &enc.h.loop_filter_level, &enc.frame.loop_filter_level }) |levels| levels.* = @splat(filters.level);
        enc.h.cdef_damping = damping;
        enc.frame.cdef_damping = damping;
        enc.h.cdef_y_pri_strength[0] = filters.cdef.y_pri;
        enc.h.cdef_y_sec_strength[0] = filters.cdef.y_sec;
        enc.h.cdef_uv_pri_strength[0] = filters.cdef.uv_pri;
        enc.h.cdef_uv_sec_strength[0] = filters.cdef.uv_sec;
        enc.frame.cdef_y_pri_strength[0] = filters.cdef.y_pri;
        enc.frame.cdef_y_sec_strength[0] = filters.cdef.y_sec;
        enc.frame.cdef_uv_pri_strength[0] = filters.cdef.uv_pri;
        enc.frame.cdef_uv_sec_strength[0] = filters.cdef.uv_sec;
    }

    /// The frame filtered as its headers say; its squared error against
    /// the picture.
    fn filter(enc: *Encoder, cur: *Frame) u64 {
        var rows: post.Rows = .{};
        _ = post.advance(&enc.filters, &rows, &enc.seq, &enc.h, &enc.out, cur, cur, enc.out.sb_rows, true);
        var total: u64 = 0;
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            total += enc.veb.BlockSse(enc.source.planes[p], enc.source.stride[p], cur.planes[p], cur.stride[p], (enc.width + sh) >> sh, (enc.height + sh) >> sh);
        }
        return total;
    }

    // --- the picture --------------------------------------------------------------

    /// What the picture costs to code, for rate control: the SATD of each
    /// 8x8 of its brightness against its mean - and, for an inter frame,
    /// against the reference where it lies, if that is less.
    fn measure(enc: *Encoder, kind: Kind) u64 {
        const stride = enc.source.stride[0];
        const ref = &enc.frames[enc.current ^ 1];
        var total: u64 = 0;
        var y: u32 = 0;
        while (y + 8 <= enc.height) : (y += 8) {
            var x: u32 = 0;
            while (x + 8 <= enc.width) : (x += 8) {
                const at = enc.source.planes[0] + y * stride + x;
                var sum: u32 = 0;
                for (0..8) |row| {
                    for (at[row * stride ..][0..8]) |sample| sum += sample;
                }
                const flat: [64]u8 = @splat(@intCast((sum + 32) >> 6));
                const metric = cost.satdMetric(8, 8);
                var least = enc.veb.BlockDistortion(metric, at, stride, &flat, 8, 8, 8);
                if (kind == .inter) least = @min(least, enc.veb.BlockDistortion(metric, at, stride, ref.planes[0] + y * ref.stride[0] + x, ref.stride[0], 8, 8));
                total += least;
            }
        }
        return total;
    }

    /// The picture copied into the source's planes, its last column and
    /// row repeated to whole superblocks.
    fn copySource(enc: *Encoder, picture: *const rtg.RtgYuv) void {
        const width = enc.width;
        const height = enc.height;
        const stride = enc.source.stride[0];
        const luma = enc.source_memory.ptr;
        for (0..enc.padded_h) |row| {
            const from = picture.y + @as(usize, @min(row, height - 1)) * picture.y_pitch;
            const to = luma + row * stride;
            @memcpy(to[0..width], from[0..width]);
            @memset(to[width..stride], from[width - 1]);
        }
        const half_width = width / 2;
        const half_height = height / 2;
        const chroma_stride = enc.source.stride[1];
        const cb = luma + stride * enc.padded_h;
        const cr = cb + chroma_stride * (enc.padded_h / 2);
        for (0..enc.padded_h / 2) |row| {
            const line: usize = @min(row, half_height - 1);
            const to_cb = cb + row * chroma_stride;
            const to_cr = cr + row * chroma_stride;
            if (picture.layout == rtg.RTGYUV_NV12) {
                const from = picture.cb + line * picture.c_pitch;
                for (0..half_width) |x| {
                    to_cb[x] = from[2 * x];
                    to_cr[x] = from[2 * x + 1];
                }
            } else {
                @memcpy(to_cb[0..half_width], (picture.cb + line * picture.c_pitch)[0..half_width]);
                @memcpy(to_cr[0..half_width], (picture.cr.? + line * picture.c_pitch)[0..half_width]);
            }
            @memset(to_cb[half_width..chroma_stride], to_cb[half_width - 1]);
            @memset(to_cr[half_width..chroma_stride], to_cr[half_width - 1]);
        }
    }
};

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const videoencode = @import("videoencode");

const TestMemory = struct {
    fn alloc(_: *anyopaque, len: usize, clear: bool) ?[*]u8 {
        const memory = testing.allocator.alignedAlloc(u8, .@"16", len) catch return null;
        if (clear) @memset(memory, 0);
        return memory.ptr;
    }
    fn free(_: *anyopaque, memory: [*]u8, len: usize) void {
        const owned: []align(16) u8 = @alignCast(memory[0..len]);
        testing.allocator.free(owned);
    }
};

/// A picture in I420 made up: smooth shapes, edges and some grain, all
/// moved by `shift` (in samples, down and across) from where they were.
const TestPicture = struct {
    planes: [3][]u8,
    width: u32,
    height: u32,

    fn make(width: u32, height: u32, shift: [2]f32, seed: u32) !TestPicture {
        var picture: TestPicture = .{ .planes = undefined, .width = width, .height = height };
        picture.planes[0] = try testing.allocator.alloc(u8, width * height);
        picture.planes[1] = try testing.allocator.alloc(u8, width * height / 4);
        picture.planes[2] = try testing.allocator.alloc(u8, width * height / 4);
        var state: u32 = seed;
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            const scale: f32 = @floatFromInt(@as(u32, 1) << sh);
            const pw = width >> sh;
            const ph = height >> sh;
            for (0..ph) |i| {
                for (0..pw) |j| {
                    const x = @as(f32, @floatFromInt(j)) * scale - shift[1];
                    const y = @as(f32, @floatFromInt(i)) * scale - shift[0];
                    state = state *% 1103515245 +% 12345;
                    const grain: f32 = @floatFromInt(@as(i32, @intCast((state >> 16) & 7)) - 3);
                    var v: f32 = 110 + 50 * @sin(x * 0.07) * @cos(y * 0.05) + 20 * @sin((x + y) * 0.21);
                    if (@mod(x, 40) < 20 and @mod(y, 32) < 16) v += 40;
                    if (p > 0) v = 128 + (v - 128) * 0.4 + @as(f32, @floatFromInt(p)) * 10;
                    v += grain;
                    picture.planes[p][i * pw + j] = @intFromFloat(@max(0, @min(255, v)));
                }
            }
        }
        return picture;
    }

    fn free(picture: *const TestPicture) void {
        for (picture.planes) |plane| testing.allocator.free(plane);
    }

    fn yuv(picture: *const TestPicture) rtg.RtgYuv {
        return .{
            .y = picture.planes[0].ptr,
            .cb = picture.planes[1].ptr,
            .cr = picture.planes[2].ptr,
            .y_pitch = picture.width,
            .c_pitch = picture.width / 2,
            .layout = rtg.RTGYUV_I420,
        };
    }
};

/// A frame laid out as `like`.
fn testFrame(env: Env, like: *const Frame) !Frame {
    var f = like.*;
    f.memory = env.slice(u8, like.memory.len) orelse return error.NoMemory;
    for (0..3) |p| f.planes[p] = f.memory.ptr + (@intFromPtr(like.planes[p]) - @intFromPtr(like.memory.ptr));
    return f;
}

/// The tile `enc` just coded read back by the decoder's own reading -
/// from the CDFs the encoder started from, the CDFs it leaves into
/// `saved` - put together into `into` from `refs` and filtered.
fn readBack(env: Env, enc: *const Encoder, tile: []const u8, refs: [8]?*const Frame, into: *Frame, saved: *Cdfs) !void {
    const ps = env.create(parse.Parse) orelse return error.NoMemory;
    defer env.destroy(parse.Parse, ps);
    ps.* = parse.Parse.init(env);
    defer ps.deinit();
    var o: parse.Out = .{};
    defer o.free(env);
    const segments = env.slice(u8, enc.mi_cols * enc.mi_rows) orelse return error.NoMemory;
    defer env.freeSlice(u8, segments);
    try ps.begin(&o, &enc.seq, &enc.h, &enc.info, segments, &.{});
    try ps.tile(0, tile, &enc.start, saved);
    try testing.expectEqual(@as(u32, 0), ps.bad_tiles);
    var rc: recon.Recon = .{};
    defer rc.deinit(env);
    try rc.prepare(env);
    var scratch: post.Scratch = .{};
    defer scratch.deinit(env);
    try post.prepare(&scratch, env, &enc.h, into, into);
    var rows: post.Rows = .{};
    for (0..o.sb_rows) |ru| {
        const r: u32 = @intCast(ru);
        rc.row(&enc.seq, &enc.h, &o, into, refs, null, r);
        _ = post.advance(&scratch, &rows, &enc.seq, &enc.h, &o, into, into, r + 1, r + 1 == o.sb_rows);
    }
}

/// The PSNR of plane `p` of `f` against `picture`'s.
fn testPsnr(picture: *const TestPicture, f: *const Frame, p: usize) f64 {
    const sh: u5 = if (p > 0) 1 else 0;
    const w = picture.width >> sh;
    const h = picture.height >> sh;
    var squares: u64 = 0;
    for (0..h) |i| {
        for (0..w) |j| {
            const d: i64 = @as(i64, picture.planes[p][i * w + j]) - f.planes[p][i * f.stride[p] + j];
            squares += @intCast(d * d);
        }
    }
    if (squares == 0) return 99;
    const mean = @as(f64, @floatFromInt(squares)) / @as(f64, @floatFromInt(w * h));
    return 10 * @log10(255.0 * 255.0 / mean);
}

/// `count` pictures moving by `motion_step` a frame coded with
/// `options`, each tile read back by the decoder's reading into what the
/// encoder reconstructed, sample for sample, its CDFs too. The least
/// luma PSNR, and the tiles' bytes.
fn roundTrip(options: Options, count: u32, motion_step: [2]f32) ![2]f64 {
    var ctx: u8 = 0;
    const env: Env = .{ .ctx = &ctx, .alloc = TestMemory.alloc, .free = TestMemory.free };
    var library: [videoencode.host_size]u8 align(8) = undefined;
    var with_library = options;
    with_library.veb = videoencode.makeOnHost(&library);
    const enc = try Encoder.create(env, with_library);
    defer enc.destroy();
    const tile = try testing.allocator.alloc(u8, enc.mostBytes());
    defer testing.allocator.free(tile);
    var decoded: [2]Frame = undefined;
    for (&decoded) |*f| f.* = try testFrame(env, &enc.frames[0]);
    defer for (&decoded) |*f| env.freeSlice(u8, f.memory);
    const saved = env.create(Cdfs) orelse return error.NoMemory;
    defer env.destroy(Cdfs, saved);
    var least: f64 = 99;
    var bytes: f64 = 0;
    for (0..count) |n| {
        const at: f32 = @floatFromInt(n);
        const picture = try TestPicture.make(options.width, options.height, .{ motion_step[0] * at, motion_step[1] * at }, @intCast(n + 1));
        defer picture.free();
        const yuv = picture.yuv();
        const plan = try enc.begin(&yuv);
        const coded = try enc.encode(tile);
        try testing.expectEqual(@as(u32, 0), coded.mismatches);
        const into = &decoded[n & 1];
        var refs: [8]?*const Frame = @splat(null);
        if (plan.kind == .inter) {
            for (1..8) |i| refs[i] = &decoded[(n & 1) ^ 1];
        }
        try readBack(env, enc, tile[0..coded.bytes], refs, into, saved);
        const mine = enc.reconstruction();
        for (0..3) |p| {
            const sh: u5 = if (p > 0) 1 else 0;
            for (0..(options.height >> sh)) |i| {
                try testing.expectEqualSlices(u8, mine.planes[p][i * mine.stride[p] ..][0 .. options.width >> sh], into.planes[p][i * into.stride[p] ..][0 .. options.width >> sh]);
            }
        }
        try testing.expect(std.mem.eql(u8, std.mem.asBytes(saved), std.mem.asBytes(&enc.saved)));
        least = @min(least, testPsnr(&picture, mine, 0));
        bytes += @floatFromInt(coded.bytes);
    }
    return .{ least, bytes };
}

test "key frames read back by the decoder's own reading as reconstructed, 40 dB at qindex 56" {
    const fine = try roundTrip(.{ .width = 144, .height = 112, .qindex = 56, .gop = 1 }, 2, .{ 0, 0 });
    try testing.expect(fine[0] >= 40);
    const coarse = try roundTrip(.{ .width = 144, .height = 112, .qindex = 150, .gop = 1 }, 2, .{ 0, 0 });
    try testing.expect(coarse[1] < fine[1]);
}

test "inter frames read back by the decoder's own reading as reconstructed, in fewer bits than key frames" {
    const moving = try roundTrip(.{ .width = 144, .height = 112, .qindex = 80, .gop = 8 }, 6, .{ 0.75, 1.25 });
    const keys = try roundTrip(.{ .width = 144, .height = 112, .qindex = 80, .gop = 1 }, 6, .{ 0.75, 1.25 });
    try testing.expect(moving[1] < keys[1] * 0.6);
    try testing.expect(moving[0] >= keys[0] - 1.5);
}

test "the smallest frames and ones not whole superblocks, moving fast as inter frames, at every preset: read back as reconstructed" {
    // An 8x8 cut to 2 x 2, one cut to 18 x 10, and two superblocks by
    // one cut on both sides; some 13 and 9 samples a frame, further than
    // the smaller frames are wide.
    for ([_][2]u32{ .{ 2, 2 }, .{ 18, 10 }, .{ 70, 38 } }) |size| {
        for ([_]Preset{ .fast, .medium, .slow }) |preset| {
            _ = try roundTrip(.{ .width = size[0], .height = size[1], .qindex = 80, .gop = 8, .preset = preset }, 4, .{ 13.25, -9.5 });
        }
    }
}

test "a QP is the qindex of H.264's step at it" {
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    try testing.expectEqual(@as(u8, 0), qindexOfQp(veb, 0));
    try testing.expectEqual(@as(u8, 56), qindexOfQp(veb, 22));
    try testing.expectEqual(@as(u8, 107), qindexOfQp(veb, 28));
    try testing.expectEqual(@as(u8, 150), qindexOfQp(veb, 34));
    try testing.expectEqual(@as(u8, 254), qindexOfQp(veb, 51));
    var qp: u32 = 1;
    while (qp <= 51) : (qp += 1) try testing.expect(qindexOfQp(veb, qp) >= qindexOfQp(veb, qp - 1));
    // Each step finds its own qindex again.
    var qindex: u8 = 1;
    while (qindex < 255) : (qindex += 1) {
        try testing.expect(stepOf(qindex + 1) >= stepOf(qindex));
        try testing.expectApproxEqRel(stepOf(qindex), stepOf(@intCast(veb.StepIndex(&tables.ac_qlookup[0], 256, 8, stepOf(qindex)))), 1e-9);
    }
}
