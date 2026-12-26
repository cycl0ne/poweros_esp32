// SPDX-License-Identifier: MIT
//! A page's own fonts (since 1.7): the faces its `@font-face` rules name,
//! as css.library 1.12 answers them (`FontFace`), fetched through the
//! program's hook and added to diskfont.library from memory
//! (`AddFontData`, 1.19), which unpacks WOFF and WOFF2.
//!
//! **A family a page names** is its own where a rule names it: the
//! system's font of the name is not looked at then, as CSS Fonts 4 §4.2
//! has it. Of the family's faces those CSS Fonts 4 §5.2 takes for a font
//! group are taken - the nearest width, then the slant, then the nearest
//! weight -, the later rule first (`pick`). They are one font, a
//! composite: a character is drawn in the first face whose
//! `unicode-range` holds it, and what none holds in the rest of the
//! font group's list - the system's families, or a family of the page's
//! again -, as its own font (`Composite.rest`).
//!
//! **A face is fetched when a text wants it.** The first face that holds
//! a space is opened as the font is, for its measures (the "first
//! available font"); the others the first time a text that is measured
//! has a character of their ranges. The hook is asked synchronously, so
//! a text waits for its font whatever `font-display` says, as long as
//! the hook takes; a face none of whose sources can be had is passed
//! over, and its characters drawn by the faces after it. A source's
//! bytes are fetched once for the page's life, by the address they are
//! at - a face of another weight from the same file shares them - and
//! removed from diskfont.library when the page is disposed of
//! (`freeAll`). `local()` names a family of the system's.
//!
//! **A face is opened at its size and description**: at the font
//! group's em times `size-adjust`, at its weight and width held to the
//! face's ranges where they are not `auto` (a variable font is moved on
//! its axes no further), its slant asked. Its `ascent-override`,
//! `descent-override` and `line-gap-override` are the measures of the
//! line it is in, of the em it is drawn at.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const css = sdk.css;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const utility = sdk.utility;
const _base = @import("../html_base.zig");
const _page = @import("_page.zig");
const _look = @import("_look.zig");
const Held = _page.Held;
const Face = _page.Face;
const seam = _page.seam;

/// A font file a source names, fetched and added to diskfont.library,
/// by the hash of the address it was fetched from; `data` null where it
/// could not be had or is no font.
const Loaded = struct {
    key: u64,
    data: ?*diskfont.FontData,
};

/// The files of a page's own fonts, kept for its life.
pub const Fonts = struct {
    loaded: [most]Loaded = undefined,
    count: usize = 0,

    const most = 128;
};

/// The fonts added for the page removed: when it is disposed of, after
/// every font of them was closed.
pub fn freeAll(h: *Held) void {
    for (h.web.loaded[0..h.web.count]) |l| {
        if (l.data) |data| h.db.RemFontData(data);
    }
    h.web.count = 0;
}

/// A face of a composite: its rule, and the font it is drawn in once
/// opened.
const Part = struct {
    face: *const css.FontFace,
    /// The file of the source it was opened from; null for `local()`.
    data: ?*diskfont.FontData = null,
    /// Its font has glyphs in colour (`COLR`).
    colour: bool = false,
    font: ?*graphics.TextFont = null,
    state: enum(u8) { waiting, open, failed } = .waiting,
    /// The bold and italic drawn over its font (1.7), where the face the
    /// rule describes is lighter or more upright than asked (`softOf`).
    soft: graphics.FontStyle = 0,
    /// The em it is drawn at, in 64ths, where its own aspect sets it
    /// (`aspectEm`); 0 for the group's times its `size-adjust` (`emOf`).
    em: u32 = 0,
};

/// A page's own font: the faces of its family taken for a font group,
/// and the face of the rest of the group's list.
pub const Composite = struct {
    parts: [most_parts]Part = undefined,
    count: usize = 0,
    /// What none of the parts holds is drawn in.
    rest: *Face,
    /// The em the font group asks, in 64ths, and its weight, width (in
    /// tenths of a percent) and slant.
    em: u32,
    weight: f32,
    width: f32,
    italic: bool,
    /// The family's name, for diskfont's records.
    name: [*:0]const u8,
    /// Under `font-size-adjust`, the aspect of the first available font
    /// that each part takes at its own size (`aspectEm`); 0 for none.
    aspect: f32 = 0,
    /// Whether every printable character of ASCII is drawn in its first
    /// available font (`Face.font`), told the first time a text of
    /// ASCII asks (`_page.fallbacksIn`): its parts' states, which it
    /// depends on, are kept as long as it is.
    ascii_own: enum(u8) { unknown, yes, no } = .unknown,
    /// The font group, for its features, language and palette
    /// (`_look.zig`), which a part is opened with.
    font: css.Font,
    /// The look of the part last opened or measured (`withLook`), where
    /// diskfont reads it from.
    look: _look.Look = .{},
    /// The script of the font group's language, its text shaped in
    /// (`_page.fontScript`, since 1.67).
    script: css.FontScript = .none,

    pub const most_parts = 16;
};

/// The font `font` asks at `size` pixels where the first family of its
/// list that is had is a page's own, opened with its measures into
/// `metrics`; null where it is the system's (or no family is had).
pub fn open(h: *Held, font: *const css.Font, size: f32, metrics: *seam.Metrics) ?*Face {
    const cascade = h.page.cascade orelse return null;
    if (h.cb.FontFace(cascade, 0) == null) return null;
    const families = font.families[0..font.family_count];
    var file: [128]u8 = undefined;
    for (families, 0..) |f, i| {
        if (f.generic != .none) return null;
        var picked: [Composite.most_parts]*const css.FontFace = undefined;
        const n = pick(h, cascade, mem.span(f.name), font, &picked);
        if (n > 0) return composite(h, font, size, families[i + 1 ..], picked[0..n], f.name, metrics);
        if (h.found.family(h, f.name, 0, &file)) return null;
        if (_page.standInOf(mem.span(f.name)) != null) return null;
    }
    return null;
}

/// The faces of `family` CSS Fonts 4 §5.2 takes for `font`, into `out`,
/// the later rule first: of those of the nearest width, those of the
/// nearest slant, and of them those of the nearest weight. 0 where the
/// page names no face of the family.
fn pick(h: *Held, cascade: *css.Cascade, family: []const u8, font: *const css.Font, out: []*const css.FontFace) usize {
    var all: [64]*const css.FontFace = undefined;
    var n: usize = 0;
    var index: u32 = 0;
    while (h.cb.FontFace(cascade, index)) |face| : (index += 1) {
        if (n == all.len) break;
        if (!std.ascii.eqlIgnoreCase(mem.span(face.family), family)) continue;
        all[n] = face;
        n += 1;
    }
    if (n == 0) return 0;
    // The family's slants from the most backwards to the most forwards,
    // which Chrome measures a slant's distance against.
    var bounds: [2]f32 = slopeOf(all[0]);
    for (all[1..n]) |face| {
        const r = slopeOf(face);
        bounds = .{ @min(bounds[0], r[0]), @max(bounds[1], r[1]) };
    }
    // The width.
    const width = nearest(all[0..n], font.width, 100, .width);
    n = keep(all[0..n], width, .width);
    // The slant: italic, oblique, normal in the order the style asks.
    const order: [3]css.FontStyleKind = switch (font.style.kind) {
        .italic => .{ .italic, .oblique, .normal },
        .oblique => .{ .oblique, .italic, .normal },
        .normal => .{ .normal, .oblique, .italic },
    };
    for (order) |kind| {
        var m: usize = 0;
        for (all[0..n]) |face| {
            if (styleOf(face) != kind) continue;
            all[m] = face;
            m += 1;
        }
        if (m > 0) {
            n = m;
            break;
        }
    }
    // Oblique faces, those of the nearest angle (since 1.78).
    if (n > 1 and styleOf(all[0]) == .oblique) {
        const wanted: f32 = switch (font.style.kind) {
            .oblique => font.style.angle,
            .italic => italic_slope,
            .normal => 0,
        };
        var best: f32 = std.math.inf(f32);
        for (all[0..n]) |face| best = @min(best, slopeDistance(slopeOf(face), wanted, bounds));
        var m: usize = 0;
        for (all[0..n]) |face| {
            if (slopeDistance(slopeOf(face), wanted, bounds) != best) continue;
            all[m] = face;
            m += 1;
        }
        n = m;
    }
    // The weight.
    const weight = nearest(all[0..n], font.weight, 0, .weight);
    n = keep(all[0..n], weight, .weight);
    // The later rule first.
    const count = @min(n, out.len);
    for (0..count) |i| out[i] = all[n - 1 - i];
    return count;
}

const Axis = enum { width, weight };

/// The slant Chrome takes an italic for, and from which on it looks for
/// a more forward slant first (its `ItalicThreshold`).
const italic_slope: f32 = 20;

/// A face's range of slants in degrees: an oblique's angles, an
/// italic's `italic_slope`, none for an upright face.
fn slopeOf(face: *const css.FontFace) [2]f32 {
    return switch (styleOf(face)) {
        .oblique => face.angle,
        .italic => .{ italic_slope, italic_slope },
        .normal => .{ 0, 0 },
    };
}

/// How far a face of slants `r` is from the slant `wanted`, as Chrome's
/// font selection measures it (CSS Fonts 4 §5.2, its threshold at
/// `italic_slope`): from 20 degrees on, more forward slants nearer
/// first, then less forward; from 0, less forward down to upright, then
/// more forward, then backwards; below 0 the same mirrored. `bounds`
/// are the family's slants.
fn slopeDistance(r: [2]f32, wanted: f32, bounds: [2]f32) f32 {
    if (wanted >= r[0] and wanted <= r[1]) return 0;
    if (wanted >= italic_slope) {
        if (r[0] > wanted) return r[0] - wanted;
        return @max(wanted, bounds[1]) - r[1];
    }
    if (wanted >= 0) {
        if (r[1] >= 0 and r[1] < wanted) return wanted - r[1];
        if (r[0] > wanted) return r[0];
        return @max(wanted, bounds[1]) - r[1];
    }
    if (wanted > -italic_slope) {
        if (r[0] > wanted and r[0] <= 0) return r[0] - wanted;
        if (r[1] < wanted) return -r[1];
        return r[0] - @min(wanted, bounds[0]);
    }
    if (r[1] < wanted) return wanted - r[1];
    return r[0] - @min(wanted, bounds[0]);
}

fn rangeOf(face: *const css.FontFace, axis: Axis) [2]f32 {
    return switch (axis) {
        .width => face.width,
        .weight => face.weight,
    };
}

fn styleOf(face: *const css.FontFace) css.FontStyleKind {
    return if (face.auto.style) .normal else face.style;
}

/// The value of `axis` the faces are taken at for `wanted`: itself where
/// a face's range holds it, else the nearest end in the direction CSS
/// Fonts 4 §5.2 looks first - narrower for a width up to 100%, wider
/// past it; for a weight from 400 to 500 heavier up to 500, then
/// lighter, then heavier; lighter below 400, heavier past 500 -, then
/// the other. `split` is 100 for the width; the weight's are its own.
fn nearest(faces: []const *const css.FontFace, wanted: f32, split: f32, axis: Axis) f32 {
    var below: ?f32 = null;
    var above: ?f32 = null;
    var above_to_500: ?f32 = null;
    for (faces) |face| {
        const r = rangeOf(face, axis);
        if (wanted >= r[0] and wanted <= r[1]) return wanted;
        if (r[1] < wanted) below = if (below) |b| @max(b, r[1]) else r[1];
        if (r[0] > wanted) {
            above = if (above) |a| @min(a, r[0]) else r[0];
            if (r[0] <= 500) above_to_500 = if (above_to_500) |a| @min(a, r[0]) else r[0];
        }
    }
    switch (axis) {
        .width => {
            if (wanted <= split) return below orelse above.?;
            return above orelse below.?;
        },
        .weight => {
            if (wanted >= 400 and wanted <= 500) return above_to_500 orelse below orelse above.?;
            if (wanted < 400) return below orelse above.?;
            return above orelse below.?;
        },
    }
}

/// The faces whose range of `axis` holds `value`, at the front.
fn keep(faces: []*const css.FontFace, value: f32, axis: Axis) usize {
    var m: usize = 0;
    for (faces) |face| {
        const r = rangeOf(face, axis);
        if (value < r[0] or value > r[1]) continue;
        faces[m] = face;
        m += 1;
    }
    return m;
}

/// The composite of `faces` for `font` at `size`, the families of
/// `rest` after it; its first available face opened for the measures.
fn composite(h: *Held, font: *const css.Font, size: f32, rest: []const css.Family, faces: []const *const css.FontFace, name: [*:0]const u8, metrics: *seam.Metrics) ?*Face {
    const memory = _base.memoryOf(h.hb);
    var rest_font = font.*;
    rest_font.families = rest.ptr;
    rest_font.family_count = @intCast(rest.len);
    var rest_metrics: seam.Metrics = undefined;
    const rest_face = _page.openFace(h, &rest_font, size, &rest_metrics) orelse return null;
    const em = seam.fromPx(size);
    if (em <= 0 or rest_face.none) {
        metrics.* = rest_metrics;
        return rest_face;
    }
    const c = memory.create(Composite) orelse {
        _page.closeFace(h, rest_face);
        return null;
    };
    c.* = .{
        .rest = rest_face,
        .em = @intCast(em),
        .weight = std.math.clamp(font.weight, 1, 1000),
        .width = std.math.clamp(font.width, 50, 200),
        .italic = font.style.kind != .normal,
        .name = name,
        .font = font.*,
        .script = _page.fontScript(h, font),
    };
    for (faces, 0..) |face, i| c.parts[i] = .{ .face = face };
    c.count = faces.len;
    const face = memory.create(Face) orelse {
        memory.destroy(Composite, c);
        _page.closeFace(h, rest_face);
        return null;
    };
    face.* = .{ .font = rest_face.font, .web = c, .scales = rest_face.scales };
    metrics.* = rest_metrics;
    // The first available font: the first face that holds a space.
    for (c.parts[0..c.count]) |*part| {
        if (!holds(part.face, ' ')) continue;
        if (!openPart(h, c, part)) continue;
        face.font = part.font.?;
        measuresOf(h, c, part, metrics, &face.scales);
        break;
    }
    metrics.kerned = _page.fractional(h.gb);
    metrics.space = _page.measure(h, face, " ", .{}, false);
    metrics.zero = _page.measure(h, face, "0", .{}, false);
    metrics.ideograph = _page.measure(h, face, "\u{6C34}", .{}, false);
    // Under `font-size-adjust` the rest of the list at the size that
    // gives its first font the aspect its first available face has
    // here, as Blink adjusts each font of a list by its own aspect
    // (since 1.76): `from-font`'s is that face's own.
    if (font.size_adjust.kind != .none) c.aspect = seam.aspect(font.size_adjust.metric, metrics, size);
    if (font.size_adjust.kind != .none and face.font != rest_face.font) {
        const want = seam.aspect(font.size_adjust.metric, metrics, size);
        const own = seam.aspect(font.size_adjust.metric, &rest_metrics, size);
        if (want > 0 and own > 0 and want != own) {
            var again: seam.Metrics = undefined;
            if (_page.openFace(h, &rest_font, seam.snapped(size * want / own), &again)) |scaled| {
                _page.closeFace(h, rest_face);
                c.rest = scaled;
            }
        }
    }
    return face;
}

/// A composite's fonts closed: its parts', and the rest's as the seam
/// closes a face.
pub fn close(h: *Held, c: *Composite) void {
    for (c.parts[0..c.count]) |*part| {
        const tf = part.font orelse continue;
        h.outlines.forget(h, tf);
        h.math_outlines.forget(h, tf);
        h.gb.CloseFont(tf);
    }
    _page.closeFace(h, c.rest);
    _base.memoryOf(h.hb).destroy(Composite, c);
}

/// The measures of a part opened, at the em it is drawn at: its image's
/// ascent and descent - its `OS/2`'s where it asks for those
/// (`_page.typoLine`) -, its outline's measures, its rule's overrides;
/// what `font-size: math` scales by in it into `scales`
/// (`_page.Face.scales`).
fn measuresOf(h: *Held, c: *const Composite, part: *const Part, metrics: *seam.Metrics, scales: *[2]f32) void {
    const tf = part.font.?;
    const image = tf.image;
    const em: i32 = @intCast(partEm(c, part));
    metrics.* = .{
        .ascent = @as(i32, image.baseline) * seam.unit,
        .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
    };
    if (h.tb) |tb| {
        var tags: [Tags.most]utility.TagItem = undefined;
        if (tagsOf(h, c, part, &tags)) |list| {
            if (h.db.OpenOutlineFontTagList(c.name, list.ptr)) |opened| {
                defer h.db.CloseOutlineFont(opened);
                var fm: truetype.FontMetrics = .{};
                tb.FontMetrics(opened.outline, &fm);
                _page.letterHeights(tb, opened.outline, &fm);
                _page.outlineMeasures(fm, em, metrics);
                _page.widthMeasures(fm, _page.outlineWidths(tb, opened.outline), metrics);
                if (_page.typoLine(tb, opened.outline)) |line| _page.typoMeasures(line, fm.units_per_em, em, metrics);
                const em_line = _page.emLine(tb, opened.outline);
                metrics.em_ascent = seam.emAscentOf(em_line[0], em_line[1], em);
                scales.* = _page.outlineScales(tb, opened.outline);
            }
        }
    }
    const f = part.face;
    const px = @as(f32, @floatFromInt(em)) / seam.unit;
    if (f.ascent_override >= 0) metrics.ascent = wholePixels(f.ascent_override * px);
    if (f.descent_override >= 0) metrics.descent = wholePixels(f.descent_override * px);
    if (f.line_gap_override >= 0) metrics.line_gap = seam.fromPx(f.line_gap_override * px);
}

fn wholePixels(px: f32) i32 {
    return @as(i32, @intFromFloat(@round(@max(px, 0)))) * seam.unit;
}

/// The em a part is drawn at: the one its aspect sets, else `emOf`.
fn partEm(c: *const Composite, part: *const Part) u32 {
    return if (part.em != 0) part.em else emOf(c, part.face);
}

/// Under `font-size-adjust`, the em that gives the font of `list` the
/// aspect of the group's first available font (`Composite.aspect`):
/// each font of a list at the size its own aspect asks, its rule's
/// `size-adjust` overridden, as Blink sizes them (since 1.78). Null
/// where there is none, the metric is not one of the outline's heights,
/// or the font cannot say.
fn aspectEm(h: *Held, c: *const Composite, name: [*:0]const u8, list: []const utility.TagItem) ?u32 {
    if (!(c.aspect > 0)) return null;
    switch (c.font.size_adjust.metric) {
        .ex_height, .cap_height => {},
        else => return null,
    }
    const tb = h.tb orelse return null;
    const opened = h.db.OpenOutlineFontTagList(name, list.ptr) orelse return null;
    defer h.db.CloseOutlineFont(opened);
    var fm: truetype.FontMetrics = .{};
    tb.FontMetrics(opened.outline, &fm);
    _page.letterHeights(tb, opened.outline, &fm);
    if (fm.units_per_em == 0) return null;
    const height = if (c.font.size_adjust.metric == .ex_height) fm.x_height else fm.cap_height;
    if (height <= 0) return null;
    const own = @as(f32, @floatFromInt(height)) / @as(f32, @floatFromInt(fm.units_per_em));
    const scaled = @as(f32, @floatFromInt(c.em)) * c.aspect / own;
    return @intFromFloat(std.math.clamp(@round(scaled), @as(f32, seam.unit), @as(f32, 1 << 24)));
}

/// The em a part is drawn at: the font group's times its `size-adjust`.
fn emOf(c: *const Composite, face: *const css.FontFace) u32 {
    const scaled = @as(f32, @floatFromInt(c.em)) * @max(face.size_adjust, 0);
    return @intFromFloat(std.math.clamp(scaled, @as(f32, seam.unit), @as(f32, 1 << 24)));
}

/// Whether `face`'s ranges hold the code point `cp`.
fn holds(face: *const css.FontFace, cp: u21) bool {
    const ranges = face.ranges orelse return true;
    for (ranges[0..face.range_count]) |r| {
        if (cp >= r.first and cp <= r.last) return true;
    }
    return false;
}

const Tags = struct {
    /// With room for `DFA_Embolden` after the end (`_page.bolderFace`).
    const most = 9 + _look.Look.most_tags;
};

/// How a part's fallbacks are asked after the `n` tags written
/// (diskfont.library 1.26): at the weight asked of the font group where
/// the part is opened at another - its rule's range holds it to that -,
/// and with what `font-synthesis` lets be made where not everything, as
/// Chrome's fallback asks with the element's own description. How many
/// tags there are now.
fn fallbackTags(c: *const Composite, weight: f32, out: *[Tags.most]utility.TagItem, n: usize) usize {
    var at = n;
    if (weight != c.weight) {
        out[at] = .{ .tag = diskfont.DFA_FallbackWeight, .data = @intFromFloat(std.math.clamp(c.weight, 1, 1000)) };
        at += 1;
    }
    const synthesis = _page.synthesisOf(&c.font);
    if (synthesis != _page.all_synthesis) {
        out[at] = .{ .tag = diskfont.DFA_FallbackSynthesis, .data = synthesis };
        at += 1;
    }
    return at;
}

/// A part's look: the font group's features, language, palette and
/// axes, its rule's features and axes first, the slant held to the
/// rule's: none for an upright face, an oblique's angle to its range.
fn lookOf(c: *const Composite, part: *const Part) _look.Look {
    const f = part.face;
    const own: []const css.FeatureSetting = if (f.features) |list| list[0..f.feature_count] else &.{};
    const own_axes: []const css.AxisSetting = if (f.variations) |list| list[0..f.variation_count] else &.{};
    var font = c.font;
    if (!f.auto.style) switch (f.style) {
        .normal => font.style = .{},
        // Held to the face's angles whatever slant is asked - an
        // italic `oblique`'s 14 degrees, upright none -, as Chrome 159
        // holds it (since 1.78).
        .oblique => {
            const wanted: f32 = switch (font.style.kind) {
                .oblique => font.style.angle,
                .italic => 14,
                .normal => 0,
            };
            const angle = std.math.clamp(wanted, f.angle[0], f.angle[1]);
            font.style = if (angle == 0) .{} else .{ .kind = .oblique, .angle = angle };
        },
        .italic => {},
    };
    return _look.of(&font, std.mem.span(c.name), own, own_axes, c.script);
}

/// What a part is opened with: its source's font, the em, its weight and
/// width held to its ranges, the slant. Null where it names no font.
fn tagsOf(h: *Held, c: *const Composite, part: *const Part, out: *[Tags.most]utility.TagItem) ?[]const utility.TagItem {
    const data = part.data orelse return null;
    _ = h;
    const f = part.face;
    const weight = if (f.auto.weight) c.weight else std.math.clamp(c.weight, f.weight[0], f.weight[1]);
    const width = if (f.auto.width) c.width else std.math.clamp(c.width, f.width[0], f.width[1]);
    out[0..5].* = .{
        .{ .tag = diskfont.DFA_FontData, .data = @intFromPtr(data) },
        .{ .tag = diskfont.DFA_Weight, .data = @intFromFloat(weight) },
        .{ .tag = diskfont.DFA_Stretch, .data = @intFromFloat(width * 10) },
        .{ .tag = diskfont.DFA_Italic, .data = @intFromBool(c.italic) },
        .{ .tag = diskfont.DFA_Em, .data = partEm(c, part) },
    };
    return withLook(c, part, out, fallbackTags(c, weight, out, 5));
}

/// A part opened the first time it is wanted: its sources tried in their
/// order, the first that gives a font taken; false (and the part passed
/// over from then on) where none does.
fn openPart(h: *Held, c: *Composite, part: *Part) bool {
    switch (part.state) {
        .open => return true,
        .failed => return false,
        .waiting => {},
    }
    part.state = .failed;
    const f = part.face;
    for (f.sources[0..f.source_count]) |source| {
        var family: [128]u8 = undefined;
        var name: [*:0]const u8 = c.name;
        switch (source.kind) {
            .url => part.data = loadedOf(h, f.base, source.text) orelse continue,
            .local => {
                if (!h.found.family(h, source.text, 0, &family)) continue;
                part.data = null;
                name = @ptrCast(&family);
            },
        }
        var tags: [Tags.most]utility.TagItem = undefined;
        var list: []const utility.TagItem = tagsOf(h, c, part, &tags) orelse localTags(c, part, &tags);
        if (aspectEm(h, c, name, list)) |at| {
            part.em = at;
            list = tagsOf(h, c, part, &tags) orelse localTags(c, part, &tags);
        }
        const em = partEm(c, part);
        const attr = graphics.TextAttr{
            .name = name,
            .y_size = @intCast(std.math.clamp((em + 32) / 64, 1, std.math.maxInt(u16))),
            .tags = list.ptr,
        };
        const tf = h.db.OpenDiskFont(&attr) orelse continue;
        var bold_axis = false;
        if (h.tb) |tb| {
            if (h.db.OpenOutlineFontTagList(name, list.ptr)) |held| {
                defer h.db.CloseOutlineFont(held);
                part.colour = _page.hasColour(tb, held.outline);
                bold_axis = boldAxis(tb, held.outline);
            }
        }
        var soft = softOf(h, c, f, tf, bold_axis);
        part.font = _page.bolderFace(h, attr, &tags, list.len - 1, tf, &soft);
        part.state = .open;
        part.soft = soft;
        return true;
    }
    return false;
}

/// The bold and italic drawn over a part's font `tf`, as Blink makes
/// them for a page's own font (`CSSSegmentedFontFace::GetFontData`, then
/// `FontCustomPlatformData::GetFontPlatformData`): a bold where 600 or
/// more is asked of a rule whose weight stays under it - a rule's `auto`
/// is 400 there - and the face drawn is lighter than 600; an italic
/// where a slant is asked of a rule that is upright - or `auto` - and
/// the face drawn is upright. What the face is drawn as is what its
/// tags say (`TextFont.tags`). A rule of `auto` weight over a variable
/// font that goes heavier than 400 (`bold_axis`) makes no bold: its own
/// weights are taken (`ResolveVariations`' `has_bold_variations`).
/// Before 1.63 an `auto` weight made a bold only where more than 200
/// over the face's was asked, and a face already bold or italic was
/// made so again.
fn softOf(h: *Held, c: *const Composite, f: *const css.FontFace, tf: *const graphics.TextFont, bold_axis: bool) graphics.FontStyle {
    const allowed = _page.synthesisOf(&c.font);
    const tags = tf.tags orelse return 0;
    const drawn_weight = h.ub.GetTagData(diskfont.DFA_Weight, 400, tags);
    const drawn_italic = h.ub.GetTagData(diskfont.DFA_Italic, 0, tags) != 0;
    const most: f32 = if (f.auto.weight) 400 else f.weight[1];
    const upright = f.auto.style or f.style == .normal;
    var soft: graphics.FontStyle = 0;
    if (c.weight >= 600 and most < 600 and drawn_weight < 600 and !(f.auto.weight and bold_axis)) soft |= graphics.FSF_BOLD;
    if (c.italic and upright and !drawn_italic) soft |= graphics.FSF_ITALIC;
    return soft & allowed;
}

/// Whether `outline` is a variable font whose weight goes past 400.
fn boldAxis(tb: *sdk.interface.truetype.TrueTypeBase, outline: *truetype.Outline) bool {
    var axes: [16]truetype.Axis = undefined;
    const count = @min(tb.FontAxes(outline, &axes, axes.len), axes.len);
    for (axes[0..count]) |axis| {
        if (axis.tag == truetype.tableTag("wght") and axis.maximum > 400) return true;
    }
    return false;
}

/// What a part of a system's font (`local()`) is opened with: no font
/// from memory.
fn localTags(c: *const Composite, part: *const Part, out: *[Tags.most]utility.TagItem) []const utility.TagItem {
    const f = part.face;
    const weight = if (f.auto.weight) c.weight else std.math.clamp(c.weight, f.weight[0], f.weight[1]);
    const width = if (f.auto.width) c.width else std.math.clamp(c.width, f.width[0], f.width[1]);
    out[0..4].* = .{
        .{ .tag = diskfont.DFA_Weight, .data = @intFromFloat(weight) },
        .{ .tag = diskfont.DFA_Stretch, .data = @intFromFloat(width * 10) },
        .{ .tag = diskfont.DFA_Italic, .data = @intFromBool(c.italic) },
        .{ .tag = diskfont.DFA_Em, .data = partEm(c, part) },
    };
    return withLook(c, part, out, fallbackTags(c, weight, out, 4));
}

/// The part's look's tags after the `n` written, and the end; the tags
/// written. The look is kept in the composite, which diskfont reads it
/// from as the part is opened.
fn withLook(c: *const Composite, part: *const Part, out: *[Tags.most]utility.TagItem, n: usize) []const utility.TagItem {
    const mutable: *Composite = @constCast(c);
    mutable.look = lookOf(c, part);
    const extra = mutable.look.tags(out[n..]);
    out[n + extra.len] = .{};
    return out[0 .. n + extra.len + 1];
}

/// The font file at `address` read against `base` (the sheet's, or the
/// document's for none), fetched through the hook and added to
/// diskfont.library once for the page; null where it cannot be had or
/// is no font.
fn loadedOf(h: *Held, base: ?[*:0]const u8, address: [*:0]const u8) ?*diskfont.FontData {
    const written = mem.span(address);
    const from: ?[]const u8 = if (base) |b| mem.span(b) else null;
    var room: [1024]u8 = undefined;
    // A `data:` address is its own key; another the address it is at.
    const resolved: []const u8 = if (std.ascii.startsWithIgnoreCase(written, "data:")) written else _page.resolveAddress(h, written, from, &room) orelse return null;
    const key = std.hash.Wyhash.hash(0, resolved);
    for (h.web.loaded[0..h.web.count]) |l| {
        if (l.key == key) return l.data;
    }
    var data: ?*diskfont.FontData = null;
    if (_page.fetchBytes(h, resolved, null)) |bytes| {
        defer _page.releaseBytes(h, bytes);
        if (bytes.len > 0 and bytes.len <= std.math.maxInt(u32)) data = h.db.AddFontData(bytes.ptr, @intCast(bytes.len), null);
    }
    if (h.web.count < Fonts.most) {
        h.web.loaded[h.web.count] = .{ .key = key, .data = data };
        h.web.count += 1;
    } else if (data) |d| {
        // Not kept: given back once the fonts made of it are closed.
        h.db.RemFontData(d);
        return null;
    }
    return data;
}

// --- a text in a composite ----------------------------------------------------------------

/// A stretch of a text drawn in one face: a part's font, or the rest.
pub const Piece = struct {
    font: ?*graphics.TextFont,
    /// The part's font has glyphs in colour.
    colour: bool = false,
    /// The bold and italic drawn over the part's font.
    soft: graphics.FontStyle = 0,
    rest: ?*Face,
    text: []const u8,
};

/// The pieces of a text in a composite, in the order they are read: a
/// character in the first part that holds it and can be had, else in
/// the rest; a mark that joins a character to the one before it (a
/// combining mark, a joiner, a variation selector) in that one's.
pub const Pieces = struct {
    h: *Held,
    c: *Composite,
    text: []const u8,
    at: usize = 0,
    /// As the page is drawn: a part not yet opened is passed over, as
    /// one that cannot be, and not opened.
    drawing: bool = false,

    pub fn next(p: *Pieces) ?Piece {
        if (p.at >= p.text.len) return null;
        const start = p.at;
        const owner = p.ownerOf(p.decode());
        while (p.at < p.text.len) {
            const before = p.at;
            const cp = p.decode();
            if (joins(cp)) continue;
            if (p.ownerOf(cp) != owner) {
                p.at = before;
                break;
            }
        }
        const text = p.text[start..p.at];
        if (owner < p.c.count) return .{ .font = p.c.parts[owner].font.?, .colour = p.c.parts[owner].colour, .soft = p.c.parts[owner].soft, .rest = null, .text = text };
        return .{ .font = null, .rest = p.c.rest, .text = text };
    }

    /// The code point at the cursor, the cursor past it; a byte that
    /// starts none is U+FFFD.
    fn decode(p: *Pieces) u21 {
        const first = p.text[p.at];
        const len = std.unicode.utf8ByteSequenceLength(first) catch {
            p.at += 1;
            return 0xFFFD;
        };
        if (p.at + len > p.text.len) {
            p.at = p.text.len;
            return 0xFFFD;
        }
        const cp = std.unicode.utf8Decode(p.text[p.at..][0..len]) catch 0xFFFD;
        p.at += len;
        return cp;
    }

    fn ownerOf(p: *Pieces, cp: u21) usize {
        for (p.c.parts[0..p.c.count], 0..) |*part, i| {
            if (!holds(part.face, cp)) continue;
            if (p.drawing) {
                if (part.state == .open) return i;
                continue;
            }
            if (openPart(p.h, p.c, part)) return i;
        }
        return p.c.count;
    }
};

/// Whether `cp` goes with the character before it.
pub fn joins(cp: u21) bool {
    return (cp >= 0x300 and cp <= 0x36F) or cp == 0x200C or cp == 0x200D or (cp >= 0xFE00 and cp <= 0xFE0F) or
        (cp >= 0x1AB0 and cp <= 0x1AFF) or (cp >= 0x1DC0 and cp <= 0x1DFF) or (cp >= 0x20D0 and cp <= 0x20FF) or
        (cp >= 0xE0100 and cp <= 0xE01EF);
}

pub fn pieces(h: *Held, c: *Composite, text: []const u8, drawing: bool) Pieces {
    return .{ .h = h, .c = c, .text = text, .drawing = drawing };
}
