// SPDX-License-Identifier: MIT
//! The colour spaces of CSS Color 4 a gradient is mixed in (since 1.6,
//! `PAINTF_SPACE`): a stop's colour, sRGB carried on past its gamut,
//! taken into `Paint.space` and the mix brought back.
//!
//! The matrices and curves are CSS Color 4's sample code's, as
//! css.library has them, worked in f32: what comes out is a byte a
//! channel, and a ramp is 256 of them a fill.

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
const blend = @import("blend.zig");

pub const Vec = [3]f32;
const Matrix = [3][3]f32;

/// Whether `space` is one of those this library knows.
pub fn known(space: u32) bool {
    return space <= vector.SPACE_HWB;
}

/// Whether a space is polar, and where its hue is: first in HSL and
/// HWB, last in LCH and OkLCh.
pub fn hueIndex(space: u32) ?usize {
    return switch (space) {
        vector.SPACE_HSL, vector.SPACE_HWB => 0,
        vector.SPACE_LCH, vector.SPACE_OKLCH => 2,
        else => null,
    };
}

/// An sRGB colour, each channel 0 to 1 or past it, in `space`. A grey's
/// hue in a polar space is NaN: it has none, and takes another's.
pub fn fromSrgb(space: u32, rgb: Vec) Vec {
    if (space == vector.SPACE_SRGB) return rgb;
    if (space == vector.SPACE_SRGB_LINEAR) return each(rgb, toLinear);
    if (space == vector.SPACE_HSL) return rgbToHsl(rgb);
    if (space == vector.SPACE_HWB) return rgbToHwb(rgb);
    const xyz = mul(srgb_to_xyz, each(rgb, toLinear));
    return switch (space) {
        vector.SPACE_DISPLAY_P3 => each(mul(xyz_to_p3, xyz), fromLinear),
        vector.SPACE_DISPLAY_P3_LINEAR => mul(xyz_to_p3, xyz),
        vector.SPACE_A98_RGB => each(mul(xyz_to_a98, xyz), fromLinearA98),
        vector.SPACE_PROPHOTO_RGB => each(mul(xyz_to_prophoto, mul(d65_to_d50, xyz)), fromLinearProphoto),
        vector.SPACE_REC2020 => each(mul(xyz_to_rec2020, xyz), fromLinearRec2020),
        vector.SPACE_LAB => xyzToLab(mul(d65_to_d50, xyz)),
        vector.SPACE_LCH => polar(xyzToLab(mul(d65_to_d50, xyz)), 0.0015),
        vector.SPACE_OKLAB => xyzToOklab(xyz),
        vector.SPACE_OKLCH => polar(xyzToOklab(xyz), 0.000004),
        vector.SPACE_XYZ_D50 => mul(d65_to_d50, xyz),
        else => xyz,
    };
}

/// A colour in `space` back in sRGB, perhaps past 0 to 1. A hue of NaN
/// is taken as 0, which a grey does not see.
pub fn toSrgb(space: u32, c: Vec) Vec {
    if (space == vector.SPACE_SRGB) return c;
    if (space == vector.SPACE_SRGB_LINEAR) return each(c, fromLinear);
    if (space == vector.SPACE_HSL) return hslToRgb(c);
    if (space == vector.SPACE_HWB) return hwbToRgb(c);
    const xyz = switch (space) {
        vector.SPACE_DISPLAY_P3 => mul(p3_to_xyz, each(c, toLinear)),
        vector.SPACE_DISPLAY_P3_LINEAR => mul(p3_to_xyz, c),
        vector.SPACE_A98_RGB => mul(a98_to_xyz, each(c, toLinearA98)),
        vector.SPACE_PROPHOTO_RGB => mul(d50_to_d65, mul(prophoto_to_xyz, each(c, toLinearProphoto))),
        vector.SPACE_REC2020 => mul(rec2020_to_xyz, each(c, toLinearRec2020)),
        vector.SPACE_LAB => mul(d50_to_d65, labToXyz(c)),
        vector.SPACE_LCH => mul(d50_to_d65, labToXyz(rectangular(c))),
        vector.SPACE_OKLAB => oklabToXyz(c),
        vector.SPACE_OKLCH => oklabToXyz(rectangular(c)),
        vector.SPACE_XYZ_D50 => mul(d50_to_d65, c),
        else => c,
    };
    return each(mul(xyz_to_srgb, xyz), fromLinear);
}

/// Two hues set for a mix the way `how` (`HUE_*`) goes round from the
/// first to the second, CSS Color 4's way: each held to 0 to 360 first,
/// then one of them a turn on. A NaN takes the other's; two are 0.
pub fn fixHues(first: f32, second: f32, how: u32) [2]f32 {
    if (std.math.isNan(first) and std.math.isNan(second)) return .{ 0, 0 };
    var a = turn(if (std.math.isNan(first)) second else first);
    var b = turn(if (std.math.isNan(second)) first else second);
    const d = b - a;
    switch (how) {
        vector.HUE_LONGER => {
            if (d > 0 and d < 180) a += 360 else if (d > -180 and d <= 0) b += 360;
        },
        vector.HUE_INCREASING => if (d < 0) {
            b += 360;
        },
        vector.HUE_DECREASING => if (d > 0) {
            a += 360;
        },
        else => {
            if (d > 180) a += 360 else if (d < -180) b += 360;
        },
    }
    return .{ a, b };
}

fn turn(h: f32) f32 {
    const t = @mod(h, 360);
    return if (t >= 360) 0 else t;
}

// --- the transfer curves -------------------------------------------------------

fn toLinear(v: f32) f32 {
    return std.math.copysign(blend.srgbToLinear(@abs(v)), v);
}

fn fromLinear(v: f32) f32 {
    return std.math.copysign(blend.linearToSrgb(@abs(v)), v);
}

fn signedPow(v: f32, e: f32) f32 {
    return std.math.copysign(blend.pow(f32, @abs(v), e), v);
}

fn toLinearA98(v: f32) f32 {
    return signedPow(v, 563.0 / 256.0);
}

fn fromLinearA98(v: f32) f32 {
    return signedPow(v, 256.0 / 563.0);
}

fn toLinearProphoto(v: f32) f32 {
    return if (@abs(v) <= 16.0 / 512.0) v / 16 else signedPow(v, 1.8);
}

fn fromLinearProphoto(v: f32) f32 {
    return if (@abs(v) >= 1.0 / 512.0) signedPow(v, 1.0 / 1.8) else 16 * v;
}

fn toLinearRec2020(v: f32) f32 {
    return signedPow(v, 2.4);
}

fn fromLinearRec2020(v: f32) f32 {
    return signedPow(v, 1.0 / 2.4);
}

// --- Lab, Oklab and their polar forms --------------------------------------------

const lab_epsilon = 216.0 / 24389.0;
const lab_kappa = 24389.0 / 27.0;
/// D50's white, which Lab is relative to.
const d50_white = Vec{ 0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585 };

fn xyzToLab(xyz: Vec) Vec {
    var f: Vec = undefined;
    for (0..3) |i| {
        const v = xyz[i] / d50_white[i];
        f[i] = if (v > lab_epsilon) std.math.cbrt(v) else (lab_kappa * v + 16) / 116;
    }
    return .{ 116 * f[1] - 16, 500 * (f[0] - f[1]), 200 * (f[1] - f[2]) };
}

fn labToXyz(lab: Vec) Vec {
    const f1 = (lab[0] + 16) / 116;
    const f0 = lab[1] / 500 + f1;
    const f2 = f1 - lab[2] / 200;
    return .{
        (if (f0 * f0 * f0 > lab_epsilon) f0 * f0 * f0 else (116 * f0 - 16) / lab_kappa) * d50_white[0],
        (if (lab[0] > lab_kappa * lab_epsilon) f1 * f1 * f1 else lab[0] / lab_kappa) * d50_white[1],
        (if (f2 * f2 * f2 > lab_epsilon) f2 * f2 * f2 else (116 * f2 - 16) / lab_kappa) * d50_white[2],
    };
}

fn xyzToOklab(xyz: Vec) Vec {
    const lms = mul(xyz_to_lms, xyz);
    return mul(lms_to_oklab, .{ std.math.cbrt(lms[0]), std.math.cbrt(lms[1]), std.math.cbrt(lms[2]) });
}

fn oklabToXyz(oklab: Vec) Vec {
    const lms = mul(oklab_to_lms, oklab);
    return mul(lms_to_xyz, .{ lms[0] * lms[0] * lms[0], lms[1] * lms[1] * lms[1], lms[2] * lms[2] * lms[2] });
}

/// Lightness, chroma and hue; the hue NaN where the chroma is under
/// `grey`, the sample code's margin.
fn polar(lab: Vec, grey: f32) Vec {
    const chroma = @sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
    if (chroma <= grey) return .{ lab[0], chroma, std.math.nan(f32) };
    return .{ lab[0], chroma, turn(std.math.atan2(lab[2], lab[1]) * 180 / std.math.pi) };
}

fn rectangular(lch: Vec) Vec {
    const h = if (std.math.isNan(lch[2])) 0 else lch[2] * std.math.pi / 180;
    return .{ lch[0], lch[1] * @cos(h), lch[1] * @sin(h) };
}

// --- HSL and HWB --------------------------------------------------------------

/// sRGB's hue in degrees, NaN for a grey.
fn hueOf(rgb: Vec) f32 {
    const max = @max(rgb[0], @max(rgb[1], rgb[2]));
    const min = @min(rgb[0], @min(rgb[1], rgb[2]));
    const d = max - min;
    if (!(d > 0.000001)) return std.math.nan(f32);
    var h: f32 = if (max == rgb[0])
        (rgb[1] - rgb[2]) / d + @as(f32, if (rgb[1] < rgb[2]) 6 else 0)
    else if (max == rgb[1])
        (rgb[2] - rgb[0]) / d + 2
    else
        (rgb[0] - rgb[1]) / d + 4;
    h *= 60;
    return if (h >= 360) h - 360 else h;
}

/// Hue, saturation and lightness, the two 0 to 1.
fn rgbToHsl(rgb: Vec) Vec {
    const max = @max(rgb[0], @max(rgb[1], rgb[2]));
    const min = @min(rgb[0], @min(rgb[1], rgb[2]));
    var h = hueOf(rgb);
    const l = (min + max) / 2;
    var s: f32 = 0;
    if (!std.math.isNan(h)) s = if (l == 0 or l == 1) 0 else (max - l) / @min(l, 1 - l);
    if (s < 0) {
        h += 180;
        s = -s;
    }
    if (h >= 360) h -= 360;
    return .{ h, s, l };
}

fn hslToRgb(hsl: Vec) Vec {
    const h = if (std.math.isNan(hsl[0])) 0 else hsl[0];
    var rgb: Vec = undefined;
    for ([3]f32{ 0, 8, 4 }, 0..) |n, i| {
        const k = @mod(n + h / 30, 12);
        const a = hsl[1] * @min(hsl[2], 1 - hsl[2]);
        rgb[i] = hsl[2] - a * @max(-1, @min(@min(k - 3, 9 - k), 1));
    }
    return rgb;
}

/// Hue, whiteness and blackness, the two 0 to 1; the hue NaN where the
/// two make a grey.
fn rgbToHwb(rgb: Vec) Vec {
    const white = @min(rgb[0], @min(rgb[1], rgb[2]));
    const black = 1 - @max(rgb[0], @max(rgb[1], rgb[2]));
    return .{ if (white + black >= 1 - 0.00001) std.math.nan(f32) else hueOf(rgb), white, black };
}

fn hwbToRgb(hwb: Vec) Vec {
    if (hwb[1] + hwb[2] >= 1) {
        const grey = hwb[1] / (hwb[1] + hwb[2]);
        return .{ grey, grey, grey };
    }
    var rgb = hslToRgb(.{ hwb[0], 1, 0.5 });
    for (&rgb) |*c| c.* = c.* * (1 - hwb[1] - hwb[2]) + hwb[1];
    return rgb;
}

// --- matrices -----------------------------------------------------------------

fn each(v: Vec, comptime f: fn (f32) f32) Vec {
    return .{ f(v[0]), f(v[1]), f(v[2]) };
}

fn mul(m: Matrix, v: Vec) Vec {
    return .{
        m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
        m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
        m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2],
    };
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
const xyz_to_p3 = Matrix{
    .{ 446124.0 / 178915.0, -333277.0 / 357830.0, -72051.0 / 178915.0 },
    .{ -14852.0 / 17905.0, 63121.0 / 35810.0, 423.0 / 17905.0 },
    .{ 11844.0 / 330415.0, -50337.0 / 660830.0, 316169.0 / 330415.0 },
};
const a98_to_xyz = Matrix{
    .{ 573536.0 / 994567.0, 263643.0 / 1420810.0, 187206.0 / 994567.0 },
    .{ 591459.0 / 1989134.0, 6239551.0 / 9945670.0, 374412.0 / 4972835.0 },
    .{ 53769.0 / 1989134.0, 351524.0 / 4972835.0, 4929758.0 / 4972835.0 },
};
const xyz_to_a98 = Matrix{
    .{ 1829569.0 / 896150.0, -506331.0 / 896150.0, -308931.0 / 896150.0 },
    .{ -851781.0 / 878810.0, 1648619.0 / 878810.0, 36519.0 / 878810.0 },
    .{ 16779.0 / 1248040.0, -147721.0 / 1248040.0, 1266979.0 / 1248040.0 },
};
const rec2020_to_xyz = Matrix{
    .{ 63426534.0 / 99577255.0, 20160776.0 / 139408157.0, 47086771.0 / 278816314.0 },
    .{ 26158966.0 / 99577255.0, 472592308.0 / 697040785.0, 8267143.0 / 139408157.0 },
    .{ 0.0, 19567812.0 / 697040785.0, 295819943.0 / 278816314.0 },
};
const xyz_to_rec2020 = Matrix{
    .{ 30757411.0 / 17917100.0, -6372589.0 / 17917100.0, -4539589.0 / 17917100.0 },
    .{ -19765991.0 / 29648200.0, 47925759.0 / 29648200.0, 467509.0 / 29648200.0 },
    .{ 792561.0 / 44930125.0, -1921689.0 / 44930125.0, 42328811.0 / 44930125.0 },
};
/// ProPhoto's primaries, to XYZ with D50's white.
const prophoto_to_xyz = Matrix{
    .{ 0.79776664490064230, 0.13518129740053308, 0.03134773412839220 },
    .{ 0.28807482881940130, 0.71183523424187300, 0.00008993693872564 },
    .{ 0.0, 0.0, 0.82510460251046020 },
};
const xyz_to_prophoto = Matrix{
    .{ 1.34578688164715830, -0.25557208737979464, -0.05110186497554526 },
    .{ -0.54463070512490190, 1.50824774284514680, 0.02052744743642139 },
    .{ 0.0, 0.0, 1.21196754563894520 },
};
/// Bradford's adaptation of D65's white to D50's, and back.
const d65_to_d50 = Matrix{
    .{ 1.0479297925449969, 0.022946870601609652, -0.05019226628920524 },
    .{ 0.02962780877005599, 0.9904344267538799, -0.017073799063418826 },
    .{ -0.009243040646204504, 0.015055191490298152, 0.7518742814281371 },
};
const d50_to_d65 = Matrix{
    .{ 0.955473421488075, -0.02309845494876471, 0.06325924320057072 },
    .{ -0.0283697093338637, 1.0099953980813041, 0.021041441191917323 },
    .{ 0.012314014864481998, -0.020507649298898964, 1.330365926242124 },
};
const xyz_to_lms = Matrix{
    .{ 0.8190224379967030, 0.3619062600528904, -0.1288737815209879 },
    .{ 0.0329836539323885, 0.9292868615863434, 0.0361446663506424 },
    .{ 0.0481771893596242, 0.2642395317527308, 0.6335478284694309 },
};
const lms_to_oklab = Matrix{
    .{ 0.2104542683093140, 0.7936177747023054, -0.0040720430116193 },
    .{ 1.9779985324311684, -2.4285922420485799, 0.4505937096174110 },
    .{ 0.0259040424655478, 0.7827717124575296, -0.8086757549230774 },
};
const lms_to_xyz = Matrix{
    .{ 1.2268798758459243, -0.5578149944602171, 0.2813910456659647 },
    .{ -0.0405757452148008, 1.1122868032803170, -0.0717110580655164 },
    .{ -0.0763729366746601, -0.4214933324022432, 1.5869240198367816 },
};
const oklab_to_lms = Matrix{
    .{ 1.0, 0.3963377773761749, 0.2158037573099136 },
    .{ 1.0, -0.1055613458156586, -0.0638541728258133 },
    .{ 1.0, -0.0894841775298119, -1.2914855480194092 },
};

// --- tests (host: ./zig build test) ---------------------------------------------

const testing = std.testing;

fn near(want: Vec, got: Vec, by: f32) !void {
    for (want, got) |w, g| try testing.expectApproxEqAbs(w, g, by);
}

test "every space there and back: the colour it was" {
    const colours = [_]Vec{ .{ 1, 0, 0 }, .{ 0.2, 0.6, 0.9 }, .{ 0.5, 0.5, 0.5 }, .{ 1, 1, 1 }, .{ 0, 0, 0 }, .{ 0.9, 0.8, 0.1 } };
    var space: u32 = 0;
    while (known(space)) : (space += 1) {
        for (colours) |c| try near(c, toSrgb(space, fromSrgb(space, c)), 0.0005);
    }
}

test "the values CSS Color 4 gives: sRGB red in Oklab, OkLCh, Lab and HSL" {
    try near(.{ 0.62796, 0.22486, 0.12585 }, fromSrgb(vector.SPACE_OKLAB, .{ 1, 0, 0 }), 0.0005);
    const lch = fromSrgb(vector.SPACE_OKLCH, .{ 1, 0, 0 });
    try testing.expectApproxEqAbs(@as(f32, 0.25768), lch[1], 0.0005);
    try testing.expectApproxEqAbs(@as(f32, 29.2339), lch[2], 0.05);
    try near(.{ 54.2905, 80.8049, 69.891 }, fromSrgb(vector.SPACE_LAB, .{ 1, 0, 0 }), 0.05);
    try near(.{ 0, 1, 0.5 }, fromSrgb(vector.SPACE_HSL, .{ 1, 0, 0 }), 0.0001);
    // A grey has no hue in the polar spaces.
    try testing.expect(std.math.isNan(fromSrgb(vector.SPACE_OKLCH, .{ 0.5, 0.5, 0.5 })[2]));
    try testing.expect(std.math.isNan(fromSrgb(vector.SPACE_LCH, .{ 1, 1, 1 })[2]));
    try testing.expect(std.math.isNan(fromSrgb(vector.SPACE_HSL, .{ 0.3, 0.3, 0.3 })[0]));
    try testing.expect(std.math.isNan(fromSrgb(vector.SPACE_HWB, .{ 0, 0, 0 })[0]));
}

test "hues go round as CSS Color 4 sets them" {
    try testing.expectEqual([2]f32{ 370, 350 }, fixHues(10, 350, vector.HUE_SHORTER));
    try testing.expectEqual([2]f32{ 10, 350 }, fixHues(10, 350, vector.HUE_LONGER));
    try testing.expectEqual([2]f32{ 10, 350 }, fixHues(10, 350, vector.HUE_INCREASING));
    try testing.expectEqual([2]f32{ 370, 350 }, fixHues(10, 350, vector.HUE_DECREASING));
    try testing.expectEqual([2]f32{ 350, 370 }, fixHues(350, 10, vector.HUE_INCREASING));
    try testing.expectEqual([2]f32{ 30, 90 }, fixHues(30, 90, vector.HUE_SHORTER));
    try testing.expectEqual([2]f32{ 390, 90 }, fixHues(30, 90, vector.HUE_LONGER));
    // A grey takes the other's hue; two greys are 0. Taken before the
    // way is set, as CSS Color 4 has it: the longer way from a hue to
    // itself is a whole turn.
    try testing.expectEqual([2]f32{ 200, 200 }, fixHues(std.math.nan(f32), 200, vector.HUE_SHORTER));
    try testing.expectEqual([2]f32{ 200, 560 }, fixHues(std.math.nan(f32), 200, vector.HUE_LONGER));
    try testing.expectEqual([2]f32{ 0, 0 }, fixHues(std.math.nan(f32), std.math.nan(f32), vector.HUE_SHORTER));
    // Past a turn, or under 0, it is held to one first.
    try testing.expectEqual([2]f32{ 10, 20 }, fixHues(370, -340, vector.HUE_SHORTER));
}
