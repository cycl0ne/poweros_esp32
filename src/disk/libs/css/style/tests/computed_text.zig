// SPDX-License-Identifier: MIT
//! A `css.Style`'s values written back as getComputedStyle answers them
//! (CSSOM's resolved values), for the host tests that hold the cascade
//! against web-platform-tests. css.library writes no CSS: this is the
//! tests' alone, as `serialize.zig` is for specified values.
//!
//! A value is written from the fields of its group: lengths in pixels,
//! numbers as CSSOM writes them, colours as CSS Color 4 serializes them,
//! keywords from the enums' names. Where CSSOM's resolved value is the
//! used value - a box's width, its margins and paddings, which a
//! percentage or `auto` leaves to the layout - the answer is that the
//! layout is needed (row 4), unless the box is not rendered.

const std = @import("std");
const css = @import("sdk").css;
const Writer = std.Io.Writer;
const properties = @import("../properties.zig");
const computed = @import("../computed.zig");
const cascade = @import("../cascade.zig");
const serialize = @import("../serialize.zig");
const values = @import("../values.zig");
const calc = @import("../calc.zig");
const matrix = @import("../matrix.zig");
const memory_module = @import("../memory.zig");
const anchors = @import("../anchors.zig");

pub const Error = Writer.Error || error{OutOfMemory};

pub const Written = enum {
    written,
    /// The resolved value is the used one, which only the layout knows.
    needs_layout,
    /// A property the cascade keeps no value of.
    not_kept,
};

/// The resolved value of a longhand: a logical one as the physical one
/// it stands for in the element's writing mode and direction. `parent`
/// is the parent's style, null at the root: whether the element is a
/// flex or grid item decides what `min-width: auto` resolves to.
pub fn write(out: *Writer, style: *const css.Style, parent: ?*const css.Style, property: properties.Id) Error!Written {
    const physical = cascade.physicalOf(property, style.text.writing_mode, style.text.direction);
    const name = properties.get(physical).name;
    if (std.mem.eql(u8, name, "min-width") or std.mem.eql(u8, name, "min-height")) {
        const size = if (name[4] == 'w') style.box.min_width else style.box.min_height;
        if (size.kind == .auto) return minimumAuto(out, style, parent);
    }
    const writer = writers.get(name) orelse return .not_kept;
    return writer(out, style);
}

/// `min-width: auto` and `min-height: auto`: CSS Sizing 3 resolves the
/// keyword to zero for CSS 2's boxes - blocks, inlines, inline blocks,
/// tables - and where no box is made; a flex or grid item answers
/// `auto`, its automatic minimum size - not a `-webkit-box`'s child,
/// which has none (1.28).
fn minimumAuto(out: *Writer, style: *const css.Style, parent: ?*const css.Style) Error!Written {
    const item = if (parent) |p|
        style.box.display.box == .normal and p.box.display.box == .normal and ((p.box.display.inside == .flex and !p.layout.webkit_box) or p.box.display.inside == .grid)
    else
        false;
    try out.writeAll(if (item) "auto" else "0px");
    return .written;
}

/// Whether the cascade keeps a value of a longhand.
pub fn kept(property: properties.Id) bool {
    const p = properties.get(property);
    if (p.logical) |l| return writers.get(l.physical[0]) != null;
    return writers.get(p.name) != null;
}

const Fn = *const fn (out: *Writer, style: *const css.Style) Error!Written;

// --- pieces -------------------------------------------------------------------------

fn number(out: *Writer, n: f64) Error!void {
    try values.writeNumber(out, n);
}

fn px(out: *Writer, n: f64) Error!void {
    try values.writeNumber(out, n);
    try out.writeAll("px");
}

/// An enum's value as its keyword: `_` written `-`.
fn keyword(out: *Writer, value: anytype) Error!void {
    // Blink's legacy keywords, `-webkit-center` and the like, with their
    // leading dash.
    if (std.mem.startsWith(u8, @tagName(value), "webkit_")) try out.writeByte('-');
    // Two words (1.44).
    if (@TypeOf(value) == css.BackgroundClip and value == .border_area_text) return out.writeAll("border-area text");
    for (@tagName(value)) |c| try out.writeByte(if (c == '_') '-' else c);
}

fn colourText(out: *Writer, c: css.Colour) Error!void {
    const plain = computed.toColour(c);
    try serialize.colourValue(out, null, &plain);
}

/// A length-percentage as its computed value: a length in pixels, a
/// percentage, their sum as `calc()` (the percentage first), or what the
/// layout is left to work out.
fn lengthPercentage(out: *Writer, lp: css.LengthPercentage) Error!void {
    try computed.writeLengthPercentage(out, lp);
}

/// A background's list, its items a comma apart; `initial` for the
/// initial value alone.
fn backgroundList(comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, comptime initial: []const u8, comptime item: fn (*Writer, T) Error!void) Fn {
    return &struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const bg = style.background;
            const count = @field(bg, count_name);
            if (count == 0) {
                try out.writeAll(initial);
                return .written;
            }
            for (@field(bg, list_name).?[0..count], 0..) |v, i| {
                if (i > 0) try out.writeAll(", ");
                try item(out, v);
            }
            return .written;
        }
    }.f;
}

fn backgroundImage(out: *Writer, image: css.BackgroundImage) Error!void {
    const url = image.url orelse return out.writeAll("none");
    try serialize.url(out, std.mem.span(url));
}

fn attachmentWord(out: *Writer, attachment: css.Attachment) Error!void {
    return keyword(out, attachment);
}

fn boxWord(out: *Writer, box: css.VisualBox) Error!void {
    return keyword(out, box);
}

/// A size: `cover`, `contain`, `auto` for two, else both sides.
fn backgroundSize(out: *Writer, size: css.BackgroundSize) Error!void {
    if (size.kind != .size) return keyword(out, size.kind);
    if (size.width.kind == .auto and size.height.kind == .auto) return out.writeAll("auto");
    for ([_]css.Size{ size.width, size.height }, 0..) |side, i| {
        if (i > 0) try out.writeByte(' ');
        if (side.kind == .auto) {
            try out.writeAll("auto");
        } else try lengthPercentage(out, side.value);
    }
}

/// Repeats: `repeat-x` and `repeat-y` for theirs, one word for two alike.
fn backgroundRepeat(out: *Writer, repeat: css.BackgroundRepeat) Error!void {
    if (repeat.x == .repeat and repeat.y == .no_repeat) return out.writeAll("repeat-x");
    if (repeat.x == .no_repeat and repeat.y == .repeat) return out.writeAll("repeat-y");
    try keyword(out, repeat.x);
    if (repeat.y == repeat.x) return;
    try out.writeByte(' ');
    try keyword(out, repeat.y);
}

/// A length-percentage whose resolved value is the used one: a length
/// alone is that, anything else the layout's.
fn usedLength(out: *Writer, style: *const css.Style, lp: css.LengthPercentage) Error!Written {
    if (lp.kind != .length and rendered(style)) return .needs_layout;
    try lengthPercentage(out, lp);
    return .written;
}

fn rendered(style: *const css.Style) bool {
    return style.box.display.box == .normal;
}

fn usedSize(out: *Writer, style: *const css.Style, size: css.Size) Error!Written {
    if (size.kind == .length_percentage) return usedLength(out, style, size.value);
    if (rendered(style)) return .needs_layout;
    return sizeText(out, size);
}

fn sizeText(out: *Writer, size: css.Size) Error!Written {
    switch (size.kind) {
        .length_percentage => try lengthPercentage(out, size.value),
        .fit_content_of => {
            try out.writeAll("fit-content(");
            try lengthPercentage(out, size.value);
            try out.writeByte(')');
        },
        else => try keyword(out, size.kind),
    }
    return .written;
}

fn string(out: *Writer, text: [*:0]const u8) Error!void {
    try serialize.string(out, std.mem.span(text));
}

fn urlOrNone(out: *Writer, address: ?[*:0]const u8) Error!Written {
    if (address) |a| try serialize.url(out, std.mem.span(a)) else try out.writeAll("none");
    return .written;
}

// --- writers by property --------------------------------------------------------------

/// An enum field written as its keyword.
fn keywordOf(comptime group: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try keyword(out, @field(@field(style, group).*, field));
            return .written;
        }
    }.f;
}

fn numberOf(comptime group: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try number(out, @field(@field(style, group).*, field));
            return .written;
        }
    }.f;
}

fn colourOf(comptime group: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try colourText(out, @field(@field(style, group).*, field));
            return .written;
        }
    }.f;
}

fn lpOf(comptime group: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try lengthPercentage(out, @field(@field(style, group).*, field));
            return .written;
        }
    }.f;
}

/// `rx` and `ry` (1.49): `auto`, or the length-percentage.
fn radiusOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            if (@field(style.shape.*, field ++ "_auto")) try out.writeAll("auto") else try lengthPercentage(out, @field(style.shape.*, field));
            return .written;
        }
    }.f;
}

/// `d` (1.49): `none`, or `path()` of the data as kept.
fn pathData(out: *Writer, style: *const css.Style) Error!Written {
    const data = style.shape.d orelse {
        try out.writeAll("none");
        return .written;
    };
    try out.writeAll("path(");
    try string(out, data);
    try out.writeByte(')');
    return .written;
}

fn urlOf(comptime group: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            return urlOrNone(out, @field(@field(style, group).*, field));
        }
    }.f;
}

fn sideOf(comptime field: []const u8, comptime i: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const value = @field(style.edges.*, field)[i];
            const T = @TypeOf(value);
            if (T == css.Size) return usedSize(out, style, value);
            if (T == css.LengthPercentage) return usedLength(out, style, value);
            if (T == f32) {
                try px(out, value);
            } else if (T == css.BorderStyle) {
                try keyword(out, value);
            } else if (T == css.Colour) {
                try colourText(out, value);
            } else if (T == css.Radius) {
                try lengthPercentage(out, value.horizontal);
                if (!std.meta.eql(value.horizontal, value.vertical)) {
                    try out.writeByte(' ');
                    try lengthPercentage(out, value.vertical);
                }
            }
            return .written;
        }
    }.f;
}

/// `top` and the others: an element that is not positioned (`position`
/// comes with row 6) answers the computed value.
fn insetOf(comptime i: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const size = style.position.inset[i];
            if (size.kind == .auto) {
                try out.writeAll("auto");
                return .written;
            }
            return sizeText(out, size);
        }
    }.f;
}

fn sizeOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const size = @field(style.box.*, field);
            // width and height answer the used size; the minimums and
            // maximums their computed ones.
            if (comptime std.mem.eql(u8, field, "width") or std.mem.eql(u8, field, "height")) return usedSize(out, style, size);
            return sizeText(out, size);
        }
    }.f;
}

fn fontFamily(out: *Writer, style: *const css.Style) Error!Written {
    const font = style.font;
    for (font.families[0..font.family_count], 0..) |family, i| {
        if (i > 0) try out.writeAll(", ");
        const name = std.mem.span(family.name);
        if (family.generic != .none) try out.writeAll(name) else try serialize.familyName(out, name);
    }
    return .written;
}

fn fontSize(out: *Writer, style: *const css.Style) Error!Written {
    try px(out, style.font.size);
    return .written;
}

fn fontStyle(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.font.style;
    switch (s.kind) {
        .normal, .italic => try keyword(out, s.kind),
        .oblique => {
            try out.writeAll("oblique");
            if (s.angle_given) {
                try out.writeByte(' ');
                try number(out, s.angle);
                try out.writeAll("deg");
            }
        },
    }
    return .written;
}

fn fontWidth(out: *Writer, style: *const css.Style) Error!Written {
    try number(out, style.font.width);
    try out.writeByte('%');
    return .written;
}

/// `normal`, or the used height of a line in pixels.
fn lineHeight(out: *Writer, style: *const css.Style) Error!Written {
    const lh = style.font.line_height;
    switch (lh.kind) {
        .normal => try out.writeAll("normal"),
        .number => try px(out, lh.value * style.font.size),
        .length => try px(out, lh.value),
    }
    return .written;
}

fn fontSizeAdjust(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.font.size_adjust;
    if (a.kind == .none) {
        try out.writeAll("none");
        return .written;
    }
    if (a.metric != .ex_height) {
        try keyword(out, a.metric);
        try out.writeByte(' ');
    }
    if (a.kind == .from_font) try out.writeAll("from-font") else try number(out, a.value);
    return .written;
}

/// A set of flags written as its keywords in the grammar's order;
/// `normal` for none.
fn flagWords(out: *Writer, flags: anytype, words: []const struct { []const u8, []const u8 }) Error!Written {
    var any = false;
    for (words) |pair| {
        inline for (@typeInfo(@TypeOf(flags)).@"struct".fields) |f| {
            if (f.type == bool and std.mem.eql(u8, f.name, pair[0]) and @field(flags, f.name)) {
                if (any) try out.writeByte(' ');
                try out.writeAll(pair[1]);
                any = true;
            }
        }
    }
    if (!any) try out.writeAll("normal");
    return .written;
}

fn variantLigatures(out: *Writer, style: *const css.Style) Error!Written {
    return flagWords(out, style.font.variant_ligatures, &.{
        .{ "none", "none" },
        .{ "common", "common-ligatures" },
        .{ "no_common", "no-common-ligatures" },
        .{ "discretionary", "discretionary-ligatures" },
        .{ "no_discretionary", "no-discretionary-ligatures" },
        .{ "historical", "historical-ligatures" },
        .{ "no_historical", "no-historical-ligatures" },
        .{ "contextual", "contextual" },
        .{ "no_contextual", "no-contextual" },
    });
}

fn variantNumeric(out: *Writer, style: *const css.Style) Error!Written {
    return flagWords(out, style.font.variant_numeric, &.{
        .{ "lining_nums", "lining-nums" },
        .{ "oldstyle_nums", "oldstyle-nums" },
        .{ "proportional_nums", "proportional-nums" },
        .{ "tabular_nums", "tabular-nums" },
        .{ "diagonal_fractions", "diagonal-fractions" },
        .{ "stacked_fractions", "stacked-fractions" },
        .{ "ordinal", "ordinal" },
        .{ "slashed_zero", "slashed-zero" },
    });
}

fn variantEastAsian(out: *Writer, style: *const css.Style) Error!Written {
    return flagWords(out, style.font.variant_east_asian, &.{
        .{ "jis78", "jis78" },
        .{ "jis83", "jis83" },
        .{ "jis90", "jis90" },
        .{ "jis04", "jis04" },
        .{ "simplified", "simplified" },
        .{ "traditional", "traditional" },
        .{ "full_width", "full-width" },
        .{ "proportional_width", "proportional-width" },
        .{ "ruby", "ruby" },
    });
}

fn variantAlternates(out: *Writer, style: *const css.Style) Error!Written {
    if (style.font.variant_alternates) |text| try out.writeAll(std.mem.span(text)) else try out.writeAll("normal");
    return .written;
}

fn variationSettings(out: *Writer, style: *const css.Style) Error!Written {
    const font = style.font;
    if (font.variation_count == 0) {
        try out.writeAll("normal");
        return .written;
    }
    for (font.variations.?[0..font.variation_count], 0..) |axis, i| {
        if (i > 0) try out.writeAll(", ");
        try serialize.string(out, &axis.tag);
        try out.writeByte(' ');
        try number(out, axis.value);
    }
    return .written;
}

/// `font-feature-settings`: its own features, not the alternates'.
fn featureSettings(out: *Writer, style: *const css.Style) Error!Written {
    const font = style.font;
    var any = false;
    if (font.features) |list| for (list[0..font.feature_count]) |feature| {
        if (feature.alternate) continue;
        if (any) try out.writeAll(", ");
        any = true;
        try serialize.string(out, &feature.tag);
        if (feature.value != 1) try out.print(" {d}", .{feature.value});
    };
    if (!any) try out.writeAll("normal");
    return .written;
}

fn languageOverride(out: *Writer, style: *const css.Style) Error!Written {
    if (style.font.language_override) |tag| try string(out, tag) else try out.writeAll("normal");
    return .written;
}

fn fontPalette(out: *Writer, style: *const css.Style) Error!Written {
    const palette = style.font.palette;
    switch (palette.kind) {
        .custom => try serialize.identifier(out, std.mem.span(palette.name.?)),
        else => try keyword(out, palette.kind),
    }
    return .written;
}

fn textTransform(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.text.text_transform;
    var any = false;
    if (t.kind != .none) {
        try keyword(out, t.kind);
        any = true;
    }
    if (t.full_width) {
        if (any) try out.writeByte(' ');
        try out.writeAll("full-width");
        any = true;
    }
    if (t.full_size_kana) {
        if (any) try out.writeByte(' ');
        try out.writeAll("full-size-kana");
        any = true;
    }
    if (!any) try out.writeAll("none");
    return .written;
}

fn textIndent(out: *Writer, style: *const css.Style) Error!Written {
    const indent = style.text.text_indent;
    try lengthPercentage(out, indent.value);
    if (indent.hanging) try out.writeAll(" hanging");
    if (indent.each_line) try out.writeAll(" each-line");
    return .written;
}

/// `normal` for no spacing at all, as the browsers answer it.
fn letterSpacing(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.text.letter_spacing;
    if (s.normal or (s.value.kind == .length and s.value.px == 0)) {
        try out.writeAll("normal");
        return .written;
    }
    try lengthPercentage(out, s.value);
    return .written;
}

fn tabSize(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.text.tab_size;
    if (t.is_length) try px(out, t.value) else try number(out, t.value);
    return .written;
}

fn hyphenateCharacter(out: *Writer, style: *const css.Style) Error!Written {
    if (style.text.hyphenate_character) |text| try string(out, text) else try out.writeAll("auto");
    return .written;
}

/// The three as `auto` or a number, the third left out where it is the
/// second's, and then a second `auto` (1.24).
fn hyphenateLimitChars(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.text.hyphenate_limit_chars;
    var list = [3]u16{ l.word, l.before, l.after };
    var n: usize = 3;
    if (list[2] == list[1]) n = 2;
    if (n == 2 and list[1] == 0) n = 1;
    for (list[0..n], 0..) |v, i| {
        if (i > 0) try out.writeByte(' ');
        if (v == 0) try out.writeAll("auto") else try out.print("{d}", .{v});
    }
    return .written;
}

fn underlinePosition(out: *Writer, style: *const css.Style) Error!Written {
    const p = style.text.text_underline_position;
    var any = false;
    inline for (.{ .{ "from_font", "from-font" }, .{ "under", "under" }, .{ "left", "left" }, .{ "right", "right" } }) |pair| {
        if (@field(p, pair[0])) {
            if (any) try out.writeByte(' ');
            try out.writeAll(pair[1]);
            any = true;
        }
    }
    if (!any) try out.writeAll("auto");
    return .written;
}

/// `none`, the string, or the shape - `open` before it where it is
/// open; filled is not written (1.21).
fn emphasisStyle(out: *Writer, style: *const css.Style) Error!Written {
    const e = style.text.text_emphasis_style;
    if (e.shape == .string) {
        try string(out, e.string orelse "");
        return .written;
    }
    if (e.open and e.shape != .none) try out.writeAll("open ");
    try keyword(out, e.shape);
    return .written;
}

/// `auto`, or over or under with `left` after it - `right` is not
/// written (1.21).
fn emphasisPosition(out: *Writer, style: *const css.Style) Error!Written {
    const p = style.text.text_emphasis_position;
    if (p.auto) {
        try out.writeAll("auto");
        return .written;
    }
    try out.writeAll(if (p.under) "under" else "over");
    if (p.left) try out.writeAll(" left");
    return .written;
}

/// The integer it computes to (1.26).
fn mathDepth(out: *Writer, style: *const css.Style) Error!Written {
    try out.print("{d}", .{style.text.math_depth});
    return .written;
}

fn underlineOffset(out: *Writer, style: *const css.Style) Error!Written {
    const o = style.text.text_underline_offset;
    if (o.auto) try out.writeAll("auto") else try lengthPercentage(out, o.value);
    return .written;
}

/// The schemes as they compute, `only` after them (CSS Color Adjust 1).
fn colorScheme(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.text.color_scheme;
    const names = s.names orelse {
        try out.writeAll("normal");
        return .written;
    };
    try out.writeAll(std.mem.span(names));
    if (s.only) try out.writeAll(" only");
    return .written;
}

fn quotes(out: *Writer, style: *const css.Style) Error!Written {
    const q = style.text.quotes;
    switch (q.kind) {
        .auto, .none, .match_parent => try keyword(out, q.kind),
        .list => for (q.strings.?[0..q.count], 0..) |text, i| {
            if (i > 0) try out.writeByte(' ');
            try string(out, text);
        },
    }
    return .written;
}

fn listStyleType(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.list.list_style_type;
    switch (t.kind) {
        .none => try out.writeAll("none"),
        .string => try string(out, t.name),
        .counter_style => {
            // A `symbols()` kept as written back (since 1.41).
            const name = std.mem.span(t.name);
            if (std.mem.startsWith(u8, name, "symbols(")) try out.writeAll(name) else try serialize.identifier(out, name);
        },
    }
    return .written;
}

fn paintOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const paint = @field(style.painting.*, field);
            switch (paint.kind) {
                .none => try out.writeAll("none"),
                .colour => try colourText(out, paint.colour),
                .url => {
                    try serialize.url(out, std.mem.span(paint.url.?));
                    switch (paint.fallback) {
                        .not_given => {},
                        .none => try out.writeAll(" none"),
                        .colour => {
                            try out.writeByte(' ');
                            try colourText(out, paint.colour);
                        },
                    }
                },
                .context_fill => try out.writeAll("context-fill"),
                .context_stroke => try out.writeAll("context-stroke"),
            }
            return .written;
        }
    }.f;
}

fn dashArray(out: *Writer, style: *const css.Style) Error!Written {
    const p = style.painting;
    if (p.dash_count == 0) {
        try out.writeAll("none");
        return .written;
    }
    for (p.stroke_dasharray.?[0..p.dash_count], 0..) |lp, i| {
        if (i > 0) try out.writeAll(", ");
        try lengthPercentage(out, lp);
    }
    return .written;
}

/// `normal`, or the parts as far as they differ from the order the rest
/// would take by themselves.
fn paintOrder(out: *Writer, style: *const css.Style) Error!Written {
    const order = style.painting.paint_order;
    if (style.painting.paint_order_normal) {
        try out.writeAll("normal");
        return .written;
    }
    // The first part, and the second unless the last two are in their
    // own order.
    try keyword(out, order[0]);
    if (@intFromEnum(order[1]) > @intFromEnum(order[2])) {
        try out.writeByte(' ');
        try keyword(out, order[1]);
    }
    return .written;
}

fn display(out: *Writer, style: *const css.Style) Error!Written {
    const d = style.box.display;
    switch (d.box) {
        .none, .contents => {
            try keyword(out, d.box);
            return .written;
        },
        .normal => {},
    }
    if (d.internal != .none) {
        try keyword(out, d.internal);
        return .written;
    }
    if (d.list_item) {
        if (d.outside != .block) {
            try keyword(out, d.outside);
            try out.writeByte(' ');
        }
        if (d.inside != .flow) {
            try keyword(out, d.inside);
            try out.writeByte(' ');
        }
        try out.writeAll("list-item");
        return .written;
    }
    if (d.outside == .run_in and d.inside != .flow) {
        try out.writeAll("run-in ");
        try keyword(out, d.inside);
        return .written;
    }
    const text: []const u8 = switch (d.inside) {
        .flow => switch (d.outside) {
            .block => "block",
            .@"inline" => "inline",
            .run_in => "run-in",
        },
        .flow_root => switch (d.outside) {
            .block => "flow-root",
            .@"inline" => "inline-block",
            .run_in => "run-in flow-root",
        },
        .table => if (d.outside == .@"inline") "inline-table" else "table",
        .flex => if (d.outside == .@"inline") "inline-flex" else "flex",
        .grid => if (d.outside == .@"inline") "inline-grid" else "grid",
        .ruby => if (d.outside == .@"inline") "ruby" else "block ruby",
        .math => if (d.outside == .@"inline") "math" else "block math",
    };
    try out.writeAll(text);
    return .written;
}

fn aspectRatio(out: *Writer, style: *const css.Style) Error!Written {
    const r = style.box.aspect_ratio;
    if (r.auto) try out.writeAll("auto");
    if (r.width != 0 or r.height != 0 or !r.auto) {
        if (r.auto) try out.writeByte(' ');
        try number(out, r.width);
        try out.writeAll(" / ");
        try number(out, r.height);
    }
    return .written;
}

fn alignContent(out: *Writer, style: *const css.Style) Error!Written {
    if (style.layout.align_content_overflow != .none) {
        try keyword(out, style.layout.align_content_overflow);
        try out.writeByte(' ');
    }
    switch (style.box.align_content) {
        .first_baseline => try out.writeAll("baseline"),
        .last_baseline => try out.writeAll("last baseline"),
        // `flex-start` and `flex-end` by Chrome 158's names for them.
        .flex_start, .flow_start => try out.writeAll("flow-start"),
        .flex_end, .flow_end => try out.writeAll("flow-end"),
        else => |v| try keyword(out, v),
    }
    return .written;
}

fn verticalAlign(out: *Writer, style: *const css.Style) Error!Written {
    const v = style.box.vertical_align;
    if (v.kind == .length) try lengthPercentage(out, v.value) else try keyword(out, v.kind);
    return .written;
}

fn decorationLine(out: *Writer, style: *const css.Style) Error!Written {
    const line = style.box.text_decoration_line;
    var any = false;
    inline for (.{ .{ "underline", "underline" }, .{ "overline", "overline" }, .{ "line_through", "line-through" }, .{ "blink", "blink" }, .{ "spelling_error", "spelling-error" }, .{ "grammar_error", "grammar-error" } }) |pair| {
        if (@field(line, pair[0])) {
            if (any) try out.writeByte(' ');
            try out.writeAll(pair[1]);
            any = true;
        }
    }
    if (!any) try out.writeAll("none");
    return .written;
}

fn decorationThickness(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.box.text_decoration_thickness;
    switch (t.kind) {
        .auto, .from_font => try keyword(out, t.kind),
        .length => try lengthPercentage(out, t.value),
    }
    return .written;
}

/// `text-decoration-inset` (1.43): `auto`, or the start's and the end's,
/// one where they are the same, as Chrome 159 writes it.
fn decorationInset(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.box.text_decoration_inset;
    if (t.auto) {
        try out.writeAll("auto");
        return .written;
    }
    try lengthPercentage(out, t.start);
    if (!std.meta.eql(t.start, t.end)) {
        try out.writeByte(' ');
        try lengthPercentage(out, t.end);
    }
    return .written;
}

/// The used origin in pixels: a percentage is of the box, which the
/// layout knows.
fn transformOrigin(out: *Writer, style: *const css.Style) Error!Written {
    const o = style.box.transform_origin;
    if (o.x.kind != .length or o.y.kind != .length) return .needs_layout;
    try px(out, o.x.px);
    try out.writeByte(' ');
    try px(out, o.y.px);
    if (o.z != 0) {
        try out.writeByte(' ');
        try px(out, o.z);
    }
    return .written;
}

/// `none`, or the functions made one `matrix()` (CSS Transforms 1's
/// resolved value) - or one `matrix3d()` where what they come to is not
/// two-dimensional (CSS Transforms 2); a translation by a percentage is
/// of the box, which the layout knows.
fn transform(out: *Writer, style: *const css.Style) Error!Written {
    const box = style.box;
    if (box.transform_count == 0) {
        try out.writeAll("none");
        return .written;
    }
    for (box.transforms.?[0..box.transform_count]) |t| switch (t.kind) {
        .matrix, .translate, .scale, .rotate, .skew => {},
        else => return transformDeep(out, box.transforms.?[0..box.transform_count]),
    };
    // a c e / b d f, each function multiplied in on the right.
    var m = [6]f64{ 1, 0, 0, 1, 0, 0 };
    for (box.transforms.?[0..box.transform_count]) |t| {
        const radians = std.math.pi / 180.0;
        const f: [6]f64 = switch (t.kind) {
            .matrix => .{ t.values[0], t.values[1], t.values[2], t.values[3], t.values[4], t.values[5] },
            .translate => blk: {
                if (t.x.kind != .length or t.y.kind != .length) return .needs_layout;
                break :blk .{ 1, 0, 0, 1, t.x.px, t.y.px };
            },
            .scale => .{ t.values[0], 0, 0, t.values[1], 0, 0 },
            .rotate => .{ @cos(t.values[0] * radians), @sin(t.values[0] * radians), -@sin(t.values[0] * radians), @cos(t.values[0] * radians), 0, 0 },
            .skew => .{ 1, @tan(t.values[1] * radians), @tan(t.values[0] * radians), 1, 0, 0 },
            else => unreachable,
        };
        m = .{
            m[0] * f[0] + m[2] * f[1],
            m[1] * f[0] + m[3] * f[1],
            m[0] * f[2] + m[2] * f[3],
            m[1] * f[2] + m[3] * f[3],
            m[0] * f[4] + m[2] * f[5] + m[4],
            m[1] * f[4] + m[3] * f[5] + m[5],
        };
    }
    try out.writeAll("matrix(");
    for (m, 0..) |n, i| {
        if (i > 0) try out.writeAll(", ");
        try number(out, n);
    }
    try out.writeByte(')');
    return .written;
}

/// A list with a three-dimensional function in it: its 4x4 matrix,
/// `matrix()` where that is two-dimensional.
fn transformDeep(out: *Writer, list: []const css.Transform) Error!Written {
    const m = matrix.ofList(list) orelse return .needs_layout;
    const two = matrix.is2d(m);
    try out.writeAll(if (two) "matrix(" else "matrix3d(");
    const picked = [_]usize{ 0, 1, 4, 5, 12, 13 };
    for (0..if (two) picked.len else m.len) |i| {
        if (i > 0) try out.writeAll(", ");
        try number(out, m[if (two) picked[i] else i]);
    }
    try out.writeByte(')');
    return .written;
}

/// `none` or a length.
fn perspective(out: *Writer, style: *const css.Style) Error!Written {
    const p = style.effects.perspective;
    if (p.none) try out.writeAll("none") else try px(out, p.length);
    return .written;
}

/// `clip` (1.42): `auto`, or `rect()` of its edges in pixels by commas.
fn clipRect(out: *Writer, style: *const css.Style) Error!Written {
    const c = style.effects.clip;
    if (c.auto) {
        try out.writeAll("auto");
        return .written;
    }
    try out.writeAll("rect(");
    for (0..4) |i| {
        if (i > 0) try out.writeAll(", ");
        if (c.edge_auto[i]) try out.writeAll("auto") else try px(out, c.edges[i]);
    }
    try out.writeByte(')');
    return .written;
}

/// The used origin in pixels, as `transform-origin`'s.
fn perspectiveOrigin(out: *Writer, style: *const css.Style) Error!Written {
    const o = style.effects.perspective_origin;
    if (o.x.kind != .length or o.y.kind != .length) return .needs_layout;
    try px(out, o.x.px);
    try out.writeByte(' ');
    try px(out, o.y.px);
    return .written;
}

fn filter(out: *Writer, style: *const css.Style) Error!Written {
    return filterText(out, style.box.filter_count, style.box.filters);
}

fn filterText(out: *Writer, count: u32, filters: ?[*]const css.Filter) Error!Written {
    if (count == 0) {
        try out.writeAll("none");
        return .written;
    }
    for (filters.?[0..count], 0..) |f, i| {
        if (i > 0) try out.writeByte(' ');
        switch (f.kind) {
            .url => try serialize.url(out, std.mem.span(f.url.?)),
            .blur => {
                try out.writeAll("blur(");
                try px(out, f.amount);
                try out.writeByte(')');
            },
            .hue_rotate => {
                try out.writeAll("hue-rotate(");
                try number(out, f.amount);
                try out.writeAll("deg)");
            },
            .drop_shadow => {
                try out.writeAll("drop-shadow(");
                try colourText(out, f.colour);
                try out.writeByte(' ');
                try px(out, f.x);
                try out.writeByte(' ');
                try px(out, f.y);
                try out.writeByte(' ');
                try px(out, f.blur);
                try out.writeByte(')');
            },
            else => {
                try keyword(out, f.kind);
                try out.writeByte('(');
                try number(out, f.amount);
                try out.writeByte(')');
            },
        }
    }
    return .written;
}

fn identsOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            if (@field(style.box.*, field)) |text| try out.writeAll(std.mem.span(text)) else try out.writeAll("none");
            return .written;
        }
    }.f;
}

fn baselineShift(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.shape;
    if (s.baseline_shift == .length) try lengthPercentage(out, s.baseline_shift_value) else try keyword(out, s.baseline_shift);
    return .written;
}

fn content(out: *Writer, style: *const css.Style) Error!Written {
    const g = style.generated;
    switch (g.content) {
        .normal, .none => {
            try keyword(out, g.content);
            return .written;
        },
        .list => {},
    }
    const pictures = style.effects.content_images;
    for (g.content_items.?[0..g.content_count], 0..) |item, i| {
        if (i > 0) try out.writeByte(' ');
        switch (item.kind) {
            .string => try string(out, item.text),
            .url => if (pictures != null and i < style.effects.content_image_count and pictures.?[i].kind != .none) {
                try imageText(out, pictures.?[i]);
            } else try serialize.url(out, std.mem.span(item.text)),
            .counter, .counters => {
                try out.writeAll(if (item.kind == .counter) "counter(" else "counters(");
                try serialize.identifier(out, std.mem.span(item.text));
                if (item.kind == .counters) {
                    try out.writeAll(", ");
                    try string(out, item.separator);
                }
                const counter_style = std.mem.span(item.style);
                if (!std.mem.eql(u8, counter_style, "decimal")) {
                    try out.writeAll(", ");
                    try serialize.identifier(out, counter_style);
                }
                try out.writeByte(')');
            },
            .attr => {
                try out.writeAll("attr(");
                try serialize.identifier(out, std.mem.span(item.text));
                try out.writeByte(')');
            },
            else => try keyword(out, item.kind),
        }
    }
    if (g.content_alt) |alt| {
        try out.writeAll(" / ");
        try string(out, alt);
    }
    return .written;
}

fn countersOf(comptime count: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const g = style.generated;
            const n = @field(g.*, count);
            if (n == 0) {
                try out.writeAll("none");
                return .written;
            }
            for (@field(g.*, field).?[0..n], 0..) |counter, i| {
                if (i > 0) try out.writeByte(' ');
                if (counter.reversed) {
                    try out.writeAll("reversed(");
                    try serialize.identifier(out, std.mem.span(counter.name));
                    try out.writeByte(')');
                    if (!counter.value_given) continue;
                } else try serialize.identifier(out, std.mem.span(counter.name));
                try out.print(" {d}", .{counter.value});
            }
            return .written;
        }
    }.f;
}

// --- the layout (css.library 1.7) -------------------------------------------------------

fn integer(out: *Writer, n: i32) Error!void {
    try out.print("{d}", .{n});
}

fn zIndex(out: *Writer, style: *const css.Style) Error!Written {
    if (style.layout.z_index_auto) try out.writeAll("auto") else try integer(out, style.layout.z_index);
    return .written;
}

/// `order`: all its digits, as web-platform-tests expect (Chrome 158
/// writes it as a number, 2147483647 as 2.14748e+09).
/// `flex-wrap` (1.43): with `balance`, `wrap` unsaid.
fn flexWrap(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.layout;
    try out.writeAll(if (!l.flex_wrap_balance) switch (l.flex_wrap) {
        .nowrap => "nowrap",
        .wrap => "wrap",
        .wrap_reverse => "wrap-reverse",
    } else if (l.flex_wrap == .wrap_reverse) "wrap-reverse balance" else "balance");
    return .written;
}

fn flexLineCount(out: *Writer, style: *const css.Style) Error!Written {
    try out.print("{d}", .{style.layout.flex_line_count});
    return .written;
}

fn flexOrder(out: *Writer, style: *const css.Style) Error!Written {
    try integer(out, style.layout.order);
    return .written;
}

fn willChange(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.layout.will_change.names) |n| std.mem.span(n) else "auto");
    return .written;
}

fn borderSpacing(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.layout.border_spacing;
    try px(out, s[0]);
    if (s[1] != s[0]) {
        try out.writeByte(' ');
        try px(out, s[1]);
    }
    return .written;
}

fn flexBasis(out: *Writer, style: *const css.Style) Error!Written {
    return sizeText(out, style.layout.flex_basis);
}

fn alignmentText(out: *Writer, a: css.Alignment) Error!void {
    if (a.legacy) try out.writeAll("legacy ");
    if (a.overflow != .none) {
        try keyword(out, a.overflow);
        try out.writeByte(' ');
    }
    switch (a.kind) {
        .last_baseline => try out.writeAll("last baseline"),
        // `flex-start` and `flex-end` by Chrome 158's names for them.
        .flex_start, .flow_start => try out.writeAll("flow-start"),
        .flex_end, .flow_end => try out.writeAll("flow-end"),
        else => try keyword(out, a.kind),
    }
}

fn alignmentOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try alignmentText(out, @field(style.layout.*, field));
            return .written;
        }
    }.f;
}

fn gapOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const gap = @field(style.layout.*, field);
            if (gap.normal) try out.writeAll("normal") else try lengthPercentage(out, gap.value);
            return .written;
        }
    }.f;
}

// --- grids (1.10) ----------------------------------------------------------------

fn trackBreadth(out: *Writer, b: css.TrackBreadth) Error!void {
    switch (b.kind) {
        .auto => try out.writeAll("auto"),
        .min_content => try out.writeAll("min-content"),
        .max_content => try out.writeAll("max-content"),
        .flex => {
            try number(out, b.fr);
            try out.writeAll("fr");
        },
        .length_percentage => try lengthPercentage(out, b.value),
    }
}

fn trackSize(out: *Writer, size: css.TrackSize) Error!void {
    switch (size.kind) {
        .breadth => try trackBreadth(out, size.min),
        .minmax => {
            try out.writeAll("minmax(");
            try trackBreadth(out, size.min);
            try out.writeAll(", ");
            try trackBreadth(out, size.max);
            try out.writeByte(')');
        },
        .fit_content => {
            try out.writeAll("fit-content(");
            try trackBreadth(out, size.max);
            try out.writeByte(')');
        },
    }
}

/// A track list as its computed value is written: `repeat()` kept, each
/// length in pixels.
fn trackList(out: *Writer, list: css.TrackList) Error!void {
    if (list.kind == .none) return out.writeAll("none");
    var spaced = false;
    if (list.kind == .subgrid) {
        try out.writeAll("subgrid");
        spaced = true;
    }
    const items = if (list.items) |i| i[0..list.count] else &[_]css.TrackItem{};
    for (items) |item| {
        if (item.kind == .repeat_end) {
            try out.writeByte(')');
            spaced = true;
            continue;
        }
        if (spaced) try out.writeByte(' ');
        spaced = true;
        switch (item.kind) {
            .size => try trackSize(out, item.size),
            .names => {
                try out.writeByte('[');
                const names = if (item.names) |n| n[0..item.name_count] else &[_][*:0]const u8{};
                for (names, 0..) |name, i| {
                    if (i > 0) try out.writeByte(' ');
                    try serialize.identifier(out, std.mem.span(name));
                }
                try out.writeByte(']');
            },
            .repeat => {
                try out.writeAll("repeat(");
                switch (item.repeat) {
                    .count => try out.print("{d}", .{item.times}),
                    .auto_fill => try out.writeAll("auto-fill"),
                    .auto_fit => try out.writeAll("auto-fit"),
                }
                try out.writeAll(", ");
                spaced = false;
            },
            .repeat_end => unreachable,
        }
    }
}

/// A grid container's tracks resolve to their used sizes, which only the
/// layout knows; another box's are its computed value.
fn trackListOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const d = style.box.display;
            if (d.box == .normal and d.inside == .grid) return .needs_layout;
            try trackList(out, @field(style.grid.*, field));
            return .written;
        }
    }.f;
}

fn templateAreas(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.grid.template_areas;
    if (a.rows == 0) {
        try out.writeAll("none");
        return .written;
    }
    const areas = if (a.areas) |list| list[0..a.count] else &[_]css.GridArea{};
    for (0..a.rows) |r| {
        if (r > 0) try out.writeByte(' ');
        try out.writeByte('"');
        for (0..a.columns) |c| {
            if (c > 0) try out.writeByte(' ');
            const line_r = r + 1;
            const line_c = c + 1;
            const name: []const u8 = for (areas) |area| {
                if (line_r >= area.row_start and line_r < area.row_end and line_c >= area.column_start and line_c < area.column_end) break std.mem.span(area.name);
            } else ".";
            try out.writeAll(name);
        }
        try out.writeByte('"');
    }
    return .written;
}

fn autoTracksOf(comptime count: []const u8, comptime list: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const n = @field(style.grid.*, count);
            const sizes = @field(style.grid.*, list) orelse {
                try out.writeAll("auto");
                return .written;
            };
            for (sizes[0..n], 0..) |size, i| {
                if (i > 0) try out.writeByte(' ');
                try trackSize(out, size);
            }
            return .written;
        }
    }.f;
}

fn autoFlow(out: *Writer, style: *const css.Style) Error!Written {
    const g = style.grid;
    if (g.auto_flow_column) {
        try out.writeAll(if (g.auto_flow_dense) "column dense" else "column");
    } else try out.writeAll(if (g.auto_flow_dense) "dense" else "row");
    return .written;
}

fn gridLineOf(comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const line: css.GridLine = @field(style.grid.*, field);
            switch (line.kind) {
                .auto => try out.writeAll("auto"),
                .line => {
                    if (line.number != 0) try out.print("{d}", .{line.number});
                    if (line.name) |name| {
                        if (line.number != 0) try out.writeByte(' ');
                        try serialize.identifier(out, std.mem.span(name));
                    }
                },
                .span => {
                    try out.writeAll("span");
                    if (line.number != 1 or line.name == null) try out.print(" {d}", .{line.number});
                    if (line.name) |name| {
                        try out.writeByte(' ');
                        try serialize.identifier(out, std.mem.span(name));
                    }
                },
            }
            return .written;
        }
    }.f;
}

fn boxOrient(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.layout.webkit_box_orient_vertical) "vertical" else "horizontal");
    return .written;
}

fn boxDirection(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.layout.webkit_box_reverse) "reverse" else "normal");
    return .written;
}

/// `-webkit-box-ordinal-group`: Blink's unsigned integer, written as a
/// number (2147483648 as 2.14748e+09).
fn boxOrdinalGroup(out: *Writer, style: *const css.Style) Error!Written {
    try number(out, @floatFromInt(style.layout.webkit_box_ordinal_group));
    return .written;
}

fn textOverflowSide(out: *Writer, side: css.TextOverflow) Error!void {
    if (side.kind == .string) try string(out, side.string orelse "") else try keyword(out, side.kind);
}

fn textOverflow(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.layout;
    try textOverflowSide(out, l.text_overflow[0]);
    if (l.text_overflow_pair) {
        try out.writeByte(' ');
        try textOverflowSide(out, l.text_overflow[1]);
    }
    return .written;
}

/// `initial-letter` (1.42) as Chrome 159 answers it: `normal`, the size,
/// then the sink given or the keyword (`3 2`, `2.5 drop`).
/// `margin-trim` (1.43): `none`, `block` for both block ends, else the
/// one.
fn marginTrimText(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.layout.margin_trim;
    try out.writeAll(if (t.block_start and t.block_end) "block" else if (t.block_start) "block-start" else if (t.block_end) "block-end" else "none");
    return .written;
}

/// A corner's shape (1.43) as Chrome 159 answers it: `superellipse()` of
/// its parameter, `infinity` and `-infinity` by name.
fn cornerShapeOf(comptime i: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const k = style.edges.corner_shape[i];
            try out.writeAll("superellipse(");
            if (std.math.isInf(k)) {
                try out.writeAll(if (k > 0) "infinity" else "-infinity");
            } else try number(out, k);
            try out.writeAll(")");
            return .written;
        }
    }.f;
}

fn initialLetter(out: *Writer, style: *const css.Style) Error!Written {
    const il = style.layout.initial_letter;
    if (il.size == 0) {
        try out.writeAll("normal");
        return .written;
    }
    try number(out, il.size);
    switch (il.sink_keyword) {
        .none => {},
        .given => try out.print(" {d}", .{il.sink}),
        .drop => try out.writeAll(" drop"),
        .raise => try out.writeAll(" raise"),
    }
    return .written;
}

fn maxLines(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.layout;
    if (l.max_lines == 0 and !l.max_lines_auto) {
        try out.writeAll("none");
        return .written;
    }
    if (l.max_lines != 0) try out.print("{d}", .{l.max_lines});
    if (l.max_lines_auto) try out.writeAll(if (l.max_lines != 0) " auto" else "auto");
    return .written;
}

fn blockEllipsis(out: *Writer, style: *const css.Style) Error!Written {
    const e = style.layout.block_ellipsis;
    if (e.kind == .string) try string(out, e.string orelse "") else try keyword(out, e.kind);
    return .written;
}

fn continueText(out: *Writer, style: *const css.Style) Error!Written {
    if (style.layout.@"continue" == .webkit_legacy) try out.writeAll("-webkit-legacy") else try keyword(out, style.layout.@"continue");
    return .written;
}

fn webkitLineClamp(out: *Writer, style: *const css.Style) Error!Written {
    const n = style.layout.webkit_line_clamp;
    if (n == 0) try out.writeAll("none") else try out.print("{d}", .{n});
    return .written;
}

fn overflowClipMargin(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.layout;
    if (l.overflow_clip_margin_box == .padding_box) {
        try px(out, l.overflow_clip_margin);
        return .written;
    }
    try keyword(out, l.overflow_clip_margin_box);
    if (l.overflow_clip_margin != 0) {
        try out.writeByte(' ');
        try px(out, l.overflow_clip_margin);
    }
    return .written;
}

fn scrollbarGutter(out: *Writer, style: *const css.Style) Error!Written {
    const g = style.layout.scrollbar_gutter;
    try out.writeAll(if (!g.stable) "auto" else if (g.both_edges) "stable both-edges" else "stable");
    return .written;
}

fn scrollbarColor(out: *Writer, style: *const css.Style) Error!Written {
    const l = style.layout;
    if (l.scrollbar_color_auto) {
        try out.writeAll("auto");
        return .written;
    }
    try colourText(out, l.scrollbar_thumb);
    try out.writeByte(' ');
    try colourText(out, l.scrollbar_track);
    return .written;
}

/// A position as two length-percentages from the top left corner.
fn positionText(out: *Writer, at: [2]css.LengthPercentage) Error!void {
    try lengthPercentage(out, at[0]);
    try out.writeByte(' ');
    try lengthPercentage(out, at[1]);
}

/// `border-radius`'s radii after `round`: the horizontal ones as few as
/// say them, and the vertical ones after a slash where they differ.
fn cornersText(out: *Writer, round: [4]css.Radius) Error!void {
    var h: [4]css.LengthPercentage = undefined;
    var v: [4]css.LengthPercentage = undefined;
    for (round, 0..) |r, i| {
        h[i] = r.horizontal;
        v[i] = r.vertical;
    }
    try fewest(out, h);
    if (!std.meta.eql(h, v)) {
        try out.writeAll(" / ");
        try fewest(out, v);
    }
}

fn fewest(out: *Writer, list: [4]css.LengthPercentage) Error!void {
    const eq = std.meta.eql;
    const n: usize = if (!eq(list[3], list[1])) 4 else if (!eq(list[2], list[0])) 3 else if (!eq(list[1], list[0])) 2 else 1;
    for (list[0..n], 0..) |lp, i| {
        if (i > 0) try out.writeByte(' ');
        try lengthPercentage(out, lp);
    }
}

fn radiusText(out: *Writer, kind: css.ShapeRadius, lp: css.LengthPercentage) Error!void {
    if (kind == .length) try lengthPercentage(out, lp) else try keyword(out, kind);
}

fn shapeCommand(out: *Writer, c: css.ShapeCommand) Error!void {
    try keyword(out, c.verb);
    if (c.verb == .close) return;
    try out.writeAll(if (c.by) " by " else " to ");
    switch (c.verb) {
        .hline, .vline => try lengthPercentage(out, c.point[0]),
        else => try positionText(out, c.point),
    }
    if (c.control_count > 0) {
        try out.writeAll(" with ");
        for (0..c.control_count) |k| {
            if (k > 0) try out.writeAll(" / ");
            try positionText(out, .{ c.control[k * 2], c.control[k * 2 + 1] });
            if (!c.control_absolute[k] and c.control_anchor[k] != .start) {
                try out.writeAll(" from ");
                try keyword(out, c.control_anchor[k]);
            }
        }
    }
    if (c.verb == .arc) {
        try out.writeAll(" of ");
        try lengthPercentage(out, c.radius[0]);
        if (c.radius_two or !std.meta.eql(c.radius[0], c.radius[1])) {
            try out.writeByte(' ');
            try lengthPercentage(out, c.radius[1]);
        }
        if (c.clockwise) try out.writeAll(" cw");
        if (c.large) try out.writeAll(" large");
        if (c.rotate != 0) {
            try out.writeAll(" rotate ");
            try number(out, c.rotate);
            try out.writeAll("deg");
        }
    }
}

/// `shape-outside` as CSS Shapes writes a computed basic shape: `rect()`
/// and `xywh()` as `inset()`, the reference box unless it is
/// `margin-box`, what is left at its default left out.
fn shapeOutside(out: *Writer, style: *const css.Style) Error!Written {
    const shape = style.layout.shape_outside;
    switch (shape.kind) {
        .none => {
            try out.writeAll("none");
            return .written;
        },
        .box => {
            try keyword(out, shape.box);
            return .written;
        },
        .image => {
            const image = style.effects.shape_outside_image;
            if (image.kind == .none) {
                try serialize.url(out, std.mem.span(shape.image.url orelse ""));
            } else try imageText(out, image);
            return .written;
        },
        else => try shapeText(out, shape),
    }
    if (shape.box != .margin_box) {
        try out.writeByte(' ');
        try keyword(out, shape.box);
    }
    return .written;
}

/// A basic shape as CSS Shapes writes it computed: `rect()` and `xywh()`
/// as `inset()`, what is left at its default left out.
fn shapeText(out: *Writer, shape: css.ShapeOutside) Error!void {
    switch (shape.kind) {
        .none, .box, .image => {},
        .inset => {
            try out.writeAll("inset(");
            try fewest(out, shape.lengths);
            if (shape.round_given) {
                const zero = [_]css.Radius{.{}} ** 4;
                if (!std.meta.eql(shape.round, zero)) {
                    try out.writeAll(" round ");
                    try cornersText(out, shape.round);
                }
            }
            try out.writeByte(')');
        },
        .circle, .ellipse => {
            try out.writeAll(if (shape.kind == .circle) "circle(" else "ellipse(");
            var any = false;
            const two = shape.kind == .ellipse;
            const default_radii = shape.radius[0] == .closest_side and (!two or shape.radius[1] == .closest_side);
            if (!default_radii) {
                try radiusText(out, shape.radius[0], shape.lengths[0]);
                if (two) {
                    try out.writeByte(' ');
                    try radiusText(out, shape.radius[1], shape.lengths[1]);
                }
                any = true;
            }
            if (shape.at_given) {
                if (any) try out.writeByte(' ');
                try out.writeAll("at ");
                try positionText(out, shape.at);
            }
            try out.writeByte(')');
        },
        .polygon => {
            try out.writeAll("polygon(");
            const round = shape.lengths[0].px != 0 or shape.lengths[0].kind != .length;
            if (shape.fill_rule == .evenodd) try out.writeAll(if (round) "evenodd " else "evenodd, ");
            if (round) {
                try out.writeAll("round ");
                try lengthPercentage(out, shape.lengths[0]);
                try out.writeAll(", ");
            }
            if (shape.points) |points| for (0..shape.point_count) |i| {
                if (i > 0) try out.writeAll(", ");
                try positionText(out, .{ points[i * 2], points[i * 2 + 1] });
            };
            try out.writeByte(')');
        },
        .path => {
            try out.writeAll("path(");
            if (shape.fill_rule == .evenodd) try out.writeAll("evenodd, ");
            try string(out, shape.path orelse "");
            try out.writeByte(')');
        },
        .shape => {
            try out.writeAll("shape(");
            if (shape.fill_rule == .evenodd) try out.writeAll("evenodd ");
            try out.writeAll("from ");
            if (shape.points) |points| try positionText(out, .{ points[0], points[1] });
            if (shape.commands) |commands| for (commands[0..shape.command_count]) |c| {
                try out.writeAll(", ");
                try shapeCommand(out, c);
            };
            try out.writeByte(')');
        },
    }
}

// --- the effects group (1.9) ------------------------------------------------------------

/// A picture as CSS Images 4 writes it computed: an address, a gradient,
/// `image-set()` with its resolutions in dots per pixel, `image()`.
fn imageText(out: *Writer, image: css.Image) Error!void {
    switch (image.kind) {
        .none => try out.writeAll("none"),
        .url => try serialize.url(out, std.mem.span(image.url orelse "")),
        .gradient => try gradientText(out, image.gradient.?.*),
        .image_set => {
            try out.writeAll("image-set(");
            if (image.options) |options| for (options[0..image.option_count], 0..) |option, i| {
                if (i > 0) try out.writeAll(", ");
                try imageText(out, option.image);
                try out.writeByte(' ');
                try number(out, option.resolution);
                try out.writeAll("dppx");
                if (option.type) |t| {
                    try out.writeAll(" type(");
                    try string(out, t);
                    try out.writeByte(')');
                }
            };
            try out.writeByte(')');
        },
        .colour => {
            try out.writeAll("image(");
            try colourText(out, image.colour);
            try out.writeByte(')');
        },
        // Its two pictures and the amount, a number (1.45).
        .cross_fade => {
            const cf = image.crossFade().?;
            try out.writeAll("-webkit-cross-fade(");
            try imageText(out, cf.from.*);
            try out.writeAll(", ");
            try imageText(out, cf.to.*);
            try out.writeAll(", ");
            try number(out, cf.amount);
            try out.writeByte(')');
        },
    }
}

fn isCentre(at: [2]css.LengthPercentage) bool {
    for (at) |lp| if (lp.kind != .percentage or lp.percent != 50) return false;
    return true;
}

/// A gradient as Blink writes it: what is the default left out - a
/// direction down, `ellipse farthest-corner`, a centre in the middle,
/// `from 0deg`, the space the stops would be mixed in anyway, the
/// shorter hue.
fn gradientText(out: *Writer, g: css.Gradient) Error!void {
    if (g.repeating) try out.writeAll("repeating-");
    try keyword(out, g.kind);
    try out.writeAll("-gradient(");
    var head = false;
    const Space = struct {
        fn put(o: *Writer, any: *bool) Error!void {
            if (any.*) try o.writeByte(' ');
            any.* = true;
        }
    };
    switch (g.kind) {
        .linear => if (g.corner != .none) {
            try Space.put(out, &head);
            try out.writeAll(switch (g.corner) {
                .top_left => "to left top",
                .top_right => "to right top",
                .bottom_right => "to right bottom",
                .bottom_left => "to left bottom",
                .none => unreachable,
            });
        } else if (g.angle != 180) {
            try Space.put(out, &head);
            if (g.to and (g.angle == 0 or g.angle == 90 or g.angle == 270)) {
                try out.writeAll(if (g.angle == 0) "to top" else if (g.angle == 90) "to right" else "to left");
            } else {
                try number(out, g.angle);
                try out.writeAll("deg");
            }
        },
        .radial => {
            if (g.extent == .size) {
                try Space.put(out, &head);
                try lengthPercentage(out, g.size[0]);
                if (!g.circle) {
                    try out.writeByte(' ');
                    try lengthPercentage(out, g.size[1]);
                }
            } else {
                if (g.circle) {
                    try Space.put(out, &head);
                    try out.writeAll("circle");
                }
                if (g.extent != .farthest_corner) {
                    try Space.put(out, &head);
                    try keyword(out, g.extent);
                }
            }
            if (!isCentre(g.at)) {
                try Space.put(out, &head);
                try out.writeAll("at ");
                try positionText(out, g.at);
            }
        },
        .conic => {
            if (g.angle != 0) {
                try Space.put(out, &head);
                try out.writeAll("from ");
                try number(out, g.angle);
                try out.writeAll("deg");
            }
            if (!isCentre(g.at)) {
                try Space.put(out, &head);
                try out.writeAll("at ");
                try positionText(out, g.at);
            }
        },
    }
    const stops = if (g.stops) |list| list[0..g.stop_count] else &[_]css.ColourStop{};
    var legacy = true;
    for (stops) |stop| if (!stop.hint and !stop.colour.legacy) {
        legacy = false;
    };
    const default_space: css.ColourSpace = if (legacy) .srgb else .oklab;
    if (g.space_given and (g.space != default_space or g.hue != .shorter)) {
        try Space.put(out, &head);
        try out.writeAll("in ");
        try keyword(out, g.space);
        if (g.hue != .shorter) {
            try out.writeByte(' ');
            try keyword(out, g.hue);
            try out.writeAll(" hue");
        }
    }
    for (stops, 0..) |stop, i| {
        if (i > 0 or head) try out.writeAll(", ");
        if (!stop.hint) try colourText(out, stop.colour);
        if (stop.given) {
            if (!stop.hint) try out.writeByte(' ');
            try stopPositionText(out, g.kind, stop.position);
        }
    }
    try out.writeByte(')');
}

fn stopPositionText(out: *Writer, kind: css.GradientKind, lp: css.LengthPercentage) Error!void {
    if (kind != .conic) return lengthPercentage(out, lp);
    switch (lp.kind) {
        .percentage => {
            try number(out, lp.percent);
            try out.writeByte('%');
        },
        .both => {
            try out.writeAll("calc(");
            try number(out, lp.percent);
            try out.writeAll(if (lp.px < 0) "% - " else "% + ");
            try number(out, @abs(lp.px));
            try out.writeAll("deg)");
        },
        else => {
            try number(out, lp.px);
            try out.writeAll("deg");
        },
    }
}

/// A list of the effects group, its items a comma apart; `initial` for
/// none.
fn effectsList(comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, comptime initial: []const u8, comptime item: fn (*Writer, T) Error!void) Fn {
    return &struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const fx = style.effects;
            const count = @field(fx, count_name);
            if (count == 0) {
                try out.writeAll(initial);
                return .written;
            }
            for (@field(fx, list_name).?[0..count], 0..) |v, i| {
                if (i > 0) try out.writeAll(", ");
                try item(out, v);
            }
            return .written;
        }
    }.f;
}

fn keywordItem(comptime T: type) fn (*Writer, T) Error!void {
    return struct {
        fn f(out: *Writer, v: T) Error!void {
            try keyword(out, v);
        }
    }.f;
}

fn backgroundImages(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.background_image_count == 0) {
        return backgroundList(css.BackgroundImage, "image_count", "images", "none", backgroundImage)(out, style);
    }
    return effectsList(css.Image, "background_image_count", "background_images", "none", imageText)(out, style);
}

fn backgroundClips(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.background_clip_count == 0) {
        return backgroundList(css.VisualBox, "clip_count", "clips", "border-box", boxWord)(out, style);
    }
    return effectsList(css.BackgroundClip, "background_clip_count", "background_clips", "border-box", keywordItem(css.BackgroundClip))(out, style);
}

fn listStyleImage(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.list_style_image.kind == .none) return urlOrNone(out, style.list.list_style_image);
    try imageText(out, style.effects.list_style_image);
    return .written;
}

fn boxShadow(out: *Writer, shadow: css.Shadow) Error!void {
    try colourText(out, shadow.colour);
    for ([_]f32{ shadow.x, shadow.y, shadow.blur, shadow.spread }) |v| {
        try out.writeByte(' ');
        try px(out, v);
    }
    if (shadow.inset) try out.writeAll(" inset");
}

fn textShadow(out: *Writer, shadow: css.Shadow) Error!void {
    try colourText(out, shadow.colour);
    for ([_]f32{ shadow.x, shadow.y, shadow.blur }) |v| {
        try out.writeByte(' ');
        try px(out, v);
    }
}

fn outlineColor(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.outline_color_auto) {
        try out.writeAll("auto");
    } else try colourText(out, style.effects.outline_color);
    return .written;
}

// --- the columns group (1.16) -----------------------------------------------------------

fn columnCount(out: *Writer, style: *const css.Style) Error!Written {
    if (style.columns.count == 0) try out.writeAll("auto") else try integer(out, @intCast(style.columns.count));
    return .written;
}

fn columnWidth(out: *Writer, style: *const css.Style) Error!Written {
    if (style.columns.width_auto) try out.writeAll("auto") else try px(out, style.columns.width);
    return .written;
}

fn columnHeight(out: *Writer, style: *const css.Style) Error!Written {
    if (style.columns.height_auto) try out.writeAll("auto") else try px(out, style.columns.height);
    return .written;
}

/// A rule list of the gaps group (1.42): its items a comma apart, its
/// `repeat(auto, ...)` as written; an integer `repeat()` is kept written
/// out, which Chrome 159 writes back as it was given. The initial value
/// for none.
fn gapList(comptime axis: []const u8, comptime kind: enum { width, style, colour }) Fn {
    return struct {
        fn item(out: *Writer, style: *const css.Style, v: anytype) Error!void {
            switch (kind) {
                .width => try px(out, v),
                .style => try keyword(out, v),
                .colour => {
                    var c = v;
                    computed.resolveCurrent(&c, style.text.color);
                    try colourText(out, c);
                },
            }
        }
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const rules = @field(style.gaps.*, axis);
            const list = switch (kind) {
                .width => rules.widths,
                .style => rules.styles,
                .colour => rules.colours,
            };
            if (list.count == 0) {
                switch (kind) {
                    .width => try px(out, 3),
                    .style => try out.writeAll("none"),
                    .colour => try colourText(out, style.text.color),
                }
                return .written;
            }
            const items = list.items.?[0..list.count];
            var i: usize = 0;
            while (i < items.len) : (i += 1) {
                if (i > 0) try out.writeAll(", ");
                if (list.auto_count > 0 and i == list.auto_at) {
                    try out.writeAll("repeat(auto, ");
                    for (items[i..][0..list.auto_count], 0..) |v, k| {
                        if (k > 0) try out.writeAll(", ");
                        try item(out, style, v);
                    }
                    try out.writeByte(')');
                    i += list.auto_count - 1;
                    continue;
                }
                try item(out, style, items[i]);
            }
            return .written;
        }
    }.f;
}

fn gapKeyword(comptime axis: []const u8, comptime field: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try keyword(out, @field(@field(style.gaps.*, axis), field));
            return .written;
        }
    }.f;
}

fn gapInset(comptime axis: []const u8, comptime which: []const u8, comptime end: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const given = @field(@field(style.gaps.*, axis), which)[end];
            if (given.overlap_join) try out.writeAll("overlap-join") else try lengthPercentage(out, given.value);
            return .written;
        }
    }.f;
}

fn columnSpan(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.columns.span_all) "all" else "none");
    return .written;
}

fn widowsText(out: *Writer, style: *const css.Style) Error!Written {
    try integer(out, @intCast(style.columns.widows));
    return .written;
}

fn orphansText(out: *Writer, style: *const css.Style) Error!Written {
    try integer(out, @intCast(style.columns.orphans));
    return .written;
}

fn decorationBreak(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.columns.decoration_clone) "clone" else "slice");
    return .written;
}

// --- the containment group (1.15) --------------------------------------------------------

/// `contain`: `strict` and `content` for their kinds, the rest in the
/// grammar's order.
fn containText(out: *Writer, style: *const css.Style) Error!Written {
    const bits = style.containment.contain;
    const strict = css.CSSCN_SIZE | css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT;
    const content_bits = css.CSSCN_LAYOUT | css.CSSCN_STYLE | css.CSSCN_PAINT;
    if (bits == 0) {
        try out.writeAll("none");
    } else if (bits == strict) {
        try out.writeAll("strict");
    } else if (bits == content_bits) {
        try out.writeAll("content");
    } else {
        const words = [_]struct { u32, []const u8 }{
            .{ css.CSSCN_SIZE, "size" },   .{ css.CSSCN_INLINE_SIZE, "inline-size" }, .{ css.CSSCN_LAYOUT, "layout" },
            .{ css.CSSCN_STYLE, "style" }, .{ css.CSSCN_PAINT, "paint" },
        };
        var first = true;
        for (words) |w| if (bits & w[0] != 0) {
            if (!first) try out.writeByte(' ');
            try out.writeAll(w[1]);
            first = false;
        };
    }
    return .written;
}

fn intrinsicOf(comptime index: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const size = if (index == 0) style.containment.intrinsic_width else style.containment.intrinsic_height;
            if (size.auto) try out.writeAll("auto ");
            if (size.none) try out.writeAll("none") else try px(out, size.length);
            return .written;
        }
    }.f;
}

fn containerNameText(out: *Writer, style: *const css.Style) Error!Written {
    const c = style.containment;
    const names = c.container_names orelse {
        try out.writeAll("none");
        return .written;
    };
    for (names[0..c.container_name_count], 0..) |name, i| {
        if (i > 0) try out.writeByte(' ');
        try serialize.identifier(out, std.mem.span(name));
    }
    return .written;
}

fn containerType(out: *Writer, style: *const css.Style) Error!Written {
    const c = style.containment;
    if (c.container_type != .normal) try keyword(out, c.container_type);
    if (c.container_anchored) {
        if (c.container_type != .normal) try out.writeByte(' ');
        try out.writeAll("anchored");
    } else if (c.container_type == .normal) try out.writeAll("normal");
    return .written;
}

// --- anchor positioning (1.42) ---------------------------------------------------------

fn anchorNames(out: *Writer, names: css.AnchorNames) Error!void {
    for (names.names.?[0..names.count], 0..) |name, i| {
        if (i > 0) try out.writeAll(", ");
        try serialize.identifier(out, std.mem.span(name));
    }
}

fn anchorName(out: *Writer, style: *const css.Style) Error!Written {
    const names = style.position.anchor_name;
    if (names.count == 0) try out.writeAll("none") else try anchorNames(out, names);
    return .written;
}

fn positionAnchor(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.position.position_anchor;
    if (a.kind == .name) try serialize.identifier(out, std.mem.span(a.name.?)) else try keyword(out, a.kind);
    return .written;
}

fn anchorScope(out: *Writer, style: *const css.Style) Error!Written {
    const s = style.position.anchor_scope;
    if (s.all) try out.writeAll("all") else if (s.names.count == 0) try out.writeAll("none") else try anchorNames(out, s.names);
    return .written;
}

fn positionArea(out: *Writer, style: *const css.Style) Error!Written {
    try anchors.writeArea(out, style.position.position_area);
    return .written;
}

fn positionVisibility(out: *Writer, style: *const css.Style) Error!Written {
    const v = style.position.position_visibility;
    if (!v.anchor_valid and !v.anchors_visible and !v.no_overflow) try out.writeAll("always");
    if (v.anchor_valid) try out.writeAll("anchor-valid");
    if (v.anchors_visible) try out.writeAll(if (v.anchor_valid) " anchor-visible" else "anchor-visible");
    if (v.no_overflow) try out.writeAll(if (v.anchor_valid or v.anchors_visible) " no-overflow" else "no-overflow");
    return .written;
}

/// `none`; a list's options a style does not keep - only how many
/// there are, which `StylePositionTry` styles the element with.
fn positionTryFallbacks(out: *Writer, style: *const css.Style) Error!Written {
    if (style.position.try_count != 0) return .not_kept;
    try out.writeAll("none");
    return .written;
}

// --- the UI group (1.11) ---------------------------------------------------------------

fn accentColor(out: *Writer, style: *const css.Style) Error!Written {
    if (style.ui.accent_color_auto) {
        try out.writeAll("auto");
    } else try colourText(out, style.ui.accent_color);
    return .written;
}

/// `caret-color`: `auto` resolves to the text's colour; the second
/// colour only where it is not auto.
fn caretColor(out: *Writer, style: *const css.Style) Error!Written {
    const u = style.ui;
    try colourText(out, if (u.caret_color_auto) style.text.color else u.caret_color);
    if (!u.caret_text_auto) {
        try out.writeByte(' ');
        try colourText(out, u.caret_text);
    }
    return .written;
}

fn cursorText(out: *Writer, style: *const css.Style) Error!Written {
    const u = style.ui;
    if (u.cursor_images) |images| for (images[0..u.cursor_image_count]) |c| {
        try imageText(out, c.image);
        if (c.hotspot) {
            try out.writeByte(' ');
            try number(out, c.x);
            try out.writeByte(' ');
            try number(out, c.y);
        }
        try out.writeAll(", ");
    };
    try keyword(out, u.cursor);
    return .written;
}

fn touchAction(out: *Writer, style: *const css.Style) Error!Written {
    const bits = style.ui.touch_action;
    if (bits == 0) {
        try out.writeAll("auto");
        return .written;
    }
    const words = [_]struct { u32, []const u8 }{
        .{ css.CSSTA_NONE, "none" },             .{ css.CSSTA_MANIPULATION, "manipulation" },
        .{ css.CSSTA_PAN_X, "pan-x" },           .{ css.CSSTA_PAN_LEFT, "pan-left" },
        .{ css.CSSTA_PAN_RIGHT, "pan-right" },   .{ css.CSSTA_PAN_Y, "pan-y" },
        .{ css.CSSTA_PAN_UP, "pan-up" },         .{ css.CSSTA_PAN_DOWN, "pan-down" },
        .{ css.CSSTA_PINCH_ZOOM, "pinch-zoom" },
    };
    var first = true;
    for (words) |w| if (bits & w[0] != 0) {
        if (!first) try out.writeByte(' ');
        try out.writeAll(w[1]);
        first = false;
    };
    return .written;
}

fn overscrollOf(comptime index: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try keyword(out, style.ui.overscroll_behavior[index]);
            return .written;
        }
    }.f;
}

fn snapType(out: *Writer, style: *const css.Style) Error!Written {
    try keyword(out, style.ui.scroll_snap_type);
    if (style.ui.scroll_snap_type != .none and style.ui.scroll_snap_mandatory) try out.writeAll(" mandatory");
    return .written;
}

fn snapAlign(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.ui.scroll_snap_align;
    try keyword(out, a[0]);
    if (a[1] != a[0]) {
        try out.writeByte(' ');
        try keyword(out, a[1]);
    }
    return .written;
}

fn snapStop(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.ui.scroll_snap_stop_always) "always" else "normal");
    return .written;
}

fn overflowAnchor(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.ui.overflow_anchor_none) "none" else "auto");
    return .written;
}

fn scrollPaddingOf(comptime index: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            if (style.ui.scroll_padding_auto[index]) {
                try out.writeAll("auto");
            } else try lengthPercentage(out, style.ui.scroll_padding[index]);
            return .written;
        }
    }.f;
}

fn scrollMarginOf(comptime index: usize) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try px(out, style.ui.scroll_margin[index]);
            return .written;
        }
    }.f;
}

fn pxOfEffects(comptime name: []const u8) Fn {
    return struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            try px(out, @field(style.effects.*, name));
            return .written;
        }
    }.f;
}

/// Four sides written as few as say them (CSS's shorthand rule).
fn fewestOf(comptime T: type, out: *Writer, list: [4]T, comptime item: fn (*Writer, T) Error!void) Error!void {
    var n: usize = 4;
    if (std.meta.eql(list[3], list[1])) {
        n = 3;
        if (std.meta.eql(list[2], list[0])) {
            n = 2;
            if (std.meta.eql(list[1], list[0])) n = 1;
        }
    }
    for (list[0..n], 0..) |v, i| {
        if (i > 0) try out.writeByte(' ');
        try item(out, v);
    }
}

fn slicePart(out: *Writer, v: css.NumberPercentage) Error!void {
    try number(out, v.value);
    if (v.percent) try out.writeByte('%');
}

fn widthPart(out: *Writer, v: css.BorderImageWidth) Error!void {
    switch (v.kind) {
        .number => try number(out, v.number),
        .auto => try out.writeAll("auto"),
        .length_percentage => try lengthPercentage(out, v.value),
    }
}

fn outsetPart(out: *Writer, v: css.NumberLength) Error!void {
    if (v.length) return px(out, v.value);
    try number(out, v.value);
}

fn borderImageSource(out: *Writer, style: *const css.Style) Error!Written {
    try imageText(out, style.effects.border_image.source);
    return .written;
}

fn borderImageSlice(out: *Writer, style: *const css.Style) Error!Written {
    try fewestOf(css.NumberPercentage, out, style.effects.border_image.slice, slicePart);
    if (style.effects.border_image.fill) try out.writeAll(" fill");
    return .written;
}

fn borderImageWidth(out: *Writer, style: *const css.Style) Error!Written {
    try fewestOf(css.BorderImageWidth, out, style.effects.border_image.width, widthPart);
    return .written;
}

fn borderImageOutset(out: *Writer, style: *const css.Style) Error!Written {
    try fewestOf(css.NumberLength, out, style.effects.border_image.outset, outsetPart);
    return .written;
}

/// `-webkit-box-reflect` as Chrome 159 computes it (1.44): the side and
/// the offset, then `none` or the mask as a picture border is written.
fn boxReflect(out: *Writer, style: *const css.Style) Error!Written {
    const r = style.effects.box_reflect;
    if (r.direction == .none) {
        try out.writeAll("none");
        return .written;
    }
    try keyword(out, r.direction);
    try out.writeByte(' ');
    try lengthPercentage(out, r.offset);
    try out.writeByte(' ');
    if (r.mask.source.kind == .none) {
        try out.writeAll("none");
        return .written;
    }
    var fx = style.effects.*;
    fx.border_image = r.mask;
    var shown = style.*;
    shown.effects = &fx;
    _ = try borderImageSource(out, &shown);
    try out.writeByte(' ');
    _ = try borderImageSlice(out, &shown);
    try out.writeAll(" / ");
    _ = try borderImageWidth(out, &shown);
    try out.writeAll(" / ");
    _ = try borderImageOutset(out, &shown);
    try out.writeByte(' ');
    _ = try borderImageRepeat(out, &shown);
    return .written;
}

fn textSecurity(out: *Writer, style: *const css.Style) Error!Written {
    try keyword(out, style.text.text_security);
    return .written;
}

fn borderImageRepeat(out: *Writer, style: *const css.Style) Error!Written {
    const r = style.effects.border_image.repeat;
    try keyword(out, r[0]);
    if (r[1] != r[0]) {
        try out.writeByte(' ');
        try keyword(out, r[1]);
    }
    return .written;
}

fn pairText(out: *Writer, pair: css.LengthPair) Error!void {
    try positionText(out, .{ pair.x, pair.y });
}

fn objectPosition(out: *Writer, style: *const css.Style) Error!Written {
    try pairText(out, style.effects.object_position);
    return .written;
}

/// `object-view-box` (since 1.47): none, or its insets as `inset()`,
/// as Chrome 159 computes `xywh()` and `rect()`.
fn objectViewBox(out: *Writer, style: *const css.Style) Error!Written {
    const view = style.effects.object_view_box;
    if (view.none) {
        try out.writeAll("none");
        return .written;
    }
    // Its `round` too, but where all four corners are 0, as Chrome 159
    // writes it.
    try shapeText(out, .{ .kind = .inset, .lengths = view.inset, .round = view.round, .round_given = true });
    return .written;
}

/// `scroll-marker-group` (since 1.47): none, or its place and its kind
/// both, as Chrome 159 computes `before` to `before links`.
fn scrollMarkerGroup(out: *Writer, style: *const css.Style) Error!Written {
    const g = style.containment.scroll_marker_group;
    if (g.place == .none) {
        try out.writeAll("none");
        return .written;
    }
    try keyword(out, g.place);
    try out.writeAll(if (g.tabs) " tabs" else " links");
    return .written;
}

fn scrollTargetGroup(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.containment.scroll_target_group_auto) "auto" else "none");
    return .written;
}

fn imageOrientation(out: *Writer, style: *const css.Style) Error!Written {
    try out.writeAll(if (style.effects.image_orientation_none) "none" else "from-image");
    return .written;
}

fn backdropFilter(out: *Writer, style: *const css.Style) Error!Written {
    return filterText(out, style.effects.backdrop_filter_count, style.effects.backdrop_filters);
}

fn clipPath(out: *Writer, style: *const css.Style) Error!Written {
    const clip = style.effects.clip_path;
    switch (clip.kind) {
        .none => {
            if (style.box.clip_path) |a| try serialize.url(out, std.mem.span(a)) else try out.writeAll("none");
            return .written;
        },
        .url => try serialize.url(out, std.mem.span(clip.url orelse "")),
        .box => try keyword(out, clip.box),
        .shape => {
            try shapeText(out, clip.shape);
            if (clip.box_given and clip.box != .border_box) {
                try out.writeByte(' ');
                try keyword(out, clip.box);
            }
        },
    }
    return .written;
}

/// `border-shape` (since 1.43): each shape and the box after it where
/// one is written and it is not the default - the border box for the
/// first of two, the padding box for the second.
fn borderShape(out: *Writer, style: *const css.Style) Error!Written {
    const bs = style.effects.border_shape;
    if (bs.count == 0) {
        try out.writeAll("none");
        return .written;
    }
    for (bs.shapes[0..@min(bs.count, 2)], 0..) |one, i| {
        if (i != 0) try out.writeByte(' ');
        try shapeText(out, one.shape);
        const default: css.GeometryBox = if (i == 1) .padding_box else .border_box;
        if (one.box_given and (bs.count == 1 or one.box != default)) {
            try out.writeByte(' ');
            try keyword(out, one.box);
        }
    }
    return .written;
}

fn maskImages(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.mask_image_count == 0) return urlOrNone(out, style.box.mask_image);
    return effectsList(css.Image, "mask_image_count", "mask_images", "none", imageText)(out, style);
}

fn translate(out: *Writer, style: *const css.Style) Error!Written {
    const t = style.effects.translate;
    if (t.none) {
        try out.writeAll("none");
        return .written;
    }
    try lengthPercentage(out, t.x);
    const y_zero = t.y.kind == .length and t.y.px == 0;
    if (t.z != 0 or !y_zero) {
        try out.writeByte(' ');
        try lengthPercentage(out, t.y);
    }
    if (t.z != 0) {
        try out.writeByte(' ');
        try px(out, t.z);
    }
    return .written;
}

fn rotate(out: *Writer, style: *const css.Style) Error!Written {
    const r = style.effects.rotate;
    if (r.none) {
        try out.writeAll("none");
        return .written;
    }
    const a = r.axis;
    var angle = r.angle;
    if (a[0] == 0 and a[1] == 0 and a[2] != 0) {
        if (a[2] < 0) angle = -angle;
    } else if (a[1] == 0 and a[2] == 0 and a[0] != 0) {
        try out.writeAll("x ");
        if (a[0] < 0) angle = -angle;
    } else if (a[0] == 0 and a[2] == 0 and a[1] != 0) {
        try out.writeAll("y ");
        if (a[1] < 0) angle = -angle;
    } else {
        for (a) |v| {
            try number(out, v);
            try out.writeByte(' ');
        }
    }
    try number(out, angle);
    try out.writeAll("deg");
    return .written;
}

fn scale(out: *Writer, style: *const css.Style) Error!Written {
    const sc = style.effects.scale;
    if (sc.none) {
        try out.writeAll("none");
        return .written;
    }
    const f = sc.factors;
    const n: usize = if (f[2] != 1) 3 else if (f[1] != f[0]) 2 else 1;
    for (f[0..n], 0..) |v, i| {
        if (i > 0) try out.writeByte(' ');
        try number(out, v);
    }
    return .written;
}

fn offsetPath(out: *Writer, style: *const css.Style) Error!Written {
    const path = style.effects.offset_path;
    switch (path.kind) {
        .none => try out.writeAll("none"),
        .url => try serialize.url(out, std.mem.span(path.url orelse "")),
        .box => try keyword(out, path.box),
        .ray => {
            try out.writeAll("ray(");
            try number(out, path.ray_angle);
            try out.writeAll("deg");
            if (path.ray_size != .closest_side) {
                try out.writeByte(' ');
                try keyword(out, path.ray_size);
            }
            if (path.ray_contain) try out.writeAll(" contain");
            if (path.ray_at_given) {
                try out.writeAll(" at ");
                try positionText(out, path.ray_at);
            }
            try out.writeByte(')');
        },
        .shape => try shapeText(out, path.shape),
    }
    if (path.kind != .box and path.kind != .none and path.box_given and path.box != .border_box) {
        try out.writeByte(' ');
        try keyword(out, path.box);
    }
    return .written;
}

fn offsetPlace(out: *Writer, place: css.OffsetPlace) Error!Written {
    switch (place.kind) {
        .normal, .auto => try keyword(out, place.kind),
        .position => try positionText(out, .{ place.x, place.y }),
    }
    return .written;
}

fn offsetPosition(out: *Writer, style: *const css.Style) Error!Written {
    return offsetPlace(out, style.effects.offset_position);
}

fn offsetAnchor(out: *Writer, style: *const css.Style) Error!Written {
    return offsetPlace(out, style.effects.offset_anchor);
}

fn offsetRotate(out: *Writer, style: *const css.Style) Error!Written {
    const fx = style.effects;
    if (fx.offset_rotate_auto) {
        try out.writeAll("auto");
        if (fx.offset_rotate == 0) return .written;
        try out.writeByte(' ');
    }
    try number(out, fx.offset_rotate);
    try out.writeAll("deg");
    return .written;
}

fn objectFit(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.object_fit == .cover_scale_down) {
        try out.writeAll("cover scale-down");
    } else try keyword(out, style.effects.object_fit);
    return .written;
}

fn outlineOffset(out: *Writer, style: *const css.Style) Error!Written {
    if (style.effects.outline_offset_inset) {
        try out.writeAll("inset");
    } else try px(out, style.effects.outline_offset);
    return .written;
}

// --- the animations group (1.17) -------------------------------------------------------

fn animationList(comptime T: type, comptime count_name: []const u8, comptime list_name: []const u8, comptime initial: []const u8, comptime item: fn (*Writer, T) Error!void) Fn {
    return &struct {
        fn f(out: *Writer, style: *const css.Style) Error!Written {
            const a = style.animations;
            const count = @field(a, count_name);
            if (count == 0) {
                try out.writeAll(initial);
                return .written;
            }
            for (@field(a, list_name).?[0..count], 0..) |v, i| {
                if (i > 0) try out.writeAll(", ");
                try item(out, v);
            }
            return .written;
        }
    }.f;
}

/// A keyframes' name: a name, or a string where a name could not be one
/// (`"none"`, `"initial"`).
fn animationName(out: *Writer, name: ?[*:0]const u8) Error!void {
    const text = std.mem.span(name orelse return out.writeAll("none"));
    for ([_][]const u8{ "none", "initial", "inherit", "unset", "revert", "revert-layer", "revert-rule", "default" }) |word| {
        if (std.ascii.eqlIgnoreCase(text, word)) return serialize.string(out, text);
    }
    if (text.len == 0) return serialize.string(out, text);
    try serialize.identifier(out, text);
}

fn timelineName(out: *Writer, name: ?[*:0]const u8) Error!void {
    try serialize.identifier(out, std.mem.span(name orelse return out.writeAll("none")));
}

fn seconds(out: *Writer, v: f32) Error!void {
    try number(out, v);
    try out.writeByte('s');
}

/// `auto` is resolved as 0s, as the document's timeline takes it.
fn duration(out: *Writer, v: f32) Error!void {
    try seconds(out, @max(0, v));
}

fn iterationCount(out: *Writer, v: f32) Error!void {
    if (std.math.isInf(v)) return out.writeAll("infinite");
    try number(out, v);
}

pub fn easing(out: *Writer, e: css.Easing) Error!void {
    switch (e.kind) {
        .cubic_bezier => {
            try out.writeAll("cubic-bezier(");
            for ([_]f32{ e.x1, e.y1, e.x2, e.y2 }, 0..) |v, i| {
                if (i > 0) try out.writeAll(", ");
                try number(out, v);
            }
            try out.writeByte(')');
        },
        .steps => {
            try out.print("steps({d}", .{e.steps});
            if (e.position != .end and e.position != .jump_end) {
                try out.writeAll(", ");
                try keyword(out, e.position);
            }
            try out.writeByte(')');
        },
        .stops => {
            try out.writeAll("linear(");
            for (e.stops.?[0..e.stop_count], 0..) |stop, i| {
                if (i > 0) try out.writeAll(", ");
                try number(out, stop.output);
                try out.writeByte(' ');
                try number(out, @as(f64, stop.input) * 100);
                try out.writeByte('%');
            }
            try out.writeByte(')');
        },
        else => try keyword(out, e.kind),
    }
}

fn inset(out: *Writer, i: css.Inset) Error!void {
    if (i.auto) return out.writeAll("auto");
    try lengthPercentage(out, i.length);
}

fn sameInset(a: css.Inset, b: css.Inset) bool {
    if (a.auto or b.auto) return a.auto == b.auto;
    return a.length.kind == b.length.kind and a.length.px == b.length.px and a.length.percent == b.length.percent and a.length.expression == b.length.expression;
}

fn viewInset(out: *Writer, v: css.ViewInset) Error!void {
    try inset(out, v.start);
    if (sameInset(v.start, v.end)) return;
    try out.writeByte(' ');
    try inset(out, v.end);
}

fn timeline(out: *Writer, t: css.Timeline) Error!void {
    switch (t.kind) {
        .auto, .none => try keyword(out, t.kind),
        .named => try timelineName(out, t.name),
        .scroll, .view => {
            try out.writeAll(if (t.kind == .scroll) "scroll(" else "view(");
            var space = false;
            if (t.kind == .scroll and t.scroller != .nearest) {
                try keyword(out, t.scroller);
                space = true;
            }
            if (t.axis != .block) {
                if (space) try out.writeByte(' ');
                try keyword(out, t.axis);
                space = true;
            }
            if (t.kind == .view and !(t.inset.start.auto and t.inset.end.auto)) {
                if (space) try out.writeByte(' ');
                try viewInset(out, t.inset);
            }
            try out.writeByte(')');
        },
    }
}

/// A range's edge: a name's 0% at the start and 100% at the end left
/// out.
fn rangeEdge(comptime end: bool) fn (*Writer, css.RangeEdge) Error!void {
    return struct {
        fn f(out: *Writer, e: css.RangeEdge) Error!void {
            if (e.name == .normal) {
                if (e.given) return lengthPercentage(out, e.offset);
                return out.writeAll("normal");
            }
            try keyword(out, e.name);
            if (!e.given) return;
            const plain = e.offset.kind == .percentage and e.offset.percent == (if (end) @as(f32, 100) else 0);
            if (plain) return;
            try out.writeByte(' ');
            try lengthPercentage(out, e.offset);
        }
    }.f;
}

fn transitionProperty(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.animations;
    if (a.transition_none) {
        try out.writeAll("none");
        return .written;
    }
    if (a.transition_property_count == 0) {
        try out.writeAll("all");
        return .written;
    }
    for (a.transition_properties.?[0..a.transition_property_count], 0..) |name, i| {
        if (i > 0) try out.writeAll(", ");
        if (name) |n| try serialize.identifier(out, std.mem.span(n)) else try out.writeAll("all");
    }
    return .written;
}

fn timelineScope(out: *Writer, style: *const css.Style) Error!Written {
    const a = style.animations;
    if (a.timeline_scope_all) {
        try out.writeAll("all");
        return .written;
    }
    const list = a.timeline_scope orelse {
        try out.writeAll("none");
        return .written;
    };
    for (list[0..a.timeline_scope_count], 0..) |name, i| {
        if (i > 0) try out.writeAll(", ");
        try serialize.identifier(out, std.mem.span(name));
    }
    return .written;
}

/// `text-box-edge` (1.41) as Chrome 159 writes it: `auto`, `text` for
/// two of it, else both edges.
/// `text-fit` (1.43): `consistent` left out, as Chrome 159 writes it.
fn textFit(out: *Writer, style: *const css.Style) Error!Written {
    const fit = style.text.text_fit;
    if (fit.kind == .none) {
        try out.writeAll("none");
        return .written;
    }
    try keyword(out, fit.kind);
    if (fit.method != .consistent) {
        try out.writeByte(' ');
        try keyword(out, fit.method);
    }
    if (fit.limit > 0) {
        try out.writeByte(' ');
        try number(out, fit.limit);
        try out.writeByte('%');
    }
    return .written;
}

fn textBoxEdge(out: *Writer, style: *const css.Style) Error!Written {
    const edge = style.text.text_box_edge;
    if (edge.auto) {
        try out.writeAll("auto");
    } else if (edge.over == .text and edge.under == .text) {
        try out.writeAll("text");
    } else {
        try keyword(out, edge.over);
        try out.writeByte(' ');
        try keyword(out, edge.under);
    }
    return .written;
}

const writers = std.StaticStringMap(Fn).initComptime(.{
    // The font.
    .{ "font-family", &fontFamily },
    .{ "font-size", &fontSize },
    .{ "font-weight", numberOf("font", "weight") },
    .{ "font-style", &fontStyle },
    .{ "font-width", &fontWidth },
    .{ "line-height", &lineHeight },
    .{ "font-size-adjust", &fontSizeAdjust },
    .{ "font-optical-sizing", keywordOf("font", "optical_sizing") },
    .{ "font-kerning", keywordOf("font", "kerning") },
    .{ "font-synthesis-weight", keywordOf("font", "synthesis_weight") },
    .{ "font-synthesis-style", keywordOf("font", "synthesis_style") },
    .{ "font-synthesis-small-caps", keywordOf("font", "synthesis_small_caps") },
    .{ "font-synthesis-position", keywordOf("font", "synthesis_position") },
    .{ "font-variant-caps", keywordOf("font", "variant_caps") },
    .{ "font-variant-position", keywordOf("font", "variant_position") },
    .{ "font-variant-emoji", keywordOf("font", "variant_emoji") },
    .{ "font-variant-ligatures", &variantLigatures },
    .{ "font-variant-numeric", &variantNumeric },
    .{ "font-variant-east-asian", &variantEastAsian },
    .{ "font-variant-alternates", &variantAlternates },
    .{ "font-variation-settings", &variationSettings },
    .{ "font-feature-settings", &featureSettings },
    .{ "font-language-override", &languageOverride },
    .{ "font-palette", &fontPalette },
    // The text.
    .{ "color", colourOf("text", "color") },
    .{ "direction", keywordOf("text", "direction") },
    .{ "writing-mode", keywordOf("text", "writing_mode") },
    .{ "text-orientation", keywordOf("text", "text_orientation") },
    .{ "text-align", keywordOf("text", "text_align") },
    .{ "text-align-last", keywordOf("text", "text_align_last") },
    .{ "text-transform", &textTransform },
    .{ "text-indent", &textIndent },
    .{ "letter-spacing", &letterSpacing },
    .{ "word-spacing", lpOf("text", "word_spacing") },
    .{ "white-space-collapse", keywordOf("text", "white_space_collapse") },
    .{ "text-wrap-mode", keywordOf("text", "text_wrap_mode") },
    .{ "text-wrap-style", keywordOf("text", "text_wrap_style") },
    .{ "tab-size", &tabSize },
    .{ "word-break", keywordOf("text", "word_break") },
    .{ "overflow-wrap", keywordOf("text", "overflow_wrap") },
    .{ "line-break", keywordOf("text", "line_break") },
    .{ "hyphens", keywordOf("text", "hyphens") },
    .{ "hyphenate-character", &hyphenateCharacter },
    .{ "hyphenate-limit-chars", &hyphenateLimitChars },
    .{ "text-rendering", keywordOf("text", "text_rendering") },
    .{ "text-underline-position", &underlinePosition },
    .{ "text-underline-offset", &underlineOffset },
    .{ "text-decoration-skip-ink", keywordOf("text", "text_decoration_skip_ink") },
    .{ "visibility", keywordOf("text", "visibility") },
    .{ "color-scheme", &colorScheme },
    .{ "quotes", &quotes },
    // East Asian text (1.21).
    .{ "text-combine-upright", keywordOf("text", "text_combine_upright") },
    .{ "ruby-position", keywordOf("text", "ruby_position") },
    .{ "ruby-align", keywordOf("text", "ruby_align") },
    .{ "ruby-overhang", keywordOf("text", "ruby_overhang") },
    .{ "text-emphasis-style", &emphasisStyle },
    .{ "text-emphasis-color", colourOf("text", "text_emphasis_colour") },
    .{ "text-emphasis-position", &emphasisPosition },
    // MathML Core's (1.26).
    .{ "math-depth", &mathDepth },
    .{ "math-style", keywordOf("text", "math_style") },
    .{ "math-shift", keywordOf("text", "math_shift") },
    // CSS Text 4's (1.37).
    .{ "text-spacing-trim", keywordOf("text", "text_spacing_trim") },
    // CSS Text 3's (1.39).
    .{ "text-justify", keywordOf("text", "text_justify") },
    // CSS Inline 3's (1.41).
    .{ "text-box-edge", &textBoxEdge },
    .{ "text-autospace", keywordOf("text", "text_autospace") },
    .{ "text-fit", &textFit },
    .{ "-webkit-text-security", &textSecurity },
    .{ "-webkit-box-reflect", &boxReflect },
    .{ "text-box-trim", keywordOf("layout", "text_box_trim") },
    .{ "baseline-source", keywordOf("layout", "baseline_source") },
    .{ "frame-sizing", keywordOf("layout", "frame_sizing") },
    .{ "initial-letter", &initialLetter },
    // CSS Box 4's and CSS Borders 4's (1.43).
    .{ "margin-trim", &marginTrimText },
    .{ "corner-top-left-shape", cornerShapeOf(0) },
    .{ "corner-top-right-shape", cornerShapeOf(1) },
    .{ "corner-bottom-right-shape", cornerShapeOf(2) },
    .{ "corner-bottom-left-shape", cornerShapeOf(3) },
    // Lists.
    .{ "list-style-type", &listStyleType },
    .{ "list-style-position", keywordOf("list", "list_style_position") },
    .{ "list-style-image", &listStyleImage },
    // SVG's painting.
    .{ "fill", paintOf("fill") },
    .{ "fill-opacity", numberOf("painting", "fill_opacity") },
    .{ "fill-rule", keywordOf("painting", "fill_rule") },
    .{ "stroke", paintOf("stroke") },
    .{ "stroke-width", lpOf("painting", "stroke_width") },
    .{ "stroke-opacity", numberOf("painting", "stroke_opacity") },
    .{ "stroke-linecap", keywordOf("painting", "stroke_linecap") },
    .{ "stroke-linejoin", keywordOf("painting", "stroke_linejoin") },
    .{ "stroke-miterlimit", numberOf("painting", "stroke_miterlimit") },
    .{ "stroke-dasharray", &dashArray },
    .{ "stroke-dashoffset", lpOf("painting", "stroke_dashoffset") },
    .{ "marker-start", urlOf("painting", "marker_start") },
    .{ "marker-mid", urlOf("painting", "marker_mid") },
    .{ "marker-end", urlOf("painting", "marker_end") },
    .{ "paint-order", &paintOrder },
    .{ "text-anchor", keywordOf("painting", "text_anchor") },
    .{ "dominant-baseline", keywordOf("painting", "dominant_baseline") },
    .{ "color-interpolation", keywordOf("painting", "color_interpolation") },
    .{ "color-interpolation-filters", keywordOf("painting", "color_interpolation_filters") },
    .{ "shape-rendering", keywordOf("painting", "shape_rendering") },
    .{ "image-rendering", keywordOf("painting", "image_rendering") },
    .{ "clip-rule", keywordOf("painting", "clip_rule") },
    // The box.
    .{ "display", &display },
    .{ "box-sizing", keywordOf("box", "box_sizing") },
    .{ "width", sizeOf("width") },
    .{ "height", sizeOf("height") },
    .{ "min-width", sizeOf("min_width") },
    .{ "min-height", sizeOf("min_height") },
    .{ "max-width", sizeOf("max_width") },
    .{ "max-height", sizeOf("max_height") },
    .{ "aspect-ratio", &aspectRatio },
    .{ "zoom", numberOf("box", "zoom") },
    .{ "align-content", &alignContent },
    .{ "vertical-align", &verticalAlign },
    .{ "overflow-x", keywordOf("box", "overflow_x") },
    .{ "overflow-y", keywordOf("box", "overflow_y") },
    .{ "opacity", numberOf("box", "opacity") },
    .{ "unicode-bidi", keywordOf("box", "unicode_bidi") },
    .{ "isolation", keywordOf("box", "isolation") },
    .{ "mix-blend-mode", keywordOf("box", "mix_blend_mode") },
    .{ "text-decoration-line", &decorationLine },
    .{ "text-decoration-style", keywordOf("box", "text_decoration_style") },
    .{ "text-decoration-color", colourOf("box", "text_decoration_color") },
    .{ "text-decoration-thickness", &decorationThickness },
    .{ "text-decoration-inset", &decorationInset },
    .{ "transform", &transform },
    .{ "transform-origin", &transformOrigin },
    .{ "filter", &filter },
    .{ "clip-path", &clipPath },
    .{ "border-shape", &borderShape },
    .{ "mask-image", &maskImages },
    .{ "mask-type", keywordOf("box", "mask_type") },
    .{ "view-transition-name", identsOf("view_transition_name") },
    .{ "view-transition-class", identsOf("view_transition_class") },
    // The edges.
    .{ "margin-top", sideOf("margin", 0) },
    .{ "margin-right", sideOf("margin", 1) },
    .{ "margin-bottom", sideOf("margin", 2) },
    .{ "margin-left", sideOf("margin", 3) },
    .{ "padding-top", sideOf("padding", 0) },
    .{ "padding-right", sideOf("padding", 1) },
    .{ "padding-bottom", sideOf("padding", 2) },
    .{ "padding-left", sideOf("padding", 3) },
    .{ "border-top-width", sideOf("border_width", 0) },
    .{ "border-right-width", sideOf("border_width", 1) },
    .{ "border-bottom-width", sideOf("border_width", 2) },
    .{ "border-left-width", sideOf("border_width", 3) },
    .{ "border-top-style", sideOf("border_style", 0) },
    .{ "border-right-style", sideOf("border_style", 1) },
    .{ "border-bottom-style", sideOf("border_style", 2) },
    .{ "border-left-style", sideOf("border_style", 3) },
    .{ "border-top-color", sideOf("border_color", 0) },
    .{ "border-right-color", sideOf("border_color", 1) },
    .{ "border-bottom-color", sideOf("border_color", 2) },
    .{ "border-left-color", sideOf("border_color", 3) },
    .{ "border-top-left-radius", sideOf("radius", 0) },
    .{ "border-top-right-radius", sideOf("radius", 1) },
    .{ "border-bottom-right-radius", sideOf("radius", 2) },
    .{ "border-bottom-left-radius", sideOf("radius", 3) },
    // The position.
    .{ "top", insetOf(0) },
    .{ "right", insetOf(1) },
    .{ "bottom", insetOf(2) },
    .{ "left", insetOf(3) },
    // The background.
    .{ "background-color", colourOf("background", "color") },
    .{ "background-image", &backgroundImages },
    .{ "background-position-x", backgroundList(css.LengthPercentage, "position_x_count", "positions_x", "0%", lengthPercentage) },
    .{ "background-position-y", backgroundList(css.LengthPercentage, "position_y_count", "positions_y", "0%", lengthPercentage) },
    .{ "background-size", backgroundList(css.BackgroundSize, "size_count", "sizes", "auto", backgroundSize) },
    .{ "background-repeat", backgroundList(css.BackgroundRepeat, "repeat_count", "repeats", "repeat", backgroundRepeat) },
    .{ "background-attachment", backgroundList(css.Attachment, "attachment_count", "attachments", "scroll", attachmentWord) },
    .{ "background-origin", backgroundList(css.VisualBox, "origin_count", "origins", "padding-box", boxWord) },
    .{ "background-clip", &backgroundClips },
    // SVG's shapes.
    .{ "stop-color", colourOf("shape", "stop_color") },
    .{ "stop-opacity", numberOf("shape", "stop_opacity") },
    .{ "flood-color", colourOf("shape", "flood_color") },
    .{ "flood-opacity", numberOf("shape", "flood_opacity") },
    .{ "lighting-color", colourOf("shape", "lighting_color") },
    .{ "alignment-baseline", keywordOf("shape", "alignment_baseline") },
    .{ "baseline-shift", &baselineShift },
    .{ "vector-effect", keywordOf("shape", "vector_effect") },
    // SVG 2's geometry properties (1.49).
    .{ "x", lpOf("shape", "x") },
    .{ "y", lpOf("shape", "y") },
    .{ "cx", lpOf("shape", "cx") },
    .{ "cy", lpOf("shape", "cy") },
    .{ "r", lpOf("shape", "r") },
    .{ "rx", radiusOf("rx") },
    .{ "ry", radiusOf("ry") },
    .{ "d", &pathData },
    // What is generated.
    .{ "content", &content },
    .{ "counter-reset", countersOf("reset_count", "counter_reset") },
    .{ "counter-increment", countersOf("increment_count", "counter_increment") },
    .{ "counter-set", countersOf("set_count", "counter_set") },
    // The layout (css.library 1.7).
    .{ "position", keywordOf("layout", "position") },
    .{ "float", keywordOf("layout", "float") },
    .{ "clear", keywordOf("layout", "clear") },
    .{ "z-index", &zIndex },
    .{ "will-change", &willChange },
    .{ "pointer-events", keywordOf("layout", "pointer_events") },
    .{ "table-layout", keywordOf("layout", "table_layout") },
    .{ "border-collapse", keywordOf("layout", "border_collapse") },
    .{ "caption-side", keywordOf("layout", "caption_side") },
    .{ "empty-cells", keywordOf("layout", "empty_cells") },
    .{ "border-spacing", &borderSpacing },
    .{ "flex-direction", keywordOf("layout", "flex_direction") },
    .{ "flex-wrap", &flexWrap },
    .{ "flex-line-count", &flexLineCount },
    .{ "flex-grow", numberOf("layout", "flex_grow") },
    .{ "flex-shrink", numberOf("layout", "flex_shrink") },
    .{ "flex-basis", &flexBasis },
    .{ "order", &flexOrder },
    .{ "justify-content", alignmentOf("justify_content") },
    .{ "align-items", alignmentOf("align_items") },
    .{ "align-self", alignmentOf("align_self") },
    .{ "justify-items", alignmentOf("justify_items") },
    .{ "justify-self", alignmentOf("justify_self") },
    .{ "row-gap", gapOf("row_gap") },
    .{ "column-gap", gapOf("column_gap") },
    .{ "grid-template-columns", trackListOf("template_columns") },
    .{ "grid-template-rows", trackListOf("template_rows") },
    .{ "grid-template-areas", &templateAreas },
    .{ "grid-auto-columns", autoTracksOf("auto_column_count", "auto_columns") },
    .{ "grid-auto-rows", autoTracksOf("auto_row_count", "auto_rows") },
    .{ "grid-auto-flow", &autoFlow },
    .{ "grid-row-start", gridLineOf("row_start") },
    .{ "grid-row-end", gridLineOf("row_end") },
    .{ "grid-column-start", gridLineOf("column_start") },
    .{ "grid-column-end", gridLineOf("column_end") },
    // Fields, the pointer and scrolling (1.11).
    .{ "appearance", keywordOf("ui", "appearance") },
    .{ "accent-color", &accentColor },
    .{ "caret-color", &caretColor },
    .{ "caret-shape", keywordOf("ui", "caret_shape") },
    .{ "caret-animation", keywordOf("ui", "caret_animation") },
    .{ "field-sizing", keywordOf("ui", "field_sizing") },
    .{ "user-select", keywordOf("ui", "user_select") },
    .{ "interactivity", keywordOf("ui", "interactivity") },
    .{ "resize", keywordOf("ui", "resize") },
    .{ "cursor", &cursorText },
    .{ "touch-action", &touchAction },
    .{ "scroll-behavior", keywordOf("ui", "scroll_behavior") },
    .{ "overscroll-behavior-x", overscrollOf(0) },
    .{ "overscroll-behavior-y", overscrollOf(1) },
    .{ "scroll-snap-type", &snapType },
    .{ "scroll-snap-align", &snapAlign },
    .{ "scroll-snap-stop", &snapStop },
    .{ "overflow-anchor", &overflowAnchor },
    .{ "scroll-padding-top", scrollPaddingOf(0) },
    .{ "scroll-padding-right", scrollPaddingOf(1) },
    .{ "scroll-padding-bottom", scrollPaddingOf(2) },
    .{ "scroll-padding-left", scrollPaddingOf(3) },
    .{ "scroll-margin-top", scrollMarginOf(0) },
    .{ "scroll-margin-right", scrollMarginOf(1) },
    .{ "scroll-margin-bottom", scrollMarginOf(2) },
    .{ "scroll-margin-left", scrollMarginOf(3) },
    .{ "contain", &containText },
    .{ "content-visibility", keywordOf("containment", "content_visibility") },
    .{ "contain-intrinsic-width", intrinsicOf(0) },
    .{ "contain-intrinsic-height", intrinsicOf(1) },
    .{ "container-type", &containerType },
    .{ "container-name", &containerNameText },
    .{ "column-count", &columnCount },
    .{ "column-width", &columnWidth },
    // Lists of the gaps group since 1.42.
    .{ "column-rule-width", gapList("column", .width) },
    .{ "column-rule-style", gapList("column", .style) },
    .{ "column-rule-color", gapList("column", .colour) },
    .{ "column-span", &columnSpan },
    .{ "column-fill", keywordOf("columns", "fill") },
    .{ "break-before", keywordOf("columns", "break_before") },
    .{ "break-after", keywordOf("columns", "break_after") },
    .{ "break-inside", keywordOf("columns", "break_inside") },
    .{ "widows", &widowsText },
    .{ "orphans", &orphansText },
    .{ "box-decoration-break", &decorationBreak },
    .{ "column-height", &columnHeight },
    .{ "column-wrap", keywordOf("columns", "wrap") },
    // Gap decorations (1.42).
    .{ "row-rule-width", gapList("row", .width) },
    .{ "row-rule-style", gapList("row", .style) },
    .{ "row-rule-color", gapList("row", .colour) },
    .{ "column-rule-break", gapKeyword("column", "rule_break") },
    .{ "row-rule-break", gapKeyword("row", "rule_break") },
    .{ "column-rule-inset-cap-start", gapInset("column", "cap", 0) },
    .{ "column-rule-inset-cap-end", gapInset("column", "cap", 1) },
    .{ "column-rule-inset-junction-start", gapInset("column", "junction", 0) },
    .{ "column-rule-inset-junction-end", gapInset("column", "junction", 1) },
    .{ "row-rule-inset-cap-start", gapInset("row", "cap", 0) },
    .{ "row-rule-inset-cap-end", gapInset("row", "cap", 1) },
    .{ "row-rule-inset-junction-start", gapInset("row", "junction", 0) },
    .{ "row-rule-inset-junction-end", gapInset("row", "junction", 1) },
    .{ "column-rule-visibility-items", gapKeyword("column", "visibility") },
    .{ "row-rule-visibility-items", gapKeyword("row", "visibility") },
    .{ "rule-overlap", keywordOf("gaps", "overlap") },
    // Animations and transitions (1.17).
    .{ "animation-name", animationList(?[*:0]const u8, "name_count", "names", "none", animationName) },
    .{ "animation-duration", animationList(f32, "duration_count", "durations", "0s", duration) },
    .{ "animation-timing-function", animationList(css.Easing, "easing_count", "easings", "ease", easing) },
    .{ "animation-iteration-count", animationList(f32, "iteration_count", "iterations", "1", iterationCount) },
    .{ "animation-direction", animationList(css.AnimationDirection, "direction_count", "directions", "normal", keywordItem(css.AnimationDirection)) },
    .{ "animation-play-state", animationList(css.PlayState, "play_state_count", "play_states", "running", keywordItem(css.PlayState)) },
    .{ "animation-delay", animationList(f32, "delay_count", "delays", "0s", seconds) },
    .{ "animation-fill-mode", animationList(css.FillMode, "fill_mode_count", "fill_modes", "none", keywordItem(css.FillMode)) },
    .{ "animation-composition", animationList(css.Composition, "composition_count", "compositions", "replace", keywordItem(css.Composition)) },
    .{ "animation-timeline", animationList(css.Timeline, "timeline_count", "timelines", "auto", timeline) },
    .{ "animation-range-start", animationList(css.RangeEdge, "range_start_count", "range_starts", "normal", rangeEdge(false)) },
    .{ "animation-range-end", animationList(css.RangeEdge, "range_end_count", "range_ends", "normal", rangeEdge(true)) },
    .{ "transition-property", &transitionProperty },
    .{ "transition-duration", animationList(f32, "transition_duration_count", "transition_durations", "0s", seconds) },
    .{ "transition-timing-function", animationList(css.Easing, "transition_easing_count", "transition_easings", "ease", easing) },
    .{ "transition-delay", animationList(f32, "transition_delay_count", "transition_delays", "0s", seconds) },
    .{ "transition-behavior", animationList(css.TransitionBehavior, "transition_behavior_count", "transition_behaviors", "normal", keywordItem(css.TransitionBehavior)) },
    .{ "scroll-timeline-name", animationList(?[*:0]const u8, "scroll_timeline_name_count", "scroll_timeline_names", "none", timelineName) },
    .{ "scroll-timeline-axis", animationList(css.TimelineAxis, "scroll_timeline_axis_count", "scroll_timeline_axes", "block", keywordItem(css.TimelineAxis)) },
    .{ "view-timeline-name", animationList(?[*:0]const u8, "view_timeline_name_count", "view_timeline_names", "none", timelineName) },
    .{ "view-timeline-axis", animationList(css.TimelineAxis, "view_timeline_axis_count", "view_timeline_axes", "block", keywordItem(css.TimelineAxis)) },
    .{ "view-timeline-inset", animationList(css.ViewInset, "view_timeline_inset_count", "view_timeline_insets", "auto", viewInset) },
    .{ "timeline-scope", &timelineScope },
    .{ "-webkit-box-orient", &boxOrient },
    .{ "-webkit-box-direction", &boxDirection },
    .{ "-webkit-box-pack", keywordOf("layout", "webkit_box_pack") },
    .{ "-webkit-box-align", keywordOf("layout", "webkit_box_align") },
    .{ "-webkit-box-flex", numberOf("layout", "webkit_box_flex") },
    .{ "-webkit-box-ordinal-group", &boxOrdinalGroup },
    .{ "text-overflow", &textOverflow },
    .{ "max-lines", &maxLines },
    .{ "block-ellipsis", &blockEllipsis },
    .{ "continue", &continueText },
    .{ "-webkit-line-clamp", &webkitLineClamp },
    .{ "overflow-clip-margin", &overflowClipMargin },
    .{ "scrollbar-width", keywordOf("layout", "scrollbar_width") },
    .{ "scrollbar-gutter", &scrollbarGutter },
    .{ "scrollbar-color", &scrollbarColor },
    .{ "shape-outside", &shapeOutside },
    .{ "shape-margin", lpOf("layout", "shape_margin") },
    .{ "shape-image-threshold", numberOf("layout", "shape_image_threshold") },
    // Pictures and paint (1.9).
    .{ "background-blend-mode", effectsList(css.BlendMode, "background_blend_mode_count", "background_blend_modes", "normal", keywordItem(css.BlendMode)) },
    .{ "box-shadow", effectsList(css.Shadow, "box_shadow_count", "box_shadows", "none", boxShadow) },
    .{ "text-shadow", effectsList(css.Shadow, "text_shadow_count", "text_shadows", "none", textShadow) },
    .{ "outline-color", &outlineColor },
    .{ "outline-style", keywordOf("effects", "outline_style") },
    .{ "outline-width", pxOfEffects("outline_width") },
    .{ "outline-offset", &outlineOffset },
    .{ "border-image-source", &borderImageSource },
    .{ "border-image-slice", &borderImageSlice },
    .{ "border-image-width", &borderImageWidth },
    .{ "border-image-outset", &borderImageOutset },
    .{ "border-image-repeat", &borderImageRepeat },
    .{ "object-fit", &objectFit },
    .{ "object-position", &objectPosition },
    .{ "object-view-box", &objectViewBox },
    .{ "image-orientation", &imageOrientation },
    .{ "scroll-marker-group", &scrollMarkerGroup },
    .{ "scroll-target-group", &scrollTargetGroup },
    .{ "backdrop-filter", &backdropFilter },
    .{ "mask-mode", effectsList(css.MaskMode, "mask_mode_count", "mask_modes", "match-source", keywordItem(css.MaskMode)) },
    .{ "mask-repeat", effectsList(css.BackgroundRepeat, "mask_repeat_count", "mask_repeats", "repeat", backgroundRepeat) },
    .{ "mask-position", effectsList(css.LengthPair, "mask_position_count", "mask_positions", "0% 0%", pairText) },
    .{ "mask-clip", effectsList(css.GeometryBox, "mask_clip_count", "mask_clips", "border-box", keywordItem(css.GeometryBox)) },
    .{ "mask-origin", effectsList(css.GeometryBox, "mask_origin_count", "mask_origins", "border-box", keywordItem(css.GeometryBox)) },
    .{ "mask-size", effectsList(css.BackgroundSize, "mask_size_count", "mask_sizes", "auto", backgroundSize) },
    .{ "mask-composite", effectsList(css.MaskComposite, "mask_composite_count", "mask_composites", "add", keywordItem(css.MaskComposite)) },
    .{ "translate", &translate },
    .{ "rotate", &rotate },
    .{ "scale", &scale },
    .{ "transform-box", keywordOf("effects", "transform_box") },
    .{ "offset-path", &offsetPath },
    .{ "offset-distance", lpOf("effects", "offset_distance") },
    .{ "offset-position", &offsetPosition },
    .{ "offset-anchor", &offsetAnchor },
    .{ "offset-rotate", &offsetRotate },
    .{ "-webkit-text-stroke-width", pxOfEffects("text_stroke_width") },
    .{ "-webkit-text-stroke-color", colourOf("effects", "text_stroke_color") },
    .{ "-webkit-text-fill-color", colourOf("effects", "text_fill_color") },
    // Three dimensions (1.20).
    .{ "perspective", &perspective },
    .{ "perspective-origin", &perspectiveOrigin },
    .{ "transform-style", keywordOf("effects", "transform_style") },
    .{ "backface-visibility", keywordOf("effects", "backface_visibility") },
    .{ "clip", &clipRect },
    // Anchor positioning (1.42).
    .{ "anchor-name", &anchorName },
    .{ "position-anchor", &positionAnchor },
    .{ "anchor-scope", &anchorScope },
    .{ "position-area", &positionArea },
    .{ "position-visibility", &positionVisibility },
    .{ "position-try-fallbacks", &positionTryFallbacks },
    .{ "position-try-order", keywordOf("position", "try_order") },
});

comptime {
    // Every longhand the cascade keeps a value of has a writer.
    @setEvalBranchQuota(100_000);
    for (properties.table, 0..) |p, i| {
        if (p.isShorthand() or p.logical != null or p.alias_of != null) continue;
        if (computed.slotOf(@intCast(i)) != null and writers.get(p.name) == null) @compileError("computed_text: no writer for " ++ p.name);
    }
}
