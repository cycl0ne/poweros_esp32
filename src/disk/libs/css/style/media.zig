// SPDX-License-Identifier: MIT
//! Media queries (Media Queries 4, and what every browser has of Media
//! Queries 5): what `@media` and `@import` take after their names and
//! what a `media` attribute holds (`<link media>`, `<style media>`,
//! CSSA_Media), read into a list (`MediaList`), written back as CSSOM
//! writes a list's `mediaText`, and matched against what the caller
//! tells of the screen and the window on it (`Environment`).
//!
//! **A query that does not parse is `not all`**, which matches nothing;
//! the other queries of its list stay. A feature the module does not
//! know, a value a feature does not take, and whatever else stands in
//! parentheses and is no condition is `<general-enclosed>`: unknown.
//! Unknown is the third value of Media Queries 4's logic - `not` keeps
//! it unknown, `and` and `or` take it as the standard says - and a query
//! that comes to it does not match. It is written back as written.
//!
//! **Values are read as a declaration's are**: a math function
//! simplified as far as the sheet knows (`calc(1x + 2x)` is
//! `calc(3dppx)`), the rest when the query is matched. A length relative
//! to the font is relative to the initial font, whatever the sheet sets
//! (Media Queries 4 §1.3); the environment gives its size and, where the
//! caller knows them, its metrics.
//!
//! The features are Media Queries 4's: the viewport's `width`, `height`,
//! `aspect-ratio` and `orientation`, in the range syntax too;
//! `resolution`; `color`, `color-index`, `monochrome`, `grid` and
//! `scan`, which web-features does not list and the tests want known;
//! `hover`, `pointer` and their `any-` forms; `overflow-block`,
//! `overflow-inline`, `update` and `color-gamut`. With them the screen's
//! `device-width`, `device-height` and `device-aspect-ratio`, which the
//! standard deprecates and every browser still reads, and the
//! compatibility standard's `-webkit-device-pixel-ratio`. Of Media
//! Queries 5, what every browser has (web-features' Baseline, the plan's
//! §7): `scripting`, `dynamic-range`, `prefers-color-scheme`,
//! `prefers-reduced-motion`, `prefers-contrast`, `forced-colors` and
//! `display-mode`. Left out until every browser has them:
//! `@custom-media`, `inverted-colors`, `prefers-reduced-transparency`,
//! `prefers-reduced-data`, `video-dynamic-range`, `display-mode:
//! picture-in-picture`, and the tentative `display-state`, `resizable`
//! and `navigation-controls`. `-webkit-transform-3d` comes with 3D
//! transforms (the plan's row 16).
//!
//! **`@container`'s conditions** (CSS Conditional 5, row 13) are read
//! by the same parser (`parseContainer`): each condition of the list a
//! container's name, a query, or both; the query's features a
//! container's `width`, `height`, `inline-size`, `block-size`,
//! `aspect-ratio` and `orientation`, and `style()` with custom
//! properties. Every other feature is unknown, as `scroll-state()` is.
//! The cascade finds each condition's container and matches the query
//! against it (`evaluateContainer`).

const std = @import("std");
const memory_module = @import("memory.zig");
const grammar = @import("grammar.zig");
const Memory = memory_module.Memory;
const List = memory_module.List;
const input = @import("input.zig");
const syntax = @import("syntax.zig");
const calc = @import("calc.zig");
const values_module = @import("values.zig");
const serialize_module = @import("serialize.zig");
const Unit = values_module.Unit;
const Base = values_module.Base;
const Want = values_module.Want;
const Range = syntax.Range;
const Cursor = syntax.Cursor;
const Writer = std.Io.Writer;

pub const Error = error{OutOfMemory};
pub const WriteError = Writer.Error || error{OutOfMemory};

// --- the environment --------------------------------------------------------------

/// What a document is shown on: the media types `screen` and `print`
/// match it. Nothing prints yet (the plan's decision M).
pub const Medium = enum(u8) { screen, print };
pub const Scan = enum(u8) { interlace, progressive };
pub const Hover = enum(u8) { none, hover };
pub const Pointer = enum(u8) { none, coarse, fine };
pub const OverflowBlock = enum(u8) { none, scroll, paged };
pub const OverflowInline = enum(u8) { none, scroll };
pub const Update = enum(u8) { none, slow, fast };
pub const Scripting = enum(u8) { none, initial_only, enabled };
pub const ColorGamut = enum(u8) { srgb, p3, rec2020 };
pub const DynamicRange = enum(u8) { standard, high };
pub const ColorScheme = enum(u8) { light, dark };
pub const ReducedMotion = enum(u8) { no_preference, reduce };
pub const Contrast = enum(u8) { no_preference, more, less, custom };
pub const ForcedColors = enum(u8) { none, active };
pub const DisplayMode = enum(u8) { fullscreen, standalone, minimal_ui, browser };

/// What a query is matched against. The defaults are a plain desktop
/// screen: a window of 1024 by 768 CSS pixels that fills a screen as
/// big, a device pixel to the CSS pixel, eight bits a colour channel in
/// sRGB, a mouse, and no scripts.
pub const Environment = struct {
    medium: Medium = .screen,
    /// The viewport in CSS pixels: `width`, `height`, `aspect-ratio`,
    /// `orientation`, and what the viewport's units are in a query.
    width: f64 = 1024,
    height: f64 = 768,
    /// The whole screen in CSS pixels: `device-width`, `device-height`
    /// and `device-aspect-ratio`.
    device_width: f64 = 1024,
    device_height: f64 = 768,
    /// Device pixels to the CSS pixel: `resolution` in dppx, and
    /// `-webkit-device-pixel-ratio`.
    resolution: f64 = 1,
    /// Bits in each colour channel; 0 on a screen without colour.
    color: u32 = 8,
    /// Entries in the screen's colour lookup table; 0 without one.
    color_index: u32 = 0,
    /// Bits a pixel on a monochrome screen; 0 on any other.
    monochrome: u32 = 0,
    /// Character cells (a terminal) rather than pixels.
    grid: bool = false,
    /// How the screen is scanned; null for one that is not (every
    /// screen but a television's), which `scan` never matches.
    scan: ?Scan = null,
    hover: Hover = .hover,
    any_hover: Hover = .hover,
    pointer: Pointer = .fine,
    any_pointer: Pointer = .fine,
    overflow_block: OverflowBlock = .scroll,
    overflow_inline: OverflowInline = .scroll,
    update: Update = .fast,
    /// html.library runs no scripts.
    scripting: Scripting = .none,
    /// The widest gamut the screen shows about all of; null for one
    /// narrower than sRGB.
    color_gamut: ?ColorGamut = .srgb,
    dynamic_range: DynamicRange = .standard,
    /// The ground a page is drawn on: dark where text.datatype draws a
    /// dark page.
    color_scheme: ColorScheme = .light,
    /// `reduce` until css.library runs animations (the plan's row 15),
    /// then what the user set.
    reduced_motion: ReducedMotion = .reduce,
    contrast: Contrast = .no_preference,
    forced_colors: ForcedColors = .none,
    display_mode: DisplayMode = .browser,
    /// The initial font's size in CSS pixels: what `em` and `rem` are in
    /// a query; in a container's query, the container's font's.
    font_size: f64 = 16,
    /// A container's lines run down the page: its `inline-size` is its
    /// height (row 13).
    vertical: bool = false,
    /// The initial font's metrics in CSS pixels, where the caller knows
    /// them: an x's height (`ex`), a capital's (`cap`), the advance of a
    /// `0` (`ch`) and of `水` (`ic`), and a line's height (`lh`). Null
    /// for CSS Values 4's fallbacks: half the font's size for `ex` and
    /// `ch`, 0.7 of it for `cap` (as `calc.zig` takes it), the size for
    /// `ic`, 1.2 times it for `lh` (`line-height: normal`).
    ex: ?f64 = null,
    cap: ?f64 = null,
    ch: ?f64 = null,
    ic: ?f64 = null,
    lh: ?f64 = null,
};

// --- the list ---------------------------------------------------------------------

/// A media query list as read: its queries and what they hold, in rows
/// of the caller's memory.
pub const MediaList = struct {
    queries: List(Query) = .{},
    nodes: List(Node) = .{},
    /// The terms of each `and` and `or`, one after another.
    kids: List(u32) = .{},
    features: List(Feature) = .{},
    /// The names of media types not known, in lower case, and what is
    /// unknown, as written.
    text: List(u8) = .{},
    /// The values' math functions.
    calcs: calc.Tree = .{},

    pub fn deinit(list: *MediaList, memory: Memory) void {
        list.queries.deinit(memory);
        list.nodes.deinit(memory);
        list.kids.deinit(memory);
        list.features.deinit(memory);
        list.text.deinit(memory);
        list.calcs.deinit(memory);
    }

    /// A list without a query - an empty `media` attribute, `@media {` -
    /// matches every medium.
    pub fn isEmpty(list: *const MediaList) bool {
        return list.queries.len == 0;
    }

    fn string(list: *const MediaList, span: Span) []const u8 {
        return list.text.items()[span.start..][0..span.len];
    }
};

const Span = struct { start: u32 = 0, len: u32 = 0 };

pub const Qualifier = enum(u8) { none, not, only };

/// A media type as a query names it. The ones Media Queries 4 deprecates
/// are read, and match nothing; so does any other name.
const MediaType = enum(u8) {
    all,
    screen,
    print,
    tty,
    tv,
    projection,
    handheld,
    braille,
    embossed,
    aural,
    speech,
    other,
};

const Query = struct {
    /// False for a query that did not parse: `not all`.
    valid: bool = false,
    qualifier: Qualifier = .none,
    /// Null for a query that is a condition alone.
    media_type: ?MediaType = null,
    /// An `other` type's name, in lower case, in the list's text.
    name: Span = .{},
    /// The condition, a node; null for none.
    condition: ?u32 = null,
};

const NodeKind = enum(u8) {
    /// `a and b and ...`: `count` terms in `kids` from `first` on.
    conjunction,
    /// `a or b or ...`, the same.
    disjunction,
    /// `not a`: the node `first`.
    negation,
    /// `( condition )`: the node `first`.
    nested,
    /// `( feature )`: the feature `first`.
    feature,
    /// `style( query )` of a container's query: the node `first`.
    style,
    /// A style feature: `name: value` - the name `span` in the list's
    /// text, the value `count` bytes from `first` -, or `name` alone
    /// where `count` is `no_value`.
    declaration,
    /// `<general-enclosed>` and whatever else is not known: `span` in
    /// the list's text, as written.
    unknown,
};

const Node = struct {
    kind: NodeKind,
    first: u32 = 0,
    count: u32 = 0,
    span: Span = .{},
};

/// A style feature's `count` for a name alone.
const no_value = std.math.maxInt(u32);

const Prefix = enum(u8) { none, min, max };
const Form = enum(u8) { boolean, plain, range };
const Op = enum(u8) { none, lt, le, eq, ge, gt };

/// A number or dimension as written, or a math function.
const Amount = struct {
    number: f64 = 0,
    /// The unit written; `.none` for a number.
    unit: Unit = .none,
    /// A math function's root in the list's `calcs`; null for a token.
    root: ?u32 = null,
};

const Value = union(enum) {
    amount: Amount,
    /// `a / b`; `b` null when written as one number.
    ratio: struct { a: Amount, b: ?Amount },
    keyword: Keyword,
};

const Feature = struct {
    name: Name,
    prefix: Prefix = .none,
    form: Form,
    /// The range syntax's comparisons: `value op name` before the name,
    /// `name op value` after it, `.none` where there is none. `name:
    /// value` keeps its value in `after`.
    before_op: Op = .none,
    after_op: Op = .none,
    before: Value = .{ .keyword = .none },
    after: Value = .{ .keyword = .none },
};

// --- the features -----------------------------------------------------------------

const Name = enum(u8) {
    width,
    height,
    aspect_ratio,
    orientation,
    resolution,
    device_width,
    device_height,
    device_aspect_ratio,
    webkit_device_pixel_ratio,
    color,
    color_index,
    monochrome,
    grid,
    scan,
    hover,
    any_hover,
    pointer,
    any_pointer,
    overflow_block,
    overflow_inline,
    update,
    scripting,
    color_gamut,
    dynamic_range,
    prefers_color_scheme,
    prefers_reduced_motion,
    prefers_contrast,
    forced_colors,
    display_mode,
    /// A container's alone (row 13).
    inline_size,
    block_size,
};

/// What a feature's values are. All but `keyword` and `mq_boolean` are
/// "range" features: they take `min-` and `max-` and the range syntax.
const Type = enum(u8) {
    length,
    /// `<ratio>`: one or two numbers, not negative.
    ratio,
    /// `<resolution>`, not negative.
    resolution,
    /// A number, not negative (`-webkit-device-pixel-ratio`).
    number,
    integer,
    /// `<mq-boolean>`: the integer 0 or 1 (`grid`).
    mq_boolean,
    keyword,
};

const Keyword = enum(u8) {
    portrait,
    landscape,
    interlace,
    progressive,
    none,
    hover,
    coarse,
    fine,
    scroll,
    paged,
    slow,
    fast,
    initial_only,
    enabled,
    srgb,
    p3,
    rec2020,
    standard,
    high,
    light,
    dark,
    no_preference,
    reduce,
    more,
    less,
    custom,
    active,
    fullscreen,
    standalone,
    minimal_ui,
    browser,
};

const Info = struct {
    text: []const u8,
    type: Type,
    keywords: []const Keyword = &.{},
};

fn info(name: Name) Info {
    return switch (name) {
        .width => .{ .text = "width", .type = .length },
        .height => .{ .text = "height", .type = .length },
        .aspect_ratio => .{ .text = "aspect-ratio", .type = .ratio },
        .orientation => .{ .text = "orientation", .type = .keyword, .keywords = &.{ .portrait, .landscape } },
        .resolution => .{ .text = "resolution", .type = .resolution },
        .device_width => .{ .text = "device-width", .type = .length },
        .device_height => .{ .text = "device-height", .type = .length },
        .device_aspect_ratio => .{ .text = "device-aspect-ratio", .type = .ratio },
        .webkit_device_pixel_ratio => .{ .text = "-webkit-device-pixel-ratio", .type = .number },
        .color => .{ .text = "color", .type = .integer },
        .color_index => .{ .text = "color-index", .type = .integer },
        .monochrome => .{ .text = "monochrome", .type = .integer },
        .grid => .{ .text = "grid", .type = .mq_boolean },
        .scan => .{ .text = "scan", .type = .keyword, .keywords = &.{ .interlace, .progressive } },
        .hover, .any_hover => .{ .text = if (name == .hover) "hover" else "any-hover", .type = .keyword, .keywords = &.{ .none, .hover } },
        .pointer, .any_pointer => .{ .text = if (name == .pointer) "pointer" else "any-pointer", .type = .keyword, .keywords = &.{ .none, .coarse, .fine } },
        .overflow_block => .{ .text = "overflow-block", .type = .keyword, .keywords = &.{ .none, .scroll, .paged } },
        .overflow_inline => .{ .text = "overflow-inline", .type = .keyword, .keywords = &.{ .none, .scroll } },
        .update => .{ .text = "update", .type = .keyword, .keywords = &.{ .none, .slow, .fast } },
        .scripting => .{ .text = "scripting", .type = .keyword, .keywords = &.{ .none, .initial_only, .enabled } },
        .color_gamut => .{ .text = "color-gamut", .type = .keyword, .keywords = &.{ .srgb, .p3, .rec2020 } },
        .dynamic_range => .{ .text = "dynamic-range", .type = .keyword, .keywords = &.{ .standard, .high } },
        .prefers_color_scheme => .{ .text = "prefers-color-scheme", .type = .keyword, .keywords = &.{ .light, .dark } },
        .prefers_reduced_motion => .{ .text = "prefers-reduced-motion", .type = .keyword, .keywords = &.{ .no_preference, .reduce } },
        .prefers_contrast => .{ .text = "prefers-contrast", .type = .keyword, .keywords = &.{ .no_preference, .more, .less, .custom } },
        .forced_colors => .{ .text = "forced-colors", .type = .keyword, .keywords = &.{ .none, .active } },
        .display_mode => .{ .text = "display-mode", .type = .keyword, .keywords = &.{ .fullscreen, .standalone, .minimal_ui, .browser } },
        .inline_size => .{ .text = "inline-size", .type = .length },
        .block_size => .{ .text = "block-size", .type = .length },
    };
}

/// Whether a feature is one of a container's: the media features a
/// container answers, and those it alone has.
fn ofContainer(name: Name) bool {
    return switch (name) {
        .width, .height, .inline_size, .block_size, .aspect_ratio, .orientation => true,
        else => false,
    };
}

fn isRange(name: Name) bool {
    return switch (info(name).type) {
        .keyword, .mq_boolean => false,
        else => true,
    };
}

fn keywordText(keyword: Keyword) []const u8 {
    return switch (keyword) {
        .initial_only => "initial-only",
        .no_preference => "no-preference",
        .minimal_ui => "minimal-ui",
        inline else => |tag| @tagName(tag),
    };
}

/// An environment's setting as the keyword a query names it by.
fn keywordOf(setting: anytype) Keyword {
    return switch (setting) {
        inline else => |tag| @field(Keyword, @tagName(tag)),
    };
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.ascii.eqlIgnoreCase(a, b);
}

/// A feature by the name a query gives it, in any case: with `min-` or
/// `max-` before it, or for `-webkit-device-pixel-ratio` after
/// `-webkit-`. Null for a name not known.
fn featureOf(text: []const u8, container: bool) ?Found {
    const found = anyFeatureOf(text) orelse return null;
    if (container) return if (ofContainer(found.name)) found else null;
    return if (found.name == .inline_size or found.name == .block_size) null else found;
}

const Found = struct { name: Name, prefix: Prefix };

fn anyFeatureOf(text: []const u8) ?Found {
    for (std.enums.values(Name)) |name| {
        if (eql(text, info(name).text)) return .{ .name = name, .prefix = .none };
    }
    const webkit = "-webkit-";
    const rest = if (text.len > webkit.len and eql(text[0..webkit.len], webkit)) text[webkit.len..] else text;
    if (rest.len < 4) return null;
    const prefix: Prefix = if (eql(rest[0..4], "min-")) .min else if (eql(rest[0..4], "max-")) .max else return null;
    if (rest.ptr != text.ptr) {
        if (!eql(rest[4..], "device-pixel-ratio")) return null;
        return .{ .name = .webkit_device_pixel_ratio, .prefix = prefix };
    }
    for (std.enums.values(Name)) |name| {
        if (name != .webkit_device_pixel_ratio and eql(rest[4..], info(name).text)) return .{ .name = name, .prefix = prefix };
    }
    return null;
}

// --- reading ----------------------------------------------------------------------

/// Reads a `<media-query-list>` from values: an `@media` rule's prelude,
/// what `@import` has after its address, layer and condition. White
/// space alone is the empty list.
pub fn parse(memory: Memory, values: *const syntax.Values, range: Range) Error!MediaList {
    var list = MediaList{};
    errdefer list.deinit(memory);
    var p = Parser{ .memory = memory, .values = values, .list = &list };
    var c = Cursor.of(values, range);
    c.skipWhitespace();
    if (c.done()) return list;
    // The queries, split at the commas on the top level.
    var start = range.start;
    var at = range.start;
    while (true) {
        if (at >= range.end or values.items()[at].kind == .comma) {
            try p.addQuery(.{ .start = start, .end = @min(at, range.end) });
            if (at >= range.end) break;
            start = at + 1;
        }
        at = values.items()[at].end;
    }
    return list;
}

/// Reads `@container`'s prelude (CSS Conditional 5): conditions between
/// commas, each a container's name (`Query.name`), a query, or both.
/// Null where one of them is neither: the rule is not read.
pub fn parseContainer(memory: Memory, values: *const syntax.Values, range: Range) Error!?MediaList {
    var list = MediaList{};
    errdefer list.deinit(memory);
    var p = Parser{ .memory = memory, .values = values, .list = &list, .container = true };
    var start = range.start;
    var at = range.start;
    while (true) {
        if (at >= range.end or values.items()[at].kind == .comma) {
            if (!try p.addContainer(.{ .start = start, .end = @min(at, range.end) })) {
                list.deinit(memory);
                return null;
            }
            if (at >= range.end) break;
            start = at + 1;
        }
        at = values.items()[at].end;
    }
    return list;
}

/// Reads a media attribute's text - `<link media>`, `<style media>`,
/// `<source media>`, CSSA_Media - as CSSOM reads a media query list.
pub fn parseText(memory: Memory, text: []const u8) Error!MediaList {
    const preprocessed = try input.fromText(memory, text);
    defer memory.free(u8, preprocessed);
    var values = try syntax.read(memory, preprocessed, .{});
    defer values.deinit(memory);
    return parse(memory, &values, values.all());
}

/// The width a `sizes` attribute gives a picture, in CSS pixels, read
/// as HTML's 4.8.4.3.11 reads it: of its entries split at the commas, the
/// first whose last value is a length that is not negative - a math
/// function too, worked out against the screen of `env` - and whose
/// media condition before it, where it has one, holds. Null where none
/// does: the caller takes the viewport's width (`100vw`). `auto`, which
/// stands for the width laid out, is passed over, as HTML has it where a
/// picture is not loaded lazily.
pub fn sourceSize(memory: Memory, text: []const u8, env: *const Environment) Error!?f64 {
    const preprocessed = try input.fromText(memory, text);
    defer memory.free(u8, preprocessed);
    var values = try syntax.read(memory, preprocessed, .{});
    defer values.deinit(memory);
    const all = values.all();
    var start = all.start;
    var at = all.start;
    while (true) {
        if (at >= all.end or values.items()[at].kind == .comma) {
            const entry = Range{ .start = start, .end = @min(at, all.end) };
            if (try entrySize(memory, &values, entry, env)) |size| return size;
            if (at >= all.end) break;
            start = at + 1;
        }
        at = values.items()[at].end;
    }
    return null;
}

/// One entry of `sizes`: its length where it is one and its condition
/// holds; null otherwise.
fn entrySize(memory: Memory, values: *const syntax.Values, entry: Range, env: *const Environment) Error!?f64 {
    // The last value that is not white space, and where it starts.
    var c = Cursor.of(values, entry);
    var last: ?u32 = null;
    while (!c.done()) : (c.skip()) {
        if (c.kind() != .whitespace) last = c.at;
    }
    const length_at = last orelse return null;
    var list = MediaList{};
    defer list.deinit(memory);
    var p = Parser{ .memory = memory, .values = values, .list = &list };
    const amount = try p.readAmount(length_at, .length) orelse return null;
    const before = Range{ .start = entry.start, .end = length_at };
    var rest = Cursor.of(values, before);
    rest.skipWhitespace();
    if (!rest.done()) {
        const q = try p.conditionQuery(before) orelse return null;
        if (!list.queries.append(memory, q)) return error.OutOfMemory;
    }
    const m = Matcher{ .list = &list, .env = env, .memory = memory, .units = unitsOf(env) };
    if (list.queries.len > 0 and try m.query(list.queries.items()[0]) != .yes) return null;
    const px = try m.number(amount, .length);
    if (std.math.isNan(px) or px < 0) return null;
    return px;
}

/// Nesting deeper than this is read as unknown, as calc.zig bounds its
/// own: a sheet does not mean it, and the stack is the caller's.
const max_depth = 32;
/// The most values a feature in parentheses is read from:
/// `(1 / 2 < aspect-ratio < 3 / 4)` is nine.
const max_items = 16;

const Parser = struct {
    memory: Memory,
    values: *const syntax.Values,
    list: *MediaList,
    depth: u32 = 0,
    /// `@container`'s conditions: a container's features, and `style()`.
    container: bool = false,
    /// Inside `style()`: features in parentheses are style features.
    in_style: bool = false,

    /// Where the list's rows stood, to go back to after a reading that
    /// failed.
    const Mark = struct { nodes: usize, kids: usize, features: usize, text: usize, calc_nodes: usize, calc_kids: usize };

    fn mark(p: *const Parser) Mark {
        const l = p.list;
        return .{ .nodes = l.nodes.len, .kids = l.kids.len, .features = l.features.len, .text = l.text.len, .calc_nodes = l.calcs.nodes.len, .calc_kids = l.calcs.kids.len };
    }

    fn reset(p: *Parser, saved: Mark) void {
        const l = p.list;
        l.nodes.len = saved.nodes;
        l.kids.len = saved.kids;
        l.features.len = saved.features;
        l.text.len = saved.text;
        l.calcs.nodes.len = saved.calc_nodes;
        l.calcs.kids.len = saved.calc_kids;
    }

    fn addQuery(p: *Parser, range: Range) Error!void {
        const saved = p.mark();
        const q = try p.readQuery(range) orelse blk: {
            p.reset(saved);
            break :blk Query{};
        };
        if (!p.list.queries.append(p.memory, q)) return error.OutOfMemory;
    }

    fn word(p: *const Parser, index: u32) []const u8 {
        return p.values.string(p.values.items()[index].value);
    }

    fn isWord(p: *const Parser, c: *const Cursor, text: []const u8) bool {
        return c.kind() == .ident and eql(p.word(c.at), text);
    }

    /// `<media-query>`: a condition, or a media type with `not` or
    /// `only` before it and `and` and a condition without `or` after it.
    fn readQuery(p: *Parser, range: Range) Error!?Query {
        var c = Cursor.of(p.values, range);
        c.skipWhitespace();
        if (c.kind() != .ident) return p.conditionQuery(range);
        var q = Query{ .valid = true };
        const first = p.word(c.at);
        if (eql(first, "not") or eql(first, "only")) {
            var after = c;
            after.skip();
            after.skipWhitespace();
            if (after.kind() != .ident) {
                // `not (a)` is a condition; `only` needs a type.
                if (eql(first, "only")) return null;
                return p.conditionQuery(range);
            }
            q.qualifier = if (eql(first, "not")) .not else .only;
            c = after;
        }
        const type_name = p.word(c.at);
        for ([_][]const u8{ "only", "not", "and", "or", "layer" }) |reserved| {
            if (eql(type_name, reserved)) return null;
        }
        q.media_type = .other;
        for (std.enums.values(MediaType)) |t| {
            if (t != .other and eql(type_name, @tagName(t))) q.media_type = t;
        }
        if (q.media_type == .other) {
            q.name = .{ .start = @intCast(p.list.text.len), .len = @intCast(type_name.len) };
            if (!p.list.text.reserve(p.memory, type_name.len)) return error.OutOfMemory;
            for (type_name, 0..) |ch, i| p.list.text.room[q.name.start + i] = std.ascii.toLower(ch);
            p.list.text.len += type_name.len;
        }
        c.skip();
        c.skipWhitespace();
        if (c.done()) return q;
        if (!p.isWord(&c, "and")) return null;
        c.skip();
        q.condition = try p.readCondition(c.rest(), false) orelse return null;
        return q;
    }

    fn conditionQuery(p: *Parser, range: Range) Error!?Query {
        const condition = try p.readCondition(range, true) orelse return null;
        return .{ .valid = true, .condition = condition };
    }

    /// `<media-condition>`, or `<media-condition-without-or>`: all of a
    /// range but the white space around it.
    fn readCondition(p: *Parser, range: Range, allow_or: bool) Error!?u32 {
        var c = Cursor.of(p.values, range);
        c.skipWhitespace();
        if (c.done()) return null;
        if (p.isWord(&c, "not")) {
            c.skip();
            c.skipWhitespace();
            if (c.done()) return null;
            const child = try p.readInParens(c.at) orelse return null;
            c.skip();
            c.skipWhitespace();
            if (!c.done()) return null;
            return try p.addNode(.{ .kind = .negation, .first = child });
        }
        const first = try p.readInParens(c.at) orelse return null;
        c.skip();
        c.skipWhitespace();
        if (c.done()) return first;
        // `and` or `or`, not the two mixed.
        var terms: List(u32) = .{};
        defer terms.deinit(p.memory);
        if (!terms.append(p.memory, first)) return error.OutOfMemory;
        var kind: ?NodeKind = null;
        while (!c.done()) {
            const joint: NodeKind = if (p.isWord(&c, "and"))
                .conjunction
            else if (allow_or and p.isWord(&c, "or"))
                .disjunction
            else
                return null;
            if (kind) |k| if (k != joint) return null;
            kind = joint;
            c.skip();
            c.skipWhitespace();
            if (c.done()) return null;
            const term = try p.readInParens(c.at) orelse return null;
            if (!terms.append(p.memory, term)) return error.OutOfMemory;
            c.skip();
            c.skipWhitespace();
        }
        const kids: u32 = @intCast(p.list.kids.len);
        if (!p.list.kids.appendSlice(p.memory, terms.items())) return error.OutOfMemory;
        return try p.addNode(.{ .kind = kind.?, .first = kids, .count = @intCast(terms.len) });
    }

    /// `<media-in-parens>`: the value at `index` - a condition or a
    /// feature in parentheses, or `<general-enclosed>`. Null for
    /// anything else.
    fn readInParens(p: *Parser, index: u32) Error!?u32 {
        switch (p.values.items()[index].kind) {
            .open_paren => {
                if (p.depth < max_depth) {
                    p.depth += 1;
                    defer p.depth -= 1;
                    const inner = syntax.inside(p.values, index);
                    const saved = p.mark();
                    if (try p.readCondition(inner, true)) |child| return try p.addNode(.{ .kind = .nested, .first = child });
                    p.reset(saved);
                    if (p.in_style) {
                        if (try p.readStyleFeature(inner)) |f| return f;
                    } else if (try p.readFeature(inner)) |f| return f;
                    p.reset(saved);
                }
                return p.addUnknown(index);
            },
            .function => {
                if (p.container and !p.in_style and p.depth < max_depth and eql(p.word(index), "style")) {
                    p.depth += 1;
                    defer p.depth -= 1;
                    p.in_style = true;
                    defer p.in_style = false;
                    const inner = syntax.inside(p.values, index);
                    const saved = p.mark();
                    const query = try p.readCondition(inner, true) orelse blk: {
                        p.reset(saved);
                        break :blk try p.readStyleFeature(inner);
                    };
                    if (query) |q| return try p.addNode(.{ .kind = .style, .first = q });
                    p.reset(saved);
                }
                return p.addUnknown(index);
            },
            else => return null,
        }
    }

    /// A style feature of `style()`, inside its parentheses: `name:
    /// value`, the value as written without the white space about it,
    /// or a name alone.
    fn readStyleFeature(p: *Parser, range: Range) Error!?u32 {
        var c = Cursor.of(p.values, range);
        c.skipWhitespace();
        if (c.kind() != .ident) return null;
        const name = p.word(c.at);
        c.skip();
        c.skipWhitespace();
        const name_span = try p.keepText(name);
        if (c.done()) return try p.addNode(.{ .kind = .declaration, .span = name_span, .count = no_value });
        if (c.kind() != .colon) return null;
        c.skip();
        c.skipWhitespace();
        const items = p.values.items();
        var from: ?u32 = null;
        var to: u32 = 0;
        while (!c.done()) : (c.skip()) {
            const v = items[c.at];
            if (v.kind == .whitespace) continue;
            if (from == null) from = v.from;
            to = v.to;
        }
        const value = if (from) |f| p.values.text[f..to] else "";
        const value_span = try p.keepText(value);
        return try p.addNode(.{ .kind = .declaration, .span = name_span, .first = value_span.start, .count = value_span.len });
    }

    /// Text kept in the list's, as written.
    fn keepText(p: *Parser, text: []const u8) Error!Span {
        const start: u32 = @intCast(p.list.text.len);
        if (!p.list.text.appendSlice(p.memory, text)) return error.OutOfMemory;
        return .{ .start = start, .len = @intCast(text.len) };
    }

    /// A condition of `@container`'s list: a container's name, a query,
    /// or both. False for anything else.
    fn addContainer(p: *Parser, range: Range) Error!bool {
        var c = Cursor.of(p.values, range);
        c.skipWhitespace();
        if (c.done()) return false;
        var q = Query{ .valid = true };
        if (c.kind() == .ident and !p.isWord(&c, "not")) {
            const name = p.word(c.at);
            if (!grammar.isCustomIdent(name, &.{ "none", "and", "not", "or" })) return false;
            q.name = try p.keepText(name);
            c.skip();
            c.skipWhitespace();
        }
        if (!c.done()) q.condition = try p.readCondition(c.rest(), true) orelse return false;
        if (!p.list.queries.append(p.memory, q)) return error.OutOfMemory;
        return true;
    }

    fn addNode(p: *Parser, n: Node) Error!u32 {
        if (!p.list.nodes.append(p.memory, n)) return error.OutOfMemory;
        return @intCast(p.list.nodes.len - 1);
    }

    /// `<general-enclosed>`: a function or a block in parentheses that
    /// holds `<any-value>`, kept as written; a block the text ended in
    /// is closed. Null for one that holds a bad string or url or a
    /// closing bracket that closes nothing.
    fn addUnknown(p: *Parser, index: u32) Error!?u32 {
        const items = p.values.items();
        const block = items[index];
        for (items[index + 1 .. block.end]) |v| switch (v.kind) {
            .bad_string, .bad_url, .close_paren, .close_square, .close_curly => return null,
            else => {},
        };
        const start: u32 = @intCast(p.list.text.len);
        if (!p.list.text.appendSlice(p.memory, p.values.text[block.from..block.to])) return error.OutOfMemory;
        // The blocks left open, the innermost first.
        var i = block.end;
        while (i > index) {
            i -= 1;
            const v = items[i];
            if (!v.flags.unclosed) continue;
            const closer: u8 = switch (v.kind) {
                .function, .open_paren => ')',
                .open_square => ']',
                .open_curly => '}',
                else => continue,
            };
            if (!p.list.text.append(p.memory, closer)) return error.OutOfMemory;
        }
        const span = Span{ .start = start, .len = @intCast(p.list.text.len - start) };
        return try p.addNode(.{ .kind = .unknown, .span = span });
    }

    /// A range's values, white space left out; null for more than
    /// `max_items`.
    fn itemsOf(p: *const Parser, range: Range, out: *[max_items]u32) ?[]const u32 {
        var n: usize = 0;
        var c = Cursor.of(p.values, range);
        while (!c.done()) : (c.skip()) {
            if (c.kind() == .whitespace) continue;
            if (n == max_items) return null;
            out[n] = c.at;
            n += 1;
        }
        return out[0..n];
    }

    fn kindAt(p: *const Parser, index: u32) syntax.Kind {
        return p.values.items()[index].kind;
    }

    /// `<media-feature>`, inside its parentheses: `name`, `name: value`
    /// or the range syntax. Null for what is no feature known: a name not
    /// known, a value the feature does not take, `min-` on a feature
    /// that is no range or in the range syntax.
    noinline fn readFeature(p: *Parser, range: Range) Error!?u32 {
        var buffer: [max_items]u32 = undefined;
        const items = p.itemsOf(range, &buffer) orelse return null;
        if (items.len == 0) return null;
        var f: Feature = undefined;
        if (items.len == 1) {
            if (p.kindAt(items[0]) != .ident) return null;
            const found = featureOf(p.word(items[0]), p.container) orelse return null;
            if (found.prefix != .none) return null;
            f = .{ .name = found.name, .form = .boolean };
        } else if (p.kindAt(items[0]) == .ident and p.kindAt(items[1]) == .colon) {
            const found = featureOf(p.word(items[0]), p.container) orelse return null;
            if (found.prefix != .none and !isRange(found.name)) return null;
            const v = try p.readValue(found.name, items[2..]) orelse return null;
            f = .{ .name = found.name, .prefix = found.prefix, .form = .plain, .after = v };
        } else {
            f = try p.readRange(items) orelse return null;
        }
        if (!p.list.features.append(p.memory, f)) return error.OutOfMemory;
        return try p.addNode(.{ .kind = .feature, .first = @intCast(p.list.features.len - 1) });
    }

    /// A comparison at `items[i]`: `<`, `<=`, `>`, `>=` or `=`, the `=`
    /// of the two-character ones right after the first.
    fn comparison(p: *const Parser, items: []const u32, i: usize) ?struct { op: Op, len: usize } {
        const v = p.values.items()[items[i]];
        if (v.kind != .delim) return null;
        const ch = p.values.text[v.from];
        if (ch == '=') return .{ .op = .eq, .len = 1 };
        if (ch != '<' and ch != '>') return null;
        if (i + 1 < items.len) {
            const next = p.values.items()[items[i + 1]];
            if (next.kind == .delim and p.values.text[next.from] == '=' and next.from == v.to) {
                return .{ .op = if (ch == '<') .le else .ge, .len = 2 };
            }
        }
        return .{ .op = if (ch == '<') .lt else .gt, .len = 1 };
    }

    /// The range feature a part of the range syntax names, alone.
    fn rangeName(p: *const Parser, part: []const u32) ?Name {
        if (part.len != 1 or p.kindAt(part[0]) != .ident) return null;
        const found = featureOf(p.word(part[0]), p.container) orelse return null;
        if (found.prefix != .none or !isRange(found.name)) return null;
        return found.name;
    }

    /// `name op value`, `value op name`, `a < name < b`, `a > name > b`.
    fn readRange(p: *Parser, items: []const u32) Error!?Feature {
        var ops: [2]Op = undefined;
        var parts: [3][]const u32 = undefined;
        var count: usize = 0;
        var part_start: usize = 0;
        var i: usize = 0;
        while (i < items.len) {
            const found = p.comparison(items, i) orelse {
                i += 1;
                continue;
            };
            if (count == 2) return null;
            parts[count] = items[part_start..i];
            ops[count] = found.op;
            count += 1;
            i += found.len;
            part_start = i;
        }
        if (count == 0) return null;
        parts[count] = items[part_start..];
        for (parts[0 .. count + 1]) |part| if (part.len == 0) return null;
        if (count == 1) {
            if (p.rangeName(parts[0])) |name| {
                const v = try p.readValue(name, parts[1]) orelse return null;
                return .{ .name = name, .form = .range, .after_op = ops[0], .after = v };
            }
            const name = p.rangeName(parts[1]) orelse return null;
            const v = try p.readValue(name, parts[0]) orelse return null;
            return .{ .name = name, .form = .range, .before_op = ops[0], .before = v };
        }
        const name = p.rangeName(parts[1]) orelse return null;
        const less = ops[0] == .lt or ops[0] == .le;
        const greater = ops[0] == .gt or ops[0] == .ge;
        if (!(less and (ops[1] == .lt or ops[1] == .le)) and !(greater and (ops[1] == .gt or ops[1] == .ge))) return null;
        const a = try p.readValue(name, parts[0]) orelse return null;
        const b = try p.readValue(name, parts[2]) orelse return null;
        return .{ .name = name, .form = .range, .before_op = ops[0], .before = a, .after_op = ops[1], .after = b };
    }

    /// A value of the type a feature takes, from all of `items`.
    fn readValue(p: *Parser, name: Name, items: []const u32) Error!?Value {
        const t = info(name).type;
        if (t == .ratio) {
            if (items.len == 1) {
                const a = try p.readAmount(items[0], .ratio) orelse return null;
                return .{ .ratio = .{ .a = a, .b = null } };
            }
            if (items.len != 3) return null;
            const slash = p.values.items()[items[1]];
            if (slash.kind != .delim or p.values.text[slash.from] != '/') return null;
            const a = try p.readAmount(items[0], .ratio) orelse return null;
            const b = try p.readAmount(items[2], .ratio) orelse return null;
            return .{ .ratio = .{ .a = a, .b = b } };
        }
        if (items.len != 1) return null;
        if (p.kindAt(items[0]) == .ident) {
            const text = p.word(items[0]);
            for (info(name).keywords) |keyword| {
                if (eql(text, keywordText(keyword))) return .{ .keyword = keyword };
            }
            return null;
        }
        if (t == .keyword) return null;
        const amount = try p.readAmount(items[0], t) orelse return null;
        return .{ .amount = amount };
    }

    /// A number, a dimension or a math function of the type a feature
    /// takes. A number or dimension out of the feature's range is no
    /// value; a math function's result is brought into it when the
    /// query is matched, as CSS Values 4 says.
    fn readAmount(p: *Parser, index: u32, t: Type) Error!?Amount {
        const v = p.values.items()[index];
        switch (v.kind) {
            .number => {
                const ok = switch (t) {
                    .length => v.number == 0,
                    .ratio, .number => v.number >= 0,
                    .integer => v.flags.integer,
                    .mq_boolean => v.flags.integer and (v.number == 0 or v.number == 1),
                    .resolution, .keyword => false,
                };
                return if (ok) .{ .number = v.number } else null;
            },
            .dimension => {
                const unit = values_module.unitOf(p.values.string(v.value)) orelse return null;
                const ok = switch (t) {
                    .length => unit.base() == .length,
                    .resolution => unit.base() == .resolution and v.number >= 0,
                    else => false,
                };
                return if (ok) .{ .number = v.number, .unit = unit } else null;
            },
            .function => {
                if (!calc.isMathFunction(p.word(index))) return null;
                const want: Want = switch (t) {
                    .length => Want.length,
                    .resolution => Want.resolution,
                    .integer, .mq_boolean => Want.integer_value,
                    .ratio, .number, .keyword => Want.number,
                };
                const parsed = try calc.parse(&p.list.calcs, p.memory, p.values, index, .{ .want = want }) orelse return null;
                return .{ .root = parsed.root };
            },
            else => return null,
        }
    }
};

// --- writing ----------------------------------------------------------------------

/// Writes a list back as CSSOM writes a `MediaList`'s `mediaText`: the
/// queries between `, `, `not all` for one that did not parse; names
/// and keywords in lower case; `all and` left out before a condition
/// alone; a value as written, a math function simplified; what is
/// unknown as written.
pub fn serialize(out: *Writer, list: *const MediaList) WriteError!void {
    for (list.queries.items(), 0..) |q, i| {
        if (i > 0) try out.writeAll(", ");
        try writeQuery(out, list, q);
    }
}

fn writeQuery(out: *Writer, list: *const MediaList, q: Query) WriteError!void {
    if (!q.valid) return out.writeAll("not all");
    switch (q.qualifier) {
        .none => {},
        .not => try out.writeAll("not "),
        .only => try out.writeAll("only "),
    }
    if (q.media_type) |t| {
        if (q.condition == null or t != .all or q.qualifier != .none) {
            if (t == .other) {
                try serialize_module.identifier(out, list.string(q.name));
            } else try out.writeAll(@tagName(t));
            if (q.condition == null) return;
            try out.writeAll(" and ");
        }
    }
    if (q.condition) |condition| try writeNode(out, list, condition);
}

fn writeNode(out: *Writer, list: *const MediaList, index: u32) WriteError!void {
    const n = list.nodes.items()[index];
    switch (n.kind) {
        .conjunction, .disjunction => for (list.kids.items()[n.first..][0..n.count], 0..) |kid, i| {
            if (i > 0) try out.writeAll(if (n.kind == .conjunction) " and " else " or ");
            try writeNode(out, list, kid);
        },
        .negation => {
            try out.writeAll("not ");
            try writeNode(out, list, n.first);
        },
        .nested => {
            try out.writeByte('(');
            try writeNode(out, list, n.first);
            try out.writeByte(')');
        },
        .feature => try writeFeature(out, list, list.features.items()[n.first]),
        .unknown => try out.writeAll(list.string(n.span)),
        .style => {
            try out.writeAll("style(");
            try writeNode(out, list, n.first);
            try out.writeByte(')');
        },
        .declaration => {
            try out.writeByte('(');
            try out.writeAll(list.string(n.span));
            if (n.count != no_value) {
                try out.writeAll(": ");
                try out.writeAll(list.text.items()[n.first..][0..n.count]);
            }
            try out.writeByte(')');
        },
    }
}

fn writeFeature(out: *Writer, list: *const MediaList, f: Feature) WriteError!void {
    try out.writeByte('(');
    if (f.before_op != .none) {
        try writeValue(out, list, f.before);
        try out.print(" {s} ", .{opText(f.before_op)});
    }
    if (f.prefix != .none) {
        if (f.name == .webkit_device_pixel_ratio) try out.writeAll("-webkit-");
        try out.writeAll(if (f.prefix == .min) "min-" else "max-");
        try out.writeAll(if (f.name == .webkit_device_pixel_ratio) "device-pixel-ratio" else info(f.name).text);
    } else try out.writeAll(info(f.name).text);
    if (f.form == .plain) {
        try out.writeAll(": ");
        try writeValue(out, list, f.after);
    } else if (f.after_op != .none) {
        try out.print(" {s} ", .{opText(f.after_op)});
        try writeValue(out, list, f.after);
    }
    try out.writeByte(')');
}

fn opText(op: Op) []const u8 {
    return switch (op) {
        .lt => "<",
        .le => "<=",
        .eq => "=",
        .ge => ">=",
        .gt => ">",
        .none => "",
    };
}

fn writeValue(out: *Writer, list: *const MediaList, v: Value) WriteError!void {
    switch (v) {
        .amount => |a| try writeAmount(out, list, a),
        .ratio => |r| {
            try writeAmount(out, list, r.a);
            try out.writeAll(" / ");
            if (r.b) |b| try writeAmount(out, list, b) else try out.writeByte('1');
        },
        .keyword => |k| try out.writeAll(keywordText(k)),
    }
}

fn writeAmount(out: *Writer, list: *const MediaList, a: Amount) WriteError!void {
    if (a.root) |root| return calc.write(out, &list.calcs, root);
    try values_module.writeDimension(out, a.number, a.unit);
}

// --- matching ---------------------------------------------------------------------

/// Whether a list matches: an empty one does, any other when one of its
/// queries does. A query that comes to unknown does not; a math function
/// that cannot be worked out is unknown. The memory is for working out
/// math functions.
pub fn evaluate(list: *const MediaList, env: *const Environment, memory: Memory) Error!bool {
    if (list.queries.len == 0) return true;
    const m = Matcher{ .list = list, .env = env, .memory = memory, .units = unitsOf(env) };
    for (list.queries.items()) |q| {
        if (try m.query(q) == .yes) return true;
    }
    return false;
}

// --- containers (row 13) ----------------------------------------------------------

/// What `style()` asks of a container: whether its value of the
/// property `name` is `value` - as written in the query -, or for
/// `value` null whether it has one other than its initial value.
pub const StyleHook = struct {
    context: *anyopaque,
    ask: *const fn (context: *anyopaque, name: []const u8, value: ?[]const u8) Error!Truth,
};

/// The axes a condition of `@container` asks the size of: a container
/// must be a size container on each (CSS Conditional 5's eligible query
/// container).
pub const Asks = struct {
    width: bool = false,
    height: bool = false,
    inline_axis: bool = false,
    block_axis: bool = false,

    pub fn any(a: Asks) bool {
        return a.width or a.height or a.inline_axis or a.block_axis;
    }
};

/// The container's name a condition of a container list names; empty
/// for none.
pub fn containerName(list: *const MediaList, index: usize) []const u8 {
    return list.string(list.queries.items()[index].name);
}

/// The axes condition `index` of a container list asks the size of.
pub fn containerAsks(list: *const MediaList, index: usize) Asks {
    var asks = Asks{};
    if (list.queries.items()[index].condition) |root| asksOf(list, root, &asks, 0);
    return asks;
}

fn asksOf(list: *const MediaList, index: u32, asks: *Asks, depth: u32) void {
    if (depth > max_depth) return;
    const n = list.nodes.items()[index];
    switch (n.kind) {
        .conjunction, .disjunction => for (list.kids.items()[n.first..][0..n.count]) |kid| asksOf(list, kid, asks, depth + 1),
        .negation, .nested => asksOf(list, n.first, asks, depth + 1),
        .feature => switch (list.features.items()[n.first].name) {
            .width => asks.width = true,
            .height => asks.height = true,
            .inline_size => asks.inline_axis = true,
            .block_size => asks.block_axis = true,
            else => {
                asks.width = true;
                asks.height = true;
            },
        },
        .unknown, .style, .declaration => {},
    }
}

/// Matches condition `index` of a container list against the container
/// chosen for it: its content box in `env` (`width`, `height`,
/// `vertical`, its font for the units), `style()` asked of `style`.
/// A condition of a name alone holds.
pub fn evaluateContainer(list: *const MediaList, index: usize, env: *const Environment, style: ?StyleHook, memory: Memory) Error!Truth {
    const q = list.queries.items()[index];
    const root = q.condition orelse return .yes;
    const m = Matcher{ .list = list, .env = env, .memory = memory, .units = unitsOf(env), .style = style };
    return m.node(root);
}

/// What the units relative to the font and the viewport are in a query.
fn unitsOf(env: *const Environment) calc.Environment {
    const em = env.font_size;
    const ex = env.ex orelse em * 0.5;
    const cap = env.cap orelse em * 0.7;
    const ch = env.ch orelse em * 0.5;
    const ic = env.ic orelse em;
    const lh = env.lh orelse em * 1.2;
    const viewport = [2]f64{ env.width, env.height };
    return .{
        .em = em,
        .rem = em,
        .ex = ex,
        .rex = ex,
        .cap = cap,
        .rcap = cap,
        .ch = ch,
        .rch = ch,
        .ic = ic,
        .ric = ic,
        .lh = lh,
        .rlh = lh,
        .small = viewport,
        .large = viewport,
        .dynamic = viewport,
    };
}

/// Media Queries 4's three values.
pub const Truth = enum(u8) {
    no,
    yes,
    unknown,

    pub fn of(b: bool) Truth {
        return if (b) .yes else .no;
    }

    fn both(a: Truth, b: Truth) Truth {
        if (a == .no or b == .no) return .no;
        if (a == .unknown or b == .unknown) return .unknown;
        return .yes;
    }

    fn either(a: Truth, b: Truth) Truth {
        if (a == .yes or b == .yes) return .yes;
        if (a == .unknown or b == .unknown) return .unknown;
        return .no;
    }

    fn negate(a: Truth) Truth {
        return switch (a) {
            .yes => .no,
            .no => .yes,
            .unknown => .unknown,
        };
    }
};

const Matcher = struct {
    list: *const MediaList,
    env: *const Environment,
    memory: Memory,
    units: calc.Environment,
    /// What `style()` asks of a container.
    style: ?StyleHook = null,

    fn query(m: *const Matcher, q: Query) Error!Truth {
        if (!q.valid) return .no;
        var t: Truth = .yes;
        if (q.media_type) |mt| t = Truth.of(switch (mt) {
            .all => true,
            .screen => m.env.medium == .screen,
            .print => m.env.medium == .print,
            else => false,
        });
        if (q.condition) |condition| t = t.both(try m.node(condition));
        return if (q.qualifier == .not) t.negate() else t;
    }

    fn node(m: *const Matcher, index: u32) Error!Truth {
        const n = m.list.nodes.items()[index];
        switch (n.kind) {
            .conjunction, .disjunction => {
                var t: Truth = if (n.kind == .conjunction) .yes else .no;
                for (m.list.kids.items()[n.first..][0..n.count]) |kid| {
                    const k = try m.node(kid);
                    t = if (n.kind == .conjunction) t.both(k) else t.either(k);
                }
                return t;
            },
            .negation => return (try m.node(n.first)).negate(),
            .nested => return m.node(n.first),
            .feature => return m.feature(m.list.features.items()[n.first]),
            .unknown => return .unknown,
            .style => return m.node(n.first),
            .declaration => {
                const hook = m.style orelse return .unknown;
                const value: ?[]const u8 = if (n.count == no_value) null else m.list.text.items()[n.first..][0..n.count];
                return hook.ask(hook.context, m.list.string(n.span), value);
            },
        }
    }

    fn feature(m: *const Matcher, f: Feature) Error!Truth {
        switch (f.form) {
            .boolean => return Truth.of(m.boolean(f.name)),
            .plain => return m.compare(f.name, switch (f.prefix) {
                .none => .eq,
                .min => .ge,
                .max => .le,
            }, f.after),
            .range => {
                var t: Truth = .yes;
                if (f.before_op != .none) t = t.both(try m.compare(f.name, flip(f.before_op), f.before));
                if (f.after_op != .none) t = t.both(try m.compare(f.name, f.after_op, f.after));
                return t;
            },
        }
    }

    /// A feature in a boolean context: true unless its value is 0, none,
    /// or the one its definition makes false.
    fn boolean(m: *const Matcher, name: Name) bool {
        const env = m.env;
        return switch (name) {
            .width, .height, .inline_size, .block_size, .device_width, .device_height, .resolution, .webkit_device_pixel_ratio, .color, .color_index, .monochrome, .grid => m.actual(name) != 0,
            .aspect_ratio, .device_aspect_ratio, .orientation, .dynamic_range, .prefers_color_scheme, .display_mode => true,
            .scan => env.scan != null,
            .hover => env.hover != .none,
            .any_hover => env.any_hover != .none,
            .pointer => env.pointer != .none,
            .any_pointer => env.any_pointer != .none,
            .overflow_block => env.overflow_block != .none,
            .overflow_inline => env.overflow_inline != .none,
            .update => env.update != .none,
            .scripting => env.scripting != .none,
            .color_gamut => env.color_gamut != null,
            .prefers_reduced_motion => env.reduced_motion != .no_preference,
            .prefers_contrast => env.contrast != .no_preference,
            .forced_colors => env.forced_colors != .none,
        };
    }

    /// A range feature's value as the environment has it.
    fn actual(m: *const Matcher, name: Name) f64 {
        const env = m.env;
        return switch (name) {
            .width => env.width,
            .height => env.height,
            .inline_size => if (env.vertical) env.height else env.width,
            .block_size => if (env.vertical) env.width else env.height,
            .device_width => env.device_width,
            .device_height => env.device_height,
            .resolution, .webkit_device_pixel_ratio => env.resolution,
            .color => @floatFromInt(env.color),
            .color_index => @floatFromInt(env.color_index),
            .monochrome => @floatFromInt(env.monochrome),
            .grid => if (env.grid) 1 else 0,
            else => 0,
        };
    }

    /// Whether the feature's value stands to `v` as `op` says.
    fn compare(m: *const Matcher, name: Name, op: Op, v: Value) Error!Truth {
        const env = m.env;
        const t = info(name).type;
        switch (v) {
            .keyword => |k| {
                return Truth.of(m.keywordMatches(name, k));
            },
            .ratio => |r| {
                // a / b against the viewport's or the screen's sides,
                // crosswise; 0/0 is taken as 1/0, a math function below
                // 0 as 0.
                const first = try m.number(r.a, .length);
                const second = if (r.b) |amount| try m.number(amount, .length) else 1;
                if (std.math.isNan(first) or std.math.isNan(second)) return .unknown;
                var a = @max(first, 0);
                const b = @max(second, 0);
                if (a == 0 and b == 0) a = 1;
                var w = if (name == .aspect_ratio) env.width else env.device_width;
                const h = if (name == .aspect_ratio) env.height else env.device_height;
                if (w == 0 and h == 0) w = 1;
                return Truth.of(holds(order(w * b, a * h), op));
            },
            .amount => |a| {
                var x = try m.number(a, if (t == .resolution) .resolution else .length);
                if (std.math.isNan(x)) return .unknown;
                switch (t) {
                    .integer => x = @round(x),
                    .mq_boolean => x = std.math.clamp(@round(x), 0, 1),
                    .resolution, .number => x = @max(x, 0),
                    else => {},
                }
                return Truth.of(holds(order(m.actual(name), x), op));
            },
        }
    }

    fn keywordMatches(m: *const Matcher, name: Name, k: Keyword) bool {
        const env = m.env;
        return switch (name) {
            .orientation => k == @as(Keyword, if (env.height >= env.width) .portrait else .landscape),
            .scan => if (env.scan) |s| k == keywordOf(s) else false,
            .hover => k == keywordOf(env.hover),
            .any_hover => k == keywordOf(env.any_hover),
            .pointer => k == keywordOf(env.pointer),
            .any_pointer => k == keywordOf(env.any_pointer),
            .overflow_block => k == keywordOf(env.overflow_block),
            .overflow_inline => k == keywordOf(env.overflow_inline),
            .update => k == keywordOf(env.update),
            .scripting => k == keywordOf(env.scripting),
            // A gamut matches the screens that show it or a wider one.
            .color_gamut => if (env.color_gamut) |g| @intFromEnum(g) >= @intFromEnum(switch (k) {
                .p3 => ColorGamut.p3,
                .rec2020 => ColorGamut.rec2020,
                else => ColorGamut.srgb,
            }) else false,
            // Every screen shows the standard range.
            .dynamic_range => k == .standard or env.dynamic_range == .high,
            .prefers_color_scheme => k == keywordOf(env.color_scheme),
            .prefers_reduced_motion => k == keywordOf(env.reduced_motion),
            .prefers_contrast => k == keywordOf(env.contrast),
            .forced_colors => k == keywordOf(env.forced_colors),
            .display_mode => k == keywordOf(env.display_mode),
            else => false,
        };
    }

    /// An amount in px, dppx or as a number; NaN where it cannot be
    /// worked out.
    fn number(m: *const Matcher, a: Amount, base: Base) Error!f64 {
        if (a.root) |root| return calc.resolve(&m.list.calcs, root, m.memory, 0, base, &m.units);
        return switch (a.unit) {
            .none => a.number,
            // Divided, not multiplied by a rounded 1/96: 96dpi is 1dppx.
            .dpi => a.number / 96,
            .dpcm => a.number * 2.54 / 96,
            else => if (Unit.canonicalFactor(a.unit)) |factor|
                a.number * factor
            else if (m.units.px(a.unit)) |px|
                a.number * px
            else
                std.math.nan(f64),
        };
    }
};

fn flip(op: Op) Op {
    return switch (op) {
        .lt => .gt,
        .le => .ge,
        .gt => .lt,
        .ge => .le,
        else => op,
    };
}

/// How `a` stands to `b`, numbers that differ by rounding alone taken as
/// equal.
fn order(a: f64, b: f64) std.math.Order {
    if (a == b) return .eq;
    if (std.math.isFinite(a) and std.math.isFinite(b) and @abs(a - b) <= 1e-9 * @max(1.0, @max(@abs(a), @abs(b)))) return .eq;
    return if (a < b) .lt else .gt;
}

fn holds(o: std.math.Order, op: Op) bool {
    return switch (op) {
        .lt => o == .lt,
        .le => o != .gt,
        .eq => o == .eq,
        .ge => o != .lt,
        .gt => o == .gt,
        .none => true,
    };
}

// --- tests ------------------------------------------------------------------------

const testing = std.testing;
const test_memory = memory_module.test_memory;

test {
    _ = @import("tests/wpt_media.zig");
}

fn expectWritten(text: []const u8, expected: []const u8) !void {
    var list = try parseText(test_memory, text);
    defer list.deinit(test_memory);
    var buffer: [1024]u8 = undefined;
    var writer = Writer.fixed(&buffer);
    try serialize(&writer, &list);
    testing.expectEqualStrings(expected, writer.buffered()) catch |err| {
        std.debug.print("  read: \"{s}\"\n", .{text});
        return err;
    };
}

fn expectSame(text: []const u8) !void {
    try expectWritten(text, text);
}

fn matchesIn(text: []const u8, env: Environment) !bool {
    var list = try parseText(test_memory, text);
    defer list.deinit(test_memory);
    return evaluate(&list, &env, test_memory);
}

fn expectMatch(text: []const u8, env: Environment, expected: bool) !void {
    const got = try matchesIn(text, env);
    if (got != expected) {
        std.debug.print("  \"{s}\" matched: {}, expected {}\n", .{ text, got, expected });
        return error.TestUnexpectedResult;
    }
}

test "lists read and written back as matchMedia writes them" {
    // web-platform-tests' css/mediaqueries/match-media-parsing.html.
    try expectWritten("", "");
    try expectWritten(" ", "");
    try expectWritten("all", "all");
    try expectWritten("   all   ", "all");
    try expectWritten("all,all", "all, all");
    try expectWritten(" all , all ", "all, all");
    try expectWritten("(color", "(color)");
    try expectWritten(" ( color  )  ", "(color)");
    try expectWritten(" ( color   ", "(color)");
    try expectWritten("color)", "not all");
    try expectWritten("  color ), ( color", "not all, (color)");
    try expectWritten(" foo ", "foo");
    try expectWritten(",", "not all, not all");
    try expectWritten("  ,  ,  ", "not all, not all, not all");
    try expectWritten(" foo,", "foo, not all");
    try expectSame("(min-resolution: 1x)");
    try expectWritten("(min-resolution: calc(1x))", "(min-resolution: calc(1dppx))");
    try expectSame("(resolution: 600dpi)");
    try expectSame("(resolution: 77dpcm)");
    try expectWritten("(resolution: calc(1x + 2x))", "(resolution: calc(3dppx))");
    try expectWritten("(resolution: calc(5x - 2x))", "(resolution: calc(3dppx))");
    try expectWritten("(resolution: calc(1x * 3))", "(resolution: calc(3dppx))");
    try expectWritten("(resolution: calc(6x / 2))", "(resolution: calc(3dppx))");
}

test "each feature read and written back" {
    try expectSame("(width: 100px)");
    try expectWritten("(min-width:0px)", "(min-width: 0px)");
    try expectSame("(max-width: 30em)");
    try expectSame("(min-width: 0)");
    try expectSame("(width: -1px)");
    try expectSame("(width > 40em)");
    try expectSame("(40em <= width)");
    try expectSame("(400px <= width <= 700px)");
    try expectSame("(700px > width >= 400px)");
    try expectWritten("(width>=600px)", "(width >= 600px)");
    try expectSame("(height)");
    try expectSame("(min-height: 10vh)");
    try expectWritten("(aspect-ratio: 1/3)", "(aspect-ratio: 1 / 3)");
    try expectWritten("(min-aspect-ratio: 0.2)", "(min-aspect-ratio: 0.2 / 1)");
    try expectWritten("(max-aspect-ratio: 1  / \t\n1)", "(max-aspect-ratio: 1 / 1)");
    try expectSame("(aspect-ratio > 16 / 9)");
    try expectSame("(1 / 2 < aspect-ratio < 3 / 4)");
    try expectSame("(orientation)");
    try expectWritten("(orientation: PORTRAIT)", "(orientation: portrait)");
    try expectSame("(resolution: 2x)");
    try expectSame("(min-resolution: 192dpi)");
    // `infinite`, which Media Queries 4 names, is in no browser: a value
    // not known, kept as written (and never true).
    try expectSame("(resolution: infinite)");
    try expectSame("(-webkit-min-device-pixel-ratio: 2)");
    try expectWritten("(-WEBKIT-device-pixel-ratio:1.5)", "(-webkit-device-pixel-ratio: 1.5)");
    try expectSame("(-webkit-device-pixel-ratio > 1)");
    try expectSame("(device-width: 1024px)");
    try expectSame("(min-device-height: 0)");
    try expectWritten("(device-aspect-ratio: 4/3)", "(device-aspect-ratio: 4 / 3)");
    try expectSame("(color)");
    try expectSame("(min-color: 8)");
    try expectSame("(color: -1)");
    try expectSame("(color-index: 0)");
    try expectSame("(max-monochrome: 327)");
    try expectSame("(grid: 0)");
    try expectSame("(scan: progressive)");
    try expectSame("(hover: hover)");
    try expectSame("(any-hover: none)");
    try expectSame("(pointer: coarse)");
    try expectSame("(any-pointer: fine)");
    try expectSame("(overflow-block: paged)");
    try expectSame("(overflow-inline: scroll)");
    try expectSame("(update: slow)");
    try expectSame("(scripting: initial-only)");
    try expectSame("(color-gamut: rec2020)");
    try expectSame("(dynamic-range: high)");
    try expectSame("(prefers-color-scheme: dark)");
    try expectSame("(prefers-reduced-motion: no-preference)");
    try expectSame("(prefers-contrast: custom)");
    try expectSame("(forced-colors: active)");
    try expectSame("(display-mode: minimal-ui)");
    try expectWritten("(min-width: calc(100px + 2em))", "(min-width: calc(2em + 100px))");
    try expectWritten("(min-aspect-ratio: calc(1)/2)", "(min-aspect-ratio: calc(1) / 2)");
    try expectWritten("(width = calc(2in))", "(width = calc(192px))");
}

test "unknown features and values written back as written" {
    // Not known, or not a value the feature takes: <general-enclosed>.
    try expectSame("(bogus)");
    try expectSame("(min-orientation)");
    try expectSame("(min-orientation: portrait)");
    try expectSame("(min-width)");
    try expectSame("(min-width > 1px)");
    try expectSame("(width < = 0px)");
    try expectSame("(0px < width > 0px)");
    try expectSame("(0px = width = 0px)");
    try expectSame("(prefers-color-scheme: 0)");
    try expectSame("(prefers-color-scheme: dark light)");
    try expectSame("(prefers-contrast > increase)");
    try expectSame("(color: 1.0)");
    try expectSame("(color: 1/1)");
    try expectSame("(grid: 2)");
    try expectSame("(resolution: -3dpi)");
    try expectSame("(resolution: 3)");
    try expectSame("(aspect-ratio: -1/1)");
    try expectSame("(aspect-ratio: 1 invalid)");
    try expectSame("(width: 10%)");
    try expectSame("(--FOO: bar)");
    try expectSame("\\{screen and (--\\(FOO: bar)");
    try expectSame("(he\u{130}ght)");
    try expectSame("(width 500px) or (min-width: 0)");
    try expectSame("not unknown(width)");
    try expectSame("()");
    try expectWritten("((bogus", "((bogus))");
    // A bad string is no <any-value>: no query at all.
    try expectWritten("(\"a\n\")", "not all");
}

test "conditions, types and what is not a query" {
    try expectSame("not (color)");
    try expectSame("(color) and (hover)");
    try expectSame("(color) or (hover)");
    try expectSame("((color) and (hover)) or (grid)");
    try expectSame("(not (monochrome))");
    try expectSame("not (not (color))");
    try expectSame("screen and (color)");
    try expectWritten("all and (color)", "(color)");
    try expectWritten("ALL AND (COLOR)", "(color)");
    try expectWritten("all and not (color)", "not (color)");
    try expectSame("only screen");
    try expectSame("only all and (color)");
    try expectSame("not all and (color)");
    try expectSame("not print and (color), screen");
    try expectSame("tv");
    try expectWritten("Screen", "screen");
    try expectWritten("FOO", "foo");
    try expectSame("(orientation) or ((orientation) and ((orientation) or (orientation) or (not (orientation))))");
    try expectWritten("all and (orientation) and (orientation)", "(orientation) and (orientation)");
    const not_queries = [_][]const u8{
        "only (color)",
        "not not (color)",
        "(color) and not (hover)",
        "not (width) and not (height)",
        "(a) and (b) or (c)",
        "screen or (color)",
        "screen and (color) or (hover)",
        "screen and (min-width: 480px) screen and (device-width: 768px)",
        "all and color :",
        "screen and",
        "screen and(color)",
        "(color) and",
        "[x]",
        "{x}",
    };
    for (not_queries) |text| try expectWritten(text, "not all");
    // css/mediaqueries/mq-invalid-media-type-005.html and -layer-002.html:
    // a keyword is no media type.
    const keywords = [_][]const u8{ "not and", "and", "not or", "or", "not not", "not", "not only", "only", "not layer", "layer" };
    for (keywords) |text| try expectWritten(text, "not all");
}

test "queries matched, with three-valued logic" {
    const desktop = Environment{};
    try expectMatch("", desktop, true);
    try expectMatch("all", desktop, true);
    try expectMatch("screen", desktop, true);
    try expectMatch("print", desktop, false);
    try expectMatch("only screen", desktop, true);
    try expectMatch("not print", desktop, true);
    try expectMatch("not screen", desktop, false);
    try expectMatch("not all", desktop, false);
    try expectMatch("foo", desktop, false);
    try expectMatch("not foo", desktop, true);
    for ([_][]const u8{ "tty", "tv", "projection", "handheld", "braille", "embossed", "aural", "speech" }) |deprecated| {
        try expectMatch(deprecated, desktop, false);
    }
    try expectMatch("tty, tv, projection, handheld, braille, embossed, aural, speech", desktop, false);
    try expectMatch("print, screen", desktop, true);
    try expectMatch(",", desktop, false);
    try expectMatch("all,[badsyntax]", desktop, true);
    try expectMatch("(orientation:,all", desktop, false);

    try expectMatch("(width: 1024px)", desktop, true);
    try expectMatch("(min-width: 1000px)", desktop, true);
    try expectMatch("(max-width: 1000px)", desktop, false);
    try expectMatch("(width > 1023px)", desktop, true);
    try expectMatch("(1000px < width < 1100px)", desktop, true);
    try expectMatch("(1100px > width > 1000px)", desktop, true);
    try expectMatch("(1024px <= width)", desktop, true);
    try expectMatch("(1024px < width)", desktop, false);
    try expectMatch("(width < 64em)", desktop, false);
    try expectMatch("(width <= 64em)", desktop, true);
    try expectMatch("(width: 100vw) and (height: 100vh)", desktop, true);
    try expectMatch("(orientation: landscape)", desktop, true);
    try expectMatch("(aspect-ratio: 4/3)", desktop, true);
    try expectMatch("(aspect-ratio: 16/9)", desktop, false);
    try expectMatch("(min-aspect-ratio: 1)", desktop, true);
    try expectMatch("(resolution: 1dppx) and (resolution: 96dpi) and (resolution: 1x)", desktop, true);
    try expectMatch("(min-resolution: 2dppx)", desktop, false);
    try expectMatch("(resolution < infinite)", desktop, false);
    try expectMatch("(-webkit-min-device-pixel-ratio: 1)", desktop, true);
    try expectMatch("(-webkit-device-pixel-ratio: 2)", desktop, false);
    try expectMatch("(color) and (min-color: 8) and (color: 8)", desktop, true);
    try expectMatch("(monochrome)", desktop, false);
    try expectMatch("(monochrome: 0)", desktop, true);
    try expectMatch("(color-index)", desktop, false);
    try expectMatch("(grid)", desktop, false);
    try expectMatch("(grid: 0)", desktop, true);
    try expectMatch("(scan)", desktop, false);
    try expectMatch("(scan: progressive)", desktop, false);
    try expectMatch("(hover) and (hover: hover) and (any-hover)", desktop, true);
    try expectMatch("(pointer: fine) and (any-pointer: fine)", desktop, true);
    try expectMatch("(any-pointer: coarse)", desktop, false);
    try expectMatch("(overflow-block: scroll) and (overflow-inline)", desktop, true);
    try expectMatch("(update) and (update: fast)", desktop, true);
    try expectMatch("(scripting)", desktop, false);
    try expectMatch("(scripting: none)", desktop, true);
    try expectMatch("(color-gamut) and (color-gamut: srgb)", desktop, true);
    try expectMatch("(color-gamut: p3)", desktop, false);
    try expectMatch("(dynamic-range) and (dynamic-range: standard)", desktop, true);
    try expectMatch("(dynamic-range: high)", desktop, false);
    try expectMatch("(prefers-color-scheme) and (prefers-color-scheme: light)", desktop, true);
    try expectMatch("(prefers-reduced-motion)", desktop, true);
    try expectMatch("(prefers-contrast) or (forced-colors)", desktop, false);
    try expectMatch("(display-mode) and (display-mode: browser)", desktop, true);

    // Unknown: false at the top, kept by `not`.
    try expectMatch("(bogus)", desktop, false);
    try expectMatch("not (bogus)", desktop, false);
    try expectMatch("(bogus) or (color)", desktop, true);
    try expectMatch("(bogus) and (color)", desktop, false);
    try expectMatch("not ((bogus) and (monochrome))", desktop, true);
    try expectMatch("not ((bogus) or (monochrome))", desktop, false);
    try expectMatch("not all and (bogus)", desktop, false);
    try expectMatch("not print and (bogus)", desktop, true);
    try expectMatch("only all and (bogus)", desktop, false);
    try expectMatch("(bogus), not all and (bogus)", desktop, false);
    try expectMatch("(color), not all and (color)", desktop, true);
    try expectMatch("(monochrome), not all and (monochrome)", desktop, true);

    // test_media_queries.html's last groups, in a window 100px wide
    // and 0 high.
    const flat = Environment{ .width = 100, .height = 0 };
    try expectMatch("(height) or (height)", flat, false);
    try expectMatch("(width) or (height)", flat, true);
    try expectMatch("((height))", flat, false);
    try expectMatch("(((((width", flat, true);
    try expectMatch("not (width)", flat, false);
    try expectMatch("not (height)", flat, true);
    try expectMatch("not ((width) and (height))", flat, true);
    try expectMatch("not ((width) or (height))", flat, false);
    try expectMatch("not ((width) and (not (height)))", flat, false);
    try expectMatch("(unknown)", flat, false);
    try expectMatch("not (unknown)", flat, false);
    try expectMatch("((unknown) and (width))", flat, false);
    try expectMatch("not ((unknown) and (width))", flat, false);
    try expectMatch("((unknown) and (height))", flat, false);
    try expectMatch("not ((unknown) and (height))", flat, true);
    try expectMatch("((unknown) or (width))", flat, true);
    try expectMatch("not ((unknown) or (width))", flat, false);
    try expectMatch("((unknown) or (height))", flat, false);
    try expectMatch("not ((unknown) or (height))", flat, false);
    try expectMatch("(width) or (not ((unknown) and (width)))", flat, true);
    try expectMatch("(width) and (not ((unknown) and (width)))", flat, false);
    try expectMatch("(width) or (not ((unknown) or (width)))", flat, true);
    try expectMatch("(width) and (not ((unknown) or (width)))", flat, false);
    try expectMatch("(width) or (not ((unknown) and (height)))", flat, true);
    try expectMatch("(width) and (not ((unknown) and (height)))", flat, true);
    try expectMatch("(width) or (not ((unknown) or (height)))", flat, true);
    try expectMatch("(width) and (not ((unknown) or (height)))", flat, false);
    try expectMatch("unknown(width)", flat, false);
    try expectMatch("not unknown(width)", flat, false);
    try expectMatch("not (unknown(width) and (height))", flat, true);
    try expectMatch("not (unknown(width) or (height))", flat, false);

    // Its ratios: a frame of 236 by 160 (59/40), then 236 by 320 (59/80).
    const wide = Environment{ .width = 236, .height = 160 };
    try expectMatch("(orientation: landscape)", wide, true);
    try expectMatch("not all and (orientation: portrait)", wide, true);
    const tall = Environment{ .width = 236, .height = 320 };
    try expectMatch("(orientation: portrait)", tall, true);
    try expectMatch("(orientation: landscape)", tall, false);
    const ratios = [_]struct { []const u8, bool }{
        .{ "(aspect-ratio: 59/80)", true },
        .{ "(aspect-ratio: 58/80)", false },
        .{ "(aspect-ratio: 59/81)", false },
        .{ "(aspect-ratio: 60/80)", false },
        .{ "(aspect-ratio: 59/79)", false },
        .{ "(aspect-ratio: 177/240)", true },
        .{ "(aspect-ratio: 413/560)", true },
        .{ "(aspect-ratio: 5900/8000)", true },
        .{ "(aspect-ratio: 5901/8000)", false },
        .{ "(aspect-ratio: 5899/8000)", false },
        .{ "(aspect-ratio: 5900/8001)", false },
        .{ "(aspect-ratio: 5900/7999)", false },
        .{ "(aspect-ratio)", true },
        .{ "(min-aspect-ratio: 59/80)", true },
        .{ "(min-aspect-ratio: 58/80)", true },
        .{ "(min-aspect-ratio: 59/81)", true },
        .{ "(min-aspect-ratio: 60/80)", false },
        .{ "(min-aspect-ratio: 59/79)", false },
        .{ "(max-aspect-ratio: 59/80)", true },
        .{ "(max-aspect-ratio: 58/80)", false },
        .{ "(max-aspect-ratio: 59/81)", false },
        .{ "(max-aspect-ratio: 60/80)", true },
        .{ "(max-aspect-ratio: 59/79)", true },
    };
    for (ratios) |case| try expectMatch(case[0], tall, case[1]);
}

test "a phone, a wide screen and a printed page" {
    const phone = Environment{
        .width = 320,
        .height = 568,
        .device_width = 320,
        .device_height = 568,
        .resolution = 2,
        .hover = .none,
        .any_hover = .none,
        .pointer = .coarse,
        .any_pointer = .coarse,
        .color_scheme = .dark,
        .reduced_motion = .no_preference,
    };
    try expectMatch("(max-width: 480px)", phone, true);
    try expectMatch("(orientation: portrait)", phone, true);
    try expectMatch("(hover: none) and (pointer: coarse)", phone, true);
    try expectMatch("(hover)", phone, false);
    try expectMatch("(prefers-color-scheme: dark)", phone, true);
    try expectMatch("(prefers-reduced-motion)", phone, false);
    try expectMatch("(resolution: 2x) and (min-resolution: 192dpi)", phone, true);
    try expectMatch("(-webkit-device-pixel-ratio: 2)", phone, true);
    try expectMatch("(width >= 20em)", phone, true);
    try expectMatch("(width > 20em)", phone, false);
    try expectMatch("(max-device-aspect-ratio: 1/1)", phone, true);

    const wide = Environment{
        .width = 1920,
        .height = 1080,
        .device_width = 2560,
        .device_height = 1440,
        .color = 10,
        .color_gamut = .p3,
        .dynamic_range = .high,
        .contrast = .more,
    };
    try expectMatch("(color-gamut: srgb) and (color-gamut: p3)", wide, true);
    try expectMatch("(color-gamut: rec2020)", wide, false);
    try expectMatch("(dynamic-range: high)", wide, true);
    try expectMatch("(min-width: 1200px) and (orientation: landscape)", wide, true);
    try expectMatch("(aspect-ratio: 16/9) and (device-aspect-ratio: 16/9)", wide, true);
    try expectMatch("(min-color: 10)", wide, true);
    try expectMatch("(prefers-contrast) and (prefers-contrast: more)", wide, true);
    try expectMatch("(device-width > 2000px)", wide, true);

    const page = Environment{
        .medium = .print,
        .width = 794,
        .height = 1123,
        .overflow_block = .paged,
        .overflow_inline = .none,
        .update = .none,
        .hover = .none,
        .any_hover = .none,
        .pointer = .none,
        .any_pointer = .none,
    };
    try expectMatch("print", page, true);
    try expectMatch("screen", page, false);
    try expectMatch("not screen", page, true);
    try expectMatch("print and (orientation: portrait)", page, true);
    try expectMatch("(overflow-block: paged)", page, true);
    try expectMatch("(overflow-inline)", page, false);
    try expectMatch("(update)", page, false);
    try expectMatch("(hover) or (pointer)", page, false);
}

test "lengths relative to the initial font, and math functions" {
    try expectMatch("(min-width: 64em)", .{}, true);
    try expectMatch("(width: 51.2em)", .{ .font_size = 20 }, true);
    try expectMatch("(width: 128ex)", .{}, true);
    try expectMatch("(width: 128ex)", .{ .ex = 7 }, false);
    try expectMatch("(width: 128ch)", .{ .ch = 8 }, true);
    try expectMatch("(width: 1024px) and (width: calc(100vw)) and (height: calc(50vh * 2))", .{}, true);
    try expectMatch("(min-width: calc(1px + 1rem))", .{}, true);
    try expectMatch("(grid: calc(2 * sign(16px - 1rem)))", .{}, true);
    try expectMatch("(grid: calc(2 * sign(17px - 1rem)))", .{}, false);
    try expectMatch("(color: calc(7.6))", .{}, true);

    // css/mediaqueries/aspect-ratio-calc-negative.html: a math function
    // below 0 is 0; a negative number is no ratio.
    const cases = [_]struct { []const u8, bool }{
        .{ "(min-aspect-ratio: calc(1)/2)", true },
        .{ "(min-aspect-ratio: 0/2)", true },
        .{ "(min-aspect-ratio: calc(-1)/2)", true },
        .{ "not (max-aspect-ratio: calc(-1)/2)", true },
        .{ "(max-aspect-ratio: 2/calc(-1))", true },
        .{ "(aspect-ratio > 0)", true },
        .{ "(aspect-ratio > calc(-1))", true },
        .{ "not (aspect-ratio < calc(-1))", true },
        .{ "(aspect-ratio < calc(-1))", false },
        .{ "(aspect-ratio > -1)", false },
        .{ "not (aspect-ratio > -1)", false },
    };
    for (cases) |case| try expectMatch(case[0], .{}, case[1]);
}

test "the reftests' queries in their window of 800 by 600" {
    const window = Environment{ .width = 800, .height = 600, .device_width = 1280, .device_height = 1024 };
    const cases = [_]struct { []const u8, bool }{
        // aspect-ratio-00x, device-aspect-ratio-00x: 0/0 is 1/0.
        .{ "screen and (min-aspect-ratio: 59/79)", true },
        .{ "screen and (min-aspect-ratio: 0/0)", false },
        .{ "screen and (max-aspect-ratio: 1280/720)", true },
        .{ "screen and (max-aspect-ratio: 0/0)", true },
        .{ "screen and (max-aspect-ratio: 1280.1/720.01)", true },
        .{ "screen and (min-aspect-ratio: 0.2)", true },
        .{ "screen and (max-device-aspect-ratio: 0/0)", true },
        .{ "screen and (min-device-aspect-ratio: 1279/1024)", true },
        .{ "screen and (min-device-aspect-ratio: 0/0)", false },
        .{ "screen and (device-aspect-ratio: 0/0)", false },
        // mq-calc-00x, mq-calc-resolution, mq-calc-sign-function-00x.
        .{ "(min-width: calc(1px - 1px))", true },
        .{ "(min-width: calc(1em))", true },
        .{ "(min-width: calc(1ex))", true },
        .{ "(min-width: calc(1ch))", true },
        .{ "(min-width: calc(1rem))", true },
        .{ "(min-width: calc(100in))", false },
        .{ "(min-width: calc(1px + 1rem))", true },
        .{ "screen and (min-aspect-ratio: calc(59/79))", true },
        .{ "(resolution >= calc(2x - 96dpi))", true },
        .{ "(width > calc(1px * (1 + sign(16px - 1rem))))", true },
        .{ "(width > calc(-1px * sign(15px - 1rem)))", true },
        .{ "screen and (aspect-ratio > calc(sign(17px - 1rem) * 59) / calc(79 * sign(17px - 1rem)))", true },
        .{ "(resolution > calc(-1dppx * sign(17px - 1rem)))", true },
        .{ "(grid: calc(2 * sign(16px - 1rem)))", true },
        .{ "(grid: calc(2 * sign(17px - 1rem)))", false },
        // negation-001, negation-002.
        .{ "not print", true },
        .{ "not (monochrome)", true },
        .{ "(not (monochrome))", true },
        .{ "not (not (color))", true },
        .{ "not ((unknown) or (monochrome))", false },
        .{ "((color) and (color))", true },
        .{ "(not (monochrome) and (color))", false },
        .{ "(not (monochrome) or (color))", false },
        .{ "((color) and not (monochrome))", false },
        .{ "((color) or not (monochrome))", false },
        // mq-gamut-00x: the bad gamuts are unknown either way.
        .{ "(color-gamut: srgb), not (color-gamut: srgb)", true },
        .{ "(color-gamut: p3), not (color-gamut: p3)", true },
        .{ "(color-gamut: dci-p3), not (color-gamut: dci-p3)", false },
        .{ "(color-gamut: rec2020), not (color-gamut: rec2020)", true },
        .{ "(color-gamut: rec-2020), not (color-gamut: rec-2020)", false },
        // mq-range-001, mq-negative-range-00x, min-width-001,
        // media-queries-00x, relative-units-00x, mq-deprecated-001.
        .{ "(width 500px) or (min-width: 0)", true },
        .{ "(min-width: -100px) and (min-height: -100px) and (min-color: -10) and (min-color-index: -10) and (min-monochrome: -10) and (min-device-width: -100px) and (min-device-height: -100px)", true },
        .{ "(not (max-width: -100px)) and (not (max-height: -100px)) and (not (max-color: -10)) and (not (max-color-index: -10)) and (not (max-monochrome: -10)) and (not (max-device-width: -100px)) and (not (max-device-height: -100px))", true },
        .{ "(min-width: 9999999999px)", false },
        .{ "only screen", true },
        .{ "not only screen", false },
        .{ "screen and (width)", true },
        .{ "screen and (min-width: 1em)", true },
        .{ "screen and (max-width: 1000000em)", true },
        .{ "screen and (color)", true },
        .{ "screen and (min-color: 1)", true },
        .{ "screen and (max-color: 4096)", true },
        .{ "(min-width: 1rem)", true },
        .{ "(min-width: 1ex)", true },
        .{ "tty, tv, projection, handheld, braille, embossed, aural, speech", false },
        .{ "screen and (min-width: 480px), screen and (device-width: 768px)", true },
        .{ "screen and (min-width: 480px) screen and (device-width: 768px)", false },
        // mq-invalid-media-type-00x, mq-case-insensitive-001.
        .{ "not and", false },
        .{ "not layer", false },
        .{ "aLL and (Height) and (mIN-Width:0cM) and (orienTAtion:LandScape)", true },
        .{ "(he\u{130}ght)", false },
    };
    for (cases) |case| try expectMatch(case[0], window, case[1]);
    try expectWritten("aLL and (Height) and (mIN-Width:0cM) and (orienTAtion:LandScape)", "(height) and (min-width: 0cm) and (orientation: landscape)");
}

test "deep nesting and odd values read without harm" {
    // Past 32 levels the rest is unknown, written back as written.
    const deep = "(" ** 200 ++ "color" ++ ")" ** 200;
    try expectSame(deep);
    try expectMatch(deep, .{}, false);
    try expectWritten("(" ** 200 ++ "color", deep);
    try expectMatch("(" ** 30 ++ "color" ++ ")" ** 30, .{}, true);
    try expectWritten("(width: calc(1px +))", "(width: calc(1px +))");
    try expectWritten("(width: calc(1s))", "(width: calc(1s))");
    try expectWritten("(min-width: 1px) and ]", "not all");
    try expectWritten("(\u{0}color)", "(\u{FFFD}color)");
    try expectMatch("(width: calc(1px / 0))", .{}, false);
}

test "a list read from values in a sheet keeps nothing of them" {
    const text = "@media screen and (min-width: calc(10em + 2px)), (bogus: 1) { a { b: c } }";
    var values = try syntax.read(test_memory, text, .{});
    var list: MediaList = undefined;
    {
        defer values.deinit(test_memory);
        // The prelude: past the at-keyword, up to the block.
        var end: u32 = 1;
        while (values.items()[end].kind != .open_curly) end = values.items()[end].end;
        list = try parse(test_memory, &values, .{ .start = 1, .end = end });
    }
    defer list.deinit(test_memory);
    var buffer: [256]u8 = undefined;
    var writer = Writer.fixed(&buffer);
    try serialize(&writer, &list);
    try testing.expectEqualStrings("screen and (min-width: calc(10em + 2px)), (bogus: 1)", writer.buffered());
    try testing.expect(try evaluate(&list, &.{}, test_memory));
    try testing.expect(!try evaluate(&list, &.{ .width = 100 }, test_memory));
    try testing.expect(!list.isEmpty());
}

test "sizes: the first entry whose condition holds, its length in pixels" {
    const desktop = Environment{};
    const narrow = Environment{ .width = 400, .height = 300 };
    const Case = struct { text: []const u8, env: Environment, px: ?f64 };
    const cases = [_]Case{
        .{ .text = "", .env = desktop, .px = null },
        .{ .text = "300px", .env = desktop, .px = 300 },
        .{ .text = "(max-width: 600px) 200px, 50vw", .env = desktop, .px = 512 },
        .{ .text = "(max-width: 600px) 200px, 50vw", .env = narrow, .px = 200 },
        .{ .text = "(min-width: 1000px) and (orientation: landscape) calc(10em + 4px), 1px", .env = desktop, .px = 164 },
        .{ .text = "screen and (min-width: 1px) 10px, 20px", .env = desktop, .px = 20 },
        .{ .text = "-5px, 50%, auto, foo, (min-width: 1px) 7px", .env = desktop, .px = 7 },
        .{ .text = "(bogus) 9px, 0", .env = desktop, .px = 0 },
        .{ .text = "  2em  ", .env = desktop, .px = 32 },
    };
    for (cases) |case| {
        const got = try sourceSize(test_memory, case.text, &case.env);
        if (!std.meta.eql(got, case.px)) {
            std.debug.print("  sizes=\"{s}\": {any}, expected {any}\n", .{ case.text, got, case.px });
            return error.TestUnexpectedResult;
        }
    }
}
