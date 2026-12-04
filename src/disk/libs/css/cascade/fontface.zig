// SPDX-License-Identifier: MIT
//! FontFace: a face a page's `@font-face` names.

const sdk = @import("sdk");
const css = sdk.css;
const style = @import("css");
const _base = @import("../css_base.zig");
const CSSBase = _base.CSSBase;

/// A face of the cascade's `@font-face` rules: the fonts a page brings,
/// for the program to fetch and to match the families of `css.Font`
/// against before the system's.
///
/// SYNOPSIS:
/// ```zig
/// fn FontFace(cb: *CSSBase, cascade: *css.Cascade, index: u32) ?*const css.FontFace
/// ```
///
/// SINCE: 1.12. LVO -140.
///
/// INPUTS:
/// - `cascade` - the cascade, with its sheets added.
/// - `index` - which face, from 0.
///
/// RESULT:
/// The `index`th face, in the order of the rules in the sheets as they
/// were added - a sheet's imports before its own rules -; null past the
/// last, and when there was not the memory to put the sheets in order.
///
/// BEHAVIOR:
/// The sheets are put in order here if they were not yet, and their
/// `@font-face` rules read as CSS Fonts 4 §4 reads them. A rule counts
/// where it holds: at the top of its sheet or in a group rule whose
/// condition holds for the cascade's screen - `@media`, `@supports`,
/// `@layer` (not `@container`, which nothing is laid out for here) - in
/// a sheet whose media hold. It is a face when it has a family and a
/// source: `src`'s entries are read each on its own, and one that is
/// none, or that asks a format or a technology the library does not
/// answer for (`@supports font-format()`, `font-tech()`: TrueType,
/// OpenType, collections, WOFF and WOFF2; OpenType's features,
/// variations, palettes and each kind of glyphs in colour), is left out.
/// The other descriptors are read when they are sound, as if they were
/// not written when not: ranges in order, the lower first; `auto` noted
/// in `css.FontFace.auto`, matched as the initial value;
/// `unicode-range`'s ranges as written. A face's `url()`s are read
/// against its sheet's address (`base`).
///
/// CONTEXT:
/// - Waits: no.
/// - Interrupts: no.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The face is the cascade's: it stays until the sheets are put in
/// order again - `AddSheet`, `AddSelector`, `ResetCascade` with a screen
/// of other media or quirks - or the cascade is disposed of.
///
/// NOTES:
/// It runs on the cascade's own stack, through exec's `StackRun`. CSS
/// Fonts 4 §5.1 picks among the faces of a family the nearest in width,
/// style and weight, in that order, and of two as near the later. The
/// faces a family's text takes are those whose `unicode-range` holds its
/// characters; one is fetched only when such a text is drawn.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `StyleElement`, `css.FontFace`, diskfont.library's `AddFontData`
///
/// EXAMPLES:
/// ```zig
/// var index: u32 = 0;
/// while (cb.FontFace(cascade, index)) |face| : (index += 1) {
///     const family = std.mem.span(face.family);
///     for (face.sources[0..face.source_count]) |source| {
///         if (source.kind == .url) fetchFont(family, face.base, source.text);
///     }
/// }
/// ```
pub fn FontFace(cb: *CSSBase, cascade: *css.Cascade, index: u32) ?*const css.FontFace {
    return _base.onCascadeStack(cb, cascade, fontFace, .{ _base.cascadeOf(cascade), index });
}

fn fontFace(c: *style.cascade.Cascade, index: u32) ?*const css.FontFace {
    return c.fontFace(index) catch null;
}
