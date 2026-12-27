// SPDX-License-Identifier: MIT
//! What SVG's attributes hold, read out of their text: numbers, lengths
//! and transforms; and the colours and paints the drawing takes from
//! the styles css.library computed (since 1.9; css.library reads the
//! properties).
//!
//! **Lengths** are in user units, which are pixels: `px` and none, and
//! `pt`, `pc`, `mm`, `cm` and `in` at 96 to the inch, and `em` the
//! font's size - `resolveAt` given the size, 16 for no font (since 1.7).
//! CSS's other units of a font, of the root's and of the page (`ex`,
//! `ch`, `cap`, `ic`, `lh`, `rem` ... `rlh`, `vw` ... `vmax`; since 1.20)
//! are kept as a `Unit` and an amount: the drawing turns them into units
//! by the element's font, the root's and the picture's size
//! (`Painter.lengthIn`), `resolveAt` by CSS's fallbacks. A percentage is
//! of the viewport's
//! width, height, or the length SVG takes for neither - its diagonal
//! over the square root of two - and is turned into units by whoever
//! knows the viewport.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const css = sdk.css;
const xml = @import("xml.zig");
const numeral = @import("numeral");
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

/// A number as SVG writes it - a sign, digits with a point among them,
/// an exponent -, read by numeral.library (since 1.16): the float
/// nearest it; null past the largest float.
fn parseFloat(text: []const u8) ?f32 {
    const wide = numeral.read(text) orelse return null;
    if (@abs(wide) > std.math.floatMax(f32)) return null;
    return numeral.single(wide, text);
}

/// Which of the viewport's sides a percentage is of.
pub const Axis = enum { x, y, other };

/// A length: a number of units, or a percentage still to be taken of
/// the viewport.
pub const Length = struct {
    /// In units, a font's size taken as 16; or a percentage.
    value: f32,
    percent: bool = false,
    /// A length in one of CSS's units of a font, of the root's or of the
    /// page (`em` since 1.7, the others since 1.20): `amount` of them.
    /// `value` is then what it comes to of the font 16, a page's unit
    /// the bare number.
    unit: Unit = .none,
    amount: f32 = 0,
    /// Units added to a percentage: CSS's `calc(10% + 5px)` (since 1.9).
    plus: f32 = 0,

    /// Whether it is in a unit of the page's (`vw` ...).
    pub fn ofPage(l: Length) bool {
        return switch (l.unit) {
            .vw, .vh, .vmin, .vmax => true,
            else => false,
        };
    }

    /// In units, `viewport` being the viewport's width and height, and
    /// the font 16.
    pub fn resolve(l: Length, axis: Axis, viewport: [2]f32) f32 {
        return l.resolveAt(axis, viewport, 16);
    }

    /// The same, of a font `font_size` in size. A length in a unit of
    /// the font's measures takes CSS's fallbacks for them, of the root
    /// the font 16, and a unit of the page `viewport`'s.
    pub fn resolveAt(l: Length, axis: Axis, viewport: [2]f32, font_size: f32) f32 {
        if (l.unit != .none) return l.amount * Units.fallback(font_size, viewport).of(l.unit);
        if (!l.percent) return l.value;
        const of = switch (axis) {
            .x => viewport[0],
            .y => viewport[1],
            .other => @sqrt((viewport[0] * viewport[0] + viewport[1] * viewport[1]) / 2),
        };
        // Multiplied before divided, as Chrome 159 works it out: 70% of
        // 620 exactly 434 (1.28).
        return l.value * of / 100 + l.plus;
    }
};

/// CSS's units of a font's measures and of the page an attribute's
/// length may be in besides `em` (since 1.20): of the element's font,
/// of the root's (`rem` ... `ric`), and of the page - its small, large
/// and dynamic ones (`svw` ...) the same, and `vi` and `vb` `vw` and
/// `vh`, as Chrome has them for an SVG picture.
pub const Unit = enum(u8) { none, em, ex, ch, cap, ic, lh, rem, rex, rch, rcap, ric, rlh, vw, vh, vmin, vmax };

/// What one of each `Unit` comes to, in units: of the font `size`,
/// whose `ex`, `ch`, `cap`, `ic` and `lh` are `font`, of the root's
/// font of `root_size`, whose measures are `root`, and of the page
/// `page`.
pub const Units = struct {
    size: f32,
    font: [5]f32,
    root: [5]f32,
    /// `rem`: the root's font's size - not its `ic`, the fourth of
    /// `root`, which its face's ideograph may make another.
    root_size: f32 = 16,
    page: [2]f32,

    /// The measures of a font of `size` where the font cannot say
    /// them, as css.library has them: `ex` and `ch` half its size, `cap`
    /// 0.7 of it, `ic` all of it, `lh` 1.2 times it (`normal`).
    pub fn measures(size: f32) [5]f32 {
        return .{ size / 2, size / 2, size * 0.7, size, size * 1.2 };
    }

    /// The fallbacks: the font `font_size`, the root's 16, the page
    /// `page`.
    pub fn fallback(font_size: f32, page: [2]f32) Units {
        return .{ .size = font_size, .font = measures(font_size), .root = measures(16), .page = page };
    }

    pub fn of(u: Units, unit: Unit) f32 {
        return switch (unit) {
            .none => 1,
            .em => u.size,
            .ex => u.font[0],
            .ch => u.font[1],
            .cap => u.font[2],
            .ic => u.font[3],
            .lh => u.font[4],
            .rem => u.root_size,
            .rex => u.root[0],
            .rch => u.root[1],
            .rcap => u.root[2],
            .ric => u.root[3],
            .rlh => u.root[4],
            .vw => u.page[0] / 100,
            .vh => u.page[1] / 100,
            .vmin => @min(u.page[0], u.page[1]) / 100,
            .vmax => @max(u.page[0], u.page[1]) / 100,
        };
    }
};

/// The `Unit` a unit's name is, `.none` for another.
fn unitOf(name: []const u8) Unit {
    var u = name;
    // svw, lvh, dvmin ...: the page's units, of a page whose size does
    // not change.
    if (u.len >= 3 and (std.ascii.toLower(u[0]) == 's' or std.ascii.toLower(u[0]) == 'l' or std.ascii.toLower(u[0]) == 'd') and std.ascii.toLower(u[1]) == 'v') u = u[1..];
    const names = [_]struct { []const u8, Unit }{
        .{ "ex", .ex },     .{ "ch", .ch },     .{ "cap", .cap }, .{ "ic", .ic },     .{ "lh", .lh },
        .{ "rem", .rem },   .{ "rex", .rex },   .{ "rch", .rch }, .{ "rcap", .rcap }, .{ "ric", .ric },
        .{ "rlh", .rlh },   .{ "vw", .vw },     .{ "vh", .vh },   .{ "vi", .vw },     .{ "vb", .vh },
        .{ "vmin", .vmin }, .{ "vmax", .vmax },
    };
    // The prefixed names are of the page's alone.
    const page_only = u.len != name.len;
    for (names) |entry| {
        if (!eqlLower(u, entry[0])) continue;
        if (page_only and !(Length{ .value = 0, .unit = entry[1] }).ofPage()) return .none;
        return entry[1];
    }
    return .none;
}

/// A length out of the scanner, its unit with it.
pub fn lengthAt(s: *Scanner) ?Length {
    const n = s.number() orelse return null;
    const u = s.unit();
    if (u.len == 0 or eqlLower(u, "px")) return .{ .value = n };
    if (eqlLower(u, "%")) return .{ .value = n, .percent = true };
    const relative = unitOf(u);
    if (relative != .none) {
        const l = Length{ .value = n, .unit = relative, .amount = n };
        return if (l.ofPage()) l else .{ .value = n * Units.fallback(16, .{ 0, 0 }).of(relative), .unit = relative, .amount = n };
    }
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
        return .{ .value = n * 16, .unit = .em, .amount = n }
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
    // CSS's units of a font and of the page (since 1.20): their
    // fallbacks of a font of 10 in a page of 800 by 600.
    const page = [2]f32{ 800, 600 };
    try testing.expectEqual(@as(f32, 5), length("1ex").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 15), length("3ch").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 12), length("1lh").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 32), length("2rem").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 80), length("10vw").?.resolveAt(.y, page, 10));
    try testing.expectEqual(@as(f32, 12), length("2SVH").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 6), length("1vmin").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 8), length("1dvmax").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(f32, 8), length("1vi").?.resolveAt(.x, page, 10));
    try testing.expectEqual(@as(?Length, null), length("1srem"));
    try testing.expectEqual(@as(f32, 1600), length("1e2em").?.resolveAt(.x, page, 16));
    try testing.expectEqual(@as(?f32, 0.25), fraction("25%"));
    try testing.expectEqual(@as(?f32, 1), fraction("7"));
}

test "rem is the root's font's size, ric its ideograph's advance" {
    var u = Units.fallback(10, .{ 800, 600 });
    u.root = .{ 5, 6, 7, 22, 24 };
    u.root_size = 20;
    try testing.expectEqual(@as(f32, 20), u.of(.rem));
    try testing.expectEqual(@as(f32, 22), u.of(.ric));
    try testing.expectEqual(@as(f32, 24), u.of(.rlh));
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
