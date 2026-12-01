// SPDX-License-Identifier: MIT
//! Colours (CSS Color 4 and 5): every way CSS writes one, read from
//! component values and kept in the space it was written in, as its
//! computed value is; and brought into the screen's sRGB as CSS Color 4
//! maps a colour the screen cannot show - in OKLCH, its chroma lowered
//! until clipping it changes it less than one can see.
//!
//! A colour written as a keyword, in hex, or with `rgb()`, `hsl()` or
//! `hwb()` is sRGB, kept with a flag that says so (`legacy`): those
//! serialize as `rgb()` and lose their `none`s. `lab()`, `lch()`,
//! `oklab()`, `oklch()`, `color()` and CSS Color 5's `device-cmyk()` keep
//! their space, out-of-gamut values and `none`s.
//!
//! Some colours need what only the cascade knows: `currentcolor` the
//! element's `color`, the system's colours the page's palette,
//! `light-dark()` the colour scheme. `parse` reads them with a `Context`
//! when it is given one; without, it answers that the colour is to be
//! read again then (`.later`).
//!
//! Still to come, with the calc engine: `calc()` in a component,
//! relative colours (`from`), `color-mix()`, `contrast-color()` and
//! `alpha()`.

const std = @import("std");
const syntax = @import("syntax.zig");
const tokens = @import("tokens.zig");

pub const Space = enum(u8) {
    srgb,
    srgb_linear,
    display_p3,
    a98_rgb,
    prophoto_rgb,
    rec2020,
    xyz_d50,
    xyz_d65,
    lab,
    lch,
    oklab,
    oklch,
    /// CSS Color 5's `device-cmyk()`: four components, from 0 to 1.
    device_cmyk,
    /// `color(--name ...)`: a space an `@color-profile` names, `count`
    /// components.
    custom,

    /// The name `color()` and `color-mix()` write it with.
    pub fn name(space: Space) []const u8 {
        return switch (space) {
            .srgb => "srgb",
            .srgb_linear => "srgb-linear",
            .display_p3 => "display-p3",
            .a98_rgb => "a98-rgb",
            .prophoto_rgb => "prophoto-rgb",
            .rec2020 => "rec2020",
            .xyz_d50 => "xyz-d50",
            .xyz_d65 => "xyz-d65",
            .lab => "lab",
            .lch => "lch",
            .oklab => "oklab",
            .oklch => "oklch",
            .device_cmyk => "device-cmyk",
            .custom => "",
        };
    }
};

/// The spaces `color()` names, `xyz` being `xyz-d65`.
const predefined = std.StaticStringMapWithEql(Space, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "srgb", .srgb },               .{ "srgb-linear", .srgb_linear },   .{ "display-p3", .display_p3 },
    .{ "a98-rgb", .a98_rgb },         .{ "prophoto-rgb", .prophoto_rgb }, .{ "rec2020", .rec2020 },
    .{ "xyz", .xyz_d65 },             .{ "xyz-d50", .xyz_d50 },           .{ "xyz-d65", .xyz_d65 },
});

pub const Colour = struct {
    /// The components in the space's order: red, green and blue from 0 to
    /// 1; X, Y and Z; L, a and b (or C and H); cyan, magenta, yellow and
    /// black. A `none` is 0 here, and its bit set in `none`.
    c: [4]f64 = .{ 0, 0, 0, 0 },
    alpha: f64 = 1,
    space: Space = .srgb,
    /// The components that are `none`: bit i for `c[i]`, `alpha_none` for
    /// the alpha.
    none: u8 = 0,
    /// sRGB written as a keyword, in hex or with rgb(), hsl() or hwb().
    legacy: bool = false,
    /// A custom space's number of components.
    count: u8 = 3,
    /// A custom space's name, as the sheet writes it.
    profile: tokens.Text = .{},

    pub const alpha_none: u8 = 1 << 4;

    pub fn components(colour: *const Colour) usize {
        return switch (colour.space) {
            .device_cmyk => 4,
            .custom => colour.count,
            else => 3,
        };
    }
};

/// The system's colours (CSS Color 4), each as the page's palette has it.
pub const System = enum(u8) {
    accent_color,
    accent_color_text,
    active_text,
    button_border,
    button_face,
    button_text,
    canvas,
    canvas_text,
    field,
    field_text,
    gray_text,
    highlight,
    highlight_text,
    link_text,
    mark,
    mark_text,
    selected_item,
    selected_item_text,
    visited_text,
};

/// A system colour for each, as 0xAARRGGBB.
pub const Palette = [@typeInfo(System).@"enum".fields.len]u32;

/// The palette where the caller gives none: what a page is drawn with
/// in a light scheme...
pub const light_palette: Palette = .{
    0xFF0075FF, 0xFFFFFFFF, 0xFFFF0000, 0xFF767676, 0xFFEFEFEF, 0xFF000000, 0xFFFFFFFF,
    0xFF000000, 0xFFFFFFFF, 0xFF000000, 0xFF6D6D6D, 0xFF3399FF, 0xFFFFFFFF, 0xFF0000EE,
    0xFFFFFF00, 0xFF000000, 0xFF3399FF, 0xFFFFFFFF, 0xFF551A8B,
};

/// ... and in a dark one.
pub const dark_palette: Palette = .{
    0xFF3B82F6, 0xFFFFFFFF, 0xFFFF9E9E, 0xFF6B6B6B, 0xFF6B6B6B, 0xFFFFFFFF, 0xFF121212,
    0xFFFFFFFF, 0xFF3B3B3B, 0xFFFFFFFF, 0xFF8E8E8E, 0xFF3399FF, 0xFFFFFFFF, 0xFF9E9EFF,
    0xFFFFFF00, 0xFF000000, 0xFF3399FF, 0xFFFFFFFF, 0xFFD0ADF0,
};

const system_names = std.StaticStringMapWithEql(System, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "accentcolor", .accent_color },         .{ "accentcolortext", .accent_color_text },
    .{ "activetext", .active_text },           .{ "buttonborder", .button_border },
    .{ "buttonface", .button_face },           .{ "buttontext", .button_text },
    .{ "canvas", .canvas },                    .{ "canvastext", .canvas_text },
    .{ "field", .field },                      .{ "fieldtext", .field_text },
    .{ "graytext", .gray_text },               .{ "highlight", .highlight },
    .{ "highlighttext", .highlight_text },     .{ "linktext", .link_text },
    .{ "mark", .mark },                        .{ "marktext", .mark_text },
    .{ "selecteditem", .selected_item },       .{ "selecteditemtext", .selected_item_text },
    .{ "visitedtext", .visited_text },
    // The deprecated ones, as CSS Color 4 maps them.
    .{ "activeborder", .button_border },       .{ "activecaption", .canvas },
    .{ "appworkspace", .canvas },              .{ "background", .canvas },
    .{ "buttonhighlight", .button_face },      .{ "buttonshadow", .button_face },
    .{ "captiontext", .canvas_text },          .{ "inactiveborder", .button_border },
    .{ "inactivecaption", .canvas },           .{ "inactivecaptiontext", .gray_text },
    .{ "infobackground", .canvas },            .{ "infotext", .canvas_text },
    .{ "menu", .canvas },                      .{ "menutext", .canvas_text },
    .{ "scrollbar", .canvas },                 .{ "threeddarkshadow", .button_border },
    .{ "threedface", .button_face },           .{ "threedhighlight", .button_border },
    .{ "threedlightshadow", .button_border },  .{ "threedshadow", .button_border },
    .{ "window", .canvas },                    .{ "windowframe", .button_border },
    .{ "windowtext", .canvas_text },
});

/// What the cascade knows that some colours need.
pub const Context = struct {
    /// The element is drawn in a dark colour scheme.
    dark: bool = false,
    /// The element's `color`, which `currentcolor` is.
    current: Colour = .{ .legacy = true },
    light_palette: *const Palette = &light_palette,
    dark_palette: *const Palette = &dark_palette,
};

pub const Parsed = union(enum) {
    colour: Colour,
    /// A colour that needs a `Context` to be read: to be read again
    /// when the cascade has it.
    later,
};

/// The colour component value `index` is; null when it is none. With a
/// context every colour is read to the end; without, one that needs it
/// is `.later`.
pub fn parse(values: *const syntax.Values, index: u32, context: ?*const Context) ?Parsed {
    const value = &values.items()[index];
    switch (value.kind) {
        .hash => return .{ .colour = hex(values.string(value.value)) orelse return null },
        .ident => return keyword(values.string(value.value), context),
        .function => {},
        else => return null,
    }
    const name = values.string(value.value);
    var cursor = syntax.Cursor.of(values, syntax.inside(values, index));
    const colour: ?Colour = if (eql(name, "rgb") or eql(name, "rgba"))
        rgbFunction(&cursor)
    else if (eql(name, "hsl") or eql(name, "hsla"))
        hslOrHwb(&cursor, false)
    else if (eql(name, "hwb"))
        hslOrHwb(&cursor, true)
    else if (eql(name, "lab"))
        labLike(&cursor, .lab)
    else if (eql(name, "lch"))
        labLike(&cursor, .lch)
    else if (eql(name, "oklab"))
        labLike(&cursor, .oklab)
    else if (eql(name, "oklch"))
        labLike(&cursor, .oklch)
    else if (eql(name, "color"))
        colorFunction(&cursor)
    else if (eql(name, "device-cmyk"))
        deviceCmyk(&cursor)
    else if (eql(name, "light-dark"))
        return lightDark(&cursor, context)
    else
        null;
    return .{ .colour = colour orelse return null };
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`.
fn hex(digits: []const u8) ?Colour {
    var nibbles: [8]u8 = undefined;
    switch (digits.len) {
        3, 4 => for (digits, 0..) |digit, i| {
            const n = hexDigit(digit) orelse return null;
            nibbles[2 * i] = n;
            nibbles[2 * i + 1] = n;
        },
        6, 8 => for (digits, 0..) |digit, i| {
            nibbles[i] = hexDigit(digit) orelse return null;
        },
        else => return null,
    }
    var colour = Colour{ .legacy = true };
    for (0..3) |i| colour.c[i] = @as(f64, @floatFromInt(nibbles[2 * i] * 16 + nibbles[2 * i + 1])) / 255;
    if (digits.len == 4 or digits.len == 8) colour.alpha = @as(f64, @floatFromInt(nibbles[6] * 16 + nibbles[7])) / 255;
    return colour;
}

fn hexDigit(c: u8) ?u8 {
    if (!tokens.isHex(c)) return null;
    return @intCast(tokens.hexValue(c));
}

/// A keyword: a colour's name, `transparent`, `currentcolor`, or one of
/// the system's colours.
fn keyword(name: []const u8, context: ?*const Context) ?Parsed {
    if (named.get(name)) |rgb24| return .{ .colour = fromRgb24(rgb24, 1) };
    if (eql(name, "transparent")) return .{ .colour = .{ .alpha = 0, .legacy = true } };
    if (eql(name, "currentcolor")) {
        const known = context orelse return .later;
        return .{ .colour = known.current };
    }
    if (system_names.get(name)) |system| {
        const known = context orelse return .later;
        const palette = if (known.dark) known.dark_palette else known.light_palette;
        const argb = palette[@intFromEnum(system)];
        return .{ .colour = fromRgb24(argb & 0xFFFFFF, @as(f64, @floatFromInt(argb >> 24)) / 255) };
    }
    return null;
}

/// A legacy colour of 0xRRGGBB.
pub fn fromRgb24(rgb24: u32, alpha: f64) Colour {
    return .{
        .c = .{
            @as(f64, @floatFromInt(rgb24 >> 16 & 0xFF)) / 255,
            @as(f64, @floatFromInt(rgb24 >> 8 & 0xFF)) / 255,
            @as(f64, @floatFromInt(rgb24 & 0xFF)) / 255,
            0,
        },
        .alpha = alpha,
        .legacy = true,
    };
}

/// A component of a colour function: a number, a percentage, an angle
/// (in degrees) or `none`.
const Component = struct {
    kind: enum { number, percentage, angle, none },
    value: f64 = 0,
};

fn component(cursor: *syntax.Cursor) ?Component {
    cursor.skipWhitespace();
    if (cursor.done()) return null;
    const value = cursor.value();
    const values = cursor.values;
    const result: Component = switch (value.kind) {
        .number => .{ .kind = .number, .value = value.number },
        .percentage => .{ .kind = .percentage, .value = value.number },
        .dimension => .{ .kind = .angle, .value = degrees(value.number, values.string(value.value)) orelse return null },
        .ident => if (eql(values.string(value.value), "none")) .{ .kind = .none } else return null,
        else => return null,
    };
    cursor.skip();
    return result;
}

/// An angle in degrees, from a number and its unit.
pub fn degrees(number: f64, unit: []const u8) ?f64 {
    if (eql(unit, "deg")) return number;
    if (eql(unit, "grad")) return number * 0.9;
    if (eql(unit, "rad")) return number * 180 / std.math.pi;
    if (eql(unit, "turn")) return number * 360;
    return null;
}

/// A colour function's arguments: up to four components separated by
/// white space, then `/` and an alpha, or not; or - the legacy syntax -
/// separated by commas, the alpha the one after the components.
const Args = struct {
    items: [4]Component = undefined,
    count: usize = 0,
    alpha: ?Component = null,
    legacy: bool = false,
};

fn readArgs(cursor: *syntax.Cursor, components: usize, legacy_allowed: bool) ?Args {
    var args = Args{};
    args.items[0] = component(cursor) orelse return null;
    args.count = 1;
    cursor.skipWhitespace();
    if (cursor.kind() == .comma) {
        if (!legacy_allowed) return null;
        args.legacy = true;
        while (cursor.kind() == .comma) {
            cursor.skip();
            const next = component(cursor) orelse return null;
            if (args.count == args.items.len) return null;
            args.items[args.count] = next;
            args.count += 1;
            cursor.skipWhitespace();
        }
        if (!cursor.done()) return null;
        if (args.count == components + 1) {
            args.count = components;
            args.alpha = args.items[components];
        }
        for (args.items[0..args.count]) |item| if (item.kind == .none) return null;
        if (args.alpha) |alpha| if (alpha.kind == .none) return null;
        return args;
    }
    while (!cursor.done() and !isSlash(cursor)) {
        if (args.count == args.items.len) return null;
        args.items[args.count] = component(cursor) orelse return null;
        args.count += 1;
        cursor.skipWhitespace();
    }
    if (isSlash(cursor)) {
        cursor.skip();
        args.alpha = component(cursor) orelse return null;
        cursor.skipWhitespace();
        if (!cursor.done()) return null;
    }
    return args;
}

fn isSlash(cursor: *const syntax.Cursor) bool {
    return cursor.kind() == .delim and cursor.values.text[cursor.value().from] == '/';
}

/// The alpha given, from 0 to 1; none, 1.
fn setAlpha(colour: *Colour, alpha: ?Component) bool {
    const given = alpha orelse return true;
    switch (given.kind) {
        .number => colour.alpha = clamp01(given.value),
        .percentage => colour.alpha = clamp01(given.value / 100),
        .none => {
            colour.alpha = 0;
            colour.none |= Colour.alpha_none;
        },
        .angle => return false,
    }
    return true;
}

fn clamp01(value: f64) f64 {
    return std.math.clamp(value, 0, 1);
}

/// `rgb()` and `rgba()`: numbers from 0 to 255 or percentages, clamped;
/// in the legacy syntax all three of one kind.
fn rgbFunction(cursor: *syntax.Cursor) ?Colour {
    const args = readArgs(cursor, 3, true) orelse return null;
    if (args.count != 3) return null;
    if (args.legacy) {
        const kind = args.items[0].kind;
        for (args.items[0..3]) |item| if (item.kind != kind) return null;
    }
    var colour = Colour{ .legacy = true };
    for (args.items[0..3], 0..) |item, i| switch (item.kind) {
        .number => colour.c[i] = clamp01(item.value / 255),
        .percentage => colour.c[i] = clamp01(item.value / 100),
        .none => colour.none |= @as(u8, 1) << @intCast(i),
        .angle => return null,
    };
    if (!setAlpha(&colour, args.alpha)) return null;
    return colour;
}

/// A hue in degrees, from 0 up to 360.
fn hue(item: Component) ?f64 {
    return switch (item.kind) {
        .number, .angle => normalizeHue(item.value),
        .none => 0,
        .percentage => null,
    };
}

pub fn normalizeHue(value: f64) f64 {
    if (!std.math.isFinite(value)) return 0;
    const h = @mod(value, 360);
    return if (h == 360) 0 else h;
}

/// `hsl()`, `hsla()` (whose legacy syntax takes percentages) and
/// `hwb()`: made sRGB at once, as CSS Color 4 has them.
fn hslOrHwb(cursor: *syntax.Cursor, whiteness: bool) ?Colour {
    const args = readArgs(cursor, 3, !whiteness) orelse return null;
    if (args.count != 3) return null;
    const h = hue(args.items[0]) orelse return null;
    var amounts: [2]f64 = undefined;
    for (args.items[1..3], 0..) |item, i| {
        amounts[i] = switch (item.kind) {
            .percentage => item.value,
            .number => if (args.legacy) return null else item.value,
            .none => 0,
            .angle => return null,
        };
    }
    var colour = Colour{ .legacy = true };
    const result = if (whiteness)
        hwbToRgb(h, std.math.clamp(amounts[0], 0, 100), std.math.clamp(amounts[1], 0, 100))
    else
        hslToRgb(h, @max(amounts[0], 0), std.math.clamp(amounts[1], 0, 100));
    colour.c = .{ result[0], result[1], result[2], 0 };
    if (!setAlpha(&colour, args.alpha)) return null;
    return colour;
}

/// `lab()`, `lch()`, `oklab()` and `oklch()`: lightness clamped to its
/// range, chroma to 0 and up, the hue brought into a turn; a percentage
/// is of the range the space gives it.
fn labLike(cursor: *syntax.Cursor, space: Space) ?Colour {
    const args = readArgs(cursor, 3, false) orelse return null;
    if (args.count != 3) return null;
    const ok = space == .oklab or space == .oklch;
    const lightness_max: f64 = if (ok) 1 else 100;
    const ab_percent: f64 = if (ok) 0.004 else 1.25;
    const chroma_percent: f64 = if (ok) 0.004 else 1.5;
    const polar = space == .lch or space == .oklch;
    var colour = Colour{ .space = space };
    for (args.items[0..3], 0..) |item, i| {
        if (item.kind == .none) {
            colour.none |= @as(u8, 1) << @intCast(i);
            continue;
        }
        colour.c[i] = switch (i) {
            0 => std.math.clamp(switch (item.kind) {
                .number => item.value,
                .percentage => item.value / 100 * lightness_max,
                else => return null,
            }, 0, lightness_max),
            1 => switch (item.kind) {
                .number => if (polar) @max(item.value, 0) else item.value,
                .percentage => if (polar) @max(item.value * chroma_percent, 0) else item.value * ab_percent,
                else => return null,
            },
            else => if (polar) hue(item) orelse return null else switch (item.kind) {
                .number => item.value,
                .percentage => item.value * ab_percent,
                else => return null,
            },
        };
    }
    if (!setAlpha(&colour, args.alpha)) return null;
    return colour;
}

/// `color()`: one of the spaces it names and three components, or a
/// space of `@color-profile`'s (`--name`) and one to four; a
/// percentage is of 1. Values outside the gamut are kept.
fn colorFunction(cursor: *syntax.Cursor) ?Colour {
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return null;
    const name_text = cursor.value().value;
    const name = cursor.values.string(name_text);
    cursor.skip();
    var colour = Colour{};
    if (syntax.isCustomName(name)) {
        colour.space = .custom;
        colour.profile = name_text;
    } else colour.space = predefined.get(name) orelse return null;
    const args = readArgs(cursor, 4, false) orelse return null;
    if (colour.space == .custom) {
        colour.count = @intCast(args.count);
    } else if (args.count != 3) return null;
    for (args.items[0..args.count], 0..) |item, i| switch (item.kind) {
        .number => colour.c[i] = item.value,
        .percentage => colour.c[i] = item.value / 100,
        .none => colour.none |= @as(u8, 1) << @intCast(i),
        .angle => return null,
    };
    if (!setAlpha(&colour, args.alpha)) return null;
    return colour;
}

/// CSS Color 5's `device-cmyk()`: four numbers or percentages clamped
/// from 0 to 1; the legacy syntax numbers only, and no alpha.
fn deviceCmyk(cursor: *syntax.Cursor) ?Colour {
    const args = readArgs(cursor, 4, true) orelse return null;
    if (args.count != 4) return null;
    if (args.legacy and args.alpha != null) return null;
    var colour = Colour{ .space = .device_cmyk };
    for (args.items[0..4], 0..) |item, i| switch (item.kind) {
        .number => colour.c[i] = clamp01(item.value),
        .percentage => colour.c[i] = if (args.legacy) return null else clamp01(item.value / 100),
        .none => colour.none |= @as(u8, 1) << @intCast(i),
        .angle => return null,
    };
    if (!setAlpha(&colour, args.alpha)) return null;
    return colour;
}

/// `light-dark()`: two colours, the first for a light scheme. Both must
/// be colours, whichever is used.
fn lightDark(cursor: *syntax.Cursor, context: ?*const Context) ?Parsed {
    cursor.skipWhitespace();
    if (cursor.done()) return null;
    const first = cursor.at;
    cursor.skip();
    cursor.skipWhitespace();
    if (cursor.kind() != .comma) return null;
    cursor.skip();
    cursor.skipWhitespace();
    if (cursor.done()) return null;
    const second = cursor.at;
    cursor.skip();
    cursor.skipWhitespace();
    if (!cursor.done()) return null;
    const light = parse(cursor.values, first, context) orelse return null;
    const dark = parse(cursor.values, second, context) orelse return null;
    const known = context orelse return .later;
    return if (known.dark) dark else light;
}

// --- conversions ---------------------------------------------------------------
//
// CSS Color 4's sample code: each space to XYZ, D65 or - Lab's and
// ProPhoto's - D50, adapted between the two with Bradford's matrices.

const Vec = [3]f64;
const Matrix = [3][3]f64;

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
    .{ 0.00000000000000000, 0.00000000000000000, 0.82510460251046020 },
};
const xyz_to_prophoto = Matrix{
    .{ 1.34578688164715830, -0.25557208737979464, -0.05110186497554526 },
    .{ -0.54463070512490190, 1.50824774284514680, 0.02052744743642139 },
    .{ 0.00000000000000000, 0.00000000000000000, 1.21196754563894520 },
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
    .{ 1.0000000000000000, 0.3963377773761749, 0.2158037573099136 },
    .{ 1.0000000000000000, -0.1055613458156586, -0.0638541728258133 },
    .{ 1.0000000000000000, -0.0894841775298119, -1.2914855480194092 },
};
/// D50's white, which Lab is relative to.
const d50_white = Vec{ 0.3457 / 0.3585, 1.0, (1.0 - 0.3457 - 0.3585) / 0.3585 };

fn cbrt(value: f64) f64 {
    return std.math.cbrt(value);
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

fn linearToA98(value: f64) f64 {
    return signedPow(value, 256.0 / 563.0);
}

fn prophotoToLinear(value: f64) f64 {
    if (@abs(value) <= 16.0 / 512.0) return value / 16;
    return signedPow(value, 1.8);
}

fn linearToProphoto(value: f64) f64 {
    if (@abs(value) >= 1.0 / 512.0) return signedPow(value, 1.0 / 1.8);
    return 16 * value;
}

const rec2020_alpha = 1.09929682680944;
const rec2020_beta = 0.018053968510807;

fn rec2020ToLinear(value: f64) f64 {
    if (@abs(value) < rec2020_beta * 4.5) return value / 4.5;
    return std.math.copysign(std.math.pow(f64, (@abs(value) + rec2020_alpha - 1) / rec2020_alpha, 1.0 / 0.45), value);
}

fn linearToRec2020(value: f64) f64 {
    if (@abs(value) > rec2020_beta) return std.math.copysign(rec2020_alpha * std.math.pow(f64, @abs(value), 0.45) - (rec2020_alpha - 1), value);
    return 4.5 * value;
}

const lab_epsilon = 216.0 / 24389.0;
const lab_kappa = 24389.0 / 27.0;

fn xyzToLab(xyz: Vec) Vec {
    var f: Vec = undefined;
    for (0..3) |i| {
        const value = xyz[i] / d50_white[i];
        f[i] = if (value > lab_epsilon) std.math.cbrt(value) else (lab_kappa * value + 16) / 116;
    }
    return .{ 116 * f[1] - 16, 500 * (f[0] - f[1]), 200 * (f[1] - f[2]) };
}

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

fn xyzToOklab(xyz: Vec) Vec {
    return mul(lms_to_oklab, each(mul(xyz_to_lms, xyz), cbrt));
}

fn cube(value: f64) f64 {
    return value * value * value;
}

fn oklabToXyz(oklab: Vec) Vec {
    return mul(lms_to_xyz, each(mul(oklab_to_lms, oklab), cube));
}

fn lchToLab(lch: Vec) Vec {
    const radians = lch[2] * std.math.pi / 180;
    return .{ lch[0], lch[1] * @cos(radians), lch[1] * @sin(radians) };
}

fn labToLch(lab: Vec) Vec {
    return .{ lab[0], std.math.hypot(lab[1], lab[2]), normalizeHue(std.math.atan2(lab[2], lab[1]) * 180 / std.math.pi) };
}

/// `hsl()` into sRGB from 0 to 1 (CSS Color 4's hslToRgb): hue in
/// degrees, saturation and lightness from 0 to 100.
pub fn hslToRgb(h: f64, s: f64, l: f64) Vec {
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

/// `hwb()` into sRGB (CSS Color 4's hwbToRgb).
pub fn hwbToRgb(h: f64, w: f64, b: f64) Vec {
    const white = w / 100;
    const black = b / 100;
    if (white + black >= 1) {
        const gray = white / (white + black);
        return .{ gray, gray, gray };
    }
    var rgb = hslToRgb(h, 100, 50);
    for (&rgb) |*c| c.* = c.* * (1 - white - black) + white;
    return rgb;
}

/// CSS Color 5's naive conversion of `device-cmyk()` to sRGB.
fn cmykToRgb(c: [4]f64) Vec {
    return .{
        1 - @min(1, c[0] * (1 - c[3]) + c[3]),
        1 - @min(1, c[1] * (1 - c[3]) + c[3]),
        1 - @min(1, c[2] * (1 - c[3]) + c[3]),
    };
}

/// A colour as XYZ with D65's white. A custom space, whose profile is
/// not read, is black.
pub fn toXyz(colour: *const Colour) Vec {
    const c = Vec{ colour.c[0], colour.c[1], colour.c[2] };
    return switch (colour.space) {
        .srgb => mul(srgb_to_xyz, each(c, srgbToLinear)),
        .srgb_linear => mul(srgb_to_xyz, c),
        .display_p3 => mul(p3_to_xyz, each(c, srgbToLinear)),
        .a98_rgb => mul(a98_to_xyz, each(c, a98ToLinear)),
        .prophoto_rgb => mul(d50_to_d65, mul(prophoto_to_xyz, each(c, prophotoToLinear))),
        .rec2020 => mul(rec2020_to_xyz, each(c, rec2020ToLinear)),
        .xyz_d65 => c,
        .xyz_d50 => mul(d50_to_d65, c),
        .lab => mul(d50_to_d65, labToXyz(c)),
        .lch => mul(d50_to_d65, labToXyz(lchToLab(c))),
        .oklab => oklabToXyz(c),
        .oklch => oklabToXyz(lchToLab(c)),
        .device_cmyk => mul(srgb_to_xyz, each(cmykToRgb(colour.c), srgbToLinear)),
        .custom => .{ 0, 0, 0 },
    };
}

/// XYZ with D65's white in a space. CMYK and custom spaces are not
/// reached this way: they are sRGB's.
pub fn fromXyz(space: Space, xyz: Vec) Vec {
    return switch (space) {
        .srgb, .device_cmyk, .custom => each(mul(xyz_to_srgb, xyz), linearToSrgb),
        .srgb_linear => mul(xyz_to_srgb, xyz),
        .display_p3 => each(mul(xyz_to_p3, xyz), linearToSrgb),
        .a98_rgb => each(mul(xyz_to_a98, xyz), linearToA98),
        .prophoto_rgb => each(mul(xyz_to_prophoto, mul(d65_to_d50, xyz)), linearToProphoto),
        .rec2020 => each(mul(xyz_to_rec2020, xyz), linearToRec2020),
        .xyz_d65 => xyz,
        .xyz_d50 => mul(d65_to_d50, xyz),
        .lab => xyzToLab(mul(d65_to_d50, xyz)),
        .lch => labToLch(xyzToLab(mul(d65_to_d50, xyz))),
        .oklab => xyzToOklab(xyz),
        .oklch => labToLch(xyzToOklab(xyz)),
    };
}

fn inGamut(rgb: Vec) bool {
    const epsilon = 0.00001;
    for (rgb) |c| if (c < -epsilon or c > 1 + epsilon) return false;
    return true;
}

fn clip(rgb: Vec) Vec {
    return .{ clamp01(rgb[0]), clamp01(rgb[1]), clamp01(rgb[2]) };
}

/// The distance of two colours in OKLab (deltaEOK).
fn deltaEOK(one: Vec, two: Vec) f64 {
    return @sqrt((one[0] - two[0]) * (one[0] - two[0]) + (one[1] - two[1]) * (one[1] - two[1]) + (one[2] - two[2]) * (one[2] - two[2]));
}

/// A colour as the screen shows it: sRGB from 0 to 1, a colour outside
/// sRGB's gamut mapped into it as CSS Color 4 maps (§13.2, "CSS gamut
/// mapping to an RGB destination").
pub fn toSrgb(colour: *const Colour) Vec {
    const xyz = toXyz(colour);
    const rgb = if (colour.space == .srgb) Vec{ colour.c[0], colour.c[1], colour.c[2] } else fromXyz(.srgb, xyz);
    if (inGamut(rgb)) return clip(rgb);
    const origin = labToLch(xyzToOklab(xyz));
    if (origin[0] >= 1) return .{ 1, 1, 1 };
    if (origin[0] <= 0) return .{ 0, 0, 0 };
    const jnd = 0.02;
    const epsilon = 0.0001;
    var current = origin;
    var clipped = clip(fromXyz(.srgb, oklabToXyz(lchToLab(current))));
    if (deltaEOK(xyzToOklab(toXyz(&.{ .c = .{ clipped[0], clipped[1], clipped[2], 0 } })), lchToLab(current)) < jnd) return clipped;
    var low: f64 = 0;
    var high = origin[1];
    var low_in_gamut = true;
    while (high - low > epsilon) {
        const chroma = (low + high) / 2;
        current[1] = chroma;
        const candidate = fromXyz(.srgb, oklabToXyz(lchToLab(current)));
        if (low_in_gamut and inGamut(candidate)) {
            low = chroma;
            continue;
        }
        clipped = clip(candidate);
        const e = deltaEOK(xyzToOklab(toXyz(&.{ .c = .{ clipped[0], clipped[1], clipped[2], 0 } })), lchToLab(current));
        if (e < jnd) {
            if (jnd - e < epsilon) return clipped;
            low_in_gamut = false;
            low = chroma;
        } else high = chroma;
    }
    return clipped;
}

/// A colour as 0xAARRGGBB for the screen.
pub fn toArgb(colour: *const Colour) u32 {
    const rgb = toSrgb(colour);
    var argb: u32 = byte(colour.alpha) << 24;
    for (rgb, 0..) |c, i| argb |= byte(c) << @intCast(16 - 8 * i);
    return argb;
}

fn byte(value: f64) u32 {
    return @intFromFloat(@round(clamp01(value) * 255));
}

/// CSS's colour names, 0xRRGGBB.
const named = std.StaticStringMapWithEql(u32, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "aliceblue", 0xF0F8FF },         .{ "antiquewhite", 0xFAEBD7 },         .{ "aqua", 0x00FFFF },
    .{ "aquamarine", 0x7FFFD4 },        .{ "azure", 0xF0FFFF },                .{ "beige", 0xF5F5DC },
    .{ "bisque", 0xFFE4C4 },            .{ "black", 0x000000 },                .{ "blanchedalmond", 0xFFEBCD },
    .{ "blue", 0x0000FF },              .{ "blueviolet", 0x8A2BE2 },           .{ "brown", 0xA52A2A },
    .{ "burlywood", 0xDEB887 },         .{ "cadetblue", 0x5F9EA0 },            .{ "chartreuse", 0x7FFF00 },
    .{ "chocolate", 0xD2691E },         .{ "coral", 0xFF7F50 },                .{ "cornflowerblue", 0x6495ED },
    .{ "cornsilk", 0xFFF8DC },          .{ "crimson", 0xDC143C },              .{ "cyan", 0x00FFFF },
    .{ "darkblue", 0x00008B },          .{ "darkcyan", 0x008B8B },             .{ "darkgoldenrod", 0xB8860B },
    .{ "darkgray", 0xA9A9A9 },          .{ "darkgreen", 0x006400 },            .{ "darkgrey", 0xA9A9A9 },
    .{ "darkkhaki", 0xBDB76B },         .{ "darkmagenta", 0x8B008B },          .{ "darkolivegreen", 0x556B2F },
    .{ "darkorange", 0xFF8C00 },        .{ "darkorchid", 0x9932CC },           .{ "darkred", 0x8B0000 },
    .{ "darksalmon", 0xE9967A },        .{ "darkseagreen", 0x8FBC8F },         .{ "darkslateblue", 0x483D8B },
    .{ "darkslategray", 0x2F4F4F },     .{ "darkslategrey", 0x2F4F4F },        .{ "darkturquoise", 0x00CED1 },
    .{ "darkviolet", 0x9400D3 },        .{ "deeppink", 0xFF1493 },             .{ "deepskyblue", 0x00BFFF },
    .{ "dimgray", 0x696969 },           .{ "dimgrey", 0x696969 },              .{ "dodgerblue", 0x1E90FF },
    .{ "firebrick", 0xB22222 },         .{ "floralwhite", 0xFFFAF0 },          .{ "forestgreen", 0x228B22 },
    .{ "fuchsia", 0xFF00FF },           .{ "gainsboro", 0xDCDCDC },            .{ "ghostwhite", 0xF8F8FF },
    .{ "gold", 0xFFD700 },              .{ "goldenrod", 0xDAA520 },            .{ "gray", 0x808080 },
    .{ "grey", 0x808080 },              .{ "green", 0x008000 },                .{ "greenyellow", 0xADFF2F },
    .{ "honeydew", 0xF0FFF0 },          .{ "hotpink", 0xFF69B4 },              .{ "indianred", 0xCD5C5C },
    .{ "indigo", 0x4B0082 },            .{ "ivory", 0xFFFFF0 },                .{ "khaki", 0xF0E68C },
    .{ "lavender", 0xE6E6FA },          .{ "lavenderblush", 0xFFF0F5 },        .{ "lawngreen", 0x7CFC00 },
    .{ "lemonchiffon", 0xFFFACD },      .{ "lightblue", 0xADD8E6 },            .{ "lightcoral", 0xF08080 },
    .{ "lightcyan", 0xE0FFFF },         .{ "lightgoldenrodyellow", 0xFAFAD2 }, .{ "lightgray", 0xD3D3D3 },
    .{ "lightgreen", 0x90EE90 },        .{ "lightgrey", 0xD3D3D3 },            .{ "lightpink", 0xFFB6C1 },
    .{ "lightsalmon", 0xFFA07A },       .{ "lightseagreen", 0x20B2AA },        .{ "lightskyblue", 0x87CEFA },
    .{ "lightslategray", 0x778899 },    .{ "lightslategrey", 0x778899 },       .{ "lightsteelblue", 0xB0C4DE },
    .{ "lightyellow", 0xFFFFE0 },       .{ "lime", 0x00FF00 },                 .{ "limegreen", 0x32CD32 },
    .{ "linen", 0xFAF0E6 },             .{ "magenta", 0xFF00FF },              .{ "maroon", 0x800000 },
    .{ "mediumaquamarine", 0x66CDAA },  .{ "mediumblue", 0x0000CD },           .{ "mediumorchid", 0xBA55D3 },
    .{ "mediumpurple", 0x9370DB },      .{ "mediumseagreen", 0x3CB371 },       .{ "mediumslateblue", 0x7B68EE },
    .{ "mediumspringgreen", 0x00FA9A }, .{ "mediumturquoise", 0x48D1CC },      .{ "mediumvioletred", 0xC71585 },
    .{ "midnightblue", 0x191970 },      .{ "mintcream", 0xF5FFFA },            .{ "mistyrose", 0xFFE4E1 },
    .{ "moccasin", 0xFFE4B5 },          .{ "navajowhite", 0xFFDEAD },          .{ "navy", 0x000080 },
    .{ "oldlace", 0xFDF5E6 },           .{ "olive", 0x808000 },                .{ "olivedrab", 0x6B8E23 },
    .{ "orange", 0xFFA500 },            .{ "orangered", 0xFF4500 },            .{ "orchid", 0xDA70D6 },
    .{ "palegoldenrod", 0xEEE8AA },     .{ "palegreen", 0x98FB98 },            .{ "paleturquoise", 0xAFEEEE },
    .{ "palevioletred", 0xDB7093 },     .{ "papayawhip", 0xFFEFD5 },           .{ "peachpuff", 0xFFDAB9 },
    .{ "peru", 0xCD853F },              .{ "pink", 0xFFC0CB },                 .{ "plum", 0xDDA0DD },
    .{ "powderblue", 0xB0E0E6 },        .{ "purple", 0x800080 },               .{ "rebeccapurple", 0x663399 },
    .{ "red", 0xFF0000 },               .{ "rosybrown", 0xBC8F8F },            .{ "royalblue", 0x4169E1 },
    .{ "saddlebrown", 0x8B4513 },       .{ "salmon", 0xFA8072 },               .{ "sandybrown", 0xF4A460 },
    .{ "seagreen", 0x2E8B57 },          .{ "seashell", 0xFFF5EE },             .{ "sienna", 0xA0522D },
    .{ "silver", 0xC0C0C0 },            .{ "skyblue", 0x87CEEB },              .{ "slateblue", 0x6A5ACD },
    .{ "slategray", 0x708090 },         .{ "slategrey", 0x708090 },            .{ "snow", 0xFFFAFA },
    .{ "springgreen", 0x00FF7F },       .{ "steelblue", 0x4682B4 },            .{ "tan", 0xD2B48C },
    .{ "teal", 0x008080 },              .{ "thistle", 0xD8BFD8 },              .{ "tomato", 0xFF6347 },
    .{ "turquoise", 0x40E0D0 },         .{ "violet", 0xEE82EE },               .{ "wheat", 0xF5DEB3 },
    .{ "white", 0xFFFFFF },             .{ "whitesmoke", 0xF5F5F5 },           .{ "yellow", 0xFFFF00 },
    .{ "yellowgreen", 0x9ACD32 },
});

// --- tests ---------------------------------------------------------------------

const testing = std.testing;
const test_memory = @import("memory.zig").test_memory;

fn expectArgb(text: []const u8, argb: u32) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    const parsed = parse(&values, 0, &.{}) orelse return error.TestUnexpectedResult;
    try testing.expectEqual(argb, toArgb(&parsed.colour));
}

fn expectVec(expected: Vec, got: Vec, tolerance: f64) !void {
    for (expected, got) |e, g| try testing.expectApproxEqAbs(e, g, tolerance);
}

test "sRGB's red in the other spaces, as CSS Color 4's examples give it" {
    const red = Colour{ .c = .{ 1, 0, 0, 0 } };
    const xyz = toXyz(&red);
    try expectVec(.{ 0.62796, 0.22486, 0.12585 }, fromXyz(.oklab, xyz), 0.00001);
    try expectVec(.{ 0.62796, 0.25768, 29.2339 }, fromXyz(.oklch, xyz), 0.0001);
    try expectVec(.{ 54.2905, 80.8049, 69.8910 }, fromXyz(.lab, xyz), 0.001);
    // And back from each, through XYZ.
    inline for (.{ Space.srgb_linear, .display_p3, .a98_rgb, .prophoto_rgb, .rec2020, .xyz_d50, .lab, .lch, .oklab, .oklch }) |space| {
        const there = fromXyz(space, xyz);
        const colour = Colour{ .c = .{ there[0], there[1], there[2], 0 }, .space = space };
        try expectVec(.{ 1, 0, 0 }, fromXyz(.srgb, toXyz(&colour)), 0.000001);
    }
}

test "white is white in every space" {
    const white = toXyz(&Colour{ .c = .{ 1, 1, 1, 0 } });
    try expectVec(.{ 100, 0, 0 }, fromXyz(.lab, white), 0.0001);
    try expectVec(.{ 1, 0, 0 }, fromXyz(.oklab, white), 0.00001);
    try expectVec(.{ 1, 1, 1 }, fromXyz(.display_p3, white), 0.000001);
}

test "colours on the screen" {
    try expectArgb("#0f08", 0x8800FF00);
    try expectArgb("rebeccapurple", 0xFF663399);
    try expectArgb("rgb(255 128 0 / 50%)", 0x80FF8000);
    try expectArgb("hsl(120deg 100% 25%)", 0xFF008000);
    try expectArgb("hwb(0 0% 100%)", 0xFF000000);
    try expectArgb("lab(100 0 0)", 0xFFFFFFFF);
    try expectArgb("oklch(62.796% 0.25768 29.2339)", 0xFFFF0000);
    try expectArgb("color(srgb-linear 0.2159 0.2159 0.2159)", 0xFF808080);
    try expectArgb("device-cmyk(0 0 0 1)", 0xFF000000);
    try expectArgb("Canvas", 0xFFFFFFFF);
}

test "a colour past sRGB's gamut is mapped, not clipped" {
    var values = try syntax.read(test_memory, "color(display-p3 0 1 0)", .{});
    defer values.deinit(test_memory);
    const p3_green = (parse(&values, 0, null) orelse return error.TestUnexpectedResult).colour;
    const mapped = toSrgb(&p3_green);
    try testing.expect(inGamut(mapped));
    // Clipping would give pure green; mapping keeps the hue and lowers
    // the chroma, which lifts red and blue above 0.
    try testing.expect(mapped[0] > 0 or mapped[2] > 0);
    try expectVec(.{ 0, 0, 0 }, toSrgb(&Colour{ .c = .{ -0.1, 0, 0, 0 }, .space = .oklab }), 0);
}

test "what needs the cascade waits for it" {
    var values = try syntax.read(test_memory, "light-dark(currentcolor, red) currentColor", .{});
    defer values.deinit(test_memory);
    try testing.expectEqual(Parsed.later, parse(&values, 0, null).?);
    const dark = Context{ .dark = true };
    try testing.expectEqual(@as(u32, 0xFFFF0000), toArgb(&parse(&values, 0, &dark).?.colour));
    const current = Context{ .current = fromRgb24(0x123456, 1) };
    try testing.expectEqual(@as(u32, 0xFF123456), toArgb(&parse(&values, 6, &current).?.colour));
}
