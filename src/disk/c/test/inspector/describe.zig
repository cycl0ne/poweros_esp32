// SPDX-License-Identifier: MIT
//! A computed style written out much as CSS writes its values: what the
//! Inspector lists for an element, one group of `css.Style` after the
//! other, each property a name and its value.
//!
//! Pure. What it writes goes to a sink the caller gives, which has
//!
//!   fn group(sink, name: []const u8, address: *const anyopaque) void
//!   fn row(sink, name: []const u8, value: []const u8) void
//!   fn calc(sink, calc: *const css.Calc, basis: f32) f32
//!
//! `group` before each group's rows, with the group's address - the
//! elements whose values in it are the same share it -, and `calc` to
//! work out a length only a calculation holds (`CalcValue`).

const std = @import("std");
const css = @import("sdk").css;

/// A value being written; what does not fit is left off.
pub const Text = struct {
    buffer: [400]u8 = undefined,
    len: usize = 0,

    pub fn slice(t: *const Text) []const u8 {
        return t.buffer[0..t.len];
    }

    pub noinline fn add(t: *Text, s: []const u8) void {
        const n = @min(s.len, t.buffer.len - t.len);
        @memcpy(t.buffer[t.len..][0..n], s[0..n]);
        t.len += n;
    }

    /// A whole number in decimal.
    pub noinline fn int(t: *Text, value: i64) void {
        if (value < 0) t.add("-");
        var digits: [20]u8 = undefined;
        var at: usize = digits.len;
        var left: u64 = @abs(value);
        while (true) {
            at -= 1;
            digits[at] = '0' + @as(u8, @intCast(left % 10));
            left /= 10;
            if (left == 0) break;
        }
        t.add(digits[at..]);
    }

    /// A number in upper-case hexadecimal, `digits` of it.
    pub fn hex(t: *Text, value: u32, comptime digits: u4) void {
        var out: [digits]u8 = undefined;
        for (&out, 0..) |*c, i| {
            const shift: u5 = @intCast((digits - 1 - i) * 4);
            c.* = "0123456789ABCDEF"[(value >> shift) & 0xF];
        }
        t.add(&out);
    }

    /// A number as CSS writes it: whole without a point, else to three
    /// places at most.
    pub noinline fn number(t: *Text, x: f32) void {
        if (std.math.isNan(x)) return t.add("NaN");
        if (std.math.isInf(x)) return t.add(if (x > 0) "infinity" else "-infinity");
        if (@abs(x) >= 1e12) {
            if (@abs(x) >= 9e18) return t.add(if (x > 0) "9e18+" else "-9e18+");
            return t.int(@intFromFloat(@round(x)));
        }
        const thousandths: i64 = @intFromFloat(@round(@as(f64, x) * 1000));
        const whole = @divTrunc(thousandths, 1000);
        const part: u64 = @abs(@rem(thousandths, 1000));
        if (thousandths < 0 and whole == 0) t.add("-");
        t.int(whole);
        if (part == 0) return;
        t.add(".");
        const digits = [3]u8{ '0' + @as(u8, @intCast(part / 100)), '0' + @as(u8, @intCast(part / 10 % 10)), '0' + @as(u8, @intCast(part % 10)) };
        var n: usize = 3;
        while (digits[n - 1] == '0') n -= 1;
        t.add(digits[0..n]);
    }

    /// An enum's value as the keyword it stands for: `sans_serif` as
    /// `sans-serif`.
    pub fn keyword(t: *Text, value: anytype) void {
        // Blink's legacy keywords - `-webkit-center` - with their dash.
        if (std.mem.startsWith(u8, @tagName(value), "webkit_")) t.add("-");
        t.dashed(@tagName(value));
    }

    /// `name` with each `_` written as `-`.
    pub noinline fn dashed(t: *Text, name: []const u8) void {
        const start = t.len;
        t.add(name);
        for (t.buffer[start..t.len]) |*c| {
            if (c.* == '_') c.* = '-';
        }
    }

    /// The bools of a packed struct that are set, as keywords one space
    /// apart; `none_word` when none is.
    pub fn flags(t: *Text, value: anytype, none_word: []const u8) void {
        const start = t.len;
        inline for (@typeInfo(@TypeOf(value)).@"struct".fields) |field| {
            if (field.type == bool and @field(value, field.name)) {
                if (t.len > start) t.add(" ");
                t.dashed(field.name);
            }
        }
        if (t.len == start) t.add(none_word);
    }

    pub noinline fn string(t: *Text, s: [*:0]const u8) void {
        t.add("\"");
        t.add(std.mem.span(s));
        t.add("\"");
    }

    pub noinline fn colour(t: *Text, c: css.Colour) void {
        if (c.current) t.add("currentcolor = ");
        const a: u8 = @truncate(c.argb >> 24);
        t.add("#");
        t.hex(c.argb & 0xFFFFFF, 6);
        if (a != 0xFF) t.hex(a, 2);
        if (c.space == .srgb and c.legacy and c.none == 0) return;
        t.add(" ");
        t.keyword(c.space);
        t.add("(");
        for (c.c, 0..) |component, i| {
            if (i > 0) t.add(" ");
            if (c.none & (@as(u8, 1) << @intCast(i)) != 0) t.add("none") else t.number(component);
        }
        if (c.alpha != 1 or c.none & 8 != 0) {
            t.add(" / ");
            if (c.none & 8 != 0) t.add("none") else t.number(c.alpha);
        }
        t.add(")");
    }
};

pub fn describe(style: *const css.Style, basis: f32, sink: anytype) void {
    var w = Writer(@TypeOf(sink)){ .sink = sink, .basis = basis };
    w.font(style.font);
    w.text(style.text);
    w.list(style.list);
    w.box(style.box);
    w.edges(style.edges);
    w.position(style.position);
    w.background(style.background);
    w.generated(style.generated);
    w.painting(style.painting);
    w.shape(style.shape);
    w.layout(style.layout);
    w.custom(style.custom);
}

fn Writer(comptime Sink: type) type {
    return struct {
        sink: Sink,
        /// What percentages are of where only a calculation holds them.
        basis: f32,
        t: Text = .{},

        const W = @This();

        fn group(w: *W, name: []const u8, address: *const anyopaque) void {
            w.sink.group(name, address);
        }

        /// The row of what is written so far, and a new value begun.
        noinline fn row(w: *W, name: []const u8) void {
            w.sink.row(name, w.t.slice());
            w.t = .{};
        }

        fn keywordRow(w: *W, name: []const u8, value: anytype) void {
            w.t.keyword(value);
            w.row(name);
        }

        noinline fn numberRow(w: *W, name: []const u8, value: f32, unit: []const u8) void {
            w.t.number(value);
            w.t.add(unit);
            w.row(name);
        }

        noinline fn colourRow(w: *W, name: []const u8, value: css.Colour) void {
            w.t.colour(value);
            w.row(name);
        }

        noinline fn optionalText(w: *W, name: []const u8, value: ?[*:0]const u8, none_word: []const u8) void {
            if (value) |v| w.t.add(std.mem.span(v)) else w.t.add(none_word);
            w.row(name);
        }

        noinline fn lengthPercentage(w: *W, v: css.LengthPercentage) void {
            switch (v.kind) {
                .length => {
                    w.t.number(v.px);
                    w.t.add("px");
                },
                .percentage => {
                    w.t.number(v.percent);
                    w.t.add("%");
                },
                .both => {
                    w.t.add("calc(");
                    w.t.number(v.percent);
                    w.t.add(if (v.px < 0) "% - " else "% + ");
                    w.t.number(@abs(v.px));
                    w.t.add("px)");
                },
                .expression => if (v.expression) |e| {
                    w.t.add("calc(...) = ");
                    w.t.number(w.sink.calc(e, w.basis));
                    w.t.add("px of ");
                    w.t.number(w.basis);
                    w.t.add("px");
                } else w.t.add("calc(?)"),
            }
        }

        noinline fn size(w: *W, s: css.Size) void {
            switch (s.kind) {
                .length_percentage => w.lengthPercentage(s.value),
                .fit_content_of => {
                    w.t.add("fit-content(");
                    w.lengthPercentage(s.value);
                    w.t.add(")");
                },
                else => w.t.keyword(s.kind),
            }
        }

        /// Four values, top, right, bottom and left, written once when
        /// they are the same.
        fn four(w: *W, name: []const u8, values: anytype, comptime one: fn (*W, @TypeOf(values[0])) void) void {
            const same = std.mem.eql(u8, std.mem.asBytes(&values[0]), std.mem.asBytes(&values[1])) and
                std.mem.eql(u8, std.mem.asBytes(&values[0]), std.mem.asBytes(&values[2])) and
                std.mem.eql(u8, std.mem.asBytes(&values[0]), std.mem.asBytes(&values[3]));
            for (values, 0..) |v, i| {
                if (same and i > 0) break;
                if (i > 0) w.t.add("  ");
                one(w, v);
            }
            w.row(name);
        }

        fn sizeOne(w: *W, s: css.Size) void {
            w.size(s);
        }
        fn lengthOne(w: *W, v: css.LengthPercentage) void {
            w.lengthPercentage(v);
        }
        fn pixelsOne(w: *W, v: f32) void {
            w.t.number(v);
            w.t.add("px");
        }
        fn borderStyleOne(w: *W, v: css.BorderStyle) void {
            w.t.keyword(v);
        }
        fn colourOne(w: *W, v: css.Colour) void {
            w.t.colour(v);
        }
        fn radiusOne(w: *W, v: css.Radius) void {
            w.lengthPercentage(v.horizontal);
            if (!std.mem.eql(u8, std.mem.asBytes(&v.horizontal), std.mem.asBytes(&v.vertical))) {
                w.t.add(" / ");
                w.lengthPercentage(v.vertical);
            }
        }

        fn font(w: *W, f: *const css.Font) void {
            w.group("Font", f);
            for (f.families[0..f.family_count], 0..) |family, i| {
                if (i > 0) w.t.add(", ");
                const name = std.mem.span(family.name);
                const quote = family.generic == .none and std.mem.indexOfScalar(u8, name, ' ') != null;
                if (quote) w.t.add("\"");
                w.t.add(name);
                if (quote) w.t.add("\"");
            }
            w.row("font-family");
            w.numberRow("font-size", f.size, "px");
            w.numberRow("font-weight", f.weight, "");
            w.t.keyword(f.style.kind);
            if (f.style.kind == .oblique and f.style.angle_given) {
                w.t.add(" ");
                w.t.number(f.style.angle);
                w.t.add("deg");
            }
            w.row("font-style");
            w.numberRow("font-width", f.width, "%");
            switch (f.line_height.kind) {
                .normal => w.t.add("normal"),
                .number => w.t.number(f.line_height.value),
                .length => {
                    w.t.number(f.line_height.value);
                    w.t.add("px");
                },
            }
            w.row("line-height");
            switch (f.size_adjust.kind) {
                .none => w.t.add("none"),
                .number => {
                    if (f.size_adjust.metric != .ex_height) {
                        w.t.keyword(f.size_adjust.metric);
                        w.t.add(" ");
                    }
                    w.t.number(f.size_adjust.value);
                },
                .from_font => {
                    w.t.keyword(f.size_adjust.metric);
                    w.t.add(" from-font");
                },
            }
            w.row("font-size-adjust");
            w.keywordRow("font-kerning", f.kerning);
            w.keywordRow("font-optical-sizing", f.optical_sizing);
            const synthesis = [_]struct { []const u8, css.Synthesis }{
                .{ "weight", f.synthesis_weight },
                .{ "style", f.synthesis_style },
                .{ "small-caps", f.synthesis_small_caps },
                .{ "position", f.synthesis_position },
            };
            for (synthesis) |one| if (one[1] == .auto) {
                if (w.t.len > 0) w.t.add(" ");
                w.t.add(one[0]);
            };
            if (w.t.len == 0) w.t.add("none");
            w.row("font-synthesis");
            w.keywordRow("font-variant-caps", f.variant_caps);
            w.keywordRow("font-variant-position", f.variant_position);
            w.t.flags(f.variant_ligatures, "normal");
            w.row("font-variant-ligatures");
            w.t.flags(f.variant_numeric, "normal");
            w.row("font-variant-numeric");
            w.t.flags(f.variant_east_asian, "normal");
            w.row("font-variant-east-asian");
            w.optionalText("font-variant-alternates", f.variant_alternates, "normal");
            if (f.variations) |axes| {
                for (axes[0..f.variation_count], 0..) |axis, i| {
                    if (i > 0) w.t.add(", ");
                    w.t.add("\"");
                    w.t.add(&axis.tag);
                    w.t.add("\" ");
                    w.t.number(axis.value);
                }
            }
            if (w.t.len == 0) w.t.add("normal");
            w.row("font-variation-settings");
        }

        fn text(w: *W, t: *const css.Text) void {
            w.group("Text", t);
            w.colourRow("color", t.color);
            w.keywordRow("direction", t.direction);
            w.keywordRow("writing-mode", t.writing_mode);
            w.keywordRow("text-orientation", t.text_orientation);
            w.keywordRow("text-align", t.text_align);
            w.keywordRow("text-align-last", t.text_align_last);
            w.t.keyword(t.text_transform.kind);
            if (t.text_transform.full_width) w.t.add(" full-width");
            if (t.text_transform.full_size_kana) w.t.add(" full-size-kana");
            w.row("text-transform");
            w.lengthPercentage(t.text_indent.value);
            if (t.text_indent.hanging) w.t.add(" hanging");
            if (t.text_indent.each_line) w.t.add(" each-line");
            w.row("text-indent");
            if (t.letter_spacing.normal) w.t.add("normal") else w.lengthPercentage(t.letter_spacing.value);
            w.row("letter-spacing");
            w.lengthPercentage(t.word_spacing);
            w.row("word-spacing");
            w.keywordRow("white-space-collapse", t.white_space_collapse);
            w.keywordRow("text-wrap-mode", t.text_wrap_mode);
            w.keywordRow("text-wrap-style", t.text_wrap_style);
            w.t.number(t.tab_size.value);
            if (t.tab_size.is_length) w.t.add("px");
            w.row("tab-size");
            w.keywordRow("word-break", t.word_break);
            w.keywordRow("overflow-wrap", t.overflow_wrap);
            w.keywordRow("line-break", t.line_break);
            w.keywordRow("hyphens", t.hyphens);
            w.optionalText("hyphenate-character", t.hyphenate_character, "auto");
            w.keywordRow("text-rendering", t.text_rendering);
            w.t.flags(t.text_underline_position, "auto");
            w.row("text-underline-position");
            if (t.text_underline_offset.auto) w.t.add("auto") else w.lengthPercentage(t.text_underline_offset.value);
            w.row("text-underline-offset");
            w.keywordRow("text-decoration-skip-ink", t.text_decoration_skip_ink);
            w.keywordRow("visibility", t.visibility);
            if (t.color_scheme.names) |names| {
                w.t.add(std.mem.span(names));
                if (t.color_scheme.only) w.t.add(" only");
            } else w.t.add("normal");
            w.row("color-scheme");
            if (t.quotes.strings) |strings| {
                for (strings[0..t.quotes.count], 0..) |s, i| {
                    if (i > 0) w.t.add(" ");
                    w.t.string(s);
                }
            } else w.t.keyword(t.quotes.kind);
            w.row("quotes");
        }

        fn list(w: *W, l: *const css.List) void {
            w.group("List", l);
            switch (l.list_style_type.kind) {
                .none => w.t.add("none"),
                .counter_style => w.t.add(std.mem.span(l.list_style_type.name)),
                .string => w.t.string(l.list_style_type.name),
            }
            w.row("list-style-type");
            w.keywordRow("list-style-position", l.list_style_position);
            w.optionalText("list-style-image", l.list_style_image, "none");
        }

        fn display(w: *W, d: css.Display) void {
            if (d.box != .normal) return w.t.keyword(d.box);
            if (d.internal != .none) return w.t.keyword(d.internal);
            const legacy: ?[]const u8 = if (d.list_item)
                (if (d.outside == .block and d.inside == .flow) "list-item" else null)
            else switch (d.outside) {
                .block => switch (d.inside) {
                    .flow => "block",
                    .flow_root => "flow-root",
                    .flex => "flex",
                    .grid => "grid",
                    .table => "table",
                    else => null,
                },
                .@"inline" => switch (d.inside) {
                    .flow => "inline",
                    .flow_root => "inline-block",
                    .flex => "inline-flex",
                    .grid => "inline-grid",
                    .table => "inline-table",
                    .ruby => "ruby",
                    .math => "math",
                },
                .run_in => if (d.inside == .flow) "run-in" else null,
            };
            if (legacy) |name| return w.t.add(name);
            w.t.keyword(d.outside);
            w.t.add(" ");
            w.t.keyword(d.inside);
            if (d.list_item) w.t.add(" list-item");
        }

        fn box(w: *W, b: *const css.Box) void {
            w.group("Box", b);
            w.display(b.display);
            w.row("display");
            w.keywordRow("box-sizing", b.box_sizing);
            const sizes = [_]struct { []const u8, css.Size }{
                .{ "width", b.width },         .{ "height", b.height },
                .{ "min-width", b.min_width }, .{ "min-height", b.min_height },
                .{ "max-width", b.max_width }, .{ "max-height", b.max_height },
            };
            for (sizes) |one| {
                w.size(one[1]);
                w.row(one[0]);
            }
            if (b.aspect_ratio.auto) w.t.add("auto");
            if (b.aspect_ratio.width != 0 or b.aspect_ratio.height != 0) {
                if (w.t.len > 0) w.t.add(" ");
                w.t.number(b.aspect_ratio.width);
                w.t.add(" / ");
                w.t.number(b.aspect_ratio.height);
            }
            w.row("aspect-ratio");
            w.numberRow("zoom", b.zoom, "");
            // As getComputedStyle writes it (Chrome 158): `first
            // baseline` as `baseline`, `flex-start` and `flex-end` as
            // `flow-start` and `flow-end` (its `safe` or `unsafe` is in
            // `css.Layout`, not written).
            switch (b.align_content) {
                .first_baseline => w.t.add("baseline"),
                .last_baseline => w.t.add("last baseline"),
                .flex_start, .flow_start => w.t.add("flow-start"),
                .flex_end, .flow_end => w.t.add("flow-end"),
                else => |v| w.t.keyword(v),
            }
            w.row("align-content");
            if (b.vertical_align.kind == .length) w.lengthPercentage(b.vertical_align.value) else w.t.keyword(b.vertical_align.kind);
            w.row("vertical-align");
            w.keywordRow("overflow-x", b.overflow_x);
            w.keywordRow("overflow-y", b.overflow_y);
            w.numberRow("opacity", b.opacity, "");
            w.keywordRow("unicode-bidi", b.unicode_bidi);
            w.keywordRow("isolation", b.isolation);
            w.keywordRow("mix-blend-mode", b.mix_blend_mode);
            w.t.flags(b.text_decoration_line, "none");
            w.row("text-decoration-line");
            w.keywordRow("text-decoration-style", b.text_decoration_style);
            w.colourRow("text-decoration-color", b.text_decoration_color);
            if (b.text_decoration_thickness.kind == .length) w.lengthPercentage(b.text_decoration_thickness.value) else w.t.keyword(b.text_decoration_thickness.kind);
            w.row("text-decoration-thickness");
            w.lengthPercentage(b.transform_origin.x);
            w.t.add(" ");
            w.lengthPercentage(b.transform_origin.y);
            if (b.transform_origin.z != 0) {
                w.t.add(" ");
                w.t.number(b.transform_origin.z);
                w.t.add("px");
            }
            w.row("transform-origin");
            if (b.filters) |filters| {
                for (filters[0..b.filter_count], 0..) |f, i| {
                    if (i > 0) w.t.add(" ");
                    w.filter(f);
                }
            }
            if (w.t.len == 0) w.t.add("none");
            w.row("filter");
            w.optionalText("clip-path", b.clip_path, "none");
            w.optionalText("mask-image", b.mask_image, "none");
            w.keywordRow("mask-type", b.mask_type);
            w.optionalText("view-transition-name", b.view_transition_name, "none");
            w.optionalText("view-transition-class", b.view_transition_class, "none");
        }

        fn filter(w: *W, f: css.Filter) void {
            w.t.keyword(f.kind);
            w.t.add("(");
            switch (f.kind) {
                .url => if (f.url) |u| w.t.add(std.mem.span(u)),
                .blur => {
                    w.t.number(f.amount);
                    w.t.add("px");
                },
                .hue_rotate => {
                    w.t.number(f.amount);
                    w.t.add("deg");
                },
                .drop_shadow => {
                    w.t.colour(f.colour);
                    w.t.add(" ");
                    w.t.number(f.x);
                    w.t.add("px ");
                    w.t.number(f.y);
                    w.t.add("px ");
                    w.t.number(f.blur);
                    w.t.add("px");
                },
                else => w.t.number(f.amount),
            }
            w.t.add(")");
        }

        fn edges(w: *W, e: *const css.Edges) void {
            w.group("Edges", e);
            w.four("margin", e.margin, sizeOne);
            w.four("padding", e.padding, lengthOne);
            w.four("border-width", e.border_width, pixelsOne);
            w.four("border-style", e.border_style, borderStyleOne);
            w.four("border-color", e.border_color, colourOne);
            w.four("border-radius", e.radius, radiusOne);
        }

        fn position(w: *W, p: *const css.Position) void {
            w.group("Position", p);
            w.four("inset", p.inset, sizeOne);
        }

        fn background(w: *W, b: *const css.Background) void {
            w.group("Background", b);
            w.colourRow("background-color", b.color);
        }

        fn generated(w: *W, g: *const css.Generated) void {
            w.group("Generated", g);
            switch (g.content) {
                .normal, .none => w.t.keyword(g.content),
                .list => if (g.content_items) |items| {
                    for (items[0..g.content_count], 0..) |item, i| {
                        if (i > 0) w.t.add(" ");
                        w.contentItem(item);
                    }
                },
            }
            if (g.content_alt) |alt| {
                w.t.add(" / ");
                w.t.string(alt);
            }
            w.row("content");
            w.counters("counter-reset", g.counter_reset, g.reset_count);
            w.counters("counter-increment", g.counter_increment, g.increment_count);
            w.counters("counter-set", g.counter_set, g.set_count);
        }

        fn contentItem(w: *W, item: css.ContentItem) void {
            switch (item.kind) {
                .string => w.t.string(item.text),
                .url => {
                    w.t.add("url(");
                    w.t.add(std.mem.span(item.text));
                    w.t.add(")");
                },
                .counter, .counters => {
                    w.t.keyword(item.kind);
                    w.t.add("(");
                    w.t.add(std.mem.span(item.text));
                    if (item.kind == .counters) {
                        w.t.add(", ");
                        w.t.string(item.separator);
                    }
                    w.t.add(", ");
                    w.t.add(std.mem.span(item.style));
                    w.t.add(")");
                },
                .attr => {
                    w.t.add("attr(");
                    w.t.add(std.mem.span(item.text));
                    w.t.add(")");
                },
                else => w.t.keyword(item.kind),
            }
        }

        fn counters(w: *W, name: []const u8, list_of: ?[*]const css.Counter, count: u32) void {
            if (list_of) |all| {
                for (all[0..count], 0..) |c, i| {
                    if (i > 0) w.t.add(" ");
                    if (c.reversed) w.t.add("reversed(");
                    w.t.add(std.mem.span(c.name));
                    if (c.reversed) w.t.add(")");
                    if (c.value_given) {
                        w.t.add(" ");
                        w.t.int(c.value);
                    }
                }
            }
            if (w.t.len == 0) w.t.add("none");
            w.row(name);
        }

        fn paint(w: *W, name: []const u8, p: css.Paint) void {
            switch (p.kind) {
                .colour => w.t.colour(p.colour),
                .url => {
                    w.t.add("url(");
                    if (p.url) |u| w.t.add(std.mem.span(u));
                    w.t.add(")");
                    switch (p.fallback) {
                        .not_given => {},
                        .none => w.t.add(" none"),
                        .colour => {
                            w.t.add(" ");
                            w.t.colour(p.colour);
                        },
                    }
                },
                else => w.t.keyword(p.kind),
            }
            w.row(name);
        }

        fn painting(w: *W, p: *const css.Painting) void {
            w.group("Painting", p);
            w.paint("fill", p.fill);
            w.numberRow("fill-opacity", p.fill_opacity, "");
            w.keywordRow("fill-rule", p.fill_rule);
            w.paint("stroke", p.stroke);
            w.lengthPercentage(p.stroke_width);
            w.row("stroke-width");
            w.numberRow("stroke-opacity", p.stroke_opacity, "");
            w.keywordRow("stroke-linecap", p.stroke_linecap);
            w.keywordRow("stroke-linejoin", p.stroke_linejoin);
            w.numberRow("stroke-miterlimit", p.stroke_miterlimit, "");
            if (p.stroke_dasharray) |dashes| {
                for (dashes[0..p.dash_count], 0..) |d, i| {
                    if (i > 0) w.t.add(", ");
                    w.lengthPercentage(d);
                }
            }
            if (w.t.len == 0) w.t.add("none");
            w.row("stroke-dasharray");
            w.lengthPercentage(p.stroke_dashoffset);
            w.row("stroke-dashoffset");
            w.optionalText("marker-start", p.marker_start, "none");
            w.optionalText("marker-mid", p.marker_mid, "none");
            w.optionalText("marker-end", p.marker_end, "none");
            if (p.paint_order_normal) w.t.add("normal") else for (p.paint_order, 0..) |part, i| {
                if (i > 0) w.t.add(" ");
                w.t.keyword(part);
            }
            w.row("paint-order");
            w.keywordRow("text-anchor", p.text_anchor);
            w.keywordRow("dominant-baseline", p.dominant_baseline);
            w.keywordRow("color-interpolation", p.color_interpolation);
            w.keywordRow("color-interpolation-filters", p.color_interpolation_filters);
            w.keywordRow("shape-rendering", p.shape_rendering);
            w.keywordRow("image-rendering", p.image_rendering);
            w.keywordRow("clip-rule", p.clip_rule);
        }

        fn custom(w: *W, c: *const css.Custom) void {
            w.group("Custom properties", c);
            const all = c.properties orelse return;
            for (all[0..c.count]) |p| {
                w.t.add(std.mem.span(p.value));
                w.row(std.mem.span(p.name));
            }
        }

        /// The layout's group (css.library 1.7): positioning, floats,
        /// tables, flex boxes, what overflows.
        fn layout(w: *W, l: *const css.Layout) void {
            w.group("Layout", l);
            w.keywordRow("position", l.position);
            w.keywordRow("float", l.float);
            w.keywordRow("clear", l.clear);
            if (l.z_index_auto) w.t.add("auto") else w.t.number(@floatFromInt(l.z_index));
            w.row("z-index");
            w.keywordRow("pointer-events", l.pointer_events);
            w.keywordRow("table-layout", l.table_layout);
            w.keywordRow("border-collapse", l.border_collapse);
            w.t.number(l.border_spacing[0]);
            w.t.add("px ");
            w.t.number(l.border_spacing[1]);
            w.t.add("px");
            w.row("border-spacing");
            w.keywordRow("flex-direction", l.flex_direction);
            w.keywordRow("flex-wrap", l.flex_wrap);
            w.t.number(l.flex_grow);
            w.t.add(" ");
            w.t.number(l.flex_shrink);
            w.t.add(" ");
            w.size(l.flex_basis);
            w.row("flex");
            w.numberRow("order", @floatFromInt(l.order), "");
            const alignments = [_]struct { []const u8, css.Alignment }{
                .{ "justify-content", l.justify_content }, .{ "align-items", l.align_items },
                .{ "align-self", l.align_self },           .{ "justify-items", l.justify_items },
                .{ "justify-self", l.justify_self },
            };
            for (alignments) |one| {
                // As getComputedStyle writes them (Chrome 158).
                if (one[1].legacy) w.t.add("legacy ");
                if (one[1].overflow != .none) {
                    w.t.keyword(one[1].overflow);
                    w.t.add(" ");
                }
                switch (one[1].kind) {
                    .last_baseline => w.t.add("last baseline"),
                    .flex_start, .flow_start => w.t.add("flow-start"),
                    .flex_end, .flow_end => w.t.add("flow-end"),
                    else => |k| w.t.keyword(k),
                }
                w.row(one[0]);
            }
            const gaps = [_]struct { []const u8, css.Gap }{ .{ "row-gap", l.row_gap }, .{ "column-gap", l.column_gap } };
            for (gaps) |one| {
                if (one[1].normal) w.t.add("normal") else w.lengthPercentage(one[1].value);
                w.row(one[0]);
            }
            w.keywordRow("text-overflow", l.text_overflow[0].kind);
            w.keywordRow("shape-outside", l.shape_outside.kind);
        }

        fn shape(w: *W, s: *const css.Shape) void {
            w.group("Shape", s);
            w.colourRow("stop-color", s.stop_color);
            w.numberRow("stop-opacity", s.stop_opacity, "");
            w.colourRow("flood-color", s.flood_color);
            w.numberRow("flood-opacity", s.flood_opacity, "");
            w.colourRow("lighting-color", s.lighting_color);
            w.keywordRow("alignment-baseline", s.alignment_baseline);
            if (s.baseline_shift == .length) w.lengthPercentage(s.baseline_shift_value) else w.t.keyword(s.baseline_shift);
            w.row("baseline-shift");
            w.keywordRow("vector-effect", s.vector_effect);
        }
    };
}

/// The display of a style as one keyword or two, for the list of
/// elements.
pub fn displayOf(d: css.Display, into: *Text) void {
    var w = Writer(*const NoSink){ .sink = &no_sink, .basis = 0 };
    w.display(d);
    into.add(w.t.slice());
}

const NoSink = struct {
    fn group(_: *const NoSink, _: []const u8, _: *const anyopaque) void {}
    fn row(_: *const NoSink, _: []const u8, _: []const u8) void {}
    fn calc(_: *const NoSink, _: *const css.Calc, _: f32) f32 {
        return 0;
    }
};
const no_sink = NoSink{};

const TestSink = struct {
    rows: std.ArrayList(u8) = .empty,
    groups: u32 = 0,

    fn group(s: *TestSink, name: []const u8, address: *const anyopaque) void {
        _ = name;
        _ = address;
        s.groups += 1;
    }
    fn row(s: *TestSink, name: []const u8, value: []const u8) void {
        s.rows.appendSlice(std.testing.allocator, name) catch unreachable;
        s.rows.appendSlice(std.testing.allocator, ": ") catch unreachable;
        s.rows.appendSlice(std.testing.allocator, value) catch unreachable;
        s.rows.append(std.testing.allocator, '\n') catch unreachable;
    }
    fn calc(_: *TestSink, _: *const css.Calc, basis: f32) f32 {
        return basis / 2;
    }
};

test "a style written out" {
    const families = [_]css.Family{ .{ .name = "Liberation Sans" }, .{ .name = "sans-serif", .generic = .sans_serif } };
    const font = css.Font{ .families = &families, .family_count = 2, .size = 20, .weight = 700 };
    const text = css.Text{ .color = .{ .argb = 0xFF336699 } };
    const list = css.List{ .list_style_type = .{ .name = "disc" } };
    const box = css.Box{ .display = .{ .outside = .block, .inside = .flow_root }, .width = .{ .kind = .length_percentage, .value = .{ .px = 4, .percent = 50, .kind = .both } } };
    var edges = css.Edges{};
    edges.padding = .{ .{ .px = 1 }, .{ .px = 2 }, .{ .px = 1 }, .{ .px = 2 } };
    const style = css.Style{
        .font = &font,
        .text = &text,
        .list = &list,
        .painting = &.{},
        .box = &box,
        .edges = &edges,
        .position = &.{},
        .background = &.{ .color = .{ .argb = 0x80FF0000, .alpha = 0.5, .c = .{ 1, 0, 0 } } },
        .shape = &.{},
        .generated = &.{},
        .custom = &.{ .count = 1, .properties = &[_]css.CustomProperty{.{ .name = "--gap", .value = "12px" }} },
        .layout = &.{ .float = .left, .flex_grow = 2, .justify_content = .{ .kind = .flex_start, .overflow = .safe }, .align_items = .{ .kind = .flow_end }, .align_self = .{ .kind = .last_baseline } },
    };
    var sink = TestSink{};
    defer sink.rows.deinit(std.testing.allocator);
    describe(&style, 100, &sink);
    try std.testing.expectEqual(@as(u32, 12), sink.groups);
    const all = sink.rows.items;
    const want = [_][]const u8{
        "font-family: \"Liberation Sans\", sans-serif\n",
        "font-size: 20px\n",
        "font-weight: 700\n",
        "color: #336699\n",
        "display: flow-root\n",
        "width: calc(50% + 4px)\n",
        "padding: 1px  2px  1px  2px\n",
        "margin: 0px\n",
        "background-color: #FF000080\n",
        "list-style-type: disc\n",
        "font-synthesis: weight style small-caps position\n",
        "--gap: 12px\n",
        "color-scheme: normal\n",
        "paint-order: normal\n",
        "font-style: normal\n",
        "float: left\n",
        "flex: 2 1 auto\n",
        "justify-content: safe flow-start\n",
        "align-items: flow-end\n",
        "align-self: last baseline\n",
    };
    for (want) |line| {
        if (std.mem.indexOf(u8, all, line) == null) {
            std.debug.print("missing: {s}in:\n{s}\n", .{ line, all });
            return error.TestUnexpectedResult;
        }
    }
}

test "numbers as CSS writes them" {
    var t = Text{};
    t.number(16);
    t.add(" ");
    t.number(0.5);
    t.add(" ");
    t.number(1.0 / 3.0);
    t.add(" ");
    t.number(-2.25);
    t.add(" ");
    t.number(-0.5);
    t.add(" ");
    t.number(1099511627776);
    t.add(" ");
    t.hex(0xA0B1C2, 6);
    try std.testing.expectEqualStrings("16 0.5 0.333 -2.25 -0.5 1099511627776 A0B1C2", t.slice());
}
