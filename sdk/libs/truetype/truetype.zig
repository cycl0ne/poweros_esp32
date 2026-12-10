// SPDX-License-Identifier: MIT
//! truetype.library's types and constants.
//!
//! truetype.library reads a TrueType font file and renders any size of it
//! into a font image (`graphics.fontimage`): each glyph's outline scaled
//! to the height asked, and its coverage of every pixel measured, in four
//! bits - or, of a font whose glyphs are pictures, each picture scaled to
//! it. The image is then a font like any other - diskfont.library puts
//! it on graphics' list and frees it when nobody holds it.
//!
//! Since 1.2 a font is read for drawing at any size and angle as well:
//! a character's glyph (`GlyphIndex`), its outline as lines and curves
//! in the font's units (`GlyphSegments`) - verbs and points as
//! vector.library's `AddSegments` takes them - its measures
//! (`GlyphMetrics`), the font's (`FontMetrics`), and how much two glyphs
//! are moved together (`Kerning`). SVG's text is drawn so. A program that
//! needs these looks for revision 2 or later in the library it opened.
//!
//! Since 1.4 a file may be a collection of fonts, and `OpenOutline`'s
//! tags say which one is meant; a character map of any format is read,
//! and the variation sequences beside it (`GlyphVariant`); a font says
//! what it is called (`FontName`); and any of its tables is handed out
//! as the file has it (`FontTable`), which is what
//! truetypeshaping.library reads the layout tables through. A font may
//! be without outlines and still maps, measures and names.
//!
//! Since 1.5 one glyph is rendered by its number (`RenderGlyph`), the
//! way a font image's glyphs are: what a text shaped into glyphs is drawn
//! with, since a glyph a font's lookups put in has no character to be
//! found by.
//!
//! Since 1.6 a font's outlines may be of cubic curves, in a `CFF ` table,
//! one font or many under one set of glyphs: such a file starts 'OTTO'.
//! It renders, maps and measures as any other, and `GlyphSegments` gives
//! its curves as `SEG_CUBIC`. Its hints are passed over.
//!
//! Since 1.7 a font without outlines whose glyphs are pictures is
//! rendered from them: pictures of coverage (`EBLC` and `EBDT`) into an
//! image of coverage, colour pictures (`CBLC` and `CBDT`, PNG files) into
//! one of colour (`rgba32`), which is what an emoji font is. Of a font's
//! sizes of pictures the nearest above the line's is taken and scaled to
//! it. A font of colour pictures is opened with compression.library.
//!
//! Since 1.8 a variable font - one file that draws a range of faces
//! along its axes, a weight from light to black - is opened at a place
//! on them (`TTA_Axes`) and reads as a font of that face: its glyphs'
//! outlines, their advances and the font's measures are that
//! instance's. `FontAxes` says which axes a font has, `FontInstance`
//! the places its designer named ("Semibold"), `FontCoordinates` where
//! an outline is as shaping tables count it, and `GlyphAdvance` one
//! glyph's advance. One outline is one instance; a second face of the
//! same file is a second outline over the same bytes. Since 1.9 a
//! variable font of cubic curves (a `CFF2` table) is read the same way.
//!
//! Since 1.10 a size is rendered with three heights on whole rows: the
//! baseline, the x height and the cap height, so that a line of text
//! stands on one row and its small and capital letters end on one. The
//! columns and the advances are as the outline has them. `TTA_Plain`
//! opens an outline that is rendered scaled and no more.
//!
//! Since 1.11 `VariationDelta` answers what an item of a store of
//! deltas adds at an outline's place: the number a layout table's
//! kerning or anchor is varied by, read from the bytes `FontTable`
//! hands out, by the rule the library varies its own advances and
//! measures by.
//!
//! Since 1.17 a glyph's measures down a column of text are read
//! (`GlyphVerticalMetrics`), and a glyph drawn in colour is handed out
//! as the font draws it, for a program to draw: the steps of its colour
//! layers (`GlyphPaints`, from `COLR` and `CPAL`), its largest picture
//! (`GlyphPicture`, from `sbix` or `CBDT`), or the SVG document that
//! draws it (`GlyphDocument`, from `SVG `).
//!
//! Since 1.19 an outline is opened in a palette of its `CPAL` table
//! other than the first (`TTA_Palette`) - by its number, or the first
//! the font says is for a light or a dark ground - with colours of it
//! replaced (`TTA_PaletteColours`), as CSS's `font-palette` and
//! `@font-palette-values` ask: `GlyphPaints` paints in it.
//!
//! Open it with OpenLibrary(TRUETYPENAME, 1); its functions are in
//! sdk/interface/truetype.zig.

const graphics = @import("../graphics/graphics.zig");
const utility = @import("../utility/utility.zig");
const vector = @import("../vector/vector.zig");

/// The name to open it by.
pub const TRUETYPENAME = "truetype.library";
/// The version a caller of this SDK asks for.
pub const TRUETYPE_VERSION = 1;

/// A font file opened for rendering: its tables found and checked. What
/// it holds is the library's; the file's bytes stay the caller's, and must
/// last until `CloseOutline`.
pub const Outline = opaque {};

/// Codes `first` to `last`, both in: a part of what `RenderFontImage`
/// renders. Since 1.3.
pub const CodeRange = extern struct {
    first: u32,
    last: u32,
};

// --- glyphs as outlines (since 1.2) ---------------------------------------------

/// A glyph's measures, in the font's units, y up from the baseline.
pub const GlyphMetrics = extern struct {
    /// How far the glyph moves the point along the line.
    advance: i32 = 0,
    /// From the point to the left of the glyph's box.
    left_bearing: i32 = 0,
    /// The box of its outline; all 0 for a glyph of none, a space.
    x_min: i32 = 0,
    y_min: i32 = 0,
    x_max: i32 = 0,
    y_max: i32 = 0,
};

/// A glyph's measures in a column of text, standing upright (since
/// 1.17), in the font's units, y up from the baseline: the glyph is drawn
/// with its point (`origin_x`, `origin_y`) on the point of the column,
/// and moves it `advance` down.
pub const VerticalMetrics = extern struct {
    /// How far the glyph moves the point down the column.
    advance: i32 = 0,
    /// Where the glyph's vertical origin is: the middle of its
    /// horizontal advance, and the height of the top of its place in
    /// the column.
    origin_x: i32 = 0,
    origin_y: i32 = 0,
};

/// A font's measures, in its units, y up from the baseline. A measure
/// the file does not give is 0.
pub const FontMetrics = extern struct {
    /// The units of an em: the font drawn n pixels tall scales them by n
    /// over this.
    units_per_em: u32 = 0,
    glyph_count: u32 = 0,
    /// Above the baseline, below it (negative), and the gap between one
    /// line's descender and the next's ascender.
    ascender: i32 = 0,
    descender: i32 = 0,
    line_gap: i32 = 0,
    /// How tall a lower-case x is, and a capital.
    x_height: i32 = 0,
    cap_height: i32 = 0,
    /// The top of an underline (negative below the baseline), and how
    /// thick it is.
    underline_position: i32 = 0,
    underline_thickness: i32 = 0,
    /// The bottom of a line struck through, and how thick it is.
    strikeout_position: i32 = 0,
    strikeout_thickness: i32 = 0,
    /// How far below the baseline a subscript is set, and above it a
    /// superscript, both positive (since 1.17).
    subscript_offset: i32 = 0,
    superscript_offset: i32 = 0,
    /// The most verbs and points `GlyphSegments` gives for any glyph of
    /// the font: arrays this long hold every one. A font of cubic curves
    /// does not say how large its glyphs are: these hold one of 1024
    /// points in 128 contours, and a larger glyph answers
    /// `TRUETYPEERR_ROOM` with what it needs.
    most_verbs: u32 = 0,
    most_points: u32 = 0,
    /// The styles the file says it is drawn in, as `styleOf`.
    style: graphics.FontStyle = graphics.FS_NORMAL,
    /// How heavy the font is drawn, 1 to 1000 - 400 regular, 700 bold -
    /// and how wide, in tenths of a percent of its normal width, 1000
    /// normal: its `wght` and `wdth` where the outline was opened, or
    /// what `OS/2` says of a font without the axis; 400 and 1000 where
    /// neither says (since 1.17).
    weight: u16 = 400,
    stretch: u16 = 1000,
};

/// A glyph's outline, as `GlyphSegments` gives it: in the caller's
/// arrays, and how much of them it took.
pub const Segments = extern struct {
    /// The verbs, a byte each: vector.library's `SEG_MOVE`, `SEG_LINE`,
    /// `SEG_QUAD` and `SEG_CLOSE`, and since 1.6 `SEG_CUBIC` from a font
    /// of cubic curves.
    verbs: [*]u8,
    /// Their points, in the font's units, y up from the glyph's origin
    /// on the baseline.
    points: [*]vector.Point,
    /// How many each array holds.
    verb_room: u32,
    point_room: u32,
    /// How many the glyph took - or, when they did not fit, needs.
    verb_count: u32 = 0,
    point_count: u32 = 0,
};

/// What `GlyphSegments` and `RenderGlyph` answer.
pub const TRUETYPE_OK: i32 = 0;
/// The caller's room is too short: the counts say how long it must be.
pub const TRUETYPEERR_ROOM: i32 = -1;
/// No glyph of that number, its data is damaged, or - rendered - the
/// font has neither outlines nor pictures.
pub const TRUETYPEERR_GLYPH: i32 = -2;
/// There was not the memory to read it.
pub const TRUETYPEERR_NOMEM: i32 = -3;
/// A line of no rows, or of more than 4096. Since 1.5.
pub const TRUETYPEERR_ROWS: i32 = -4;

/// Or'd into the `rows` of `RenderFontImage` and `RenderGlyph`: the rest
/// is the em in 64ths of a pixel, not the line. The glyphs are scaled so
/// that an em is that many pixels, the ascender and the descender are
/// each rounded to whole pixels - as Chrome rounds them, the half up -
/// and the line is the two together, which must come to 1 to 4096 rows.
/// So a page's 16 pixels are 16, where a line of whole rows from
/// ascender to descender would make the em of a font 1.2 em tall 15.8.
/// Since 1.18.
pub const TTSIZE_EM: u32 = 0x8000_0000;

// --- a glyph by its number (since 1.5) ------------------------------------------

/// A glyph rendered for a line of some height, as `RenderGlyph` gives
/// it: its pixels in the caller's bytes, and its box and advance.
pub const GlyphImage = extern struct {
    /// Where the pixels go: the rows of the box one after another, each
    /// `glyph.pitch` bytes.
    pixels: [*]u8,
    /// How many bytes `pixels` holds.
    room: u32,
    /// How many the glyph took - or, when they did not fit, needs:
    /// `glyph.pitch` times `glyph.rows`. None for a glyph with no ink.
    size: u32 = 0,
    /// What a pixel is: `alpha4`, four bits of coverage, two pixels a
    /// byte, the left one high; or, of a font of colour pictures,
    /// `rgba32`, a byte each of red, green, blue and coverage.
    kind: graphics.fontimage.Kind = .alpha4,
    /// The box, from the point and from the top of the line, and the
    /// advance, in pixels. `data` is 0: where the pixels are kept is the
    /// caller's to say.
    glyph: graphics.fontimage.Glyph = .{},
};

// --- which font, its names and its tables (since 1.4) ---------------------------

/// `OpenOutline`'s tags start here.
pub const TTA_Dummy = utility.TAG_USER + 0x61200;
/// (u32) Which font of a collection, counted from 0: `fontCount` says how
/// many there are. A file of one font has font 0 only. Default 0.
pub const TTA_FontIndex = TTA_Dummy + 1;
/// ([*]const AxisValue) Where on a variable font's axes the outline is
/// opened: `TTA_AxisCount` values, each an axis by its tag and a value
/// in the axis' own units. An axis not named is at its default; a value
/// outside an axis' range is cut to it; a tag the font has no axis of
/// is passed over, and of two values for one axis the first counts.
/// Default: every axis at its default. Since 1.8.
pub const TTA_Axes = TTA_Dummy + 2;
/// (u32) How many values `TTA_Axes` points at. Default 0. Since 1.8.
pub const TTA_AxisCount = TTA_Dummy + 3;
/// (bool) The outline is rendered as it is drawn: no height of the font
/// is fitted to the rows, and the baseline lies where the ascender's
/// share of the line falls, between two rows as a rule. For a caller
/// that holds the pixels against the outline itself. Default false.
/// Since 1.10.
pub const TTA_Plain = TTA_Dummy + 4;
/// (u32) The palette of the font's `CPAL` table `GlyphPaints` paints in:
/// its number, from 0, or `PALETTE_LIGHT` or `PALETTE_DARK` - the first
/// the font marks for a light or a dark ground. A number the font has
/// no palette of, and a kind it marks none for, is palette 0. Default 0.
/// Since 1.19.
pub const TTA_Palette = TTA_Dummy + 5;
/// ([*]const PaletteColour) Colours of the palette replaced:
/// `TTA_PaletteColourCount` of them, each an entry of the palette by its
/// number and the colour it is instead; of two for one entry the later
/// counts, and one for an entry the palette has not is passed over. The
/// colours are copied: the array is the caller's again once
/// `OpenOutline` returns. Since 1.19.
pub const TTA_PaletteColours = TTA_Dummy + 6;
/// (u32) How many colours `TTA_PaletteColours` points at. Default 0.
/// Since 1.19.
pub const TTA_PaletteColourCount = TTA_Dummy + 7;

/// `TTA_Palette`: the first palette the font marks as for a light
/// ground, or for a dark one (`CPAL` version 1's palette types).
pub const PALETTE_LIGHT: u32 = 0x1_0000;
pub const PALETTE_DARK: u32 = 0x1_0001;

/// An entry of a palette and the colour it is instead
/// (`TTA_PaletteColours`). Since 1.19.
pub const PaletteColour = extern struct {
    /// The entry's number in the palette, from 0.
    index: u32,
    /// The colour, 0xRRGGBBAA.
    rgba: u32,
};

/// A place on one axis of a variable font: the axis by its tag
/// (`tableTag("wght")`) and a value in the axis' own units - a weight of
/// 650, a width of 87.5 percent. What `TTA_Axes` points at and
/// `FontInstance` fills. Since 1.8.
pub const AxisValue = extern struct {
    tag: u32,
    value: f32,
};

/// One axis of a variable font, as `FontAxes` gives it. Since 1.8.
pub const Axis = extern struct {
    /// The axis' four letters: `wght`, `wdth`, `opsz`, `ital`, `slnt`,
    /// or a font's own in capitals.
    tag: u32,
    /// The range of its values, and the one a font opened without
    /// `TTA_Axes` is at.
    minimum: f32,
    default: f32,
    maximum: f32,
    /// Where this outline was opened on it.
    value: f32,
    /// The axis' name ("Weight"), as the number `FontName` takes.
    name: u32,
    /// The font asks that the axis is not offered to a user.
    hidden: bool,
};

/// Which of a font's names `FontName` answers: the numbers of the `name`
/// table, of which these are the ones most asked for. Any other number
/// of the table is answered as well.
pub const TTNAME_COPYRIGHT: u32 = 0;
/// The family, as a font requester lists it: "Liberation Sans".
pub const TTNAME_FAMILY: u32 = 1;
/// The style within the family: "Bold Italic".
pub const TTNAME_STYLE: u32 = 2;
/// A name no other font has.
pub const TTNAME_UNIQUE: u32 = 3;
/// Family and style in one: "Liberation Sans Bold Italic".
pub const TTNAME_FULL: u32 = 4;
/// The version, as text: "Version 2.1.5".
pub const TTNAME_VERSION: u32 = 5;
/// The name a PostScript printer knows it by.
pub const TTNAME_POSTSCRIPT: u32 = 6;
/// What the font may be used for, and where that is written in full.
pub const TTNAME_LICENCE: u32 = 13;
pub const TTNAME_LICENCE_URL: u32 = 14;
/// The family and style of a family of more than four styles, where
/// they differ from `TTNAME_FAMILY` and `TTNAME_STYLE`.
pub const TTNAME_TYPO_FAMILY: u32 = 16;
pub const TTNAME_TYPO_STYLE: u32 = 17;

// --- glyphs in colour (since 1.17) ---------------------------------------------

/// `PaintStep.kind`: what one step of drawing a glyph of colour layers
/// (`GlyphPaints`) does. The steps are drawn in their order, in the
/// font's units, y up, through every transform pushed before them and
/// not yet popped - the one pushed last applied first.
///
/// A transform pushed: `matrix`, until its pop.
pub const STEP_PUSH_TRANSFORM: u32 = 1;
pub const STEP_POP_TRANSFORM: u32 = 2;
/// What is drawn until the pop cut to the outline of `glyph`.
pub const STEP_PUSH_CLIP_GLYPH: u32 = 3;
/// What is drawn until the pop cut to the box `x0`, `y0` (its lower left
/// corner) to `x1`, `y1` (its upper right).
pub const STEP_PUSH_CLIP_BOX: u32 = 4;
pub const STEP_POP_CLIP: u32 = 5;
/// Everything inside the clips pushed painted with the step's brush.
pub const STEP_FILL: u32 = 6;
/// The outline of `glyph` filled with the step's brush, the brush
/// placed through `matrix` on top of the transforms pushed.
pub const STEP_FILL_GLYPH: u32 = 7;
/// What is drawn until the pop drawn apart, on a layer of its own, and
/// then put down on what is under it in the way `mode` says.
pub const STEP_PUSH_LAYER: u32 = 8;
pub const STEP_POP_LAYER: u32 = 9;
/// One of a gradient's stops, which follow its step in their order:
/// `offset` along it, and its colour.
pub const STEP_STOP: u32 = 10;

/// `PaintStep.brush`: one colour; a linear gradient from (`x0`, `y0`) to
/// (`x1`, `y1`); a radial one from the circle at (`x0`, `y0`) of radius
/// `r0` to the one at (`x1`, `y1`) of `r1`; a sweep around (`x0`, `y0`)
/// from `start_angle` to `end_angle`, in degrees from the x axis towards
/// the y axis - counter-clockwise, y being up - of which the angles of
/// 0 to 360 are drawn. A gradient's stops are from 0 to 1 along it, in
/// their order.
pub const BRUSH_SOLID: u32 = 0;
pub const BRUSH_LINEAR: u32 = 1;
pub const BRUSH_RADIAL: u32 = 2;
pub const BRUSH_SWEEP: u32 = 3;

/// `PaintStep.extend`: past a gradient's ends its end colours go on; it
/// starts again; it comes back the other way.
pub const EXTEND_PAD: u32 = 0;
pub const EXTEND_REPEAT: u32 = 1;
pub const EXTEND_REFLECT: u32 = 2;

/// `PaintStep.mode`: how a layer goes down on what is under it - one of
/// Porter and Duff's ways of putting two together, the two added
/// (`COMPOSE_PLUS`), or a blend of CSS's.
pub const COMPOSE_CLEAR: u32 = 0;
pub const COMPOSE_SOURCE: u32 = 1;
pub const COMPOSE_DESTINATION: u32 = 2;
pub const COMPOSE_SOURCE_OVER: u32 = 3;
pub const COMPOSE_DESTINATION_OVER: u32 = 4;
pub const COMPOSE_SOURCE_IN: u32 = 5;
pub const COMPOSE_DESTINATION_IN: u32 = 6;
pub const COMPOSE_SOURCE_OUT: u32 = 7;
pub const COMPOSE_DESTINATION_OUT: u32 = 8;
pub const COMPOSE_SOURCE_ATOP: u32 = 9;
pub const COMPOSE_DESTINATION_ATOP: u32 = 10;
pub const COMPOSE_XOR: u32 = 11;
pub const COMPOSE_PLUS: u32 = 12;
pub const COMPOSE_SCREEN: u32 = 13;
pub const COMPOSE_OVERLAY: u32 = 14;
pub const COMPOSE_DARKEN: u32 = 15;
pub const COMPOSE_LIGHTEN: u32 = 16;
pub const COMPOSE_COLOUR_DODGE: u32 = 17;
pub const COMPOSE_COLOUR_BURN: u32 = 18;
pub const COMPOSE_HARD_LIGHT: u32 = 19;
pub const COMPOSE_SOFT_LIGHT: u32 = 20;
pub const COMPOSE_DIFFERENCE: u32 = 21;
pub const COMPOSE_EXCLUSION: u32 = 22;
pub const COMPOSE_MULTIPLY: u32 = 23;
pub const COMPOSE_HUE: u32 = 24;
pub const COMPOSE_SATURATION: u32 = 25;
pub const COMPOSE_COLOUR: u32 = 26;
pub const COMPOSE_LUMINOSITY: u32 = 27;

/// `PaintStep.flags`: the colour is the one the text is drawn in, its
/// alpha times `alpha`; `red`, `green` and `blue` are 0.
pub const STEPF_FOREGROUND: u32 = 1;

/// One step of drawing a glyph of colour layers (`GlyphPaints`). What a
/// step does not use is as it is here.
pub const PaintStep = extern struct {
    /// `STEP_*`.
    kind: u32 = 0,
    /// `STEP_PUSH_CLIP_GLYPH`, `STEP_FILL_GLYPH`: the glyph whose outline
    /// it is, by its number.
    glyph: u32 = 0,
    /// `STEP_PUSH_LAYER`: `COMPOSE_*`.
    mode: u32 = COMPOSE_SOURCE_OVER,
    /// `STEP_FILL`, `STEP_FILL_GLYPH`: `BRUSH_*`; a gradient's `EXTEND_*`,
    /// and how many `STEP_STOP` steps follow it.
    brush: u32 = BRUSH_SOLID,
    extend: u32 = EXTEND_PAD,
    stop_count: u32 = 0,
    /// `STEPF_*`.
    flags: u32 = 0,
    /// A solid brush's colour, and a stop's: red, green, blue and alpha,
    /// 0 to 1, not premultiplied.
    red: f32 = 0,
    green: f32 = 0,
    blue: f32 = 0,
    alpha: f32 = 1,
    /// A stop's place along its gradient.
    offset: f32 = 0,
    /// `STEP_PUSH_TRANSFORM`'s transform, `STEP_FILL_GLYPH`'s brush's.
    matrix: vector.Matrix = .{},
    /// A box's corners, a gradient's points, circles or centre, in the
    /// font's units (`BRUSH_*`, `STEP_PUSH_CLIP_BOX`).
    x0: f32 = 0,
    y0: f32 = 0,
    r0: f32 = 0,
    x1: f32 = 0,
    y1: f32 = 0,
    r1: f32 = 0,
    start_angle: f32 = 0,
    end_angle: f32 = 0,
};

/// `Picture.flags`: `y` is where the picture's bottom edge goes, not its
/// top.
pub const PICTUREF_BOTTOM: u32 = 1;

/// A glyph's picture in colour (`GlyphPicture`): a file within the
/// font's bytes, and where the picture goes.
pub const Picture = extern struct {
    /// The file: a PNG file, or one of the kind `kind` names.
    bytes: ?[*]const u8 = null,
    size: u32 = 0,
    /// Its kind, as `tableTag` makes it: "png ", or of a font's `sbix`
    /// table "jpg " or "tiff".
    kind: u32 = 0,
    /// Its width and height in pixels, as a PNG file's header says them;
    /// 0 for a file of another kind.
    width: u32 = 0,
    height: u32 = 0,
    /// The font's units a pixel of it covers, across and down: an em
    /// over the pixels of an em it was drawn at.
    pixel_x: f32 = 0,
    pixel_y: f32 = 0,
    /// Where it goes from the glyph's point, in the font's units, y up:
    /// its left edge, and its top edge - or, with `PICTUREF_BOTTOM`, its
    /// bottom.
    x: f32 = 0,
    y: f32 = 0,
    /// `PICTUREF_*`.
    flags: u32 = 0,
};

/// The SVG document a glyph is drawn by (`GlyphDocument`): its text
/// within the font's bytes, as the font has it - plain, or packed with
/// gzip - and the glyphs it draws.
pub const Document = extern struct {
    bytes: ?[*]const u8 = null,
    size: u32 = 0,
    /// The glyphs it is for, `first` to `last`. A document for one glyph
    /// is that glyph whole; one for more draws each as its element whose
    /// `id` is "glyph" and the glyph's number, "glyph12".
    first: u32 = 0,
    last: u32 = 0,
};

/// A table's four-letter tag as `FontTable` takes it: the first letter
/// highest.
///
/// INPUTS:
/// - `name` - the four letters, as the font's directory has them: "GSUB",
///   "OS/2", "cvt ".
pub fn tableTag(name: *const [4]u8) u32 {
    return @as(u32, name[0]) << 24 | @as(u32, name[1]) << 16 | @as(u32, name[2]) << 8 | name[3];
}

/// An item of a store of deltas as `VariationDelta` takes it. Since 1.11.
///
/// INPUTS:
/// - `outer` - the number of the store's data the item is in.
/// - `inner` - the number of its row there.
pub fn variationItem(outer: u16, inner: u16) u32 {
    return @as(u32, outer) << 16 | inner;
}

/// The four bytes at `at` as a number, the first highest; 0 where `bytes`
/// end before them.
fn long(bytes: []const u8, at: usize) u32 {
    if (at > bytes.len or bytes.len - at < 4) return 0;
    return @as(u32, bytes[at]) << 24 | @as(u32, bytes[at + 1]) << 16 | @as(u32, bytes[at + 2]) << 8 | bytes[at + 3];
}

/// Whether `bytes` start as a font file of one font: version 1.0 or
/// 'true', or 'OTTO', which a font of cubic curves starts with.
///
/// INPUTS:
/// - `bytes` - the file's first four bytes at least.
pub fn isTrueType(bytes: []const u8) bool {
    if (bytes.len < 4) return false;
    const tag = long(bytes, 0);
    return tag == 0x0001_0000 or tag == 0x7472_7565 or tag == 0x4F54_544F;
}

/// How many fonts a file holds: 1 for a TrueType file, what its header
/// says for a collection ('ttcf'), 0 for anything else. Since 1.4.
///
/// A collection's fonts are counted whatever their outlines are;
/// `OpenOutline` says whether one of them is read.
///
/// INPUTS:
/// - `bytes` - the file's first twelve bytes at least.
pub fn fontCount(bytes: []const u8) u32 {
    if (isTrueType(bytes)) return 1;
    if (bytes.len < 12 or long(bytes, 0) != tableTag("ttcf")) return 0;
    return long(bytes, 8);
}

/// Where in a file the table directory of its font `index` starts: 0 for
/// the one font of a TrueType file, what the header says for a font of a
/// collection. Null when the file holds no font of that number, the
/// place is outside the file, or what is there is no TrueType font.
/// Since 1.4.
///
/// A table's place, as a directory gives it, counts from the start of
/// the file in a collection too.
///
/// INPUTS:
/// - `bytes` - the file, whole.
/// - `index` - which font, from 0.
pub fn fontDirectory(bytes: []const u8, index: u32) ?u32 {
    if (isTrueType(bytes)) return if (index == 0 and bytes.len >= 12) 0 else null;
    if (index >= fontCount(bytes)) return null;
    const entry = 12 + @as(usize, index) * 4;
    if (entry > bytes.len or bytes.len - entry < 4) return null;
    const directory = long(bytes, entry);
    if (directory > bytes.len or bytes.len - directory < 12) return null;
    if (!isTrueType(bytes[directory..])) return null;
    return directory;
}

/// The styles `head`'s style bits say a font is drawn in: `FSF_BOLD` for
/// bit 0, `FSF_ITALIC` for bit 1. Since 1.4.
///
/// INPUTS:
/// - `bits` - the table's `macStyle`.
pub fn styleOfBits(bits: u32) graphics.FontStyle {
    var style: graphics.FontStyle = graphics.FS_NORMAL;
    if (bits & 1 != 0) style |= graphics.FSF_BOLD;
    if (bits & 2 != 0) style |= graphics.FSF_ITALIC;
    return style;
}

/// The styles a TrueType file says it is drawn in: `FSF_BOLD` and
/// `FSF_ITALIC`, from the style bits of its `head` table - a bold face of
/// a family says it is bold. None when the file has no `head` table, or
/// `bytes` end before it, and none for a collection: each of its fonts
/// says its own (`styleOfFont`).
///
/// INPUTS:
/// - `bytes` - the file from its start, through its `head` table at least.
pub fn styleOf(bytes: []const u8) graphics.FontStyle {
    if (!isTrueType(bytes)) return graphics.FS_NORMAL;
    return styleOfFont(bytes, 0);
}

/// The styles one font of a file says it is drawn in, as `styleOf`
/// answers them for a file of one font. None when the file holds no
/// font of that number.
///
/// INPUTS:
/// - `bytes` - the file from its start, through that font's `head` table
///   at least.
/// - `index` - which font, from 0: 0 for a file of one font, any of a
///   collection's.
pub fn styleOfFont(bytes: []const u8, index: u32) graphics.FontStyle {
    const directory: usize = fontDirectory(bytes, index) orelse return graphics.FS_NORMAL;
    const tables = @as(usize, bytes[directory + 4]) << 8 | bytes[directory + 5];
    for (0..tables) |i| {
        const record = directory + 12 + 16 * i;
        if (record + 16 > bytes.len) break;
        if (bytes[record] != 'h' or bytes[record + 1] != 'e' or bytes[record + 2] != 'a' or bytes[record + 3] != 'd') continue;
        const head = @as(usize, bytes[record + 8]) << 24 | @as(usize, bytes[record + 9]) << 16 |
            @as(usize, bytes[record + 10]) << 8 | bytes[record + 11];
        // macStyle, at 44 into the table: bit 0 bold, bit 1 italic.
        if (head > bytes.len or bytes.len - head < 46) break;
        return styleOfBits(bytes[head + 45]);
    }
    return graphics.FS_NORMAL;
}
