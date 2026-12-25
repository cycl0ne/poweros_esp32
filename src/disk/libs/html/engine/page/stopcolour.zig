// SPDX-License-Identifier: MIT
//! A gradient stop's colour as vector.library mixes it (html.library
//! 1.76): sRGB carried on past its gamut, from the components the stop
//! was written with - not the colour css.library maps into sRGB's gamut
//! to draw it. A gradient between two colours outside the gamut mixes
//! the colours themselves, and only what each pixel comes to is held to
//! the gamut, as Chrome (Skia) does; `lch(50% 100 0deg)` to
//! `lch(50% 100 80deg)` goes through the hues between at that chroma.
//!
//! A component a stop leaves out (`none`) takes its neighbour's - the
//! stop before's on the side towards it, the one after's on the other
//! (CSS Color 4 §12.2, "Interpolating with Missing Components") -,
//! where the neighbour is written in the same space and the gradient
//! mixes in one of the same kind - an RGB space's or XYZ's, Lab's,
//! LCH's, HSL's, HWB's -, whose component it is too; 0 otherwise, as
//! Chrome 159 mixes `rgb(0% 0% none)` in Oklab.
//!
//! The conversions are CSS Color 4's sample code, as css.library has
//! them (css/style/colour.zig): each space to XYZ with D65's white, Lab's
//! and ProPhoto's from D50's by Bradford's matrix, then to linear sRGB.

const std = @import("std");
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;

const Vec = [3]f64;
const Matrix = [3][3]f64;

/// `colour` in sRGB, each channel perhaps past 0 to 1; its `none`s
/// taken from `neighbour` where that is written in the same space, of
/// the kind of `mixed_in`, the gradient's.
pub fn of(colour: *const css.Colour, neighbour: ?*const css.Colour, mixed_in: css.ColourSpace) vector.Colour {
    var c = Vec{ colour.c[0], colour.c[1], colour.c[2] };
    var alpha: f64 = colour.alpha;
    if (colour.none != 0) {
        const same = if (neighbour) |n| n.space == colour.space and kindOf(colour.space) == kindOf(mixed_in) else false;
        for (0..3) |i| if (colour.none & (@as(u8, 1) << @intCast(i)) != 0) {
            c[i] = if (same) neighbour.?.c[i] else 0;
        };
        if (colour.none & 8 != 0) alpha = if (neighbour) |n| n.alpha else 0;
    }
    // A colour CSS gives no components for: what css.library draws.
    if (colour.space == .device_cmyk or colour.space == .custom or colour.current) return fromArgb(colour.argb);
    const rgb = toSrgb(colour.space, c);
    for (rgb) |v| if (!std.math.isFinite(v)) return fromArgb(colour.argb);
    return .{ .r = @floatCast(rgb[0]), .g = @floatCast(rgb[1]), .b = @floatCast(rgb[2]), .a = @floatCast(std.math.clamp(alpha, 0, 1)) };
}

/// The kind of a colour space, its components alike (CSS Color 4
/// §12.2's analogous components).
fn kindOf(space: css.ColourSpace) enum { rgb, lab, lch, hsl, hwb, other } {
    return switch (space) {
        .srgb, .srgb_linear, .display_p3, .display_p3_linear, .a98_rgb, .prophoto_rgb, .rec2020, .xyz_d50, .xyz_d65 => .rgb,
        .lab, .oklab => .lab,
        .lch, .oklch => .lch,
        .hsl => .hsl,
        .hwb => .hwb,
        .device_cmyk, .custom => .other,
    };
}

fn fromArgb(pen: u32) vector.Colour {
    return .{
        .r = @as(f32, @floatFromInt((pen >> 16) & 0xFF)) / 255,
        .g = @as(f32, @floatFromInt((pen >> 8) & 0xFF)) / 255,
        .b = @as(f32, @floatFromInt(pen & 0xFF)) / 255,
        .a = @as(f32, @floatFromInt(pen >> 24)) / 255,
    };
}

/// Components in `space` in sRGB, not held to its gamut.
pub fn toSrgb(space: css.ColourSpace, c: Vec) Vec {
    return switch (space) {
        .srgb => c,
        .hsl => hslToRgb(c[0], c[1], c[2]),
        .hwb => hwbToRgb(c[0], c[1], c[2]),
        else => each(mul(xyz_to_srgb, toXyz(space, c)), linearToSrgb),
    };
}

fn toXyz(space: css.ColourSpace, c: Vec) Vec {
    return switch (space) {
        .srgb_linear => mul(srgb_to_xyz, c),
        .display_p3 => mul(p3_to_xyz, each(c, srgbToLinear)),
        .display_p3_linear => mul(p3_to_xyz, c),
        .a98_rgb => mul(a98_to_xyz, each(c, a98ToLinear)),
        .prophoto_rgb => mul(d50_to_d65, mul(prophoto_to_xyz, each(c, prophotoToLinear))),
        .rec2020 => mul(rec2020_to_xyz, each(c, rec2020ToLinear)),
        .xyz_d65 => c,
        .xyz_d50 => mul(d50_to_d65, c),
        .lab => mul(d50_to_d65, labToXyz(c)),
        .lch => mul(d50_to_d65, labToXyz(lchToLab(c))),
        .oklab => oklabToXyz(c),
        .oklch => oklabToXyz(lchToLab(c)),
        else => mul(srgb_to_xyz, each(c, srgbToLinear)),
    };
}

fn mul(m: Matrix, v: Vec) Vec {
    return .{
        m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
        m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
        m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2],
    };
}

fn each(v: Vec, comptime f: fn (f64) f64) Vec {
    return .{ f(v[0]), f(v[1]), f(v[2]) };
}

fn signedPow(value: f64, exponent: f64) f64 {
    return std.math.copysign(std.math.pow(f64, @abs(value), exponent), value);
}

fn srgbToLinear(value: f64) f64 {
    if (@abs(value) <= 0.04045) return value / 12.92;
    return std.math.copysign(std.math.pow(f64, (@abs(value) + 0.055) / 1.055, 2.4), value);
}

fn linearToSrgb(value: f64) f64 {
    if (@abs(value) > 0.0031308) return std.math.copysign(1.055 * std.math.pow(f64, @abs(value), 1.0 / 2.4) - 0.055, value);
    return 12.92 * value;
}

fn a98ToLinear(value: f64) f64 {
    return signedPow(value, 563.0 / 256.0);
}

fn prophotoToLinear(value: f64) f64 {
    if (@abs(value) <= 16.0 / 512.0) return value / 16;
    return signedPow(value, 1.8);
}

fn rec2020ToLinear(value: f64) f64 {
    return signedPow(value, 2.4);
}

const lab_epsilon = 216.0 / 24389.0;
const lab_kappa = 24389.0 / 27.0;
const d50_white = Vec{ 0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585 };

fn labToXyz(lab: Vec) Vec {
    const f1 = (lab[0] + 16) / 116;
    const f0 = lab[1] / 500 + f1;
    const f2 = f1 - lab[2] / 200;
    const xyz = Vec{
        if (f0 * f0 * f0 > lab_epsilon) f0 * f0 * f0 else (116 * f0 - 16) / lab_kappa,
        if (lab[0] > lab_kappa * lab_epsilon) f1 * f1 * f1 else lab[0] / lab_kappa,
        if (f2 * f2 * f2 > lab_epsilon) f2 * f2 * f2 else (116 * f2 - 16) / lab_kappa,
    };
    return .{ xyz[0] * d50_white[0], xyz[1] * d50_white[1], xyz[2] * d50_white[2] };
}

fn cube(value: f64) f64 {
    return value * value * value;
}

fn oklabToXyz(oklab: Vec) Vec {
    return mul(lms_to_xyz, each(mul(oklab_to_lms, oklab), cube));
}

fn lchToLab(lch: Vec) Vec {
    const hue = if (std.math.isFinite(lch[2])) lch[2] else 0;
    const radians = hue * std.math.pi / 180;
    return .{ lch[0], lch[1] * @cos(radians), lch[1] * @sin(radians) };
}

fn hslToRgb(h_in: f64, s: f64, l: f64) Vec {
    const h = if (std.math.isFinite(h_in)) h_in else 0;
    const saturation = s / 100;
    const lightness = l / 100;
    var rgb: Vec = undefined;
    for ([3]f64{ 0, 8, 4 }, 0..) |n, i| {
        const k = @mod(n + h / 30, 12);
        const a = saturation * @min(lightness, 1 - lightness);
        rgb[i] = lightness - a * @max(-1, @min(@min(k - 3, 9 - k), 1));
    }
    return rgb;
}

fn hwbToRgb(h: f64, w: f64, b: f64) Vec {
    if (w + b >= 100) {
        const gray = w / (w + b);
        return .{ gray, gray, gray };
    }
    var rgb = hslToRgb(h, 100, 50);
    for (&rgb) |*c| c.* = (c.* * (100 - w - b) + w) / 100;
    return rgb;
}

const srgb_to_xyz = Matrix{
    .{ 506752.0 / 1228815.0, 87881.0 / 245763.0, 12673.0 / 70218.0 },
    .{ 87098.0 / 409605.0, 175762.0 / 245763.0, 12673.0 / 175545.0 },
    .{ 7918.0 / 409605.0, 87881.0 / 737289.0, 1001167.0 / 1053270.0 },
};
const xyz_to_srgb = Matrix{
    .{ 12831.0 / 3959.0, -329.0 / 214.0, -1974.0 / 3959.0 },
    .{ -851781.0 / 878810.0, 1648619.0 / 878810.0, 36519.0 / 878810.0 },
    .{ 705.0 / 12673.0, -2585.0 / 12673.0, 705.0 / 667.0 },
};
const p3_to_xyz = Matrix{
    .{ 608311.0 / 1250200.0, 189793.0 / 714400.0, 198249.0 / 1000160.0 },
    .{ 35783.0 / 156275.0, 247089.0 / 357200.0, 198249.0 / 2500400.0 },
    .{ 0.0, 32229.0 / 714400.0, 5220557.0 / 5000800.0 },
};
const a98_to_xyz = Matrix{
    .{ 573536.0 / 994567.0, 263643.0 / 1420810.0, 187206.0 / 994567.0 },
    .{ 591459.0 / 1989134.0, 6239551.0 / 9945670.0, 374412.0 / 4972835.0 },
    .{ 53769.0 / 1989134.0, 351524.0 / 4972835.0, 4929758.0 / 4972835.0 },
};
const rec2020_to_xyz = Matrix{
    .{ 63426534.0 / 99577255.0, 20160776.0 / 139408157.0, 47086771.0 / 278816314.0 },
    .{ 26158966.0 / 99577255.0, 472592308.0 / 697040785.0, 8267143.0 / 139408157.0 },
    .{ 0.0, 19567812.0 / 697040785.0, 295819943.0 / 278816314.0 },
};
const prophoto_to_xyz = Matrix{
    .{ 0.79776664490064230, 0.13518129740053308, 0.03134773412839220 },
    .{ 0.28807482881940130, 0.71183523424187300, 0.00008993693872564 },
    .{ 0.00000000000000000, 0.00000000000000000, 0.82510460251046020 },
};
const d50_to_d65 = Matrix{
    .{ 0.955473421488075, -0.02309845494876471, 0.06325924320057072 },
    .{ -0.0283697093338637, 1.0099953980813041, 0.021041441191917323 },
    .{ 0.012314014864481998, -0.020507649298898964, 1.330365926242124 },
};
const lms_to_xyz = Matrix{
    .{ 1.2268798758459243, -0.5578149944602171, 0.2813910456659647 },
    .{ -0.0405757452148008, 1.1122868032803170, -0.0717110580655164 },
    .{ -0.0763729366746601, -0.4214933324022432, 1.5869240198367816 },
};
const oklab_to_lms = Matrix{
    .{ 1.0000000000000000, 0.3963377773761749, 0.2158037573099136 },
    .{ 1.0000000000000000, -0.1055613458156586, -0.0638541728258133 },
    .{ 1.0000000000000000, -0.0894841775298119, -1.2914855480194092 },
};

test "a stop's colour past sRGB's gamut is kept past it; a none takes the neighbour's where the gradient mixes in a space of its kind" {
    // lab(75% 50 86.6) is rgb(111.9% 55.94% -11.3%).
    const lab = css.Colour{ .argb = 0xFFFF8E00, .c = .{ 75, 50, 86.6 }, .space = .lab, .legacy = false };
    const rgb = of(&lab, null, .oklab);
    try std.testing.expectApproxEqAbs(@as(f32, 1.119), rgb.r, 0.003);
    try std.testing.expectApproxEqAbs(@as(f32, 0.5594), rgb.g, 0.003);
    try std.testing.expectApproxEqAbs(@as(f32, -0.113), rgb.b, 0.003);
    const red = css.Colour{ .argb = 0xFFFF0000, .c = .{ 1, 0, 0 } };
    const half = css.Colour{ .argb = 0xFF008080, .c = .{ 0, 0.5, 0.5 }, .none = 1, .legacy = false };
    const took = of(&half, &red, .srgb);
    try std.testing.expectEqual(@as(f32, 1), took.r);
    try std.testing.expectEqual(@as(f32, 0.5), took.g);
    try std.testing.expectEqual(@as(f32, 0), of(&half, null, .srgb).r);
    // Mixed in Oklab, an RGB colour's none is 0, as Chrome 159 has it.
    try std.testing.expectEqual(@as(f32, 0), of(&half, &red, .oklab).r);
}
