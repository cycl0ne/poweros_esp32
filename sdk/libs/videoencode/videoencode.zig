// SPDX-License-Identifier: MIT
//! videoencode.library's structures and constants: what a video encoder
//! weighs its choices with, whatever the codec - the distortion of a
//! block, the multiplier that turns bits into distortion, the step each
//! picture is quantised at for a bit rate, the motion search, and what a
//! CABAC bin costs. The calls are in `sdk.interface.videoencode`.
//!
//! **Distortion** (`BlockDistortion`, `CandidateDistortions`,
//! `BlockSse`) is a block of the source against a prediction of it: the
//! sum of absolute differences (`VEDIST_SAD`), of their Hadamard
//! transforms in 4x4 or 8x8 parts (`VEDIST_SATD4`, `VEDIST_SATD8`,
//! `VEDIST_SATD` for whichever the block's size allows), or of squared
//! differences. A Hadamard part's sum is scaled to the size of a sum of
//! differences: halved for a 4x4, a quarter for an 8x8, each rounded -
//! and with `VEDISTF_HALVED` halved once more.
//!
//! **Lambda** (`QpLambda`) is `weight * 2^((QP - 12) / 3)`: a bit is
//! worth more of the picture's detail the coarser it is quantised; and
//! `QpStep` is the quantiser's step of a QP, `2^((QP - 4) / 6)`.
//!
//! **Rate control** (`VeRateControl`, from `InitRateControl`) chooses the
//! quantiser of each picture - a QP, or an index into a table of steps
//! (`VERATE_TABLE`) - for a constant one or for an average bit rate
//! through a decoder's buffer, by a model of the bits a picture takes:
//! `coeff[kind] * complexity / step`, the coefficient learned from each
//! picture coded. See InitRateControl's autodoc. Pictures that come at
//! times of their own - a screen recorded only when it changed - are
//! budgeted by the time since the one before (`VERATEF_TIMES`,
//! `RateElapsed`).
//!
//! **A scene cut** (`SceneCut`, `PictureCut`) is a picture its reference
//! predicts hardly better than its own areas' means do, and lies further
//! from than noise would: the encoder codes it as a key picture and
//! tells the rate control `VERATE_CUT`, which starts the new scene's
//! inter pictures afresh. The first of them that takes far more than it
//! was expected to may be coded again at the quantiser its own bits call
//! for (`RateAgain`). A cut measure (`VeCutMeasure`, from
//! `InitCutMeasure`) keeps each picture's brightness reduced to some 480
//! samples across, so that `MeasureCut` asks PictureCut of it and the
//! one before: a picture that moves fast is seldom a cut so.
//!
//! **The motion search** (`MotionSearch`) finds a block's vector into a
//! reference picture: whole samples first by SAD, from the starting
//! vectors given and in the stages of points given; then the fractions
//! by the metric given, from the reference's half-sample planes and the
//! means of two of them (`VeLattice`), or from the codec's own
//! interpolation through a hook. A vector's bits come from tables
//! (`VeVectorRates`) or from a hook.
//!
//! **A CABAC bin's cost** (`CabacBinCosts`) by the state of its context
//! and whether it is the most probable symbol, in the caller's units.

const utility = @import("../utility/utility.zig");

pub const VIDEOENCODENAME = "videoencode.library";

// --- distortion -------------------------------------------------------------

/// The sum of absolute differences.
pub const VEDIST_SAD: u32 = 0;
/// The Hadamard transform's magnitudes in 4x4 parts, each part's sum
/// halved, rounded; width and height multiples of 4.
pub const VEDIST_SATD4: u32 = 1;
/// The same in 8x8 parts, each part's sum a quarter, rounded; width and
/// height multiples of 8.
pub const VEDIST_SATD8: u32 = 2;
/// `VEDIST_SATD8` where width and height are multiples of 8, else
/// `VEDIST_SATD4`.
pub const VEDIST_SATD: u32 = 3;
/// The bits that choose the metric.
pub const VEDIST_METRIC: u32 = 0xFF;
/// Each Hadamard part's sum halved once more: a 4x4's a quarter, an
/// 8x8's an eighth, rounded.
pub const VEDISTF_HALVED: u32 = 0x100;

// --- rate control -----------------------------------------------------------

/// Every picture at the quantiser given.
pub const VERATE_CONSTANT: u32 = 0;
/// An average bit rate, through a decoder's buffer.
pub const VERATE_AVERAGE: u32 = 1;

/// The quantiser is a QP: its step `2^((QP - 4) / 6)`, a QP chosen as a
/// real number and rounded, and moved by whole QPs.
pub const VERATE_QP: u32 = 0;
/// The quantiser is an index into `VeRateSettings.steps`: a step chosen
/// as a real number and the index of the nearest taken.
pub const VERATE_TABLE: u32 = 1;

/// A picture that refers to no other: IDR, key frame.
pub const VERATE_KEY: u32 = 0;
/// A picture predicted from another.
pub const VERATE_INTER: u32 = 1;
/// A key picture where the scene changes (`SceneCut`): what was learned
/// of the inter pictures before it says nothing of those after it.
pub const VERATE_CUT: u32 = 2;

/// Under an average bit rate the QP of a picture moves from row to row
/// (`RateRow`).
pub const VERATEF_ROWS: u32 = 1 << 0;
/// Each picture comes at a time of its own, as a live source sends one
/// only when something changed: `RateElapsed` says before each but the
/// first how long after the one before it comes - under an average bit
/// rate the bits that time brought go into the buffer - and whether a
/// key picture is due by the time (SINCE 1.4).
pub const VERATEF_TIMES: u32 = 1 << 1;

/// What a rate control is set up with (`InitRateControl`).
pub const VeRateSettings = extern struct {
    /// Bits a second, and the decoder's buffer in bits.
    bit_rate: f64 align(4) = 0,
    buffer: f64 align(4) = 0,
    /// Pictures a second.
    rate: f64 align(4) = 25,
    /// The model's coefficients - bits times step over complexity - of a
    /// key and of an inter picture before one of the kind is coded.
    first_coeff: [2]f64 align(4) = .{ 1, 1 },
    /// The least complexity of a unit of `RatePicture`'s `units`: a
    /// picture of no detail still takes some bits.
    least_complexity: f64 align(4) = 0,
    /// The quantisers' steps by index under `VERATE_TABLE`, `step_count`
    /// of them, each `step_divisor` times the step.
    steps: ?[*]const u16 = null,
    /// VERATE_CONSTANT or VERATE_AVERAGE.
    mode: u32 = VERATE_CONSTANT,
    /// VERATE_QP or VERATE_TABLE.
    scale: u32 = VERATE_QP,
    /// The quantiser of a constant one, and the first picture's under an
    /// average.
    quantiser: i32 = 26,
    /// The quantisers an average keeps to, both included.
    least: i32 = 0,
    most: i32 = 51,
    /// Pictures from one key picture to the next - under
    /// `VERATEF_TIMES` the time of so many pictures at `rate`.
    gop: u32 = 250,
    /// VERATEF_*.
    flags: u32 = 0,
    step_count: u32 = 0,
    step_divisor: u32 = 1,
};

/// A rate control's state, the caller's memory: what `InitRateControl`
/// sets up and the other calls move on.
pub const VeRateControl = extern struct {
    settings: VeRateSettings,
    /// The bits of a picture at the bit rate - under `VERATEF_TIMES` the
    /// bits the time since the picture before brought, where more.
    picture_bits: f64 align(4),
    /// The buffer's bits when the next picture is due; the least it was
    /// left with after a picture, and the most it would have held had
    /// the bits gone on coming.
    fill: f64 align(4),
    least_fill: f64 align(4),
    most_fill: f64 align(4),
    /// The model's coefficients, key and inter.
    coeff: [2]f64 align(4),
    /// The inter pictures' complexity, a running mean.
    complexity_inter: f64 align(4),
    /// The last inter picture's quantiser: its QP under VERATE_QP, its
    /// step under VERATE_TABLE.
    last_inter: f64 align(4),
    /// Bits spent, and bits the bit rate gave, so far.
    spent: f64 align(4),
    wanted: f64 align(4),
    /// The picture being coded: its complexity with the units' least,
    /// and the bits it is expected to take at its quantiser.
    complexity: f64 align(4),
    expected: f64 align(4),
    /// VERATE_KEY, VERATE_INTER or VERATE_CUT.
    kind: u32,
    /// The picture's quantiser, and the quantiser of its next row.
    quantiser: i32,
    row_quantiser: i32,
    /// The picture's rows and units.
    rows: u32,
    units: u32,
    learned: [2]bool,
    measured_inter: bool,
    have_inter: bool,
    /// A cut was planned and no inter picture has been coded since: the
    /// next inter picture is the new scene's first (`RateAgain`).
    after_cut: bool,
    /// Under `VERATEF_TIMES` the seconds since the last key picture was
    /// planned (SINCE 1.4).
    since_key: f64 align(4) = 0,
};

// --- scene cuts -------------------------------------------------------------

/// A cut measure's state, the caller's memory: what `InitCutMeasure`
/// sets up and `MeasureCut` and `KeepCutPicture` move on - each
/// picture's brightness reduced, and the one before kept as the
/// reference of the next.
pub const VeCutMeasure = extern struct {
    /// A reduced sample is the rounded mean of a square of the picture's
    /// samples, 2^`shift` across: 0 to 4.
    shift: u32 = 0,
    /// The reduced pictures' size, in samples.
    width: u32 = 0,
    height: u32 = 0,
    /// Two reduced pictures, `width` * `height` bytes each, rows `width`
    /// apart: the caller's memory, as much as `InitCutMeasure` said; null
    /// where no cut is measured.
    planes: ?[*]u8 = null,
    /// Which of the two `MeasureCut` reduced the picture into, 0 or 1.
    current: u32 = 0,
    /// Whether the other one holds a picture `KeepCutPicture` kept.
    kept: bool = false,
};

/// The least width `InitCutMeasure` reduces a picture to: a wider one is
/// halved while it stays this wide, 16 times at the most.
pub const VECUT_WIDTH: u32 = 480;

// --- the motion search ------------------------------------------------------

/// One stage of the motion search: the points around the best vector so
/// far weighed each round, `scale` vector units each unit of a point;
/// the round repeated while it finds a better one, `rounds` times at
/// most.
pub const VeMotionStage = extern struct {
    /// The points, (x, y), in the order they are weighed.
    points: [*]const [2]i8,
    count: u32,
    scale: i32,
    /// The most rounds; VEROUNDS_UNTIL_STILL for no limit.
    rounds: u32,
    /// VEMSF_*.
    flags: u32,
};

/// A stage's rounds go on until one finds nothing better.
pub const VEROUNDS_UNTIL_STILL: u32 = 0xFFFF_FFFF;

/// A whole-sample stage: no point more than `VeMotionSearch.range` vector
/// units from the vector the stages began from, either way.
pub const VEMSF_RANGE: u32 = 1 << 0;
/// A fine stage: a position between the lattice's points is predicted
/// by the `predict` hook rather than as the mean of two of them.
pub const VEMSF_EXACT: u32 = 1 << 1;
/// A fine stage without VEMSF_EXACT: when it moved, its best is weighed
/// again through the `predict` hook, and kept only where that costs less
/// than the vector it moved from.
pub const VEMSF_CONFIRM: u32 = 1 << 2;
/// A fine stage: points beyond `least` and `most` weighed as well - the
/// `predict` hook says which vectors it can predict.
pub const VEMSF_UNBOUNDED: u32 = 1 << 3;

/// The starts beyond `least` and `most` passed over, rather than moved
/// to the nearest vector inside.
pub const VEMF_SKIP_OUTSIDE: u32 = 1 << 0;

/// One of the reference's lattice planes at an offset: the plane (0 the
/// whole samples, 1 half across, 2 half down, 3 half both), and the
/// offset in whole samples. `used` 0 for none.
pub const VeLatticePoint = extern struct {
    plane: u8 = 0,
    x: i8 = 0,
    y: i8 = 0,
    used: u8 = 0,
};

/// The samples at each quarter-sample position, by (y & 3) * 4 + (x & 3)
/// of a vector in quarter samples: one lattice point, or the rounded
/// mean of two, at the position's whole sample (x >> 2, y >> 2).
pub const VeLattice = [16][2]VeLatticePoint;

/// The bits of a vector, from tables: those of its difference from the
/// nearer of the predictors, each component's from its table by
/// magnitude - and past the table `escape_base` plus `escape_unit` times
/// the bits of the Exp-Golomb code of order `escape_order` of
/// `magnitude * escape_scale - escape_offset`. A vector costs
/// `(lambda * bits) >> shift`.
pub const VeVectorRates = extern struct {
    tables: [2][*]const u32,
    table_size: u32,
    escape_base: [2]u32,
    escape_scale: u32,
    escape_offset: u32,
    escape_order: u32,
    escape_unit: u32,
    predictors: [2][2]i32,
    predictor_count: u32,
    lambda: u32,
    shift: u32,
};

/// One block's motion search. Vectors are (x, y) in units of
/// `1 << unit_shift` to a sample.
pub const VeMotionSearch = extern struct {
    /// The block in the picture being coded.
    source: [*]const u8,
    source_stride: usize,
    /// The reference's planes, each at the block's own place: the whole
    /// samples, the half samples across, down, and both ways; null where
    /// there is none (a search whose fractions all come from `predict`).
    planes: [4]?[*]const u8,
    plane_stride: usize,
    /// The vectors to start from: the first is the first best, the
    /// others each weighed in turn; each rounded to the nearest whole
    /// sample.
    starts: [*]const [2]i32,
    /// The whole-sample stages, by SAD, and then the fine stages, by
    /// `fine_metric`, after the best whole sample is weighed by it.
    stages: [*]const VeMotionStage,
    fine_stages: [*]const VeMotionStage,
    /// The fractions as the lattice's points and their means; null for
    /// all of them through `predict`. Quarter samples only.
    lattice: ?*const VeLattice,
    /// The codec's own prediction (`VePrediction`), where the lattice
    /// does not serve.
    predict: ?*utility.Hook,
    /// The vector's bits from tables, or from `rate_hook`
    /// (`VeVectorCost`), whose costs are then real numbers.
    rates: ?*const VeVectorRates,
    rate_hook: ?*utility.Hook,
    /// `VEWORK_STRIDE * height` bytes the means are made in.
    work: [*]u8,
    width: u32,
    height: u32,
    unit_shift: u32,
    /// The vectors allowed, both ends included: (x, y) least and most.
    least: [2]i32,
    most: [2]i32,
    start_count: u32,
    stage_count: u32,
    fine_count: u32,
    /// VEDIST_* and VEDISTF_*.
    fine_metric: u32,
    /// The reach of the stages with VEMSF_RANGE, in vector units.
    range: i32,
    /// What a unit of distortion costs against the rate's units.
    weight: u32,
    /// VEMF_*.
    flags: u32,
};

/// The row stride of `VeMotionSearch.work`.
pub const VEWORK_STRIDE: u32 = 64;

/// What `MotionSearch` found: the vector, and its cost - distortion
/// times weight plus the vector's - where the rates are tables.
pub const VeMotionFound = extern struct {
    mv: [2]i32 = .{ 0, 0 },
    cost: u32 = 0,
};

/// The `predict` hook's message: the vector; the hook fills in where the
/// prediction is and how much of it is weighed - the block's size, or
/// less, or the block rounded to the metric's parts - and answers
/// nonzero, or 0 for a vector it cannot predict, which is passed over.
/// Its object is the `VeMotionSearch`.
pub const VePrediction = extern struct {
    mv: [2]i32,
    samples: ?[*]const u8 = null,
    stride: usize = 0,
    width: u32 = 0,
    height: u32 = 0,
};

/// The `rate_hook`'s message: the vector; the hook fills in what it
/// costs, in the distortion's units. Its object is the `VeMotionSearch`.
pub const VeVectorCost = extern struct {
    cost: f64 align(4) = 0,
    mv: [2]i32,
};

// --- CABAC ------------------------------------------------------------------

/// A state's probability as the coder's range table gives it: the
/// least probable symbol's range over the four quarters of the range,
/// each against the quarter's middle, and their mean.
pub const VECABAC_RANGE: u32 = 0;
/// A state's probability as the state machine was made from:
/// p = 0.5 * a^state, a = (0.01875 / 0.5)^(1/63).
pub const VECABAC_IDEAL: u32 = 1;
