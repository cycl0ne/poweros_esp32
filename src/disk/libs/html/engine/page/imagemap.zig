// SPDX-License-Identifier: MIT
//! Image maps (HTML's §4.8.14 and §4.8.15, since 1.75): an `<img>`'s
//! `usemap` names a `<map>` - the first in its tree whose `name`, else
//! whose `id`, is the name after its `#`, as Chrome 159 finds it -, whose
//! `<area>`s are its parts: a point on the picture is on the first area
//! whose shape holds it - its `coords` in CSS pixels from the top left
//! of the picture's content box -, and an area is a link, focused and
//! pressed as one.
//!
//! The shapes as HTML reads them: `rect` (the default, and any word it
//! does not know) of two corners, `circle` of a centre and a radius,
//! `poly` of its corners - a last odd number dropped -, `default` the
//! whole picture; an area of too few numbers is no shape. `coords` is
//! read as HTML's list of floating-point numbers.
const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const tree = @import("../tree.zig");

const Node = tree.Node;

/// The most numbers of an area's `coords` read: a polygon of 64
/// corners, kept small for the stacks the library runs on.
const most_coords = 128;

/// The `<map>` an `<img>`'s `usemap` names; null for none.
pub fn mapOf(img: *const Node) ?*const Node {
    if (!tree.isHtml(img, .img)) return null;
    const v = tree.attributeValue(img, "usemap") orelse return null;
    const hash = mem.indexOfScalar(u8, v, '#') orelse return null;
    const name = v[hash + 1 ..];
    if (name.len == 0) return null;
    const top = tree.rootOf(img);
    var by_id: ?*const Node = null;
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (!tree.isHtml(n, .map)) continue;
        if (tree.attributeValue(n, "name")) |nm| if (mem.eql(u8, nm, name)) return n;
        if (by_id == null) if (tree.attributeValue(n, "id")) |id| if (mem.eql(u8, id, name)) {
            by_id = n;
        };
    }
    return by_id;
}

/// An area's shape, in CSS pixels from the picture's content box.
pub const Shape = union(enum) {
    rect: [4]f32,
    circle: [3]f32,
    poly: struct { points: [most_coords]f32, count: usize },
    whole,
};

/// What `area`'s `shape` and `coords` make; null for no shape.
pub fn shapeOf(area: *const Node, shape: *Shape) bool {
    const kind = mem.trim(u8, tree.attributeValue(area, "shape") orelse "rect", " \t\n\r\x0C");
    var numbers: [most_coords]f32 = undefined;
    const count = coordsOf(tree.attributeValue(area, "coords") orelse "", &numbers);
    if (ascii.eqlIgnoreCase(kind, "default")) {
        shape.* = .whole;
        return true;
    }
    if (ascii.eqlIgnoreCase(kind, "circle") or ascii.eqlIgnoreCase(kind, "circ")) {
        if (count < 3 or numbers[2] <= 0) return false;
        shape.* = .{ .circle = .{ numbers[0], numbers[1], numbers[2] } };
        return true;
    }
    if (ascii.eqlIgnoreCase(kind, "poly") or ascii.eqlIgnoreCase(kind, "polygon")) {
        if (count < 6) return false;
        shape.* = .{ .poly = .{ .points = undefined, .count = count - count % 2 } };
        @memcpy(shape.poly.points[0..shape.poly.count], numbers[0..shape.poly.count]);
        return true;
    }
    if (count < 4) return false;
    shape.* = .{ .rect = .{ @min(numbers[0], numbers[2]), @min(numbers[1], numbers[3]), @max(numbers[0], numbers[2]), @max(numbers[1], numbers[3]) } };
    return true;
}

/// HTML's rules for parsing a list of floating-point numbers, into
/// `out`: how many.
fn coordsOf(text: []const u8, out: []f32) usize {
    var n: usize = 0;
    var at: usize = 0;
    const sep = " ,;\t\n\r\x0C";
    while (at < text.len and mem.indexOfScalar(u8, sep, text[at]) != null) at += 1;
    while (at < text.len and n < out.len) {
        // Up to the next separator: a number at its start, else 0.
        const start = at;
        while (at < text.len and mem.indexOfScalar(u8, sep, text[at]) == null) at += 1;
        out[n] = leadingNumber(text[start..at]);
        n += 1;
        while (at < text.len and mem.indexOfScalar(u8, sep, text[at]) != null) at += 1;
    }
    return n;
}

fn leadingNumber(word: []const u8) f32 {
    var end: usize = 0;
    if (end < word.len and (word[end] == '-' or word[end] == '+')) end += 1;
    while (end < word.len and ascii.isDigit(word[end])) end += 1;
    if (end < word.len and word[end] == '.') {
        end += 1;
        while (end < word.len and ascii.isDigit(word[end])) end += 1;
    }
    if (end < word.len and (word[end] == 'e' or word[end] == 'E')) {
        var e = end + 1;
        if (e < word.len and (word[e] == '-' or word[e] == '+')) e += 1;
        if (e < word.len and ascii.isDigit(word[e])) {
            while (e < word.len and ascii.isDigit(word[e])) e += 1;
            end = e;
        }
    }
    return std.fmt.parseFloat(f32, word[0..end]) catch 0;
}

/// Whether `shape` holds the point (`x`, `y`), in CSS pixels from the
/// picture's content box, `width` by `height`.
pub fn holds(shape: *const Shape, x: f32, y: f32, width: f32, height: f32) bool {
    return switch (shape.*) {
        .whole => x >= 0 and y >= 0 and x < width and y < height,
        .rect => |r| x >= r[0] and y >= r[1] and x < r[2] and y < r[3],
        .circle => |c| (x - c[0]) * (x - c[0]) + (y - c[1]) * (y - c[1]) <= c[2] * c[2],
        .poly => |p| inPolygon(p.points[0..p.count], x, y),
    };
}

/// The even-odd rule, as Blink's `Path::Contains` takes an area's.
fn inPolygon(points: []const f32, x: f32, y: f32) bool {
    var inside = false;
    const n = points.len / 2;
    var j = n - 1;
    for (0..n) |i| {
        const xi = points[2 * i];
        const yi = points[2 * i + 1];
        const xj = points[2 * j];
        const yj = points[2 * j + 1];
        if ((yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside;
        j = i;
    }
    return inside;
}

/// The first area of `img`'s map whose shape holds the point (`x`, `y`)
/// in CSS pixels from its content box, `width` by `height`; null for
/// none.
pub noinline fn areaAt(img: *const Node, x: f32, y: f32, width: f32, height: f32) ?*const Node {
    const map = mapOf(img) orelse return null;
    var shape: Shape = undefined;
    var at = map.first;
    while (at) |n| : (at = tree.nextInTree(n, map)) {
        if (!tree.isHtml(n, .area)) continue;
        if (!shapeOf(n, &shape)) continue;
        if (holds(&shape, x, y, width, height)) return n;
    }
    return null;
}

/// The box round an area's shape, in CSS pixels from the picture's
/// content box, `width` by `height`: left, top, right, bottom.
pub noinline fn bounds(area: *const Node, width: f32, height: f32) ?[4]f32 {
    var shape: Shape = undefined;
    if (!shapeOf(area, &shape)) return null;
    return switch (shape) {
        .whole => .{ 0, 0, width, height },
        .rect => |r| r,
        .circle => |c| .{ c[0] - c[2], c[1] - c[2], c[0] + c[2], c[1] + c[2] },
        .poly => |p| blk: {
            var b = [4]f32{ std.math.inf(f32), std.math.inf(f32), -std.math.inf(f32), -std.math.inf(f32) };
            var i: usize = 0;
            while (i + 1 < p.count) : (i += 2) {
                b[0] = @min(b[0], p.points[i]);
                b[1] = @min(b[1], p.points[i + 1]);
                b[2] = @max(b[2], p.points[i]);
                b[3] = @max(b[3], p.points[i + 1]);
            }
            break :blk b;
        },
    };
}

/// The `<img>` whose map holds `area` - the first in its tree that uses
/// it -; null for none.
pub fn imageOf(area: *const Node) ?*const Node {
    var map: ?*const Node = area.parent;
    while (map) |m| : (map = m.parent) {
        if (tree.isHtml(m, .map)) break;
    }
    const m = map orelse return null;
    const top = tree.rootOf(area);
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (tree.isHtml(n, .img) and mapOf(n) == m) return n;
    }
    return null;
}

test "an area's shapes and the point on them" {
    var numbers: [8]f32 = undefined;
    try std.testing.expectEqual(@as(usize, 4), coordsOf(" 1, 2;3 4px", &numbers));
    try std.testing.expectEqual(@as(f32, 4), numbers[3]);
    const tri = [_]f32{ 0, 0, 10, 0, 0, 10 };
    try std.testing.expect(inPolygon(&tri, 2, 2));
    try std.testing.expect(!inPolygon(&tri, 8, 8));
}
