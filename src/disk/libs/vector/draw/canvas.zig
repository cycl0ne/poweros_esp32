// SPDX-License-Identifier: MIT
//! A canvas: the caller's pens and the drawing's working memory for them -
//! the coverage of a band of rows, the points of the contour being drawn,
//! a gradient's colours, the dash being cut, and the layers pushed.
//!
//! **Bands.** The coverage is summed a band of rows at a time, not over the
//! whole canvas: a fill or a stroke is drawn once a band, each time from
//! its path, and laid down before the next. A band holds at most
//! `band_floats` floats (512 KiB), so a canvas of 360 by 360 - the
//! largest a Lottie frame is drawn - is one band, and one of 1024 by 1024
//! is nine of 113 rows rather than 4 MiB of coverage at once. Only the
//! bands the path can reach are drawn. A stroke whose pieces were left
//! overlapping (`stroke.zig`) is drawn again from that band on in
//! `overlap_strips` strips a row (since 1.5), bands of as many times
//! fewer rows: an overlap at its edge is counted once.
//!
//! **Laid down by coverage**: a pixel's share of the shape times the
//! paint's opacity is how much of the paint goes over what the pen held,
//! the pens being 0xAARRGGBB and not premultiplied. A gradient's colour
//! comes from a ramp of 256 made once a fill (`gradient.zig`), and an
//! image's from its pixels round where the pixel falls in it (`image.zig`,
//! since 1.4; placed with depth, perspective-correct, since 1.7). Since
//! 1.8 a row of one strip is laid run by run (`layRow`): where a cell
//! adds nothing the coverage is what it was, a pixel the shape does not
//! cover passed with no arithmetic, and a solid colour laid whole with
//! no clip filled over the run - the same pens as pixel by pixel.
//!
//! **Layers** (since 1.1). A layer is pens of its own, the canvas's size
//! and clear, that everything drawn goes onto until it is popped; then
//! what was drawn on it is put down on what is under it at the layer's
//! opacity, so shapes in it that overlap are not seen through each
//! other. Without the memory for one, its opacity goes into every paint
//! drawn until it is popped instead - wrong only where those overlap.
//!
//! **Clips and masks** (since 1.3). A clip is a byte a pixel, the
//! canvas's size: how much of what is drawn shows there. One made from a
//! path is the path's coverage (`pushClip`); a mask is a layer drawn on
//! and then turned into one - its coverage, or its colours' luminance
//! times it, or either the other way round (`beginMask`, `endMask`).
//! Either is made inside the clip under it, multiplied by it, and goes
//! with the layer it was pushed on: what is drawn on that layer shows
//! through it, and so does a layer put down on it, once. What is drawn
//! on a layer pushed after the clip is not clipped until that layer is
//! put down - so a group drawn on a layer of its own goes through a mask
//! as a whole, as SVG has it. A clip with no memory clips nothing more
//! than the one under it: drawn whole rather than not at all.
//!
//! **Blurs** (since 1.4). A layer's pens can be blurred before it is put
//! down (`blurLayer`, `blur.zig`): SVG's `feGaussianBlur` of what a group
//! drew.
//!
//! **Blend modes and filters** (since 1.5). A layer is put down in a
//! blend mode (`pushBlendLayer`, `blend.zig`): its colours mixed with
//! those under it, premultiplied, as CSS's `mix-blend-mode` has it. And
//! a layer's pens go through a filter of SVG's primitives before it is
//! put down (`filterLayer`, `filter.zig`), what the filter makes taking
//! the place of what was drawn.
//!
//! **Paints' flags** (since 1.5): a shape's edges can be laid down
//! whole or not at all, by whether the shape covers a pixel's middle -
//! more than half of it - rather than smoothed; an image read at the
//! pixel nearest rather than between four; a gradient's stops mixed in
//! linear light. A clip can be cut so too (`RULEF_ALIASED`), and a
//! mask's luminance taken in linear light. An edge through a pixel's
//! middle leaves it to the side right of or below the edge: the shape
//! is moved a hair that way first (`tie`).

const sdk = @import("sdk");
const vector = sdk.vector;
const Pen = sdk.graphics.Pen;
const P = vector.Point;
const Matrix = vector.Matrix;
const memory_ = @import("memory.zig");
const Memory = memory_.Memory;
const List = memory_.List;
const Path = @import("path.zig").Path;
const flatten = @import("flatten.zig");
const coverage_ = @import("coverage.zig");
const Coverage = coverage_.Coverage;
const stroke_ = @import("stroke.zig");
const gradient = @import("gradient.zig");
const image = @import("image.zig");
const blur = @import("blur.zig");
const blend = @import("blend.zig");
const filter = @import("filter.zig");
const dash_ = @import("dash.zig");

/// The most floats a band of coverage holds.
pub const band_floats: usize = 128 * 1024;

/// Strips a row of a stroke whose pieces overlap: a pixel at its edge out
/// by at most an eighth.
pub const overlap_strips: u32 = 4;

pub const Canvas = struct {
    memory: Memory,
    width: u32,
    height: u32,
    pens: ?[*]Pen = null,
    bytes_per_row: u32 = 0,
    /// A band's coverage, cleared between draws.
    acc: []f32,
    band_rows: u32,
    /// The points of the contour being drawn, and whether each is inside
    /// a curve.
    points: List(P) = .{},
    smooth: List(bool) = .{},
    /// A gradient's colours, made for every fill or stroke it paints; the
    /// room for them taken the first time.
    ramp: ?*gradient.Ramp = null,
    /// The dash being cut, and a closed contour's first.
    dash: List(P) = .{},
    dash_smooth: List(bool) = .{},
    dash_first: List(P) = .{},
    dash_first_smooth: List(bool) = .{},
    /// The layers pushed, the innermost last, and the pushes past the
    /// most, which hold nothing.
    layers: [vector.MAX_LAYERS]Layer = undefined,
    depth: u32 = 0,
    beyond: u32 = 0,
    /// Masks begun past the most layers: what is drawn until they end is
    /// not seen.
    muted: u32 = 0,
    /// The clips pushed, the innermost last, and the pushes past the
    /// most.
    clips: [vector.MAX_CLIPS]Clip = undefined,
    clip_depth: u32 = 0,
    clip_beyond: u32 = 0,

    /// A canvas `width` by `height`, its band cleared; null without the
    /// memory, or for a size of nothing.
    pub fn create(memory: Memory, width: u32, height: u32) ?*Canvas {
        if (width == 0 or height == 0 or width > 1 << 20 or height > 1 << 20) return null;
        const stride: usize = @as(usize, width) + 2;
        const rows: u32 = @intCast(@min(@max(band_floats / stride, 1), height));
        const acc = memory.alloc(f32, stride * rows) orelse return null;
        @memset(acc, 0);
        const canvas = memory.create(Canvas) orelse {
            memory.free(f32, acc);
            return null;
        };
        canvas.* = .{ .memory = memory, .width = width, .height = height, .acc = acc, .band_rows = rows };
        return canvas;
    }

    pub fn destroy(canvas: *Canvas) void {
        const memory = canvas.memory;
        while (canvas.depth > 0) {
            canvas.depth -= 1;
            if (canvas.layers[canvas.depth].pens) |pens| memory.free(Pen, pens);
        }
        while (canvas.clip_depth > 0) {
            canvas.clip_depth -= 1;
            if (canvas.clips[canvas.clip_depth].cover) |cover| memory.free(u8, cover);
        }
        memory.free(f32, canvas.acc);
        canvas.points.deinit(memory);
        canvas.smooth.deinit(memory);
        canvas.dash.deinit(memory);
        canvas.dash_smooth.deinit(memory);
        canvas.dash_first.deinit(memory);
        canvas.dash_first_smooth.deinit(memory);
        if (canvas.ramp) |ramp| memory.destroy(gradient.Ramp, ramp);
        memory.destroy(Canvas, canvas);
    }

    pub fn setPens(canvas: *Canvas, pens: ?[*]Pen, bytes_per_row: u32) void {
        canvas.pens = pens;
        canvas.bytes_per_row = if (bytes_per_row == 0) canvas.width * 4 else bytes_per_row;
    }

    /// The path filled through `matrix` in `paint`, by `rule`.
    pub fn fill(canvas: *Canvas, path: *const Path, matrix: Matrix, paint: *const vector.Paint, rule: u32) i32 {
        var result: i32 = if (path.failed) vector.VECTORERR_NOMEM else vector.VECTOR_OK;
        const target = canvas.drawTarget();
        if (target.pens == null) return result;
        const look = canvas.lookOf(paint, matrix, target.fade, &result) orelse return result;
        const shape = tied(matrix, look.aliased);
        const span = canvas.rowsOf(path, shape, 0) orelse return result;
        var top = span.first;
        while (top < span.end) : (top += canvas.band_rows) {
            var coverage = canvas.band(top, 1);
            if (!flatten.contours(path, flatten.Flatten.fill(shape), &canvas.points, &canvas.smooth, canvas.memory, &coverage, filled)) result = vector.VECTORERR_NOMEM;
            canvas.lay(&coverage, &look, rule & 0xFF == vector.RULE_EVENODD, target);
        }
        return result;
    }

    /// The path stroked in its own units, dashed when the stroke says so,
    /// then through `matrix`, in `paint`.
    pub fn stroke(canvas: *Canvas, path: *const Path, matrix: Matrix, paint: *const vector.Paint, how: *const vector.Stroke) i32 {
        var result: i32 = if (path.failed) vector.VECTORERR_NOMEM else vector.VECTOR_OK;
        const target = canvas.drawTarget();
        if (target.pens == null) return result;
        const pieces = stroke_.How.of(how);
        if (pieces.half * matrix.size() <= 0.01) return result;
        const look = canvas.lookOf(paint, matrix, target.fade, &result) orelse return result;
        const pattern = dash_.Pattern.of(how);
        // As far as a piece reaches past the path: a miter at its longest,
        // a square cap's corner, through the matrix at its most stretching.
        const reach = pieces.half * stretch(matrix) * @max(pieces.miter_limit, 1.5) + 1;
        const shape = tied(matrix, look.aliased);
        const span = canvas.rowsOf(path, shape, reach) orelse return result;
        var strips: u32 = 1;
        var top = span.first;
        while (top < span.end) {
            var coverage = canvas.band(top, strips);
            var stroker = Stroker{ .sink = stroke_.Sink.of(&coverage, shape), .how = pieces };
            if (pattern) |dashes| stroker.dasher = .{
                .pattern = dashes,
                .memory = canvas.memory,
                .dash = &canvas.dash,
                .dash_smooth = &canvas.dash_smooth,
                .first = &canvas.dash_first,
                .first_smooth = &canvas.dash_first_smooth,
            };
            if (!flatten.contours(path, flatten.Flatten.stroke(shape), &canvas.points, &canvas.smooth, canvas.memory, &stroker, Stroker.emit)) result = vector.VECTORERR_NOMEM;
            if (stroker.dasher) |d| if (d.failed) {
                result = vector.VECTORERR_NOMEM;
            };
            // Pieces left overlapping count the stroke's edge twice where
            // they meet: this band again, and the rest, in strips.
            if (strips == 1 and stroker.sink.overlapped and canvas.band_rows >= overlap_strips) {
                coverage.clear();
                strips = overlap_strips;
                continue;
            }
            canvas.lay(&coverage, &look, false, target);
            top = coverage.band_end / strips;
        }
        return result;
    }

    /// What is drawn from now on goes onto a layer of its own until
    /// `popLayer`, which puts it down at `opacity`.
    pub fn pushLayer(canvas: *Canvas, opacity: f32) i32 {
        if (canvas.depth == vector.MAX_LAYERS) {
            canvas.beyond += 1;
            return vector.VECTORERR_DEPTH;
        }
        const pens = canvas.memory.alloc(Pen, @as(usize, canvas.width) * canvas.height);
        if (pens) |all| @memset(all, 0);
        canvas.layers[canvas.depth] = .{ .pens = pens, .opacity = if (opacity > 0) @min(opacity, 1) else 0, .mask = false };
        canvas.depth += 1;
        return if (pens == null) vector.VECTORERR_NOMEM else vector.VECTOR_OK;
    }

    /// `pushLayer`, the layer put down in blend mode `mode` (`BLEND_*`).
    pub fn pushBlendLayer(canvas: *Canvas, opacity: f32, mode: u32) i32 {
        const pushed = canvas.depth;
        const result = canvas.pushLayer(opacity);
        if (canvas.depth > pushed) canvas.layers[pushed].blend = if (mode <= vector.BLEND_XOR) mode else vector.BLEND_NORMAL;
        return result;
    }

    /// `pushBlendLayer`, the layer starting as a copy of what lies under
    /// it (since 1.6): of the layer under it, as far as that was drawn
    /// on, or of all of the caller's pens. CSS's `backdrop-filter` -
    /// the copy filtered (`filterLayer`) and put down again.
    pub fn pushBackdropLayer(canvas: *Canvas, opacity: f32, mode: u32) i32 {
        const under = canvas.drawTarget();
        const pushed = canvas.depth;
        const result = canvas.pushBlendLayer(opacity, mode);
        if (canvas.depth == pushed) return result;
        const layer = &canvas.layers[pushed];
        const own = layer.pens orelse return result;
        if (under.pens == null) return result;
        var top: u32 = 0;
        var bottom = canvas.height;
        var left: u32 = 0;
        var right = canvas.width;
        if (under.layer) |below| {
            top = below.top;
            bottom = @min(below.bottom, canvas.height);
            left = below.left;
            right = @min(below.right, canvas.width);
        }
        if (top >= bottom or left >= right) return result;
        var y = top;
        while (y < bottom) : (y += 1) {
            const row = rowOf(under, y);
            @memcpy(own[@as(usize, y) * canvas.width + left ..][0 .. right - left], row[left..right]);
        }
        layer.mark(top, bottom, left, right);
        return result;
    }

    /// The last layer pushed put down on what is under it, and given back.
    pub fn popLayer(canvas: *Canvas) void {
        if (canvas.beyond > 0) {
            canvas.beyond -= 1;
            return;
        }
        if (canvas.depth == 0) return;
        canvas.depth -= 1;
        canvas.dropClipsAbove(canvas.depth);
        const layer = &canvas.layers[canvas.depth];
        const own = layer.pens orelse return;
        defer canvas.memory.free(Pen, own);
        layer.pens = null;
        // A mask ended by a pop rather than `endMask` is no mask.
        if (layer.mask) return;
        if (blend.isPorterDuff(layer.blend)) return canvas.composeLayer(layer, own);
        if (layer.top >= layer.bottom) return;
        const under = canvas.targetAt(canvas.depth);
        if (under.pens == null) return;
        const opacity = layer.opacity * under.fade;
        if (under.layer) |below| below.mark(layer.top, layer.bottom, layer.left, layer.right);
        var through: [vector.MAX_LAYERS + 1][]const u8 = undefined;
        const clip_count = canvas.clipsFor(under.level, canvas.depth, &through);
        var y = layer.top;
        while (y < layer.bottom) : (y += 1) {
            const from = own[@as(usize, y) * canvas.width ..];
            const to = rowOf(under, y);
            const at = @as(usize, y) * canvas.width;
            var x = layer.left;
            while (x < layer.right) : (x += 1) {
                const pen = from[x];
                // Nothing of the layer here: nothing goes down.
                if (pen >> 24 == 0) continue;
                var a = @as(f32, @floatFromInt(pen >> 24)) / 255 * opacity;
                for (through[0..clip_count]) |clip| a *= @as(f32, @floatFromInt(clip[at + x])) * (1.0 / 255.0);
                if (a < 1.0 / 512.0) continue;
                const r: f32 = @floatFromInt((pen >> 16) & 0xFF);
                const g: f32 = @floatFromInt((pen >> 8) & 0xFF);
                const b: f32 = @floatFromInt(pen & 0xFF);
                to[x] = if (layer.blend == vector.BLEND_NORMAL) over(to[x], r, g, b, a) else blended(to[x], r, g, b, a, layer.blend);
            }
        }
    }

    /// A layer of Porter and Duff's operator put down, `own` its pens:
    /// over what was drawn on it - and, for an operator that clears what
    /// is under where there is nothing of the layer, over all of the
    /// layer under it, or of the caller's pens - each pixel the operator's
    /// of the two, inside the clips.
    fn composeLayer(canvas: *Canvas, layer: *const Layer, own: []const Pen) void {
        const under = canvas.targetAt(canvas.depth);
        if (under.pens == null) return;
        var top = layer.top;
        var bottom = @min(layer.bottom, canvas.height);
        var left = layer.left;
        var right = @min(layer.right, canvas.width);
        if (blend.clearsUncovered(layer.blend)) {
            if (under.layer) |below| {
                top = @min(top, below.top);
                bottom = @max(bottom, @min(below.bottom, canvas.height));
                left = @min(left, below.left);
                right = @max(right, @min(below.right, canvas.width));
            } else {
                top = 0;
                bottom = canvas.height;
                left = 0;
                right = canvas.width;
            }
        }
        if (top >= bottom or left >= right) return;
        const opacity = layer.opacity * under.fade;
        if (under.layer) |below| below.mark(top, bottom, left, right);
        var through: [vector.MAX_LAYERS + 1][]const u8 = undefined;
        const clip_count = canvas.clipsFor(under.level, canvas.depth, &through);
        var y = top;
        while (y < bottom) : (y += 1) {
            const from = own[@as(usize, y) * canvas.width ..];
            const to = rowOf(under, y);
            const at = @as(usize, y) * canvas.width;
            var x = left;
            while (x < right) : (x += 1) {
                var inside: f32 = 1;
                for (through[0..clip_count]) |clip| inside *= @as(f32, @floatFromInt(clip[at + x])) * (1.0 / 255.0);
                if (inside < 1.0 / 512.0) continue;
                to[x] = composed(to[x], from[x], opacity, inside, layer.blend);
            }
        }
    }

    /// The innermost layer's pens through the filter `primitives`, over
    /// `region` in pixels (since 1.5, `filter.zig`): what the last of them
    /// makes there takes the place of what was drawn, and the layer is
    /// clear outside it.
    pub fn filterLayer(canvas: *Canvas, primitives: []const vector.FilterPrimitive, region: vector.Rect) i32 {
        if (canvas.beyond > 0 or canvas.muted > 0) return vector.VECTOR_OK;
        if (canvas.depth == 0) return vector.VECTORERR_DEPTH;
        if (primitives.len > vector.MAX_FILTER_PRIMITIVES) return vector.VECTORERR_DEPTH;
        const layer = &canvas.layers[canvas.depth - 1];
        const pens = layer.pens orelse return vector.VECTORERR_NOMEM;
        const drawn: filter.Box = if (layer.top < layer.bottom and layer.left < layer.right)
            .{ .left = layer.left, .top = layer.top, .right = @min(layer.right, canvas.width), .bottom = @min(layer.bottom, canvas.height) }
        else
            .{};
        const now: filter.Box = if (filter.areaOf(region, canvas.width, canvas.height)) |area|
            filter.run(canvas.memory, pens, canvas.width, drawn, area, primitives) catch return vector.VECTORERR_NOMEM
        else cleared: {
            // The region is off the canvas: nothing of the layer is left.
            var y = drawn.top;
            while (y < drawn.bottom) : (y += 1) @memset(pens[@as(usize, y) * canvas.width ..][drawn.left..drawn.right], 0);
            break :cleared .{};
        };
        layer.top = 0xFFFF_FFFF;
        layer.bottom = 0;
        layer.left = 0xFFFF_FFFF;
        layer.right = 0;
        if (now.left < now.right and now.top < now.bottom) layer.mark(now.top, now.bottom, now.left, now.right);
        return vector.VECTOR_OK;
    }

    /// The innermost layer's pens blurred, `deviation_x` across and
    /// `deviation_y` down in pixels (since 1.4, `blur.zig`).
    pub fn blurLayer(canvas: *Canvas, deviation_x: f32, deviation_y: f32) i32 {
        // A layer past the most, or a mask begun past them: nowhere drawn.
        if (canvas.beyond > 0 or canvas.muted > 0) return vector.VECTOR_OK;
        if (canvas.depth == 0) return vector.VECTORERR_DEPTH;
        const layer = &canvas.layers[canvas.depth - 1];
        const pens = layer.pens orelse return vector.VECTORERR_NOMEM;
        if (layer.top >= layer.bottom or layer.left >= layer.right) return vector.VECTOR_OK;
        const drawn = blur.Region{ .left = layer.left, .top = layer.top, .right = @min(layer.right, canvas.width), .bottom = @min(layer.bottom, canvas.height) };
        const now = blur.blur(pens, canvas.width, canvas.height, drawn, deviation_x, deviation_y, canvas.memory) orelse return vector.VECTORERR_NOMEM;
        layer.mark(now.top, now.bottom, now.left, now.right);
        return vector.VECTOR_OK;
    }

    /// What is drawn from now on shows only inside the path through
    /// `matrix`, by `rule`, and inside the clip it is in, until `popClip`.
    pub fn pushClip(canvas: *Canvas, path: *const Path, matrix: Matrix, rule: u32) i32 {
        const all = switch (canvas.newClip()) {
            .made => |cover| cover,
            .failed => |result| return result,
        };
        var result: i32 = if (path.failed) vector.VECTORERR_NOMEM else vector.VECTOR_OK;
        const shape = tied(matrix, rule & vector.RULEF_ALIASED != 0);
        if (canvas.rowsOf(path, shape, 0)) |span| {
            var top = span.first;
            while (top < span.end) : (top += canvas.band_rows) {
                var coverage = canvas.band(top, 1);
                if (!flatten.contours(path, flatten.Flatten.fill(shape), &canvas.points, &canvas.smooth, canvas.memory, &coverage, filled)) result = vector.VECTORERR_NOMEM;
                canvas.layCover(&coverage, rule & 0xFF == vector.RULE_EVENODD, rule & vector.RULEF_ALIASED != 0, all);
            }
        }
        canvas.combineWithBelow(all);
        return result;
    }

    /// The last clip or mask pushed taken off.
    pub fn popClip(canvas: *Canvas) void {
        if (canvas.clip_beyond > 0) {
            canvas.clip_beyond -= 1;
            return;
        }
        if (canvas.clip_depth == 0) return;
        canvas.clip_depth -= 1;
        if (canvas.clips[canvas.clip_depth].cover) |cover| canvas.memory.free(u8, cover);
    }

    /// What is drawn from now on, until `endMask`, makes a mask rather
    /// than being seen: a layer of its own, clear and not clipped.
    pub fn beginMask(canvas: *Canvas) i32 {
        if (canvas.depth == vector.MAX_LAYERS) {
            canvas.beyond += 1;
            canvas.muted += 1;
            return vector.VECTORERR_DEPTH;
        }
        const result = canvas.pushLayer(1);
        canvas.layers[canvas.depth - 1].mask = true;
        return result;
    }

    /// The drawing since `beginMask` made a mask (`MASK_*`) and pushed as
    /// a clip is, inside the clip under it; `popClip` takes it off.
    pub fn endMask(canvas: *Canvas, kind: u32) i32 {
        if (canvas.muted > 0) {
            canvas.muted -= 1;
            canvas.beyond -= 1;
            _ = canvas.newClipOf(null);
            return vector.VECTORERR_DEPTH;
        }
        // The layers pushed inside it and not popped put down on it: those
        // past the most first, which hold nothing - none can be under a
        // mask that is not.
        var mask_at = canvas.depth;
        while (mask_at > 0 and !canvas.layers[mask_at - 1].mask) mask_at -= 1;
        if (mask_at == 0) return vector.VECTORERR_DEPTH;
        canvas.beyond = 0;
        while (canvas.depth > mask_at) canvas.popLayer();
        canvas.depth -= 1;
        canvas.dropClipsAbove(canvas.depth);
        const layer = &canvas.layers[canvas.depth];
        const own = layer.pens;
        layer.pens = null;
        defer if (own) |pens| canvas.memory.free(Pen, pens);
        // Without the layer nothing was drawn on it: no mask, drawn whole.
        if (own == null) {
            _ = canvas.newClipOf(null);
            return vector.VECTORERR_NOMEM;
        }
        const all = switch (canvas.newClip()) {
            .made => |cover| cover,
            .failed => |result| return result,
        };
        const luminance = kind & 0xF == vector.MASK_LUMINANCE;
        const linear = kind & vector.MASK_LINEARRGB != 0;
        const invert: u8 = if (kind & vector.MASK_INVERT != 0) 0xFF else 0;
        if (invert != 0) @memset(all, 0xFF);
        var y = layer.top;
        while (y < layer.bottom) : (y += 1) {
            const at = @as(usize, y) * canvas.width;
            var x = layer.left;
            while (x < layer.right) : (x += 1) {
                const pen = own.?[at + x];
                var value: f32 = @floatFromInt(pen >> 24);
                if (luminance) {
                    var r8: u8 = @truncate(pen >> 16);
                    var g8: u8 = @truncate(pen >> 8);
                    var b8: u8 = @truncate(pen);
                    if (linear) {
                        r8 = blend.to_linear[r8];
                        g8 = blend.to_linear[g8];
                        b8 = blend.to_linear[b8];
                    }
                    const r: f32 = @floatFromInt(r8);
                    const g: f32 = @floatFromInt(g8);
                    const b: f32 = @floatFromInt(b8);
                    value *= (0.2125 * r + 0.7154 * g + 0.0721 * b) / 255;
                }
                all[at + x] = byte(value) ^ invert;
            }
        }
        canvas.combineWithBelow(all);
        return vector.VECTOR_OK;
    }

    const NewClip = union(enum) { made: []u8, failed: i32 };

    /// A clip pushed on the layer drawn on now, cleared; what to answer
    /// when it holds nothing.
    fn newClip(canvas: *Canvas) NewClip {
        if (canvas.clip_depth == vector.MAX_CLIPS) {
            canvas.clip_beyond += 1;
            return .{ .failed = vector.VECTORERR_DEPTH };
        }
        const cover = canvas.memory.alloc(u8, @as(usize, canvas.width) * canvas.height);
        if (cover) |all| @memset(all, 0);
        if (!canvas.newClipOf(cover)) return .{ .failed = vector.VECTORERR_DEPTH };
        return if (cover) |all| .{ .made = all } else .{ .failed = vector.VECTORERR_NOMEM };
    }

    fn newClipOf(canvas: *Canvas, cover: ?[]u8) bool {
        if (canvas.clip_depth == vector.MAX_CLIPS) {
            if (cover) |all| canvas.memory.free(u8, all);
            canvas.clip_beyond += 1;
            return false;
        }
        canvas.clips[canvas.clip_depth] = .{ .cover = cover, .level = canvas.depth };
        canvas.clip_depth += 1;
        return true;
    }

    /// The newest clip made inside the one under it on its layer.
    fn combineWithBelow(canvas: *Canvas, all: []u8) void {
        const newest = canvas.clip_depth - 1;
        const under = canvas.clipAt(newest, canvas.clips[newest].level) orelse return;
        for (all, under) |*c, u| c.* = @intCast((@as(u32, c.*) * u + 127) / 255);
    }

    /// The clips pushed on layers since given back: what was clipped is
    /// drawn and gone.
    fn dropClipsAbove(canvas: *Canvas, level: u32) void {
        while (canvas.clip_depth > 0 and canvas.clips[canvas.clip_depth - 1].level > level) {
            canvas.clip_depth -= 1;
            if (canvas.clips[canvas.clip_depth].cover) |cover| canvas.memory.free(u8, cover);
        }
    }

    /// The innermost clip among the first `below` that holds something,
    /// pushed on layer `level`; null for none.
    fn clipAt(canvas: *const Canvas, below: u32, level: u32) ?[]const u8 {
        var i = below;
        while (i > 0) {
            i -= 1;
            const clip = canvas.clips[i];
            if (clip.level < level) return null;
            if (clip.level == level) if (clip.cover) |cover| return cover;
        }
        return null;
    }

    /// The clips what is drawn on layer `from` goes through, when drawing
    /// is at `depth`: the one on each layer from there up - more than one
    /// only where layers had no memory and drawing fell to the one under.
    fn clipsFor(canvas: *const Canvas, from: u32, depth: u32, into: *[vector.MAX_LAYERS + 1][]const u8) usize {
        var n: usize = 0;
        var level = from;
        while (level <= depth) : (level += 1) {
            if (canvas.clipAt(canvas.clip_depth, level)) |cover| {
                into[n] = cover;
                n += 1;
            }
        }
        return n;
    }

    /// What the band holds put into a clip, a byte a pixel, and the band
    /// cleared where it was. The clip is clear before (`newClip`); where
    /// a cell adds nothing the byte is the one before it, worked out
    /// again only where a cell holds something.
    fn layCover(canvas: *Canvas, coverage: *Coverage, even_odd: bool, aliased: bool, cover: []u8) void {
        if (!coverage.touched()) return coverage.forget();
        const stride_width = coverage.stride();
        var y = coverage.top;
        while (y < coverage.bottom) : (y += 1) {
            const row = coverage.row(y);
            const at = @as(usize, y) * canvas.width;
            var sum: f32 = 0;
            var value = coverByte(sum, even_odd, aliased);
            var x = coverage.left;
            while (x < stride_width) : (x += 1) {
                if (@as(u32, @bitCast(row[x])) != 0) {
                    sum += row[x];
                    row[x] = 0;
                    value = coverByte(sum, even_odd, aliased);
                }
                if (x >= canvas.width or value == 0) continue;
                cover[at + x] = value;
            }
        }
        coverage.forget();
    }

    /// The band from row `top`, `strips` strips a row: as many times
    /// fewer rows.
    fn band(canvas: *Canvas, top: u32, strips: u32) Coverage {
        const rows = @max(canvas.band_rows / strips, 1);
        return .{
            .acc = canvas.acc.ptr,
            .width = canvas.width,
            .height = canvas.height * strips,
            .band_top = top * strips,
            .band_end = @min(top + rows, canvas.height) * strips,
            .strips = strips,
        };
    }

    const Span = struct { first: u32, end: u32 };

    /// The rows the path's points reach through `matrix`, `reach` pixels
    /// further each way, on the canvas; null for none. A curve keeps
    /// within its control points, so they are enough.
    fn rowsOf(canvas: *const Canvas, path: *const Path, matrix: Matrix, reach: f32) ?Span {
        var low: f32 = std.math.inf(f32);
        var high: f32 = -std.math.inf(f32);
        for (path.points.items()) |p| {
            const y = matrix.apply(p).y;
            if (y != y) continue;
            low = @min(low, y);
            high = @max(high, y);
        }
        if (!(low <= high)) return null;
        const rows: f32 = @floatFromInt(canvas.height);
        const first = @floor(@min(@max(low - reach, 0), rows));
        const end = @ceil(@min(@max(high + reach + 1, 0), rows));
        if (first >= end) return null;
        return .{ .first = @intFromFloat(first), .end = @intFromFloat(end) };
    }

    /// What a paint comes to, a gradient's ramp made; null when it paints
    /// nothing, or there was not the memory for the ramp.
    fn lookOf(canvas: *Canvas, paint: *const vector.Paint, matrix: Matrix, fade: f32, result: *i32) ?Look {
        const kind = gradient.kindOf(paint, matrix);
        switch (kind) {
            .none => return null,
            .solid, .image => {},
            .gradient => {
                const ramp = canvas.ramp orelse made: {
                    const made = canvas.memory.create(gradient.Ramp) orelse {
                        result.* = vector.VECTORERR_NOMEM;
                        return null;
                    };
                    canvas.ramp = made;
                    break :made made;
                };
                gradient.fillRamp(ramp, paint.stops.?[0..paint.stop_count], gradient.Mixing.of(paint));
            },
        }
        return .{ .kind = kind, .opacity = paint.opacity * fade, .aliased = paint.flags & vector.PAINTF_ALIASED != 0 };
    }

    /// What the band holds laid onto the pens, and the band cleared where
    /// it was.
    fn lay(canvas: *Canvas, coverage: *Coverage, look: *const Look, even_odd: bool, target: Target) void {
        if (!coverage.touched()) return coverage.forget();
        const strips = coverage.strips;
        const first_row = coverage.top / strips;
        const end_row = (coverage.bottom + strips - 1) / strips;
        if (target.layer) |layer| layer.mark(first_row, end_row, coverage.left, canvas.width);
        const stride_width = coverage.stride();
        const strip_share = 1 / @as(f32, @floatFromInt(strips));
        var red: f32 = 0;
        var green: f32 = 0;
        var blue: f32 = 0;
        var opacity: f32 = undefined;
        var sampler: ?*const gradient.Sampler = null;
        var picture: ?*const image.Sampler = null;
        switch (look.kind) {
            .solid => |colour| {
                red = colour.r * 255;
                green = colour.g * 255;
                blue = colour.b * 255;
                opacity = @min(@max(look.opacity * colour.a, 0), 1);
            },
            .gradient => |*s| {
                sampler = s;
                opacity = @min(@max(look.opacity, 0), 1);
            },
            .image => |*s| {
                picture = s;
                opacity = @min(@max(look.opacity, 0), 1);
            },
            .none => unreachable,
        }
        const ramp = canvas.ramp;
        var through: [vector.MAX_LAYERS + 1][]const u8 = undefined;
        const clip_count = canvas.clipsFor(target.level, canvas.depth, &through);
        // A row a pixel: its runs where the coverage adds nothing passed
        // over (`layRow`).
        if (strips == 1) {
            const paint = Paint{ .look = look, .colour = .{ red, green, blue }, .opacity = opacity, .sampler = sampler, .picture = picture, .ramp = ramp, .clips = through[0..clip_count] };
            var y = first_row;
            while (y < end_row) : (y += 1) canvas.layRow(coverage.row(y), coverage.left, stride_width, y, &paint, even_odd, target);
            return coverage.forget();
        }
        var y = first_row;
        while (y < end_row) : (y += 1) {
            var strip_rows: [overlap_strips][*]f32 = undefined;
            for (strip_rows[0..strips], 0..) |*strip_row, strip| strip_row.* = coverage.row(y * strips + @as(u32, @intCast(strip)));
            var sums: [overlap_strips]f32 = @splat(0);
            const pens = rowOf(target, y);
            const at = @as(usize, y) * canvas.width;
            var x = coverage.left;
            while (x < stride_width) : (x += 1) {
                var cover: f32 = 0;
                for (strip_rows[0..strips], sums[0..strips]) |strip_row, *sum| {
                    sum.* += strip_row[x];
                    strip_row[x] = 0;
                    cover += covered(sum.*, even_odd);
                }
                cover *= strip_share;
                if (x >= canvas.width) continue;
                if (look.aliased) cover = if (cover > 0.5) 1 else 0;
                var a = cover * opacity;
                for (through[0..clip_count]) |clip| a *= @as(f32, @floatFromInt(clip[at + x])) * (1.0 / 255.0);
                if (a < 1.0 / 512.0) continue;
                if (sampler) |s| {
                    const entry = ramp.?[s.index(x, y) orelse continue];
                    const shown = a * entry.a;
                    if (shown < 1.0 / 512.0) continue;
                    pens[x] = over(pens[x], entry.r, entry.g, entry.b, shown);
                } else if (picture) |s| {
                    const read = s.sample(x, y) orelse continue;
                    const shown = a * read.a;
                    if (shown < 1.0 / 512.0) continue;
                    const k = 1 / read.a;
                    pens[x] = over(pens[x], read.r * k, read.g * k, read.b * k, shown);
                } else pens[x] = over(pens[x], red, green, blue, a);
            }
        }
        coverage.forget();
    }

    /// What a band's row `cells` holds, from column `left` up to
    /// `stride_width`, laid onto row `y` of the pens and cleared, as
    /// `lay` lays a row of one strip. Where a cell adds nothing the
    /// coverage, and what goes down, is what it was at the cell before:
    /// worked out again only where a cell holds something, a pixel that
    /// shows too little passed over, and a solid paint laid over a pen
    /// as it was laid over the same pen just before taken from there -
    /// a long run of the same pen, the inside of a shape or the empty
    /// middle of a ring, costs no arithmetic.
    fn layRow(canvas: *Canvas, cells: [*]f32, left: u32, stride_width: u32, y: u32, paint: *const Paint, even_odd: bool, target: Target) void {
        const pens = rowOf(target, y);
        const at = @as(usize, y) * canvas.width;
        var sum: f32 = 0;
        var base = paint.coverAt(sum, even_odd);
        var shows = !(base < 1.0 / 512.0);
        // The last pen a solid paint was laid over, at what, and what it
        // became.
        var last_pen: Pen = 0;
        var last_a: u32 = 0;
        var last_out: Pen = 0;
        var last = false;
        var x = left;
        while (x < stride_width) : (x += 1) {
            const cell = cells[x];
            if (@as(u32, @bitCast(cell)) != 0) {
                sum += cell;
                cells[x] = 0;
                base = paint.coverAt(sum, even_odd);
                shows = !(base < 1.0 / 512.0);
            }
            // Through clips a pixel shows no more than without them.
            if (!shows or x >= canvas.width) continue;
            var a = base;
            if (paint.clips.len > 0) {
                for (paint.clips) |clip| a *= @as(f32, @floatFromInt(clip[at + x])) * (1.0 / 255.0);
                if (a < 1.0 / 512.0) continue;
            }
            if (paint.sampler) |s| {
                const entry = paint.ramp.?[s.index(x, y) orelse continue];
                const shown = a * entry.a;
                if (shown < 1.0 / 512.0) continue;
                pens[x] = over(pens[x], entry.r, entry.g, entry.b, shown);
            } else if (paint.picture) |s| {
                const read = s.sample(x, y) orelse continue;
                const shown = a * read.a;
                if (shown < 1.0 / 512.0) continue;
                const k = 1 / read.a;
                pens[x] = over(pens[x], read.r * k, read.g * k, read.b * k, shown);
            } else {
                const a_bits: u32 = @bitCast(a);
                // Laid whole, the colour is what any pen becomes: on to
                // the next cell that adds something, all of it.
                if (a_bits == @as(u32, @bitCast(@as(f32, 1))) and paint.clips.len == 0) {
                    const out = over(0, paint.colour[0], paint.colour[1], paint.colour[2], 1);
                    const stop = @min(stride_width, canvas.width);
                    var end = x + 1;
                    while (end < stop and @as(u32, @bitCast(cells[end])) == 0) end += 1;
                    @memset(pens[x..end], out);
                    x = end - 1;
                    continue;
                }
                const pen = pens[x];
                if (!last or pen != last_pen or a_bits != last_a) {
                    last_out = over(pen, paint.colour[0], paint.colour[1], paint.colour[2], a);
                    last_pen = pen;
                    last_a = a_bits;
                    last = true;
                }
                pens[x] = last_out;
            }
        }
    }

    /// Where drawing goes now.
    fn drawTarget(canvas: *Canvas) Target {
        return canvas.targetAt(canvas.depth);
    }

    /// Where drawing went with `depth` layers pushed: the innermost of
    /// them that has pens, the opacities of those inside it that have
    /// none going into the paint; or the caller's pens.
    /// A mask with no memory, or one begun past the most layers, is
    /// drawn on nowhere: what makes it is not to be seen.
    fn targetAt(canvas: *Canvas, depth: u32) Target {
        if (canvas.muted > 0) return .{ .pens = null, .bytes_per_row = 0, .fade = 0, .layer = null, .level = depth };
        var fade: f32 = 1;
        var i = depth;
        while (i > 0) {
            i -= 1;
            const layer = &canvas.layers[i];
            if (layer.pens) |pens| return .{ .pens = pens.ptr, .bytes_per_row = canvas.width * 4, .fade = fade, .layer = layer, .level = i + 1 };
            if (layer.mask) return .{ .pens = null, .bytes_per_row = 0, .fade = 0, .layer = null, .level = i + 1 };
            fade *= layer.opacity;
        }
        return .{ .pens = canvas.pens, .bytes_per_row = canvas.bytes_per_row, .fade = fade, .layer = null, .level = 0 };
    }
};

/// What `Canvas.layRow` lays: the look, its colour and opacity as `lay`
/// has them, the gradient's or the picture's sampler and the ramp, and
/// the clips it goes through.
const Paint = struct {
    look: *const Look,
    colour: [3]f32,
    opacity: f32,
    sampler: ?*const gradient.Sampler,
    picture: ?*const image.Sampler,
    ramp: ?*gradient.Ramp,
    clips: []const []const u8,

    /// How much goes down, before the clips, where the winding is `sum`.
    fn coverAt(p: *const Paint, sum: f32, even_odd: bool) f32 {
        var cover = covered(sum, even_odd);
        if (p.look.aliased) cover = if (cover > 0.5) 1 else 0;
        return cover * p.opacity;
    }
};

/// A paint as it is laid down: what it is, and its opacity with the
/// layers' that go into it.
const Look = struct {
    kind: gradient.Kind,
    opacity: f32,
    /// Laid down whole where it covers a pixel's middle, and not at all
    /// elsewhere (`PAINTF_ALIASED`).
    aliased: bool = false,
};

const Layer = struct {
    /// Its pens, the canvas's size; null when there was not the memory.
    pens: ?[]Pen,
    opacity: f32,
    /// Drawn on to make a mask (`beginMask`), never put down.
    mask: bool = false,
    /// How it is put down (`BLEND_*`, since 1.5).
    blend: u32 = vector.BLEND_NORMAL,
    /// The rows and columns drawn on.
    top: u32 = 0xFFFF_FFFF,
    bottom: u32 = 0,
    left: u32 = 0xFFFF_FFFF,
    right: u32 = 0,

    fn mark(layer: *Layer, top: u32, bottom: u32, left: u32, right: u32) void {
        layer.top = @min(layer.top, top);
        layer.bottom = @max(layer.bottom, bottom);
        layer.left = @min(layer.left, left);
        layer.right = @max(layer.right, right);
    }
};

/// Pens drawn on, and how much of a paint goes onto them.
const Target = struct {
    pens: ?[*]Pen,
    bytes_per_row: u32,
    fade: f32,
    /// The layer they are, to mark what is drawn on it.
    layer: ?*Layer,
    /// How many layers down they are: 0 for the caller's pens, 1 for the
    /// first layer's - which clips they are drawn through.
    level: u32,
};

/// A clip or a mask: how much shows of what is drawn, a byte a pixel of
/// the canvas, and the layer it goes with.
const Clip = struct {
    /// Null when there was not the memory: it clips nothing.
    cover: ?[]u8,
    /// How many layers were pushed when it was.
    level: u32,
};

fn rowOf(target: Target, y: u32) [*]Pen {
    return @ptrCast(@alignCast(@as([*]u8, @ptrCast(target.pens.?)) + @as(usize, y) * target.bytes_per_row));
}

/// How far the matrix stretches a length at most - its largest singular
/// value, or a little over: the root of its four scales' squares.
/// How far an unsmoothed shape is moved right and down: a pixel whose
/// middle an edge goes through is half covered, and so becomes the
/// shape's when the edge is its right or lower one, not when it is its
/// left or upper one.
const tie = 1.0 / 256.0;

/// `matrix`, moved by `tie` when the edges are not smoothed.
fn tied(matrix: Matrix, aliased: bool) Matrix {
    return if (aliased) Matrix.translate(tie, tie).then(matrix) else matrix;
}

fn stretch(m: Matrix) f32 {
    return @sqrt(m.a * m.a + m.b * m.b + m.c * m.c + m.d * m.d);
}

fn filled(coverage: *Coverage, points: []const P, smooth: []const bool, closed: bool) void {
    _ = smooth;
    _ = closed;
    coverage.polygon(points);
}

const Stroker = struct {
    sink: stroke_.Sink,
    how: stroke_.How,
    dasher: ?dash_.Dasher = null,

    fn emit(stroker: *Stroker, points: []const P, smooth: []const bool, closed: bool) void {
        if (stroker.dasher) |*dasher| return dasher.contour(points, smooth, closed, stroker, piece);
        piece(stroker, points, smooth, closed);
    }

    /// A contour of no length is squared along the path where a dash
    /// of none is, along the x axis where the path itself has none.
    fn piece(stroker: *Stroker, points: []const P, smooth: []const bool, closed: bool) void {
        const ends: stroke_.Ends = if (stroker.dasher) |dasher| dasher.ends else .{};
        const lone: P = if (stroker.dasher) |dasher| ends.head orelse dasher.along else .{ .x = 1, .y = 0 };
        stroke_.contour(&stroker.sink, points, smooth, closed, stroker.how, lone, ends);
    }
};

/// A clip's byte where the winding is `sum` (`Canvas.layCover`).
fn coverByte(sum: f32, even_odd: bool, aliased: bool) u8 {
    var c = @abs(sum);
    if (even_odd) {
        c -= 2 * @floor(c / 2);
        if (c > 1) c = 2 - c;
    } else if (c > 1) c = 1;
    if (aliased) c = if (c > 0.5) 1 else 0;
    return byte(c * 255);
}

/// How much of a pixel a winding of `sum` puts in the shape: its size
/// held to 1 by the non-zero rule, its distance from the nearest even
/// number by the even-odd one.
fn covered(sum: f32, even_odd: bool) f32 {
    var cover = @abs(sum);
    if (even_odd) {
        cover -= 2 * @floor(cover / 2);
        if (cover > 1) cover = 2 - cover;
    } else if (cover > 1) cover = 1;
    return cover;
}

/// A colour at `a` laid over a pen.
pub fn over(pen: Pen, red: f32, green: f32, blue: f32, a: f32) Pen {
    const below_alpha = @as(f32, @floatFromInt(pen >> 24)) / 255;
    const out_alpha = a + below_alpha * (1 - a);
    if (out_alpha <= 0) return 0;
    const below = below_alpha * (1 - a);
    const r = (red * a + @as(f32, @floatFromInt((pen >> 16) & 0xFF)) * below) / out_alpha;
    const g = (green * a + @as(f32, @floatFromInt((pen >> 8) & 0xFF)) * below) / out_alpha;
    const b = (blue * a + @as(f32, @floatFromInt(pen & 0xFF)) * below) / out_alpha;
    return @as(Pen, byte(out_alpha * 255)) << 24 | @as(Pen, byte(r)) << 16 | @as(Pen, byte(g)) << 8 | byte(b);
}

/// A colour at `a`, red, green and blue 0 to 255, laid over a pen in
/// blend mode `mode`.
fn blended(pen: Pen, red: f32, green: f32, blue: f32, alpha: f32, mode: u32) Pen {
    const below_alpha = @as(f32, @floatFromInt(pen >> 24)) / 255;
    const under = [4]f32{
        @as(f32, @floatFromInt((pen >> 16) & 0xFF)) / 255 * below_alpha,
        @as(f32, @floatFromInt((pen >> 8) & 0xFF)) / 255 * below_alpha,
        @as(f32, @floatFromInt(pen & 0xFF)) / 255 * below_alpha,
        below_alpha,
    };
    const top = [4]f32{ red / 255 * alpha, green / 255 * alpha, blue / 255 * alpha, alpha };
    const out = blend.compose(mode, under, top);
    if (out[3] <= 0) return 0;
    const scale = 255 / out[3];
    return @as(Pen, byte(out[3] * 255)) << 24 | @as(Pen, byte(out[0] * scale)) << 16 | @as(Pen, byte(out[1] * scale)) << 8 | byte(out[2] * scale);
}

/// A layer's pen at `opacity` put on a pen by Porter and Duff's operator
/// `mode`, `inside` of it through the clips and the rest as it was.
fn composed(pen: Pen, layer_pen: Pen, opacity: f32, inside: f32, mode: u32) Pen {
    const below_alpha = @as(f32, @floatFromInt(pen >> 24)) / 255;
    const under = [4]f32{
        @as(f32, @floatFromInt((pen >> 16) & 0xFF)) / 255 * below_alpha,
        @as(f32, @floatFromInt((pen >> 8) & 0xFF)) / 255 * below_alpha,
        @as(f32, @floatFromInt(pen & 0xFF)) / 255 * below_alpha,
        below_alpha,
    };
    const alpha = @as(f32, @floatFromInt(layer_pen >> 24)) / 255 * opacity;
    const top = [4]f32{
        @as(f32, @floatFromInt((layer_pen >> 16) & 0xFF)) / 255 * alpha,
        @as(f32, @floatFromInt((layer_pen >> 8) & 0xFF)) / 255 * alpha,
        @as(f32, @floatFromInt(layer_pen & 0xFF)) / 255 * alpha,
        alpha,
    };
    const made = blend.porterDuff(mode, under, top);
    var out: [4]f32 = undefined;
    for (0..4) |channel| out[channel] = made[channel] * inside + under[channel] * (1 - inside);
    if (out[3] <= 0) return 0;
    const scale = 255 / out[3];
    return @as(Pen, byte(out[3] * 255)) << 24 | @as(Pen, byte(out[0] * scale)) << 16 | @as(Pen, byte(out[1] * scale)) << 8 | byte(out[2] * scale);
}

fn byte(value: f32) u8 {
    return @intFromFloat(@min(@max(value + 0.5, 0), 255));
}

const std = @import("std");

// --- tests: lottie.datatype's, moved with the code --------------------------

const testing = std.testing;
const test_memory = memory_.test_memory;

fn solid(r: f32, g: f32, b: f32) vector.Paint {
    return .{ .colour = .{ .r = r, .g = g, .b = b } };
}

test "a square half off the canvas is filled where it is on it" {
    const canvas = Canvas.create(test_memory, 8, 8).?;
    defer canvas.destroy();
    var pens: [64]Pen = @splat(0);
    canvas.setPens(&pens, 32);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    path.moveTo(.{ .x = -4, .y = 2 });
    path.lineTo(.{ .x = 4, .y = 2 });
    path.lineTo(.{ .x = 4, .y = 6 });
    path.lineTo(.{ .x = -4, .y = 6 });
    path.close();
    try testing.expectEqual(vector.VECTOR_OK, canvas.fill(path, .{}, &solid(1, 0, 0), vector.RULE_NONZERO));
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[3 * 8 + 0]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[5 * 8 + 3]);
    try testing.expectEqual(@as(Pen, 0), pens[3 * 8 + 4]);
    try testing.expectEqual(@as(Pen, 0), pens[1 * 8 + 0]);
    for (canvas.acc) |left| try testing.expectEqual(@as(f32, 0), left);
}

test "a hole by the even-odd rule, none by non-zero" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 40);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    for ([_][4]P{
        .{ .{ .x = 0, .y = 0 }, .{ .x = 10, .y = 0 }, .{ .x = 10, .y = 10 }, .{ .x = 0, .y = 10 } },
        .{ .{ .x = 3, .y = 3 }, .{ .x = 7, .y = 3 }, .{ .x = 7, .y = 7 }, .{ .x = 3, .y = 7 } },
    }) |square| {
        path.moveTo(square[0]);
        for (square[1..]) |p| path.lineTo(p);
        path.close();
    }
    _ = canvas.fill(path, .{}, &solid(0, 0, 1), vector.RULE_EVENODD);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 5]);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[1 * 10 + 1]);
    _ = canvas.fill(path, .{}, &solid(0, 1, 0), vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[5 * 10 + 5]);
}

test "a stroke covers its width" {
    const canvas = Canvas.create(test_memory, 20, 20).?;
    defer canvas.destroy();
    var pens: [400]Pen = @splat(0);
    canvas.setPens(&pens, 80);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    path.moveTo(.{ .x = 2, .y = 10 });
    path.lineTo(.{ .x = 10, .y = 10 });
    path.lineTo(.{ .x = 10, .y = 18 });
    const how = vector.Stroke{ .width = 4, .join = vector.JOIN_MITER, .cap = vector.CAP_SQUARE };
    _ = canvas.stroke(path, .{}, &solid(1, 1, 1), &how);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[9 * 20 + 5]);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[10 * 20 + 1]);
    // The miter's outer corner.
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[8 * 20 + 11]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 20 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[14 * 20 + 5]);
}

// --- tests: what the library adds ----------------------------------------------

test "a canvas taller than a band draws what one band would" {
    // 4094 pixels wide: a band of 32 rows; 100 rows are four bands.
    const wide: u32 = band_floats / 32 - 2;
    const canvas = Canvas.create(test_memory, wide, 100).?;
    defer canvas.destroy();
    try testing.expectEqual(@as(u32, 32), canvas.band_rows);
    const pens = test_memory.alloc(Pen, @as(usize, wide) * 100).?;
    defer test_memory.free(Pen, pens);
    @memset(pens, 0);
    canvas.setPens(pens.ptr, wide * 4);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    path.moveTo(.{ .x = 3.25, .y = 1.5 });
    path.cubicTo(.{ .x = 90, .y = 10 }, .{ .x = 10, .y = 90 }, .{ .x = 80.5, .y = 97.25 });
    path.lineTo(.{ .x = 1, .y = 60 });
    path.close();
    _ = canvas.fill(path, .{}, &solid(0, 0.5, 1), vector.RULE_NONZERO);
    // The same on a canvas of one band, 90 wide.
    const small = Canvas.create(test_memory, 90, 100).?;
    defer small.destroy();
    try testing.expectEqual(@as(u32, 100), small.band_rows);
    var own: [90 * 100]Pen = @splat(0);
    small.setPens(&own, 90 * 4);
    _ = small.fill(path, .{}, &solid(0, 0.5, 1), vector.RULE_NONZERO);
    var painted: u32 = 0;
    for (0..100) |y| for (0..90) |x| {
        try testing.expectEqual(own[y * 90 + x], pens[y * wide + x]);
        if (own[y * 90 + x] != 0) painted += 1;
    };
    try testing.expect(painted > 2000);
    for (canvas.acc) |left| try testing.expectEqual(@as(f32, 0), left);
}

test "a path through a matrix: scaled, moved, a stroke stretched with it" {
    const canvas = Canvas.create(test_memory, 40, 40).?;
    defer canvas.destroy();
    var pens: [1600]Pen = @splat(0);
    canvas.setPens(&pens, 160);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    // A unit square, four times as large, moved 10 right and 10 down.
    path.moveTo(.{ .x = 0, .y = 0 });
    path.lineTo(.{ .x = 1, .y = 0 });
    path.lineTo(.{ .x = 1, .y = 1 });
    path.lineTo(.{ .x = 0, .y = 1 });
    path.close();
    const m = Matrix.translate(10, 10).then(Matrix.scale(4, 4));
    _ = canvas.fill(path, m, &solid(1, 0, 0), vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[11 * 40 + 11]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[13 * 40 + 13]);
    try testing.expectEqual(@as(Pen, 0), pens[14 * 40 + 14]);
    // A line down, stroked half a unit wide and drawn eight times as wide
    // as it is tall: the stroke is 4 pixels from side to side.
    @memset(&pens, 0);
    path.clear();
    path.moveTo(.{ .x = 1, .y = 2 });
    path.lineTo(.{ .x = 1, .y = 4 });
    _ = canvas.stroke(path, Matrix.scale(8, 1), &solid(1, 1, 1), &.{ .width = 0.5 });
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[3 * 40 + 6]);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[3 * 40 + 9]);
    try testing.expectEqual(@as(Pen, 0), pens[3 * 40 + 11]);
    try testing.expectEqual(@as(Pen, 0), pens[3 * 40 + 4]);
}

// --- tests: since 1.1 ------------------------------------------------------------

fn addSquare(path: *Path, x: f32, y: f32, size: f32) void {
    path.moveTo(.{ .x = x, .y = y });
    path.lineTo(.{ .x = x + size, .y = y });
    path.lineTo(.{ .x = x + size, .y = y + size });
    path.lineTo(.{ .x = x, .y = y + size });
    path.close();
}

test "a linear gradient from red at its start to blue at its end, through the matrix" {
    const canvas = Canvas.create(test_memory, 20, 10).?;
    defer canvas.destroy();
    var pens: [200]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    addSquare(path, 0, 0, 1);
    const stops = [_]vector.Stop{ .{ .colour = .{ .r = 1 } }, .{ .offset = 1, .colour = .{ .b = 1 } } };
    const paint = vector.Paint{ .kind = vector.PAINT_LINEAR, .stops = &stops, .stop_count = 2, .x1 = 0, .x2 = 1 };
    // The unit square drawn 20 by 10: the gradient goes across with it.
    try testing.expectEqual(vector.VECTOR_OK, canvas.fill(path, Matrix.scale(20, 10), &paint, vector.RULE_NONZERO));
    const left = pens[5 * 20 + 0];
    const right = pens[5 * 20 + 19];
    try testing.expect((left >> 16 & 0xFF) > 240 and (left & 0xFF) < 15);
    try testing.expect((right & 0xFF) > 240 and (right >> 16 & 0xFF) < 15);
    try testing.expectEqual(@as(Pen, 0xFF), pens[5 * 20 + 10] >> 24);
    for (canvas.acc) |rest| try testing.expectEqual(@as(f32, 0), rest);
}

test "a dashed stroke leaves its gaps" {
    const canvas = Canvas.create(test_memory, 20, 10).?;
    defer canvas.destroy();
    var pens: [200]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const path = Path.create(test_memory).?;
    defer path.destroy();
    path.moveTo(.{ .x = 0, .y = 5 });
    path.lineTo(.{ .x = 20, .y = 5 });
    const dashes = [_]f32{ 4, 4 };
    try testing.expectEqual(vector.VECTOR_OK, canvas.stroke(path, .{}, &solid(1, 1, 1), &.{ .width = 2, .dashes = &dashes, .dash_count = 2 }));
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[4 * 20 + 2]);
    try testing.expectEqual(@as(Pen, 0), pens[4 * 20 + 6]);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), pens[5 * 20 + 9]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 20 + 13]);
}

/// Test memory that refuses blocks of one size: a layer's.
var refused_size: usize = 0;

fn refusingAlloc(context: ?*anyopaque, bytes: usize) ?[*]align(8) u8 {
    if (bytes == refused_size) return null;
    return test_memory.allocFn(context, bytes);
}

const refusing = Memory{ .allocFn = refusingAlloc, .freeFn = test_memory.freeFn };

test "shapes on a layer overlap at its opacity once; without the memory for it, each at it" {
    for ([_]bool{ true, false }) |room| {
        refused_size = if (room) 0 else 10 * 10 * @sizeOf(Pen);
        const canvas = Canvas.create(refusing, 10, 10).?;
        defer canvas.destroy();
        var pens: [100]Pen = @splat(0);
        canvas.setPens(&pens, 0);
        const pushed = canvas.pushLayer(0.5);
        try testing.expectEqual(if (room) vector.VECTOR_OK else vector.VECTORERR_NOMEM, pushed);
        // The squares as two fills, so they overlap as two shapes.
        const first = Path.create(refusing).?;
        defer first.destroy();
        addSquare(first, 0, 0, 6);
        const second = Path.create(refusing).?;
        defer second.destroy();
        addSquare(second, 4, 4, 6);
        _ = canvas.fill(first, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
        _ = canvas.fill(second, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
        canvas.popLayer();
        try testing.expectEqual(@as(Pen, 0x80FF0000), pens[1 * 10 + 1]);
        const overlap = pens[5 * 10 + 5];
        // Without the layer the second half covers the first: three quarters.
        if (room) try testing.expectEqual(@as(Pen, 0x80FF0000), overlap) else try testing.expect(overlap >> 24 >= 0xBF and overlap & 0xFFFFFF == 0xFF0000);
        try testing.expectEqual(@as(Pen, 0), pens[1 * 10 + 8]);
    }
    refused_size = 0;
}

test "a backdrop layer starts as what is under it: the caller's pens, or as much of the layer under as was drawn on" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0xFFFF_0000);
    canvas.setPens(&pens, 0);
    const square = Path.create(test_memory).?;
    defer square.destroy();
    addSquare(square, 2, 2, 4);

    // A copy of the red, put down on it again: nothing changes.
    try testing.expectEqual(vector.VECTOR_OK, canvas.pushBackdropLayer(1, vector.BLEND_NORMAL));
    try testing.expectEqual(@as(Pen, 0xFFFF_0000), canvas.layers[0].pens.?[7 * 10 + 7]);
    canvas.popLayer();
    for (pens) |pen| try testing.expectEqual(@as(Pen, 0xFFFF_0000), pen);

    // Blue drawn on the copy, the copy put down at a half: the red is red
    // outside the square, and half blue inside it.
    _ = canvas.pushBackdropLayer(0.5, vector.BLEND_NORMAL);
    _ = canvas.fill(square, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    canvas.popLayer();
    try testing.expectEqual(@as(Pen, 0xFFFF_0000), pens[0]);
    try testing.expectEqual(@as(Pen, 0xFF80_0080), pens[3 * 10 + 3]);

    // On a layer drawn on only in the square, the copy is that much.
    @memset(&pens, 0);
    _ = canvas.pushLayer(1);
    _ = canvas.fill(square, .{}, &solid(0, 1, 0), vector.RULE_NONZERO);
    _ = canvas.pushBackdropLayer(1, vector.BLEND_NORMAL);
    const copy = canvas.layers[1];
    try testing.expectEqual(@as(Pen, 0xFF00_FF00), copy.pens.?[3 * 10 + 3]);
    try testing.expectEqual(@as(Pen, 0), copy.pens.?[8 * 10 + 8]);
    try testing.expectEqual(@as(u32, 2), copy.top);
    try testing.expectEqual(@as(u32, 6), copy.bottom);
    canvas.popLayer();
    canvas.popLayer();
    try testing.expectEqual(@as(Pen, 0xFF00_FF00), pens[3 * 10 + 3]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 10 + 8]);
}

test "Porter and Duff's operators: a layer in clears what it is not over, one out cuts a hole, a clip keeps the rest" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const under = Path.create(test_memory).?;
    defer under.destroy();
    addSquare(under, 0, 0, 6);
    const over_it = Path.create(test_memory).?;
    defer over_it.destroy();
    addSquare(over_it, 4, 4, 6);

    // Blue in red: blue where both were, nothing anywhere else.
    _ = canvas.fill(under, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, canvas.pushBlendLayer(1, vector.BLEND_SOURCE_IN));
    _ = canvas.fill(over_it, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    canvas.popLayer();
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[5 * 10 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 10 + 8]);

    // Out: a hole where the layer is.
    @memset(&pens, 0);
    _ = canvas.fill(under, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    _ = canvas.pushBlendLayer(1, vector.BLEND_DESTINATION_OUT);
    _ = canvas.fill(over_it, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    canvas.popLayer();
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 5]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 10 + 8]);

    // In again, inside a clip of the top rows: below it all is as it was.
    @memset(&pens, 0);
    _ = canvas.fill(under, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    const top = Path.create(test_memory).?;
    defer top.destroy();
    top.moveTo(.{ .x = 0, .y = 0 });
    top.lineTo(.{ .x = 10, .y = 0 });
    top.lineTo(.{ .x = 10, .y = 3 });
    top.lineTo(.{ .x = 0, .y = 3 });
    top.close();
    _ = canvas.pushClip(top, .{}, vector.RULE_NONZERO);
    _ = canvas.pushBlendLayer(1, vector.BLEND_SOURCE_IN);
    _ = canvas.fill(over_it, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    canvas.popLayer();
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[4 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[5 * 10 + 5]);
}

test "layers nested past the most hold nothing, and pops still match pushes" {
    const canvas = Canvas.create(test_memory, 4, 4).?;
    defer canvas.destroy();
    var pens: [16]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    for (0..vector.MAX_LAYERS) |_| try testing.expectEqual(vector.VECTOR_OK, canvas.pushLayer(1));
    try testing.expectEqual(vector.VECTORERR_DEPTH, canvas.pushLayer(0.5));
    const path = Path.create(test_memory).?;
    defer path.destroy();
    addSquare(path, 0, 0, 4);
    _ = canvas.fill(path, .{}, &solid(0, 1, 0), vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0), pens[5]);
    // The one past the most, then all the rest: down on the pens.
    canvas.popLayer();
    try testing.expectEqual(@as(u32, vector.MAX_LAYERS), canvas.depth);
    for (0..vector.MAX_LAYERS) |_| canvas.popLayer();
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[5]);
    // One more pop than pushes does nothing; one left pushed is given
    // back with the canvas.
    canvas.popLayer();
    _ = canvas.pushLayer(0.3);
}

// --- tests: since 1.3 ------------------------------------------------------------

test "a clip: what is drawn shows inside it, inside the one it is in, and not after it is popped" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const all = Path.create(test_memory).?;
    defer all.destroy();
    addSquare(all, 0, 0, 10);
    const left = Path.create(test_memory).?;
    defer left.destroy();
    addSquare(left, 0, 0, 6);
    const lower = Path.create(test_memory).?;
    defer lower.destroy();
    addSquare(lower, 4, 4, 6);
    try testing.expectEqual(vector.VECTOR_OK, canvas.pushClip(left, .{}, vector.RULE_NONZERO));
    try testing.expectEqual(vector.VECTOR_OK, canvas.pushClip(lower, .{}, vector.RULE_NONZERO));
    _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    // Only where the two meet.
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[5 * 10 + 5]);
    try testing.expectEqual(@as(Pen, 0), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 10 + 8]);
    canvas.popClip();
    _ = canvas.fill(all, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[8 * 10 + 8]);
    canvas.popClip();
    try testing.expectEqual(@as(u32, 0), canvas.clip_depth);
    // Even-odd: a square inside a square is a hole in the clip.
    @memset(&pens, 0);
    const ring = Path.create(test_memory).?;
    defer ring.destroy();
    addSquare(ring, 0, 0, 10);
    addSquare(ring, 3, 3, 4);
    _ = canvas.pushClip(ring, .{}, vector.RULE_EVENODD);
    _ = canvas.fill(all, .{}, &solid(0, 1, 0), vector.RULE_NONZERO);
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pens[1 * 10 + 1]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 5]);
}

test "a clip under a layer: the layer's shapes go through it once, at its opacity; one pushed on a layer goes with it" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const left = Path.create(test_memory).?;
    defer left.destroy();
    addSquare(left, 0, 0, 5);
    const first = Path.create(test_memory).?;
    defer first.destroy();
    addSquare(first, 0, 0, 7);
    const second = Path.create(test_memory).?;
    defer second.destroy();
    addSquare(second, 3, 3, 7);
    _ = canvas.pushClip(left, Matrix.scale(1, 2), vector.RULE_NONZERO);
    _ = canvas.pushLayer(0.5);
    _ = canvas.fill(first, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    _ = canvas.fill(second, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    canvas.popLayer();
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0x80FF0000), pens[4 * 10 + 4]);
    try testing.expectEqual(@as(Pen, 0x80FF0000), pens[8 * 10 + 4]);
    try testing.expectEqual(@as(Pen, 0), pens[4 * 10 + 6]);
    // A clip pushed on a layer and not popped: popped with the layer.
    @memset(&pens, 0);
    _ = canvas.pushLayer(1);
    _ = canvas.pushClip(left, .{}, vector.RULE_NONZERO);
    canvas.popLayer();
    try testing.expectEqual(@as(u32, 0), canvas.clip_depth);
    _ = canvas.fill(first, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[6 * 10 + 6]);
}

test "masks: by luminance, by coverage, the other way round, inside a clip, and one with nothing drawn" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const all = Path.create(test_memory).?;
    defer all.destroy();
    addSquare(all, 0, 0, 10);
    const left = Path.create(test_memory).?;
    defer left.destroy();
    addSquare(left, 0, 0, 5);
    const right = Path.create(test_memory).?;
    defer right.destroy();
    addSquare(right, 5, 0, 5);
    // White on the left, grey on the right: all of it, half of it.
    try testing.expectEqual(vector.VECTOR_OK, canvas.beginMask());
    _ = canvas.fill(left, Matrix.scale(1, 2), &solid(1, 1, 1), vector.RULE_NONZERO);
    _ = canvas.fill(right, Matrix.scale(1, 2), &solid(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0), vector.RULE_NONZERO);
    // Nothing of the mask is seen.
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 2]);
    try testing.expectEqual(vector.VECTOR_OK, canvas.endMask(vector.MASK_LUMINANCE));
    _ = canvas.fill(all, .{}, &solid(0, 0, 1), vector.RULE_NONZERO);
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0xFF0000FF), pens[5 * 10 + 2]);
    try testing.expectEqual(@as(Pen, 0x800000FF), pens[5 * 10 + 7]);
    // By coverage, the grey is all of it; the other way round, none, and
    // the rest of the canvas all.
    for ([_]u32{ vector.MASK_ALPHA, vector.MASK_ALPHA | vector.MASK_INVERT }) |kind| {
        @memset(&pens, 0);
        _ = canvas.beginMask();
        _ = canvas.fill(right, .{}, &solid(0.5, 0.5, 0.5), vector.RULE_NONZERO);
        try testing.expectEqual(vector.VECTOR_OK, canvas.endMask(kind));
        _ = canvas.fill(all, .{}, &solid(0, 1, 0), vector.RULE_NONZERO);
        canvas.popClip();
        const inverted = kind & vector.MASK_INVERT != 0;
        try testing.expectEqual(@as(Pen, if (inverted) 0 else 0xFF00FF00), pens[2 * 10 + 7]);
        try testing.expectEqual(@as(Pen, if (inverted) 0xFF00FF00 else 0), pens[2 * 10 + 2]);
        try testing.expectEqual(@as(Pen, if (inverted) 0xFF00FF00 else 0), pens[7 * 10 + 7]);
    }
    // A mask inside a clip, drawn without it, made inside it.
    @memset(&pens, 0);
    _ = canvas.pushClip(left, Matrix.scale(2, 1), vector.RULE_NONZERO);
    _ = canvas.beginMask();
    _ = canvas.fill(all, .{}, &solid(1, 1, 1), vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, canvas.endMask(vector.MASK_LUMINANCE));
    _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    canvas.popClip();
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[2 * 10 + 2]);
    try testing.expectEqual(@as(Pen, 0), pens[7 * 10 + 2]);
    // Nothing drawn on a mask: nothing shows through it.
    @memset(&pens, 0);
    _ = canvas.beginMask();
    _ = canvas.endMask(vector.MASK_LUMINANCE);
    _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 5]);
    // No mask begun.
    try testing.expectEqual(vector.VECTORERR_DEPTH, canvas.endMask(vector.MASK_ALPHA));
    try testing.expectEqual(@as(u32, 0), canvas.clip_depth);
    try testing.expectEqual(@as(u32, 0), canvas.depth);
}

test "a group on a layer goes through a mask whole; a layer left pushed in a mask is put down on it" {
    const canvas = Canvas.create(test_memory, 10, 10).?;
    defer canvas.destroy();
    var pens: [100]Pen = @splat(0);
    canvas.setPens(&pens, 0);
    const all = Path.create(test_memory).?;
    defer all.destroy();
    addSquare(all, 0, 0, 10);
    const left = Path.create(test_memory).?;
    defer left.destroy();
    addSquare(left, 0, 0, 5);
    _ = canvas.beginMask();
    _ = canvas.pushLayer(1);
    _ = canvas.fill(left, Matrix.scale(1, 2), &solid(1, 1, 1), vector.RULE_NONZERO);
    try testing.expectEqual(vector.VECTOR_OK, canvas.endMask(vector.MASK_LUMINANCE));
    try testing.expectEqual(@as(u32, 0), canvas.depth);
    _ = canvas.pushLayer(0.5);
    _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
    canvas.popLayer();
    canvas.popClip();
    try testing.expectEqual(@as(Pen, 0x80FF0000), pens[5 * 10 + 2]);
    try testing.expectEqual(@as(Pen, 0), pens[5 * 10 + 7]);
}

test "a clip or a mask without the memory: drawn as if it were not there, pops still matching" {
    for ([_]usize{ 10 * 10, 10 * 10 * @sizeOf(Pen) }) |size| {
        refused_size = size;
        const canvas = Canvas.create(refusing, 10, 10).?;
        defer canvas.destroy();
        var pens: [100]Pen = @splat(0);
        canvas.setPens(&pens, 0);
        const all = Path.create(test_memory).?;
        defer all.destroy();
        addSquare(all, 0, 0, 10);
        const left = Path.create(test_memory).?;
        defer left.destroy();
        addSquare(left, 0, 0, 5);
        if (size == 10 * 10) {
            try testing.expectEqual(vector.VECTORERR_NOMEM, canvas.pushClip(left, .{}, vector.RULE_NONZERO));
        } else {
            // No layer for the mask: what is drawn on it is not seen.
            try testing.expectEqual(vector.VECTORERR_NOMEM, canvas.beginMask());
            _ = canvas.fill(left, .{}, &solid(1, 1, 1), vector.RULE_NONZERO);
            try testing.expectEqual(@as(Pen, 0), pens[1 * 10 + 1]);
            try testing.expectEqual(vector.VECTORERR_NOMEM, canvas.endMask(vector.MASK_LUMINANCE));
        }
        try testing.expectEqual(@as(u32, 1), canvas.clip_depth);
        _ = canvas.fill(all, .{}, &solid(1, 0, 0), vector.RULE_NONZERO);
        canvas.popClip();
        try testing.expectEqual(@as(Pen, 0xFFFF0000), pens[8 * 10 + 8]);
        try testing.expectEqual(@as(u32, 0), canvas.clip_depth);
    }
    refused_size = 0;
    // Past the most clips: nothing more is clipped; pops still match.
    const canvas = Canvas.create(test_memory, 4, 4).?;
    defer canvas.destroy();
    const path = Path.create(test_memory).?;
    defer path.destroy();
    addSquare(path, 0, 0, 4);
    for (0..vector.MAX_CLIPS) |_| try testing.expectEqual(vector.VECTOR_OK, canvas.pushClip(path, .{}, vector.RULE_NONZERO));
    try testing.expectEqual(vector.VECTORERR_DEPTH, canvas.pushClip(path, .{}, vector.RULE_NONZERO));
    _ = canvas.beginMask();
    try testing.expectEqual(vector.VECTORERR_DEPTH, canvas.endMask(vector.MASK_ALPHA));
    canvas.popClip();
    canvas.popClip();
    try testing.expectEqual(@as(u32, vector.MAX_CLIPS), canvas.clip_depth);
    // The rest left pushed, given back with the canvas.
}
