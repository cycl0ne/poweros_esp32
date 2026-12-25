// SPDX-License-Identifier: MIT
//! Gradients: where along a gradient each pixel is, and its colour there
//! from a ramp of 256 made once a fill. Since 1.1.
//!
//! A pixel's centre is taken back through the drawing's matrix and the
//! paint's own (SVG's `gradientTransform`) into the gradient's units.
//! There a linear gradient is how far along from (x1, y1) to (x2, y2) the
//! point lies, and a radial one which of the circles going from the focus
//! circle (fx, fy, fr) out to (cx, cy, r) it is on - the furthest, as SVG
//! 2 has it; a focus outside the circle makes a cone, and nothing is
//! painted beside it; a focus circle that is the end circle paints the
//! first stop inside it and the last outside. A sweep (since 1.5) is how
//! far round from its start angle to its end the point's angle about
//! the centre is, from the x axis towards the y axis, 0 to 360; one
//! whose two angles are one pads its first stop before it and its last
//! after. Past either end the spread pads, reflects or repeats.
//!
//! The stops' colours are mixed as they are, not premultiplied, as SVG
//! 1.1 mixes them - or, for a paint that asks (`PAINTF_LINEARRGB`, since
//! 1.5), in linear light, each colour of the ramp turned back into sRGB.
//! A paint that names a space (`PAINTF_SPACE`, since 1.6) is mixed as
//! CSS mixes: each stop taken into the space (`space.zig`) and
//! premultiplied by its alpha, a hue going round as `Paint.hue` says and
//! a grey's taking the other's, and the mix brought back into sRGB and
//! held to it.
//! A stop's offset is held to 0 to 1 and to no less than the one before.

const sdk = @import("sdk");
const vector = sdk.vector;
const Matrix = vector.Matrix;
const image = @import("image.zig");
const blend = @import("blend.zig");
const measure = @import("measure.zig");
const space = @import("space.zig");

/// A colour of the ramp: red, green and blue 0 to 255, alpha 0 to 1.
pub const Entry = struct { r: f32, g: f32, b: f32, a: f32 };
pub const Ramp = [256]Entry;

/// What a paint paints: nothing, one colour, a gradient, or an image
/// (since 1.4, `image.zig`).
pub const Kind = union(enum) {
    none,
    solid: vector.Colour,
    gradient: Sampler,
    image: image.Sampler,
};

/// What `paint` comes to drawn through `matrix`, as SVG has it: one stop
/// a colour, a gradient of no length or no radius its last stop's colour,
/// no stops nothing; a sweep of no angle that does not pad nothing; an
/// image of no pixels nothing.
pub fn kindOf(paint: *const vector.Paint, matrix: Matrix) Kind {
    if (paint.kind == vector.PAINT_IMAGE) return if (image.Sampler.of(paint, matrix)) |s| .{ .image = s } else .none;
    if (paint.kind != vector.PAINT_LINEAR and paint.kind != vector.PAINT_RADIAL and paint.kind != vector.PAINT_SWEEP) return .{ .solid = paint.colour };
    const stops = paint.stops orelse return .none;
    if (paint.stop_count == 0) return .none;
    const last = stops[paint.stop_count - 1].colour;
    if (paint.stop_count == 1) return .{ .solid = stops[0].colour };
    if (paint.kind == vector.PAINT_LINEAR) {
        if (paint.x1 == paint.x2 and paint.y1 == paint.y2) return .{ .solid = last };
    } else if (paint.kind == vector.PAINT_SWEEP) {
        if (!(paint.end_angle != paint.start_angle) and paint.spread != vector.SPREAD_PAD) return .none;
    } else if (!(paint.r > 0)) return .{ .solid = last };
    const inverse = matrix.then(paint.matrix).invert() orelse return .none;
    return .{ .gradient = Sampler.of(paint, inverse) };
}

/// How a paint's stops are mixed: as they are written, in linear light,
/// or in a space as CSS mixes them.
pub const Mixing = struct {
    linear: bool = false,
    /// `SPACE_*`, under `PAINTF_SPACE`.
    space: ?u32 = null,
    hue: u32 = vector.HUE_SHORTER,

    pub fn of(paint: *const vector.Paint) Mixing {
        if (paint.flags & vector.PAINTF_SPACE != 0) return .{
            .space = if (space.known(paint.space)) paint.space else vector.SPACE_SRGB,
            .hue = paint.hue,
        };
        return .{ .linear = paint.flags & vector.PAINTF_LINEARRGB != 0 };
    }
};

/// A stop in the space it is mixed in, and its alpha.
const InSpace = struct {
    c: space.Vec,
    a: f32,

    fn of(colour: vector.Colour, in: u32) InSpace {
        return .{ .c = space.fromSrgb(in, .{ colour.r, colour.g, colour.b }), .a = channel(colour.a) };
    }
};

/// `p` of the way from `from` to `to` in `in`, premultiplied, the hue
/// going round `how`; back in sRGB.
fn mixIn(in: u32, how: u32, from: InSpace, to: InSpace, p: f32) vector.Colour {
    const a = from.a + (to.a - from.a) * p;
    const hue = space.hueIndex(in);
    var c: space.Vec = undefined;
    for (0..3) |i| {
        if (hue == i) continue;
        const x = from.c[i] * from.a;
        const y = to.c[i] * to.a;
        c[i] = if (a > 0) (x + (y - x) * p) / a else from.c[i] + (to.c[i] - from.c[i]) * p;
    }
    if (hue) |h| {
        const ends = space.fixHues(from.c[h], to.c[h], how);
        c[h] = ends[0] + (ends[1] - ends[0]) * p;
    }
    const rgb = space.toSrgb(in, c);
    return .{ .r = rgb[0], .g = rgb[1], .b = rgb[2], .a = a };
}

/// The paint's stops spread over 256 colours, mixed as `mixing` says.
pub fn fillRamp(ramp: *Ramp, stops: []const vector.Stop, mixing: Mixing) void {
    const linear = mixing.linear;
    var low: usize = 0;
    var low_offset = offsetOf(stops[0], 0);
    var high: usize = 0;
    var high_offset = low_offset;
    // The two stops of the stretch being mixed, in the space, taken
    // there once a stretch.
    var taken: ?[2]usize = null;
    var ends: [2]InSpace = undefined;
    for (ramp, 0..) |*entry, n| {
        const t = @as(f32, @floatFromInt(n)) / 255;
        while (high_offset < t and high + 1 < stops.len) {
            low = high;
            low_offset = high_offset;
            high += 1;
            high_offset = offsetOf(stops[high], high_offset);
        }
        var colour = if (t <= low_offset or high == low)
            stops[low].colour
        else if (t >= high_offset or high_offset == low_offset)
            stops[high].colour
        else if (mixing.space) |in| mixed: {
            if (taken == null or taken.?[0] != low or taken.?[1] != high) {
                ends = .{ InSpace.of(stops[low].colour, in), InSpace.of(stops[high].colour, in) };
                taken = .{ low, high };
            }
            break :mixed mixIn(in, mixing.hue, ends[0], ends[1], (t - low_offset) / (high_offset - low_offset));
        } else if (linear)
            mix(blend.linearColour(stops[low].colour), blend.linearColour(stops[high].colour), (t - low_offset) / (high_offset - low_offset))
        else
            mix(stops[low].colour, stops[high].colour, (t - low_offset) / (high_offset - low_offset));
        if (linear and t > low_offset and high != low and t < high_offset and high_offset != low_offset) colour = .{
            .r = blend.linearToSrgb(channel(colour.r)),
            .g = blend.linearToSrgb(channel(colour.g)),
            .b = blend.linearToSrgb(channel(colour.b)),
            .a = colour.a,
        };
        entry.* = .{
            .r = channel(colour.r) * 255,
            .g = channel(colour.g) * 255,
            .b = channel(colour.b) * 255,
            .a = channel(colour.a),
        };
    }
    // The last entry, where the line ends and past it, the last stop's
    // colour, of those at its offset too (since 1.10).
    const last = stops[stops.len - 1].colour;
    if (offsetOf(stops[stops.len - 1], 0) >= 1 and stops.len > 1) ramp[255] = .{
        .r = channel(last.r) * 255,
        .g = channel(last.g) * 255,
        .b = channel(last.b) * 255,
        .a = channel(last.a),
    };
}

fn offsetOf(stop: vector.Stop, before: f32) f32 {
    return @max(channel(stop.offset), before);
}

fn channel(v: f32) f32 {
    return if (v > 0) @min(v, 1) else 0;
}

test "a ramp mixed in a space: premultiplied, in Oklab and OkLCh, a grey taking the other's hue" {
    var ramp: Ramp = undefined;
    // Red to transparent: premultiplied, the red stays red as it fades;
    // as written it turns dark on the way.
    const fade = [_]vector.Stop{ .{ .offset = 0, .colour = red }, .{ .offset = 1, .colour = .{ .a = 0 } } };
    fillRamp(&ramp, &fade, .{ .space = vector.SPACE_SRGB });
    try testing.expectApproxEqAbs(@as(f32, 255), ramp[128].r, 0.5);
    try testing.expectApproxEqAbs(@as(f32, 0.498), ramp[128].a, 0.01);
    fillRamp(&ramp, &fade, .{});
    try testing.expectApproxEqAbs(@as(f32, 127.5), ramp[128].r, 1);

    // Red to blue in Oklab: half way is CSS's color-mix(in oklab, red,
    // blue), rgb(140.4, 83.4, 162.1) in sRGB.
    const two = [_]vector.Stop{ .{ .offset = 0, .colour = red }, .{ .offset = 1, .colour = blue } };
    var mid = mixIn(vector.SPACE_OKLAB, vector.HUE_SHORTER, InSpace.of(red, vector.SPACE_OKLAB), InSpace.of(blue, vector.SPACE_OKLAB), 0.5);
    try testing.expectApproxEqAbs(@as(f32, 140.4 / 255.0), mid.r, 0.004);
    try testing.expectApproxEqAbs(@as(f32, 83.4 / 255.0), mid.g, 0.004);
    try testing.expectApproxEqAbs(@as(f32, 162.1 / 255.0), mid.b, 0.004);
    fillRamp(&ramp, &two, .{ .space = vector.SPACE_OKLAB });
    try testing.expectEqual(@as(f32, 255), ramp[0].r);
    try testing.expectEqual(@as(f32, 255), ramp[255].b);

    // In OkLCh the shorter way from red (29 degrees) to blue (264) goes
    // down through magenta; the longer way up through green.
    const shorter = mixIn(vector.SPACE_OKLCH, vector.HUE_SHORTER, InSpace.of(red, vector.SPACE_OKLCH), InSpace.of(blue, vector.SPACE_OKLCH), 0.5);
    const longer = mixIn(vector.SPACE_OKLCH, vector.HUE_LONGER, InSpace.of(red, vector.SPACE_OKLCH), InSpace.of(blue, vector.SPACE_OKLCH), 0.5);
    try testing.expect(shorter.b > shorter.g and shorter.r > shorter.g);
    try testing.expect(longer.g > longer.b);

    // White to blue in OkLCh: white has no hue, so the way is blue's all
    // along - no other hue on it.
    const white = vector.Colour{ .r = 1, .g = 1, .b = 1 };
    mid = mixIn(vector.SPACE_OKLCH, vector.HUE_SHORTER, InSpace.of(white, vector.SPACE_OKLCH), InSpace.of(blue, vector.SPACE_OKLCH), 0.5);
    const hue_mid = space.fromSrgb(vector.SPACE_OKLCH, .{ @max(mid.r, 0), @max(mid.g, 0), @max(mid.b, 0) })[2];
    try testing.expectApproxEqAbs(space.fromSrgb(vector.SPACE_OKLCH, .{ 0, 0, 1 })[2], hue_mid, 3);

    // A space past the last is sRGB's; a paint without the flag mixes as
    // before.
    try testing.expectEqual(@as(?u32, vector.SPACE_SRGB), Mixing.of(&.{ .flags = vector.PAINTF_SPACE, .space = 99 }).space);
    try testing.expectEqual(Mixing{ .linear = true }, Mixing.of(&.{ .flags = vector.PAINTF_LINEARRGB, .space = vector.SPACE_OKLAB }));
}

fn mix(a: vector.Colour, b: vector.Colour, t: f32) vector.Colour {
    return .{
        .r = a.r + (b.r - a.r) * t,
        .g = a.g + (b.g - a.g) * t,
        .b = a.b + (b.b - a.b) * t,
        .a = a.a + (b.a - a.a) * t,
    };
}

/// Where a pixel is along a gradient.
pub const Sampler = struct {
    radial: bool,
    sweep: bool = false,
    spread: u32,
    /// Pixels into the gradient's units.
    inverse: Matrix,
    // A linear gradient: its start, its way, over its length squared.
    x1: f32 = 0,
    y1: f32 = 0,
    dx: f32 = 0,
    dy: f32 = 0,
    // A radial one: the focus circle, the way to the end circle and how
    // much the radius grows, and the equation's square term.
    fx: f32 = 0,
    fy: f32 = 0,
    fr: f32 = 0,
    cdx: f32 = 0,
    cdy: f32 = 0,
    dr: f32 = 0,
    a: f32 = 0,
    // A sweep: its centre is the focus; its start, and how far it goes.
    start: f32 = 0,
    turn: f32 = 0,
    /// The offsets where the colour jumps - two stops at one offset, or
    /// a stretch narrower than an entry of the ramp - (since 1.10): a
    /// pixel on one side of one takes its colour from that side's
    /// entries, as Skia, which mixes each pixel's colour exactly, has it
    /// - the ramp's nearest entry may be the other side's.
    jumps: [most_jumps]f32 = undefined,
    jump_count: u8 = 0,

    const most_jumps = 8;

    fn of(paint: *const vector.Paint, inverse: Matrix) Sampler {
        var s = Sampler{ .radial = paint.kind == vector.PAINT_RADIAL, .sweep = paint.kind == vector.PAINT_SWEEP, .spread = paint.spread, .inverse = inverse };
        if (paint.stops) |stops| {
            var before = offsetOf(stops[0], 0);
            for (1..paint.stop_count) |i| {
                const at = offsetOf(stops[i], before);
                if (at - before < 1.0 / 255.0 and at > 0 and s.jump_count < most_jumps) {
                    s.jumps[s.jump_count] = (at + before) / 2;
                    s.jump_count += 1;
                }
                before = at;
            }
        }
        if (s.sweep) {
            s.fx = paint.cx;
            s.fy = paint.cy;
            s.start = paint.start_angle;
            s.turn = paint.end_angle - paint.start_angle;
        } else if (!s.radial) {
            const dx = paint.x2 - paint.x1;
            const dy = paint.y2 - paint.y1;
            const length2 = dx * dx + dy * dy;
            s.x1 = paint.x1;
            s.y1 = paint.y1;
            s.dx = dx / length2;
            s.dy = dy / length2;
        } else {
            s.fx = paint.fx;
            s.fy = paint.fy;
            s.fr = @max(paint.fr, 0);
            s.cdx = paint.cx - paint.fx;
            s.cdy = paint.cy - paint.fy;
            s.dr = paint.r - s.fr;
            s.a = s.cdx * s.cdx + s.cdy * s.cdy - s.dr * s.dr;
        }
        return s;
    }

    /// The ramp's entry for the pixel at (x, y), its centre taken; null
    /// where the gradient paints nothing.
    pub fn index(s: *const Sampler, x: u32, y: u32) ?u8 {
        const p = s.inverse.apply(.{ .x = @as(f32, @floatFromInt(x)) + 0.5, .y = @as(f32, @floatFromInt(y)) + 0.5 });
        const t = (if (s.sweep) s.around(p.x, p.y) else if (s.radial) s.circle(p.x, p.y) else (p.x - s.x1) * s.dx + (p.y - s.y1) * s.dy) orelse return null;
        if (t != t) return null;
        const spread: f32 = switch (s.spread) {
            vector.SPREAD_REPEAT => t - @floor(t),
            vector.SPREAD_REFLECT => reflect: {
                const m = t - 2 * @floor(t / 2);
                break :reflect if (m > 1) 2 - m else m;
            },
            else => @min(@max(t, 0), 1),
        };
        var entry: u8 = @intFromFloat(@min(@max(spread * 255 + 0.5, 0), 255));
        // An entry across a jump from the pixel: the nearest on its side.
        // A padded line's end is the side before a jump there, past it
        // the side after: a pixel a float's rounding puts on the end
        // keeps the colour it comes to (a radius of `calc(infinity *
        // 1px)`, as Chrome 159 draws it).
        const pad = s.spread != vector.SPREAD_REPEAT and s.spread != vector.SPREAD_REFLECT;
        for (s.jumps[0..s.jump_count]) |jump| {
            const at = @as(f32, @floatFromInt(entry)) / 255;
            const before = spread < jump or (pad and jump >= 1 and t <= 1);
            if (!before and at < jump) {
                entry = @intFromFloat(@min(@floor(jump * 255) + 1, 255));
            } else if (before and at >= jump) {
                entry = @intFromFloat(@max(@ceil(jump * 255) - 1, 0));
            }
        }
        return entry;
    }

    /// How far round from the start to the end (x, y) is.
    fn around(s: *const Sampler, x: f32, y: f32) ?f32 {
        const angle = measure.angleOf(x - s.fx, y - s.fy);
        if (s.turn == 0) return if (angle < s.start) 0 else 1;
        return (angle - s.start) / s.turn;
    }

    /// The furthest circle through (x, y), as how far it is from the
    /// focus circle to the end one; null for none.
    fn circle(s: *const Sampler, x: f32, y: f32) ?f32 {
        const px = x - s.fx;
        const py = y - s.fy;
        const b = px * s.cdx + py * s.cdy + s.fr * s.dr;
        const c = px * px + py * py - s.fr * s.fr;
        if (@abs(s.a) < 1e-9) {
            // The focus circle the end one: the first stop inside it, the
            // last outside, as a band grown thin.
            if (b == 0) return if (s.cdx == 0 and s.cdy == 0 and s.dr == 0) (if (c <= 0) @as(f32, 0) else 1) else null;
            const t = c / (2 * b);
            return if (s.fr + t * s.dr >= 0) t else null;
        }
        const disc = b * b - s.a * c;
        if (disc < 0) return null;
        const root = @sqrt(disc);
        const t1 = (b + root) / s.a;
        const t2 = (b - root) / s.a;
        const high = @max(t1, t2);
        const low = @min(t1, t2);
        if (s.fr + high * s.dr >= 0) return high;
        if (s.fr + low * s.dr >= 0) return low;
        return null;
    }
};

// --- tests ---------------------------------------------------------------------

const testing = @import("std").testing;

const red = vector.Colour{ .r = 1 };
const blue = vector.Colour{ .b = 1 };

test "a ramp holds its ends past the first and last stops, and mixes between" {
    var ramp: Ramp = undefined;
    const stops = [_]vector.Stop{ .{ .offset = 0.25, .colour = red }, .{ .offset = 0.75, .colour = blue } };
    fillRamp(&ramp, &stops, .{});
    try testing.expectEqual(@as(f32, 255), ramp[0].r);
    try testing.expectEqual(@as(f32, 255), ramp[60].r);
    try testing.expectEqual(@as(f32, 255), ramp[255].b);
    try testing.expectApproxEqAbs(@as(f32, 127.5), ramp[128].r, 1.5);
    // A stop before the one before it is moved up to it: a step.
    const step = [_]vector.Stop{ .{ .offset = 0.5, .colour = red }, .{ .offset = 0.2, .colour = blue } };
    fillRamp(&ramp, &step, .{});
    try testing.expectEqual(@as(f32, 255), ramp[127].r);
    try testing.expectEqual(@as(f32, 255), ramp[128].b);
}

test "two stops at the end: the line's end and past it the last one's colour; a pixel short of a jump the colour before it" {
    var ramp: Ramp = undefined;
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = blue }, .{ .offset = 1, .colour = blue }, .{ .offset = 1, .colour = red } };
    fillRamp(&ramp, &stops, .{});
    try testing.expectEqual(@as(f32, 255), ramp[254].b);
    try testing.expectEqual(@as(f32, 255), ramp[255].r);
    try testing.expectEqual(@as(f32, 0), ramp[255].b);
    // Pixel 99's centre is at 0.995 of the line: before the jump, an
    // entry short of the last; pixel 100 past it.
    const paint = vector.Paint{ .kind = vector.PAINT_LINEAR, .x1 = 0, .y1 = 0, .x2 = 100, .y2 = 0, .stops = &stops, .stop_count = stops.len };
    const sampler = kindOf(&paint, .{}).gradient;
    try testing.expectEqual(@as(u8, 254), sampler.index(99, 0).?);
    try testing.expectEqual(@as(u8, 255), sampler.index(100, 0).?);
    // On the end itself: before the jump there.
    const ends = vector.Paint{ .kind = vector.PAINT_LINEAR, .x1 = 0, .y1 = 0, .x2 = 99.5, .y2 = 0, .stops = &stops, .stop_count = stops.len };
    try testing.expectEqual(@as(u8, 254), kindOf(&ends, .{}).gradient.index(99, 0).?);
}

test "a sweep: round from its start angle to its end, padded past them, none of no angle that does not pad" {
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = red }, .{ .offset = 1, .colour = blue } };
    var paint = vector.Paint{ .kind = vector.PAINT_SWEEP, .stops = &stops, .stop_count = 2, .cx = 5, .cy = 5 };
    var sampler = kindOf(&paint, .{}).gradient;
    // Pixel (5, 9)'s centre is 83 degrees round from x towards y.
    try testing.expectEqual(@as(u8, 59), sampler.index(5, 9).?);
    try testing.expectEqual(@as(u8, 122), sampler.index(1, 5).?);
    // A quarter turn from 90 degrees: before it the first stop, past it
    // the last.
    paint.start_angle = 90;
    paint.end_angle = 180;
    sampler = kindOf(&paint, .{}).gradient;
    try testing.expectEqual(@as(u8, 0), sampler.index(9, 6).?);
    try testing.expectEqual(@as(u8, 255), sampler.index(5, 1).?);
    try testing.expectEqual(@as(u8, 128), sampler.index(1, 8).?);
    // No angle: the first stop before it, the last from it on.
    paint.end_angle = 90;
    sampler = kindOf(&paint, .{}).gradient;
    try testing.expectEqual(@as(u8, 0), sampler.index(9, 6).?);
    try testing.expectEqual(@as(u8, 255), sampler.index(1, 6).?);
    paint.spread = vector.SPREAD_REPEAT;
    try testing.expect(kindOf(&paint, .{}) == .none);
}

test "linear and radial, padded, reflected and repeated" {
    const stops = [_]vector.Stop{ .{ .offset = 0, .colour = red }, .{ .offset = 1, .colour = blue } };
    var paint = vector.Paint{ .kind = vector.PAINT_LINEAR, .stops = &stops, .stop_count = 2, .x1 = 0, .x2 = 10 };
    var s = kindOf(&paint, .{}).gradient;
    // Pixel 0's centre is a twentieth of the way along.
    try testing.expectEqual(@as(u8, 13), s.index(0, 0).?);
    try testing.expectEqual(@as(u8, 255), s.index(15, 3).?);
    paint.spread = vector.SPREAD_REPEAT;
    s = kindOf(&paint, .{}).gradient;
    try testing.expectEqual(@as(u8, 13), s.index(10, 0).?);
    paint.spread = vector.SPREAD_REFLECT;
    s = kindOf(&paint, .{}).gradient;
    try testing.expectEqual(@as(u8, 242), s.index(10, 0).?);
    // Drawn twice the size: half as far along.
    paint.spread = vector.SPREAD_PAD;
    s = kindOf(&paint, Matrix.scale(2, 2)).gradient;
    try testing.expectEqual(@as(u8, 134), s.index(10, 0).?);

    const round = vector.Paint{ .kind = vector.PAINT_RADIAL, .stops = &stops, .stop_count = 2, .cx = 10, .cy = 10, .r = 10, .fx = 10, .fy = 10 };
    s = kindOf(&round, .{}).gradient;
    try testing.expectEqual(@as(u8, 18), s.index(10, 10).?);
    try testing.expectEqual(@as(u8, 141), s.index(15, 10).?);
    try testing.expectEqual(@as(u8, 255), s.index(25, 10).?);
    // The focus off the centre: offset 0 there.
    var focused = round;
    focused.fx = 5;
    s = kindOf(&focused, .{}).gradient;
    try testing.expectEqual(@as(u8, 14), s.index(5, 9).?);
    // A focus circle that is the end circle: the first stop inside, the
    // last outside.
    var even = round;
    even.fr = 10;
    s = kindOf(&even, .{}).gradient;
    try testing.expectEqual(@as(u8, 0), s.index(10, 10).?);
    try testing.expectEqual(@as(u8, 255), s.index(25, 10).?);
}

test "what SVG paints for stops of none, one, and a gradient of no length" {
    const one = [_]vector.Stop{.{ .offset = 0.5, .colour = red }};
    const two = [_]vector.Stop{ .{ .colour = red }, .{ .offset = 1, .colour = blue } };
    var paint = vector.Paint{ .kind = vector.PAINT_LINEAR, .stops = &one, .stop_count = 0 };
    try testing.expect(kindOf(&paint, .{}) == .none);
    paint.stop_count = 1;
    try testing.expectEqual(red, kindOf(&paint, .{}).solid);
    paint.stops = &two;
    paint.stop_count = 2;
    paint.x2 = 0;
    try testing.expectEqual(blue, kindOf(&paint, .{}).solid);
    // A matrix that flattens everything onto a line: nothing.
    paint.x2 = 1;
    try testing.expect(kindOf(&paint, Matrix.scale(1, 0)) == .none);
}
