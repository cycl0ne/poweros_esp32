// SPDX-License-Identifier: MIT
//! What a page reaches the system through (the plan's §3.2).
//!
//! **The styling seam** (`Styler`): style sheets, declaration blocks and
//! a cascade walked through the tree - css.library's calls in
//! html.library, the `css` module itself in a host test or tool.
//!
//! **The text seam** (`Fonts`): a font opened for each computed font
//! group, its measures, and how far a text in it moves the point, read
//! from left to right or from right to left; and the levels of Unicode's
//! bidirectional algorithm (UAX #9) of a text. In html.library a font is
//! diskfont's and the width graphics' own, so the layout measures what
//! graphics draws, and the levels are truetypeshaping.library's
//! (`BidiLevels`); a host tool measures with truetype.library's code and
//! takes the levels from truetypeshaping's; the module's own tests take
//! `Fixed`, a font of fixed advances, and no levels: every text read
//! from left to right but where a test brings its own. A MathML
//! formula reads its font's tables and glyphs by number through the
//! same seam (`table`, `glyph`, `glyphBox`, since 1.53): truetype's
//! for an outline in html.library and in a host tool; `Fixed` has
//! none, and a formula is laid out by MathML Core's fallbacks.
//!
//! **The picture seam** (`Pictures`): a picture a page names fetched
//! and made, and its natural size. In html.library the bytes come
//! through the program's fetch hook and datatypes.library makes the
//! picture; the module's own tests answer with sizes of their own.
//!
//! **The media seam** (`Media`, since 1.58): a film or a sound a
//! `<video>` or an `<audio>` names fetched and made, played, paused and
//! moved, and asked where it is. In html.library the bytes come through
//! the fetch hook and datatypes.library makes a movie or a sound object
//! of them, which plays itself on a process of its own; a host tool
//! decodes the film itself; without one nothing is played: the page
//! shows posters and controls standing.
//!
//! All are tables of functions with a context, so the layout is built
//! once whatever stands behind them.

const std = @import("std");
const css = @import("sdk").css;
const vector = @import("sdk").vector;
const utf8 = @import("sdk").utility.utf8;

/// The layout's unit: 64ths of a pixel, as browsers count.
pub const unit: i32 = 64;

/// A CSS length in pixels in the layout's unit, the fraction below a
/// 64th dropped, as Blink's `LayoutUnit` takes a float.
pub fn fromPx(px: f32) i32 {
    const scaled = @as(f64, px) * unit;
    if (!(scaled == scaled)) return 0;
    const most: f64 = std.math.maxInt(i32) / 2;
    return @intFromFloat(@max(-most, @min(most, @trunc(scaled))));
}

/// A count of 64ths made of a float its caller rounded as it wants it,
/// held within what 32 bits hold - none for a NaN -: a float as Blink's
/// `LayoutUnit` takes one, saturating.
pub fn clampUnits(v: f64) i32 {
    if (!(v == v)) return 0;
    return @intFromFloat(@max(@as(f64, std.math.minInt(i32)), @min(@as(f64, std.math.maxInt(i32)), v)));
}

/// A font's measures at the size it was opened at, in 64ths of a pixel.
pub const Metrics = struct {
    /// Above the baseline and below it, each a whole number of pixels
    /// as graphics draws the font, and the gap the font asks between
    /// lines.
    ascent: i32,
    descent: i32,
    line_gap: i32 = 0,
    /// The heights of a lower-case x and of a capital.
    x_height: i32 = 0,
    cap_height: i32 = 0,
    /// The same on the nearest 64th, the half up - not down to one -, as
    /// Blink takes them for `text-box-edge: ex` and `cap`
    /// (`LayoutUnit::FromFloatRound`, since 1.71); 0 where the font tells
    /// none (`edgeOf`).
    ex_edge: i32 = 0,
    cap_edge: i32 = 0,
    /// How far below the baseline an underline's top is, and how thick
    /// it is.
    underline_offset: i32 = 0,
    underline_thickness: i32 = 0,
    /// How far above the baseline a line through has its bottom, and how
    /// thick it is.
    strikeout_offset: i32 = 0,
    strikeout_thickness: i32 = 0,
    /// The advances of a space, of `0` and of `水`; 0 where the font has
    /// none.
    space: i32 = 0,
    zero: i32 = 0,
    ideograph: i32 = 0,
    /// The font's own average advance (`OS/2`'s `xAvgCharWidth`) and how
    /// wide its box is (`head`'s `xMax` less its `xMin`), in its units,
    /// and the units of its em; 0 where it does not say. What a field's
    /// `size` and `cols` count in (`fields.fieldLength`, since 1.35).
    average: i32 = 0,
    widest: i32 = 0,
    units_per_em: i32 = 0,
    /// Whether a text's measures are its advances kerned, in 64ths of a
    /// pixel: so that a space's kerning with the character next to it is
    /// what they read apart less what they read together, as a browser
    /// sets a word and its space closer by it (since 1.51).
    kerned: bool = false,
    /// The part of the em above the baseline, in 64ths: the font's
    /// typographic ascender (`OS/2`'s `sTypoAscender`) of its typographic
    /// ascender and descender together, times the em, on the nearest
    /// 64th (`emAscentOf`) - its em box, as Blink normalizes it
    /// (`NormalizedTypoAscentAndDescent`), what a ruby annotation is set
    /// on and sized by. 0 where the font tells none: the box is then
    /// split as its ascent and descent split (`emBox`). Since 1.62.
    em_ascent: i32 = 0,

    /// `line-height: normal`: the ascent, the descent and the gap, each
    /// in whole pixels.
    pub fn normalLineHeight(m: *const Metrics) i32 {
        return m.ascent + m.descent + roundPixels(m.line_gap);
    }

    /// The font's em box at an em of `size` 64ths, from its baseline up
    /// and down, in 64ths (`em_ascent`); the size's own 64ths together.
    pub fn emBox(m: *const Metrics, size: i32) [2]i32 {
        const above = if (m.em_ascent > 0) m.em_ascent else emAscentOf(m.ascent, -m.descent, size);
        return .{ above, size - above };
    }
};

/// The size `font` is drawn at, `font-size-adjust` taken (CSS Fonts 5's
/// 2.6): its size times the value over the aspect the metric has in
/// `m`, the measures of its first font at its own size - `ex-height`
/// its x-height, `cap-height` its capitals', `ch-width` the advance of
/// `0`, `ic-width` and `ic-height` that of `水` (an em where the font has
/// none) -, each of the em, as Blink takes them
/// (`FontSizeFunctions::MetricsMultiplierAdjustedFontSize`). Its own
/// size for `none`, for `from-font` - the font's own aspect, so the
/// size it is -, and where the font cannot say. Since 1.76.
pub fn adjustedSize(font: *const css.Font, m: *const Metrics) f32 {
    const adjust = font.size_adjust;
    if (adjust.kind != .number or !(font.size > 0)) return font.size;
    const of = aspect(adjust.metric, m, font.size);
    if (!(of > 0)) return font.size;
    return @max(0, snapped(font.size * adjust.value / of));
}

/// `px` on the nearest 64th, as an em is kept: a face scaled again by
/// its rule's `size-adjust` comes out on the size Blink's float gives
/// (since 1.76).
pub fn snapped(px: f32) f32 {
    const scaled: f32 = @floatFromInt(unit);
    return @round(px * scaled) / scaled;
}

/// What of the em at `size` pixels `metric` is in `m` (`adjustedSize`):
/// 0 where the font cannot say. Since 1.76.
pub fn aspect(metric: css.FontMetric, m: *const Metrics, size: f32) f32 {
    const em: f32 = size * @as(f32, @floatFromInt(unit));
    if (!(em > 0)) return 0;
    const measure: i32 = switch (metric) {
        .ex_height => m.x_height,
        .cap_height => m.cap_height,
        .ch_width => m.zero,
        .ic_width, .ic_height => if (m.ideograph > 0) m.ideograph else return 1,
    };
    return @as(f32, @floatFromInt(@max(measure, 0))) / em;
}

/// `units` of a font's own, of `units_per_em` to the em, at an em of
/// `em` 64ths, on the nearest 64th, the half up (`Metrics.ex_edge`,
/// `cap_edge`, since 1.71); 0 for none.
pub fn edgeOf(units: i32, em: i32, units_per_em: i32) i32 {
    if (units <= 0 or units_per_em <= 0 or em <= 0) return 0;
    const scaled = @as(i64, units) * em;
    return @intCast(@min(@divFloor(2 * scaled + units_per_em, 2 * @as(i64, units_per_em)), std.math.maxInt(i32) / 2));
}

/// The part of an em of `size` 64ths above the baseline of a font whose
/// typographic line is `ascender` up and `descender` (negative) down,
/// in its units: `size` times the ascender over the two together, on the
/// nearest 64th, the half away from 0, as Blink normalizes the em box
/// (`TrySetNormalizedTypoAscentAndDescent`); 0 for a line that is no
/// such split - none, or one whose ascender is below the baseline or
/// above the line's top. Since 1.62.
pub fn emAscentOf(ascender: i32, descender: i32, size: i32) i32 {
    const height: i64 = @as(i64, ascender) - descender;
    if (ascender <= 0 or height <= 0 or ascender > height) return 0;
    const scaled = @as(i64, ascender) * size;
    return @intCast(@divFloor(2 * scaled + height, 2 * height));
}

/// What a font's `OS/2` and `head` tables, as its file has them, say of
/// its widths, in its units (`Metrics.average`, `Metrics.widest`): 0
/// where a table is missing or too short.
pub fn tableWidths(os2: []const u8, head: []const u8) [2]i32 {
    const average: i32 = if (os2.len >= 4) std.mem.readInt(i16, os2[2..4], .big) else 0;
    const widest: i32 = if (head.len >= 42) @as(i32, std.mem.readInt(i16, head[40..42], .big)) - std.mem.readInt(i16, head[36..38], .big) else 0;
    return .{ @max(average, 0), @max(widest, 0) };
}

/// What a font's `OS/2` table, as its file has it, says of its
/// typographic line: its ascender and its descender (`sTypoAscender`,
/// `sTypoDescender`, negative below the baseline), in its units, whether
/// or not it asks to be set by them - what its em box is split by
/// (`emAscentOf`, since 1.62); 0s where the table is missing or too
/// short.
pub fn typoSplit(os2: []const u8) [2]i32 {
    if (os2.len < 72) return .{ 0, 0 };
    return .{ std.mem.readInt(i16, os2[68..70], .big), std.mem.readInt(i16, os2[70..72], .big) };
}

/// 64ths of a pixel rounded to whole pixels, the half away from zero.
pub fn roundPixels(value: i32) i32 {
    const whole = @divFloor(@as(i64, @abs(value)) + unit / 2, unit) * unit;
    return @intCast(if (value < 0) -whole else whole);
}

/// What graphics puts after each cluster, and after each word separator
/// as well, in 64ths of a pixel (`RPTAG_LetterSpacing`,
/// `RPTAG_WordSpacing`).
pub const Spacing = struct {
    letter: i32 = 0,
    word: i32 = 0,
};

/// How the paragraphs of a text the bidirectional algorithm reads get
/// their levels: 0, 1, or each by its first letter of a direction (P2,
/// P3), 0 where it has none.
pub const Base = enum(u8) { left_to_right, right_to_left, first_strong };

/// How the clusters of a column of vertical text stand (CSS's
/// `text-orientation`, and `sideways-lr`'s text turned the other way):
/// graphics.library 0.65's `TEXTORIENT_` values.
pub const Orientation = enum(u8) {
    /// Ideographs, kana and the like upright, Latin and the like turned
    /// a quarter clockwise with the middle of their line on the column's
    /// middle line (UAX #50's vertical orientation).
    mixed = 1,
    /// Every cluster upright.
    upright = 2,
    /// Every cluster turned a quarter clockwise, the baseline on the
    /// point.
    sideways = 3,
    /// Every cluster turned a quarter counter-clockwise, read up.
    sideways_left = 4,

    /// Whether its line's measures are split about the column's middle
    /// line - the central baseline -, as the upright clusters stand on
    /// it, rather than about the turned alphabetic baseline.
    pub fn central(o: Orientation) bool {
        return o == .mixed or o == .upright;
    }

    /// How far a font's text set so reaches from the line it stands on
    /// toward the line's over side and its under side, in 64ths, each
    /// a whole number of pixels: its ascent and descent about the
    /// alphabetic baseline turned with it; about the central one, the
    /// two halves of the font's line - the larger toward the over side
    /// -, as Blink splits them (`FontMetrics::Ascent(kCentralBaseline)`).
    /// Since html.library 1.29.
    pub fn sides(o: Orientation, m: *const Metrics) [2]i32 {
        if (!o.central()) return .{ m.ascent, m.descent };
        const whole = @divFloor(m.ascent + m.descent, unit);
        const half = @divFloor(whole, 2) * unit;
        return .{ whole * unit - half, half };
    }
};

/// The text seam.
pub const Fonts = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// The font `font` asks for - the first family of its list that
        /// is had, at its size, weight, width and slant -, opened, and
        /// its measures in `metrics`; null when no font can be.
        open: *const fn (context: *anyopaque, font: *const css.Font, metrics: *Metrics) ?*anyopaque,
        close: *const fn (context: *anyopaque, font: *anyopaque) void,
        /// How far `text` moves the point in `font`, in 64ths of a
        /// pixel: read from right to left where `rtl`, shaped and
        /// mirrored so, as it is drawn.
        width: *const fn (context: *anyopaque, font: *anyopaque, text: []const u8, spacing: Spacing, rtl: bool) i32,
        /// How far `text` moves the point along a column of vertical
        /// text, in 64ths of a pixel - down it, or up it for
        /// `.sideways_left` -: its clusters standing as `orientation`
        /// says, read from right to left where `rtl`, as it is drawn
        /// (graphics.library 0.65's `RPTAG_TextOrientation`). Null where
        /// the seam sets no columns.
        column: ?*const fn (context: *anyopaque, font: *anyopaque, text: []const u8, spacing: Spacing, orientation: Orientation, rtl: bool) i32 = null,
        /// The level of each byte of `text` (UTF-8) by Unicode's
        /// bidirectional algorithm, its paragraphs - each ended by a
        /// separator, a line feed - at levels as `base` says, into
        /// `levels`, as long as the text. False where they cannot be
        /// had; null where the seam has none.
        levels: ?*const fn (context: *anyopaque, text: []const u8, base: Base, levels: []u8) bool = null,
        /// Told each time the page is painted, its display list made
        /// anew, on the task that painted it: for the seam to make ready
        /// what drawing the list takes, so that a drawing opens nothing
        /// itself. Null where the seam has nothing to make.
        painted: ?*const fn (context: *anyopaque) void = null,
        /// The bytes of the OpenType table `tag` (four letters, the
        /// first highest, as truetype's `tableTag` makes it) of the font
        /// `font` draws its glyphs by number in (`glyph`): the file's own
        /// bytes, valid while `font` is open; null where it has no such
        /// table. A MathML formula's MATH table (since 1.53). Null where
        /// the seam reads no tables.
        table: ?*const fn (context: *anyopaque, font: *anyopaque, tag: u32) ?[]const u8 = null,
        /// The glyph `char` is in that font, by its character map: 0,
        /// its glyph of none, where it has none (since 1.53).
        glyph: ?*const fn (context: *anyopaque, font: *anyopaque, char: u32) u32 = null,
        /// A glyph's advance and the box of its ink, by its number, in
        /// 64ths of a pixel at the font's size (`GlyphBox`); false where
        /// the font has no glyph of that number (since 1.53).
        glyphBox: ?*const fn (context: *anyopaque, font: *anyopaque, glyph: u32, box: *GlyphBox) bool = null,
        /// How far the ink of `text` reaches as it is drawn in `font`
        /// (`Ink`): each glyph in the font it is drawn in - `font`'s
        /// own, or the fallback that has a character `font` lacks -,
        /// where it is laid, read from right to left and mirrored so
        /// where `rtl`; each glyph's box's sides on the nearest 64th, as
        /// `glyphBox` has it. False for a text of no ink (since 1.53).
        /// Null where the seam tells none: the text's characters are
        /// then measured in `font` alone.
        ink: ?*const fn (context: *anyopaque, font: *anyopaque, text: []const u8, rtl: bool, reach: *Ink) bool = null,
        /// The fonts other than its own that `text` is drawn in where
        /// `font` lacks its characters - the fallbacks the characters
        /// are drawn in -, each one's line (`Line`) into `lines`, as
        /// many as there is room for: how many that is. What a line of
        /// `line-height: normal` counts as well as the font's own, as
        /// Blink unites the fonts a text is drawn in into its box's
        /// (`InlineBoxState::AccumulateUsedFonts`). Null where the seam
        /// tells none: a text then counts its own font alone (since
        /// 1.57).
        fallbacks: ?*const fn (context: *anyopaque, font: *anyopaque, text: []const u8, lines: []Line) usize = null,
        /// How far `text` moves the point in `font`, in 64ths of a
        /// pixel, shaped with the text `before` it and `after` it as one
        /// - as Blink shapes a run of text that an inline box's edge
        /// cuts -, its own clusters counted: read from right to left
        /// where `rtl` (graphics.library 0.68's `RPTAG_TextContext`).
        /// False where it is not shaped so - a face drawn in several
        /// fonts or in colour, a graphics.library before it -: the text
        /// is then measured with a zero width joiner on a side whose
        /// letters join (`line.joinsOf`). Null where the seam shapes no
        /// text so (since 1.57).
        around: ?*const fn (context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: Spacing, rtl: bool, width: *i32) bool = null,
        /// `around` down a column of vertical text: how far `text` moves
        /// the point along a column set as `orientation` says (`column`),
        /// in 64ths of a pixel, shaped with the text `before` it and
        /// `after` it as one, its own clusters counted - graphics.library
        /// 0.68's `RPTAG_TextContext` with 0.65's `RPTAG_TextOrientation`,
        /// as Blink shapes a run of vertical text that an inline box's
        /// edge cuts: a colon of no script in a span of its own shaped as
        /// the ideographs beside it, Mongolian letters joined across a
        /// span. False where it is not shaped so; null where the seam
        /// shapes no column so (since 1.69).
        column_around: ?*const fn (context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: Spacing, orientation: Orientation, rtl: bool, length: *i32) bool = null,
        /// The glyph the character `char` is drawn as in that font as
        /// its text is shaped - in the face's language, its `locl`
        /// form; down a column (`down`), standing upright, its form for
        /// a column (`vert`) -, and where its ink lies along the line
        /// (`Along`), as Blink's `HanKerning` shapes the characters it
        /// sorts by their glyphs - after an ideograph of the font's
        /// (`han_before`), or `alone`, as a text of it alone is shaped.
        /// Since 1.70 the glyph of the font that draws it: the fallback
        /// that has the character where the face's own font lacks it,
        /// shaped with the face's features. False where it is drawn as
        /// more than one, no font draws it, or the seam tells none: the
        /// character is then sorted by its character map's glyph across
        /// (since 1.67).
        along: ?*const fn (context: *anyopaque, font: *anyopaque, char: u32, down: bool, alone: bool, out: *Along) bool = null,
        /// Where the ink of `text` drawn in `font` with `spacing` - from
        /// the left, read from right to left where `rtl` - crosses the
        /// band `top` to `bottom` below the baseline (64ths, less than 0
        /// above it), as Skia's `SkTextBlob::getIntercepts` finds it for
        /// Blink's `text-decoration-skip-ink`: for each glyph laid as
        /// it is drawn, in the font that draws it, the span across from
        /// the leftmost to the rightmost place its outline's segments
        /// cross the band's edges or have a point - an end or a control
        /// point - inside it (`interceptOf`); into `out`, in 64ths from
        /// the text's left, as many as there is room for: how many that
        /// is. The text laid out from `fraction` 64ths past a whole
        /// pixel, where its left stands on the page, its glyphs on the
        /// pixels they are drawn on. Null where the seam tells none: no
        /// line skips any ink (since 1.73).
        intercepts: ?*const fn (context: *anyopaque, font: *anyopaque, text: []const u8, spacing: Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []Span) usize = null,
    };

    /// A span across a text (`VTable.intercepts`), in 64ths from its
    /// left.
    pub const Span = struct { from: i32, to: i32 };

    /// Where the ink of `text` crosses the band `top` to `bottom` below
    /// its baseline (`VTable.intercepts`) - a band of no height where
    /// they are one, which its edge alone crosses -, into `out`: how
    /// many spans.
    pub fn intercepts(f: Fonts, font: *anyopaque, text: []const u8, spacing: Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []Span) usize {
        const find = f.vtable.intercepts orelse return 0;
        if (text.len == 0 or out.len == 0 or bottom < top) return 0;
        return @min(find(f.context, font, text, spacing, rtl, @mod(fraction, unit), top, bottom, out), out.len);
    }

    /// The span across in which a glyph's outline crosses a band, as
    /// Skia's `SkGlyph::ensureIntercepts` finds it: its segments - vector
    /// verbs and their points, in the font's units, y up - scaled by
    /// `scale` pixels a unit, the glyph's origin `x` pixels right and
    /// `up` pixels above the baseline; the band `top` to `bottom` pixels
    /// below the baseline. Each line's and curve's crossings of the
    /// band's two edges, and each of its points - ends and control
    /// points - strictly inside it, widen the span. Null where the glyph
    /// does not reach the band.
    pub fn interceptOf(verbs: []const u8, points: []const vector.Point, scale: f32, x: f32, up: f32, top: f32, bottom: f32) ?[2]f32 {
        var span: [2]f32 = .{ std.math.floatMax(f32), -std.math.floatMax(f32) };
        var p: usize = 0;
        var last: [2]f32 = .{ 0, 0 };
        var start: [2]f32 = .{ 0, 0 };
        const at = struct {
            fn pt(q: vector.Point, s: f32, dx: f32, dy: f32) [2]f32 {
                // Skia's glyph paths are y down.
                return .{ q.x * s + dx, -(q.y * s + dy) };
            }
        };
        for (verbs) |verb| {
            switch (verb) {
                vector.SEG_MOVE => {
                    if (p >= points.len) return null;
                    last = at.pt(points[p], scale, x, up);
                    start = last;
                    p += 1;
                },
                vector.SEG_LINE => {
                    if (p >= points.len) return null;
                    const q = at.pt(points[p], scale, x, up);
                    p += 1;
                    crossSegment(&span, &.{ last, q }, top, bottom);
                    last = q;
                },
                vector.SEG_QUAD => {
                    if (p + 1 >= points.len) return null;
                    const c = at.pt(points[p], scale, x, up);
                    const q = at.pt(points[p + 1], scale, x, up);
                    p += 2;
                    crossSegment(&span, &.{ last, c, q }, top, bottom);
                    last = q;
                },
                vector.SEG_CUBIC => {
                    if (p + 2 >= points.len) return null;
                    const c1 = at.pt(points[p], scale, x, up);
                    const c2 = at.pt(points[p + 1], scale, x, up);
                    const q = at.pt(points[p + 2], scale, x, up);
                    p += 3;
                    crossSegment(&span, &.{ last, c1, c2, q }, top, bottom);
                    last = q;
                },
                vector.SEG_CLOSE => {
                    // The contour closed by a line back to its start, as
                    // a path's iterator gives it.
                    if (last[0] != start[0] or last[1] != start[1]) crossSegment(&span, &.{ last, start }, top, bottom);
                    last = start;
                },
                else => return null,
            }
        }
        if (!(span[0] < span[1])) return null;
        return span;
    }

    /// A segment of degree 1 to 3 (`pts`, y down) widening `span` where
    /// it crosses the edges `top` and `bottom` or has a point strictly
    /// between them (`interceptOf`).
    fn crossSegment(span: *[2]f32, pts: []const [2]f32, top: f32, bottom: f32) void {
        for (pts) |q| {
            if (top < q[1] and q[1] < bottom) widen(span, q[0]);
        }
        for ([2]f32{ top, bottom }) |edge| {
            switch (pts.len) {
                2 => {
                    const t = (edge - pts[0][1]) / (pts[1][1] - pts[0][1]);
                    if (0 <= t and t < 1) widen(span, pts[0][0] + t * (pts[1][0] - pts[0][0]));
                },
                3 => {
                    // y(t) = a t² + b t + c.
                    const y0: f64 = pts[0][1];
                    const y1: f64 = pts[1][1];
                    const y2: f64 = pts[2][1];
                    const a = y0 - 2 * y1 + y2;
                    const b = 2 * (y1 - y0);
                    const c = y0 - edge;
                    var roots: [2]f64 = undefined;
                    const n = quadRoots(a, b, c, &roots);
                    for (roots[0..n]) |t| {
                        const u = 1 - t;
                        widen(span, @floatCast(u * u * pts[0][0] + 2 * u * t * pts[1][0] + t * t * pts[2][0]));
                    }
                },
                else => {
                    // The cubic's crossings, found on each of 16 pieces
                    // where y passes the edge, by halving.
                    const ys = [4]f64{ pts[0][1], pts[1][1], pts[2][1], pts[3][1] };
                    const xs = [4]f64{ pts[0][0], pts[1][0], pts[2][0], pts[3][0] };
                    const pieces = 16;
                    var t0: f64 = 0;
                    var v0 = cubicAt(ys, 0) - edge;
                    for (1..pieces + 1) |i| {
                        const t1 = @as(f64, @floatFromInt(i)) / pieces;
                        const v1 = cubicAt(ys, t1) - edge;
                        if (v0 == 0) {
                            widen(span, @floatCast(cubicAt(xs, t0)));
                        } else if ((v0 < 0) != (v1 < 0) and v1 != 0) {
                            var lo = t0;
                            var hi = t1;
                            var vlo = v0;
                            for (0..40) |_| {
                                const mid = (lo + hi) / 2;
                                const vm = cubicAt(ys, mid) - edge;
                                if ((vm < 0) == (vlo < 0)) {
                                    lo = mid;
                                    vlo = vm;
                                } else hi = mid;
                            }
                            widen(span, @floatCast(cubicAt(xs, (lo + hi) / 2)));
                        }
                        t0 = t1;
                        v0 = v1;
                    }
                },
            }
        }
    }

    fn cubicAt(v: [4]f64, t: f64) f64 {
        const u = 1 - t;
        return u * u * u * v[0] + 3 * u * u * t * v[1] + 3 * u * t * t * v[2] + t * t * t * v[3];
    }

    /// The roots of a t² + b t + c in [0, 1].
    fn quadRoots(a: f64, b: f64, c: f64, out: *[2]f64) usize {
        var n: usize = 0;
        if (@abs(a) < 1e-12) {
            if (@abs(b) < 1e-12) return 0;
            const t = -c / b;
            if (t >= 0 and t <= 1) {
                out[0] = t;
                n = 1;
            }
            return n;
        }
        const d = b * b - 4 * a * c;
        if (d < 0) return 0;
        const r = @sqrt(d);
        for ([2]f64{ (-b - r) / (2 * a), (-b + r) / (2 * a) }) |t| {
            if (t >= 0 and t <= 1 and n < 2) {
                if (n == 1 and t == out[0]) continue;
                out[n] = t;
                n += 1;
            }
        }
        return n;
    }

    fn widen(span: *[2]f32, x: f32) void {
        span[0] = @min(span[0], x);
        span[1] = @max(span[1], x);
    }

    /// The ideographs a character `VTable.along` sorts is shaped after,
    /// the first its font has: a run of punctuation alone is of no
    /// script, which a font's `locl` forms are not looked up in, and
    /// Blink shapes the characters it sorts in the language's script
    /// for Han (`LayoutLocale::GetScriptForHan`).
    pub const han_before = [_]u21{ 0x4E00, 0x56FD, 0x4E2D, 0x65E5 };

    /// Whether `text` is of fullwidth punctuation alone - the brackets,
    /// dots and colons of CJK text, U+3000 to U+303F, U+FF01 to U+FF65,
    /// the curly quotation marks, the katakana middle dot -, which is of
    /// no script: shaped with the ideograph beside it, so as Han in the
    /// language's forms, as Blink shapes each text in the script the
    /// paragraph's text gives it (since 1.67).
    pub fn scriptless(text: []const u8) bool {
        if (text.len == 0) return false;
        const view = std.unicode.Utf8View.init(text) catch return false;
        var it = view.iterator();
        while (it.nextCodepoint()) |char| {
            if (!scriptlessChar(char)) return false;
        }
        return true;
    }

    /// Whether `char` is of the fullwidth punctuation `scriptless` is
    /// made of (since 1.69).
    pub fn scriptlessChar(char: u32) bool {
        return (char >= 0x3000 and char <= 0x303F) or (char >= 0xFF01 and char <= 0xFF65) or
            (char >= 0x2018 and char <= 0x201F) or char == 0x30FB;
    }

    /// The text a character `text` (its UTF-8) is shaped in to sort it
    /// (`VTable.along`), in `room`: after the ideograph `han`, or alone
    /// where the font has none of `han_before`. It begins at byte
    /// `text.len` from the end.
    pub fn afterHan(room: *[8]u8, han: ?u21, text: []const u8) []const u8 {
        const first = han orelse return text;
        const n = std.unicode.utf8Encode(first, room) catch return text;
        if (n + text.len > room.len) return text;
        @memcpy(room[n..][0..text.len], text);
        return room[0 .. n + text.len];
    }

    /// Where a glyph's ink lies along the line (`VTable.along`), in
    /// 64ths of a pixel from the point it is drawn at: its first and last
    /// ink - across from the left, down a column from the top of its
    /// place -, and how far it moves the point along the line. All 0
    /// for a glyph of no ink but its advance.
    pub const Along = struct {
        glyph: u32 = 0,
        advance: i32 = 0,
        start: i32 = 0,
        end: i32 = 0,
    };

    /// A font's line (`VTable.fallbacks`), in 64ths of a pixel, as
    /// `Metrics` has the font's own: its ascent and descent, each a
    /// whole number of pixels, and the gap it asks between lines.
    pub const Line = struct {
        ascent: i32 = 0,
        descent: i32 = 0,
        line_gap: i32 = 0,
        /// The part of its em above the baseline, at the em of the font
        /// it stands in for (`Metrics.em_ascent`); 0 where it tells
        /// none. Since 1.62.
        em_ascent: i32 = 0,
    };

    /// How far the ink of a text reaches (`VTable.ink`), in 64ths of a
    /// pixel: above its baseline, and below it - less than 0 for ink
    /// that does not come down to it.
    pub const Ink = struct {
        ascent: i32 = 0,
        descent: i32 = 0,
    };

    /// A glyph's measures in 64ths of a pixel (`VTable.glyphBox`): how
    /// far it moves the point, and the box of its outline, y up from the
    /// baseline - all 0 for a glyph of no outline. The box as the font
    /// has it, scaled to the em - its advance truncated to a 64th, each
    /// side of its box on the nearest 64th, the half away from 0, as
    /// FreeType scales an outline's points for Chrome (whose ink boxes
    /// are those rounded out to whole pixels).
    pub const GlyphBox = struct {
        advance: i32 = 0,
        x_min: i32 = 0,
        y_min: i32 = 0,
        x_max: i32 = 0,
        y_max: i32 = 0,
    };

    /// The bytes of the table `tag` of `font`; null where it has none
    /// or the seam reads no tables.
    pub fn table(f: Fonts, font: *anyopaque, tag: u32) ?[]const u8 {
        const read = f.vtable.table orelse return null;
        return read(f.context, font, tag);
    }
    /// The glyph `char` is in `font`; 0 for none, or where the seam
    /// tells no glyphs.
    pub fn glyph(f: Fonts, font: *anyopaque, char: u32) u32 {
        const find = f.vtable.glyph orelse return 0;
        return find(f.context, font, char);
    }
    /// A glyph's advance and ink box; null where `font` has no glyph of
    /// that number, or the seam tells none.
    pub fn glyphBox(f: Fonts, font: *anyopaque, which: u32) ?GlyphBox {
        const find = f.vtable.glyphBox orelse return null;
        var box: GlyphBox = .{};
        if (!find(f.context, font, which, &box)) return null;
        return box;
    }
    /// The glyph `char` is drawn as in `font` - by the font that draws
    /// it, a fallback's where the face's own lacks it (since 1.70) -,
    /// shaped in its language - down a column (`down`) standing
    /// upright -, and where its ink lies along the line
    /// (`VTable.along`); null where none draws it as one glyph, or the
    /// seam tells none.
    pub fn glyphAlong(f: Fonts, font: *anyopaque, char: u32, down: bool) ?Along {
        const find = f.vtable.along orelse return null;
        var out: Along = .{};
        if (!find(f.context, font, char, down, false, &out)) return null;
        return out;
    }
    /// Whether `char` is drawn in `font` as the same glyph alone as
    /// beside an ideograph (`VTable.along`) - down a column where
    /// `down` -; true where the seam tells none.
    pub fn sameAlone(f: Fonts, font: *anyopaque, char: u32, down: bool) bool {
        const find = f.vtable.along orelse return true;
        var beside: Along = .{};
        var alone: Along = .{};
        if (!find(f.context, font, char, down, false, &beside)) return true;
        if (!find(f.context, font, char, down, true, &alone)) return true;
        return beside.glyph == alone.glyph;
    }
    /// Whether the seam tells where a glyph's ink lies along the line
    /// (`VTable.along`).
    pub fn tellsAlong(f: Fonts) bool {
        return f.vtable.along != null;
    }
    /// How far the ink of `text` drawn in `font` reaches; null for a
    /// text of no ink, or where the seam tells none.
    pub fn ink(f: Fonts, font: *anyopaque, text: []const u8, rtl: bool) ?Ink {
        const find = f.vtable.ink orelse return null;
        var reach: Ink = .{};
        if (!find(f.context, font, text, rtl, &reach)) return null;
        return reach;
    }

    /// The lines of the fonts other than `font` that `text` is drawn
    /// in, into `lines`: how many; 0 where it is drawn in `font` alone,
    /// or the seam tells none.
    pub fn fallbacks(f: Fonts, font: *anyopaque, text: []const u8, lines: []Line) usize {
        const find = f.vtable.fallbacks orelse return 0;
        if (text.len == 0 or lines.len == 0) return 0;
        return @min(find(f.context, font, text, lines), lines.len);
    }

    pub fn open(f: Fonts, font: *const css.Font, metrics: *Metrics) ?*anyopaque {
        return f.vtable.open(f.context, font, metrics);
    }
    pub fn close(f: Fonts, font: *anyopaque) void {
        f.vtable.close(f.context, font);
    }
    /// How far `text` moves the point read from left to right.
    pub fn width(f: Fonts, font: *anyopaque, text: []const u8, spacing: Spacing) i32 {
        if (text.len == 0) return 0;
        return f.vtable.width(f.context, font, text, spacing, false);
    }
    /// How far `text` moves the point shaped with `before` and `after`
    /// it (`VTable.around`), read from right to left where `rtl`; null
    /// where the seam shapes it without them.
    pub fn widthAround(f: Fonts, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: Spacing, rtl: bool) ?i32 {
        const shape = f.vtable.around orelse return null;
        if (text.len == 0) return 0;
        var moved: i32 = 0;
        if (!shape(f.context, font, before, text, after, spacing, rtl, &moved)) return null;
        return moved;
    }
    /// How far `text` moves the point shaped with `before` and `after`
    /// it: down a column set as `orientation` says where there is one
    /// (`VTable.column_around`), else across (`widthAround`); null
    /// where the seam shapes it without them (since 1.69).
    pub fn lengthAround(f: Fonts, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: Spacing, column: ?Orientation, rtl: bool) ?i32 {
        const o = column orelse return f.widthAround(font, before, text, after, spacing, rtl);
        const shape = f.vtable.column_around orelse return null;
        if (text.len == 0) return 0;
        var moved: i32 = 0;
        if (!shape(f.context, font, before, text, after, spacing, o, rtl, &moved)) return null;
        return moved;
    }
    /// How far `text` moves the point read from right to left where
    /// `rtl`, else from left to right.
    pub fn widthRead(f: Fonts, font: *anyopaque, text: []const u8, spacing: Spacing, rtl: bool) i32 {
        if (text.len == 0) return 0;
        return f.vtable.width(f.context, font, text, spacing, rtl);
    }
    /// How far `text` moves the point along a column set as
    /// `orientation` says, read from right to left where `rtl`; where
    /// the seam sets no columns, as far as across - the text turned
    /// with the line.
    pub fn columnLength(f: Fonts, font: *anyopaque, text: []const u8, spacing: Spacing, orientation: Orientation, rtl: bool) i32 {
        if (text.len == 0) return 0;
        const along = f.vtable.column orelse return f.vtable.width(f.context, font, text, spacing, rtl);
        return along(f.context, font, text, spacing, orientation, rtl);
    }
    /// How far `text` moves the point: down a column set as
    /// `orientation` says where there is one, else across.
    pub fn lengthIn(f: Fonts, font: *anyopaque, text: []const u8, spacing: Spacing, column: ?Orientation, rtl: bool) i32 {
        const o = column orelse return f.widthRead(font, text, spacing, rtl);
        return f.columnLength(font, text, spacing, o, rtl);
    }
    /// The bidirectional levels of `text` into `out`; false where the
    /// seam has none or they cannot be had.
    pub fn levels(f: Fonts, text: []const u8, base: Base, out: []u8) bool {
        const find = f.vtable.levels orelse return false;
        if (text.len == 0) return true;
        return find(f.context, text, base, out);
    }
    /// The seam told the page was painted.
    pub fn painted(f: Fonts) void {
        if (f.vtable.painted) |ready| ready(f.context);
    }
};

/// The picture seam.
pub const Pictures = struct {
    context: *anyopaque,
    vtable: *const VTable,

    /// A picture's natural size, in 64ths of a pixel: 0 for a side it
    /// has none of; its natural ratio, its width over its height as
    /// 16.16 fixed point - 0 for its width over its height where it has
    /// both, for none where it has not (`PDTA_NaturalRatio`); and how its
    /// pixels were turned from the file's to stand up as its Exif says
    /// (`PDTA_Orientation`, 1 to 8): 1 as the file has them. `drawn` for
    /// a picture drawn from a description - an SVG file's -, which
    /// `openIn` makes again at each size it is shown at. Given to `open`:
    /// `hit_boxes` for the file of an inline svg that the pointer finds
    /// its graphics in, its texts drawn as their glyphs' cells, at every
    /// size (svg.datatype 1.21's `PDTA_HitBoxes`; since 1.65); `dark`
    /// for one shown in a box whose used colour scheme is dark, drawn as
    /// in a dark one (svg.datatype 1.26's `PDTA_Dark`; since 1.74); `cors`
    /// for one fetched in CORS mode - a `shape-outside` image -: one of
    /// another origin than the page's had only where its server allows
    /// the page's (`HPA_CorsFetch`; since 1.74); `fetches` for the
    /// picture of the document Chrome makes of one shown in a frame,
    /// an SVG document then, which fetches what it names in other files
    /// through the page's hook (svg.datatype 1.28's `DTA_FetchHook`;
    /// since 1.79) - a page's picture never does.
    pub const Size = struct { width: i32 = 0, height: i32 = 0, orientation: u8 = 1, ratio: u32 = 0, drawn: bool = false, hit_boxes: bool = false, dark: bool = false, cors: bool = false, fetches: bool = false };

    pub const VTable = struct {
        /// The picture at `address` - read against the page's own
        /// address, and against `base`, the page's `<base href>`, where
        /// it has one -, fetched and made, and its natural size in
        /// `size`; null where it cannot be had.
        open: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8, size: *Size) ?*anyopaque,
        close: *const fn (context: *anyopaque, picture: *anyopaque) void,
        /// A drawn picture `open` made, made again: drawn into a box
        /// `width` by `height`, in 64ths of a pixel (`PDTA_ViewportWidth`,
        /// `-Height`), to be shown at that size; closed with `close`.
        /// Null where it cannot be: the picture `open` made is shown,
        /// scaled.
        openIn: ?*const fn (context: *anyopaque, picture: *anyopaque, width: i32, height: i32) ?*anyopaque = null,
        /// How opaque a picture `open` or `openIn` made is at (`x`, `y`)
        /// shown `width` by `height`, all in 64ths of a pixel: its
        /// pixel's alpha there, 0 to 255; 0 off it. What an `<svg>`'s
        /// graphics hide of the page under them is found by (since
        /// 1.61). Null: none is opaque anywhere.
        alphaAt: ?*const fn (context: *anyopaque, picture: *anyopaque, width: i32, height: i32, x: i32, y: i32) u8 = null,
        /// A picture's pixel at (`x`, `y`), as `alphaAt` finds it, as
        /// alpha, red, green and blue from the top byte down, not
        /// premultiplied; 0 off it. Which graphic of an inline `<svg>`
        /// the pointer is on is found by it (since 1.62,
        /// `inline_svg.Hit`). Null: none is anywhere.
        pixelAt: ?*const fn (context: *anyopaque, picture: *anyopaque, width: i32, height: i32, x: i32, y: i32) u32 = null,
    };
};

/// The media seam (since 1.58): what plays the films and sounds a page's
/// `<video>` and `<audio>` elements name.
pub const Media = struct {
    context: *anyopaque,
    vtable: *const VTable,

    /// What a film or a sound is, as it was made.
    pub const Info = struct {
        /// Its pictures' size, in 64ths of a pixel; 0 by 0 for a sound,
        /// or a film with no pictures.
        width: i32 = 0,
        height: i32 = 0,
        /// How long it plays, in seconds; NaN where that is not known.
        duration: f64 = std.math.nan(f64),
        /// It has sound to hear.
        sound: bool = false,
        /// Its pictures a second; 0 where it does not say.
        rate: f64 = 0,
    };

    /// Where a film or a sound is as it plays.
    pub const State = struct {
        /// How far in it is, in seconds.
        time: f64 = 0,
        /// Playing, not paused.
        playing: bool = false,
        /// Played to its end and stopped there.
        ended: bool = false,
        /// How many pictures were put up since it was made or moved
        /// (`seek`): where that changed, what is drawn of it changed; 0
        /// where none is up yet, and for a sound.
        pictures: u32 = 0,
    };

    pub const VTable = struct {
        /// The film or sound at `address` - read against the page's own
        /// address, and against `base`, the page's `<base href>`, where
        /// it has one -, fetched and made, paused at its start, its first
        /// picture put up; what it is in `info`. Null where it cannot be
        /// had or played.
        open: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8, info: *Info) ?*anyopaque,
        close: *const fn (context: *anyopaque, media: *anyopaque) void,
        /// Where it is now.
        state: *const fn (context: *anyopaque, media: *anyopaque, state: *State) void,
        /// Played on from where it is (`play`), or paused there.
        play: *const fn (context: *anyopaque, media: *anyopaque, play: bool) void,
        /// Moved to `seconds` in, the picture there put up.
        seek: *const fn (context: *anyopaque, media: *anyopaque, seconds: f64) void,
        /// Heard at `volume`, 0 (not heard) to 1 (as it is).
        volume: *const fn (context: *anyopaque, media: *anyopaque, volume: f32) void,
        /// Played again from its start each time it ends (`loop`).
        repeat: *const fn (context: *anyopaque, media: *anyopaque, repeat: bool) void,
        /// Played at `rate` - HTML's `playbackRate`, 1 as recorded -, its
        /// sound at its own pitch (`preservesPitch`), its time going on at
        /// the rate (since 1.66). Null: it plays as recorded.
        rate: ?*const fn (context: *anyopaque, media: *anyopaque, rate: f64) void = null,
    };

    pub fn open(m: Media, address: []const u8, base: ?[]const u8, info: *Info) ?*anyopaque {
        return m.vtable.open(m.context, address, base, info);
    }
    pub fn close(m: Media, media: *anyopaque) void {
        m.vtable.close(m.context, media);
    }
    pub fn state(m: Media, media: *anyopaque) State {
        var s = State{};
        m.vtable.state(m.context, media, &s);
        return s;
    }
    pub fn play(m: Media, media: *anyopaque, on: bool) void {
        m.vtable.play(m.context, media, on);
    }
    pub fn seek(m: Media, media: *anyopaque, seconds: f64) void {
        m.vtable.seek(m.context, media, seconds);
    }
    pub fn volume(m: Media, media: *anyopaque, v: f32) void {
        m.vtable.volume(m.context, media, v);
    }
    pub fn repeat(m: Media, media: *anyopaque, on: bool) void {
        m.vtable.repeat(m.context, media, on);
    }
    /// Whether it can play at another rate than 1.
    pub fn hasRate(m: Media) bool {
        return m.vtable.rate != null;
    }
    pub fn setRate(m: Media, media: *anyopaque, r: f64) void {
        if (m.vtable.rate) |f| f(m.context, media, r);
    }
};

/// What the program does for a media element's controls that the page
/// cannot do itself (since 1.65): each null where the program gave no
/// hook for it.
pub const MediaHooks = struct {
    context: *anyopaque,
    /// The film of the video `node` shown in a window of the program's
    /// own (`open`), or that window closed; whether it was.
    picture: ?*const fn (context: *anyopaque, node: *const @import("sdk").html.Node, open: bool) bool = null,
    /// The film or sound at `address` - read against the page's address
    /// and its `<base>` - saved, as `name` where the user takes it.
    download: ?*const fn (context: *anyopaque, address: [:0]const u8, name: [:0]const u8) void = null,
    /// The user's settings of captions opened, to be changed.
    captions: ?*const fn (context: *anyopaque) void = null,
};

/// The paths boxes are moved along (CSS Motion 1's `offset-path`),
/// measured by the host: by vector.library's `PathLength` and
/// `PathPointAt` (`measureWith`).
pub const Paths = struct {
    context: *anyopaque,
    vtable: *const VTable,

    /// A place along a path, in pixels; the way the path goes there, in
    /// degrees clockwise from across; and how long it is.
    pub const Place = struct { x: f32 = 0, y: f32 = 0, angle: f32 = 0, length: f32 = 0 };

    pub const VTable = struct {
        /// The path SVG's path data `data` draws, in pixels: how long it
        /// is, and where `distance` along it comes to - a share of its
        /// length where `share` -, going round again on a `closed` one,
        /// held to its ends on another; its start, going across, where
        /// it has no length. Null where it draws nothing.
        measure: *const fn (context: *anyopaque, data: []const u8, distance: f32, share: bool, closed: bool) ?Place,
    };

    pub fn measure(p: Paths, data: []const u8, distance: f32, share: bool, closed: bool) ?Place {
        return p.vtable.measure(p.context, data, distance, share, closed);
    }
};

/// What judges a field's value by its `pattern` (HTML's pattern
/// attribute, §4.10.5.3.7), the host's: regexp.library, the pattern
/// compiled with the `v` flag as `^(?:pattern)$`.
pub const Patterns = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// Whether the whole of `text` matches `pattern`; null where the
        /// pattern does not compile - which makes it no constraint - or
        /// cannot be matched.
        matches: *const fn (context: *anyopaque, pattern: []const u8, text: []const u8) ?bool,
    };

    pub fn matches(p: Patterns, pattern: []const u8, text: []const u8) ?bool {
        return p.vtable.matches(p.context, pattern, text);
    }
};

/// Where a word may be broken with a hyphen in its language, for text in
/// `hyphens: auto` (CSS Text 3's 5.4), the host's: locale.library's
/// `Hyphenate`, by the patterns Chrome takes for the language. Since
/// 1.51.
pub const Hyphenation = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// The places `word` (UTF-8, its letters alone) may break with a
        /// hyphen in `language` (a BCP 47 tag, as `lang` names it):
        /// `points[i]` set to 1 where it may before byte `i`, the others
        /// of the word's bytes to 0, at least `before` letters left
        /// before a hyphen and `after` after it. The number of places;
        /// 0 where the language has no patterns.
        hyphenate: *const fn (context: *anyopaque, language: []const u8, word: []const u8, points: []u8, before: u32, after: u32) u32,
    };

    pub fn hyphenate(h: Hyphenation, language: []const u8, word: []const u8, points: []u8, before: u32, after: u32) u32 {
        return h.vtable.hyphenate(h.context, language, word, points, before, after);
    }
};

/// `Paths.measure` with vector.library's calls on `vb` - its base, or
/// what has its calls by their names (vectordirect) -: what a host
/// answers with.
pub fn measureWith(vb: anytype, data: []const u8, distance: f32, share: bool, closed: bool) ?Paths.Place {
    const path = vb.CreatePath() orelse return null;
    defer vb.DisposePath(path);
    _ = vb.AddPathData(path, data.ptr, @intCast(data.len));
    var first: [1]vector.Vertex = undefined;
    if (vb.PathVertices(path, &first, 1) == 0) return null;
    const length = vb.PathLength(path, null);
    var along = if (share) distance * length else distance;
    if (!std.math.isFinite(along)) along = 0;
    if (closed and length > 0) {
        along = @mod(along, length);
    } else along = std.math.clamp(along, 0, length);
    var point: vector.Point = undefined;
    var angle: f32 = 0;
    if (length > 0 and vb.PathPointAt(path, null, along, &point, &angle)) return .{ .x = point.x, .y = point.y, .angle = angle, .length = length };
    return .{ .x = first[0].point.x, .y = first[0].point.y, .length = length };
}

/// Where in a picture `width` by `height` the pixel at (`x`, `y`) of it
/// turned by Exif's `orientation` comes from, as picture.datatype turns
/// one to stand up: 2 mirrored across, 3 turned half round, 4 mirrored
/// down, 5 mirrored along its diagonal, 6 turned a quarter clockwise, 7
/// along the other diagonal, 8 a quarter the other way - from 5 on
/// `height` wide and `width` tall. What a host turns a picture's pixels
/// by for `Item.turn`.
pub fn turnedFrom(orientation: u8, width: u32, height: u32, x: u32, y: u32) [2]u32 {
    return switch (orientation) {
        2 => .{ width - 1 - x, y },
        3 => .{ width - 1 - x, height - 1 - y },
        4 => .{ x, height - 1 - y },
        5 => .{ y, x },
        6 => .{ y, height - 1 - x },
        7 => .{ width - 1 - y, height - 1 - x },
        8 => .{ width - 1 - y, x },
        else => .{ x, y },
    };
}

/// What a cascade is made with: the viewport in CSS pixels, the screen.
pub const Settings = struct {
    width: f32 = 1024,
    height: f32 = 768,
    dark: bool = false,
    dpi: f32 = 96,
    font_size: f32 = 16,
    /// `medium` for a text in `monospace` alone, as browsers keep it.
    monospace_size: f32 = 13,
    quirks: bool = false,
    palette: ?*const css.Palette = null,
    font_hook: ?*const css.FontHook = null,
    /// The user wants less motion (`prefers-reduced-motion: reduce`,
    /// css.library 1.17's `CSSA_ReducedMotion`).
    reduced_motion: bool = false,
    /// How many tasks may style for the cascade at once, its caller's
    /// among them (css.library 1.30's `CSSA_Workers`): with more than
    /// one, a large page's elements are handed over first and styled
    /// ahead on the others (`Styler.VTable.gather`, since 1.57).
    workers: u32 = 1,
    /// The user's languages, by commas, most wanted first: what SVG's
    /// `systemLanguage` is held against (since 1.59).
    languages: []const u8 = "en",
    /// The document's own language where its root names none - its
    /// `<meta http-equiv="content-language">`'s -, for `:lang()` and the
    /// script its fonts are measured in (css.library's `CSSA_Language`,
    /// since 1.66), as Chrome 159 takes it; null for none.
    document_language: ?[*:0]const u8 = null,
};

/// What tells a page's time, in seconds, for its animations and
/// transitions (`Options.seconds`).
pub const Seconds = struct {
    context: ?*anyopaque = null,
    now: *const fn (context: ?*anyopaque) f64,
};

/// The styling seam: css.library's calls by what they do.
pub const Styler = struct {
    context: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// A sheet read; `tree` the shadow tree it is in, numbered from 1
        /// (css.library 1.25's `CSSA_Tree`), 0 for the document's.
        parseSheet: *const fn (context: *anyopaque, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8, tree: u32) ?*css.Sheet,
        disposeSheet: *const fn (context: *anyopaque, sheet: *css.Sheet) void,
        parseDeclarations: *const fn (context: *anyopaque, text: []const u8) ?*css.Declarations,
        parseHints: *const fn (context: *anyopaque, hints: []const css.Hint) ?*css.Declarations,
        disposeDeclarations: *const fn (context: *anyopaque, declarations: *css.Declarations) void,
        createCascade: *const fn (context: *anyopaque, settings: *const Settings) ?*css.Cascade,
        disposeCascade: *const fn (context: *anyopaque, cascade: *css.Cascade) void,
        addSheet: *const fn (context: *anyopaque, cascade: *css.Cascade, sheet: *css.Sheet) bool,
        /// Whether the sheets ask about what comes after an element, so
        /// that the tree is walked twice, and the words of marks each
        /// element keeps for it.
        usesHas: *const fn (context: *anyopaque, cascade: *css.Cascade) bool,
        markWords: *const fn (context: *anyopaque, cascade: *css.Cascade) u32,
        /// The first walk's element: its marks filled, no style made.
        mark: *const fn (context: *anyopaque, cascade: *css.Cascade, element: *const css.Element) bool,
        /// The element entered and styled; null without memory.
        style: *const fn (context: *anyopaque, cascade: *css.Cascade, element: *const css.Element) ?*const css.Style,
        /// A pseudo-element of the element entered last; null when it
        /// makes none.
        stylePseudo: *const fn (context: *anyopaque, cascade: *css.Cascade, pseudo: css.Pseudo) ?*const css.Style,
        /// The element entered last styled again (`pseudo` null) or its
        /// `::before` or `::after`, or the `::first-line` or
        /// `::first-letter` of the element `up` levels above it, as if it
        /// inherited from `parent` (css.library 1.7's `StyleOver`); null
        /// where no rule names that pseudo-element.
        styleOver: *const fn (context: *anyopaque, cascade: *css.Cascade, pseudo: ?css.Pseudo, up: u32, parent: *const css.Style) ?*const css.Style,
        leave: *const fn (context: *anyopaque, cascade: *css.Cascade) void,
        /// The shadow tree of the element entered last entered, the one
        /// its `css.Element.shadow_tree` names: what is entered until it
        /// is left is styled by that tree's sheets (`EnterShadowTree`
        /// with no host style); false without the memory. And the tree
        /// entered last left (`LeaveShadowTree`).
        enterShadowTree: *const fn (context: *anyopaque, cascade: *css.Cascade) bool,
        leaveShadowTree: *const fn (context: *anyopaque, cascade: *css.Cascade) void,
        /// The walk begun again, the styles given back, the sheets kept.
        reset: *const fn (context: *anyopaque, cascade: *css.Cascade, settings: *const Settings) void,
        /// A calculation a style holds worked out, its percentages of
        /// `basis`, in pixels.
        calc: *const fn (context: *anyopaque, calc: *const css.Calc, basis: f32) f32,
        /// A system colour as the element styled `element` has it, in
        /// its colour scheme, 0xAARRGGBB.
        systemColour: *const fn (context: *anyopaque, cascade: *css.Cascade, element: *const css.Style, colour: css.SystemColour) u32,
        /// Whether a media query list holds for the cascade's screen
        /// (css.library 1.9's `MatchMediaA`): a `<source media>`; null
        /// where the styler cannot tell, and the source is passed over.
        matchMedia: ?*const fn (context: *anyopaque, cascade: *css.Cascade, query: []const u8) ?bool = null,
        /// The width a `sizes` attribute gives a picture, in CSS pixels
        /// (`SourceSizeA`); null where no entry does, or the styler
        /// cannot tell: the viewport's width then.
        sourceSize: ?*const fn (context: *anyopaque, cascade: *css.Cascade, sizes: []const u8) ?f32 = null,
        /// What a change of the states `states` of `element` reaches
        /// (css.library 1.14's `StateEffects`): `css.CSSSE_*` or'd. With
        /// `restart`, the walk begun again with the styles kept
        /// (`RestartCascade`), a state given an element styles again only
        /// what it reaches; without them, the whole page.
        stateEffects: ?*const fn (context: *anyopaque, cascade: *css.Cascade, element: *const css.Element, states: css.ElementState) u32 = null,
        restart: ?*const fn (context: *anyopaque, cascade: *css.Cascade) void = null,
        /// An element's transitions kept up as its style goes from
        /// `before` to `after` at `element.time` (css.library 1.17's
        /// `StartTransitions`): whether one runs; `element.transitions`
        /// what the cascade left it. Without them, nothing transitions.
        startTransitions: ?*const fn (context: *anyopaque, cascade: *css.Cascade, element: *css.Element, before: *const css.Style, after: *const css.Style) bool = null,
        freeTransitions: ?*const fn (context: *anyopaque, cascade: *css.Cascade, transitions: *css.Transitions) void = null,
        /// The element reached in a walk that gathers, kept with its
        /// declarations to be styled ahead (css.library 1.30's
        /// `GatherElement`): false where the cascade did not take it.
        /// And the elements gathered styled on the cascade's workers
        /// (`Settings.workers`), with the pseudo-elements `pseudos`
        /// names (`1 << css.CSSPE_BEFORE | ...`), and the walk begun
        /// again (`StyleAheadTagList`): how many; 0 for none, and the
        /// walk that follows styles every element itself. Without them,
        /// every element is styled in the walk.
        gather: ?*const fn (context: *anyopaque, cascade: *css.Cascade, element: *const css.Element) bool = null,
        styleAhead: ?*const fn (context: *anyopaque, cascade: *css.Cascade, pseudos: u32) u32 = null,
        /// A node of a WebVTT cue shown over the element entered last -
        /// a `<c>`, `<i>`, `<b>`, `<u>`, `<v>`, `<lang>`, `<ruby>` or
        /// `<rt>` of its text - styled by the `::cue()` rules that match
        /// it, as if it inherited from `parent` (css.library 1.31's
        /// `StyleCue`, since 1.58); null where the cascade cannot. Without
        /// it, a cue's nodes are styled as its root is
        /// (`cues.zig`).
        styleCue: ?*const fn (context: *anyopaque, cascade: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style = null,
        /// A track's own sheets - its file's `STYLE` blocks - attached to
        /// the cues of the element entered last till it is left or this
        /// is called again (css.library 1.33's `AttachCueSheets`, since
        /// 1.62): its cues' roots and nodes are styled with them, where a
        /// style attribute's declarations stand; none for an empty slice.
        /// False where the cascade cannot. Without it, a track's own
        /// sheets are passed over (`cues.zig`).
        attachCueSheets: ?*const fn (context: *anyopaque, cascade: *css.Cascade, sheets: []const *css.Sheet) bool = null,
        /// The counter style `name` names for the cascade - a page's
        /// `@counter-style`, a predefined style, a `symbols()` - into
        /// `found`, null for a name nothing defines (`decimal`)
        /// (css.library 1.41's `CounterStyle`, since 1.71). False where
        /// the cascade cannot tell. Without it, or false, the styles are
        /// those `counters.zig` knows its own.
        counterStyle: ?*const fn (context: *anyopaque, cascade: *css.Cascade, name: [*:0]const u8, found: *?*const css.CounterStyle) bool = null,
        /// A calculation worked out as `calc` does, its anchor functions
        /// asked of `query` (css.library 1.42's `CalcValueWith`, since
        /// 1.72): NaN where one without a fallback finds no anchor.
        /// Without it, every anchor function is invalid.
        calcWith: ?*const fn (context: *anyopaque, calc: *const css.Calc, basis: f32, query: *const css.AnchorQuery) f32 = null,
        /// The element entered last styled with the `index`th option of
        /// its `position-try-fallbacks` (css.library 1.42's
        /// `StylePositionTry`, since 1.72): null where none is made.
        /// Without it, no fallback is tried.
        stylePositionTry: ?*const fn (context: *anyopaque, cascade: *css.Cascade, style: *const css.Style, index: u32) ?*const css.Style = null,
    };
};

/// A font for the module's own tests: every character a fixed share of
/// the em across, in whole pixels as graphics advances, the ascent four
/// fifths of the em and the descent one fifth, the gap between lines
/// `gap`. A soft hyphen takes nothing, as a font that shapes its text
/// does not draw one; a space and a capital `A` next to it are set
/// `kerning` closer, as Liberation Sans sets them.
pub const Fixed = struct {
    /// The advance of a character as a share of the size, in 64ths of
    /// it.
    share: i32 = 32,
    /// The gap the font asks between lines, as a share of the size in
    /// 64ths of it.
    gap: i32 = 0,
    /// How much closer a space and an `A` before or after it are set, in
    /// 64ths of a pixel; with it the font's measures are kerned ones
    /// (`Metrics.kerned`).
    kerning: i32 = 0,
    /// An ellipsis (U+2026) twice as wide as the others, an em at the
    /// share of half of it - as Liberation Serif's is beside its `b`.
    wide_ellipsis: bool = false,
    /// The em box's part above the baseline as a share of the size in
    /// 64ths of it (`Metrics.em_ascent`, since 1.62); 0 for the font's
    /// line, four fifths of the size.
    em_share: i32 = 0,
    /// The fonts opened and not yet closed.
    open_count: usize = 0,

    const Font = struct { size: i32 };
    var faces: [64]Font = undefined;
    var used: usize = 0;

    pub fn fonts(f: *Fixed) Fonts {
        return .{ .context = f, .vtable = &.{ .open = open, .close = close, .width = width } };
    }

    /// The advance of one character at `size` (64ths), in whole pixels.
    pub fn advance(f: *const Fixed, size: i32) i32 {
        return roundPixels(@divTrunc(size * f.share, unit));
    }

    fn open(context: *anyopaque, font: *const css.Font, metrics: *Metrics) ?*anyopaque {
        const f: *Fixed = @ptrCast(@alignCast(context));
        if (used == faces.len) used = 0;
        const size = fromPx(font.size);
        faces[used] = .{ .size = size };
        const face = &faces[used];
        used += 1;
        f.open_count += 1;
        const ascent = roundPixels(@divTrunc(size * 4, 5));
        metrics.* = .{
            .ascent = ascent,
            .descent = roundPixels(size) - ascent,
            .line_gap = @divTrunc(size * f.gap, unit),
            .x_height = roundPixels(@divTrunc(size, 2)),
            .cap_height = ascent,
            .ex_edge = roundPixels(@divTrunc(size, 2)),
            .cap_edge = ascent,
            .underline_offset = roundPixels(@divTrunc(size, 10)),
            .underline_thickness = unit,
            .strikeout_offset = roundPixels(@divTrunc(size * 3, 10)),
            .strikeout_thickness = unit,
            .space = f.advance(size),
            .zero = f.advance(size),
            .ideograph = roundPixels(size),
            .kerned = f.kerning != 0,
            .em_ascent = @divTrunc(size * f.em_share, unit),
        };
        return face;
    }

    fn close(context: *anyopaque, _: *anyopaque) void {
        const f: *Fixed = @ptrCast(@alignCast(context));
        f.open_count -= 1;
    }

    fn width(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: Spacing, rtl: bool) i32 {
        _ = rtl;
        const f: *Fixed = @ptrCast(@alignCast(context));
        const face: *Font = @ptrCast(@alignCast(font));
        var total: i32 = 0;
        var spaced: i64 = 0;
        var at: usize = 0;
        var before: u32 = 0;
        while (at < text.len) {
            const read = utf8.read(text[at..]);
            at += @max(1, read.length);
            if (read.char == 0xAD) continue;
            total += f.advance(face.size);
            if (read.char == 0x2026 and f.wide_ellipsis) total += f.advance(face.size);
            if ((before == ' ' and read.char == 'A') or (before == 'A' and read.char == ' ')) total -= f.kerning;
            before = read.char;
            spaced += spacing.letter;
            if (read.char == ' ' or read.char == 0xA0) spaced += spacing.word;
        }
        return total + roundPixels(@intCast(spaced));
    }
};

test "a length in 64ths, and whole pixels" {
    try std.testing.expectEqual(@as(i32, 1024), fromPx(16));
    try std.testing.expectEqual(@as(i32, 1372), fromPx(21.44));
    try std.testing.expectEqual(@as(i32, -64), fromPx(-1));
    try std.testing.expectEqual(@as(i32, 1344), roundPixels(1372));
    try std.testing.expectEqual(@as(i32, 1408), roundPixels(1376));
    try std.testing.expectEqual(@as(i32, -64), roundPixels(-40));
    var fixed = Fixed{};
    const f = fixed.fonts();
    const families = [_]css.Family{.{ .name = "serif", .generic = .serif }};
    var m: Metrics = undefined;
    const font = f.open(&.{ .families = &families, .family_count = 1, .size = 16 }, &m).?;
    defer f.close(font);
    try std.testing.expectEqual(@as(i32, 13 * 64), m.ascent);
    try std.testing.expectEqual(@as(i32, 3 * 64), m.descent);
    try std.testing.expectEqual(@as(i32, 3 * 8 * 64), f.width(font, "abc", .{}));
    try std.testing.expectEqual(@as(i32, (24 + 2) * 64), f.width(font, "a c", .{ .letter = 32, .word = 32 }));
}
