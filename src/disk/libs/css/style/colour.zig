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
//! A component may be a math function, worked out where the sheet knows
//! enough and read again by the cascade where it needs the element's
//! font or place. A colour may be made from another (CSS Color 5):
//! relative colours (`rgb(from red r g b / 50%)`), `color-mix()` of
//! any number of colours in any space, `contrast-color()` and `alpha()`.

const std = @import("std");
const memory_module = @import("memory.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const syntax = @import("syntax.zig");
const input = @import("input.zig");
const tokens = @import("tokens.zig");
const calc = @import("calc.zig");
const values_module = @import("values.zig");

pub const Error = error{OutOfMemory};

pub const Space = enum(u8) {
    srgb,
    srgb_linear,
    display_p3,
    display_p3_linear,
    a98_rgb,
    prophoto_rgb,
    rec2020,
    xyz_d50,
    xyz_d65,
    lab,
    lch,
    oklab,
    oklch,
    /// `hsl()` and `hwb()` with a `none` in them, which keep their own
    /// components; and the spaces `color-mix()` mixes in by those names.
    hsl,
    hwb,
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
            .display_p3_linear => "display-p3-linear",
            .a98_rgb => "a98-rgb",
            .prophoto_rgb => "prophoto-rgb",
            .rec2020 => "rec2020",
            .xyz_d50 => "xyz-d50",
            .xyz_d65 => "xyz-d65",
            .lab => "lab",
            .lch => "lch",
            .oklab => "oklab",
            .oklch => "oklch",
            .hsl => "hsl",
            .hwb => "hwb",
            .device_cmyk => "device-cmyk",
            .custom => "",
        };
    }
};

/// The spaces `color()` names, `xyz` being `xyz-d65`.
pub const predefined = std.StaticStringMapWithEql(Space, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "srgb", .srgb },                           .{ "srgb-linear", .srgb_linear }, .{ "display-p3", .display_p3 },
    .{ "display-p3-linear", .display_p3_linear }, .{ "a98-rgb", .a98_rgb },         .{ "prophoto-rgb", .prophoto_rgb },
    .{ "rec2020", .rec2020 },                     .{ "xyz", .xyz_d65 },             .{ "xyz-d50", .xyz_d50 },
    .{ "xyz-d65", .xyz_d65 },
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
/// in a light scheme... `GrayText` #808080 in both, as Chrome 158 has
/// it (since 1.30).
pub const light_palette: Palette = .{
    0xFF0075FF, 0xFFFFFFFF, 0xFFFF0000, 0xFF767676, 0xFFEFEFEF, 0xFF000000, 0xFFFFFFFF,
    0xFF000000, 0xFFFFFFFF, 0xFF000000, 0xFF808080, 0xFF3399FF, 0xFFFFFFFF, 0xFF0000EE,
    0xFFFFFF00, 0xFF000000, 0xFF3399FF, 0xFFFFFFFF, 0xFF551A8B,
};

/// ... and in a dark one.
pub const dark_palette: Palette = .{
    0xFF3B82F6, 0xFFFFFFFF, 0xFFFF9E9E, 0xFF6B6B6B, 0xFF6B6B6B, 0xFFFFFFFF, 0xFF121212,
    0xFFFFFFFF, 0xFF3B3B3B, 0xFFFFFFFF, 0xFF808080, 0xFF3399FF, 0xFFFFFFFF, 0xFF9E9EFF,
    0xFFFFFF00, 0xFF000000, 0xFF3399FF, 0xFFFFFFFF, 0xFFD0ADF0,
};

const system_names = std.StaticStringMapWithEql(System, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "accentcolor", .accent_color },       .{ "accentcolortext", .accent_color_text },
    .{ "activetext", .active_text },         .{ "buttonborder", .button_border },
    .{ "buttonface", .button_face },         .{ "buttontext", .button_text },
    .{ "canvas", .canvas },                  .{ "canvastext", .canvas_text },
    .{ "field", .field },                    .{ "fieldtext", .field_text },
    .{ "graytext", .gray_text },             .{ "highlight", .highlight },
    .{ "highlighttext", .highlight_text },   .{ "linktext", .link_text },
    .{ "mark", .mark },                      .{ "marktext", .mark_text },
    .{ "selecteditem", .selected_item },     .{ "selecteditemtext", .selected_item_text },
    .{ "visitedtext", .visited_text },
    // Blink's link colours, as Chrome 159 still reads them (r36): no
    // link is visited here.
          .{ "-webkit-link", .link_text },
    .{ "-webkit-activelink", .active_text },
    // The deprecated ones, as CSS Color 4 maps them.
    .{ "activeborder", .button_border },
    .{ "activecaption", .canvas },           .{ "appworkspace", .canvas },
    .{ "background", .canvas },              .{ "buttonhighlight", .button_face },
    .{ "buttonshadow", .button_face },       .{ "captiontext", .canvas_text },
    .{ "inactiveborder", .button_border },   .{ "inactivecaption", .canvas },
    .{ "inactivecaptiontext", .gray_text },  .{ "infobackground", .canvas },
    .{ "infotext", .canvas_text },           .{ "menu", .canvas },
    .{ "menutext", .canvas_text },           .{ "scrollbar", .canvas },
    .{ "threeddarkshadow", .button_border }, .{ "threedface", .button_face },
    .{ "threedhighlight", .button_border },  .{ "threedlightshadow", .button_border },
    .{ "threedshadow", .button_border },     .{ "window", .canvas },
    .{ "windowframe", .button_border },      .{ "windowtext", .canvas_text },
});

/// What the cascade knows that some colours need.
pub const Context = struct {
    /// The element is drawn in a dark colour scheme.
    dark: bool = false,
    /// The element's `color`, which `currentcolor` is.
    current: Colour = .{ .legacy = true },
    light_palette: *const Palette = &light_palette,
    dark_palette: *const Palette = &dark_palette,
    /// What a math function in a component needs of the element: its
    /// font's sizes, the viewport's, its place among its siblings.
    environment: ?*const calc.Environment = null,
};

pub const Parsed = union(enum) {
    colour: Colour,
    /// A colour that needs a `Context` to be read: to be read again
    /// when the cascade has it.
    later,
};

/// The colour component value `index` is; null when it is none. With a
/// context every colour is read to the end; without, one that needs it
/// is `.later`. Math functions in components are worked out in memory
/// of the caller's, given back before the call returns.
pub fn parse(memory: Memory, values: *const syntax.Values, index: u32, context: ?*const Context) Error!?Parsed {
    var reader = Reader{ .memory = memory, .values = values, .context = context };
    defer reader.deinit();
    const colour = try reader.read(index) orelse return null;
    if (reader.later) return .later;
    return .{ .colour = colour };
}

/// A colour on its own, as `ParseColour` reads one: the whole text one
/// colour, as 0xAARRGGBB in sRGB; null when it is none. It is read in the
/// light scheme with the system's default palette; `currentcolor` is the
/// initial `color`, CanvasText.
pub fn parseText(memory: Memory, text: []const u8) Error!?u32 {
    const preprocessed = try input.fromText(memory, text);
    defer memory.free(u8, preprocessed);
    var values = try syntax.read(memory, preprocessed, .{});
    defer values.deinit(memory);
    const index = switch (syntax.oneValue(&values, values.all())) {
        .index => |i| i,
        .failure => return null,
    };
    const text_colour = light_palette[@intFromEnum(System.canvas_text)];
    const context = Context{ .current = fromRgb24(text_colour & 0xFFFFFF, 1) };
    const parsed = try parse(memory, &values, index, &context) orelse return null;
    return switch (parsed) {
        .colour => |c| toArgb(&c),
        .later => null,
    };
}

/// Whether a function of this name makes a colour.
pub fn isColourFunction(name: []const u8) bool {
    for (function_names) |function| if (eql(name, function)) return true;
    return false;
}

const function_names = [_][]const u8{
    "rgb",   "rgba",       "hsl",       "hsla",           "hwb",   "lab", "lch", "oklab", "oklch",
    "color", "light-dark", "color-mix", "contrast-color", "alpha",
};

/// What `currentcolor` is to a colour (1.29).
pub const Current = enum {
    /// Nothing: it is not in the colour, or only in a `light-dark()`
    /// branch the scheme does not take.
    none,
    /// The colour is `currentcolor`: the keyword, or a `light-dark()`
    /// whose branch for the scheme is (Chrome computes it so).
    itself,
    /// The colour is made from it: in `color-mix()`, a relative colour,
    /// `contrast-color()` or `alpha()`, at any depth.
    within,
};

/// What `currentcolor` is to the colour component value `index` is, in
/// a dark scheme or a light one.
pub fn currentIn(values: *const syntax.Values, index: u32, dark: bool) Current {
    return currentAt(values, index, dark, 0);
}

/// The branch of the `light-dark()` at `index` a dark scheme or a light
/// one takes: its first colour, or the one past the comma (1.29).
pub fn branchOf(values: *const syntax.Values, index: u32, dark: bool) ?u32 {
    var cursor = syntax.Cursor.of(values, syntax.inside(values, index));
    var past_comma = false;
    while (true) : (cursor.skip()) {
        cursor.skipWhitespace();
        if (cursor.done()) return null;
        if (cursor.kind() == .comma) {
            past_comma = true;
        } else if (past_comma == dark) return cursor.at;
    }
}

fn currentAt(values: *const syntax.Values, index: u32, dark: bool, depth: u8) Current {
    const value = &values.items()[index];
    switch (value.kind) {
        .ident => return if (eql(values.string(value.value), "currentcolor")) .itself else .none,
        .function => {},
        else => return .none,
    }
    if (depth >= Reader.max_depth) return .none;
    if (eql(values.string(value.value), "light-dark")) {
        const branch = branchOf(values, index, dark) orelse return .none;
        return currentAt(values, branch, dark, depth + 1);
    }
    var cursor = syntax.Cursor.of(values, syntax.inside(values, index));
    while (true) : (cursor.skip()) {
        cursor.skipWhitespace();
        if (cursor.done()) return .none;
        if (currentAt(values, cursor.at, dark, depth + 1) != .none) return .within;
    }
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa`.
noinline fn hex(digits: []const u8) ?Colour {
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

/// An angle in degrees, from a number and its unit.
pub fn degrees(number: f64, unit: []const u8) ?f64 {
    if (eql(unit, "deg")) return number;
    if (eql(unit, "grad")) return number * 0.9;
    if (eql(unit, "rad")) return number * 180 / std.math.pi;
    if (eql(unit, "turn")) return number * 360;
    return null;
}

pub fn normalizeHue(value: f64) f64 {
    if (!std.math.isFinite(value)) return 0;
    const h = @mod(value, 360);
    return if (h == 360) 0 else h;
}

fn clamp01(value: f64) f64 {
    if (std.math.isNan(value)) return 0;
    return std.math.clamp(value, 0, 1);
}

/// A component of a colour function: a number, a percentage, an angle
/// (in degrees) or `none`.
pub const Component = struct {
    kind: enum { number, percentage, angle, none },
    value: f64 = 0,
};

/// The channels a relative colour's components may name, each by its
/// index in `calc.channel_names`, and what they are. A channel missing
/// in the origin (CSS Color 5) is `none` where its name stands alone,
/// and 0 in a math function.
const Channels = struct {
    names: []const []const u8,
    values: [calc.channel_names.len]f64 = @splat(0),
    missing: [calc.channel_names.len]bool = @splat(false),

    fn set(channels: *Channels, name: []const u8, value: f64, missing: bool) void {
        for (calc.channel_names, 0..) |known, i| {
            if (!std.mem.eql(u8, known, name)) continue;
            channels.values[i] = if (missing or std.math.isNan(value)) 0 else value;
            channels.missing[i] = missing;
        }
    }

    /// The origin, brought into the function's space, as the channels
    /// `names` (in the space's order) and `alpha`.
    fn fromOrigin(channels: *Channels, origin: *const Colour, names: [3][]const u8) void {
        for (names, 0..) |name, i| channels.set(name, origin.c[i], origin.none & bit(i) != 0);
        channels.set("alpha", origin.alpha, origin.none & Colour.alpha_none != 0);
    }

    fn get(channels: *const Channels, name: []const u8) ?Component {
        for (channels.names) |allowed| {
            if (!eql(allowed, name)) continue;
            for (calc.channel_names, 0..) |known, i| if (std.mem.eql(u8, known, allowed)) {
                if (channels.missing[i]) return .{ .kind = .none };
                return .{ .kind = .number, .value = channels.values[i] };
            };
        }
        return null;
    }

    /// The alpha where none is given: the origin's.
    fn alpha(channels: *const Channels) Component {
        return channels.get("alpha") orelse .{ .kind = .number, .value = 1 };
    }
};

/// The bit of `Colour.none` for component `i`.
fn bit(i: usize) u8 {
    return @as(u8, 1) << @intCast(i);
}

const opaque_alpha = Component{ .kind = .number, .value = 1 };

/// A colour function's arguments: up to four components separated by
/// white space, then `/` and an alpha, or not; or - the legacy syntax -
/// separated by commas, the alpha the one after the components.
pub const Args = struct {
    items: [4]Component = undefined,
    count: usize = 0,
    alpha: ?Component = null,
    legacy: bool = false,
};

/// The interpolation `color-mix()` names: a space, and for a polar one
/// how hues go round.
pub const HueMethod = enum(u8) { shorter, longer, increasing, decreasing };

const Reader = struct {
    memory: Memory,
    values: *const syntax.Values,
    context: ?*const Context,
    /// The math functions of the components read.
    tree: calc.Tree = .{},
    /// Something read needs what only the cascade knows.
    later: bool = false,
    depth: u8 = 0,
    /// The colours of the `color-mix()`es being read, and their shares,
    /// each one's on top of those of the one it is in: what a level has
    /// read is not on the stack while the colours in it are read.
    mixing: List(Colour) = .{},
    shares: List(?f64) = .{},

    const max_depth = 24;

    fn deinit(r: *Reader) void {
        r.tree.deinit(r.memory);
        r.mixing.deinit(r.memory);
        r.shares.deinit(r.memory);
    }

    /// The colour at `index`: what it is, or - when it needs what is not
    /// known - black, with `later` set.
    fn read(r: *Reader, index: u32) Error!?Colour {
        const value = &r.values.items()[index];
        switch (value.kind) {
            .hash => return hex(r.values.string(value.value)),
            .ident => return r.keyword(r.values.string(value.value)),
            .function => {},
            else => return null,
        }
        const name = r.values.string(value.value);
        const function = for (functions) |f| {
            if (eql(name, f[0])) break f[1];
        } else return null;
        if (r.depth >= max_depth) return null;
        r.depth += 1;
        defer r.depth -= 1;
        return function(r, index);
    }

    /// The colour functions, by name. `read` is on the recursion for each
    /// colour in another, and calls them from this one place: a call
    /// for each would give each its own room for the colour it answers.
    const functions = [_]struct { []const u8, *const fn (r: *Reader, index: u32) Error!?Colour }{
        .{ "rgb", rgbFunction },              .{ "rgba", rgbFunction },
        .{ "hsl", hsl },                      .{ "hsla", hsl },
        .{ "hwb", hwb },                      .{ "lab", lab },
        .{ "lch", lch },                      .{ "oklab", oklab },
        .{ "oklch", oklch },                  .{ "color", colorFunction },
        .{ "light-dark", lightDark },         .{ "color-mix", colorMix },
        .{ "contrast-color", contrastColor }, .{ "alpha", alphaFunction },
    };

    fn hsl(r: *Reader, index: u32) Error!?Colour {
        return r.polar(index, .hsl);
    }

    fn hwb(r: *Reader, index: u32) Error!?Colour {
        return r.polar(index, .hwb);
    }

    fn lab(r: *Reader, index: u32) Error!?Colour {
        return r.labLike(index, .lab);
    }

    fn lch(r: *Reader, index: u32) Error!?Colour {
        return r.labLike(index, .lch);
    }

    fn oklab(r: *Reader, index: u32) Error!?Colour {
        return r.labLike(index, .oklab);
    }

    fn oklch(r: *Reader, index: u32) Error!?Colour {
        return r.labLike(index, .oklch);
    }

    fn placeholder(r: *Reader) Colour {
        r.later = true;
        return .{ .legacy = true };
    }

    /// A keyword: a colour's name, `transparent`, `currentcolor`, or one
    /// of the system's colours.
    noinline fn keyword(r: *Reader, name: []const u8) ?Colour {
        if (named.get(name)) |rgb24| return fromRgb24(rgb24, 1);
        if (eql(name, "transparent")) return .{ .alpha = 0, .legacy = true };
        if (eql(name, "currentcolor")) {
            const known = r.context orelse return r.placeholder();
            return known.current;
        }
        if (system_names.get(name)) |system| {
            const known = r.context orelse return r.placeholder();
            const palette = if (known.dark) known.dark_palette else known.light_palette;
            const argb = palette[@intFromEnum(system)];
            return fromRgb24(argb & 0xFFFFFF, @as(f64, @floatFromInt(argb >> 24)) / 255);
        }
        return null;
    }

    /// The component at the cursor: a number, percentage, angle (for a
    /// hue), `none`, a channel's name, or a math function of them.
    fn component(r: *Reader, cursor: *syntax.Cursor, channels: ?*const Channels, hue_allowed: bool) Error!?Component {
        cursor.skipWhitespace();
        if (cursor.done()) return null;
        const value = cursor.value();
        const at = cursor.at;
        const result: Component = switch (value.kind) {
            .number => .{ .kind = .number, .value = value.number },
            .percentage => .{ .kind = .percentage, .value = value.number },
            .dimension => if (hue_allowed) .{ .kind = .angle, .value = degrees(value.number, r.values.string(value.value)) orelse return null } else return null,
            .ident => ident: {
                const name = r.values.string(value.value);
                if (eql(name, "none")) break :ident .{ .kind = .none };
                const known = channels orelse return null;
                break :ident known.get(name) orelse return null;
            },
            .function => try r.math(at, channels, hue_allowed) orelse return null,
            else => return null,
        };
        cursor.skip();
        return result;
    }

    /// A math function in a component, worked out where it can be.
    fn math(r: *Reader, at: u32, channels: ?*const Channels, hue_allowed: bool) Error!?Component {
        if (!calc.isMathFunction(r.values.string(r.values.items()[at].value))) return null;
        const names: []const []const u8 = if (channels) |c| c.names else &.{};
        const wants = [_]values_module.Want{ .{ .percent = true }, .{ .base = .angle } };
        for (wants[0..if (hue_allowed) 2 else 1]) |want| {
            const parsed = try calc.parse(&r.tree, r.memory, r.values, at, .{ .want = want, .channels = names }) orelse continue;
            const kind: @FieldType(Component, "kind") = if (parsed.type.isNumber()) .number else if (parsed.type.single() == .angle) .angle else .percentage;
            var known = calc.Known{};
            if (channels) |c| known.channels = &c.values;
            if (r.context) |context| known.environment = context.environment;
            const root = calc.simplify(&r.tree, parsed.root, &r.tree, r.memory, known) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.Complex => return null,
            };
            const result = calc.numeric(&r.tree, root) orelse {
                r.later = true;
                return .{ .kind = kind };
            };
            var number = result.number;
            if (std.math.isNan(number)) number = 0;
            return .{ .kind = kind, .value = number };
        }
        return null;
    }

    /// Whether the arguments start with `from` (passed over): a relative
    /// colour's.
    fn hasFrom(r: *Reader, cursor: *syntax.Cursor) bool {
        cursor.skipWhitespace();
        if (cursor.kind() != .ident or !eql(r.values.string(cursor.value().value), "from")) return false;
        cursor.skip();
        cursor.skipWhitespace();
        return true;
    }

    noinline fn arguments(r: *Reader, cursor: *syntax.Cursor, most: usize, legacy_allowed: bool, channels: ?*const Channels, hue_at: ?usize) Error!?Args {
        var args = Args{};
        args.items[0] = try r.component(cursor, channels, hue_at == 0) orelse return null;
        args.count = 1;
        cursor.skipWhitespace();
        if (cursor.kind() == .comma) {
            if (!legacy_allowed) return null;
            args.legacy = true;
            while (cursor.kind() == .comma) {
                cursor.skip();
                const next = try r.component(cursor, null, hue_at == args.count) orelse return null;
                if (args.count == args.items.len or args.count > most) return null;
                args.items[args.count] = next;
                args.count += 1;
                cursor.skipWhitespace();
            }
            if (!cursor.done()) return null;
            if (args.count == most + 1) {
                args.count = most;
                args.alpha = args.items[most];
                if (args.alpha.?.kind == .angle) return null;
            }
            for (args.items[0..args.count]) |item| if (item.kind == .none) return null;
            if (args.alpha) |alpha| if (alpha.kind == .none) return null;
            return args;
        }
        while (!cursor.done() and !isSlash(cursor)) {
            if (args.count == args.items.len) return null;
            args.items[args.count] = try r.component(cursor, channels, hue_at == args.count) orelse return null;
            args.count += 1;
            cursor.skipWhitespace();
        }
        if (isSlash(cursor)) {
            cursor.skip();
            const alpha = try r.component(cursor, channels, false) orelse return null;
            args.alpha = alpha;
            cursor.skipWhitespace();
            if (!cursor.done()) return null;
        }
        return args;
    }

    /// The colour a relative colour is made from, read at the cursor.
    fn originColour(r: *Reader, cursor: *syntax.Cursor) Error!?Colour {
        if (cursor.done()) return null;
        const origin_colour = try r.read(cursor.at) orelse return null;
        cursor.skip();
        return origin_colour;
    }

    /// `rgb()` and `rgba()`: numbers from 0 to 255 or percentages,
    /// clamped; in the legacy syntax all three of one kind.
    noinline fn rgbFunction(r: *Reader, index: u32) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        var channels = Channels{ .names = &.{ "r", "g", "b", "alpha" } };
        const relative = r.hasFrom(&cursor);
        if (relative) {
            const from = try r.originColour(&cursor) orelse return null;
            var there = intoSpace(&from, .srgb);
            for (there.c[0..3]) |*c| c.* *= 255;
            channels.fromOrigin(&there, .{ "r", "g", "b" });
        }
        const args = try r.arguments(&cursor, 3, !relative, if (relative) &channels else null, null) orelse return null;
        if (args.count != 3) return null;
        if (args.legacy) {
            const kind = args.items[0].kind;
            for (args.items[0..3]) |item| if (item.kind != kind) return null;
        }
        var colour = Colour{ .legacy = !relative };
        for (args.items[0..3], 0..) |item, i| switch (item.kind) {
            .number => colour.c[i] = if (relative) item.value / 255 else clamp01(item.value / 255),
            .percentage => colour.c[i] = if (relative) item.value / 100 else clamp01(item.value / 100),
            .none => {
                colour.none |= @as(u8, 1) << @intCast(i);
                colour.legacy = false;
            },
            .angle => return null,
        };
        if (!setAlpha(&colour, args.alpha, if (relative) channels.alpha() else opaque_alpha)) return null;
        if (colour.none & Colour.alpha_none != 0) colour.legacy = false;
        return colour;
    }

    /// `hsl()`, `hsla()` (whose legacy syntax takes percentages) and
    /// `hwb()`: sRGB, as CSS Color 4 has them, kept in their own
    /// components - which a relative colour or `color-mix()` in the same
    /// space starts from - and written as `rgb()`; with a `none` written
    /// as themselves. A relative one is sRGB as `color()` writes it, or
    /// itself with a `none`.
    noinline fn polar(r: *Reader, index: u32, space: Space) Error!?Colour {
        const whiteness = space == .hwb;
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        var channels = Channels{ .names = if (whiteness) &.{ "h", "w", "b", "alpha" } else &.{ "h", "s", "l", "alpha" } };
        const relative = r.hasFrom(&cursor);
        if (relative) {
            const from = try r.originColour(&cursor) orelse return null;
            const there = intoSpace(&from, space);
            channels.fromOrigin(&there, if (whiteness) .{ "h", "w", "b" } else .{ "h", "s", "l" });
        }
        const args = try r.arguments(&cursor, 3, !whiteness and !relative, if (relative) &channels else null, 0) orelse return null;
        if (args.count != 3) return null;
        var colour = Colour{ .space = space };
        colour.c[0] = switch (args.items[0].kind) {
            .number, .angle => normalizeHue(args.items[0].value),
            .none => none: {
                colour.none |= 1;
                break :none 0;
            },
            .percentage => return null,
        };
        for (args.items[1..3], 1..) |item, i| {
            colour.c[i] = switch (item.kind) {
                .percentage => item.value,
                .number => if (args.legacy) return null else item.value,
                .none => none: {
                    colour.none |= @as(u8, 1) << @intCast(i);
                    break :none 0;
                },
                .angle => return null,
            };
        }
        // hsl()'s saturation below 0 and lightness outside 0 to 100 are
        // clamped; hwb()'s whiteness and blackness are not (a sum of 100
        // or more is a grey).
        if (!relative and !whiteness) {
            colour.c[1] = @max(colour.c[1], 0);
            colour.c[2] = std.math.clamp(colour.c[2], 0, 100);
        }
        if (!setAlpha(&colour, args.alpha, if (relative) channels.alpha() else opaque_alpha)) return null;
        if (colour.none != 0) return colour;
        if (!relative) {
            colour.legacy = true;
            return colour;
        }
        const rgb = componentsIn(&colour, .srgb);
        colour.space = .srgb;
        colour.c = .{ rgb[0], rgb[1], rgb[2], 0 };
        return colour;
    }

    /// `lab()`, `lch()`, `oklab()` and `oklch()`: lightness clamped to
    /// its range, chroma to 0 and up, the hue brought into a turn; a
    /// percentage is of the range the space gives it.
    noinline fn labLike(r: *Reader, index: u32, space: Space) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        const polar_space = space == .lch or space == .oklch;
        var channels = Channels{ .names = if (polar_space) &.{ "l", "c", "h", "alpha" } else &.{ "l", "a", "b", "alpha" } };
        const relative = r.hasFrom(&cursor);
        if (relative) {
            const from = try r.originColour(&cursor) orelse return null;
            const there = intoSpace(&from, space);
            channels.fromOrigin(&there, if (polar_space) .{ "l", "c", "h" } else .{ "l", "a", "b" });
        }
        const args = try r.arguments(&cursor, 3, false, if (relative) &channels else null, if (polar_space) 2 else null) orelse return null;
        if (args.count != 3) return null;
        const ok = space == .oklab or space == .oklch;
        const lightness_max: f64 = if (ok) 1 else 100;
        const ab_percent: f64 = if (ok) 0.004 else 1.25;
        const chroma_percent: f64 = if (ok) 0.004 else 1.5;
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
                    .number => if (polar_space) @max(item.value, 0) else item.value,
                    .percentage => if (polar_space) @max(item.value * chroma_percent, 0) else item.value * ab_percent,
                    else => return null,
                },
                else => if (polar_space) switch (item.kind) {
                    .number, .angle => normalizeHue(item.value),
                    else => return null,
                } else switch (item.kind) {
                    .number => item.value,
                    .percentage => item.value * ab_percent,
                    else => return null,
                },
            };
        }
        if (!setAlpha(&colour, args.alpha, if (relative) channels.alpha() else opaque_alpha)) return null;
        return colour;
    }

    /// `color()`: one of the spaces it names and three components, or a
    /// space of `@color-profile`'s (`--name`) and one to four; a
    /// percentage is of 1. Values outside the gamut are kept.
    noinline fn colorFunction(r: *Reader, index: u32) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        const relative = r.hasFrom(&cursor);
        var from: Colour = .{};
        if (relative) from = try r.originColour(&cursor) orelse return null;
        cursor.skipWhitespace();
        if (cursor.kind() != .ident) return null;
        const name_text = cursor.value().value;
        const name = r.values.string(name_text);
        cursor.skip();
        var colour = Colour{};
        // A space of `@color-profile`'s not: Chrome 159 reads none
        // (1.44).
        if (syntax.isCustomName(name)) return null;
        colour.space = predefined.get(name) orelse return null;
        const xyz = colour.space == .xyz_d50 or colour.space == .xyz_d65;
        var channels = Channels{ .names = if (xyz) &.{ "x", "y", "z", "alpha" } else &.{ "r", "g", "b", "alpha" } };
        if (relative) {
            const there = intoSpace(&from, colour.space);
            channels.fromOrigin(&there, if (xyz) .{ "x", "y", "z" } else .{ "r", "g", "b" });
        }
        const args = try r.arguments(&cursor, 4, false, if (relative) &channels else null, null) orelse return null;
        if (colour.space == .custom) {
            colour.count = @intCast(args.count);
        } else if (args.count != 3) return null;
        for (args.items[0..args.count], 0..) |item, i| switch (item.kind) {
            .number => colour.c[i] = item.value,
            .percentage => colour.c[i] = item.value / 100,
            .none => colour.none |= @as(u8, 1) << @intCast(i),
            .angle => return null,
        };
        if (!setAlpha(&colour, args.alpha, if (relative) channels.alpha() else opaque_alpha)) return null;
        return colour;
    }

    /// CSS Color 5's `device-cmyk()`: four numbers or percentages clamped
    /// from 0 to 1; the legacy syntax numbers only, and no alpha.
    noinline fn deviceCmyk(r: *Reader, index: u32) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        const args = try r.arguments(&cursor, 4, true, null, null) orelse return null;
        if (args.count != 4) return null;
        if (args.legacy and args.alpha != null) return null;
        var colour = Colour{ .space = .device_cmyk };
        for (args.items[0..4], 0..) |item, i| switch (item.kind) {
            .number => colour.c[i] = clamp01(item.value),
            .percentage => colour.c[i] = if (args.legacy) return null else clamp01(item.value / 100),
            .none => colour.none |= @as(u8, 1) << @intCast(i),
            .angle => return null,
        };
        if (!setAlpha(&colour, args.alpha, opaque_alpha)) return null;
        return colour;
    }

    /// The colours of a function separated by commas, at most `out.len`;
    /// how many, or null when one is not a colour.
    fn colourList(r: *Reader, index: u32, out: []Colour) Error!?usize {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        var n: usize = 0;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done() or n == out.len) return null;
            out[n] = try r.read(cursor.at) orelse return null;
            n += 1;
            cursor.skip();
            cursor.skipWhitespace();
            if (cursor.done()) return n;
            if (cursor.kind() != .comma) return null;
            cursor.skip();
        }
    }

    /// `light-dark()`: two colours, the first for a light scheme. Both
    /// must be colours, whichever is used.
    noinline fn lightDark(r: *Reader, index: u32) Error!?Colour {
        var pair: [2]Colour = undefined;
        if (try r.colourList(index, &pair) != 2) return null;
        const known = r.context orelse return r.placeholder();
        return if (known.dark) pair[1] else pair[0];
    }

    /// `contrast-color()`: white or black, whichever stands out more
    /// from the colour (WCAG 2.1's contrast).
    noinline fn contrastColor(r: *Reader, index: u32) Error!?Colour {
        var one: [1]Colour = undefined;
        if (try r.colourList(index, &one) != 1) return null;
        const rgb = toSrgb(&one[0]);
        var luminance: f64 = 0;
        for (rgb, [3]f64{ 0.2126, 0.7152, 0.0722 }) |c, weight| luminance += weight * srgbToLinear(c);
        const with_white = 1.05 / (luminance + 0.05);
        const with_black = (luminance + 0.05) / 0.05;
        return fromRgb24(if (with_white >= with_black) 0xFFFFFF else 0x000000, 1);
    }

    /// CSS Color 5's `alpha()`: a colour with another alpha.
    noinline fn alphaFunction(r: *Reader, index: u32) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        if (!r.hasFrom(&cursor)) return null;
        var colour = try r.originColour(&cursor) orelse return null;
        var channels = Channels{ .names = &.{"alpha"} };
        channels.set("alpha", colour.alpha, colour.none & Colour.alpha_none != 0);
        cursor.skipWhitespace();
        if (!isSlash(&cursor)) return null;
        cursor.skip();
        const alpha = try r.component(&cursor, &channels, false) orelse return null;
        cursor.skipWhitespace();
        if (!cursor.done()) return null;
        colour.none &= ~Colour.alpha_none;
        if (!setAlpha(&colour, alpha, opaque_alpha)) return null;
        // A colour written the legacy way comes out sRGB as `color()`
        // writes it.
        if (colour.legacy) {
            const rgb = componentsIn(&colour, .srgb);
            colour.c = .{ rgb[0], rgb[1], rgb[2], 0 };
            colour.space = .srgb;
            colour.legacy = false;
        }
        return colour;
    }

    /// `color-mix()`: colours mixed in a space, each its share.
    noinline fn colorMix(r: *Reader, index: u32) Error!?Colour {
        var cursor = syntax.Cursor.of(r.values, syntax.inside(r.values, index));
        const method = readMethod(r.values, &cursor) orelse return null;
        const base = r.mixing.len;
        defer r.mixing.len = base;
        defer r.shares.len = base;
        var n: usize = 0;
        while (true) {
            cursor.skipWhitespace();
            if (cursor.done() or n == max_mixed) return null;
            var colour: ?Colour = null;
            var share: ?f64 = null;
            var parts: usize = 0;
            while (!cursor.done() and cursor.kind() != .comma and parts < 2) : (parts += 1) {
                const kind = cursor.kind();
                const is_percentage = kind == .percentage or
                    (kind == .function and calc.isMathFunction(r.values.string(cursor.value().value)));
                if (is_percentage and share == null) {
                    share = try r.percentage(&cursor) orelse return null;
                } else if (colour == null) {
                    colour = try r.read(cursor.at) orelse return null;
                    cursor.skip();
                } else return null;
                cursor.skipWhitespace();
            }
            if (!r.mixing.append(r.memory, colour orelse return null)) return error.OutOfMemory;
            if (!r.shares.append(r.memory, share)) return error.OutOfMemory;
            n += 1;
            if (cursor.done()) break;
            if (cursor.kind() != .comma) return null;
            cursor.skip();
        }
        return mix(r.mixing.items()[base..], r.shares.items()[base..], method);
    }

    /// The most colours a `color-mix()` mixes.
    const max_mixed = 16;

    /// A percentage from 0 to 100, or a math function of one.
    noinline fn percentage(r: *Reader, cursor: *syntax.Cursor) Error!?f64 {
        const value = cursor.value();
        if (value.kind == .percentage) {
            if (value.number < 0 or value.number > 100) return null;
            cursor.skip();
            return value.number;
        }
        const parsed = try calc.parse(&r.tree, r.memory, r.values, cursor.at, .{ .want = values_module.Want.percentage }) orelse return null;
        cursor.skip();
        var known = calc.Known{};
        if (r.context) |context| known.environment = context.environment;
        const root = calc.simplify(&r.tree, parsed.root, &r.tree, r.memory, known) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            error.Complex => return null,
        };
        const result = calc.numeric(&r.tree, root) orelse {
            r.later = true;
            return 50;
        };
        return std.math.clamp(if (std.math.isNan(result.number)) 0 else result.number, 0, 100);
    }
};

/// `in <space> [<hue-method> hue]?` and its comma, if the arguments start
/// so; oklab where they do not.
pub const Method = struct { space: Space = .oklab, hue: HueMethod = .shorter, given: bool = false, hue_given: bool = false };

pub fn readMethod(values: *const syntax.Values, cursor: *syntax.Cursor) ?Method {
    cursor.skipWhitespace();
    if (cursor.kind() != .ident or !eql(values.string(cursor.value().value), "in")) return .{};
    cursor.skip();
    cursor.skipWhitespace();
    if (cursor.kind() != .ident) return null;
    const name = values.string(cursor.value().value);
    var method = Method{ .given = true };
    method.space = interpolation_spaces.get(name) orelse return null;
    cursor.skip();
    cursor.skipWhitespace();
    const polar_space = method.space == .hsl or method.space == .hwb or method.space == .lch or method.space == .oklch;
    if (cursor.kind() == .ident and polar_space) {
        const word = values.string(cursor.value().value);
        method.hue = std.meta.stringToEnum(HueMethod, word) orelse lower: {
            var buffer: [16]u8 = undefined;
            if (word.len > buffer.len) return null;
            break :lower std.meta.stringToEnum(HueMethod, std.ascii.lowerString(&buffer, word)) orelse return null;
        };
        method.hue_given = true;
        cursor.skip();
        cursor.skipWhitespace();
        if (cursor.kind() != .ident or !eql(values.string(cursor.value().value), "hue")) return null;
        cursor.skip();
        cursor.skipWhitespace();
    }
    if (cursor.kind() != .comma) return null;
    cursor.skip();
    return method;
}

/// The spaces `color-mix()` mixes in.
const interpolation_spaces = std.StaticStringMapWithEql(Space, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "srgb", .srgb },                           .{ "srgb-linear", .srgb_linear }, .{ "display-p3", .display_p3 },
    .{ "display-p3-linear", .display_p3_linear }, .{ "a98-rgb", .a98_rgb },         .{ "prophoto-rgb", .prophoto_rgb },
    .{ "rec2020", .rec2020 },                     .{ "lab", .lab },                 .{ "oklab", .oklab },
    .{ "xyz", .xyz_d65 },                         .{ "xyz-d50", .xyz_d50 },         .{ "xyz-d65", .xyz_d65 },
    .{ "hsl", .hsl },                             .{ "hwb", .hwb },                 .{ "lch", .lch },
    .{ "oklch", .oklch },
});

fn isSlash(cursor: *const syntax.Cursor) bool {
    return cursor.kind() == .delim and cursor.values.text[cursor.value().from] == '/';
}

/// The alpha given, from 0 to 1; `none` 0 and marked; not given, `base`
/// (a relative colour's origin's, which may be `none`).
fn setAlpha(colour: *Colour, alpha: ?Component, base: Component) bool {
    const given = alpha orelse base;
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

/// A colour's components in another space (hue NaN where it has none),
/// its `none`s as 0. sRGB, `hsl()` and `hwb()` go into each other
/// directly, not through XYZ, which would leave a grey a hair of colour.
pub fn componentsIn(colour: *const Colour, space: Space) Vec {
    var plain = colour.*;
    for (0..4) |i| if (plain.none & bit(i) != 0) {
        plain.c[i] = 0;
    };
    if (colour.space == space and colour.space != .custom) return .{ plain.c[0], plain.c[1], plain.c[2] };
    const rgb = directSrgb(&plain);
    return switch (space) {
        .srgb => rgb orelse fromXyz(.srgb, toXyz(&plain)),
        .hsl => rgbToHsl(rgb orelse fromXyz(.srgb, toXyz(&plain))),
        .hwb => rgbToHwb(rgb orelse fromXyz(.srgb, toXyz(&plain))),
        else => fromXyz(space, toXyz(&plain)),
    };
}

/// The red, green and blue of a colour that is sRGB already - in sRGB,
/// `hsl()` or `hwb()` -; null for the others.
fn directSrgb(colour: *const Colour) ?Vec {
    return switch (colour.space) {
        .srgb => .{ colour.c[0], colour.c[1], colour.c[2] },
        .hsl => hslToRgb(colour.c[0], colour.c[1], colour.c[2]),
        .hwb => hwbToRgb(colour.c[0], colour.c[1], colour.c[2]),
        else => null,
    };
}

/// How near a grey a colour in `hsl()` or `hwb()` may be and count as
/// one, its hue doing nothing: a saturation of 0.001% at most, a
/// whiteness and blackness of 99.999% at least together - the margins
/// web-platform-tests hold browsers to -, and a millionth more for the
/// rounding of a conversion.
const grey_margin = 0.001 + 0.000001;

/// sRGB's hue in degrees (CSS Color 4's), NaN for a grey.
fn hueOf(rgb: Vec) f64 {
    const max = @max(rgb[0], @max(rgb[1], rgb[2]));
    const min = @min(rgb[0], @min(rgb[1], rgb[2]));
    const d = max - min;
    if (d == 0) return std.math.nan(f64);
    var h: f64 = undefined;
    if (max == rgb[0]) {
        h = (rgb[1] - rgb[2]) / d + @as(f64, if (rgb[1] < rgb[2]) 6 else 0);
    } else if (max == rgb[1]) {
        h = (rgb[2] - rgb[0]) / d + 2;
    } else h = (rgb[0] - rgb[1]) / d + 4;
    h *= 60;
    return if (h >= 360) h - 360 else h;
}

/// sRGB into `hsl()`'s hue, saturation and lightness (CSS Color 4's
/// rgbToHsl); the hue NaN for a grey. A colour far out of sRGB's gamut,
/// whose saturation comes out below 0, has its hue turned half round
/// instead.
pub fn rgbToHsl(rgb: Vec) Vec {
    const max = @max(rgb[0], @max(rgb[1], rgb[2]));
    const min = @min(rgb[0], @min(rgb[1], rgb[2]));
    var h = hueOf(rgb);
    var s: f64 = 0;
    const l = (min + max) / 2;
    if (!std.math.isNan(h)) s = if (l == 0 or l == 1) 0 else (max - l) / @min(l, 1 - l);
    if (s < 0) {
        h += 180;
        s = @abs(s);
    }
    if (h >= 360) h -= 360;
    return .{ h, s * 100, l * 100 };
}

/// sRGB into `hwb()`'s hue, whiteness and blackness: the hue as it is,
/// so that a colour outside sRGB's gamut comes back from `hwbToRgb`.
pub fn rgbToHwb(rgb: Vec) Vec {
    const white = @min(rgb[0], @min(rgb[1], rgb[2]));
    const black = 1 - @max(rgb[0], @max(rgb[1], rgb[2]));
    return .{ hueOf(rgb), white * 100, black * 100 };
}

// --- mixing (CSS Color 4 §12, CSS Color 5 §2) --------------------------------------

/// What a component is, for carrying a `none` from one space into
/// another (CSS Color 4's "analogous components").
const Analogue = enum { red, green, blue, lightness, colourfulness, hue, opponent_a, opponent_b, whiteness, blackness, other };

fn analogues(space: Space) [3]Analogue {
    return switch (space) {
        .srgb, .srgb_linear, .display_p3, .display_p3_linear, .a98_rgb, .prophoto_rgb, .rec2020 => .{ .red, .green, .blue },
        .xyz_d50, .xyz_d65 => .{ .red, .green, .blue },
        .lab, .oklab => .{ .lightness, .opponent_a, .opponent_b },
        .lch, .oklch => .{ .lightness, .colourfulness, .hue },
        .hsl => .{ .hue, .colourfulness, .lightness },
        .hwb => .{ .hue, .whiteness, .blackness },
        .device_cmyk, .custom => .{ .other, .other, .other },
    };
}

/// The bits of the components of `space` that are of `kinds`.
fn bitsOf(space: Space, kinds: []const Analogue) u8 {
    var bits: u8 = 0;
    for (analogues(space), 0..) |kind, i| {
        if (std.mem.indexOfScalar(Analogue, kinds, kind) != null) bits |= bit(i);
    }
    return bits;
}

/// The components of `space` that are missing when `colour`, missing
/// some, is brought into it (CSS Color 4 §12.2): each analogous to one
/// missing; all of them where all of the colour's are; and two missing
/// together that stand for two others (`pairs`).
fn carried(colour: *const Colour, space: Space) u8 {
    const all: u8 = @intCast((@as(u16, 1) << @intCast(colour.components())) - 1);
    const missing = colour.none & all;
    if (missing == 0) return 0;
    if (missing == all) return 0b111;
    const from = analogues(colour.space);
    var out: u8 = 0;
    for (from, 0..) |kind, i| {
        if (missing & bit(i) == 0) continue;
        switch (kind) {
            .other, .whiteness, .blackness => {},
            else => out |= bitsOf(space, &.{kind}),
        }
    }
    for (pairs) |pair| {
        const here = pairOf(colour.space, &pair[0]);
        if (here != 0 and missing & here == here) out |= pairOf(space, &pair[1]);
    }
    return out;
}

/// Two components missing together that stand for two others missing
/// together, either way.
const pairs = [_][2][2]Analogue{
    .{ .{ .whiteness, .blackness }, .{ .lightness, .colourfulness } },
    .{ .{ .lightness, .colourfulness }, .{ .whiteness, .blackness } },
    .{ .{ .opponent_a, .opponent_b }, .{ .colourfulness, .hue } },
    .{ .{ .colourfulness, .hue }, .{ .opponent_a, .opponent_b } },
};

/// The bits of `space`'s two components of `kinds`; none unless it has
/// both.
fn pairOf(space: Space, kinds: []const Analogue) u8 {
    const bits = bitsOf(space, kinds);
    return if (@popCount(bits) == 2) bits else 0;
}

fn isPolar(space: Space) bool {
    return space == .hsl or space == .hwb or space == .lch or space == .oklch;
}

fn hueIndex(space: Space) usize {
    return if (space == .hsl or space == .hwb) 0 else 2;
}

/// Whether a colour in a polar space is a grey, its hue doing nothing
/// (CSS Color 4's powerless hue, with the sample code's margins for LCH
/// and OKLCH and `grey_margin` for HSL and HWB).
fn achromatic(colour: *const Colour) bool {
    const c = colour.c;
    return switch (colour.space) {
        .hsl => c[1] <= grey_margin or std.math.isNan(c[0]),
        .hwb => c[1] + c[2] >= 100 - grey_margin or std.math.isNan(c[0]),
        .lch => c[1] <= 0.0015 or std.math.isNan(c[2]),
        .oklch => c[1] <= 0.000004 or std.math.isNan(c[2]),
        else => false,
    };
}

/// A colour brought into another space, as a relative colour and
/// `color-mix()` do: its components there, the missing ones carried over
/// (`carried`); a grey - there or where it was - has its hue missing and
/// no saturation or chroma. In its own space it is as it is.
fn intoSpace(colour: *const Colour, space: Space) Colour {
    var out = Colour{ .space = space, .alpha = colour.alpha, .none = colour.none & Colour.alpha_none };
    const there = componentsIn(colour, space);
    out.c = .{ there[0], there[1], there[2], 0 };
    if (colour.space == space) {
        out.none = colour.none;
        return out;
    }
    out.none |= carried(colour, space);
    if (isPolar(space)) {
        const h = hueIndex(space);
        if (achromatic(&out) or achromatic(colour)) {
            out.none |= bit(h);
            if (space != .hwb) out.c[1] = 0;
        }
        if (std.math.isNan(out.c[h])) out.c[h] = 0;
    }
    for (0..3) |i| if (out.none & bit(i) != 0) {
        out.c[i] = 0;
    };
    return out;
}

/// Two colours in the same space mixed, `t` of the way to the second.
fn interpolate(one: Colour, two: Colour, t: f64, hue: HueMethod) Colour {
    var a = one;
    var b = two;
    const space = a.space;
    // A missing component takes the other's value.
    for (0..3) |i| {
        const mask = bit(i);
        if (a.none & mask != 0 and b.none & mask == 0) a.c[i] = b.c[i];
        if (b.none & mask != 0 and a.none & mask == 0) b.c[i] = a.c[i];
    }
    if (a.none & Colour.alpha_none != 0 and b.none & Colour.alpha_none == 0) a.alpha = b.alpha;
    if (b.none & Colour.alpha_none != 0 and a.none & Colour.alpha_none == 0) b.alpha = a.alpha;
    var out = Colour{ .space = space, .none = a.none & b.none };
    out.alpha = a.alpha + (b.alpha - a.alpha) * t;
    // An alpha missing in both is not multiplied in.
    const premultiplied = out.none & Colour.alpha_none == 0;
    const h: ?usize = if (isPolar(space)) hueIndex(space) else null;
    for (0..3) |i| {
        if (h != null and h.? == i) {
            var x = a.c[i];
            var y = b.c[i];
            switch (hue) {
                .shorter => {
                    if (y - x > 180) x += 360 else if (y - x < -180) y += 360;
                },
                .longer => {
                    if (0 < y - x and y - x < 180) x += 360 else if (-180 < y - x and y - x <= 0) y += 360;
                },
                .increasing => if (y < x) {
                    y += 360;
                },
                .decreasing => if (x < y) {
                    x += 360;
                },
            }
            out.c[i] = normalizeHue(x + (y - x) * t);
        } else if (premultiplied) {
            const x = a.c[i] * a.alpha;
            const y = b.c[i] * b.alpha;
            const mixed = x + (y - x) * t;
            out.c[i] = if (out.alpha != 0) mixed / out.alpha else mixed;
        } else {
            out.c[i] = a.c[i] + (b.c[i] - a.c[i]) * t;
        }
    }
    return out;
}

/// The colours mixed in the method's space, each its share (CSS Color
/// 5's normalization: missing shares split what is left, shares above
/// 100% scaled down, below it the alpha lowered).
pub noinline fn mix(colours: []const Colour, shares: []const ?f64, method: Method) Colour {
    var given: f64 = 0;
    var missing: usize = 0;
    for (shares) |share| {
        if (share) |p| given += p else missing += 1;
    }
    var weights: [16]f64 = undefined;
    const rest = if (missing > 0) @max(100 - given, 0) / @as(f64, @floatFromInt(missing)) else 0;
    var sum: f64 = 0;
    for (shares, 0..) |share, i| {
        weights[i] = share orelse rest;
        sum += weights[i];
    }
    const multiplier = if (sum < 100) @max(sum, 0) / 100 else 1;
    var result = intoSpace(&colours[0], method.space);
    var so_far = weights[0];
    for (colours[1..], 1..) |colour, i| {
        const w = weights[i];
        // Two shares of nothing are mixed half and half.
        const t = if (so_far + w > 0) w / (so_far + w) else 0.5;
        result = interpolate(result, intoSpace(&colour, method.space), t, method.hue);
        so_far += w;
    }
    result.alpha *= multiplier;
    // hsl and hwb come out as sRGB, unless a component is missing.
    if ((result.space == .hsl or result.space == .hwb) and result.none == 0) {
        const rgb = componentsIn(&result, .srgb);
        result.c = .{ rgb[0], rgb[1], rgb[2], 0 };
        result.space = .srgb;
    }
    return result;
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

/// Rec. 2020 as CSS Color 4 now has it: BT.1886's display, a power of
/// 2.4, not the camera's curve.
fn rec2020ToLinear(value: f64) f64 {
    return signedPow(value, 2.4);
}

fn linearToRec2020(value: f64) f64 {
    return signedPow(value, 1.0 / 2.4);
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
    if (w + b >= 100) {
        const gray = w / (w + b);
        return .{ gray, gray, gray };
    }
    // Worked out in percent, which keeps whole percentages exact
    // (`hwb(120 30% 50%)`'s green is 0.5, not a hair under it).
    var rgb = hslToRgb(h, 100, 50);
    for (&rgb) |*c| c.* = (c.* * (100 - w - b) + w) / 100;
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
        .hsl => mul(srgb_to_xyz, each(hslToRgb(c[0], c[1], c[2]), srgbToLinear)),
        .hwb => mul(srgb_to_xyz, each(hwbToRgb(c[0], c[1], c[2]), srgbToLinear)),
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
        .display_p3_linear => mul(xyz_to_p3, xyz),
        .a98_rgb => each(mul(xyz_to_a98, xyz), linearToA98),
        .prophoto_rgb => each(mul(xyz_to_prophoto, mul(d65_to_d50, xyz)), linearToProphoto),
        .rec2020 => each(mul(xyz_to_rec2020, xyz), linearToRec2020),
        .xyz_d65 => xyz,
        .xyz_d50 => mul(d65_to_d50, xyz),
        .lab => xyzToLab(mul(d65_to_d50, xyz)),
        .lch => labToLch(xyzToLab(mul(d65_to_d50, xyz))),
        .oklab => xyzToOklab(xyz),
        .oklch => labToLch(xyzToOklab(xyz)),
        .hsl => rgbToHsl(each(mul(xyz_to_srgb, xyz), linearToSrgb)),
        .hwb => rgbToHwb(each(mul(xyz_to_srgb, xyz), linearToSrgb)),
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
    const rgb = directSrgb(colour) orelse fromXyz(.srgb, xyz);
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
const test_memory = memory_module.test_memory;

fn expectArgb(text: []const u8, argb: u32) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    const parsed = (try parse(test_memory, &values, 0, &.{})) orelse return error.TestUnexpectedResult;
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
    try expectArgb("Canvas", 0xFFFFFFFF);
}

test "a colour past sRGB's gamut is mapped, not clipped" {
    var values = try syntax.read(test_memory, "color(display-p3 0 1 0)", .{});
    defer values.deinit(test_memory);
    const p3_green = ((try parse(test_memory, &values, 0, null)) orelse return error.TestUnexpectedResult).colour;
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
    try testing.expectEqual(Parsed.later, (try parse(test_memory, &values, 0, null)).?);
    const dark = Context{ .dark = true };
    try testing.expectEqual(@as(u32, 0xFFFF0000), toArgb(&(try parse(test_memory, &values, 0, &dark)).?.colour));
    const current = Context{ .current = fromRgb24(0x123456, 1) };
    try testing.expectEqual(@as(u32, 0xFF123456), toArgb(&(try parse(test_memory, &values, 6, &current)).?.colour));
}

test "what currentcolor is to a colour (1.29): itself, light-dark()'s branch for the scheme, or within color-mix(), a relative colour, contrast-color() and alpha() at any depth" {
    var values = try syntax.read(test_memory,
        \\currentColor red light-dark(currentcolor, red) light-dark(red, currentcolor)
        \\ color-mix(in srgb, red, color-mix(in srgb, currentcolor 10%, blue)) rgb(from currentcolor b g r)
        \\ color-mix(in srgb, light-dark(red, currentcolor), blue) contrast-color(currentcolor)
        \\ light-dark(light-dark(currentcolor, red), blue) rgb(0 0 0)
    , .{});
    defer values.deinit(test_memory);
    const expected = [_][2]Current{
        .{ .itself, .itself }, .{ .none, .none },     .{ .itself, .none }, .{ .none, .itself },
        .{ .within, .within }, .{ .within, .within }, .{ .none, .within }, .{ .within, .within },
        .{ .itself, .none },   .{ .none, .none },
    };
    var cursor = syntax.Cursor.of(&values, values.all());
    for (expected) |pair| {
        cursor.skipWhitespace();
        try testing.expectEqual(pair[0], currentIn(&values, cursor.at, false));
        try testing.expectEqual(pair[1], currentIn(&values, cursor.at, true));
        cursor.skip();
    }
    cursor.skipWhitespace();
    try testing.expect(cursor.done());
}

test "a colour on its own, as ParseColour reads it" {
    try testing.expectEqual(@as(?u32, 0xFFFF0000), try parseText(test_memory, " red "));
    try testing.expectEqual(@as(?u32, 0x80336699), try parseText(test_memory, "#33669980"));
    try testing.expectEqual(@as(?u32, 0xFF008000), try parseText(test_memory, "rgb(0 128 0)"));
    try testing.expectEqual(@as(?u32, 0xFF000000), try parseText(test_memory, "currentcolor"));
    try testing.expectEqual(@as(?u32, 0xFFFFFFFF), try parseText(test_memory, "Canvas"));
    try testing.expectEqual(@as(?u32, 0xFF000000), try parseText(test_memory, "light-dark(black, white)"));
    try testing.expectEqual(@as(?u32, null), try parseText(test_memory, "red blue"));
    try testing.expectEqual(@as(?u32, null), try parseText(test_memory, "nonsense"));
    try testing.expectEqual(@as(?u32, null), try parseText(test_memory, ""));
}
