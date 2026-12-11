// SPDX-License-Identifier: MIT
//! The distortion of a block against a prediction, worked out on
//! vectors: what BlockDistortion, CandidateDistortions and BlockSse
//! answer, and what the motion search weighs its vectors by.
//!
//! A row of a block, or of several blocks side by side, is one vector of
//! 16-bit differences: 16 lanes, 8 or 4, the widest that fits what is
//! left of the row. The Hadamard transform down the rows is a few
//! additions of whole vectors, the one along them additions of the
//! vector's lanes shuffled. The compiler makes them the machine's own
//! vector instructions where it has them (NEON, SSE and AVX) and plain
//! ones where not; the sums are the same either way, as each part's sum
//! is its own whatever lanes carried it.
//!
//! The 16-bit lanes hold every value: a difference is at most 255 either
//! way, an 8x8 Hadamard coefficient 64 times that, 16320.
//!
//! The kernels run without the run-time checks (`@setRuntimeSafety`),
//! as no value can leave its type: besides the lanes, a 4x4 part's
//! magnitudes add up to at most 16320 (four times the square root of the
//! sum of the squares of its coefficients, 16 times its differences'),
//! an 8x8 part's to 130560, so a SATD is at most 510 a sample and a SAD
//! 255: a block of up to 2^23 samples (4096 x 2048) sums within 32
//! bits, where a codec's are 128 x 128 at most. A SAD's 16-bit lanes take
//! 256 rows at a time, a row's SSE 66051 samples, a mean of two samples
//! is one; and the rows are the caller's to have there - nothing is
//! indexed but through the pointers given. The tests in
//! ../tests/distortion.zig run each metric on samples as far apart as
//! they go, block sizes to 128 x 128, with the checks on.

const sdk = @import("sdk");
const ve = sdk.videoencode;

/// The distortion of the `width` x `height` block at `source` against
/// `pred` by `metric` (VEDIST_*, VEDISTF_*); ~0 for a metric it does not
/// know.
pub fn measure(metric: u32, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: u32, height: u32) u32 {
    const halved = metric & ve.VEDISTF_HALVED != 0;
    const eights = switch (metric & ve.VEDIST_METRIC) {
        ve.VEDIST_SAD => return sad(source, source_stride, pred, pred_stride, width, height),
        ve.VEDIST_SATD4 => false,
        ve.VEDIST_SATD8 => true,
        ve.VEDIST_SATD => width % 8 == 0 and height % 8 == 0,
        else => return 0xFFFF_FFFF,
    };
    if (eights) {
        return if (halved) satd8(3, source, source_stride, pred, pred_stride, width, height) else satd8(2, source, source_stride, pred, pred_stride, width, height);
    }
    return if (halved) satd4(2, source, source_stride, pred, pred_stride, width, height) else satd4(1, source, source_stride, pred, pred_stride, width, height);
}

/// Lane `lane` of a shuffle that repeats `pattern` in each group of
/// `pattern.len` lanes, the pattern's numbers counted within the group.
fn grouped(comptime lanes: usize, comptime pattern: []const i32) @Vector(lanes, i32) {
    @setEvalBranchQuota(100_000);
    var out: [lanes]i32 = undefined;
    for (0..lanes) |lane| out[lane] = @intCast(lane / pattern.len * pattern.len + @as(usize, @intCast(pattern[lane % pattern.len])));
    return out;
}

/// `pattern` repeated over `lanes` lanes.
fn repeated(comptime lanes: usize, comptime T: type, comptime pattern: []const T) @Vector(lanes, T) {
    @setEvalBranchQuota(100_000);
    var out: [lanes]T = undefined;
    for (0..lanes) |lane| out[lane] = pattern[lane % pattern.len];
    return out;
}

/// A row of `lanes` differences of `source` and `pred`.
inline fn differences(comptime lanes: usize, source: [*]const u8, pred: [*]const u8) @Vector(lanes, i16) {
    @setRuntimeSafety(false);
    const from_source: @Vector(lanes, i16) = source[0..lanes].*;
    const from_pred: @Vector(lanes, i16) = pred[0..lanes].*;
    return from_source - from_pred;
}

/// The 4-point Hadamard transform within each group of four lanes.
inline fn hadamardLanes4(comptime lanes: usize, values: @Vector(lanes, i16)) @Vector(lanes, i16) {
    @setRuntimeSafety(false);
    const pairs = @shuffle(i16, values, undefined, grouped(lanes, &.{ 0, 0, 2, 2 })) +
        @shuffle(i16, values, undefined, grouped(lanes, &.{ 1, 1, 3, 3 })) * repeated(lanes, i16, &.{ 1, -1, 1, -1 });
    return @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 0, 1, 0, 1 })) +
        @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 2, 3, 2, 3 })) * repeated(lanes, i16, &.{ 1, 1, -1, -1 });
}

/// The 8-point Hadamard transform within each group of eight lanes.
inline fn hadamardLanes8(comptime lanes: usize, values: @Vector(lanes, i16)) @Vector(lanes, i16) {
    @setRuntimeSafety(false);
    const pairs = @shuffle(i16, values, undefined, grouped(lanes, &.{ 0, 0, 2, 2, 4, 4, 6, 6 })) +
        @shuffle(i16, values, undefined, grouped(lanes, &.{ 1, 1, 3, 3, 5, 5, 7, 7 })) * repeated(lanes, i16, &.{ 1, -1, 1, -1, 1, -1, 1, -1 });
    const quads = @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 0, 1, 0, 1, 4, 5, 4, 5 })) +
        @shuffle(i16, pairs, undefined, grouped(lanes, &.{ 2, 3, 2, 3, 6, 7, 6, 7 })) * repeated(lanes, i16, &.{ 1, 1, -1, -1, 1, 1, -1, -1 });
    return @shuffle(i16, quads, undefined, grouped(lanes, &.{ 0, 1, 2, 3, 0, 1, 2, 3 })) +
        @shuffle(i16, quads, undefined, grouped(lanes, &.{ 4, 5, 6, 7, 4, 5, 6, 7 })) * repeated(lanes, i16, &.{ 1, 1, 1, 1, -1, -1, -1, -1 });
}

/// The SATD of the 4x4 parts of a strip `lanes` wide and four high: each
/// part's sum of magnitudes shifted down by `shift`, rounded, added up.
inline fn satdStrip4(comptime lanes: usize, comptime shift: u5, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    @setRuntimeSafety(false);
    const row0 = differences(lanes, source, pred);
    const row1 = differences(lanes, source + source_stride, pred + pred_stride);
    const row2 = differences(lanes, source + 2 * source_stride, pred + 2 * pred_stride);
    const row3 = differences(lanes, source + 3 * source_stride, pred + 3 * pred_stride);
    const sum01 = row0 + row1;
    const diff01 = row0 - row1;
    const sum23 = row2 + row3;
    const diff23 = row2 - row3;
    const Wide = @Vector(lanes, u32);
    const magnitudes: Wide = @as(Wide, @abs(hadamardLanes4(lanes, sum01 + sum23))) + @as(Wide, @abs(hadamardLanes4(lanes, diff01 + diff23))) +
        @as(Wide, @abs(hadamardLanes4(lanes, sum01 - sum23))) + @as(Wide, @abs(hadamardLanes4(lanes, diff01 - diff23)));
    // Each part's sum in all four of its lanes.
    const pairs = magnitudes + @shuffle(u32, magnitudes, undefined, grouped(lanes, &.{ 1, 0, 3, 2 }));
    const parts = pairs + @shuffle(u32, pairs, undefined, grouped(lanes, &.{ 2, 3, 0, 1 }));
    const scaled = (parts + @as(Wide, @splat(1 << (shift - 1)))) >> @splat(shift);
    return @reduce(.Add, scaled) / 4;
}

/// The SATD of the 8x8 parts of a strip `lanes` wide and eight high:
/// each part's sum of magnitudes shifted down by `shift`, rounded,
/// added up.
inline fn satdStrip8(comptime lanes: usize, comptime shift: u5, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize) u32 {
    @setRuntimeSafety(false);
    var rows: [8]@Vector(lanes, i16) = undefined;
    for (0..8) |row| rows[row] = differences(lanes, source + row * source_stride, pred + row * pred_stride);
    // Down the rows: three rounds of sums and differences.
    inline for (.{ 1, 2, 4 }) |width| {
        inline for (0..8) |at| {
            if (at & width == 0) {
                const first = rows[at];
                const second = rows[at + width];
                rows[at] = first + second;
                rows[at + width] = first - second;
            }
        }
    }
    const Wide = @Vector(lanes, u32);
    var magnitudes: Wide = @splat(0);
    for (rows) |row| magnitudes += @as(Wide, @abs(hadamardLanes8(lanes, row)));
    var total: u32 = 0;
    inline for (0..lanes / 8) |part| {
        const lanes8: @Vector(8, u32) = @shuffle(u32, magnitudes, undefined, grouped(8, &.{ part * 8, part * 8 + 1, part * 8 + 2, part * 8 + 3, part * 8 + 4, part * 8 + 5, part * 8 + 6, part * 8 + 7 }));
        total += (@reduce(.Add, lanes8) + (1 << (shift - 1))) >> shift;
    }
    return total;
}

/// The SATD of a block in 4x4 parts, each part's sum shifted down by
/// `shift`: 16 columns at a time while they last, then 8, then 4 - a
/// part past the block's width or height measured whole.
pub fn satd4(comptime shift: u5, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: u32, height: u32) u32 {
    // Unchecked: at most 510 a sample, the file's header says.
    @setRuntimeSafety(false);
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 4) {
        const source_rows = source + y * source_stride;
        const pred_rows = pred + y * pred_stride;
        switch (width) {
            16 => total += satdStrip4(16, shift, source_rows, source_stride, pred_rows, pred_stride),
            8 => total += satdStrip4(8, shift, source_rows, source_stride, pred_rows, pred_stride),
            4 => total += satdStrip4(4, shift, source_rows, source_stride, pred_rows, pred_stride),
            else => {
                var x: usize = 0;
                while (x + 16 <= width) : (x += 16) total += satdStrip4(16, shift, source_rows + x, source_stride, pred_rows + x, pred_stride);
                if (x + 8 <= width) {
                    total += satdStrip4(8, shift, source_rows + x, source_stride, pred_rows + x, pred_stride);
                    x += 8;
                }
                while (x < width) : (x += 4) total += satdStrip4(4, shift, source_rows + x, source_stride, pred_rows + x, pred_stride);
            },
        }
    }
    return total;
}

/// The SATD of a block in 8x8 parts, each part's sum shifted down by
/// `shift`: 16 columns at a time while they last, then 8 - a part past
/// the block's width or height measured whole.
pub fn satd8(comptime shift: u5, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: u32, height: u32) u32 {
    // Unchecked: at most 510 a sample, the file's header says.
    @setRuntimeSafety(false);
    var total: u32 = 0;
    var y: usize = 0;
    while (y < height) : (y += 8) {
        const source_rows = source + y * source_stride;
        const pred_rows = pred + y * pred_stride;
        var x: usize = 0;
        while (x + 16 <= width) : (x += 16) total += satdStrip8(16, shift, source_rows + x, source_stride, pred_rows + x, pred_stride);
        while (x < width) : (x += 8) total += satdStrip8(8, shift, source_rows + x, source_stride, pred_rows + x, pred_stride);
    }
    return total;
}

/// The sum of absolute differences of a block of any size.
pub fn sad(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: u32, height: u32) u32 {
    // Unchecked: at most 255 a sample.
    @setRuntimeSafety(false);
    return switch (width) {
        16 => sadColumns(16, source, source_stride, pred, pred_stride, height),
        8 => sadColumns(8, source, source_stride, pred, pred_stride, height),
        4 => sadColumns(4, source, source_stride, pred, pred_stride, height),
        else => blk: {
            var total: u32 = 0;
            var x: usize = 0;
            while (x + 16 <= width) : (x += 16) total += sadColumns(16, source + x, source_stride, pred + x, pred_stride, height);
            if (x + 8 <= width) {
                total += sadColumns(8, source + x, source_stride, pred + x, pred_stride, height);
                x += 8;
            }
            if (x + 4 <= width) {
                total += sadColumns(4, source + x, source_stride, pred + x, pred_stride, height);
                x += 4;
            }
            // The last one to three columns, a sample at a time.
            while (x < width) : (x += 1) {
                for (0..height) |row| total += @abs(@as(i32, source[row * source_stride + x]) - pred[row * pred_stride + x]);
            }
            break :blk total;
        },
    };
}

/// The SAD of `lanes` columns of `height` rows: sixteen-bit sums, which
/// hold 257 rows of differences of at most 255, taken 256 rows at a
/// time.
inline fn sadColumns(comptime lanes: usize, source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, height: u32) u32 {
    // Unchecked: a lane adds up at most 256 rows of 255.
    @setRuntimeSafety(false);
    var total: u32 = 0;
    var first: usize = 0;
    while (first < height) : (first += 256) {
        const last = @min(height, first + 256);
        var sums: @Vector(lanes, u16) = @splat(0);
        for (first..last) |row| {
            const from_source: @Vector(lanes, u8) = (source + row * source_stride)[0..lanes].*;
            const from_pred: @Vector(lanes, u8) = (pred + row * pred_stride)[0..lanes].*;
            sums += @as(@Vector(lanes, u16), @max(from_source, from_pred) - @min(from_source, from_pred));
        }
        total += @reduce(.Add, @as(@Vector(lanes, u32), sums));
    }
    return total;
}

/// The sum of squared differences of a block of any size: each row's in
/// 32 bits - a row of up to 66051 samples - and the rows' in 64.
pub fn sse(source: [*]const u8, source_stride: usize, pred: [*]const u8, pred_stride: usize, width: u32, height: u32) u64 {
    // Unchecked: a difference squared is at most 65025, a row's sum of
    // 66051 of them 32 bits.
    @setRuntimeSafety(false);
    var total: u64 = 0;
    for (0..height) |row| {
        const from_source = source + row * source_stride;
        const from_pred = pred + row * pred_stride;
        var sums: @Vector(16, u32) = @splat(0);
        var x: usize = 0;
        while (x + 16 <= width) : (x += 16) {
            const difference: @Vector(16, i32) = differences(16, from_source + x, from_pred + x);
            sums += @intCast(difference * difference);
        }
        var line: u32 = @reduce(.Add, sums);
        while (x < width) : (x += 1) {
            const difference = @as(i32, from_source[x]) - from_pred[x];
            line += @intCast(difference * difference);
        }
        total += line;
    }
    return total;
}

/// The rounded mean of two blocks of `width` x `height` (at most
/// `VEWORK_STRIDE` wide), into `out` at `VEWORK_STRIDE` a row: the
/// fractions of a reference's lattice.
pub fn mean(first: [*]const u8, second: [*]const u8, stride: usize, out: [*]u8, width: u32, height: u32) void {
    // Unchecked: the mean of two samples is one.
    @setRuntimeSafety(false);
    switch (width) {
        16 => meanColumns(16, first, second, stride, out, height),
        8 => meanColumns(8, first, second, stride, out, height),
        4 => meanColumns(4, first, second, stride, out, height),
        else => {
            var x: usize = 0;
            while (x + 16 <= width) : (x += 16) meanColumns(16, first + x, second + x, stride, out + x, height);
            if (x + 8 <= width) {
                meanColumns(8, first + x, second + x, stride, out + x, height);
                x += 8;
            }
            while (x < width) : (x += 4) meanColumns(4, first + x, second + x, stride, out + x, height);
        },
    }
}

inline fn meanColumns(comptime lanes: usize, first: [*]const u8, second: [*]const u8, stride: usize, out: [*]u8, height: u32) void {
    @setRuntimeSafety(false);
    for (0..height) |row| {
        const one: @Vector(lanes, u16) = (first + row * stride)[0..lanes].*;
        const other: @Vector(lanes, u16) = (second + row * stride)[0..lanes].*;
        const average: @Vector(lanes, u8) = @intCast((one + other + @as(@Vector(lanes, u16), @splat(1))) >> @splat(1));
        (out + row * ve.VEWORK_STRIDE)[0..lanes].* = average;
    }
}
