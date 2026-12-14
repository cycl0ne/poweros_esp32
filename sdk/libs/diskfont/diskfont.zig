// SPDX-License-Identifier: MIT
//! diskfont.library's types and constants, and the files a font is kept
//! in on a disk.
//!
//! A font family on a disk is a directory and a contents file beside it
//! in `FONTS:`: `FONTS:spleen.font` lists the sizes, and each size is a
//! file of its own, `FONTS:spleen/16`. A size file is a font image
//! (`graphics.fontimage`) byte for byte, so it is read with one Read and
//! drawn from where it lies. The contents file is `fontfile`.
//!
//! Since 1.4 a family with an outline is opened as the outline itself
//! (`OpenOutlineFont`): its font file read, for a program that draws
//! its glyphs at any size and angle with truetype.library's calls. A
//! program that needs this looks for revision 4 or later in the library
//! it opened. Since 1.13 a variable font is a family with an entry for
//! each style it has, and bold or italic asked of it is the font at
//! that place on its axes. Since 1.14 a contents file's entry names a
//! font of a collection, and the collection's families share the file.
//! Since 1.19 a face is asked for with the features and the language its
//! texts are shaped in and the palette its glyphs in colour are painted
//! in (`DFA_Features`, `DFA_Language`, `DFA_Palette`), and a font is
//! added from memory (`AddFontData`) - a page's `@font-face`, sent as
//! TrueType, OpenType, WOFF or WOFF2 - and opened in place of a family's
//! files (`DFA_FontData`). Since 1.20 a size made from an outline shapes
//! the text graphics.library sets upright in a column of vertical text
//! (`TEXTDIR_TOP_TO_BOTTOM`, graphics 0.65): with the font's forms for a
//! column, each glyph's advance down it. Since 1.23 a document's
//! mathematics has a generic family of its own (`GENERIC_MATH`). Since
//! 1.25 a face is drawn bolder than its outline where it is asked so
//! (`DFA_Embolden`): a bold the family has none of, made as a browser
//! makes one, its advances the face's own. Since 1.26 a face's fallbacks
//! are asked at the weight the text was asked at and made bold only
//! where CSS's `font-synthesis` lets them be (`DFA_FallbackWeight`,
//! `DFA_FallbackSynthesis`), as Chrome falls back.

const graphics = @import("../graphics/graphics.zig");
const truetype = @import("../truetype/truetype.zig");
const utility = @import("../utility/utility.zig");

/// The name to open it by.
pub const DISKFONTNAME = "diskfont.library";
/// The version a caller of this SDK asks for.
pub const DISKFONT_VERSION = 1;

/// The assign fonts are looked for in.
pub const FONTSNAME = "FONTS:";

// What AvailFonts looks at (its `flags`), and what it found (`type`).
/// Fonts in memory: on graphics' list.
pub const AFF_MEMORY: u32 = 0x0001;
/// Fonts on a disk: every contents file in FONTS:.
pub const AFF_DISK: u32 = 0x0002;
/// Memory fonts scaled from another size too; and on an entry, that it
/// is one.
pub const AFF_SCALED: u32 = 0x0004;
/// On an entry: an outline font on the disk, made at any height asked
/// for; its `y_size` is 0.
pub const AFF_SCALABLE: u32 = 0x0008;

/// What AvailFonts fills a buffer with: this, `count` `AvailFonts`
/// entries from `avail_entries_at`, and the names they point at.
pub const AvailFontsHeader = extern struct {
    count: u32 = 0,
};

/// One font AvailFonts found: where (`AFF_MEMORY`, `AFF_DISK`, with
/// `AFF_SCALED` for a memory font made by scaling) and what, as the
/// TextAttr that opens it.
pub const AvailFonts = extern struct {
    type: u32 = 0,
    attr: graphics.TextAttr,
};

/// Where the entries start after the header: aligned for the pointer in
/// each.
pub const avail_entries_at = (@sizeOf(AvailFontsHeader) + @alignOf(AvailFonts) - 1) & ~@as(usize, @alignOf(AvailFonts) - 1);

/// The entries of a buffer AvailFonts filled.
///
/// INPUTS:
/// - `header` - the start of the buffer.
pub fn availEntries(header: *const AvailFontsHeader) []const AvailFonts {
    const bytes: [*]const u8 = @ptrCast(header);
    const at: [*]const AvailFonts = @ptrCast(@alignCast(bytes + avail_entries_at));
    return at[0..header.count];
}

/// A family's outline, opened by `OpenOutlineFont` (since 1.4): the face
/// of the styles asked - or a variable font at the place of those
/// styles - its font file read and opened. The library's, shared by
/// everyone who opened it, until `CloseOutlineFont`.
pub const OutlineFont = extern struct {
    /// For truetype.library's calls: `GlyphIndex`, `GlyphSegments`,
    /// `FontMetrics` and the rest. Not to be closed by the caller.
    outline: *truetype.Outline,
    /// The styles the face is drawn in, `FSF_BOLD` and `FSF_ITALIC`: what
    /// was asked and the family has a face or an entry for. What it is not drawn in
    /// a program draws itself, if it will - leaning it for italic.
    style: graphics.FontStyle,
};

// --- choosing a face (since 1.16) ------------------------------------------------

/// The generic families `GenericFamily` names, as a document asks for
/// them: a serif, a sans-serif, a fixed-width font, a handwriting one,
/// a decorative one, one of mathematics.
pub const GENERIC_SERIF: u32 = 0;
pub const GENERIC_SANS: u32 = 1;
pub const GENERIC_MONO: u32 = 2;
pub const GENERIC_CURSIVE: u32 = 3;
pub const GENERIC_FANTASY: u32 = 4;
/// CSS's `math`: a font of mathematics, with the OpenType `MATH` table
/// a formula is laid out by - its constants, its glyphs' variants and
/// the parts a stretched one is built of. Since 1.23.
pub const GENERIC_MATH: u32 = 5;

/// The tags of `OpenOutlineFontTagList`, and of `OpenDiskFont` in
/// `TextAttr.tags` (since 1.17): the face asked for. A font
/// `OpenDiskFont` makes of a face is described by them as it is drawn
/// (`TextFont.tags`).
pub const DFA_Dummy = utility.TAG_USER + 0x61300;
/// How heavy, 1 to 1000: 400 regular, 700 bold. Default 400.
pub const DFA_Weight = DFA_Dummy + 1;
/// How wide, in tenths of a percent of the normal width: 1000 normal,
/// 750 condensed, 1250 expanded. Default 1000.
pub const DFA_Stretch = DFA_Dummy + 2;
/// Nonzero: an italic face. Default 0.
pub const DFA_Italic = DFA_Dummy + 3;
/// `[*]const truetype.AxisValue`: values on the axes of a variable font,
/// set after the weight and the width it was chosen by and the later of
/// two for one axis winning. An axis the font has not is passed over.
pub const DFA_Axes = DFA_Dummy + 4;
/// How many values `DFA_Axes` holds. Default 0.
pub const DFA_AxisCount = DFA_Dummy + 5;
/// The size, for `OpenDiskFont`: the em in 64ths of a pixel, in place of
/// `y_size`. An outline is rendered with its em that many pixels, its
/// ascender and its descender each rounded to whole pixels and the line
/// the two together, as a browser lays out text (truetype.library's
/// `TTSIZE_EM`); a family of bitmaps alone is opened at the em's whole
/// pixels in rows. 0: the size is `y_size`. Since 1.17.
pub const DFA_Em = DFA_Dummy + 6;
/// `[*]const truetypeshaping.Feature`: features switched on or off for
/// every text a size of the face shapes, besides the ones a text is
/// shaped with - `DFA_FeatureCount` of them, no ending entry needed. Of
/// two for one tag and the same characters the later counts, and past
/// 32 the rest are passed over. Read by `OpenDiskFont`; an outline is
/// shaped by its caller. Default none. Since 1.19.
pub const DFA_Features = DFA_Dummy + 7;
/// How many features `DFA_Features` holds. Default 0. Since 1.19.
pub const DFA_FeatureCount = DFA_Dummy + 8;
/// `[*:0]const u8`: the language a size of the face shapes its texts
/// in, as BCP 47 writes it - "de", "sr-Latn", "zh-Hant" -, for a font
/// that draws some of its glyphs otherwise in a language
/// (truetypeshaping's `languageOf`; its first 35 bytes are read). Read
/// by `OpenDiskFont`. Default none: the script's default language.
/// Since 1.19.
pub const DFA_Language = DFA_Dummy + 9;
/// u32: the palette of the font's `CPAL` table its glyphs in colour are
/// painted in (`GlyphPaints`): its number, from 0, or
/// `truetype.PALETTE_LIGHT` or `truetype.PALETTE_DARK`, as
/// truetype.library's `TTA_Palette` takes it. Default 0. Since 1.19.
pub const DFA_Palette = DFA_Dummy + 10;
/// `[*]const truetype.PaletteColour`: colours of the palette replaced,
/// `DFA_PaletteColourCount` of them, as truetype.library's
/// `TTA_PaletteColours` takes them; past 256 the rest are passed over.
/// Default none. Since 1.19.
pub const DFA_PaletteColours = DFA_Dummy + 11;
/// How many colours `DFA_PaletteColours` holds. Default 0. Since 1.19.
pub const DFA_PaletteColourCount = DFA_Dummy + 12;
/// `*FontData`: the font `AddFontData` added, opened in place of the
/// family's files - the name only names the font made of it. A face of
/// it is that font, moved on its axes to the weight and width asked;
/// one removed, or a handle the library does not have, opens nothing.
/// Default none. Since 1.19.
pub const DFA_FontData = DFA_Dummy + 13;
/// Nonzero: the face drawn bolder than its outline - a bold the family
/// has no face for, made as Chrome makes one (Skia's fake bold). As
/// each glyph is rendered its outline is grown outward on every side by
/// half the width of a pen that strokes it, mitred: a 24th of the em at
/// 9 pixels or less, a 32nd at 36 or more, and in between the share
/// between the two by the em - 0.375 pixels in all at 9 pixels, 0.62 at
/// 16, 1.25 at 40. Its advances, its line and every measure of it stay
/// the face's own, so a text takes the room it takes drawn plain; only
/// its ink is heavier. A face made so is described by it
/// (`TextFont.tags`), and is found again only by a request that asks for
/// it. Read by `OpenDiskFont`; an outline is drawn by its caller, and a
/// family of bitmaps or a font of pictures as it is. Its image says it
/// is bold (`FSF_BOLD`, since 1.26), so graphics draws no bold of its
/// own over it. Since 1.26 its fallbacks are asked at
/// `DFA_FallbackWeight` like any face's; in 1.25 they were asked as
/// bold (700), and made bolder where the one taken was lighter than
/// 600. Default 0. Since 1.25.
pub const DFA_Embolden = DFA_Dummy + 14;
/// (u32) The weight a face's fallbacks are asked at (CSS font-weight as asked, not the face's own): a fallback is drawn bolder where it is 600 or more and the face taken of the fallback family is lighter than 600. Described in TextFont.tags where it differs from DFA_Weight; found again only by a request that asks the same. Default: DFA_Weight's value. Since 1.26.
pub const DFA_FallbackWeight = DFA_Dummy + 15;
/// (u32) The styles (graphics FSF_BOLD, FSF_ITALIC) that may be made for a face's fallbacks: CSS font-synthesis. Default FSF_BOLD|FSF_ITALIC. Described where not the default. Since 1.26.
pub const DFA_FallbackSynthesis = DFA_Dummy + 16;

/// A font added from memory by `AddFontData` (since 1.19): the
/// library's, named by `DFA_FontData`, until `RemFontData`.
pub const FontData = opaque {};

/// The layout of a family's contents file.
pub const fontfile = @import("fontfile.zig");
