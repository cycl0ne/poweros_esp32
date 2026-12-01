// SPDX-License-Identifier: MIT
//! What SVG's attributes hold, read out of their text: numbers, lengths
//! and transforms; and the colours and paints the drawing takes from
//! the styles css.library computed (since 1.9; css.library reads the
//! properties).
//!
//! **Lengths** are in user units, which are pixels: `px` and none, and
//! `pt`, `pc`, `mm`, `cm` and `in` at 96 to the inch, and `em` and `ex`
//! the font's size and half of it - `resolveAt` given the size, 16 for
//! no font (since 1.7). A percentage is of the viewport's
//! width, height, or the length SVG takes for neither - its diagonal
//! over the square root of two - and is turned into units by whoever
//! knows the viewport.


const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const css = sdk.css;
const xml = @import("xml.zig");
const Matrix = vector.Matrix;
const Colour = vector.Colour;

/// Characters read one after another, spaces and commas between.
pub const Scanner = struct {
    text: []const u8,
    at: usize = 0,

    pub fn done(s: *Scanner) bool {
        s.skipSpace();
        return s.at >= s.text.len;
    }

    pub fn skipSpace(s: *Scanner) void {
        while (s.at < s.text.len and xml.isSpace(s.text[s.at])) s.at += 1;
    }

    /// Spaces, then one comma if there is one, then spaces.
    pub fn skipSeparator(s: *Scanner) void {
        s.skipSpace();
        if (s.at < s.text.len and s.text[s.at] == ',') s.at += 1;
        s.skipSpace();
    }

    /// A character, past spaces before it; false, and nothing moved,
    /// when it is not the next.
    pub fn take(s: *Scanner, c: u8) bool {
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
        const digits_start = i;
        while (i < t.len and isDigit(t[i])) i += 1;
        var any = i > digits_start;
        if (i < t.len and t[i] == '.') {
            i += 1;
            const after = i;
            while (i < t.len and isDigit(t[i])) i += 1;
            any = any or i > after;
        }
        if (!any) return null;
        if (i < t.len and (t[i] == 'e' or t[i] == 'E')) {
            var j = i + 1;
            if (j < t.len and (t[j] == '+' or t[j] == '-')) j += 1;
            const exponent_start = j;
            while (j < t.len and isDigit(t[j])) j += 1;
            if (j > exponent_start) i = j;
        }
        const value = parseFloat(t[s.at..i]) orelse return null;
        s.at = i;
        return value;
    }

    /// A word of letters, or of letters and `%`, right after what came
    /// before: a length's unit.
    pub fn unit(s: *Scanner) []const u8 {
        const start = s.at;
        while (s.at < s.text.len and (isLetter(s.text[s.at]) or s.text[s.at] == '%')) s.at += 1;
        return s.text[start..s.at];
    }

    /// A name: letters, digits and `-`.
    pub fn word(s: *Scanner) []const u8 {
        s.skipSpace();
        const start = s.at;
        while (s.at < s.text.len and (isLetter(s.text[s.at]) or isDigit(s.text[s.at]) or s.text[s.at] == '-')) s.at += 1;
        return s.text[start..s.at];
    }
};

/// A number as SVG writes it; the digits read here, so as not to need
/// a parser of the library's.
fn parseFloat(text: []const u8) ?f32 {
    var i: usize = 0;
    var negative = false;
    if (i < text.len and (text[i] == '+' or text[i] == '-')) {
        negative = text[i] == '-';
        i += 1;
    }
    var mantissa: f64 = 0;
    var scale: i32 = 0;
    while (i < text.len and isDigit(text[i])) : (i += 1) mantissa = mantissa * 10 + @as(f64, @floatFromInt(text[i] - '0'));
    if (i < text.len and text[i] == '.') {
        i += 1;
        while (i < text.len and isDigit(text[i])) : (i += 1) {
            mantissa = mantissa * 10 + @as(f64, @floatFromInt(text[i] - '0'));
            scale -= 1;
        }
    }
    if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
        i += 1;
        var exponent_negative = false;
        if (i < text.len and (text[i] == '+' or text[i] == '-')) {
            exponent_negative = text[i] == '-';
            i += 1;
        }
        var exponent: i32 = 0;
        while (i < text.len and isDigit(text[i])) : (i += 1) exponent = @min(exponent * 10 + (text[i] - '0'), 1000);
        scale += if (exponent_negative) -exponent else exponent;
    }
    var value = mantissa;
    if (scale > 0) {
        while (scale > 0) : (scale -= 1) value *= 10;
    } else if (scale < 0) {
        // Divided by one power, not many: 0.1 comes out as 0.1.
        var power: f64 = 1;
        while (scale < 0) : (scale += 1) {
            power *= 10;
            if (power > 1e300) break;
        }
        value /= power;
    }
    if (value > std.math.floatMax(f32)) return null;
    const result: f32 = @floatCast(value);
    return if (negative) -result else result;
}

/// Which of the viewport's sides a percentage is of.
pub const Axis = enum { x, y, other };

/// A length: a number of units, or a percentage still to be taken of
/// the viewport.
pub const Length = struct {
    /// In units, a font's size taken as 16; or a percentage.
    value: f32,
    percent: bool = false,
    /// How many of the font's size it is - an `em` one, an `ex` a half;
    /// 0 for a length not of the font.
    per_font: f32 = 0,
    /// Units added to a percentage: CSS's `calc(10% + 5px)` (since 1.9).
    plus: f32 = 0,

    /// In units, `viewport` being the viewport's width and height, and
    /// the font 16.
    pub fn resolve(l: Length, axis: Axis, viewport: [2]f32) f32 {
        return l.resolveAt(axis, viewport, 16);
    }

    /// The same, of a font `font_size` in size.
    pub fn resolveAt(l: Length, axis: Axis, viewport: [2]f32, font_size: f32) f32 {
        if (l.per_font != 0) return l.per_font * font_size;
        if (!l.percent) return l.value;
        const of = switch (axis) {
            .x => viewport[0],
            .y => viewport[1],
            .other => @sqrt((viewport[0] * viewport[0] + viewport[1] * viewport[1]) / 2),
        };
        return l.value / 100 * of + l.plus;
    }
};

/// A length out of the scanner, its unit with it.
pub fn lengthAt(s: *Scanner) ?Length {
    const n = s.number() orelse return null;
    const u = s.unit();
    if (u.len == 0 or eqlLower(u, "px")) return .{ .value = n };
    if (eqlLower(u, "%")) return .{ .value = n, .percent = true };
    const per: f32 = if (eqlLower(u, "pt"))
        96.0 / 72.0
    else if (eqlLower(u, "pc"))
        16
    else if (eqlLower(u, "mm"))
        96.0 / 25.4
    else if (eqlLower(u, "cm"))
        96.0 / 2.54
    else if (eqlLower(u, "in"))
        96
    else if (eqlLower(u, "em"))
        return .{ .value = n * 16, .per_font = n }
    else if (eqlLower(u, "ex"))
        return .{ .value = n * 8, .per_font = n / 2 }
    else
        return null;
    return .{ .value = n * per };
}

/// A whole value that is one length, or null.
pub fn length(text: []const u8) ?Length {
    var s = Scanner{ .text = text };
    const l = lengthAt(&s) orelse return null;
    return if (s.done()) l else null;
}

/// A whole value that is one number, or null.
pub fn number(text: []const u8) ?f32 {
    var s = Scanner{ .text = text };
    const n = s.number() orelse return null;
    return if (s.done()) n else null;
}

/// A number or a percentage, as a fraction: a stop's offset, an
/// opacity. Held to 0 to 1.
pub fn fraction(text: []const u8) ?f32 {
    var s = Scanner{ .text = text };
    var n = s.number() orelse return null;
    if (s.take('%')) n /= 100;
    if (!s.done()) return null;
    return clamp01(n);
}

pub fn clamp01(v: f32) f32 {
    return if (v > 0) @min(v, 1) else 0;
}

// --- colours ------------------------------------------------------------------

fn fromRgb(rgb: u32, alpha: f32) Colour {
    return .{
        .r = @as(f32, @floatFromInt((rgb >> 16) & 0xFF)) / 255,
        .g = @as(f32, @floatFromInt((rgb >> 8) & 0xFF)) / 255,
        .b = @as(f32, @floatFromInt(rgb & 0xFF)) / 255,
        .a = alpha,
    };
}

pub fn fromHsl(hue_degrees: f32, saturation: f32, lightness: f32, alpha: f32) Colour {
    const hue = (hue_degrees - 360 * @floor(hue_degrees / 360)) / 60;
    const chroma = (1 - @abs(2 * lightness - 1)) * saturation;
    const x = chroma * (1 - @abs(hue - 2 * @floor(hue / 2) - 1));
    const m = lightness - chroma / 2;
    const rgb: [3]f32 = if (hue < 1) .{ chroma, x, 0 } else if (hue < 2) .{ x, chroma, 0 } else if (hue < 3) .{ 0, chroma, x } else if (hue < 4) .{ 0, x, chroma } else if (hue < 5) .{ x, 0, chroma } else .{ chroma, 0, x };
    return .{ .r = clamp01(rgb[0] + m), .g = clamp01(rgb[1] + m), .b = clamp01(rgb[2] + m), .a = alpha };
}

/// A colour as css.library computed it, as it is drawn (since 1.9):
/// sRGB's and `hsl()`'s from their numbers - as 1.8 read them - the
/// others from what css.library brought into sRGB's gamut;
/// `currentColor` the colour `current`.
pub fn fromComputed(c: css.Colour, current: Colour) Colour {
    if (c.current) return current;
    const alpha = clamp01(c.alpha);
    return switch (c.space) {
        .srgb => .{ .r = clamp01(c.c[0]), .g = clamp01(c.c[1]), .b = clamp01(c.c[2]), .a = alpha },
        .hsl => fromHsl(c.c[0], clamp01(c.c[1] / 100), clamp01(c.c[2] / 100), alpha),
        else => fromRgb(c.argb & 0xFFFFFF, alpha),
    };
}

/// What a `fill` or a `stroke` paints in.
pub const Paint = union(enum) {
    none,
    colour: Colour,
    /// The `color` property's.
    current,
    /// The paint of the shape a marker is on, or of the `use` that draws
    /// the element (SVG 2; since 1.7).
    context_fill,
    context_stroke,
    /// A gradient or a pattern by its id, and what to paint if there is
    /// none by it.
    url: struct { id: []const u8, fallback: Fallback },

    pub const Fallback = union(enum) { none, colour: Colour, current, absent };
};

// --- transforms ---------------------------------------------------------------

/// A `transform` or `gradientTransform` list, its parts applied right to
/// left as SVG has them; null for one in error, which SVG draws as none.
pub fn transform(text: []const u8) ?Matrix {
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
        const pi: f32 = 3.14159265;
        const part: Matrix = if (xml.eql(name, "matrix") and n == 6)
            .{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] }
        else if (xml.eql(name, "translate") and (n == 1 or n == 2))
            Matrix.translate(v[0], if (n == 2) v[1] else 0)
        else if (xml.eql(name, "scale") and (n == 1 or n == 2))
            Matrix.scale(v[0], if (n == 2) v[1] else v[0])
        else if (xml.eql(name, "rotate") and n == 1)
            Matrix.rotate(v[0])
        else if (xml.eql(name, "rotate") and n == 3)
            Matrix.translate(v[1], v[2]).then(Matrix.rotate(v[0])).then(Matrix.translate(-v[1], -v[2]))
        else if (xml.eql(name, "skewX") and n == 1)
            .{ .c = @tan(v[0] * pi / 180) }
        else if (xml.eql(name, "skewY") and n == 1)
            .{ .b = @tan(v[0] * pi / 180) }
        else
            return null;
        m = m.then(part);
    }
}

// --- small things -----------------------------------------------------------------

pub fn trim(text: []const u8) []const u8 {
    var start: usize = 0;
    var end = text.len;
    while (start < end and xml.isSpace(text[start])) start += 1;
    while (end > start and xml.isSpace(text[end - 1])) end -= 1;
    return text[start..end];
}

/// Equal, ignoring case; `lower` written in lower case.
pub fn eqlLower(text: []const u8, lower: []const u8) bool {
    if (text.len != lower.len) return false;
    for (text, lower) |a, b| if (std.ascii.toLower(a) != b) return false;
    return true;
}

fn isDigit(c: u8) bool {
    return c >= '0' and c <= '9';
}

fn isLetter(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z');
}

// --- tests ---------------------------------------------------------------------

const testing = std.testing;

test "numbers, lengths in every unit, fractions" {
    try testing.expectEqual(@as(?f32, 48), number("48.000000"));
    try testing.expectEqual(@as(?f32, -0.5), number(" -.5 "));
    try testing.expectApproxEqAbs(@as(f32, 1.5e-3), number("1.5e-3").?, 1e-9);
    try testing.expectEqual(@as(?f32, null), number("1 2"));
    try testing.expectEqual(@as(f32, 48), length("48.000000px").?.value);
    try testing.expectEqual(@as(f32, 96), length("1in").?.value);
    try testing.expectApproxEqAbs(@as(f32, 37.795), length("1cm").?.value, 0.01);
    try testing.expectEqual(@as(f32, 16), length("12pt").?.value);
    const half = length("50%").?;
    try testing.expect(half.percent);
    try testing.expectEqual(@as(f32, 30), half.resolve(.y, .{ 100, 60 }));
    try testing.expectEqual(@as(?Length, null), length("3furlongs"));
    try testing.expectEqual(@as(?f32, 0.25), fraction("25%"));
    try testing.expectEqual(@as(?f32, 1), fraction("7"));
}

test "transforms: a list applied right to left, and one in error" {
    const m = transform("translate(10,20) scale(2)").?;
    try testing.expectEqual(vector.Point{ .x = 12, .y = 22 }, m.apply(.{ .x = 1, .y = 1 }));
    const r = transform("rotate(90 10 10)").?;
    const p = r.apply(.{ .x = 20, .y = 10 });
    try testing.expectApproxEqAbs(@as(f32, 10), p.x, 0.001);
    try testing.expectApproxEqAbs(@as(f32, 20), p.y, 0.001);
    const full = transform("matrix(-2.774389,0,0,1.969706,112.7623,-872.8854)").?;
    try testing.expectApproxEqAbs(@as(f32, -2.774389), full.a, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, -872.8854), full.f, 1e-3);
    try testing.expectApproxEqAbs(@as(f32, 1), transform("skewX(45)").?.c, 1e-5);
    try testing.expect(transform("translate(1,2") == null);
    try testing.expect(transform("spin(3)") == null);
    try testing.expect(transform("").?.isIdentity());
}

test "colours as css.library computed them: sRGB's and hsl()'s from their numbers, the others' sRGB, currentColor" {
    const red = fromComputed(.{ .argb = 0xFFFF0000, .c = .{ 1, 0, 0 } }, .{});
    try testing.expectEqual(Colour{ .r = 1 }, red);
    const green = fromComputed(.{ .argb = 0x8000FF00, .c = .{ 120, 100, 50 }, .alpha = 0.5, .space = .hsl }, .{});
    try testing.expectEqual(@as(f32, 1), green.g);
    try testing.expectEqual(@as(f32, 0.5), green.a);
    const lab = fromComputed(.{ .argb = 0xFF336699, .c = .{ 40, 0, -30 }, .space = .lab }, .{});
    try testing.expectEqual(@as(f32, 0x66) / 255, lab.g);
    try testing.expectEqual(Colour{ .b = 1 }, fromComputed(.{ .current = true }, .{ .b = 1 }));
}

test "a percentage and units: calc()'s sum" {
    const sum = Length{ .value = 50, .percent = true, .plus = 5 };
    try testing.expectEqual(@as(f32, 55), sum.resolve(.x, .{ 100, 60 }));
}
