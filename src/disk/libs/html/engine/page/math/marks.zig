// SPDX-License-Identifier: MIT
//! What a MathML box draws besides its text and its CSS boxes' own paint
//! (since 1.53): a fraction's bar, a radical's overbar, an operator drawn
//! stretched - glyphs a font has for no character, a size variant or the
//! parts of an assembly, chosen by its MATH table. The layout
//! (`layout.zig` and its kin) leaves these on the box; the paint
//! (`paint.zig`) draws them, each in the box's `color`.
//!
//! Places are in 64ths of a pixel (`seam.unit`), physical - x to the
//! right, y down -, relative to the box's border box, as the rest of what
//! layout leaves on a box is.

const css = @import("sdk").css;

/// A glyph of a font by its number, with its origin - the left end of
/// its baseline - relative to the box's border box.
pub const Glyph = struct {
    id: u32,
    x: i32,
    y: i32,
};

pub const Mark = union(enum) {
    /// A filled rectangle: a fraction's bar, a radical's overbar.
    rule: struct { x: i32, y: i32, width: i32, height: i32 },
    /// Glyphs of the first available font of `font` - the font the MATH
    /// table was read from - each by its number, at `size` pixels to the
    /// em: an operator stretched, a radical's sign.
    glyphs: struct { font: *const css.Font, size: f32, glyphs: []const Glyph },
};
