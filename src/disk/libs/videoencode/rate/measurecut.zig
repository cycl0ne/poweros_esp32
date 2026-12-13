// SPDX-License-Identifier: MIT
//! MeasureCut: a picture's brightness reduced into a cut measure, and
//! whether it starts a new scene after the picture kept before it -
//! PictureCut asked of the two reduced pictures.
//!
//! A reduced sample is the rounded mean of a square of 2^shift x
//! 2^shift samples: the squares' rows are added in vectors of 16
//! squares, each two lanes beside each other folded together until a
//! lane holds a square's sum.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const base_file = @import("../videoencode_base.zig");
const VideoEncodeBase = base_file.VideoEncodeBase;
const _rate = @import("_rate.zig");

/// Whether a picture starts a new scene after the one kept before it,
/// both reduced.
///
/// SYNOPSIS:
/// ```zig
/// fn MeasureCut(base: *VideoEncodeBase, measure: *VeCutMeasure, luma: [*]const u8, pitch: usize, ask: bool) bool
/// ```
///
/// SINCE: 1.3. LVO -96.
///
/// INPUTS:
/// - `measure` - set up by `InitCutMeasure`.
/// - `luma`, `pitch` - the picture's brightness, of the size
///   InitCutMeasure was given, a sample a byte, rows `pitch` bytes
///   apart.
/// - `ask` - whether a cut is asked for: false for a picture coded as a
///   key picture anyway, which is only reduced.
///
/// RESULT:
/// PictureCut's answer of the reduced picture after the one kept: true
/// where it starts a new scene. False where `ask` is false, no picture
/// was kept yet, or `measure.planes` is null.
///
/// BEHAVIOR:
/// The picture is reduced into the half of `planes` that is not the
/// reference, each sample the rounded mean of its square of the
/// picture's; the columns and rows past the last whole square are left
/// out. It becomes the next one's reference only by `KeepCutPicture`.
///
/// Reduced, a picture that pans or shakes fast is seldom taken for a
/// cut: its areas still lie near where they were, while a new scene's
/// do not. Of ten minutes of a feature film at 1080p - 111 cuts by
/// ffmpeg's scene score - PictureCut on the whole pictures found 107 and
/// took 109 pictures that are none for cuts besides; reduced it found
/// 106 and took 8. Of ten minutes of an animated film, 170 cuts, it
/// found 165 and took 1233, reduced 158 and 224.
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no: it reads a whole picture.
/// - Locks: none needed: the measure is the caller's.
/// - Process: a task will do.
///
/// OWNERSHIP:
/// Nothing is allocated; `luma` is only read.
///
/// NOTES:
/// It reads the brightness once and measures a sixteenth of the areas
/// at 1080p: 0.13 to 0.2 ms a 720p or 1080p picture on a Zen 5 core,
/// against 0.6 and 1.4 ms for PictureCut on the whole picture.
///
/// BUGS:
/// A cut between two scenes alike in their coarse shapes is missed more
/// often than on the whole picture: 12 of the animated film's 170 where
/// the whole picture missed 5. A flash is a cut as PictureCut takes it
/// (SceneCut's BUGS).
///
/// SEE ALSO:
/// `InitCutMeasure`, `KeepCutPicture`, `PictureCut`, `SceneCut`
///
/// EXAMPLES:
/// ```zig
/// const due = since_key >= gop;
/// const cut = veb.MeasureCut(&enc.cuts, source.planes[0], source.stride[0], !due);
/// veb.KeepCutPicture(&enc.cuts);
/// ```
pub fn MeasureCut(base: *VideoEncodeBase, measure: *ve.VeCutMeasure, luma: [*]const u8, pitch: usize, ask: bool) bool {
    const planes = measure.planes orelse return false;
    const bytes = @as(usize, measure.width) * measure.height;
    const reduced = planes + @as(usize, measure.current) * bytes;
    reduce(@intCast(measure.shift), luma, pitch, measure.width, measure.height, reduced);
    if (!ask or !measure.kept) return false;
    const reference = planes + @as(usize, measure.current ^ 1) * bytes;
    const veb = base_file.interface(base);
    return veb.PictureCut(reduced, measure.width, reference, measure.width, measure.width, measure.height);
}

/// `width` x `height` samples of `into`, rows `width` apart, each the
/// rounded mean of the square of 2^`shift` x 2^`shift` of `source` - rows
/// `pitch` bytes apart - that lies where it does.
fn reduce(shift: u5, source: [*]const u8, pitch: usize, width: u32, height: u32, into: [*]u8) void {
    switch (shift) {
        inline 0..._rate.cut_most_shift => |by| reduceBy(by, source, pitch, width, height, into),
        else => {},
    }
}

/// Whether the machine works on sixteen samples at once. One that would
/// take a vector's lanes one at a time sums a square at a time.
const has_lanes = (@import("std").simd.suggestVectorLength(u8) orelse 0) >= 16;

/// The lanes of a vector of `count` that hold its even lanes' places
/// (`odd` 0) or its odd ones' (`odd` 1), in order.
fn alternate(comptime count: usize, comptime odd: usize) [count / 2]i32 {
    var lanes: [count / 2]i32 = undefined;
    for (&lanes, 0..) |*lane, index| lane.* = @intCast(2 * index + odd);
    return lanes;
}

/// Each two lanes beside each other added, until 16 are left.
fn fold(comptime count: usize, sums: @Vector(count, u16)) @Vector(16, u16) {
    if (count == 16) {
        return sums;
    } else {
        const even = @shuffle(u16, sums, undefined, alternate(count, 0));
        const odd = @shuffle(u16, sums, undefined, alternate(count, 1));
        return fold(count / 2, even + odd);
    }
}

/// `reduce` for one shift. Nothing is read outside the squares `width`
/// x `height` reduced ones cover, which lie inside `source`; a square's
/// sum is at most 256 times 255, which 16 bits hold with its rounding
/// half - so the run-time checks are left out.
fn reduceBy(comptime shift: u5, source: [*]const u8, pitch: usize, width: u32, height: u32, into: [*]u8) void {
    @setRuntimeSafety(false);
    const side: usize = 1 << shift;
    const lanes = 16 * side;
    const half: u16 = (1 << (2 * shift)) >> 1;
    const down: @Vector(16, u4) = @splat(2 * shift);
    for (0..height) |row| {
        const top = source + row * side * pitch;
        const out = into + row * width;
        var column: usize = 0;
        while (has_lanes and column + 16 <= width) : (column += 16) {
            var sums: @Vector(lanes, u16) = @splat(0);
            inline for (0..side) |line| {
                const samples: @Vector(lanes, u8) = (top + line * pitch + column * side)[0..lanes].*;
                sums += samples;
            }
            const means = (fold(lanes, sums) + @as(@Vector(16, u16), @splat(half))) >> down;
            out[column..][0..16].* = @as(@Vector(16, u8), @intCast(means));
        }
        while (column < width) : (column += 1) {
            var sum: u16 = half;
            for (0..side) |line| {
                for (top[line * pitch + column * side ..][0..side]) |sample| sum += sample;
            }
            out[column] = @intCast(sum >> (2 * shift));
        }
    }
}
