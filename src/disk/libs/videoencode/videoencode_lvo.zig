// SPDX-License-Identifier: MIT
//! videoencode.library's jump table: every `lvo<Name>` wrapper, the table
//! of them in slot order, and the checks that hold the table to the
//! SDK's contract - the signatures and the documented LVOs at compile
//! time, the slots and the forwarding in the tests at the end.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const ve = sdk.videoencode;
const vec = exec.vec;
const VideoEncodeBase = @import("videoencode_base.zig").VideoEncodeBase;
const videoencode_init = @import("videoencode_init.zig");

const BlockDistortion = @import("distortion/blockdistortion.zig").BlockDistortion;
const CandidateDistortions = @import("distortion/candidatedistortions.zig").CandidateDistortions;
const BlockSse = @import("distortion/blocksse.zig").BlockSse;
const QpLambda = @import("lambda/qplambda.zig").QpLambda;
const QpStep = @import("rate/qpstep.zig").QpStep;
const InitRateControl = @import("rate/initratecontrol.zig").InitRateControl;
const RatePicture = @import("rate/ratepicture.zig").RatePicture;
const RateRow = @import("rate/raterow.zig").RateRow;
const RateFits = @import("rate/ratefits.zig").RateFits;
const RateCoarser = @import("rate/ratecoarser.zig").RateCoarser;
const RateCoded = @import("rate/ratecoded.zig").RateCoded;
const RateRecount = @import("rate/raterecount.zig").RateRecount;
const StepIndex = @import("rate/stepindex.zig").StepIndex;
const MotionSearch = @import("motion/motionsearch.zig").MotionSearch;
const CabacBinCosts = @import("cabac/cabacbincosts.zig").CabacBinCosts;
const SceneCut = @import("rate/scenecut.zig").SceneCut;
const PictureCut = @import("rate/picturecut.zig").PictureCut;
const RateAgain = @import("rate/rateagain.zig").RateAgain;
const InitCutMeasure = @import("rate/initcutmeasure.zig").InitCutMeasure;
const MeasureCut = @import("rate/measurecut.zig").MeasureCut;
const KeepCutPicture = @import("rate/keepcutpicture.zig").KeepCutPicture;
const RateElapsed = @import("rate/rateelapsed.zig").RateElapsed;

/// videoencode.library's interface, as the SDK generates it from
/// sdk/fd/videoencode_lib.fd.
const interface = sdk.interface.videoencode;
const LVO = interface.LVO;

comptime {
    for (@typeInfo(LVO).@"struct".decls) |d| {
        const f = @field(@This(), "lvo" ++ d.name);
        if (!exec.libraries.sameSignature(@TypeOf(&f), @field(interface.Fn, d.name))) {
            @compileError("videoencode.library: lvo" ++ d.name ++ " does not match the SDK's type");
        }
    }
}

// Every call's contract is in the list, once, and documents the LVO the
// .fd gives it.
comptime {
    @setEvalBranchQuota(10_000_000);
    exec.libraries.checkContractFiles(&contract_files, LVO, "videoencode.library", "pub fn ");
}

/// The files whose call carries its contract, above `pub fn <Name>`.
const contract_files = [_][]const u8{
    @embedFile("distortion/blockdistortion.zig"),
    @embedFile("distortion/candidatedistortions.zig"),
    @embedFile("distortion/blocksse.zig"),
    @embedFile("lambda/qplambda.zig"),
    @embedFile("rate/qpstep.zig"),
    @embedFile("rate/initratecontrol.zig"),
    @embedFile("rate/ratepicture.zig"),
    @embedFile("rate/raterow.zig"),
    @embedFile("rate/ratefits.zig"),
    @embedFile("rate/ratecoarser.zig"),
    @embedFile("rate/ratecoded.zig"),
    @embedFile("rate/raterecount.zig"),
    @embedFile("rate/stepindex.zig"),
    @embedFile("motion/motionsearch.zig"),
    @embedFile("cabac/cabacbincosts.zig"),
    @embedFile("rate/scenecut.zig"),
    @embedFile("rate/picturecut.zig"),
    @embedFile("rate/rateagain.zig"),
    @embedFile("rate/initcutmeasure.zig"),
    @embedFile("rate/measurecut.zig"),
    @embedFile("rate/keepcutpicture.zig"),
    @embedFile("rate/rateelapsed.zig"),
};

fn lvoBlockDistortion(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) callconv(.c) u32 {
    return BlockDistortion(base, metric, source, source_stride, prediction, prediction_stride, width, height);
}
fn lvoCandidateDistortions(base: *VideoEncodeBase, metric: u32, source: [*]const u8, source_stride: usize, predictions: [*]const u8, prediction_stride: usize, prediction_step: usize, count: u32, mask: u32, width: u32, height: u32, results: [*]u32) callconv(.c) void {
    CandidateDistortions(base, metric, source, source_stride, predictions, prediction_stride, prediction_step, count, mask, width, height, results);
}
fn lvoBlockSse(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, prediction: [*]const u8, prediction_stride: usize, width: u32, height: u32) callconv(.c) u64 {
    return BlockSse(base, source, source_stride, prediction, prediction_stride, width, height);
}
fn lvoQpLambda(base: *VideoEncodeBase, qp: f64, weight: f64) callconv(.c) f64 {
    return QpLambda(base, qp, weight);
}
fn lvoQpStep(base: *VideoEncodeBase, qp: f64) callconv(.c) f64 {
    return QpStep(base, qp);
}
fn lvoInitRateControl(base: *VideoEncodeBase, control: *ve.VeRateControl, settings: *const ve.VeRateSettings) callconv(.c) void {
    InitRateControl(base, control, settings);
}
fn lvoRatePicture(base: *VideoEncodeBase, control: *ve.VeRateControl, complexity: u64, kind: u32, units: u32, rows: u32) callconv(.c) i32 {
    return RatePicture(base, control, complexity, kind, units, rows);
}
fn lvoRateRow(base: *VideoEncodeBase, control: *ve.VeRateControl, complexity_done: u64, bits: u64, done: u32) callconv(.c) i32 {
    return RateRow(base, control, complexity_done, bits, done);
}
fn lvoRateFits(base: *VideoEncodeBase, control: *const ve.VeRateControl, bits: u64) callconv(.c) bool {
    return RateFits(base, control, bits);
}
fn lvoRateCoarser(base: *VideoEncodeBase, control: *ve.VeRateControl) callconv(.c) bool {
    return RateCoarser(base, control);
}
fn lvoRateCoded(base: *VideoEncodeBase, control: *ve.VeRateControl, bits: u64, mean_step: f64) callconv(.c) void {
    RateCoded(base, control, bits, mean_step);
}
fn lvoRateRecount(base: *VideoEncodeBase, control: *ve.VeRateControl, extra: f64) callconv(.c) void {
    RateRecount(base, control, extra);
}
fn lvoStepIndex(base: *VideoEncodeBase, steps: [*]const u16, count: u32, divisor: u32, wanted: f64) callconv(.c) u32 {
    return StepIndex(base, steps, count, divisor, wanted);
}
fn lvoMotionSearch(base: *VideoEncodeBase, search: *const ve.VeMotionSearch, found: *ve.VeMotionFound) callconv(.c) void {
    MotionSearch(base, search, found);
}
fn lvoCabacBinCosts(base: *VideoEncodeBase, model: u32, one_bit: u32, costs: *[128]u32) callconv(.c) void {
    CabacBinCosts(base, model, one_bit, costs);
}
fn lvoSceneCut(base: *VideoEncodeBase, key_complexity: u64, inter_complexity: u64, difference: u64) callconv(.c) bool {
    return SceneCut(base, key_complexity, inter_complexity, difference);
}
fn lvoPictureCut(base: *VideoEncodeBase, source: [*]const u8, source_stride: usize, reference: [*]const u8, reference_stride: usize, width: u32, height: u32) callconv(.c) bool {
    return PictureCut(base, source, source_stride, reference, reference_stride, width, height);
}
fn lvoRateAgain(base: *VideoEncodeBase, control: *ve.VeRateControl, bits: u64, mean_step: f64) callconv(.c) bool {
    return RateAgain(base, control, bits, mean_step);
}
fn lvoInitCutMeasure(base: *VideoEncodeBase, measure: *ve.VeCutMeasure, width: u32, height: u32) callconv(.c) usize {
    return InitCutMeasure(base, measure, width, height);
}
fn lvoMeasureCut(base: *VideoEncodeBase, measure: *ve.VeCutMeasure, luma: [*]const u8, pitch: usize, ask: bool) callconv(.c) bool {
    return MeasureCut(base, measure, luma, pitch, ask);
}
fn lvoKeepCutPicture(base: *VideoEncodeBase, measure: *ve.VeCutMeasure) callconv(.c) void {
    KeepCutPicture(base, measure);
}
fn lvoRateElapsed(base: *VideoEncodeBase, control: *ve.VeRateControl, seconds: f64) callconv(.c) bool {
    return RateElapsed(base, control, seconds);
}

/// The jump table, in slot order: the standard vectors, then one
/// `lvo<Name>` per `.fd` line.
pub const vectors = [_]*const anyopaque{
    vec(exec.libOpen),
    vec(exec.libClose),
    vec(videoencode_init.expungeVector),
    vec(exec.libExtFunc),
    vec(lvoBlockDistortion),
    vec(lvoCandidateDistortions),
    vec(lvoBlockSse),
    vec(lvoQpLambda),
    vec(lvoQpStep),
    vec(lvoInitRateControl),
    vec(lvoRatePicture),
    vec(lvoRateRow),
    vec(lvoRateFits),
    vec(lvoRateCoarser),
    vec(lvoRateCoded),
    vec(lvoRateRecount),
    vec(lvoStepIndex),
    vec(lvoMotionSearch),
    vec(lvoCabacBinCosts),
    vec(lvoSceneCut),
    vec(lvoPictureCut),
    vec(lvoRateAgain),
    vec(lvoInitCutMeasure),
    vec(lvoMeasureCut),
    vec(lvoKeepCutPicture),
    vec(lvoRateElapsed),
};

// --- tests (host: ./zig build test) -----------------------------------------

const testing = std.testing;

test "the jump table: the standard four, then this library's own" {
    try testing.expectEqual(@as(usize, 4 + @typeInfo(LVO).@"struct".decls.len), vectors.len);
    inline for (@typeInfo(LVO).@"struct".decls) |d| {
        const index: usize = @intCast(@divExact(-@field(LVO, d.name), exec.slot_size) - 1);
        try testing.expectEqual(vec(@field(@This(), "lvo" ++ d.name)), vectors[index]);
    }
}

test "every wrapper hands its parameters on, in order, to the call it is named after" {
    try exec.libraries.checkForwarding(@embedFile("videoencode_lvo.zig"), LVO, &.{});
}
