// SPDX-License-Identifier: MPL-2.0
//! From clip space to a triangle ready for the tiles: clipping, the
//! viewport, the snap to subpixels, the facing, and the edges.
//!
//! A vertex comes in clip space - x, y, z and w after the transform -
//! with the values it carries beside, `count` of them. What is visible
//! has -w <= x, y <= w and 0 <= z <= w. A triangle wholly outside one of
//! those is dropped. One that crosses the near plane (z = 0) is cut
//! there: what is behind the eye would divide by a w of nothing or less.
//! The sides are not cut at the viewport but at a guard band far beyond
//! it, where the subpixel numbers would run out; between the two the
//! tiles clip by drawing only their own pixels.
//!
//! Positions are snapped to 1/256 of a pixel (Q16.8) before the edges
//! are made from them, so the edges are exact integers: two triangles
//! that share an edge share it to the bit, and the top-left rule gives
//! each pixel on it to exactly one of them.

const std = @import("std");
const bins = @import("bins.zig");
const Edge = bins.Edge;

/// How far from the viewport's middle, in pixels, the sides are cut.
/// The edges' numbers stay well inside 64 bits that way.
const guard_pixels: f32 = 16384;

/// The near plane's w, in place of 0: no vertex is projected with less.
pub const least_w: f32 = 1.0 / 65536.0;

/// How a viewport maps clip space onto the surface: the pixel x and y of
/// its top left and its size. x = -1 is its left, y = -1 its top; a
/// negative height turns it upside down.
pub const Viewport = struct {
    x: f32,
    y: f32,
    width: f32,
    height: f32,
};

/// Which way round a triangle on the surface is the front: its vertices
/// in this order as seen on the screen.
pub const Winding = enum { clockwise, counter_clockwise };

/// Which triangles are not drawn.
pub const Cull = enum { none, back, front };

/// A vertex in clip space and the values it carries.
pub fn ClipVertex(comptime count: usize) type {
    return struct {
        position: [4]f32,
        values: [count]f32,

        const Self = @This();

        /// Part of the way from `from` to `to`.
        fn between(from: Self, to: Self, t: f32) Self {
            var made: Self = undefined;
            for (&made.position, from.position, to.position) |*p, a, b| p.* = a + (b - a) * t;
            for (&made.values, from.values, to.values) |*v, a, b| v.* = a + (b - a) * t;
            return made;
        }
    };
}

/// The planes a triangle is cut by, as how far inside a vertex is: 0 or
/// more is in.
const ClipPlane = enum(u3) {
    near,
    /// What the near plane is for a draw that clamps its depth instead of
    /// cutting at it: far enough in front of the eye for the projection to
    /// hold, and nothing more (`cut`).
    ahead,
    left,
    right,
    top,
    bottom,

    fn distance(plane: ClipPlane, p: [4]f32, guard: Guard) f32 {
        return switch (plane) {
            .near => p[2],
            .ahead => p[3] - least_w,
            .left => p[0] - guard.left * p[3],
            .right => guard.right * p[3] - p[0],
            .top => p[1] - guard.top * p[3],
            .bottom => guard.bottom * p[3] - p[1],
        };
    }
};

/// The guard band in clip space: where x / w and y / w are cut.
pub const Guard = struct {
    left: f32,
    right: f32,
    top: f32,
    bottom: f32,

    pub fn of(viewport: Viewport) Guard {
        const half_width = @abs(viewport.width) / 2;
        const half_height = @abs(viewport.height) / 2;
        const across = guard_pixels / @max(half_width, 1);
        const down = guard_pixels / @max(half_height, 1);
        return .{ .left = -across, .right = across, .top = -down, .bottom = down };
    }
};

/// What a vertex is outside of: a bit for each side of the view and for
/// the near plane, and one for the guard band, which says it has to be
/// cut.
pub fn outcode(p: [4]f32, guard: Guard) u8 {
    var code: u8 = 0;
    if (p[0] < -p[3]) code |= 1;
    if (p[0] > p[3]) code |= 2;
    if (p[1] < -p[3]) code |= 4;
    if (p[1] > p[3]) code |= 8;
    if (p[2] < 0) code |= 16;
    if (p[2] > p[3]) code |= 32;
    if (p[3] < least_w or p[0] < guard.left * p[3] or p[0] > guard.right * p[3] or p[1] < guard.top * p[3] or p[1] > guard.bottom * p[3]) code |= 64;
    return code;
}

/// The bits of `outcode` that say a vertex has to be cut.
pub const must_cut: u8 = 16 | 64;

/// The same for a draw that clamps its depth: what lies past the near
/// plane is drawn, so only the guard band and a w too small make it cut.
pub const must_cut_clamped: u8 = 64;

/// The bits that, where all three vertices have one of them, say a
/// triangle is wholly outside and not drawn: the sides of the view and
/// the two depth planes, or the sides alone where the depth is clamped.
pub const outside_all: u8 = 63;
pub const outside_clamped: u8 = 15;

/// The most vertices a triangle cut by every plane can have.
pub const most_cut = 3 + 5;

/// A triangle cut by the near plane and the guard band: the polygon left,
/// its vertices into `out`, how many. Fewer than 3 is nothing left.
pub fn cut(comptime V: type, triangle: [3]V, guard: Guard, clamped: bool, out: *[most_cut]V) usize {
    var polygon: [most_cut]V = undefined;
    @memcpy(polygon[0..3], &triangle);
    var count: usize = 3;
    // A draw that clamps its depth is not cut at the near plane: it is cut
    // just in front of the eye instead, which is as far as the projection
    // holds, and each pixel's depth is held inside the viewport's range.
    const planes: [5]ClipPlane = if (clamped)
        .{ .ahead, .left, .right, .top, .bottom }
    else
        .{ .near, .left, .right, .top, .bottom };
    for (planes) |plane| {
        var kept: [most_cut]V = undefined;
        var made: usize = 0;
        for (0..count) |i| {
            const from = polygon[i];
            const to = polygon[(i + 1) % count];
            const d_from = plane.distance(from.position, guard);
            const d_to = plane.distance(to.position, guard);
            if (d_from >= 0) {
                kept[made] = from;
                made += 1;
            }
            if ((d_from >= 0) != (d_to >= 0)) {
                kept[made] = V.between(from, to, d_from / (d_from - d_to));
                made += 1;
            }
        }
        if (made < 3) return 0;
        polygon = kept;
        count = made;
    }
    @memcpy(out[0..count], polygon[0..count]);
    return count;
}

/// A vertex on the surface: its position in 1/256ths of a pixel, its
/// depth (z / w, 0 to 1) and 1 / w.
pub const Projected = struct {
    x: i64,
    y: i64,
    z: f32,
    inverse_w: f32,
};

pub fn project(p: [4]f32, viewport: Viewport) Projected {
    return projected(p, viewport, false);
}

/// The same with the depth left as it comes rather than held to 0 to 1:
/// what a draw that clamps its depth needs, so that the depth plane is
/// the triangle's own and each pixel's value is held where it is read
/// (`Depth.atFree`). A draw of its own, so that the draws that cut at the
/// near plane - every other one - project without a word of this.
pub fn projectFree(p: [4]f32, viewport: Viewport) Projected {
    return projected(p, viewport, true);
}

inline fn projected(p: [4]f32, viewport: Viewport, comptime free: bool) Projected {
    const inverse_w = 1 / @max(p[3], least_w);
    const x = viewport.x + (p[0] * inverse_w + 1) * viewport.width / 2;
    const y = viewport.y + (p[1] * inverse_w + 1) * viewport.height / 2;
    const z = p[2] * inverse_w;
    return .{
        .x = @intFromFloat(@round(x * 256)),
        .y = @intFromFloat(@round(y * 256)),
        .z = if (free) std.math.clamp(z, -4, 4) else std.math.clamp(z, 0, 1),
        .inverse_w = inverse_w,
    };
}

/// Where a pixel's samples are, x and y in 1/256ths of a pixel from its
/// centre: at one sample a pixel the centre, at four Vulkan's standard
/// positions - (0.375, 0.125), (0.875, 0.375), (0.125, 0.625) and
/// (0.625, 0.875) from the pixel's top left, llvmpipe's
/// `lp_sample_pos_4x` (lp_rast.c:63-66), in the fixed point it makes of
/// them (lp_setup.c:127-128). At four llvmpipe takes its edges at the
/// pixel's corner (lp_setup.c:632) and adds these; here they are taken
/// from the centre, where the edges are. (Since 1.102.)
pub fn sampleOffsets(comptime samples: u32) [samples][2]i64 {
    return switch (samples) {
        1 => .{.{ 0, 0 }},
        4 => .{ .{ -32, -96 }, .{ 96, -32 }, .{ -96, 32 }, .{ 32, 96 } },
        else => @compileError("a pixel has one sample or four"),
    };
}

/// A triangle on the surface, ready for its own values to be set up: its
/// edges, the pixels it can cover, twice its area in 1/65536ths of a
/// pixel, and the order of its vertices that makes the edges point in -
/// the second and third swapped from how they came, if `swapped`.
pub const Triangle = struct {
    edges: [3]Edge,
    /// The edges' `c` without the top-left rule's nudge: for the values
    /// set up over the triangle, which have to be exact at the vertices.
    exact_c: [3]i64,
    left: i32,
    top: i32,
    right: i32,
    bottom: i32,
    area: i64,
    swapped: bool,

    /// What goes with the vertices as they came - the vertices, their
    /// values - in the order of the edges.
    pub fn inOrder(made: *const Triangle, of: anytype) @TypeOf(of.*) {
        var ordered = of.*;
        if (made.swapped) std.mem.swap(@TypeOf(of[0]), &ordered[1], &ordered[2]);
        return ordered;
    }
};

/// What is left of the triangle `v` on the surface within `area` - its
/// edges, its pixels and its area - or null: nothing of it in the area,
/// no area at all, or facing the way that is culled. Made for each
/// pipeline's culling, in the pipeline's setup: once a triangle. Its
/// pixels are those that can have one of their `samples` inside
/// (`sampleOffsets`; since 1.102).
pub inline fn onSurface(v: [3]Projected, comptime cull: Cull, comptime front: Winding, area: [4]i32, comptime samples: u32) ?Triangle {
    var p = v;
    // Twice the area. Positive is clockwise on the surface, whose y runs
    // down.
    var twice = (p[1].x - p[0].x) * (p[2].y - p[0].y) - (p[1].y - p[0].y) * (p[2].x - p[0].x);
    if (twice == 0) return null;
    const clockwise = twice > 0;
    switch (cull) {
        .none => {},
        .back => if (clockwise != (front == .clockwise)) return null,
        .front => if (clockwise == (front == .clockwise)) return null,
    }
    const swapped = !clockwise;
    if (swapped) {
        std.mem.swap(Projected, &p[1], &p[2]);
        twice = -twice;
    }

    // The pixels whose samples' columns overlap the box's, and their rows
    // its rows, cut to the area: at one sample a pixel those whose centre
    // the box holds, at four those with a sample from 32 to 224 of a
    // pixel from its left and its top. `near` and `far` are a pixel's
    // first and last.
    const offsets = comptime sampleOffsets(samples);
    const near: i64, const far: i64 = comptime extent: {
        var least: i64 = 0;
        var most: i64 = 0;
        for (offsets) |offset| {
            least = @min(least, offset[0], offset[1]);
            most = @max(most, offset[0], offset[1]);
        }
        break :extent .{ 128 + least, 128 + most };
    };
    const min_x = @min(p[0].x, p[1].x, p[2].x);
    const max_x = @max(p[0].x, p[1].x, p[2].x);
    const min_y = @min(p[0].y, p[1].y, p[2].y);
    const max_y = @max(p[0].y, p[1].y, p[2].y);
    const left = @max(@divFloor(min_x - far + 255, 256), area[0]);
    const top = @max(@divFloor(min_y - far + 255, 256), area[1]);
    const right = @min(@divFloor(max_x - near, 256) + 1, area[2]);
    const bottom = @min(@divFloor(max_y - near, 256) + 1, area[3]);
    if (left >= right or top >= bottom) return null;

    var made = Triangle{
        .edges = undefined,
        .exact_c = undefined,
        .left = @intCast(left),
        .top = @intCast(top),
        .right = @intCast(right),
        .bottom = @intCast(bottom),
        .area = twice,
        .swapped = swapped,
    };
    for (0..3) |i| {
        // The edge opposite vertex i runs from the next vertex to the one
        // after.
        const from = p[(i + 1) % 3];
        const to = p[(i + 2) % 3];
        const dx = to.x - from.x;
        const dy = to.y - from.y;
        // At pixel (x, y) the centre is (256x + 128, 256y + 128).
        const c = dx * (128 - from.y) - dy * (128 - from.x);
        // Clockwise on a surface whose y runs down, a top edge runs right
        // and a left edge runs up: a pixel exactly on any other is the
        // neighbour's.
        const top_left = (dy == 0 and dx > 0) or dy < 0;
        made.edges[i] = .of(-256 * dy, 256 * dx, if (top_left) c else c - 1);
        made.exact_c[i] = c;
        // A sample's value is the centre's and what its offset adds,
        // exactly, so the rule above holds for each; the most a sample
        // adds is for binning (`Edge.inmost`).
        if (samples > 1) {
            var inmost: i64 = std.math.minInt(i64);
            for (offsets) |offset| inmost = @max(inmost, made.edges[i].offsetBy(offset));
            made.edges[i].inmost = inmost;
        }
    }
    return made;
}

/// A value over the triangle, as a plane: `at(x, y)` is the value at
/// pixel (x, y)'s centre, mixed from the vertices' as the triangle's
/// own barycentric weights say.
pub const Linear = struct {
    origin: f64,
    dx: f64,
    dy: f64,

    /// The plane through `values`, one a vertex in the order of the
    /// edges (`Triangle.inOrder`).
    pub fn of(made: *const Triangle, values: [3]f64) Linear {
        // The weight of vertex i is its opposite edge over the area.
        const per_area = 1 / @as(f64, @floatFromInt(made.area));
        var plane = Linear{ .origin = 0, .dx = 0, .dy = 0 };
        for (0..3) |i| {
            const value = values[i] * per_area;
            plane.origin += @as(f64, @floatFromInt(made.exact_c[i])) * value;
            plane.dx += @as(f64, @floatFromInt(made.edges[i].a)) * value;
            plane.dy += @as(f64, @floatFromInt(made.edges[i].b)) * value;
        }
        return plane;
    }

    pub inline fn at(plane: Linear, x: f64, y: f64) f64 {
        return plane.origin + plane.dx * x + plane.dy * y;
    }
};

/// A plane in f32 for the tiles, from the pixel at the top left of the
/// triangle's box: at pixel (x, y) it is `origin + dx * (x - left) + dy *
/// (y - top)`. Its numbers stay small there, where f32 holds them best.
pub const Plane = struct {
    origin: f32,
    dx: f32,
    dy: f32,

    pub fn of(linear: Linear, made: *const Triangle) Plane {
        return .{
            .origin = @floatCast(linear.at(@floatFromInt(made.left), @floatFromInt(made.top))),
            .dx = @floatCast(linear.dx),
            .dy = @floatCast(linear.dy),
        };
    }
};

/// A triangle's depth - z / w, 0 to 1 - as the whole units of the depth
/// buffer it is tested against, over the pixels: 0 to 65535 of a Z16 one,
/// and since 1.223 0 to 16777215 of a Z24 one (`units`), as llvmpipe
/// takes a fragment's z to its depth format's own width before it tests
/// it (`lp_build_depth_stencil_test`, src/gallium/drivers/llvmpipe/
/// lp_bld_depth.c:1067-1095). Kept as a plane in whole units, half a unit
/// up so that cutting off the fraction rounds, and worked out once a run
/// (`at`); along the run it goes up by `step`, in 1/2^24ths of a unit.
///
/// The plane is in f64: at a pixel inside the triangle it mixes the
/// vertices' depths with weights from 0 to 1, so it is between them and
/// in the buffer's range, to far less than a unit. `step` is the change
/// from a pixel to the next, as large as it can be between two pixels
/// inside: a triangle that changes faster has one pixel a row at most, and
/// never steps.
/// What a triangle adds to its depth before it is tested and written:
/// `constant` of the smallest difference the depth holds - one unit, of
/// 65535 or of 16777215, as llvmpipe's is 1 / (2^bits - 1) of the
/// format's own bits (`util_get_depth_format_mrd`,
/// src/util/format/u_format.c:387-412) - and `slope` of its steepest
/// slope, held inside `clamp` of the
/// whole range where that is not 0 (a positive one the most it may be
/// moved, a negative one the least). Vulkan's depth bias, in its terms.
pub const Bias = struct {
    constant: f32 = 0,
    clamp: f32 = 0,
    slope: f32 = 0,
};

pub const Depth = struct {
    plane: Linear,
    step: i64,
    /// The whole units the buffer holds, the most of them: `units16` or
    /// `units24` (since 1.223). At 24 bits a depth in 1/2^24ths of a unit
    /// is under 2^49 even held four times the range wide (`atFree`), and
    /// stepped along a row of a tile it stays far inside 64 bits.
    units: f64 = units16,

    /// 1/2^24ths of a unit.
    pub const fraction = 24;
    pub const units16: f64 = 65535;
    pub const units24: f64 = 16777215;

    /// The units of a buffer of `bits` bits of depth: 16 or 24.
    pub fn unitsOf(bits: u32) f64 {
        return if (bits == 24) units24 else units16;
    }

    /// The depth of `made`, whose vertices are `vertices` as they came,
    /// in a buffer of `units`.
    pub fn of(made: *const Triangle, vertices: *const [3]Projected, units: f64) Depth {
        var values: [3]f64 = undefined;
        for (&values, made.inOrder(vertices)) |*value, vertex| value.* = vertex.z * units;
        var plane = Linear.of(made, values);
        plane.origin += 0.5;
        const most_step = units * (1 << fraction);
        return .{
            .plane = plane,
            .step = @intFromFloat(std.math.clamp(plane.dx * (1 << fraction), -most_step, most_step)),
            .units = units,
        };
    }

    /// The same moved by `bias`: the depth plane's steepest slope is its
    /// larger step, and one unit is the smallest difference the depth
    /// holds, so the whole of the bias is an offset on the plane and
    /// nothing a pixel costs. `at` holds what comes of it inside the
    /// range, as it does any other depth.
    pub fn biased(depth: Depth, bias: Bias) Depth {
        const steepest = @max(@abs(depth.plane.dx), @abs(depth.plane.dy));
        var offset = steepest * bias.slope + @as(f64, bias.constant);
        const limit = @as(f64, bias.clamp) * depth.units;
        if (bias.clamp > 0) offset = @min(offset, limit) else if (bias.clamp < 0) offset = @max(offset, limit);
        var made = depth;
        made.plane.origin += offset;
        return made;
    }

    /// At pixel (x, y)'s centre, in 1/2^24ths of a unit: its whole units,
    /// `>> fraction`, are 0 to `units`.
    pub inline fn at(depth: Depth, x: u32, y: u32) i64 {
        const value = depth.plane.at(@floatFromInt(x), @floatFromInt(y));
        return @intFromFloat(std.math.clamp(value, 0, depth.units + 0.5) * (1 << fraction));
    }

    /// The same without holding it inside the depth's range: what a draw
    /// that clamps its depth walks, each pixel's own value held inside the
    /// viewport's range instead, where it is read. Held wide enough for the
    /// walk's fixed point to stay well inside 64 bits.
    pub inline fn atFree(depth: Depth, x: u32, y: u32) i64 {
        const value = depth.plane.at(@floatFromInt(x), @floatFromInt(y));
        return @intFromFloat(std.math.clamp(value, -4 * depth.units, 4 * depth.units) * (1 << fraction));
    }

    /// At the sample of pixel (x, y) `offset` from its centre, in
    /// 1/256ths of a pixel (`sampleOffsets`), held as `at` holds a
    /// centre's: the plane at the sample's own place, as llvmpipe
    /// interpolates the depth at each sample to test it
    /// (lp_state_fs.c:946-956). (Since 1.105.)
    pub inline fn atSample(depth: Depth, x: u32, y: u32, offset: [2]i64) i64 {
        const value = depth.plane.at(placeOf(x, offset[0]), placeOf(y, offset[1]));
        return @intFromFloat(std.math.clamp(value, 0, depth.units + 0.5) * (1 << fraction));
    }

    /// The same held as `atFree` holds a centre's. (Since 1.105.)
    pub inline fn atSampleFree(depth: Depth, x: u32, y: u32, offset: [2]i64) i64 {
        const value = depth.plane.at(placeOf(x, offset[0]), placeOf(y, offset[1]));
        return @intFromFloat(std.math.clamp(value, -4 * depth.units, 4 * depth.units) * (1 << fraction));
    }
};

/// A pixel's column or row, and a sample's offset from its centre along
/// it in 1/256ths of a pixel: where the sample is, in pixels.
inline fn placeOf(at: u32, offset: i64) f64 {
    return @as(f64, @floatFromInt(at)) + @as(f64, @floatFromInt(offset)) / 256;
}
