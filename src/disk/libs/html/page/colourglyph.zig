// SPDX-License-Identifier: MIT
//! A glyph of colour layers painted (since 1.7): the steps
//! truetype.library's `GlyphPaints` gives for it (`COLR`, versions 0 and
//! 1), in the palette its font was opened in (diskfont.library's
//! `DFA_Palette` and `DFA_PaletteColours`, which `font-palette` asks),
//! put down by vector.library - transforms, clips to an outline or a
//! box, fills of a colour or a gradient, layers blended as each says.

const std = @import("std");
const sdk = @import("sdk");
const truetype = sdk.truetype;
const vector = sdk.vector;
const engine = @import("html");

/// The blend mode each of a colour glyph's ways of putting a layer down
/// (`truetype.COMPOSE_*`) is.
const blend_of_compose = [_]u32{
    vector.BLEND_CLEAR,            vector.BLEND_COPY,         vector.BLEND_DESTINATION,      vector.BLEND_NORMAL,
    vector.BLEND_DESTINATION_OVER, vector.BLEND_SOURCE_IN,    vector.BLEND_DESTINATION_IN,   vector.BLEND_SOURCE_OUT,
    vector.BLEND_DESTINATION_OUT,  vector.BLEND_SOURCE_ATOP,  vector.BLEND_DESTINATION_ATOP, vector.BLEND_XOR,
    vector.BLEND_PLUS_LIGHTER,     vector.BLEND_SCREEN,       vector.BLEND_OVERLAY,          vector.BLEND_DARKEN,
    vector.BLEND_LIGHTEN,          vector.BLEND_COLOUR_DODGE, vector.BLEND_COLOUR_BURN,      vector.BLEND_HARD_LIGHT,
    vector.BLEND_SOFT_LIGHT,       vector.BLEND_DIFFERENCE,   vector.BLEND_EXCLUSION,        vector.BLEND_MULTIPLY,
    vector.BLEND_HUE,              vector.BLEND_SATURATION,   vector.BLEND_COLOUR,           vector.BLEND_LUMINOSITY,
};

comptime {
    if (blend_of_compose.len != truetype.COMPOSE_LUMINOSITY + 1) @compileError("a way of putting a layer down without its blend mode");
}

/// The most steps a glyph is painted with.
const most_steps = 4096;

/// What a glyph is painted on, and with: the canvas, a path, the memory
/// for the steps, and `adder` - `fn add(adder, outline, glyph, path)
/// bool`, a glyph's outline added to the path in the font's units, y up.
/// `Vb` is vector.library's base and `Tb` truetype.library's - or what
/// answers their calls by the same names, as tools/htmlcompare hands
/// (`tools/vectordirect`, `tools/svgdraw`'s `Sources`).
pub fn Painter(comptime Vb: type, comptime Tb: type, comptime Adder: type) type {
    return struct {
        vb: *Vb,
        tb: *Tb,
        canvas: *vector.Canvas,
        path: *vector.Path,
        memory: engine.memory.Memory,
        adder: Adder,
        /// The canvas's size, in pixels.
        width: f32,
        height: f32,

        const P = @This();

        /// The glyph `glyph` of `outline` painted through `placed` - the
        /// font's units, y up, into the canvas's pixels -, the text's
        /// colour `foreground`. False where it has no colour layers, or
        /// without the memory for its steps.
        pub fn paint(p: *P, outline: *truetype.Outline, glyph: u32, placed: vector.Matrix, foreground: vector.Colour) bool {
            const count = @min(p.tb.GlyphPaints(outline, glyph, null, 0), most_steps);
            if (count == 0) return false;
            const steps = p.memory.alloc(truetype.PaintStep, count) orelse return false;
            defer p.memory.free(truetype.PaintStep, steps);
            const stops = p.memory.alloc(vector.Stop, count) orelse return false;
            defer p.memory.free(vector.Stop, stops);
            const transforms = p.memory.alloc(vector.Matrix, count) orelse return false;
            defer p.memory.free(vector.Matrix, transforms);
            const boxes = p.memory.alloc(vector.Rect, count) orelse return false;
            defer p.memory.free(vector.Rect, boxes);
            const written = @min(p.tb.GlyphPaints(outline, glyph, steps.ptr, count), count);

            const whole = vector.Rect{ .width = p.width, .height = p.height };
            var current = placed;
            var transform_count: u32 = 0;
            var clip_count: u32 = 0;
            var layer_count: u32 = 0;
            var at: u32 = 0;
            while (at < written) : (at += 1) {
                const step = &steps[at];
                switch (step.kind) {
                    truetype.STEP_PUSH_TRANSFORM => {
                        transforms[transform_count] = current;
                        transform_count += 1;
                        current = current.then(step.matrix);
                    },
                    truetype.STEP_POP_TRANSFORM => if (transform_count > 0) {
                        transform_count -= 1;
                        current = transforms[transform_count];
                    },
                    truetype.STEP_PUSH_CLIP_GLYPH, truetype.STEP_PUSH_CLIP_BOX => {
                        p.vb.ClearPath(p.path);
                        if (step.kind == truetype.STEP_PUSH_CLIP_GLYPH) {
                            _ = p.adder.add(outline, step.glyph, p.path);
                        } else {
                            p.vb.AddRect(p.path, &.{ .x = step.x0, .y = step.y0, .width = step.x1 - step.x0, .height = step.y1 - step.y0 }, 0, 0);
                        }
                        var box: vector.Rect = .{};
                        if (!p.vb.PathBounds(p.path, &current, &box)) box = .{};
                        boxes[clip_count] = box;
                        clip_count += 1;
                        _ = p.vb.PushClip(p.canvas, p.path, &current, vector.RULE_NONZERO);
                    },
                    truetype.STEP_POP_CLIP => if (clip_count > 0) {
                        clip_count -= 1;
                        p.vb.PopClip(p.canvas);
                    },
                    truetype.STEP_FILL, truetype.STEP_FILL_GLYPH => {
                        const following = steps[at + 1 ..][0..@min(step.stop_count, written - at - 1)];
                        at += @intCast(following.len);
                        var brush = brushOf(step, following, stops.ptr, foreground);
                        p.vb.ClearPath(p.path);
                        if (step.kind == truetype.STEP_FILL) {
                            // The box all the clips are in, in pixels.
                            var region: ?vector.Rect = whole;
                            for (boxes[0..clip_count]) |box| region = meet(region orelse break, box);
                            const filled = region orelse continue;
                            if (!(filled.width > 0) or !(filled.height > 0)) continue;
                            p.vb.AddRect(p.path, &filled, 0, 0);
                            brush.matrix = current;
                            _ = p.vb.FillPath(p.canvas, p.path, null, &brush, vector.RULE_NONZERO);
                        } else {
                            if (!p.adder.add(outline, step.glyph, p.path)) continue;
                            brush.matrix = step.matrix;
                            _ = p.vb.FillPath(p.canvas, p.path, &current, &brush, vector.RULE_NONZERO);
                        }
                    },
                    truetype.STEP_PUSH_LAYER => {
                        _ = p.vb.PushBlendLayer(p.canvas, 1, blend_of_compose[@min(step.mode, blend_of_compose.len - 1)]);
                        layer_count += 1;
                    },
                    truetype.STEP_POP_LAYER => if (layer_count > 0) {
                        layer_count -= 1;
                        p.vb.PopLayer(p.canvas);
                    },
                    else => {},
                }
            }
            while (clip_count > 0) : (clip_count -= 1) p.vb.PopClip(p.canvas);
            while (layer_count > 0) : (layer_count -= 1) p.vb.PopLayer(p.canvas);
            p.vb.ClearPath(p.path);
            return true;
        }

        /// The glyph's outline filled in `colour`, through `placed`.
        pub fn fill(p: *P, outline: *truetype.Outline, glyph: u32, placed: vector.Matrix, colour: vector.Colour) void {
            p.vb.ClearPath(p.path);
            if (!p.adder.add(outline, glyph, p.path)) return;
            const brush = vector.Paint{ .kind = vector.PAINT_SOLID, .colour = colour };
            _ = p.vb.FillPath(p.canvas, p.path, &placed, &brush, vector.RULE_NONZERO);
            p.vb.ClearPath(p.path);
        }
    };
}

/// The paint of a step: its colour, or its gradient with the stops that
/// follow it put in `stops`; `foreground` for a colour that is the
/// text's.
fn brushOf(step: *const truetype.PaintStep, following: []const truetype.PaintStep, stops: [*]vector.Stop, foreground: vector.Colour) vector.Paint {
    if (step.brush == truetype.BRUSH_SOLID) return .{ .colour = stepColour(step, foreground) };
    for (following, 0..) |stop, nth| stops[nth] = .{ .offset = stop.offset, .colour = stepColour(&stop, foreground) };
    var brush = vector.Paint{
        .stops = stops,
        .stop_count = @intCast(following.len),
        .spread = switch (step.extend) {
            truetype.EXTEND_REPEAT => vector.SPREAD_REPEAT,
            truetype.EXTEND_REFLECT => vector.SPREAD_REFLECT,
            else => vector.SPREAD_PAD,
        },
    };
    switch (step.brush) {
        truetype.BRUSH_LINEAR => {
            brush.kind = vector.PAINT_LINEAR;
            brush.x1 = step.x0;
            brush.y1 = step.y0;
            brush.x2 = step.x1;
            brush.y2 = step.y1;
        },
        truetype.BRUSH_RADIAL => {
            brush.kind = vector.PAINT_RADIAL;
            brush.fx = step.x0;
            brush.fy = step.y0;
            brush.fr = step.r0;
            brush.cx = step.x1;
            brush.cy = step.y1;
            brush.r = step.r1;
        },
        else => {
            brush.kind = vector.PAINT_SWEEP;
            brush.cx = step.x0;
            brush.cy = step.y0;
            brush.start_angle = step.start_angle;
            brush.end_angle = step.end_angle;
        },
    }
    return brush;
}

fn stepColour(step: *const truetype.PaintStep, foreground: vector.Colour) vector.Colour {
    if (step.flags & truetype.STEPF_FOREGROUND != 0) return .{ .r = foreground.r, .g = foreground.g, .b = foreground.b, .a = foreground.a * step.alpha };
    return .{ .r = step.red, .g = step.green, .b = step.blue, .a = step.alpha };
}

/// Where two boxes overlap; null where they do not.
fn meet(box: vector.Rect, other: vector.Rect) ?vector.Rect {
    const left = @max(box.x, other.x);
    const top = @max(box.y, other.y);
    const right = @min(box.x + box.width, other.x + other.width);
    const bottom = @min(box.y + box.height, other.y + other.height);
    if (!(right > left) or !(bottom > top)) return null;
    return .{ .x = left, .y = top, .width = right - left, .height = bottom - top };
}
