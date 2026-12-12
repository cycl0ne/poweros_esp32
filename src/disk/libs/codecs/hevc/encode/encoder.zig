// SPDX-License-Identifier: MIT
//! The H.265 encoder: pictures in, each coded as one slice segment of
//! CABAC - an IDR picture where the scene changes and `gop` pictures
//! after the last, P pictures predicted from the picture before between
//! them - its RBSP out; and the picture a decoder makes of it kept,
//! filtered, as the next one's reference.
//!
//! **What the stream says** is in `vps`, `sps`, `pps` and `slice`, the
//! structures videoparse.library reads and writes: Main profile, 4:2:0
//! at 8 bits, frames, CTUs of 32x32 with coding units down to 8x8 and
//! transform blocks from 32x32 to 4x4 one split below their unit, SAO
//! and the deblocking filter on, one reference picture, no temporal
//! vector prediction, flat scaling, one slice a picture. The coded size
//! is the picture's rounded up to 8, the rest cut off by the conformance
//! window. `begin` takes a picture and decides how it is coded - its
//! kind, its QP, its order count - and says it in `slice`; whoever writes
//! the stream (stream.zig) writes the slice segment header (and, before
//! an IDR picture, the parameter sets) from it; `encode` takes the
//! buffer with the header's bits in it - the header ends on a byte - and
//! writes the slice data after them, its trailing bits last.
//!
//! **32x32 CTUs**: a 64x64 CTU saves a few per cent at high resolutions,
//! where large flat areas are common, but every quadtree decision then
//! has a level more to try, and the decoder's records and the encoder's
//! work buffers are made for 32x32 units.
//!
//! **A picture** is coded in three passes over its CTUs. The first
//! decides each CTU and reconstructs it (analyse.zig), keeping its coding
//! units and their levels. Then the decoder's deblocking filter runs over
//! every row, the SAO of each CTB is chosen against the source (sao.zig)
//! and the decoder's SAO applied. Last the slice data is written: each
//! CTU's SAO and coding units by the syntax writer (syntax.zig) into the
//! arithmetic coder (cabac.zig). The contexts the first pass weighed bits
//! with are the ones the third writes them with, for the SAO's contexts
//! are its own.
//!
//! **The QP**: under constant QP every CTU is coded at it. Under an
//! average bit rate, chosen by videoencode.library's rate control from a
//! model of a picture's bits - `coeff * complexity / step`, the
//! complexity the SATD of a simple prediction measured before the
//! picture is coded (`measure`) - the picture parameter set allows a
//! cu_qp_delta in each CTU: a picture that takes more than the decoder's
//! buffer holds is coded again coarser without a new slice header, as is
//! a new scene's first P picture that took far more than the rate
//! control expected (RateAgain), and with `row_qp` each CTU row may move
//! from the picture's QP. A coding unit before the first that sends
//! levels keeps the QP predicted for its CTU, as the decoder takes it.
//!
//! Memory is the caller's (`Env`), all of it made with the encoder: two
//! pictures - the one being coded and its reference, which swap - the
//! source, the decoder's records of a picture, the coding units and
//! levels of a picture, and for P pictures the reference's planes for the
//! motion search.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const hevc = sdk.videoparse.hevc;
const common = @import("../common.zig");
const Env = common.Env;
const Store = common.Store;
const picture = @import("../picture.zig");
const ctu = @import("../ctu.zig");
const filter = @import("../filter.zig");
const cabac = @import("../cabac.zig");
const transform = @import("../transform.zig");
const syntax = @import("syntax.zig");
const encabac = @import("cabac.zig");
const analyse = @import("analyse.zig");
const motion = @import("motion.zig");
const sao = @import("sao.zig");
const cost = @import("cost.zig");
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

pub const Error = error{
    /// Memory ran out.
    NoMemory,
    /// The buffer is too small for the picture's slice segment.
    NoRoom,
    /// A size, a picture format or a setting the encoder does not take.
    Unsupported,
    /// `encode` without a picture `begin` took.
    NoPicture,
};

/// How the QP is chosen: every CTU at the QP given, or an average bit
/// rate within a buffer.
pub const RateControl = enum { constant_qp, average };
pub const Preset = analyse.Preset;

/// What a picture's model of bits starts from, bits times step over
/// complexity, for I and for P pictures: a first guess, which the first
/// picture of each kind replaces.
const first_coeff = [2]f64{ 0.9, 0.7 };
/// A complexity of nothing is still some bits: a floor per 16x16 area.
const least_complexity: f64 = 64;

/// What an encoder is made for.
pub const Options = struct {
    /// The picture's size as shown, each even (4:2:0), at most 8192.
    width: u32,
    height: u32,
    /// Constant QP's QP, 0 to 51; the first picture's under `average`.
    qp: u8 = 26,
    /// An IDR picture at least every `gop` pictures, and where the scene
    /// changes: 1 makes every picture one.
    gop: u32 = 250,
    /// Pictures a second, `rate_num / rate_den`.
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    rate_control: RateControl = .constant_qp,
    /// Under `average`: bits a second, and the decoder's buffer in bits
    /// - 0 for a second's worth.
    bit_rate: u32 = 0,
    buffer_bits: u32 = 0,
    qp_min: u8 = 10,
    qp_max: u8 = 51,
    /// Whether `average` moves the QP from one CTU row to the next.
    row_qp: bool = false,
    /// The pictures come at times of their own, each told by `showAt` before
    /// `begin` - a screen recorded only when it changed -, at most
    /// `rate_num / rate_den` a second: under `average` the bit rate is
    /// spent by the time between them, and a key picture comes once
    /// `gop` pictures' time has passed as well (videoencode.library's
    /// VERATEF_TIMES).
    frame_times: bool = false,
    /// How hard the decisions look (analyse.zig).
    preset: Preset = .medium,
    /// What the decisions are weighed with and the QP chosen by: needed,
    /// and open as long as the encoder is.
    veb: ?*VideoEncodeBase = null,
};

pub const Kind = enum {
    /// An IDR picture: an I slice, the decoder starts anew.
    idr,
    /// A P slice predicted from the picture before.
    p,
};

/// What `begin` decided for a picture, as `slice` says it too.
pub const Plan = struct {
    kind: Kind,
    /// The slice's QP.
    qp: i32,
    /// PicOrderCntVal: 0 at an IDR picture, one more each picture.
    poc: u32,
};

/// What `encode` made of a picture.
pub const Coded = struct {
    kind: Kind,
    /// The slice segment's RBSP in bytes, its header's included.
    bytes: usize,
    /// The bits of its slice data, without the header's.
    data_bits: usize,
    /// The slice's QP, and the mean of its CTUs' as they were coded.
    qp: i32,
    mean_qp: f64,
    /// Its coding units by kind.
    intra: u32 = 0,
    inter: u32 = 0,
    skipped: u32 = 0,
};

/// The bits a slice's NAL unit takes around its RBSP in a byte stream:
/// a start code of four bytes and the two of the NAL unit header.
const framing_bits = 48;
/// Room for the slice segment header in front of the data.
const header_room = 64;
/// log2 of the CTU, and of the least coding unit.
const log2_ctb: u3 = 5;
const log2_min_cb: u3 = 3;

pub const Encoder = struct {
    env: Env,
    vps: hevc.HevcVps = .{},
    sps: hevc.HevcSps = .{},
    pps: hevc.HevcPps = .{},
    slice: hevc.HevcSliceHeader = .{},
    width: u32,
    height: u32,
    gop: u32,
    preset: Preset,
    stores: [2]Store = .{ .{}, .{} },
    current: u1 = 0,
    coded_any: bool = false,
    uid: u32 = 0,
    source_memory: [*]u8 = undefined,
    source_len: usize = 0,
    source: analyse.Source = undefined,
    info: picture.Info = .{},
    filter: filter.Filter = .{},
    st: ctu.State = .{},
    scales: transform.Scales = undefined,
    lists: picture.Lists = .{},
    /// The coding units and levels of the picture, its CTUs' SAO and
    /// CuQpDeltaVal, and its rows' complexity.
    units: []syntax.Cu = &.{},
    levels: []i16 = &.{},
    saos: []syntax.Sao = &.{},
    ctu_deltas: []i32 = &.{},
    row_complexity: []u64 = &.{},
    work: ?*analyse.Work = null,
    reference: motion.Reference = .{},
    reference_memory: ?[*]u8 = null,
    reference_len: usize = 0,
    /// Each picture's brightness reduced, the one before kept, for the
    /// scene cuts (MeasureCut), and the memory of the two: none where
    /// every picture is an IDR picture.
    cuts: ve.VeCutMeasure = .{},
    cut_planes: []u8 = &.{},
    /// What the decisions are weighed with: the distortions, the motion
    /// search, the rate control.
    veb: *VideoEncodeBase,
    control: ve.VeRateControl = undefined,
    /// The multipliers of bits by QP, the quantiser's step by QP, and a
    /// CABAC bin's bits by its context's byte and its value (cabac.zig's
    /// `Estimate`): made once.
    lambdas: cost.Lambdas = undefined,
    steps: [52]f64 = undefined,
    bin_costs: [128]u32 = undefined,
    since_idr: u32 = 0,
    poc: u32 = 0,
    plan: ?Plan = null,
    /// Under `frame_times`: when the next picture is shown (`showAt`), and
    /// when the last one planned was, in microseconds.
    shown_us: i64 = 0,
    planned_us: i64 = 0,

    /// An encoder for pictures of `options`' size, in memory `env`
    /// gives.
    pub fn create(env: Env, options: Options) Error!*Encoder {
        if (options.width == 0 or options.height == 0 or options.width & 1 != 0 or options.height & 1 != 0 or
            options.width > 8192 or options.height > 8192 or options.qp > 51 or options.gop == 0 or
            options.rate_num == 0 or options.rate_den == 0 or options.qp_min > options.qp_max or options.qp_max > 51) return error.Unsupported;
        if (options.rate_control == .average and options.bit_rate == 0) return error.Unsupported;
        const veb = options.veb orelse return error.Unsupported;
        const bytes = env.alloc(env.ctx, @sizeOf(Encoder), false) orelse return error.NoMemory;
        const enc: *Encoder = @ptrCast(@alignCast(bytes));
        const bit_rate: f64 = @floatFromInt(options.bit_rate);
        enc.* = .{
            .env = env,
            .width = options.width,
            .height = options.height,
            .gop = options.gop,
            .preset = options.preset,
            .veb = veb,
        };
        veb.InitRateControl(&enc.control, &.{
            .mode = if (options.rate_control == .average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_QP,
            .quantiser = options.qp,
            .bit_rate = bit_rate,
            .buffer = if (options.buffer_bits != 0) @floatFromInt(options.buffer_bits) else bit_rate,
            .rate = @as(f64, @floatFromInt(options.rate_num)) / @as(f64, @floatFromInt(options.rate_den)),
            .gop = options.gop,
            .least = options.qp_min,
            .most = options.qp_max,
            .flags = (if (options.row_qp) ve.VERATEF_ROWS else 0) | (if (options.frame_times) ve.VERATEF_TIMES else 0),
            .first_coeff = first_coeff,
            .least_complexity = least_complexity,
        });
        enc.lambdas = cost.lambdas(veb);
        for (&enc.steps, 0..) |*step, qp| step.* = veb.QpStep(@floatFromInt(qp));
        veb.CabacBinCosts(ve.VECABAC_IDEAL, encabac.one_bit, &enc.bin_costs);
        enc.describe(options);
        enc.scales.init(null);
        enc.allocate() catch |failure| {
            enc.destroy();
            return failure;
        };
        return enc;
    }

    /// The parameter sets, as the stream is to say them.
    fn describe(enc: *Encoder, options: Options) void {
        const coded_width = (enc.width + 7) & ~@as(u32, 7);
        const coded_height = (enc.height + 7) & ~@as(u32, 7);
        const average = options.rate_control == .average;
        const buffer: u64 = if (options.buffer_bits != 0) options.buffer_bits else options.bit_rate;
        const samples_per_second = @as(u64, coded_width) * coded_height * options.rate_num / options.rate_den;
        const level = levelOf(@as(u64, coded_width) * coded_height, coded_width, coded_height, samples_per_second, if (average) options.bit_rate else 0, if (average) buffer else 0);
        const sps = &enc.sps;
        sps.* = .{
            .valid = true,
            .profile_idc = 1,
            .profile_compat = 0x6,
            .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
            .level_idc = level,
            .chroma_format_idc = 1,
            .width = coded_width,
            .height = coded_height,
            .conf_right = (coded_width - enc.width) / 2,
            .conf_bottom = (coded_height - enc.height) / 2,
            .log2_max_poc_lsb = 8,
            .max_dec_pic_buffering = 2,
            .log2_min_cb = log2_min_cb,
            .log2_ctb = log2_ctb,
            .log2_min_tb = 2,
            .log2_max_tb = 5,
            .max_th_depth_inter = 1,
            .max_th_depth_intra = 1,
            .sao = true,
            .strong_intra_smoothing = true,
            .timing = true,
            .num_units_in_tick = options.rate_den,
            .time_scale = options.rate_num,
        };
        enc.vps = .{
            .valid = true,
            .profile_idc = 1,
            .profile_compat = 0x6,
            .constraint_flags = .{ 0x90, 0, 0, 0, 0, 0 },
            .level_idc = level,
            .max_dec_pic_buffering = 2,
            .timing = true,
            .num_units_in_tick = options.rate_den,
            .time_scale = options.rate_num,
        };
        enc.pps = .{
            .valid = true,
            .cu_qp_delta_enabled = average,
            .num_ref_idx_default = .{ 1, 1 },
            .init_qp = 26,
        };
        enc.pps.column_width = @splat(0);
        enc.pps.row_height = @splat(0);
    }

    /// general_level_idc (Table A.8, Main tier): the least level whose
    /// picture size, width and height, sample rate, bit rate and buffer
    /// take the stream; 6.2 past all of them. Without a bit rate the
    /// bit rate is not weighed.
    fn levelOf(samples: u64, width: u32, height: u32, per_second: u64, bit_rate: u64, buffer: u64) u8 {
        const levels = [_]struct { idc: u8, size: u64, per_second: u64, kbits: u64, buffer_kbits: u64 }{
            .{ .idc = 30, .size = 36_864, .per_second = 552_960, .kbits = 128, .buffer_kbits = 350 },
            .{ .idc = 60, .size = 122_880, .per_second = 3_686_400, .kbits = 1_500, .buffer_kbits = 1_500 },
            .{ .idc = 63, .size = 245_760, .per_second = 7_372_800, .kbits = 3_000, .buffer_kbits = 3_000 },
            .{ .idc = 90, .size = 552_960, .per_second = 16_588_800, .kbits = 6_000, .buffer_kbits = 6_000 },
            .{ .idc = 93, .size = 983_040, .per_second = 33_177_600, .kbits = 10_000, .buffer_kbits = 10_000 },
            .{ .idc = 120, .size = 2_228_224, .per_second = 66_846_720, .kbits = 12_000, .buffer_kbits = 12_000 },
            .{ .idc = 123, .size = 2_228_224, .per_second = 133_693_440, .kbits = 20_000, .buffer_kbits = 20_000 },
            .{ .idc = 150, .size = 8_912_896, .per_second = 267_386_880, .kbits = 25_000, .buffer_kbits = 25_000 },
            .{ .idc = 153, .size = 8_912_896, .per_second = 534_773_760, .kbits = 40_000, .buffer_kbits = 40_000 },
            .{ .idc = 156, .size = 8_912_896, .per_second = 1_069_547_520, .kbits = 60_000, .buffer_kbits = 60_000 },
            .{ .idc = 180, .size = 35_651_584, .per_second = 1_069_547_520, .kbits = 60_000, .buffer_kbits = 60_000 },
            .{ .idc = 183, .size = 35_651_584, .per_second = 2_139_095_040, .kbits = 120_000, .buffer_kbits = 120_000 },
        };
        for (levels) |entry| {
            // A side may be no longer than sqrt(8 * MaxLumaPs).
            const side = @sqrt(8.0 * @as(f64, @floatFromInt(entry.size)));
            if (samples > entry.size or @as(f64, @floatFromInt(width)) > side or @as(f64, @floatFromInt(height)) > side) continue;
            if (per_second > entry.per_second) continue;
            if (bit_rate > entry.kbits * 1000 or buffer > entry.buffer_kbits * 1000) continue;
            return entry.idc;
        }
        return 186;
    }

    fn allocate(enc: *Encoder) Error!void {
        const env = enc.env;
        const width = enc.sps.width;
        const height = enc.sps.height;
        const luma = @as(usize, width) * height;
        const chroma = luma / 4;
        const len = luma + 2 * chroma;
        for (&enc.stores) |*store| {
            const memory = env.alloc(env.ctx, len, true) orelse return error.NoMemory;
            store.memory = memory;
            store.memory_len = len;
            store.planes = .{ memory, memory + luma, memory + luma + chroma };
            store.stride = .{ width, width / 2, width / 2 };
            store.width = .{ width, width / 2, width / 2 };
            store.height = .{ height, height / 2, height / 2 };
            store.format = .{
                .width = enc.width,
                .height = enc.height,
                .chroma_format = 1,
                .depth_y = 8,
                .depth_c = 8,
            };
        }
        enc.source_memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
        enc.source_len = len;
        const source = enc.source_memory;
        enc.source = .{
            .planes = .{ source, source + luma, source + luma + chroma },
            .stride = .{ width, width / 2, width / 2 },
        };
        if (!enc.info.alloc(env, &enc.sps) or !enc.filter.alloc(env, &enc.sps)) return error.NoMemory;
        const ctbs = enc.sps.widthCtbs() * enc.sps.heightCtbs();
        enc.units = env.slice(syntax.Cu, (luma >> 6) + 1) orelse return error.NoMemory;
        enc.levels = env.slice(i16, len + 4096) orelse return error.NoMemory;
        enc.saos = env.slice(syntax.Sao, ctbs) orelse return error.NoMemory;
        enc.ctu_deltas = env.slice(i32, ctbs) orelse return error.NoMemory;
        enc.row_complexity = env.slice(u64, enc.sps.heightCtbs()) orelse return error.NoMemory;
        const work_bytes = env.alloc(env.ctx, @sizeOf(analyse.Work), false) orelse return error.NoMemory;
        const work: *analyse.Work = @ptrCast(@alignCast(work_bytes));
        work.* = .{};
        enc.work = work;
        if (enc.gop > 1) {
            enc.reference_len = motion.Reference.bytes(width, height);
            const memory = env.alloc(env.ctx, enc.reference_len, false) orelse return error.NoMemory;
            enc.reference_memory = memory;
            enc.reference.place(memory, width, height);
            enc.cut_planes = env.slice(u8, enc.veb.InitCutMeasure(&enc.cuts, width, height)) orelse return error.NoMemory;
            if (enc.cut_planes.len != 0) enc.cuts.planes = enc.cut_planes.ptr;
        }
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        for (&enc.stores) |*store| {
            if (store.memory) |memory| env.free(env.ctx, memory, store.memory_len);
        }
        if (enc.source_len != 0) env.free(env.ctx, enc.source_memory, enc.source_len);
        enc.info.free(env);
        enc.filter.free(env);
        env.freeSlice(syntax.Cu, enc.units);
        env.freeSlice(i16, enc.levels);
        env.freeSlice(syntax.Sao, enc.saos);
        env.freeSlice(i32, enc.ctu_deltas);
        env.freeSlice(u64, enc.row_complexity);
        if (enc.work) |work| env.free(env.ctx, @ptrCast(work), @sizeOf(analyse.Work));
        if (enc.reference_memory) |memory| env.free(env.ctx, memory, enc.reference_len);
        env.freeSlice(u8, enc.cut_planes);
        env.free(env.ctx, @ptrCast(enc), @sizeOf(Encoder));
    }

    /// The bytes `encode` needs in `out` at most, the slice segment
    /// header's included when it is no longer than 64 bytes: a picture's
    /// samples at 8 bits a sample, twice over - what no coding comes near.
    pub fn mostBytes(enc: *const Encoder) usize {
        return header_room + 2 * @as(usize, enc.sps.width) * enc.sps.height * 3 / 2 + 1024;
    }

    /// The picture as the decoder of the stream has it, filtered: the
    /// last one `encode` coded, valid until the next `encode`.
    pub fn reconstruction(enc: *const Encoder) *const Store {
        return &enc.stores[enc.current ^ 1];
    }

    /// The buffer's least and most under an average bit rate, in bits.
    pub fn bufferRange(enc: *const Encoder) [2]f64 {
        return .{ enc.control.least_fill, enc.control.most_fill };
    }

    /// The picture `begin` takes next is shown at `time_us`, in
    /// microseconds, under `frame_times`: its time from the one before
    /// brings its bits, and decides with the pictures counted whether a
    /// key picture is due.
    pub fn showAt(enc: *Encoder, time_us: i64) void {
        enc.shown_us = time_us;
    }

    /// `picture` taken to be coded next: its kind - an IDR picture first,
    /// where the scene changes (MeasureCut, on its brightness reduced)
    /// and `gop` pictures after the last - or under `frame_times` `gop`
    /// pictures' time (`showAt`) -, a P picture between - its QP and its
    /// order count decided
    /// and said in `slice`. `picture` is the encoder's size, 8 bits deep,
    /// NV12 or I420; it is copied.
    pub fn begin(enc: *Encoder, frame: *const rtg.RtgYuv) Error!Plan {
        if (frame.depth != 8) return error.Unsupported;
        if (frame.layout != rtg.RTGYUV_NV12 and frame.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(frame);
        var due = !enc.coded_any or enc.since_idr >= enc.gop;
        if (enc.control.settings.flags & ve.VERATEF_TIMES != 0) {
            if (enc.coded_any and enc.veb.RateElapsed(&enc.control, @as(f64, @floatFromInt(enc.shown_us - enc.planned_us)) / 1e6)) due = true;
            enc.planned_us = enc.shown_us;
        }
        const cut = enc.veb.MeasureCut(&enc.cuts, enc.source.planes[0], enc.source.stride[0], !due);
        enc.veb.KeepCutPicture(&enc.cuts);
        const kind: Kind = if (due or cut) .idr else .p;
        const complexity = enc.measure(kind);
        const rate_kind = if (cut) ve.VERATE_CUT else if (kind == .idr) ve.VERATE_KEY else ve.VERATE_INTER;
        const areas = ((enc.sps.width + 15) / 16) * ((enc.sps.height + 15) / 16);
        const qp = enc.veb.RatePicture(&enc.control, complexity, rate_kind, areas, enc.sps.heightCtbs());
        const poc: u32 = if (kind == .idr) 0 else enc.poc;
        enc.slice = .{
            .nal_type = @intCast(if (kind == .idr) hevc.HEVC_NAL_IDR_N_LP else hevc.HEVC_NAL_TRAIL_R),
            .first_slice_in_pic = true,
            .slice_type = if (kind == .idr) .i else .p,
            .poc_lsb = poc & 0xFF,
            .sao_luma = true,
            .sao_chroma = true,
            .num_ref_idx = if (kind == .idr) .{ 0, 0 } else .{ 1, 0 },
            .max_num_merge_cand = 5,
            .qp = qp,
        };
        if (kind == .p) {
            enc.slice.st_rps = .{ .num_negative = 1, .used_s0 = 1 };
            enc.slice.st_rps.delta_s0[0] = -1;
        }
        const plan: Plan = .{ .kind = kind, .qp = qp, .poc = poc };
        enc.plan = plan;
        return plan;
    }

    /// The picture `begin` took coded as `slice` says: `out` holds the
    /// slice segment header's first `header_bits` bits, a whole number of
    /// bytes, and the slice data follows them. The picture is then the
    /// next one's reference. Under an average bit rate the first P picture
    /// after a cut that took far more bits than expected is coded once
    /// more, at the QP its bits call for (RateAgain), and a picture larger
    /// than the buffer holds is coded again, coarser, until it fits or is
    /// at the coarsest QP.
    pub fn encode(enc: *Encoder, out: []u8, header_bits: usize) Error!Coded {
        const plan = enc.plan orelse return error.NoPicture;
        enc.plan = null;
        if (header_bits % 8 != 0) return error.Unsupported;
        enc.uid += 1;
        enc.stores[enc.current].uid = enc.uid;
        enc.stores[enc.current].poc = @intCast(plan.poc);
        if (plan.kind == .p) enc.reference.make(&enc.stores[enc.current ^ 1], &enc.st.iw);
        var attempt = try enc.codePicture(plan, out, header_bits);
        if (enc.veb.RateAgain(&enc.control, attempt.bits, attempt.mean_step)) attempt = try enc.codePicture(plan, out, header_bits);
        while (!enc.veb.RateFits(&enc.control, attempt.bits)) {
            if (!enc.veb.RateCoarser(&enc.control)) break;
            attempt = try enc.codePicture(plan, out, header_bits);
        }
        enc.veb.RateCoded(&enc.control, attempt.bits, attempt.mean_step);
        enc.current ^= 1;
        enc.coded_any = true;
        if (plan.kind == .idr) {
            enc.since_idr = 1;
            enc.poc = 1;
        } else {
            enc.since_idr += 1;
            enc.poc += 1;
        }
        return attempt.made;
    }

    const Attempt = struct { made: Coded, bits: u64, mean_step: f64 };

    /// The picture coded once into `out` after `header_bits`.
    fn codePicture(enc: *Encoder, plan: Plan, out: []u8, header_bits: usize) Error!Attempt {
        const store = &enc.stores[enc.current];
        const sps = &enc.sps;
        const info = &enc.info;
        const p_slice = plan.kind == .p;
        enc.lists = .{};
        if (p_slice) {
            const reference = &enc.stores[enc.current ^ 1];
            enc.lists.refs[0][0] = .{ .store = reference, .poc = reference.poc, .id = enc.current ^ 1 };
            enc.lists.count = .{ 1, 0 };
        }
        info.begin(&enc.pps);
        info.slices[0] = .{ .addr = 0, .deblock = true, .sao_luma = enc.slice.sao_luma, .sao_chroma = enc.slice.sao_chroma };
        info.num_slices = 1;
        enc.filter.begin(sps, &enc.pps, info, store);
        const st = &enc.st;
        st.sps = sps;
        st.pps = &enc.pps;
        st.info = info;
        st.store = store;
        st.scales = &enc.scales;
        st.sync = null;
        st.hdr = &enc.slice;
        st.lists = &enc.lists;
        st.slice_idx = 0;
        st.cu_off_cb = 0;
        st.cu_off_cr = 0;
        @memset(&st.coeff, 0);

        var analysis: analyse.Analysis = .{
            .st = st,
            .source = enc.source,
            .reference = if (p_slice) &enc.reference else null,
            .units = enc.units,
            .levels = enc.levels,
            .qp = plan.qp,
            .lambda = 0,
            .rough = 0,
            .preset = enc.preset,
            .work = enc.work.?,
            .p_slice = p_slice,
            .veb = enc.veb,
            .bin_costs = &enc.bin_costs,
        };
        cabac.initContexts(&analysis.ctx, enc.slice.initType(), enc.slice.qp);
        const ctbs = sps.widthCtbs() * sps.heightCtbs();
        const wctb = sps.widthCtbs();
        var qp_prev: i32 = enc.slice.qp;
        var qp_sum: i64 = 0;
        var step_sum: f64 = 0;
        var complexity_done: u64 = 0;
        var row_qp: i32 = enc.control.quantiser;
        var row_ctx: cabac.Contexts = analysis.ctx;
        var bits_so_far: u64 = 0;
        var row_units: usize = 0;
        for (0..ctbs) |index| {
            const rs: u32 = @intCast(index);
            if (rs % wctb == 0) {
                const row = rs / wctb;
                if (row > 0 and enc.control.settings.flags & ve.VERATEF_ROWS != 0) {
                    // The row before, counted with the contexts the slice
                    // will code it with.
                    bits_so_far += enc.estimateRow(row - 1, &row_ctx, &row_units);
                }
                row_qp = enc.veb.RateRow(&enc.control, complexity_done, bits_so_far + framing_bits, row);
                complexity_done += enc.row_complexity[row];
            }
            const qp: i32 = if (enc.pps.cu_qp_delta_enabled) row_qp else enc.slice.qp;
            analysis.qp = qp;
            analysis.delta = qp - qp_prev;
            analysis.lambda = enc.lambdas.full[@intFromBool(p_slice)][@intCast(qp)];
            analysis.rough = enc.lambdas.rough[@intFromBool(p_slice)][@intCast(qp)];
            enc.ctu_deltas[rs] = analysis.delta;
            const first_unit = analysis.unit_count;
            analysis.codeCtu(rs);
            if (enc.pps.cu_qp_delta_enabled) qp_prev = enc.settleQp(enc.units[first_unit..analysis.unit_count], qp_prev, qp);
            qp_sum += qp;
            step_sum += enc.steps[@intCast(qp)];
        }
        enc.filterPicture();

        // The slice data.
        var coder = encabac.Coder.init(out, header_bits);
        var ctx: cabac.Contexts = undefined;
        cabac.initContexts(&ctx, enc.slice.initType(), enc.slice.qp);
        var writer = syntax.Writer(encabac.Coder){ .sink = &coder, .ctx = &ctx, .st = st, .levels = enc.levels };
        var unit_index: usize = 0;
        for (0..ctbs) |index| {
            const rs: u32 = @intCast(index);
            if (enc.slice.sao_luma or enc.slice.sao_chroma) writer.sao(rs, &enc.saos[rs]);
            writer.delta = enc.ctu_deltas[rs];
            writer.quadtree((rs % wctb) << log2_ctb, (rs / wctb) << log2_ctb, log2_ctb, 0, enc.units[0..analysis.unit_count], &unit_index);
            coder.terminate(@intFromBool(index + 1 == ctbs));
        }
        const len = coder.finish();
        if (coder.overflow) return error.NoRoom;
        var made: Coded = .{
            .kind = plan.kind,
            .bytes = len,
            .data_bits = len * 8 - header_bits,
            .qp = plan.qp,
            .mean_qp = @as(f64, @floatFromInt(qp_sum)) / @as(f64, @floatFromInt(ctbs)),
        };
        for (enc.units[0..analysis.unit_count]) |unit| {
            switch (unit.kind) {
                .intra => made.intra += 1,
                .inter => made.inter += 1,
                .skip => made.skipped += 1,
            }
        }
        return .{ .made = made, .bits = len * 8 + framing_bits, .mean_step = step_sum / @as(f64, @floatFromInt(ctbs)) };
    }

    /// The QP of the coding units of a CTU coded at `qp` with qPY_PRED
    /// `predicted`: those before the first that sends levels keep the
    /// prediction, as the decoder derives them. The CTU's last QpY, the
    /// next one's prediction.
    fn settleQp(enc: *Encoder, units: []const syntax.Cu, predicted: i32, qp: i32) i32 {
        for (units) |*unit| {
            if (unit.coded()) return qp;
            const n = @as(u32, 1) << unit.log2;
            var y = unit.y;
            while (y < unit.y + n) : (y += 8) {
                for (enc.info.cus[(y >> 3) * enc.info.w8 + (unit.x >> 3) ..][0 .. n >> 3]) |*record| record.qp = @intCast(predicted);
            }
        }
        return predicted;
    }

    /// The bits of the coding units of CTU row `row` as the slice will
    /// code them, from the contexts `ctx` (moved on past the row) and
    /// the unit `index` (likewise).
    fn estimateRow(enc: *Encoder, row: u32, ctx: *cabac.Contexts, index: *usize) u64 {
        var estimate: encabac.Estimate = .{ .costs = &enc.bin_costs };
        var writer = syntax.Writer(encabac.Estimate){ .sink = &estimate, .ctx = ctx, .st = &enc.st, .levels = enc.levels };
        const wctb = enc.sps.widthCtbs();
        for (0..wctb) |rx| {
            const rs: u32 = row * wctb + @as(u32, @intCast(rx));
            writer.delta = enc.ctu_deltas[rs];
            writer.quadtree(@as(u32, @intCast(rx)) << log2_ctb, row << log2_ctb, log2_ctb, 0, enc.units, index);
        }
        return estimate.bits / encabac.one_bit;
    }

    /// The picture's loop filters: every CTB row deblocked, the SAO
    /// chosen and applied.
    fn filterPicture(enc: *Encoder) void {
        const Loop = filter.Loop(u8);
        const rows = enc.info.hctb;
        for (0..rows) |row| Loop.deblockRow(&enc.filter, @intCast(row));
        const store = &enc.stores[enc.current];
        const planes: sao.Planes = .{
            .picture = .{ store.planes[0], store.planes[1], store.planes[2] },
            .picture_stride = store.stride,
            .source = enc.source.planes,
            .source_stride = enc.source.stride,
        };
        const qp = enc.slice.qp;
        sao.decide(&planes, enc.sps.width, enc.sps.height, &enc.info, enc.saos, enc.lambdas.full[@intFromBool(enc.slice.slice_type != .i)][@intCast(qp)], enc.slice.sao_luma, enc.slice.sao_chroma);
        for (0..rows) |row| Loop.saoBand(&enc.filter, @intCast(row));
        store.progress = enc.sps.height;
    }

    /// The SATD of a simple prediction of each 16x16 area - its mean, or
    /// for a P picture the reference unmoved when that is less - by CTU
    /// rows into `row_complexity`; their sum.
    fn measure(enc: *Encoder, kind: Kind) u64 {
        const stride = enc.source.stride[0];
        const reference = &enc.stores[enc.current ^ 1];
        const width = enc.sps.width;
        const height = enc.sps.height;
        @memset(enc.row_complexity, 0);
        var total: u64 = 0;
        var y: u32 = 0;
        while (y < height) : (y += 16) {
            const h: u32 = @min(16, height - y);
            var x: u32 = 0;
            while (x < width) : (x += 16) {
                const w: u32 = @min(16, width - x);
                const source = enc.source.planes[0] + y * stride + x;
                var sum: u32 = 0;
                for (0..h) |row| {
                    for (source[row * stride ..][0..w]) |sample| sum += sample;
                }
                const flat: [16 * 16]u8 = @splat(@intCast(sum / (w * h)));
                var least = enc.veb.BlockDistortion(ve.VEDIST_SATD, source, stride, &flat, 16, w, h);
                if (kind == .p) least = @min(least, enc.veb.BlockDistortion(ve.VEDIST_SATD, source, stride, reference.planes[0] + y * reference.stride[0] + x, reference.stride[0], w, h));
                enc.row_complexity[y >> log2_ctb] += least;
                total += least;
            }
        }
        return total;
    }

    /// The picture copied into the source, its last column and row
    /// repeated to the coded size.
    fn copySource(enc: *Encoder, frame: *const rtg.RtgYuv) void {
        const width = enc.width;
        const height = enc.height;
        const coded_width = enc.sps.width;
        const coded_height = enc.sps.height;
        const luma = enc.source_memory;
        for (0..coded_height) |row| {
            const from = frame.y + @as(usize, @min(row, height - 1)) * frame.y_pitch;
            const to = luma + row * coded_width;
            @memcpy(to[0..width], from[0..width]);
            @memset(to[width..coded_width], from[width - 1]);
        }
        const half_width = width / 2;
        const half_height = height / 2;
        const chroma_width = coded_width / 2;
        const cb = enc.source_memory + @as(usize, coded_width) * coded_height;
        const cr = cb + @as(usize, chroma_width) * (coded_height / 2);
        for (0..coded_height / 2) |row| {
            const line: usize = @min(row, half_height - 1);
            const to_cb = cb + row * chroma_width;
            const to_cr = cr + row * chroma_width;
            if (frame.layout == rtg.RTGYUV_NV12) {
                const from = frame.cb + line * frame.c_pitch;
                for (0..half_width) |x| {
                    to_cb[x] = from[2 * x];
                    to_cr[x] = from[2 * x + 1];
                }
            } else {
                @memcpy(to_cb[0..half_width], (frame.cb + line * frame.c_pitch)[0..half_width]);
                @memcpy(to_cr[0..half_width], (frame.cr.? + line * frame.c_pitch)[0..half_width]);
            }
            @memset(to_cb[half_width..chroma_width], to_cb[half_width - 1]);
            @memset(to_cr[half_width..chroma_width], to_cr[half_width - 1]);
        }
    }
};

// --- tests (host: ./zig build test) -----------------------------------------
// The streams themselves are read and decoded by tests/encode.zig,
// tests/inter.zig and tests/rate.zig, which have videoparse.library.

const testing = @import("std").testing;
const videoencode = @import("videoencode");

const TestMemory = struct {
    fn alloc(_: *anyopaque, len: usize, clear: bool) ?[*]u8 {
        const memory = testing.allocator.alignedAlloc(u8, .@"16", len) catch return null;
        if (clear) @memset(memory, 0);
        return memory.ptr;
    }
    fn free(_: *anyopaque, memory: [*]u8, len: usize) void {
        const bytes: []align(16) u8 = @alignCast(memory[0..len]);
        testing.allocator.free(bytes);
    }
};

test "a picture not of whole units, coded as an IDR and a P picture, comes back near its source" {
    const width = 46;
    const height = 30;
    var luma: [width * height]u8 = undefined;
    var cb: [width * height / 4]u8 = undefined;
    var cr: [width * height / 4]u8 = undefined;
    for (0..height) |y| {
        for (0..width) |x| luma[y * width + x] = @intCast(40 + x * 3 + y * 2);
    }
    @memset(&cb, 100);
    @memset(&cr, 150);
    const frame: rtg.RtgYuv = .{ .y = &luma, .cb = &cb, .cr = &cr, .y_pitch = width, .c_pitch = width / 2, .layout = rtg.RTGYUV_I420 };
    var ctx: u8 = 0;
    const env: Env = .{ .ctx = &ctx, .alloc = TestMemory.alloc, .free = TestMemory.free };
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    const enc = try Encoder.create(env, .{ .width = width, .height = height, .qp = 22, .veb = veb });
    defer enc.destroy();
    try testing.expectEqual(@as(u32, 48), enc.sps.width);
    try testing.expectEqual(@as(u32, 1), enc.sps.conf_right);
    const out = try testing.allocator.alloc(u8, enc.mostBytes());
    defer testing.allocator.free(out);
    for ([_]Kind{ .idr, .p }) |kind| {
        const plan = try enc.begin(&frame);
        try testing.expectEqual(kind, plan.kind);
        // No slice segment header: the data from the first byte.
        const made = try enc.encode(out, 0);
        try testing.expect(made.bytes > 0);
        const store = enc.reconstruction();
        var worst: u32 = 0;
        for (0..height) |y| {
            for (0..width) |x| worst = @max(worst, @abs(@as(i32, store.planes[0][y * store.stride[0] + x]) - luma[y * width + x]));
        }
        try testing.expect(worst <= 4);
    }
    try testing.expectError(error.NoPicture, enc.encode(out, 0));
    try testing.expectError(error.Unsupported, Encoder.create(env, .{ .width = 45, .height = 30, .veb = veb }));
    try testing.expectError(error.Unsupported, Encoder.create(env, .{ .width = width, .height = height }));
}
