// SPDX-License-Identifier: MIT
//! Transform functions as 4x4 matrices (css.library 1.20, row 16): what
//! a function and a list of them come to, and a matrix taken apart into
//! its translation, scale, skew, perspective and rotation and put
//! together again - CSS Transforms 1 and 2's interpolation of matrices,
//! which interpolate.zig mixes two lists with where their functions do
//! not pair up, and the tests write getComputedStyle's `matrix3d()`
//! with.
//!
//! A matrix is held as `matrix3d()` writes it, column by column: `m[c *
//! 4 + r]` its row `r` of column `c`, a point `p` going to `M p`. A
//! list's functions are multiplied in on the right, the last applied
//! first.

const std = @import("std");
const css = @import("sdk").css;

pub const Matrix = [16]f64;

pub const identity: Matrix = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 };

/// `a` times `b`: `b` applied first.
pub fn multiply(a: Matrix, b: Matrix) Matrix {
    var m: Matrix = undefined;
    for (0..4) |c| {
        for (0..4) |r| {
            var sum: f64 = 0;
            for (0..4) |k| sum += a[k * 4 + r] * b[c * 4 + k];
            m[c * 4 + r] = sum;
        }
    }
    return m;
}

/// Whether the matrix is a two-dimensional one, `matrix()`'s six
/// numbers alone (CSS Transforms 2 §"2D matrix").
pub fn is2d(m: Matrix) bool {
    return m[2] == 0 and m[3] == 0 and m[6] == 0 and m[7] == 0 and m[8] == 0 and m[9] == 0 and
        m[10] == 1 and m[11] == 0 and m[14] == 0 and m[15] == 1;
}

/// The sine and cosine of an angle in degrees, exact at the quarter
/// turns - `rotate(90deg)` the matrix of 0 and 1 a browser makes it.
fn sinCos(degrees: f64) [2]f64 {
    const quarters = degrees / 90;
    if (quarters == @round(quarters) and @abs(quarters) < 1e9) {
        const q: i64 = @mod(@as(i64, @intFromFloat(quarters)), 4);
        return switch (q) {
            0 => .{ 0, 1 },
            1 => .{ 1, 0 },
            2 => .{ 0, -1 },
            else => .{ -1, 0 },
        };
    }
    const radians = degrees * std.math.pi / 180;
    return .{ @sin(radians), @cos(radians) };
}

/// A turn of `degrees` about the axis `x y z`, which need not be of
/// length 1; none about no axis (CSS Transforms 2's `rotate3d()`).
pub fn rotation(x: f64, y: f64, z: f64, degrees: f64) Matrix {
    var m = identity;
    const length = @sqrt(x * x + y * y + z * z);
    if (length == 0 or !std.math.isFinite(length)) return m;
    const sc = sinCos(degrees);
    const s = sc[0];
    const c = sc[1];
    // About one of the axes: the sine and cosine as they are.
    if (y == 0 and z == 0) {
        const sign: f64 = if (x > 0) 1 else -1;
        m[5] = c;
        m[6] = sign * s;
        m[9] = -sign * s;
        m[10] = c;
        return m;
    }
    if (x == 0 and z == 0) {
        const sign: f64 = if (y > 0) 1 else -1;
        m[0] = c;
        m[2] = -sign * s;
        m[8] = sign * s;
        m[10] = c;
        return m;
    }
    if (x == 0 and y == 0) {
        const sign: f64 = if (z > 0) 1 else -1;
        m[0] = c;
        m[1] = sign * s;
        m[4] = -sign * s;
        m[5] = c;
        return m;
    }
    const ux = x / length;
    const uy = y / length;
    const uz = z / length;
    const half = sinCos(degrees / 2);
    const hs = half[0] * half[1];
    const sq = half[0] * half[0];
    m[0] = 1 - 2 * (uy * uy + uz * uz) * sq;
    m[1] = 2 * (ux * uy * sq + uz * hs);
    m[2] = 2 * (ux * uz * sq - uy * hs);
    m[4] = 2 * (ux * uy * sq - uz * hs);
    m[5] = 1 - 2 * (ux * ux + uz * uz) * sq;
    m[6] = 2 * (uy * uz * sq + ux * hs);
    m[8] = 2 * (ux * uz * sq + uy * hs);
    m[9] = 2 * (uy * uz * sq - ux * hs);
    m[10] = 1 - 2 * (ux * ux + uy * uy) * sq;
    return m;
}

/// A function's matrix; null for a translation by a percentage or a
/// calculation, which only the layout knows, and a kind this revision
/// does not know. `perspective()` of less than a pixel is one of a
/// pixel, `none` the identity.
pub fn ofFunction(t: css.Transform) ?Matrix {
    const v = t.values;
    var m = identity;
    switch (t.kind) {
        .matrix => {
            m[0] = v[0];
            m[1] = v[1];
            m[4] = v[2];
            m[5] = v[3];
            m[12] = v[4];
            m[13] = v[5];
        },
        .matrix3d => for (&m, v) |*o, n| {
            o.* = n;
        },
        .translate, .translate3d => {
            if (t.x.kind != .length or t.y.kind != .length) return null;
            m[12] = t.x.px;
            m[13] = t.y.px;
            if (t.kind == .translate3d) m[14] = v[0];
        },
        .scale => {
            m[0] = v[0];
            m[5] = v[1];
        },
        .scale3d => {
            m[0] = v[0];
            m[5] = v[1];
            m[10] = v[2];
        },
        .rotate => return rotation(0, 0, 1, v[0]),
        .rotate3d => return rotation(v[0], v[1], v[2], v[3]),
        .skew => {
            m[1] = @tan(@as(f64, v[1]) * std.math.pi / 180);
            m[4] = @tan(@as(f64, v[0]) * std.math.pi / 180);
        },
        .perspective => if (std.math.isFinite(v[0])) {
            m[11] = -1 / @max(@as(f64, v[0]), 1);
        },
        _ => return null,
    }
    return m;
}

/// A list's matrix, its functions multiplied in order; null as for
/// `ofFunction`.
pub fn ofList(list: []const css.Transform) ?Matrix {
    var m = identity;
    for (list) |t| m = multiply(m, ofFunction(t) orelse return null);
    return m;
}

// --- taken apart and put together again -------------------------------------------

/// A 4x4 matrix in its parts (CSS Transforms 2 §"Decomposing a 3D
/// matrix"): `M = P T R K S`, the perspective's bottom row, a
/// translation, a rotation as a quaternion (`x y z w`), the skews XY,
/// XZ and YZ, and the scale.
pub const Parts = struct {
    translate: [3]f64,
    scale: [3]f64,
    skew: [3]f64,
    perspective: [4]f64,
    quaternion: [4]f64,
};

fn dot3(a: [3]f64, b: [3]f64) f64 {
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
}

fn cross(a: [3]f64, b: [3]f64) [3]f64 {
    return .{ a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0] };
}

/// `a + k b`.
fn combine(a: [3]f64, b: [3]f64, k: f64) [3]f64 {
    return .{ a[0] + k * b[0], a[1] + k * b[1], a[2] + k * b[2] };
}

fn scaled(a: [3]f64, k: f64) [3]f64 {
    return .{ a[0] * k, a[1] * k, a[2] * k };
}

/// The inverse, by its adjugate; null for a matrix with none.
pub fn inverse(m: Matrix) ?Matrix {
    var inv: Matrix = undefined;
    inv[0] = m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10];
    inv[4] = -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10];
    inv[8] = m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9];
    inv[12] = -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9];
    inv[1] = -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10];
    inv[5] = m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10];
    inv[9] = -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9];
    inv[13] = m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9];
    inv[2] = m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6];
    inv[6] = -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6];
    inv[10] = m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5];
    inv[14] = -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5];
    inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6];
    inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6];
    inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5];
    inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5];
    const det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12];
    if (det == 0 or !std.math.isFinite(det)) return null;
    for (&inv) |*v| v.* /= det;
    return inv;
}

/// The matrix in its parts; null for one that has none - its upper 3x3
/// singular, or its corner 0 - which is then not interpolated but
/// flipped.
pub fn decompose(input: Matrix) ?Parts {
    if (input[15] == 0) return null;
    var m = input;
    for (&m) |*v| v.* /= input[15];
    // The matrix without its perspective, which tells too whether the
    // upper 3x3 is singular.
    var without = m;
    without[3] = 0;
    without[7] = 0;
    without[11] = 0;
    without[15] = 1;
    const inverted = inverse(without) orelse return null;
    var parts: Parts = undefined;
    if (m[3] != 0 or m[7] != 0 or m[11] != 0) {
        // The bottom row, as a row times the inverse.
        const row = [4]f64{ m[3], m[7], m[11], m[15] };
        for (0..4) |c| {
            var sum: f64 = 0;
            for (0..4) |r| sum += row[r] * inverted[c * 4 + r];
            parts.perspective[c] = sum;
        }
    } else parts.perspective = .{ 0, 0, 0, 1 };
    parts.translate = .{ m[12], m[13], m[14] };
    // The columns of the upper 3x3, made orthonormal.
    var col = [3][3]f64{ .{ m[0], m[1], m[2] }, .{ m[4], m[5], m[6] }, .{ m[8], m[9], m[10] } };
    parts.scale[0] = @sqrt(dot3(col[0], col[0]));
    col[0] = scaled(col[0], 1 / parts.scale[0]);
    parts.skew[0] = dot3(col[0], col[1]);
    col[1] = combine(col[1], col[0], -parts.skew[0]);
    parts.scale[1] = @sqrt(dot3(col[1], col[1]));
    col[1] = scaled(col[1], 1 / parts.scale[1]);
    parts.skew[0] /= parts.scale[1];
    parts.skew[1] = dot3(col[0], col[2]);
    col[2] = combine(col[2], col[0], -parts.skew[1]);
    parts.skew[2] = dot3(col[1], col[2]);
    col[2] = combine(col[2], col[1], -parts.skew[2]);
    parts.scale[2] = @sqrt(dot3(col[2], col[2]));
    col[2] = scaled(col[2], 1 / parts.scale[2]);
    parts.skew[1] /= parts.scale[2];
    parts.skew[2] /= parts.scale[2];
    // A mirrored system: the scales and the columns turned over.
    if (dot3(col[0], cross(col[1], col[2])) < 0) {
        for (0..3) |i| {
            parts.scale[i] = -parts.scale[i];
            col[i] = scaled(col[i], -1);
        }
    }
    // The rotation, `r[row][column]`, as a quaternion.
    const r00 = col[0][0];
    const r11 = col[1][1];
    const r22 = col[2][2];
    var q = [4]f64{
        0.5 * @sqrt(@max(1 + r00 - r11 - r22, 0)),
        0.5 * @sqrt(@max(1 - r00 + r11 - r22, 0)),
        0.5 * @sqrt(@max(1 - r00 - r11 + r22, 0)),
        0.5 * @sqrt(@max(1 + r00 + r11 + r22, 0)),
    };
    // r21 against r12, r02 against r20, r10 against r01.
    if (col[2][1] > col[1][2]) q[0] = -q[0];
    if (col[0][2] > col[2][0]) q[1] = -q[1];
    if (col[1][0] > col[0][1]) q[2] = -q[2];
    parts.quaternion = q;
    return parts;
}

/// The rotation a unit quaternion stands for, a 3x3 matrix
/// `r[row][column]`.
fn rotationOf(q: [4]f64) [3][3]f64 {
    const x = q[0];
    const y = q[1];
    const z = q[2];
    const w = q[3];
    return .{
        .{ 1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w) },
        .{ 2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w) },
        .{ 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y) },
    };
}

/// The parts put together again (CSS Transforms 2 §"Recomposing to a
/// 3D matrix"): `P T R K S`.
pub fn recompose(parts: Parts) Matrix {
    const r = rotationOf(parts.quaternion);
    const k = parts.skew;
    // R K, K's columns (1 0 0), (XY 1 0), (XZ YZ 1); then S.
    var u: [3][3]f64 = undefined;
    for (0..3) |row| {
        u[row][0] = r[row][0];
        u[row][1] = r[row][0] * k[0] + r[row][1];
        u[row][2] = r[row][0] * k[1] + r[row][1] * k[2] + r[row][2];
        for (0..3) |c| u[row][c] *= parts.scale[c];
    }
    var m = identity;
    for (0..3) |row| {
        for (0..3) |c| m[c * 4 + row] = u[row][c];
        m[12 + row] = parts.translate[row];
    }
    // P: its bottom row times the rest.
    const p = parts.perspective;
    for (0..4) |c| {
        var sum: f64 = 0;
        for (0..4) |row| sum += p[row] * m[c * 4 + row];
        m[c * 4 + 3] = sum;
    }
    return m;
}

/// Two quaternions at `t` along the arc between them (CSS Transforms 2
/// §"Interpolation of decomposed 3D matrix values").
pub fn slerp(a: [4]f64, b: [4]f64, t: f64) [4]f64 {
    const product = std.math.clamp(a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3], -1, 1);
    if (@abs(product) >= 1 - 1e-12) return a;
    const theta = std.math.acos(product);
    const w = @sin(t * theta) / @sqrt(1 - product * product);
    const k = @cos(t * theta) - product * w;
    var out: [4]f64 = undefined;
    for (&out, a, b) |*o, x, y| o.* = x * k + y * w;
    return out;
}

fn lerp(a: f64, b: f64, t: f64) f64 {
    return a + (b - a) * t;
}

/// Two matrices' parts at `t`: each in a straight line, the rotation
/// along the arc.
pub fn mixParts(a: Parts, b: Parts, t: f64) Parts {
    var out: Parts = undefined;
    for (0..3) |i| {
        out.translate[i] = lerp(a.translate[i], b.translate[i], t);
        out.scale[i] = lerp(a.scale[i], b.scale[i], t);
        out.skew[i] = lerp(a.skew[i], b.skew[i], t);
    }
    for (0..4) |i| out.perspective[i] = lerp(a.perspective[i], b.perspective[i], t);
    out.quaternion = slerp(a.quaternion, b.quaternion, t);
    return out;
}

/// A two-dimensional matrix in its parts (CSS Transforms 1 §"Decomposing
/// a 2D matrix"): a translation, a turn in degrees, a scale whose one
/// factor is negative where an axis is mirrored, and what is left - `M =
/// T L R S`, L the 2x2 left (`m` column by column).
pub const Parts2d = struct {
    translate: [2]f64,
    scale: [2]f64,
    angle: f64,
    m: [4]f64,
};

/// `m` is a two-dimensional matrix (`is2d`); null where it has no
/// inverse.
pub fn decompose2d(m: Matrix) ?Parts2d {
    var a = m[0];
    var b = m[1];
    var c = m[4];
    var d = m[5];
    const det = a * d - b * c;
    if (det == 0 or !std.math.isFinite(det)) return null;
    var parts: Parts2d = .{ .translate = .{ m[12], m[13] }, .scale = .{ @sqrt(a * a + b * b), @sqrt(c * c + d * d) }, .angle = 0, .m = undefined };
    // An axis mirrored: the one whose unit vector agrees less.
    if (det < 0) {
        if (a < d) parts.scale[0] = -parts.scale[0] else parts.scale[1] = -parts.scale[1];
    }
    a /= parts.scale[0];
    b /= parts.scale[0];
    c /= parts.scale[1];
    d /= parts.scale[1];
    const angle = std.math.atan2(b, a);
    // What is left once the turn is taken off: the columns turned back.
    const sn = @sin(angle);
    const cs = @cos(angle);
    parts.m = .{ cs * a - sn * c, cs * b - sn * d, sn * a + cs * c, sn * b + cs * d };
    parts.angle = angle * 180 / std.math.pi;
    return parts;
}

/// The parts of two two-dimensional matrices at `t` (CSS Transforms 1
/// §"Interpolation of decomposed 2D matrix values"): a mirror of one
/// axis against the other's made a half turn, and never the long way
/// round.
pub fn mixParts2d(from: Parts2d, to: Parts2d, t: f64) Parts2d {
    var a = from;
    var b = to;
    if ((a.scale[0] < 0 and b.scale[1] < 0) or (a.scale[1] < 0 and b.scale[0] < 0)) {
        a.scale = .{ -a.scale[0], -a.scale[1] };
        a.angle += if (a.angle < 0) 180 else -180;
    }
    if (a.angle == 0) a.angle = 360;
    if (b.angle == 0) b.angle = 360;
    if (@abs(a.angle - b.angle) > 180) {
        if (a.angle > b.angle) a.angle -= 360 else b.angle -= 360;
    }
    var out: Parts2d = undefined;
    for (0..2) |i| {
        out.translate[i] = lerp(a.translate[i], b.translate[i], t);
        out.scale[i] = lerp(a.scale[i], b.scale[i], t);
    }
    out.angle = lerp(a.angle, b.angle, t);
    for (0..4) |i| out.m[i] = lerp(a.m[i], b.m[i], t);
    return out;
}

/// The parts put together again: `T L R S`.
pub fn recompose2d(parts: Parts2d) Matrix {
    const sc = sinCos(parts.angle);
    const s = sc[0];
    const c = sc[1];
    const l = parts.m;
    // L R: L's columns (l0 l1), (l2 l3); R's (c s), (-s c).
    const lr = [4]f64{ l[0] * c + l[2] * s, l[1] * c + l[3] * s, -l[0] * s + l[2] * c, -l[1] * s + l[3] * c };
    var m = identity;
    m[0] = lr[0] * parts.scale[0];
    m[1] = lr[1] * parts.scale[0];
    m[4] = lr[2] * parts.scale[1];
    m[5] = lr[3] * parts.scale[1];
    m[12] = parts.translate[0];
    m[13] = parts.translate[1];
    return m;
}

/// Two matrices at `t` (CSS Transforms 2 §"Interpolation of matrices"):
/// in two dimensions where both are two-dimensional, else in three;
/// null where either has no parts, which is then flipped.
pub fn mix(a: Matrix, b: Matrix, t: f64) ?Matrix {
    if (is2d(a) and is2d(b)) {
        const pa = decompose2d(a) orelse return null;
        const pb = decompose2d(b) orelse return null;
        return recompose2d(mixParts2d(pa, pb, t));
    }
    const pa = decompose(a) orelse return null;
    const pb = decompose(b) orelse return null;
    return recompose(mixParts(pa, pb, t));
}

// --- rotations as quaternions -----------------------------------------------------

/// A turn of `degrees` about `axis` as a unit quaternion; null about no
/// axis.
pub fn quaternionOf(axis: [3]f64, degrees: f64) ?[4]f64 {
    const length = @sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2]);
    if (length == 0 or !std.math.isFinite(length)) return null;
    const half = sinCos(degrees / 2);
    return .{ axis[0] / length * half[0], axis[1] / length * half[0], axis[2] / length * half[0], half[1] };
}

/// A unit quaternion as an axis of length 1 and an angle in degrees, 0
/// to 360; none about `0 0 1`.
pub fn axisAngleOf(q: [4]f64) struct { axis: [3]f64, angle: f64 } {
    const w = std.math.clamp(q[3], -1, 1);
    const s = @sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]);
    if (s < 1e-12) return .{ .axis = .{ 0, 0, 1 }, .angle = 0 };
    return .{ .axis = .{ q[0] / s, q[1] / s, q[2] / s }, .angle = 2 * std.math.atan2(s, w) * 180 / std.math.pi };
}

// --- tests --------------------------------------------------------------------------

const testing = std.testing;

fn expectNear(want: Matrix, got: Matrix) !void {
    for (want, got) |w, g| try testing.expectApproxEqAbs(w, g, 1e-9);
}

/// A function of `kind` with its first numbers.
fn function(kind: css.TransformKind, numbers: []const f32) css.Transform {
    var t = css.Transform{ .kind = kind };
    @memcpy(t.values[0..numbers.len], numbers);
    return t;
}

test "a function's matrix: turns about each axis and about another, perspective, a translation that waits for the layout" {
    // rotateY(90deg) takes x into -z; rotateX(90deg) y into z.
    try expectNear(.{ 0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1 }, rotation(0, 1, 0, 90));
    try expectNear(.{ 1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1 }, rotation(1, 0, 0, 90));
    // rotate() is a turn about z; about -z it goes the other way.
    try expectNear(.{ 0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 }, ofFunction(function(.rotate, &.{90})).?);
    try expectNear(rotation(0, 0, 1, -30), rotation(0, 0, -1, 30));
    // About 1 1 0 by half a turn: x and y swapped, z turned over.
    try expectNear(.{ 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1 }, rotation(1, 1, 0, 180));
    try testing.expectApproxEqAbs(@as(f64, -0.1), ofFunction(function(.perspective, &.{10})).?[11], 1e-12);
    // Under a pixel as a pixel; none as nothing.
    try testing.expectApproxEqAbs(@as(f64, -1), ofFunction(function(.perspective, &.{0})).?[11], 1e-12);
    try expectNear(identity, ofFunction(function(.perspective, &.{std.math.inf(f32)})).?);
    try testing.expect(ofFunction(.{ .kind = .translate3d, .x = .{ .percent = 50, .kind = .percentage } }) == null);
}

test "a 3D matrix taken apart and put together again; at either end either matrix, the turn along the arc" {
    var moved = function(.translate3d, &.{30});
    moved.x = .{ .px = 10 };
    moved.y = .{ .px = -20 };
    const list = [_]css.Transform{
        moved,
        function(.perspective, &.{400}),
        function(.rotate3d, &.{ 1, 2, 3, 40 }),
        function(.skew, &.{ 10, 5 }),
        function(.scale3d, &.{ 2, -3, 0.5 }),
    };
    const m = ofList(&list).?;
    try testing.expect(!is2d(m));
    try expectNear(m, recompose(decompose(m).?));
    const n = rotation(0, 1, 0, 70);
    try expectNear(m, mix(m, n, 0).?);
    try expectNear(n, mix(m, n, 1).?);
    // Half way from none to a turn about y: half the turn.
    try expectNear(rotation(0, 1, 0, 35), mix(identity, n, 0.5).?);
    // A singular matrix has no parts.
    try testing.expect(decompose(ofFunction(function(.scale3d, &.{ 1, 0, 1 })).?) == null);
}

test "a 2D matrix taken apart and put together again; a turn the short way round" {
    var m = ofList(&.{ function(.rotate, &.{30}), function(.skew, &.{ 20, 0 }), function(.scale, &.{ -2, 3 }) }).?;
    m[12] = 5;
    m[13] = 7;
    try testing.expect(is2d(m));
    try expectNear(m, recompose2d(decompose2d(m).?));
    // 170 to -170 degrees: through 180, not through 0.
    try expectNear(rotation(0, 0, 1, 180), mix(rotation(0, 0, 1, 170), rotation(0, 0, 1, -170), 0.5).?);
}

test "a turn as a quaternion and back" {
    const back = axisAngleOf(quaternionOf(.{ 0, 2, 0 }, 90).?);
    try testing.expectApproxEqAbs(@as(f64, 90), back.angle, 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 1), back.axis[1], 1e-9);
    const halfway = axisAngleOf(slerp(quaternionOf(.{ 1, 0, 0 }, 90).?, quaternionOf(.{ 0, 1, 0 }, 90).?, 0.5));
    try testing.expectApproxEqAbs(halfway.axis[0], halfway.axis[1], 1e-9);
    try testing.expectApproxEqAbs(@as(f64, 0), halfway.axis[2], 1e-9);
}
