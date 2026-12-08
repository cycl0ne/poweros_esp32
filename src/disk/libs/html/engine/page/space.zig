// SPDX-License-Identifier: MIT
//! The third dimension (CSS Transforms 2, the plan's row 16, E14): a
//! box's transform as a 4 by 4 matrix, the plane it is drawn on seen
//! through one - cut where it would be behind the eye -, and the planes
//! of a 3D rendering context put in order, back to front, split where
//! they cross, as browsers do.
//!
//! **The matrices** are CSS's (`Mat4`): column by column as `matrix3d()`
//! writes them, a point (x, y, z, 1) taken to (X, Y, Z, W) and seen at
//! (X/W, Y/W), its depth Z/W - towards the eye larger, y down the page
//! as the page's. `rotate3d()` is CSS Transforms 2's formula, and
//! `perspective()` puts the eye `d` pixels in front of the plane, a
//! depth under a pixel taken as one.
//!
//! **A box's plane** is z = 0 in its own units, so a matrix takes it as
//! a 3 by 3 one does (`flat`): the rows and columns of x, y and W. A
//! point with W at or under `near` is behind the eye and seen nowhere:
//! the box's rectangle is cut there first (`seen`), and what is left is
//! the polygon drawn - vector.library's `PAINTF_PROJECTIVE` paints the
//! box's layer into it. A box is turned away where its plane's normal
//! points from the eye (`backFacing`, as Blink tells it: the 3 by 3
//! part's determinant and the whole one's of other signs).
//!
//! **Planes in order** (`order`): the planes of a 3D rendering context
//! as they are seen - the points (X/W, Y/W, Z/W), in which a plane stays
//! a plane and the eye is far off along z - put in a tree that splits
//! space by each plane in turn (a BSP tree, as Blink's compositor builds
//! one), a plane that crosses another cut in two along it; read from the
//! back to the front as the eye sees them. Planes in the same plane keep
//! the order they are given in, the page's.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Error = memory_mod.Error;

/// W at or under this is behind the eye - or so near it that what is
/// there is seen as large as nothing on a page can be.
pub const near: f64 = 1.0 / 1024.0;

/// How far from the page a point seen is taken to be at most, in pixels
/// either way: a point just in front of the eye is seen far out, and the
/// polygon drawn holds what vector.library's numbers do.
pub const far: f64 = 1 << 22;

/// A 4 by 4 transform, column by column: `m[column * 4 + row]`.
pub const Mat4 = struct {
    m: [16]f64 = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 },

    pub const identity = Mat4{};

    pub fn at(a: Mat4, row: usize, column: usize) f64 {
        return a.m[column * 4 + row];
    }

    /// `a` after `b`: b is applied first, as `vector.Matrix.then`.
    pub fn then(a: Mat4, b: Mat4) Mat4 {
        var out: Mat4 = undefined;
        for (0..4) |c| for (0..4) |r| {
            var s: f64 = 0;
            for (0..4) |k| s += a.m[k * 4 + r] * b.m[c * 4 + k];
            out.m[c * 4 + r] = s;
        };
        return out;
    }

    pub fn translate(x: f64, y: f64, z: f64) Mat4 {
        var out = Mat4{};
        out.m[12] = x;
        out.m[13] = y;
        out.m[14] = z;
        return out;
    }

    pub fn scale(x: f64, y: f64, z: f64) Mat4 {
        var out = Mat4{};
        out.m[0] = x;
        out.m[5] = y;
        out.m[10] = z;
        return out;
    }

    /// `rotate3d(x, y, z, angle)`: clockwise about the axis as it points
    /// at the eye; none about an axis of no length.
    pub fn rotate(x: f64, y: f64, z: f64, degrees: f64) Mat4 {
        const length = @sqrt(x * x + y * y + z * z);
        if (!(length > 0) or !std.math.isFinite(length)) return .{};
        const ux = x / length;
        const uy = y / length;
        const uz = z / length;
        const half = degrees * std.math.pi / 360;
        const sc = @sin(half) * @cos(half);
        const sq = @sin(half) * @sin(half);
        return .{ .m = .{
            1 - 2 * (uy * uy + uz * uz) * sq, 2 * (ux * uy * sq + uz * sc),     2 * (ux * uz * sq - uy * sc),     0,
            2 * (ux * uy * sq - uz * sc),     1 - 2 * (ux * ux + uz * uz) * sq, 2 * (uy * uz * sq + ux * sc),     0,
            2 * (ux * uz * sq + uy * sc),     2 * (uy * uz * sq - ux * sc),     1 - 2 * (ux * ux + uy * uy) * sq, 0,
            0,                                0,                                0,                                1,
        } };
    }

    /// `skew(ax, ay)`, in degrees.
    pub fn skew(ax: f64, ay: f64) Mat4 {
        var out = Mat4{};
        out.m[1] = @tan(ay * std.math.pi / 180);
        out.m[4] = @tan(ax * std.math.pi / 180);
        return out;
    }

    /// `perspective(d)`: the eye `d` pixels in front of the plane, under
    /// a pixel as one; none for an infinite one.
    pub fn perspective(d: f64) Mat4 {
        var out = Mat4{};
        if (std.math.isInf(d) or d != d) return out;
        out.m[11] = -1 / @max(d, 1);
        return out;
    }

    pub fn fromAffine(a: vector.Matrix) Mat4 {
        var out = Mat4{};
        out.m[0] = a.a;
        out.m[1] = a.b;
        out.m[4] = a.c;
        out.m[5] = a.d;
        out.m[12] = a.e;
        out.m[13] = a.f;
        return out;
    }

    /// `matrix3d()`'s sixteen numbers, as written.
    pub fn fromColumns(v: [16]f32) Mat4 {
        var out: Mat4 = undefined;
        for (v, 0..) |n, i| out.m[i] = n;
        return out;
    }

    /// The plane z = 0 seen through it as a 3 by 3 transform: the rows
    /// and columns of x, y and W.
    pub fn flat(a: Mat4) vector.Projective {
        const keep = [3]usize{ 0, 1, 3 };
        var out: vector.Projective = undefined;
        for (keep, 0..) |r, i| for (keep, 0..) |c, j| {
            out.m[i * 3 + j] = @floatCast(whole(a.at(r, c)));
        };
        return out;
    }

    /// Where it takes the plane z = 0 with no depth seen - W 1
    /// everywhere -, as a 2D transform does: its x and y alone; null
    /// where it does not.
    pub fn affine(a: Mat4) ?vector.Matrix {
        if (a.m[3] != 0 or a.m[7] != 0 or a.m[15] != 1) return null;
        return .{ .a = @floatCast(whole(a.m[0])), .b = @floatCast(whole(a.m[1])), .c = @floatCast(whole(a.m[4])), .d = @floatCast(whole(a.m[5])), .e = @floatCast(whole(a.m[12])), .f = @floatCast(whole(a.m[13])) };
    }

    /// A value within a billionth of a whole number taken as it: turns
    /// that come round - four of 45 degrees, two of 90 - draw as the
    /// whole one does, not read between pixels by what the sines leave.
    fn whole(v: f64) f64 {
        const r = @round(v);
        return if (@abs(v - r) < 1e-9) r else v;
    }

    /// Whether it does nothing but in x and y, as a 2D transform does:
    /// what it takes away from or adds to depth is nothing.
    pub fn isFlat(a: Mat4) bool {
        return a.m[2] == 0 and a.m[3] == 0 and a.m[6] == 0 and a.m[7] == 0 and
            a.m[8] == 0 and a.m[9] == 0 and a.m[10] == 1 and a.m[11] == 0 and
            a.m[14] == 0 and a.m[15] == 1;
    }

    pub fn determinant(a: Mat4) f64 {
        const m = a.m;
        const s0 = m[0] * m[5] - m[4] * m[1];
        const s1 = m[0] * m[6] - m[4] * m[2];
        const s2 = m[0] * m[7] - m[4] * m[3];
        const s3 = m[1] * m[6] - m[5] * m[2];
        const s4 = m[1] * m[7] - m[5] * m[3];
        const s5 = m[2] * m[7] - m[6] * m[3];
        const c5 = m[10] * m[15] - m[14] * m[11];
        const c4 = m[9] * m[15] - m[13] * m[11];
        const c3 = m[9] * m[14] - m[13] * m[10];
        const c2 = m[8] * m[15] - m[12] * m[11];
        const c1 = m[8] * m[14] - m[12] * m[10];
        const c0 = m[8] * m[13] - m[12] * m[9];
        return s0 * c5 - s1 * c4 + s2 * c3 + s3 * c2 - s4 * c1 + s5 * c0;
    }

    /// Whether the plane z = 0 is turned away from the eye: the normal
    /// (0, 0, 1) taken through it - by its inverse's transpose - points
    /// from the eye.
    pub fn backFacing(a: Mat4) bool {
        if (a.isFlat()) return false;
        const det = a.determinant();
        if (det == 0 or det != det) return false;
        const p = a.flat();
        const m = p.m;
        const minor = @as(f64, m[0]) * (@as(f64, m[4]) * m[8] - @as(f64, m[5]) * m[7]) -
            @as(f64, m[1]) * (@as(f64, m[3]) * m[8] - @as(f64, m[5]) * m[6]) +
            @as(f64, m[2]) * (@as(f64, m[3]) * m[7] - @as(f64, m[4]) * m[6]);
        return minor * det < -1e-12;
    }

    /// A point of the plane z = 0 as it is seen - x and y on the page, its
    /// depth -; null behind the eye.
    pub fn see(a: Mat4, x: f64, y: f64) ?[3]f64 {
        const w = a.m[3] * x + a.m[7] * y + a.m[15];
        if (!(w > near)) return null;
        return .{
            clampFar((a.m[0] * x + a.m[4] * y + a.m[12]) / w),
            clampFar((a.m[1] * x + a.m[5] * y + a.m[13]) / w),
            (a.m[2] * x + a.m[6] * y + a.m[14]) / w,
        };
    }
};

fn clampFar(v: f64) f64 {
    return std.math.clamp(v, -far, far);
}

/// What of the rectangle (`x`, `y`, `width`, `height`) of the plane z = 0
/// is in front of the eye, seen through `a`: its corners as they are seen
/// into `out`, round it in order, the rectangle cut where W falls to
/// `near`. How many; none where all of it is behind.
pub fn seen(a: Mat4, x: f64, y: f64, width: f64, height: f64, out: *[8][3]f64) usize {
    const corners = [4][2]f64{ .{ x, y }, .{ x + width, y }, .{ x + width, y + height }, .{ x, y + height } };
    var n: usize = 0;
    for (corners, 0..) |p, i| {
        const q = corners[(i + 1) % 4];
        const wp = a.m[3] * p[0] + a.m[7] * p[1] + a.m[15] - near;
        const wq = a.m[3] * q[0] + a.m[7] * q[1] + a.m[15] - near;
        if (wp > 0) {
            if (a.see(p[0], p[1])) |s| {
                out[n] = s;
                n += 1;
            }
        }
        if ((wp > 0) != (wq > 0) and n < out.len) {
            // Where the edge meets W = near, a hair on the near side.
            const t = wp / (wp - wq);
            const cx = p[0] + (q[0] - p[0]) * t;
            const cy = p[1] + (q[1] - p[1]) * t;
            const w = near * (1 + 1e-6);
            out[n] = .{
                clampFar((a.m[0] * cx + a.m[4] * cy + a.m[12]) / w),
                clampFar((a.m[1] * cx + a.m[5] * cy + a.m[13]) / w),
                (a.m[2] * cx + a.m[6] * cy + a.m[14]) / w,
            };
            n += 1;
        }
    }
    return n;
}

/// What of the rectangle of a plane is in front of the eye, seen through
/// the 3 by 3 transform `p` (`Mat4.flat`): its corners on the page into
/// `out`, round it, cut where W falls to `near`. How many.
pub fn seenFlat(p: vector.Projective, x: f64, y: f64, width: f64, height: f64, out: *[8][2]f64) usize {
    const corners = [4][2]f64{ .{ x, y }, .{ x + width, y }, .{ x + width, y + height }, .{ x, y + height } };
    const m: [9]f64 = .{ p.m[0], p.m[1], p.m[2], p.m[3], p.m[4], p.m[5], p.m[6], p.m[7], p.m[8] };
    var n: usize = 0;
    for (corners, 0..) |c, i| {
        const q = corners[(i + 1) % 4];
        const wc = m[6] * c[0] + m[7] * c[1] + m[8];
        const wq = m[6] * q[0] + m[7] * q[1] + m[8];
        if (wc > near) {
            out[n] = .{ clampFar((m[0] * c[0] + m[1] * c[1] + m[2]) / wc), clampFar((m[3] * c[0] + m[4] * c[1] + m[5]) / wc) };
            n += 1;
        }
        if ((wc > near) != (wq > near) and n < out.len) {
            const t = (wc - near) / (wc - wq);
            const cx = c[0] + (q[0] - c[0]) * t;
            const cy = c[1] + (q[1] - c[1]) * t;
            const w = near * (1 + 1e-6);
            out[n] = .{ clampFar((m[0] * cx + m[1] * cy + m[2]) / w), clampFar((m[3] * cx + m[4] * cy + m[5]) / w) };
            n += 1;
        }
    }
    return n;
}

/// The box round what of a plane's rectangle is seen through `p`: left,
/// top, right, bottom; null where none of it is.
pub fn seenBounds(p: vector.Projective, x: f64, y: f64, width: f64, height: f64) ?[4]f64 {
    var points: [8][2]f64 = undefined;
    const n = seenFlat(p, x, y, width, height, &points);
    if (n == 0) return null;
    var out = [4]f64{ std.math.inf(f64), std.math.inf(f64), -std.math.inf(f64), -std.math.inf(f64) };
    for (points[0..n]) |q| {
        out[0] = @min(out[0], q[0]);
        out[1] = @min(out[1], q[1]);
        out[2] = @max(out[2], q[0]);
        out[3] = @max(out[3], q[1]);
    }
    return out;
}

/// What of a plane is seen within `clip` - left, top, right, bottom on
/// the page - through `p`: the box round its corners taken back to the
/// plane, x, y, width and height; null where a corner is seen of no
/// point of it, past its horizon, or `p` undoes nothing.
pub fn unseen(p: vector.Projective, clip: [4]i32) ?[4]f32 {
    const inv = p.invert() orelse return null;
    var lo = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
    var hi = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
    const xs = [2]f32{ @floatFromInt(clip[0]), @floatFromInt(clip[2]) };
    const ys = [2]f32{ @floatFromInt(clip[1]), @floatFromInt(clip[3]) };
    for (xs) |cx| for (ys) |cy| {
        // The plane's point there, and that it is seen in front of the
        // eye: W of it through `p` the same way round as the corner's.
        const w = inv.m[6] * cx + inv.m[7] * cy + inv.m[8];
        if (!(w > 0) and !(w < 0)) return null;
        const px = (inv.m[0] * cx + inv.m[1] * cy + inv.m[2]) / w;
        const py = (inv.m[3] * cx + inv.m[4] * cy + inv.m[5]) / w;
        const back = p.m[6] * px + p.m[7] * py + p.m[8];
        if (!(back > near)) return null;
        lo = .{ @min(lo[0], px), @min(lo[1], py) };
        hi = .{ @max(hi[0], px), @max(hi[1], py) };
    };
    if (!std.math.isFinite(lo[0]) or !std.math.isFinite(lo[1]) or !std.math.isFinite(hi[0]) or !std.math.isFinite(hi[1])) return null;
    return .{ lo[0], lo[1], hi[0] - lo[0], hi[1] - lo[1] };
}

/// The box round the points seen: x, y, and as far as they reach.
pub fn boundsOf(points: []const [3]f64) [4]f64 {
    var out = [4]f64{ std.math.inf(f64), std.math.inf(f64), -std.math.inf(f64), -std.math.inf(f64) };
    for (points) |p| {
        out[0] = @min(out[0], p[0]);
        out[1] = @min(out[1], p[1]);
        out[2] = @max(out[2], p[0]);
        out[3] = @max(out[3], p[1]);
    }
    return out;
}

// --- planes in order ----------------------------------------------------------------

/// A plane of a 3D rendering context as it is seen: its corners round
/// it, x and y on the page and z its depth; `index` the caller's.
pub const Plane = struct {
    points: []const [3]f64,
    index: u32,
};

/// A piece of a plane: its corners are `Order.points[first..][0..count]`.
pub const Piece = struct {
    first: u32,
    count: u32,
    index: u32,
};

/// The pieces of the planes, back to front.
pub const Order = struct {
    points: List([3]f64) = .{},
    pieces: List(Piece) = .{},

    pub fn clear(o: *Order) void {
        o.points.len = 0;
        o.pieces.len = 0;
    }

    pub fn deinit(o: *Order, memory: Memory) void {
        o.points.deinit(memory);
        o.pieces.deinit(memory);
    }

    pub fn pointsOf(o: *const Order, piece: Piece) []const [3]f64 {
        return o.points.items()[piece.first..][0..piece.count];
    }
};

/// How far from a plane a point may be and be taken to be in it, in
/// pixels.
const thickness: f64 = 1.0 / 64.0;

/// More planes than this are put in order by their depths in the middle
/// alone, not split: a tree of them costs too much to make.
pub const most_planes = 1024;

const Node = struct {
    normal: [3]f64,
    d: f64,
    /// Its pieces, in the order given: the first, then `next`'s.
    first: u32,
    last: u32,
    front: u32 = none,
    back: u32 = none,
};

const Link = struct { piece: Piece, next: u32 = none };

const none = std.math.maxInt(u32);

/// The planes put in order back to front into `out`, each a piece or
/// more where another crosses it. A plane of no area is left out.
pub fn order(memory: Memory, planes: []const Plane, out: *Order) Error!void {
    out.clear();
    if (planes.len > most_planes) return byDepth(memory, planes, out);
    var nodes: List(Node) = .{};
    defer nodes.deinit(memory);
    var links: List(Link) = .{};
    defer links.deinit(memory);
    var pending: List(struct { piece: Piece, at: u32 }) = .{};
    defer pending.deinit(memory);
    // The points of the planes and their pieces in one list: a piece
    // names its own.
    for (planes) |pl| {
        if (pl.points.len < 3) continue;
        const first: u32 = @intCast(out.points.len);
        for (pl.points) |p| try out.points.append(memory, p);
        try pending.append(memory, .{ .piece = .{ .first = first, .count = @intCast(pl.points.len), .index = pl.index }, .at = 0 });
        // Each is put in the tree before the next is given: the order
        // in the same plane is theirs.
        while (pending.len > 0) {
            const job = pending.items()[pending.len - 1];
            pending.len -= 1;
            try insert(memory, &nodes, &links, &pending, out, job.piece, job.at);
        }
    }
    // Back to front: at each node the side the eye is not on first.
    out.pieces.len = 0;
    if (nodes.len == 0) return;
    var stack: List(struct { node: u32, stage: u8 }) = .{};
    defer stack.deinit(memory);
    try stack.append(memory, .{ .node = 0, .stage = 0 });
    while (stack.len > 0) {
        const top = &stack.items()[stack.len - 1];
        const n = nodes.items()[top.node];
        const eye_in_front = n.normal[2] >= 0;
        const far_side = if (eye_in_front) n.back else n.front;
        const near_side = if (eye_in_front) n.front else n.back;
        switch (top.stage) {
            0 => {
                top.stage = 1;
                if (far_side != none) try stack.append(memory, .{ .node = far_side, .stage = 0 });
            },
            1 => {
                top.stage = 2;
                var l = n.first;
                while (l != none) {
                    const link = links.items()[l];
                    try out.pieces.append(memory, link.piece);
                    l = link.next;
                }
                if (near_side != none) try stack.append(memory, .{ .node = near_side, .stage = 0 });
            },
            else => stack.len -= 1,
        }
    }
}

/// The plane a piece lies in: its normal by Newell's way, of length 1,
/// and its distance; null for one of no area.
fn planeOf(points: []const [3]f64) ?struct { normal: [3]f64, d: f64 } {
    var n = [3]f64{ 0, 0, 0 };
    var c = [3]f64{ 0, 0, 0 };
    for (points, 0..) |p, i| {
        const q = points[(i + 1) % points.len];
        n[0] += (p[1] - q[1]) * (p[2] + q[2]);
        n[1] += (p[2] - q[2]) * (p[0] + q[0]);
        n[2] += (p[0] - q[0]) * (p[1] + q[1]);
        for (0..3) |k| c[k] += p[k];
    }
    const length = @sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]);
    if (!(length > 1e-9)) return null;
    for (0..3) |k| {
        n[k] /= length;
        c[k] /= @floatFromInt(points.len);
    }
    return .{ .normal = n, .d = -(n[0] * c[0] + n[1] * c[1] + n[2] * c[2]) };
}

fn distance(normal: [3]f64, d: f64, p: [3]f64) f64 {
    return normal[0] * p[0] + normal[1] * p[1] + normal[2] * p[2] + d;
}

fn insert(memory: Memory, nodes: *List(Node), links: *List(Link), pending: anytype, out: *Order, piece: Piece, start: u32) Error!void {
    if (nodes.len == 0) {
        const pl = planeOf(out.pointsOf(piece)) orelse return;
        try links.append(memory, .{ .piece = piece });
        const l: u32 = @intCast(links.len - 1);
        try nodes.append(memory, .{ .normal = pl.normal, .d = pl.d, .first = l, .last = l });
        return;
    }
    var at = start;
    while (true) {
        const n = nodes.items()[at];
        var front: usize = 0;
        var back: usize = 0;
        for (out.pointsOf(piece)) |p| {
            const s = distance(n.normal, n.d, p);
            if (s > thickness) front += 1 else if (s < -thickness) back += 1;
        }
        if (front == 0 and back == 0) {
            // In its plane: after those given before it.
            try links.append(memory, .{ .piece = piece });
            const l: u32 = @intCast(links.len - 1);
            links.items()[n.last].next = l;
            nodes.items()[at].last = l;
            return;
        }
        if (front > 0 and back > 0) {
            const parts = try split(memory, out, piece, n.normal, n.d);
            // Each part goes on down the tree from here.
            if (parts[1]) |b| try pending.append(memory, .{ .piece = b, .at = at });
            if (parts[0]) |f| try pending.append(memory, .{ .piece = f, .at = at });
            return;
        }
        const next = if (front > 0) n.front else n.back;
        if (next == none) {
            const pl = planeOf(out.pointsOf(piece)) orelse return;
            try links.append(memory, .{ .piece = piece });
            const l: u32 = @intCast(links.len - 1);
            try nodes.append(memory, .{ .normal = pl.normal, .d = pl.d, .first = l, .last = l });
            const made: u32 = @intCast(nodes.len - 1);
            if (front > 0) nodes.items()[at].front = made else nodes.items()[at].back = made;
            return;
        }
        at = next;
    }
}

/// A piece cut in two by a plane: the part in front of it and the part
/// behind, each round itself in order; null for a part of no corners.
fn split(memory: Memory, out: *Order, piece: Piece, normal: [3]f64, d: f64) Error![2]?Piece {
    var parts: [2]?Piece = .{ null, null };
    for (0..2) |side| {
        const first: u32 = @intCast(out.points.len);
        const count = piece.count;
        var i: u32 = 0;
        while (i < count) : (i += 1) {
            const p = out.points.items()[piece.first + i];
            const q = out.points.items()[piece.first + (i + 1) % count];
            var sp = distance(normal, d, p);
            var sq = distance(normal, d, q);
            if (side == 1) {
                sp = -sp;
                sq = -sq;
            }
            if (sp >= -thickness) try out.points.append(memory, p);
            if ((sp > thickness and sq < -thickness) or (sp < -thickness and sq > thickness)) {
                const t = sp / (sp - sq);
                try out.points.append(memory, .{ p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t, p[2] + (q[2] - p[2]) * t });
            }
        }
        const n: u32 = @as(u32, @intCast(out.points.len)) - first;
        if (n >= 3) parts[side] = .{ .first = first, .count = n, .index = piece.index } else out.points.len = first;
    }
    return parts;
}

/// Too many planes for a tree: by the depth of each one's middle, the
/// farthest first, those as deep in the order given.
fn byDepth(memory: Memory, planes: []const Plane, out: *Order) Error!void {
    const Keyed = struct { z: f64, at: u32 };
    const keys = memory.alloc(Keyed, planes.len) orelse return error.OutOfMemory;
    defer memory.free(Keyed, keys);
    for (planes, 0..) |pl, i| {
        var z: f64 = 0;
        for (pl.points) |p| z += p[2];
        keys[i] = .{ .z = if (pl.points.len > 0) z / @as(f64, @floatFromInt(pl.points.len)) else 0, .at = @intCast(i) };
    }
    std.sort.pdq(Keyed, keys, {}, struct {
        fn less(_: void, a: Keyed, b: Keyed) bool {
            return if (a.z != b.z) a.z < b.z else a.at < b.at;
        }
    }.less);
    for (keys) |k| {
        const pl = planes[k.at];
        if (pl.points.len < 3) continue;
        const first: u32 = @intCast(out.points.len);
        for (pl.points) |p| try out.points.append(memory, p);
        try out.pieces.append(memory, .{ .first = first, .count = @intCast(pl.points.len), .index = pl.index });
    }
}

// --- tests --------------------------------------------------------------------------

const testing = std.testing;

fn near_eq(a: f64, b: f64) bool {
    return @abs(a - b) < 1e-6;
}

test "rotate3d is CSS's: rotateZ is a turn in the plane, rotateY turns the right edge away" {
    const z = Mat4.rotate(0, 0, 1, 30);
    const two = vector.Matrix.rotate(30);
    try testing.expect(near_eq(z.m[0], two.a) and near_eq(z.m[1], two.b) and near_eq(z.m[4], two.c) and near_eq(z.m[5], two.d));
    const y = Mat4.rotate(0, 1, 0, 90);
    // (1, 0, 0) to (0, 0, -1): away from the eye.
    try testing.expect(near_eq(y.m[0], 0) and near_eq(y.m[2], -1));
    try testing.expect(Mat4.rotate(0, 0, 0, 45).isFlat());
}

test "a 2D transform is flat and affine; a perspective is neither" {
    const a = Mat4.fromAffine(vector.Matrix.rotate(20).then(vector.Matrix.translate(5, 7)));
    try testing.expect(a.isFlat());
    try testing.expect(a.affine() != null);
    const p = Mat4.perspective(500).then(Mat4.rotate(0, 1, 0, 30));
    try testing.expect(!p.isFlat());
    try testing.expect(p.affine() == null);
    // perspective(none), and a turn about y with no perspective: flat
    // seen, no W.
    try testing.expect(Mat4.perspective(std.math.inf(f64)).isFlat());
    try testing.expect(Mat4.rotate(0, 1, 0, 30).affine() != null);
}

test "the flat 3 by 3 part sees a point as the 4 by 4 does" {
    const a = Mat4.translate(100, 50, 0).then(Mat4.perspective(400)).then(Mat4.rotate(1, 1, 0, 35)).then(Mat4.translate(-100, -50, 0));
    const f = a.flat();
    const s = a.see(30, 70).?;
    const g = f.apply(.{ .x = 30, .y = 70 }).?;
    try testing.expect(@abs(s[0] - g.x) < 1e-3 and @abs(s[1] - g.y) < 1e-3);
}

test "back facing: rotateY(180deg) is turned away, scaleX(-1) is not, rotateY(89deg) is not" {
    try testing.expect(Mat4.rotate(0, 1, 0, 180).backFacing());
    try testing.expect(Mat4.rotate(1, 0, 0, 120).backFacing());
    try testing.expect(!Mat4.scale(-1, 1, 1).backFacing());
    try testing.expect(!Mat4.rotate(0, 1, 0, 89).backFacing());
    try testing.expect(Mat4.perspective(300).then(Mat4.rotate(0, 1, 0, 170)).backFacing());
}

test "a plane cut where it is behind the eye: a box tipped towards the eye past it" {
    // The eye 100 pixels off; the box's top tipped 80 degrees towards it
    // about its bottom edge: its top half is behind the eye.
    const a = Mat4.translate(0, 200, 0).then(Mat4.perspective(100)).then(Mat4.rotate(1, 0, 0, -80)).then(Mat4.translate(0, -200, 0));
    var out: [8][3]f64 = undefined;
    const n = seen(a, 0, 0, 200, 200, &out);
    try testing.expect(n >= 3);
    for (out[0..n]) |p| try testing.expect(@abs(p[0]) <= far and @abs(p[1]) <= far);
    // All of it in front: four corners as they are.
    const b = Mat4.perspective(1000).then(Mat4.rotate(0, 1, 0, 20));
    try testing.expectEqual(@as(usize, 4), seen(b, 0, 0, 100, 100, &out));
    // All of it behind: none.
    var c = Mat4{};
    c.m[15] = -1;
    try testing.expectEqual(@as(usize, 0), seen(c, 0, 0, 100, 100, &out));
}

fn testMemory() Memory {
    return .{
        .allocFn = struct {
            fn f(_: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
                const s = testing.allocator.alignedAlloc(u8, .@"8", bytes) catch return null;
                return s.ptr;
            }
        }.f,
        .freeFn = struct {
            fn f(_: ?*anyopaque, block: [*]align(8) u8, bytes: usize) void {
                testing.allocator.free(block[0..bytes]);
            }
        }.f,
    };
}

test "planes in order: the farther first, whatever order they are given in" {
    const m = testMemory();
    const back = [_][3]f64{ .{ 0, 0, -10 }, .{ 100, 0, -10 }, .{ 100, 100, -10 }, .{ 0, 100, -10 } };
    const front = [_][3]f64{ .{ 50, 50, 10 }, .{ 150, 50, 10 }, .{ 150, 150, 10 }, .{ 50, 150, 10 } };
    var o: Order = .{};
    defer o.deinit(m);
    try order(m, &.{ .{ .points = &front, .index = 0 }, .{ .points = &back, .index = 1 } }, &o);
    try testing.expectEqual(@as(usize, 2), o.pieces.len);
    try testing.expectEqual(@as(u32, 1), o.pieces.items()[0].index);
    try testing.expectEqual(@as(u32, 0), o.pieces.items()[1].index);
    // Planes in the same plane: in the order given.
    const other = [_][3]f64{ .{ 20, 20, -10 }, .{ 60, 20, -10 }, .{ 60, 60, -10 }, .{ 20, 60, -10 } };
    try order(m, &.{ .{ .points = &back, .index = 0 }, .{ .points = &other, .index = 1 } }, &o);
    try testing.expectEqual(@as(u32, 0), o.pieces.items()[0].index);
    try testing.expectEqual(@as(u32, 1), o.pieces.items()[1].index);
}

test "planes that cross: each cut in two, the halves behind the other first" {
    const m = testMemory();
    // A square in z = 0, and one through it standing in x = 50, its
    // depth from -50 to 50.
    const flat_one = [_][3]f64{ .{ 0, 0, 0 }, .{ 100, 0, 0 }, .{ 100, 100, 0 }, .{ 0, 100, 0 } };
    const upright = [_][3]f64{ .{ 50, 0, -50 }, .{ 50, 0, 50 }, .{ 50, 100, 50 }, .{ 50, 100, -50 } };
    var o: Order = .{};
    defer o.deinit(m);
    try order(m, &.{ .{ .points = &flat_one, .index = 0 }, .{ .points = &upright, .index = 1 } }, &o);
    // The upright one split by the flat one: its back half before the
    // flat one, its front half after.
    try testing.expectEqual(@as(usize, 3), o.pieces.len);
    const p = o.pieces.items();
    try testing.expectEqual(@as(u32, 1), p[0].index);
    try testing.expectEqual(@as(u32, 0), p[1].index);
    try testing.expectEqual(@as(u32, 1), p[2].index);
    for (o.pointsOf(p[0])) |q| try testing.expect(q[2] <= 0);
    for (o.pointsOf(p[2])) |q| try testing.expect(q[2] >= 0);
}

test "a plane seen through its 3 by 3 part: the bounds of what is in front, and taken back" {
    const a = Mat4.translate(50, 50, 0).then(Mat4.perspective(200)).then(Mat4.rotate(0, 1, 0, 40)).then(Mat4.translate(-50, -50, 0));
    const f = a.flat();
    const b = seenBounds(f, 0, 0, 100, 100).?;
    // Turned about its middle: narrower, its near edge taller.
    try testing.expect(b[0] > 0 and b[2] < 100);
    try testing.expect(b[1] < 0 or b[3] > 100);
    // The box round it taken back holds the plane's square.
    const back = unseen(f, .{ @intFromFloat(@floor(b[0])), @intFromFloat(@floor(b[1])), @intFromFloat(@ceil(b[2])), @intFromFloat(@ceil(b[3])) }).?;
    try testing.expect(back[0] <= 0.01 and back[1] <= 0.01 and back[0] + back[2] >= 99.99 and back[1] + back[3] >= 99.99);
    // A plane tipped past the eye: a clip past its horizon holds no
    // point of it.
    const t = Mat4.translate(0, 200, 0).then(Mat4.perspective(100)).then(Mat4.rotate(1, 0, 0, -80)).then(Mat4.translate(0, -200, 0)).flat();
    try testing.expect(unseen(t, .{ -5000, -5000, 5000, 5000 }) == null);
}
