// SPDX-License-Identifier: MIT
//! Images as paint: where in the image each pixel is, and its colour
//! there. Since 1.4.
//!
//! A pixel's centre is taken back through the drawing's matrix and the
//! paint's own into the image's units, a pixel of it each, and the
//! colour read there between the four pixels round it (bilinear), each
//! premultiplied first so that a clear pixel's colour does not bleed
//! into its neighbours. A pixel that covers more than one of the image's
//! - an image drawn smaller than it is - is the mean of a grid of such
//! reads across it, as many as it covers each way up to `max_taps`, so
//! a large image drawn small is not a scatter of its pixels. Past the
//! image's edges the spread pads with its edge pixels, repeats it or
//! reflects it. A paint that asks for it (`PAINTF_NEAREST`, since 1.5)
//! is read at the one pixel the centre falls in, as it is, and so is
//! one only moved, neither scaled nor turned (since 1.5): a fraction of
//! a pixel's move does not blur it.
//!
//! **With depth** (`PAINTF_PROJECTIVE`, since 1.7) the image is placed by
//! the paint's projective transform: a pixel's centre is taken back
//! through the drawing's matrix and that transform's inverse to (U, V,
//! W), and read at (U / W, V / W) - where the image's pixel lies seen in
//! depth, not where a flat mapping of the path's corners would put it.
//! Where W is 0 or less the centre looks past the plane's horizon,
//! behind the eye, and nothing is painted. How many reads a pixel takes
//! is asked of each pixel, as the image is read smaller where it is
//! farther off: the derivative of (U / W, V / W) along the canvas's x
//! and y says how many of the image's pixels a step across and down
//! spans there, and that less `deep_slack`, rounded up, is how many
//! reads are taken each way, `max_taps` at most, each taken back
//! exactly - many across where a plane turned about the y axis is
//! foreshortened, one where it is near. A read past the horizon counts
//! as clear. A transform with no depth (its bottom row 0, 0, W) is the
//! matrix it is, drawn by the flat path above pixel for pixel; one whose
//! W is 0 or less there is behind the eye everywhere, and paints
//! nothing.

const sdk = @import("sdk");
const vector = sdk.vector;
const Matrix = vector.Matrix;
const Pen = sdk.graphics.Pen;

/// The most reads a pixel takes each way.
pub const max_taps = 8;

/// How much more than one of the image's pixels one of the canvas's may
/// span, placed with depth, and still be read once each way: a bilinear
/// read spans that much itself. A plane turned a little is then read as
/// cheaply and as sharply as one not turned, and one turned far takes
/// reads where it is foreshortened - on the host, 512 by 512 pixels
/// turned 60 degrees about the y axis in 9.6 ms where reading each pixel
/// once took 4.2 and rounding up the whole span, as a flat image is
/// read, 16.4, its error against a fine supersampling where a pixel
/// spans two to five of the image's 4 to 6 levels in 255 against once's
/// 18 to 20 and the whole span's 2.
pub const deep_slack: f32 = 0.25;

/// A colour read from an image: red, green and blue 0 to 255 times its
/// alpha, and its alpha 0 to 1.
pub const Read = struct { r: f32, g: f32, b: f32, a: f32 };

pub const Sampler = struct {
    pixels: [*]const Pen,
    width: u32,
    height: u32,
    /// Pens from one row to the next.
    stride: u32,
    spread: u32,
    /// Pixels into the image's units.
    inverse: Matrix,
    /// Reads a pixel takes across and down.
    taps_x: u32,
    taps_y: u32,
    /// The pixel the centre falls in, rather than between four.
    nearest: bool = false,

    /// Pixels into the image's units with depth (`PAINTF_PROJECTIVE`,
    /// since 1.7), row by row as `vector.Projective`; null for an image
    /// placed flat, by `inverse`.
    depth: ?[9]f32 = null,

    /// The sampler for `paint` drawn through `matrix`; null for an image
    /// of no pixels, a matrix that flattens it, or one placed with depth
    /// wholly behind the eye.
    pub fn of(paint: *const vector.Paint, matrix: Matrix) ?Sampler {
        const pixels = paint.image orelse return null;
        if (paint.image_width == 0 or paint.image_height == 0) return null;
        if (paint.image_bytes_per_row < paint.image_width * 4) return null;
        // `Paint.projective` is read under its flag alone: a paint of 1.6
        // ends before it.
        if (paint.flags & vector.PAINTF_PROJECTIVE == 0) return flat(paint, pixels, matrix.then(paint.matrix));
        const h = paint.projective.m;
        if (h[6] == 0 and h[7] == 0) {
            // No depth: a matrix, its W the same everywhere - behind the
            // eye, or the matrix divided by it.
            if (!(h[8] > 0)) return null;
            const w = h[8];
            return flat(paint, pixels, matrix.then(.{ .a = h[0] / w, .b = h[3] / w, .c = h[1] / w, .d = h[4] / w, .e = h[2] / w, .f = h[5] / w }));
        }
        const inverse = vector.Projective.fromMatrix(matrix).then(paint.projective).invert() orelse return null;
        return .{
            .pixels = pixels,
            .width = paint.image_width,
            .height = paint.image_height,
            .stride = paint.image_bytes_per_row / 4,
            .spread = paint.spread,
            .inverse = .{},
            .taps_x = 1,
            .taps_y = 1,
            .nearest = paint.flags & vector.PAINTF_NEAREST != 0,
            .depth = inverse.m,
        };
    }

    /// The sampler for `paint`'s pixels placed on the canvas by `place`,
    /// the image's units to pixels.
    fn flat(paint: *const vector.Paint, pixels: [*]const Pen, place: Matrix) ?Sampler {
        const inverse = place.invert() orelse return null;
        // How many of the image's pixels one of the canvas's spans, each
        // way: the inverse's columns' lengths.
        const across = @sqrt(inverse.a * inverse.a + inverse.b * inverse.b);
        const down = @sqrt(inverse.c * inverse.c + inverse.d * inverse.d);
        return .{
            .pixels = pixels,
            .width = paint.image_width,
            .height = paint.image_height,
            .stride = paint.image_bytes_per_row / 4,
            .spread = paint.spread,
            .inverse = inverse,
            .taps_x = taps(across),
            .taps_y = taps(down),
            .nearest = paint.flags & vector.PAINTF_NEAREST != 0 or unscaled(inverse),
        };
    }

    /// Whether a matrix only moves: an image drawn so has a pixel for
    /// each of the canvas's, and is read at the one each centre falls
    /// in - a fraction of a pixel's move would only blur it.
    fn unscaled(matrix: Matrix) bool {
        const near = 1.0 / 4096.0;
        return @abs(matrix.a - 1) < near and @abs(matrix.d - 1) < near and @abs(matrix.b) < near and @abs(matrix.c) < near;
    }

    fn taps(span: f32) u32 {
        if (!(span > 1)) return 1;
        return @intFromFloat(@min(@ceil(span), max_taps));
    }

    /// The colour at the pixel (x, y), its centre taken; null where it is
    /// clear.
    pub fn sample(s: *const Sampler, x: u32, y: u32) ?Read {
        const cx = @as(f32, @floatFromInt(x)) + 0.5;
        const cy = @as(f32, @floatFromInt(y)) + 0.5;
        if (s.depth) |*m| return s.deep(m, cx, cy);
        if (s.nearest) {
            const p = s.inverse.apply(.{ .x = cx, .y = cy });
            return s.nearestAt(p.x, p.y);
        }
        var sum = Read{ .r = 0, .g = 0, .b = 0, .a = 0 };
        const nx: f32 = @floatFromInt(s.taps_x);
        const ny: f32 = @floatFromInt(s.taps_y);
        var j: u32 = 0;
        while (j < s.taps_y) : (j += 1) {
            const oy = (@as(f32, @floatFromInt(j)) + 0.5) / ny - 0.5;
            var i: u32 = 0;
            while (i < s.taps_x) : (i += 1) {
                const ox = (@as(f32, @floatFromInt(i)) + 0.5) / nx - 0.5;
                const p = s.inverse.apply(.{ .x = cx + ox, .y = cy + oy });
                const one = s.bilinear(p.x, p.y) orelse continue;
                sum.r += one.r;
                sum.g += one.g;
                sum.b += one.b;
                sum.a += one.a;
            }
        }
        const k = 1 / (nx * ny);
        if (sum.a * k < 1.0 / 512.0) return null;
        return .{ .r = sum.r * k, .g = sum.g * k, .b = sum.b * k, .a = sum.a * k };
    }

    /// The pixel (u, v) in the image's units falls in, as it is; null
    /// where it is clear.
    inline fn nearestAt(s: *const Sampler, u: f32, v: f32) ?Read {
        if (u != u or v != v) return null;
        const limit: f32 = 1 << 24;
        // A centre on the edge between two pixels is the second's,
        // though rounding put it a hair short.
        const hair = 1.0 / 256.0;
        const ix: i32 = @intFromFloat(@floor(@min(@max(u + hair, -limit), limit)));
        const iy: i32 = @intFromFloat(@floor(@min(@max(v + hair, -limit), limit)));
        const one = s.texel(s.wrap(ix, s.width), s.wrap(iy, s.height));
        if (one.a < 1.0 / 512.0) return null;
        return one;
    }

    /// The colour at the pixel whose centre is (cx, cy), the image placed
    /// with depth by `m`, the canvas's pixels into its units; null where
    /// it is clear or behind the eye.
    noinline fn deep(s: *const Sampler, m: *const [9]f32, cx: f32, cy: f32) ?Read {
        const w = m[6] * cx + m[7] * cy + m[8];
        if (!(w > 0)) return null;
        const k = 1 / w;
        const u = (m[0] * cx + m[1] * cy + m[2]) * k;
        const v = (m[3] * cx + m[4] * cy + m[5]) * k;
        if (s.nearest) return s.nearestAt(u, v);
        // How far in the image a step across the canvas and one down go
        // from here: the derivative of (U / W, V / W).
        const ux = (m[0] - u * m[6]) * k;
        const vx = (m[3] - v * m[6]) * k;
        const uy = (m[1] - u * m[7]) * k;
        const vy = (m[4] - v * m[7]) * k;
        const taps_x = taps(@sqrt(ux * ux + vx * vx) - deep_slack);
        const taps_y = taps(@sqrt(uy * uy + vy * vy) - deep_slack);
        if (taps_x == 1 and taps_y == 1) {
            const one = s.bilinear(u, v) orelse return null;
            if (one.a < 1.0 / 512.0) return null;
            return one;
        }
        var sum = Read{ .r = 0, .g = 0, .b = 0, .a = 0 };
        const nx: f32 = @floatFromInt(taps_x);
        const ny: f32 = @floatFromInt(taps_y);
        var j: u32 = 0;
        while (j < taps_y) : (j += 1) {
            const py = cy + ((@as(f32, @floatFromInt(j)) + 0.5) / ny - 0.5);
            var i: u32 = 0;
            while (i < taps_x) : (i += 1) {
                const px = cx + ((@as(f32, @floatFromInt(i)) + 0.5) / nx - 0.5);
                // Each read taken back exactly; one past the horizon
                // counts as clear.
                const tw = m[6] * px + m[7] * py + m[8];
                if (!(tw > 0)) continue;
                const tk = 1 / tw;
                const one = s.bilinear((m[0] * px + m[1] * py + m[2]) * tk, (m[3] * px + m[4] * py + m[5]) * tk) orelse continue;
                sum.r += one.r;
                sum.g += one.g;
                sum.b += one.b;
                sum.a += one.a;
            }
        }
        const mean = 1 / (nx * ny);
        if (sum.a * mean < 1.0 / 512.0) return null;
        return .{ .r = sum.r * mean, .g = sum.g * mean, .b = sum.b * mean, .a = sum.a * mean };
    }

    /// The image read at (u, v) in its units, between the four pixels
    /// whose centres are round it.
    inline fn bilinear(s: *const Sampler, u: f32, v: f32) ?Read {
        if (u != u or v != v) return null;
        const fu = u - 0.5;
        const fv = v - 0.5;
        // Far outside and padded, it is the edge; held in range for the
        // conversion either way.
        const limit: f32 = 1 << 24;
        const iu_f = @floor(@min(@max(fu, -limit), limit));
        const iv_f = @floor(@min(@max(fv, -limit), limit));
        const tu = fu - iu_f;
        const tv = fv - iv_f;
        const iu: i32 = @intFromFloat(iu_f);
        const iv: i32 = @intFromFloat(iv_f);
        const x0 = s.wrap(iu, s.width);
        const x1 = s.wrap(iu + 1, s.width);
        const y0 = s.wrap(iv, s.height);
        const y1 = s.wrap(iv + 1, s.height);
        const p00 = s.texel(x0, y0);
        const p10 = s.texel(x1, y0);
        const p01 = s.texel(x0, y1);
        const p11 = s.texel(x1, y1);
        const w00 = (1 - tu) * (1 - tv);
        const w10 = tu * (1 - tv);
        const w01 = (1 - tu) * tv;
        const w11 = tu * tv;
        return .{
            .r = p00.r * w00 + p10.r * w10 + p01.r * w01 + p11.r * w11,
            .g = p00.g * w00 + p10.g * w10 + p01.g * w01 + p11.g * w11,
            .b = p00.b * w00 + p10.b * w10 + p01.b * w01 + p11.b * w11,
            .a = p00.a * w00 + p10.a * w10 + p01.a * w01 + p11.a * w11,
        };
    }

    /// A column or row past the image's edge brought back into it.
    fn wrap(s: *const Sampler, i: i32, n: u32) u32 {
        const size: i32 = @intCast(n);
        return @intCast(switch (s.spread) {
            vector.SPREAD_REPEAT => @mod(i, size),
            vector.SPREAD_REFLECT => reflect: {
                const m = @mod(i, 2 * size);
                break :reflect if (m >= size) 2 * size - 1 - m else m;
            },
            else => @min(@max(i, 0), size - 1),
        });
    }

    fn texel(s: *const Sampler, x: u32, y: u32) Read {
        const pen = s.pixels[@as(usize, y) * s.stride + x];
        const a = @as(f32, @floatFromInt(pen >> 24)) / 255;
        return .{
            .r = @as(f32, @floatFromInt((pen >> 16) & 0xFF)) * a,
            .g = @as(f32, @floatFromInt((pen >> 8) & 0xFF)) * a,
            .b = @as(f32, @floatFromInt(pen & 0xFF)) * a,
            .a = a,
        };
    }
};

// --- tests ---------------------------------------------------------------------

const testing = @import("std").testing;

test "an image read at its pixels' centres, between them, past its edges, and drawn smaller" {
    // Two by two: red, green / blue, clear.
    const pens = [_]Pen{ 0xFFFF0000, 0xFF00FF00, 0xFF0000FF, 0x00FFFFFF };
    var paint = vector.Paint{ .kind = vector.PAINT_IMAGE, .image = &pens, .image_width = 2, .image_height = 2, .image_bytes_per_row = 8 };
    var s = Sampler.of(&paint, .{}).?;
    try testing.expectEqual(@as(u32, 1), s.taps_x);
    // At its own size, moved half a pixel: each pixel one of the
    // image's, not a mix of two.
    try testing.expect(s.nearest);
    const moved = Sampler.of(&paint, Matrix.translate(0.5, 0)).?;
    try testing.expectApproxEqAbs(@as(f32, 255), moved.sample(0, 0).?.r, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 255), moved.sample(1, 0).?.g, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 0), moved.sample(1, 0).?.r, 0.01);
    s.nearest = false;
    const red = s.sample(0, 0).?;
    try testing.expectApproxEqAbs(@as(f32, 255), red.r, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 1), red.a, 0.01);
    // The clear one is clear: its white does not count.
    try testing.expect(s.sample(1, 1) == null);
    // Halfway between red and green: half of each, and whole.
    const mid = s.bilinear(1, 0.5).?;
    try testing.expectApproxEqAbs(@as(f32, 127.5), mid.r, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 127.5), mid.g, 0.01);
    // Halfway between green and the clear one: green, half covered.
    const fading = s.bilinear(1.5, 1).?;
    try testing.expectApproxEqAbs(@as(f32, 0.5), fading.a, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 127.5), fading.g, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 0), fading.r, 0.01);
    // Padded: far to the left of red is red; repeated: two to the right
    // of red is red again; reflected: just left of it is red too.
    try testing.expectApproxEqAbs(@as(f32, 255), s.bilinear(-40, 0.5).?.r, 0.01);
    paint.spread = vector.SPREAD_REPEAT;
    s = Sampler.of(&paint, .{}).?;
    try testing.expectApproxEqAbs(@as(f32, 255), s.bilinear(2.5, 0.5).?.r, 0.01);
    paint.spread = vector.SPREAD_REFLECT;
    s = Sampler.of(&paint, .{}).?;
    try testing.expectEqual(@as(u32, 0), s.wrap(-1, 2));
    try testing.expectEqual(@as(u32, 1), s.wrap(2, 2));
    // Drawn at half its size: one pixel takes two reads each way, the
    // mean of the four - three colours over four, a quarter clear.
    paint.spread = vector.SPREAD_PAD;
    s = Sampler.of(&paint, Matrix.scale(0.5, 0.5)).?;
    try testing.expectEqual(@as(u32, 2), s.taps_y);
    const all = s.sample(0, 0).?;
    try testing.expectApproxEqAbs(@as(f32, 0.75), all.a, 0.01);
    try testing.expectApproxEqAbs(@as(f32, 63.75), all.b, 0.01);
    // No pixels, or a matrix that flattens it: nothing.
    paint.image_width = 0;
    try testing.expect(Sampler.of(&paint, .{}) == null);
}

test "an image placed with depth: read where it is seen, grey where it is far off, nothing behind the eye" {
    // Eight columns, black and white by turns, repeated: the image's x is
    // seen at x / (1 + x / 8), farther off the further right, its horizon
    // at the canvas's x 8.
    var pens: [8]Pen = undefined;
    for (&pens, 0..) |*pen, i| pen.* = if (i % 2 == 0) 0xFF000000 else 0xFFFFFFFF;
    var paint = vector.Paint{
        .kind = vector.PAINT_IMAGE,
        .image = &pens,
        .image_width = 8,
        .image_height = 1,
        .image_bytes_per_row = 32,
        .spread = vector.SPREAD_REPEAT,
        .flags = vector.PAINTF_PROJECTIVE,
        .projective = .{ .m = .{ 1, 0, 0, 0, 1, 0, 0.125, 0, 1 } },
    };
    const s = Sampler.of(&paint, .{}).?;
    try testing.expect(s.depth != null);
    // The first pixel's centre lands at 0.5 / (1 - 0.5 / 8), a little
    // right of the first column's: read once, a little white in it.
    const near = s.sample(0, 0).?;
    try testing.expectApproxEqAbs(@as(f32, 255 * (0.5 / 0.9375 - 0.5)), near.r, 0.05);
    // Farther off, a pixel spans 1 / W² columns - two to 256 - and is
    // their mean, grey; one read at its centre is near black or white.
    var x: u32 = 2;
    while (x < 8) : (x += 1) {
        const far = s.sample(x, 0).?;
        try testing.expect(far.r > 87 and far.r < 168);
    }
    const w: f32 = 1 - 5.5 / 8.0;
    try testing.expect(s.bilinear(5.5 / w, 0.5 / w).?.r > 200);
    // Past the horizon, behind the eye: nothing, though the image repeats.
    try testing.expect(s.sample(8, 0) == null);
    try testing.expect(s.sample(30, 3) == null);
    // Nearest: the one column the centre falls in.
    paint.flags |= vector.PAINTF_NEAREST;
    const pixelated = Sampler.of(&paint, .{}).?;
    try testing.expectEqual(@as(f32, 0), pixelated.sample(0, 0).?.r);
    try testing.expectEqual(@as(f32, 255), pixelated.sample(1, 0).?.r);
    // No depth: the matrix it is, sampled flat; W of 0 or less
    // everywhere: nothing.
    paint.flags = vector.PAINTF_PROJECTIVE;
    paint.projective = .{ .m = .{ 4, 0, 2, 0, 4, 0, 0, 0, 2 } };
    const flat_one = Sampler.of(&paint, .{}).?;
    try testing.expect(flat_one.depth == null);
    try testing.expectEqual(@as(f32, 0.5), flat_one.inverse.a);
    try testing.expectEqual(@as(f32, -0.5), flat_one.inverse.e);
    paint.projective.m[8] = 0;
    try testing.expect(Sampler.of(&paint, .{}) == null);
    paint.projective.m[8] = -1;
    try testing.expect(Sampler.of(&paint, .{}) == null);
}
