// SPDX-License-Identifier: MIT
//! Initial letters (CSS Inline 3 §7, since 1.72): a `::first-letter` of
//! `initial-letter` other than `normal`, as Chrome 159 lays one out -
//! the only box it makes an initial letter of
//! (`LayoutBlockFlow::IsInitialLetterBox`).
//!
//! The builder makes such a letter an inline block of its own whose
//! text has a font of its own (`build.Builder.letterTextStyle`), sized
//! here once the paragraph it begins is known (`size`), as Blink's
//! `ComputeInitialLetterFont` sizes it: its cap height that of the
//! paragraph's first line's font and `size - 1` of its lines, the font
//! a pixel smaller at a time until its caps are no taller.
//!
//! The letter box is as wide as its text's ink and its text-indent, and
//! as high as that ink, its baseline the text's (`shapeLines`, Blink's
//! `AdjustInitialLetterInTextPosition`); down a column of a vertical
//! block with its text upright or mixed its baseline is in the middle
//! of the ink. On the paragraph's first line it is an atomic inline
//! that counts nothing toward the line's height (`Content.letter`);
//! once that line is placed it goes where its size and sink put it
//! (`place`, Blink's `PostPlaceInitialLetterBox`) - its baseline on
//! the `size`th line's, or in a vertical block the middle of those
//! lines, the lines moved down where it sinks fewer lines than it is
//! tall -, and the lines after wrap around its margin box as around a
//! float (`float.Context.addLetter`).

const std = @import("std");
const css = @import("sdk").css;
const utf8 = @import("sdk").utility.utf8;
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const flow = @import("flow.zig");
const line_mod = @import("line.zig");
const Box = box_mod.Box;
const Face = box_mod.Face;
const Layout = flow.Layout;
const Error = flow.Error;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// Whether `b` is an initial letter: the inline block the builder makes
/// of a `::first-letter` of `initial-letter` (`build.Builder.makeLetter`)
/// - none where the styles keep no `initial-letter`.
pub fn isLetter(l: *const Layout, b: *const Box) bool {
    return l.initial_letter and b.kind == .inline_block and b.pseudo == .first_letter;
}

/// The font the text of the initial letter `letter`, met in the lines of
/// `para`, is drawn in, sized the first time (Blink's `Compute
/// InitialLetterFont`): as large as makes its cap height the paragraph's
/// first line's font's and `size - 1` of that line's heights - as its
/// own font's caps scale -, a pixel smaller at a time from there while
/// its caps are taller.
pub fn size(l: *Layout, letter: *const Box, para: *const Box) Error!void {
    var child = letter.first;
    while (child) |t| : (child = t.next) {
        if (t.kind != .text) continue;
        const font: *css.Font = @constCast(t.style.font);
        if (font.size >= 0) continue;
        font.size = try sizeOf(l, letter.style, para);
    }
}

fn sizeOf(l: *Layout, style: *const css.Style, para: *const Box) Error!f32 {
    const own = style.font;
    const para_style = para.line orelse para.style;
    const para_face = try l.face(para_style.font);
    const line_height = toPx(line_mod.lineHeight(para_style, para_face));
    const para_cap = capRatio(l, para_style.font) * para_style.font.size;
    const ratio = capRatio(l, own);
    const letter_size = style.layout.initial_letter.size;
    const desired = line_height * (letter_size - 1) + para_cap;
    if (ratio <= 0 or desired <= 0) return own.size;
    // Its caps as Blink measures them, unrounded: in proportion to the
    // size (Skia's `fCapHeight`, the font's `OS/2` height scaled).
    var adjusted = desired / ratio;
    while (adjusted > 1) : (adjusted -= 1) {
        if (ratio * adjusted <= desired + 1.0e-4) return adjusted;
    }
    return own.size;
}

/// The cap heights of the fonts last asked about (`capRatio`), the
/// next to be put in at `next`; forgotten as the layout's faces are
/// (`flow.Layout.deinit`).
pub const Caps = struct {
    kept: [4]Cap = undefined,
    len: u8 = 0,
    next: u8 = 0,

    const Cap = struct { font: css.Font, ratio: f32 };

    /// Whether `a` and `b` open the same face but for their sizes.
    fn same(a: *const css.Font, b: *const css.Font) bool {
        return a.families == b.families and a.family_count == b.family_count and a.weight == b.weight and
            std.meta.eql(a.style, b.style) and a.width == b.width and a.variations == b.variations and
            a.variation_count == b.variation_count and a.optical_sizing == b.optical_sizing and
            a.synthesis_weight == b.synthesis_weight and a.synthesis_style == b.synthesis_style and a.script == b.script;
    }
};

/// A font's cap height for each pixel of its size: measured at a size
/// large enough that the 64th it is kept to is lost (`seam.Metrics.
/// cap_height`), once for the fonts that differ in their sizes alone.
/// 0 where the font does not open.
fn capRatio(l: *Layout, font: *const css.Font) f32 {
    const caps = &l.letter_caps;
    for (caps.kept[0..caps.len]) |*c| {
        if (Caps.same(&c.font, font)) return c.ratio;
    }
    const at: f32 = 1024;
    var trial = font.*;
    trial.size = at;
    var metrics: seam.Metrics = undefined;
    const handle = l.fonts.open(&trial, &metrics) orelse return 0;
    l.fonts.close(handle);
    const ratio = toPx(metrics.cap_height) / at;
    caps.kept[caps.next] = .{ .font = font.*, .ratio = ratio };
    caps.next = @intCast((caps.next + 1) % caps.kept.len);
    if (caps.len < caps.kept.len) caps.len += 1;
    return ratio;
}

fn toPx(v: i32) f32 {
    return @as(f32, @floatFromInt(v)) / seam.unit;
}

/// Where a text's ink lies, in 64ths, each side out to a whole pixel as
/// Skia's glyph bounds are: from the point it starts at to its ink's
/// left and right, and above and below its baseline.
pub const Ink = struct {
    left: i32 = 0,
    right: i32 = 0,
    above: i32 = 0,
    below: i32 = 0,
    found: bool = false,

    fn unite(a: *Ink, b: Ink) void {
        if (!b.found) return;
        if (!a.found) {
            a.* = b;
            return;
        }
        a.left = @min(a.left, b.left);
        a.right = @max(a.right, b.right);
        a.above = @max(a.above, b.above);
        a.below = @max(a.below, b.below);
    }

    pub fn width(i: Ink) i32 {
        return i.right - i.left;
    }
};

/// The ink of `text` in `face`, from `x` along: the union of its glyphs'
/// boxes, each glyph after the advances of those before it. None where
/// the seam measures no glyphs.
pub fn inkOf(l: *Layout, face: *const Face, text: []const u8, x: i32) Ink {
    var ink = Ink{};
    var pen = x;
    var at: usize = 0;
    while (at < text.len) {
        const ch = utf8.read(text[at..]);
        at += @max(ch.length, 1);
        const glyph = l.fonts.glyph(face.font, ch.char);
        const g = l.fonts.glyphBox(face.font, glyph) orelse continue;
        if (g.x_max > g.x_min and g.y_max > g.y_min) {
            ink.unite(.{
                .left = floorPx(pen +| g.x_min),
                .right = ceilPx(pen +| g.x_max),
                .above = ceilPx(g.y_max),
                .below = ceilPx(-g.y_min),
                .found = true,
            });
        }
        pen +|= g.advance;
    }
    return ink;
}

fn floorPx(v: i32) i32 {
    return @divFloor(v, seam.unit) * seam.unit;
}

fn ceilPx(v: i32) i32 {
    return -@divFloor(-v, seam.unit) * seam.unit;
}

/// Where an initial letter goes against the first line of its paragraph
/// (Blink's `ComputeInitialLetterBoxBlockOffset`): `offset` its border
/// box's top from the line's top, without its margin; `adjust` how far
/// the line and those after go down - where it sinks fewer lines than
/// it is tall -; `sink_end` where its room ends below the line's top
/// where it sinks more (0 else).
pub const Placed = struct {
    offset: i32 = 0,
    adjust: i32 = 0,
    sink_end: i32 = 0,
};

/// `letter`'s place by its size and sink, in a paragraph whose first
/// line's style is `para`, its font `para_face`; `column` where the
/// paragraph's text is set down columns, `flipped` where its lines are
/// turned over (`vertical-lr`).
pub fn place(l: *const Layout, letter: *const Box, para: *const css.Style, para_face: *const Face, column: bool, flipped: bool) Placed {
    _ = l;
    const il = letter.style.layout.initial_letter;
    const line_height = line_mod.lineHeight(para, para_face);
    var p = Placed{};
    const sink: f32 = @floatFromInt(il.sink);
    if (il.size < sink) {
        p.sink_end = line_height *| @as(i32, @intCast(il.sink));
    } else {
        p.adjust = truncate(@as(f32, @floatFromInt(line_height)) * (il.size - sink));
    }
    const block_size = letter.height;
    const tall = truncate(@as(f32, @floatFromInt(line_height)) * il.size);
    const sideways = para.text.writing_mode == .sideways_rl or para.text.writing_mode == .sideways_lr or letter.style.text.text_orientation == .sideways;
    if (!column or sideways) {
        const baseline = letter.first_baseline orelse block_size;
        const ascent = if (flipped) block_size - baseline else baseline;
        const m = para_face.metrics;
        const lead = line_height - (m.ascent + m.descent);
        const above = @divFloor(@divTrunc(lead, 2), seam.unit) * seam.unit;
        const descent = m.descent + (lead - above);
        p.offset = tall - ascent - descent;
    } else {
        p.offset = @divTrunc(tall - block_size, 2);
    }
    return p;
}

fn truncate(v: f32) i32 {
    if (!(v == v)) return 0;
    const c = std.math.clamp(v, -2.0e9, 2.0e9);
    return @intFromFloat(c);
}
