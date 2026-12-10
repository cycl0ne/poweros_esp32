// SPDX-License-Identifier: MIT
//! The H.264 encoder: pictures in, each coded as one slice - an IDR
//! picture's I slice every `gop` pictures, a P slice from the picture
//! before between them - its RBSP out; and the picture a decoder makes of
//! it kept, deblocked, as the next picture's reference.
//!
//! **What the stream says** is in `sps`, `pps` and `slice`, the
//! parameter sets and the slice header as videoparse.library reads them:
//! Constrained Baseline with CAVLC, Main with CABAC or High with CABAC
//! and 8x8 transforms (`Options.profile`), 4:2:0 at 8 bits, frames, one
//! reference frame, picture order counts of type 2 (output in decoding
//! order), flat scaling lists, the deblocking filter on, one slice a
//! picture, cabac_init_idc 0. Writing them is the header writer's: `begin` takes a
//! picture and decides how it is coded - its kind, its QP, its frame_num
//! - and says it in `slice`; the header writer writes the slice header
//! (and, before an IDR picture, the parameter sets) from them; `encode`
//! takes the buffer with the header's bits already in it and writes the
//! slice data after them (CABAC's on the byte, after the alignment's
//! ones), then the trailing bits. The NAL unit around the RBSP - its
//! header byte and the emulation prevention bytes - is the header
//! writer's as well.
//!
//! **A picture** is copied first, into planes whole macroblocks wide and
//! high, its last column and row repeated into the rest; it may come in
//! NV12 or I420. `begin` measures it for rate control (`measure`) and
//! asks rate.zig for its QP. Its macroblocks are coded in raster order:
//! in an I slice each by intra.zig; in a P slice each by inter.zig - its
//! partitions and vectors chosen, P_Skip taken where it leaves nothing to
//! code - unless intra.zig's coding of it costs less. The choices weigh
//! the bits of the syntax they add by rates.zig: CAVLC's code lengths, or
//! CABAC's bins with the contexts the last slice of the kind ended with.
//! Each macroblock is written by layer.zig (CAVLC), a run of P_Skip
//! macroblocks as the mb_skip_run before the next coded one, or by
//! cabac_layer.zig (CABAC), each with its mb_skip_flag and
//! end_of_slice_flag. A macroblock whose layer would take as many bits as
//! its samples is sent as I_PCM: under CAVLC once it was written and
//! found so, under CABAC once its bins were weighed so (`pcmWorth`). A
//! macroblock is coded at its row's QP, which rate
//! control may move from row to row; a macroblock that sends no
//! mb_qp_delta keeps the QP before it, as the decoder does. Under an
//! average bit rate a picture that takes more than the decoder's buffer
//! holds is coded again, coarser (`encode`). The encoder works through the
//! decoder's own records: an `mbm.Dec` placed on each macroblock finds its
//! neighbours, the `mbm.Mb` holds what the macroblock is as the decoder
//! would read it, and each macroblock's `MbInfo` is kept as the decoder
//! keeps it. Once all are coded the decoder's deblocking filter runs over
//! the reconstruction, which is then the decoded picture and the next
//! one's reference.
//!
//! Memory is the caller's (`Env`), all of it made when the encoder is: two
//! pictures' samples - the one being coded and its reference, which swap
//! - the source, and what is kept of each macroblock.

const sdk = @import("sdk");
const rtg = sdk.rtg;
const common = @import("../common.zig");
const Env = common.Env;
const Store = common.Store;
const MbInfo = common.MbInfo;
const RefPic = common.RefPic;
const params = @import("../params.zig");
const slice_mod = @import("../slice.zig");
const mbm = @import("../mb.zig");
const mvpred = @import("../mvpred.zig");
const recon = @import("../recon.zig");
const transform = @import("../transform.zig");
const deblock = @import("../deblock.zig");
const Writer = @import("writer.zig").Writer;
const intra = @import("intra.zig");
const inter = @import("inter.zig");
const motion = @import("motion.zig");
const layer = @import("layer.zig");
const cabac = @import("cabac.zig");
const CabacLayer = @import("cabac_layer.zig").Layer;
const cost = @import("cost.zig");
const rate = @import("rate.zig");
const Rates = @import("rates.zig").Rates;

pub const Error = error{
    /// Memory ran out.
    NoMemory,
    /// The buffer is too small for the picture's slice.
    NoRoom,
    /// A size, a picture format or a setting the encoder does not take.
    Unsupported,
    /// `encode` without a picture `begin` took.
    NoPicture,
};

/// How the QP is chosen (rate.zig).
pub const RateControl = rate.Mode;

/// The profile the stream keeps to, and with it how it is coded.
pub const Profile = enum {
    /// Constrained Baseline: CAVLC and 4x4 transforms, what every decoder
    /// takes.
    baseline,
    /// Main: CABAC.
    main,
    /// High: CABAC and 8x8 transforms, Intra_8x8 among the intra modes.
    high,
};

/// What an encoder is made for.
pub const Options = struct {
    /// The picture's size as shown, each even (4:2:0), at most 8192.
    width: u32,
    height: u32,
    /// The QP every macroblock is coded at under `constant_qp`, 0 to 51;
    /// the first picture's under `average` until the bit rate says more.
    qp: u8 = 26,
    /// An IDR picture every `gop` pictures, P pictures between: 1 codes
    /// every picture as an IDR picture.
    gop: u32 = 250,
    /// Pictures a second, as `rate_num / rate_den`: what a bit rate is
    /// spread over, and what the level is chosen for.
    rate_num: u32 = 25,
    rate_den: u32 = 1,
    rate_control: RateControl = .constant_qp,
    /// Under `average`: the bits a second aimed at, and the decoder's
    /// buffer in bits - 0 for a second's worth of the bit rate.
    bit_rate: u32 = 0,
    buffer_bits: u32 = 0,
    /// The QPs `average` keeps to.
    qp_min: u8 = 10,
    qp_max: u8 = 51,
    /// Whether `average` moves the QP from row to row of macroblocks,
    /// to meet a picture's bits where the model missed them: for a
    /// buffer of a few pictures. A picture of one QP looks better for its
    /// bits, and a picture too large for the buffer is coded again
    /// anyway.
    row_qp: bool = false,
    profile: Profile = .baseline,
    /// Main and High written with CAVLC rather than CABAC: a little less
    /// work for some tenth more bits.
    cavlc: bool = false,
};

/// The kind of a coded picture.
pub const Kind = enum {
    /// An IDR picture: one I slice, a new start for the decoder.
    idr,
    /// A P slice predicted from the picture before.
    p,
};

/// What `begin` decided for a picture, as `slice` says it as well.
pub const Plan = struct {
    kind: Kind,
    /// The slice's QP: its first row's.
    qp: i32,
    frame_num: u32,
};

/// What `encode` made of a picture.
pub const Coded = struct {
    kind: Kind,
    /// The slice's RBSP in bytes, its header's included.
    bytes: usize,
    /// The bits of its slice data and trailing bits, without the header's.
    data_bits: usize,
    /// The slice's QP, and the mean of its macroblocks' as they were
    /// coded.
    qp: i32,
    mean_qp: f64,
    /// Its macroblocks by kind.
    intra: u32 = 0,
    inter: u32 = 0,
    skipped: u32 = 0,
};

/// The bytes a macroblock takes at most: one that would take more than
/// I_PCM's 386 is sent as I_PCM; and a P slice's mb_skip_run before it.
const most_mb_bytes = 388 + 4;
/// With CABAC, whose bits are weighed before a macroblock is coded
/// (`pcmWorth`), and so not known exactly, room for half as much again.
const most_mb_bytes_cabac = 3 * most_mb_bytes / 2;
/// The bits CABAC's I_PCM takes beyond its samples: its mb_type, the
/// flush, the alignment, the engine's start after.
const pcm_cabac_bits = 32;
/// Room behind the last macroblock for one being tried before it is
/// found to need I_PCM: CAVLC's worst case at 4:2:0 with levels no larger
/// than `cavlc.most_level` stays below it.
const trial_room = 2048;
/// Room for the slice header in front of the slice data.
const header_room = 64;
/// The bits a slice's NAL unit takes around its RBSP in a byte stream: a
/// start code with its zero_byte, and the NAL unit header. Rate control
/// counts them with the slice's.
const framing_bits = 40;

pub const Encoder = struct {
    env: Env,
    /// What the stream says: the parameter sets and the slice header,
    /// for the header writer, and what the decoder's records are read
    /// with.
    sps: params.Sps = .{},
    pps: params.Pps = .{},
    slice: slice_mod.Header = .{},
    width: u32,
    height: u32,
    width_mbs: u32,
    height_mbs: u32,
    gop: u32,
    /// The vertical range of motion vectors the level allows, in quarter
    /// samples (table A-1's MaxVmvR).
    vertical: i32 = 0,
    scales: transform.Scales = undefined,
    /// The two pictures: `current` is coded into, the other is its
    /// reference once a picture was coded.
    stores: [2]Store = .{ .{}, .{} },
    current: u1 = 0,
    coded_any: bool = false,
    /// The next picture's number (`Store.uid`), never given twice.
    uid: u32 = 0,
    /// The reference lists the decoder's motion derivation reads: list
    /// 0's first is the reference.
    lists: [2][33]RefPic = @splat(@splat(.{})),
    /// The picture being coded, padded to whole macroblocks.
    source_memory: [*]u8 = undefined,
    source_len: usize = 0,
    source: intra.Source = undefined,
    /// Each macroblock as the decoder keeps it, for the neighbours and
    /// the deblocking filter - and, until it is coded again, the picture
    /// before's, whose vectors the search starts from.
    infos: []MbInfo = &.{},
    /// Each row's complexity (`measure`) of the picture `begin` took.
    row_complexity: []u64 = &.{},
    /// The number of the slice being coded, never given twice: a
    /// macroblock of an earlier picture is no neighbour.
    slice_id: u32 = 0,
    dec: mbm.Dec = undefined,
    mb: mbm.Mb = .{},
    levels: intra.Levels = .{},
    work: intra.Work = .{},
    scratch: recon.Scratch = .{},
    search: motion.Work = .{},
    control: rate.Control,
    /// Pictures coded since the last IDR picture, and the IDR pictures
    /// coded: the next one's idr_pic_id.
    since_idr: u32 = 0,
    idrs: u32 = 0,
    /// frame_num of the next P picture.
    frame_num: u32 = 0,
    /// The picture `begin` took and `encode` codes.
    plan: ?Plan = null,
    /// CABAC's contexts as the last I and P slice ended them, what bins
    /// are weighed with before they are coded; whether there were such
    /// slices yet.
    contexts: [2][1024]u8 = undefined,
    contexts_known: [2]bool = .{ false, false },
    /// The slice's arithmetic coder.
    coder: cabac.Coder = undefined,
    /// What the syntax of a choice costs in the slice being coded.
    rates: Rates = undefined,

    /// An encoder for pictures of `options`' size, in memory `env`
    /// gives.
    pub fn create(env: Env, options: Options) Error!*Encoder {
        if (options.width == 0 or options.height == 0 or options.width & 1 != 0 or options.height & 1 != 0 or
            options.width > 8192 or options.height > 8192 or options.qp > 51 or options.gop == 0 or
            options.rate_num == 0 or options.rate_den == 0 or options.qp_min > options.qp_max or options.qp_max > 51) return error.Unsupported;
        if (options.rate_control == .average and options.bit_rate == 0) return error.Unsupported;
        const bytes = env.alloc(env.ctx, @sizeOf(Encoder), false) orelse return error.NoMemory;
        const enc: *Encoder = @ptrCast(@alignCast(bytes));
        const width_mbs = (options.width + 15) / 16;
        const height_mbs = (options.height + 15) / 16;
        const pictures_per_second = @as(f64, @floatFromInt(options.rate_num)) / @as(f64, @floatFromInt(options.rate_den));
        const bit_rate: f64 = @floatFromInt(options.bit_rate);
        enc.* = .{
            .env = env,
            .width = options.width,
            .height = options.height,
            .width_mbs = width_mbs,
            .height_mbs = height_mbs,
            .gop = options.gop,
            .control = rate.Control.init(.{
                .mode = options.rate_control,
                .qp = options.qp,
                .bit_rate = bit_rate,
                .buffer = if (options.buffer_bits != 0) @floatFromInt(options.buffer_bits) else bit_rate,
                .rate = pictures_per_second,
                .gop = options.gop,
                .qp_min = options.qp_min,
                .qp_max = options.qp_max,
                .rows = options.row_qp,
            }),
        };
        enc.describe(options);
        enc.scales.init(&enc.pps.scaling.m4, &enc.pps.scaling.m8);
        enc.allocate() catch |failure| {
            enc.destroy();
            return failure;
        };
        return enc;
    }

    /// What the stream says, as the header writer is to write it.
    fn describe(enc: *Encoder, options: Options) void {
        const sps = &enc.sps;
        sps.valid = true;
        switch (options.profile) {
            .baseline => {
                // Constrained Baseline: constraint_set0_flag and
                // constraint_set1_flag.
                sps.profile_idc = 66;
                sps.constraint_flags = 0xC0;
            },
            .main => sps.profile_idc = 77,
            .high => sps.profile_idc = 100,
        }
        const mbs = enc.width_mbs * enc.height_mbs;
        const per_second = (@as(u64, mbs) * options.rate_num + options.rate_den - 1) / options.rate_den;
        const average = options.rate_control == .average;
        const buffer: u64 = if (options.buffer_bits != 0) options.buffer_bits else options.bit_rate;
        const level = levelOf(mbs, per_second, if (average) options.bit_rate else 0, if (average) buffer else 0);
        sps.level_idc = level.idc;
        enc.vertical = level.vertical * 4;
        sps.chroma_format_idc = 1;
        sps.log2_max_frame_num = 4;
        sps.poc_type = 2;
        sps.max_num_ref_frames = 1;
        sps.frame_mbs_only = true;
        sps.direct_8x8_inference = true;
        sps.width_mbs = enc.width_mbs;
        sps.height_map_units = enc.height_mbs;
        sps.crop_right = (enc.width_mbs * 16 - enc.width) / 2;
        sps.crop_bottom = (enc.height_mbs * 16 - enc.height) / 2;
        const pps = &enc.pps;
        pps.valid = true;
        pps.num_ref_idx_default = .{ 1, 1 };
        pps.cabac = options.profile != .baseline and !options.cavlc;
        pps.transform_8x8 = options.profile == .high;
    }

    /// A level (table A-1) and its vertical vector range, in samples.
    const Level = struct { idc: u8, vertical: i32 };

    /// The level of a picture of `mbs` macroblocks at `per_second`
    /// macroblocks a second, `bit_rate` bits a second and a buffer of
    /// `buffer` bits (table A-1, Baseline's bit rates), 5.2 for a stream
    /// larger than any level's. Without a bit rate (constant QP) 1b to 1.3
    /// are left out, whose bit rates are less than I pictures of their
    /// sizes take, and the bit rate is not weighed: a stream at a low QP
    /// may take more than its level says.
    fn levelOf(mbs: u32, per_second: u64, bit_rate: u64, buffer: u64) Level {
        const levels = [_]struct { idc: u8, frame_mbs: u32, mbs_per_second: u32, kbits: u32, buffer_kbits: u32, vertical: i32, needs_rate: bool = false }{
            .{ .idc = 10, .frame_mbs = 99, .mbs_per_second = 1485, .kbits = 64, .buffer_kbits = 175, .vertical = 64 },
            .{ .idc = 11, .frame_mbs = 396, .mbs_per_second = 3000, .kbits = 192, .buffer_kbits = 500, .vertical = 128, .needs_rate = true },
            .{ .idc = 12, .frame_mbs = 396, .mbs_per_second = 6000, .kbits = 384, .buffer_kbits = 1000, .vertical = 128, .needs_rate = true },
            .{ .idc = 13, .frame_mbs = 396, .mbs_per_second = 11880, .kbits = 768, .buffer_kbits = 2000, .vertical = 128, .needs_rate = true },
            .{ .idc = 20, .frame_mbs = 396, .mbs_per_second = 11880, .kbits = 2000, .buffer_kbits = 2000, .vertical = 128 },
            .{ .idc = 21, .frame_mbs = 792, .mbs_per_second = 19800, .kbits = 4000, .buffer_kbits = 4000, .vertical = 256 },
            .{ .idc = 22, .frame_mbs = 1620, .mbs_per_second = 20250, .kbits = 4000, .buffer_kbits = 4000, .vertical = 256 },
            .{ .idc = 30, .frame_mbs = 1620, .mbs_per_second = 40500, .kbits = 10000, .buffer_kbits = 10000, .vertical = 256 },
            .{ .idc = 31, .frame_mbs = 3600, .mbs_per_second = 108000, .kbits = 14000, .buffer_kbits = 14000, .vertical = 512 },
            .{ .idc = 32, .frame_mbs = 5120, .mbs_per_second = 216000, .kbits = 20000, .buffer_kbits = 20000, .vertical = 512 },
            .{ .idc = 40, .frame_mbs = 8192, .mbs_per_second = 245760, .kbits = 20000, .buffer_kbits = 25000, .vertical = 512 },
            .{ .idc = 41, .frame_mbs = 8192, .mbs_per_second = 245760, .kbits = 50000, .buffer_kbits = 62500, .vertical = 512 },
            .{ .idc = 42, .frame_mbs = 8704, .mbs_per_second = 522240, .kbits = 50000, .buffer_kbits = 62500, .vertical = 512 },
            .{ .idc = 50, .frame_mbs = 22080, .mbs_per_second = 589824, .kbits = 135000, .buffer_kbits = 135000, .vertical = 512 },
            .{ .idc = 51, .frame_mbs = 36864, .mbs_per_second = 983040, .kbits = 240000, .buffer_kbits = 240000, .vertical = 512 },
        };
        for (levels) |entry| {
            if (entry.needs_rate and bit_rate == 0) continue;
            if (mbs > entry.frame_mbs or per_second > entry.mbs_per_second) continue;
            if (bit_rate > @as(u64, entry.kbits) * 1000 or buffer > @as(u64, entry.buffer_kbits) * 1000) continue;
            return .{ .idc = entry.idc, .vertical = entry.vertical };
        }
        return .{ .idc = 52, .vertical = 512 };
    }

    fn allocate(enc: *Encoder) Error!void {
        const env = enc.env;
        const width = enc.width_mbs * 16;
        const height = enc.height_mbs * 16;
        const luma = @as(usize, width) * height;
        const chroma = luma / 4;
        const len = luma + 2 * chroma;
        for (&enc.stores) |*store| {
            const memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
            store.memory = memory;
            store.memory_len = len;
            store.planes = .{ memory, memory + luma, memory + luma + chroma };
            store.stride = .{ width, width / 2, width / 2 };
            store.width = .{ width, width / 2, width / 2 };
            store.height = .{ height, height / 2, height / 2 };
            store.fields = 3;
            store.frame_coded = true;
        }
        enc.source_memory = env.alloc(env.ctx, len, false) orelse return error.NoMemory;
        enc.source_len = len;
        const source = enc.source_memory;
        enc.source = .{
            .planes = .{ source, source + luma, source + luma + chroma },
            .stride = .{ width, width / 2, width / 2 },
        };
        enc.infos = env.slice(MbInfo, enc.width_mbs * enc.height_mbs) orelse return error.NoMemory;
        for (enc.infos) |*info| info.* = .{};
        enc.row_complexity = env.slice(u64, enc.height_mbs) orelse return error.NoMemory;
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        for (&enc.stores) |*store| {
            if (store.memory) |memory| env.free(env.ctx, memory, store.memory_len);
        }
        if (enc.source_len != 0) env.free(env.ctx, enc.source_memory, enc.source_len);
        env.freeSlice(MbInfo, enc.infos);
        env.freeSlice(u64, enc.row_complexity);
        env.free(env.ctx, @ptrCast(enc), @sizeOf(Encoder));
    }

    /// The bytes `encode` needs in `out` at most, the slice header's
    /// included when it is no longer than 64 bytes.
    pub fn mostBytes(enc: *const Encoder) usize {
        const per_mb: usize = if (enc.pps.cabac) most_mb_bytes_cabac else most_mb_bytes;
        return header_room + @as(usize, enc.width_mbs) * enc.height_mbs * per_mb + trial_room;
    }

    /// The picture as the decoder of the stream has it, deblocked: the
    /// last one `encode` coded, valid until the next `encode`.
    pub fn reconstruction(enc: *const Encoder) *const Store {
        return &enc.stores[enc.current ^ 1];
    }

    /// The buffer's state under an average bit rate (rate.zig): the
    /// least it was left with after a picture and the most it would have
    /// held, in bits.
    pub fn bufferRange(enc: *const Encoder) [2]f64 {
        return .{ enc.control.least_fill, enc.control.most_fill };
    }

    /// `picture` taken to be coded next: its kind decided - an IDR
    /// picture first and every `gop` pictures, a P picture between - and
    /// its QP, and both said in `slice` for the header writer. `picture`
    /// is the encoder's size, 8 bits deep, NV12 or I420; it is copied.
    pub fn begin(enc: *Encoder, picture: *const rtg.RtgYuv) Error!Plan {
        if (picture.depth != 8) return error.Unsupported;
        if (picture.layout != rtg.RTGYUV_NV12 and picture.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(picture);
        const kind: Kind = if (!enc.coded_any or enc.since_idr >= enc.gop) .idr else .p;
        const complexity = enc.measure(kind);
        const qp = enc.control.picture(if (kind == .idr) .i else .p, complexity, enc.width_mbs * enc.height_mbs, enc.height_mbs);
        const frame_num: u32 = if (kind == .idr) 0 else enc.frame_num;
        enc.slice = .{
            .nal_kind = if (kind == .idr) 5 else 1,
            .nal_ref_idc = if (kind == .idr) 3 else 2,
            .idr = kind == .idr,
            .kind = if (kind == .idr) .i else .p,
            .all_same = true,
            .num_ref_idx = .{ 1, 1 },
            .frame_num = frame_num,
            .idr_pic_id = enc.idrs & 0xFFFF,
            .cabac_init_idc = 0,
            .qp = qp,
            .qs = 26,
        };
        const plan: Plan = .{ .kind = kind, .qp = qp, .frame_num = frame_num };
        enc.plan = plan;
        return plan;
    }

    /// The picture `begin` took coded as `slice` says: `out` holds the
    /// slice header's first `header_bits` bits already, and the slice
    /// data follows them, then the trailing bits. The picture is then the
    /// next one's reference.
    ///
    /// Under an average bit rate a picture that takes more bits than the
    /// buffer holds is coded again, coarser, until it fits or is at the
    /// coarsest QP; a P picture that still does not fit is coded once
    /// more of P_Skip alone, a few bits.
    pub fn encode(enc: *Encoder, out: []u8, header_bits: usize) Error!Coded {
        const plan = enc.plan orelse return error.NoPicture;
        enc.plan = null;
        const store = &enc.stores[enc.current];
        enc.uid += 1;
        store.uid = enc.uid;
        var all_skip = false;
        var coded = try enc.codeSlice(plan, out, header_bits, all_skip);
        while (!enc.control.fits(coded.bits)) {
            if (!enc.control.coarser()) {
                if (plan.kind != .p or all_skip) break;
                all_skip = true;
            }
            coded = try enc.codeSlice(plan, out, header_bits, all_skip);
        }
        enc.filter();
        enc.control.coded(coded.bits, coded.mean_step);
        if (enc.pps.cabac) {
            const index = @intFromBool(plan.kind == .p);
            enc.contexts[index] = enc.coder.ctx;
            enc.contexts_known[index] = true;
        }
        // The picture is the next one's reference.
        enc.current ^= 1;
        enc.coded_any = true;
        if (plan.kind == .idr) {
            enc.since_idr = 1;
            enc.idrs += 1;
            enc.frame_num = 1;
        } else {
            enc.since_idr += 1;
            enc.frame_num = (enc.frame_num + 1) % enc.sps.maxFrameNum();
        }
        return coded.made;
    }

    /// A picture's slice as coded once: what `encode` tells, and what
    /// rate control weighs - its bits as the buffer takes them, and its
    /// macroblocks' steps' mean.
    const Attempt = struct { made: Coded, bits: u64, mean_step: f64 };

    /// The picture `begin` took coded into `out` after `header_bits`, as
    /// a new slice; each macroblock P_Skip when `all_skip`.
    fn codeSlice(enc: *Encoder, plan: Plan, out: []u8, header_bits: usize, all_skip: bool) Error!Attempt {
        enc.slice_id += 1;
        const store = &enc.stores[enc.current];
        enc.dec = .{
            .sps = &enc.sps,
            .pps = &enc.pps,
            .hdr = &enc.slice,
            .infos = enc.infos,
            .width = enc.width_mbs,
            .mbaff = false,
            .field_pic = false,
            .cat = 1,
            .mbh_c = 8,
            .slice_id = enc.slice_id,
            .scales = &enc.scales,
        };
        const d = &enc.dec;
        d.qp = enc.slice.qp;
        const p_slice = plan.kind == .p;
        const reference = &enc.stores[enc.current ^ 1];
        enc.lists[0][0] = if (p_slice) .{ .store = reference, .structure = 3 } else .{};
        const ctx: mvpred.Ctx = .{ .lists = &enc.lists, .cur = store, .structure = 3 };
        const rc: recon.Rc = .{ .store = store, .scratch = &enc.scratch, .mv = &ctx, .hdr = &enc.slice, .depth_y = 8, .depth_c = 8 };
        const plane: motion.Plane = .{
            .data = reference.planes[0],
            .stride = reference.stride[0],
            .width = @intCast(reference.width[0]),
            .height = @intCast(reference.height[0]),
        };
        var coded: Coded = .{ .kind = plan.kind, .bytes = 0, .data_bits = 0, .qp = enc.slice.qp, .mean_qp = 0 };
        var qp_sum: u64 = 0;
        var step_sum: f64 = 0;
        var complexity_done: u64 = 0;
        var skip_run: u32 = 0;
        var writer = Writer.after(out, header_bits);
        const use_cabac = enc.pps.cabac;
        const coder = &enc.coder;
        const kind_index = @intFromBool(p_slice);
        if (use_cabac) {
            // cabac_alignment_one_bit up to the byte.
            while (!writer.byteAligned()) writer.flag(true);
            writer.flush();
            if (writer.overflow) return error.NoRoom;
            coder.engine = cabac.Engine.init(out, writer.position() / 8);
            cabac.initContexts(&coder.ctx, !p_slice, enc.slice.cabac_init_idc, enc.slice.qp);
            if (!enc.contexts_known[kind_index]) enc.contexts[kind_index] = coder.ctx;
            d.last_dqp = false;
            enc.rates = Rates.ofContexts(&enc.contexts[kind_index], !p_slice);
        } else {
            enc.rates = Rates.cavlc(!p_slice);
        }
        const last_xy = enc.width_mbs * enc.height_mbs - 1;
        for (0..enc.height_mbs) |mb_y| {
            const position = if (use_cabac) coder.engine.position() else writer.position();
            const qp = enc.control.row(@intCast(mb_y), complexity_done, position + framing_bits);
            complexity_done += enc.row_complexity[mb_y];
            for (0..enc.width_mbs) |mb_x| {
                d.mb_x = @intCast(mb_x);
                d.mb_y = @intCast(mb_y);
                d.xy = d.mb_y * enc.width_mbs + d.mb_x;
                d.field = false;
                const starts = enc.hints(d.xy);
                d.neighbours();
                const coding: intra.Coding = .{
                    .dec = d,
                    .mb = &enc.mb,
                    .store = store,
                    .source = &enc.source,
                    .scales = &enc.scales,
                    .levels = &enc.levels,
                    .work = &enc.work,
                    .qp = qp,
                    .rates = &enc.rates,
                };
                const m = &enc.mb;
                var out_motion: mvpred.Out = .{};
                var skipped = false;
                if (p_slice) {
                    const inter_coding: inter.Coding = .{
                        .shared = &coding,
                        .rc = &rc,
                        .ctx = &ctx,
                        .plane = plane,
                        .search = &enc.search,
                        .vertical = enc.vertical,
                        .hints = starts.slice(),
                    };
                    if (all_skip) {
                        inter.skip(&inter_coding, &out_motion);
                        skipped = true;
                    } else {
                        skipped = codeP(&inter_coding, &out_motion);
                    }
                } else {
                    _ = intra.code(&coding);
                }
                if (m.kind != .i16x16 and m.kind != .ipcm and m.cbp == 0) {
                    // No mb_qp_delta: the QP stays the one before.
                    m.qp = d.qp;
                    m.qp_delta = 0;
                }
                if (use_cabac) {
                    if (p_slice) CabacLayer(cabac.Coder).skipFlag(coder, d, skipped);
                    if (skipped) {
                        coded.skipped += 1;
                    } else {
                        if (enc.pcmWorth(d, !p_slice)) {
                            intra.pcm(&coding);
                            try enc.writePcmCabac(d, !p_slice);
                        } else {
                            CabacLayer(cabac.Coder).macroblock(coder, d, m, &enc.levels, 1, !p_slice);
                        }
                        if (m.kind == .inter) coded.inter += 1 else coded.intra += 1;
                    }
                    d.last_dqp = !skipped and m.kind != .ipcm and (m.cbp != 0 or m.kind == .i16x16) and m.qp_delta != 0;
                    CabacLayer(cabac.Coder).endOfSlice(coder, d.xy == last_xy);
                } else if (skipped) {
                    skip_run += 1;
                    coded.skipped += 1;
                } else {
                    if (p_slice) {
                        writer.ue(skip_run);
                        skip_run = 0;
                    }
                    const mark = writer;
                    if (m.kind == .inter) {
                        layer.writeInter(&writer, d, m, &enc.levels, 1);
                        coded.inter += 1;
                    } else {
                        layer.write(&writer, d, m, &enc.levels, if (p_slice) layer.intra_in_p else layer.intra_in_i);
                        coded.intra += 1;
                    }
                    if (writer.position() - mark.position() >= layer.pcmBits(mark.position())) {
                        writer = mark;
                        intra.pcm(&coding);
                        layer.writePcm(&writer, d, &enc.source, if (p_slice) layer.intra_in_p else layer.intra_in_i);
                        if (m.kind == .inter) {
                            coded.inter -= 1;
                            coded.intra += 1;
                        }
                    }
                }
                enc.keep(d, &ctx, &out_motion);
                d.qp = enc.mb.qp;
                // The QP the macroblock's levels were scaled with; I_PCM's
                // and those without levels count at the row's.
                qp_sum += @intCast(qp);
                step_sum += rate.qstep(@floatFromInt(qp));
            }
            if (writer.overflow or (use_cabac and coder.engine.overflow)) return error.NoRoom;
        }
        var len: usize = undefined;
        if (use_cabac) {
            // The last end_of_slice_flag ended the code, its stop bit and
            // the alignment with it.
            len = try enc.zeroWords(out, coder.engine.at);
        } else {
            if (skip_run > 0) writer.ue(skip_run);
            len = writer.finish();
            if (writer.overflow) return error.NoRoom;
        }
        const mbs: f64 = @floatFromInt(enc.width_mbs * enc.height_mbs);
        coded.bytes = len;
        coded.data_bits = len * 8 - header_bits;
        coded.mean_qp = @as(f64, @floatFromInt(qp_sum)) / mbs;
        return .{ .made = coded, .bits = len * 8 + framing_bits, .mean_step = step_sum / mbs };
    }

    /// Whether the macroblock just coded at `d`'s place is better sent as
    /// I_PCM under CABAC: whether its bins, weighed with the contexts the
    /// last slice of its kind ended with, take more bits than I_PCM.
    fn pcmWorth(enc: *Encoder, d: *const mbm.Dec, intra_slice: bool) bool {
        var estimate: cabac.Estimate = .{ .ctx = &enc.contexts[@intFromBool(!intra_slice)] };
        CabacLayer(cabac.Estimate).macroblock(&estimate, d, &enc.mb, &enc.levels, 1, intra_slice);
        return estimate.bits >= (384 * 8 + pcm_cabac_bits) * cabac.unit;
    }

    /// An I_PCM macroblock under CABAC: its mb_type, which ends the
    /// arithmetic code, its samples on the byte, and the engine started
    /// again after them.
    fn writePcmCabac(enc: *Encoder, d: *const mbm.Dec, intra_slice: bool) Error!void {
        const coder = &enc.coder;
        CabacLayer(cabac.Coder).pcmType(coder, d, intra_slice);
        const out = coder.engine.out;
        var at = coder.engine.at;
        if (at + 384 > out.len) return error.NoRoom;
        for (0..3) |plane| {
            const size: usize = if (plane == 0) 16 else 8;
            const stride = enc.source.stride[plane];
            const from = enc.source.planes[plane] + @as(usize, d.mb_y) * size * stride + @as(usize, d.mb_x) * size;
            for (0..size) |row| {
                @memcpy(out[at..][0..size], from[row * stride ..][0..size]);
                at += size;
            }
        }
        coder.engine.restart(at);
    }

    /// cabac_zero_words after a slice of `len` bytes, as many as the bound
    /// 7.4.2.10 sets on its bins asks for - a 3 goes between each two zero
    /// bytes, so each word counts two bytes at least; the slice's length
    /// with them.
    fn zeroWords(enc: *const Encoder, out: []u8, len: usize) Error!usize {
        const mbs: u64 = @as(u64, enc.width_mbs) * enc.height_mbs;
        // RawMbBits of 4:2:0 at 8 bits is 3072.
        const allowed = 32 * @as(u64, len) / 3 + 3072 * mbs / 32;
        const bins = enc.coder.engine.bins;
        if (bins <= allowed) return len;
        const words: usize = @intCast((bins - allowed) * 3 / 64 + 1);
        if (len + 2 * words > out.len) return error.NoRoom;
        @memset(out[len..][0 .. 2 * words], 0);
        return len + 2 * words;
    }

    /// The macroblock of a P slice coded: P_Skip where its prediction
    /// costs no more than the best vector's and leaves nothing to code;
    /// else intra where Intra_16x16 promises to be near the best
    /// partitions' cost and intra.zig's coding then costs less; else the
    /// best partitions, which are P_Skip after all when they leave nothing
    /// to code at its vector. Whether it is P_Skip; an inter macroblock's
    /// motion in `out`.
    fn codeP(coding: *const inter.Coding, out: *mvpred.Out) bool {
        const skip_mv = inter.skipVector(coding);
        const decision = inter.choose(coding, skip_mv);
        if (decision.skip_cost <= decision.whole.cost) {
            const at_skip = inter.wholeAt(skip_mv);
            inter.code(coding, &at_skip, out);
            if (inter.becomeSkip(coding, &at_skip, skip_mv)) return true;
        }
        const best = decision.best.cost;
        if (intra.estimate16(coding.shared) < best + best / 8) {
            if (intra.code(coding.shared) < best) return false;
        }
        inter.code(coding, &decision.best, out);
        return inter.becomeSkip(coding, &decision.best, skip_mv);
    }

    /// Vectors to start the search of macroblock `xy` from: those the
    /// picture before had at its place, right of it and below it, where
    /// they were inter.
    fn hints(enc: *const Encoder, xy: u32) Hints {
        var found: Hints = .{};
        if (enc.slice_id < 2) return found;
        const before = enc.slice_id - 1;
        const places = [_]u32{ xy, xy + 1, xy + enc.width_mbs };
        for (places) |place| {
            if (place >= enc.infos.len) continue;
            const info = &enc.infos[place];
            if (info.slice != before or info.flags & common.F_INTRA != 0 or info.ref[0][0] < 0) continue;
            found.add(.{ info.mv[0][0][0], info.mv[0][0][1] });
        }
        return found;
    }

    const Hints = struct {
        list: [3][2]i32 = undefined,
        count: usize = 0,

        fn add(found: *Hints, mv: [2]i32) void {
            found.list[found.count] = mv;
            found.count += 1;
        }

        fn slice(found: *const Hints) []const [2]i32 {
            return found.list[0..found.count];
        }
    };

    /// The complexity of the picture taken for `kind`, which rate control
    /// weighs: each macroblock's SATD against its own mean - what an intra
    /// prediction leaves at worst - and for a P picture also against the
    /// reference at no motion and at the motion the macroblock there had,
    /// the least of them; by row into `row_complexity`, and their sum.
    fn measure(enc: *Encoder, kind: Kind) u64 {
        const stride = enc.source.stride[0];
        const reference = &enc.stores[enc.current ^ 1];
        const plane: motion.Plane = .{
            .data = reference.planes[0],
            .stride = reference.stride[0],
            .width = @intCast(reference.width[0]),
            .height = @intCast(reference.height[0]),
        };
        const before = enc.slice_id;
        var total: u64 = 0;
        for (0..enc.height_mbs) |mb_y| {
            var row_total: u64 = 0;
            for (0..enc.width_mbs) |mb_x| {
                const source = enc.source.planes[0] + mb_y * 16 * stride + mb_x * 16;
                var sum: u32 = 0;
                for (0..16) |row| {
                    for (source[row * stride ..][0..16]) |sample| sum += sample;
                }
                const flat: [16 * 16]u8 = @splat(@intCast((sum + 128) >> 8));
                var least = cost.satd(source, stride, &flat, 16, 16, 16);
                if (kind == .p) {
                    const x: i32 = @intCast(mb_x * 16);
                    const y: i32 = @intCast(mb_y * 16);
                    var vectors: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } };
                    const info = &enc.infos[mb_y * enc.width_mbs + mb_x];
                    if (info.slice == before and info.flags & common.F_INTRA == 0) vectors[1] = .{ (info.mv[0][0][0] + 2) >> 2, (info.mv[0][0][1] + 2) >> 2 };
                    for (vectors) |vector| {
                        const samples, const samples_stride = motion.block(plane, x + vector[0], y + vector[1], 16, 16, &enc.search.window);
                        least = @min(least, cost.satd(source, stride, samples, samples_stride, 16, 16));
                    }
                }
                row_total += least;
            }
            enc.row_complexity[mb_y] = row_total;
            total += row_total;
        }
        return total;
    }

    /// What later macroblocks, the next picture and the deblocking filter
    /// need of the macroblock just coded, as the decoder keeps it; an
    /// inter macroblock's motion is `out`.
    fn keep(enc: *Encoder, d: *const mbm.Dec, ctx: *const mvpred.Ctx, out: *const mvpred.Out) void {
        const m = &enc.mb;
        const info = &enc.infos[d.xy];
        const is_intra = m.kind != .inter;
        const pcm = m.kind == .ipcm;
        // The deblocking filter takes I_PCM's QP as 0.
        const qp: i32 = if (pcm) 0 else m.qp;
        info.* = .{
            .slice = enc.slice_id,
            .kind = m.kind,
            .flags = common.F_DONE | (if (is_intra) common.F_INTRA else 0) | (if (pcm) common.F_PCM else 0) | (if (m.skip) common.F_SKIP else 0) | (if (m.t8x8) common.F_T8X8 else 0),
            .qp = @intCast(qp),
            .qpc = .{
                @intCast(mbm.chromaQp(qp, enc.pps.chroma_qp_offset[0], 0)),
                @intCast(mbm.chromaQp(qp, enc.pps.chroma_qp_offset[1], 0)),
            },
            .cbp = m.cbp,
            .chroma_mode = if (is_intra and !pcm) m.chroma_mode else 0,
            .cbf_dc = m.cbf_dc,
            .i_modes = m.i_modes,
            .nnz = m.nnz,
            .nz8 = m.nz8,
            .filter = enc.slice.disable_deblocking,
            .alpha_off = enc.slice.alpha_offset,
            .beta_off = enc.slice.beta_offset,
        };
        if (is_intra) return;
        for (0..2) |list| {
            for (0..16) |block| {
                for (0..2) |axis| info.mvd[list][block][axis] = @intCast(@min(@abs(m.mvd[list][block][axis]), 127));
            }
            for (0..4) |b8| {
                const ref = out.ref[list][b8];
                info.ref[list][b8] = ref;
                info.ref_id[list][b8] = if (ref >= 0) mvpred.refPic(ctx, d, list, ref).id() else 0;
            }
            for (0..16) |block| {
                const b8 = (block >> 3) * 2 + ((block & 3) >> 1);
                const used = out.ref[list][b8] >= 0;
                info.mv[list][block] = if (used) .{ @intCast(out.mv[list][block][0]), @intCast(out.mv[list][block][1]) } else .{ 0, 0 };
            }
        }
    }

    /// The decoder's deblocking filter over the reconstruction.
    fn filter(enc: *Encoder) void {
        const store = &enc.stores[enc.current];
        const db: deblock.Db = .{
            .store = store,
            .infos = enc.infos,
            .width = enc.width_mbs,
            .rows = enc.height_mbs,
            .mbaff = false,
            .field_pic = false,
            .bottom = false,
            .first_slice = enc.slice_id,
            .cat = 1,
            .mbh_c = 8,
            .depth_y = 8,
            .depth_c = 8,
        };
        deblock.Deblock(u8).picture(&db);
        store.progress = enc.height_mbs;
    }

    /// The picture copied into `source`, its last column and row repeated
    /// out to whole macroblocks.
    fn copySource(enc: *Encoder, picture: *const rtg.RtgYuv) void {
        const width = enc.width;
        const height = enc.height;
        const stride = enc.source.stride[0];
        const luma = enc.source_memory;
        for (0..enc.height_mbs * 16) |row| {
            const from = picture.y + @as(usize, @min(row, height - 1)) * picture.y_pitch;
            const to = luma + row * stride;
            @memcpy(to[0..width], from[0..width]);
            @memset(to[width..stride], from[width - 1]);
        }
        const half_width = width / 2;
        const half_height = height / 2;
        const chroma_stride = enc.source.stride[1];
        const cb = luma + stride * enc.height_mbs * 16;
        const cr = cb + chroma_stride * enc.height_mbs * 8;
        for (0..enc.height_mbs * 8) |row| {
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
const vp = sdk.videoparse;
const Decoder = @import("../decoder.zig").Decoder;

const TestMemory = struct {
    fn alloc(_: *anyopaque, len: usize, clear: bool) ?[*]u8 {
        const memory = testing.allocator.alignedAlloc(u8, .@"16", len) catch return null;
        if (clear) @memset(memory, 0);
        return memory.ptr;
    }
    fn free(_: *anyopaque, memory: [*]u8, len: usize) void {
        const block: []align(16) u8 = @alignCast(memory[0..len]);
        testing.allocator.free(block);
    }
};

/// `slice_data`, without a header, handed to the decoder as the events
/// videoparse.library would give for the encoder's parameter sets and
/// slice header; the decoded picture's planes compared with the
/// encoder's reconstruction.
fn decodeAndCompare(enc: *Encoder, dec: *Decoder, slice_data: []const u8, uid: u32) !void {
    const sequence: vp.VideoSequence = .{ .h264_sps = &enc.sps };
    try dec.event(&.{ .kind = vp.VPEV_SEQUENCE, .sequence = &sequence });
    const picture: vp.VideoPicture = .{ .slot = 0, .structure = 3, .idr = true, .reference = true, .uid = uid, .h264_sps = &enc.sps, .h264_pps = &enc.pps };
    try dec.event(&.{ .kind = vp.VPEV_PICTURE, .slot = 0, .picture = &picture });
    const slice: vp.VideoSlice = .{ .rbsp = slice_data.ptr, .rbsp_bytes = @intCast(slice_data.len), .h264 = &enc.slice };
    try dec.event(&.{ .kind = vp.VPEV_SLICE, .slice = &slice });
    try dec.event(&.{ .kind = vp.VPEV_DECODE });
    try dec.event(&.{ .kind = vp.VPEV_SHOW, .slot = 0 });
    const decoded = dec.next() orelse return error.NoPicture;
    try testing.expectEqual(@as(u32, 0), dec.slice_errors);
    const mine = enc.reconstruction();
    for (0..3) |plane| {
        const len = mine.stride[plane] * mine.height[plane];
        try testing.expectEqualSlices(u8, mine.planes[plane][0..len], decoded.planes[plane][0..len]);
    }
    dec.release();
    try dec.event(&.{ .kind = vp.VPEV_FREE, .slot = 0 });
    while (dec.giveBack()) |_| {}
}

test "slices of gradients, noise and edges decoded by the decoder as they were reconstructed, NV12 and I420, CAVLC and CABAC, 4x4 and 8x8 transforms, I_PCM among them" {
    var ctx: u8 = 0;
    const env: Env = .{ .ctx = &ctx, .alloc = TestMemory.alloc, .free = TestMemory.free };
    const width = 72;
    const height = 40;
    var luma: [width * height]u8 = undefined;
    var nv12: [width * height / 2]u8 = undefined;
    var cb: [width * height / 4]u8 = undefined;
    var cr: [width * height / 4]u8 = undefined;
    var prng = std.Random.DefaultPrng.init(264);
    const random = prng.random();
    const dec = Decoder.create(env) orelse return error.OutOfMemory;
    defer dec.destroy();
    var uid: u32 = 1;
    var eights: u32 = 0;
    const Way = struct { profile: Profile, cavlc: bool = false };
    for ([_]Way{ .{ .profile = .baseline }, .{ .profile = .main }, .{ .profile = .high }, .{ .profile = .high, .cavlc = true } }) |way| for ([_]u8{ 0, 10, 22, 34, 51 }) |qp| {
        const enc = try Encoder.create(env, .{ .width = width, .height = height, .qp = qp, .gop = 1, .profile = way.profile, .cavlc = way.cavlc });
        defer enc.destroy();
        const out = try testing.allocator.alloc(u8, enc.mostBytes());
        defer testing.allocator.free(out);
        for (0..3) |kind| {
            for (0..height) |y| {
                for (0..width) |x| {
                    luma[y * width + x] = switch (kind) {
                        0 => @intCast((x * 3 + y * 2) & 255),
                        1 => random.int(u8),
                        else => if ((x / 9 + y / 7) & 1 == 0) 16 else 235,
                    };
                }
            }
            for (0..height / 2) |y| {
                for (0..width / 2) |x| {
                    const blue: u8 = switch (kind) {
                        0 => @intCast(64 + x * 2),
                        1 => random.int(u8),
                        else => if (x < width / 4) 90 else 200,
                    };
                    const red: u8 = @intCast((y * 11 + x) & 255);
                    cb[y * width / 2 + x] = blue;
                    cr[y * width / 2 + x] = red;
                    nv12[y * width + 2 * x] = blue;
                    nv12[y * width + 2 * x + 1] = red;
                }
            }
            const as_nv12: rtg.RtgYuv = .{ .y = &luma, .cb = &nv12, .y_pitch = width, .c_pitch = width, .layout = rtg.RTGYUV_NV12 };
            const as_i420: rtg.RtgYuv = .{ .y = &luma, .cb = &cb, .cr = &cr, .y_pitch = width, .c_pitch = width / 2, .layout = rtg.RTGYUV_I420 };
            for ([_]*const rtg.RtgYuv{ &as_nv12, &as_i420 }) |picture| {
                const plan = try enc.begin(picture);
                try testing.expectEqual(Kind.idr, plan.kind);
                const coded = try enc.encode(out, 0);
                try decodeAndCompare(enc, dec, out[0..coded.bytes], uid);
                uid += 1;
                var pcm: u32 = 0;
                for (enc.infos) |info| pcm += @intFromBool(info.kind == .ipcm);
                // Noise at QP 0 is worth more bits than its samples, a
                // gradient at any QP far fewer.
                if (kind == 1 and qp == 0) try testing.expect(pcm > 0);
                if (kind == 0) try testing.expectEqual(@as(u32, 0), pcm);
                for (enc.infos) |info| eights += @intFromBool(info.kind == .i8x8);
            }
        }
        // High takes Intra_8x8 somewhere, the others never.
        if (way.profile != .high) try testing.expectEqual(@as(u32, 0), eights);
        if (way.profile == .high and qp == 51) {
            try testing.expect(eights > 0);
            eights = 0;
        }
    };
}
