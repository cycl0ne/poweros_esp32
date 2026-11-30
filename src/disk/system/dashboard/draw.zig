// SPDX-License-Identifier: MIT
//! The brush the dashboard is drawn with: vector.library's canvas over
//! the window's pens, one path built again for each shape, the ways a
//! shape is painted here - a colour, a gradient down or across, one
//! round a point - the arcs a ring is drawn in, and the layers a soft
//! shadow is drawn on.
//!
//! The colours are the system's palette (`docs/colors.md`): each hue in
//! its light tone, itself and its dark tone, `0xRRGGBB`.
//!
//! The pens are 0xAARRGGBB, which is rtg's bgra32 in memory: the picture
//! goes onto the canvas gadget's RastPort with WritePixelArray in that
//! format once it is drawn (`view.zig`).

const sdk = @import("sdk");
const vector = sdk.vector;
const VectorBase = sdk.interface.vector.VectorBase;
pub const Colour = vector.Colour;
pub const Stop = vector.Stop;
pub const Paint = vector.Paint;

/// A hue of the palette in its three tones.
pub const Tones = struct { light: u32, base: u32, dark: u32 };

pub const blue = Tones{ .light = 0xA6D0FF, .base = 0x3D8BEB, .dark = 0x1D58AC };
pub const yellow = Tones{ .light = 0xFFE69A, .base = 0xF5BF3A, .dark = 0xB07F0C };
pub const green = Tones{ .light = 0xA8E9A4, .base = 0x3DB85A, .dark = 0x1D7A34 };
pub const red = Tones{ .light = 0xFFA59A, .base = 0xE5483B, .dark = 0xA3271F };
pub const orange = Tones{ .light = 0xFFCA92, .base = 0xF28C28, .dark = 0xAE560C };
pub const violet = Tones{ .light = 0xD4BBFF, .base = 0x8B5CF6, .dark = 0x5631B0 };
pub const teal = Tones{ .light = 0x96EAE2, .base = 0x1FB0A6, .dark = 0x11756F };
pub const metal = Tones{ .light = 0xF4F6F9, .base = 0xB9C0CA, .dark = 0x666E7B };
pub const iron = Tones{ .light = 0x9AA3B0, .base = 0x5A6371, .dark = 0x30353D };

pub const white: u32 = 0xFFFFFF;
pub const black: u32 = 0x000000;

/// A colour from 0xRRGGBB and how much of it covers, 0 to 1.
pub fn rgb(hex: u32, alpha: f32) Colour {
    return .{
        .r = @as(f32, @floatFromInt((hex >> 16) & 0xFF)) / 255.0,
        .g = @as(f32, @floatFromInt((hex >> 8) & 0xFF)) / 255.0,
        .b = @as(f32, @floatFromInt(hex & 0xFF)) / 255.0,
        .a = alpha,
    };
}

/// The colour `amount` of the way from `from` to `to`.
pub fn mix(from: Colour, to: Colour, amount: f32) Colour {
    const share = @min(@max(amount, 0), 1);
    const keep = 1 - share;
    return .{
        .r = from.r * keep + to.r * share,
        .g = from.g * keep + to.g * share,
        .b = from.b * keep + to.b * share,
        .a = from.a * keep + to.a * share,
    };
}

/// A colour on a scale of points: the colour at `value`, mixed between
/// the two points it lies between, the ends' beyond them.
pub const Point = struct { at: f32, colour: u32 };

pub fn onScale(scale: []const Point, value: f32) Colour {
    if (value <= scale[0].at) return rgb(scale[0].colour, 1);
    for (scale[0 .. scale.len - 1], scale[1..]) |low, high| {
        if (value <= high.at) return mix(rgb(low.colour, 1), rgb(high.colour, 1), (value - low.at) / (high.at - low.at));
    }
    return rgb(scale[scale.len - 1].colour, 1);
}

/// How hard something works, 0 to 1: teal at rest, blue, orange, red at
/// its most.
pub fn busyColour(share: f32) Colour {
    const scale = [_]Point{
        .{ .at = 0, .colour = teal.base },
        .{ .at = 0.45, .colour = blue.base },
        .{ .at = 0.75, .colour = orange.base },
        .{ .at = 1, .colour = red.base },
    };
    return onScale(&scale, share);
}

/// A temperature in degrees Celsius: teal when cool, green, yellow,
/// orange, red when hot.
pub fn heatColour(celsius: f32) Colour {
    const scale = [_]Point{
        .{ .at = 30, .colour = teal.base },
        .{ .at = 45, .colour = green.base },
        .{ .at = 62, .colour = yellow.base },
        .{ .at = 78, .colour = orange.base },
        .{ .at = 92, .colour = red.base },
    };
    return onScale(&scale, celsius);
}

/// A colour lightened: `amount` of the way to white.
pub fn lighter(colour: Colour, amount: f32) Colour {
    return mix(colour, .{ .r = 1, .g = 1, .b = 1, .a = colour.a }, amount);
}

pub const Brush = struct {
    vb: *VectorBase,
    canvas: *vector.Canvas,
    path: *vector.Path,

    /// The path emptied for the next shape.
    pub fn begin(brush: *const Brush) *vector.Path {
        brush.vb.ClearPath(brush.path);
        return brush.path;
    }

    pub fn fill(brush: *const Brush, paint: *const Paint) void {
        _ = brush.vb.FillPath(brush.canvas, brush.path, null, paint, vector.RULE_NONZERO);
    }

    pub fn fillEvenOdd(brush: *const Brush, paint: *const Paint) void {
        _ = brush.vb.FillPath(brush.canvas, brush.path, null, paint, vector.RULE_EVENODD);
    }

    /// The path stroked, its joins and ends round.
    pub fn stroke(brush: *const Brush, paint: *const Paint, width: f32) void {
        brush.strokeEnds(paint, width, vector.CAP_ROUND);
    }

    /// The path stroked, its joins round and its ends as `cap` says.
    pub fn strokeEnds(brush: *const Brush, paint: *const Paint, width: f32, cap: u32) void {
        const how = vector.Stroke{ .width = width, .join = vector.JOIN_ROUND, .cap = cap };
        _ = brush.vb.StrokePath(brush.canvas, brush.path, null, paint, &how);
    }

    // --- shapes -------------------------------------------------------------------

    pub fn circle(brush: *const Brush, x: f32, y: f32, radius: f32) void {
        brush.vb.AddEllipse(brush.begin(), x, y, radius, radius);
    }

    pub fn roundRect(brush: *const Brush, x: f32, y: f32, width: f32, height: f32, radius: f32) void {
        brush.vb.AddRect(brush.begin(), &.{ .x = x, .y = y, .width = width, .height = height }, radius, radius);
    }

    /// One line.
    pub fn line(brush: *const Brush, x1: f32, y1: f32, x2: f32, y2: f32) void {
        const path = brush.begin();
        brush.vb.MoveTo(path, x1, y1);
        brush.vb.LineTo(path, x2, y2);
    }

    /// An arc of the circle round (`x`, `y`) of `radius`, from `from` to
    /// `to` of a turn - 0 at the top, going clockwise - for a stroke.
    /// Nothing for an arc of no length; a whole turn is the circle.
    pub fn arc(brush: *const Brush, x: f32, y: f32, radius: f32, from: f32, to: f32) bool {
        const turn = to - from;
        if (turn <= 0.0005) return false;
        if (turn >= 0.9995) {
            brush.circle(x, y, radius);
            return true;
        }
        const path = brush.begin();
        const start = pointOn(x, y, radius, from);
        const end = pointOn(x, y, radius, to);
        brush.vb.MoveTo(path, start[0], start[1]);
        const large: u32 = if (turn > 0.5) vector.ARC_LARGE else 0;
        brush.vb.ArcTo(path, radius, radius, 0, large | vector.ARC_SWEEP, end[0], end[1]);
        return true;
    }

    // --- layers ---------------------------------------------------------------------

    /// What is drawn until `drop` goes onto a layer put down at `opacity`.
    pub fn layer(brush: *const Brush, opacity: f32) bool {
        return brush.vb.PushLayer(brush.canvas, opacity) == vector.VECTOR_OK;
    }

    /// The layer softened by `deviation` pixels.
    pub fn blur(brush: *const Brush, deviation: f32) void {
        _ = brush.vb.BlurLayer(brush.canvas, deviation, deviation);
    }

    pub fn drop(brush: *const Brush) void {
        brush.vb.PopLayer(brush.canvas);
    }
};

/// The point `turn` of the way round the circle round (`x`, `y`): 0 at
/// its top, a quarter at its right.
pub fn pointOn(x: f32, y: f32, radius: f32, turn: f32) [2]f32 {
    const radians = turn * 2 * 3.14159265;
    return .{ x + @sin(radians) * radius, y - @cos(radians) * radius };
}

// --- paints -----------------------------------------------------------------------------

pub fn solid(colour: Colour) Paint {
    return .{ .kind = vector.PAINT_SOLID, .colour = colour };
}

/// Two stops, kept by the caller for as long as the paint is used.
pub const Two = [2]Stop;

pub fn two(from: Colour, to: Colour) Two {
    return .{ .{ .offset = 0, .colour = from }, .{ .offset = 1, .colour = to } };
}

/// From (x1, y1) to (x2, y2) through `stops`.
pub fn linear(stops: []const Stop, x1: f32, y1: f32, x2: f32, y2: f32) Paint {
    return .{
        .kind = vector.PAINT_LINEAR,
        .stops = stops.ptr,
        .stop_count = @intCast(stops.len),
        .x1 = x1,
        .y1 = y1,
        .x2 = x2,
        .y2 = y2,
    };
}

/// Round (x, y) out to `radius` through `stops`.
pub fn radial(stops: []const Stop, x: f32, y: f32, radius: f32) Paint {
    return .{
        .kind = vector.PAINT_RADIAL,
        .stops = stops.ptr,
        .stop_count = @intCast(stops.len),
        .cx = x,
        .cy = y,
        .r = radius,
        .fx = x,
        .fy = y,
    };
}
