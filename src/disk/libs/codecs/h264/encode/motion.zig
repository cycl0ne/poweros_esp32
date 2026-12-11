// SPDX-License-Identifier: MIT
//! The motion search of one partition: the vector, in quarter samples,
//! whose prediction from the reference picture costs least - its
//! distortion plus lambda times the bits of its difference from the
//! predicted vector (rates.zig).
//!
//! **The reference** is read from `Reference`: its whole samples and the
//! three half samples between them - across, down and in the middle -
//! worked out once for the whole picture by the decoder's six-tap filter
//! (8.4.2.2.1), past each edge as far as a block may reach, where the
//! decoder takes the edge's samples. A quarter sample is the mean of two
//! of them, as the decoder makes it; so the prediction weighed is the
//! prediction the decoder will make, without a block's interpolation for
//! each vector weighed.
//!
//! **The search** is videoencode.library's (MotionSearch), described
//! here: whole samples first - the candidates, the predicted vector, the
//! vectors of the neighbours, of the same place in the picture before,
//! of the partition's larger shape, and zero, are each rounded to a
//! whole sample and weighed by their SAD; from the best a hexagon of six
//! points two samples out is stepped while one of them is better - at
//! most `Effort.steps` times - then the four points one sample out.
//! Then the half and the quarter samples: the eight points around the
//! best whole sample half a sample out, then the eight around the best
//! of those a quarter out, each weighed by its SATD - or, without
//! `Effort.sub_square`, the four beside it each time. The fractions are
//! the lattice of the planes below (`lattice`), as `predict` makes them.
//!
//! A vector is kept inside `Search.least` and `Search.most`, which hold
//! a block within a macroblock of the picture's edge and the vertical
//! range of the stream's level.
//!
//! The whole samples are the picture's own luma, kept with margins round
//! it as wide as a block may reach past its edges and as the six taps
//! read beyond that: the encoder keeps each picture so (`place`), and
//! makes the margins band by band as the picture's rows are final
//! (`extend`), so a picture is never copied to be the next one's
//! reference. The half samples are worked out for every picture a P
//! picture follows where the search goes past the whole sample, without
//! a safe build's checks (common.checked): a band's rows one
//! after the other, each from end to end, so that every plane is read
//! and written in the order of its memory; sixteen samples at a time,
//! the six taps along a row cut from the vectors of sixteen whole samples
//! before, at and after them - the machine's own extract of a window
//! where it has one, NEON's EXT and SSSE3's PALIGNR -, each vector loaded
//! once and carried to the next sixteen. b's unrounded values
//! of the six rows j is filtered down from are kept from one row to the
//! next in the caller's `rowsLen` i16s. The bands and rows are inside the
//! planes (`bandRows`, `fillHalf`); b's and h's unrounded values lie
//! within -2550 and 10710, 16 bits, j's within 32.

const sdk = @import("sdk");
const checked = @import("../common.zig").checked;
const ve = sdk.videoencode;
const VideoEncodeBase = sdk.interface.videoencode.VideoEncodeBase;
const inter = @import("../inter.zig");
const Rates = @import("rates.zig").Rates;

/// A picture's luma plane as the decoder's interpolation reads it.
pub const Plane = inter.Plane(u8);

/// The largest partition: 16 by 16.
const most = 16;

/// How far the half samples reach past each edge, in samples: a block
/// may lie 16 past the edge (`bounds`), its quarter samples one more.
pub const margin = 24;
/// How far the whole samples reach: three more, for the filter's taps.
const whole_margin = 32;

/// A reference picture's luma as the search reads it: four planes - the
/// whole samples G, and the half samples across (b, between x and x + 1),
/// down (h, between y and y + 1) and in the middle (j) - each sample
/// (x, y) of the picture at `origin + y * stride + x`, the planes
/// reaching `margin` (the whole samples `whole_margin`) past every edge.
pub const Reference = struct {
    planes: [4][*]u8,
    stride: usize,
    origin: usize,
    width: i32,
    height: i32,

    /// The bytes a plane of a picture `width` by `height` takes, its
    /// margins included.
    pub fn planeBytes(width: u32, height: u32) usize {
        return (@as(usize, width) + 2 * whole_margin) * (@as(usize, height) + 2 * whole_margin);
    }

    /// The i16s `fillHalf` works in for a picture `width` wide (a multiple
    /// of 16): b's unrounded values of six rows of the half-sample planes.
    pub fn rowsLen(width: u32) usize {
        return 6 * (@as(usize, width) + 2 * margin);
    }

    /// The planes of a picture `width` by `height` (multiples of 16): its
    /// whole samples in `whole`, `planeBytes` long - where a picture kept
    /// with its margins has its luma, sample (0, 0) at `origin` and its
    /// rows `stride` apart -, and its half samples in `halves`, three
    /// times as long. Without `halves`, for a search of whole samples
    /// alone, the half samples' planes are the whole samples', never read.
    pub fn place(whole: [*]u8, halves: ?[*]u8, width: u32, height: u32) Reference {
        const stride = @as(usize, width) + 2 * whole_margin;
        const size = stride * (@as(usize, height) + 2 * whole_margin);
        var planes: [4][*]u8 = @splat(whole);
        if (halves) |memory| planes = .{ whole, memory, memory + size, memory + 2 * size };
        return .{
            .planes = planes,
            .stride = stride,
            .origin = whole_margin * stride + whole_margin,
            .width = @intCast(width),
            .height = @intCast(height),
        };
    }

    /// The whole samples taken from `whole`: a picture's luma kept as
    /// `place` places it, its margins made (`extend`). Planes that are the
    /// whole samples' for want of half samples follow them.
    pub fn useWhole(reference: *Reference, whole: [*]u8) void {
        const before = reference.planes[0];
        for (&reference.planes) |*plane| {
            if (plane.* == before) plane.* = whole;
        }
    }

    /// Sample (x, y) of plane `which`, x and y from -margin.
    pub inline fn at(reference: *const Reference, which: usize, x: i32, y: i32) [*]const u8 {
        const offset: isize = @as(isize, y) * @as(isize, @intCast(reference.stride)) + x;
        return reference.planes[which] + @as(usize, @intCast(@as(isize, @intCast(reference.origin)) + offset));
    }

    /// The whole samples of the 16x16 block at (`x`, `y`), anywhere: a
    /// block further out than the margin has the samples of one at its
    /// edge, which are the picture's edge samples all the same.
    pub fn block16(reference: *const Reference, x: i32, y: i32) [*]const u8 {
        const reach = whole_margin - 16;
        const column = @max(-whole_margin, @min(reference.width + reach, x));
        const row = @max(-whole_margin, @min(reference.height + reach, y));
        return reference.at(0, column, row);
    }

    /// The bands the planes are made in, side by side if need be: a
    /// macroblock row each, the first and the last with the margin past
    /// their edge.
    pub fn bands(reference: *const Reference) u32 {
        return @intCast(@divExact(reference.height, 16));
    }

    /// The rows of the planes in band `band`, from `margin_rows` above
    /// the picture to as many below.
    fn bandRows(reference: *const Reference, band: u32, margin_rows: usize) struct { usize, usize } {
        const first: usize = if (band == 0) whole_margin - margin_rows else whole_margin + @as(usize, band) * 16;
        const last: usize = if (band + 1 == reference.bands()) whole_margin + @as(usize, @intCast(reference.height)) + margin_rows else whole_margin + @as(usize, band + 1) * 16;
        return .{ first, last };
    }

    /// The margins of band `band` of `whole`, a picture's luma kept as
    /// `place` places it, once the band's samples are final: along its
    /// rows the edge's samples repeated past the picture's left and right
    /// edges, and its first and last rows, so made, repeated above the
    /// picture on the first band and below it on the last - as the
    /// decoder takes the edge's samples for those past it.
    pub fn extend(reference: *const Reference, whole: [*]u8, band: u32) void {
        const stride = reference.stride;
        const width: usize = @intCast(reference.width);
        const height: usize = @intCast(reference.height);
        const first = whole_margin + @as(usize, band) * 16;
        for (first..first + 16) |row| {
            const line = whole + row * stride;
            @memset(line[0..whole_margin], line[whole_margin]);
            @memset(line[whole_margin + width .. stride], line[whole_margin + width - 1]);
        }
        if (band == 0) {
            const top = whole + whole_margin * stride;
            for (0..whole_margin) |row| @memcpy(whole[row * stride ..][0..stride], top[0..stride]);
        }
        if (band + 1 == reference.bands()) {
            const bottom = whole + (whole_margin + height - 1) * stride;
            for (whole_margin + height..height + 2 * whole_margin) |row| @memcpy(whole[row * stride ..][0..stride], bottom[0..stride]);
        }
    }

    /// Band `band` of the half samples, from -margin to the picture's
    /// width plus margin: its rows one after the other, each from end to
    /// end, b's unrounded values of the six rows j is filtered from kept
    /// in `rows` (`rowsLen` long), a row's at its number modulo 6. Once
    /// the whole samples of the bands next to it are there.
    pub fn fillHalf(reference: *const Reference, band: u32, rows: []i16) void {
        // Unchecked: the rows are inside the planes - from `margin` left
        // of the picture to as far right, `bandRows`' rows, the taps three
        // more each way, inside `whole_margin`; the loads along a row
        // reach sixteen samples past its ends, into the rows beside it,
        // which are in the plane too -, the values inside their lanes
        // (the file's header).
        @setRuntimeSafety(checked);
        const stride = reference.stride;
        const whole_plane = reference.planes[0];
        const first_column: usize = whole_margin - margin;
        const span = @as(usize, @intCast(reference.width)) + 2 * margin;
        const first, const last = reference.bandRows(band, margin);
        // b unrounded for the rows from two above the band's first to two
        // below it; each row adds the one three below it.
        for (first - 2..first + 3) |row| acrossRow(whole_plane + row * stride + first_column, span, rows[(row % 6) * span ..].ptr);
        for (first..last) |row| {
            acrossRow(whole_plane + (row + 3) * stride + first_column, span, rows[((row + 3) % 6) * span ..].ptr);
            var raw_rows: [6][*]const i16 = undefined;
            inline for (0..6) |tap| raw_rows[tap] = rows[((row - 2 + tap) % 6) * span ..].ptr;
            const at_row = row * stride + first_column;
            var column: usize = 0;
            while (column < span) : (column += 16) {
                const at_whole = whole_plane + at_row + column;
                var raws: [6]@Vector(16, i16) = undefined;
                inline for (0..6) |tap| raws[tap] = raw_rows[tap][column..][0..16].*;
                // b: six taps along the row.
                (reference.planes[1] + at_row + column)[0..16].* = round5(raws[2]);
                // h: six taps down the column.
                const down_raw = tap6(i16, load16(at_whole - 2 * stride), load16(at_whole - stride), load16(at_whole), load16(at_whole + stride), load16(at_whole + 2 * stride), load16(at_whole + 3 * stride));
                (reference.planes[2] + at_row + column)[0..16].* = round5(down_raw);
                // j: six taps down b's unrounded values.
                var wide: [6]@Vector(16, i32) = undefined;
                inline for (0..6) |tap| wide[tap] = raws[tap];
                const middle = tap6(i32, wide[0], wide[1], wide[2], wide[3], wide[4], wide[5]);
                const rounded = (middle + @as(@Vector(16, i32), @splat(512))) >> @splat(10);
                const middle_samples: @Vector(16, u8) = @intCast(@max(@as(@Vector(16, i32), @splat(0)), @min(@as(@Vector(16, i32), @splat(255)), rounded)));
                (reference.planes[3] + at_row + column)[0..16].* = middle_samples;
            }
        }
    }
};

/// b's unrounded values of the `span` samples from `at` (a multiple of
/// 16) into `out`: six taps along the row, from two left of each to three
/// right. Every vector of sixteen is loaded once - the one after the last
/// too, of which three samples count - and serves its own sixteen and
/// those beside it.
inline fn acrossRow(at: [*]const u8, span: usize, out: [*]i16) void {
    @setRuntimeSafety(checked);
    var before = loadWhole(at - 16);
    var current = loadWhole(at);
    var column: usize = 0;
    while (column < span) : (column += 16) {
        const after = loadWhole(at + column + 16);
        out[column..][0..16].* = tap6(i16, window(before, current, after, -2), window(before, current, after, -1), window(before, current, after, 0), window(before, current, after, 1), window(before, current, after, 2), window(before, current, after, 3));
        before = current;
        current = after;
    }
}

/// Sixteen samples from `at` in one load: the compiler otherwise takes a
/// load the windows use only part of in this round apart into narrower
/// ones, byte by byte, and puts the vector together again for the next.
inline fn loadWhole(at: [*]const u8) @Vector(16, u8) {
    @setRuntimeSafety(checked);
    const whole: *align(1) const volatile @Vector(16, u8) = @ptrCast(at);
    return whole.*;
}

inline fn load16(samples: [*]const u8) @Vector(16, i16) {
    @setRuntimeSafety(checked);
    const bytes: @Vector(16, u8) = samples[0..16].*;
    return @intCast(bytes);
}

/// The sixteen samples `shift` (-16 to 16) right of the start of
/// `current`, `before` the sixteen left of it and `after` those right:
/// cut from one of the two pairs, which the machine does in one
/// instruction.
inline fn window(before: @Vector(16, u8), current: @Vector(16, u8), after: @Vector(16, u8), comptime shift: i32) @Vector(16, i16) {
    @setRuntimeSafety(checked);
    const mask = comptime blk: {
        var made: [16]i32 = undefined;
        for (0..16) |lane| {
            // Places in the pair: 0 to 15 its first vector, ~0 to ~15 its
            // second.
            const index = (if (shift < 0) 16 else 0) + shift + @as(i32, @intCast(lane));
            made[lane] = if (index < 16) index else ~(index - 16);
        }
        break :blk made;
    };
    const merged = if (shift < 0) @shuffle(u8, before, current, mask) else @shuffle(u8, current, after, mask);
    return @intCast(merged);
}

/// The six-tap filter of 8-241 on vectors.
inline fn tap6(comptime T: type, a: @Vector(16, T), b: @Vector(16, T), c: @Vector(16, T), d: @Vector(16, T), e: @Vector(16, T), f: @Vector(16, T)) @Vector(16, T) {
    @setRuntimeSafety(checked);
    const five: @Vector(16, T) = @splat(5);
    const twenty: @Vector(16, T) = @splat(20);
    return a - five * (b + e) + twenty * (c + d) + f;
}

/// A half sample from its unrounded value: (raw + 16) >> 5, clipped.
inline fn round5(raw: @Vector(16, i16)) @Vector(16, u8) {
    @setRuntimeSafety(checked);
    const shifted = (raw + @as(@Vector(16, i16), @splat(16))) >> @splat(5);
    return @intCast(@max(@as(@Vector(16, i16), @splat(0)), @min(@as(@Vector(16, i16), @splat(255)), shifted)));
}

/// The planes and offsets, in whole samples, of the one or two half or
/// whole samples whose mean is the sample at each quarter position
/// (fy * 4 + fx), as 8-250 to 8-261 make it: G 0, b 1, h 2, j 3.
const Source = struct { first: [3]i8, second: ?[3]i8 = null };
const quarters = [16]Source{
    .{ .first = .{ 0, 0, 0 } }, // G
    .{ .first = .{ 0, 0, 0 }, .second = .{ 1, 0, 0 } }, // a
    .{ .first = .{ 1, 0, 0 } }, // b
    .{ .first = .{ 1, 0, 0 }, .second = .{ 0, 1, 0 } }, // c
    .{ .first = .{ 0, 0, 0 }, .second = .{ 2, 0, 0 } }, // d
    .{ .first = .{ 1, 0, 0 }, .second = .{ 2, 0, 0 } }, // e
    .{ .first = .{ 1, 0, 0 }, .second = .{ 3, 0, 0 } }, // f
    .{ .first = .{ 1, 0, 0 }, .second = .{ 2, 1, 0 } }, // g
    .{ .first = .{ 2, 0, 0 } }, // h
    .{ .first = .{ 2, 0, 0 }, .second = .{ 3, 0, 0 } }, // i
    .{ .first = .{ 3, 0, 0 } }, // j
    .{ .first = .{ 3, 0, 0 }, .second = .{ 2, 1, 0 } }, // k
    .{ .first = .{ 0, 0, 1 }, .second = .{ 2, 0, 0 } }, // n
    .{ .first = .{ 2, 0, 0 }, .second = .{ 1, 0, 1 } }, // p
    .{ .first = .{ 3, 0, 0 }, .second = .{ 1, 0, 1 } }, // q
    .{ .first = .{ 2, 1, 0 }, .second = .{ 1, 0, 1 } }, // r
};

/// The quarter positions as the search's lattice: the planes and the
/// offsets of `quarters`.
const lattice: ve.VeLattice = blk: {
    var made: ve.VeLattice = undefined;
    for (quarters, 0..) |source, index| {
        made[index][0] = .{ .plane = @intCast(source.first[0]), .x = source.first[1], .y = source.first[2], .used = 1 };
        made[index][1] = if (source.second) |second| .{ .plane = @intCast(second[0]), .x = second[1], .y = second[2], .used = 1 } else .{};
    }
    break :blk made;
};

/// What a search works in: a block's samples at a quarter position, at
/// the library's stride for its means and at `most` for `predict`'s.
/// Kept by the encoder rather than on the stack.
pub const Work = struct {
    narrow: [ve.VEWORK_STRIDE * most]u8 = undefined,
};

/// What a search may do, by the encoder's speed.
pub const Effort = struct {
    /// The points around the best half and quarter sample weighed: the
    /// eight around it, or the four beside it.
    sub_square: bool = true,
    /// How many times the hexagon may move, two samples each.
    steps: u32 = 24,
    /// How fine the vectors go: to the quarter sample, the half, or whole
    /// samples alone.
    fine: Fine = .quarter,
};

/// The finest vectors a search goes to.
pub const Fine = enum { whole, half, quarter };

/// One partition's search.
pub const Search = struct {
    /// What the search is made by.
    veb: *VideoEncodeBase,
    /// The reference picture's luma.
    reference: *const Reference,
    /// The partition's samples in the picture being coded.
    source: [*]const u8,
    stride: usize,
    /// The partition's top left sample in the picture, and its size.
    x: i32,
    y: i32,
    width: u32,
    height: u32,
    /// The predicted vector, in quarter samples.
    predicted: [2]i32,
    lambda: u32,
    /// What a vector's difference costs.
    rates: *const Rates,
    /// The vectors allowed, in quarter samples, both ends included.
    least: [2]i32,
    most: [2]i32,
    effort: *const Effort,
    work: *Work,
};

/// A vector found, and its cost: SATD in sixteenths plus lambda times
/// the bits of its difference.
pub const Found = struct {
    mv: [2]i32 = .{ 0, 0 },
    cost: u32 = 0xFFFF_FFFF,
};

const hexagon = [6][2]i8{ .{ -2, 0 }, .{ 2, 0 }, .{ -1, -2 }, .{ 1, -2 }, .{ -1, 2 }, .{ 1, 2 } };
const diamond = [4][2]i8{ .{ -1, 0 }, .{ 1, 0 }, .{ 0, -1 }, .{ 0, 1 } };
const square = [8][2]i8{ .{ -1, -1 }, .{ 0, -1 }, .{ 1, -1 }, .{ -1, 0 }, .{ 1, 0 }, .{ -1, 1 }, .{ 0, 1 }, .{ 1, 1 } };

/// The most candidates a search starts from besides the predicted
/// vector: inter.zig's list holds no more.
const most_candidates = 16;

/// The bounds of the vectors of a partition at (`x`, `y`), `width` by
/// `height`, in a picture `plane_width` by `plane_height`: its block at
/// most 16 samples past an edge, and vertically within `vertical` quarter
/// samples (the level's range, its upper end a quarter less).
pub fn bounds(x: i32, y: i32, width: u32, height: u32, plane_width: i32, plane_height: i32, vertical: i32) struct { least: [2]i32, most: [2]i32 } {
    const pad = 16;
    const right = plane_width - @as(i32, @intCast(width)) + pad - x;
    const bottom = plane_height - @as(i32, @intCast(height)) + pad - y;
    return .{
        .least = .{ (-pad - x) * 4, @max((-pad - y) * 4, -vertical) },
        .most = .{ right * 4, @min(bottom * 4, vertical - 1) },
    };
}

/// The best vector of `search`, from the `candidates` (quarter samples,
/// at most `most_candidates`, repeats allowed): the predicted vector
/// first, then each candidate. The planes are read without the clamp
/// `predict` takes: a vector within the bounds reaches no further out
/// than the margin, and past the picture's edge every column - and
/// every row - is the one at the edge's.
pub fn find(search: *const Search, candidates: []const [2]i32) Found {
    var starts: [1 + most_candidates][2]i32 = undefined;
    starts[0] = search.predicted;
    const count = @min(candidates.len, most_candidates);
    @memcpy(starts[1..][0..count], candidates[0..count]);
    const effort = search.effort;
    const stages = [2]ve.VeMotionStage{
        .{ .points = &hexagon, .count = hexagon.len, .scale = 4, .rounds = effort.steps, .flags = 0 },
        .{ .points = &diamond, .count = diamond.len, .scale = 4, .rounds = ve.VEROUNDS_UNTIL_STILL, .flags = 0 },
    };
    const around: []const [2]i8 = if (effort.sub_square) &square else &diamond;
    // Whole samples alone are weighed again by the fine metric all the
    // same, with no points around them: the costs a search answers are
    // SATDs whatever it searched.
    const fine_all = [2]ve.VeMotionStage{
        .{ .points = around.ptr, .count = @intCast(around.len), .scale = 2, .rounds = 1, .flags = 0 },
        .{ .points = around.ptr, .count = @intCast(around.len), .scale = 1, .rounds = 1, .flags = 0 },
    };
    const fine_none = [1]ve.VeMotionStage{.{ .points = around.ptr, .count = 0, .scale = 1, .rounds = 1, .flags = 0 }};
    const fine: []const ve.VeMotionStage = switch (effort.fine) {
        .whole => &fine_none,
        .half => fine_all[0..1],
        .quarter => &fine_all,
    };
    const reference = search.reference;
    var planes: [4]?[*]const u8 = undefined;
    for (&planes, 0..) |*plane, which| plane.* = reference.at(which, search.x, search.y);
    const rates = search.rates.vectorRates(search.predicted, search.lambda);
    const description: ve.VeMotionSearch = .{
        .source = search.source,
        .source_stride = search.stride,
        .planes = planes,
        .plane_stride = reference.stride,
        .starts = &starts,
        .stages = &stages,
        .fine_stages = fine.ptr,
        .lattice = &lattice,
        .predict = null,
        .rates = &rates,
        .rate_hook = null,
        .work = &search.work.narrow,
        .width = search.width,
        .height = search.height,
        .unit_shift = 2,
        .least = search.least,
        .most = search.most,
        .start_count = @intCast(1 + count),
        .stage_count = stages.len,
        .fine_count = @intCast(fine.len),
        .fine_metric = ve.VEDIST_SATD4,
        .range = 0,
        .weight = 16,
        .flags = 0,
    };
    var found: ve.VeMotionFound = .{};
    search.veb.MotionSearch(&description, &found);
    return .{ .mv = found.mv, .cost = found.cost };
}

/// The distortion of the prediction of `search` at `mv` - its SATD in
/// sixteenths, without the vector's bits: what P_Skip's prediction is
/// weighed by against `find`'s.
pub fn distortion(search: *const Search, mv: [2]i32) u32 {
    const samples, const stride = predict(search.reference, search.work, search.x, search.y, mv, search.width, search.height);
    return search.veb.BlockDistortion(ve.VEDIST_SATD4, search.source, search.stride, samples, stride, search.width, search.height) * 16;
}

/// The luma prediction of the block at (`x`, `y`) by `mv`, as the decoder
/// makes it: in a plane of `reference` where the position is a whole or
/// half sample, else in `work`, the mean of two; and its stride. The
/// vector may point anywhere - P_Skip's is nobody's choice: a block
/// further out than the margin is predicted from one at its edge, whose
/// every sample, its filter's taps too, lies past the picture's edge
/// all the same.
pub fn predict(reference: *const Reference, work: *Work, x: i32, y: i32, mv: [2]i32, width: u32, height: u32) struct { [*]const u8, usize } {
    const source = quarters[@intCast((mv[1] & 3) * 4 + (mv[0] & 3))];
    const at_x = @max(-margin, @min(reference.width + 2, x + (mv[0] >> 2)));
    const at_y = @max(-margin, @min(reference.height + 2, y + (mv[1] >> 2)));
    const first = reference.at(@intCast(source.first[0]), at_x + source.first[1], at_y + source.first[2]);
    const second_place = source.second orelse return .{ first, reference.stride };
    const second = reference.at(@intCast(second_place[0]), at_x + second_place[1], at_y + second_place[2]);
    const stride = reference.stride;
    switch (width) {
        16 => meanRows(16, first, second, stride, &work.narrow, height),
        8 => meanRows(8, first, second, stride, &work.narrow, height),
        else => meanRows(4, first, second, stride, &work.narrow, height),
    }
    return .{ &work.narrow, most };
}

/// The rounded mean of two blocks' rows, `most` samples a row out.
inline fn meanRows(comptime lanes: usize, first: [*]const u8, second: [*]const u8, stride: usize, out: [*]u8, height: u32) void {
    for (0..height) |row| {
        const one: @Vector(lanes, u8) = (first + row * stride)[0..lanes].*;
        const other: @Vector(lanes, u8) = (second + row * stride)[0..lanes].*;
        const wide_one: @Vector(lanes, u16) = @intCast(one);
        const wide_other: @Vector(lanes, u16) = @intCast(other);
        const mean: @Vector(lanes, u8) = @intCast((wide_one + wide_other + @as(@Vector(lanes, u16), @splat(1))) >> @splat(1));
        out[row * most ..][0..lanes].* = mean;
    }
}

// --- tests (host: ./zig build test) -----------------------------------------

const std = @import("std");
const testing = std.testing;
const videoencode = @import("videoencode");

/// A picture of smooth detail - sums of slow waves - so that every
/// position, the half and quarter ones too, predicts differently.
fn texture(samples: []u8, width: usize, height: usize, shift_x: f64, shift_y: f64) void {
    for (0..height) |row| {
        for (0..width) |column| {
            const x = @as(f64, @floatFromInt(column)) + shift_x;
            const y = @as(f64, @floatFromInt(row)) + shift_y;
            const value = 128 + 50 * @sin(x * 0.31 + y * 0.07) + 40 * @cos(y * 0.23 - x * 0.11) + 20 * @sin((x + y) * 0.53);
            samples[row * width + column] = @intFromFloat(@round(value));
        }
    }
}

/// The decoder's own prediction of a block, into `out` (`most` a row).
fn decoderPrediction(plane: Plane, x: i32, y: i32, mv: [2]i32, width: u32, height: u32, out: *[most * most]u8) void {
    var filter: inter.Work = .{};
    var wide: [most * most]u16 = undefined;
    inter.luma(u8, &filter, plane, x + (mv[0] >> 2), y + (mv[1] >> 2), @intCast(mv[0] & 3), @intCast(mv[1] & 3), width, height, &wide, most, 255);
    for (0..height) |row| {
        for (0..width) |column| out[row * most + column] = @intCast(wide[row * most + column]);
    }
}

const test_width = 64;
const test_height = 48;

/// A reference made from `picture` as the encoder makes it - the picture
/// copied in as its whole samples, their margins made band by band, then
/// the half samples -, in memory of the test allocator: the whole
/// samples' plane, then the half samples'.
fn testReference(picture: []const u8) !struct { Reference, []u8 } {
    const size = Reference.planeBytes(test_width, test_height);
    const memory = try testing.allocator.alloc(u8, 4 * size);
    const reference = Reference.place(memory.ptr, memory.ptr + size, test_width, test_height);
    for (0..test_height) |row| @memcpy((reference.planes[0] + reference.origin + row * reference.stride)[0..test_width], picture[row * test_width ..][0..test_width]);
    for (0..reference.bands()) |band| reference.extend(reference.planes[0], @intCast(band));
    const rows = try testing.allocator.alloc(i16, Reference.rowsLen(test_width));
    defer testing.allocator.free(rows);
    for (0..reference.bands()) |band| reference.fillHalf(@intCast(band), rows);
    return .{ reference, memory };
}

test "the reference's planes predict every quarter position as the decoder does, inside the picture, past its edges and far out" {
    var picture: [test_width * test_height]u8 = undefined;
    texture(&picture, test_width, test_height, 0, 0);
    const reference, const memory = try testReference(&picture);
    defer testing.allocator.free(memory);
    const plane: Plane = .{ .data = &picture, .stride = test_width, .width = test_width, .height = test_height };
    var work: Work = .{};
    var expected: [most * most]u8 = undefined;
    // Blocks of each partition's size at places inside, up to 16 samples
    // past each edge with a quarter sample more, and further out than the
    // margin, where P_Skip's vector may point.
    const places = [_][2]i32{ .{ 24, 16 }, .{ -16, -16 }, .{ 56, 40 }, .{ -3, 30 }, .{ 40, -9 }, .{ 63, 47 }, .{ -100, 7 }, .{ 13, -77 }, .{ 300, 21 }, .{ 30, 250 }, .{ -41, 90 } };
    const sizes = [_][2]u32{ .{ 16, 16 }, .{ 16, 8 }, .{ 8, 16 }, .{ 8, 8 }, .{ 8, 4 }, .{ 4, 8 }, .{ 4, 4 } };
    for (places) |place| {
        for (sizes) |size| {
            for (0..16) |position| {
                const mv: [2]i32 = .{ @intCast(position & 3), @intCast(position >> 2) };
                const x = place[0];
                const y = place[1];
                decoderPrediction(plane, x, y, mv, size[0], size[1], &expected);
                const made, const stride = predict(&reference, &work, x, y, mv, size[0], size[1]);
                for (0..size[1]) |row| {
                    for (0..size[0]) |column| try testing.expectEqual(expected[row * most + column], made[row * stride + column]);
                }
            }
        }
    }
}

/// b, h and j of the picture `samples` at (x, y), as 8-241 to 8-247
/// work them out a sample at a time, the picture's edge repeated.
fn halfSample(samples: []const u8, width: i32, height: i32, which: usize, x: i32, y: i32) u8 {
    const Sample = struct {
        fn at(picture: []const u8, picture_width: i32, picture_height: i32, column: i32, row: i32) i32 {
            const clamped_x: usize = @intCast(@max(0, @min(picture_width - 1, column)));
            const clamped_y: usize = @intCast(@max(0, @min(picture_height - 1, row)));
            return picture[clamped_y * @as(usize, @intCast(picture_width)) + clamped_x];
        }
        fn taps(values: [6]i32) i32 {
            return values[0] - 5 * values[1] + 20 * values[2] + 20 * values[3] - 5 * values[4] + values[5];
        }
        fn across(picture: []const u8, picture_width: i32, picture_height: i32, column: i32, row: i32) i32 {
            var values: [6]i32 = undefined;
            for (0..6) |tap| values[tap] = at(picture, picture_width, picture_height, column - 2 + @as(i32, @intCast(tap)), row);
            return taps(values);
        }
    };
    const raw: i32 = switch (which) {
        1 => Sample.across(samples, width, height, x, y),
        2 => blk: {
            var values: [6]i32 = undefined;
            for (0..6) |tap| values[tap] = Sample.at(samples, width, height, x, y - 2 + @as(i32, @intCast(tap)));
            break :blk Sample.taps(values);
        },
        else => blk: {
            var values: [6]i32 = undefined;
            for (0..6) |tap| values[tap] = Sample.across(samples, width, height, x, y - 2 + @as(i32, @intCast(tap)));
            break :blk Sample.taps(values);
        },
    };
    const rounded = if (which == 3) (raw + 512) >> 10 else (raw + 16) >> 5;
    return @intCast(@max(0, @min(255, rounded)));
}

test "the half-sample planes are the standard's samples, worked out one at a time, on noise, on samples as far apart as they go and past every edge" {
    var prng = std.Random.DefaultPrng.init(2641);
    const random = prng.random();
    var picture: [test_width * test_height]u8 = undefined;
    for (0..3) |kind| {
        for (&picture, 0..) |*sample, index| {
            const x = index % test_width;
            const y = index / test_width;
            sample.* = switch (kind) {
                0 => random.int(u8),
                // 0 and 255 in turn, across and down: every tap at its
                // largest either way.
                1 => if ((x + y) & 1 == 0) 0 else 255,
                else => if ((x / 3 + y / 2) & 1 == 0) 255 else 0,
            };
        }
        const reference, const memory = try testReference(&picture);
        defer testing.allocator.free(memory);
        for (1..4) |which| {
            var y: i32 = -margin;
            while (y < test_height + margin) : (y += 1) {
                var x: i32 = -margin;
                while (x < test_width + margin) : (x += 1) {
                    const expected = halfSample(&picture, test_width, test_height, which, x, y);
                    try testing.expectEqual(expected, reference.at(which, x, y)[0]);
                }
            }
        }
    }
}

test "a block moved by whole, half and quarter samples is found where the interpolation puts it" {
    var picture: [test_width * test_height]u8 = undefined;
    texture(&picture, test_width, test_height, 0, 0);
    const reference, const memory = try testReference(&picture);
    defer testing.allocator.free(memory);
    const plane: Plane = .{ .data = &picture, .stride = test_width, .width = test_width, .height = test_height };
    var work: Work = .{};
    const rates = Rates.cavlc(false);
    var library: [videoencode.host_size]u8 align(8) = undefined;
    const veb = videoencode.makeOnHost(&library);
    const lambda: u32 = @intFromFloat(@round(@sqrt(veb.QpLambda(20, 0.85)) * 16.0));
    // Each source is the decoder's own prediction at a vector: the search
    // must come back to it, from a predicted vector elsewhere, however
    // few steps it may take - and with the four points beside a half or
    // quarter sample, wherever those lead: off a whole sample in one
    // direction.
    for ([_]Effort{ .{}, .{ .steps = 8 }, .{ .steps = 8, .sub_square = false } }) |effort| {
        for ([_][2]i32{ .{ 0, 0 }, .{ 12, -8 }, .{ 6, 2 }, .{ -5, 7 }, .{ 25, 19 }, .{ -30, -3 }, .{ 14, -8 }, .{ -4, 21 } }) |truth| {
            if (!effort.sub_square and truth[0] & 3 != 0 and truth[1] & 3 != 0) continue;
            var made: [most * most]u8 = undefined;
            decoderPrediction(plane, 24, 16, truth, 16, 16, &made);
            const limits = bounds(24, 16, 16, 16, test_width, test_height, 512);
            const search: Search = .{
                .veb = veb,
                .reference = &reference,
                .source = &made,
                .stride = most,
                .x = 24,
                .y = 16,
                .width = 16,
                .height = 16,
                .predicted = .{ 0, 0 },
                .lambda = lambda,
                .rates = &rates,
                .least = limits.least,
                .most = limits.most,
                .effort = &effort,
                .work = &work,
            };
            const found = find(&search, &.{});
            try testing.expectEqual(truth, found.mv);
            const bits = rates.mvdBits(.{ truth[0] - search.predicted[0], truth[1] - search.predicted[1] });
            try testing.expectEqual((lambda * bits) >> 4, found.cost);
        }
    }
}

test "bounds keep a block within a macroblock of the edge and the level's vertical range" {
    const limits = bounds(0, 0, 16, 16, 176, 144, 256);
    try testing.expectEqual([2]i32{ -64, -64 }, limits.least);
    try testing.expectEqual([2]i32{ 176 * 4, 255 }, limits.most);
}
