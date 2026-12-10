// SPDX-License-Identifier: MIT
//! An operator laid out (`<mo>`, since 1.53), as Chrome lays one out
//! (Blink's `MathOperatorLayoutAlgorithm`, MathML Core's 3.2.4.3): an
//! operator of one character its font has a glyph for, `stretchy` - or
//! `largeop` in a display (`math-style: normal`) -, is drawn as a glyph
//! of its own size rather than as its text: stretched to the size its
//! row or its script asks (`Target`), held between its `minsize` and
//! `maxsize`, symmetric about the math axis where it is `symmetric`; a
//! large operator at least `DisplayOperatorMinHeight` tall. Every other
//! operator stays the text the layout laid out. In a formula read from
//! right to left (`direction: rtl`) its glyph is the one Chrome reads
//! the character as so (`font.glyphFor`): `(` drawn as `)`, `√` as the
//! font's `rtlm` has it.
//!
//! An operator so drawn keeps its text in its lines - what a page's
//! marks, its search and its hit tests read - but its glyphs are the
//! marks it draws (`Box.marks`, `paint.zig`), its text not painted. Its
//! box is as wide as Chrome makes it - as its widest variant or part
//! where it stretches up and down, as its glyph unstretched across -,
//! as tall as its glyphs' ink, moved down so that it is centred on what
//! it stretched to; the glyphs centred across it.

const std = @import("std");
const css = @import("sdk").css;
const seam = @import("../seam.zig");
const flow = @import("../flow.zig");
const box_mod = @import("../box.zig");
const marks = @import("marks.zig");
const font = @import("font.zig");
const operators = @import("operators.zig");
const stretch_mod = @import("stretch.zig");

const Layout = flow.Layout;
const Box = box_mod.Box;
const top = box_mod.top;
const right = box_mod.right;
const bottom = box_mod.bottom;
const left = box_mod.left;

/// What an operator is stretched to: nothing (no row or script asked a
/// size of it), a height above and below its baseline - where it
/// stretches up and down -, or a width.
pub const Target = union(enum) {
    none,
    block: struct { ascent: i32, descent: i32 },
    inline_size: i32,
};

/// An operator as laid out, in 64ths: its border box's width, how far
/// it reaches above its baseline and below it from its border box's top
/// and bottom, its italic correction (a large operator's, where a
/// script after it goes), and whether it is drawn as glyphs of its own
/// (`stretched`) rather than as its text.
pub const Operator = struct {
    width: i32,
    ascent: i32,
    descent: i32,
    italic_correction: i32 = 0,
    stretched: bool = false,
};

/// The operator `mo` - an `<mo>`'s box the layout laid out as a token,
/// its text in its lines, of the properties `props` - drawn at the size
/// `target` asks; `display` where its `math-style` is `normal`. Its
/// size and baseline set, and its marks, where it is drawn as glyphs;
/// as it was laid out otherwise.
pub fn stretch(l: *Layout, mo: *Box, props: operators.Properties, target: Target, display: bool) flow.Error!Operator {
    const as_text = asLaidOut(mo);
    const char = props.char orelse return as_text;
    if (!(props.stretchy or (props.largeop and display))) return as_text;
    const face = try l.face(mo.style.font);
    if (l.fonts.glyph(face.font, char) == 0) return as_text;
    const c = try font.constantsOf(l, mo.style.font);
    const axis = c.axis_height;
    const vertical = props.vertical;

    // The size it is drawn at, in 64ths, and what it is centred on.
    var size: i32 = 0;
    var want_ascent: i32 = 0;
    var want_descent: i32 = 0;
    if (props.stretchy) {
        if (!vertical) {
            if (target == .inline_size) size = target.inline_size;
        } else if (target == .block) {
            want_ascent = target.block.ascent;
            want_descent = target.block.descent;
            if (props.symmetric) {
                const half = @max(want_ascent -| axis, want_descent +| axis);
                want_ascent = half +| axis;
                want_descent = half -| axis;
            }
            size = want_ascent +| want_descent;
            // Held between its least and greatest size: its glyph's
            // height unstretched by default, no most.
            const unstretched = unstretchedHeight(l, face, char);
            const least = @max(0, props.minsize.of(unstretched, unstretched));
            const most = @max(props.maxsize.of(unstretched, std.math.maxInt(i32)), least);
            if (size <= 0) {
                want_ascent = @divTrunc(least, 2) +| axis;
                want_descent = least -| want_ascent;
            } else if (size < least) {
                want_ascent = mulDiv(@max(0, want_ascent -| axis), least, size) +| axis;
                want_descent = least -| want_ascent;
            } else if (most < size) {
                want_ascent = mulDiv(@max(0, want_ascent -| axis), most, size) +| axis;
                want_descent = most -| want_ascent;
            }
            size = want_ascent +| want_descent;
        }
    } else {
        size = c.display_operator_min_height;
    }

    const rtl = mo.style.text.direction == .rtl;
    const shaped = try stretch_mod.shape(l, face, char, vertical, px(size), rtl) orelse return as_text;
    const op_ascent = floor64(shaped.ascent);
    const op_descent = floor64(shaped.descent);
    const op_width = seam.fromPx(@floatCast(shaped.advance));

    // Its width as Chrome lays it out (its min-max sizes): its widest
    // variant or part up and down; across, its glyph unstretched; a large
    // operator's at its least display size.
    const content_width = preferredWidth(l, mo, props, display);
    const sides_x = mo.border[left] +| mo.padding[left] +| mo.border[right] +| mo.padding[right];
    const sides_top = mo.border[top] +| mo.padding[top];
    const sides_bottom = mo.border[bottom] +| mo.padding[bottom];

    var ascent = sides_top +| op_ascent;
    var descent = op_descent +| sides_bottom;
    // Moved down so that its middle is the middle of what it stretched
    // to; a large symmetric operator centred on the axis.
    var delta: i32 = 0;
    if (vertical and props.stretchy) {
        delta = @divTrunc((op_ascent -| op_descent) -| (want_ascent -| want_descent), 2);
    } else if (props.largeop and props.symmetric) {
        delta = @divTrunc((op_ascent -| op_descent) -| 2 *| axis, 2);
    }
    ascent = onPage(ascent -| delta);
    descent = onPage(descent +| delta);

    mo.width = onPage(content_width +| sides_x);
    mo.height = onPage(ascent +| descent);
    mo.first_baseline = ascent;
    mo.last_baseline = ascent;

    // Its glyphs, centred across its content box (Chrome's
    // `MathMLPainter::PaintOperator`), from their baseline.
    const room = mo.width -| sides_x;
    const shift = @divTrunc(room -| op_width, 2);
    const x0 = if (rtl)
        mo.width -| op_width +| mo.border[left] +| mo.padding[left] -| shift
    else
        mo.border[left] +| mo.padding[left] +| shift;
    const y0 = sides_top +| op_ascent;
    const placed = l.pool.alloc(marks.Glyph, shaped.glyphs.len) orelse return error.OutOfMemory;
    for (shaped.glyphs, placed) |g, *p| p.* = .{ .id = g.id, .x = onPage(x0 +| g.x), .y = onPage(y0 +| g.y) };
    const list = l.pool.alloc(marks.Mark, 1) orelse return error.OutOfMemory;
    list[0] = .{ .glyphs = .{ .font = mo.style.font, .size = mo.style.font.size, .glyphs = placed } };
    mo.marks = list;

    return .{
        .width = mo.width,
        .ascent = ascent,
        .descent = descent,
        .italic_correction = seam.fromPx(@floatCast(shaped.italic_correction)),
        .stretched = true,
    };
}

/// Whether `mo` - an `<mo>`'s box of the properties `props` - is laid out
/// as an operator drawn at a size of its own (Blink's
/// `IsOperatorWithSpecialShaping`): its text one character its font has
/// a glyph for, `stretchy`, or `largeop` where its `math-style` is
/// `normal`. Every other one is a token of text.
pub fn shapes(l: *Layout, mo: *const Box, props: operators.Properties) bool {
    const char = props.char orelse return false;
    if (!(props.stretchy or (props.largeop and mo.style.text.math_style == .normal))) return false;
    const face = l.face(mo.style.font) catch return false;
    return l.fonts.glyph(face.font, char) != 0;
}

/// How wide Chrome makes an operator that `shapes`, its content box
/// alone, in 64ths (Blink's `MathOperatorLayoutAlgorithm::
/// ComputeMinMaxSizes`): stretching across, its glyph's advance
/// unstretched; up and down, the widest of its glyph, its variants and
/// its assembly's parts; a large operator, the advance of the variant as
/// tall as `DisplayOperatorMinHeight` (`display` - its `math-style`
/// `normal` - asked, or not). 0 for one that has no glyph.
pub fn preferredWidth(l: *Layout, mo: *const Box, props: operators.Properties, display: bool) i32 {
    _ = display;
    const char = props.char orelse return 0;
    const face = l.face(mo.style.font) catch return 0;
    const rtl = mo.style.text.direction == .rtl;
    if (props.stretchy and props.vertical) return stretch_mod.widestVertical(l, face, char, rtl);
    if (props.stretchy) return widthAt(l, face, char, false, 0, rtl);
    const c = font.constantsOf(l, mo.style.font) catch return 0;
    return widthAt(l, face, char, true, c.display_operator_min_height, rtl);
}

/// An operator left as its text: its box as the layout made it.
fn asLaidOut(mo: *const Box) Operator {
    const baseline = mo.first_baseline orelse mo.height;
    return .{ .width = mo.width, .ascent = baseline, .descent = mo.height - baseline };
}

/// The height of the ink of `char`'s glyph, unstretched, in 64ths: its
/// own glyph whatever the direction, as Blink takes it
/// (`GlyphForCharacter`).
fn unstretchedHeight(l: *Layout, face: *const box_mod.Face, char: u21) i32 {
    const glyph = l.fonts.glyph(face.font, char);
    const m = stretch_mod.measure(l, face, glyph);
    return seam.fromPx(@floatCast(m.ink.height));
}

/// The advance of `char`'s glyph drawn `size` 64ths tall or wide, read
/// from right to left where `rtl`.
fn widthAt(l: *Layout, face: *const box_mod.Face, char: u21, vertical: bool, size: i32, rtl: bool) i32 {
    const shaped = (stretch_mod.shape(l, face, char, vertical, px(size), rtl) catch return 0) orelse return 0;
    return seam.fromPx(@floatCast(shaped.advance));
}

fn px(v: i32) f64 {
    return @as(f64, @floatFromInt(v)) / seam.unit;
}

/// Pixels as 64ths, rounded down (Blink's `LayoutUnit::FromFloatFloor`),
/// as far as a CSS length reaches either way (`seam.fromPx`).
fn floor64(v: f64) i32 {
    const scaled = @floor(v * seam.unit);
    if (!(scaled == scaled)) return 0;
    const most: f64 = std.math.maxInt(i32) / 2;
    return @intFromFloat(std.math.clamp(scaled, -most, most));
}

/// A size or a place as far as a CSS length reaches either way, as the
/// layout leaves one (`layout.zig`'s `onPage`).
fn onPage(v: i32) i32 {
    const most: i32 = std.math.maxInt(i32) / 2;
    return std.math.clamp(v, -most, most);
}

/// `a` times `b` over `c` (Blink's `LayoutUnit::MulDiv`), saturated as
/// a `LayoutUnit` is.
fn mulDiv(a: i32, b: i32, c: i32) i32 {
    if (c == 0) return 0;
    const v = @divTrunc(@as(i64, a) * b, c);
    return @intCast(std.math.clamp(v, std.math.minInt(i32), std.math.maxInt(i32)));
}
