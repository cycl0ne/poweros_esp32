// SPDX-License-Identifier: MIT
//! The motion search MotionSearch runs: the starts, the whole-sample
//! stages and the fine stages of a `VeMotionSearch`, each vector weighed
//! by its distortion times the weight plus its rate.
//!
//! Costs are whole numbers where the rates are tables, and real numbers
//! where a hook gives them: the search is made for each (`Search`), and
//! the one the description asks for runs. A candidate is better only
//! when it costs strictly less, so of vectors that cost the same the one
//! weighed first stays.

const sdk = @import("sdk");
const ve = sdk.videoencode;
const utility = sdk.utility;
const _distortion = @import("../distortion/_distortion.zig");

/// The search described by `search`, into `found`.
pub fn run(search: *const ve.VeMotionSearch, found: *ve.VeMotionFound) void {
    if (search.rates == null and search.rate_hook != null) {
        Search(f64).run(search, found);
    } else {
        Search(u32).run(search, found);
    }
}

/// The sample at (x, y) whole samples from `base`.
inline fn at(base: [*]const u8, stride: usize, x: i32, y: i32) [*]const u8 {
    const offset = @as(isize, y) * @as(isize, @intCast(stride)) + x;
    return if (offset >= 0) base + @as(usize, @intCast(offset)) else base - @as(usize, @intCast(-offset));
}

/// The bits of the Exp-Golomb code of order `order` of `value`.
pub fn expGolombBits(value: u32, order: u32) u32 {
    var left: u64 = value;
    var k: u6 = @intCast(@min(order, 32));
    var count: u32 = 1;
    while (left >= @as(u64, 1) << k) {
        left -= @as(u64, 1) << k;
        k += 1;
        count += 1;
    }
    return count + k;
}

/// The bits of a component's difference `delta` by `rates`.
inline fn componentBits(rates: *const ve.VeVectorRates, component: usize, delta: i32) u32 {
    const magnitude: u32 = @abs(delta);
    if (magnitude < rates.table_size) return rates.tables[component][magnitude];
    return rates.escape_base[component] + expGolombBits((magnitude * rates.escape_scale) -| rates.escape_offset, rates.escape_order) * rates.escape_unit;
}

/// What a vector costs by `rates`: lambda times the bits of its
/// difference from the nearer predictor, shifted down.
pub fn tableRate(rates: *const ve.VeVectorRates, mv: [2]i32) u32 {
    return vectorRate(rates, mv);
}

/// `tableRate` itself, inlined into the search's loops: a call per
/// vector weighed would cost a good part of what the vector's SAD does.
inline fn vectorRate(rates: *const ve.VeVectorRates, mv: [2]i32) u32 {
    var least: u32 = 0xFFFF_FFFF;
    for (rates.predictors[0..@min(rates.predictor_count, 2)]) |predictor| {
        least = @min(least, componentBits(rates, 0, mv[0] - predictor[0]) + componentBits(rates, 1, mv[1] - predictor[1]));
    }
    if (least == 0xFFFF_FFFF) return 0;
    return (rates.lambda * least) >> @intCast(rates.shift);
}

fn Search(comptime Cost: type) type {
    return struct {
        const Self = @This();
        /// Above every cost weighed.
        const none: Cost = if (Cost == f64) 1e300 else 0xFFFF_FFFF;

        search: *const ve.VeMotionSearch,
        // What every candidate reads, kept here rather than read again
        // through `search` after each prediction made in `work`.
        source: [*]const u8,
        source_stride: usize,
        whole_plane: [*]const u8,
        plane_stride: usize,
        least: [2]i32,
        most: [2]i32,
        width: u32,
        height: u32,
        weight: u32,
        unit_shift: u5,
        fine_metric: u32,
        rates: ?*const ve.VeVectorRates,

        fn run(search: *const ve.VeMotionSearch, found: *ve.VeMotionFound) void {
            const self: Self = .{
                .search = search,
                .source = search.source,
                .source_stride = search.source_stride,
                .whole_plane = search.planes[0].?,
                .plane_stride = search.plane_stride,
                .least = search.least,
                .most = search.most,
                .width = search.width,
                .height = search.height,
                .weight = search.weight,
                .unit_shift = @intCast(@min(search.unit_shift, 16)),
                .fine_metric = search.fine_metric,
                .rates = search.rates,
            };
            const unit: i32 = @as(i32, 1) << self.unit_shift;
            const fraction = unit - 1;
            // The bounds a start is moved inside: whole samples.
            const low = [2]i32{ (self.least[0] + fraction) & ~fraction, (self.least[1] + fraction) & ~fraction };
            const high = [2]i32{ self.most[0] & ~fraction, self.most[1] & ~fraction };
            const clamp = search.flags & ve.VEMF_SKIP_OUTSIDE == 0;

            // The starts, each the nearest whole sample.
            var best: [2]i32 = .{ 0, 0 };
            var best_cost: Cost = none;
            for (search.starts[0..search.start_count], 0..) |start, index| {
                var mv: [2]i32 = .{ (start[0] + (unit >> 1)) & ~fraction, (start[1] + (unit >> 1)) & ~fraction };
                if (clamp) {
                    mv = .{ @max(low[0], @min(high[0], mv[0])), @max(low[1], @min(high[1], mv[1])) };
                } else if (index > 0 and !self.inside(mv)) {
                    continue;
                }
                if (index > 0 and mv[0] == best[0] and mv[1] == best[1]) continue;
                const value = self.whole(mv);
                if (index == 0 or value < best_cost) {
                    best = mv;
                    best_cost = value;
                }
            }

            // The whole-sample stages.
            const origin = best;
            for (search.stages[0..search.stage_count]) |stage| {
                const points = stage.points[0..stage.count];
                const scale = stage.scale;
                const ranged = stage.flags & ve.VEMSF_RANGE != 0;
                var rounds: u32 = 0;
                while (rounds < stage.rounds) : (rounds += 1) {
                    const centre = best;
                    for (points) |point| {
                        const mv: [2]i32 = .{ centre[0] + point[0] * scale, centre[1] + point[1] * scale };
                        if (!self.inside(mv)) continue;
                        if (ranged and (@abs(mv[0] - origin[0]) > search.range or @abs(mv[1] - origin[1]) > search.range)) continue;
                        const value = self.whole(mv);
                        if (value < best_cost) {
                            best = mv;
                            best_cost = value;
                        }
                    }
                    if (best[0] == centre[0] and best[1] == centre[1]) break;
                }
            }
            if (search.fine_count == 0) {
                found.* = .{ .mv = best, .cost = if (Cost == u32) best_cost else 0 };
                return;
            }

            // The fine stages, from the best whole sample weighed again.
            best_cost = self.fine(best, false) orelse none;
            for (search.fine_stages[0..search.fine_count]) |stage| {
                const points = stage.points[0..stage.count];
                const scale = stage.scale;
                const exact = stage.flags & ve.VEMSF_EXACT != 0;
                const bounded = stage.flags & ve.VEMSF_UNBOUNDED == 0;
                const confirm = stage.flags & ve.VEMSF_CONFIRM != 0 and !exact;
                var rounds: u32 = 0;
                while (rounds < stage.rounds) : (rounds += 1) {
                    const centre = best;
                    const centre_cost = best_cost;
                    for (points) |point| {
                        const mv: [2]i32 = .{ centre[0] + point[0] * scale, centre[1] + point[1] * scale };
                        if (bounded and !self.inside(mv)) continue;
                        const value = self.fine(mv, exact) orelse continue;
                        if (value < best_cost) {
                            best = mv;
                            best_cost = value;
                        }
                    }
                    if (best[0] == centre[0] and best[1] == centre[1]) break;
                    if (confirm) {
                        // The move weighed again through the codec's own
                        // prediction.
                        best_cost = self.fine(best, true) orelse none;
                        if (best_cost >= centre_cost) {
                            best = centre;
                            best_cost = centre_cost;
                            break;
                        }
                    }
                }
            }
            found.* = .{ .mv = best, .cost = if (Cost == u32) best_cost else 0 };
        }

        inline fn inside(self: *const Self, mv: [2]i32) bool {
            return mv[0] >= self.least[0] and mv[0] <= self.most[0] and mv[1] >= self.least[1] and mv[1] <= self.most[1];
        }

        /// What the vector `mv` itself costs.
        inline fn rate(self: *const Self, mv: [2]i32) Cost {
            if (Cost == f64) {
                const search = self.search;
                const hook = search.rate_hook.?;
                var message: ve.VeVectorCost = .{ .mv = mv };
                _ = hook.entry.?(hook, @ptrCast(@constCast(search)), &message);
                return message.cost;
            }
            const rates = self.rates orelse return 0;
            return vectorRate(rates, mv);
        }

        inline fn total(self: *const Self, distortion: u32, mv: [2]i32) Cost {
            const weighed = distortion * self.weight;
            if (Cost == f64) return @as(f64, @floatFromInt(weighed)) + self.rate(mv);
            return weighed + self.rate(mv);
        }

        /// The cost of a whole-sample vector, by SAD.
        fn whole(self: *const Self, mv: [2]i32) Cost {
            const samples = at(self.whole_plane, self.plane_stride, mv[0] >> self.unit_shift, mv[1] >> self.unit_shift);
            // The kernels inlined here, once each: a block's SAD of 4x4
            // samples takes little more than the call.
            const distortion = @call(.always_inline, _distortion.sad, .{ self.source, self.source_stride, samples, self.plane_stride, self.width, self.height });
            return self.total(distortion, mv);
        }

        /// The cost of a vector by the fine metric: its prediction from the
        /// lattice, or - without one, or `exact` between its points - from
        /// the hook; null where the hook cannot predict it.
        fn fine(self: *const Self, mv: [2]i32, exact: bool) ?Cost {
            const search = self.search;
            var samples: [*]const u8 = undefined;
            var stride: usize = undefined;
            var width = self.width;
            var height = self.height;
            const lattice = search.lattice;
            if (lattice == null or (exact and (mv[0] & 1 != 0 or mv[1] & 1 != 0))) {
                const hook = search.predict orelse return null;
                var message: ve.VePrediction = .{ .mv = mv };
                if (hook.entry.?(hook, @ptrCast(@constCast(search)), &message) == 0) return null;
                samples = message.samples orelse return null;
                stride = message.stride;
                width = message.width;
                height = message.height;
            } else {
                const points = &lattice.?[@intCast((mv[1] & 3) * 4 + (mv[0] & 3))];
                const x = mv[0] >> 2;
                const y = mv[1] >> 2;
                const first = at(search.planes[points[0].plane].?, self.plane_stride, x + points[0].x, y + points[0].y);
                if (points[1].used == 0) {
                    samples = first;
                    stride = self.plane_stride;
                } else {
                    const second = at(search.planes[points[1].plane].?, self.plane_stride, x + points[1].x, y + points[1].y);
                    _distortion.mean(first, second, self.plane_stride, search.work, width, height);
                    samples = search.work;
                    stride = ve.VEWORK_STRIDE;
                }
            }
            const distortion = @call(.always_inline, _distortion.measure, .{ self.fine_metric, self.source, self.source_stride, samples, stride, width, height });
            return self.total(distortion, mv);
        }
    };
}
