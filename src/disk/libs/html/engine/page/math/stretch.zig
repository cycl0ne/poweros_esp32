// SPDX-License-Identifier: MIT
//! A glyph drawn at a size (since 1.53): an operator stretched, a
//! radical's sign, a large operator in a display - the first of its
//! size variants as large as asked, else an assembly of its parts, as
//! Chrome shapes one (Blink's `StretchyOperatorShaper`, MathML Core's
//! 3.3.1): its variants tried from the glyph itself up, each measured
//! by its ink along the axis; then, where the font has an assembly for
//! it, the fewest repetitions of its extenders that reach the size, the
//! parts overlapping by the same amount - as much as their connectors
//! let them and the size asks, not less than `MinConnectorOverlap`.
//! Without either - a font of no MATH table -, the largest variant
//! tried, the glyph itself.
//!
//! What is worked out is kept in pixels as floating point, as Blink
//! works it out, and made 64ths where it is put down.

const std = @import("std");
const css = @import("sdk").css;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const box_mod = @import("../box.zig");
const marks = @import("marks.zig");
const font = @import("font.zig");

const Layout = flow.Layout;
const Face = box_mod.Face;

/// The most glyphs an assembly is made of (Blink's
/// `HarfBuzzRunGlyphData::kMaxGlyphs`): repetitions past it are not
/// made.
pub const most_glyphs = 1 << 15;

/// A glyph's ink, in pixels, y down from its origin on the baseline:
/// the box of its outline as Chrome measures it (`BoundsForGlyph`).
pub const Ink = struct {
    x: f64 = 0,
    y: f64 = 0,
    width: f64 = 0,
    height: f64 = 0,

    pub fn bottom(i: Ink) f64 {
        return i.y + i.height;
    }
    pub fn right(i: Ink) f64 {
        return i.x + i.width;
    }
};

/// A glyph's advance and ink, in pixels.
pub const Measured = struct {
    advance: f64 = 0,
    ink: Ink = .{},
};

/// `glyph` of `face` measured; nothing for a glyph the seam cannot tell.
/// Its box is the font's rounded out to whole pixels, as Skia bounds a
/// glyph Chrome measures (`BoundsForGlyph`): STIX Two Math's `(`'s
/// fourth variant, 9.008 pixels deep at 16, is 10.
pub fn measure(l: *Layout, face: *const Face, glyph: u32) Measured {
    const b = l.fonts.glyphBox(face.font, glyph) orelse return .{};
    if (b.x_max <= b.x_min or b.y_max <= b.y_min) return .{ .advance = px(b.advance) };
    const x0 = @floor(px(b.x_min));
    const x1 = @ceil(px(b.x_max));
    const top = @floor(-px(b.y_max));
    const bottom_ = @ceil(-px(b.y_min));
    return .{ .advance = px(b.advance), .ink = .{ .x = x0, .y = top, .width = x1 - x0, .height = bottom_ - top } };
}

/// A glyph drawn at a size: its glyphs with their origins from the point
/// it is drawn from - on its baseline at the left -, in 64ths, x right
/// and y down; how far it reaches (Blink's `StretchyOperatorShaper::
/// Metrics`, in pixels: its advance - an assembly's the width of its
/// ink -, its ink above and below the baseline - an assembly up and
/// down all above it, as MathML Core has it -, its italic correction).
pub const Shaped = struct {
    glyphs: []const marks.Glyph = &.{},
    advance: f64 = 0,
    ascent: f64 = 0,
    descent: f64 = 0,
    italic_correction: f64 = 0,
    /// The glyph is not the character's own: a larger variant, or an
    /// assembly.
    changed: bool = false,
};

/// The glyph of `char` in `face` drawn as large as `target` pixels along
/// its axis - up and down where `vertical`, else across - or larger, its
/// glyphs in the layout's pool; null where the face has no glyph for it.
/// Where `rtl`, of the glyph Chrome reads the character as from right
/// to left (`font.glyphFor`): `(` stretched as `)` is, its variants and
/// its parts, laid the same way.
pub fn shape(l: *Layout, face: *const Face, char: u21, vertical: bool, target: f64, rtl: bool) flow.Error!?Shaped {
    const base = font.glyphFor(l, face, char, rtl);
    if (base == 0) return null;
    const m = font.Math.of(l, face);
    var shaped: Shaped = .{};
    var chosen: u32 = base;
    var tried_base = false;
    // The glyph itself, then its variants.
    const variants: ?font.Variants = if (m) |*math| math.variants(base, vertical) else null;
    const count = if (variants) |v| v.len() else 0;
    var i: usize = 0;
    while (i <= count) : (i += 1) {
        const glyph = if (i == 0) base else variants.?.glyph(i - 1);
        if (i == 0) tried_base = true;
        const g = measure(l, face, glyph);
        chosen = glyph;
        shaped.advance = g.advance;
        shaped.ascent = -g.ink.y;
        shaped.descent = g.ink.bottom();
        shaped.italic_correction = if (m) |*math| px(math.italicCorrection(glyph) orelse 0) else 0;
        const size = if (vertical) g.ink.height else g.ink.width;
        if (size >= target) return try single(l, shaped, chosen, base);
    }
    // An assembly, where the font has one to reach the size.
    if (m) |*math| {
        if (math.assembly(base, vertical)) |a| {
            if (try assemble(l, face, math, a, vertical, target)) |made| return made;
        }
    }
    return try single(l, shaped, chosen, base);
}

fn single(l: *Layout, shaped: Shaped, glyph: u32, base: u32) flow.Error!Shaped {
    var s = shaped;
    const one = l.pool.alloc(marks.Glyph, 1) orelse return error.OutOfMemory;
    one[0] = .{ .id = glyph, .x = 0, .y = 0 };
    s.glyphs = one;
    s.changed = glyph != base;
    return s;
}

fn px(v: i32) f64 {
    return @as(f64, @floatFromInt(v)) / seam.unit;
}

/// The assembly `a` of `math` made to reach `target`; null where its
/// parts make none MathML Core takes (no extender, connectors that
/// cannot overlap as much as the font asks, extenders of no length).
fn assemble(l: *Layout, face: *const Face, math: *const font.Math, a: font.Assembly, vertical: bool, target: f64) flow.Error!?Shaped {
    const min_overlap = math.minConnectorOverlap();
    var max_overlap = std.math.floatMax(f64);
    var non_extender_sum: f64 = 0;
    var extender_sum: f64 = 0;
    var non_extenders: usize = 0;
    var extenders: usize = 0;
    var parts: [font.most_parts]font.Part = undefined;
    for (0..a.count) |i| {
        const part = a.part(i);
        parts[i] = part;
        if (part.extender) {
            extenders += 1;
            extender_sum += part.full_advance;
        } else {
            non_extenders += 1;
            non_extender_sum += part.full_advance;
        }
        if (part.extender or i != 0) max_overlap = @min(max_overlap, part.start_connector);
        if (part.extender or i != a.count - 1) max_overlap = @min(max_overlap, part.end_connector);
    }
    const extender_non_overlapping = extender_sum - min_overlap * @as(f64, @floatFromInt(extenders));
    if (extenders == 0 or max_overlap < min_overlap or extender_non_overlapping <= 0) return null;
    // The fewest repetitions that reach the size.
    const wanted = @ceil((target - non_extender_sum + min_overlap * (@as(f64, @floatFromInt(non_extenders)) - 1)) / extender_non_overlapping);
    var repetitions: usize = if (wanted > 0) @intFromFloat(@min(wanted, @as(f64, most_glyphs))) else 0;
    repetitions = @min(repetitions, (most_glyphs - non_extenders) / extenders);
    const glyph_count = non_extenders + repetitions * extenders;
    // As much overlap as the size lets them have, and the connectors.
    var overlap = max_overlap;
    if (glyph_count > 1) {
        const theoretical = (non_extender_sum + @as(f64, @floatFromInt(repetitions)) * extender_sum - target) / (@as(f64, @floatFromInt(glyph_count)) - 1);
        overlap = @max(min_overlap, @min(overlap, theoretical));
    }
    const stretch_size = non_extender_sum + @as(f64, @floatFromInt(repetitions)) * extender_sum - overlap * (@as(f64, @floatFromInt(glyph_count)) - 1);
    if (glyph_count == 0) return null;

    const glyphs = l.pool.alloc(marks.Glyph, glyph_count) orelse return error.OutOfMemory;
    // Laid along the axis: across from the left; up and down from the top,
    // the parts - listed from the bottom up - the other way round, each
    // part's ink top where the ones above it end (Blink's
    // `CreateForStretchyMathOperator`).
    // Each glyph's part first, kept in its `x` till its place is known.
    var placed: usize = 0;
    for (parts[0..a.count], 0..) |part, k| {
        const times: usize = if (part.extender) repetitions else 1;
        for (0..times) |_| {
            const index = if (vertical) glyph_count - 1 - placed else placed;
            glyphs[index] = .{ .id = part.glyph, .x = @intCast(k), .y = 0 };
            placed += 1;
        }
    }
    // The places, glyph by glyph in the order they are laid, and the
    // ink of them all.
    var along: f64 = 0;
    var ink: ?[4]f64 = null;
    for (glyphs, 0..) |*glyph, index| {
        const part = parts[@intCast(glyph.x)];
        const g = measure(l, face, glyph.id);
        const x: f64 = if (vertical) 0 else along;
        const y: f64 = if (vertical) along - stretch_size - g.ink.y else 0;
        glyph.x = seam.fromPx(@floatCast(x));
        glyph.y = seam.fromPx(@floatCast(y));
        along += if (index == glyphs.len - 1) part.full_advance else part.full_advance - overlap;
        if (g.ink.width <= 0 or g.ink.height <= 0) continue;
        const r = [4]f64{ x + g.ink.x, y + g.ink.y, x + g.ink.right(), y + g.ink.bottom() };
        ink = if (ink) |u| .{ @min(u[0], r[0]), @min(u[1], r[1]), @max(u[2], r[2]), @max(u[3], r[3]) } else r;
    }
    const u = ink orelse [4]f64{ 0, 0, 0, 0 };
    var shaped = Shaped{ .glyphs = glyphs, .italic_correction = px(a.italic_correction), .changed = true, .advance = u[2] - u[0] };
    if (vertical) {
        // Up and down, all of it above the baseline, as MathML Core has
        // it.
        shaped.ascent = u[3] - u[1];
        shaped.descent = 0;
    } else {
        shaped.ascent = -u[1];
        shaped.descent = u[3];
    }
    return shaped;
}

/// The widest the glyph of `char` is drawn stretched up and down: of the
/// glyph itself, its variants and its parts, the largest advance
/// (Blink's `GetMinMaxSizesForVerticalStretchyOperator`), in 64ths - an
/// operator's width as Chrome lays it out, whatever it is stretched to;
/// 0 where `face` has no glyph for it. Where `rtl`, of the glyph read
/// from right to left (`font.glyphFor`).
pub fn widestVertical(l: *Layout, face: *const Face, char: u21, rtl: bool) i32 {
    const base = font.glyphFor(l, face, char, rtl);
    if (base == 0) return 0;
    var widest = widthOf(l, face, base);
    const m = font.Math.of(l, face) orelse return widest;
    const v = m.variants(base, true);
    for (0..v.len()) |i| widest = @max(widest, widthOf(l, face, v.glyph(i)));
    if (m.assembly(base, true)) |a| {
        for (0..a.count) |i| widest = @max(widest, widthOf(l, face, a.part(i).glyph));
    }
    return widest;
}

/// A glyph's advance in 64ths, the fraction below a 64th dropped.
fn widthOf(l: *Layout, face: *const Face, glyph: u32) i32 {
    const b = l.fonts.glyphBox(face.font, glyph) orelse return 0;
    return b.advance;
}

/// A radical's sign drawn (`msqrt`, `mroot`), in 64ths: its glyphs with
/// their origins from the point it is drawn from - on its baseline at
/// the left -, x right and y down; its advance, its ascent and descent
/// (Blink's `surd_metrics` taken as `LayoutUnit`s, the fraction below a
/// 64th dropped), the font its glyphs are of.
pub const Radical = struct {
    glyphs: []const marks.Glyph,
    advance: i32,
    ascent: i32,
    descent: i32,
    font: *const css.Font,
};

/// The sign of a radical (U+221A) of `box`'s font drawn at least `target`
/// 64ths tall (Blink's `MathRadicalLayoutAlgorithm`); null where the font
/// has no glyph for it (`HasBaseGlyphForRadical`): Chrome draws none
/// then. In a box of `direction: rtl`, the glyph the font's `rtlm` puts
/// for it, where it has one (`font.glyphFor`).
pub fn radical(l: *Layout, box: *const box_mod.Box, target: i32) flow.Error!?Radical {
    const face = try l.face(box.style.font);
    const s = try shape(l, face, 0x221A, true, px(target), box.style.text.direction == .rtl) orelse return null;
    return .{
        .glyphs = s.glyphs,
        .advance = seam.fromPx(@floatCast(s.advance)),
        .ascent = seam.fromPx(@floatCast(s.ascent)),
        .descent = seam.fromPx(@floatCast(s.descent)),
        .font = box.style.font,
    };
}

/// How wide a radical's sign is laid out, whatever it is stretched to:
/// `widestVertical` of U+221A in `box`'s font, 0 where it has none.
pub fn radicalWidth(l: *Layout, box: *const box_mod.Box) i32 {
    const face = l.face(box.style.font) catch return 0;
    return widestVertical(l, face, 0x221A, box.style.text.direction == .rtl);
}
