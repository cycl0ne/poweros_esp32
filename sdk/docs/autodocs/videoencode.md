# videoencode.library

videoencode.library's functions: what a video encoder weighs its
choices with - a block's distortion, lambda and the quantiser's step
of a QP, rate control for a bit rate, the motion search, and what a
CABAC bin costs (sdk/libs/videoencode/).
Open it with OpenLibrary("videoencode.library", 1).

Generated from the source by `./zig build autodoc`.

## Index

- [BlockDistortion](#blockdistortion) - Measures how far a prediction is from the block it predicts.
- [BlockSse](#blocksse) - Adds up the squared differences of two blocks.
- [CabacBinCosts](#cabacbincosts) - Fills a table of the bits a bin costs in each of a context's states.
- [CandidateDistortions](#candidatedistortions) - Measures one block against a set of candidate predictions.
- [InitCutMeasure](#initcutmeasure) - A cut measure set up for pictures `width` x `height`.
- [InitRateControl](#initratecontrol) - Sets up the control that chooses each picture's quantiser.
- [KeepCutPicture](#keepcutpicture) - The picture `MeasureCut` reduced last kept as the next one's reference.
- [MeasureCut](#measurecut) - Whether a picture starts a new scene after the one kept before it, both reduced.
- [MotionSearch](#motionsearch) - Searches the vector that predicts a block for the least cost.
- [PictureCut](#picturecut) - Whether a picture starts a new scene after the picture before it.
- [QpLambda](#qplambda) - The multiplier that turns bits into distortion at a QP.
- [QpStep](#qpstep) - The quantiser's step of a QP.
- [RateAgain](#rateagain) - Whether the picture just coded is coded again, at the quantiser set.
- [RateCoarser](#ratecoarser) - Makes the picture's quantiser coarser for another try.
- [RateCoded](#ratecoded) - Tells the control what the picture took.
- [RateElapsed](#rateelapsed) - Tells the control how long after the picture before the next one comes, and whether a key picture is due by the time.
- [RateFits](#ratefits) - Tells whether the buffer holds a picture of so many bits.
- [RatePicture](#ratepicture) - Chooses the quantiser of a picture about to be coded.
- [RateRecount](#raterecount) - Counts bits a picture took beyond what RateCoded was told.
- [RateRow](#raterow) - Chooses the quantiser of the next row of a picture being coded.
- [SceneCut](#scenecut) - Whether a picture starts a new scene.
- [StepIndex](#stepindex) - Finds the quantiser whose step is nearest the one wanted.

## BlockDistortion

Measures how far a prediction is from the block it predicts.

**SYNOPSIS**

```zig
fn BlockDistortion(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u32
```

**SINCE**

1.0. LVO -20.

**INPUTS**

- `metric` - `VEDIST_SAD`, `VEDIST_SATD4`, `VEDIST_SATD8` or
  `VEDIST_SATD`, with `VEDISTF_HALVED` or not.
- `source`, `source_stride` - the block's first sample in the picture
  being coded, and the bytes from one row to the next.
- `prediction`, `prediction_stride` - the prediction's, likewise.
- `width`, `height` - the block's size in samples: multiples of 4 for
  the SATDs, of 8 for `VEDIST_SATD8`; any for `VEDIST_SAD`.

**RESULT**

The distortion; ~0 for a metric not listed.

**BEHAVIOR**

`VEDIST_SAD` adds up the absolute differences of the samples. The
SATDs cut the block's differences into 4x4 or 8x8 parts, take each
part's 2-D Hadamard transform, and add up the magnitudes of its
coefficients: a 4x4 part's sum halved, an 8x8 part's a quarter, each
rounded to the nearest - and with `VEDISTF_HALVED` halved once more,
a 4x4's a quarter and an 8x8's an eighth. That keeps them near the
SAD of a residual of detail; on a smooth one they are less, as the
transform takes it in fewer coefficients - closer to the bits it will
take. `VEDIST_SATD` takes 8x8 parts where the block's width and height
are both multiples of 8, else 4x4 ones.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it touches nothing but the two blocks.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The blocks stay the caller's; nothing is kept.

**NOTES**

A width or height that is not a multiple of the parts measures the
last part whole, past the block: the samples there must be there to
read. A part's coefficients are at most 16320 apart, so any 8-bit
samples are measured exactly. A SATD is at most 510 a sample and a
SAD 255, so a block of up to 2^23 samples (4096 x 2048) is measured
within the 32 bits of the result; a larger one is not checked, and
its sum wraps.

**BUGS**

None known.

**SEE ALSO**

`CandidateDistortions`, `BlockSse`, `MotionSearch`

**EXAMPLES**

```zig
const sad = veb.BlockDistortion(videoencode.VEDIST_SAD, source, stride, pred, 16, 16, 16);
const satd = veb.BlockDistortion(videoencode.VEDIST_SATD4, source, stride, pred, 16, 16, 16);
```

## BlockSse

Adds up the squared differences of two blocks.

**SYNOPSIS**

```zig
fn BlockSse(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) u64
```

**SINCE**

1.0. LVO -28.

**INPUTS**

- `source`, `source_stride` - the block in the picture being coded.
- `prediction`, `prediction_stride` - what it is held against: a
  prediction, a reconstruction, a filtered picture.
- `width`, `height` - the block's size in samples, any; a row at most
  66051 samples.

**RESULT**

The sum of the squares of the samples' differences.

**BEHAVIOR**

Each row's squares are added up in 32 bits and the rows' sums in 64,
so a whole picture's is measured as well as a block's.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it touches nothing but the two blocks.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The blocks stay the caller's; nothing is kept.

**NOTES**

It returns 64 bits: on the 32-bit chips in two registers.

**BUGS**

None known.

**SEE ALSO**

`BlockDistortion`

**EXAMPLES**

```zig
const squared = veb.BlockSse(source, stride, reconstructed, store_stride, 32, 32);
const j = @as(f64, @floatFromInt(squared)) + lambda * bits;
```

## CabacBinCosts

Fills a table of the bits a bin costs in each of a context's states.

**SYNOPSIS**

```zig
fn CabacBinCosts(base: *VideoEncodeBase, model: u32, one_bit: u32, costs: *[128]u32) void
```

**SINCE**

1.0. LVO -76.

**INPUTS**

- `model` - `VECABAC_RANGE` or `VECABAC_IDEAL`: where a state's
  probability comes from.
- `one_bit` - the table's units to a bit: 256 for 1/256 of a bit.
- `costs` - the table to fill.

**RESULT**

`costs[context ^ bin]`, for a context's byte - its state times two
plus its most probable symbol - and a bin's value: an even index is
the most probable symbol's cost in its state, the odd one after it
the least probable's. A model not listed leaves the table as it was.

**BEHAVIOR**

A bin's cost is -log2 of its symbol's probability, times `one_bit`,
rounded. Under `VECABAC_RANGE` the least probable symbol's probability
in a state is the mean, over the four quarters of the coder's range,
of its range (rangeTabLPS) against the quarter's middle (288 + 64 *
quarter). Under `VECABAC_IDEAL` it is the probability the state
machine was made from: 0.5 * a^state, a = (0.01875 / 0.5)^(1/63).

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The table is the caller's; nothing is kept.

**NOTES**

Made once, when an encoder is made: 64 states' logarithms.

**BUGS**

None known.

**SEE ALSO**

`QpLambda`

**EXAMPLES**

```zig
var costs: [128]u32 = undefined;
veb.CabacBinCosts(videoencode.VECABAC_IDEAL, 1 << 15, &costs);
bits += costs[ctx[index] ^ bin];
```

## CandidateDistortions

Measures one block against a set of candidate predictions.

**SYNOPSIS**

```zig
fn CandidateDistortions(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, predictions: [*]const u8, prediction_stride: usize, prediction_step: usize, count: u32, mask: u32, width: u32, height: u32, results: [*]u32) void
```

**SINCE**

1.0. LVO -24.

**INPUTS**

- `metric` - as BlockDistortion's.
- `source`, `source_stride` - the block in the picture being coded.
- `predictions` - the first candidate's first sample; candidate n's
  is `prediction_step * n` bytes on, each `prediction_stride` a row.
- `count` - the candidates, at most 32.
- `mask` - bit n set for candidate n to be measured.
- `width`, `height` - as BlockDistortion's.
- `results` - room for `count` distortions.

**RESULT**

`results[n]` is candidate n's distortion where its bit is set in
`mask`, else ~0.

**BEHAVIOR**

Each candidate is measured as BlockDistortion measures it, in turn:
the predictions of a block's modes made side by side, in one array,
cost one call instead of one each.

**CONTEXT**

- Waits: no.
- Interrupts: yes - it touches nothing but the blocks and `results`.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Everything stays the caller's; nothing is kept.

**NOTES**

A candidate whose bit is clear is not read at all: its samples need
not be made.

**BUGS**

None known.

**SEE ALSO**

`BlockDistortion`

**EXAMPLES**

```zig
// Nine 4x4 predictions, 16 bytes each, the allowed ones in `allowed`.
var satds: [9]u32 = undefined;
veb.CandidateDistortions(videoencode.VEDIST_SATD4, source, stride, &pred4[0], 4, 16, 9, allowed, 4, 4, &satds);
```

## InitCutMeasure

A cut measure set up for pictures `width` x `height`.

**SYNOPSIS**

```zig
fn InitCutMeasure(base: *VideoEncodeBase, measure: *VeCutMeasure, width: u32, height: u32) usize
```

**SINCE**

1.3. LVO -92.

**INPUTS**

- `measure` - the caller's; set up whole.
- `width`, `height` - the pictures' brightness, in samples.

**RESULT**

The bytes of the two reduced pictures, for the caller to allocate and
set `measure.planes` to; 0 where a reduced picture holds no 16x16
area - `planes` then stays null, and no cut is measured.

**BEHAVIOR**

A picture is reduced by the largest square, 2, 4, 8 or 16 samples
across, that leaves it at least `VECUT_WIDTH` samples wide: 1080p and
4K to 480 x 270, 720p to 640 x 360; a picture under 960 samples wide
is measured whole. PictureCut's 16x16 areas then span a thirtieth to
a sixtieth of the picture's width, whatever its size. Nothing is
kept yet: the first picture `MeasureCut` is given has no reference.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the measure is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated: the memory `planes` points to is the caller's,
and freed by the caller once the measure is done with.

**NOTES**

None.

**BUGS**

None known.

**SEE ALSO**

`MeasureCut`, `KeepCutPicture`, `PictureCut`

**EXAMPLES**

```zig
const bytes = veb.InitCutMeasure(&enc.cuts, width, height);
if (bytes != 0) enc.cuts.planes = @ptrCast(sys.AllocVec(bytes, exec.MEMF_ANY) orelse return error.NoMemory);
```

## InitRateControl

Sets up the control that chooses each picture's quantiser.

**SYNOPSIS**

```zig
fn InitRateControl(base: *VideoEncodeBase, control: *VeRateControl, settings: *const VeRateSettings) void
```

**SINCE**

1.0. LVO -40.

**INPUTS**

- `control` - the caller's memory for the control's state.
- `settings` - what it works with, copied: the mode, the quantiser's
  scale, the bit rate, the buffer, the pictures a second and between
  key pictures, the quantisers allowed, the model's first
  coefficients and least complexity, for `VERATE_TABLE` the table
  of steps, and the flags: `VERATEF_ROWS`, `VERATEF_TIMES` (SINCE
  1.4).

**RESULT**

Nothing; `control` is ready for RatePicture.

**BEHAVIOR**

**A constant quantiser** (`VERATE_CONSTANT`) codes every picture at
`settings.quantiser`.

**An average bit rate** (`VERATE_AVERAGE`) aims at `bit_rate` bits a
second over the stream, through a decoder's buffer of `buffer` bits:
filled at the bit rate, a picture's bits taken out of it when the
picture is due. It must never run dry - a picture's bits not all there
when it is due - and should never be full while bits are still
coming. It starts nine tenths full.

**Pictures at times of their own** (`VERATEF_TIMES`, SINCE 1.4) - a
screen recorded only when something changed, at most `rate` a second
- fill the buffer by the time between them rather than a picture's
worth each: the caller says before each picture but the first how
long after the one before it comes (`RateElapsed`). `rate` is then
the most pictures a second, the rate each is planned at; a picture
after a pause may take more of what the pause brought. The bit rate
is the most the stream takes: a full buffer is a still stretch, no
picture is coded finer to spend it, and what it had no room for is
not made up for afterwards.

**The model.** A picture of kind k (key or inter) takes
`coeff[k] * complexity / step` bits: `complexity` is what the encoder
measured of the picture before coding it - the SATD of its cheapest
simple prediction - plus `least_complexity` for each of its units,
`step` its quantiser's step, and `coeff[k]` is learned from each
picture of the kind coded, a running mean, starting from
`first_coeff[k]`.

**The quantiser's scale.** Under `VERATE_QP` the quantiser is a QP,
its step `2^((QP - 4) / 6)`: a picture's QP is chosen as a real number
and rounded, an inter picture's moves at most 3 QPs from the last
one's, and RateCoarser adds 4. Under `VERATE_TABLE` it is an index into
`steps`, each `step_divisor` times its step: the step is chosen as a
real number and the index of the nearest taken, an inter picture's
moves at most a factor of the square root of 2 from the last one's,
and RateCoarser takes a step half again as coarse.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

`control` is the caller's and stays so; the library keeps no pointer
to it. `settings.steps` must stay as long as the control is used.

**NOTES**

The calls to come: SceneCut or PictureCut where a picture's kind is
decided, RateElapsed under `VERATEF_TIMES` before each picture but
the first, RatePicture before it is coded, RateRow after each row of
it with `VERATEF_ROWS`, RateFits and RateCoarser when it is coded
again, RateCoded after it, RateRecount when its bits turn out other
than told.

**BUGS**

None known.

**SEE ALSO**

`RatePicture`, `RateRow`, `RateFits`, `RateCoarser`, `RateCoded`,
`RateRecount`, `RateElapsed`, `QpStep`, `SceneCut`, `PictureCut`

**EXAMPLES**

```zig
var control: videoencode.VeRateControl = undefined;
veb.InitRateControl(&control, &.{
    .mode = videoencode.VERATE_AVERAGE,
    .bit_rate = 2_000_000,
    .buffer = 2_000_000,
    .rate = 25,
    .first_coeff = .{ 1.2, 1.0 },
    .least_complexity = 64,
    .quantiser = 26,
    .least = 10,
    .most = 51,
});
```

## KeepCutPicture

The picture `MeasureCut` reduced last kept as the next one's reference.

**SYNOPSIS**

```zig
fn KeepCutPicture(base: *VideoEncodeBase, measure: *VeCutMeasure) void
```

**SINCE**

1.3. LVO -100.

**INPUTS**

- `measure` - set up by `InitCutMeasure`, a picture measured since.

**RESULT**

None.

**BEHAVIOR**

The half of `planes` the picture was reduced into becomes the
reference, and the other one takes the next picture. Without
`planes` nothing changes.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the measure is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or freed.

**NOTES**

An encoder keeps each picture it codes; one that may be refused a
picture keeps it only once it is taken, so that the picture given
again is weighed against the same reference.

**BUGS**

None known.

**SEE ALSO**

`MeasureCut`, `InitCutMeasure`

**EXAMPLES**

```zig
const cut = veb.MeasureCut(&enc.cuts, source.planes[0], source.stride[0], !due);
veb.KeepCutPicture(&enc.cuts);
```

## MeasureCut

Whether a picture starts a new scene after the one kept before it, both reduced.

**SYNOPSIS**

```zig
fn MeasureCut(base: *VideoEncodeBase, measure: *VeCutMeasure, luma: [*]const u8, pitch: usize, ask: bool) bool
```

**SINCE**

1.3. LVO -96.

**INPUTS**

- `measure` - set up by `InitCutMeasure`.
- `luma`, `pitch` - the picture's brightness, of the size
  InitCutMeasure was given, a sample a byte, rows `pitch` bytes
  apart.
- `ask` - whether a cut is asked for: false for a picture coded as a
  key picture anyway, which is only reduced.

**RESULT**

PictureCut's answer of the reduced picture after the one kept: true
where it starts a new scene. False where `ask` is false, no picture
was kept yet, or `measure.planes` is null.

**BEHAVIOR**

The picture is reduced into the half of `planes` that is not the
reference, each sample the rounded mean of its square of the
picture's; the columns and rows past the last whole square are left
out. It becomes the next one's reference only by `KeepCutPicture`.

Reduced, a picture that pans or shakes fast is seldom taken for a
cut: its areas still lie near where they were, while a new scene's
do not. Of ten minutes of a feature film at 1080p - 111 cuts by
ffmpeg's scene score - PictureCut on the whole pictures found 107 and
took 109 pictures that are none for cuts besides; reduced it found
106 and took 8. Of ten minutes of an animated film, 170 cuts, it
found 165 and took 1233, reduced 158 and 224.

**CONTEXT**

- Waits: no.
- Interrupts: no: it reads a whole picture.
- Locks: none needed: the measure is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated; `luma` is only read.

**NOTES**

It reads the brightness once and measures a sixteenth of the areas
at 1080p: 0.13 to 0.2 ms a 720p or 1080p picture on a Zen 5 core,
against 0.6 and 1.4 ms for PictureCut on the whole picture.

**BUGS**

A cut between two scenes alike in their coarse shapes is missed more
often than on the whole picture: 12 of the animated film's 170 where
the whole picture missed 5. A flash is a cut as PictureCut takes it
(SceneCut's BUGS).

**SEE ALSO**

`InitCutMeasure`, `KeepCutPicture`, `PictureCut`, `SceneCut`

**EXAMPLES**

```zig
const due = since_key >= gop;
const cut = veb.MeasureCut(&enc.cuts, source.planes[0], source.stride[0], !due);
veb.KeepCutPicture(&enc.cuts);
```

## MotionSearch

Searches the vector that predicts a block for the least cost.

**SYNOPSIS**

```zig
fn MotionSearch(base: *VideoEncodeBase, search: *const VeMotionSearch, found: *VeMotionFound) void
```

**SINCE**

1.0. LVO -72.

**INPUTS**

- `search` - the block, the reference, the starts, the stages, the
  bounds, how the fractions are predicted and what a vector costs
  (`VeMotionSearch`).
- `found` - where the vector found goes, and its cost.

**RESULT**

`found.mv`, the vector in `1 << unit_shift` to a sample, and - where
the rates are tables - `found.cost`: its distortion by the fine
metric (by SAD without fine stages) times `weight` plus its rate.

**BEHAVIOR**

**The cost** of a vector is its distortion times `weight` plus its
rate: `(lambda * bits) >> shift` by `rates`, the bits those of its
difference from the nearer predictor; or the real number `rate_hook`
answers, the costs then real numbers too. A vector is better only
when it costs strictly less, so of those that cost the same the one
weighed first stays.

**The starts.** Each is rounded to the nearest whole sample. The
first is the best so far, whatever it costs; each other is passed
over where it is the best so far already, and weighed, by SAD, where
not. A start beyond the bounds is moved to the nearest whole sample
inside them - or passed over with `VEMF_SKIP_OUTSIDE`, the first
excepted.

**The whole-sample stages**, in order: each round weighs the stage's
points around the best so far, `scale` vector units a unit, by SAD -
those inside the bounds, and with `VEMSF_RANGE` within `range` of the
vector the stages began from - and the round is repeated while it
finds a better one, `rounds` times at most.

**The fine stages** begin with the best whole sample weighed again by
`fine_metric`, then go as the whole-sample ones, by `fine_metric`. A
fraction's prediction is the lattice's point, or the rounded mean of
two of them, at the vector's whole sample (`lattice`, quarter samples,
the means made in `work`); with `VEMSF_EXACT` a position between the
half samples is the `predict` hook's instead, and without a lattice
every one is. With `VEMSF_CONFIRM` a stage that moved has its new
best weighed again through the hook, and goes back where that costs
no less than where it moved from. `VEMSF_UNBOUNDED` weighs points
beyond the bounds too, as the hook allows.

**CONTEXT**

- Waits: no.
- Interrupts: yes, its hooks too.
- Locks: none needed: everything is the caller's.
- Process: a task will do; the hooks run on the caller's stack.

**OWNERSHIP**

Everything stays the caller's; nothing is kept. The hooks' samples
need last only until the next call of the hook.

**NOTES**

The reference's planes reach past the picture's edge as far as the
bounds let a block go, the fractions' second point and the hook's
filters included: the search reads them without a check.

**BUGS**

None known.

**SEE ALSO**

`BlockDistortion`, `QpLambda`

**EXAMPLES**

```zig
// A hexagon of two samples while it moves, then the diamond of one,
// then the eight half and the eight quarter samples around the best.
const hexagon = [_][2]i8{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
const diamond = [_][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
const square = [_][2]i8{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };
const stages = [_]videoencode.VeMotionStage{
    .{ .points = &hexagon, .count = 6, .scale = 4, .rounds = 16, .flags = 0 },
    .{ .points = &diamond, .count = 4, .scale = 4, .rounds = videoencode.VEROUNDS_UNTIL_STILL, .flags = 0 },
};
const fine = [_]videoencode.VeMotionStage{
    .{ .points = &square, .count = 8, .scale = 2, .rounds = 1, .flags = 0 },
    .{ .points = &square, .count = 8, .scale = 1, .rounds = 1, .flags = 0 },
};
var found: videoencode.VeMotionFound = .{};
veb.MotionSearch(&.{ ...the block, &stages, &fine... }, &found);
```

## PictureCut

Whether a picture starts a new scene after the picture before it.

**SYNOPSIS**

```zig
fn PictureCut(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, reference: [*]const u8, reference_stride: usize, width: u32, height: u32) bool
```

**SINCE**

1.1. LVO -84.

**INPUTS**

- `source`, `source_stride` - the picture's brightness, a sample a
  byte, rows `source_stride` bytes apart.
- `reference`, `reference_stride` - the brightness of the picture it
  would be predicted from, as the encoder reconstructed it.
- `width`, `height` - the samples of both to weigh.

**RESULT**

SceneCut's answer: true where the picture is to be coded as a key
picture, the rate control told `VERATE_CUT`.

**BEHAVIOR**

Each 16x16 area wholly inside `width` x `height` is measured by
`VEDIST_SATD4` against its own mean - its key complexity - and
against the same area of `reference` - its difference -, the less of
the two its inter complexity; the sums go to SceneCut. An area cut
by the right or the bottom edge is left out.

**CONTEXT**

- Waits: no.
- Interrupts: no: it measures a whole picture.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept; both pictures are only read.

**NOTES**

It costs two 16x16 SATDs an area, some sixteen thousand on a 1080p
picture, and runs on the caller's core: on one core of a Ryzen 9
9950X 0.63 ms a 720p picture and 1.4 ms a 1080p one, a quarter of a
percent of a picture's encode in H.265 at `VENC_PRESET_FASTEST` or
less, a tenth of one in AV1. An encoder that measures its pictures
this way already - by 16x16 areas and `VEDIST_SATD4` - hands its own
sums to SceneCut instead.

**BUGS**

None known.

**SEE ALSO**

`SceneCut`, `MeasureCut`, `BlockDistortion`, `RatePicture`

**EXAMPLES**

```zig
const due = since_key >= gop;
const cut = !due and veb.PictureCut(source.planes[0], source.stride[0], reference.planes[0], reference.stride[0], width, height);
const kind = if (cut) videoencode.VERATE_CUT else if (due) videoencode.VERATE_KEY else videoencode.VERATE_INTER;
```

## QpLambda

The multiplier that turns bits into distortion at a QP.

**SYNOPSIS**

```zig
fn QpLambda(base: *VideoEncodeBase, qp: f64, weight: f64) f64
```

**SINCE**

1.0. LVO -32.

**INPUTS**

- `qp` - the QP, on the scale whose step doubles every 6.
- `weight` - the codec's own factor.

**RESULT**

`weight * 2^((qp - 12) / 3)`.

**BEHAVIOR**

Lambda grows with the square of the quantiser's step: a bit is worth
more of the picture's detail the coarser it is quantised. The result
is lambda for distortions measured as squared errors; for sums of
differences - a SATD - its square root serves.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

The weight is the codec's choice: 0.85 is the usual one for H.264's
mode decision, 0.57 for H.265's.

**BUGS**

None known.

**SEE ALSO**

`QpStep`

**EXAMPLES**

```zig
// A table in sixteenths for costs measured as SATDs.
for (&table, 0..) |*entry, qp| {
    const lambda = veb.QpLambda(@floatFromInt(qp), 0.85);
    entry.* = @max(1, @as(u32, @intFromFloat(@round(@sqrt(lambda) * 16.0))));
}
```

## QpStep

The quantiser's step of a QP.

**SYNOPSIS**

```zig
fn QpStep(base: *VideoEncodeBase, qp: f64) f64
```

**SINCE**

1.0. LVO -36.

**INPUTS**

- `qp` - the QP, whole or not.

**RESULT**

`2^((qp - 4) / 6)`: 1 at QP 4, doubling every 6.

**BEHAVIOR**

The step H.264's and H.265's quantisers divide a coefficient by, in
the scale of the samples. A rate control under `VERATE_QP` works in
it, and a picture's mean step - what RateCoded learns from - is the
mean of its units' steps.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**BUGS**

None known.

**SEE ALSO**

`QpLambda`, `RateCoded`

**EXAMPLES**

```zig
step_sum += veb.QpStep(@floatFromInt(unit_qp));
```

## RateAgain

Whether the picture just coded is coded again, at the quantiser set.

**SYNOPSIS**

```zig
fn RateAgain(base: *VideoEncodeBase, control: *VeRateControl, bits: u64, mean_step: f64) bool
```

**SINCE**

1.2. LVO -88.

**INPUTS**

- `control` - after RatePicture for the picture, before RateCoded.
- `bits` - the picture's bits as coded.
- `mean_step` - under `VERATE_QP` the mean of its units' steps, as
  RateCoded takes it; under `VERATE_TABLE` not read.

**RESULT**

True where the picture is to be coded again, at `control.quantiser`
(and `control.row_quantiser`, `control.expected` with it); false
where it is kept as it is.

**BEHAVIOR**

Only the first inter picture after a cut (`VERATE_CUT`) is weighed,
and once: it is planned with the inter coefficient learned on the
scene before, which may say nothing of the new one. Where it took
more than twice the bits expected and more than its share of the
bit rate, the inter coefficient becomes the one its bits show -
`bits * step / complexity` - and its quantiser is chosen again as
RatePicture chooses it, with that coefficient. A quantiser no
coarser than the one it was coded at is no reason to code it again:
the picture is kept and the quantiser left as it was, the
coefficient its bits show kept with them.

A still scene - its inter pictures coded mostly skipped, a few bits
each - teaches a coefficient a fourth (H.264) to a thirteenth (H.265)
of what a busy scene's inter pictures take: coded at the still
scene's quantiser, the busy scene's first inter picture took up to
half the buffer, and the pictures after it were starved. Measured on
a 1080p film and two 720p clips, the first inter pictures after a cut
took 0.1 to 1.4 times what was expected, and are kept; those of a
busy scene after a quiet one 1.9 to 13 times. Kept as well: every
picture under a constant quantiser, every key picture, and every
inter picture but a cut's first.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

It is asked before RateFits: the picture coded again is then held to
the buffer as any other is, and told to RateCoded once, as it is
kept.

**BUGS**

The picture coded again teaches RateCoded the coefficient of its
coarser quantiser, which runs higher: where the buffer held enough
anyway, the pictures after it come out coarser than they need to.
After the film's last cut H.264 at MEDIUM coded the first three 6 QPs
coarser, the worst of the ten 2.7 dB worse, where H.265 and AV1,
their buffers near empty, kept 9 and 12 dB more in theirs.

Where the cut was a flash and the first inter picture after it is
the old scene back, predicted from the flash alone, it is coded again
coarse, and the still pictures that copy it stay so: H.264, whose P
pictures code it almost all in Intra_16x16 macroblocks, took 3.5
times what was expected for it, and coded again it was 5.6 dB worse
at FASTEST and 5.5 at MEDIUM than kept. H.265 and AV1 coded it within
what was expected. Of H.264's film the worst picture gained 0.5 and
0.7 dB: h264.vcodec does not ask it.

**SEE ALSO**

`RatePicture`, `RateFits`, `RateCoded`, `SceneCut`

**EXAMPLES**

```zig
var coded = try enc.codePicture(enc.control.quantiser);
if (veb.RateAgain(&enc.control, coded.bits, coded.mean_step)) coded = try enc.codePicture(enc.control.quantiser);
while (!veb.RateFits(&enc.control, coded.bits)) {
    if (!veb.RateCoarser(&enc.control)) break;
    coded = try enc.codePicture(enc.control.quantiser);
}
veb.RateCoded(&enc.control, coded.bits, coded.mean_step);
```

## RateCoarser

Makes the picture's quantiser coarser for another try.

**SYNOPSIS**

```zig
fn RateCoarser(base: *VideoEncodeBase, control: *VeRateControl) bool
```

**SINCE**

1.0. LVO -56.

**INPUTS**

- `control` - after RatePicture for the picture.

**RESULT**

True with `control.quantiser` coarser; false under a constant
quantiser or where it is `settings.most` already.

**BEHAVIOR**

Under `VERATE_QP` the QP goes 4 up; under `VERATE_TABLE` to the index
of the step nearest half again the step it had, one up at the least.
Either is held to `settings.most`. The next row's quantiser and the
bits the picture is expected to take follow it.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**BUGS**

None known.

**SEE ALSO**

`RateFits`, `RatePicture`

**EXAMPLES**

```zig
while (!veb.RateFits(&enc.control, coded.bits)) {
    if (!veb.RateCoarser(&enc.control)) break;
    coded = try enc.codePicture(enc.control.quantiser);
}
```

## RateCoded

Tells the control what the picture took.

**SYNOPSIS**

```zig
fn RateCoded(base: *VideoEncodeBase, control: *VeRateControl, bits: u64, mean_step: f64) void
```

**SINCE**

1.0. LVO -60.

**INPUTS**

- `control` - after RatePicture for the picture.
- `bits` - the picture's bits as coded.
- `mean_step` - under `VERATE_QP` the mean of its units' steps
  (QpStep of each unit's QP), as rows may have moved them; under
  `VERATE_TABLE` not read: the picture's index gives the step.

**RESULT**

Nothing.

**BEHAVIOR**

The model's coefficient of the picture's kind becomes the mean of
the one before and `bits * step / complexity` - the first picture of
a kind's alone. An inter picture's quantiser is what the next one
moves from. The buffer gives up the picture's bits and takes a
picture's worth of the bit rate; it keeps the least it was left with
and the most it would have held, and stops filling while it is full:
a full buffer is no fault, only bits the stream could have used.
Under `VERATEF_TIMES` it takes nothing here: `RateElapsed` brings each
picture's bits before it is planned.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

Under a constant quantiser nothing changes.

**BUGS**

None known.

**SEE ALSO**

`RatePicture`, `RateRecount`, `RateElapsed`, `QpStep`

**EXAMPLES**

```zig
veb.RateCoded(&enc.control, coded.bits, step_sum / @as(f64, @floatFromInt(units)));
```

## RateElapsed

Tells the control how long after the picture before the next one comes, and whether a key picture is due by the time.

**SYNOPSIS**

```zig
fn RateElapsed(base: *VideoEncodeBase, control: *VeRateControl, seconds: f64) bool
```

**SINCE**

1.4. LVO -104.

**INPUTS**

- `control` - from InitRateControl, with `VERATEF_TIMES`.
- `seconds` - from the picture before to the one about to be planned
  (RatePicture), each at the time it is shown; below 0 taken as 0.

**RESULT**

True where `gop` pictures' time at `rate` has passed since the last
key picture was planned - half a picture's time sooner, for times
rounded to the microsecond -: the picture is to be a key picture.
False without `VERATEF_TIMES`.

**BEHAVIOR**

Under an average bit rate the buffer takes the bits the bit rate
brought in that time, as a decoder's buffer fills while it waits, up
to its size; bits it has no room for are not owed - the spending the
control makes up over two seconds counts only what the buffer held,
so a desktop still for a minute is not made up for by the pictures
after it.

RatePicture plans the next picture as if the pictures went on at
`rate`, since what follows a pause is not known: motion that goes on
after it would otherwise start from a quantiser the pictures after it
climb back from only slowly, overshooting the rate. A picture after a
pause - more than a picture's time at the rate - may then be finer
than that plan, by as much as an inter picture's quantiser moves from
the last (three QPs), where the bits its time brought and the buffer
allow (`picture_bits`, the time's bits or a picture's at the rate,
whichever is more). A picture that comes sooner than a picture's time
at the rate is planned as one at the rate; the buffer bounds it.

The time since the last key picture is counted under a constant
quantiser too; RatePicture of a key picture or a cut starts it again.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

It is called before every picture but the first, which is planned
with a picture's bits at the rate and a buffer nine tenths full. A
stream whose pictures come at most `rate` a second has its key
pictures `gop` pictures' time apart at most this way, however few
came between - and where they come at the rate, as many pictures
apart as counted.

**BUGS**

None known.

**SEE ALSO**

`InitRateControl`, `RatePicture`, `RateCoded`

**EXAMPLES**

```zig
var key = !enc.coded_any or enc.since_key >= enc.gop;
if (enc.coded_any and veb.RateElapsed(&enc.control, @as(f64, @floatFromInt(time - enc.last_time)) / 1e6)) key = true;
const qp = veb.RatePicture(&enc.control, complexity, if (key) ve.VERATE_KEY else ve.VERATE_INTER, mbs, mb_rows);
```

## RateFits

Tells whether the buffer holds a picture of so many bits.

**SYNOPSIS**

```zig
fn RateFits(base: *VideoEncodeBase, control: *const VeRateControl, bits: u64) bool
```

**SINCE**

1.0. LVO -52.

**INPUTS**

- `control` - after RatePicture for the picture.
- `bits` - the picture's bits as coded, all that the decoder's buffer
  gives up for it.

**RESULT**

True under a constant quantiser, and where `bits` are no more than
the buffer holds when the picture is due; false where the buffer
would run dry.

**BEHAVIOR**

A picture that does not fit is coded again, coarser (RateCoarser),
until it fits or its quantiser is the coarsest: then it is taken as
it is.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**BUGS**

None known.

**SEE ALSO**

`RateCoarser`, `RateCoded`

**EXAMPLES**

```zig
while (!veb.RateFits(&enc.control, coded.bits)) {
    if (!veb.RateCoarser(&enc.control)) break;
    coded = try enc.codePicture(enc.control.quantiser);
}
```

## RatePicture

Chooses the quantiser of a picture about to be coded.

**SYNOPSIS**

```zig
fn RatePicture(base: *VideoEncodeBase, control: *VeRateControl, complexity: u64, kind: u32, units: u32, rows: u32) i32
```

**SINCE**

1.0. LVO -44.

**INPUTS**

- `control` - from InitRateControl.
- `complexity` - what the encoder measured of the picture: the SATD
  of its cheapest simple prediction - for a key picture without the
  reference's.
- `kind` - `VERATE_KEY`, `VERATE_INTER`, or `VERATE_CUT` (since
  1.1) for a key picture where the scene changes (SceneCut).
- `units` - the units `least_complexity` counts: 16x16 areas, 8x8
  blocks, as the codec chose.
- `rows` - the rows RateRow is asked after.

**RESULT**

The picture's quantiser - a QP, or an index into the table of steps -
also in `control.quantiser` and `control.row_quantiser`.

**BEHAVIOR**

Under a constant quantiser it is `settings.quantiser`. Under an
average bit rate the step inter pictures are coded at follows from
one interval's budget: `gop` pictures' bits, the key picture's at a
step the square root of 2 finer (three QPs: its picture is the
reference of all the others) and the inter pictures' at that step.
The inter pictures' complexity is a running mean, so that the step
follows a stretch of the film rather than each picture, and a
picture's own complexity moves it as far as its weight of 0.4 says: a
busy picture takes more bits and a coarser step both. Then:
- what was spent beyond the bit rate so far is made up over the next
  two seconds, the step scaled by up to two either way;
- an inter picture's quantiser moves at most three QPs, or a factor
  of the square root of 2, from the last one's;
- the buffer comes first: no picture is expected to leave less than a
  tenth of it, and none so little that it would be full - but under
  `VERATEF_TIMES`, where a full buffer is a still stretch;
- the quantiser is held within `settings.least` and `settings.most`.

**Pictures at times of their own** (`VERATEF_TIMES`) are planned as
if the pictures went on at `rate`, since what follows a pause is not
known; a picture after a pause - more than a picture's time at the
rate since the one before (`RateElapsed`) - may be up to three QPs
finer than that, where the bits its time brought and the buffer
allow.

**A cut** (`VERATE_CUT`) is a key picture that ends the scene before
it as well: the inter pictures' running complexity is dropped - the
first inter picture after the cut sets it afresh, as at the stream's
start - and that picture's quantiser is not held to the last inter
picture's. The scene before says nothing of the one after: held to a
still scene's fine quantiser, three QPs a picture, the busy pictures
after a cut would take the buffer in a few pictures and starve those
after them. The coefficients the model learned are kept: they say
what a picture's complexity costs, whatever its scene; the encoder
may weigh the first inter picture after the cut once more as it is
coded (`RateAgain`).

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

The bits a picture is expected to take at its quantiser are kept in
`control.expected`, which RateRow holds a picture's rows against.

**BUGS**

None known.

**SEE ALSO**

`InitRateControl`, `RateRow`, `RateCoded`, `RateAgain`, `RateElapsed`,
`SceneCut`

**EXAMPLES**

```zig
const qp = veb.RatePicture(&enc.control, complexity, videoencode.VERATE_INTER, mbs, mb_rows);
```

## RateRecount

Counts bits a picture took beyond what RateCoded was told.

**SYNOPSIS**

```zig
fn RateRecount(base: *VideoEncodeBase, control: *VeRateControl, extra: f64) void
```

**SINCE**

1.0. LVO -64.

**INPUTS**

- `control` - after RateCoded for the picture.
- `extra` - the bits it took beyond those told; fewer where negative.

**RESULT**

Nothing.

**BEHAVIOR**

The bits are spent, and out of the buffer: its least is kept, and it
holds no more than its size. The model is not taught again.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

For an encoder that learns what its headers and containers took only
once they are written. Under a constant quantiser nothing changes.

**BUGS**

None known.

**SEE ALSO**

`RateCoded`

**EXAMPLES**

```zig
veb.RateRecount(&enc.control, @as(f64, @floatFromInt(around)) - guessed);
```

## RateRow

Chooses the quantiser of the next row of a picture being coded.

**SYNOPSIS**

```zig
fn RateRow(base: *VideoEncodeBase, control: *VeRateControl, complexity_done: u64, bits: u64, done: u32) i32
```

**SINCE**

1.0. LVO -48.

**INPUTS**

- `control` - after RatePicture for the picture.
- `complexity_done` - the complexity of the rows done, as RatePicture's
  `complexity` counts it.
- `bits` - the bits the rows done took.
- `done` - how many rows are done.

**RESULT**

The next row's quantiser, also in `control.row_quantiser`.

**BEHAVIOR**

Under a constant quantiser, without `VERATEF_ROWS`, or before any row
is done, it stays the picture's. Otherwise the bits so far are held
against the picture's expected bits in proportion to the complexity
of its rows so far - unless they are under a tenth of it, too little
to tell by: the rest of the picture is coded a QP coarser when it is
on its way to a quarter more, two when past what the buffer holds,
a QP finer when to a quarter less - within three QPs finer and six
coarser than the picture's, and `settings.least` and `settings.most`.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed: the control is the caller's.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

The steps are whole QPs: it serves `VERATE_QP`.

**BUGS**

None known.

**SEE ALSO**

`RatePicture`, `RateCoded`

**EXAMPLES**

```zig
row_qp = veb.RateRow(&enc.control, complexity_done, bits_so_far, row);
```

## SceneCut

Whether a picture starts a new scene.

**SYNOPSIS**

```zig
fn SceneCut(base: *VideoEncodeBase, key_complexity: u64, inter_complexity: u64, difference: u64) bool
```

**SINCE**

1.1. LVO -80.

**INPUTS**

- `key_complexity` - the picture's brightness measured as a key
  picture: the SATD of each 16x16 area against its own mean, summed.
- `difference` - the SATD of each area against the reference's
  prediction - the area unmoved, or moved as the encoder has reason
  to expect -, summed.
- `inter_complexity` - of each area the less of the two, summed.

All three by `VEDIST_SATD4`, without `least_complexity`: the bounds
below were found by that measure (PictureCut's).

**RESULT**

True where the picture starts a new scene: the encoder codes it as a
key picture and tells RatePicture `VERATE_CUT`. False where it is
coded as an inter picture, and for a picture with no detail at all
(`key_complexity` 0).

**BEHAVIOR**

A picture is a cut where its reference predicts it hardly better
than its own areas' means do - `inter_complexity` at least 0.985 of
`key_complexity` - and where it differs from the reference by more
than noise does: `difference` at least twice `key_complexity`. The
first says an inter picture would cost about as much as a key
picture, so the key picture costs little more and gives a player a
place to start. The second keeps a still picture of grain or noise -
whose means predict it as well as its reference does, while it lies
some 1.4 times its key complexity from the reference - an inter
picture.

Measured on a 1080p film and two 720p clips, each cut came out at
0.988 to 1.0 and 2.5 to 22 times; the busiest pictures that are not
cuts at up to 0.982 - those of them at 0.97 or more below 2 times -,
and coded as inter pictures they took a third fewer bits than as key
pictures.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

Nothing is allocated or kept.

**NOTES**

The interval between key pictures is the encoder's to keep: it asks
SceneCut of a picture that is not due to be a key picture anyway,
and counts the interval from the last key picture, cut or not.

**BUGS**

A picture lit very differently all over from the last - a flash, a
fade of a few pictures - may be taken for a cut: the means leave the
light out, the reference does not. Measured with flashes put into
the 1080p film and a 720p clip: a white picture, with no detail, is
no cut; a picture whose every sample is lit half the way to white is
one (1.0, 9.7 and 6.7 times); one 60 levels brighter came out at
0.980 and 0.982, 3.5 and 2.9 times, one 30 levels brighter at 0.91
and 0.90 - neither a cut. A flash picture taken for a cut is coded as
a key picture: that it is a moment of other light and not a new
scene shows only in the pictures after it, which an encoder that
codes each picture as it comes has not seen.

The picture after a flash, the old scene back, is a cut too - after
the white and the halfway ones and after one of those 60 levels
brighter, at 0.995 to 1.0 and 3.4 to 10.4 times - though against the
picture before the flash it is none (0.06 to 0.97). It is coded as a
key picture all the same: the flash, its only reference, predicts it
no better than its own areas do, and coded as an inter picture it
took as many bits or more for a picture no better - within 0.1 dB
in H.265 and AV1, 0.13 to 0.32 dB worse in H.264 at FASTEST, whose
inter pictures code intra macroblocks with fewer modes. The picture
before the flash, as a second reference, would predict it.

**SEE ALSO**

`PictureCut`, `RatePicture`, `InitRateControl`

**EXAMPLES**

```zig
// The sums of the encoder's own measure, by 16x16 areas.
const cut = !due and veb.SceneCut(key_complexity, complexity, difference);
const kind = if (cut) videoencode.VERATE_CUT else if (due) videoencode.VERATE_KEY else videoencode.VERATE_INTER;
const qp = veb.RatePicture(&control, if (cut) key_complexity else complexity, kind, units, rows);
```

## StepIndex

Finds the quantiser whose step is nearest the one wanted.

**SYNOPSIS**

```zig
fn StepIndex(base: *VideoEncodeBase, steps: [*]const u16, count: u32, divisor: u32, wanted: f64) u32
```

**SINCE**

1.0. LVO -68.

**INPUTS**

- `steps` - the steps by index, `count` of them (1 at least), each
  `divisor` times its step.
- `wanted` - the step wanted, above 0.

**RESULT**

The index whose step is nearest `wanted` by their ratio - the lowest
of those as near.

**BEHAVIOR**

Near by ratio, as a step's worth is: twice and half a step are as far
from it. The table need not be in order. It is the index a rate
control under `VERATE_TABLE` takes for a step.

**CONTEXT**

- Waits: no.
- Interrupts: yes.
- Locks: none needed.
- Process: a task will do.

**OWNERSHIP**

The table stays the caller's; nothing is kept.

**BUGS**

None known.

**SEE ALSO**

`InitRateControl`, `QpStep`

**EXAMPLES**

```zig
// The qindex whose AC step is H.264's at `qp`.
const wanted = 0.625 * @exp2(@as(f64, @floatFromInt(qp)) / 6.0);
const qindex = veb.StepIndex(&tables.ac_qlookup[0], 256, 8, wanted);
```
