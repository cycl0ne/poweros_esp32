// SPDX-License-Identifier: MIT
//! Where the scene changes in a film coded on the chip: each picture's
//! brightness reduced and kept for the next, and videoencode.library's
//! PictureCut asked of the two - so the encoder codes a cut as a key
//! picture, as h264.vcodec, hevc.vcodec and av1.vcodec do.
//!
//! **Reduced**: each sample of the picture measured is the mean of a
//! square of the film's, 2, 4, 8 or 16 across - the largest that leaves
//! the reduced picture at least `least_width` samples wide: 1080p is
//! measured at 480 x 270, 720p at 640 x 360, 4K at 480 x 270, a picture
//! under 960 wide whole. PictureCut's 16x16 areas then span a thirtieth
//! to a sixtieth of the picture's width whatever its size, and the
//! measure costs the reduction - one read of the brightness - and a
//! sixteenth of PictureCut's work on the whole picture at 1080p: 0.13 to
//! 0.2 ms a 1080p picture on a Zen 5 core, against 1.2 to 1.4.
//!
//! Measured so, a picture is a cut where the whole picture is one, and
//! seldom where it only moves fast. Of ten minutes of a feature film at
//! 1080p - 14387 pictures, 111 cuts as ffmpeg's scene detection scores
//! them - the whole picture's measure found 107 cuts and took 109
//! pictures that are none for cuts besides; the reduced one found 106
//! and took 8. Of ten minutes of an animated film, 170 cuts, 165 and 1233
//! against 158 and 224. The pictures the whole picture's measure takes
//! besides pan or shake fast: unmoved, their reference predicts them as
//! poorly as a new scene's would, while the chip, which searches for
//! motion, codes them cheaply as inter pictures.
//!
//! **The reference** is the picture fed before, as it was given: the
//! chip's reconstruction stays on the chip. A picture is kept as the
//! next one's reference only once the chip took it (`keep`), so a
//! picture fed again after VCERR_FULL is measured against the same one.

const sdk = @import("sdk");
const exec = sdk.exec;
const ExecBase = sdk.interface.exec.ExecBase;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;

/// The least width a picture is reduced to.
pub const least_width = 480;

/// The most a picture is reduced: a square of 16 x 16 samples to one,
/// whose sum still fits 16 bits.
pub const most_shift = 4;

/// The measure of one encoder's pictures, in its own block.
pub const Cuts = struct {
    /// videoencode.library; null where no cut is looked for - without
    /// the library, or for a picture too small to measure.
    veb: ?*VideoEncodeBase = null,
    /// A reduced sample is the mean of 2^`shift` x 2^`shift`; the
    /// reduced picture is `width` x `height`.
    shift: u5 = 0,
    width: u32 = 0,
    height: u32 = 0,
    /// Two reduced pictures in one block: the one measured, and the
    /// reference - the one `current` does not name - once `kept`.
    planes: ?[*]u8 = null,
    current: u1 = 0,
    kept: bool = false,
};

/// How far a picture `width` samples wide is reduced: the largest shift,
/// up to `most_shift`, that leaves it at least `least_width` wide.
pub fn shiftFor(width: u32) u5 {
    var shift: u5 = 0;
    while (shift < most_shift and (width >> (shift + 1)) >= least_width) shift += 1;
    return shift;
}

/// The measure begun for pictures of `width` x `height` with
/// videoencode.library `veb`, its two reduced pictures allocated: false
/// without the memory. A picture whose reduced size holds no 16x16 area
/// has no cut looked for, and nothing is allocated.
pub fn begin(cuts: *Cuts, sys: *ExecBase, veb: *VideoEncodeBase, width: u32, height: u32) bool {
    const shift = shiftFor(width);
    const reduced_width = width >> shift;
    const reduced_height = height >> shift;
    cuts.* = .{};
    if (reduced_width < 16 or reduced_height < 16) return true;
    const bytes = @as(usize, reduced_width) * reduced_height;
    const memory = sys.AllocVec(2 * bytes, exec.MEMF_ANY) orelse return false;
    cuts.* = .{
        .veb = veb,
        .shift = shift,
        .width = reduced_width,
        .height = reduced_height,
        .planes = @ptrCast(memory),
    };
    return true;
}

/// The reduced pictures freed.
pub fn end(cuts: *Cuts, sys: *ExecBase) void {
    sys.FreeVec(cuts.planes);
    cuts.* = .{};
}

/// The picture whose brightness is at `luma`, rows `pitch` bytes apart,
/// reduced; where `ask` and there is a reference, whether it starts a
/// new scene after it (PictureCut). False where no cut is looked for.
/// The picture becomes the reference only by `keep`.
pub fn next(cuts: *Cuts, luma: [*]const u8, pitch: usize, ask: bool) bool {
    const veb = cuts.veb orelse return false;
    const bytes = @as(usize, cuts.width) * cuts.height;
    const planes = cuts.planes.?;
    const measured = planes + @as(usize, cuts.current) * bytes;
    reduce(cuts.shift, luma, pitch, cuts.width, cuts.height, measured);
    if (!ask or !cuts.kept) return false;
    const reference = planes + @as(usize, cuts.current ^ 1) * bytes;
    return veb.PictureCut(measured, cuts.width, reference, cuts.width, cuts.width, cuts.height);
}

/// The picture `next` reduced last made the reference of the next one.
pub fn keep(cuts: *Cuts) void {
    if (cuts.veb == null) return;
    cuts.current ^= 1;
    cuts.kept = true;
}

/// `width` x `height` samples of `into`, rows `width` apart, each the
/// rounded mean of the square of 2^`shift` x 2^`shift` of `source` - rows
/// `pitch` bytes apart - that lies where it does.
pub fn reduce(shift: u5, source: [*]const u8, pitch: usize, width: u32, height: u32, into: [*]u8) void {
    switch (shift) {
        inline 0...most_shift => |by| reduceBy(by, source, pitch, width, height, into),
        else => {},
    }
}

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
        while (column + 16 <= width) : (column += 16) {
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

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "how far a picture is reduced: as far as leaves 480 samples across, by 16 at the most" {
    try testing.expectEqual(@as(u5, 0), shiftFor(959));
    try testing.expectEqual(@as(u5, 1), shiftFor(960));
    try testing.expectEqual(@as(u5, 1), shiftFor(1280));
    try testing.expectEqual(@as(u5, 2), shiftFor(1920));
    try testing.expectEqual(@as(u5, 3), shiftFor(3840));
    try testing.expectEqual(@as(u5, 4), shiftFor(8192));
}

test "a picture reduced: each sample the rounded mean of its square, at every shift, the columns past the last 16 too" {
    const width: u32 = 1000;
    const height: u32 = 48;
    var source: [width * height]u8 = undefined;
    var seed: u32 = 0x5EED;
    for (&source) |*sample| {
        seed = seed *% 1103515245 +% 12345;
        sample.* = @truncate(seed >> 16);
    }
    var into: [width * height]u8 = undefined;
    for (0..most_shift + 1) |by| {
        const shift: u5 = @intCast(by);
        const side = @as(usize, 1) << shift;
        const reduced_width: u32 = width >> shift;
        const reduced_height: u32 = height >> shift;
        reduce(shift, &source, width, reduced_width, reduced_height, &into);
        for (0..reduced_height) |row| {
            for (0..reduced_width) |column| {
                var sum: u32 = 0;
                for (0..side) |down| {
                    for (0..side) |across| sum += source[(row * side + down) * width + column * side + across];
                }
                const mean = (sum + ((@as(u32, 1) << (2 * shift)) >> 1)) >> (2 * shift);
                try testing.expectEqual(@as(u8, @intCast(mean)), into[row * reduced_width + column]);
            }
        }
    }
}
