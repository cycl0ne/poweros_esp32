// SPDX-License-Identifier: MIT
//! A formula's font as MathML lays it out (since 1.53): the OpenType
//! MATH table of the face a style's font opens (`flow.Layout.face`),
//! read through the text seam (`seam.Fonts.table`) - its constants, what
//! it says of each glyph (italic correction, where an accent sits) and
//! its glyphs for drawing an operator larger (size variants, assemblies
//! of parts). A face without a MATH table - a font of no mathematics,
//! or a seam that reads no tables - is laid out by the fallbacks Chrome
//! takes (Blink's `math_*_layout_algorithm.cc`), which are MathML
//! Core's but where Blink differs.
//!
//! Every length is in 64ths of a pixel at the face's em, the font's
//! value scaled and the fraction below a 64th dropped, as Blink takes
//! HarfBuzz's value into a `LayoutUnit`.

const std = @import("std");
const css = @import("sdk").css;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const box_mod = @import("../box.zig");
const utf8 = @import("sdk").utility.utf8;
const sdk_html = @import("sdk").html;

const Layout = flow.Layout;
const Face = box_mod.Face;

/// Four letters as truetype's `tableTag` makes them.
fn tag(name: *const [4]u8) u32 {
    return @as(u32, name[0]) << 24 | @as(u32, name[1]) << 16 | @as(u32, name[2]) << 8 | name[3];
}

/// Every value of a MATH table's MathConstants, by its OpenType name in
/// snake case: lengths in 64ths at the face's em, the three percentages
/// as plain integers (70 for 70%). Without a MATH table, Chrome's
/// fallbacks (`fallback`).
pub const Constants = struct {
    script_percent_scale_down: i32,
    script_script_percent_scale_down: i32,
    delimited_sub_formula_min_height: i32,
    display_operator_min_height: i32,
    math_leading: i32,
    axis_height: i32,
    accent_base_height: i32,
    flattened_accent_base_height: i32,
    subscript_shift_down: i32,
    subscript_top_max: i32,
    subscript_baseline_drop_min: i32,
    superscript_shift_up: i32,
    superscript_shift_up_cramped: i32,
    superscript_bottom_min: i32,
    superscript_baseline_drop_max: i32,
    sub_superscript_gap_min: i32,
    superscript_bottom_max_with_subscript: i32,
    space_after_script: i32,
    upper_limit_gap_min: i32,
    upper_limit_baseline_rise_min: i32,
    lower_limit_gap_min: i32,
    lower_limit_baseline_drop_min: i32,
    stack_top_shift_up: i32,
    stack_top_display_style_shift_up: i32,
    stack_bottom_shift_down: i32,
    stack_bottom_display_style_shift_down: i32,
    stack_gap_min: i32,
    stack_display_style_gap_min: i32,
    stretch_stack_top_shift_up: i32,
    stretch_stack_bottom_shift_down: i32,
    stretch_stack_gap_above_min: i32,
    stretch_stack_gap_below_min: i32,
    fraction_numerator_shift_up: i32,
    fraction_numerator_display_style_shift_up: i32,
    fraction_denominator_shift_down: i32,
    fraction_denominator_display_style_shift_down: i32,
    fraction_numerator_gap_min: i32,
    fraction_num_display_style_gap_min: i32,
    fraction_rule_thickness: i32,
    fraction_denominator_gap_min: i32,
    fraction_denom_display_style_gap_min: i32,
    skewed_fraction_horizontal_gap: i32,
    skewed_fraction_vertical_gap: i32,
    overbar_vertical_gap: i32,
    overbar_rule_thickness: i32,
    overbar_extra_ascender: i32,
    underbar_vertical_gap: i32,
    underbar_rule_thickness: i32,
    underbar_extra_descender: i32,
    radical_vertical_gap: i32,
    radical_display_style_vertical_gap: i32,
    radical_rule_thickness: i32,
    radical_extra_ascender: i32,
    radical_kern_before_degree: i32,
    radical_kern_after_degree: i32,
    radical_degree_bottom_raise_percent: i32,
    /// MathVariants' `minConnectorOverlap`: how far the parts of an
    /// assembly overlap at least.
    min_connector_overlap: i32 = 0,
    /// The values are the font's own; false for the fallbacks.
    from_table: bool = false,
};

/// The constants Chrome lays a formula out by where its font has no MATH
/// table, of a face measured `metrics` at an em of `em` 64ths: MathML
/// Core's fallbacks, x-heights, the font's underline's thickness (the
/// "default rule thickness") and parts of the em, but where Blink takes
/// others - `AccentBaseHeight` half the x-height, `SpaceAfterScript` and
/// `SubSuperscriptGapMin` a fifth of the em in whole pixels (of 16, 3),
/// the radical's kerns eighteenths of the em in whole pixels, the shifts
/// of scripts parts of the x-height. `DelimitedSubFormulaMinHeight` and
/// `FlattenedAccentBaseHeight`, which Chrome does not lay out by, are 0
/// and the capital's height.
pub fn fallback(metrics: *const seam.Metrics, em: i32) Constants {
    const x = metrics.x_height;
    const rule = metrics.underline_thickness;
    // What Blink takes of its whole pixels (`FontSize()`): a fifth in
    // whole pixels, eighteenths truncated to 64ths.
    const whole = @divFloor(em + seam.unit / 2, seam.unit);
    const fifth = @divTrunc(whole, 5) * seam.unit;
    const eighteenths = struct {
        fn of(n: i32, size: i32) i32 {
            return @divTrunc(n * size * seam.unit, 18);
        }
    }.of;
    return .{
        .script_percent_scale_down = 71,
        .script_script_percent_scale_down = 50,
        .delimited_sub_formula_min_height = 0,
        .display_operator_min_height = 0,
        .math_leading = 0,
        .axis_height = @divTrunc(x, 2),
        .accent_base_height = @divTrunc(x, 2),
        .flattened_accent_base_height = metrics.cap_height,
        .subscript_shift_down = @divTrunc(x, 3),
        .subscript_top_max = @divTrunc(4 * x, 5),
        .subscript_baseline_drop_min = @divTrunc(x, 2),
        .superscript_shift_up = x,
        .superscript_shift_up_cramped = x,
        .superscript_bottom_min = @divTrunc(x, 4),
        .superscript_baseline_drop_max = @divTrunc(x, 2),
        .sub_superscript_gap_min = fifth,
        .superscript_bottom_max_with_subscript = @divTrunc(4 * x, 5),
        .space_after_script = fifth,
        .upper_limit_gap_min = 0,
        .upper_limit_baseline_rise_min = 0,
        .lower_limit_gap_min = 0,
        .lower_limit_baseline_drop_min = 0,
        .stack_top_shift_up = 0,
        .stack_top_display_style_shift_up = 0,
        .stack_bottom_shift_down = 0,
        .stack_bottom_display_style_shift_down = 0,
        .stack_gap_min = 3 * rule,
        .stack_display_style_gap_min = 7 * rule,
        .stretch_stack_top_shift_up = 0,
        .stretch_stack_bottom_shift_down = 0,
        .stretch_stack_gap_above_min = 0,
        .stretch_stack_gap_below_min = 0,
        .fraction_numerator_shift_up = 0,
        .fraction_numerator_display_style_shift_up = 0,
        .fraction_denominator_shift_down = 0,
        .fraction_denominator_display_style_shift_down = 0,
        .fraction_numerator_gap_min = rule,
        .fraction_num_display_style_gap_min = 3 * rule,
        .fraction_rule_thickness = rule,
        .fraction_denominator_gap_min = rule,
        .fraction_denom_display_style_gap_min = 3 * rule,
        .skewed_fraction_horizontal_gap = 0,
        .skewed_fraction_vertical_gap = 0,
        .overbar_vertical_gap = 3 * rule,
        .overbar_rule_thickness = rule,
        .overbar_extra_ascender = rule,
        .underbar_vertical_gap = 3 * rule,
        .underbar_rule_thickness = rule,
        .underbar_extra_descender = rule,
        .radical_vertical_gap = @divTrunc(5 * rule, 4),
        .radical_display_style_vertical_gap = rule + @divTrunc(x, 4),
        .radical_rule_thickness = rule,
        .radical_extra_ascender = rule,
        .radical_kern_before_degree = eighteenths(5, whole),
        .radical_kern_after_degree = eighteenths(-10, whole),
        .radical_degree_bottom_raise_percent = 60,
        .min_connector_overlap = 0,
        .from_table = false,
    };
}

/// The constants of `face`'s font: its MATH table's, else the fallbacks.
/// What `flow.Layout.face` opens for a style's font is the face.
pub fn constants(l: *Layout, face: *const Face) Constants {
    const m = Math.of(l, face) orelse return fallback(&face.metrics, face.size);
    return m.constants() orelse fallback(&face.metrics, face.size);
}

/// The constants of a style's font, as Chrome has them: its MATH table's
/// scaled to its size exact - each truncated to a 64th on its own -,
/// else the fallbacks. Since 1.53.
pub fn constantsOf(l: *Layout, style_font: *const css.Font) flow.Error!Constants {
    const face = try l.face(style_font);
    const m = Math.ofSize(l, face, style_font.size) orelse return fallback(&face.metrics, face.size);
    return m.constants() orelse fallback(&face.metrics, face.size);
}

/// A style's font's size as Blink's `ComputedStyle::FontSize` has it:
/// whole pixels, the half up (11.2 is 11, 8.8 is 9) - what the
/// operators' spaces and the fallbacks of the scripts' gaps are of.
pub fn wholeSize(size: f32) i32 {
    return @intFromFloat(@floor(std.math.clamp(size, 0, 1e6) + 0.5));
}

/// What a MATH table says of one glyph, in 64ths at the face's em.
pub const GlyphInfo = struct {
    /// Its italic correction (MathItalicsCorrectionInfo): how far a
    /// script after it may be moved right, 0 where the table gives none.
    italic_correction: i32 = 0,
    /// Where an accent over it is centred, from its origin
    /// (MathTopAccentAttachment); null where the table gives none -
    /// half its advance then, as MathML Core has it.
    top_accent: ?i32 = null,
    /// It is an extended shape (ExtendedShapeCoverage).
    extended_shape: bool = false,
};

/// What `face`'s MATH table says of the glyph of `text`, a token's text
/// of one character; all its defaults for a text of more, a font without
/// a MATH table or the glyph of none.
pub fn glyphInfo(l: *Layout, face: *const Face, text: []const u8) GlyphInfo {
    const char = onlyChar(text) orelse return .{};
    const m = Math.of(l, face) orelse return .{};
    const glyph = l.fonts.glyph(face.font, char);
    if (glyph == 0) return .{};
    return .{
        .italic_correction = m.italicCorrection(glyph) orelse 0,
        .top_accent = m.topAccent(glyph),
        .extended_shape = m.extendedShape(glyph),
    };
}

/// How far the ink of `text` reaches above its baseline and below it
/// as it is drawn in `face`, in 64ths (Blink's `ComputeInkMetrics`, how
/// high Chrome makes a token of text): each glyph in the font it is
/// drawn in - the face's, or the fallback that has a character the
/// face's font lacks -, read from right to left and mirrored so where
/// `rtl` (`seam.Fonts.ink`); its box rounded out to whole pixels, as
/// Skia bounds a glyph. Where the seam tells no ink, each character's
/// glyph in the face's own font, by its character map - one it has no
/// glyph for adds nothing. Null for a text of no ink: Chrome's token is
/// then 0 high above its baseline and below it.
pub fn inkOf(l: *Layout, face: *const Face, text: []const u8, rtl: bool) ?seam.Fonts.Ink {
    if (l.fonts.vtable.ink != null) {
        const reach = l.fonts.ink(face.font, text, rtl) orelse return null;
        return .{ .ascent = wholePixelsOut(reach.ascent), .descent = wholePixelsOut(reach.descent) };
    }
    var ink: ?[2]f64 = null;
    var at: usize = 0;
    while (at < text.len) {
        const r = utf8.read(text[at..]);
        at += @max(1, r.length);
        const char = std.math.cast(u21, r.char) orelse continue;
        const glyph = mirroredGlyph(l, face, char, rtl) orelse l.fonts.glyph(face.font, char);
        if (glyph == 0) continue;
        const m = @import("stretch.zig").measure(l, face, glyph);
        if (m.ink.width <= 0 or m.ink.height <= 0) continue;
        ink = if (ink) |u| .{ @min(u[0], m.ink.y), @max(u[1], m.ink.bottom()) } else .{ m.ink.y, m.ink.bottom() };
    }
    const u = ink orelse return null;
    return .{ .ascent = seam.fromPx(@floatCast(-u[0])), .descent = seam.fromPx(@floatCast(u[1])) };
}

/// How far the ink of a token's text reaches (Blink's
/// `ComputeInkMetrics` of `MathMLTokenElement::GetTokenContent`): the
/// text of `box`'s element's text children run together - not its CDATA
/// sections' -, as it is before `text-transform`, drawn in `face` as
/// `inkOf` measures it, read from right to left where the box's
/// `direction` is `rtl`. Null for one of no ink, or an element with
/// more in it than text, comments and processing instructions, whose
/// content Chrome takes as none.
pub fn tokenInk(l: *Layout, box: *const box_mod.Box, face: *const Face) flow.Error!?seam.Fonts.Ink {
    const node = box.node orelse return null;
    var length: usize = 0;
    var c = node.first;
    while (c) |x| : (c = x.next) {
        switch (x.kind) {
            sdk_html.HTML_TEXT => if (x.flags & sdk_html.HTMLNF_CDATA == 0) {
                length += x.length;
            },
            sdk_html.HTML_COMMENT, sdk_html.HTML_PI => {},
            else => return null,
        }
    }
    if (length == 0) return null;
    var room: [256]u8 = undefined;
    const text = if (length <= room.len) room[0..length] else l.pool.alloc(u8, length) orelse return error.OutOfMemory;
    var at: usize = 0;
    c = node.first;
    while (c) |x| : (c = x.next) {
        if (x.kind != sdk_html.HTML_TEXT or x.flags & sdk_html.HTMLNF_CDATA != 0) continue;
        const piece = if (x.text) |p| p[0..x.length] else "";
        @memcpy(text[at..][0..piece.len], piece);
        at += piece.len;
    }
    return inkOf(l, face, text[0..at], box.style.text.direction == .rtl);
}

/// 64ths rounded up to a whole pixel's: how far a glyph's box reaches
/// once Skia rounds it out.
fn wholePixelsOut(v: i32) i32 {
    return (std.math.divCeil(i32, v, seam.unit) catch 0) *| seam.unit;
}

/// The glyph Chrome draws an operator, or a radical's sign, of `char`
/// with in `face` (Blink's `GlyphForMathCharacter`), read from right to
/// left where `rtl` as HarfBuzz shapes the one character so: the glyph
/// of the character Unicode mirrors it to, where the font has one (`(`
/// is drawn as `)`); else its own, put for another by the font's `rtlm`
/// feature where that has one for it (STIX Two Math has none: its `√`,
/// `∑` and `∫` stay as they are). Both then as the font's `rtla` puts
/// them. 0 where the font has no glyph for `char`.
pub fn glyphFor(l: *Layout, face: *const Face, char: u21, rtl: bool) u32 {
    if (!rtl) return l.fonts.glyph(face.font, char);
    const mirrored = mirroredGlyph(l, face, char, true);
    const glyph = mirrored orelse l.fonts.glyph(face.font, char);
    if (glyph == 0) return 0;
    const gsub = l.fonts.table(face.font, tag("GSUB")) orelse return glyph;
    return rightToLeft(gsub, glyph, mirrored == null);
}

/// The glyph of the character Unicode mirrors `char` to (`MirrorChar`)
/// in `face`, where `rtl` and the font has one; null else.
fn mirroredGlyph(l: *Layout, face: *const Face, char: u21, rtl: bool) ?u32 {
    if (!rtl) return null;
    const mirror = l.unicode_base.MirrorChar(char);
    if (mirror == 0 or mirror == char) return null;
    const glyph = l.fonts.glyph(face.font, mirror);
    return if (glyph != 0) glyph else null;
}

/// The most lookups of a font's right-to-left features applied.
const most_lookups = 16;
/// The most right-to-left features of a language read, and the most of
/// their lookups' indices read (`rightToLeft`).
const most_features = 8;
const most_reads = 256;

/// `glyph` as the right-to-left features of the font of the GSUB table
/// `gsub` put it, read as HarfBuzz reads a run of the script of
/// mathematics: its `rtla` and - where `unmirrored`, the character not
/// drawn as its Unicode mirror - its `rtlm` (OpenType's right-to-left
/// alternates and mirrored forms), their single substitutions applied
/// in the order of the font's lookups. The features of the script
/// `math`, else of the default script (`DFLT`, `dflt`), else of `latn`,
/// as HarfBuzz falls back for a script a font does not name; its
/// default language's. Where neither feature has the glyph, `glyph`.
pub fn rightToLeft(gsub: []const u8, glyph: u32, unmirrored: bool) u32 {
    if (gsub.len < 10 or read16(gsub, 0) != 1) return glyph;
    const scripts = sub(0, read16(gsub, 4));
    const features = sub(0, read16(gsub, 6));
    const lookups = sub(0, read16(gsub, 8));
    if (scripts == 0 or features == 0 or lookups == 0) return glyph;
    const script = scriptIn(gsub, scripts) orelse return glyph;
    const lang = sub(script, read16(gsub, script));
    if (lang == 0) return glyph;
    // The lookups of the two features, in the font's order: a feature
    // the language names twice read once, and no more than a few
    // features' and lookups' indices read - however many a font says it
    // has - before the most kept are had.
    var picked: [most_lookups]u16 = undefined;
    var count: usize = 0;
    var seen: [most_features]u16 = undefined;
    var seen_count: usize = 0;
    var reads: usize = 0;
    const indices = read16(gsub, lang + 4);
    named: for (0..indices) |i| {
        const index = read16(gsub, lang + 6 + 2 * i);
        if (index >= read16(gsub, features)) continue;
        const record = features + 2 + 6 * @as(usize, index);
        const name = read32(gsub, record);
        if (name != tag("rtla") and !(unmirrored and name == tag("rtlm"))) continue;
        if (std.mem.indexOfScalar(u16, seen[0..seen_count], index) != null) continue;
        if (seen_count == seen.len) break;
        seen[seen_count] = index;
        seen_count += 1;
        const feature = sub(features, read16(gsub, record + 4));
        if (feature == 0) continue;
        for (0..read16(gsub, feature + 2)) |k| {
            if (count == picked.len or reads == most_reads) break :named;
            reads += 1;
            const lookup = read16(gsub, feature + 4 + 2 * k);
            if (std.mem.indexOfScalar(u16, picked[0..count], lookup) != null) continue;
            var at = count;
            while (at > 0 and picked[at - 1] > lookup) : (at -= 1) picked[at] = picked[at - 1];
            picked[at] = lookup;
            count += 1;
        }
    }
    var out = glyph;
    for (picked[0..count]) |index| {
        if (index >= read16(gsub, lookups)) continue;
        const lookup = sub(lookups, read16(gsub, lookups + 2 + 2 * @as(usize, index)));
        if (lookup == 0) continue;
        out = singleIn(gsub, lookup, out) orelse out;
    }
    return out;
}

/// The Script table of the GSUB `gsub`'s ScriptList at `scripts` a run
/// of mathematics is shaped by (`rightToLeft`); null where it has none.
fn scriptIn(gsub: []const u8, scripts: usize) ?usize {
    const count = read16(gsub, scripts);
    for ([_]u32{ tag("math"), tag("DFLT"), tag("dflt"), tag("latn") }) |wanted| {
        for (0..count) |i| {
            const record = scripts + 2 + 6 * i;
            if (read32(gsub, record) == wanted) return sub(scripts, read16(gsub, record + 4));
        }
    }
    return null;
}

/// The glyph the lookup at `lookup` puts for `glyph`, where it is a
/// single substitution (type 1, or one under an extension, type 7) with
/// a subtable that covers it; null else.
fn singleIn(gsub: []const u8, lookup: usize, glyph: u32) ?u32 {
    const kind = read16(gsub, lookup);
    if (kind != 1 and kind != 7) return null;
    for (0..read16(gsub, lookup + 4)) |i| {
        var at = sub(lookup, read16(gsub, lookup + 6 + 2 * i));
        if (at == 0) continue;
        if (kind == 7) {
            if (read16(gsub, at) != 1 or read16(gsub, at + 2) != 1) continue;
            const offset = read32(gsub, at + 4);
            if (offset == 0 or at + offset >= gsub.len) continue;
            at += offset;
        }
        const covered = coverageIndex(gsub, sub(at, read16(gsub, at + 2)), glyph) orelse continue;
        switch (read16(gsub, at)) {
            1 => return (glyph +% @as(u32, @bitCast(@as(i32, signed16(gsub, at + 4))))) & 0xFFFF,
            2 => if (covered < read16(gsub, at + 4)) return read16(gsub, at + 6 + 2 * covered),
            else => {},
        }
    }
    return null;
}

/// The character `text` is where it is one, as Blink takes a token's
/// text (`TokenCodePoint`): no white space taken off.
pub fn onlyChar(text: []const u8) ?u21 {
    if (text.len == 0) return null;
    const read = utf8.read(text);
    if (read.length == 0 or read.length != text.len) return null;
    return std.math.cast(u21, read.char);
}

/// A face's MATH table as the seam hands it: its bytes, and what scales
/// its values to the face's em.
pub const Math = struct {
    bytes: []const u8,
    /// The em its values are scaled to, in 64ths: the face's, or the
    /// font's size exact (`ofSize`).
    em: f64,
    /// The font's units of an em.
    upem: i32,
    constants_at: usize,
    glyph_info_at: usize,
    variants_at: usize,

    /// `face`'s MATH table, its values scaled to `size` pixels rather
    /// than to the face's em in whole 64ths: as Blink scales them, to the
    /// font's size exact (11.2 a script's of 16).
    pub fn ofSize(l: *Layout, face: *const Face, size: f32) ?Math {
        var m = of(l, face) orelse return null;
        m.em = @as(f64, size) * seam.unit;
        return m;
    }

    /// `face`'s MATH table; null where its font has none, or the seam
    /// reads no tables, or it is too short to be one.
    pub fn of(l: *Layout, face: *const Face) ?Math {
        const bytes = l.fonts.table(face.font, tag("MATH")) orelse return null;
        if (bytes.len < 10 or read16(bytes, 0) != 1) return null;
        var upem: i32 = face.metrics.units_per_em;
        if (l.fonts.table(face.font, tag("head"))) |head| {
            if (head.len >= 20) upem = read16(head, 18);
        }
        if (upem <= 0) return null;
        return .{
            .bytes = bytes,
            .em = @floatFromInt(face.size),
            .upem = upem,
            .constants_at = read16(bytes, 4),
            .glyph_info_at = read16(bytes, 6),
            .variants_at = read16(bytes, 8),
        };
    }

    /// A value in the font's units at the face's em, in pixels, not
    /// rounded.
    pub fn pixels(m: *const Math, units: i32) f64 {
        return @as(f64, @floatFromInt(units)) * m.em / seam.unit / @as(f64, @floatFromInt(m.upem));
    }

    /// MathVariants' `MinConnectorOverlap` in pixels, not rounded.
    pub fn minConnectorOverlap(m: *const Math) f64 {
        return if (m.variants_at != 0) m.pixels(read16(m.bytes, m.variants_at)) else 0;
    }

    /// A value in the font's units at the face's em, in 64ths: the
    /// fraction below a 64th dropped.
    pub fn scaled(m: *const Math, units: i32) i32 {
        const v = @trunc(@as(f64, @floatFromInt(units)) * m.em / @as(f64, @floatFromInt(m.upem)));
        return @intFromFloat(std.math.clamp(v, -1e9, 1e9));
    }

    /// The MathValueRecord at `at`, its value scaled; its device table
    /// is for a font's pixels, which a formula is not laid out on.
    fn value(m: *const Math, at: usize) i32 {
        return m.scaled(signed16(m.bytes, at));
    }

    /// MathConstants, read; where the table's subtable is cut short, the
    /// fallbacks of a face of no MATH table are not had, and its values
    /// past the end read 0. Null where the table has none (its offset
    /// 0): the caller's fallbacks then, not the table's header read as
    /// constants.
    pub fn constants(m: *const Math) ?Constants {
        const at = m.constants_at;
        if (at == 0) return null;
        var c: Constants = undefined;
        c.script_percent_scale_down = signed16(m.bytes, at);
        c.script_script_percent_scale_down = signed16(m.bytes, at + 2);
        c.delimited_sub_formula_min_height = m.scaled(read16(m.bytes, at + 4));
        c.display_operator_min_height = m.scaled(read16(m.bytes, at + 6));
        // The 51 MathValueRecords, in the order of the struct's fields
        // from `math_leading` to `radical_kern_after_degree`.
        const records = [_][]const u8{
            "math_leading",                          "axis_height",                                   "accent_base_height",
            "flattened_accent_base_height",          "subscript_shift_down",                          "subscript_top_max",
            "subscript_baseline_drop_min",           "superscript_shift_up",                          "superscript_shift_up_cramped",
            "superscript_bottom_min",                "superscript_baseline_drop_max",                 "sub_superscript_gap_min",
            "superscript_bottom_max_with_subscript", "space_after_script",                            "upper_limit_gap_min",
            "upper_limit_baseline_rise_min",         "lower_limit_gap_min",                           "lower_limit_baseline_drop_min",
            "stack_top_shift_up",                    "stack_top_display_style_shift_up",              "stack_bottom_shift_down",
            "stack_bottom_display_style_shift_down", "stack_gap_min",                                 "stack_display_style_gap_min",
            "stretch_stack_top_shift_up",            "stretch_stack_bottom_shift_down",               "stretch_stack_gap_above_min",
            "stretch_stack_gap_below_min",           "fraction_numerator_shift_up",                   "fraction_numerator_display_style_shift_up",
            "fraction_denominator_shift_down",       "fraction_denominator_display_style_shift_down", "fraction_numerator_gap_min",
            "fraction_num_display_style_gap_min",    "fraction_rule_thickness",                       "fraction_denominator_gap_min",
            "fraction_denom_display_style_gap_min",  "skewed_fraction_horizontal_gap",                "skewed_fraction_vertical_gap",
            "overbar_vertical_gap",                  "overbar_rule_thickness",                        "overbar_extra_ascender",
            "underbar_vertical_gap",                 "underbar_rule_thickness",                       "underbar_extra_descender",
            "radical_vertical_gap",                  "radical_display_style_vertical_gap",            "radical_rule_thickness",
            "radical_extra_ascender",                "radical_kern_before_degree",                    "radical_kern_after_degree",
        };
        inline for (records, 0..) |name, i| @field(c, name) = m.value(at + 8 + 4 * i);
        c.radical_degree_bottom_raise_percent = signed16(m.bytes, at + 8 + 4 * records.len);
        c.min_connector_overlap = if (m.variants_at != 0) m.scaled(read16(m.bytes, m.variants_at)) else 0;
        c.from_table = true;
        return c;
    }

    /// The index of `glyph` in the Coverage table at `at`; null where it
    /// is not covered.
    fn covered(m: *const Math, at: usize, glyph: u32) ?usize {
        return coverageIndex(m.bytes, at, glyph);
    }
    /// A glyph's italic correction; null where the table gives none.
    pub fn italicCorrection(m: *const Math, glyph: u32) ?i32 {
        if (m.glyph_info_at == 0) return null;
        const info = m.glyph_info_at + read16(m.bytes, m.glyph_info_at);
        if (info == m.glyph_info_at) return null;
        const i = m.covered(sub(info, read16(m.bytes, info)), glyph) orelse return null;
        if (i >= read16(m.bytes, info + 2)) return null;
        return m.value(info + 4 + 4 * i);
    }

    /// Where an accent over a glyph is centred; null where the table
    /// gives no place.
    pub fn topAccent(m: *const Math, glyph: u32) ?i32 {
        if (m.glyph_info_at == 0) return null;
        const info = m.glyph_info_at + read16(m.bytes, m.glyph_info_at + 2);
        if (info == m.glyph_info_at) return null;
        const i = m.covered(sub(info, read16(m.bytes, info)), glyph) orelse return null;
        if (i >= read16(m.bytes, info + 2)) return null;
        return m.value(info + 4 + 4 * i);
    }

    /// Whether a glyph is an extended shape.
    pub fn extendedShape(m: *const Math, glyph: u32) bool {
        if (m.glyph_info_at == 0) return false;
        const at = read16(m.bytes, m.glyph_info_at + 4);
        if (at == 0) return false;
        return m.covered(m.glyph_info_at + at, glyph) != null;
    }

    /// The MathGlyphConstruction of a glyph along an axis; 0 for none.
    fn construction(m: *const Math, glyph: u32, vertical: bool) usize {
        const v = m.variants_at;
        if (v == 0) return 0;
        const coverage = read16(m.bytes, v + if (vertical) @as(usize, 2) else 4);
        const vertical_count = read16(m.bytes, v + 6);
        const count = if (vertical) vertical_count else read16(m.bytes, v + 8);
        const i = m.covered(sub(v, coverage), glyph) orelse return 0;
        if (i >= count) return 0;
        const first: usize = if (vertical) 0 else vertical_count;
        const at = read16(m.bytes, v + 10 + 2 * (first + i));
        return if (at == 0) 0 else v + at;
    }

    /// The size variants of a glyph along an axis, from the smallest -
    /// as the font lists them, which is often the glyph itself first.
    pub fn variants(m: *const Math, glyph: u32, vertical: bool) Variants {
        const c = m.construction(glyph, vertical);
        if (c == 0) return .{ .m = m.*, .at = 0, .count = 0 };
        return .{ .m = m.*, .at = c + 4, .count = read16(m.bytes, c + 2) };
    }

    /// The parts of a glyph's assembly along an axis - from the bottom
    /// up, or from the left -, and its italic correction; null where it
    /// has none.
    pub fn assembly(m: *const Math, glyph: u32, vertical: bool) ?Assembly {
        const c = m.construction(glyph, vertical);
        if (c == 0) return null;
        const at = read16(m.bytes, c);
        if (at == 0) return null;
        const a = c + at;
        const count = read16(m.bytes, a + 4);
        if (count == 0) return null;
        return .{ .m = m.*, .at = a + 6, .count = @min(count, most_parts), .italic_correction = m.value(a) };
    }
};

/// The most parts of an assembly read, as Blink reads at most 20 records
/// (`kMaxHarfBuzzRecords`).
pub const most_parts = 20;

/// A glyph's size variants (`Math.variants`).
pub const Variants = struct {
    m: Math,
    at: usize,
    count: usize,

    /// The glyph of the variant `i`.
    pub fn glyph(v: Variants, i: usize) u32 {
        return read16(v.m.bytes, v.at + 4 * i);
    }

    pub fn len(v: Variants) usize {
        return @min(v.count, most_parts);
    }
};

/// A part of an assembly, its lengths in pixels at the face's em, not
/// rounded: as Blink takes HarfBuzz's, to a 65536th.
pub const Part = struct {
    glyph: u32,
    start_connector: f64,
    end_connector: f64,
    full_advance: f64,
    extender: bool,
};

/// A glyph's assembly (`Math.assembly`).
pub const Assembly = struct {
    m: Math,
    at: usize,
    count: usize,
    italic_correction: i32,

    pub fn part(a: Assembly, i: usize) Part {
        const r = a.at + 10 * i;
        return .{
            .glyph = read16(a.m.bytes, r),
            .start_connector = a.m.pixels(read16(a.m.bytes, r + 2)),
            .end_connector = a.m.pixels(read16(a.m.bytes, r + 4)),
            .full_advance = a.m.pixels(read16(a.m.bytes, r + 6)),
            .extender = read16(a.m.bytes, r + 8) & 1 != 0,
        };
    }
};

/// The index of `glyph` in the OpenType Coverage table at `at` of
/// `bytes`; null where it is not covered, or `at` is 0.
fn coverageIndex(bytes: []const u8, at: usize, glyph: u32) ?usize {
    if (at == 0) return null;
    const format = read16(bytes, at);
    const count = read16(bytes, at + 2);
    if (format == 1) {
        var lo: usize = 0;
        var hi: usize = count;
        while (lo < hi) {
            const mid = (lo + hi) / 2;
            const g = read16(bytes, at + 4 + 2 * mid);
            if (g == glyph) return mid;
            if (g < glyph) lo = mid + 1 else hi = mid;
        }
        return null;
    }
    if (format == 2) {
        var lo: usize = 0;
        var hi: usize = count;
        while (lo < hi) {
            const mid = (lo + hi) / 2;
            const r = at + 4 + 6 * mid;
            const first = read16(bytes, r);
            const last = read16(bytes, r + 2);
            if (glyph < first) {
                hi = mid;
            } else if (glyph > last) {
                lo = mid + 1;
            } else return @as(usize, read16(bytes, r + 4)) + (glyph - first);
        }
    }
    return null;
}

fn sub(base: usize, offset: u16) usize {
    return if (offset == 0) 0 else base + offset;
}

/// A big-endian u16 at `at`; 0 past the end, so a table cut short reads
/// as one of nothing there.
fn read16(bytes: []const u8, at: usize) u16 {
    if (at + 2 > bytes.len) return 0;
    return std.mem.readInt(u16, bytes[at..][0..2], .big);
}

/// A big-endian u32 at `at`; 0 past the end.
fn read32(bytes: []const u8, at: usize) u32 {
    if (at + 4 > bytes.len) return 0;
    return std.mem.readInt(u32, bytes[at..][0..4], .big);
}

fn signed16(bytes: []const u8, at: usize) i16 {
    return @bitCast(read16(bytes, at));
}
