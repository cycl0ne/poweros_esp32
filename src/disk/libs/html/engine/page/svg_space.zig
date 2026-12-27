// SPDX-License-Identifier: MPL-2.0
//! SVG's geometry as html.library needs it to place a `<foreignObject>`
//! drawn in an inline `<svg>` (since 1.59), as Chrome 158 places one:
//! the rest of an SVG's geometry is svg.datatype's, which draws the
//! graphics around it (`inline_svg.Svg`) - and which this follows, so
//! the two meet.
//!
//! **Its size.** A foreignObject's border box is its `width` by its
//! `height` in user units, as they compute - its attributes are their
//! hints (`inline_svg.hintsOf`), and CSS wins -: `auto`, and what is
//! not more than 0, is 0; a percentage is of the nearest viewport's
//! size in user units - its `viewBox`'s where it has one.
//!
//! **Its place** (`place`): from its own space - CSS pixels, its border
//! box's corner at 0, 0 - into the svg's content box: the outer svg's
//! `viewBox` fitted into the content box as its `preserveAspectRatio`
//! says (one without a `viewBox` a unit a pixel, as Chrome draws it,
//! since 1.61 - its file written so, `sizedByPage`), its `transform` after
//! that; then, outermost first, the transform of each element it is in
//! and each nested `<svg>`'s viewport - its `x`, `y`, `width` (100%
//! where none), `height` and `viewBox` -; then its own transform, and
//! its `x` and `y`. A nested `<svg>` whose `overflow` is neither
//! visible nor auto cuts it off at its viewport (`clips`); one of no
//! size, or with a `viewBox` of none, draws nothing of it.
//!
//! **Lengths** in attributes are SVG's: a number, a percentage, or one
//! with a unit - `px`, `in` (96 pixels), `cm`, `mm`, `pt`, `pc`, `em`
//! of the element's font's size, `ex` half that, `rem` 16 pixels.
//!
//! **Transforms.** An element's `transform` attribute in SVG's syntax -
//! `matrix`, `translate`, `scale`, `rotate` (about a point too), `skewX`,
//! `skewY`, spaces or commas between -, an attribute in error none; CSS's
//! `transform` in its place where the style has one, and its
//! `translate`, `rotate` and `scale` before it, about its
//! `transform-origin` in the box its `transform-box` names: SVG's
//! defaults, 0 0 of the viewport (`view-box`); `fill-box` and the
//! others the foreignObject's own border box.
//!
//! Not yet: `fill-box` and the boxes like it of a group (`<g>`, `<a>`,
//! a nested `<svg>`) are taken as an empty box at 0, 0, the bounds of
//! the graphics it holds being svg.datatype's; `ex` is half an `em`, as
//! svg.datatype has it, not the font's x-height Chrome takes; `rem` is
//! 16 pixels, whatever the root's font says; `vw`, `vh` and the like in
//! an attribute are not read; a computed `width` or `height` that is a
//! calculation of more than a sum - `min()`, a product - is taken as its
//! pixels alone; past `max_clips` viewports that cut a foreignObject
//! off, the inner ones are dropped.

const std = @import("std");
const mem = std.mem;
const numeral = @import("numeral");
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;

const tree = @import("../tree.zig");
const box_mod = @import("box.zig");

const Node = tree.Node;
const Matrix = vector.Matrix;

/// The most viewports a foreignObject is cut off at (`Placed.clips`).
pub const max_clips = 8;

/// Where a drawn foreignObject is, its svg laid out (`place`).
pub const Placed = struct {
    /// Its border box's size in user units - CSS pixels before
    /// `matrix` -: its `width` and `height` as computed, 0 for `auto`.
    width: f32 = 0,
    height: f32 = 0,
    /// `Foreign.matrix`.
    matrix: Matrix = .{},
    /// How many of the `clips` given were filled (`Foreign.clips`).
    clip_count: u32 = 0,
};

/// A rectangle: x, y, width, height.
const Rect = [4]f32;

/// Where the foreignObject `fo`, styled `fo_style`, in the `<svg>`
/// `root` through the SVG elements `chain` (`Foreign.chain`), is placed,
/// the svg's content box `content` - width, height - in pixels, its
/// effective zoom `zoom` (`outerView`): its size and matrix, and the
/// viewports that cut it off in `clips`.
/// `geometry`: its style has the geometry properties (`Foreign.
/// geometry`, since 1.79), its `x` and `y` theirs.
pub fn place(root: *const Node, chain: []const box_mod.SvgAncestor, fo: *const Node, fo_style: *const css.Style, content: [2]f32, zoom: f32, clips: *[max_clips]box_mod.SvgClip, geometry: bool) Placed {
    var placed = Placed{};
    const outer = outerView(root, content, zoom);
    var m = outer.matrix;
    var viewport = outer.viewport;
    if (outer.empty) clip(&placed, clips, .{}, .{ 0, 0, 0, 0 });
    for (chain) |a| {
        m = m.then(transformOf(a.node, a.style, viewport, null));
        if (!tree.isNamed(a.node, tree.NS_SVG, "svg")) continue;
        // A nested svg: its viewport, and its viewBox into it.
        const em = a.style.font.size;
        const x = lengthAttribute(a.node, "x", .x, viewport, em) orelse 0;
        const y = lengthAttribute(a.node, "y", .y, viewport, em) orelse 0;
        const w = lengthAttribute(a.node, "width", .x, viewport, em) orelse viewport[0];
        const h = lengthAttribute(a.node, "height", .y, viewport, em) orelse viewport[1];
        if (!(w > 0) or !(h > 0)) {
            clip(&placed, clips, .{}, .{ 0, 0, 0, 0 });
            continue;
        }
        if (!overflowShown(a.style)) clip(&placed, clips, m, .{ x, y, w, h });
        m = m.then(Matrix.translate(x, y));
        viewport = .{ w, h };
        const given = tree.attributeValue(a.node, "viewBox");
        if (viewBoxOf(given)) |box| {
            m = m.then(fitted(box, tree.attributeValue(a.node, "preserveAspectRatio") orelse "", w, h));
            viewport = .{ box[2], box[3] };
        } else if (isEmptyViewBox(given)) {
            clip(&placed, clips, .{}, .{ 0, 0, 0, 0 });
        }
    }
    const em = fo_style.font.size;
    placed.width = sizeOf(fo_style.box.width, viewport[0]);
    placed.height = sizeOf(fo_style.box.height, viewport[1]);
    const at = cornerOf(fo, fo_style, viewport, em, geometry);
    const x = at[0];
    const y = at[1];
    const own = transformOf(fo, fo_style, viewport, .{ x, y, placed.width, placed.height });
    placed.matrix = m.then(own).then(Matrix.translate(x, y));
    return placed;
}

/// An SVG element's own user space, as its `clip-path`, `mask` and
/// `filter` are in it (`userSpace`, since 1.61): from its user units -
/// after its own transform, before a nested `<svg>`'s viewport - into
/// the svg's content box, in pixels; the viewport its percentages are
/// of, in user units; and, for the foreignObject, its border box in
/// them.
pub const Space = struct {
    matrix: Matrix,
    viewport: [2]f32,
    box: ?Rect = null,
};

/// The user space of `chain[k]` - the SVG elements between the `<svg>`
/// `root` and the foreignObject `fo`, styled `fo_style`, as `place`
/// takes them -, or of `fo` itself where `k` is `chain.len`; the svg's
/// content box `content` - width, height - in pixels, its effective
/// zoom `zoom`.
pub fn userSpace(root: *const Node, chain: []const box_mod.SvgAncestor, k: usize, fo: *const Node, fo_style: *const css.Style, content: [2]f32, zoom: f32, geometry: bool) Space {
    const outer = outerView(root, content, zoom);
    var m = outer.matrix;
    var viewport = outer.viewport;
    for (chain[0..@min(k, chain.len)]) |a| {
        m = m.then(transformOf(a.node, a.style, viewport, null));
        if (!tree.isNamed(a.node, tree.NS_SVG, "svg")) continue;
        const em = a.style.font.size;
        const x = lengthAttribute(a.node, "x", .x, viewport, em) orelse 0;
        const y = lengthAttribute(a.node, "y", .y, viewport, em) orelse 0;
        const w = lengthAttribute(a.node, "width", .x, viewport, em) orelse viewport[0];
        const h = lengthAttribute(a.node, "height", .y, viewport, em) orelse viewport[1];
        m = m.then(Matrix.translate(x, y));
        viewport = .{ w, h };
        if (viewBoxOf(tree.attributeValue(a.node, "viewBox"))) |box| {
            m = m.then(fitted(box, tree.attributeValue(a.node, "preserveAspectRatio") orelse "", w, h));
            viewport = .{ box[2], box[3] };
        }
    }
    if (k < chain.len) {
        const a = chain[k];
        return .{ .matrix = m.then(transformOf(a.node, a.style, viewport, null)), .viewport = viewport };
    }
    const em = fo_style.font.size;
    const width = sizeOf(fo_style.box.width, viewport[0]);
    const height = sizeOf(fo_style.box.height, viewport[1]);
    const at = cornerOf(fo, fo_style, viewport, em, geometry);
    const x = at[0];
    const y = at[1];
    const own = transformOf(fo, fo_style, viewport, .{ x, y, width, height });
    return .{ .matrix = m.then(own), .viewport = viewport, .box = .{ x, y, width, height } };
}

/// A foreignObject's `x` and `y` in user units: its style's where it
/// has the geometry properties - a sheet's over the attribute's hint,
/// as Chrome 159 places one -, its attributes' otherwise.
fn cornerOf(fo: *const Node, fo_style: *const css.Style, viewport: [2]f32, em: f32, geometry: bool) [2]f32 {
    if (geometry) {
        const shape = fo_style.shape;
        return .{ geometryOf(shape.x, viewport[0]), geometryOf(shape.y, viewport[1]) };
    }
    return .{ lengthAttribute(fo, "x", .x, viewport, em) orelse 0, lengthAttribute(fo, "y", .y, viewport, em) orelse 0 };
}

/// A geometry property's computed length in user units, a percentage
/// of `basis`; below 0 too.
fn geometryOf(lp: css.LengthPercentage, basis: f32) f32 {
    return switch (lp.kind) {
        .length, .expression => lp.px,
        .percentage, .both => lp.px + lp.percent * basis / 100,
    };
}

/// A viewport `rect` in `matrix` that cuts the foreignObject off; past
/// `max_clips`, an empty one in the last's place, the others dropped.
fn clip(placed: *Placed, clips: *[max_clips]box_mod.SvgClip, matrix: Matrix, rect: Rect) void {
    if (placed.clip_count == max_clips) {
        if (rect[2] == 0 and rect[3] == 0) clips[max_clips - 1] = .{ .matrix = matrix, .rect = rect };
        return;
    }
    clips[placed.clip_count] = .{ .matrix = matrix, .rect = rect };
    placed.clip_count += 1;
}

/// Whether an element's `overflow` shows what it holds past its
/// viewport: visible, or auto, as svg.datatype has it.
fn overflowShown(style: *const css.Style) bool {
    return style.box.overflow_x == .visible or style.box.overflow_x == .auto;
}

/// A `width` or `height` as computed, in user units: a percentage of
/// `basis`; `auto` and the other keywords, and what is not more than
/// 0, 0.
fn sizeOf(size: css.Size, basis: f32) f32 {
    if (size.kind != .length_percentage) return 0;
    const lp = size.value;
    const v = switch (lp.kind) {
        .length, .expression => lp.px,
        .percentage, .both => lp.px + lp.percent * basis / 100,
    };
    return if (v > 0) v else 0;
}

const View = struct {
    /// From the svg's user units to its content box's pixels.
    matrix: Matrix,
    /// Its viewport's size in user units.
    viewport: [2]f32,
    /// A `viewBox` of no size: nothing drawn.
    empty: bool,
};

/// The outer `<svg>` drawn into its content box `content`, as
/// svg.datatype draws its file at a size (`intrinsicIn`): its `viewBox`
/// fitted as its `preserveAspectRatio` says - without one, a unit a
/// pixel, as Chrome 158 draws an inline svg (since 1.61; its file is
/// written without its `width` and `height`, `sizedByPage`), a unit
/// `zoom` pixels - its effective zoom - as Chrome 159 draws one zoomed
/// (since 1.62; its file holds what it draws scaled by it,
/// `inline_svg.Svg.init`) -, its `transform` after that, about its
/// `transform-origin` - by default its middle.
fn outerView(root: *const Node, content: [2]f32, zoom: f32) View {
    const given = tree.attributeValue(root, "viewBox");
    var view = View{ .matrix = .{}, .viewport = content, .empty = isEmptyViewBox(given) };
    if (zoom != 1 and zoom > 0) {
        view.matrix = Matrix.scale(zoom, zoom);
        view.viewport = .{ content[0] / zoom, content[1] / zoom };
    }
    if (viewBoxOf(given)) |b| {
        view.matrix = fitted(b, tree.attributeValue(root, "preserveAspectRatio") orelse "", content[0], content[1]);
        view.viewport = .{ b[2], b[3] };
    }
    const turned = parseTransform(tree.attributeValue(root, "transform") orelse return view) orelse return view;
    const origin = originOf(tree.attributeValue(root, "transform-origin") orelse "50% 50%", content) orelse [2]f32{ content[0] / 2, content[1] / 2 };
    view.matrix = Matrix.translate(origin[0], origin[1]).then(turned).then(Matrix.translate(-origin[0], -origin[1])).then(view.matrix);
    return view;
}

/// From the outer `<svg>` `root`'s user units to its content box's
/// pixels, the box `content` - width, height - in pixels, as `place`
/// begins (since 1.62: where the file the pointer finds its graphics in
/// is drawn half a pixel over, `inline_svg.hitAt`).
pub fn outerMatrix(root: *const Node, content: [2]f32) Matrix {
    return outerView(root, content, 1).matrix;
}

/// Whether an outer `<svg>` is drawn a unit a pixel whatever its box's
/// size, as Chrome 158 draws an inline svg without a `viewBox` - one of
/// four numbers, its width and height more than 0 - (since 1.61): its
/// file is written without its `width` and `height` (`inline_svg`),
/// which svg.datatype would stretch it from as Chrome stretches such a
/// picture, and its natural size is worked out here (`natural`).
pub fn sizedByPage(root: *const Node) bool {
    return viewBoxOf(tree.attributeValue(root, "viewBox")) == null;
}

/// An outer `<svg>`'s natural size where its file is written without
/// its `width` and `height` (`sizedByPage`, since 1.61), as svg.datatype
/// reads a root's (`draw.natural`): each that is a length, not a
/// percentage, more than 0 - an `em` of `em` -, in 64ths of a pixel, the
/// nearest; its ratio theirs where it has both, as 16.16 fixed point
/// over 1, else none. 0 for a side it has none of.
pub fn natural(root: *const Node, em: f32) struct { width: i32 = 0, height: i32 = 0, ratio: ?[2]i64 = null } {
    const w = absoluteAttribute(root, "width", em);
    const h = absoluteAttribute(root, "height", em);
    const sixty_fourths = struct {
        fn of(side: ?f32) i32 {
            const v: f64 = side orelse return 0;
            return @intFromFloat(@round(@min(v, 1 << 20) * 64));
        }
    }.of;
    var ratio: ?[2]i64 = null;
    if (w != null and h != null) {
        const r: f64 = w.? / h.?;
        ratio = .{ @max(1, @as(i64, @intFromFloat(@min(r * 65536, 1 << 31)))), 1 << 16 };
    }
    return .{ .width = sixty_fourths(w), .height = sixty_fourths(h), .ratio = ratio };
}

/// A length attribute of more than 0 not of a percentage - the root's
/// own size -, an em of `em` pixels; null where it is none.
fn absoluteAttribute(node: *const Node, name: []const u8, em: f32) ?f32 {
    const l = lengthOf(tree.attributeValue(node, name) orelse return null) orelse return null;
    if (l.unit == .percent) return null;
    const v = l.resolve(.x, .{ 0, 0 }, em);
    return if (v > 0) v else null;
}

/// An element's transform, from its own units into its parent's, as
/// svg.datatype has it (`transformOf`): its `transform` attribute, or
/// CSS's `transform` where its style has one, after CSS's `translate`,
/// `rotate` and `scale`, all about its `transform-origin` in the box its
/// `transform-box` names - `viewport` at 0, 0 for `view-box`, `own` for
/// the others (an empty box where null).
fn transformOf(node: *const Node, style: *const css.Style, viewport: [2]f32, own: ?Rect) Matrix {
    var m = parseTransform(tree.attributeValue(node, "transform") orelse "") orelse Matrix{};
    const box = style.box;
    const e = style.effects;
    if (box.transform_count == 0 and e.translate.none and e.rotate.none and e.scale.none and m.isIdentity()) return m;
    const reference: Rect = if (e.transform_box == .view_box) .{ 0, 0, viewport[0], viewport[1] } else own orelse .{ 0, 0, 0, 0 };
    const size = [2]f32{ reference[2], reference[3] };
    if (box.transform_count != 0) m = cssTransform(box.transforms.?[0..box.transform_count], size);
    var before = Matrix{};
    if (!e.translate.none) before = Matrix.translate(e.translate.x.of(size[0]), e.translate.y.of(size[1]));
    // A turn about an axis out of the plane is left for depth, as
    // svg.datatype leaves it.
    if (!e.rotate.none and e.rotate.axis[0] == 0 and e.rotate.axis[1] == 0) {
        before = before.then(Matrix.rotate(if (e.rotate.axis[2] < 0) -e.rotate.angle else e.rotate.angle));
    }
    if (!e.scale.none) before = before.then(Matrix.scale(e.scale.factors[0], e.scale.factors[1]));
    m = before.then(m);
    const origin = box.transform_origin;
    const ox = reference[0] + origin.x.of(size[0]);
    const oy = reference[1] + origin.y.of(size[1]);
    return Matrix.translate(ox, oy).then(m).then(Matrix.translate(-ox, -oy));
}

/// CSS's transform functions, a percentage of `size`; those of depth
/// flattened as a browser flattens them, as svg.datatype has them.
fn cssTransform(list: []const css.Transform, size: [2]f32) Matrix {
    var m = Matrix{};
    for (list) |f| {
        const v = f.values;
        const one: Matrix = switch (f.kind) {
            .matrix => .{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] },
            .translate, .translate3d => Matrix.translate(f.x.of(size[0]), f.y.of(size[1])),
            .scale, .scale3d => Matrix.scale(v[0], v[1]),
            .rotate => Matrix.rotate(v[0]),
            .skew => .{ .b = @tan(v[1] * std.math.pi / 180), .c = @tan(v[0] * std.math.pi / 180) },
            .matrix3d => .{ .a = v[0], .b = v[1], .c = v[4], .d = v[5], .e = v[12], .f = v[13] },
            .rotate3d => flatRotation(v[0], v[1], v[2], v[3]),
            else => .{},
        };
        m = m.then(one);
    }
    return m;
}

/// `rotate3d()`'s turn seen with no depth (CSS Transforms 2's matrix,
/// its part across and down); none about an axis of no length.
fn flatRotation(x: f32, y: f32, z: f32, degrees: f32) Matrix {
    const length = @sqrt(x * x + y * y + z * z);
    if (!(length > 0)) return .{};
    const ux = x / length;
    const uy = y / length;
    const uz = z / length;
    const half = degrees * std.math.pi / 360;
    const sc = @sin(half) * @cos(half);
    const sq = @sin(half) * @sin(half);
    return .{
        .a = 1 - 2 * (uy * uy + uz * uz) * sq,
        .b = 2 * (ux * uy * sq + uz * sc),
        .c = 2 * (ux * uy * sq - uz * sc),
        .d = 1 - 2 * (ux * ux + uz * uz) * sq,
    };
}

// --- what attributes hold ---------------------------------------------------------------

const space_characters = " \t\n\r\x0C";

/// Numbers and words one after another, spaces and commas between.
pub const Scanner = struct {
    text: []const u8,
    at: usize = 0,

    fn skipSpace(s: *Scanner) void {
        while (s.at < s.text.len and mem.indexOfScalar(u8, space_characters, s.text[s.at]) != null) s.at += 1;
    }

    /// Spaces, one comma if there is one, spaces.
    pub fn skipSeparator(s: *Scanner) void {
        s.skipSpace();
        if (s.at < s.text.len and s.text[s.at] == ',') s.at += 1;
        s.skipSpace();
    }

    pub fn done(s: *Scanner) bool {
        s.skipSpace();
        return s.at >= s.text.len;
    }

    /// The character `c` next, past spaces; false, nothing moved, where
    /// it is not.
    fn take(s: *Scanner, c: u8) bool {
        s.skipSpace();
        if (s.at < s.text.len and s.text[s.at] == c) {
            s.at += 1;
            return true;
        }
        return false;
    }

    /// A number: a sign, digits with a point among them, an exponent.
    pub fn number(s: *Scanner) ?f32 {
        s.skipSpace();
        const t = s.text;
        var i = s.at;
        if (i < t.len and (t[i] == '+' or t[i] == '-')) i += 1;
        const from = i;
        while (i < t.len and std.ascii.isDigit(t[i])) i += 1;
        var digits = i > from;
        if (i < t.len and t[i] == '.') {
            i += 1;
            const after = i;
            while (i < t.len and std.ascii.isDigit(t[i])) i += 1;
            digits = digits or i > after;
        }
        if (!digits) return null;
        if (i < t.len and (t[i] == 'e' or t[i] == 'E')) {
            var j = i + 1;
            if (j < t.len and (t[j] == '+' or t[j] == '-')) j += 1;
            const exponent = j;
            while (j < t.len and std.ascii.isDigit(t[j])) j += 1;
            if (j > exponent) i = j;
        }
        const v = numeral.readSingle(t[s.at..i]) orelse return null;
        if (!std.math.isFinite(v)) return null;
        s.at = i;
        return v;
    }

    /// Letters, or `%`, right after what came before: a unit.
    fn unit(s: *Scanner) []const u8 {
        const from = s.at;
        while (s.at < s.text.len and (std.ascii.isAlphabetic(s.text[s.at]) or s.text[s.at] == '%')) s.at += 1;
        return s.text[from..s.at];
    }

    /// A word of letters, digits and `-`, past spaces.
    fn word(s: *Scanner) []const u8 {
        s.skipSpace();
        const from = s.at;
        while (s.at < s.text.len and (std.ascii.isAlphanumeric(s.text[s.at]) or s.text[s.at] == '-')) s.at += 1;
        return s.text[from..s.at];
    }
};

pub const Axis = enum { x, y };

/// An SVG length: a number of a unit.
pub const Length = struct {
    value: f32,
    unit: enum { px, percent, em, ex, rem },

    /// In user units: a percentage of `viewport`'s side along `axis`,
    /// an em of `em`.
    pub fn resolve(l: Length, axis: Axis, viewport: [2]f32, em: f32) f32 {
        return switch (l.unit) {
            .px => l.value,
            .percent => l.value * (if (axis == .x) viewport[0] else viewport[1]) / 100,
            .em => l.value * em,
            .ex => l.value * em / 2,
            .rem => l.value * 16,
        };
    }
};

/// A value that is one length, spaces around it; null for another.
pub fn lengthOf(text: []const u8) ?Length {
    var s = Scanner{ .text = text };
    const n = s.number() orelse return null;
    const u = s.unit();
    if (!s.done()) return null;
    if (u.len == 0 or std.ascii.eqlIgnoreCase(u, "px")) return .{ .value = n, .unit = .px };
    if (mem.eql(u8, u, "%")) return .{ .value = n, .unit = .percent };
    if (std.ascii.eqlIgnoreCase(u, "em")) return .{ .value = n, .unit = .em };
    if (std.ascii.eqlIgnoreCase(u, "ex")) return .{ .value = n, .unit = .ex };
    if (std.ascii.eqlIgnoreCase(u, "rem")) return .{ .value = n, .unit = .rem };
    const per: f32 = if (std.ascii.eqlIgnoreCase(u, "in"))
        96
    else if (std.ascii.eqlIgnoreCase(u, "cm"))
        96.0 / 2.54
    else if (std.ascii.eqlIgnoreCase(u, "mm"))
        96.0 / 25.4
    else if (std.ascii.eqlIgnoreCase(u, "q"))
        96.0 / 101.6
    else if (std.ascii.eqlIgnoreCase(u, "pt"))
        96.0 / 72.0
    else if (std.ascii.eqlIgnoreCase(u, "pc"))
        16
    else
        return null;
    return .{ .value = n * per, .unit = .px };
}

/// An element's length attribute `name` in user units; null where it
/// is none or not a length.
fn lengthAttribute(node: *const Node, name: []const u8, axis: Axis, viewport: [2]f32, em: f32) ?f32 {
    const l = lengthOf(tree.attributeValue(node, name) orelse return null) orelse return null;
    return l.resolve(axis, viewport, em);
}

/// A `viewBox`: four numbers, its width and height more than 0; null
/// for none, or one in error.
fn viewBoxOf(text: ?[]const u8) ?Rect {
    const v = fourNumbers(text orelse return null) orelse return null;
    if (!(v[2] > 0) or !(v[3] > 0)) return null;
    return v;
}

/// A `viewBox` of four numbers whose width or height is 0, neither
/// below: one that draws nothing.
fn isEmptyViewBox(text: ?[]const u8) bool {
    const v = fourNumbers(text orelse return false) orelse return false;
    return v[2] >= 0 and v[3] >= 0 and (v[2] == 0 or v[3] == 0);
}

fn fourNumbers(text: []const u8) ?Rect {
    var s = Scanner{ .text = text };
    var v: Rect = undefined;
    for (&v, 0..) |*n, i| {
        if (i > 0) s.skipSeparator();
        n.* = s.number() orelse return null;
    }
    return if (s.done()) v else null;
}

/// The `viewBox` `box` fitted into `width` by `height` as
/// `preserveAspectRatio` says (`aspect`): stretched (`none`), or scaled
/// the same both ways to fit inside (`meet`, the default) or to cover
/// (`slice`), and moved to one side, the middle or the other.
fn fitted(box: Rect, aspect: []const u8, width: f32, height: f32) Matrix {
    var s = Scanner{ .text = aspect };
    var alignment = s.word();
    if (mem.eql(u8, alignment, "defer")) alignment = s.word();
    const slice = mem.eql(u8, s.word(), "slice");
    var sx = width / box[2];
    var sy = height / box[3];
    if (mem.eql(u8, alignment, "none")) return Matrix.scale(sx, sy).then(Matrix.translate(-box[0], -box[1]));
    const scale = if (slice) @max(sx, sy) else @min(sx, sy);
    sx = scale;
    sy = scale;
    // xMinYMin to xMaxYMax; any other is xMidYMid.
    var ax: f32 = 0.5;
    var ay: f32 = 0.5;
    if (alignment.len == 8 and alignment[0] == 'x' and alignment[4] == 'Y') {
        ax = sideOf(alignment[1..4]) orelse 0.5;
        ay = sideOf(alignment[5..8]) orelse 0.5;
    }
    const tx = (width - box[2] * sx) * ax;
    const ty = (height - box[3] * sy) * ay;
    return Matrix.translate(tx, ty).then(Matrix.scale(sx, sy)).then(Matrix.translate(-box[0], -box[1]));
}

fn sideOf(word: []const u8) ?f32 {
    if (mem.eql(u8, word, "Min")) return 0;
    if (mem.eql(u8, word, "Mid")) return 0.5;
    if (mem.eql(u8, word, "Max")) return 1;
    return null;
}

/// A `transform` attribute in SVG's syntax, its parts applied right to
/// left; null for one in error, which is none.
pub fn parseTransform(text: []const u8) ?Matrix {
    var s = Scanner{ .text = text };
    var m = Matrix{};
    while (true) {
        s.skipSeparator();
        if (s.at >= s.text.len) return m;
        const name = s.word();
        if (!s.take('(')) return null;
        var v: [6]f32 = undefined;
        var n: usize = 0;
        while (!s.take(')')) {
            if (n == 6) return null;
            if (n > 0) s.skipSeparator();
            v[n] = s.number() orelse return null;
            n += 1;
        }
        const part: Matrix = if (mem.eql(u8, name, "matrix") and n == 6)
            .{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] }
        else if (mem.eql(u8, name, "translate") and (n == 1 or n == 2))
            Matrix.translate(v[0], if (n == 2) v[1] else 0)
        else if (mem.eql(u8, name, "scale") and (n == 1 or n == 2))
            Matrix.scale(v[0], if (n == 2) v[1] else v[0])
        else if (mem.eql(u8, name, "rotate") and n == 1)
            Matrix.rotate(v[0])
        else if (mem.eql(u8, name, "rotate") and n == 3)
            Matrix.translate(v[1], v[2]).then(Matrix.rotate(v[0])).then(Matrix.translate(-v[1], -v[2]))
        else if (mem.eql(u8, name, "skewX") and n == 1)
            .{ .c = @tan(v[0] * std.math.pi / 180) }
        else if (mem.eql(u8, name, "skewY") and n == 1)
            .{ .b = @tan(v[0] * std.math.pi / 180) }
        else
            return null;
        m = m.then(part);
    }
}

/// A `transform-origin` attribute: one or two of `left`, `center`,
/// `right`, `top`, `bottom` and lengths, a percentage of `size`; a side
/// not given the middle. Null for one in error.
fn originOf(text: []const u8, size: [2]f32) ?[2]f32 {
    var words = mem.tokenizeAny(u8, text, " \t\n\r\x0C,");
    var origin = [2]f32{ size[0] / 2, size[1] / 2 };
    var count: usize = 0;
    while (words.next()) |word| : (count += 1) {
        if (count == 2) return null;
        if (mem.eql(u8, word, "left")) {
            origin[0] = 0;
        } else if (mem.eql(u8, word, "right")) {
            origin[0] = size[0];
        } else if (mem.eql(u8, word, "top")) {
            origin[1] = 0;
        } else if (mem.eql(u8, word, "bottom")) {
            origin[1] = size[1];
        } else if (!mem.eql(u8, word, "center")) {
            const l = lengthOf(word) orelse return null;
            const axis: Axis = if (count == 0) .x else .y;
            origin[@intFromEnum(axis)] = l.resolve(axis, size, 16);
        }
    }
    return origin;
}
