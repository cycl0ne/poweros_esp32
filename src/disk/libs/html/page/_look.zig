// SPDX-License-Identifier: MIT
//! How a face shapes and paints its text (since 1.7): the OpenType
//! features, the language and the palette diskfont.library 1.19 opens a
//! face with (`DFA_Features`, `DFA_Language`, `DFA_Palette`,
//! `DFA_PaletteColours`), and where on its axes a variable font is
//! (`DFA_Axes`), as CSS Fonts 4 asks them of a font group.
//!
//! **The features**, in the order CSS Fonts 4 §7.2 lets the later win:
//! a page's own face's `font-feature-settings` (its `@font-face`
//! descriptor); then what `font-kerning` and the parts of `font-variant`
//! ask - `kern`, the ligatures', the capitals', `subs` and `sups`, the
//! numbers' and the East Asian forms'; then css.library's list of the
//! font group (`css.Font.features`): `font-variant-alternates` through
//! `@font-feature-values`, and `font-feature-settings`, which wins.
//! diskfont keeps 32; the later ones past that are passed over, so the
//! property's own are put in first where there are more.
//!
//! **The language** is `font-language-override`'s, an OpenType tag,
//! given to diskfont as the BCP 47 code truetypeshaping.library reads as
//! that tag; a tag it reads no code as cannot be given, and the text is
//! shaped in its script's default language. Where none is set, since
//! 1.67, the script of the element's language (`css.Font.script`,
//! css.library 1.38) - `ja`, `ko`, `zh-Hans` or `zh-Hant` -, as Chrome
//! shapes text in its locale: a CJK font's `locl` forms are drawn - a
//! fullwidth colon on the left of its square in simplified Chinese, in
//! its middle in Japanese; a full stop and a comma in the middle in
//! traditional Chinese. Other languages are shaped in their script's
//! default, as before.
//!
//! **The palette** is `font-palette`'s: `light` and `dark` the palettes
//! the font marks so; a `@font-palette-values` rule's base palette and
//! its colours, for the faces of the families it names alone.
//!
//! **The axes**, in the order CSS Fonts 4 §7.2 lets the later win, after
//! the weight and the width diskfont moves a variable font to itself:
//! the optical size at the font's size in pixels where
//! `font-optical-sizing` is `auto`, and the slant `font-style` asks -
//! `ital` for `italic`, `slnt` at an `oblique`'s angle the other way;
//! a page's own face's `font-variation-settings`; the property's.
//! diskfont passes over an axis the font has not, and a font that has
//! none.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const css = sdk.css;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const truetypeshaping = sdk.truetypeshaping;
const utility = sdk.utility;

/// The most features diskfont.library keeps for a face.
pub const most_features = 32;
/// The most colours of a palette replaced that are given.
pub const most_colours = 64;
/// The most values on axes that are given.
pub const most_axes = 16;

pub const Look = struct {
    features: [most_features]truetypeshaping.Feature = undefined,
    feature_count: u32 = 0,
    /// `language` holds a code where `has_language`.
    language: [8:0]u8 = @splat(0),
    has_language: bool = false,
    palette: u32 = 0,
    colours: [most_colours]truetype.PaletteColour = undefined,
    colour_count: u32 = 0,
    axes: [most_axes]truetype.AxisValue = undefined,
    axis_count: u32 = 0,

    /// What the look is, for the faces a page keeps: two looks of one
    /// key open the same face.
    pub fn key(look: *const Look) u64 {
        var h = std.hash.Wyhash.init(0);
        h.update(mem.sliceAsBytes(look.features[0..look.feature_count]));
        if (look.has_language) h.update(mem.sliceTo(&look.language, 0));
        h.update(mem.asBytes(&look.palette));
        h.update(mem.sliceAsBytes(look.colours[0..look.colour_count]));
        h.update(mem.sliceAsBytes(look.axes[0..look.axis_count]));
        return h.final();
    }

    /// Whether it asks nothing of diskfont beyond a face's own.
    pub fn plain(look: *const Look) bool {
        return look.feature_count == 0 and !look.has_language and look.palette == 0 and look.colour_count == 0 and look.axis_count == 0;
    }

    /// Its tags, into `into`, to follow a face's own; the part written.
    pub fn tags(look: *const Look, into: []utility.TagItem) []utility.TagItem {
        var n: usize = 0;
        if (look.feature_count > 0) {
            into[n] = .{ .tag = diskfont.DFA_Features, .data = @intFromPtr(&look.features) };
            into[n + 1] = .{ .tag = diskfont.DFA_FeatureCount, .data = look.feature_count };
            n += 2;
        }
        if (look.has_language) {
            into[n] = .{ .tag = diskfont.DFA_Language, .data = @intFromPtr(&look.language) };
            n += 1;
        }
        if (look.palette != 0) {
            into[n] = .{ .tag = diskfont.DFA_Palette, .data = look.palette };
            n += 1;
        }
        if (look.colour_count > 0) {
            into[n] = .{ .tag = diskfont.DFA_PaletteColours, .data = @intFromPtr(&look.colours) };
            into[n + 1] = .{ .tag = diskfont.DFA_PaletteColourCount, .data = look.colour_count };
            n += 2;
        }
        if (look.axis_count > 0) {
            into[n] = .{ .tag = diskfont.DFA_Axes, .data = @intFromPtr(&look.axes) };
            into[n + 1] = .{ .tag = diskfont.DFA_AxisCount, .data = look.axis_count };
            n += 2;
        }
        return into[0..n];
    }

    /// `value` on the axis `tag`, in the place of one set before; past
    /// `most_axes` passed over.
    fn addAxis(look: *Look, tag: u32, value: f32) void {
        for (look.axes[0..look.axis_count]) |*a| {
            if (a.tag == tag) {
                a.value = value;
                return;
            }
        }
        if (look.axis_count == most_axes) return;
        look.axes[look.axis_count] = .{ .tag = tag, .value = value };
        look.axis_count += 1;
    }

    /// The most tags `tags` writes.
    pub const most_tags = 8;
};

/// The look of `font` in the face of `family` (the name the page's list
/// gives it; null for a generic family), whose own features and axes - a
/// page's face's `font-feature-settings` and `font-variation-settings` -
/// are `own` and `own_axes`; `script` the script of its element's
/// language (`css.Font.script` where css.library has it, else none).
pub fn of(font: *const css.Font, family: ?[]const u8, own: []const css.FeatureSetting, own_axes: []const css.AxisSetting, script: css.FontScript) Look {
    var look: Look = .{};
    var list: Builder = .{};
    for (own) |f| list.add(tagOf(f.tag), f.value);
    variants(font, &list);
    if (font.features) |features| {
        for (features[0..font.feature_count]) |f| list.add(tagOf(f.tag), f.value);
    }
    look.feature_count = list.into(&look.features);
    if (font.language_override) |tag| {
        look.has_language = codeOf(mem.span(tag), &look.language);
    } else if (scriptCode(script)) |code| {
        // The element's language, its script's code (since 1.67).
        @memcpy(look.language[0..code.len], code);
        look.has_language = true;
    }
    paletteOf(font.palette, family, &look);
    if (font.optical_sizing == .auto) look.addAxis(t("opsz"), font.size);
    switch (font.style.kind) {
        .normal => {},
        .italic => look.addAxis(t("ital"), 1),
        .oblique => look.addAxis(t("slnt"), -font.style.angle),
    }
    for (own_axes) |a| look.addAxis(tagOf(a.tag), a.value);
    if (font.variations) |variations| {
        for (variations[0..font.variation_count]) |a| look.addAxis(tagOf(a.tag), a.value);
    }
    return look;
}

/// The features in the order they were added, the later of one tag
/// counting: kept as the last of each, past `most_features` the
/// earliest left out.
const Builder = struct {
    all: [most_features * 3]truetypeshaping.Feature = undefined,
    count: usize = 0,

    fn add(b: *Builder, tag: u32, value: u32) void {
        for (b.all[0..b.count]) |*f| {
            if (f.tag == tag) {
                f.value = value;
                return;
            }
        }
        if (b.count == b.all.len) return;
        b.all[b.count] = .{ .tag = tag, .value = value };
        b.count += 1;
    }

    fn into(b: *const Builder, out: *[most_features]truetypeshaping.Feature) u32 {
        const n = @min(b.count, most_features);
        @memcpy(out[0..n], b.all[b.count - n .. b.count]);
        return @intCast(n);
    }
};

fn tagOf(letters: [4]u8) u32 {
    return @as(u32, letters[0]) << 24 | @as(u32, letters[1]) << 16 | @as(u32, letters[2]) << 8 | letters[3];
}

fn t(comptime letters: *const [4]u8) u32 {
    return tagOf(letters.*);
}

/// What `font-kerning` and the parts of `font-variant` ask for.
fn variants(font: *const css.Font, list: *Builder) void {
    switch (font.kerning) {
        .auto => {},
        .normal => list.add(t("kern"), 1),
        .none => list.add(t("kern"), 0),
    }
    const l = font.variant_ligatures;
    if (l.none) {
        for ([_]u32{ t("liga"), t("clig"), t("dlig"), t("hlig"), t("calt") }) |tag| list.add(tag, 0);
    }
    if (l.common) {
        list.add(t("liga"), 1);
        list.add(t("clig"), 1);
    }
    if (l.no_common) {
        list.add(t("liga"), 0);
        list.add(t("clig"), 0);
    }
    if (l.discretionary) list.add(t("dlig"), 1);
    if (l.no_discretionary) list.add(t("dlig"), 0);
    if (l.historical) list.add(t("hlig"), 1);
    if (l.no_historical) list.add(t("hlig"), 0);
    if (l.contextual) list.add(t("calt"), 1);
    if (l.no_contextual) list.add(t("calt"), 0);
    switch (font.variant_caps) {
        .normal => {},
        .small_caps => list.add(t("smcp"), 1),
        .all_small_caps => {
            list.add(t("c2sc"), 1);
            list.add(t("smcp"), 1);
        },
        .petite_caps => list.add(t("pcap"), 1),
        .all_petite_caps => {
            list.add(t("c2pc"), 1);
            list.add(t("pcap"), 1);
        },
        .unicase => list.add(t("unic"), 1),
        .titling_caps => list.add(t("titl"), 1),
    }
    switch (font.variant_position) {
        .normal => {},
        .sub => list.add(t("subs"), 1),
        .super => list.add(t("sups"), 1),
    }
    const n = font.variant_numeric;
    if (n.lining_nums) list.add(t("lnum"), 1);
    if (n.oldstyle_nums) list.add(t("onum"), 1);
    if (n.proportional_nums) list.add(t("pnum"), 1);
    if (n.tabular_nums) list.add(t("tnum"), 1);
    if (n.diagonal_fractions) list.add(t("frac"), 1);
    if (n.stacked_fractions) list.add(t("afrc"), 1);
    if (n.ordinal) list.add(t("ordn"), 1);
    if (n.slashed_zero) list.add(t("zero"), 1);
    const e = font.variant_east_asian;
    if (e.jis78) list.add(t("jp78"), 1);
    if (e.jis83) list.add(t("jp83"), 1);
    if (e.jis90) list.add(t("jp90"), 1);
    if (e.jis04) list.add(t("jp04"), 1);
    if (e.simplified) list.add(t("smpl"), 1);
    if (e.traditional) list.add(t("trad"), 1);
    if (e.full_width) list.add(t("fwid"), 1);
    if (e.proportional_width) list.add(t("pwid"), 1);
    if (e.ruby) list.add(t("ruby"), 1);
}

/// The BCP 47 code a text in a language of `script` is shaped in
/// (since 1.67), as Chrome gives its locale to HarfBuzz: null for none,
/// or a script a later css.library adds.
pub fn scriptCode(script: css.FontScript) ?[]const u8 {
    return switch (script) {
        .ja => "ja",
        .ko => "ko",
        .zh_hans => "zh-Hans",
        .zh_hant => "zh-Hant",
        else => null,
    };
}

/// The BCP 47 code truetypeshaping.library reads as the OpenType
/// language tag `tag` (1 to 4 letters, spaces after them), into `into`;
/// false where it reads none so.
fn codeOf(tag: []const u8, into: *[8:0]u8) bool {
    if (tag.len == 0 or tag.len > 4) return false;
    var letters: [4]u8 = @splat(' ');
    @memcpy(letters[0..tag.len], tag);
    const wanted = tagOf(letters);
    if (wanted == truetypeshaping.languageTag("ZHT ")) {
        @memcpy(into[0..7], "zh-Hant");
        return true;
    }
    var code: [2]u8 = undefined;
    for ('a'..'z' + 1) |a| {
        for ('a'..'z' + 1) |b| {
            code = .{ @intCast(a), @intCast(b) };
            if (truetypeshaping.languageOf(&code) != wanted) continue;
            into.* = @splat(0);
            @memcpy(into[0..2], &code);
            return true;
        }
    }
    return false;
}

/// `font-palette` for the face of `family`.
fn paletteOf(p: css.FontPalette, family: ?[]const u8, look: *Look) void {
    switch (p.kind) {
        .normal => {},
        .light => look.palette = truetype.PALETTE_LIGHT,
        .dark => look.palette = truetype.PALETTE_DARK,
        .custom => {
            // For the faces of the rule's families alone.
            const name = family orelse return;
            const families = p.families orelse return;
            for (families[0..p.family_count]) |f| {
                if (std.ascii.eqlIgnoreCase(mem.span(f), name)) break;
            } else return;
            look.palette = switch (p.base_kind) {
                .first => 0,
                .light => truetype.PALETTE_LIGHT,
                .dark => truetype.PALETTE_DARK,
                .index => p.base,
            };
            const colours = p.colours orelse return;
            for (colours[0..p.colour_count]) |c| {
                if (look.colour_count == most_colours) break;
                const argb = c.colour.argb;
                look.colours[look.colour_count] = .{ .index = c.index, .rgba = argb << 8 | argb >> 24 };
                look.colour_count += 1;
            }
        },
    }
}

const testing = std.testing;

test "a font group's look: features in CSS's order, the property's last; a language tag as its code; a palette for its families" {
    const families = [_]css.Family{.{ .name = "Test" }};
    var font = css.Font{ .families = &families, .family_count = 1 };
    font.kerning = .none;
    font.variant_ligatures = .{ .no_common = true };
    font.variant_numeric = .{ .tabular_nums = true };
    const settings = [_]css.FeatureSetting{ .{ .tag = "liga".*, .value = 1 }, .{ .tag = "ss01".*, .value = 1 } };
    font.features = &settings;
    font.feature_count = settings.len;
    font.language_override = "TRK";
    font.variant_caps = .small_caps;
    const own = [_]css.FeatureSetting{.{ .tag = "tnum".*, .value = 0 }};
    const look = of(&font, "Test", &own, &.{}, .none);
    font.variant_caps = .normal;
    const F = truetypeshaping.Feature;
    try testing.expectEqualSlices(F, &.{
        .{ .tag = t("tnum"), .value = 1 },
        .{ .tag = t("kern"), .value = 0 },
        .{ .tag = t("liga"), .value = 1 },
        .{ .tag = t("clig"), .value = 0 },
        .{ .tag = t("smcp"), .value = 1 },
        .{ .tag = t("ss01"), .value = 1 },
    }, look.features[0..look.feature_count]);
    try testing.expectEqualStrings("tr", mem.sliceTo(&look.language, 0));
    try testing.expect(look.has_language);

    var unknown: [8:0]u8 = @splat(0);
    try testing.expect(!codeOf("QQQ", &unknown));
    try testing.expect(codeOf("ZHT", &unknown));
    try testing.expectEqualStrings("zh-Hant", mem.sliceTo(&unknown, 0));

    const rule_families = [_][*:0]const u8{"Test"};
    const replaced = [_]css.PaletteColour{.{ .index = 2, .colour = .{ .argb = 0x80FF0000 } }};
    font.palette = .{ .kind = .custom, .base_kind = .index, .base = 1, .family_count = 1, .families = &rule_families, .colour_count = 1, .colours = &replaced };
    const painted = of(&font, "test", &.{}, &.{}, .none);
    try testing.expectEqual(@as(u32, 1), painted.palette);
    try testing.expectEqualSlices(truetype.PaletteColour, &.{.{ .index = 2, .rgba = 0xFF000080 }}, painted.colours[0..painted.colour_count]);
    // Another family paints in its first palette.
    const other = of(&font, "Other", &.{}, &.{}, .none);
    try testing.expectEqual(@as(u32, 0), other.palette);
    try testing.expectEqual(@as(u32, 0), other.colour_count);
    try testing.expect(other.key() != painted.key());
    font.palette = .{ .kind = .dark };
    try testing.expectEqual(truetype.PALETTE_DARK, of(&font, null, &.{}, &.{}, .none).palette);
}

test "a font group's axes: the optical size at its size, the slant, a face's own settings, then the property's, the later winning" {
    const families = [_]css.Family{.{ .name = "Test" }};
    var font = css.Font{ .families = &families, .family_count = 1, .size = 24, .style = .{ .kind = .oblique, .angle = 10 } };
    const property = [_]css.AxisSetting{ .{ .tag = "wght".*, .value = 650 }, .{ .tag = "XHGT".*, .value = 2 } };
    font.variations = &property;
    font.variation_count = property.len;
    const own = [_]css.AxisSetting{ .{ .tag = "wght".*, .value = 300 }, .{ .tag = "wdth".*, .value = 80 } };
    const look = of(&font, "Test", &.{}, &own, .none);
    try testing.expectEqualSlices(truetype.AxisValue, &.{
        .{ .tag = t("opsz"), .value = 24 },
        .{ .tag = t("slnt"), .value = -10 },
        .{ .tag = t("wght"), .value = 650 },
        .{ .tag = t("wdth"), .value = 80 },
        .{ .tag = t("XHGT"), .value = 2 },
    }, look.axes[0..look.axis_count]);
    var tags: [Look.most_tags]utility.TagItem = undefined;
    const written = look.tags(&tags);
    try testing.expectEqual(@as(usize, 2), written.len);
    try testing.expectEqual(diskfont.DFA_Axes, written[0].tag);
    try testing.expectEqual(@as(usize, 5), written[1].data);
    font.style = .{ .kind = .italic };
    try testing.expectEqual(truetype.AxisValue{ .tag = t("ital"), .value = 1 }, of(&font, null, &.{}, &.{}, .none).axes[1]);
    // Upright, without optical sizing, and nothing set, there is
    // nothing to ask.
    font.style = .{};
    font.optical_sizing = .none;
    font.variation_count = 0;
    font.variations = null;
    try testing.expect(of(&font, null, &.{}, &.{}, .none).plain());
}

test "a font group's language from its element's script where no font-language-override is set (1.67), the override's first, as keys apart" {
    const families = [_]css.Family{.{ .name = "Noto Sans CJK JP" }};
    // Without optical sizing's axis, the language is all there is.
    var font = css.Font{ .families = &families, .family_count = 1, .optical_sizing = .none };
    const hans = of(&font, null, &.{}, &.{}, .zh_hans);
    try testing.expect(hans.has_language);
    try testing.expectEqualStrings("zh-Hans", mem.sliceTo(&hans.language, 0));
    try testing.expectEqual(truetypeshaping.languageTag("ZHS "), truetypeshaping.languageOf(mem.sliceTo(&hans.language, 0)));
    const hant = of(&font, null, &.{}, &.{}, .zh_hant);
    try testing.expectEqual(truetypeshaping.languageTag("ZHT "), truetypeshaping.languageOf(mem.sliceTo(&hant.language, 0)));
    const ja = of(&font, null, &.{}, &.{}, .ja);
    try testing.expectEqualStrings("ja", mem.sliceTo(&ja.language, 0));
    try testing.expectEqualStrings("ko", mem.sliceTo(&of(&font, null, &.{}, &.{}, .ko).language, 0));
    // Each language a face of its own.
    try testing.expect(hans.key() != hant.key() and hans.key() != ja.key() and !hans.plain());
    var tags: [Look.most_tags]utility.TagItem = undefined;
    const written = hans.tags(&tags);
    try testing.expectEqual(@as(usize, 1), written.len);
    try testing.expectEqual(diskfont.DFA_Language, written[0].tag);
    // No script, or one a later css.library adds: none.
    try testing.expect(of(&font, null, &.{}, &.{}, .none).plain());
    try testing.expect(of(&font, null, &.{}, &.{}, @enumFromInt(200)).plain());
    // The override wins.
    font.language_override = "JAN";
    try testing.expectEqualStrings("ja", mem.sliceTo(&of(&font, null, &.{}, &.{}, .zh_hans).language, 0));
}
