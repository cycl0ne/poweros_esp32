// SPDX-License-Identifier: MIT
//! The sample adaptive offset of each CTB chosen, once the picture is
//! reconstructed and deblocked: band offsets, edge offsets of one of the
//! four classes, none, or the parameters of the CTB left of it or above
//! it taken over (merged).
//!
//! For each CTB and component the deblocked samples are held against the
//! source: for each of the 32 bands, and for each edge class and edge
//! category (8.7.3.2's edgeIdx), the samples' count and the sum of what
//! they lack. An offset `o` given to `count` samples lacking `sum` in
//! all changes the squared error by count * o² - 2 * o * sum: the best
//! offset is near sum / count, tried down to zero by that change plus
//! lambda times its bits (the mode decisions' lambda, cost.zig). The
//! bands kept are the four in a row that gain most. Luma has a choice of
//! its own; Cb and Cr share one kind and edge class, each its own
//! offsets and band. The CTB's choice is the cheapest of its own
//! parameters, the left CTB's and the upper CTB's, by the same measure.
//!
//! A sample whose neighbour lies outside the picture is left out of the
//! edge classes' counts, as the filter leaves it alone.

const picture = @import("../picture.zig");
const syntax = @import("syntax.zig");
const checked = @import("../common.zig").checked;

/// The largest offset of 8-bit samples.
const most_offset: i32 = 7;

/// What a CTB's component lacks, by band and by edge category.
const Stats = struct {
    band_count: [32]u32 = @splat(0),
    band_sum: [32]i32 = @splat(0),
    /// [class][edgeIdx before its remapping]: 2 is no category.
    edge_count: [4][5]u32 = @splat(@splat(0)),
    edge_sum: [4][5]i32 = @splat(@splat(0)),
};

/// One component's choice: its kind (0 none, 1 band, 2 edge), class
/// (band position or edge class), offsets; its change of squared error
/// and its bits.
const Choice = struct {
    kind: u8 = 0,
    class: u8 = 0,
    offsets: [4]i16 = .{ 0, 0, 0, 0 },
    change: f64 = 0,
    bits: u32 = 0,
};

/// The planes the SAO is chosen from.
pub const Planes = struct {
    /// The deblocked picture, and the source, each `stride` apart.
    picture: [3][*]const u8,
    picture_stride: [3]usize,
    source: [3][*]const u8,
    source_stride: [3]usize,
};

/// The SAO of every CTB of a picture of `width` x `height` (luma) chosen
/// into `choices` (by CTB, raster order) and `info.sao`; `luma` and
/// `chroma` whether the slice has SAO for each.
pub fn decide(planes: *const Planes, width: u32, height: u32, info: *picture.Info, choices: []syntax.Sao, lambda: f64, luma: bool, chroma: bool) void {
    const size = @as(u32, 1) << info.log2_ctb;
    for (0..info.hctb) |ry| {
        for (0..info.wctb) |rx| {
            const rs = ry * info.wctb + rx;
            var stats: [3]Stats = .{ .{}, .{}, .{} };
            for (0..3) |c| {
                if ((c == 0 and !luma) or (c > 0 and !chroma)) continue;
                const shift: u5 = if (c == 0) 0 else 1;
                gather(planes, c, (@as(u32, @intCast(rx)) * size) >> shift, (@as(u32, @intCast(ry)) * size) >> shift, size >> shift, width >> shift, height >> shift, &stats[c]);
            }
            // Its own parameters.
            var own: syntax.Sao = .{};
            var own_cost: f64 = 0;
            var own_bits: u32 = 0;
            if (luma) {
                const choice = best(&stats[0], lambda, true);
                own.params.kind[0] = choice.kind;
                own.params.class[0] = choice.class;
                own.params.offsets[0] = choice.offsets;
                own_cost += choice.change;
                own_bits += choice.bits;
            }
            if (chroma) {
                const pair = bestChroma(&stats[1], &stats[2], lambda);
                for (pair, 1..) |choice, c| {
                    own.params.kind[c] = choice.kind;
                    own.params.class[c] = choice.class;
                    own.params.offsets[c] = choice.offsets;
                    own_cost += choice.change;
                    own_bits += choice.bits;
                }
            }
            const merges: u32 = @as(u32, @intFromBool(rx > 0)) + @intFromBool(ry > 0);
            own_cost += lambda * @as(f64, @floatFromInt(own_bits + merges));
            var chosen = own;
            var chosen_cost = own_cost;
            const neighbours = [2]struct { ok: bool, rs: usize, merge: @TypeOf(own.merge), bits: u32 }{
                .{ .ok = rx > 0, .rs = rs -% 1, .merge = .left, .bits = 1 },
                .{ .ok = ry > 0, .rs = rs -% info.wctb, .merge = .up, .bits = 1 + @as(u32, @intFromBool(rx > 0)) },
            };
            for (neighbours) |neighbour| {
                if (!neighbour.ok) continue;
                const params = &info.sao[neighbour.rs];
                var change: f64 = 0;
                for (0..3) |c| change += changeOf(&stats[c], params.kind[c], params.class[c], params.offsets[c]);
                const total = change + lambda * @as(f64, @floatFromInt(neighbour.bits));
                if (total < chosen_cost) {
                    chosen_cost = total;
                    chosen = .{ .merge = neighbour.merge, .params = params.* };
                }
            }
            choices[rs] = chosen;
            info.sao[rs] = chosen.params;
        }
    }
}

/// The statistics of component `c` of the CTB at (x0, y0) of its plane,
/// `size` square, in a plane of `width` x `height`.
///
/// It runs over every sample of the picture, without a safe build's
/// checks (common.checked): the samples are the CTB's, cut to the plane,
/// and a neighbour is read only inside it; a sample of 8 bits is in band
/// `value >> 3` below 32, and its edge category 2 plus two signs is 0 to
/// 4.
fn gather(planes: *const Planes, c: usize, x0: u32, y0: u32, size: u32, width: u32, height: u32, stats: *Stats) void {
    @setRuntimeSafety(checked);
    const stride = planes.picture_stride[c];
    const pic = planes.picture[c];
    const source = planes.source[c];
    const source_stride = planes.source_stride[c];
    const x1 = @min(width, x0 + size);
    const y1 = @min(height, y0 + size);
    const offsets = [4][2][2]i32{
        .{ .{ -1, 0 }, .{ 1, 0 } },
        .{ .{ 0, -1 }, .{ 0, 1 } },
        .{ .{ -1, -1 }, .{ 1, 1 } },
        .{ .{ 1, -1 }, .{ -1, 1 } },
    };
    for (y0..y1) |y| {
        for (x0..x1) |x| {
            const value: i32 = pic[y * stride + x];
            const lack: i32 = @as(i32, source[y * source_stride + x]) - value;
            const band: usize = @intCast(value >> 3);
            stats.band_count[band] += 1;
            stats.band_sum[band] += lack;
            for (offsets, 0..) |pair, class| {
                const ax = @as(i32, @intCast(x)) + pair[0][0];
                const ay = @as(i32, @intCast(y)) + pair[0][1];
                const bx = @as(i32, @intCast(x)) + pair[1][0];
                const by = @as(i32, @intCast(y)) + pair[1][1];
                if (ax < 0 or ay < 0 or bx < 0 or by < 0 or ax >= width or bx >= width or ay >= height or by >= height) continue;
                const a: i32 = pic[@as(usize, @intCast(ay)) * stride + @as(usize, @intCast(ax))];
                const b: i32 = pic[@as(usize, @intCast(by)) * stride + @as(usize, @intCast(bx))];
                const category: usize = @intCast(2 + sign(value - a) + sign(value - b));
                stats.edge_count[class][category] += 1;
                stats.edge_sum[class][category] += lack;
            }
        }
    }
}

inline fn sign(value: i32) i32 {
    @setRuntimeSafety(checked);
    return @as(i32, @intFromBool(value > 0)) - @intFromBool(value < 0);
}

/// The change of squared error of an offset `offset` given to `count`
/// samples lacking `sum`.
inline fn gain(count: u32, sum: i32, offset: i32) f64 {
    const o: f64 = @floatFromInt(offset);
    return @as(f64, @floatFromInt(count)) * o * o - 2 * o * @as(f64, @floatFromInt(sum));
}

/// An offset with its change of squared error and its bits.
const Offset = struct { offset: i32, change: f64, bits: u32 };

/// The best offset for `count` samples lacking `sum`, of the sign
/// `positive` or `negative` asks (or either), by its change and bits.
fn bestOffset(count: u32, sum: i32, lambda: f64, comptime signed: enum { either, positive, negative }) Offset {
    if (count == 0) return .{ .offset = 0, .change = 0, .bits = 1 };
    var start: i32 = @intFromFloat(@round(@as(f64, @floatFromInt(sum)) / @as(f64, @floatFromInt(count))));
    start = @max(-most_offset, @min(most_offset, start));
    if (signed == .positive) start = @max(0, start);
    if (signed == .negative) start = @min(0, start);
    var found: Offset = .{ .offset = 0, .change = 0, .bits = 1 };
    var found_cost: f64 = lambda;
    var offset = start;
    while (offset != 0) {
        const magnitude: u32 = @abs(offset);
        const bits: u32 = magnitude + @intFromBool(magnitude < most_offset) + @intFromBool(signed == .either);
        const change = gain(count, sum, offset);
        const total = change + lambda * @as(f64, @floatFromInt(bits));
        if (total < found_cost) {
            found_cost = total;
            found = .{ .offset = offset, .change = change, .bits = bits };
        }
        offset += if (offset > 0) -1 else 1;
    }
    return found;
}

/// The best parameters of one component alone (luma): none, a band, or
/// an edge class.
fn best(stats: *const Stats, lambda: f64, comptime with_class_bits: bool) Choice {
    var chosen: Choice = .{ .bits = 1 };
    var chosen_cost = lambda;
    const band = bestBand(stats, lambda);
    if (band.change + lambda * @as(f64, @floatFromInt(band.bits)) < chosen_cost) {
        chosen = band;
        chosen_cost = band.change + lambda * @as(f64, @floatFromInt(band.bits));
    }
    for (0..4) |class| {
        var edge = bestEdge(stats, @intCast(class), lambda);
        if (with_class_bits) edge.bits += 2;
        const total = edge.change + lambda * @as(f64, @floatFromInt(edge.bits));
        if (total < chosen_cost) {
            chosen = edge;
            chosen_cost = total;
        }
    }
    return chosen;
}

/// Band offsets: the four bands in a row that gain most.
fn bestBand(stats: *const Stats, lambda: f64) Choice {
    var each: [32]Offset = undefined;
    for (0..32) |band| each[band] = bestOffset(stats.band_count[band], stats.band_sum[band], lambda, .either);
    var chosen: Choice = .{ .kind = 1 };
    var chosen_cost: f64 = 0;
    var first = true;
    for (0..29) |start| {
        var change: f64 = 0;
        var bits: u32 = 2 + 5;
        for (0..4) |k| {
            change += each[start + k].change;
            bits += each[start + k].bits;
        }
        const total = change + lambda * @as(f64, @floatFromInt(bits));
        if (first or total < chosen_cost) {
            first = false;
            chosen_cost = total;
            chosen = .{ .kind = 1, .class = @intCast(start), .change = change, .bits = bits };
            for (0..4) |k| chosen.offsets[k] = @intCast(each[start + k].offset);
        }
    }
    return chosen;
}

/// Edge offsets of `class`: categories 1 and 2 (edgeIdx 0 and 1) lifted,
/// 3 and 4 lowered.
fn bestEdge(stats: *const Stats, class: u8, lambda: f64) Choice {
    var chosen: Choice = .{ .kind = 2, .class = class, .bits = 2 };
    const categories = [4]usize{ 0, 1, 3, 4 };
    for (categories, 0..) |category, k| {
        const count = stats.edge_count[class][category];
        const sum = stats.edge_sum[class][category];
        const found = if (k < 2) bestOffset(count, sum, lambda, .positive) else bestOffset(count, sum, lambda, .negative);
        chosen.offsets[k] = @intCast(found.offset);
        chosen.change += found.change;
        chosen.bits += found.bits;
    }
    return chosen;
}

/// Cb and Cr together: one kind and edge class for both.
fn bestChroma(cb: *const Stats, cr: *const Stats, lambda: f64) [2]Choice {
    var chosen: [2]Choice = .{ .{ .bits = 1 }, .{} };
    var chosen_cost = lambda;
    const bands = [2]Choice{ bestBand(cb, lambda), bestBand(cr, lambda) };
    const band_cost = bands[0].change + bands[1].change + lambda * @as(f64, @floatFromInt(bands[0].bits + bands[1].bits));
    if (band_cost < chosen_cost) {
        chosen = bands;
        chosen_cost = band_cost;
    }
    for (0..4) |class| {
        var edges = [2]Choice{ bestEdge(cb, @intCast(class), lambda), bestEdge(cr, @intCast(class), lambda) };
        // The kind's two bins go with Cb, as does the class.
        edges[1].bits -= 2;
        edges[0].bits += 2;
        const total = edges[0].change + edges[1].change + lambda * @as(f64, @floatFromInt(edges[0].bits + edges[1].bits));
        if (total < chosen_cost) {
            chosen = edges;
            chosen_cost = total;
        }
    }
    return chosen;
}

/// The change of squared error that `offsets` of `kind` and `class` make
/// to a component of `stats`.
fn changeOf(stats: *const Stats, kind: u8, class: u8, offsets: [4]i16) f64 {
    var change: f64 = 0;
    switch (kind) {
        1 => for (0..4) |k| {
            const band = (class + k) & 31;
            change += gain(stats.band_count[band], stats.band_sum[band], offsets[k]);
        },
        2 => {
            const categories = [4]usize{ 0, 1, 3, 4 };
            for (categories, 0..) |category, k| change += gain(stats.edge_count[class][category], stats.edge_sum[class][category], offsets[k]);
        },
        else => {},
    }
    return change;
}

// --- tests (host: ./zig build test) -----------------------------------------

const testing = @import("std").testing;

test "a picture a little too dark in one band gets that band's offset; a flat one none" {
    const size = 32;
    var source: [size * size]u8 = undefined;
    var pic: [size * size]u8 = undefined;
    for (0..size * size) |at| {
        source[at] = @intCast(80 + at % 8);
        pic[at] = source[at] - 3;
    }
    const planes: Planes = .{
        .picture = .{ &pic, &pic, &pic },
        .picture_stride = .{ size, size, size },
        .source = .{ &source, &source, &source },
        .source_stride = .{ size, size, size },
    };
    var stats: Stats = .{};
    gather(&planes, 0, 0, 0, size, size, size, &stats);
    const choice = best(&stats, 10, true);
    try testing.expectEqual(@as(u8, 1), choice.kind);
    // Samples 77 to 84: bands 9 and 10.
    try testing.expect(choice.class <= 9 and choice.class + 3 >= 10);
    try testing.expectEqual(@as(i16, 3), choice.offsets[9 - choice.class]);
    try testing.expectEqual(@as(i16, 3), choice.offsets[10 - choice.class]);
    var flat: Stats = .{};
    gather(&planes, 0, 0, 0, size, size, size, &flat);
    flat.band_sum = @splat(0);
    flat.edge_sum = @splat(@splat(0));
    try testing.expectEqual(@as(u8, 0), best(&flat, 10, true).kind);
}
