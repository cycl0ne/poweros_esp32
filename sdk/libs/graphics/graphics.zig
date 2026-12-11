// SPDX-License-Identifier: MIT
//! graphics.library's types and constants.
//!
//! graphics.library is the layer that draws. What it draws into is
//! rtg.library's: a board's display memory, handed out as `RtgBitMap`s and
//! put on the glass with RefreshRect. rtg holds no drawing of its own -
//! a board offers what its engine can do and answers
//! RTGERR_NOT_SUPPORTED for the rest - and this is the layer that knows
//! how, in software, when the board does not.
//!
//! A caller never touches rtg.library to draw on the display. It opens
//! graphics.library and asks for a **RastPort**, which is a surface to
//! draw into and the state to draw with; with no tags it gets one on the
//! display. graphics.library opens rtg itself and finds the display on
//! first use.
//!
//! The RastPort is opaque. Its size and its fields are the library's, so
//! that it can grow for as long as the system does, and everything about
//! it is read and written through the `RPTAG_` tags - the same tags that
//! configure one at birth.
//!
//! Open it with OpenLibrary(GRAPHICSNAME, 0); its functions are in
//! sdk/interface/graphics.zig.

const TAG_USER = @import("../utility/tagitem.zig").TAG_USER;
const Surface = @import("../rtg/bitmaps.zig").Surface;
const RtgBitMap = @import("../rtg/bitmaps.zig").RtgBitMap;
const TagItem = @import("../utility/tagitem.zig").TagItem;
const GraphicsBase = @import("../../interface/graphics.zig").GraphicsBase;
const Node = @import("../exec/nodes.zig").Node;
const Hook = @import("../utility/hooks.zig").Hook;

/// A font's glyphs and measures as one block, the form every font takes.
pub const fontimage = @import("fontimage.zig");

/// The name to open it by.
pub const GRAPHICSNAME = "graphics.library";
/// The version a caller of this SDK asks for.
pub const GRAPHICS_VERSION = 0;

/// A rectangle, half-open: `max_x` is one past the last pixel, so the
/// width is `max_x - min_x` and an empty rectangle is one whose max is not
/// past its min. Half-open because every operation done to a rectangle
/// here - intersect, subtract, clip, point-in - is arithmetic on its
/// edges, and edges that meet are the ones that make those come out right
/// with no `+ 1` anywhere. The `- 1` belongs inside a span loop and never
/// in a rectangle.
pub const Rect = extern struct {
    min_x: i32 = 0,
    min_y: i32 = 0,
    /// One past the last pixel.
    max_x: i32 = 0,
    /// One past the last row.
    max_y: i32 = 0,

    pub inline fn width(r: Rect) i32 {
        return r.max_x - r.min_x;
    }

    pub inline fn height(r: Rect) i32 {
        return r.max_y - r.min_y;
    }

    /// Nothing is inside it, so nothing is drawn for it.
    pub inline fn isEmpty(r: Rect) bool {
        return r.max_x <= r.min_x or r.max_y <= r.min_y;
    }

    /// What the two have in common, which may be empty.
    pub inline fn intersect(a: Rect, b: Rect) Rect {
        return .{
            .min_x = @max(a.min_x, b.min_x),
            .min_y = @max(a.min_y, b.min_y),
            .max_x = @min(a.max_x, b.max_x),
            .max_y = @min(a.max_y, b.max_y),
        };
    }

    /// The smallest rectangle holding both. An empty one is not a point at
    /// the origin, so it is left out rather than dragging the answer to
    /// (0,0).
    pub inline fn unionWith(a: Rect, b: Rect) Rect {
        if (a.isEmpty()) return b;
        if (b.isEmpty()) return a;
        return .{
            .min_x = @min(a.min_x, b.min_x),
            .min_y = @min(a.min_y, b.min_y),
            .max_x = @max(a.max_x, b.max_x),
            .max_y = @max(a.max_y, b.max_y),
        };
    }

    /// The same rectangle somewhere else.
    pub inline fn offset(r: Rect, dx: i32, dy: i32) Rect {
        return .{
            .min_x = r.min_x + dx,
            .min_y = r.min_y + dy,
            .max_x = r.max_x + dx,
            .max_y = r.max_y + dy,
        };
    }

    /// Whether the point is inside. Half-open, so the right and bottom
    /// edges are outside.
    pub inline fn contains(r: Rect, x: i32, y: i32) bool {
        return x >= r.min_x and y >= r.min_y and x < r.max_x and y < r.max_y;
    }
};

/// Where `TilePixelArray` (0.60) puts the copies of a picture: one
/// copy's corner, the size of every copy, and how far it is from one
/// copy to the next across and down - in 64ths of a pixel and the
/// RastPort's coordinates, as a page lays a background out. Each copy's
/// edges are rounded to the nearest pixel, a half up, so copies that
/// meet leave no pixel between them and cover none twice.
pub const Tiling = extern struct {
    /// One copy's left edge; the others lie whole steps either side of
    /// it.
    x: i32 = 0,
    /// Its top edge.
    y: i32 = 0,
    /// How wide every copy is; more than 0.
    width: i32 = 0,
    /// How tall every copy is; more than 0.
    height: i32 = 0,
    /// From one copy's left edge to the next one's. 0 or less: that copy
    /// alone across. Less than `width` is `width`: copies never overlap.
    step_x: i32 = 0,
    /// From one copy's top edge to the next one's, the same way.
    step_y: i32 = 0,
};

/// One place a drawing call may put pixels, and where those pixels go.
///
/// A RastPort that has a list of these draws each part of what it is asked
/// for into that part's own surface. With no list it has one target - its
/// own surface, at its own coordinates - which is what a plain RastPort on
/// a bitmap or on the display is.
///
/// This is the one structure graphics.library shares with whatever manages
/// windows: that code builds the list, this library walks it. It is not
/// opaque for the same reason `Surface` is not - a thing crossing between
/// two libraries has to be readable on both sides.
pub const ClipTarget = extern struct {
    /// What may be written, **in the RastPort's own coordinates**.
    rect: Rect = .{},
    /// Where those pixels actually go.
    surface: *Surface,
    /// The board's buffer, when that is what this is: the drawing engine
    /// and the hand-on after a write are its. Null for plain memory.
    bitmap: ?*RtgBitMap = null,
    /// Added to a coordinate in the RastPort's space to reach the surface.
    /// For a window drawn on the display this is where the window's
    /// top-left sits on it, which is what lets the window draw at (0,0)
    /// and mean its own corner.
    dx: i32 = 0,
    dy: i32 = 0,
    /// The next place, or null.
    ///
    /// **The list is in order of `min_y`, then `min_x`.** A blit that moves
    /// a rectangle over the surface it is already on walks away from where
    /// it is going, so that it reads before it writes; it can only get that
    /// right if the pieces arrive in the order the pixels lie in. Whatever
    /// builds the list keeps it so.
    next: ?*ClipTarget = null,
};

// --- what went wrong -------------------------------------------------------
//
// The error lives in the RastPort, read with RPTAG_LastError. A RastPort
// belongs to whoever is drawing with it, so two tasks drawing at once have
// two of them and neither can overwrite the other's answer - which is why
// there is no one-word "last error" for the whole library to race over.
//
// The two calls that make something have no RastPort to put it in, so they
// take a pointer to write it through instead: RPTAG_ErrorPtr and
// BMTAG_ErrorPtr.
//
// Every call sets it, and a call that worked sets GERR_OK - so what is read
// belongs to the call just made and never to one five calls ago. GetRPAttrs
// is the exception: it does not set it, or reading the error would clear it.

/// Nothing went wrong.
pub const GERR_OK: i32 = 0;
/// There was not enough memory.
pub const GERR_NO_MEMORY: i32 = -1;
/// Nothing named a buffer and this machine has no display to fall back on.
pub const GERR_NO_DISPLAY: i32 = -2;
/// The surface's format is one no pen can be packed for, or a blit was
/// asked to cross two formats, which is a conversion and not a blit.
pub const GERR_BAD_FORMAT: i32 = -3;
/// A width or a height was 0.
pub const GERR_BAD_SIZE: i32 = -4;
/// The RastPort has no font, so there was nothing to draw the text with.
/// `OpenFont` does not put a font on a RastPort - `RPTAG_Font` does - and
/// forgetting the second is the easiest mistake to make here.
pub const GERR_NO_FONT: i32 = -5;
/// The furthest code there is, for a caller checking a range.
pub const GERR_LAST: i32 = GERR_NO_FONT;

/// A font: a name on graphics' font list and the image that is its
/// glyphs.
///
/// Whoever builds a font - diskfont loading one, a scaler, an outline
/// engine - puts one of these in a record of its own, points `image` at
/// the glyphs, names it through `node.name`, names in `fallback` the font
/// that has the characters this one lacks, in `render` the hook that
/// makes a glyph the image does not hold and in `shape` the hook that
/// says which glyphs a text is drawn with, and hands it to `AddFont`.
/// The record, the name, the image and the hooks stay the builder's:
/// graphics only holds the font on its list, counts who has it open and
/// keeps the glyphs the hook made and the texts last laid out in it,
/// and the builder frees what is its own once `RemFont` has taken the
/// font off.
///
/// What a caller drawing with a font wants to know about it - how tall it
/// is and where its baseline sits - is read from the RastPort it is set
/// on, with `RPTAG_FontHeight` and the rest.
pub const TextFont = extern struct {
    /// On the font list by this; `name` is the font's name, which
    /// `OpenFont` matches. `type` is `.font`.
    node: Node = .{ .type = .font },
    /// The glyphs and measures: a block `fontimage.check` passes.
    image: *const fontimage.FontImage,
    /// How many have it open. graphics counts it under the font list's
    /// lock; to a builder it is to be read, not written.
    open_count: u32 = 0,
    /// Where it came from: `FPF_ROMFONT` or `FPF_DISKFONT`.
    flags: FontFlags = 0,
    pad: [3]u8 = .{ 0, 0, 0 },
    /// The font a character is looked for in that this one has no glyph
    /// for, and that font's `fallback` after it: a chain of at most
    /// `FONT_FALLBACKS` fonts, without a ring. A glyph found there is
    /// drawn on this font's line, the two baselines together, and what
    /// reaches past the line is cut. The builder sets it before `AddFont`
    /// and never again, and keeps every font of the chain - on the list,
    /// if it was added: its kept glyphs are freed as it is taken off -
    /// for as long as this one is on the list or open. Null for a font
    /// with none. In a text that is shaped an emoji goes to the first
    /// font of the chain that draws it in the form it asks for - in its
    /// own colours as a picture, in the pen as text - before the order
    /// counts (since graphics.library 0.44).
    fallback: ?*const TextFont = null,
    /// The hook that makes a glyph the image does not hold, called with
    /// the font as its object and a `GlyphRequest` as its message, and
    /// answering one of `GLYPH_OK`, `GLYPH_NONE`, `GLYPH_ROOM` and
    /// `GLYPH_LATER`. graphics calls it on the task that draws, the first
    /// time a glyph is wanted, holding the lock of the font's kept
    /// glyphs: it may not wait for a file, a lock that a drawing task
    /// could hold, or anything else, and it draws no text. The builder
    /// sets it before `AddFont` and never again. Null for a font that is
    /// its image and nothing more. Since graphics.library 0.41.
    render: ?*Hook = null,
    /// The hook that shapes a text for this font: which glyphs it is
    /// drawn with and where each one goes - a pair moved together, a
    /// mark set on its letter, several characters drawn as one glyph.
    /// It is called with the font as its object and a `ShapeRequest` as
    /// its message, and answers one of `SHAPE_OK`, `SHAPE_ROOM` and
    /// `SHAPE_LATER`. graphics calls it on the task that draws or
    /// measures, once or more for each text, and several tasks may be
    /// in it at once: it keeps what it works with to itself, waits for
    /// no file and no lock a drawing task could hold, and draws no
    /// text. A font on the list keeps the texts last laid out in it, so
    /// a text is asked for again only once it is no longer kept (since
    /// graphics.library 0.55): the hook answers a text the same way
    /// every time. The builder sets it before `AddFont` and never
    /// again. Null for a font whose characters each stand alone, one
    /// after the other. Since graphics.library 0.42.
    shape: ?*Hook = null,
    /// The glyphs `render` made and the texts last laid out in the
    /// font, kept by graphics from `AddFont` to `RemFont`: graphics'
    /// own. A builder leaves it null.
    cache: ?*anyopaque = null,
    /// More that describes the font than its name, its height, its
    /// styles and its flags: tags `OpenFont` weighs against a request's
    /// (`WeighTAMatch`) and `AskFont` answers - diskfont.library's
    /// `DFA_` tags for a face of a family at an em. The builder sets
    /// them before `AddFont` and never again, and keeps them, and what
    /// they point to, for as long as the font is on the list or open.
    /// Null for a font that is no more than the rest. Since
    /// graphics.library 0.59.
    tags: ?[*]const TagItem = null,

    /// Whether a text in this font may be shaped: the font, or one it
    /// falls back to, has a `shape` hook. Such a text is as wide as
    /// graphics lays it out (`TextLength`, `TextOffsetToX`), not as its
    /// characters measured one by one.
    pub fn shapes(font: *const TextFont) bool {
        var at: ?*const TextFont = font;
        var left: u32 = FONT_FALLBACKS + 1;
        while (at) |one| : (at = one.fallback) {
            if (left == 0) break;
            left -= 1;
            if (one.shape != null) return true;
        }
        return false;
    }
};

/// How many fonts after a font's own a character is looked for in.
pub const FONT_FALLBACKS = 8;

/// What a font's `render` hook is asked for and answers: one glyph of
/// the font's kind, at the image's height, its pixels written to the
/// bytes it is handed.
pub const GlyphRequest = extern struct {
    /// The character: a code point - or, with `GLYPHREQ_NUMBER` among
    /// `flags`, a glyph by the number the font's own tables give it.
    which: u32,
    /// `GLYPHREQ_NUMBER` or nothing.
    flags: u32 = 0,
    /// Where the pixels go: the rows of the glyph's box one after
    /// another, each `glyph.pitch` bytes.
    pixels: [*]u8,
    /// How many bytes `pixels` holds.
    room: u32,
    /// For the hook to set: how many bytes the glyph took - or, with
    /// `GLYPH_ROOM`, needs. None for a glyph with no ink.
    size: u32 = 0,
    /// For the hook to set: what a pixel is. A glyph of another kind
    /// than the font's image is not drawn.
    kind: fontimage.Kind = .mono1,
    pad: [3]u8 = .{ 0, 0, 0 },
    /// For the hook to set: the box, from the point and from the top
    /// of the line, the advance, and the bytes from row to row. `data`
    /// is not read.
    glyph: fontimage.Glyph = .{},
};

/// One glyph of a text as `Text` draws it, as `TextGlyphs` hands it out
/// (since graphics.library 0.64): for a program that draws the glyphs
/// itself as well - their outlines stroked from the font's outline,
/// on the places of the glyphs `Text` lays down.
///
/// In a column (`RPTAG_TextOrientation`, since 0.65) `x` is the distance
/// down the column and `y` the distance across it, and a glyph the
/// column turns says so in `flags`: it is drawn turned a quarter about
/// its origin.
pub const TextGlyph = extern struct {
    /// The font it is of: the RastPort's, or a fallback of it.
    font: *const TextFont,
    /// The glyph: the character it is `font`'s glyph of, a code point -
    /// or, with `GLYPHREQ_NUMBER` among `flags`, its number in the font.
    which: u32,
    /// `GLYPHREQ_NUMBER`, and in a column `GLYPHREQ_TURNED_RIGHT` or
    /// `GLYPHREQ_TURNED_LEFT`, or nothing.
    flags: u32 = 0,
    /// The byte of the text at which its cluster starts.
    cluster: u32 = 0,
    /// Where its origin is - where its baseline starts -: this many
    /// pixels right of the point, less than 0 in a text read from right
    /// to left, which is drawn leftwards from the point - in a column,
    /// this many rows below the point, less than 0 above it -,
    x: i32 = 0,
    /// and this many rows above the line's baseline - in a column, this
    /// many pixels right of the point, less than 0 left of it.
    y: i32 = 0,
};

/// `GlyphRequest.flags`: `which` is a glyph's number in the font, not a
/// code point.
pub const GLYPHREQ_NUMBER: u32 = 1 << 0;
/// In a shaped text: no glyph, the point moves by `advance` alone. A
/// font's `shape` hook puts one behind a glyph that stands for several
/// characters, for each character after the first, where it knows how
/// much of the glyph's width each takes: the glyph's `advance` is then
/// its first character's share and each of these the next one's, so a
/// place inside the glyph is where the font says it is.
pub const GLYPHREQ_SPACE: u32 = 1 << 1;
/// `TextGlyph.flags`, as `TextGlyphs` answers them for a text in a
/// column (since graphics.library 0.65): the glyph is drawn turned a
/// quarter clockwise about its origin - its baseline running down the
/// column, its top to the right -, as a Latin letter stands in a column
/// of Japanese.
pub const GLYPHREQ_TURNED_RIGHT: u32 = 1 << 2;
/// The same, turned a quarter counter-clockwise: its baseline running up
/// the column, its top to the left (`TEXTORIENT_SIDEWAYS_LEFT`). Since
/// graphics.library 0.65.
pub const GLYPHREQ_TURNED_LEFT: u32 = 1 << 3;

/// A `render` hook's answer: the glyph is in the request.
pub const GLYPH_OK: usize = 0;
/// The font has no such glyph, now or later: graphics remembers that
/// and does not ask for it again.
pub const GLYPH_NONE: usize = 1;
/// The glyph needs more bytes than `room`: `size` says how many, and
/// graphics asks once more with that much.
pub const GLYPH_ROOM: usize = 2;
/// The glyph could not be made this time - there was no memory to work
/// in: nothing is remembered, and the next text that wants it asks
/// again.
pub const GLYPH_LATER: usize = 3;

/// What a font's `shape` hook is asked for and answers: the glyphs one
/// text is drawn with, in the order they are drawn from left to right,
/// each with where it goes, in pixels at the image's height. A text set
/// upright in a column (`TEXTDIR_TOP_TO_BOTTOM`, since 0.65) is answered
/// in the order it is drawn from the top down.
pub const ShapeRequest = extern struct {
    /// The text, UTF-8.
    text: [*]const u8,
    /// How many bytes.
    length: u32,
    /// How the text reads: `TEXTDIR_LEFT_TO_RIGHT` or
    /// `TEXTDIR_RIGHT_TO_LEFT` - or, since 0.65, `TEXTDIR_TOP_TO_BOTTOM`
    /// for a stretch standing upright in a column. A hook that does not
    /// know the last - diskfont.library's before 1.20 - shapes the
    /// stretch as a line, and its glyphs stand in the wrong places: a
    /// program sets text upright in a column with a font whose builder
    /// shapes columns.
    direction: u32 = TEXTDIR_LEFT_TO_RIGHT,
    /// Where the glyphs go.
    glyphs: [*]PlacedGlyph,
    /// How many `glyphs` holds.
    room: u32,
    /// For the hook to set: how many glyphs the text has - or, with
    /// `SHAPE_ROOM`, needs.
    count: u32 = 0,
    /// What graphics asks of the measures (since 0.67): with
    /// `SHAPEREQ_64THS`, the advances and the places of the glyphs in
    /// 64ths of a pixel, as the font has them, not rounded to whole
    /// pixels. A hook that answers so puts `SHAPEREQ_IN_64THS` in as
    /// well; one that leaves it out answered in whole pixels, and
    /// graphics takes it so. A hook reads this only where graphics is
    /// 0.67 or later: an older one's request ends before it.
    flags: u32 = 0,
};

/// `ShapeRequest.flags`, set by graphics (since 0.67): the measures are
/// wanted in 64ths of a pixel (`RPTAG_FractionalText`).
pub const SHAPEREQ_64THS: u32 = 1 << 0;
/// `ShapeRequest.flags`, set by the hook: the answer's advances and
/// places are in 64ths of a pixel.
pub const SHAPEREQ_IN_64THS: u32 = 1 << 1;

/// One glyph of a shaped text.
pub const PlacedGlyph = extern struct {
    /// The glyph: the character it is the font's glyph of, a code
    /// point - or, with `GLYPHREQ_NUMBER` among `flags`, its number in
    /// the font, which the font's `render` hook makes it by. A
    /// character is named wherever the glyph is the one the font draws
    /// that character with when it stands alone, so the glyphs an image
    /// holds are the ones drawn. Number 0 is the glyph of a character
    /// the font has no form of.
    which: u32,
    /// `GLYPHREQ_NUMBER`, `GLYPHREQ_SPACE` or nothing.
    flags: u32 = 0,
    /// The byte of the text at which the character it came of starts -
    /// of several characters that became one glyph, the first. A
    /// character and the ones without a width that follow it, its
    /// marks, are one cluster to graphics, whichever of them a glyph
    /// names. In a text read from left to right it never goes back
    /// from one glyph to the next.
    cluster: u32,
    /// How far the point moves past the glyph, in pixels - in a column
    /// (`TEXTDIR_TOP_TO_BOTTOM`), down it. None for a mark set on its
    /// letter.
    advance: i32,
    /// Where the glyph's origin is drawn from the point: this many
    /// columns to the right,
    x: i32 = 0,
    /// and this many rows up. In a column the point is on the column's
    /// middle line, at the top of the glyph's place, so a glyph a font
    /// sets in the middle of its place has an `x` of half its own width
    /// left and a `y` of its ascent down.
    y: i32 = 0,
};

/// A `shape` hook's answer: the glyphs are in the request.
pub const SHAPE_OK: usize = 0;
/// The text has more glyphs than `room`: `count` says how many, and
/// graphics asks once more with that much.
pub const SHAPE_ROOM: usize = 1;
/// The text could not be shaped this time - there was no memory to work
/// in: it is drawn a character at a time, as a font with no hook draws
/// it.
pub const SHAPE_LATER: usize = 2;

/// A font as asked for: by name, height and style, and what else the
/// caller cares about. `OpenFont` answers the nearest font of the name,
/// `AskFont` fills one in from a RastPort's font, and `WeighTAMatch`
/// says how near two of them are.
pub const TextAttr = extern struct {
    /// The font's name, "pospaz.font" and the like.
    name: [*:0]const u8,
    /// Rows tall.
    y_size: u16,
    /// The styles it should look like (`FSF_`): one the font was drawn
    /// with is a better match than one the soft styles would add.
    style: FontStyle = FS_NORMAL,
    /// `FPF_` flags: `FPF_DESIGNED` refuses a font scaled from another
    /// size.
    flags: FontFlags = 0,
    /// More that describes it, or null: weighed against a font's own
    /// `tags` (since graphics.library 0.59).
    tags: ?[*]const TagItem = null,
};

/// How well a font that matches in everything matches: what
/// `WeighTAMatch` answers for a perfect match. 0 is no match at all.
pub const MAXFONTMATCHWEIGHT: i32 = 32767;

/// What a font is, for a caller that wants to know rather than to draw.
/// `FontExtent` fills one in.
pub const FontExtent = extern struct {
    /// The nominal width - how far every character of a fixed-width font
    /// moves the point, a typical one of a proportional font - and how
    /// tall the font is.
    width: i32 = 0,
    height: i32 = 0,
    /// How far down the height the baseline sits.
    baseline: i32 = 0,
    /// The styles the font was drawn with, which cannot be applied again.
    style: FontStyle = FS_NORMAL,
    pad: [3]u8 = .{ 0, 0, 0 },
    /// Where the widest character's ink can land relative to the point,
    /// half-open.
    extent: Rect = .{},
};

/// How much room some text takes.
///
/// `width` is how far the point moves - what `TextLength` answers - and
/// `extent` is where the ink lands relative to the current point, so it is
/// above the line by the baseline and below it by the rest. Half-open like
/// every rectangle here, so `max_y - min_y` is the height and no `+ 1`
/// appears anywhere. For a text in a column (`RPTAG_TextOrientation`,
/// since 0.65) `width` is how far the point moves along the column and
/// `height` how broad the column is, and `extent` is still in the
/// RastPort's own directions: across from its left to its right, along
/// from its top to its bottom.
pub const TextExtent = extern struct {
    width: i32 = 0,
    height: i32 = 0,
    extent: Rect = .{},
};

/// Which way `TextFit` walks a string.
pub const TEXT_FORWARD: i32 = 1;
/// Backward, with `string` pointing at the **last** character rather than
/// the first - which is how a line is trimmed from its end.
pub const TEXT_BACKWARD: i32 = -1;

/// The name the fonts in this ROM go by: the system's own font, drawn
/// for it. Both are this name and differ by height: 8 and 16.
pub const POSPAZNAME = "pospaz.font";

/// How letters are drawn, on top of the font's own shape.
pub const FontStyle = u8;
/// As the font was drawn.
pub const FS_NORMAL: FontStyle = 0;
/// Thickened by drawing each glyph over itself, moved one to the right.
pub const FSF_BOLD: FontStyle = 1;
/// Leant over, by moving each row right as it goes up.
pub const FSF_ITALIC: FontStyle = 2;
/// A line under the whole run.
pub const FSF_UNDERLINED: FontStyle = 4;
/// Wider than it was drawn. A font drawn this way has it in its style,
/// and is not widened again.
pub const FSF_EXTENDED: FontStyle = 8;

/// What a font is, as flags: where it came from in `TextFont.flags`, how
/// it was made in its image's `flags`, what is asked for in a `TextAttr`.
pub const FontFlags = u8;
/// It is in the ROM.
pub const FPF_ROMFONT: FontFlags = 0x01;
/// It was loaded from a disk.
pub const FPF_DISKFONT: FontFlags = 0x02;
/// Its characters do not all move the point the same distance.
pub const FPF_PROPORTIONAL: FontFlags = 0x20;
/// Its size was drawn, not scaled from another.
pub const FPF_DESIGNED: FontFlags = 0x40;
/// In a `TextAttr`: `y_size` is in points, a 72nd of an inch, and the
/// screen's DPI makes it rows (`FontRows`).
pub const FPF_POINTS: FontFlags = 0x04;

/// A place on a surface. The line and text calls draw from one.
pub const Point = extern struct {
    x: i32 = 0,
    y: i32 = 0,
};

/// A wedge of a circle: a pie when `inner` is 0 and a ring when it is not.
///
/// The angles are whole degrees, 0 to the right and counting the way they
/// increase on paper - up the screen, since a row's number grows
/// downwards. The sweep runs from `from` to `to` the same way, so a gauge
/// that fills clockwise counts down.
///
/// A whole disc is `from` 0 and `to` 360. `from` equal to `to` is no
/// sweep at all and draws nothing, which is what a gauge showing zero
/// asks for.
pub const Arc = extern struct {
    /// The centre's column.
    cx: i32 = 0,
    /// The centre's row.
    cy: i32 = 0,
    /// How far the outer edge is from the centre.
    radius: i32 = 0,
    /// How far the inner edge is, for a ring; 0 fills to the centre.
    inner: i32 = 0,
    /// Where the sweep starts, in degrees.
    from: i32 = 0,
    /// Where it ends.
    to: i32 = 360,
};

/// A whole box, in a `FillStyle`'s coordinates: 0 is a shape's left or top
/// edge, `FILL_ONE` its right or bottom. Positions past either end are
/// allowed, which puts a gradient's ends outside the shape.
pub const FILL_ONE: i32 = 4096;

/// `FillStyle.kind`: from one colour to another along a line.
pub const FILL_LINEAR: u32 = 1;
/// `FillStyle.kind`: from one colour at a centre outward in rings.
pub const FILL_RADIAL: u32 = 2;
/// `FillStyle.kind`: a picture repeated, anchored to the RastPort so two
/// shapes filled with it line up where they meet.
pub const FILL_TILE: u32 = 3;

/// `FillStyle.flags`: no dithering. A gradient put down on a surface of 16
/// bits a pixel is dithered unless this is set, because there it would
/// otherwise come out in visible bands: a four by four averages to the
/// colour as the display shows it, and a colour the surface holds exactly
/// comes out as it is either way. Set it where a flat colour matters more
/// than a smooth one.
pub const FILLF_NODITHER: u32 = 1 << 0;

/// A colour at a place along a gradient: `at` from 0 to `FILL_ONE`.
pub const GradientStop = extern struct {
    at: i32 = 0,
    pen: Pen = 0,
};

/// What a shape is filled with instead of the pen (`RPTAG_FillStyle`).
///
/// **A gradient** runs from `from` to `to`, two points given in the shape's
/// own box (`FILL_ONE` is the whole of it), so one fill style fits a shape
/// of any size: `from` at the top and `to` at the bottom is a gradient
/// down any box. A linear one changes colour along that line and keeps it
/// across it; a radial one is centred on `from` and reaches its last stop
/// at the distance to `to`. Between two stops the colours - alpha included
/// - are mixed in proportion; before the first stop and after the last the
/// end colours carry on.
///
/// **A tile** is a picture repeated, `tile` in any format the library reads.
///
/// A colour with an alpha below 255 is laid over what is there by it, as a
/// translucent pen is.
pub const FillStyle = extern struct {
    kind: u32 = FILL_LINEAR,
    flags: u32 = 0,
    from_x: i32 = 0,
    from_y: i32 = 0,
    to_x: i32 = 0,
    to_y: i32 = FILL_ONE,
    /// How many of `stops` are used: 1 to 4.
    count: u32 = 2,
    stops: [4]GradientStop = .{
        .{ .at = 0, .pen = 0xFF00_0000 },
        .{ .at = FILL_ONE, .pen = 0xFFFF_FFFF },
        .{},
        .{},
    },
    /// The picture of a `FILL_TILE`, or null.
    tile: ?*const Surface = null,
};

/// How much of a blit lands: all of it, some of it everywhere, or a
/// different amount at every pixel.
///
/// `alpha` covers the whole blit at once - a picture faded in, a gadget
/// ghosted, what is behind a requester dimmed. `bits` is a byte a pixel,
/// 0 for none of it and 255 for all of it, and it is what a shape with
/// soft edges or a shadow is made of. Given both, they multiply: a soft
/// shape fading in.
///
/// `bits` is read at the source rectangle's own corner, so the coverage
/// travels with the shape and not with where it lands - the same rule a
/// mask follows.
pub const Cover = extern struct {
    /// A byte a pixel, or null for `alpha` everywhere.
    bits: ?[*]const u8 = null,
    /// Bytes from one row of `bits` to the next. Ignored without `bits`.
    pitch: u32 = 0,
    /// How much of it lands where `bits` says all of it does. 255 is the
    /// whole of it.
    alpha: u8 = 255,
};

/// An area of any shape, held as rectangles that do not overlap.
///
/// It is opaque, as a RastPort is: how the rectangles are kept is the
/// library's, so it can change. What a caller does with one is build it up
/// out of rectangles and other regions, ask whether a point is inside, and
/// give it to a RastPort as its clip.
pub const Region = opaque {};

/// A surface to draw into, and the state to draw it with: the pens, the
/// draw mode, the current point, and in time the clipping and the font.
///
/// It is opaque on purpose. A public structure's fields can never be
/// withdrawn or widened: once a field outgrows its type (a byte-wide pen,
/// say), the new state has to be reached around it with calls of its own,
/// beside a structure that still cannot change. Starting opaque costs a jump-table call per attribute and keeps the layout the
/// library's for good.
pub const RastPort = opaque {};

// --- the attribute tags ---------------------------------------------------
//
// One vocabulary: these configure a RastPort at birth in
// CreateRastPortTagList, and change it afterwards through SetRPAttrs. On a
// get, ti_Data is a pointer to where the value goes.
//
// The block is TAG_USER + 5000. Below TAG_USER there is nothing but the
// four words that drive a tag list (TAG_DONE, TAG_IGNORE, TAG_MORE,
// TAG_SKIP), so every library's tags live above it; rtg holds 4000, and
// 4100 upward in blocks of 64 for its drivers.

/// The block this library's tags start at.
pub const RPTAG_Dummy = TAG_USER + 5000;

/// `*RtgBitMap`: draw into this buffer of a board's. The board's engine is
/// then available, and what is drawn is handed on with RefreshRect.
pub const RPTAG_BitMap = RPTAG_Dummy + 1;
/// `*Surface`: draw into plain memory. There is no board behind it, so
/// every operation is done in software and nothing is refreshed.
pub const RPTAG_Surface = RPTAG_Dummy + 2;
/// `*RtgBoard`: draw into the buffer that board is displaying, instead of
/// the first board the library finds.
pub const RPTAG_Board = RPTAG_Dummy + 3;
/// u32, 0xAARRGGBB: the pen drawn with.
pub const RPTAG_APen = RPTAG_Dummy + 4;
/// u32, 0xAARRGGBB: the pen behind what is drawn.
pub const RPTAG_BPen = RPTAG_Dummy + 5;
/// `DrawMode`: how a pen meets what is already there.
pub const RPTAG_DrMd = RPTAG_Dummy + 6;
/// `*const Rect` to set, `*Rect` to get: what may be written, in the
/// surface's coordinates. It is clamped to the surface, so a clip cannot
/// open one up. Absent: all of the surface.
pub const RPTAG_ClipRect = RPTAG_Dummy + 7;

// --- these can be read but not set: they are the surface's, not the
// RastPort's, and a RastPort draws into the buffer it was made on.

/// `*Rect`: the whole of the surface, 0,0 to its width and height. What to
/// fill to cover everything, and the only way to find out how big a
/// display is.
pub const RPTAG_Bounds = RPTAG_Dummy + 8;
/// `*u32`: the surface's `PixelFormat`.
pub const RPTAG_Format = RPTAG_Dummy + 9;

/// `*const Point` to set, `*Point` to get: the current point, which Draw
/// draws from and Move moves. Setting it is what `Move` does; this is how
/// it is read back.
pub const RPTAG_Cursor = RPTAG_Dummy + 10;

/// u16 to set, `*u32` to get: which pixels along a line are drawn, as
/// sixteen bits used in turn and then begun again. `LINE_SOLID` is all of
/// them; 0xAAAA is every other one. Setting it starts the pattern at its
/// first bit, so two lines drawn with the same pattern begin the same way.
pub const RPTAG_LinePattern = RPTAG_Dummy + 14;

/// `?*Region` to set, `*usize` to get: what may be written, of any shape.
/// It narrows the clip rectangle rather than replacing it, so a drawing
/// call is clipped to both. Null takes it away again.
pub const RPTAG_ClipRegion = RPTAG_Dummy + 13;

/// `?*TextFont` to set, `*usize` to get: the font `Text` draws with. Null
/// takes it away, and `Text` then draws nothing.
pub const RPTAG_Font = RPTAG_Dummy + 15;
/// `FontStyle` to set, `*u32` to get: how letters are drawn on top of the
/// font's own shape.
pub const RPTAG_TextStyle = RPTAG_Dummy + 16;
/// `*u32`, get only: how tall the font is, in rows. 0 with no font.
pub const RPTAG_FontHeight = RPTAG_Dummy + 17;
/// `*u32`, get only: how far down the font's height its baseline sits, so
/// that a caller can line two fonts up.
pub const RPTAG_FontBaseline = RPTAG_Dummy + 18;
/// `*u32`, get only: how far `Text` moves along for one character - of
/// a proportional font, its nominal width, which a character may differ
/// from; `TextLength` measures a string.
pub const RPTAG_FontWidth = RPTAG_Dummy + 19;
/// `*u32`, get only: 1 when the font's characters differ in width, so a
/// caller that lays text out in columns knows it cannot.
pub const RPTAG_FontProportional = RPTAG_Dummy + 22;

/// The list of places this RastPort draws into (`?*ClipTarget`), or 0 for
/// none. With a list, the clip region is not consulted: whatever built the
/// list has already taken the caller's own clip into account, because only
/// it knows which pieces went where.
pub const RPTAG_ClipTargets = RPTAG_Dummy + 20;

/// How an area of this RastPort with nothing in it yet is painted: `0` for
/// its own background pen, `BACKFILL_NONE` for nothing at all, or a
/// `*utility.Hook` that paints it.
///
/// Whatever manages windows sets this, because it is what knows how a
/// window's ground is meant to look. This library only calls it: `EraseRect`
/// is the one call that consults it, and it says nothing about what a window
/// or a layer is.
pub const RPTAG_BackFill = RPTAG_Dummy + 21;

/// `RPTAG_BackFill` with this instead of a hook: leave the area exactly as
/// it is. A value and not a hook, so that "do nothing" costs no call.
pub const BACKFILL_NONE: usize = 1;

/// What a shape is filled with instead of the pen: a `*const FillStyle`,
/// or 0 for the pen again. The RastPort keeps a copy, so the caller's may
/// go; read back, it is a pointer to that copy, or 0. Taken by the fills -
/// `RectFill`, `FillRoundRect`, `FillArc`, `AreaEnd` - and by nothing else:
/// lines, outlines and text keep the pen.
pub const RPTAG_FillStyle = RPTAG_Dummy + 23;

/// How wide an outline is, in pixels: 1, the least, is every line's width
/// unless this says otherwise. Taken by `Draw`, `DrawPoly`, `DrawRect`,
/// `DrawRoundRect`, `DrawCircle`, `DrawEllipse` and `DrawArc`. A closed
/// shape's outline grows inward, so a wider one never makes the shape
/// bigger; a line is centred on its path and has square ends. A wider
/// outline of a closed shape is solid; a line keeps the line pattern.
/// `DrawHLine` and `DrawVLine` are rows and columns of pixels and stay
/// one wide.
pub const RPTAG_LineWidth = RPTAG_Dummy + 24;

/// 1 for smooth edges: a curve's or a slant's edge pixels laid over what
/// is there by how much of each the shape covers, so circles, rings,
/// wedges, round corners and slanted sides come out without stairs - in
/// `FillRoundRect`, `FillArc`, `AreaEnd`, `DrawRoundRect`, `DrawCircle`,
/// `DrawEllipse`, `DrawArc` and a `Draw` one pixel wide with a solid
/// pattern - and pictures scaled into it (`ScalePixelArray`,
/// `BitMapScale`) rather than taking the nearest pixel: made larger,
/// mixed from the four pixels round each place; made smaller, the mean of
/// all the pixels each covers. 0, the default, for hard edges, which is
/// what every pixel-exact drawing wants. Straight edges along the rows
/// and columns are the same either way.
pub const RPTAG_Smooth = RPTAG_Dummy + 25;

/// A `*exec.SignalSemaphore` every drawing call on this RastPort holds for
/// as long as it draws, or 0 for none. Whatever manages windows gives a
/// window's RastPort the lock its clip targets are rebuilt under, so that
/// no drawing call walks a list - or writes a buffer - that is being taken
/// away, whether or not the caller took the lock itself. A caller that
/// holds it already loses nothing: it nests. A call between two RastPorts
/// takes both without waiting on one while it holds the other.
pub const RPTAG_Lock = RPTAG_Dummy + 26;

/// `TEXTDIR_` to set, `*u32` to get: how the text drawn through the
/// RastPort reads. `TEXTDIR_LEFT_TO_RIGHT` is what a RastPort is made
/// with. `TEXTDIR_RIGHT_TO_LEFT` (acting since graphics 0.61; kept and
/// answered only before) has `Text` shape the text from right to left
/// and draw it from the point leftwards - the point its right end, a
/// character Unicode mirrors drawn as its mirror image -, and the calls
/// that measure, fit and find places in a text count it so, from its
/// right end. A text of both directions is the caller's to cut into
/// runs of one and put in order (truetypeshaping's `BidiLevels`).
/// Another value is not taken.
pub const RPTAG_TextDirection = RPTAG_Dummy + 27;
/// A text that reads from left to right.
pub const TEXTDIR_LEFT_TO_RIGHT: u32 = 0;
/// A text that reads from right to left.
pub const TEXTDIR_RIGHT_TO_LEFT: u32 = 1;
/// For `ShapeRequest.direction` only (since 0.65): graphics asks a font's
/// `shape` hook to shape a stretch standing upright in a column, read
/// from the top down. `PlacedGlyph.advance` is then down the column, and
/// `x` and `y` are from the point on the column's middle line at the top
/// of the glyph's place. `RPTAG_TextDirection` does not take it: a
/// RastPort's text is set in a column by `RPTAG_TextOrientation`.
pub const TEXTDIR_TOP_TO_BOTTOM: u32 = 2;

/// `i32` to set, `*i32` to get: what is put after each cluster of the
/// text drawn through the RastPort - what a reader takes for one
/// character, a letter with its marks - in 64ths of a pixel: CSS's
/// `letter-spacing`, the Amiga's `TxSpacing`. Less than 0 draws the
/// letters closer. A RastPort is made with 0. Along a text the spacing
/// is added up and each cluster moved by the whole pixels its share
/// comes to, so `Text`, `TextLength`, `TextExtent`, `TextFit`,
/// `TextOffsetToX` and `TextXToOffset` agree on every place in it.
///
/// Since 0.68 none is put after a cluster of a cursive script, whose
/// letters join - Arabic, Hanifi Rohingya, Mandaic, Mongolian, N'Ko,
/// Phags Pa, Syriac -, as CSS Text 3's 4.2 asks and Chrome draws it: nor
/// after punctuation, a digit or a mark that stands in such a script's
/// run, its script that of the nearest letter before it in the text, or
/// after it at the text's start. A space and a no-break space take it
/// all the same.
pub const RPTAG_LetterSpacing = RPTAG_Dummy + 28;
/// `i32` to set, `*i32` to get: what is put after each word separator
/// as well, in 64ths of a pixel - after the space, the no-break space,
/// and the word separators of Ethiopic, Aegean, Ugaritic and
/// Phoenician: CSS's `word-spacing`, and the room a justified line
/// shares out between its words. A RastPort is made with 0.
pub const RPTAG_WordSpacing = RPTAG_Dummy + 29;

/// `TEXTORIENT_` to set, `*u32` to get (since 0.65): whether the text
/// drawn through the RastPort runs along a line or down a column, and
/// how its glyphs stand in a column. A RastPort is made with
/// `TEXTORIENT_HORIZONTAL`; another value is not taken.
///
/// In a column the point is on the column's middle line for
/// `TEXTORIENT_MIXED` and `TEXTORIENT_UPRIGHT`, and on the turned
/// baseline for `TEXTORIENT_SIDEWAYS` and `TEXTORIENT_SIDEWAYS_LEFT`;
/// `Text` draws down from it - up for `TEXTORIENT_SIDEWAYS_LEFT` - and
/// moves it along the column. `RPTAG_TextDirection` keeps its meaning
/// along the column: a text read from right to left is drawn up the
/// column from the point, the point its lower end. The calls that
/// measure, fit and find places count along the column, as `Text`
/// draws it.
pub const RPTAG_TextOrientation = RPTAG_Dummy + 30;

/// `bool` to set, `*u32` to get (since 0.67): whether the text drawn
/// through the RastPort is set from its advances as the font has them,
/// in 64ths of a pixel, rather than each rounded to whole pixels. The
/// advances, and the letter and word spacing, are added up unrounded
/// from the point, and each glyph is drawn at the whole pixel its place
/// rounds to - the half up -, so a text is as wide as its advances come
/// to and not as wide as each rounded: how a browser sets text without
/// placing glyphs between pixels. `TextLength`, `TextExtent`,
/// `TextFit`, `TextOffsetToX`, `TextXToOffset` and `TextGlyphs` count
/// as `Text` draws, and `TextLength64` says how far the advances come
/// to before the end is rounded. Only a font that shapes its text
/// (`TextFont.shape`) whose hook answers in 64ths
/// (`SHAPEREQ_IN_64THS`) has advances finer than a pixel; any other
/// sets the same with it as without. A RastPort is made without it.
pub const RPTAG_FractionalText = RPTAG_Dummy + 31;
/// `i32` to set, `*i32` to get (since 0.67): with `RPTAG_FractionalText`,
/// how many 64ths of a pixel, 0 to 63, the point a text is drawn from
/// stands past the cursor - right of it along a line, below it in a
/// column -, so that a program that lays text out in 64ths draws a piece
/// of a line from where it lies: each glyph on the whole pixel its place
/// rounds to from there, as the line's other pieces. `Text` leaves the
/// cursor and the fraction where the text ends, so one `Text` goes on
/// exactly where the one before it ended; `Move` and `RPTAG_Cursor` set
/// it to 0. The calls that measure count from it as `Text` draws.
/// Without `RPTAG_FractionalText` it is not taken into account. Another
/// value is not taken.
pub const RPTAG_TextFraction = RPTAG_Dummy + 32;
/// Along a line: what a RastPort is made with.
pub const TEXTORIENT_HORIZONTAL: u32 = 0;
/// Down a column, each character as Unicode's vertical orientation has
/// it: ideographs and kana upright, Latin and the like turned a quarter
/// clockwise (CSS's `text-orientation: mixed`).
pub const TEXTORIENT_MIXED: u32 = 1;
/// Down a column, every character upright (`text-orientation: upright`).
pub const TEXTORIENT_UPRIGHT: u32 = 2;
/// Down a column, the whole text turned a quarter clockwise
/// (`text-orientation: sideways`, `writing-mode: sideways-rl`).
pub const TEXTORIENT_SIDEWAYS: u32 = 3;
/// Up a column, the whole text turned a quarter counter-clockwise
/// (`writing-mode: sideways-lr`).
pub const TEXTORIENT_SIDEWAYS_LEFT: u32 = 4;

/// `*const TextContext` to set - 0 for none -, `*TextContext` to get
/// (since 0.68): the text that stands before the one drawn through the
/// RastPort and after it, in the order they are read, which it is shaped
/// with. `Text` shapes `before`, the text and `after` as one, as a
/// browser shapes a run of text that an element's edge cuts, and draws
/// only the text's own clusters, where they lie in the whole: the
/// letters that join across the cut joined, a kern across it kept, a
/// ligature of characters on both sides drawn by the side its first
/// character is on. `TextLength`, `TextLength64`, `TextExtent`,
/// `TextFit`, `TextOffsetToX`, `TextXToOffset` and `TextGlyphs` count
/// the text's own clusters alike - `TextFit` as pieces of the whole.
/// Only a font that shapes its text (`TextFont.shape`) is set so; any
/// other sets the text the same with it as without. The RastPort keeps
/// a copy of the `TextContext`, not the texts it points to, which the
/// caller keeps as long as it is set. A RastPort is made without it.
pub const RPTAG_TextContext = RPTAG_Dummy + 33;
/// `bool` to set, `*u32` to get (since 0.68): whether `Text` draws the
/// ink a glyph of coverage or colour has above or below the line's rows
/// - a mark its font puts under or over a letter, a fallback's glyph
/// taller than the line - where it lies, as a browser draws a text's
/// ink overflow; `TextExtent` and `TextFit` then count those rows in the
/// extent's `min_y` and `max_y`. The paper under `DRMD_JAM2` is the
/// line's rows either way, and a glyph of one bit a pixel is cut to
/// them. A RastPort is made without it: the ink cut to the line's rows,
/// the extent as tall as the line.
pub const RPTAG_InkOverflow = RPTAG_Dummy + 34;

/// The text around one drawn through a RastPort (`RPTAG_TextContext`),
/// UTF-8, each whole characters and either of no bytes.
pub const TextContext = extern struct {
    /// What is read before it, up to the text's first byte.
    before: ?[*]const u8 = null,
    before_len: u32 = 0,
    /// What is read after it, from the byte after its last.
    after: ?[*]const u8 = null,
    after_len: u32 = 0,
};

/// What a hook that paints an empty area is told.
///
/// The hook draws **through the RastPort it is handed**, with the ordinary
/// drawing calls, so what it puts down is clipped the way anything else
/// drawn through that RastPort is. It does not have to know what it can be
/// seen through, or whether it can be seen at all.
pub const BackFillMsg = extern struct {
    /// Whichever layer this RastPort belongs to, for a hook that was
    /// installed by something that knows - null when nothing does. This
    /// library never looks at it and never fills it in.
    layer: ?*anyopaque = null,
    /// What to paint, in the RastPort's own coordinates.
    area: Rect,
};

/// `*i32`, get only: what the last call on this RastPort went wrong with,
/// or `GERR_OK`. Reading it does not clear it - `GetRPAttrs` is the one
/// call that leaves it alone, since it is the call that reads it.
pub const RPTAG_LastError = RPTAG_Dummy + 11;
/// `*i32`, `CreateRastPortTagList` only: where to write what went wrong,
/// since a call that is making a RastPort has none to put it in yet.
pub const RPTAG_ErrorPtr = RPTAG_Dummy + 12;

// --- making a bitmap of one's own ------------------------------------------
//
// A block of its own, TAG_USER + 5100, so that a bitmap's tags and a
// RastPort's cannot be mistaken for one another.

/// The block the bitmap tags start at.
pub const BMTAG_Dummy = TAG_USER + 5100;

/// u32: how wide, in pixels. Required.
pub const BMTAG_Width = BMTAG_Dummy + 1;
/// u32: how tall, in pixels. Required.
pub const BMTAG_Height = BMTAG_Dummy + 2;
/// u32, a `PixelFormat`: what a pixel looks like. Absent: the friend's if
/// there is one, else the display's, else rgb565.
pub const BMTAG_Format = BMTAG_Dummy + 3;
/// `*RastPort`: make it so that it can be moved to and from that one
/// without converting anything - which today means in its format. Naming a
/// friend is how a caller says what the bitmap is for without having to
/// know what the display is.
pub const BMTAG_Friend = BMTAG_Dummy + 4;
/// bool: fill it with zeroes. Absent: its contents are whatever the memory
/// held.
pub const BMTAG_Clear = BMTAG_Dummy + 5;
/// `*i32`: where to write what went wrong, since this call has no RastPort
/// to put it in.
pub const BMTAG_ErrorPtr = BMTAG_Dummy + 6;
/// bool: a bitmap that keeps its alpha (`PIXMAPF_ALPHA`, since 0.63),
/// cleared to nothing - a layer to draw on and lay over another
/// afterwards with `BlendPixelArray`. Its format is `bgra32`, or
/// `rgba32` where `BMTAG_Format` asks for that; any other format asked
/// for is refused (`GERR_BAD_FORMAT`).
pub const BMTAG_Alpha = BMTAG_Dummy + 7;

/// How a pen meets what is already in the surface. A set of flags rather
/// than a choice, since they combine: `DRMD_JAM2 | DRMD_INVERSVID` is a
/// real thing to want and so is `DRMD_JAM1 | DRMD_BLEND`.
pub const DrawMode = u8;

/// One colour: the pen goes down where the pattern says to draw, and
/// nothing happens where it does not. The default.
pub const DRMD_JAM1: DrawMode = 0;
/// Two colours: the foreground pen where the pattern says to draw, the
/// background pen everywhere else - so a dotted line lays down both
/// colours and covers what it crosses.
pub const DRMD_JAM2: DrawMode = 1;
/// What is already there is inverted instead of replaced. Drawing the same
/// thing twice puts the surface back as it was, which is how a rubber-band
/// outline is dragged about without keeping a copy of what is under it.
pub const DRMD_COMPLEMENT: DrawMode = 2;
/// The two pens change places. Written down as its own flag rather than
/// left to the caller to do because it is what a highlighted piece of text
/// wants, and text will want it a glyph at a time.
pub const DRMD_INVERSVID: DrawMode = 4;
/// Compose by the pen's alpha rather than writing it. Without it a pen is
/// written whatever its alpha, which is what a caller wants when the
/// surface itself carries one.
pub const DRMD_BLEND: DrawMode = 8;

/// A solid line: every pixel of it is drawn.
pub const LINE_SOLID: u16 = 0xFFFF;

/// A pen is 0x00RRGGBB to 0xFFRRGGBB: a colour and its coverage, never an
/// index into anything. This panel has no palette, and a colour already
/// packed into one surface's format would be the wrong bits for the next.
/// The library packs a pen once, when it is set.
pub const Pen = u32;

/// A pen that covers what is under it. Only an opaque pen can be handed to
/// a board's engine as a colour word to write; anything less is composed
/// over what is there - by the engine's blend where the board has one,
/// pixel by pixel in software otherwise.
pub inline fn penIsOpaque(value: Pen) bool {
    return value >> 24 == 0xFF;
}

/// 0xAARRGGBB from its parts.
pub inline fn penARGB(alpha: u8, red: u8, green: u8, blue: u8) Pen {
    return @as(Pen, alpha) << 24 | @as(Pen, red) << 16 |
        @as(Pen, green) << 8 | @as(Pen, blue);
}

/// 0xFFRRGGBB from its parts: a pen that hides what is under it.
pub inline fn penRGB(red: u8, green: u8, blue: u8) Pen {
    return penARGB(0xFF, red, green, blue);
}

/// Put a font on a RastPort, which is what `OpenFont` does not do.
///
/// `OpenFont` takes a name and a height and has no RastPort to put the
/// answer on - a font is shared, and three RastPorts can draw with one at
/// the same time. So opening a font and drawing with it are two steps, and
/// this is the second one written out:
///
///     const font = gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = 8 }) orelse return;
///     graphics.SetFont(gb, rp, font);
///
/// It is inline and it is here rather than a slot of its own, because a
/// font is an attribute like the pens, the draw mode and the clip region,
/// and those are read and written through `SetRPAttrs`/`GetRPAttrs`. A
/// convenience slot for each attribute is the pile of accessors the tag
/// vocabulary exists to avoid, and an LVO can never be taken back; this
/// costs no slot, still goes through the jump table, and can be changed.
///
/// A RastPort with no font draws no text and says so, with `GERR_NO_FONT`.
pub inline fn SetFont(gb: *GraphicsBase, rp: *RastPort, font: *TextFont) void {
    const tags = [_]TagItem{
        .{ .tag = RPTAG_Font, .data = @intFromPtr(font) },
        .{},
    };
    gb.SetRPAttrs(rp, &tags);
}
