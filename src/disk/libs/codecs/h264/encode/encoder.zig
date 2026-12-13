// SPDX-License-Identifier: MIT
//! The H.264 encoder: pictures in, each coded as one slice - an IDR
//! picture's I slice where the scene changes and `gop` pictures after
//! the last, a P slice from the picture before between them - its RBSP
//! out; and the picture a decoder makes of it kept, deblocked, as the
//! next picture's reference.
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
//! NV12 or I420. `begin` measures it for rate control (`measureRow`) and
//! asks videoencode.library's rate control (RatePicture) for its QP. Each macroblock is analysed - its kind,
//! prediction and levels chosen, its samples reconstructed - in an I
//! slice by intra.zig; in a P slice by inter.zig - its partitions and
//! vectors chosen, P_Skip taken where it leaves nothing to code - unless
//! intra.zig's coding of it costs less. The choices weigh the bits of the
//! syntax they add by rates.zig: CAVLC's code lengths, or CABAC's bins
//! with the contexts the last slice of the kind ended with. A macroblock
//! whose layer would take as many bits as its samples is sent as I_PCM:
//! under CAVLC when, written on trial, it takes as many as I_PCM after
//! the most alignment, under CABAC once its bins were weighed so
//! (`pcmWorth`). The macroblocks are written in raster order by layer.zig
//! (CAVLC), a run of P_Skip macroblocks as the mb_skip_run before the
//! next coded one, or by cabac_layer.zig (CABAC), each with its
//! mb_skip_flag and end_of_slice_flag. A macroblock is coded at its row's
//! QP, which rate control may move from row to row; its mb_qp_delta is
//! settled as it is written, against the macroblock written before, and
//! one that sends none keeps that one's QP, as the decoder does. Under an
//! average bit rate a picture that takes more than the decoder's buffer
//! holds is coded again, coarser (`encode`). The encoder works through the
//! decoder's own records: an `mbm.Dec` placed on each macroblock finds its
//! neighbours, the `mbm.Mb` holds what the macroblock is as the decoder
//! would read it, and each macroblock's `MbInfo` is kept as the decoder
//! keeps it. The decoder's deblocking filter runs over the reconstruction
//! as the macroblocks are written (below), and the picture is then the
//! decoded one and the next one's reference: its luma, kept with margins
//! round it as wide as the motion search reads past its edges, is the
//! reference's whole samples as it is, and its half samples are worked
//! out once for the search where it reads them (motion.zig's
//! `Reference`).
//!
//! **On every core.** The macroblocks are analysed on lanes (`Lane`): one
//! on each core `useCores` offers, and the caller's. A lane takes the
//! next row no lane has, and analyses each of its macroblocks once the
//! row above is two macroblocks further - the neighbours above, above
//! left and above right are then there, as they are in raster order. A
//! macroblock analysed waits in a slot (`Slot`) to be written; whichever
//! lane finds the next one in raster order analysed and no lane writing
//! writes all it can, so the writing follows the analysis on whichever
//! core is free. The deblocking filter follows the writing the same way
//! (`tryFilter`): a macroblock is filtered, in raster order, once it is
//! written - its QP is then the one the decoder reads, and so are those
//! of the macroblocks left of it and above it - and the macroblock below
//! right of it is analysed, the one right of it on the last row: every
//! macroblock whose prediction reads unfiltered the samples its edges
//! change, its own and those of the macroblocks left of it and above it,
//! is then analysed. A row is so filtered a row or two behind the
//! analysis, while its samples are still in the caches, rather than in a
//! pass of its own over the whole picture once it is coded; and once a
//! row is filtered the one above it is final, and where the picture is
//! the next one's reference the luma's margins beside that row are made
//! (`makeMargins`). A lane that must wait - for the row above, a free
//! slot or its row's QP - writes or filters meanwhile, or sleeps. Nothing
//! a macroblock is analysed from depends on which lane takes it or when:
//! the stream is the same on one core as on many. Where rate control
//! moves the QP from row to row, a row's QP follows from the bits of the
//! rows up to `row_lag` rows before it - an eighth of the picture's rows,
//! from one to eight - so that many rows may be analysed ahead of the
//! writing. The complexity and the reference's half samples are worked
//! out on the lanes too, a row at a time (`eachRow`).
//!
//! **Speed** (`Options.speed`, `presets`) is how far the motion search
//! looks, which partitions it searches, and whether Intra_4x4 is weighed
//! in P pictures.
//!
//! Memory is the caller's (`Env`), all of it made when the encoder is (a
//! lane's when `useCores` is called): two pictures' samples - the one
//! being coded and its reference, which swap, their luma with its
//! margins - the source, what is kept of each macroblock, the reference's
//! half-sample planes where the search reads them, and each lane's work
//! and the slots.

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
const Rates = @import("rates.zig").Rates;
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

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

/// How the QP is chosen: every macroblock at the QP given, or an
/// average bit rate within a buffer (videoencode.library's rate
/// control).
pub const RateControl = enum { constant_qp, average };

/// What a picture's model of bits starts from, bits times step over
/// complexity, for I and for P pictures: a first guess, which the first
/// picture of each kind replaces.
const first_coeff = [2]f64{ 1.2, 1.0 };
/// A complexity of nothing is still some bits: a floor per macroblock.
const least_complexity: f64 = 64;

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
    /// An IDR picture at least every `gop` pictures - and where the
    /// scene changes -, P pictures between: 1 codes every picture as an
    /// IDR picture.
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
    /// The pictures come at times of their own, each told by `showAt` before
    /// `begin` - a screen recorded only when it changed -, at most
    /// `rate_num / rate_den` a second: under `average` the bit rate is
    /// spent by the time between them, and an IDR picture comes once
    /// `gop` pictures' time has passed as well (videoencode.library's
    /// VERATEF_TIMES).
    frame_times: bool = false,
    /// Main and High written with CAVLC rather than CABAC: a little less
    /// work for some tenth more bits.
    cavlc: bool = false,
    /// How much work a picture is worth, from 0, the least, to 3, the
    /// most: how far and how finely the motion search looks, which
    /// partitions it tries, which intra predictions are weighed in P
    /// pictures (`presets`).
    speed: u2 = 2,
    /// What the choices are weighed with and the QP chosen by: needed,
    /// and open as long as the encoder is.
    veb: ?*VideoEncodeBase = null,
};

/// What each speed does.
pub const Preset = struct {
    search: motion.Effort,
    shapes: inter.Shapes,
    /// The 8x8 blocks searched only where the whole macroblock's SATD is
    /// at least this many steps of the quantiser (0: everywhere).
    split_steps: u16,
    /// Intra_4x4 weighed in P pictures without 8x8 transforms: where
    /// Intra_8x8 is weighed, Intra_4x4 in a P picture costs more work
    /// than it saves bits.
    nxn_in_p: bool,
    /// Intra_8x8 weighed in P pictures where the picture has 8x8
    /// transforms.
    eight_in_p: bool = true,
    /// 8x8 transforms weighed for an inter macroblock's residual where
    /// the picture has them.
    inter_8x8: bool = true,
};

/// Speed 0, for recording as it happens: the whole macroblock alone,
/// searched a few steps out in whole samples only - the half-sample
/// planes are then not made at all -, an intra macroblock in a P picture
/// Intra_16x16 alone, and an inter one's residual in 4x4 transforms
/// alone. 1: the same search, then at the half and quarter samples
/// beside the best rather than all around it, Intra_8x8 and 8x8
/// transforms weighed in P pictures that have them. 2: the 8x8 blocks
/// too where the whole is predicted poorly, and the halves where those
/// are worth it; a farther search, all around the best half and quarter
/// sample; Intra_4x4 in P pictures without 8x8 transforms. 3: the 8x8
/// blocks and the halves everywhere, the farthest search.
///
/// What speed 0 leaves out was weighed by its bits for the same picture
/// against the time it saves on a Compute Module 5 (High, 1080p, three
/// cores): the half and quarter samples 28% more bits for 26% of the
/// time, most of it the half-sample planes, whose making is bound by the
/// memory's speed however many cores make them; Intra_8x8 in P pictures
/// 6% for 7%; 8x8 transforms of inter macroblocks 2% for 4%. Kept: the
/// deblocking filter - without, a third more bits for 14% -, P_Skip
/// weighed after the search - tried first, 8% more bits for nothing -,
/// and the hexagon before the diamond - without, 4% more bits for under
/// 1%.
pub const presets = [4]Preset{
    .{ .search = .{ .steps = 8, .sub_square = false, .fine = .whole }, .shapes = .whole, .split_steps = 0, .nxn_in_p = false, .eight_in_p = false, .inter_8x8 = false },
    .{ .search = .{ .steps = 8, .sub_square = false }, .shapes = .whole, .split_steps = 0, .nxn_in_p = false },
    .{ .search = .{ .steps = 24 }, .shapes = .all, .split_steps = 32, .nxn_in_p = true },
    .{ .search = .{ .steps = 32 }, .shapes = .every, .split_steps = 0, .nxn_in_p = true },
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
/// The macroblocks a lane filters at least, once it has analysed one: the
/// filter's code and data and the analysis's take turns in the caches
/// less often.
const filter_batch = 16;
/// Room for the slice header in front of the slice data.
const header_room = 64;
/// The bits a slice's NAL unit takes around its RBSP in a byte stream: a
/// start code with its zero_byte, and the NAL unit header. Rate control
/// counts them with the slice's.
const framing_bits = 40;

/// What one lane of the analysis works in, its own, so that lanes work
/// side by side: its place in the picture's macroblocks, the
/// predictions weighed, the decoder's scratch, the search's samples.
const Lane = struct {
    dec: mbm.Dec = undefined,
    work: intra.Work = .{},
    scratch: recon.Scratch = .{},
    search: motion.Work = .{},
    /// What the half samples of the reference are worked out in
    /// (`motion.Reference.rowsLen`), where they are (`halfSamples`).
    half_rows: []i16 = &.{},
    /// A macroblock written on trial with CAVLC, to weigh it against
    /// I_PCM.
    trial: [trial_room]u8 = undefined,
    /// The lane to `Cores`: a worker's number, or `workers` for the
    /// caller's.
    who: u32 = 0,
    enc: *Encoder,
};

/// A macroblock analysed, to be written: what the layer writes, whether
/// it is P_Skip, and the QP its levels were scaled with - its row's.
const Slot = struct {
    mb: mbm.Mb = .{},
    levels: intra.Levels = .{},
    skipped: bool = false,
    qp: i32 = 0,
};

/// Work done a row of macroblocks at a time on every lane, outside a
/// slice's coding (`eachRow`).
const RowWork = enum {
    /// The complexity of the picture taken, for an I or a P picture.
    measure_i,
    measure_p,
    /// The reference's half samples.
    fill_half,
};

/// A slice as it is coded: what the lanes share, and the writer's state.
const Pass = struct {
    p_slice: bool = false,
    all_skip: bool = false,
    ctx: mvpred.Ctx = undefined,
    /// The next row a lane takes, the macroblocks written, whether a lane
    /// writes, the rows whose QP is known, the lanes on other cores that
    /// ended.
    next_row: u32 = 0,
    written: u32 = 0,
    writing: bool = false,
    qp_rows: u32 = 0,
    lanes_ended: u32 = 0,
    /// The macroblocks filtered, in raster order, and whether a lane
    /// filters; whether the picture is the next one's reference, whose
    /// luma's margins are made as its rows are final.
    filtered: u32 = 0,
    filtering: bool = false,
    margins: bool = false,
    /// The writer's: CAVLC's bits and run of P_Skip, what it counted.
    writer: Writer = undefined,
    skip_run: u32 = 0,
    coded: Coded = undefined,
    qp_sum: u64 = 0,
    step_sum: f64 = 0,
    complexity_done: u64 = 0,
    last_xy: u32 = 0,
    /// The buffer ran out: nothing more is written.
    failed: bool = false,
};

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
    /// Each row's complexity (`measureRow`) of the picture `begin` took;
    /// and of a P picture what SceneCut weighs besides: each row's
    /// complexity as an IDR picture's, and against the reference alone.
    row_complexity: []u64 = &.{},
    row_cut: [][2]u64 = &.{},
    /// Each picture's brightness reduced, the one before kept, for the
    /// scene cuts (MeasureCut), and the memory of the two: none where
    /// every picture is an IDR picture.
    cuts: ve.VeCutMeasure = .{},
    cut_planes: []u8 = &.{},
    /// The number of the slice being coded, never given twice: a
    /// macroblock of an earlier picture is no neighbour.
    slice_id: u32 = 0,
    /// The other cores, when there are any (`useCores`).
    cores: ?*const common.Cores = null,
    /// What the macroblocks are analysed with: a lane for each core, the
    /// caller's last.
    lanes: []Lane = &.{},
    /// The macroblocks analysed and not yet written, each in the slot of
    /// its number modulo their count: room for the rows the lanes work
    /// on, and one more.
    slots: []Slot = &.{},
    /// Each row's macroblocks analysed so far, and its QP.
    row_done: []u32 = &.{},
    row_qps: []i32 = &.{},
    /// Rows by which the QP of a row follows the bits written (RateRow):
    /// how far the lanes may work ahead of the writing when rate control
    /// moves the QP from row to row.
    row_lag: u32 = 1,
    /// The slice as it is coded.
    pass: Pass = .{},
    /// Work done a row at a time (`eachRow`): what, the next row a lane
    /// takes, the lanes on other cores that ended.
    row_work: RowWork = .measure_i,
    row_next: u32 = 0,
    rows_ended: u32 = 0,
    /// The picture the deblocking filter works on, the one being coded.
    db: deblock.Db = undefined,
    /// The macroblock being written, placed as the decoder places it.
    dec: mbm.Dec = undefined,
    /// The reference picture's luma as the search reads it - its whole
    /// samples the picture's own luma, its half samples made once a
    /// picture is coded that a P picture follows, where the search reads
    /// them (`halfSamples`) -; the half samples' planes; how hard to
    /// search it.
    reference: motion.Reference = undefined,
    reference_memory: ?[*]u8 = null,
    reference_len: usize = 0,
    effort: motion.Effort = .{},
    /// What the speed asks for.
    preset: Preset = presets[2],
    /// What the choices are weighed with: the distortions, the motion
    /// search, the rate control.
    veb: *VideoEncodeBase,
    control: ve.VeRateControl = undefined,
    /// Lambda by QP in cost.zig's sixteenths, the quantiser's step by QP,
    /// and a CABAC bin's bits by its context's byte and its value in
    /// 1/256 of a bit (cabac.zig's `Estimate`): made once.
    lambdas: [52]u32 = undefined,
    steps: [52]f64 = undefined,
    bin_costs: [128]u32 = undefined,
    /// Pictures coded since the last IDR picture, and the IDR pictures
    /// coded: the next one's idr_pic_id.
    since_idr: u32 = 0,
    idrs: u32 = 0,
    /// Under `frame_times`: when the next picture is shown (`showAt`), and
    /// when the last one planned was, in microseconds.
    shown_us: i64 = 0,
    planned_us: i64 = 0,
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
        const veb = options.veb orelse return error.Unsupported;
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
            .veb = veb,
        };
        veb.InitRateControl(&enc.control, &.{
            .mode = if (options.rate_control == .average) ve.VERATE_AVERAGE else ve.VERATE_CONSTANT,
            .scale = ve.VERATE_QP,
            .quantiser = options.qp,
            .bit_rate = bit_rate,
            .buffer = if (options.buffer_bits != 0) @floatFromInt(options.buffer_bits) else bit_rate,
            .rate = pictures_per_second,
            .gop = options.gop,
            .least = options.qp_min,
            .most = options.qp_max,
            .flags = (if (options.row_qp) ve.VERATEF_ROWS else 0) | (if (options.frame_times) ve.VERATEF_TIMES else 0),
            .first_coeff = first_coeff,
            .least_complexity = least_complexity,
        });
        enc.lambdas = cost.lambdas(veb);
        for (&enc.steps, 0..) |*step, qp| step.* = veb.QpStep(@floatFromInt(qp));
        veb.CabacBinCosts(ve.VECABAC_RANGE, cabac.unit, &enc.bin_costs);
        enc.row_lag = @max(1, @min(8, height_mbs / 8));
        enc.preset = presets[options.speed];
        enc.effort = enc.preset.search;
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
        // A picture's luma kept with the margins the search reads past its
        // edges: as a reference it is read where it is.
        const padded = motion.Reference.planeBytes(width, height);
        var halves: ?[*]u8 = null;
        if (enc.halfSamples()) {
            const reference_len = 3 * padded;
            halves = env.alloc(env.ctx, reference_len, false) orelse return error.NoMemory;
            enc.reference_memory = halves;
            enc.reference_len = reference_len;
        }
        for (&enc.stores) |*store| {
            const memory = env.alloc(env.ctx, padded + 2 * chroma, false) orelse return error.NoMemory;
            store.memory = memory;
            store.memory_len = padded + 2 * chroma;
            const kept = motion.Reference.place(memory, halves, width, height);
            store.planes = .{ memory + kept.origin, memory + padded, memory + padded + chroma };
            store.stride = .{ kept.stride, width / 2, width / 2 };
            store.width = .{ width, width / 2, width / 2 };
            store.height = .{ height, height / 2, height / 2 };
            store.fields = 3;
            store.frame_coded = true;
        }
        // The first picture's is never read: it is an IDR picture.
        enc.reference = motion.Reference.place(enc.stores[enc.current ^ 1].memory.?, halves, width, height);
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
        enc.row_cut = env.slice([2]u64, enc.height_mbs) orelse return error.NoMemory;
        if (enc.gop > 1) {
            enc.cut_planes = env.slice(u8, enc.veb.InitCutMeasure(&enc.cuts, enc.width, enc.height)) orelse return error.NoMemory;
            if (enc.cut_planes.len != 0) enc.cuts.planes = enc.cut_planes.ptr;
        }
        enc.row_done = env.slice(u32, enc.height_mbs) orelse return error.NoMemory;
        enc.row_qps = env.slice(i32, enc.height_mbs) orelse return error.NoMemory;
        try enc.allocateLanes(1);
    }

    /// Whether the reference's half samples are made: where there are P
    /// pictures and their search goes past the whole sample. A search of
    /// whole samples alone reads none - every vector of its pictures is
    /// whole, P_Skip's too: a median of whole vectors, or one of them.
    fn halfSamples(enc: *const Encoder) bool {
        return enc.gop > 1 and enc.effort.fine != .whole;
    }

    pub fn destroy(enc: *Encoder) void {
        const env = enc.env;
        for (&enc.stores) |*store| {
            if (store.memory) |memory| env.free(env.ctx, memory, store.memory_len);
        }
        if (enc.source_len != 0) env.free(env.ctx, enc.source_memory, enc.source_len);
        if (enc.reference_memory) |memory| env.free(env.ctx, memory, enc.reference_len);
        env.freeSlice(MbInfo, enc.infos);
        env.freeSlice(u64, enc.row_complexity);
        env.freeSlice([2]u64, enc.row_cut);
        env.freeSlice(u8, enc.cut_planes);
        env.freeSlice(u32, enc.row_done);
        env.freeSlice(i32, enc.row_qps);
        enc.freeLanes();
        env.freeSlice(Slot, enc.slots);
        env.free(env.ctx, @ptrCast(enc), @sizeOf(Encoder));
    }

    /// The macroblocks analysed on `cores` as well as on the caller's:
    /// a lane for each, up to a lane a row. The stream is the same
    /// whatever the cores. Before the first `begin`; on failure the
    /// encoder stays on the caller's core.
    pub fn useCores(enc: *Encoder, cores: *const common.Cores) Error!void {
        const count = @min(cores.workers + 1, enc.height_mbs);
        if (count < 2) return;
        enc.allocateLanes(count) catch |failure| {
            try enc.allocateLanes(1);
            return failure;
        };
        enc.cores = cores;
        for (enc.lanes[0 .. count - 1], 0..) |*lane, worker| lane.who = @intCast(worker);
        enc.lanes[count - 1].who = cores.workers;
    }

    /// `count` lanes, and slots for them.
    fn allocateLanes(enc: *Encoder, count: u32) Error!void {
        const env = enc.env;
        enc.freeLanes();
        env.freeSlice(Slot, enc.slots);
        enc.slots = &.{};
        enc.cores = null;
        enc.lanes = env.slice(Lane, count) orelse return error.NoMemory;
        for (enc.lanes) |*lane| lane.* = .{ .enc = enc };
        if (enc.halfSamples()) {
            for (enc.lanes) |*lane| lane.half_rows = env.slice(i16, motion.Reference.rowsLen(enc.width_mbs * 16)) orelse return error.NoMemory;
        }
        const total = enc.width_mbs * enc.height_mbs;
        enc.slots = env.slice(Slot, @min(total, (count + 1) * enc.width_mbs)) orelse return error.NoMemory;
    }

    /// The lanes freed, and what each works in.
    fn freeLanes(enc: *Encoder) void {
        const env = enc.env;
        for (enc.lanes) |*lane| env.freeSlice(i16, lane.half_rows);
        env.freeSlice(Lane, enc.lanes);
        enc.lanes = &.{};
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

    /// The buffer's state under an average bit rate (the rate control): the
    /// least it was left with after a picture and the most it would have
    /// held, in bits.
    pub fn bufferRange(enc: *const Encoder) [2]f64 {
        return .{ enc.control.least_fill, enc.control.most_fill };
    }

    /// Whether rate control moves the QP from row to row.
    fn rowsFollow(enc: *const Encoder) bool {
        return enc.control.settings.flags & ve.VERATEF_ROWS != 0;
    }

    /// The picture `begin` takes next is shown at `time_us`, in
    /// microseconds, under `frame_times`: its time from the one before
    /// brings its bits, and decides with the pictures counted whether an
    /// IDR picture is due.
    pub fn showAt(enc: *Encoder, time_us: i64) void {
        enc.shown_us = time_us;
    }

    /// `picture` taken to be coded next: its kind decided - an IDR
    /// picture first, where the scene changes (MeasureCut, on its
    /// brightness reduced, and SceneCut on the rows' measures both) and
    /// `gop` pictures after the last - or under `frame_times` `gop`
    /// pictures' time (`showAt`) -, a P picture between - and its QP,
    /// and both said in `slice` for the header writer.
    /// `picture` is the encoder's size, 8 bits deep, NV12 or I420; it is
    /// copied.
    pub fn begin(enc: *Encoder, picture: *const rtg.RtgYuv) Error!Plan {
        if (picture.depth != 8) return error.Unsupported;
        if (picture.layout != rtg.RTGYUV_NV12 and picture.layout != rtg.RTGYUV_I420) return error.Unsupported;
        enc.copySource(picture);
        var due = !enc.coded_any or enc.since_idr >= enc.gop;
        if (enc.control.settings.flags & ve.VERATEF_TIMES != 0) {
            if (enc.coded_any and enc.veb.RateElapsed(&enc.control, @as(f64, @floatFromInt(enc.shown_us - enc.planned_us)) / 1e6)) due = true;
            enc.planned_us = enc.shown_us;
        }
        enc.eachRow(if (due) .measure_i else .measure_p);
        var complexity: u64 = 0;
        for (enc.row_complexity) |row_complexity| complexity += row_complexity;
        // A P picture that starts a new scene is coded as an IDR picture:
        // its brightness reduced is a cut, and its own measures, against
        // the reference where each macroblock lies and where its last
        // motion points, say so too.
        var key_complexity: u64 = 0;
        var difference: u64 = 0;
        if (!due) {
            for (enc.row_cut) |row_cut| {
                key_complexity += row_cut[0];
                difference += row_cut[1];
            }
        }
        const measured = enc.veb.MeasureCut(&enc.cuts, enc.source.planes[0], enc.source.stride[0], !due);
        enc.veb.KeepCutPicture(&enc.cuts);
        const cut = measured and enc.veb.SceneCut(key_complexity, complexity, difference);
        if (cut) {
            for (enc.row_complexity, enc.row_cut) |*row_complexity, row_cut| row_complexity.* = row_cut[0];
            complexity = key_complexity;
        }
        const kind: Kind = if (due or cut) .idr else .p;
        const rate_kind = if (cut) ve.VERATE_CUT else if (kind == .idr) ve.VERATE_KEY else ve.VERATE_INTER;
        const qp = enc.veb.RatePicture(&enc.control, complexity, rate_kind, enc.width_mbs * enc.height_mbs, enc.height_mbs);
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
        while (!enc.veb.RateFits(&enc.control, coded.bits)) {
            if (!enc.veb.RateCoarser(&enc.control)) {
                if (plan.kind != .p or all_skip) break;
                all_skip = true;
            }
            coded = try enc.codeSlice(plan, out, header_bits, all_skip);
        }
        // Filtered as it was written: the picture is whole.
        store.progress = enc.height_mbs;
        // The reference of the next picture, unless that is an IDR one:
        // the picture's luma as it is, its margins made as it was
        // filtered, and the half samples worked out from it.
        if (enc.referenceFollows(plan)) {
            enc.reference.useWhole(store.memory.?);
            if (enc.halfSamples()) enc.eachRow(.fill_half);
        }
        enc.veb.RateCoded(&enc.control, coded.bits, coded.mean_step);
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

    /// Whether the picture `plan` codes is the next one's reference: unless
    /// the next one is an IDR picture.
    fn referenceFollows(enc: *const Encoder, plan: Plan) bool {
        const coded_since_idr = if (plan.kind == .idr) 1 else enc.since_idr + 1;
        return coded_since_idr < enc.gop;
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
        const p_slice = plan.kind == .p;
        const reference = &enc.stores[enc.current ^ 1];
        enc.lists[0][0] = if (p_slice) .{ .store = reference, .structure = 3 } else .{};
        const pass = &enc.pass;
        pass.* = .{
            .p_slice = p_slice,
            .all_skip = all_skip,
            .ctx = .{ .lists = &enc.lists, .cur = store, .structure = 3 },
            .writer = Writer.after(out, header_bits),
            .coded = .{ .kind = plan.kind, .bytes = 0, .data_bits = 0, .qp = enc.slice.qp, .mean_qp = 0 },
            .last_xy = enc.width_mbs * enc.height_mbs - 1,
            .margins = enc.referenceFollows(plan),
        };
        const dec: mbm.Dec = .{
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
        enc.dec = dec;
        enc.dec.qp = enc.slice.qp;
        for (enc.lanes) |*lane| lane.dec = dec;
        enc.db = .{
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
        const coder = &enc.coder;
        const kind_index = @intFromBool(p_slice);
        if (enc.pps.cabac) {
            // cabac_alignment_one_bit up to the byte.
            const writer = &pass.writer;
            while (!writer.byteAligned()) writer.flag(true);
            writer.flush();
            if (writer.overflow) return error.NoRoom;
            coder.engine = cabac.Engine.init(out, writer.position() / 8);
            cabac.initContexts(&coder.ctx, !p_slice, enc.slice.cabac_init_idc, enc.slice.qp);
            if (!enc.contexts_known[kind_index]) enc.contexts[kind_index] = coder.ctx;
            enc.dec.last_dqp = false;
            enc.rates = Rates.ofContexts(&enc.contexts[kind_index], &enc.bin_costs, !p_slice);
        } else {
            enc.rates = Rates.cavlc(!p_slice);
        }
        // The rows' QPs: the first `row_lag` rows' the picture's, each
        // after them as rate control finds it once the rows `row_lag`
        // before it are written.
        @memset(enc.row_done, 0);
        const first_qp = enc.veb.RateRow(&enc.control, 0, 0, 0);
        @memset(enc.row_qps, first_qp);
        pass.qp_rows = if (enc.rowsFollow()) @min(enc.height_mbs, enc.row_lag) else enc.height_mbs;

        enc.analyseAll();
        if (pass.failed) return error.NoRoom;
        var coded = pass.coded;
        var len: usize = undefined;
        if (enc.pps.cabac) {
            // The last end_of_slice_flag ended the code, its stop bit and
            // the alignment with it.
            len = try enc.zeroWords(out, coder.engine.at);
        } else {
            const writer = &pass.writer;
            if (pass.skip_run > 0) writer.ue(pass.skip_run);
            len = writer.finish();
            if (writer.overflow) return error.NoRoom;
        }
        const mbs: f64 = @floatFromInt(enc.width_mbs * enc.height_mbs);
        coded.bytes = len;
        coded.data_bits = len * 8 - header_bits;
        coded.mean_qp = @as(f64, @floatFromInt(pass.qp_sum)) / mbs;
        return .{ .made = coded, .bits = len * 8 + framing_bits, .mean_step = pass.step_sum / mbs };
    }

    /// Every macroblock of the slice analysed, written and filtered: by
    /// the lanes, on the other cores and on the caller's, each taking the
    /// next row not taken; the writing by whichever lane finds the next
    /// macroblock in raster order analysed and nobody writing, the
    /// filtering by whichever finds the next one to filter ready
    /// (`filterable`) and nobody filtering.
    fn analyseAll(enc: *Encoder) void {
        const pass = &enc.pass;
        const used: u32 = @intCast(@min(enc.lanes.len, enc.height_mbs));
        const own = &enc.lanes[enc.lanes.len - 1];
        if (enc.cores) |cores| {
            for (enc.lanes[0 .. used - 1]) |*lane| cores.run(cores.ctx, lane.who, laneJob, lane);
        }
        enc.runLane(own);
        // The other lanes' rows, and what they leave to write and to
        // filter: once everything is filtered, everything is written.
        const total = enc.width_mbs * enc.height_mbs;
        while (true) {
            const ended = @atomicLoad(u32, &pass.lanes_ended, .acquire) == used - 1;
            if (ended and @atomicLoad(u32, &pass.filtered, .acquire) == total) break;
            if (enc.tryWrite()) continue;
            if (enc.tryFilter(1)) continue;
            const cores = enc.cores orelse continue;
            cores.arm(cores.ctx, own.who);
            if (@atomicLoad(u32, &pass.lanes_ended, .acquire) == used - 1 and @atomicLoad(u32, &pass.filtered, .acquire) == total) break;
            if (enc.writable() or enc.filterReady()) continue;
            cores.sleep(cores.ctx, own.who);
        }
    }

    /// A lane on another core.
    fn laneJob(arg: *anyopaque) void {
        const lane: *Lane = @ptrCast(@alignCast(arg));
        const enc = lane.enc;
        const cores = enc.cores.?;
        enc.runLane(lane);
        // The encoder is the caller's again once the count says so.
        _ = @atomicRmw(u32, &enc.pass.lanes_ended, .Add, 1, .acq_rel);
        cores.wake(cores.ctx);
    }

    /// A lane's rows, one after the other until none are left: each
    /// macroblock once the row above is two macroblocks ahead - its
    /// neighbours above and above right are then there - and once its
    /// slot is written, its row's QP known.
    fn runLane(enc: *Encoder, lane: *Lane) void {
        const pass = &enc.pass;
        const width = enc.width_mbs;
        while (true) {
            const row = @atomicRmw(u32, &pass.next_row, .Add, 1, .monotonic);
            if (row >= enc.height_mbs) return;
            enc.waitFor(lane, .qp, row, 0);
            const qp = enc.row_qps[row];
            for (0..width) |column| {
                const mb_x: u32 = @intCast(column);
                if (row > 0) enc.waitFor(lane, .above, row - 1, @min(width, mb_x + 2));
                const xy = row * width + mb_x;
                if (xy >= enc.slots.len) enc.waitFor(lane, .slot, xy + 1 - @as(u32, @intCast(enc.slots.len)), 0);
                enc.analyse(lane, mb_x, row, qp);
                @atomicStore(u32, &enc.row_done[row], mb_x + 1, .release);
                if (enc.cores) |cores| cores.wake(cores.ctx);
                _ = enc.tryWrite();
                _ = enc.tryFilter(filter_batch);
            }
        }
    }

    /// What a lane waits for.
    const Wait = enum {
        /// Row `row`'s QP.
        qp,
        /// `count` macroblocks of row `row` analysed.
        above,
        /// `row` macroblocks written: a slot free.
        slot,
    };

    fn ready(enc: *Encoder, what: Wait, row: u32, count: u32) bool {
        const pass = &enc.pass;
        return switch (what) {
            .qp => @atomicLoad(u32, &pass.qp_rows, .acquire) > row,
            .above => @atomicLoad(u32, &enc.row_done[row], .acquire) >= count,
            .slot => @atomicLoad(u32, &pass.written, .acquire) >= row,
        };
    }

    /// Until `ready` says so: writing and filtering meanwhile what may
    /// be, and asleep when nothing may.
    fn waitFor(enc: *Encoder, lane: *const Lane, what: Wait, row: u32, count: u32) void {
        while (!enc.ready(what, row, count)) {
            if (enc.tryWrite()) continue;
            if (enc.tryFilter(1)) continue;
            const cores = enc.cores orelse continue;
            cores.arm(cores.ctx, lane.who);
            if (enc.ready(what, row, count) or enc.writable() or enc.filterReady()) continue;
            cores.sleep(cores.ctx, lane.who);
        }
    }

    /// Whether the next macroblock to write is analysed and nobody
    /// writes.
    fn writable(enc: *Encoder) bool {
        const pass = &enc.pass;
        if (@atomicLoad(bool, &pass.writing, .acquire)) return false;
        return enc.analysed(@atomicLoad(u32, &pass.written, .acquire));
    }

    fn analysed(enc: *Encoder, xy: u32) bool {
        if (xy >= enc.width_mbs * enc.height_mbs) return false;
        return @atomicLoad(u32, &enc.row_done[xy / enc.width_mbs], .acquire) > xy % enc.width_mbs;
    }

    /// The macroblocks analysed and not yet written, written in raster
    /// order, unless another lane writes: whether any were.
    fn tryWrite(enc: *Encoder) bool {
        const pass = &enc.pass;
        var wrote = false;
        while (true) {
            if (@cmpxchgStrong(bool, &pass.writing, false, true, .acquire, .monotonic) != null) return wrote;
            var xy = @atomicLoad(u32, &pass.written, .monotonic);
            const first = xy;
            while (enc.analysed(xy)) : (xy += 1) {
                enc.write(xy);
                @atomicStore(u32, &pass.written, xy + 1, .release);
            }
            @atomicStore(bool, &pass.writing, false, .release);
            if (xy != first) {
                wrote = true;
                if (enc.cores) |cores| cores.wake(cores.ctx);
            }
            // Analysed after the look, by a lane that found us writing.
            if (!enc.analysed(xy)) return wrote;
        }
    }

    /// Whether macroblock `xy` may be filtered once those before it in
    /// raster order are: whether it is written - its QP is then the one
    /// the decoder reads, and so are those of the macroblocks left of it
    /// and above it, whose samples its edges change too - and whether the
    /// macroblock below right of it is analysed, on the last row the one
    /// right of it. Every macroblock whose prediction reads any of those
    /// samples unfiltered - the ones right of, below left of, below and
    /// below right of each - is then analysed, as the lanes keep a row two
    /// macroblocks behind the one above it.
    fn filterable(enc: *Encoder, xy: u32) bool {
        if (xy >= enc.width_mbs * enc.height_mbs) return false;
        if (@atomicLoad(u32, &enc.pass.written, .acquire) <= xy) return false;
        const width = enc.width_mbs;
        const below = @min(xy / width + 1, enc.height_mbs - 1);
        return @atomicLoad(u32, &enc.row_done[below], .acquire) >= @min(width, xy % width + 2);
    }

    /// Whether the next macroblock to filter may be filtered and nobody
    /// filters.
    fn filterReady(enc: *Encoder) bool {
        const pass = &enc.pass;
        if (@atomicLoad(bool, &pass.filtering, .acquire)) return false;
        return enc.filterable(@atomicLoad(u32, &pass.filtered, .acquire));
    }

    /// Whether the `count` macroblocks from `xy` on may be filtered.
    fn batchReady(enc: *Encoder, xy: u32, count: u32) bool {
        for (0..count) |index| {
            if (!enc.filterable(xy + @as(u32, @intCast(index)))) return false;
        }
        return true;
    }

    /// The macroblocks that may be filtered (`filterable`) filtered in
    /// raster order by the decoder's deblocking filter, once at least
    /// `least` may be, unless another lane filters: whether any were. At
    /// a row's end the luma's margins it left final are made
    /// (`makeMargins`). The last one wakes the caller's lane, which waits
    /// for it.
    fn tryFilter(enc: *Encoder, least: u32) bool {
        const pass = &enc.pass;
        const width = enc.width_mbs;
        var filtered_any = false;
        while (true) {
            if (!enc.batchReady(@atomicLoad(u32, &pass.filtered, .acquire), least)) return filtered_any;
            if (@cmpxchgStrong(bool, &pass.filtering, false, true, .acquire, .monotonic) != null) return filtered_any;
            var xy = @atomicLoad(u32, &pass.filtered, .monotonic);
            const first = xy;
            while (enc.filterable(xy)) : (xy += 1) {
                const row = xy / width;
                deblock.Deblock(u8).macroblock(&enc.db, xy % width, row);
                if (pass.margins and xy % width == width - 1) enc.makeMargins(row);
                @atomicStore(u32, &pass.filtered, xy + 1, .release);
            }
            @atomicStore(bool, &pass.filtering, false, .release);
            if (xy != first) {
                filtered_any = true;
                if (xy == width * enc.height_mbs) {
                    if (enc.cores) |cores| cores.wake(cores.ctx);
                }
            }
            // Round again for what was written or analysed after the look,
            // by a lane that found us filtering.
        }
    }

    /// The margins of the luma's bands that the filter of row `row` left
    /// final: the band above it - whose last rows its top edges change -,
    /// and on the last row its own.
    fn makeMargins(enc: *Encoder, row: u32) void {
        const whole = enc.stores[enc.current].memory.?;
        if (row > 0) enc.reference.extend(whole, row - 1);
        if (row + 1 == enc.height_mbs) enc.reference.extend(whole, row);
    }

    /// Macroblock `mb_x`, `mb_y` analysed by `lane` at `qp` - its kind,
    /// prediction and levels chosen, its samples reconstructed, what the
    /// decoder keeps of it kept - into its slot.
    fn analyse(enc: *Encoder, lane: *Lane, mb_x: u32, mb_y: u32, qp: i32) void {
        const pass = &enc.pass;
        const d = &lane.dec;
        d.mb_x = mb_x;
        d.mb_y = mb_y;
        d.xy = mb_y * enc.width_mbs + mb_x;
        d.field = false;
        // mb_qp_delta is settled as the macroblock is written: here the
        // QP before is the row's.
        d.qp = qp;
        const starts = enc.hints(d.xy);
        d.neighbours();
        const slot = &enc.slots[d.xy % enc.slots.len];
        const store = &enc.stores[enc.current];
        const coding: intra.Coding = .{
            .dec = d,
            .mb = &slot.mb,
            .store = store,
            .source = &enc.source,
            .scales = &enc.scales,
            .levels = &slot.levels,
            .work = &lane.work,
            .qp = qp,
            .lambda = enc.lambdas[@intCast(qp)],
            .rates = &enc.rates,
            .veb = enc.veb,
            .nxn = !pass.p_slice or (enc.preset.nxn_in_p and !enc.pps.transform_8x8),
            .eight = !pass.p_slice or enc.preset.eight_in_p,
        };
        const m = &slot.mb;
        var out_motion: mvpred.Out = .{};
        var skipped = false;
        if (pass.p_slice) {
            const rc: recon.Rc = .{ .store = store, .scratch = &lane.scratch, .mv = &pass.ctx, .hdr = &enc.slice, .depth_y = 8, .depth_c = 8 };
            const inter_coding: inter.Coding = .{
                .shared = &coding,
                .rc = &rc,
                .ctx = &pass.ctx,
                .reference = &enc.reference,
                .effort = &enc.effort,
                .search = &lane.search,
                .vertical = enc.vertical,
                .hints = starts.slice(),
                .shapes = enc.preset.shapes,
                .split_least = if (enc.preset.split_steps == 0) 0 else @intFromFloat(@as(f64, @floatFromInt(enc.preset.split_steps)) * 16 * enc.steps[@intCast(qp)]),
                .eight = enc.preset.inter_8x8,
            };
            if (pass.all_skip) {
                inter.skip(&inter_coding, &out_motion);
                skipped = true;
            } else {
                skipped = codeP(&inter_coding, &out_motion);
            }
        } else {
            _ = intra.code(&coding, null);
        }
        if (!skipped and enc.pcmWorth(lane, m, &slot.levels, !pass.p_slice)) intra.pcm(&coding);
        slot.skipped = skipped;
        slot.qp = qp;
        enc.keep(d, m, &pass.ctx, &out_motion);
    }

    /// Macroblock `xy`, analysed, written: its QP settled against the one
    /// before - and kept for the deblocking filter -, then its syntax; at
    /// a row's end the QP of the row `row_lag` further down.
    fn write(enc: *Encoder, xy: u32) void {
        const pass = &enc.pass;
        const d = &enc.dec;
        const width = enc.width_mbs;
        d.mb_x = xy % width;
        d.mb_y = xy / width;
        d.xy = xy;
        d.field = false;
        d.neighbours();
        const slot = &enc.slots[xy % enc.slots.len];
        const m = &slot.mb;
        const skipped = slot.skipped;
        if (skipped or m.kind == .ipcm or (m.kind != .i16x16 and m.cbp == 0)) {
            // No mb_qp_delta: the QP stays the one before.
            m.qp = d.qp;
            m.qp_delta = 0;
        } else {
            m.qp_delta = intra.qpDelta(m.qp, d.qp);
        }
        const intra_slice = !pass.p_slice;
        const coded = &pass.coded;
        if (pass.failed) {
            // Nothing more is written; the lanes finish all the same.
        } else if (enc.pps.cabac) {
            const coder = &enc.coder;
            if (pass.p_slice) CabacLayer(cabac.Coder).skipFlag(coder, d, skipped);
            if (skipped) {
                coded.skipped += 1;
            } else {
                if (m.kind == .ipcm) {
                    enc.writePcmCabac(d, intra_slice) catch {
                        pass.failed = true;
                    };
                } else {
                    CabacLayer(cabac.Coder).macroblock(coder, d, m, &slot.levels, 1, intra_slice);
                }
                if (m.kind == .inter) coded.inter += 1 else coded.intra += 1;
            }
            d.last_dqp = !skipped and m.kind != .ipcm and (m.cbp != 0 or m.kind == .i16x16) and m.qp_delta != 0;
            CabacLayer(cabac.Coder).endOfSlice(coder, xy == pass.last_xy);
        } else if (skipped) {
            pass.skip_run += 1;
            coded.skipped += 1;
        } else {
            const writer = &pass.writer;
            const first_intra = if (pass.p_slice) layer.intra_in_p else layer.intra_in_i;
            if (pass.p_slice) {
                writer.ue(pass.skip_run);
                pass.skip_run = 0;
            }
            if (m.kind == .ipcm) {
                layer.writePcm(writer, d, &enc.source, first_intra);
                coded.intra += 1;
            } else if (m.kind == .inter) {
                layer.writeInter(writer, d, m, &slot.levels, 1);
                coded.inter += 1;
            } else {
                layer.write(writer, d, m, &slot.levels, first_intra);
                coded.intra += 1;
            }
        }
        // The QP the macroblock ended with, for the deblocking filter:
        // without an mb_qp_delta the one before. I_PCM's is 0 (`keep`).
        if (m.kind != .ipcm) {
            const info = &enc.infos[xy];
            info.qp = @intCast(m.qp);
            info.qpc = .{
                @intCast(mbm.chromaQp(m.qp, enc.pps.chroma_qp_offset[0], 0)),
                @intCast(mbm.chromaQp(m.qp, enc.pps.chroma_qp_offset[1], 0)),
            };
        }
        d.qp = m.qp;
        // The QP the macroblock's levels were scaled with; I_PCM's and
        // those without levels count at the row's.
        pass.qp_sum += @intCast(slot.qp);
        pass.step_sum += enc.steps[@intCast(slot.qp)];
        if (d.mb_x + 1 < width) return;

        // A row's end.
        const row = d.mb_y;
        const position = if (enc.pps.cabac) enc.coder.engine.position() else pass.writer.position();
        if (pass.writer.overflow or (enc.pps.cabac and enc.coder.engine.overflow)) pass.failed = true;
        pass.complexity_done += enc.row_complexity[row];
        const next = row + enc.row_lag;
        if (enc.rowsFollow() and next < enc.height_mbs) {
            enc.row_qps[next] = enc.veb.RateRow(&enc.control, pass.complexity_done, position + framing_bits, row + 1);
            @atomicStore(u32, &pass.qp_rows, next + 1, .release);
        }
    }

    /// Whether the macroblock just analysed in `m` and `levels` is better
    /// sent as I_PCM. Under CABAC: whether its bins, weighed with the
    /// contexts the last slice of its kind ended with, take more bits than
    /// I_PCM. Under CAVLC: whether it takes as many bits as I_PCM does
    /// after the most alignment, written on trial - unless it has fewer
    /// than 48 levels (fewer than 24 in its blocks, its DCs adding 24 at
    /// most), which cannot: a level with its run takes at most 39 bits,
    /// a block's other syntax 28, the macroblock's own fields 300.
    fn pcmWorth(enc: *Encoder, lane: *Lane, m: *const mbm.Mb, levels: *const intra.Levels, intra_slice: bool) bool {
        const d = &lane.dec;
        if (enc.pps.cabac) {
            var estimate: cabac.Estimate = .{ .ctx = &enc.contexts[@intFromBool(!intra_slice)], .costs = &enc.bin_costs };
            CabacLayer(cabac.Estimate).macroblock(&estimate, d, m, levels, 1, intra_slice);
            return estimate.bits >= (384 * 8 + pcm_cabac_bits) * cabac.unit;
        }
        var in_blocks: u32 = 0;
        for (m.nnz) |count| in_blocks += count;
        if (in_blocks < 24) return false;
        var writer = Writer.after(&lane.trial, 0);
        if (m.kind == .inter) {
            layer.writeInter(&writer, d, m, levels, 1);
        } else {
            layer.write(&writer, d, m, levels, if (intra_slice) layer.intra_in_i else layer.intra_in_p);
        }
        return writer.position() >= layer.pcmBits(0);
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
    /// else intra where Intra_16x16 promises to be within an eighth of the
    /// best partitions' cost and intra.zig's coding then costs less; else
    /// the best partitions, which are P_Skip after all when they leave
    /// nothing to code at its vector. Whether it is P_Skip; an inter
    /// macroblock's motion in `out`.
    fn codeP(coding: *const inter.Coding, out: *mvpred.Out) bool {
        const skip_mv = inter.skipVector(coding);
        const decision = inter.choose(coding, skip_mv);
        if (decision.skip_cost <= decision.whole.cost) {
            const at_skip = inter.wholeAt(skip_mv);
            inter.code(coding, &at_skip, out);
            if (inter.becomeSkip(coding, &at_skip, skip_mv)) return true;
        }
        const best = decision.best.cost;
        const estimate = intra.estimate16(coding.shared);
        if (estimate.cost < best + best / 8) {
            if (intra.code(coding.shared, &estimate) < best) return false;
        }
        inter.code(coding, &decision.best, out);
        return inter.becomeSkip(coding, &decision.best, skip_mv);
    }

    /// Vectors to start the search of macroblock `xy` from: those the
    /// picture before had at its place, right of it and below it, where
    /// they were inter. None of those places is coded yet while this one
    /// is - the lane of the row below keeps two macroblocks behind - but
    /// the place after a row's last is the next row's first, which may
    /// be, and is left out.
    fn hints(enc: *const Encoder, xy: u32) Hints {
        var found: Hints = .{};
        if (enc.slice_id < 2) return found;
        const before = enc.slice_id - 1;
        const last_column = (xy + 1) % enc.width_mbs == 0;
        const places = [_]u32{ xy, xy + 1, xy + enc.width_mbs };
        for (places, 0..) |place, index| {
            if (place >= enc.infos.len or (index == 1 and last_column)) continue;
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

    /// `work` done on every lane, a row of macroblocks at a time.
    fn eachRow(enc: *Encoder, work: RowWork) void {
        enc.row_work = work;
        enc.row_next = 0;
        enc.rows_ended = 0;
        const used: u32 = @intCast(@min(enc.lanes.len, enc.height_mbs));
        const own = &enc.lanes[enc.lanes.len - 1];
        if (enc.cores) |cores| {
            for (enc.lanes[0 .. used - 1]) |*lane| cores.run(cores.ctx, lane.who, rowJob, lane);
        }
        enc.runRows(own);
        const cores = enc.cores orelse return;
        while (@atomicLoad(u32, &enc.rows_ended, .acquire) != used - 1) {
            cores.arm(cores.ctx, own.who);
            if (@atomicLoad(u32, &enc.rows_ended, .acquire) == used - 1) break;
            cores.sleep(cores.ctx, own.who);
        }
    }

    /// `eachRow`'s work on another core.
    fn rowJob(arg: *anyopaque) void {
        const lane: *Lane = @ptrCast(@alignCast(arg));
        const enc = lane.enc;
        const cores = enc.cores.?;
        enc.runRows(lane);
        _ = @atomicRmw(u32, &enc.rows_ended, .Add, 1, .acq_rel);
        cores.wake(cores.ctx);
    }

    /// A lane's rows of `row_work`, one after the other until none are
    /// left.
    fn runRows(enc: *Encoder, lane: *const Lane) void {
        while (true) {
            const row = @atomicRmw(u32, &enc.row_next, .Add, 1, .monotonic);
            if (row >= enc.height_mbs) return;
            switch (enc.row_work) {
                .measure_i => enc.row_complexity[row] = enc.measureRow(row, .idr)[0],
                .measure_p => {
                    const measured = enc.measureRow(row, .p);
                    enc.row_complexity[row] = measured[0];
                    enc.row_cut[row] = .{ measured[1], measured[2] };
                },
                .fill_half => enc.reference.fillHalf(row, lane.half_rows),
            }
        }
    }

    /// The complexity of row `mb_y` of the picture taken for `kind`, which
    /// rate control weighs: each macroblock's SATD against its own mean -
    /// what an intra prediction leaves at worst - and for a P picture also
    /// against the reference at no motion and at the motion the
    /// macroblock there had, the least of them. For a P picture also the
    /// row as an IDR picture's, and against the reference alone.
    fn measureRow(enc: *const Encoder, mb_y: usize, kind: Kind) [3]u64 {
        const stride = enc.source.stride[0];
        const before = enc.slice_id;
        {
            var key_total: u64 = 0;
            var row_total: u64 = 0;
            var difference: u64 = 0;
            for (0..enc.width_mbs) |mb_x| {
                const source = enc.source.planes[0] + mb_y * 16 * stride + mb_x * 16;
                var sum: u32 = 0;
                for (0..16) |row| {
                    for (source[row * stride ..][0..16]) |sample| sum += sample;
                }
                const flat: [16 * 16]u8 = @splat(@intCast((sum + 128) >> 8));
                var least = enc.veb.BlockDistortion(ve.VEDIST_SATD4, source, stride, &flat, 16, 16, 16);
                key_total += least;
                if (kind == .p) {
                    var predicted: u32 = 0xFFFF_FFFF;
                    const x: i32 = @intCast(mb_x * 16);
                    const y: i32 = @intCast(mb_y * 16);
                    var vectors: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } };
                    const info = &enc.infos[mb_y * enc.width_mbs + mb_x];
                    if (info.slice == before and info.flags & common.F_INTRA == 0) vectors[1] = .{ (info.mv[0][0][0] + 2) >> 2, (info.mv[0][0][1] + 2) >> 2 };
                    for (vectors) |vector| {
                        const samples = enc.reference.block16(x + vector[0], y + vector[1]);
                        predicted = @min(predicted, enc.veb.BlockDistortion(ve.VEDIST_SATD4, source, stride, samples, enc.reference.stride, 16, 16));
                    }
                    least = @min(least, predicted);
                    difference += predicted;
                }
                row_total += least;
            }
            return .{ row_total, key_total, difference };
        }
    }

    /// What later macroblocks, the next picture and the deblocking filter
    /// need of the macroblock just coded, as the decoder keeps it; an
    /// inter macroblock's motion is `out`.
    fn keep(enc: *Encoder, d: *const mbm.Dec, m: *const mbm.Mb, ctx: *const mvpred.Ctx, out: *const mvpred.Out) void {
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
const videoencode = @import("videoencode");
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
        const width = mine.width[plane];
        for (0..mine.height[plane]) |row| {
            try testing.expectEqualSlices(u8, mine.planes[plane][row * mine.stride[plane] ..][0..width], decoded.planes[plane][row * decoded.stride[plane] ..][0..width]);
        }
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
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    const Way = struct { profile: Profile, cavlc: bool = false };
    for ([_]Way{ .{ .profile = .baseline }, .{ .profile = .main }, .{ .profile = .high }, .{ .profile = .high, .cavlc = true } }) |way| for ([_]u8{ 0, 10, 22, 34, 51 }) |qp| {
        const enc = try Encoder.create(env, .{ .width = width, .height = height, .qp = qp, .gop = 1, .profile = way.profile, .cavlc = way.cavlc, .veb = veb });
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
