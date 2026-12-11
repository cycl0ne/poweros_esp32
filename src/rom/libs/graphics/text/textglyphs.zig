// SPDX-License-Identifier: MPL-2.0
//! TextGlyphs: the glyphs a text is drawn with, and where.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const shaped = @import("_shaped.zig");
const RastPort = rastport.RastPort;

/// The glyphs `Text` would draw a text with, each with its font and its
/// place.
///
/// SYNOPSIS:
/// ```zig
/// fn TextGlyphs(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
///     count: u32, glyphs: ?[*]graphics.TextGlyph, room: u32) u32
/// ```
///
/// SINCE: 0.64, a text in a column since 0.65, from the point's
/// fraction since 0.67. LVO -376.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, letter and word spacing,
///   text direction and text orientation decide the answer, as they
///   decide what `Text` draws.
/// - `string` - the text as `Text` is given it, UTF-8.
/// - `count` - its length in bytes.
/// - `glyphs` - where they go, in the order `Text` draws them, from
///   left to right - in a column, the way the line it is turned from
///   runs. Null with `room` 0 to ask how many there are.
/// - `room` - how many `glyphs` holds.
///
/// RESULT:
/// How many glyphs the text is drawn with; of them, the first `room` are
/// in `glyphs`. More than `room` says how much to ask with again. 0 for
/// a text of no bytes, and with no font set, when the error is
/// `GERR_NO_FONT`; 0 for a text in a column that could not be laid out,
/// and `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// The text is laid out as `Text` lays it out - shaped by its font's
/// hook, a character the font has no glyph for taken from the first of
/// its fallbacks that has one, the spacing put after each cluster - and
/// each glyph is told as `TextGlyph`: the font of the chain it is of,
/// the character it is that font's glyph of (a letter with marks the
/// font lacks is its base letter, a character no font of the chain has
/// the font's default) or, with `GLYPHREQ_NUMBER`, its number in the
/// font, the byte its cluster starts at, and where its origin is: the
/// pixels right of the point and the rows above the line's baseline.
/// What a shaped text moves the point by without a glyph
/// (`GLYPHREQ_SPACE`) is not one.
///
/// A text set from advances in 64ths (`RPTAG_FractionalText`, since
/// 0.67) is told as `Text` draws it: each glyph on the whole pixel its
/// place rounds to, counted from the cursor where the point stands past
/// it (`RPTAG_TextFraction`), so the places are the cursor's.
///
/// A text read from right to left (`RPTAG_TextDirection`) is drawn
/// leftwards from the point: its glyphs are told from its left end, at
/// the point less its width, so the first one's `x` is less than 0.
///
/// A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
/// as `Text` sets it there, and each glyph's origin is told in the
/// RastPort's own directions: `x` the rows below the point - less than
/// 0 above it, as the whole text is for a column read up -, `y` the
/// pixels right of the point - less than 0 left of it. A glyph that
/// stands upright is drawn upright with its origin there; one the
/// column turns has `GLYPHREQ_TURNED_RIGHT` - its baseline down the
/// column, its top to the right - or, for `TEXTORIENT_SIDEWAYS_LEFT`,
/// `GLYPHREQ_TURNED_LEFT`, and is drawn turned so about its origin.
///
/// CONTEXT:
/// - Waits: only for a font that makes glyphs or shapes its text: while
///   another task makes a glyph of the same font, and for a moment while
///   one takes a laid-out text from the font or keeps one with it.
/// - Interrupts: no. It may allocate.
/// - Locks: none needed; no spinlock may be held with a font that makes
///   glyphs or shapes its text.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The fonts named in `glyphs` are the RastPort's font and its
/// fallbacks: the caller's for as long as it has that font open. The
/// laid-out glyphs are allocated and freed within the call; a font on
/// the list keeps a copy of them for the next call with the same text.
///
/// NOTES:
/// - For a program that draws a text's glyphs itself on the places
///   `Text` puts them - their outlines from the fonts' outlines
///   (diskfont.library's `OpenOutlineFontTagList` with a font's name
///   and `tags`, truetype.library's `GlyphSegments`), stroked, filled
///   in a gradient - over or under what `Text` draws.
/// - What a style draws - bold drawn again a pixel to the right, italic
///   leaned - is not in a glyph's place: only the advance bold adds.
/// - Without the memory to lay a text out, its glyphs are told as `Text`
///   then draws them: a glyph for each character, without the spacing -
///   none for a text in a column, which `Text` then does not draw.
///
/// SEE ALSO:
/// `Text`, `TextOffsetToX`, `TextLength`, `RPTAG_LetterSpacing`,
/// `RPTAG_TextDirection`
///
/// EXAMPLES:
/// ```zig
/// var room: [64]graphics.TextGlyph = undefined;
/// const n = @min(gb.TextGlyphs(rp, text.ptr, text.len, &room, room.len), room.len);
/// for (room[0..n]) |g| outline(g.font, g.which, g.flags, x + g.x, baseline - g.y);
/// ```
pub fn TextGlyphs(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, glyphs: ?[*]graphics.TextGlyph, room: u32) u32 {
    rp.last_error = graphics.GERR_OK;
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return 0;
    };
    if (count == 0) return 0;
    const out = Out{ .glyphs = glyphs, .room = if (glyphs == null) 0 else room };
    const bytes = string[0..count];
    const style = rp.text_style;
    const spacing = _text.spacingOf(rp);
    const way = _text.wayOf(rp);
    const rtl = way.rtl;
    // As `Text` takes it: laid out for a font that shapes, a text with
    // spacing, one read from right to left or one in a column.
    if (shaped.wanted(font) or spacing.any() or rtl or way.column()) {
        if (shaped.layOut(gb, font, string, count, way)) |line| {
            defer shaped.free(gb, line);
            shaped.spaceOut(gb.unicode_base, line.placed, bytes, spacing, way);
            var pen: i32 = (if (rtl) -widthOf(font, style, line.placed) else 0) + way.lead();
            var made: u32 = 0;
            var look = _text.lookOf(font, font, style);
            // In a column a turned glyph's baseline lies off the point.
            const shift = way.baselineOf(font);
            const up = way.orientation.upward();
            for (line.placed) |*entry| {
                if (entry.font != look.font) look = _text.lookOf(font, entry.font, style);
                if (entry.flags & graphics.GLYPHREQ_SPACE == 0) {
                    var glyph = graphics.TextGlyph{
                        .font = entry.font,
                        .which = entry.which,
                        .flags = entry.flags & graphics.GLYPHREQ_NUMBER,
                        .cluster = entry.cluster,
                        .x = pen + entry.x,
                        .y = entry.y,
                    };
                    if (way.column() and !entry.upright) {
                        glyph.flags |= if (up) graphics.GLYPHREQ_TURNED_LEFT else graphics.GLYPHREQ_TURNED_RIGHT;
                        glyph.y = shift + entry.y;
                        if (up) {
                            glyph.x = -glyph.x;
                            glyph.y = -glyph.y;
                        }
                    }
                    out.put(made, glyph);
                    made += 1;
                }
                pen += shaped.stepOf(entry, look);
            }
            return made;
        }
        if (way.column()) {
            rp.last_error = graphics.GERR_NO_MEMORY;
            return 0;
        }
    }
    // A glyph for each character, the advances added up - from the left
    // end, a text read from right to left as wide as it is to the left
    // of the point.
    var pen: i32 = way.lead();
    if (rtl) {
        var look = _text.lookOf(font, font, style);
        var at: usize = 0;
        while (at < bytes.len) {
            const found = _text.glyphOf(gb, font, _text.nextChar(gb, font, bytes, &at));
            if (found.font != look.font) look = _text.lookOf(font, found.font, style);
            pen -= found.glyph.advance + look.extra;
        }
    }
    var look = _text.lookOf(font, font, style);
    var made: u32 = 0;
    var at: usize = 0;
    while (at < bytes.len) {
        const here = at;
        const found = _text.glyphOf(gb, font, _text.nextChar(gb, font, bytes, &at));
        if (found.font != look.font) look = _text.lookOf(font, found.font, style);
        out.put(made, .{ .font = found.font, .which = found.which, .cluster = @intCast(here), .x = pen });
        made += 1;
        pen += found.glyph.advance + look.extra;
    }
    return made;
}

/// Where the glyphs go, as far as there is room.
const Out = struct {
    glyphs: ?[*]graphics.TextGlyph,
    room: u32,

    fn put(o: Out, at: u32, glyph: graphics.TextGlyph) void {
        if (at < o.room) o.glyphs.?[at] = glyph;
    }
};

/// How far a laid-out text moves the point, as `Text` adds it up.
fn widthOf(font: *const graphics.TextFont, style: graphics.FontStyle, placed: []const shaped.Placed) i32 {
    var look = _text.lookOf(font, font, style);
    var wide: i32 = 0;
    for (placed) |*entry| {
        if (entry.font != look.font) look = _text.lookOf(font, entry.font, style);
        wide += shaped.stepOf(entry, look);
    }
    return wide;
}
