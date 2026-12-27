// SPDX-License-Identifier: MIT
//! An SVG document drawn through vector.library.
//!
//! The elements' styles are worked out first, by css.library (since 1.9,
//! `styles.zig`): the presentation attributes as hints, the rules of the
//! file's `style` elements over them, the `style` attribute's
//! declarations over those, as CSS cascades them - inherited properties
//! carried down, `opacity`, `display`, `filter`, `clip-path` and `mask`
//! not. The tree is then walked in the order of the file, each element
//! drawn in its style. A shape is built into the one path, filled and then
//! stroked through its matrix: the parents' transforms, the `viewBox`'s
//! and the size the picture is drawn at, so a stroke is made in the
//! shape's own units and comes out stretched where they are.
//!
//! **Opacity**: a group's, and a shape's that is both filled and stroked,
//! goes onto a layer of its own put down at it; a shape painted only one
//! way has it in its paint, which comes to the same. Since 1.7 a layer
//! is put down by its `mix-blend-mode` - vector.library's sixteen - and
//! `isolation: isolate` gives a group a layer of its own, so what is
//! blended in it is blended with its own content alone.
//!
//! **Paint**: a colour, `currentColor`, a gradient, a pattern, or - since
//! 1.7 - `context-fill` and `context-stroke`, the fill or the stroke of
//! the shape whose marker is drawn or of the nearest `use` drawing the
//! element. `paint-order` puts the stroke under the fill, and the
//! markers under both or between them. The root's `background-color`
//! is put under all it draws.
//!
//! **Gradients** are found by id, and an `href` chain followed for what
//! a gradient leaves out - its stops, its units, its transform, its
//! coordinates - as far as `max_hops`. Their units are the shape's box
//! (`objectBoundingBox`, the default) or the user's. A radial one's focus
//! outside its circle is moved onto it.
//!
//! **Patterns** (since 1.7): the tile is drawn aside, as many pixels as
//! it covers where it is painted, and repeated; what a pattern leaves
//! out comes along its `href`s, its content from the first that has
//! any.
//!
//! **Markers** (since 1.7): `marker-start`, `marker-mid` and
//! `marker-end` on a path, a line, a polyline and a polygon, each in its
//! `viewBox` at its `refX` and `refY`, turned by `orient` - an angle,
//! `auto` along the path, `auto-start-reverse` - scaled by the stroke's
//! width unless `markerUnits` says the user's, and clipped to its box
//! unless its `overflow` is visible; `max_marker_depth` deep.
//!
//! **Clips and masks** (since 1.2) are vector.library's. A `clipPath`
//! of one shape is that shape's clip (`PushClip`); one of more, or whose
//! shapes are clipped themselves, is drawn as a mask of their coverage,
//! each filled white by its `clip-rule` (`BeginMask`, `EndMask`); since
//! 1.7 a text in it clips through its glyphs. A
//! `mask` is drawn as a group is, inside its region, and its luminance -
//! or its coverage, for `mask-type: alpha` - is the mask. Either is in
//! the units of the element it is on, or its box (`clipPathUnits`,
//! `maskUnits`, `maskContentUnits`): the box of what it draws, not of
//! its strokes. A group under a mask is drawn on a layer of its own, so
//! it goes through it whole. A nested `svg`, and a `symbol`, clip what
//! they draw to their viewport unless `overflow` says otherwise - SVG 2's
//! sheet of the system's (since 1.9). A clip
//! or a mask that is not there clips nothing; one with nothing in it
//! lets nothing through.
//!
//! **`use`** (since 1.2) draws the element it names as a group's one
//! child, moved by its `x` and `y`, styled - since 1.9 - as the `use`'s
//! shadow tree: inheriting from it, its selectors seeing it alone;
//! a `symbol` it names is drawn as a nested `svg` the `use`'s width and
//! height. A `use` that names one of the elements it is drawn inside is
//! not drawn, and no more than `max_uses` are drawn in all.
//!
//! **Loops** (since 1.7, `loops.zig`): a clip, a mask, a pattern, a
//! filter or a marker that reaches itself again through what it draws
//! has the reference that closes the loop dropped, and the rest is
//! drawn.
//!
//! **Text** (since 1.3) is drawn in the disk's outline fonts
//! (`text.zig`): a `text` and its `tspan`s laid out from where `x`, `y`,
//! `dx`, `dy` and `rotate` put their characters, each glyph's outline
//! from truetype.library filled and stroked as a shape is, moved by
//! `letter-spacing` and `word-spacing`, and each piece that starts at a
//! place of its own - a chunk - moved by its `text-anchor`. The white
//! space is SVG's, `xml:space` and `white-space` both. A family without
//! a bold or an italic face is drawn thicker or leaned for it, and
//! `text-decoration` draws its lines from the font's measures, breaking
//! where a glyph is placed apart.
//!
//! Since 1.4 the font shapes the text (truetypeshaping.library's
//! `ShapeText`): its pairs are kerned, its ligatures joined, a mark is
//! put on its letter. What is shaped at once is a stretch - characters
//! one behind the other in one font, at one size, one language, one
//! `letter-spacing` and one direction, whatever spans they are in, up
//! to a chunk's end or `max_stretch` bytes. A glyph that stands for
//! several characters is drawn as the span of its first one. Letters
//! set apart by a `letter-spacing` are not joined into the ligatures a
//! font offers (`liga`, `clig`); the spacing goes behind a character
//! and its marks once, however many glyphs they have, and not between
//! the letters of a script whose letters join.
//!
//! Since 1.6 a text's language - `xml:lang` or `lang`, inherited - is
//! handed to the shaper as the tag fonts list the language under
//! (`truetypeshaping.languageOf`).
//!
//! Since 1.7:
//!
//!   - A character its span's font lacks is drawn in the first of the
//!     rest of its `font-family` list that has it, else in the first of
//!     the fallback families `ext` names that has it (`FallbackFamily`).
//!   - A glyph its font draws in colour is drawn so: the first of its
//!     colour layers (`GlyphPaints`, put down by vector.library's
//!     layers, clips and Porter and Duff's operators), the SVG document
//!     that draws it (`GlyphDocument`) and its picture (`GlyphPicture`,
//!     read by datatypes.library) that the font has; the text's fill is
//!     the colour the layers call the text's own. In a clip its outline
//!     alone counts.
//!   - A colour with an `icc-color` is the colour before it (since 1.9,
//!     as the browsers and resvg draw it: no ICC profile is read).
//!   - A span's font is the face of its family nearest its
//!     `font-weight`, `font-stretch` and `font-style`, as CSS chooses
//!     one (diskfont.library's `OpenOutlineFontTagList`): a family is
//!     found by its fonts' own name (`FindFamily`) and a generic one as
//!     font.prefs names it (`GenericFamily`, `text.zig`). A variable
//!     font is set on its axes to the weight and width asked, `slnt` to
//!     -12 for `oblique` and `ital` to 1 for `italic`, `opsz` to the
//!     font's size under `font-optical-sizing: auto`, and then to what
//!     `font-variation-settings` says, which wins. A bold asked of a
//!     face drawn lighter than 600 is drawn thicker - but for a font of
//!     a `wght` axis, which is drawn at the weight set on it - and a lean
//!     asked of one that does not lean is slanted.
//!   - `textPath` sets a chunk along a path - its own `path` or `d`, or
//!     the shape its `href` names - from its `startOffset`, each glyph's
//!     middle on the path and turned the way it goes there; one past
//!     either end is not drawn. `side="right"` walks the path backwards.
//!   - `tref` draws the characters of the element it names.
//!   - `textLength` spaces a span's glyphs out to it, or stretches them
//!     with `lengthAdjust="spacingAndGlyphs"`.
//!   - `dominant-baseline`, `alignment-baseline` and `baseline-shift`
//!     set a span on the baseline they name, by its font's measures.
//!   - `writing-mode` sets a text in columns: the ideographs, kana and
//!     the like upright, the rest turned with the line - or, by
//!     `text-orientation`, every glyph upright or every glyph turned
//!     (since 1.7; since 1.23 only as a property in a style, as Chrome
//!     159 and resvg read it: no presentation attribute, and no
//!     `glyph-orientation-vertical`, which css.library 1.40 reads
//!     nowhere, as Chrome 159). Since 1.14 which
//!     characters stand upright is Unicode's Vertical_Orientation (UAX
//!     #50; since 1.15 asked of unicode.library, `CharOrientation`),
//!     since 1.23 as Blink reads it: those it sets upright (U) or in
//!     the font's forms for a column (Tu, Tr) stand, shaped in those
//!     forms (`vert`), the others turned; 1.14 to 1.22 turned Tr and set
//!     Tu as it stands, 1.7 to 1.13 read a coarser list of blocks.
//!   - `font-kerning`, `font-variant: small-caps` and `text-rendering:
//!     optimizeSpeed`, edges not smoothed.
//!   - A text of both directions is read as Unicode's bidirectional
//!     algorithm reads it (truetypeshaping.library's `BidiLevels`), each
//!     chunk a paragraph of the text's `direction` - in a column, `ltr`
//!     reads from the top down and `rtl` from the bottom up - and a
//!     span's `unicode-bidi` the embedding, override or isolate it says
//!     round its characters; a column's upright span is read from the
//!     top down whatever its characters, an override of its own. Each stretch of one level is shaped in its
//!     direction - Arabic's letters joined - and the clusters of a chunk
//!     put in the order they are drawn; its `dx` and `dy` still add up
//!     in the order the characters are read, and its `text-anchor`'s
//!     start is its right end - in a column its lower end - where its
//!     `direction` is `rtl`.
//!
//! Since 1.24 `text-spacing-trim` drops the blank half of a fullwidth
//! bracket or dot beside another, as Chrome 159 drops it in an SVG text
//! - the text one line, each chunk's edges its own - in the font's
//! `halt` forms, upright in a column its `vhal` ones (`trim.zig`).
//!
//! A glyph's outline is read into the work block. Since 1.5 one of
//! more verbs or points than the block holds (`glyph_verbs`,
//! `glyph_points`) is read into room of its own: `ext` allocates it
//! for that glyph, as long as the outline says it has to be, and gets
//! it back once the glyph is in the path. Without the room the glyph
//! is left out and the rest of the text drawn.
//!
//! **Images** (since 1.3): an `image` whose `href` is a `data:` address
//! of a picture (`data.zig`) is drawn in its place as
//! `preserveAspectRatio` says, through vector.library's image paint,
//! read smoothly, or - `image-rendering` of pixels - at the pixel each
//! point falls in. Since 1.7 one of an SVG file is drawn as a document
//! of its own, `max_nesting` deep, and an `href` that names a file
//! (`address.zig`) is read from it: `ext` finds it from the place of the
//! picture's own file, and an address of a scheme that names no file,
//! `http:`, is not read. A document an `image` draws reads no file of
//! its own: a picture is the file it is, and its `data:` addresses.
//!
//! **Filters** (since 1.3, every primitive since 1.7; `filter.zig`): an
//! element with a `filter` is drawn on a layer of its own, its filters
//! run on it one after another by `FilterLayer`, and the result put
//! down inside the filter's region. Where the element's matrix turns or
//! slants it, or its region reaches past the canvas, the element is
//! drawn aside along its own axes first (`straighten`), so a filter
//! works along them and reads what lies past the canvas's edge. A
//! filter that comes to nothing draws nothing; one that cannot be read
//! leaves the element drawn without it.
//!
//! **Conditions** (since 1.7): an element with `requiredExtensions` -
//! none is had - or with a `systemLanguage` that names none of the
//! user's languages is not drawn; in a `switch` the first element whose
//! conditions hold is - since 1.19 as Chrome 158 chooses (`chooses`):
//! the first element of SVG's whose conditions hold where it has them
//! (`tested`), whatever it draws, a `title`, an empty `g` or a gradient
//! as well as a shape. Since 1.18 XHTML's and MathML's namespaces are
//! had, as Chrome has them, where a `foreignObject`'s content is drawn -
//! html.library 1.59 there to draw it (`ext.DrawsForeign`) -, a list of
//! nothing but those two (`extensionsNamed`); without it, none is, and a
//! `switch`'s fallback is drawn.
//!
//! **`foreignObject`** (since 1.18) draws nothing here: a file whose
//! drawn `foreignObject` holds something is drawn whole by html.library
//! where it is there (`svg.zig`), and the files html.library hands back
//! to be drawn hold them empty. One is chosen by a `switch` as any
//! element that draws is.
//!
//! **Not drawn** where they are, nor anything in them: `defs`, and the
//! elements drawn only where they are named - gradients, `symbol`,
//! `clipPath`, `mask`, `pattern`, `marker`, `style`, `filter` - and an
//! element of another namespace.
//!
//! Elements nested deeper than `max_depth` are not drawn, and clips and
//! masks inside one another deeper than `max_references` clip nothing.
//!
//! `vb` is anything with vector.library's calls by their names: the
//! library itself on the machine, its module straight on the host; `cb`
//! the same of css.library's.
//! `ext` is what the picture reads besides: fonts by their families and
//! their glyphs, the pictures of `data:` addresses, the memory for
//! a glyph the work block is too short for, and - since 1.18 - whether
//! a `foreignObject`'s content is drawn (`DrawsForeign`), which
//! `requiredExtensions` asks (`Without` has none of them).

const std = @import("std");
const sdk = @import("sdk");
const vector = sdk.vector;
pub const document = @import("document.zig");
/// An `image`'s `data:` address read: for an `ext` to decode a picture.
pub const data = @import("data.zig");
/// An `image`'s address of a file: for an `ext` to find it.
pub const address = @import("address.zig");
pub const entity = @import("entity.zig");
/// What a file whose `foreignObject` holds something is drawn by
/// html.library with (since 1.18): for the datatype, and the host's
/// tools, which do the same.
pub const foreign = @import("foreign.zig");
/// What a document names in other files, copied in (since 1.28).
pub const external = @import("external.zig");
const values = @import("values.zig");
/// The styles of the elements, worked out by css.library (since 1.9).
pub const styles = @import("styles.zig");
const filter_ = @import("filter.zig");
const loops = @import("loops.zig");
const text_ = @import("text.zig");
const trim_ = @import("trim.zig");
const css = sdk.css;
const truetype = sdk.truetype;
const tts = sdk.truetypeshaping;
const utf8 = sdk.utility.utf8;
const graphics = sdk.graphics;
const Document = document.Document;
const Name = document.Name;
const Tag = document.Tag;
const none = document.none;
const Matrix = vector.Matrix;
const Colour = vector.Colour;
const Length = values.Length;

pub const max_depth = 48;
pub const max_stops = 64;
pub const max_dashes = 32;
pub const max_hops = 16;
/// Clips and masks being made inside one another: a mask's content
/// masked again, a clip's shapes clipped.
pub const max_references = 8;
/// The most `use` elements drawn in one picture, however they nest.
pub const max_uses = 16384;
/// Points of a `polyline` or a `polygon` handed over at a time.
const chunk = 128;
/// The most characters of one `text` laid out, and the most clusters and
/// glyphs they come to; the rest are not drawn.
pub const max_characters = 1024;
pub const max_glyphs = 1024;
/// The most pieces of a `text`'s characters - its text nodes - and the
/// most bytes they hold.
pub const max_pieces = 128;
pub const max_text_bytes = 4096;
/// The most bytes of a `text` shaped at once, and the most glyphs they
/// come back as: a longer stretch is shaped in parts - no pair kerned
/// across the border of two - and one of more glyphs is not drawn.
pub const max_stretch = 512;
/// A chunk's characters in UTF-8, and the marks of up to two
/// embeddings each span opens and closes.
pub const bidi_room = max_characters * 4 + max_runs * 12;
pub const max_shaped = 512;
/// The most features a stretch is shaped with: its own four and the
/// end, and a `vert` on each stretch of characters set upright in it
/// down a column (since 1.23) - as many as its bytes can hold, one with
/// a turned one between each two.
pub const max_features = 5 + (max_stretch + 1) / 2;
/// The most spans of one `text` drawn - the text, its `tspan`s, `tref`s
/// and `textPath`s - and how deep they nest.
pub const max_runs = 64;
pub const max_span_depth = 8;
/// The most fonts one picture draws in, and the most families its
/// characters are looked for in that a font has no glyph for.
pub const max_faces = 16;
pub const max_fallbacks = 8;
/// The longest name of a fallback family.
pub const fallback_name = 31;
/// The verbs and points of one glyph's outline the work block holds; a
/// glyph of more is read into room of its own.
pub const glyph_verbs = 1024;
pub const glyph_points = 2048;
/// The most pictures the filters being run and the patterns being
/// painted hold at once (since 1.7).
pub const max_pictures = 16;
/// The most vertices a shape's markers are put at from the work block;
/// one of more has room of its own.
pub const max_vertices = 512;
/// The most markers being drawn inside one another.
const max_marker_depth = 4;
/// The most bytes of room asked for one glyph: what a 32-bit machine
/// can give in one piece.
const most_room = 0x7FFF_FFFF;
/// Room for a glyph the work block is too short for, as `ext.AllocRoom`
/// gives it and `ext.FreeRoom` takes it back.
pub const Room = []align(@alignOf(vector.Point)) u8;

/// A picture an `image` draws, as `ext.OpenImage` gives it: its pens,
/// 0xAARRGGBB and not premultiplied - or, for an SVG document, its text,
/// unpacked, which is drawn as shapes are - and whatever its giver
/// needs back to free it.
pub const Image = struct {
    pens: [*]const sdk.graphics.Pen = undefined,
    width: u32 = 0,
    height: u32 = 0,
    bytes_per_row: u32 = 0,
    /// An SVG document's text (since 1.7); its pens and size are none.
    document: ?[]u8 = null,
    handle: ?*anyopaque = null,
};

/// How deep SVG documents drawn as an `image` go inside one another.
const max_nesting = 4;

/// The blend mode each of a colour glyph's ways of putting a layer down
/// (`truetype.COMPOSE_*`) is.
const blend_of_compose = [_]u32{
    vector.BLEND_CLEAR,            vector.BLEND_COPY,         vector.BLEND_DESTINATION,      vector.BLEND_NORMAL,
    vector.BLEND_DESTINATION_OVER, vector.BLEND_SOURCE_IN,    vector.BLEND_DESTINATION_IN,   vector.BLEND_SOURCE_OUT,
    vector.BLEND_DESTINATION_OUT,  vector.BLEND_SOURCE_ATOP,  vector.BLEND_DESTINATION_ATOP, vector.BLEND_XOR,
    vector.BLEND_PLUS_LIGHTER,     vector.BLEND_SCREEN,       vector.BLEND_OVERLAY,          vector.BLEND_DARKEN,
    vector.BLEND_LIGHTEN,          vector.BLEND_COLOUR_DODGE, vector.BLEND_COLOUR_BURN,      vector.BLEND_HARD_LIGHT,
    vector.BLEND_SOFT_LIGHT,       vector.BLEND_DIFFERENCE,   vector.BLEND_EXCLUSION,        vector.BLEND_MULTIPLY,
    vector.BLEND_HUE,              vector.BLEND_SATURATION,   vector.BLEND_COLOUR,           vector.BLEND_LUMINOSITY,
};

comptime {
    if (blend_of_compose.len != truetype.COMPOSE_LUMINOSITY + 1) @compileError("a way of putting a layer down without its blend mode");
}

/// The paint of a colour glyph's step: its colour, or its gradient with
/// the stops that follow it put in `stops`; `foreground` for a colour
/// that is the text's.
fn brushOf(step: *const truetype.PaintStep, following: []const truetype.PaintStep, stops: [*]vector.Stop, foreground: vector.Colour) vector.Paint {
    if (step.brush == truetype.BRUSH_SOLID) return .{ .colour = stepColour(step, foreground) };
    for (following, 0..) |stop, nth| stops[nth] = .{ .offset = stop.offset, .colour = stepColour(&stop, foreground) };
    var paint = vector.Paint{
        .stops = stops,
        .stop_count = @intCast(following.len),
        .spread = switch (step.extend) {
            truetype.EXTEND_REPEAT => vector.SPREAD_REPEAT,
            truetype.EXTEND_REFLECT => vector.SPREAD_REFLECT,
            else => vector.SPREAD_PAD,
        },
    };
    switch (step.brush) {
        truetype.BRUSH_LINEAR => {
            paint.kind = vector.PAINT_LINEAR;
            paint.x1 = step.x0;
            paint.y1 = step.y0;
            paint.x2 = step.x1;
            paint.y2 = step.y1;
        },
        truetype.BRUSH_RADIAL => {
            paint.kind = vector.PAINT_RADIAL;
            paint.fx = step.x0;
            paint.fy = step.y0;
            paint.fr = step.r0;
            paint.cx = step.x1;
            paint.cy = step.y1;
            paint.r = step.r1;
        },
        else => {
            paint.kind = vector.PAINT_SWEEP;
            paint.cx = step.x0;
            paint.cy = step.y0;
            paint.start_angle = step.start_angle;
            paint.end_angle = step.end_angle;
        },
    }
    return paint;
}

fn stepColour(step: *const truetype.PaintStep, foreground: vector.Colour) vector.Colour {
    if (step.flags & truetype.STEPF_FOREGROUND != 0) return .{ .r = foreground.r, .g = foreground.g, .b = foreground.b, .a = foreground.a * step.alpha };
    return .{ .r = step.red, .g = step.green, .b = step.blue, .a = step.alpha };
}

/// Where two boxes overlap; null where they do not.
fn meet(box: vector.Rect, other: vector.Rect) ?vector.Rect {
    const left = @max(box.x, other.x);
    const top = @max(box.y, other.y);
    const right = @min(box.x + box.width, other.x + other.width);
    const bottom = @min(box.y + box.height, other.y + other.height);
    if (!(right > left) or !(bottom > top)) return null;
    return .{ .x = left, .y = top, .width = right - left, .height = bottom - top };
}

/// An `ext` of no fonts and no pictures: text and images are not drawn.
/// A `foreignObject`'s content is not, unless `foreign` says so (since
/// 1.18), as the tests have it.
pub const Without = struct {
    foreign: bool = false,

    pub fn OpenFace(_: *Without, _: [*:0]const u8, _: *const Want) ?*sdk.diskfont.OutlineFont {
        return null;
    }
    pub fn FindFamily(_: *Without, _: [*:0]const u8, _: [*]u8, _: u32) bool {
        return false;
    }
    pub fn GenericFamily(_: *Without, _: u32, _: [*]u8, _: u32) bool {
        return false;
    }
    pub fn FontAxes(_: *Without, _: *sdk.truetype.Outline, _: ?[*]sdk.truetype.Axis, _: u32) u32 {
        return 0;
    }
    pub fn CloseFace(_: *Without, _: *sdk.diskfont.OutlineFont) void {}
    pub fn FallbackFamily(_: *Without, _: u32, _: [*]u8, _: u32) bool {
        return false;
    }
    pub fn GlyphIndex(_: *Without, _: *sdk.truetype.Outline, _: u32) u32 {
        return 0;
    }
    pub fn UserLanguage(_: *Without, index: u32) ?[*:0]const u8 {
        return if (index == 0) "en" else null;
    }
    pub fn DrawsForeign(w: *Without) bool {
        return w.foreign;
    }
    pub fn ShapeText(_: *Without, _: *sdk.truetype.Outline, _: []const u8, _: u32, _: u32, _: ?[*]const tts.Feature, _: *tts.ShapedRun) i32 {
        return tts.TTSERR_NOMEM;
    }
    pub fn BidiLevels(_: *Without, _: []const u8, _: u32, _: []u8) i32 {
        return tts.TTSERR_NOMEM;
    }
    pub fn GlyphMetrics(_: *Without, _: *sdk.truetype.Outline, _: u32, _: *sdk.truetype.GlyphMetrics) bool {
        return false;
    }
    pub fn GlyphVerticalMetrics(_: *Without, _: *sdk.truetype.Outline, _: u32, _: *sdk.truetype.VerticalMetrics) bool {
        return false;
    }
    pub fn CharOrientation(_: *Without, _: u32) sdk.unicode.VerticalOrientation {
        return .rotated;
    }
    pub fn GlyphSegments(_: *Without, _: *sdk.truetype.Outline, _: u32, _: *sdk.truetype.Segments) i32 {
        return sdk.truetype.TRUETYPEERR_GLYPH;
    }
    pub fn FontMetrics(_: *Without, _: *sdk.truetype.Outline, _: *sdk.truetype.FontMetrics) void {}
    pub fn GlyphPaints(_: *Without, _: *sdk.truetype.Outline, _: u32, _: ?[*]sdk.truetype.PaintStep, _: u32) u32 {
        return 0;
    }
    pub fn GlyphPicture(_: *Without, _: *sdk.truetype.Outline, _: u32, _: *sdk.truetype.Picture) bool {
        return false;
    }
    pub fn GlyphDocument(_: *Without, _: *sdk.truetype.Outline, _: u32, _: *sdk.truetype.Document) bool {
        return false;
    }
    pub fn OpenImage(_: *Without, _: []const u8) ?Image {
        return null;
    }
    pub fn OpenImageBytes(_: *Without, _: []const u8) ?Image {
        return null;
    }
    pub fn CloseImage(_: *Without, _: Image) void {}
    pub fn AllocRoom(_: *Without, _: usize) ?Room {
        return null;
    }
    pub fn FreeRoom(_: *Without, _: Room) void {}
};

/// What drawing needs besides the document, in one block of the
/// caller's: it is too much for a stack.
pub const Work = struct {
    frames: [max_depth]Frame = undefined,
    stops: [max_stops]vector.Stop = undefined,
    dashes: [max_dashes]f32 = undefined,
    points: [chunk]vector.Point = undefined,
    verbs: [chunk]u8 = undefined,
    /// The styles worked out: the table of a small document, and what
    /// the walk that makes it needs (since 1.9).
    styling: styles.Scratch = undefined,
    /// A `text` laid out (since 1.7): its spans, its pieces of characters
    /// and their bytes, its characters, and the clusters and glyphs they
    /// are shaped into.
    runs: [max_runs]Run = undefined,
    pieces: [max_pieces]text_.Piece = undefined,
    text_bytes: [max_text_bytes]u8 = undefined,
    characters: [max_characters]Character = undefined,
    clusters: [max_glyphs]Cluster = undefined,
    glyphs: [max_glyphs]Glyph = undefined,
    /// A stretch of a `text` being shaped: its characters in UTF-8, the
    /// character of each byte, and the glyphs they come back as.
    stretch: [max_stretch]u8 = undefined,
    stretch_characters: [max_stretch]u16 = undefined,
    shaped: [max_shaped]tts.ShapedGlyph = undefined,
    /// The features the stretch is shaped with (since 1.23).
    features: [max_features]tts.Feature = undefined,
    /// A chunk's characters as the bidirectional levels are found for
    /// them (since 1.7): in UTF-8 with the marks of its spans'
    /// embeddings, the place of each character's first byte there, the
    /// level of each byte, and of each character.
    bidi_text: [bidi_room]u8 = undefined,
    bidi_levels: [bidi_room]u8 = undefined,
    bidi_starts: [max_characters]u16 = undefined,
    levels: [max_characters]u8 = undefined,
    /// The fonts opened, closed when the picture is drawn.
    faces: [max_faces]Face = undefined,
    /// The families a character no font of its span has is looked for
    /// in, as `FallbackFamily` names them (since 1.7).
    fallbacks: [max_fallbacks][fallback_name:0]u8 = undefined,
    /// One glyph's outline, as truetype.library gives it and moved; one
    /// that does not fit has room of its own.
    glyph_verbs: [glyph_verbs]u8 = undefined,
    glyph_points: [glyph_points]vector.Point = undefined,
    /// A filter being made (since 1.7); one made inside another's
    /// `feImage` has room of its own.
    filter: filter_.Built = undefined,
    /// What `feImage`s and patterns drew, given back once used.
    pictures: [max_pictures]Room = undefined,
    /// A shape's vertices, for its markers.
    vertices: [max_vertices]vector.Vertex = undefined,
    /// The references that close loops, dropped (since 1.7, `loops.zig`).
    dropped: [loops.max_dropped]loops.Dropped = undefined,
};

/// A character of a `text` laid out: its span, the place its spans give
/// it - null where none does - how far its `dx` and `dy` move it and its
/// `rotate` turns it, in degrees, and whether it starts a chunk.
const Character = struct {
    code: u32,
    run: u8,
    /// The font its glyph is in: its span's, or a fallback family's.
    face: u8,
    x: ?f32,
    y: ?f32,
    dx: f32,
    dy: f32,
    rotate: f32,
    starts: bool,
    /// Its blank half dropped by `text-spacing-trim` (since 1.24,
    /// `trim.zig`).
    trimmed: bool = false,
};

/// A cluster of glyphs - a character and its marks, or the letters of a
/// ligature - laid out: its glyphs, the character it starts at and its
/// span, how far it moves the next and how wide its widest glyph is, in
/// the text's units.
const Cluster = struct {
    first: u32,
    count: u32 = 0,
    character: u32,
    run: u8,
    /// The font its glyphs are in, and its units' size in the text's.
    face: u8,
    scale: f32,
    advance: f32 = 0,
    width: f32 = 0,
    /// Its font's ascent and descent, y up.
    ascent: f32,
    descent: f32,
    /// What `textLength` spaced it out by, and stretched it by.
    spacing: f32 = 0,
    stretch: f32 = 1,
    /// What `dx` and `dy` move it by, all added up.
    shift_x: f32 = 0,
    shift_y: f32 = 0,
    /// In vertical text, how far it is moved down the line before the
    /// line is turned.
    lift: f32 = 0,
    /// Placed apart from the one before - moved, turned, on a path, a
    /// chunk's first at a place of its own: a line under it breaks there.
    apart: bool = false,
    /// Past the ends of its path: not drawn.
    hidden: bool = false,
    /// Its bidirectional level: odd for one read from right to left.
    level: u8 = 0,
    /// Its units into the text's; and what its glyphs are drawn through
    /// first, a glyph upright in vertical text turned.
    matrix: Matrix = .{},
    inner: Matrix = .{},
};

/// A glyph of a cluster: where it is drawn from the cluster's place, in
/// the text's units.
const Glyph = struct { glyph: u32, x: f32, y: f32 };

/// A span of a `text` - the text itself, a `tspan`, a `tref`, a
/// `textPath` - as its characters are laid out and its glyphs drawn.
const Run = struct {
    style: Style,
    node: u32 = none,
    /// The span it is in; itself for the text.
    parent: u8 = 0,
    /// How many of its characters - its own and its spans' - have been
    /// laid out: which of its `x`, `y`, `dx`, `dy` and `rotate` the next
    /// takes.
    chars: u32 = 0,
    /// Its characters are counted but not drawn: it is not displayed, or
    /// a `textPath` with no path.
    hidden: bool = false,
    /// Its `x`, `y`, `dx`, `dy` and `rotate`, as its characters take
    /// them; a `textPath`'s positions are not taken.
    lists: [5]List = .{ .{}, .{}, .{}, .{}, .{} },
    /// The `textPath` its characters follow; `none` for none.
    path: u32 = none,
    /// The text is set in columns.
    vertical: bool = false,
    /// Into the work's faces; `no_face` for none.
    face: u8,
    /// Font units into the text's.
    scale: f32 = 0,
    /// The lean an italic is drawn with, and the stroke a bold, where the
    /// font has no face of its own for them.
    lean: f32 = 0,
    thicken: f32 = 0,
    /// Its font's measures in the text's units, y up: ascent, descent,
    /// x height, the middle of an underline and of a line through, how
    /// thick a line is, and how far a subscript is set down and a
    /// superscript up.
    ascent: f32 = 0,
    descent: f32 = 0,
    x_height: f32 = 0,
    under: f32 = 0,
    strike: f32 = 0,
    thickness: f32 = 0,
    sub: f32 = 0,
    super: f32 = 0,
    /// `letter-spacing` and `word-spacing`, in the text's units.
    letter: f32 = 0,
    word: f32 = 0,
    /// How far its spans' `baseline-shift`s raise it, and how far down
    /// its glyphs are drawn from the line, its baselines with them.
    raised: f32 = 0,
    baseline: f32 = 0,
    /// The spans whose paint draws its lines under, through and over it;
    /// `no_run` for none.
    lines: [3]u8 = .{ no_run, no_run, no_run },
    /// Its `textLength`, null for none; `lengthAdjust` stretching its
    /// glyphs to it.
    length: ?f32 = null,
    stretch_glyphs: bool = false,
};

/// A span's list of positions or of turns, read as its characters take
/// them: its text - empty for none, or for one that does not read
/// whole - where value `index` starts in it, and its last value.
const List = struct {
    text: []const u8 = "",
    at: usize = 0,
    index: u32 = 0,
    last: ?Length = null,

    /// The list read: empty, with no last value, when any of it is not
    /// a length - or, `numbers`, not a number.
    fn of(text: ?[]const u8, numbers: bool) List {
        const given = text orelse return .{};
        var scanner = values.Scanner{ .text = given };
        var last: ?Length = null;
        while (true) {
            scanner.skipSeparator();
            if (scanner.at >= given.len) break;
            const one = (if (numbers) numberLength(&scanner) else values.lengthAt(&scanner)) orelse return .{};
            last = one;
        }
        return .{ .text = given, .last = last };
    }

    /// Value `index`, null past the end; `index` only grows from one
    /// call to the next.
    fn valueAt(list: *List, index: u32) ?Length {
        if (list.text.len == 0) return null;
        var scanner = values.Scanner{ .text = list.text, .at = list.at };
        while (list.index < index) {
            scanner.skipSeparator();
            _ = values.lengthAt(&scanner) orelse return null;
            list.index += 1;
            list.at = scanner.at;
        }
        scanner.skipSeparator();
        return values.lengthAt(&scanner);
    }
};

/// A number with no unit, as a length.
fn numberLength(scanner: *values.Scanner) ?Length {
    const number = scanner.number() orelse return null;
    if (scanner.unit().len != 0) return null;
    return .{ .value = number };
}

const list_x = 0;
const list_y = 1;
const list_dx = 2;
const list_dy = 3;
const list_rotate = 4;

const no_run: u8 = 0xFF;
const line_under = 0;
const line_through = 1;
const line_over = 2;

const no_face: u8 = 0xFF;

/// A font opened for the picture: its family's file, the styles asked,
/// and what it is.
const Face = struct {
    /// Its family, as diskfont.library names its contents file.
    family: [face_name:0]u8 = @splat(0),
    family_len: u8 = 0,
    want: Want,
    /// Null for one that could not be opened, remembered as such.
    opened: ?*sdk.diskfont.OutlineFont,
    metrics: sdk.truetype.FontMetrics,
    /// The font has an `opsz` axis, so it is opened again at each size
    /// asked of it under `font-optical-sizing: auto`; and a `wght` axis,
    /// so it is drawn at the weight set on it and never thicker.
    optical: bool = false,
    weighted: bool = false,
    /// How it draws the characters `text-spacing-trim` sorts, across and
    /// down a column, found as they are met (since 1.24).
    trim: [2]trim_.FontData = .{ .{}, .{} },

    fn familyName(face: *const Face) []const u8 {
        return face.family[0..face.family_len];
    }
};

/// The longest name of a family a face is opened from.
pub const face_name = 63;

/// What a span asks of its font (since 1.7): the face nearest its
/// weight, width and slant, and the values on a variable font's axes -
/// the slant's own, then `font-variation-settings`, which win - with
/// `opsz` at the font's size before them when `optical` is not 0. What
/// `ext.OpenFace` is handed.
pub const Want = struct {
    weight: u16 = 400,
    stretch: u16 = 1000,
    italic: bool = false,
    /// The font's size, for `opsz`; 0 for none.
    optical: f32 = 0,
    axes: [max_axes]sdk.truetype.AxisValue = undefined,
    axis_count: u8 = 0,

    pub fn same(a: *const Want, b: *const Want) bool {
        if (a.weight != b.weight or a.stretch != b.stretch or a.italic != b.italic or a.optical != b.optical or a.axis_count != b.axis_count) return false;
        for (a.axes[0..a.axis_count], b.axes[0..b.axis_count]) |one, other| {
            if (one.tag != other.tag or one.value != other.value) return false;
        }
        return true;
    }

    /// Its axes as diskfont.library takes them: `opsz` first, then the
    /// rest, into `into`; how many.
    pub fn axesInto(want: *const Want, into: *[max_axes + 1]sdk.truetype.AxisValue) u32 {
        var count: u32 = 0;
        if (want.optical != 0) {
            into[0] = .{ .tag = sdk.truetype.tableTag("opsz"), .value = want.optical };
            count = 1;
        }
        for (want.axes[0..want.axis_count]) |axis| {
            into[count] = axis;
            count += 1;
        }
        return count;
    }
};

/// The most values a span sets on a variable font's axes: its slant's,
/// and `font-variation-settings`' own.
pub const max_axes = 1 + text_.max_variations;

/// What a span of `style` asks of its font: its weight, width and
/// slant; `opsz` at its size under `font-optical-sizing: auto`; `slnt`
/// at -12 for `oblique` and `ital` at 1 for `italic`, as a variable
/// font is slanted for them; then `font-variation-settings`.
fn wantOf(style: *const Style) Want {
    var want = Want{ .weight = style.weight, .stretch = style.stretch, .italic = style.italic };
    if (style.optical) want.optical = style.font_size;
    if (style.oblique) {
        want.axes[0] = .{ .tag = sdk.truetype.tableTag("slnt"), .value = -12 };
        want.axis_count = 1;
    } else if (style.italic) {
        want.axes[0] = .{ .tag = sdk.truetype.tableTag("ital"), .value = 1 };
        want.axis_count = 1;
    }
    for (style.variations) |axis| {
        if (want.axis_count == max_axes) break;
        want.axes[want.axis_count] = .{ .tag = sdk.truetype.tableTag(&axis.tag), .value = axis.value };
        want.axis_count += 1;
    }
    return want;
}

/// A group being drawn: its element, its style, its matrix.
/// A shape whose markers are drawn: their context element. `base` is
/// the frame their content starts at.
const Marked = struct {
    style: *const Style,
    matrix: Matrix,
    node: u32,
    viewport: [2]f32,
    base: usize,
};

/// The element `context-fill` and `context-stroke` are of: its style,
/// its units into pixels, its node and the viewport it is in; the frame
/// it is found at and the markers open there.
const Context = struct {
    style: *const Style,
    matrix: Matrix,
    node: u32,
    viewport: [2]f32,
    depth: usize,
    level: u32,
};

/// What `beginAside` set up: pens of their own and a canvas on them, and
/// the canvas drawn on before.
/// The path drawn before, when the aside has one of its own.
const Aside = struct { room: Room, canvas: *vector.Canvas, saved: *vector.Canvas, saved_size: [2]u32, saved_path: ?*vector.Path, saved_box: ?vector.Rect };

/// An element drawn aside for its filters (`straighten`): the aside, its
/// size, and the canvas's pixels into its.
const Straight = struct { aside: Aside, into: Matrix, width: u32, height: u32 };

const Frame = struct {
    node: u32,
    style: Style,
    matrix: Matrix,
    /// The width and height percentages are of.
    viewport: [2]f32,
    /// A layer pushed for its opacity, to be put down when it ends.
    layered: bool = false,
    /// A `switch`, and whether it has drawn its one.
    choosing: bool = false,
    chosen: bool = false,
    /// A `use`: the element it names, its one child; `none` otherwise.
    use: u32 = none,
    /// Its children's entries in the styles' table: a child's number
    /// plus this - not 0 in a `use`'s instance (since 1.9).
    delta: u32 = 0,
    /// Clips and masks pushed for it, to be popped when it ends.
    clips: u8 = 0,
    /// Its filters run on its layer before it is put down.
    filtered: bool = false,
    /// Its filters run aside, its matrix's turn and slant taken out.
    straight: ?Straight = null,
    /// Its own units into pixels, before its viewport's, and the
    /// viewport they are in: what its filters are made in.
    space: Matrix = .{},
    outer: [2]f32 = .{ 0, 0 },
};

const Style = struct {
    // Inherited.
    fill: values.Paint = .{ .colour = .{} },
    fill_opacity: f32 = 1,
    fill_rule: u32 = vector.RULE_NONZERO,
    stroke: values.Paint = .none,
    stroke_opacity: f32 = 1,
    stroke_width: Length = .{ .value = 1 },
    cap: u32 = vector.CAP_BUTT,
    join: u32 = vector.JOIN_MITER,
    miter_limit: f32 = 4,
    /// The dash lengths, none for none.
    dashes: []const css.LengthPercentage = &.{},
    dash_offset: Length = .{ .value = 0 },
    colour: Colour = .{},
    visible: bool = true,
    clip_rule: u32 = vector.RULE_NONZERO,
    /// `paint-order` puts the stroke under the fill (SVG 2; since 1.3),
    /// and the markers - since 1.7 - under both, or between them.
    stroke_first: bool = false,
    /// `vector-effect: non-scaling-stroke` (since 1.27): its stroke as
    /// wide as it says on the screen, whatever its transform.
    non_scaling: bool = false,
    markers_at: MarkersAt = .last,
    /// The markers, their addresses (`#id`); empty for none (since 1.7).
    marker_start: []const u8 = "",
    marker_mid: []const u8 = "",
    marker_end: []const u8 = "",
    /// `shape-rendering: crispEdges` or `optimizeSpeed` - edges not
    /// smoothed, the faster way -, `image-rendering` of pixels, and
    /// `color-interpolation: linearRGB` (since 1.7).
    aliased: bool = false,
    /// `text-rendering: optimizeSpeed` (since 1.7): a text's edges not
    /// smoothed - `shape-rendering` is the shapes' alone.
    text_aliased: bool = false,
    nearest: bool = false,
    linear_gradients: bool = false,
    // Text's (since 1.3), inherited.
    font_family: []const css.Family = &.{},
    font_size: f32 = 16,
    weight: u16 = 400,
    italic: bool = false,
    /// `font-style: oblique`, `italic` set with it; `font-stretch` in
    /// tenths of a percent; `font-variation-settings`' axes; and
    /// `font-optical-sizing: auto` (since 1.7).
    oblique: bool = false,
    stretch: u16 = 1000,
    variations: []const css.AxisSetting = &.{},
    optical: bool = true,
    anchor: Anchor = .start,
    letter_spacing: Length = .{ .value = 0 },
    word_spacing: Length = .{ .value = 0 },
    /// `decoration_*`: lines drawn with the text, those of the spans it
    /// is in with them.
    decoration: u8 = 0,
    /// `dominant-baseline`, `writing-mode` set in columns, `font-kerning`
    /// and `font-variant: small-caps` (since 1.7).
    dominant: Baseline = .auto,
    vertical: bool = false,
    /// `text-orientation` (since 1.7), set in a style.
    orientation: Orientation = .mixed,
    kerning: bool = true,
    small_caps: bool = false,
    /// White space kept as it is.
    preserve: bool = false,
    /// `direction: rtl` (since 1.7).
    rtl: bool = false,
    /// The language the text is in (`xml:lang`), as the tag fonts list
    /// it under; 0 for none said, or one no tag is known for.
    language: u32 = 0,
    /// `text-spacing-trim` (since 1.24, `trim.zig`).
    spacing_trim: css.TextSpacingTrim = .normal,
    /// `text-shadow` (since 1.25), in the cascade's memory.
    text_shadows: []const css.Shadow = &.{},
    // Not inherited.
    opacity: f32 = 1,
    shown: bool = true,
    /// The `filter`'s list; none for none.
    filter: []const css.Filter = &.{},
    /// The `clip-path` and the `mask` it is drawn through, their
    /// addresses (`#id`); empty for none.
    clip: []const u8 = "",
    mask: []const u8 = "",
    /// A `clip-path` of a basic shape or a box alone (since 1.11); null
    /// for none.
    clip_shape: ?*const css.ClipPath = null,
    /// A `mask` by its coverage, not its luminance.
    mask_alpha: bool = false,
    /// Whether a viewport shows what is drawn outside it: SVG 2's sheet
    /// of the system's clips a nested `svg`, a `symbol` and a `marker`
    /// unless told (since 1.9).
    overflow_visible: bool = true,
    /// `mix-blend-mode` and `isolation` (since 1.7).
    blend: u32 = vector.BLEND_NORMAL,
    isolate: bool = false,
    /// The decoration lines the element says itself, `alignment-baseline`,
    /// `baseline-shift` and `unicode-bidi` (since 1.7).
    decoration_own: u8 = 0,
    alignment: Baseline = .auto,
    shift: Shift = .none,
    bidi: Bidi = .normal,

    /// What a child starts from.
    fn inherited(parent: *const Style) Style {
        var s = parent.*;
        s.opacity = 1;
        s.shown = true;
        s.filter = &.{};
        s.clip = "";
        s.mask = "";
        s.mask_alpha = false;
        s.overflow_visible = true;
        s.blend = vector.BLEND_NORMAL;
        s.isolate = false;
        s.decoration_own = 0;
        s.alignment = .auto;
        s.shift = .none;
        s.bidi = .normal;
        return s;
    }
};

const Anchor = enum { start, middle, end };

/// What `unicode-bidi` makes of a span (since 1.7): nothing, an
/// embedding, an isolate, an override, an isolate whose inside is
/// overridden, or an isolate of the direction of its first letter.
const Bidi = enum { normal, embed, isolate, override, isolate_override, plaintext };

/// How a column's glyphs stand (`text-orientation`): the ideographs,
/// kana and the like upright and the rest turned with the line, every
/// glyph upright, or every glyph turned.
const Orientation = enum { mixed, upright, sideways };

/// The baseline a span is set on: `auto` and `baseline` the alphabetic,
/// `before` and `after` the edges of its font's ascent and descent.
const Baseline = enum { auto, baseline, alphabetic, ideographic, hanging, mathematical, central, middle, before, after };

/// A `baseline-shift`: none, a font's sub- or superscript, or a length.
const Shift = union(enum) { none, sub, super, length: Length };

/// Where `paint-order` puts the markers among the fill and the stroke.
const MarkersAt = enum { first, between, last };

const decoration_under: u8 = 1;
const decoration_through: u8 = 2;
const decoration_over: u8 = 4;

/// The size an SVG file gives its picture, in pixels, and what takes its
/// units into them.
pub const Intrinsic = struct {
    width: f32,
    height: f32,
    /// The `viewBox` into the picture's width and height.
    view: Matrix,
    /// What the outermost element's percentages are of.
    viewport: [2]f32,
    /// A `viewBox` of no width or no height: nothing is drawn, as SVG
    /// 2's 8.6 has it (since 1.10).
    empty: bool = false,
};

/// What CSS sizes an SVG picture by (CSS Images 4's 5.2, SVG 2's 8.2):
/// the root's `width` and `height` where each is a length, not a
/// percentage, more than 0; its ratio theirs where it has both, else its
/// `viewBox`'s, else none.
pub const Natural = struct {
    width: ?f32 = null,
    height: ?f32 = null,
    ratio: ?f32 = null,
};

pub fn natural(doc: *const Document) Natural {
    var n = Natural{ .width = absolute(doc.get(0, .width)), .height = absolute(doc.get(0, .height)) };
    if (n.width != null and n.height != null) {
        n.ratio = n.width.? / n.height.?;
    } else if (viewBox(doc.get(0, .viewBox))) |b| {
        n.ratio = b.width / b.height;
    }
    return n;
}

/// The picture drawn into a box `width` by `height` (`PDTA_ViewportWidth`
/// and `-Height`, since 1.10), as CSS Images 4 draws an SVG picture at
/// its concrete size: the box its viewport, the root's own `width` and
/// `height` given way. Its `viewBox` is fitted into it as its
/// `preserveAspectRatio` says. Without one it is drawn through the one
/// Blink makes such a root (`synthesized`, since 1.19): its `width` by
/// its `height` stretched to the box, whatever its
/// `preserveAspectRatio` - a root of a width and a height of its own is
/// stretched from them, each side apart, one of neither drawn a unit a
/// pixel -, its percentages of that box. Until 1.19 one with both was
/// fitted from them as its `preserveAspectRatio` says, and one with a
/// side alone not scaled.
pub fn intrinsicIn(doc: *const Document, width: f32, height: f32) Intrinsic {
    const given = viewBox(doc.get(0, .viewBox));
    const made = synthesized(doc, width, height);
    // One of no size Blink draws a unit a pixel.
    const box = given orelse made orelse vector.Rect{ .width = width, .height = height };
    const aspect = if (given != null) doc.get(0, .preserveAspectRatio) orelse "" else "none";
    const view = viewBoxMatrix(box, aspect, width, height);
    return .{
        .width = width,
        .height = height,
        .view = transformed(doc, view, width, height),
        .viewport = .{ box.width, box.height },
        .empty = zeroViewBox(doc.get(0, .viewBox)),
    };
}

/// The `viewBox` Blink makes the root of an SVG picture without one, the
/// picture drawn into a box `width` by `height` (since 1.19; its
/// `SVGSVGElement::CurrentViewBoxRect`): at 0 0, the root's `width` and
/// `height` - a percentage of the box's side, the side itself where it
/// has none. Drawn with a `preserveAspectRatio` of none: stretched to
/// the box. Null where a side is 0 or less - a box of no size, which
/// Blink draws through no matrix: a unit a pixel (Chrome 158, checked
/// 2026-12-12).
pub fn synthesized(doc: *const Document, width: f32, height: f32) ?vector.Rect {
    const w = sideIn(doc.get(0, .width), .x, width, height);
    const h = sideIn(doc.get(0, .height), .y, width, height);
    if (!(w > 0) or !(h > 0)) return null;
    return .{ .width = w, .height = h };
}

/// The root's `zoom` as `doc`'s styles give it for `media`, its styles
/// worked out in `work` and let go; 1 where they cannot be (since 1.22).
pub fn rootZoomOf(ext: anytype, cb: anytype, doc: *const Document, work: *Work, media: styles.Media) f32 {
    var table = styles.build(cb, ext, doc, &work.styling, media);
    defer table.dispose(cb, ext);
    const computed = table.get(0) orelse return 1;
    const z = computed.box.zoom;
    if (!(z > 0) or !std.math.isFinite(z)) return 1;
    return z;
}

/// A picture `full` large made `zoom` times larger across where the
/// root's `width` is its own - not a percentage, not left out -, and
/// down where its `height` is: the size Chrome 159 shows an SVG document
/// of a root so zoomed at, what it draws scaled with it (since 1.22). A
/// side left to the picture is drawn zoomed as one in a picture is
/// (`Painter.rootZoom`). Within `max_side`.
pub fn zoomedSize(doc: *const Document, full: [2]u32, zoom: f32) [2]u32 {
    if (zoom == 1) return full;
    var out = full;
    for ([_]Name{ .width, .height }, &out) |name, *side| {
        if (sizedByPicture(doc.get(0, name))) continue;
        const v = @round(@as(f32, @floatFromInt(side.*)) * zoom);
        side.* = @intFromFloat(@max(1, @min(v, @as(f32, max_side))));
    }
    return out;
}

/// Whether a root's `width` or `height` leaves the side to the picture:
/// none, or a percentage of it (`Painter.rootZoom`).
fn sizedByPicture(text: ?[]const u8) bool {
    const l = values.length(text orelse return true) orelse return true;
    return l.percent;
}

fn sideIn(text: ?[]const u8, axis: values.Axis, width: f32, height: f32) f32 {
    const whole = if (axis == .x) width else height;
    const l = values.length(text orelse return whole) orelse return whole;
    const v = l.resolve(axis, .{ width, height });
    return @max(v, 0);
}

/// The root's `transform` (SVG 2) applied after `view`, about its
/// `transform-origin` - by default the middle of the picture, `w` by `h`.
fn transformed(doc: *const Document, view: Matrix, w: f32, h: f32) Matrix {
    const text = doc.get(0, .transform) orelse return view;
    const m = values.transform(text) orelse return view;
    const origin = originOf(doc.get(0, .@"transform-origin") orelse "50% 50%", .{ w, h }) orelse [2]f32{ w / 2, h / 2 };
    return Matrix.translate(origin[0], origin[1]).then(m).then(Matrix.translate(-origin[0], -origin[1])).then(view);
}

/// A `viewBox` of four numbers whose width or height is 0 and neither
/// below: one that disables the drawing.
fn zeroViewBox(text: ?[]const u8) bool {
    var s = values.Scanner{ .text = text orelse return false };
    var v: [4]f32 = undefined;
    for (&v, 0..) |*n, i| {
        if (i > 0) s.skipSeparator();
        n.* = s.number() orelse return false;
    }
    return s.done() and v[2] >= 0 and v[3] >= 0 and (v[2] == 0 or v[3] == 0);
}

/// The root's `width` and `height`; what one leaves out comes from the
/// `viewBox`'s shape, and without one from CSS's 300 by 150. Its
/// `transform` (SVG 2; since 1.7) is applied after the `viewBox`, about
/// its `transform-origin` - by default the middle of its size.
pub fn intrinsic(doc: *const Document) Intrinsic {
    const box = viewBox(doc.get(0, .viewBox));
    var width = absolute(doc.get(0, .width));
    var height = absolute(doc.get(0, .height));
    if (box) |b| {
        if (width == null and height == null) {
            width = b.width;
            height = b.height;
        } else if (width == null) {
            width = height.? * b.width / b.height;
        } else if (height == null) {
            height = width.? * b.height / b.width;
        }
    }
    const w = width orelse 300;
    const h = height orelse 150;
    const view: Matrix = if (box) |given| viewBoxMatrix(given, doc.get(0, .preserveAspectRatio) orelse "", w, h) else .{};
    return .{
        .width = w,
        .height = h,
        .view = transformed(doc, view, w, h),
        .viewport = if (box) |b| .{ b.width, b.height } else .{ w, h },
        .empty = zeroViewBox(doc.get(0, .viewBox)),
    };
}

fn absolute(text: ?[]const u8) ?f32 {
    const l = values.length(text orelse return null) orelse return null;
    if (l.percent or l.ofPage() or !(l.value > 0)) return null;
    return l.value;
}

/// A `viewBox`: four numbers, its width and height more than 0.
fn viewBox(text: ?[]const u8) ?vector.Rect {
    var s = values.Scanner{ .text = text orelse return null };
    var v: [4]f32 = undefined;
    for (&v, 0..) |*n, i| {
        if (i > 0) s.skipSeparator();
        n.* = s.number() orelse return null;
    }
    if (!s.done() or !(v[2] > 0) or !(v[3] > 0)) return null;
    return .{ .x = v[0], .y = v[1], .width = v[2], .height = v[3] };
}

/// The `viewBox` fitted into `width` by `height` as `preserveAspectRatio`
/// says: stretched, or scaled the same both ways to fit inside (`meet`,
/// the default) or to cover (`slice`), and moved to one side, the middle
/// or the other.
fn viewBoxMatrix(box: vector.Rect, aspect: []const u8, width: f32, height: f32) Matrix {
    var s = values.Scanner{ .text = aspect };
    var align_word = s.word();
    if (values.eqlLower(align_word, "defer")) align_word = s.word();
    const slice = values.eqlLower(s.word(), "slice");
    var sx = width / box.width;
    var sy = height / box.height;
    if (align_word.len != 0 and values.eqlLower(align_word, "none")) {
        return Matrix.scale(sx, sy).then(Matrix.translate(-box.x, -box.y));
    }
    const scale = if (slice) @max(sx, sy) else @min(sx, sy);
    sx = scale;
    sy = scale;
    // xMinYMin ... xMaxYMax; anything else is xMidYMid.
    var ax: f32 = 0.5;
    var ay: f32 = 0.5;
    if (align_word.len == 8) {
        ax = position(align_word[1..4]) orelse 0.5;
        ay = position(align_word[5..8]) orelse 0.5;
    }
    const tx = (width - box.width * sx) * ax;
    const ty = (height - box.height * sy) * ay;
    return Matrix.translate(tx, ty).then(Matrix.scale(sx, sy)).then(Matrix.translate(-box.x, -box.y));
}

fn position(word: []const u8) ?f32 {
    if (std.mem.eql(u8, word, "Min")) return 0;
    if (std.mem.eql(u8, word, "Mid")) return 0.5;
    if (std.mem.eql(u8, word, "Max")) return 1;
    return null;
}

/// The largest a picture is drawn, either way, in pixels.
pub const max_side = 16384;

/// The size the file gives, in whole pixels, made smaller to fit in
/// `max_side` either way.
pub fn fullSize(size: Intrinsic) [2]u32 {
    return wantedSize(size, 0, 0);
}

/// The size a program wants (`PDTA_WantedWidth`, `PDTA_WantedHeight`; 0
/// for not given): the file's shape fitted inside both, or scaled to the
/// one given, or the file's own size without either - in whole pixels,
/// and made smaller to fit in `max_side` either way.
pub fn wantedSize(size: Intrinsic, wanted_width: u32, wanted_height: u32) [2]u32 {
    const ww: f32 = @floatFromInt(@min(wanted_width, max_side));
    const wh: f32 = @floatFromInt(@min(wanted_height, max_side));
    const by: f32 = if (wanted_width != 0 and wanted_height != 0)
        @min(ww / size.width, wh / size.height)
    else if (wanted_width != 0)
        ww / size.width
    else if (wanted_height != 0)
        wh / size.height
    else
        1;
    var w = size.width * by;
    var h = size.height * by;
    const side = @max(w, h);
    if (side > max_side) {
        w = w * max_side / side;
        h = h * max_side / side;
    }
    return .{ @max(1, @as(u32, @intFromFloat(@round(@min(w, max_side))))), @max(1, @as(u32, @intFromFloat(@round(@min(h, max_side))))) };
}

/// What the document is drawn through to come out `width` by `height`
/// pixels: the root's units into its size, and that stretched to them.
pub fn baseMatrix(size: Intrinsic, width: u32, height: u32) Matrix {
    const sx = @as(f32, @floatFromInt(width)) / size.width;
    const sy = @as(f32, @floatFromInt(height)) / size.height;
    return Matrix.scale(sx, sy).then(size.view);
}

/// The document drawn onto `canvas`, `path` the one every shape is built
/// in. `base` takes the root's units to pixels: the picture's size over
/// its intrinsic one, then `Intrinsic.view`.
pub fn draw(vb: anytype, ext: anytype, cb: anytype, doc: *const Document, canvas: *vector.Canvas, size: [2]u32, path: *vector.Path, work: *Work, base: Matrix, viewport: [2]f32, media: styles.Media) void {
    var p = Painter(@TypeOf(vb), @TypeOf(ext), @TypeOf(cb)){ .vb = vb, .ext = ext, .cb = cb, .media = media, .doc = doc, .canvas = canvas, .size = size, .path = path, .work = work };
    p.walk(base, viewport);
    p.closeFaces();
    p.table.dispose(cb, ext);
}

fn Painter(comptime VB: type, comptime EXT: type, comptime CB: type) type {
    return struct {
        const P = @This();

        vb: VB,
        ext: EXT,
        /// css.library, or what has its calls by their names (since 1.9).
        cb: CB,
        /// What the styles are worked out for, and the table of them.
        media: styles.Media,
        table: styles.Table = .{},
        doc: *const Document,
        canvas: *vector.Canvas,
        path: *vector.Path,
        work: *Work,
        /// The frame drawn in now.
        depth: usize = 0,
        /// Clips and masks being made, one inside another.
        references: u32 = 0,
        /// `use` elements drawn so far.
        uses: u32 = 0,
        /// How many of the work's faces are open.
        face_count: u32 = 0,
        /// How many fallback families the work names; null until they
        /// are first asked for.
        fallback_count: ?u32 = null,
        /// The canvas's width and height in pixels: the one drawn on now.
        size: [2]u32,
        /// Filters being made only to see whether they come to anything:
        /// an `feImage` draws nothing for them.
        checking_filters: u32 = 0,
        /// The font size of the element whose lengths are being read:
        /// what an `em` of them is.
        em: f32 = 16,
        /// The box a paint of the box's units is of while a `text` is
        /// drawn: the whole text's, not the path's (since 1.7).
        paint_box: ?vector.Rect = null,
        /// The colour a `text`'s shadow is painted in while it is drawn
        /// (`drawText`, since 1.25): its fill and its stroke in it.
        shadow: ?vector.Colour = null,
        /// Which laying out of a text the work holds.
        laid_serial: u32 = 0,
        /// How many documents drawn as an `image` this one is inside.
        nesting: u32 = 0,
        /// What the element whose box is being found (`boundsOf`) is drawn
        /// through: the size its texts' fonts are drawn at (since 1.20).
        bounds_space: Matrix = .{},
        /// What css.library measures the fonts of CSS's units with: the
        /// picture's own fonts (since 1.20).
        font_hook: css.FontHook = undefined,
        /// A `text` drawn into a `clipPath`'s coverage: its glyphs filled
        /// by this rule, whatever its paints (since 1.7).
        clipping: ?u32 = null,
        /// How many of the work's dropped references there are.
        dropped_count: u32 = 0,
        /// Filters being made one inside another, the first in the work.
        filter_depth: u32 = 0,
        /// How many of the work's pictures are held.
        picture_count: u32 = 0,
        /// Markers being drawn, one inside another, and the shape each is
        /// on: what their `context-fill` and `context-stroke` are of.
        markers: [max_marker_depth]u32 = undefined,
        marked: [max_marker_depth]Marked = undefined,
        marker_depth: u32 = 0,

        fn walk(p: *P, unzoomed: Matrix, unzoomed_viewport: [2]f32) void {
            p.prepare();
            var base = unzoomed;
            var viewport = unzoomed_viewport;
            p.rootZoom(&base, &viewport);
            const frames = &p.work.frames;
            const root_default = Style{};
            const root_style = p.styleOf(0, 0, &root_default);
            if (!root_style.shown or !p.conditionsHold(0)) return;
            // A width or a height of none disables the drawing.
            for ([_]Name{ .width, .height }) |name| {
                const given = values.length(p.doc.get(0, name) orelse continue) orelse continue;
                if (!(given.value > 0)) return;
            }
            const filtered = p.filterBy(&root_style, 0, base, viewport);
            if (filtered == .hidden) return;
            p.background();
            frames[0] = .{ .node = 0, .style = root_style, .matrix = base, .viewport = viewport };
            p.depth = 0;
            p.enter(&frames[0], base, viewport, null, filtered);
            p.drawFrom(0);
        }

        /// The root's `zoom` (since 1.20), as Chrome 159 zooms the root
        /// of an SVG picture: its user units scaled by it across where
        /// the picture's width is its viewport's - no `viewBox`, its
        /// `width` a percentage or none -, and so down; its viewport that
        /// many times smaller there. A root of a `viewBox`, or of a width
        /// and a height of its own, is drawn the same whatever its zoom:
        /// fitted into the picture all the same.
        fn rootZoom(p: *P, base: *Matrix, viewport: *[2]f32) void {
            const computed = p.table.get(0) orelse return;
            const z = computed.box.zoom;
            if (z == 1 or !(z > 0) or !std.math.isFinite(z)) return;
            if (viewBox(p.doc.get(0, .viewBox)) != null) return;
            const across: f32 = if (sizedByPicture(p.doc.get(0, .width))) z else 1;
            const down: f32 = if (sizedByPicture(p.doc.get(0, .height))) z else 1;
            if (across == 1 and down == 1) return;
            base.* = base.then(Matrix.scale(across, down));
            viewport.* = .{ viewport[0] / across, viewport[1] / down };
        }

        /// The styles worked out (`styles.zig`), and the references that
        /// close loops found.
        fn prepare(p: *P) void {
            p.font_hook = .{ .function = &measureFont, .data = p };
            var media = p.media;
            media.font_hook = &p.font_hook;
            p.table = styles.build(p.cb, p.ext, p.doc, &p.work.styling, media);
            p.findLoops();
        }

        /// The references that close loops found, for `styleOf` to drop;
        /// none looked for in a document without resources, or without
        /// the room.
        fn findLoops(p: *P) void {
            const nodes = p.doc.nodes;
            for (nodes) |node| {
                switch (node.tag) {
                    .clipPath, .mask, .pattern, .filter, .marker => break,
                    else => {},
                }
            } else return;
            const room = p.ext.AllocRoom(nodes.len) orelse return;
            defer p.ext.FreeRoom(room);
            p.dropped_count = loops.find(p, room[0..nodes.len], &p.work.dropped);
        }

        /// What of `node`'s style a dropped reference names none: of
        /// its own, `styleOf`'s, the properties not inherited; with
        /// `paints` - a shape being drawn - its paints and markers too,
        /// which what is inside an element still inherits whole.
        fn dropLoops(p: *P, node: u32, style: *Style, paints: bool) void {
            for (p.work.dropped[0..p.dropped_count]) |dropped| {
                if (dropped.node != node) continue;
                switch (dropped.name) {
                    .@"clip-path" => {
                        style.clip = "";
                        style.clip_shape = null;
                    },
                    .mask => style.mask = "",
                    .filter => style.filter = &.{},
                    .fill => if (paints) {
                        style.fill = .none;
                    },
                    .stroke => if (paints) {
                        style.stroke = .none;
                    },
                    .@"marker-start" => if (paints) {
                        style.marker_start = "";
                    },
                    .@"marker-mid" => if (paints) {
                        style.marker_mid = "";
                    },
                    .@"marker-end" => if (paints) {
                        style.marker_end = "";
                    },
                    else => {},
                }
            }
        }

        /// Whether `node`'s reference by `name` is dropped.
        pub fn isDropped(p: *P, node: u32, name: Name) bool {
            for (p.work.dropped[0..p.dropped_count]) |dropped| {
                if (dropped.node == node and dropped.name == name) return true;
            }
            return false;
        }

        /// The root's `background-color` (since 1.7) - over its `viewBox`
        /// until 1.10, over all of the picture since -, under all it
        /// draws and none of its opacity or filters.
        fn background(p: *P) void {
            const root = p.table.get(0) orelse return;
            const given = root.background.color;
            if (!given.current and given.alpha == 0) return;
            const paint = vector.Paint{ .colour = values.fromComputed(given, values.fromComputed(root.text.color, .{})) };
            // The canvas's, as a browser paints the root's: all of the
            // picture, past its `viewBox` too (since 1.10).
            const box = vector.Rect{ .width = @floatFromInt(p.size[0]), .height = @floatFromInt(p.size[1]) };
            p.vb.ClearPath(p.path);
            p.vb.AddRect(p.path, &box, 0, 0);
            _ = p.vb.FillPath(p.canvas, p.path, &Matrix{}, &paint, vector.RULE_NONZERO);
        }

        /// Whether `node`'s conditions hold: the extensions it asks for
        /// are had (`extensionsHad`), and a `systemLanguage` names one of
        /// the user's languages, or one of its dialects (`en` is
        /// `en-US`'s).
        fn conditionsHold(p: *P, node: u32) bool {
            if (p.doc.get(node, .requiredExtensions)) |list| {
                if (!extensionsNamed(list) or !p.ext.DrawsForeign()) return false;
            }
            const list = p.doc.get(node, .systemLanguage) orelse return true;
            var tags = std.mem.tokenizeAny(u8, list, ",");
            while (tags.next()) |one| {
                const tag = values.trim(one);
                if (tag.len == 0) continue;
                var index: u32 = 0;
                while (p.ext.UserLanguage(index)) |code| : (index += 1) {
                    const own = std.mem.span(code);
                    if (own.len == 0 or own.len > tag.len) continue;
                    if (!values.eqlLower(tag[0..own.len], own)) continue;
                    if (own.len == tag.len or tag[own.len] == '-') return true;
                }
            }
            return false;
        }

        /// Whether a `switch` chooses its child `node` where none before
        /// it was, as Chrome 158 chooses one (since 1.19): an element of
        /// SVG's - not text, nor one of another namespace - whose
        /// conditions hold where it has them (`tested`); one without
        /// them - a `title`, a gradient, a `clipPath`, a name SVG does
        /// not have - whatever they say. What it draws is not asked: an
        /// empty `g`, a `title`, one not shown is chosen, and the switch
        /// draws nothing. Until 1.19 it was the first of those that
        /// draw, a shape, a group, a `text` ..., whose conditions held.
        fn chooses(p: *P, node: u32) bool {
            const tag = p.doc.nodes[node].tag;
            if (tag == .other or tag == .@"#text") return false;
            return !tested(tag) or p.conditionsHold(node);
        }

        /// The children of the frame at `base` drawn, and it ended. A
        /// mask's content is drawn the same way, in the frames above the
        /// one it is for.
        fn drawFrom(p: *P, base: usize) void {
            const frames = &p.work.frames;
            var depth = base;
            p.depth = depth;
            // A frame of one element drawn on its own: that one alone.
            var child = if (frames[base].use != none) frames[base].use else p.doc.nodes[frames[base].node].first_child;
            while (true) {
                if (child == none) {
                    const ending = &frames[depth];
                    p.leave(ending);
                    if (depth == base) return;
                    depth -= 1;
                    p.depth = depth;
                    child = if (frames[depth].use != none) none else p.doc.nodes[ending.node].next;
                    continue;
                }
                const node = child;
                const top = &frames[depth];
                child = if (top.use != none) none else p.doc.nodes[node].next;
                const tag = p.doc.nodes[node].tag;
                if (top.choosing) {
                    if (top.chosen or !p.chooses(node)) continue;
                    top.chosen = true;
                } else if (!p.conditionsHold(node)) continue;
                switch (tag) {
                    .g, .a, .@"switch", .svg, .symbol, .use => {
                        if (depth + 1 == max_depth) continue;
                        // A symbol only as what a `use` names.
                        if (tag == .symbol and top.use != node) continue;
                        var target: u32 = none;
                        // The children's entries: those of the `use`'s
                        // instance (`styles.zig`), which it needs.
                        var delta = top.delta;
                        if (tag == .use) {
                            if (p.uses >= max_uses) continue;
                            target = p.useTarget(node, depth) orelse continue;
                            const block = p.table.instance(node +% top.delta);
                            if (block == none) continue;
                            delta = block -% target;
                        }
                        const style = p.styleOf(node, top.delta, &top.style);
                        if (!style.shown) continue;
                        p.em = style.font_size;
                        const space = top.matrix.then(p.ownTransform(node, top.delta, top.viewport));
                        var matrix = space;
                        var inner = top.viewport;
                        var overflow: ?vector.Rect = null;
                        if (tag == .svg or tag == .symbol) {
                            const sized_by = if (top.use == node) top.node else none;
                            const view = p.viewportOf(node, sized_by, top.viewport) orelse continue;
                            matrix = view.matrix(space);
                            inner = view.inner;
                            if (!style.overflow_visible) overflow = view.rect;
                        }
                        const filtered = p.filterBy(&style, node, space, top.viewport);
                        if (filtered == .hidden) continue;
                        if (tag == .use) p.uses += 1;
                        depth += 1;
                        p.depth = depth;
                        frames[depth] = .{ .node = node, .style = style, .matrix = matrix, .viewport = inner, .choosing = tag == .@"switch", .use = target, .delta = delta };
                        p.enter(&frames[depth], space, top.viewport, overflow, filtered);
                        child = if (target != none) target else p.doc.nodes[node].first_child;
                    },
                    .path, .rect, .circle, .ellipse, .line, .polyline, .polygon => p.shape(node, top),
                    .text => p.drawText(node, top),
                    .image => p.drawImage(node, top),
                    else => {},
                }
            }
        }

        /// What a group needs before its children: its clip and its mask,
        /// in `space` - its own units into pixels - its viewport's clip,
        /// and a layer for its opacity, its blend mode and its filters.
        /// The clips go onto what is under the layer, so they cut what the
        /// filters made of it. One under a mask always has a layer, so it
        /// goes through it whole, and so does one filtered, blended or
        /// isolated.
        fn enter(p: *P, frame: *Frame, space: Matrix, viewport: [2]f32, overflow: ?vector.Rect, filtered: Filtered) void {
            const style = &frame.style;
            frame.space = space;
            frame.outer = viewport;
            if (style.clip.len != 0) {
                frame.clips += p.clipBy(style.clip, frame.node, space, viewport);
            } else if (style.clip_shape) |cs| frame.clips += p.clipByShape(cs, frame.node, style, space, viewport);
            var masked = false;
            if (style.mask.len != 0) {
                const owed = p.maskBy(style.mask, frame.node, space, viewport);
                frame.clips += owed;
                masked = owed != 0;
            }
            if (overflow) |rect| {
                p.vb.ClearPath(p.path);
                p.vb.AddRect(p.path, &rect, 0, 0);
                _ = p.vb.PushClip(p.canvas, p.path, &space, vector.RULE_NONZERO);
                frame.clips += 1;
            }
            frame.filtered = filtered == .run;
            // One the canvas had no room for is still pushed, its opacity
            // going into every paint, and is put down the same.
            frame.layered = masked or style.opacity < 1 or frame.filtered or style.blend != vector.BLEND_NORMAL or style.isolate;
            if (frame.layered) p.pushLayer(style);
            if (frame.filtered) {
                frame.straight = p.straighten(frame.node, style, space, viewport);
                if (frame.straight) |aside| frame.matrix = aside.into.then(frame.matrix);
            }
        }

        fn leave(p: *P, frame: *const Frame) void {
            if (frame.layered) {
                if (frame.straight) |aside| {
                    p.putStraight(aside, frame.node, frame.space, &frame.style, frame.outer);
                } else if (frame.filtered) p.runFilters(frame.node, frame.space, &frame.style, frame.outer);
                p.vb.PopLayer(p.canvas);
            }
            for (0..frame.clips) |_| p.vb.PopClip(p.canvas);
        }

        /// A layer for an element's opacity and its blend mode.
        fn pushLayer(p: *P, style: *const Style) void {
            if (style.blend != vector.BLEND_NORMAL) {
                _ = p.vb.PushBlendLayer(p.canvas, style.opacity, style.blend);
            } else _ = p.vb.PushLayer(p.canvas, style.opacity);
        }

        // --- drawing aside ----------------------------------------------------------

        /// Pens of their own, `width` by `height` and clear, and a canvas
        /// on them made the one drawn on - and, `own_path`, a path of its
        /// own, the one in use kept for after; null when there is no room
        /// for them, or the drawing is nested too deep. Put back with
        /// `endAside`.
        fn beginAside(p: *P, width: u32, height: u32, own_path: bool) ?Aside {
            if (width == 0 or height == 0 or width > max_side or height > max_side) return null;
            if (p.references >= max_references or p.depth + 2 >= max_depth) return null;
            const bytes = @as(usize, width) * height * @sizeOf(graphics.Pen);
            const room = p.ext.AllocRoom(bytes) orelse return null;
            @memset(room, 0);
            const tags = [_]sdk.utility.TagItem{
                .{ .tag = vector.VCA_Width, .data = width },
                .{ .tag = vector.VCA_Height, .data = height },
                .{ .tag = vector.VCA_Pens, .data = @intFromPtr(room.ptr) },
                .{ .tag = vector.VCA_BytesPerRow, .data = width * @sizeOf(graphics.Pen) },
                .{},
            };
            const canvas = p.vb.CreateCanvasTagList(&tags) orelse {
                p.ext.FreeRoom(room);
                return null;
            };
            const saved_path = if (own_path) p.ownPath() orelse {
                p.vb.DisposeCanvas(canvas);
                p.ext.FreeRoom(room);
                return null;
            } else null;
            const aside = Aside{ .room = room, .canvas = canvas, .saved = p.canvas, .saved_size = p.size, .saved_path = saved_path, .saved_box = p.paint_box };
            p.paint_box = null;
            p.canvas = canvas;
            p.size = .{ width, height };
            p.references += 1;
            return aside;
        }

        /// The canvas drawn on before `beginAside` back; the pens drawn
        /// aside the caller's, to give back with `ext.FreeRoom`.
        fn endAside(p: *P, aside: Aside) Room {
            p.references -= 1;
            p.canvas = aside.saved;
            p.size = aside.saved_size;
            p.vb.DisposeCanvas(aside.canvas);
            if (aside.saved_path) |saved| p.pathBack(saved);
            p.paint_box = aside.saved_box;
            return aside.room;
        }

        /// A path of its own for what is drawn while the one in use - a
        /// shape's, a text's glyphs - is still to be painted; the path it
        /// was, for `pathBack`. Null without the memory.
        fn ownPath(p: *P) ?*vector.Path {
            const path = p.vb.CreatePath() orelse return null;
            const saved = p.path;
            p.path = path;
            return saved;
        }

        fn pathBack(p: *P, saved: *vector.Path) void {
            p.vb.DisposePath(p.path);
            p.path = saved;
        }

        /// The children of `holder` drawn through `matrix`, as a group's
        /// are, styled from where `holder` is - or, `alone` not `none`,
        /// that one element of them.
        fn drawChildren(p: *P, holder: u32, alone: u32, matrix: Matrix, viewport: [2]f32) void {
            const saved = p.depth;
            const frames = &p.work.frames;
            frames[saved + 1] = .{ .node = holder, .style = p.styleChain(holder), .matrix = matrix, .viewport = viewport, .use = alone };
            p.drawFrom(saved + 1);
            p.depth = saved;
        }

        /// A picture held until `freePictures` gives back those held after
        /// a mark; false, and the room given back now, when no more can be
        /// held.
        fn holdPicture(p: *P, room: Room) bool {
            if (p.picture_count >= max_pictures) {
                p.ext.FreeRoom(room);
                return false;
            }
            p.work.pictures[p.picture_count] = room;
            p.picture_count += 1;
            return true;
        }

        fn freePictures(p: *P, mark: u32) void {
            while (p.picture_count > mark) {
                p.picture_count -= 1;
                p.ext.FreeRoom(p.work.pictures[p.picture_count]);
            }
        }

        /// The element a `use` names, unless it is one it is drawn inside.
        fn useTarget(p: *P, node: u32, depth: usize) ?u32 {
            const target = p.doc.byHref(p.doc.get(node, .href) orelse return null) orelse return null;
            var up = node;
            while (up != none) : (up = p.doc.nodes[up].parent) if (up == target) return null;
            for (p.work.frames[0 .. depth + 1]) |frame| {
                if (frame.node == target or frame.use == target) return null;
            }
            return target;
        }

        /// What an element's own units are in its parent's: its
        /// `transform`, and a `use`'s `x` and `y` after it. `delta` is
        /// what its entry is of its number.
        fn ownTransform(p: *P, node: u32, delta: u32, viewport: [2]f32) Matrix {
            // A symbol is placed by the `use` that names it, and its
            // own `x` and `y`: it has no transform.
            if (p.doc.nodes[node].tag == .symbol) return .{};
            const m = p.transformOf(node, delta, viewport);
            if (p.doc.nodes[node].tag != .use) return m;
            return m.then(Matrix.translate(p.geometry(node, delta, .x, viewport), p.geometry(node, delta, .y, viewport)));
        }

        const View = struct {
            /// The viewport in its element's units.
            rect: vector.Rect,
            /// Its `viewBox` into it, or null for none.
            box: ?Matrix,
            /// What percentages are of inside it.
            inner: [2]f32,

            fn matrix(view: View, space: Matrix) Matrix {
                const at = space.then(Matrix.translate(view.rect.x, view.rect.y));
                return if (view.box) |box| at.then(box) else at;
            }
        };

        /// A nested `svg`'s or a `symbol`'s viewport: its place, its size -
        /// the `use`'s that names it when one does, `sized_by`, else its
        /// own, 100% unless given - and its `viewBox` into that. Null for
        /// one of no size, which is not drawn.
        fn viewportOf(p: *P, node: u32, sized_by: u32, outer: [2]f32) ?View {
            const full = Length{ .value = 100, .percent = true };
            const sizer = if (sized_by != none and p.doc.get(sized_by, .width) != null) sized_by else node;
            const w = (if (p.doc.get(sizer, .width)) |t| values.length(t) else null) orelse full;
            const sizer_h = if (sized_by != none and p.doc.get(sized_by, .height) != null) sized_by else node;
            const h = (if (p.doc.get(sizer_h, .height)) |t| values.length(t) else null) orelse full;
            const width = p.lengthIn(w, .x, outer, sizer, p.em);
            const height = p.lengthIn(h, .y, outer, sizer_h, p.em);
            if (!(width > 0) or !(height > 0)) return null;
            var view = View{
                .rect = .{
                    .x = p.lengthOf(node, .x, .x, outer, 0),
                    .y = p.lengthOf(node, .y, .y, outer, 0),
                    .width = width,
                    .height = height,
                },
                .box = null,
                .inner = .{ width, height },
            };
            if (viewBox(p.doc.get(node, .viewBox))) |box| {
                view.box = viewBoxMatrix(box, p.doc.get(node, .preserveAspectRatio) orelse "", width, height);
                view.inner = .{ box.width, box.height };
            }
            return view;
        }

        /// What an element is drawn through, pushed: its clip and its
        /// mask, in `space`; whether it has filters to run, and whether it
        /// is to be drawn at all.
        const Through = struct {
            clips: u8 = 0,
            masked: bool = false,
            filtered: bool = false,
            hidden: bool = false,
        };

        fn through(p: *P, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) Through {
            var t = Through{};
            switch (p.filterBy(style, node, space, viewport)) {
                .none => {},
                .hidden => {
                    t.hidden = true;
                    return t;
                },
                .run => t.filtered = true,
            }
            p.clipInto(&t, node, style, space, viewport);
            return t;
        }

        /// What a text drawn as its glyphs' cells is drawn through
        /// (`hit_boxes`, since 1.21): its clips and its mask, no filter.
        fn throughCells(p: *P, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) Through {
            var t = Through{};
            p.clipInto(&t, node, style, space, viewport);
            return t;
        }

        fn clipInto(p: *P, t: *Through, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) void {
            if (style.clip.len != 0) {
                t.clips += p.clipBy(style.clip, node, space, viewport);
            } else if (style.clip_shape) |cs| t.clips += p.clipByShape(cs, node, style, space, viewport);
            if (style.mask.len != 0) {
                const owed = p.maskBy(style.mask, node, space, viewport);
                t.clips += owed;
                t.masked = owed != 0;
            }
        }

        /// Whether an element drawn more than one way at once - a shape
        /// filled and stroked, a text's glyphs - goes onto a layer of its
        /// own; one drawn one way has its opacity in its paint.
        fn layerFor(drawn_through: *const Through, style: *const Style, overlapping: bool) bool {
            if (drawn_through.filtered or style.blend != vector.BLEND_NORMAL or style.isolate) return true;
            return overlapping and (style.opacity < 1 or drawn_through.masked);
        }

        fn shape(p: *P, node: u32, top: *const Frame) void {
            var style = p.styleOf(node, top.delta, &top.style);
            if (!style.shown) return;
            if (p.dropped_count != 0) p.dropLoops(node, &style, true);
            p.em = style.font_size;
            const vb = p.vb;
            const viewport = top.viewport;
            const matrix = top.matrix.then(p.ownTransform(node, top.delta, viewport));
            const t = p.through(node, &style, matrix, viewport);
            defer for (0..t.clips) |_| vb.PopClip(p.canvas);
            if (t.hidden) return;
            if (!p.buildShape(node, top.delta, viewport)) return;
            const filled = p.doc.nodes[node].tag != .line and style.fill != .none;
            const stroked = style.stroke != .none and style.stroke_width.resolveAt(.other, viewport, style.font_size) > 0;
            if (!style.visible) {
                // Hidden, its filter run all the same, on nothing drawn,
                // as Chrome 159 runs it (since 1.27): a flood shows.
                if (t.filtered) {
                    p.pushLayer(&style);
                    p.runFilters(node, matrix, &style, viewport);
                    vb.PopLayer(p.canvas);
                }
                return;
            }
            const marked = p.hasMarkers(node, &style);
            // More than one way at once, the opacity - and a mask - on a
            // layer over them all; one way, in the paint.
            const ways = @as(u32, @intFromBool(filled)) + @intFromBool(stroked) + @intFromBool(marked);
            const layered = layerFor(&t, &style, ways > 1);
            const paint_opacity: f32 = if (layered) 1 else style.opacity;
            if (layered) p.pushLayer(&style);
            const straight = if (t.filtered) p.straighten(node, &style, matrix, viewport) else null;
            const drawn = if (straight) |aside| aside.into.then(matrix) else matrix;
            // The first of fill and stroke, the markers between them
            // where they are, the second.
            if (marked and style.markers_at == .first) p.drawMarkers(node, top.delta, &style, drawn, viewport);
            if (style.stroke_first) {
                if (stroked) p.strokeShape(&style, &drawn, paint_opacity, viewport);
            } else if (filled) p.fillShape(&style, &drawn, paint_opacity, viewport);
            if (marked and style.markers_at == .between) p.drawMarkers(node, top.delta, &style, drawn, viewport);
            if (style.stroke_first) {
                if (filled) p.fillShape(&style, &drawn, paint_opacity, viewport);
            } else if (stroked) p.strokeShape(&style, &drawn, paint_opacity, viewport);
            if (marked and style.markers_at == .last) p.drawMarkers(node, top.delta, &style, drawn, viewport);
            if (layered) {
                if (straight) |aside| {
                    p.putStraight(aside, node, matrix, &style, viewport);
                } else if (t.filtered) p.runFilters(node, matrix, &style, viewport);
                vb.PopLayer(p.canvas);
            }
        }

        /// The path filled as `style` says.
        fn fillShape(p: *P, style: *const Style, matrix: *const Matrix, opacity: f32, viewport: [2]f32) void {
            const mark = p.picture_count;
            defer p.freePictures(mark);
            const paint = p.paintOf(style.fill, style.fill_opacity * opacity, style, matrix, viewport) orelse return;
            _ = p.vb.FillPath(p.canvas, p.path, matrix, &paint, style.fill_rule);
        }

        /// The path stroked as `style` says.
        fn strokeShape(p: *P, style: *const Style, matrix: *const Matrix, opacity: f32, viewport: [2]f32) void {
            const mark = p.picture_count;
            defer p.freePictures(mark);
            if (p.paintOf(style.stroke, style.stroke_opacity * opacity, style, matrix, viewport)) |paint| {
                const stroke = p.strokeOf(style, viewport);
                // Not scaled by its transform (since 1.28): the path
                // moved onto the screen first (vector.library 1.11's
                // `TransformPath`) and stroked there, its widths and
                // dashes the screen's under a skew or a scale that
                // differs across and down, as Chrome strokes it; the
                // paint moved with it, and the path put back for what
                // comes after. A transform that flattens it strokes
                // nothing, as Chrome's.
                if (style.non_scaling) {
                    const back = matrix.invert() orelse return;
                    p.vb.TransformPath(p.path, matrix);
                    var moved = paint;
                    moved.matrix = matrix.then(paint.matrix);
                    _ = p.vb.StrokePath(p.canvas, p.path, null, &moved, &stroke);
                    p.vb.TransformPath(p.path, &back);
                    return;
                }
                _ = p.vb.StrokePath(p.canvas, p.path, matrix, &paint, &stroke);
            }
        }

        /// A shape element's outline built into the path, in its own
        /// units; false for one that has none. `delta` is what its entry
        /// is of its number: its geometry properties its style's there
        /// (since 1.28).
        fn buildShape(p: *P, node: u32, delta: u32, viewport: [2]f32) bool {
            const vb = p.vb;
            const path = p.path;
            vb.ClearPath(path);
            switch (p.doc.nodes[node].tag) {
                .path => {
                    // `d` as its style has it (since 1.28): the attribute's
                    // hint - up to its first error, `none` for one that
                    // starts with one -, a sheet's `path()` over it.
                    if (if (geometryRoom(p.cb)) p.table.get(node +% delta) else null) |computed| {
                        const given = std.mem.span(computed.shape.d orelse return false);
                        if (given.len == 0) return false;
                        _ = vb.AddPathData(path, given.ptr, @intCast(given.len));
                        return true;
                    }
                    const d = p.doc.get(node, .d) orelse return false;
                    // An empty `d` or `none` draws nothing, a filter of it
                    // neither (since 1.27).
                    const trimmed = std.mem.trim(u8, d, " \t\r\n\x0c");
                    if (trimmed.len == 0 or std.mem.eql(u8, trimmed, "none")) return false;
                    _ = vb.AddPathData(path, d.ptr, @intCast(d.len));
                },
                .rect => {
                    const w = p.lengthOf(node, .width, .x, viewport, 0);
                    const h = p.lengthOf(node, .height, .y, viewport, 0);
                    if (!(w > 0) or !(h > 0)) return false;
                    var rx = p.radius(node, delta, .rx, viewport);
                    var ry = p.radius(node, delta, .ry, viewport);
                    if (rx == null) rx = ry;
                    if (ry == null) ry = rx;
                    const rect = vector.Rect{ .x = p.geometry(node, delta, .x, viewport), .y = p.geometry(node, delta, .y, viewport), .width = w, .height = h };
                    vb.AddRect(path, &rect, rx orelse 0, ry orelse 0);
                },
                .circle => {
                    const r = p.geometry(node, delta, .r, viewport);
                    if (!(r > 0)) return false;
                    vb.AddEllipse(path, p.geometry(node, delta, .cx, viewport), p.geometry(node, delta, .cy, viewport), r, r);
                },
                .ellipse => {
                    var rx = p.radius(node, delta, .rx, viewport);
                    var ry = p.radius(node, delta, .ry, viewport);
                    if (rx == null) rx = ry;
                    if (ry == null) ry = rx;
                    if (!((rx orelse 0) > 0) or !((ry orelse 0) > 0)) return false;
                    vb.AddEllipse(path, p.geometry(node, delta, .cx, viewport), p.geometry(node, delta, .cy, viewport), rx orelse 0, ry orelse 0);
                },
                .line => {
                    vb.MoveTo(path, p.lengthOf(node, .x1, .x, viewport, 0), p.lengthOf(node, .y1, .y, viewport, 0));
                    vb.LineTo(path, p.lengthOf(node, .x2, .x, viewport, 0), p.lengthOf(node, .y2, .y, viewport, 0));
                },
                .polyline, .polygon => {
                    if (!p.points(node)) return false;
                    if (p.doc.nodes[node].tag == .polygon) vb.ClosePath(path);
                },
                else => return false,
            }
            return true;
        }

        // --- markers -----------------------------------------------------------------

        /// Whether a shape has a marker to draw: one of its `marker-*`
        /// names a `marker`, and it is in no `clipPath`.
        fn hasMarkers(p: *P, node: u32, style: *const Style) bool {
            if (style.marker_start.len == 0 and style.marker_mid.len == 0 and style.marker_end.len == 0) return false;
            var up = p.doc.nodes[node].parent;
            while (up != none) : (up = p.doc.nodes[up].parent) {
                if (p.doc.nodes[up].tag == .clipPath) return false;
            }
            for ([_][]const u8{ style.marker_start, style.marker_mid, style.marker_end }) |text| {
                if (text.len != 0 and p.referenced(text, .marker) != null) return true;
            }
            return false;
        }

        /// A shape's markers - in the path, in its units - drawn at its
        /// vertices: `marker-start` at the first, `marker-mid` at each but
        /// the first, the last and a close, `marker-end` at the last.
        fn drawMarkers(p: *P, node: u32, delta: u32, style: *const Style, matrix: Matrix, viewport: [2]f32) void {
            if (p.marker_depth >= max_marker_depth) return;
            // The shape again, its vertices read from it, on a path of the
            // markers' own: the shape's is still to be painted.
            const saved_path = p.ownPath() orelse return;
            defer p.pathBack(saved_path);
            if (!p.buildShape(node, delta, viewport)) return;
            const total = p.vb.PathVertices(p.path, null, 0);
            if (total == 0) return;
            var vertices: []vector.Vertex = p.work.vertices[0..@min(total, max_vertices)];
            var own: ?Room = null;
            defer if (own) |room| p.ext.FreeRoom(room);
            // A marker's own markers are drawn while the work's vertices
            // are still the shape's: theirs have room of their own.
            if (total > max_vertices or p.marker_depth > 0) {
                const room = p.ext.AllocRoom(@as(usize, total) * @sizeOf(vector.Vertex)) orelse return;
                own = room;
                const all: [*]vector.Vertex = @ptrCast(@alignCast(room.ptr));
                vertices = all[0..total];
            }
            _ = p.vb.PathVertices(p.path, vertices.ptr, @intCast(vertices.len));
            const stroke_width = style.stroke_width.resolveAt(.other, viewport, style.font_size);
            // The shape is the markers' context; the frame their content
            // starts at is `drawMarker`'s to say.
            p.marked[p.marker_depth] = .{ .style = style, .matrix = matrix, .node = node, .viewport = viewport, .base = 0 };
            if (p.referenced(style.marker_start, .marker)) |marker| {
                if (vertices[0].flags & vector.VERTEXF_START != 0) p.drawMarker(marker, &vertices[0], 0, stroke_width, matrix, viewport);
            }
            if (p.referenced(style.marker_mid, .marker)) |marker| {
                var i: usize = 1;
                while (i + 1 < vertices.len) : (i += 1) {
                    if (vertices[i].flags & vector.VERTEXF_CLOSED != 0) continue;
                    p.drawMarker(marker, &vertices[i], i, stroke_width, matrix, viewport);
                }
            }
            if (p.referenced(style.marker_end, .marker)) |marker| {
                const last = vertices.len - 1;
                if (vertices[last].flags & vector.VERTEXF_START == 0) p.drawMarker(marker, &vertices[last], last, stroke_width, matrix, viewport);
            }
        }

        /// One marker at a vertex: its content in its `viewBox`, at its
        /// `refX`, `refY`, turned as `orient` says, scaled by the stroke's
        /// width unless `markerUnits` says the user's, and clipped to its
        /// box unless its `overflow` is visible.
        fn drawMarker(p: *P, marker: u32, vertex: *const vector.Vertex, index: usize, stroke_width: f32, matrix: Matrix, viewport: [2]f32) void {
            for (p.markers[0..p.marker_depth]) |drawing| if (drawing == marker) return;
            if (p.depth + 2 >= max_depth) return;
            const doc = p.doc;
            const width = p.lengthOr(marker, .markerWidth, .x, viewport, .{ .value = 3 });
            const height = p.lengthOr(marker, .markerHeight, .y, viewport, .{ .value = 3 });
            if (!(width > 0) or !(height > 0)) return;
            const ref_x = p.lengthOf(marker, .refX, .x, viewport, 0);
            const ref_y = p.lengthOf(marker, .refY, .y, viewport, 0);
            var scale: f32 = stroke_width;
            if (doc.get(marker, .markerUnits)) |units| {
                if (std.mem.eql(u8, values.trim(units), "userSpaceOnUse")) scale = 1;
            }
            if (!(scale > 0)) return;
            var box_matrix = Matrix{};
            var inner = [2]f32{ width, height };
            if (viewBox(doc.get(marker, .viewBox))) |box| {
                box_matrix = viewBoxMatrix(box, doc.get(marker, .preserveAspectRatio) orelse "", width, height);
                inner = .{ box.width, box.height };
            }
            const angle = markerAngle(doc.get(marker, .orient), vertex, index);
            const box_scale = filter_.stretchOf(box_matrix);
            const at = matrix.then(Matrix.translate(vertex.point.x, vertex.point.y))
                .then(Matrix.rotate(angle))
                .then(Matrix.scale(box_scale[0] * scale, box_scale[1] * scale))
                .then(Matrix.translate(-ref_x, -ref_y));
            var marker_style = p.styleChain(marker);
            marker_style.opacity = 1;
            marker_style.filter = &.{};
            marker_style.clip = "";
            marker_style.clip_shape = null;
            marker_style.mask = "";
            var clips: u8 = 0;
            // A marker clips to its box unless told.
            if (!marker_style.overflow_visible) {
                // Its box, in the units of its content.
                const inverse = box_matrix.invert() orelse return;
                const clip = filter_.boxThrough(inverse, .{ .width = width, .height = height });
                p.vb.ClearPath(p.path);
                p.vb.AddRect(p.path, &clip, 0, 0);
                _ = p.vb.PushClip(p.canvas, p.path, &at, vector.RULE_NONZERO);
                clips = 1;
            }
            defer for (0..clips) |_| p.vb.PopClip(p.canvas);
            const saved = p.depth;
            p.markers[p.marker_depth] = marker;
            p.marked[p.marker_depth].base = saved + 1;
            p.marker_depth += 1;
            defer p.marker_depth -= 1;
            p.work.frames[saved + 1] = .{ .node = marker, .style = marker_style, .matrix = at, .viewport = inner };
            p.drawFrom(saved + 1);
            p.depth = saved;
        }

        // --- filters -----------------------------------------------------------------

        /// What `style`'s filters come to for `node` drawn through `space`:
        /// filters to run, none - none given, or a list in error - or
        /// nothing drawn, for a list of filters none of which is made.
        fn filterBy(p: *P, style: *const Style, node: u32, space: Matrix, viewport: [2]f32) Filtered {
            if (style.filter.len == 0) return .none;
            const built = p.filterRoom() orelse return .none;
            defer p.freeFilterRoom(built);
            p.checking_filters += 1;
            defer p.checking_filters -= 1;
            var entries = filter_.Entries.of(style.filter, filterListRoom(p.cb));
            var made = false;
            var failed = false;
            var setup: ?filter_.Setup = null;
            while (entries.next()) |entry| {
                if (setup == null) setup = p.setupOf(node, space, style, viewport);
                switch (entry) {
                    .url => |id| {
                        const filter = p.filterNamed(id) orelse {
                            failed = true;
                            continue;
                        };
                        if (filter_.build(p, filter, &setup.?, built)) {
                            made = true;
                            setup.?.tainted = built.taintedResult();
                        } else failed = true;
                    },
                    .function => |function| {
                        if (filter_.buildFunction(function, &setup.?, built)) made = true;
                        setup.?.tainted = setup.?.tainted or function.tainted;
                    },
                }
            }
            if (entries.failed) return .none;
            if (made) return .run;
            return if (failed) .hidden else .none;
        }

        /// `style`'s filters run, one after another, on the layer `node`
        /// was drawn on through `space`.
        fn runFilters(p: *P, node: u32, space: Matrix, style: *const Style, viewport: [2]f32) void {
            const built = p.filterRoom() orelse return;
            defer p.freeFilterRoom(built);
            var setup = p.setupOf(node, space, style, viewport);
            var entries = filter_.Entries.of(style.filter, filterListRoom(p.cb));
            while (entries.next()) |entry| {
                const mark = p.picture_count;
                defer p.freePictures(mark);
                const made = switch (entry) {
                    .url => |id| if (p.filterNamed(id)) |filter| filter_.build(p, filter, &setup, built) else false,
                    .function => |function| filter_.buildFunction(function, &setup, built),
                };
                if (made) _ = p.vb.FilterLayer(p.canvas, &built.primitives, built.count, &built.pixels);
                // What the next filter reads tainted, as Chrome has it.
                switch (entry) {
                    .url => if (made) {
                        setup.tainted = built.taintedResult();
                    },
                    .function => |function| setup.tainted = setup.tainted or function.tainted,
                }
            }
        }

        /// The filters' regions, in pixels, of `node` drawn through
        /// `space`; null for none made.
        fn filterRegion(p: *P, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) ?vector.Rect {
            const built = p.filterRoom() orelse return null;
            defer p.freeFilterRoom(built);
            p.checking_filters += 1;
            defer p.checking_filters -= 1;
            const setup = p.setupOf(node, space, style, viewport);
            var entries = filter_.Entries.of(style.filter, filterListRoom(p.cb));
            var all: ?vector.Rect = null;
            while (entries.next()) |entry| {
                const mark = p.picture_count;
                defer p.freePictures(mark);
                const made = switch (entry) {
                    .url => |id| if (p.filterNamed(id)) |filter| filter_.build(p, filter, &setup, built) else false,
                    .function => |function| filter_.buildFunction(function, &setup, built),
                };
                if (made) all = unite(all, built.pixels);
            }
            return all;
        }

        /// A filtered element is drawn aside, through its matrix with
        /// any turn and slant taken out - stretched only, each way along
        /// its own axis - so that its filters work along its axes, and
        /// put down through them after (`putStraight`): when the matrix
        /// turns or slants it, or when its filter region reaches past the
        /// canvas, which a blur, say, reads from (since 1.7). The aside
        /// is the whole region when that is at most four canvases' pixels,
        /// else what of it the canvas shows. Null for neither, or without
        /// the room: the filters run where it is drawn, on what the
        /// canvas shows, in the canvas's axes.
        fn straighten(p: *P, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) ?Straight {
            const tolerance = 1e-5 * (@abs(space.a) + @abs(space.b) + @abs(space.c) + @abs(space.d));
            const turned = !(@abs(space.b) <= tolerance and @abs(space.c) <= tolerance);
            const across = @sqrt(space.a * space.a + space.b * space.b);
            const down = @sqrt(space.c * space.c + space.d * space.d);
            if (!(across > 0) or !(down > 0)) return null;
            // The matrix's columns made a unit long: its turn and slant.
            const turn = Matrix{ .a = space.a / across, .b = space.b / across, .c = space.c / down, .d = space.d / down };
            const unturn = turn.invert() orelse return null;
            const region = p.filterRegion(node, style, unturn.then(space), viewport) orelse return null;
            const shown = boxThrough(unturn, .{ .width = @floatFromInt(p.size[0]), .height = @floatFromInt(p.size[1]) });
            const inside = region.x >= shown.x and region.y >= shown.y and region.x + region.width <= shown.x + shown.width and region.y + region.height <= shown.y + shown.height;
            const canvas_pixels = @as(f32, @floatFromInt(p.size[0])) * @as(f32, @floatFromInt(p.size[1]));
            const whole = region.width * region.height <= 4 * canvas_pixels;
            if (!turned and (inside or !whole)) return null;
            const left = @floor(if (whole) region.x else @max(region.x, shown.x));
            const top = @floor(if (whole) region.y else @max(region.y, shown.y));
            const right = @ceil(if (whole) region.x + region.width else @min(region.x + region.width, shown.x + shown.width));
            const bottom = @ceil(if (whole) region.y + region.height else @min(region.y + region.height, shown.y + shown.height));
            if (!(right - left >= 1) or !(bottom - top >= 1)) return null;
            if (right - left > max_side or bottom - top > max_side) return null;
            const width: u32 = @intFromFloat(right - left);
            const height: u32 = @intFromFloat(bottom - top);
            // A shape's path, made already, drawn aside.
            const aside = p.beginAside(width, height, false) orelse return null;
            _ = p.vb.PushLayer(p.canvas, 1);
            return .{ .aside = aside, .into = Matrix.translate(-left, -top).then(unturn), .width = width, .height = height };
        }

        /// What `straighten` set aside: its filters run, and its pixels
        /// put down through the turn onto the canvas drawn on before.
        fn putStraight(p: *P, straight: Straight, node: u32, space: Matrix, style: *const Style, viewport: [2]f32) void {
            p.runFilters(node, straight.into.then(space), style, viewport);
            p.vb.PopLayer(p.canvas);
            const room = p.endAside(straight.aside);
            defer p.ext.FreeRoom(room);
            const back = straight.into.invert() orelse return;
            const paint = vector.Paint{
                .kind = vector.PAINT_IMAGE,
                .image = @ptrCast(@alignCast(room.ptr)),
                .image_width = straight.width,
                .image_height = straight.height,
                .image_bytes_per_row = straight.width * @sizeOf(graphics.Pen),
            };
            const saved = p.ownPath() orelse return;
            defer p.pathBack(saved);
            const all = vector.Rect{ .width = @floatFromInt(straight.width), .height = @floatFromInt(straight.height) };
            p.vb.AddRect(p.path, &all, 0, 0);
            _ = p.vb.FillPath(p.canvas, p.path, &back, &paint, vector.RULE_NONZERO);
        }

        fn setupOf(p: *P, node: u32, space: Matrix, style: *const Style, viewport: [2]f32) filter_.Setup {
            return .{ .space = space, .box = p.boundsOf(node, viewport, space), .viewport = viewport, .colour = style.colour, .font_size = style.font_size };
        }

        /// The `filter` element by `id`.
        fn filterNamed(p: *P, id: []const u8) ?u32 {
            const node = p.doc.byId(id) orelse return null;
            return if (p.doc.nodes[node].tag == .filter) node else null;
        }

        /// Room for a filter being made: the work's for the first, its own
        /// for one inside another's `feImage`.
        fn filterRoom(p: *P) ?*filter_.Built {
            if (p.filter_depth == 0) {
                p.filter_depth = 1;
                return &p.work.filter;
            }
            if (p.filter_depth >= max_references) return null;
            const room = p.ext.AllocRoom(@sizeOf(filter_.Built)) orelse return null;
            p.filter_depth += 1;
            return @ptrCast(@alignCast(room.ptr));
        }

        fn freeFilterRoom(p: *P, built: *filter_.Built) void {
            p.filter_depth -= 1;
            if (built == &p.work.filter) return;
            const bytes: [*]align(@alignOf(vector.Point)) u8 = @ptrCast(built);
            p.ext.FreeRoom(bytes[0..@sizeOf(filter_.Built)]);
        }

        /// What a filter primitive's style says of it (since 1.9): its
        /// `flood-color` times its `flood-opacity`, its `lighting-color`,
        /// and whether its `color-interpolation-filters` works in linear
        /// light - all but `sRGB` do. Of an element of the document.
        pub fn floodAt(p: *P, node: u32) Colour {
            const computed = p.table.get(node) orelse return .{ .a = 0 };
            var colour = values.fromComputed(computed.shape.flood_color, values.fromComputed(computed.text.color, .{}));
            colour.a *= values.clamp01(computed.shape.flood_opacity);
            return colour;
        }

        /// Whether its `flood-color` or its `lighting-color` is made
        /// from `currentcolor`, at any depth: what it makes is tainted
        /// (since 1.26).
        pub fn floodTaintedAt(p: *P, node: u32) bool {
            const computed = p.table.get(node) orelse return false;
            return computed.shape.flood_color.current or computed.shape.flood_color.via_current;
        }

        pub fn lightingTaintedAt(p: *P, node: u32) bool {
            const computed = p.table.get(node) orelse return false;
            return computed.shape.lighting_color.current or computed.shape.lighting_color.via_current;
        }

        pub fn lightingAt(p: *P, node: u32) Colour {
            const computed = p.table.get(node) orelse return .{ .r = 1, .g = 1, .b = 1 };
            return values.fromComputed(computed.shape.lighting_color, values.fromComputed(computed.text.color, .{}));
        }

        pub fn linearAt(p: *P, node: u32) bool {
            const computed = p.table.get(node) orelse return true;
            return computed.painting.color_interpolation_filters != .srgb;
        }

        /// What `loops.zig` follows (since 1.9): the address an element
        /// names a resource by - its `clip-path`, its `mask`, the pattern
        /// of its `fill` or `stroke`, its markers - as it inherits it
        /// where it does, and its filters.
        pub fn addressAt(p: *P, node: u32, name: Name) ?[]const u8 {
            const computed = p.table.get(node) orelse return null;
            const link: ?[*:0]const u8 = switch (name) {
                .@"clip-path" => computed.box.clip_path,
                .mask => computed.box.mask_image,
                .fill => if (computed.painting.fill.kind == .url) computed.painting.fill.url else null,
                .stroke => if (computed.painting.stroke.kind == .url) computed.painting.stroke.url else null,
                .@"marker-start" => computed.painting.marker_start,
                .@"marker-mid" => computed.painting.marker_mid,
                .@"marker-end" => computed.painting.marker_end,
                else => null,
            };
            return if (link) |given| std.mem.span(given) else null;
        }

        pub fn filtersAt(p: *P, node: u32) []const css.Filter {
            const computed = p.table.get(node) orelse return &.{};
            return filtersOf(computed);
        }

        /// Whether `filtersAt`'s filters are of this `css.Filter`
        /// (`filterListRoom`).
        pub fn filterWide(p: *P) bool {
            return filterListRoom(p.cb);
        }

        /// What an `feImage` draws, in the pixels of its subregion `rect`
        /// - in user units - cut to the canvas: the picture its `href`
        /// names, fitted to the subregion as `preserveAspectRatio` says,
        /// or the element it names, its units' origin at the subregion's
        /// corner. Stretched as the filter's matrix stretches, not turned.
        /// Null for nothing.
        pub fn filterPicture(p: *P, fe: u32, rect: vector.Rect, setup: *const filter_.Setup) ?vector.FilterImage {
            if (p.checking_filters != 0) return .{};
            // A picture of what draws this filter again: none.
            if (p.isDropped(fe, .href)) return null;
            const href = p.doc.get(fe, .href) orelse return null;
            const pixels = filter_.boxThrough(setup.space, rect);
            const left = @round(pixels.x);
            const top = @round(pixels.y);
            const right = @min(@round(pixels.x + pixels.width), @as(f32, @floatFromInt(p.size[0])));
            const bottom = @min(@round(pixels.y + pixels.height), @as(f32, @floatFromInt(p.size[1])));
            const from_x = @max(left, 0);
            const from_y = @max(top, 0);
            if (!(right > from_x) or !(bottom > from_y)) return null;
            const width: u32 = @intFromFloat(right - from_x);
            const height: u32 = @intFromFloat(bottom - from_y);
            const stretch = filter_.stretchOf(setup.space);
            const at = Matrix.translate(left - from_x, top - from_y).then(Matrix.scale(stretch[0], stretch[1]));
            const target = p.doc.byHref(href);
            const picture = if (target == null) p.openImage(href) else null;
            defer if (picture) |opened| p.ext.CloseImage(opened);
            if (target == null and picture == null) return null;
            const aside = p.beginAside(width, height, true) orelse return null;
            if (target) |element| {
                if (element != fe and drawable(p.doc.nodes[element].tag)) {
                    const parent = p.doc.nodes[element].parent;
                    if (parent != none) p.drawChildren(parent, element, at, setup.viewport);
                }
            } else if (picture) |opened| {
                const place = vector.Rect{ .width = rect.width, .height = rect.height };
                const aspect = p.doc.get(fe, .preserveAspectRatio) orelse "";
                if (opened.document) |text| {
                    if (p.openDocument(text)) |nested| {
                        var held = nested;
                        p.drawDocument(&held, place, aspect, at);
                        p.closeDocument(&held);
                    }
                } else p.drawPicture(&opened, place, aspect, at, 1, p.styleChain(fe).nearest);
            }
            const room = p.endAside(aside);
            if (!p.holdPicture(room)) return null;
            return .{
                .pens = @ptrCast(@alignCast(room.ptr)),
                .width = width,
                .height = height,
                .bytes_per_row = width * @sizeOf(graphics.Pen),
                .x = @intFromFloat(from_x),
                .y = @intFromFloat(from_y),
            };
        }

        /// A `filter`'s or a `mask`'s region: in the box's units, by default
        /// a tenth of the box more each way; or the user's, a tenth of the
        /// viewport.
        fn regionOf(p: *P, element: u32, box_units: bool, box: vector.Rect, viewport: [2]f32) vector.Rect {
            if (box_units) {
                return .{
                    .x = box.x + boxFraction(p.doc.get(element, .x), -0.1) * box.width,
                    .y = box.y + boxFraction(p.doc.get(element, .y), -0.1) * box.height,
                    .width = boxFraction(p.doc.get(element, .width), 1.2) * box.width,
                    .height = boxFraction(p.doc.get(element, .height), 1.2) * box.height,
                };
            }
            const tenth = Length{ .value = -10, .percent = true };
            const more = Length{ .value = 120, .percent = true };
            return .{
                .x = p.lengthOr(element, .x, .x, viewport, tenth),
                .y = p.lengthOr(element, .y, .y, viewport, tenth),
                .width = p.lengthOr(element, .width, .x, viewport, more),
                .height = p.lengthOr(element, .height, .y, viewport, more),
            };
        }

        // --- text ---------------------------------------------------------------------

        /// A `text` drawn: laid out, then span by span - the lines under
        /// and over it, its glyphs, the line through it.
        fn drawText(p: *P, node: u32, top: *const Frame) void {
            const style = p.styleOf(node, top.delta, &top.style);
            if (!style.shown) return;
            p.em = style.font_size;
            const viewport = top.viewport;
            const matrix = top.matrix.then(p.ownTransform(node, top.delta, viewport));
            // In a clip, the glyphs alone; drawn as their cells, no
            // filter (`hit_boxes`).
            const drawn_through = if (p.clipping != null) Through{} else if (p.media.hit_boxes) p.throughCells(node, &style, matrix, viewport) else p.through(node, &style, matrix, viewport);
            defer for (0..drawn_through.clips) |_| p.vb.PopClip(p.canvas);
            if (drawn_through.hidden) return;
            // Its box's font measures rounded at the size it is drawn.
            const drawn_scale = screenScale(matrix);
            const laid = p.layOut(node, top.delta, &style, viewport, .{}, drawn_scale);
            if (laid.count == 0) return;
            // Its glyphs may overlap, and its spans: its opacity on a layer.
            const layered = p.clipping == null and layerFor(&drawn_through, &style, true);
            if (layered) p.pushLayer(&style);
            const straight = if (drawn_through.filtered) p.straighten(node, &style, matrix, viewport) else null;
            const drawn = if (straight) |aside| aside.into.then(matrix) else matrix;
            // A paint of the box's units is of the whole text's box.
            const saved_box = p.paint_box;
            p.paint_box = laid.box;
            var again = Again{ .node = node, .delta = top.delta, .style = &style, .viewport = viewport, .serial = laid.serial, .scale = drawn_scale };
            // Its shadows first, the last under the others: its glyphs and
            // lines again, moved by each, filled and stroked as they are
            // in its colour - the paints' own alpha not counted -, as
            // Chrome 159 paints them (Blink's `kShadowRespectsTransforms`,
            // `kShadowIgnoresAlpha`; since 1.25). The move is in the
            // space the text's glyphs are drawn in: its units over the
            // scale its font is laid out at (`screenScale`), as Blink
            // paints a text laid out at that scale through the matrix
            // over it - a text scaled twice moved by the shadow's pixels.
            // A blurred one on a layer of its own, blurred by a Gaussian
            // of half its blur radius in that space, through the root of
            // its area's scale (Blink's `BlurRadiusToStdDev`, Skia's blur
            // respecting the matrix); not drawn without the layer.
            if (p.clipping == null and !p.media.hit_boxes) {
                var i = style.text_shadows.len;
                while (i > 0) {
                    i -= 1;
                    const sh = style.text_shadows[i];
                    const colour = values.fromComputed(sh.colour, style.colour);
                    if (!(colour.a > 0)) continue;
                    const blurred = sh.blur > 0;
                    if (blurred and p.vb.PushLayer(p.canvas, 1) != vector.VECTOR_OK) continue;
                    const unscale = if (drawn_scale > 0) 1 / drawn_scale else 1;
                    const moved = drawn.then(Matrix.translate(sh.x * unscale, sh.y * unscale));
                    p.shadow = colour;
                    defer p.shadow = null;
                    var at: u32 = 0;
                    while (at < laid.count) {
                        const run = p.work.clusters[at].run;
                        var end = at + 1;
                        while (end < laid.count and p.work.clusters[end].run == run) end += 1;
                        p.drawClusters(at, end, &moved, viewport, &again);
                        at = end;
                    }
                    if (blurred) {
                        const deviation = sh.blur / 2 * @sqrt(@abs(drawn.a * drawn.d - drawn.b * drawn.c)) * unscale;
                        _ = p.vb.BlurLayer(p.canvas, deviation, deviation);
                        p.vb.PopLayer(p.canvas);
                    }
                }
            }
            var start: u32 = 0;
            while (start < laid.count) {
                const run = p.work.clusters[start].run;
                var end = start + 1;
                while (end < laid.count and p.work.clusters[end].run == run) end += 1;
                p.drawClusters(start, end, &drawn, viewport, &again);
                start = end;
            }
            p.paint_box = saved_box;
            if (layered) {
                if (straight) |aside| {
                    p.putStraight(aside, node, matrix, &style, viewport);
                } else if (drawn_through.filtered) p.runFilters(node, matrix, &style, viewport);
                p.vb.PopLayer(p.canvas);
            }
        }

        /// A `text` laid out: how many clusters the work holds, the box of
        /// them all - by their fonts' measures and their lines, through the
        /// matrix asked - and which laying out it was.
        const Laid = struct { count: u32 = 0, box: ?vector.Rect = null, serial: u32 = 0 };

        /// What lays a `text` out again when a paint drew another text - in
        /// a pattern - in the same work.
        const Again = struct { node: u32, delta: u32, style: *const Style, viewport: [2]f32, serial: u32, scale: f32 };

        fn layAgain(p: *P, again: *Again) void {
            if (p.laid_serial == again.serial) return;
            again.serial = p.layOut(again.node, again.delta, again.style, again.viewport, .{}, again.scale).serial;
        }

        /// A `text` being laid out: how much of the work it has taken, the
        /// `textPath` the last character follows, and where the next chunk
        /// goes when no `x` or `y` says.
        const Lay = struct {
            text: u32,
            /// What the entries of its spans are of their numbers.
            delta: u32,
            viewport: [2]f32,
            vertical: bool,
            run_count: u32 = 0,
            piece_count: u32 = 0,
            bytes: u32 = 0,
            character_count: u32 = 0,
            cluster_count: u32 = 0,
            glyph_count: u32 = 0,
            path: u32 = none,
            x: f32 = 0,
            y: f32 = 0,
            /// The place of a character with no font, for the next one.
            pending: bool = false,
            pending_x: ?f32 = null,
            pending_y: ?f32 = null,
        };

        /// The `text` `node`, its style `style`, laid out into the work:
        /// its spans and pieces of characters gathered, the white space
        /// where they meet taken off, its characters given their places,
        /// and chunk by chunk - a piece of text at a place of its own -
        /// shaped, spaced, stretched and set on a line or along a path.
        fn layOut(p: *P, node: u32, delta: u32, style: *const Style, viewport: [2]f32, outer: Matrix, scale: f32) Laid {
            p.laid_serial +%= 1;
            var l = Lay{ .text = node, .delta = delta, .viewport = viewport, .vertical = style.vertical };
            const work = p.work;
            if (p.addRun(&l, node, style, no_run) == no_run) return .{ .serial = p.laid_serial };
            p.gather(&l, node, 0, 0);
            text_.trimPieces(work.pieces[0..l.piece_count], work.text_bytes[0..l.bytes]);
            for (work.pieces[0..l.piece_count]) |piece| {
                var at: usize = piece.start;
                while (at < piece.end) p.addCharacter(&l, text_.nextCode(work.text_bytes[0..piece.end], &at), piece.run);
            }
            var start: u32 = 0;
            while (start < l.character_count) {
                var end = start + 1;
                while (end < l.character_count and !work.characters[end].starts) end += 1;
                p.layChunk(&l, start, end);
                start = end;
            }
            return .{ .count = l.cluster_count, .box = p.boxOf(l.cluster_count, outer, scale), .serial = p.laid_serial };
        }

        /// A span of the text - the `text`, a `tspan`, `tref`, `textPath`
        /// or `a` - in the work's runs, of `parent`'s; `no_run` when they
        /// are full.
        fn addRun(p: *P, l: *Lay, node: u32, style: *const Style, parent: u8) u8 {
            if (l.run_count == max_runs) return no_run;
            const index: u8 = @intCast(l.run_count);
            l.run_count += 1;
            const work = p.work;
            const run = &work.runs[index];
            run.* = p.runOf(style);
            run.node = node;
            run.vertical = l.vertical;
            const tag = p.doc.nodes[node].tag;
            if (tag != .textPath) {
                for ([_]Name{ .x, .y, .dx, .dy }, 0..) |name, which| run.lists[which] = List.of(p.doc.get(node, name), false);
            }
            run.lists[list_rotate] = List.of(p.doc.get(node, .rotate), true);
            const above: ?*const Run = if (parent == no_run) null else &work.runs[parent];
            run.parent = if (above != null) parent else index;
            run.hidden = !style.shown or (if (above) |outer| outer.hidden else false);
            run.path = if (above) |outer| outer.path else none;
            if (tag == .textPath) {
                if (p.pathOfText(node, l.viewport)) run.path = node else run.hidden = true;
            }
            run.letter = style.letter_spacing.resolveAt(.x, l.viewport, style.font_size);
            run.word = style.word_spacing.resolveAt(.x, l.viewport, style.font_size);
            // Its baseline: the shifts of the spans it is in, the text's
            // own not counted, and where its font's baselines put it.
            run.raised = if (above) |outer| outer.raised + p.shiftOf(run, l.viewport) else 0;
            run.baseline = -run.raised;
            if (!l.vertical) {
                const which = if (style.alignment == .auto or style.alignment == .baseline) style.dominant else style.alignment;
                run.baseline += alignmentShift(run, which);
            }
            // The lines it is decorated with: those it says, drawn in its
            // paint, and those of the spans it is in, in theirs.
            for (&run.lines, 0..) |*line, kind| {
                const bit = @as(u8, 1) << @intCast(kind);
                line.* = if (style.decoration_own & bit != 0 or (above == null and style.decoration & bit != 0)) index else if (above) |outer| outer.lines[kind] else no_run;
            }
            run.length = null;
            if (p.doc.get(node, .textLength)) |text| if (values.length(text)) |given| {
                const target = p.lengthIn(given, .other, l.viewport, node, style.font_size);
                if (target >= 0) run.length = target;
            };
            run.stretch_glyphs = if (p.doc.get(node, .lengthAdjust)) |text| std.mem.eql(u8, values.trim(text), "spacingAndGlyphs") else false;
            return index;
        }

        /// How far a span's own `baseline-shift` raises it: by its font's
        /// measures, by a length, or by a percentage of its font's size.
        fn shiftOf(p: *P, run: *const Run, viewport: [2]f32) f32 {
            _ = p;
            const style = &run.style;
            return switch (style.shift) {
                .none => 0,
                .sub => -run.sub,
                .super => run.super,
                .length => |given| if (given.percent) style.font_size * given.value / 100 else given.resolveAt(.other, viewport, style.font_size),
            };
        }

        /// The spans and pieces of characters inside `element`, of the run
        /// `run_index`, `depth` spans into the text. A `textPath` is only a
        /// `text`'s own child.
        fn gather(p: *P, l: *Lay, element: u32, run_index: u8, depth: u32) void {
            var child = p.doc.nodes[element].first_child;
            while (child != none) : (child = p.doc.nodes[child].next) {
                const tag = p.doc.nodes[child].tag;
                switch (tag) {
                    .@"#text" => {
                        var last: u8 = 0;
                        const start = l.bytes;
                        _ = text_.collapse(&p.work.text_bytes, &l.bytes, p.doc.get(child, .@"#text") orelse "", p.work.runs[run_index].style.preserve, &last);
                        p.addPiece(l, start, run_index, depth);
                    },
                    .tspan, .a, .tref, .textPath => {
                        if (tag == .textPath and element != l.text) continue;
                        if (depth + 1 >= max_span_depth) continue;
                        if (!p.conditionsHold(child)) continue;
                        const style = p.styleOf(child, l.delta, &p.work.runs[run_index].style);
                        const index = p.addRun(l, child, &style, run_index);
                        if (index == no_run) continue;
                        if (tag == .tref) p.gatherTref(l, child, index, depth + 1) else p.gather(l, child, index, depth + 1);
                    },
                    else => {},
                }
            }
        }

        /// A `tref`'s characters: all those of the element it names, one
        /// piece; none for an element with none.
        fn gatherTref(p: *P, l: *Lay, tref: u32, run_index: u8, depth: u32) void {
            const named = p.doc.byHref(p.doc.get(tref, .href) orelse return) orelse return;
            const start = l.bytes;
            var last: u8 = 0;
            const preserve = p.work.runs[run_index].style.preserve;
            var node = named;
            const end = p.doc.nodes[named].next;
            // Its text nodes, at any depth, in order.
            while (true) {
                if (p.doc.nodes[node].tag == .@"#text") {
                    if (!text_.collapse(&p.work.text_bytes, &l.bytes, p.doc.get(node, .@"#text") orelse "", preserve, &last)) break;
                }
                if (p.doc.nodes[node].first_child != none) {
                    node = p.doc.nodes[node].first_child;
                    continue;
                }
                while (node != named and p.doc.nodes[node].next == none) node = p.doc.nodes[node].parent;
                if (node == named) break;
                node = p.doc.nodes[node].next;
                if (node == end) break;
            }
            if (l.bytes > start) p.addPiece(l, start, run_index, depth);
        }

        fn addPiece(p: *P, l: *Lay, start: u32, run_index: u8, depth: u32) void {
            if (l.piece_count == max_pieces) {
                l.bytes = start;
                return;
            }
            p.work.pieces[l.piece_count] = .{ .start = start, .end = l.bytes, .depth = depth, .preserve = p.work.runs[run_index].style.preserve, .run = run_index };
            l.piece_count += 1;
        }

        /// One character of the span `run_index` taken into the work with
        /// its place: the `x`, `y`, `dx`, `dy` and `rotate` of the
        /// innermost span that has one for it. It is counted in each span
        /// it is in; one of a span not shown is no character of the text's.
        /// One with an `x` or a `y`, or the first on a path or after one,
        /// starts a chunk; one of no font passes its place on to the next.
        fn addCharacter(p: *P, l: *Lay, code: u32, run_index: u8) void {
            const work = p.work;
            const run = &work.runs[run_index];
            // Not shown, it is no character of the text's.
            if (run.hidden) return;
            const x = p.positionOf(l, run_index, list_x, .x);
            const y = p.positionOf(l, run_index, list_y, .y);
            const dx = p.positionOf(l, run_index, list_dx, .x) orelse 0;
            const dy = p.positionOf(l, run_index, list_dy, .y) orelse 0;
            const angle = p.rotateOf(run_index);
            var at = run_index;
            while (true) {
                work.runs[at].chars += 1;
                if (work.runs[at].parent == at) break;
                at = work.runs[at].parent;
            }
            const starts = x != null or y != null or run.path != l.path or l.character_count == 0;
            l.path = run.path;
            if (run.face == no_face or l.character_count == max_characters) {
                if (starts) {
                    l.pending = true;
                    if (x) |given| l.pending_x = given;
                    if (y) |given| l.pending_y = given;
                }
                return;
            }
            work.characters[l.character_count] = .{
                .code = code,
                .run = run_index,
                .face = p.faceOfCharacter(run, code),
                .x = x orelse l.pending_x,
                .y = y orelse l.pending_y,
                .dx = dx,
                .dy = dy,
                .rotate = angle,
                .starts = starts or l.pending,
            };
            l.character_count += 1;
            l.pending = false;
            l.pending_x = null;
            l.pending_y = null;
        }

        /// The next character's `x`, `y`, `dx` or `dy` - list `which` -:
        /// the innermost span's that has one for it.
        fn positionOf(p: *P, l: *const Lay, run_index: u8, which: usize, axis: values.Axis) ?f32 {
            var at = run_index;
            while (true) {
                const span = &p.work.runs[at];
                if (span.lists[which].valueAt(span.chars)) |one| return p.lengthIn(one, axis, l.viewport, span.node, span.style.font_size);
                if (span.parent == at) return null;
                at = span.parent;
            }
        }

        /// The next character's turn, in degrees: of the innermost span
        /// with a `rotate`, its last for a character past the list.
        fn rotateOf(p: *P, run_index: u8) f32 {
            var at = run_index;
            while (true) {
                const span = &p.work.runs[at];
                const list = &span.lists[list_rotate];
                if (list.last) |last| return (list.valueAt(span.chars) orelse last).value;
                if (span.parent == at) return 0;
                at = span.parent;
            }
        }

        /// The characters `first` to `end`, one chunk, made clusters of
        /// glyphs and set in place.
        fn layChunk(p: *P, l: *Lay, first: u32, end: u32) void {
            const work = p.work;
            const from = l.cluster_count;
            p.shapeChunk(l, first, end);
            if (l.cluster_count == from) return;
            const clusters = work.clusters[from..l.cluster_count];
            if (l.vertical) p.turnUpright(clusters);
            p.spaceOut(clusters);
            p.fitLength(clusters);
            const head = &work.characters[first];
            const path = work.runs[head.run].path;
            p.shiftClusters(clusters, path == none and l.vertical);
            orderClusters(clusters);
            if (path != none) p.layOnPath(l, clusters, head, path) else p.layOnLine(l, clusters, head);
        }

        /// The bidirectional level of each of the characters `first` to
        /// `end` (since 1.7): the chunk read as a paragraph of the text's
        /// `direction` - of the direction of its first letter for
        /// `unicode-bidi: plaintext` - and each span's `unicode-bidi` the
        /// marks of an embedding, an override or an isolate round its
        /// characters. In a column the paragraph is read from the top
        /// down or from the bottom up; a text or a span set upright there
        /// is read as an override from the top down, its characters all
        /// read from left to right. A chunk of no character that may be read from right
        /// to left, in a paragraph read from left to right, is all at 0
        /// without asking; one whose levels cannot be had is all at the
        /// paragraph's.
        fn levelChunk(p: *P, l: *const Lay, first: u32, end: u32) void {
            const work = p.work;
            const text_style = &work.runs[0].style;
            const upright = l.vertical and text_style.orientation == .upright;
            const rtl = text_style.rtl and !upright;
            @memset(work.levels[first..end], @intFromBool(rtl));
            const plain = text_style.bidi == .plaintext and !upright;
            const overridden = upright or text_style.bidi == .override or text_style.bidi == .isolate_override;
            var asked = rtl or plain or overridden;
            for (work.characters[first..end]) |character| {
                // Hebrew, from U+0590, is the first script read from right
                // to left.
                if (character.code >= 0x0590 or work.runs[character.run].style.bidi != .normal) asked = true;
            }
            if (!asked) return;
            var bytes: usize = 0;
            if (overridden) {
                bytes += utf8.encode(if (rtl) 0x202E else 0x202D, work.bidi_text[bytes..][0..4]);
            }
            // The spans whose marks are open, the outermost first.
            var open: [max_span_depth + 1]u8 = undefined;
            var open_count: usize = 0;
            for (first..end) |index| {
                // The spans with a `unicode-bidi` the character is in, the
                // innermost first.
                var chain: [max_span_depth + 1]u8 = undefined;
                var depth: usize = 0;
                var at = work.characters[index].run;
                while (work.runs[at].parent != at) : (at = work.runs[at].parent) {
                    if (!bidiMarked(&work.runs[at].style, l.vertical) or depth == chain.len) continue;
                    chain[depth] = at;
                    depth += 1;
                }
                if (bytes + 4 + 2 * chain.len * 6 > bidi_room) return;
                var kept: usize = 0;
                while (kept < open_count and kept < depth and open[kept] == chain[depth - 1 - kept]) kept += 1;
                while (open_count > kept) {
                    open_count -= 1;
                    bytes += closeMarks(&work.runs[open[open_count]].style, l.vertical, work.bidi_text[bytes..]);
                }
                while (open_count < depth) {
                    open[open_count] = chain[depth - 1 - open_count];
                    bytes += openMarks(&work.runs[open[open_count]].style, l.vertical, work.bidi_text[bytes..]);
                    open_count += 1;
                }
                work.bidi_starts[index] = @intCast(bytes);
                bytes += utf8.encode(work.characters[index].code, work.bidi_text[bytes..][0..4]);
            }
            const direction = if (plain) tts.TTS_FIRST_STRONG else if (rtl) tts.TTS_RIGHT_TO_LEFT else tts.TTS_LEFT_TO_RIGHT;
            if (p.ext.BidiLevels(work.bidi_text[0..bytes], direction, work.bidi_levels[0..bytes]) != tts.TTS_OK) return;
            for (first..end) |index| work.levels[index] = work.bidi_levels[work.bidi_starts[index]];
        }

        /// The clusters of a chunk, in the order they are read, put in the
        /// order they are drawn (since 1.7): from the highest level down to
        /// the lowest odd one, each row of clusters at that level or above
        /// turned around.
        fn orderClusters(clusters: []Cluster) void {
            var highest: u8 = 0;
            var lowest_odd: u8 = 0xFF;
            for (clusters) |cluster| {
                highest = @max(highest, cluster.level);
                if (cluster.level & 1 != 0) lowest_odd = @min(lowest_odd, cluster.level);
            }
            if (lowest_odd == 0xFF) lowest_odd = 1;
            var level = highest;
            while (level >= lowest_odd) : (level -= 1) {
                var at: usize = 0;
                while (at < clusters.len) {
                    if (clusters[at].level < level) {
                        at += 1;
                        continue;
                    }
                    var stop = at;
                    while (stop < clusters.len and clusters[stop].level >= level) stop += 1;
                    std.mem.reverse(Cluster, clusters[at..stop]);
                    at = stop;
                }
            }
        }

        /// The characters `first` to `end` shaped, stretch by stretch - a
        /// stretch of one font, size, language and setting - into clusters:
        /// a character and its marks, or the letters of a ligature.
        fn shapeChunk(p: *P, l: *Lay, first: u32, end: u32) void {
            const work = p.work;
            p.levelChunk(l, first, end);
            p.trimChunk(l, first, end);
            var at = first;
            while (at < end) {
                const leader = &work.runs[work.characters[at].run];
                const face = work.characters[at].face;
                const level = work.levels[at];
                var length: u32 = 0;
                var next = at;
                // In a column, the bytes of each stretch of characters
                // that stand upright shaped in the font's forms for a
                // column: `vert` on them, first in the features - one
                // for every other byte at most (`max_features`), so as
                // many as there are. Since 1.24 a character whose blank
                // half is dropped and that does not stand upright shaped
                // in its `halt` form, among them: a stretch ends where
                // they would not fit.
                var upright_count: usize = 0;
                var stood = false;
                while (next < end) : (next += 1) {
                    if (next > at and (work.characters[next].face != face or work.levels[next] != level or !joins(leader, &work.runs[work.characters[next].run]))) break;
                    var bytes: [4]u8 = undefined;
                    const count = utf8.encode(work.characters[next].code, &bytes);
                    if (length + count > max_stretch) break;
                    if (next > at and upright_count + 1 >= max_features - 5) break;
                    const stands = l.vertical and p.standsUpright(next);
                    const last_byte = length + @as(u32, @intCast(count)) - 1;
                    if (stands and stood) {
                        work.features[upright_count - 1].last = last_byte;
                    } else if (stands) {
                        work.features[upright_count] = .{ .tag = tts.featureTag("vert"), .first = length, .last = last_byte };
                        upright_count += 1;
                    } else if (work.characters[next].trimmed) {
                        work.features[upright_count] = .{ .tag = tts.featureTag("halt"), .first = length, .last = last_byte };
                        upright_count += 1;
                    }
                    stood = stands;
                    @memcpy(work.stretch[length..][0..count], bytes[0..count]);
                    @memset(work.stretch_characters[length..][0..count], @intCast(next));
                    length += @intCast(count);
                }
                if (next == at) next = at + 1;
                const from = l.cluster_count;
                p.shapeStretch(l, length, leader, face, level, upright_count);
                // Read from right to left, the stretch comes as it is
                // drawn: it is put in the order it is read until the chunk
                // is ordered as a whole.
                if (level & 1 != 0) std.mem.reverse(Cluster, work.clusters[from..l.cluster_count]);
                at = next;
            }
        }

        /// Whether the character `index` stands upright in a column: by
        /// its span's `text-orientation`, under `mixed` by its own
        /// (`text_.upright`).
        fn standsUpright(p: *P, index: u32) bool {
            const character = &p.work.characters[index];
            return switch (p.work.runs[character.run].style.orientation) {
                .mixed => text_.upright(p.ext.CharOrientation(character.code)),
                .upright => true,
                .sideways => false,
            };
        }

        /// The characters `first` to `end` of a chunk whose blank half
        /// `text-spacing-trim` drops (since 1.24, `trim.zig`): an opening
        /// bracket after one of the classes Blink's `ShouldKern` names,
        /// or the text's first for `trim-start`; a closing bracket or a
        /// dot before one `ShouldKernLast` names - each where its own
        /// span's value is not `space-all` and the font that draws it has
        /// it narrower in its `halt`, upright in a column its `vhal`,
        /// form. A chunk's edges are a line's to it, as Chrome 159 has
        /// them.
        fn trimChunk(p: *P, l: *const Lay, first: u32, end: u32) void {
            const work = p.work;
            for (first..end) |at| {
                const i: u32 = @intCast(at);
                const character = &work.characters[i];
                if (trim_.candidateIndex(character.code) == null) continue;
                const style = &work.runs[character.run].style;
                if (style.spacing_trim == .space_all) continue;
                const drop = switch (p.classAt(l, i)) {
                    .open => if (i == first) i == 0 and style.spacing_trim == .trim_start else trim_.opensAfter(p.classAt(l, i - 1)),
                    .close, .dot => i + 1 < end and trim_.closesBefore(p.classAt(l, i + 1)),
                    else => false,
                };
                if (drop and p.trimmable(character.face, character.code, l.vertical and p.standsUpright(i), style.language)) character.trimmed = true;
            }
        }

        /// The class of the character `index` in the font that draws
        /// it, as it is set: across, or upright down a column.
        fn classAt(p: *P, l: *const Lay, index: u32) trim_.Class {
            const character = &p.work.characters[index];
            if (!trim_.mayMatter(character.code)) return .other;
            const down = l.vertical and p.standsUpright(index);
            return p.trimData(character.face, down, p.work.runs[character.run].style.language).classOf(character.code);
        }

        /// How `face` draws the characters whose class is its own in
        /// `language`, across or `down` a column, found from its glyphs
        /// the first time (Blink's `FontData`): the four dots one class
        /// where each the font has has the advance and the class of the
        /// first, the colon and the semicolon each its own; the
        /// quotation marks fullwidth where the two opening ones open and
        /// the two closing ones close.
        fn trimData(p: *P, face: u8, down: bool, language: u32) *trim_.FontData {
            const d = &p.work.faces[face].trim[@intFromBool(down)];
            if (d.found and d.language == language) return d;
            d.* = .{ .found = true, .language = language };
            var dots: [4]trim_.Along = undefined;
            for ([_]u32{ 0x3001, 0x3002, 0xFF0C, 0xFF0E }, &dots) |char, *along| along.* = p.alongOf(face, char, down, language);
            d.dot = trim_.sorted(trim_.groupClass(&dots));
            d.colon = trim_.sorted(trim_.groupClass(&.{p.alongOf(face, 0xFF1A, down, language)}));
            d.semicolon = trim_.sorted(trim_.groupClass(&.{p.alongOf(face, 0xFF1B, down, language)}));
            d.quotes_full = trim_.groupClass(&.{ p.alongOf(face, 0x201C, down, language), p.alongOf(face, 0x2018, down, language) }) == .open and
                trim_.groupClass(&.{ p.alongOf(face, 0x201D, down, language), p.alongOf(face, 0x2019, down, language) }) == .close;
            return d;
        }

        /// Whether `face` draws `char` narrower in its `halt` form - down
        /// a column, `vhal` - after an ideograph of its own; found once.
        fn trimmable(p: *P, face: u8, char: u32, down: bool, language: u32) bool {
            const index = trim_.candidateIndex(char) orelse return false;
            const d = p.trimData(face, down, language);
            const bit = @as(u64, 1) << index;
            if (d.known & bit == 0) {
                d.known |= bit;
                var room: [8]u8 = undefined;
                if (p.afterHan(face, char, &room)) |text| {
                    const plain = p.shapeLast(face, text, down, language, 0);
                    const half = p.shapeLast(face, text, down, language, tts.featureTag(if (down) "vhal" else "halt"));
                    if (plain != null and half != null and half.?.advance < plain.?.advance) d.trimmable |= bit;
                }
            }
            return d.trimmable & bit != 0;
        }

        /// `char` after the first of `trim_.han_before` `face` has, in
        /// UTF-8 in `room` - alone where it has none -, and how many of
        /// its bytes are `char`'s; null for a character of no UTF-8.
        const AfterHan = struct { bytes: []const u8, last: u32 };

        fn afterHan(p: *P, face: u8, char: u32, room: *[8]u8) ?AfterHan {
            var n: usize = 0;
            for (trim_.han_before) |han| {
                if (!p.hasGlyph(face, han)) continue;
                n = utf8.encode(han, room[0..4]);
                break;
            }
            const count = utf8.encode(char, room[n..][0..4]);
            if (count == 0) return null;
            return .{ .bytes = room[0 .. n + count], .last = @intCast(count) };
        }

        /// The last character of `text` shaped by `face` in `language`,
        /// with the text before it, across or - `down` - upright down a
        /// column in its forms for one, `feature` on it where not 0: its
        /// glyph, its advance, and where its glyph is drawn from the
        /// point, in the font's units. Null where it is drawn as more
        /// than one glyph, or not shaped.
        const Shaped = struct { glyph: u32, advance: i32, x_offset: i32, y_offset: i32 };

        fn shapeLast(p: *P, face: u8, text: AfterHan, down: bool, language: u32, feature: u32) ?Shaped {
            var features: [3]tts.Feature = .{ .{}, .{}, .{} };
            var count: usize = 0;
            const at: u32 = @intCast(text.bytes.len - text.last);
            if (down) {
                features[count] = .{ .tag = tts.featureTag("vert") };
                count += 1;
            }
            if (feature != 0) {
                features[count] = .{ .tag = feature, .first = at, .last = @intCast(text.bytes.len - 1) };
                count += 1;
            }
            var glyphs: [8]tts.ShapedGlyph = undefined;
            var shaped: tts.ShapedRun = .{ .glyphs = &glyphs, .room = glyphs.len };
            const outline = p.work.faces[face].opened.?.outline;
            const direction = if (down) tts.TTS_TOP_TO_BOTTOM else tts.TTS_LEFT_TO_RIGHT;
            if (p.ext.ShapeText(outline, text.bytes, direction, language, if (count > 0) &features else null, &shaped) != tts.TTS_OK) return null;
            var found: ?Shaped = null;
            for (glyphs[0..@min(shaped.count, glyphs.len)]) |g| {
                if (g.cluster != at) continue;
                if (found != null) return null;
                found = .{ .glyph = g.glyph, .advance = g.advance, .x_offset = g.x_offset, .y_offset = g.y_offset };
            }
            return found;
        }

        /// Where the ink of `char`'s glyph lies along the line, as `face`
        /// draws it after an ideograph of its own: across from the left,
        /// down a column from the top of its place; its advance the
        /// font's for the glyph, across or down.
        fn alongOf(p: *P, face: u8, char: u32, down: bool, language: u32) trim_.Along {
            var room: [8]u8 = undefined;
            const text = p.afterHan(face, char, &room) orelse return .{};
            const shaped = p.shapeLast(face, text, down, language, 0) orelse return .{};
            if (shaped.glyph == 0) return .{};
            const outline = p.work.faces[face].opened.?.outline;
            var m: sdk.truetype.GlyphMetrics = .{};
            if (!p.ext.GlyphMetrics(outline, shaped.glyph, &m)) return .{};
            const inked = m.x_max > m.x_min and m.y_max > m.y_min;
            if (!down) return .{ .glyph = shaped.glyph, .advance = m.advance, .start = if (inked) m.x_min else 0, .end = if (inked) m.x_max else 0 };
            var v: sdk.truetype.VerticalMetrics = undefined;
            if (!p.ext.GlyphVerticalMetrics(outline, shaped.glyph, &v)) return .{};
            return .{ .glyph = shaped.glyph, .advance = v.advance, .start = if (inked) v.origin_y - m.y_max else 0, .end = if (inked) v.origin_y - m.y_min else 0 };
        }

        /// An upright cluster whose blank half `text-spacing-trim` drops,
        /// set by its `vhal` form (since 1.24): its advance down the
        /// column, and its glyph moved up it, by what the form changes
        /// of them - shaped down a column after an ideograph, as Blink
        /// shapes it.
        fn halveUpright(p: *P, cluster: *Cluster) void {
            const character = &p.work.characters[cluster.character];
            const language = p.work.runs[cluster.run].style.language;
            var room: [8]u8 = undefined;
            const text = p.afterHan(cluster.face, character.code, &room) orelse return;
            const plain = p.shapeLast(cluster.face, text, true, language, 0) orelse return;
            const half = p.shapeLast(cluster.face, text, true, language, tts.featureTag("vhal")) orelse return;
            cluster.advance += @as(f32, @floatFromInt(half.advance - plain.advance)) * cluster.scale;
            cluster.width = cluster.advance;
            cluster.inner.e -= @as(f32, @floatFromInt(half.y_offset - plain.y_offset)) * cluster.scale;
        }

        /// Whether a character of `run` goes on in a stretch `leader`
        /// started: in its font, at its size, in its language, with its
        /// spacing, kerning and capitals.
        fn joins(leader: *const Run, run: *const Run) bool {
            if (leader.face != run.face or leader.style.font_size != run.style.font_size) return false;
            if (leader.style.language != run.style.language) return false;
            if (leader.style.kerning != run.style.kerning or leader.style.small_caps != run.style.small_caps) return false;
            return leader.letter == run.letter;
        }

        /// The stretch gathered shaped by its font, `face`, in the
        /// direction of its bidirectional `level`, its glyphs taken into
        /// clusters by the character each stands for. The first
        /// `upright` of the work's features are `vert` on the bytes that
        /// stand upright in a column: shaped in the font's forms for one
        /// (since 1.23), as Blink shapes a column's upright stretch from
        /// the top down - and since 1.24 `halt` on those of a character
        /// `text-spacing-trim` drops half of (`trimChunk`).
        fn shapeStretch(p: *P, l: *Lay, length: u32, leader: *const Run, face: u8, level: u8, upright: usize) void {
            if (length == 0) return;
            const work = p.work;
            const font = &work.faces[face];
            const scale = leader.style.font_size / @as(f32, @floatFromInt(font.metrics.units_per_em));
            // The font's own height where the glyph is not the span's.
            const ascent = if (face == leader.face) leader.ascent else @as(f32, @floatFromInt(font.metrics.ascender)) * scale;
            const descent = if (face == leader.face) leader.descent else @as(f32, @floatFromInt(font.metrics.descender)) * scale;
            const features = &work.features;
            var feature_count: usize = upright;
            // Letters set apart are not joined into the ligatures a font
            // offers.
            if (leader.letter != 0) {
                features[feature_count] = .{ .tag = tts.featureTag("liga"), .value = 0 };
                features[feature_count + 1] = .{ .tag = tts.featureTag("clig"), .value = 0 };
                feature_count += 2;
            }
            if (!leader.style.kerning) {
                features[feature_count] = .{ .tag = tts.featureTag("kern"), .value = 0 };
                feature_count += 1;
            }
            if (leader.style.small_caps) {
                features[feature_count] = .{ .tag = tts.featureTag("smcp") };
                feature_count += 1;
            }
            features[feature_count] = .{};
            var shaped: tts.ShapedRun = .{ .glyphs = &work.shaped, .room = max_shaped };
            const outline = font.opened.?.outline;
            const direction = if (level & 1 != 0) tts.TTS_RIGHT_TO_LEFT else tts.TTS_LEFT_TO_RIGHT;
            if (p.ext.ShapeText(outline, work.stretch[0..length], direction, leader.style.language, if (feature_count > 0) features else null, &shaped) != tts.TTS_OK) return;
            var cluster: ?*Cluster = null;
            var byte: u32 = 0;
            var units: i32 = 0;
            for (work.shaped[0..@min(shaped.count, max_shaped)]) |glyph| {
                if (cluster == null or glyph.cluster != byte) {
                    if (l.cluster_count == max_glyphs or glyph.cluster >= length) return;
                    byte = glyph.cluster;
                    const character = work.stretch_characters[glyph.cluster];
                    const run_index = work.characters[character].run;
                    const run = &work.runs[run_index];
                    cluster = &work.clusters[l.cluster_count];
                    const own = face == run.face;
                    cluster.?.* = .{ .first = l.glyph_count, .character = character, .run = run_index, .face = face, .scale = scale, .ascent = if (own) run.ascent else ascent, .descent = if (own) run.descent else descent, .level = level };
                    l.cluster_count += 1;
                    units = 0;
                }
                if (l.glyph_count == max_glyphs) return;
                const into = cluster.?;
                // Font units, y up, into the text's.
                work.glyphs[l.glyph_count] = .{
                    .glyph = glyph.glyph,
                    .x = @as(f32, @floatFromInt(units + glyph.x_offset)) * scale,
                    .y = -@as(f32, @floatFromInt(glyph.y_offset)) * scale,
                };
                l.glyph_count += 1;
                into.count += 1;
                const advance = @as(f32, @floatFromInt(glyph.advance)) * scale;
                into.advance += advance;
                into.width = @max(into.width, advance);
                units += glyph.advance;
            }
        }

        /// In vertical text, each cluster set for its column: one that
        /// stands upright - by its character, or every one of a span
        /// whose `text-orientation` is `upright` - turned back up and set
        /// by its first glyph's vertical measures (since 1.7): its
        /// vertical origin on the line, its middle across the column,
        /// and the column's advance. The others are moved so their
        /// middle is on the line. Where the font gives no vertical
        /// measures, an upright cluster is turned about its middle.
        fn turnUpright(p: *P, clusters: []Cluster) void {
            for (clusters) |*cluster| {
                const middle = (cluster.ascent + cluster.descent) / 2;
                const stands = p.standsUpright(cluster.character);
                var column: sdk.truetype.VerticalMetrics = undefined;
                const outline = p.work.faces[cluster.face].opened.?.outline;
                if (stands and cluster.count != 0 and p.ext.GlyphVerticalMetrics(outline, p.work.glyphs[cluster.first].glyph, &column)) {
                    // A point of the glyph, x right and y down from its
                    // origin, onto the line before it is turned: down
                    // the column from the vertical origin, across it
                    // from the middle of the advance.
                    const origin_x = @as(f32, @floatFromInt(column.origin_x)) * cluster.scale;
                    const origin_y = @as(f32, @floatFromInt(column.origin_y)) * cluster.scale;
                    cluster.inner = .{ .a = 0, .b = -1, .c = 1, .d = 0, .e = origin_y, .f = origin_x };
                    cluster.advance = @as(f32, @floatFromInt(column.advance)) * cluster.scale;
                    cluster.width = cluster.advance;
                    cluster.ascent = origin_x;
                    cluster.descent = -origin_x;
                    if (p.work.characters[cluster.character].trimmed) p.halveUpright(cluster);
                } else if (stands) {
                    cluster.inner = Matrix.translate(0, middle).then(rotateAt(-90, cluster.width / 2, -middle));
                    cluster.ascent = cluster.width / 2;
                    cluster.descent = -cluster.width / 2;
                } else cluster.lift = middle;
            }
        }

        /// `letter-spacing` after each cluster of a script that is set
        /// apart but the chunk's last - a cluster it brings to no advance
        /// is not drawn - and `word-spacing` after each that separates
        /// words.
        fn spaceOut(p: *P, clusters: []Cluster) void {
            const work = p.work;
            var letters = false;
            var words = false;
            for (clusters) |cluster| {
                if (work.runs[cluster.run].letter != 0) letters = true;
                if (work.runs[cluster.run].word != 0) words = true;
            }
            if (letters) for (clusters, 0..) |*cluster, index| {
                if (!text_.spaceable(work.characters[cluster.character].code)) continue;
                if (index + 1 < clusters.len) cluster.advance += work.runs[cluster.run].letter;
                if (!(cluster.advance > 0)) {
                    cluster.advance = 0;
                    cluster.width = 0;
                    cluster.count = 0;
                }
            };
            if (words) for (clusters) |*cluster| {
                if (text_.separatesWords(work.characters[cluster.character].code)) cluster.advance += work.runs[cluster.run].word;
            };
        }

        /// Each span's `textLength`: its clusters in a row spaced out to
        /// it, or - `lengthAdjust="spacingAndGlyphs"` - stretched to it.
        /// Their own widths are what is fitted, any other spacing left out.
        fn fitLength(p: *P, clusters: []Cluster) void {
            var start: usize = 0;
            while (start < clusters.len) {
                const run_index = clusters[start].run;
                var end = start + 1;
                while (end < clusters.len and clusters[end].run == run_index) end += 1;
                const segment = clusters[start..end];
                start = end;
                const run = &p.work.runs[run_index];
                const target = run.length orelse continue;
                var width: f32 = 0;
                for (segment) |cluster| width += cluster.width;
                if (!run.stretch_glyphs) {
                    const gap = if (segment.len > 1) (target - width) / @as(f32, @floatFromInt(segment.len - 1)) else 0;
                    for (segment) |*cluster| {
                        cluster.advance = cluster.width + gap;
                        cluster.spacing = gap;
                    }
                } else {
                    const factor = target / width;
                    if (!(factor >= 0.001)) continue;
                    for (segment) |*cluster| {
                        cluster.stretch = factor;
                        cluster.advance *= factor;
                        cluster.width *= factor;
                    }
                }
            }
        }

        /// What `dx` and `dy` move each cluster by: those of the
        /// characters up to its own, added up.
        fn shiftClusters(p: *P, clusters: []Cluster, vertical: bool) void {
            var sum_x: f32 = 0;
            var sum_y: f32 = 0;
            for (clusters) |*cluster| {
                const character = &p.work.characters[cluster.character];
                sum_x += character.dx;
                sum_y += character.dy;
                // Vertical text is laid out across and turned.
                cluster.shift_x = if (vertical) sum_y else sum_x;
                cluster.shift_y = if (vertical) -sum_x else sum_y;
            }
        }

        /// A chunk set on a line at its place - or where the last one ended
        /// - moved by its `text-anchor`, each cluster by its shifts and
        /// turned by its `rotate`. Vertical text is set across and turned
        /// down the column.
        fn layOnLine(p: *P, l: *Lay, clusters: []Cluster, head: *const Character) void {
            const work = p.work;
            const x0 = head.x orelse l.x;
            const y0 = head.y orelse l.y;
            clusters[0].apart = true;
            for (clusters[1..], 1..) |*cluster, index| {
                const before = &clusters[index - 1];
                if (cluster.shift_x != before.shift_x or cluster.shift_y != before.shift_y) cluster.apart = true;
            }
            var left: f32 = std.math.inf(f32);
            var right: f32 = -std.math.inf(f32);
            var advance: f32 = 0;
            for (clusters) |cluster| {
                const from = advance + cluster.shift_x;
                const to = from + cluster.advance - cluster.spacing;
                left = @min(left, @min(from, to));
                right = @max(right, @max(from, to));
                advance += cluster.advance;
            }
            // The shifts of the first and the last read: the chunk starts
            // at the first, and the next goes on from the last.
            var x = readEnd(clusters, .first).shift_x - left + anchorOffset(anchorOf(&work.runs[head.run].style, l.vertical), right - left);
            const line = if (l.vertical) rotateAt(90, x0, y0) else Matrix{};
            for (clusters) |*cluster| {
                const run = &work.runs[cluster.run];
                var m = line.then(Matrix.translate(x0 + x + cluster.shift_x, y0 + run.baseline + cluster.lift + cluster.shift_y));
                if (cluster.stretch != 1) m = m.then(Matrix.scale(cluster.stretch, 1));
                const angle = work.characters[cluster.character].rotate;
                if (angle != 0) {
                    m = m.then(Matrix.rotate(angle));
                    cluster.apart = true;
                }
                cluster.matrix = m;
                x += cluster.advance;
            }
            const last = readEnd(clusters, .last);
            var end_x = x + last.shift_x;
            var end_y = last.shift_y;
            if (l.vertical) std.mem.swap(f32, &end_x, &end_y);
            l.x = x0 + end_x;
            l.y = y0 + end_y;
        }

        /// A chunk set along its `textPath`: each cluster's middle at its
        /// distance along the path - from the `startOffset`, the chunk's
        /// `x` and its anchor - turned the way the path goes there, and
        /// moved off it by its `dy` and its baseline. One past either end
        /// is not drawn. `side="right"` sets it along the path walked
        /// backwards.
        fn layOnPath(p: *P, l: *Lay, clusters: []Cluster, head: *const Character, path_node: u32) void {
            const work = p.work;
            l.x = 0;
            l.y = 0;
            const saved = p.ownPath() orelse {
                for (clusters) |*cluster| cluster.hidden = true;
                return;
            };
            defer p.pathBack(saved);
            var path_matrix: Matrix = .{};
            if (!p.buildTextPath(path_node, l.viewport, &path_matrix)) {
                for (clusters) |*cluster| cluster.hidden = true;
                return;
            }
            const length = p.vb.PathLength(p.path, &path_matrix);
            var start: f32 = 0;
            if (p.doc.get(path_node, .startOffset)) |text| if (values.length(text)) |given| {
                start = if (given.percent) length * given.value / 100 else p.lengthIn(given, .other, l.viewport, path_node, work.runs[head.run].style.font_size);
            };
            const backwards = if (p.doc.get(path_node, .side)) |text| std.mem.eql(u8, values.trim(text), "right") else false;
            var total: f32 = 0;
            for (clusters) |cluster| total += cluster.advance;
            const own = if (l.vertical) head.y else head.x;
            var advance = (own orelse 0) + start + anchorOffset(anchorOf(&work.runs[head.run].style, l.vertical), total);
            for (clusters) |*cluster| {
                const run = &work.runs[cluster.run];
                const half = cluster.width / 2;
                const along = advance + cluster.shift_x + half;
                advance += cluster.advance;
                cluster.apart = true;
                var point: vector.Point = undefined;
                var angle: f32 = undefined;
                const distance = if (backwards) length - along else along;
                if (!(along >= 0) or !p.vb.PathPointAt(p.path, &path_matrix, distance, &point, &angle)) {
                    cluster.hidden = true;
                    continue;
                }
                if (backwards) angle += 180;
                var m = Matrix.translate(point.x, point.y).then(Matrix.rotate(angle)).then(Matrix.translate(-half, cluster.shift_y + run.baseline));
                const turn = work.characters[cluster.character].rotate;
                if (turn != 0) m = m.then(Matrix.rotate(turn));
                if (cluster.lift != 0) m = m.then(Matrix.translate(0, cluster.lift));
                if (cluster.stretch != 1) m = m.then(Matrix.scale(cluster.stretch, 1));
                cluster.matrix = m;
                l.x = point.x + cluster.advance;
                l.y = point.y;
            }
        }

        /// The path a `textPath` follows into the work's path: its own
        /// `path`, unless that draws nothing, or the shape its `href`
        /// names, with that one's transform in `path_matrix`. False for
        /// none.
        fn buildTextPath(p: *P, node: u32, viewport: [2]f32, path_matrix: *Matrix) bool {
            path_matrix.* = .{};
            if (p.doc.get(node, .path)) |path_data| {
                p.vb.ClearPath(p.path);
                _ = p.vb.AddPathData(p.path, path_data.ptr, @intCast(path_data.len));
                if (p.vb.PathLength(p.path, null) > 0) return true;
            }
            const named = p.doc.byHref(p.doc.get(node, .href) orelse return false) orelse return false;
            if (!isShape(p.doc.nodes[named].tag)) return false;
            if (!p.buildShape(named, 0, viewport)) return false;
            path_matrix.* = p.ownTransform(named, 0, viewport);
            return true;
        }

        /// Whether a `textPath` has a path to follow.
        fn pathOfText(p: *P, node: u32, viewport: [2]f32) bool {
            const saved = p.ownPath() orelse return false;
            defer p.pathBack(saved);
            var path_matrix: Matrix = undefined;
            return p.buildTextPath(node, viewport, &path_matrix);
        }

        /// The box of the clusters laid out, through `outer`: each one's
        /// advance by its font's height - its ascent and its descent
        /// each rounded to whole pixels at the size the text is drawn,
        /// `scale` pixels a unit, as Blink's `SimpleFontData` rounds them
        /// for the scaled font an SVG text is drawn in (since 1.20) -, and
        /// the lines decorating them.
        fn boxOf(p: *P, count: u32, outer: Matrix, scale: f32) ?vector.Rect {
            const work = p.work;
            var box: ?vector.Rect = null;
            const s = if (scale > 0 and std.math.isFinite(scale)) scale else 1;
            for (work.clusters[0..count]) |cluster| {
                if (cluster.hidden) continue;
                const m = outer.then(cluster.matrix).then(cluster.inner);
                const width = if (cluster.advance > 0) cluster.advance else 1;
                const ascent = @round(cluster.ascent * s) / s;
                const descent = -@round(-cluster.descent * s) / s;
                const corners = [4]vector.Point{ .{ .x = 0, .y = -ascent }, .{ .x = width, .y = -ascent }, .{ .x = width, .y = -descent }, .{ .x = 0, .y = -descent } };
                for (corners) |corner| box = unite(box, pointBox(m.apply(corner)));
            }
            var start: u32 = 0;
            while (start < count) {
                var end = start + 1;
                while (end < count and work.clusters[end].run == work.clusters[start].run) end += 1;
                for (0..3) |kind| _ = p.decorate(start, end, kind, &box, outer);
                start = end;
            }
            return box;
        }

        /// A span's font, and what it draws itself of the styles the font
        /// has no face for.
        fn runOf(p: *P, style: *const Style) Run {
            var want = wantOf(style);
            const face = p.faceFor(style.font_family, &want);
            var run = Run{ .style = style.*, .face = face };
            if (face == no_face) return run;
            const f = &p.work.faces[face];
            const m = &f.metrics;
            const em: f32 = @floatFromInt(m.units_per_em);
            const scale = style.font_size / em;
            run.scale = scale;
            const drawn = f.opened.?.style;
            // About twelve degrees.
            if (want.italic and drawn & graphics.FSF_ITALIC == 0) run.lean = 0.21;
            const drawn_bold = f.weighted or m.weight >= text_.bold_weight or drawn & graphics.FSF_BOLD != 0;
            if (want.weight >= text_.bold_weight and !drawn_bold) run.thicken = style.font_size / 24;
            // Its measures, where the font gives them and where most
            // fonts have them where it does not.
            run.ascent = @as(f32, @floatFromInt(m.ascender)) * scale;
            run.descent = @as(f32, @floatFromInt(m.descender)) * scale;
            run.x_height = if (m.x_height > 0) @as(f32, @floatFromInt(m.x_height)) * scale else (run.ascent - run.descent) * 0.45;
            run.under = (if (m.underline_position != 0) @as(f32, @floatFromInt(m.underline_position)) else -em / 9) * scale;
            run.thickness = (if (m.underline_thickness > 0) @as(f32, @floatFromInt(m.underline_thickness)) else em / 12) * scale;
            run.strike = if (m.strikeout_position != 0) @as(f32, @floatFromInt(m.strikeout_position)) * scale else run.x_height / 2;
            run.sub = (if (m.subscript_offset > 0) @as(f32, @floatFromInt(m.subscript_offset)) else em / 5) * scale;
            run.super = (if (m.superscript_offset > 0) @as(f32, @floatFromInt(m.superscript_offset)) else em * 2 / 5) * scale;
            return run;
        }

        /// The font for a `font-family` list and what is wanted of it,
        /// which the words of a name the disk has nothing of may add to;
        /// `no_face` for none (`text.zig` says how a name is read). The
        /// generic family the first such name looks like, else a serif,
        /// is the font when no name of the list is found; a disk without
        /// it has sans, then Go's.
        fn faceFor(p: *P, families: []const css.Family, want: *Want) u8 {
            var guessed = false;
            var look: ?text_.Generic = null;
            for (families) |family| {
                const name = std.mem.span(family.name);
                if (p.listedFace(&family, want)) |at| {
                    if (at != no_face) return at;
                    continue;
                }
                // A drawing program's own font, "Arial-BoldMT": what its
                // name says of it.
                if (!guessed) {
                    guessed = true;
                    look = text_.lookOf(name);
                    if (text_.nameSaysBold(name)) want.weight = @max(want.weight, 700);
                    if (text_.nameSaysItalic(name)) want.italic = true;
                }
            }
            const last = look orelse .serif;
            if (p.genericFace(last, want)) |at| return at;
            if (last != .serif) {
                if (p.genericFace(.serif, want)) |at| return at;
            }
            const sans = p.faceOf("sans.font", want);
            if (sans != no_face) return sans;
            return p.faceOf("go.font", want);
        }

        /// The face a family of a `font-family` list is: of a generic
        /// family as font.prefs names it, of the disk's family by the
        /// name, or of the generic family a well-known font's name stands
        /// for; `no_face` for one of them that does not open, and null for
        /// a name that is none of them.
        fn listedFace(p: *P, family: *const css.Family, want: *const Want) ?u8 {
            if (genericOf(family.generic)) |generic| return p.genericFace(generic, want) orelse no_face;
            const name = std.mem.span(family.name);
            if (name.len <= face_name) {
                var named: [face_name + 1]u8 = undefined;
                @memcpy(named[0..name.len], name);
                named[name.len] = 0;
                var found: [face_name + 1]u8 = undefined;
                if (p.ext.FindFamily(@ptrCast(&named), &found, found.len)) return p.faceOf(std.mem.sliceTo(&found, 0), want);
            }
            if (text_.standInOf(name)) |generic| return p.genericFace(generic, want) orelse no_face;
            return null;
        }

        /// The face of the family font.prefs names for `generic`; null
        /// when it names none or it does not open.
        fn genericFace(p: *P, generic: text_.Generic, want: *const Want) ?u8 {
            var found: [face_name + 1]u8 = undefined;
            if (!p.ext.GenericFamily(@intFromEnum(generic), &found, found.len)) return null;
            const at = p.faceOf(std.mem.sliceTo(&found, 0), want);
            return if (at != no_face) at else null;
        }

        /// The face of `family` nearest `want`: the one opened for it, or
        /// opened now - at `opsz` the size `want.optical` names when the
        /// font has that axis, and at its default where it has not.
        fn faceOf(p: *P, family: []const u8, want: *const Want) u8 {
            var plain = want.*;
            plain.optical = 0;
            const base = p.faceAt(family, &plain);
            if (base == no_face or want.optical == 0 or !p.work.faces[base].optical) return base;
            const at = p.faceAt(family, want);
            return if (at != no_face) at else base;
        }

        /// A font of the picture's, opened the first time it is asked for;
        /// `no_face` when it cannot be - which is remembered too.
        fn faceAt(p: *P, family: []const u8, want: *const Want) u8 {
            const faces = p.work.faces[0..p.face_count];
            for (faces, 0..) |*f, i| {
                if (f.want.same(want) and std.mem.eql(u8, f.familyName(), family)) return if (f.opened != null) @intCast(i) else no_face;
            }
            if (p.face_count == max_faces or family.len > face_name) return no_face;
            var face = Face{ .want = want.*, .opened = null, .metrics = .{} };
            @memcpy(face.family[0..family.len], family);
            face.family_len = @intCast(family.len);
            face.opened = p.ext.OpenFace(&face.family, want);
            if (face.opened) |opened| {
                p.ext.FontMetrics(opened.outline, &face.metrics);
                if (face.metrics.units_per_em == 0) {
                    p.ext.CloseFace(opened);
                    face.opened = null;
                } else {
                    var axes: [16]sdk.truetype.Axis = undefined;
                    const count = p.ext.FontAxes(opened.outline, &axes, axes.len);
                    for (axes[0..@min(count, axes.len)]) |axis| {
                        if (axis.tag == sdk.truetype.tableTag("opsz")) face.optical = true;
                        if (axis.tag == sdk.truetype.tableTag("wght")) face.weighted = true;
                    }
                }
            }
            p.work.faces[p.face_count] = face;
            p.face_count += 1;
            return if (face.opened != null) @intCast(p.face_count - 1) else no_face;
        }

        /// The font a character of `run` is drawn in: the span's own
        /// where it has a glyph for it, else the first of the rest of its
        /// `font-family` list that has, else the first fallback family
        /// that has - in the styles the span asks for - else the span's
        /// own again, which draws what it draws for a character it lacks.
        fn faceOfCharacter(p: *P, run: *const Run, code: u32) u8 {
            const own = run.face;
            if (code < 0x20 or p.hasGlyph(own, code)) return own;
            const want = wantOf(&run.style);
            for (run.style.font_family) |*family| {
                const face = p.listedFace(family, &want) orelse continue;
                if (face != no_face and face != own and p.hasGlyph(face, code)) return face;
            }
            const count = p.fallbackCount();
            for (p.work.fallbacks[0..count]) |*name| {
                const face = p.faceOf(std.mem.sliceTo(name, 0), &want);
                if (face != no_face and face != own and p.hasGlyph(face, code)) return face;
            }
            return own;
        }

        fn hasGlyph(p: *P, face: u8, code: u32) bool {
            return p.ext.GlyphIndex(p.work.faces[face].opened.?.outline, code) != 0;
        }

        /// How many fallback families there are, their names read into
        /// the work the first time.
        fn fallbackCount(p: *P) u32 {
            if (p.fallback_count) |count| return count;
            var count: u32 = 0;
            while (count < max_fallbacks) : (count += 1) {
                const name = &p.work.fallbacks[count];
                if (!p.ext.FallbackFamily(count, name, fallback_name + 1)) break;
            }
            p.fallback_count = count;
            return count;
        }

        fn closeFaces(p: *P) void {
            for (p.work.faces[0..p.face_count]) |f| if (f.opened) |opened| p.ext.CloseFace(opened);
            p.face_count = 0;
        }

        /// The clusters `start` to `end`, of one span: the lines under and
        /// over it, its glyphs as one shape, filled and stroked as a shape
        /// of the span's style is, and the line through it - as SVG 2 has
        /// it, each a shape of its own, so a line crossing a glyph the
        /// other way round is no hole.
        fn drawClusters(p: *P, start: u32, end: u32, matrix: *const Matrix, viewport: [2]f32, again: *Again) void {
            const work = p.work;
            const run_index = work.clusters[start].run;
            if (!work.runs[run_index].style.visible) return;
            // Its glyphs' cells alone, in its fill (`hit_boxes`, since
            // 1.21): no lines, no stroke, no glyph in colour.
            if (p.media.hit_boxes and p.clipping == null) {
                p.vb.ClearPath(p.path);
                if (p.cells(start, end, again.scale)) p.fillCells(&work.runs[run_index], matrix, viewport);
                p.layAgain(again);
                p.vb.ClearPath(p.path);
                return;
            }
            for ([_]usize{ line_under, line_over }) |kind| {
                p.vb.ClearPath(p.path);
                if (p.decorate(start, end, kind, null, .{})) {
                    p.paintRun(&work.runs[work.runs[run_index].lines[kind]], matrix, false, viewport);
                    p.layAgain(again);
                }
            }
            p.vb.ClearPath(p.path);
            const run = &work.runs[run_index];
            var pending = false;
            for (work.clusters[start..end]) |cluster| {
                if (cluster.hidden) continue;
                const m = cluster.matrix.then(cluster.inner);
                const outline = work.faces[cluster.face].opened.?.outline;
                for (work.glyphs[cluster.first..][0..cluster.count]) |glyph| {
                    // A glyph the font draws in colour is drawn so, in
                    // its place - but in a clip its outline alone counts.
                    if (p.clipping == null) {
                        const placed = matrix.then(m).then(.{ .a = cluster.scale, .c = run.lean * cluster.scale, .d = -cluster.scale, .e = glyph.x, .f = glyph.y });
                        const flush: Flush = .{ .run = run, .matrix = matrix, .viewport = viewport, .again = again, .pending = &pending };
                        if (p.drawInColour(outline, glyph.glyph, placed, &flush)) continue;
                    }
                    var segments = truetype.Segments{ .verbs = &work.glyph_verbs, .points = &work.glyph_points, .verb_room = glyph_verbs, .point_room = glyph_points };
                    var result = p.ext.GlyphSegments(outline, glyph.glyph, &segments);
                    var own_room: ?Room = null;
                    defer if (own_room) |room| p.ext.FreeRoom(room);
                    if (result == truetype.TRUETYPEERR_ROOM) {
                        // More than the block holds: room for this glyph
                        // alone, its points first and its verbs behind them.
                        const verb_count = segments.verb_count;
                        const point_count = segments.point_count;
                        const points_bytes = @as(u64, point_count) * @sizeOf(vector.Point);
                        // More than one allocation can be.
                        if (points_bytes + verb_count > most_room) continue;
                        const room = p.ext.AllocRoom(@intCast(points_bytes + verb_count)) orelse continue;
                        own_room = room;
                        segments = .{ .verbs = room.ptr + @as(usize, @intCast(points_bytes)), .points = @ptrCast(room.ptr), .verb_room = verb_count, .point_room = point_count };
                        result = p.ext.GlyphSegments(outline, glyph.glyph, &segments);
                    }
                    if (result != truetype.TRUETYPE_OK) continue;
                    // Font units, y up, into the cluster's - scaled,
                    // leaned, turned over - and the cluster's into the
                    // text's.
                    for (segments.points[0..segments.point_count]) |*point| {
                        point.* = m.apply(.{ .x = glyph.x + (point.x + run.lean * point.y) * cluster.scale, .y = glyph.y - point.y * cluster.scale });
                    }
                    _ = p.vb.AddSegments(p.path, segments.verbs, segments.verb_count, segments.points, segments.point_count);
                    pending = true;
                }
            }
            p.paintRun(run, matrix, true, viewport);
            p.layAgain(again);
            p.vb.ClearPath(p.path);
            if (p.decorate(start, end, line_through, null, .{})) {
                p.paintRun(&work.runs[work.runs[run_index].lines[line_through]], matrix, false, viewport);
                p.layAgain(again);
            }
        }

        /// The glyphs of a span gathered in the path so far, and what they
        /// are painted with: painted, before a glyph in colour is drawn
        /// over them.
        const Flush = struct {
            run: *const Run,
            matrix: *const Matrix,
            viewport: [2]f32,
            again: *Again,
            pending: *bool,

            fn now(flush: *const Flush, p: *P) void {
                if (!flush.pending.*) return;
                p.paintRun(flush.run, flush.matrix, true, flush.viewport);
                p.layAgain(flush.again);
                p.vb.ClearPath(p.path);
                flush.pending.* = false;
            }
        };

        /// A glyph drawn in colour, through `placed` - the font's units, y
        /// up, into pixels: by the first of its colour layers, the SVG
        /// document that draws it and its picture that the font has and
        /// that can be read, the span's glyphs before it painted first.
        /// False for a glyph drawn in none of them, whose outline is then
        /// drawn as any other's.
        fn drawInColour(p: *P, outline: *truetype.Outline, glyph: u32, placed: Matrix, flush: *const Flush) bool {
            // A shadow is of its outline (`shadow`).
            if (p.shadow != null) return false;
            const count = p.ext.GlyphPaints(outline, glyph, null, 0);
            if (count != 0) {
                flush.now(p);
                if (p.drawPaints(outline, glyph, count, placed, foregroundOf(&flush.run.style))) return true;
            }
            var glyph_document: truetype.Document = undefined;
            if (p.ext.GlyphDocument(outline, glyph, &glyph_document)) {
                // A document drawn y down, the glyph above its line.
                if (p.drawGlyphDocument(&glyph_document, glyph, placed.then(Matrix.scale(1, -1)), flush)) return true;
            }
            var picture: truetype.Picture = undefined;
            if (p.ext.GlyphPicture(outline, glyph, &picture)) {
                if (p.drawGlyphPicture(&picture, placed, flush)) return true;
            }
            return false;
        }

        /// The colour of a text that a glyph's colour layers draw in where
        /// they say the text's own: its fill's, when that is one colour,
        /// at its opacity; else black.
        fn foregroundOf(style: *const Style) vector.Colour {
            var colour: vector.Colour = switch (style.fill) {
                .colour => |given| given,
                .current => style.colour,
                else => .{},
            };
            colour.a *= style.fill_opacity;
            return colour;
        }

        /// A glyph's outline added to the path, in the font's units, y up.
        /// False for a glyph of none, or without the room for it.
        fn addGlyph(p: *P, outline: *truetype.Outline, glyph: u32) bool {
            const work = p.work;
            var segments = truetype.Segments{ .verbs = &work.glyph_verbs, .points = &work.glyph_points, .verb_room = glyph_verbs, .point_room = glyph_points };
            var result = p.ext.GlyphSegments(outline, glyph, &segments);
            var own_room: ?Room = null;
            defer if (own_room) |room| p.ext.FreeRoom(room);
            if (result == truetype.TRUETYPEERR_ROOM) {
                const points_bytes = @as(u64, segments.point_count) * @sizeOf(vector.Point);
                if (points_bytes + segments.verb_count > most_room) return false;
                const room = p.ext.AllocRoom(@intCast(points_bytes + segments.verb_count)) orelse return false;
                own_room = room;
                segments = .{ .verbs = room.ptr + @as(usize, @intCast(points_bytes)), .points = @ptrCast(room.ptr), .verb_room = segments.verb_count, .point_room = segments.point_count };
                result = p.ext.GlyphSegments(outline, glyph, &segments);
            }
            if (result != truetype.TRUETYPE_OK) return false;
            return p.vb.AddSegments(p.path, segments.verbs, segments.verb_count, segments.points, segments.point_count) == vector.VECTOR_OK;
        }

        /// A glyph of colour layers drawn: its `count` steps, through
        /// `placed` - the font's units, y up, into pixels - the text's
        /// own colour `foreground`. Each step's transform, clip and layer
        /// are vector.library's; a fill inside the clips fills the box
        /// where they all are. False without the memory for the steps.
        fn drawPaints(p: *P, outline: *truetype.Outline, glyph: u32, count: u32, placed: Matrix, foreground: vector.Colour) bool {
            // The steps; a stop for each; and room for as many transforms
            // and clips' boxes as there are steps, which none outnumber.
            const each = @sizeOf(truetype.PaintStep) + @sizeOf(vector.Stop) + @sizeOf(Matrix) + @sizeOf(vector.Rect);
            const bytes = @as(u64, count) * each;
            if (bytes > most_room) return false;
            const room = p.ext.AllocRoom(@intCast(bytes)) orelse return false;
            defer p.ext.FreeRoom(room);
            var at_byte: usize = 0;
            const steps: [*]truetype.PaintStep = @ptrCast(@alignCast(room.ptr));
            at_byte += @as(usize, count) * @sizeOf(truetype.PaintStep);
            const stops: [*]vector.Stop = @ptrCast(@alignCast(room.ptr + at_byte));
            at_byte += @as(usize, count) * @sizeOf(vector.Stop);
            const transforms: [*]Matrix = @ptrCast(@alignCast(room.ptr + at_byte));
            at_byte += @as(usize, count) * @sizeOf(Matrix);
            const boxes: [*]vector.Rect = @ptrCast(@alignCast(room.ptr + at_byte));
            const written = @min(p.ext.GlyphPaints(outline, glyph, steps, count), count);

            const whole = vector.Rect{ .width = @floatFromInt(p.size[0]), .height = @floatFromInt(p.size[1]) };
            var current = placed;
            var transform_count: u32 = 0;
            var clip_count: u32 = 0;
            var layer_count: u32 = 0;
            var at: u32 = 0;
            while (at < written) : (at += 1) {
                const step = &steps[at];
                switch (step.kind) {
                    truetype.STEP_PUSH_TRANSFORM => {
                        transforms[transform_count] = current;
                        transform_count += 1;
                        current = current.then(step.matrix);
                    },
                    truetype.STEP_POP_TRANSFORM => if (transform_count > 0) {
                        transform_count -= 1;
                        current = transforms[transform_count];
                    },
                    truetype.STEP_PUSH_CLIP_GLYPH, truetype.STEP_PUSH_CLIP_BOX => {
                        p.vb.ClearPath(p.path);
                        if (step.kind == truetype.STEP_PUSH_CLIP_GLYPH) {
                            _ = p.addGlyph(outline, step.glyph);
                        } else {
                            p.vb.AddRect(p.path, &.{ .x = step.x0, .y = step.y0, .width = step.x1 - step.x0, .height = step.y1 - step.y0 }, 0, 0);
                        }
                        var box: vector.Rect = .{};
                        if (!p.vb.PathBounds(p.path, &current, &box)) box = .{};
                        boxes[clip_count] = box;
                        clip_count += 1;
                        _ = p.vb.PushClip(p.canvas, p.path, &current, vector.RULE_NONZERO);
                    },
                    truetype.STEP_POP_CLIP => if (clip_count > 0) {
                        clip_count -= 1;
                        p.vb.PopClip(p.canvas);
                    },
                    truetype.STEP_FILL, truetype.STEP_FILL_GLYPH => {
                        const following = steps[at + 1 ..][0..@min(step.stop_count, written - at - 1)];
                        at += @intCast(following.len);
                        var paint = brushOf(step, following, stops, foreground);
                        p.vb.ClearPath(p.path);
                        if (step.kind == truetype.STEP_FILL) {
                            // The box all the clips are in, in pixels.
                            var region: ?vector.Rect = whole;
                            for (boxes[0..clip_count]) |box| region = meet(region orelse break, box);
                            const filled = region orelse continue;
                            if (!(filled.width > 0) or !(filled.height > 0)) continue;
                            p.vb.AddRect(p.path, &filled, 0, 0);
                            paint.matrix = current;
                            _ = p.vb.FillPath(p.canvas, p.path, null, &paint, vector.RULE_NONZERO);
                        } else {
                            if (!p.addGlyph(outline, step.glyph)) continue;
                            paint.matrix = step.matrix;
                            _ = p.vb.FillPath(p.canvas, p.path, &current, &paint, vector.RULE_NONZERO);
                        }
                    },
                    truetype.STEP_PUSH_LAYER => {
                        _ = p.vb.PushBlendLayer(p.canvas, 1, blend_of_compose[@min(step.mode, blend_of_compose.len - 1)]);
                        layer_count += 1;
                    },
                    truetype.STEP_POP_LAYER => if (layer_count > 0) {
                        layer_count -= 1;
                        p.vb.PopLayer(p.canvas);
                    },
                    else => {},
                }
            }
            while (clip_count > 0) : (clip_count -= 1) p.vb.PopClip(p.canvas);
            while (layer_count > 0) : (layer_count -= 1) p.vb.PopLayer(p.canvas);
            p.vb.ClearPath(p.path);
            return true;
        }

        /// The SVG document that draws a glyph, through `placed` - the
        /// font's units, y down, into pixels: the document whole, or of
        /// one for more glyphs its element `glyph` and the glyph's number,
        /// drawn in the styles it inherits and without its parents'
        /// transforms. The span's glyphs before it are painted first.
        /// False for a document that cannot be read, or without that
        /// element.
        fn drawGlyphDocument(p: *P, glyph_document: *const truetype.Document, glyph: u32, placed: Matrix, flush: *const Flush) bool {
            const bytes = glyph_document.bytes orelse return false;
            const opened = p.ext.OpenImageBytes(bytes[0..glyph_document.size]) orelse return false;
            defer p.ext.CloseImage(opened);
            const text = opened.document orelse return false;
            var nested = p.openDocument(text) orelse return false;
            defer p.closeDocument(&nested);
            var element: u32 = 0;
            if (glyph_document.first != glyph_document.last) {
                var name: [16]u8 = undefined;
                const prefix = "glyph";
                @memcpy(name[0..prefix.len], prefix);
                var digits: [10]u8 = undefined;
                var digit_count: usize = 0;
                var rest = glyph;
                while (true) {
                    digits[digit_count] = @intCast('0' + rest % 10);
                    digit_count += 1;
                    rest /= 10;
                    if (rest == 0) break;
                }
                for (0..digit_count) |nth| name[prefix.len + nth] = digits[digit_count - 1 - nth];
                element = nested.doc.byId(name[0 .. prefix.len + digit_count]) orelse return false;
            }
            const path = p.vb.CreatePath() orelse return false;
            defer p.vb.DisposePath(path);
            flush.now(p);
            var inner = p.nestedPainter(&nested, path);
            const parent = nested.doc.nodes[element].parent;
            if (element == 0 or parent == none) {
                inner.walk(placed.then(nested.size.view), nested.size.viewport);
            } else {
                inner.prepare();
                inner.drawChildren(parent, element, placed, nested.size.viewport);
            }
            inner.closeFaces();
            inner.table.dispose(p.cb, p.ext);
            return true;
        }

        /// A glyph's picture drawn through `placed` - the font's units, y
        /// up, into pixels - where the font puts it, smoothly. The span's
        /// glyphs before it are painted first. False for a picture no
        /// datatype reads.
        fn drawGlyphPicture(p: *P, picture: *const truetype.Picture, placed: Matrix, flush: *const Flush) bool {
            const bytes = picture.bytes orelse return false;
            const opened = p.ext.OpenImageBytes(bytes[0..picture.size]) orelse return false;
            defer p.ext.CloseImage(opened);
            if (opened.document != null or opened.width == 0 or opened.height == 0) return false;
            flush.now(p);
            const width = @as(f32, @floatFromInt(opened.width)) * picture.pixel_x;
            const height = @as(f32, @floatFromInt(opened.height)) * picture.pixel_y;
            const top = if (picture.flags & truetype.PICTUREF_BOTTOM != 0) picture.y + height else picture.y;
            // Y down, its top left corner at the top.
            p.drawPicture(&opened, .{ .x = picture.x, .y = -top, .width = width, .height = height }, "none", placed.then(Matrix.scale(1, -1)), 1, false);
            p.vb.ClearPath(p.path);
            return true;
        }

        /// The path filled and stroked as a span's style says - `glyphs`,
        /// in its `paint-order`, and thickened where the font has no bold.
        fn paintRun(p: *P, run: *const Run, matrix: *const Matrix, glyphs: bool, viewport: [2]f32) void {
            // Smoothed as its text-rendering says.
            var own = run.style;
            own.aliased = own.text_aliased;
            const style = &own;
            // In a clip, their shape alone, by its rule.
            if (p.clipping) |rule| {
                const white = vector.Paint{ .colour = .{ .r = 1, .g = 1, .b = 1 } };
                _ = p.vb.FillPath(p.canvas, p.path, matrix, &white, rule);
                if (glyphs and run.thicken > 0) {
                    const thicker = vector.Stroke{ .width = run.thicken, .join = vector.JOIN_ROUND };
                    _ = p.vb.StrokePath(p.canvas, p.path, matrix, &white, &thicker);
                }
                return;
            }
            const stroked = style.stroke != .none and style.stroke_width.resolveAt(.other, viewport, style.font_size) > 0;
            // A shadow: its shape in the shadow's colour (`shadow`).
            if (p.shadow) |colour| {
                var paint = vector.Paint{ .colour = colour };
                if (style.aliased) paint.flags |= vector.PAINTF_ALIASED;
                if (style.fill != .none) {
                    _ = p.vb.FillPath(p.canvas, p.path, matrix, &paint, vector.RULE_NONZERO);
                    if (glyphs and run.thicken > 0) {
                        const thicker = vector.Stroke{ .width = run.thicken, .join = vector.JOIN_ROUND };
                        _ = p.vb.StrokePath(p.canvas, p.path, matrix, &paint, &thicker);
                    }
                }
                if (stroked) {
                    const stroke = p.strokeOf(style, viewport);
                    _ = p.vb.StrokePath(p.canvas, p.path, matrix, &paint, &stroke);
                }
                return;
            }
            const stroke_first = glyphs and style.stroke_first;
            if (stroked and stroke_first) p.strokeShape(style, matrix, 1, viewport);
            if (style.fill != .none) {
                const mark = p.picture_count;
                defer p.freePictures(mark);
                if (p.paintOf(style.fill, style.fill_opacity, style, matrix, viewport)) |paint| {
                    _ = p.vb.FillPath(p.canvas, p.path, matrix, &paint, vector.RULE_NONZERO);
                    if (glyphs and run.thicken > 0) {
                        const thicker = vector.Stroke{ .width = run.thicken, .join = vector.JOIN_ROUND };
                        _ = p.vb.StrokePath(p.canvas, p.path, matrix, &paint, &thicker);
                    }
                }
            }
            if (stroked and !stroke_first) p.strokeShape(style, matrix, 1, viewport);
        }

        /// The cells of the clusters `start` to `end` added to the path
        /// (`hit_boxes`, since 1.21): each its advance across and its
        /// font's ascent and descent down, rounded at `scale` as the
        /// text's box is (`boxOf`) - what Chrome finds a point on a span
        /// of text by -, each turned the same way round, so that cells
        /// that overlap fill all they cover. False for none.
        fn cells(p: *P, start: u32, end: u32, scale: f32) bool {
            const work = p.work;
            const s = if (scale > 0 and std.math.isFinite(scale)) scale else 1;
            var any = false;
            for (work.clusters[start..end]) |cluster| {
                if (cluster.hidden or !(cluster.advance > 0)) continue;
                const m = cluster.matrix.then(cluster.inner);
                const ascent = @round(cluster.ascent * s) / s;
                const descent = -@round(-cluster.descent * s) / s;
                const corners = [4]vector.Point{ .{ .x = 0, .y = -ascent }, .{ .x = cluster.advance, .y = -ascent }, .{ .x = cluster.advance, .y = -descent }, .{ .x = 0, .y = -descent } };
                var placed: [4]vector.Point = undefined;
                for (corners, &placed) |corner, *point| point.* = m.apply(corner);
                // Turned the other way by its matrix: back.
                if (m.a * m.d - m.b * m.c < 0) std.mem.swap(vector.Point, &placed[1], &placed[3]);
                const verbs = [5]u8{ vector.SEG_MOVE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_CLOSE };
                _ = p.vb.AddSegments(p.path, &verbs, verbs.len, &placed, placed.len);
                any = true;
            }
            return any;
        }

        /// The path - a span's cells - filled with the span's fill alone,
        /// smoothed as its text-rendering says (`hit_boxes`).
        fn fillCells(p: *P, run: *const Run, matrix: *const Matrix, viewport: [2]f32) void {
            var own = run.style;
            own.aliased = own.text_aliased;
            if (own.fill == .none) return;
            const mark = p.picture_count;
            defer p.freePictures(mark);
            if (p.paintOf(own.fill, own.fill_opacity, &own, matrix, viewport)) |paint| {
                _ = p.vb.FillPath(p.canvas, p.path, matrix, &paint, vector.RULE_NONZERO);
            }
        }

        /// The lines of decoration `kind` - `line_under`, `line_through`
        /// or `line_over` - of the clusters `start` to `end`, of one span,
        /// where its font has them: added to the path, or with `box` the
        /// box widened by them through `outer`. A line breaks where a
        /// cluster is placed apart from the one before. False for none.
        fn decorate(p: *P, start: u32, end: u32, kind: usize, box: ?*?vector.Rect, outer: Matrix) bool {
            const work = p.work;
            const run = &work.runs[work.clusters[start].run];
            if (run.lines[kind] == no_run) return false;
            const height = run.ascent - run.descent;
            const offset = if (run.vertical) switch (kind) {
                line_under => height / 2,
                line_over => -height / 2,
                else => 0,
            } else switch (kind) {
                line_under => -run.under,
                line_over => -run.ascent,
                else => -run.strike,
            };
            const top = offset - run.thickness / 2;
            const bottom = offset + run.thickness / 2;
            if (!(run.thickness > 0)) return false;
            var any = false;
            var at = start;
            while (at < end) {
                const head = &work.clusters[at];
                var width = head.advance;
                var next = at + 1;
                while (next < end and !work.clusters[next].apart) : (next += 1) width += work.clusters[next].advance;
                defer at = next;
                if (head.hidden or !(width > 0)) continue;
                const corners = [4]vector.Point{ .{ .x = 0, .y = top }, .{ .x = width, .y = top }, .{ .x = width, .y = bottom }, .{ .x = 0, .y = bottom } };
                if (box) |widened| {
                    for (corners) |corner| widened.* = unite(widened.*, pointBox(outer.then(head.matrix).apply(corner)));
                } else {
                    var placed: [4]vector.Point = undefined;
                    for (corners, &placed) |corner, *point| point.* = head.matrix.apply(corner);
                    const verbs = [5]u8{ vector.SEG_MOVE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_LINE, vector.SEG_CLOSE };
                    _ = p.vb.AddSegments(p.path, &verbs, verbs.len, &placed, placed.len);
                }
                any = true;
            }
            return any;
        }

        /// The box of a `text`'s glyphs in its units, through `m`.
        fn textBounds(p: *P, node: u32, delta: u32, m: Matrix, style: *const Style, viewport: [2]f32) ?vector.Rect {
            return p.layOut(node, delta, style, viewport, m, screenScale(p.bounds_space.then(m))).box;
        }

        // --- images -------------------------------------------------------------------

        /// An `image` drawn in its place: its picture, or the SVG document
        /// its address holds.
        fn drawImage(p: *P, node: u32, top: *const Frame) void {
            const style = p.styleOf(node, top.delta, &top.style);
            if (!style.shown or !style.visible) return;
            p.em = style.font_size;
            const href = p.doc.get(node, .href) orelse return;
            const picture = p.openImage(href) orelse return;
            defer p.ext.CloseImage(picture);
            const viewport = top.viewport;
            var size = [2]f32{ @floatFromInt(picture.width), @floatFromInt(picture.height) };
            var nested: ?Nested = null;
            defer if (nested) |*opened| p.closeDocument(opened);
            if (picture.document) |text| {
                nested = p.openDocument(text) orelse return;
                size = .{ nested.?.size.width, nested.?.size.height };
            }
            // Without a width or a height, the picture's own (SVG 2).
            const place = p.imageRect(node, top.delta, viewport, size[0], size[1]) orelse return;
            const matrix = top.matrix.then(p.ownTransform(node, top.delta, viewport));
            const t = p.through(node, &style, matrix, viewport);
            defer for (0..t.clips) |_| p.vb.PopClip(p.canvas);
            if (t.hidden) return;
            const aspect = p.doc.get(node, .preserveAspectRatio) orelse "";
            // A document's shapes may overlap: its opacity on a layer.
            const layered = layerFor(&t, &style, nested != null);
            if (layered) p.pushLayer(&style);
            const straight = if (t.filtered) p.straighten(node, &style, matrix, viewport) else null;
            const drawn = if (straight) |aside| aside.into.then(matrix) else matrix;
            if (nested) |*opened| {
                p.drawDocument(opened, place, aspect, drawn);
            } else p.drawPicture(&picture, place, aspect, drawn, if (layered) 1 else style.opacity, style.nearest);
            if (layered) {
                if (straight) |aside| {
                    p.putStraight(aside, node, matrix, &style, viewport);
                } else if (t.filtered) p.runFilters(node, matrix, &style, viewport);
                p.vb.PopLayer(p.canvas);
            }
        }

        /// An SVG document an `image` draws: its tree, its size as a
        /// picture, and the room they and its work block are in.
        const Nested = struct { room: Room, grown: ?Room, doc: Document, work: *Work, size: Intrinsic };

        /// The picture an address holds, through `ext`: a document an
        /// `image` draws has its `data:` addresses alone.
        fn openImage(p: *P, href: []const u8) ?Image {
            if (p.nesting != 0 and data.payloadOf(href) == null) return null;
            return p.ext.OpenImage(href);
        }

        /// `text` read into a tree to draw; null for text that is not an
        /// SVG document, too deep inside others, or without the room.
        fn openDocument(p: *P, given: []u8) ?Nested {
            if (p.nesting + 1 >= max_nesting) return null;
            // The entities its DOCTYPE declares put in.
            var text = given;
            var grown: ?Room = null;
            if (entity.declared(given)) |declared| {
                if (entity.expandedSize(given, &declared)) |size| {
                    const room = p.ext.AllocRoom(@max(size, 1)) orelse return null;
                    grown = room;
                    text = entity.expand(given, &declared, room[0..size]);
                }
            }
            const counts = document.count(text) orelse {
                if (grown) |room| p.ext.FreeRoom(room);
                return null;
            };
            const doc_bytes = document.bytesFor(counts);
            // The tree eight aligned, then the work block.
            const room = p.ext.AllocRoom(doc_bytes + 8 + @sizeOf(Work) + @alignOf(Work)) orelse {
                if (grown) |held| p.ext.FreeRoom(held);
                return null;
            };
            const tree_at = (@intFromPtr(room.ptr) + 7) & ~@as(usize, 7);
            const tree: [*]align(8) u8 = @ptrFromInt(tree_at);
            const doc = document.build(text, counts, tree[0..doc_bytes], p.doc.sorter);
            const work_at = (tree_at + doc_bytes + @alignOf(Work) - 1) & ~@as(usize, @alignOf(Work) - 1);
            return .{ .room = room, .grown = grown, .doc = doc, .work = @ptrFromInt(work_at), .size = intrinsic(&doc) };
        }

        fn closeDocument(p: *P, nested: *Nested) void {
            p.ext.FreeRoom(nested.room);
            if (nested.grown) |room| p.ext.FreeRoom(room);
        }

        /// A document drawn into `place` - in the units `matrix` takes to
        /// pixels - fitted as `aspect` says, as a picture its size is:
        /// its own painter on the same canvas, with its own path; cut to
        /// its place when sliced.
        fn drawDocument(p: *P, nested: *const Nested, place: vector.Rect, aspect: []const u8, matrix: Matrix) void {
            const size = nested.size;
            const fit = Matrix.translate(place.x, place.y).then(viewBoxMatrix(.{ .width = size.width, .height = size.height }, aspect, place.width, place.height));
            var clips: u8 = 0;
            defer for (0..clips) |_| p.vb.PopClip(p.canvas);
            if (sliced(aspect)) {
                p.vb.ClearPath(p.path);
                p.vb.AddRect(p.path, &place, 0, 0);
                if (p.vb.PushClip(p.canvas, p.path, &matrix, vector.RULE_NONZERO) == vector.VECTOR_OK) clips = 1;
            }
            const path = p.vb.CreatePath() orelse return;
            defer p.vb.DisposePath(path);
            var inner = p.nestedPainter(nested, path);
            inner.walk(matrix.then(fit).then(size.view), size.viewport);
            inner.closeFaces();
            inner.table.dispose(p.cb, p.ext);
        }

        /// The painter of a document drawn inside this one, on its canvas
        /// with a path of its own: styled as a picture its size is, for
        /// the screen this one is for.
        fn nestedPainter(p: *P, nested: *const Nested, path: *vector.Path) P {
            const media = styles.Media{ .width = nested.size.width, .height = nested.size.height, .dark = p.media.dark };
            return .{ .vb = p.vb, .ext = p.ext, .cb = p.cb, .media = media, .doc = &nested.doc, .canvas = p.canvas, .size = p.size, .path = path, .work = nested.work, .nesting = p.nesting + 1 };
        }

        /// A picture drawn into `place` - in the units `matrix` takes to
        /// pixels - fitted as `aspect`, a `preserveAspectRatio`, says; read
        /// at the nearest pixel, or smoothly.
        fn drawPicture(p: *P, picture: *const Image, place: vector.Rect, aspect: []const u8, matrix: Matrix, opacity: f32, nearest: bool) void {
            const iw: f32 = @floatFromInt(picture.width);
            const ih: f32 = @floatFromInt(picture.height);
            const fit = Matrix.translate(place.x, place.y).then(viewBoxMatrix(.{ .width = iw, .height = ih }, aspect, place.width, place.height));
            // Where it lands, inside its place: a sliced one is cut to it.
            const landed = boxThrough(fit, .{ .width = iw, .height = ih });
            const left = @max(landed.x, place.x);
            const right = @min(landed.x + landed.width, place.x + place.width);
            const upper = @max(landed.y, place.y);
            const lower = @min(landed.y + landed.height, place.y + place.height);
            if (!(right > left) or !(lower > upper)) return;
            p.vb.ClearPath(p.path);
            p.vb.AddRect(p.path, &.{ .x = left, .y = upper, .width = right - left, .height = lower - upper }, 0, 0);
            const paint = vector.Paint{
                .kind = vector.PAINT_IMAGE,
                .opacity = opacity,
                .image = picture.pens,
                .image_width = picture.width,
                .image_height = picture.height,
                .image_bytes_per_row = picture.bytes_per_row,
                .matrix = fit,
                .flags = if (nearest) vector.PAINTF_NEAREST else 0,
            };
            _ = p.vb.FillPath(p.canvas, p.path, &matrix, &paint, vector.RULE_NONZERO);
        }

        /// An `image`'s place: its `x`, `y`, `width` and `height`, a side not
        /// given the picture's own, or the other's in its shape. Null for
        /// one of no size.
        fn imageRect(p: *P, node: u32, delta: u32, viewport: [2]f32, iw: f32, ih: f32) ?vector.Rect {
            var w = p.optionalLength(node, .width, .x, viewport);
            var h = p.optionalLength(node, .height, .y, viewport);
            if (w == null and h == null) {
                w = iw;
                h = ih;
            } else if (w == null) {
                w = h.? * iw / ih;
            } else if (h == null) {
                h = w.? * ih / iw;
            }
            if (!(w.? > 0) or !(h.? > 0)) return null;
            return .{ .x = p.geometry(node, delta, .x, viewport), .y = p.geometry(node, delta, .y, viewport), .width = w.?, .height = h.? };
        }

        // --- clips and masks ------------------------------------------------------

        /// The element an address names - a `clip-path`'s, a `mask`'s, a
        /// marker's, `#id` - if it is one of `tag`; null for none, and
        /// for one of another file.
        fn referenced(p: *P, link: []const u8, tag: Tag) ?u32 {
            if (link.len < 2 or link[0] != '#') return null;
            const node = p.doc.byId(link[1..]) orelse return null;
            return if (p.doc.nodes[node].tag == tag) node else null;
        }

        /// Whether a `clipPathUnits`, `maskUnits` or `maskContentUnits` says
        /// the box's units.
        fn boxUnits(p: *P, node: u32, name: Name, default: bool) bool {
            const text = values.trim(p.doc.get(node, name) orelse return default);
            if (std.mem.eql(u8, text, "objectBoundingBox")) return true;
            if (std.mem.eql(u8, text, "userSpaceOnUse")) return false;
            return default;
        }

        /// A clip that lets nothing through, pushed.
        fn clipAll(p: *P) u8 {
            p.vb.ClearPath(p.path);
            _ = p.vb.PushClip(p.canvas, p.path, null, vector.RULE_NONZERO);
            return 1;
        }

        /// The `clipPath` `text` names pushed for `node`, drawn through
        /// `space`; how many pops that owes. None for one that is not
        /// there.
        fn clipBy(p: *P, text: []const u8, node: u32, space: Matrix, viewport: [2]f32) u8 {
            const clip = p.referenced(text, .clipPath) orelse return 0;
            if (p.references >= max_references) return 0;
            p.references += 1;
            defer p.references -= 1;
            const style = p.styleChain(clip);
            var owed: u8 = 0;
            // A clipPath clipped itself.
            if (style.clip.len != 0) owed += p.clipBy(style.clip, node, space, viewport);
            var m = space.then(p.transformOf(clip, 0, viewport));
            if (p.boxUnits(clip, .clipPathUnits, false)) {
                const box = p.boundsOf(node, viewport, space) orelse return owed + p.clipAll();
                m = m.then(boxMatrix(box));
            }
            var count: u32 = 0;
            var only: Piece = undefined;
            var child = p.doc.nodes[clip].first_child;
            while (child != none) : (child = p.doc.nodes[child].next) {
                const piece = p.pieceOf(child, &style, viewport) orelse continue;
                count += 1;
                only = piece;
            }
            if (count == 0) return owed + p.clipAll();
            if (count == 1 and only.style.clip.len == 0 and p.doc.nodes[only.node].tag != .text) {
                if (!p.buildShape(only.node, only.delta, viewport)) return owed + p.clipAll();
                const at = m.then(only.matrix);
                _ = p.vb.PushClip(p.canvas, p.path, &at, only.style.clip_rule);
                return owed + 1;
            }
            // More than one, or one clipped itself: their coverage.
            _ = p.vb.BeginMask(p.canvas);
            child = p.doc.nodes[clip].first_child;
            const white = vector.Paint{ .colour = .{ .r = 1, .g = 1, .b = 1 } };
            while (child != none) : (child = p.doc.nodes[child].next) {
                const piece = p.pieceOf(child, &style, viewport) orelse continue;
                const at = m.then(piece.matrix);
                const own = if (piece.style.clip.len != 0) p.clipBy(piece.style.clip, piece.node, at, viewport) else 0;
                if (p.doc.nodes[piece.node].tag == .text) {
                    // Its glyphs, laid out from where it is: inside the
                    // clip, or the `use` that names it.
                    const parent = if (piece.node == child) style else p.styleOf(child, 0, &style);
                    var frame = Frame{ .node = child, .style = parent, .matrix = m.then(piece.around), .viewport = viewport, .delta = piece.delta };
                    p.clipping = piece.style.clip_rule;
                    p.drawText(piece.node, &frame);
                    p.clipping = null;
                } else if (p.buildShape(piece.node, piece.delta, viewport)) _ = p.vb.FillPath(p.canvas, p.path, &at, &white, piece.style.clip_rule);
                for (0..own) |_| p.vb.PopClip(p.canvas);
            }
            _ = p.vb.EndMask(p.canvas, vector.MASK_ALPHA);
            return owed + 1;
        }

        /// A shape or a text a `clipPath` is made of: the element, its
        /// style, its units in the clip's, and what its own transform is
        /// inside: a `use`'s, or none; and what its entry is of its number.
        const Piece = struct { node: u32, style: Style, matrix: Matrix, around: Matrix = .{}, delta: u32 = 0 };

        /// A child of a `clipPath` as a piece of it - a shape, a text, or
        /// a `use` of one - or null for what is no part of it.
        fn pieceOf(p: *P, child: u32, clip_style: *const Style, viewport: [2]f32) ?Piece {
            const tag = p.doc.nodes[child].tag;
            var style = p.styleOf(child, 0, clip_style);
            if (!style.shown or !style.visible) return null;
            var matrix = p.ownTransform(child, 0, viewport);
            var node = child;
            var around = Matrix{};
            var delta: u32 = 0;
            if (tag == .use) {
                const target = p.doc.byHref(p.doc.get(child, .href) orelse return null) orelse return null;
                const target_tag = p.doc.nodes[target].tag;
                if (!isShape(target_tag) and target_tag != .text) return null;
                // Styled in the `use`'s instance.
                const block = p.table.instance(child);
                if (block == none) return null;
                delta = block -% target;
                const own_clip = style.clip;
                style = p.styleOf(target, delta, &style);
                if (!style.shown or !style.visible) return null;
                if (style.clip.len == 0) style.clip = own_clip;
                around = matrix;
                matrix = matrix.then(p.transformOf(target, delta, viewport));
                node = target;
            } else if (!isShape(tag) and tag != .text) return null;
            return .{ .node = node, .style = style, .matrix = matrix, .around = around, .delta = delta };
        }

        /// The `mask` `text` names pushed for `node`, drawn through
        /// `space`; how many pops that owes. None for one that is not
        /// there.
        fn maskBy(p: *P, text: []const u8, node: u32, space: Matrix, viewport: [2]f32) u8 {
            const mask = p.referenced(text, .mask) orelse return 0;
            if (p.references >= max_references or p.depth + 1 >= max_depth) return 0;
            p.references += 1;
            defer p.references -= 1;
            var style = p.styleChain(mask);
            const box_units = p.boxUnits(mask, .maskUnits, true);
            const content_box = p.boxUnits(mask, .maskContentUnits, false);
            var box: vector.Rect = .{};
            if (box_units or content_box) {
                box = p.boundsOf(node, viewport, space) orelse return p.clipAll();
            }
            // Its region: by default a tenth of the box more each way.
            const region = p.regionOf(mask, box_units, box, viewport);
            if (!(region.width > 0) or !(region.height > 0)) return p.clipAll();
            _ = p.vb.BeginMask(p.canvas);
            p.vb.ClearPath(p.path);
            p.vb.AddRect(p.path, &region, 0, 0);
            _ = p.vb.PushClip(p.canvas, p.path, &space, vector.RULE_NONZERO);
            // A mask masked itself, as SVG 2 has it.
            const inner: u8 = if (style.mask.len != 0) p.maskBy(style.mask, node, space, viewport) else 0;
            const alpha = style.mask_alpha;
            style.opacity = 1;
            style.shown = true;
            style.filter = &.{};
            style.clip = "";
            style.clip_shape = null;
            style.mask = "";
            const content = if (content_box) space.then(boxMatrix(box)) else space;
            const saved = p.depth;
            const frames = &p.work.frames;
            frames[saved + 1] = .{ .node = mask, .style = style, .matrix = content, .viewport = viewport };
            p.drawFrom(saved + 1);
            p.depth = saved;
            for (0..inner) |_| p.vb.PopClip(p.canvas);
            p.vb.PopClip(p.canvas);
            // Its luminance of the colours in linear light, for a mask of
            // `color-interpolation: linearRGB`.
            const linear: u32 = if (style.linear_gradients) vector.MASK_LINEARRGB else 0;
            _ = p.vb.EndMask(p.canvas, if (alpha) vector.MASK_ALPHA else vector.MASK_LUMINANCE | linear);
            return 1;
        }

        // --- the box of what an element draws ---------------------------------------

        /// The box of what `node` draws - its shapes' geometry, not their
        /// strokes - in its own units; null for nothing. The path is
        /// built in for it.
        fn boundsOf(p: *P, node: u32, viewport: [2]f32, space: Matrix) ?vector.Rect {
            const saved_space = p.bounds_space;
            p.bounds_space = space;
            defer p.bounds_space = saved_space;
            const style = p.styleChain(node);
            const box = p.boundsIn(node, 0, .{}, &style, viewport, 0) orelse return null;
            if (!(box.width > 0) or !(box.height > 0)) return null;
            return box;
        }

        /// The box of what `node` draws through `m`, its style `style`;
        /// `delta` what its entry is of its number.
        fn boundsIn(p: *P, node: u32, delta: u32, m: Matrix, style: *const Style, viewport: [2]f32, depth: u32) ?vector.Rect {
            if (depth >= max_depth) return null;
            const tag = p.doc.nodes[node].tag;
            if (isShape(tag)) {
                if (!p.buildShape(node, delta, viewport)) return null;
                var box: vector.Rect = undefined;
                return if (p.vb.PathBounds(p.path, &m, &box)) box else null;
            }
            if (tag == .text) return p.textBounds(node, delta, m, style, viewport);
            if (tag == .image or tag == .foreignObject) {
                // Its place, as a picture of its shape, unknown here, has
                // it - a `foreignObject`'s its box (since 1.18), as
                // Chrome's `getBBox` has it.
                const w = p.optionalLength(node, .width, .x, viewport) orelse return null;
                const h = p.optionalLength(node, .height, .y, viewport) orelse return null;
                if (!(w > 0) or !(h > 0)) return null;
                return boxThrough(m, .{ .x = p.geometry(node, delta, .x, viewport), .y = p.geometry(node, delta, .y, viewport), .width = w, .height = h });
            }
            var content = m;
            var inner = viewport;
            var first = p.doc.nodes[node].first_child;
            var single = false;
            // The children's entries: a `use`'s those of its instance.
            var inside = delta;
            switch (tag) {
                .g, .a, .@"switch", .mask, .clipPath => {},
                .svg => if (node != 0) {
                    const view = p.viewportOf(node, none, viewport) orelse return null;
                    content = view.matrix(m);
                    inner = view.inner;
                },
                .use => {
                    const target = p.doc.byHref(p.doc.get(node, .href) orelse return null) orelse return null;
                    if (target == node) return null;
                    const block = p.table.instance(node +% delta);
                    if (block == none) return null;
                    inside = block -% target;
                    first = target;
                    single = true;
                },
                else => return null,
            }
            var all: ?vector.Rect = null;
            var child = first;
            while (child != none) : (child = if (single) none else p.doc.nodes[child].next) {
                // What is not drawn, its conditions failing, has no place
                // (since 1.18); a `switch`'s is its child `drawFrom`
                // chooses (`chooses`) - one not shown, or one that draws
                // nothing, too, which then has none.
                const child_tag = p.doc.nodes[child].tag;
                const chosen = tag == .@"switch";
                if (chosen) {
                    if (!p.chooses(child)) continue;
                } else if (!p.conditionsHold(child)) continue;
                const child_style = p.styleOf(child, inside, style);
                if (!child_style.shown) {
                    if (chosen) break;
                    continue;
                }
                var at = content.then(p.ownTransform(child, inside, inner));
                var child_inner = inner;
                if (child_tag == .symbol) {
                    if (!single) {
                        if (chosen) break;
                        continue;
                    }
                    const view = p.viewportOf(child, node, inner) orelse continue;
                    at = view.matrix(at);
                    child_inner = view.inner;
                    var grandchild = p.doc.nodes[child].first_child;
                    while (grandchild != none) : (grandchild = p.doc.nodes[grandchild].next) {
                        const grand_style = p.styleOf(grandchild, inside, &child_style);
                        if (!grand_style.shown) continue;
                        const each = p.boundsIn(grandchild, inside, at.then(p.ownTransform(grandchild, inside, child_inner)), &grand_style, child_inner, depth + 2);
                        all = unite(all, each);
                    }
                    continue;
                }
                all = unite(all, p.boundsIn(child, inside, at, &child_style, child_inner, depth + 1));
                if (chosen) break;
            }
            return all;
        }

        /// A `polyline`'s or a `polygon`'s points onto the path, a chunk
        /// at a time; false for none. A number without its pair ends it.
        fn points(p: *P, node: u32) bool {
            var s = values.Scanner{ .text = p.doc.get(node, .points) orelse return false };
            const work = p.work;
            var any = false;
            while (true) {
                var n: u32 = 0;
                while (n < chunk) : (n += 1) {
                    s.skipSeparator();
                    const x = s.number() orelse break;
                    s.skipSeparator();
                    const y = s.number() orelse break;
                    work.points[n] = .{ .x = x, .y = y };
                    work.verbs[n] = if (!any and n == 0) vector.SEG_MOVE else vector.SEG_LINE;
                }
                if (n == 0) return any;
                _ = p.vb.AddSegments(p.path, &work.verbs, n, &work.points, n);
                any = true;
                if (n < chunk) return true;
            }
        }

        fn strokeOf(p: *P, style: *const Style, viewport: [2]f32) vector.Stroke {
            var stroke = vector.Stroke{
                .width = style.stroke_width.resolveAt(.other, viewport, style.font_size),
                .join = style.join,
                .cap = style.cap,
                .miter_limit = style.miter_limit,
            };
            if (style.dashes.len == 0) return stroke;
            var n: u32 = 0;
            for (style.dashes) |dash| {
                if (n == max_dashes) break;
                if (dash.kind == .expression) return stroke;
                p.work.dashes[n] = lengthFrom(dash).resolveAt(.other, viewport, style.font_size);
                n += 1;
            }
            stroke.dashes = &p.work.dashes;
            stroke.dash_count = n;
            stroke.dash_offset = style.dash_offset.resolveAt(.other, viewport, style.font_size);
            return stroke;
        }

        // --- paints ---------------------------------------------------------------

        /// The paint for `which` on the path, drawn through `matrix`, or
        /// null for none. A pattern's picture is held until the caller's
        /// `freePictures`.
        /// The box a paint of the box's units is of: the text's being
        /// drawn, or the path's.
        fn paintBox(p: *P, box: *vector.Rect) bool {
            if (p.paint_box) |given| {
                box.* = given;
                return true;
            }
            return p.vb.PathBounds(p.path, null, box);
        }

        fn paintOf(p: *P, which: values.Paint, opacity: f32, style: *const Style, matrix: *const Matrix, viewport: [2]f32) ?vector.Paint {
            var paint = p.basePaint(which, opacity, style, matrix, viewport) orelse return null;
            if (style.aliased) paint.flags |= vector.PAINTF_ALIASED;
            return paint;
        }

        fn basePaint(p: *P, which: values.Paint, opacity: f32, style: *const Style, matrix: *const Matrix, viewport: [2]f32) ?vector.Paint {
            return switch (which) {
                .none => null,
                .colour => |c| solidPaint(c, opacity),
                .current => solidPaint(style.colour, opacity),
                .context_fill, .context_stroke => p.contextPaint(which == .context_fill, opacity, matrix),
                .url => |url| {
                    // A paint server that comes to nothing - no stops, no
                    // size, the box of a path of none - is its fallback.
                    if (p.doc.byId(url.id)) |node| {
                        const tag = p.doc.nodes[node].tag;
                        if (tag == .linearGradient or tag == .radialGradient) {
                            if (p.gradientOf(node, opacity, viewport)) |made| return made;
                        } else if (tag == .pattern) {
                            if (p.patternOf(node, opacity, matrix.*, viewport)) |made| return made;
                        } else return null;
                    }
                    return switch (url.fallback) {
                        .colour => |c| .{ .colour = c, .opacity = opacity },
                        .current => .{ .colour = style.colour, .opacity = opacity },
                        .none, .absent => null,
                    };
                },
            };
        }

        /// `context-fill` - `fill` - or `context-stroke`: the fill or the
        /// stroke of the context element - the shape whose marker is
        /// drawn, or the nearest `use` drawing the element - in that
        /// element's units, its box the box of a paint of the box's units,
        /// and taken into the units of the shape drawn through `matrix`.
        /// A context paint of the context element's is its own context's.
        /// Null outside any context.
        fn contextPaint(p: *P, fill: bool, opacity: f32, matrix: *const Matrix) ?vector.Paint {
            var context = p.contextAt(p.depth, p.marker_depth) orelse return null;
            var wants_fill = fill;
            var faded = opacity;
            var hops: u32 = 0;
            while (true) : (hops += 1) {
                const style = context.style;
                const paint = if (wants_fill) style.fill else style.stroke;
                faded *= if (wants_fill) style.fill_opacity else style.stroke_opacity;
                switch (paint) {
                    .context_fill, .context_stroke => {
                        if (hops == max_depth) return null;
                        wants_fill = paint == .context_fill;
                        context = p.outerContext(&context) orelse return null;
                        continue;
                    },
                    else => {},
                }
                const back = matrix.invert() orelse return null;
                const saved_box = p.paint_box;
                defer p.paint_box = saved_box;
                if (paint == .url) p.paint_box = p.contextBox(&context);
                var made = p.basePaint(paint, faded, style, &context.matrix, context.viewport) orelse return null;
                made.matrix = back.then(context.matrix).then(made.matrix);
                return made;
            }
        }

        /// The context element nearest frame `depth`, with `level`
        /// markers open: the innermost marker's shape, when the frames
        /// from `depth` out leave its content before they come to a `use`.
        fn contextAt(p: *P, depth: usize, level: u32) ?Context {
            var at = depth + 1;
            while (at > 0) {
                at -= 1;
                if (level > 0 and at < p.marked[level - 1].base) return p.markerContext(level - 1);
                const frame = &p.work.frames[at];
                if (frame.use != none and p.doc.nodes[frame.node].tag == .use) {
                    return .{ .style = &frame.style, .matrix = frame.matrix, .node = frame.node, .viewport = frame.viewport, .depth = at, .level = level };
                }
            }
            return if (level > 0) p.markerContext(level - 1) else null;
        }

        fn markerContext(p: *P, index: u32) Context {
            const marked = &p.marked[index];
            return .{ .style = marked.style, .matrix = marked.matrix, .node = marked.node, .viewport = marked.viewport, .depth = marked.base - 1, .level = index };
        }

        /// The context of a context element's own: a marker's shape's is
        /// the context of the frame it is drawn in, a `use`'s the one
        /// nearest the frame outside it.
        fn outerContext(p: *P, context: *const Context) ?Context {
            if (p.doc.nodes[context.node].tag == .use) {
                if (context.depth == 0) return if (context.level > 0) p.markerContext(context.level - 1) else null;
                return p.contextAt(context.depth - 1, context.level);
            }
            return p.contextAt(context.depth, context.level);
        }

        /// The box of what a context element draws, in its units.
        fn contextBox(p: *P, context: *const Context) ?vector.Rect {
            const saved = p.ownPath() orelse return null;
            defer p.pathBack(saved);
            return p.boundsOf(context.node, context.viewport, context.matrix);
        }

        /// A `pattern`: its tile drawn aside, as many pixels as it covers
        /// through `matrix`, and painted again and again. What it leaves
        /// out comes from the patterns its `href` names, its content from
        /// the first with any. Null for one of no size, of nothing, or of
        /// the box of a path of none.
        fn patternOf(p: *P, start: u32, opacity: f32, matrix: Matrix, viewport: [2]f32) ?vector.Paint {
            const doc = p.doc;
            const names = [_]Name{ .x, .y, .width, .height, .patternUnits, .patternContentUnits, .patternTransform, .viewBox, .preserveAspectRatio };
            var found: [names.len]?[]const u8 = @splat(null);
            var content: u32 = none;
            var node = start;
            var hops: u32 = 0;
            while (true) {
                for (names, &found) |name, *slot| {
                    if (slot.* == null) {
                        if (doc.get(node, name)) |text| {
                            if (patternValue(name, text)) slot.* = text;
                        }
                    }
                }
                if (content == none and doc.nodes[node].first_child != none) content = node;
                hops += 1;
                if (hops > max_hops) break;
                const next = doc.byHref(doc.get(node, .href) orelse break) orelse break;
                if (doc.nodes[next].tag != .pattern) break;
                node = next;
            }
            if (content == none) return null;
            const box_units = if (found[4]) |given| !std.mem.eql(u8, values.trim(given), "userSpaceOnUse") else true;
            const content_box = if (found[5]) |given| std.mem.eql(u8, values.trim(given), "objectBoundingBox") else false;
            var box: vector.Rect = .{};
            if (box_units or content_box) {
                if (!p.paintBox(&box) or !(box.width > 0) or !(box.height > 0)) return null;
            }
            var tile: vector.Rect = undefined;
            const axes = [4]values.Axis{ .x, .y, .x, .y };
            var sides: [4]f32 = undefined;
            for (found[0..4], axes, &sides) |text, axis, *side| {
                const length = (if (text) |given| values.length(given) else null) orelse Length{ .value = 0 };
                side.* = if (box_units) (if (length.percent) length.value / 100 else length.value) else length.resolve(axis, viewport);
            }
            tile = .{ .x = sides[0], .y = sides[1], .width = sides[2], .height = sides[3] };
            if (box_units) tile = .{ .x = box.x + tile.x * box.width, .y = box.y + tile.y * box.height, .width = tile.width * box.width, .height = tile.height * box.height };
            if (!(tile.width > 0) or !(tile.height > 0)) return null;
            const transform = p.aroundOrigin(node, serverTransform(found[6]), viewport);
            // As many pixels as the tile covers.
            const stretch = filter_.stretchOf(matrix.then(transform));
            const wide = @round(tile.width * stretch[0]);
            const high = @round(tile.height * stretch[1]);
            if (!(wide >= 1) or !(high >= 1) or wide > max_side or high > max_side) return null;
            const width: u32 = @intFromFloat(wide);
            const height: u32 = @intFromFloat(high);
            const sx = wide / tile.width;
            const sy = high / tile.height;
            var inside = Matrix.scale(sx, sy);
            var inner = viewport;
            if (viewBox(found[7])) |view| {
                inside = inside.then(viewBoxMatrix(view, found[8] orelse "", tile.width, tile.height));
                inner = .{ view.width, view.height };
            } else if (content_box) inside = inside.then(Matrix.scale(box.width, box.height));
            const aside = p.beginAside(width, height, true) orelse return null;
            p.drawChildren(content, none, inside, inner);
            const room = p.endAside(aside);
            if (!p.holdPicture(room)) return null;
            return .{
                .kind = vector.PAINT_IMAGE,
                .opacity = opacity,
                .image = @ptrCast(@alignCast(room.ptr)),
                .image_width = width,
                .image_height = height,
                .image_bytes_per_row = width * @sizeOf(graphics.Pen),
                .spread = vector.SPREAD_REPEAT,
                .matrix = transform.then(Matrix.translate(tile.x, tile.y)).then(Matrix.scale(1 / sx, 1 / sy)),
            };
        }

        /// A gradient, what it leaves out taken from the ones its `href`
        /// names; null where it paints nothing. Its colours are mixed as
        /// its own `color-interpolation` says, which it inherits from the
        /// elements around it, not from those its `href` names.
        fn gradientOf(p: *P, start: u32, opacity: f32, viewport: [2]f32) ?vector.Paint {
            const doc = p.doc;
            const radial = doc.nodes[start].tag == .radialGradient;
            var found: [@typeInfo(Name).@"enum".fields.len]?[]const u8 = @splat(null);
            var stops_from: u32 = none;
            var node = start;
            var hops: u32 = 0;
            while (true) {
                const tag = doc.nodes[node].tag;
                for (doc.attributesOf(node)) |a| {
                    const own = switch (a.name) {
                        .gradientUnits, .gradientTransform, .spreadMethod => true,
                        .x1, .y1, .x2, .y2 => tag == .linearGradient and !radial,
                        .cx, .cy, .r, .fx, .fy, .fr => tag == .radialGradient and radial,
                        else => false,
                    };
                    // One in error is not there: the next one names it.
                    if (own and found[@intFromEnum(a.name)] == null and gradientValue(a.name, a.value)) found[@intFromEnum(a.name)] = a.value;
                }
                if (stops_from == none and p.hasStops(node)) stops_from = node;
                hops += 1;
                if (hops > max_hops) break;
                const next = doc.byHref(doc.get(node, .href) orelse break) orelse break;
                const next_tag = doc.nodes[next].tag;
                if (next_tag != .linearGradient and next_tag != .radialGradient) break;
                node = next;
            }
            const stop_count = p.stopsOf(stops_from);
            if (stop_count == 0) return null;
            const get = struct {
                fn get(f: *const [@typeInfo(Name).@"enum".fields.len]?[]const u8, name: Name) ?[]const u8 {
                    return f[@intFromEnum(name)];
                }
            }.get;

            const box_units = if (get(&found, .gradientUnits)) |u| !std.mem.eql(u8, values.trim(u), "userSpaceOnUse") else true;
            var matrix = p.aroundOrigin(start, serverTransform(get(&found, .gradientTransform)), viewport);
            if (box_units) {
                var box: vector.Rect = undefined;
                if (!p.paintBox(&box) or !(box.width > 0) or !(box.height > 0)) return null;
                matrix = (Matrix{ .a = box.width, .d = box.height, .e = box.x, .f = box.y }).then(matrix);
            }
            var paint = vector.Paint{
                .kind = if (radial) vector.PAINT_RADIAL else vector.PAINT_LINEAR,
                .opacity = opacity,
                .stops = &p.work.stops,
                .stop_count = stop_count,
                .matrix = matrix,
                .flags = if (p.styleChain(start).linear_gradients) vector.PAINTF_LINEARRGB else 0,
            };
            if (get(&found, .spreadMethod)) |spread| {
                const word = values.trim(spread);
                if (std.mem.eql(u8, word, "reflect")) paint.spread = vector.SPREAD_REFLECT;
                if (std.mem.eql(u8, word, "repeat")) paint.spread = vector.SPREAD_REPEAT;
            }
            const coordinate = struct {
                fn of(text: ?[]const u8, box: bool, axis: values.Axis, vp: [2]f32, default: Length) f32 {
                    const l = (if (text) |t| values.length(t) else null) orelse default;
                    if (box) return if (l.percent) l.value / 100 else l.value;
                    return l.resolve(axis, vp);
                }
            }.of;
            if (!radial) {
                paint.x1 = coordinate(get(&found, .x1), box_units, .x, viewport, .{ .value = 0 });
                paint.y1 = coordinate(get(&found, .y1), box_units, .y, viewport, .{ .value = 0 });
                paint.x2 = coordinate(get(&found, .x2), box_units, .x, viewport, .{ .value = 100, .percent = true });
                paint.y2 = coordinate(get(&found, .y2), box_units, .y, viewport, .{ .value = 0 });
            } else {
                const half = Length{ .value = 50, .percent = true };
                paint.cx = coordinate(get(&found, .cx), box_units, .x, viewport, half);
                paint.cy = coordinate(get(&found, .cy), box_units, .y, viewport, half);
                paint.r = coordinate(get(&found, .r), box_units, .other, viewport, half);
                paint.fx = if (get(&found, .fx)) |t| coordinate(t, box_units, .x, viewport, half) else paint.cx;
                paint.fy = if (get(&found, .fy)) |t| coordinate(t, box_units, .y, viewport, half) else paint.cy;
                paint.fr = coordinate(get(&found, .fr), box_units, .other, viewport, .{ .value = 0 });
                // A focus outside the circle makes a cone, as SVG 2 has it.
                if (!(paint.r > 0)) return lastStop(&paint);
            }
            return paint;
        }

        /// A gradient of no size: its last stop's colour.
        fn lastStop(paint: *const vector.Paint) vector.Paint {
            const last = paint.stops.?[paint.stop_count - 1].colour;
            return .{ .colour = last, .opacity = paint.opacity };
        }

        fn hasStops(p: *P, node: u32) bool {
            var child = p.doc.nodes[node].first_child;
            while (child != none) : (child = p.doc.nodes[child].next) {
                if (p.doc.nodes[child].tag == .stop) return true;
            }
            return false;
        }

        /// The stops of the gradient `node` into the work's; how many: each
        /// its `stop-color` - `currentColor` its own `color` - times its
        /// `stop-opacity`, at its `offset`.
        fn stopsOf(p: *P, node: u32) u32 {
            if (node == none) return 0;
            var n: u32 = 0;
            var child = p.doc.nodes[node].first_child;
            while (child != none and n < max_stops) : (child = p.doc.nodes[child].next) {
                if (p.doc.nodes[child].tag != .stop) continue;
                const offset = if (p.doc.get(child, .offset)) |t| values.fraction(t) orelse 0 else 0;
                var colour = Colour{};
                if (p.table.get(child)) |computed| {
                    colour = values.fromComputed(computed.shape.stop_color, values.fromComputed(computed.text.color, .{}));
                    colour.a *= values.clamp01(computed.shape.stop_opacity);
                }
                p.work.stops[n] = .{ .offset = offset, .colour = colour };
                n += 1;
            }
            return n;
        }

        // --- styles ---------------------------------------------------------------

        /// An element's style, as css.library worked it out (since 1.9;
        /// `styles.zig`), its entry its number plus `delta`: its parent's
        /// style `parent` gives what CSS has no property of - the lines of
        /// the spans it is in, the language. One with no style is not
        /// shown.
        fn styleOf(p: *P, node: u32, delta: u32, parent: *const Style) Style {
            var s = Style.inherited(parent);
            const computed = p.table.get(node +% delta) orelse {
                s.shown = false;
                return s;
            };
            styleFrom(&s, computed, parent);
            // The language its own `lang` or `xml:lang` names, else its
            // parent's.
            if (p.doc.get(node, .lang)) |code| s.language = tts.languageOf(values.trim(code));
            // `text-rendering` is a whole text's: a span's own is not.
            switch (p.doc.nodes[node].tag) {
                .tspan, .textPath, .tref => s.text_aliased = parent.text_aliased,
                else => {},
            }
            if (p.dropped_count != 0) p.dropLoops(node, &s, false);
            return s;
        }

        /// An element's style where it is in the document: its ancestors',
        /// from the root down, and then its own - what a `clipPath` or a
        /// `mask` has, wherever it is drawn from.
        fn styleChain(p: *P, node: u32) Style {
            var chain: [max_depth]u32 = undefined;
            var n: usize = 0;
            var at = node;
            while (at != none and n < max_depth) : (at = p.doc.nodes[at].parent) {
                chain[n] = at;
                n += 1;
            }
            var style = Style{};
            while (n > 0) {
                n -= 1;
                const parent = style;
                style = p.styleOf(chain[n], 0, &parent);
            }
            return style;
        }

        /// An element's `transform`: a sheet's or its `style` attribute's
        /// over its attribute's, after its `translate`, `rotate` and
        /// `scale` (CSS Transforms 2's 3.1), about its `transform-origin`
        /// in the box its `transform-box` names, the attribute's too
        /// (since 1.11). `delta` is what its entry is of its number.
        fn transformOf(p: *P, node: u32, delta: u32, viewport: [2]f32) Matrix {
            var m = values.transform(p.doc.get(node, .transform) orelse "") orelse Matrix{};
            const computed = p.table.get(node +% delta) orelse return p.aroundOrigin(node, m, viewport);
            const box = computed.box;
            const e = computed.effects;
            if (box.transform_count == 0 and e.translate.none and e.rotate.none and e.scale.none and isIdentity(m)) return m;
            const stroke = if (computed.painting.stroke.kind != .none) @max(0, computed.painting.stroke_width.of(diagonalOf(viewport))) else 0;
            // `stroke-box` and `border-box` are `fill-box` for one whose
            // stroke does not scale (csswg-drafts 9640, as Chrome 159).
            const unscaled = computed.shape.vector_effect == .non_scaling_stroke and (e.transform_box == .stroke_box or e.transform_box == .border_box);
            const reference = p.referenceBox(node, if (unscaled) .fill_box else e.transform_box, stroke, viewport);
            const size = [2]f32{ reference.width, reference.height };
            if (box.transform_count != 0) m = transformFrom(box.transforms.?[0..box.transform_count], size);
            var before = Matrix{};
            if (!e.translate.none) before = Matrix.translate(e.translate.x.of(size[0]), e.translate.y.of(size[1]));
            // A turn about an axis out of the picture's plane is left
            // for the third dimension (row 16).
            if (!e.rotate.none and e.rotate.axis[0] == 0 and e.rotate.axis[1] == 0) {
                before = before.then(Matrix.rotate(if (e.rotate.axis[2] < 0) -e.rotate.angle else e.rotate.angle));
            }
            if (!e.scale.none) before = before.then(Matrix.scale(e.scale.factors[0], e.scale.factors[1]));
            m = before.then(m);
            const origin = box.transform_origin;
            const ox = reference.x + origin.x.of(size[0]);
            const oy = reference.y + origin.y.of(size[1]);
            return Matrix.translate(ox, oy).then(m).then(Matrix.translate(-ox, -oy));
        }

        /// The box `transform-box` names for `node`, in its own units, as
        /// CSS Transforms 1 has it for an element of SVG's: the viewport's
        /// size at its units' origin for `view-box`; what it draws for
        /// `fill-box` and `content-box`, and that with half its stroke's
        /// width `stroke` around it for `stroke-box` and `border-box`.
        fn referenceBox(p: *P, node: u32, kind: css.TransformBox, stroke: f32, viewport: [2]f32) vector.Rect {
            if (kind == .view_box) return .{ .x = 0, .y = 0, .width = viewport[0], .height = viewport[1] };
            // Drawn through the frame it is in, its own transform aside.
            var r = p.boundsOf(node, viewport, p.work.frames[p.depth].matrix) orelse return .{ .x = 0, .y = 0, .width = 0, .height = 0 };
            if (kind == .stroke_box or kind == .border_box) {
                const half = stroke / 2;
                r = .{ .x = r.x - half, .y = r.y - half, .width = r.width + 2 * half, .height = r.height + 2 * half };
            }
            return r;
        }

        /// A `clip-path` of a basic shape, or a box alone, pushed for
        /// `node`, drawn through `space` (CSS Masking 1's 3.1; since
        /// 1.11): the shape in the box it names - for an element of
        /// SVG's `fill-box` for `content-box` and `padding-box`, and
        /// `stroke-box` for `border-box` and `margin-box`, which is where
        /// none is written -, its coordinates from the box's corner; how
        /// many pops that owes. One of nothing clips everything away.
        fn clipByShape(p: *P, cp: *const css.ClipPath, node: u32, style: *const Style, space: Matrix, viewport: [2]f32) u8 {
            const kind: css.TransformBox = switch (cp.box) {
                .fill_box, .content_box, .padding_box => .fill_box,
                .view_box => .view_box,
                else => .stroke_box,
            };
            const stroke = if (style.stroke != .none) @max(0, style.stroke_width.resolveAt(.other, viewport, style.font_size)) else 0;
            const r = p.referenceBox(node, kind, stroke, viewport);
            const vb = p.vb;
            vb.ClearPath(p.path);
            var rule: u32 = vector.RULE_NONZERO;
            var at = space;
            if (cp.kind == .box) {
                vb.AddRect(p.path, &r, 0, 0);
            } else {
                const so = &cp.shape;
                if (so.fill_rule == .evenodd) rule = vector.RULE_EVENODD;
                const corner = addShape(vb, p.path, so, r) orelse return p.clipAll();
                at = space.then(Matrix.translate(corner[0], corner[1]));
            }
            _ = vb.PushClip(p.canvas, p.path, &at, rule);
            return 1;
        }

        /// A transform of `node`'s about its `transform-origin` (SVG 2;
        /// since 1.7).
        fn aroundOrigin(p: *P, node: u32, m: Matrix, viewport: [2]f32) Matrix {
            const text = p.doc.get(node, .@"transform-origin") orelse return m;
            const origin = originOf(text, viewport) orelse return m;
            return Matrix.translate(origin[0], origin[1]).then(m).then(Matrix.translate(-origin[0], -origin[1]));
        }

        /// A length attribute in units, `default` when it is not there or
        /// not one.
        fn lengthOf(p: *P, node: u32, name: Name, axis: values.Axis, viewport: [2]f32, default: f32) f32 {
            return p.optionalLength(node, name, axis, viewport) orelse default;
        }

        /// A geometry property of `node`'s - `x`, `y`, `cx`, `cy` or `r`
        /// - in units (since 1.28): as its style at its entry, `delta`
        /// past its number, has it - its attribute's hint, a sheet's
        /// over it -, a percentage of the viewport's width (`x`, `cx`),
        /// height (`y`, `cy`) or normalized diagonal (`r`), as Chrome 159
        /// takes it; its attribute where it has no style or is no element
        /// it is a property of (a `symbol`'s `x`).
        fn geometry(p: *P, node: u32, delta: u32, name: Name, viewport: [2]f32) f32 {
            const axis = axisOf(name);
            const styled = if (geometryRoom(p.cb) and styles.isGeometry(p.doc.nodes[node].tag, name)) p.table.get(node +% delta) else null;
            const computed = styled orelse return p.lengthOf(node, name, axis, viewport, 0);
            const sh = computed.shape;
            const lp = switch (name) {
                .x => sh.x,
                .y => sh.y,
                .cx => sh.cx,
                .cy => sh.cy,
                else => sh.r,
            };
            return lengthFrom(lp).resolve(axis, viewport);
        }

        /// The same of `rx` or `ry`: null for `auto`, the other's then.
        fn radius(p: *P, node: u32, delta: u32, name: Name, viewport: [2]f32) ?f32 {
            const axis = axisOf(name);
            const styled = if (geometryRoom(p.cb)) p.table.get(node +% delta) else null;
            const computed = styled orelse return p.optionalLength(node, name, axis, viewport);
            const sh = computed.shape;
            if (if (name == .rx) sh.rx_auto else sh.ry_auto) return null;
            return @max(0, lengthFrom(if (name == .rx) sh.rx else sh.ry).resolve(axis, viewport));
        }

        fn optionalLength(p: *P, node: u32, name: Name, axis: values.Axis, viewport: [2]f32) ?f32 {
            const text = p.doc.get(node, name) orelse return null;
            const length = values.length(text) orelse return null;
            const resolved = p.lengthIn(length, axis, viewport, node, p.em);
            if (name == .rx or name == .ry) {
                if (!(resolved >= 0)) return null;
            }
            return resolved;
        }

        fn lengthOr(p: *P, node: u32, name: Name, axis: values.Axis, viewport: [2]f32, default: Length) f32 {
            const text = p.doc.get(node, name);
            const l = (if (text) |t| values.length(t) else null) orelse default;
            return p.lengthIn(l, axis, viewport, node, p.em);
        }

        /// A length of an attribute of `node`'s, in units: one in a unit
        /// of CSS's of a font's measures, of the root's or of the page's
        /// as Chrome has it (since 1.20) - of the element's computed font,
        /// of the root's, of the picture's size -, another of the font
        /// `font_size` and `viewport`.
        fn lengthIn(p: *P, l: Length, axis: values.Axis, viewport: [2]f32, node: u32, font_size: f32) f32 {
            if (l.unit == .none or l.unit == .em) return l.resolveAt(axis, viewport, font_size);
            return p.unitLength(l, node);
        }

        /// The same of a length in a `Unit`: kept out of its callers,
        /// whose frames the style it measures a font with would add to.
        noinline fn unitLength(p: *P, l: Length, node: u32) f32 {
            var units = values.Units.fallback(16, .{ p.media.width, p.media.height });
            const root: ?*const css.Font = if (p.table.get(0)) |r| r.font else null;
            const own: ?*const css.Font = if (node != none) if (p.table.get(node)) |s| s.font else root else root;
            switch (l.unit) {
                .ex, .ch, .cap, .ic, .lh => units.font = p.fontUnits(own),
                // The root's font's size, its face not asked.
                .rem => units.root_size = if (root) |r| r.size else 16,
                .rex, .rch, .rcap, .ric, .rlh => units.root = p.fontUnits(root),
                else => {},
            }
            return l.amount * units.of(l.unit);
        }

        /// A font's `ex`, `ch`, `cap`, `ic` and `lh`, in units: as its
        /// face has them, else CSS's fallbacks; a font of 16's for none.
        /// A line height of `normal` is the face's ascent, descent and
        /// gap, each rounded to a whole pixel, as Chrome 159 sets `lh`
        /// (43 of Noto Sans at 32); 1.2 times its size without a face.
        fn fontUnits(p: *P, given: ?*const css.Font) [5]f32 {
            const font = given orelse return values.Units.measures(16);
            var u = values.Units.measures(font.size);
            u[4] = switch (font.line_height.kind) {
                .normal => p.normalLineOf(font, font.size) orelse font.size * 1.2,
                .number => font.size * font.line_height.value,
                .length => font.line_height.value,
            };
            const got = p.measuresOf(font, font.size) orelse return u;
            for ([_]f32{ got.x_height, got.zero_advance, got.cap_height, got.ideograph_advance }, 0..) |v, i| {
                if (v > 0) u[i] = v;
            }
            return u;
        }

        /// A font's measures at `size` as the picture's face for it has
        /// them - the first of its list there is -, zero for what it
        /// cannot say: its x-height and cap height of its `OS/2` table,
        /// the advances of `0` and of `水` where it has a glyph for them.
        /// Null with no face.
        fn measuresOf(p: *P, font: *const css.Font, size: f32) ?css.FontMetrics {
            var style = Style{};
            fontInto(&style, font);
            style.font_size = size;
            var want = wantOf(&style);
            const face = p.faceFor(style.font_family, &want);
            if (face == no_face) return null;
            const m = &p.work.faces[face].metrics;
            const scale = size / @as(f32, @floatFromInt(m.units_per_em));
            var got = css.FontMetrics{};
            if (m.x_height > 0) got.x_height = @as(f32, @floatFromInt(m.x_height)) * scale;
            if (m.cap_height > 0) got.cap_height = @as(f32, @floatFromInt(m.cap_height)) * scale;
            if (p.hasGlyph(face, '0')) got.zero_advance = p.advanceOf(face, '0') * scale;
            if (p.hasGlyph(face, 0x6C34)) got.ideograph_advance = p.advanceOf(face, 0x6C34) * scale;
            return got;
        }

        /// `line-height: normal` of a font at `size`, in units: its
        /// face's ascent, descent and line gap each rounded; null with no
        /// face.
        fn normalLineOf(p: *P, font: *const css.Font, size: f32) ?f32 {
            var style = Style{};
            fontInto(&style, font);
            var want = wantOf(&style);
            const face = p.faceFor(style.font_family, &want);
            if (face == no_face) return null;
            const m = &p.work.faces[face].metrics;
            const scale = size / @as(f32, @floatFromInt(m.units_per_em));
            const ascent = @round(@as(f32, @floatFromInt(m.ascender)) * scale);
            const descent = @round(-@as(f32, @floatFromInt(m.descender)) * scale);
            const gap = @round(@as(f32, @floatFromInt(@max(m.line_gap, 0))) * scale);
            return ascent + descent + gap;
        }

        /// A character's advance in `face`, in its units; 0 for one not
        /// shaped to one glyph.
        fn advanceOf(p: *P, face: u8, code: u21) f32 {
            var bytes: [4]u8 = undefined;
            const n = std.unicode.utf8Encode(code, &bytes) catch return 0;
            var glyphs: [4]tts.ShapedGlyph = undefined;
            var shaped = tts.ShapedRun{ .glyphs = &glyphs, .room = glyphs.len };
            if (p.ext.ShapeText(p.work.faces[face].opened.?.outline, bytes[0..n], tts.TTS_LEFT_TO_RIGHT, 0, null, &shaped) != tts.TTS_OK or shaped.count != 1) return 0;
            return @floatFromInt(glyphs[0].advance);
        }

        /// css.library's `FontHook`: a font's measures for `ex`, `ch`,
        /// `cap` and `ic` in its properties, the same as in attributes,
        /// and since 1.21 its face's normal line for `lh` and `rlh` where
        /// `line-height` is `normal` - where the css.library that calls
        /// has room for it (`css_line_spacing_revision`).
        fn measureFont(hook: *const css.FontHook, font: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
            const p: *P = @ptrCast(@alignCast(hook.data orelse return false));
            const got = p.measuresOf(font, size) orelse return false;
            metrics.x_height = got.x_height;
            metrics.cap_height = got.cap_height;
            metrics.zero_advance = got.zero_advance;
            metrics.ideograph_advance = got.ideograph_advance;
            if (lineSpacingRoom(p.cb)) {
                if (p.normalLineOf(font, size)) |line| metrics.line_spacing = line;
            }
            return true;
        }
    };
}

/// The first css.library whose font hook's metrics have room for the
/// face's normal line (`css.FontMetrics.line_spacing`, 1.36).
const css_line_spacing_revision = 36;

/// Whether the css.library `cb` has room for `line_spacing` in the font
/// hook's metrics: css.library's own module, on the host, has.
fn lineSpacingRoom(cb: anytype) bool {
    const B = @typeInfo(@TypeOf(cb)).pointer.child;
    if (!@hasDecl(B, "lib")) return true;
    const l = cb.lib();
    return !(l.version == css.CSS_VERSION and l.revision < css_line_spacing_revision);
}

/// The first css.library whose `css.Shape` keeps the geometry
/// properties (`x` ... `d`, 1.49).
const css_geometry_revision = 49;

/// Whether the css.library `cb` keeps the geometry properties (since
/// 1.28): an older one's `css.Shape` ends before them, and a shape is
/// drawn by its attributes; css.library's own module, on the host, has.
fn geometryRoom(cb: anytype) bool {
    const B = @typeInfo(@TypeOf(cb)).pointer.child;
    if (!@hasDecl(B, "lib")) return true;
    const l = cb.lib();
    return !(l.version == css.CSS_VERSION and l.revision < css_geometry_revision);
}

/// The first css.library whose filters are of this `css.Filter`, with
/// the address of their sheet (`base`, 1.49).
const css_filter_base_revision = 49;

/// Whether the css.library `cb`'s filters are of this `css.Filter`
/// (since 1.28): an older one's end before `base`, 64 bytes apart, read
/// so (`filter.Entries`, `filterAt`); css.library's own module, on the
/// host, has.
pub fn filterListRoom(cb: anytype) bool {
    const B = @typeInfo(@TypeOf(cb)).pointer.child;
    if (!@hasDecl(B, "lib")) return true;
    const l = cb.lib();
    return !(l.version == css.CSS_VERSION and l.revision < css_filter_base_revision);
}

// --- styles from css.library ------------------------------------------------------

/// A style's values from the one css.library computed: what is drawn
/// of each property. `parent` is the parent's: the lines of the spans it
/// is in are its, a `stroke-miterlimit` under 1 - SVG's error - and a
/// paint of another file's address - which 1.8 read as none - leave the
/// parent's.
fn styleFrom(s: *Style, c: *const css.Style, parent: *const Style) void {
    const painting = c.painting;
    const font = c.font;
    const text = c.text;
    const box = c.box;
    const shape = c.shape;
    s.colour = values.fromComputed(text.color, parent.colour);
    s.fill = paintFrom(&painting.fill, s.colour, parent.fill);
    s.stroke = paintFrom(&painting.stroke, s.colour, parent.stroke);
    s.fill_opacity = values.clamp01(painting.fill_opacity);
    s.stroke_opacity = values.clamp01(painting.stroke_opacity);
    s.fill_rule = if (painting.fill_rule == .evenodd) vector.RULE_EVENODD else vector.RULE_NONZERO;
    s.clip_rule = if (painting.clip_rule == .evenodd) vector.RULE_EVENODD else vector.RULE_NONZERO;
    s.stroke_width = lengthFrom(painting.stroke_width);
    s.cap = switch (painting.stroke_linecap) {
        .butt => vector.CAP_BUTT,
        .round => vector.CAP_ROUND,
        .square => vector.CAP_SQUARE,
    };
    // `arcs` drawn as a miter, as SVG 2 has it where arcs are not.
    s.join = switch (painting.stroke_linejoin) {
        .miter, .arcs => vector.JOIN_MITER,
        .miter_clip => vector.JOIN_MITER_CLIP,
        .round => vector.JOIN_ROUND,
        .bevel => vector.JOIN_BEVEL,
    };
    s.miter_limit = if (painting.stroke_miterlimit >= 1) painting.stroke_miterlimit else parent.miter_limit;
    s.dashes = if (painting.stroke_dasharray) |list| list[0..painting.dash_count] else &.{};
    s.dash_offset = lengthFrom(painting.stroke_dashoffset);
    s.visible = text.visibility == .visible;
    // What `paint-order` names first comes first.
    var at = [3]u8{ 0, 1, 2 };
    for (painting.paint_order, 0..) |part, place| at[@intFromEnum(part)] = @intCast(place);
    s.stroke_first = at[@intFromEnum(css.PaintOrderPart.stroke)] < at[@intFromEnum(css.PaintOrderPart.fill)];
    s.non_scaling = c.shape.vector_effect == .non_scaling_stroke;
    s.markers_at = switch (at[@intFromEnum(css.PaintOrderPart.markers)]) {
        0 => .first,
        1 => .between,
        else => .last,
    };
    s.marker_start = addressOf(painting.marker_start);
    s.marker_mid = addressOf(painting.marker_mid);
    s.marker_end = addressOf(painting.marker_end);
    s.aliased = painting.shape_rendering == .crispedges or painting.shape_rendering == .optimizespeed;
    s.text_aliased = text.text_rendering == .optimizespeed;
    s.nearest = switch (painting.image_rendering) {
        .optimizespeed, .pixelated, .crisp_edges => true,
        else => false,
    };
    s.linear_gradients = painting.color_interpolation == .linearrgb;
    fontInto(s, font);
    s.kerning = font.kerning != .none;
    s.small_caps = font.variant_caps == .small_caps;
    // The text.
    s.anchor = switch (painting.text_anchor) {
        .start => .start,
        .middle => .middle,
        .end => .end,
    };
    s.letter_spacing = if (text.letter_spacing.normal) .{ .value = 0 } else lengthFrom(text.letter_spacing.value);
    s.word_spacing = lengthFrom(text.word_spacing);
    // An element of `display: contents` makes no box its lines would be
    // carried down by: they go to nothing in it (CSS Text Decoration
    // 3's 2.1, as Chrome 159 draws them).
    const line = if (box.display.box == .contents) css.DecorationLine{} else box.text_decoration_line;
    s.decoration_own = (if (line.underline) decoration_under else 0) | (if (line.line_through) decoration_through else 0) | (if (line.overline) decoration_over else 0);
    s.decoration = parent.decoration | s.decoration_own;
    s.dominant = switch (painting.dominant_baseline) {
        .auto => .auto,
        .text_bottom => .after,
        .alphabetic => .alphabetic,
        .ideographic => .ideographic,
        .middle => .middle,
        .central => .central,
        .mathematical => .mathematical,
        .hanging => .hanging,
        .text_top => .before,
    };
    s.alignment = switch (shape.alignment_baseline) {
        .baseline => .auto,
        .text_bottom => .after,
        .alphabetic => .alphabetic,
        .ideographic => .ideographic,
        .middle => .middle,
        .central => .central,
        .mathematical => .mathematical,
        .text_top => .before,
        .hanging => .hanging,
    };
    s.shift = switch (shape.baseline_shift) {
        .sub => .sub,
        .super => .super,
        .length => if (shape.baseline_shift_value.kind == .length and shape.baseline_shift_value.px == 0) .none else .{ .length = lengthFrom(shape.baseline_shift_value) },
        .top, .center, .bottom => .none,
    };
    s.vertical = text.writing_mode != .horizontal_tb;
    s.orientation = switch (text.text_orientation) {
        .mixed => .mixed,
        .upright => .upright,
        .sideways => .sideways,
    };
    s.preserve = text.white_space_collapse != .collapse;
    s.rtl = text.direction == .rtl;
    s.spacing_trim = trim_.valueOf(text, font);
    s.bidi = switch (box.unicode_bidi) {
        .normal => .normal,
        .embed => .embed,
        .isolate => .isolate,
        .bidi_override => .override,
        .isolate_override => .isolate_override,
        .plaintext => .plaintext,
    };
    // Not inherited.
    s.opacity = values.clamp01(box.opacity);
    s.shown = box.display.box != .none;
    s.filter = filtersOf(c);
    s.text_shadows = if (c.effects.text_shadows) |list| list[0..c.effects.text_shadow_count] else &.{};
    s.clip = addressOf(box.clip_path);
    const cp = &c.effects.clip_path;
    s.clip_shape = if (cp.kind == .shape or cp.kind == .box) cp else null;
    s.mask = addressOf(box.mask_image);
    s.mask_alpha = box.mask_type == .alpha;
    s.overflow_visible = box.overflow_x == .visible or box.overflow_x == .auto;
    s.blend = blendFrom(box.mix_blend_mode);
    s.isolate = box.isolation == .isolate;
}

/// A computed paint: `current` the element's `color`. One whose address
/// is of another file is its fallback - none without -, as Chrome 159
/// paints a picture's that loads nothing (since 1.28; before, `parent`).
fn paintFrom(paint: *const css.Paint, current: Colour, parent: values.Paint) values.Paint {
    return switch (paint.kind) {
        .none => .none,
        .colour => if (paint.colour.current) .current else .{ .colour = values.fromComputed(paint.colour, current) },
        .context_fill => .context_fill,
        .context_stroke => .context_stroke,
        .url => {
            const link = std.mem.span(paint.url orelse return parent);
            const fallback: values.Paint.Fallback = switch (paint.fallback) {
                .not_given => .absent,
                .none => .none,
                .colour => if (paint.colour.current) .current else .{ .colour = values.fromComputed(paint.colour, current) },
            };
            if (link.len < 2 or link[0] != '#') return switch (fallback) {
                .colour => |c| .{ .colour = c },
                .current => .current,
                .none, .absent => .none,
            };
            return .{ .url = .{ .id = link[1..], .fallback = fallback } };
        },
    };
}

/// A computed length: pixels, a percentage - of the viewport, as the
/// property says - or both; a calculation of more is its pixels.
/// A style's font of the one css.library computed.
fn fontInto(s: *Style, font: *const css.Font) void {
    s.font_family = font.families[0..font.family_count];
    s.font_size = font.size;
    s.weight = @intFromFloat(@round(std.math.clamp(font.weight, 1, 1000)));
    s.italic = font.style.kind != .normal;
    s.oblique = font.style.kind == .oblique;
    s.stretch = @intFromFloat(@round(std.math.clamp(font.width * 10, 0, 65535)));
    s.variations = if (font.variations) |list| list[0..font.variation_count] else &.{};
    s.optical = font.optical_sizing == .auto;
}

fn lengthFrom(lp: css.LengthPercentage) Length {
    return switch (lp.kind) {
        .length, .expression => .{ .value = lp.px },
        .percentage => .{ .value = lp.percent, .percent = true },
        .both => .{ .value = lp.percent, .percent = true, .plus = lp.px },
    };
}

/// An address a style holds, empty for none.
fn addressOf(link: ?[*:0]const u8) []const u8 {
    return if (link) |given| std.mem.span(given) else "";
}

fn filtersOf(c: *const css.Style) []const css.Filter {
    return if (c.box.filters) |list| list[0..c.box.filter_count] else &.{};
}

/// A `mix-blend-mode` as vector.library blends.
fn blendFrom(mode: css.BlendMode) u32 {
    return switch (mode) {
        .normal, .plus_darker => vector.BLEND_NORMAL,
        .multiply => vector.BLEND_MULTIPLY,
        .screen => vector.BLEND_SCREEN,
        .overlay => vector.BLEND_OVERLAY,
        .darken => vector.BLEND_DARKEN,
        .lighten => vector.BLEND_LIGHTEN,
        .color_dodge => vector.BLEND_COLOUR_DODGE,
        .color_burn => vector.BLEND_COLOUR_BURN,
        .hard_light => vector.BLEND_HARD_LIGHT,
        .soft_light => vector.BLEND_SOFT_LIGHT,
        .difference => vector.BLEND_DIFFERENCE,
        .exclusion => vector.BLEND_EXCLUSION,
        .hue => vector.BLEND_HUE,
        .saturation => vector.BLEND_SATURATION,
        .color => vector.BLEND_COLOUR,
        .luminosity => vector.BLEND_LUMINOSITY,
        .plus_lighter => vector.BLEND_PLUS_LIGHTER,
    };
}

/// The generic family a computed family is, as diskfont.library numbers
/// them; null for a family's own name - and for `ui-rounded`, `math`,
/// `emoji` and `fangsong`, looked for by those names.
fn genericOf(generic: css.Generic) ?text_.Generic {
    return switch (generic) {
        .serif, .ui_serif => .serif,
        .sans_serif, .system_ui, .ui_sans_serif => .sans,
        .monospace, .ui_monospace => .mono,
        .cursive => .cursive,
        .fantasy => .fantasy,
        .none, .ui_rounded, .math, .emoji, .fangsong => null,
    };
}

/// A percentage of a stroke's width is of the viewport's normalized
/// diagonal.
/// What a geometry property's percentage is of: `x`, `cx` and `rx` the
/// viewport's width, `y`, `cy` and `ry` its height, `r` its diagonal.
fn axisOf(name: Name) values.Axis {
    return switch (name) {
        .x, .cx, .rx => .x,
        .y, .cy, .ry => .y,
        else => .other,
    };
}

fn diagonalOf(viewport: [2]f32) f32 {
    return @sqrt(viewport[0] * viewport[0] + viewport[1] * viewport[1]) / std.math.sqrt2;
}

/// A basic shape (CSS Shapes 1's) in the reference box `r` added to
/// `path`: `inset()` - and `rect()` and `xywh()`, which compute to it -
/// with its rounded corners, `circle()`, `ellipse()`, `polygon()`, and
/// `path()` from the box's corner: the corner its coordinates are from,
/// none but `path()`'s at 0 0. Null for one not taken yet (`shape()`, a
/// picture's).
fn addShape(vb: anytype, path: *vector.Path, so: *const css.ShapeOutside, r: vector.Rect) ?[2]f32 {
    const w = r.width;
    const h = r.height;
    switch (so.kind) {
        .inset => {
            const t = so.lengths[0].of(h);
            const right = so.lengths[1].of(w);
            const b = so.lengths[2].of(h);
            const l = so.lengths[3].of(w);
            const inner = vector.Rect{ .x = r.x + l, .y = r.y + t, .width = @max(0, w - l - right), .height = @max(0, h - t - b) };
            // One radius for the corners, the first's, as `AddRect`
            // takes it.
            const rx = if (so.round_given) @max(0, so.round[0].horizontal.of(inner.width)) else 0;
            const ry = if (so.round_given) @max(0, so.round[0].vertical.of(inner.height)) else 0;
            vb.AddRect(path, &inner, @min(rx, inner.width / 2), @min(ry, inner.height / 2));
        },
        .circle, .ellipse => {
            const cx = so.at[0].of(w);
            const cy = so.at[1].of(h);
            const sides = [4]f32{ @abs(cx), @abs(w - cx), @abs(cy), @abs(h - cy) };
            if (so.kind == .circle) {
                const radius = radiusOf(so.radius[0], so.lengths[0], diagonalOf(.{ w, h }), sides, true);
                vb.AddEllipse(path, r.x + cx, r.y + cy, radius, radius);
            } else {
                const rx = radiusOf(so.radius[0], so.lengths[0], w, .{ sides[0], sides[1], 0, 0 }, false);
                const ry = radiusOf(so.radius[1], so.lengths[1], h, .{ sides[2], sides[3], 0, 0 }, false);
                vb.AddEllipse(path, r.x + cx, r.y + cy, rx, ry);
            }
        },
        .polygon => {
            const given = so.points orelse return .{ 0, 0 };
            if (so.point_count == 0) return .{ 0, 0 };
            for (0..so.point_count) |i| {
                const x = r.x + given[2 * i].of(w);
                const y = r.y + given[2 * i + 1].of(h);
                if (i == 0) vb.MoveTo(path, x, y) else vb.LineTo(path, x, y);
            }
            vb.ClosePath(path);
        },
        .path => {
            const d = std.mem.span(so.path orelse return .{ 0, 0 });
            _ = vb.AddPathData(path, d.ptr, @intCast(d.len));
            return .{ r.x, r.y };
        },
        else => return null,
    }
    return .{ 0, 0 };
}

/// A radius of `circle()` or `ellipse()`: a length-percentage of
/// `basis`, or a side or corner of the reference box - `sides` the
/// distances from the centre to its left, right, top and bottom.
fn radiusOf(kind: css.ShapeRadius, value: css.LengthPercentage, basis: f32, sides: [4]f32, circle: bool) f32 {
    const n: usize = if (circle) 4 else 2;
    var least = std.math.inf(f32);
    var most: f32 = 0;
    for (sides[0..n]) |d| {
        least = @min(least, d);
        most = @max(most, d);
    }
    return switch (kind) {
        .length => @max(0, value.of(basis)),
        .closest_side => least,
        .farthest_side => most,
        .closest_corner, .farthest_corner => blk: {
            const a = if (kind == .closest_corner) @min(sides[0], sides[1]) else @max(sides[0], sides[1]);
            const b = if (kind == .closest_corner) @min(sides[2], sides[3]) else @max(sides[2], sides[3]);
            break :blk @sqrt(a * a + b * b);
        },
    };
}

/// How many pixels a unit is through `m`, as Blink's
/// `CalculateScreenFontSizeScalingFactor` has it for the font a text is
/// drawn in: the root of the mean of the squares of its two axes'
/// scales (since 1.20).
fn screenScale(m: Matrix) f32 {
    return @sqrt((m.a * m.a + m.b * m.b + m.c * m.c + m.d * m.d) / 2);
}

fn isIdentity(m: Matrix) bool {
    return m.a == 1 and m.b == 0 and m.c == 0 and m.d == 1 and m.e == 0 and m.f == 0;
}

/// A computed `transform`, its functions one after another - applied
/// right to left, as SVG's - in the units of the element; a
/// translation's percentage is of the reference box `transform-box`
/// names (`viewport`: its size).
fn transformFrom(list: []const css.Transform, viewport: [2]f32) Matrix {
    var m = Matrix{};
    for (list) |f| {
        const v = f.values;
        const one: Matrix = switch (f.kind) {
            .matrix => .{ .a = v[0], .b = v[1], .c = v[2], .d = v[3], .e = v[4], .f = v[5] },
            .translate => Matrix.translate(f.x.of(viewport[0]), f.y.of(viewport[1])),
            .scale => Matrix.scale(v[0], v[1]),
            .rotate => Matrix.rotate(v[0]),
            .skew => .{ .b = @tan(v[1] * std.math.pi / 180), .c = @tan(v[0] * std.math.pi / 180) },
            // SVG has no depth (css.library 1.20's functions of three
            // dimensions): what each does across and down, as a
            // browser flattens it.
            .matrix3d => .{ .a = v[0], .b = v[1], .c = v[4], .d = v[5], .e = v[12], .f = v[13] },
            .translate3d => Matrix.translate(f.x.of(viewport[0]), f.y.of(viewport[1])),
            .scale3d => Matrix.scale(v[0], v[1]),
            .rotate3d => flatRotation(v[0], v[1], v[2], v[3]),
            else => .{},
        };
        m = m.then(one);
    }
    return m;
}

/// `rotate3d()`'s turn seen with no depth: its matrix's part across and
/// down (CSS Transforms 2's formula); none about an axis of no length.
fn flatRotation(x: f32, y: f32, z: f32, degrees: f32) Matrix {
    const length = @sqrt(x * x + y * y + z * z);
    if (!(length > 0)) return .{};
    const ux = x / length;
    const uy = y / length;
    const uz = z / length;
    const half = degrees * std.math.pi / 360;
    const sc = @sin(half) * @cos(half);
    const sq = @sin(half) * @sin(half);
    return .{
        .a = 1 - 2 * (uy * uy + uz * uz) * sq,
        .b = 2 * (ux * uy * sq + uz * sc),
        .c = 2 * (ux * uy * sq - uz * sc),
        .d = 1 - 2 * (ux * ux + uz * uz) * sq,
    };
}

/// What an element's filters come to.
const Filtered = enum {
    /// None, or a list in error: drawn as it is.
    none,
    /// A list none of which is made: not drawn.
    hidden,
    /// Filters to run on the layer it is drawn on.
    run,
};

/// The angle a marker is turned by at a vertex, in degrees: its `orient`
/// - an angle, `auto` the way halfway between the path's way in and its
/// way out, or `auto-start-reverse`, that turned round at the first.
fn markerAngle(orient: ?[]const u8, vertex: *const vector.Vertex, index: usize) f32 {
    const text = values.trim(orient orelse return 0);
    const reverse = std.mem.eql(u8, text, "auto-start-reverse");
    if (reverse or std.mem.eql(u8, text, "auto")) {
        var angle = bisector(vertex);
        if (reverse and index == 0) angle = @mod(angle + 180, 360);
        return angle;
    }
    return angleOf(text) orelse 0;
}

/// The way halfway between a vertex's way in and its way out, the
/// shorter way round; the one it has of them; 0 for neither.
fn bisector(vertex: *const vector.Vertex) f32 {
    const neither = vector.VERTEXF_NO_IN | vector.VERTEXF_NO_OUT;
    if (vertex.flags & neither == neither) return 0;
    const half = (vertex.out_angle - vertex.in_angle) / 2;
    var angle = vertex.in_angle + half;
    if (@abs(half) > 90) angle -= 180;
    return angle;
}

/// An angle in degrees: a number, of degrees unless its unit says
/// `grad`, `rad` or `turn`.
fn angleOf(text: []const u8) ?f32 {
    var scanner = values.Scanner{ .text = text };
    const number = scanner.number() orelse return null;
    const unit = scanner.unit();
    if (!scanner.done()) return null;
    if (unit.len == 0 or values.eqlLower(unit, "deg")) return number;
    if (values.eqlLower(unit, "grad")) return number * 0.9;
    if (values.eqlLower(unit, "rad")) return number * 180 / std.math.pi;
    if (values.eqlLower(unit, "turn")) return number * 360;
    return null;
}

/// A `transform-origin`: across and down, each a length, a percentage of
/// the viewport or a word - `left`, `center`, `right`, `top`, `bottom` -
/// in either order where the words say which is which; one given, the
/// other the middle. A third, a depth, is passed over. Null for one in
/// error.
fn originOf(text: []const u8, viewport: [2]f32) ?[2]f32 {
    var words = std.mem.tokenizeAny(u8, text, " \t\r\n,");
    var across: ?f32 = null;
    var down: ?f32 = null;
    // Lengths in the order they came.
    var lengths: [2]f32 = undefined;
    var length_count: usize = 0;
    var count: usize = 0;
    while (words.next()) |word| : (count += 1) {
        if (count == 3) return null;
        if (std.mem.eql(u8, word, "left")) {
            across = 0;
        } else if (std.mem.eql(u8, word, "right")) {
            across = viewport[0];
        } else if (std.mem.eql(u8, word, "top")) {
            down = 0;
        } else if (std.mem.eql(u8, word, "bottom")) {
            down = viewport[1];
        } else if (std.mem.eql(u8, word, "center")) {
            // The middle, as a side not given is.
        } else {
            if (count == 2) continue;
            const l = values.length(word) orelse return null;
            if (length_count == 2) return null;
            lengths[length_count] = l.resolve(if (count == 0) .x else .y, viewport);
            length_count += 1;
            if (count == 0) across = lengths[0] else if (down == null) down = lengths[length_count - 1] else across = lengths[length_count - 1];
        }
    }
    if (count == 0) return null;
    return .{ across orelse viewport[0] / 2, down orelse viewport[1] / 2 };
}

/// Whether a gradient's attribute holds what it can: one that does not
/// is taken from the gradient its `href` names.
fn gradientValue(name: Name, text: []const u8) bool {
    const word = values.trim(text);
    return switch (name) {
        .gradientTransform => values.transform(text) != null,
        .gradientUnits => std.mem.eql(u8, word, "userSpaceOnUse") or std.mem.eql(u8, word, "objectBoundingBox"),
        .spreadMethod => std.mem.eql(u8, word, "pad") or std.mem.eql(u8, word, "reflect") or std.mem.eql(u8, word, "repeat"),
        else => values.length(text) != null,
    };
}

/// The same of a pattern's.
fn patternValue(name: Name, text: []const u8) bool {
    const word = values.trim(text);
    return switch (name) {
        .patternTransform => values.transform(text) != null,
        .patternUnits, .patternContentUnits => std.mem.eql(u8, word, "userSpaceOnUse") or std.mem.eql(u8, word, "objectBoundingBox"),
        .x, .y, .width, .height => values.length(text) != null,
        else => true,
    };
}

/// A paint server's transform: none for none, and one that flattens
/// what it paints - of no inverse - none too.
fn serverTransform(text: ?[]const u8) Matrix {
    const m = values.transform(text orelse return .{}) orelse return .{};
    return if (m.invert() != null) m else .{};
}

/// Whether a `preserveAspectRatio` slices: covers its place and is cut
/// to it, rather than fitting inside.
fn sliced(aspect: []const u8) bool {
    var words = std.mem.tokenizeAny(u8, aspect, " \t\r\n");
    while (words.next()) |word| {
        if (std.mem.eql(u8, word, "slice")) return true;
    }
    return false;
}

/// The box round a rectangle through a matrix.
fn boxThrough(m: Matrix, r: vector.Rect) vector.Rect {
    const corners = [_]vector.Point{
        m.apply(.{ .x = r.x, .y = r.y }),
        m.apply(.{ .x = r.x + r.width, .y = r.y }),
        m.apply(.{ .x = r.x, .y = r.y + r.height }),
        m.apply(.{ .x = r.x + r.width, .y = r.y + r.height }),
    };
    var left = corners[0].x;
    var right = left;
    var top = corners[0].y;
    var bottom = top;
    for (corners[1..]) |c| {
        left = @min(left, c.x);
        right = @max(right, c.x);
        top = @min(top, c.y);
        bottom = @max(bottom, c.y);
    }
    return .{ .x = left, .y = top, .width = right - left, .height = bottom - top };
}

fn isShape(tag: Tag) bool {
    return switch (tag) {
        .path, .rect, .circle, .ellipse, .line, .polyline, .polygon => true,
        else => false,
    };
}

/// A box's units into the user's.
fn boxMatrix(box: vector.Rect) Matrix {
    return .{ .a = box.width, .d = box.height, .e = box.x, .f = box.y };
}

/// A number of the box's units, a percentage of it, or `default`.
fn boxFraction(text: ?[]const u8, default: f32) f32 {
    const l = values.length(text orelse return default) orelse return default;
    return if (l.percent) l.value / 100 else l.value;
}

fn unite(a: ?vector.Rect, b: ?vector.Rect) ?vector.Rect {
    const x = a orelse return b;
    const y = b orelse return a;
    const left = @min(x.x, y.x);
    const top = @min(x.y, y.y);
    const right = @max(x.x + x.width, y.x + y.width);
    const bottom = @max(x.y + x.height, y.y + y.height);
    return .{ .x = left, .y = top, .width = right - left, .height = bottom - top };
}

/// A point as a box of no size, for `unite`.
fn pointBox(point: vector.Point) vector.Rect {
    return .{ .x = point.x, .y = point.y, .width = 0, .height = 0 };
}

/// Turned by `degrees` about the point `x`, `y`.
fn rotateAt(degrees: f32, x: f32, y: f32) Matrix {
    return Matrix.translate(x, y).then(Matrix.rotate(degrees)).then(Matrix.translate(-x, -y));
}

/// Whether a span puts marks round its characters: one of a
/// `unicode-bidi`, or one set upright in a column.
fn bidiMarked(style: *const Style, vertical: bool) bool {
    return style.bidi != .normal or (vertical and style.orientation == .upright);
}

/// The marks of the embedding, the override or the isolate a span's
/// `unicode-bidi` makes - in a column, the override from left to right
/// of a span set upright - written to `into`, which has room for two:
/// how many bytes.
fn openMarks(style: *const Style, vertical: bool, into: []u8) usize {
    if (vertical and style.orientation == .upright) return utf8.encode(0x202D, into[0..4]);
    const rtl = style.rtl;
    const isolate: u32 = if (rtl) 0x2067 else 0x2066;
    const override: u32 = if (rtl) 0x202E else 0x202D;
    return switch (style.bidi) {
        .normal => 0,
        .embed => utf8.encode(if (rtl) 0x202B else 0x202A, into[0..4]),
        .isolate => utf8.encode(isolate, into[0..4]),
        .override => utf8.encode(override, into[0..4]),
        .isolate_override => utf8.encode(isolate, into[0..4]) + utf8.encode(override, into[3..][0..4]),
        .plaintext => utf8.encode(0x2068, into[0..4]),
    };
}

/// The marks that end what `openMarks` began.
fn closeMarks(style: *const Style, vertical: bool, into: []u8) usize {
    if (vertical and style.orientation == .upright) return utf8.encode(0x202C, into[0..4]);
    return switch (style.bidi) {
        .normal => 0,
        .embed, .override => utf8.encode(0x202C, into[0..4]),
        .isolate, .plaintext => utf8.encode(0x2069, into[0..4]),
        .isolate_override => utf8.encode(0x202C, into[0..4]) + utf8.encode(0x2069, into[3..][0..4]),
    };
}

/// The cluster of a chunk read first or last: of the lowest or the
/// highest character.
fn readEnd(clusters: []const Cluster, which: enum { first, last }) *const Cluster {
    var found = &clusters[0];
    for (clusters) |*cluster| {
        if (if (which == .first) cluster.character < found.character else cluster.character > found.character) found = cluster;
    }
    return found;
}

/// The `text-anchor` of `style` as the side of the line it means: its
/// start the right end of a text read from right to left - in a column,
/// read from the bottom up, its lower end; a column set upright is read
/// from the top down.
fn anchorOf(style: *const Style, vertical: bool) Anchor {
    if (!style.rtl or (vertical and style.orientation == .upright)) return style.anchor;
    return switch (style.anchor) {
        .start => .end,
        .middle => .middle,
        .end => .start,
    };
}

/// How far a chunk `width` long is moved by its `text-anchor`.
fn anchorOffset(how: Anchor, width: f32) f32 {
    return switch (how) {
        .start => 0,
        .middle => -width / 2,
        .end => -width,
    };
}

/// How far down a span's glyphs are drawn to set them on the baseline
/// `which` of its font: the edges of its ascent and descent, its middle,
/// half its x height, or where most fonts have the others.
fn alignmentShift(run: *const Run, which: Baseline) f32 {
    return switch (which) {
        .auto, .baseline, .alphabetic => 0,
        .before => run.ascent,
        .middle => run.x_height / 2,
        .central => (run.ascent + run.descent) / 2,
        .after, .ideographic => run.descent,
        .hanging => run.ascent * 0.8,
        .mathematical => run.ascent / 2,
    };
}

/// A paint of one colour at `opacity`: its alpha and the opacity one
/// alpha of 8 bits, as Skia paints a colour Blink gives it (since 1.25) -
/// `rgba(255, 255, 0, 0.5)` as `#FFFF00` at a `fill-opacity` of 0.5.
fn solidPaint(c: vector.Colour, opacity: f32) vector.Paint {
    var colour = c;
    colour.a = @round(std.math.clamp(c.a * opacity, 0, 1) * 255) / 255;
    return .{ .colour = colour };
}

/// What can be drawn: what a `switch` chooses among - a `foreignObject`
/// too (since 1.18), which draws nothing itself.
fn drawable(tag: Tag) bool {
    return switch (tag) {
        .g, .a, .@"switch", .svg, .path, .rect, .circle, .ellipse, .line, .polyline, .polygon, .use, .image, .text, .foreignObject => true,
        else => false,
    };
}

/// The elements whose conditional processing attributes Chrome 158 reads
/// (its `SVGTests`): the graphics and the groups, `defs`, `symbol`,
/// `foreignObject`, a `text`'s parts, `mask`, `pattern` and the
/// animation elements. Another's - a gradient's, a `clipPath`'s, a
/// `marker`'s, a `title`'s - are not read where a `switch` chooses.
fn tested(tag: Tag) bool {
    return switch (tag) {
        .svg, .g, .a, .@"switch", .defs, .symbol, .use, .path, .rect, .circle, .ellipse, .line, .polyline, .polygon, .image, .text, .tspan, .textPath, .foreignObject, .mask, .pattern, .@"#animation" => true,
        else => false,
    };
}

/// XHTML's and MathML's namespaces: the extensions a `requiredExtensions`
/// may ask for, as Chrome has them.
pub const xhtml_namespace = "http://www.w3.org/1999/xhtml";
pub const mathml_namespace = "http://www.w3.org/1998/Math/MathML";

/// Whether a `requiredExtensions` names only extensions there may be
/// (since 1.18), as Chrome reads one: a list split at white space, at
/// least one name in it, each XHTML's or MathML's namespace exactly.
/// They are had where `ext.DrawsForeign` says so.
pub fn extensionsNamed(list: []const u8) bool {
    var names = std.mem.tokenizeAny(u8, list, " \t\r\n\x0c");
    var any = false;
    while (names.next()) |name| {
        if (!std.mem.eql(u8, name, xhtml_namespace) and !std.mem.eql(u8, name, mathml_namespace)) return false;
        any = true;
    }
    return any;
}

/// The `viewBox` a file's root is given where html.library draws it as a
/// page (since 1.18; `svg.zig`), its root `width` and `height` made the
/// page's, and its `preserveAspectRatio` none: the box a root without one
/// is stretched from, so the page is drawn as `intrinsic` - `box` null -
/// or `intrinsicIn` into `box` would draw the file (`synthesized`, since
/// 1.19). Null where it has one, and where it is drawn a unit a pixel.
pub fn pageView(doc: *const Document, box: ?[2]f32) ?vector.Rect {
    if (viewBox(doc.get(0, .viewBox)) != null) return null;
    if (box) |b| return synthesized(doc, b[0], b[1]);
    const own = intrinsic(doc);
    return .{ .width = own.width, .height = own.height };
}
