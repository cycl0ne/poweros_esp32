// SPDX-License-Identifier: MPL-2.0
//! Text: draws text at the current point.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const shaped = @import("_shaped.zig");
const Placed = shaped.Placed;
const RastPort = rastport.RastPort;
const drawing = @import("../draw/_draw.zig");
const blits = @import("../blit/_blit.zig");
const utf8 = sdk.utility.utf8;
const BeginDraw = @import("../draw/begindraw.zig").BeginDraw;
const EndDraw = @import("../draw/enddraw.zig").EndDraw;
const fontimage = graphics.fontimage;
const Glyph = _text.Glyph;
const TextFont = _text.TextFont;
const Measure = _text.Measure;
const Look = _text.Look;
const glyphOf = _text.glyphOf;
const softStyles = _text.softStyles;
const Piece = drawing.Piece;

/// Draws text at the current point.
///
/// SYNOPSIS:
/// ```zig
/// fn Text(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) void
/// ```
///
/// SINCE: 0.11, UTF-8 since 0.38, fonts of 32-bit colour since 0.39,
/// fallback fonts since 0.40, glyphs made when wanted since 0.41, text
/// a font shapes since 0.42, letter and word spacing since 0.58, text
/// read from right to left since 0.61, text in a column since 0.65,
/// text set from advances in 64ths since 0.67. LVO -132.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, pens, draw mode, style, clip, text
///   direction and text orientation decide the result, and its current
///   point is where the text starts: its left end, or its right end for
///   a text read from right to left - in a column, its top on the
///   column's middle line or its turned baseline, or its lower end for a
///   text read up the column.
/// - `string` - the text, UTF-8; a byte that is no UTF-8 is drawn as the
///   character it reads as (`utility.utf8.read`). A character the font
///   has no glyph for - in its image or made by its hook - is drawn
///   from the first of its fallback fonts that
///   has one (`TextFont.fallback`); when none has, as its base letter -
///   `Ā` as `A` - when it is a letter with marks and the font or one of
///   its fallbacks has that letter, and otherwise as the font's default
///   character.
/// - `count` - its length in bytes.
///
/// RESULT:
/// Nothing. With no font set nothing is drawn and the error is
/// `GERR_NO_FONT`: being asked to draw and drawing nothing is a failure,
/// not an answer, and `OpenFont` does not put a font on a RastPort -
/// `RPTAG_Font` does. A text in a column that could not be laid out is
/// not drawn either, and the error is `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// **The point is the left of the baseline**, so
/// letters sit above it and a tail hangs below. Each character moves the
/// point by its own advance, and the point ends just past the last one,
/// so one `Text` follows another. A character's ink may reach back under
/// the one before it, where the font says so.
///
/// **A text read from right to left** (`RPTAG_TextDirection` set to
/// `TEXTDIR_RIGHT_TO_LEFT`, since 0.61) has the point at its right end:
/// its first character is drawn at the right, the next to the left of
/// it, and the point ends at the text's left end, so one `Text` follows
/// another leftwards. It is laid out as a font that shapes lays one out,
/// in any font: a font with a shape hook shapes it right to left
/// (`ShapeRequest.direction`) and mirrors what Unicode mirrors; in one
/// without, each character has its glyph, a bracket or another character
/// Unicode mirrors drawn as the one it mirrors to where the font has it
/// (unicode.library's `MirrorChar`) - `(` as `)`. The characters are not
/// put in order by their own directions: that is the caller's, which
/// hands each run of one direction over by itself (truetypeshaping's
/// `BidiLevels`). The underline runs under the whole text, and the
/// measuring calls count the same glyphs, from the right end.
///
/// **A text set from its advances in 64ths of a pixel**
/// (`RPTAG_FractionalText`, since 0.67) adds them up unrounded, with the
/// letter and word spacing, from where the point is: the cursor, and the
/// 64ths past it `RPTAG_TextFraction` says. Each glyph is drawn on the
/// whole pixel its place rounds to, the half up, and the point ends
/// exactly at the text's end - the cursor on the whole pixel at or
/// before it, the fraction the rest -, so one `Text` goes on where the
/// other ended, as one text would. A font's advances are finer than a
/// pixel where its `shape` hook answers in 64ths (`SHAPEREQ_IN_64THS`);
/// any other glyph has its whole pixels.
///
/// **A text in a column** (`RPTAG_TextOrientation`, since 0.65) is the
/// line it would be turned a quarter - clockwise, read down, or for
/// `TEXTORIENT_SIDEWAYS_LEFT` counter-clockwise, read up -, and the
/// point moves along the column by what the line's would move across.
/// It is cut first into the stretches that stand upright and those
/// turned with the line, by the orientation: `TEXTORIENT_MIXED` by each
/// cluster's first character's vertical orientation (UAX #50:
/// ideographs, kana, Hangul and the like upright, Latin and the like
/// turned, and a character marked Tr - a bracket, the long vowel mark -
/// upright where the font that draws it has a form of it for a column,
/// else turned), `TEXTORIENT_UPRIGHT` all upright, the sideways ones all
/// turned. A turned stretch is shaped and drawn as across, each glyph
/// turned with the line; in a `TEXTORIENT_MIXED` or `TEXTORIENT_UPRIGHT`
/// column it stands with the middle of the line's ascent and descent on
/// the column's middle line - half a pixel right of it where the
/// difference is odd -, in a sideways one with its baseline on the
/// point, its ascent to the right (to the left read up). An upright
/// stretch is shaped by its font's hook down the column
/// (`TEXTDIR_TOP_TO_BOTTOM`), each glyph where the font sets it from the
/// middle line; in a font without a hook, or one whose hook does not
/// shape columns, each cluster stands in a cell as tall as its font,
/// the middle of its advance on the middle line. A fallback is chosen
/// for each cluster as across. Read from right to left
/// (`RPTAG_TextDirection`), a column is read up from the point, its
/// first cluster at the bottom. The styles are drawn in each glyph's own
/// frame - bold to its right, italic leaning its rows - so an upright
/// glyph is widened across the column, not along it; underlined is not
/// drawn in a column. What falls outside the line's rows turned - a
/// fallback's glyph taller than the line, or an upright one wider than
/// it - is cut. Every kind of font is drawn so, one bit a pixel
/// included, a pixel at a time.
///
/// The draw mode is the draw mode: `DRMD_JAM1` puts ink down and leaves
/// the paper alone, `DRMD_JAM2` lays the background pen behind the
/// letters, `DRMD_INVERSVID` swaps them, and `DRMD_COMPLEMENT` inverts
/// whatever is underneath. A console wants JAM2 and gets it for nothing,
/// because text goes through the same plot as every other primitive.
///
/// A font of coverage lays the pen over what is there by how much of each
/// pixel the letter covers, so its edges are smooth on any paper. A font
/// of palette entries lays each pixel's own colour, and draws the entry
/// it names as the pen's in the pen. A font of 32-bit colour lays each
/// pixel's colour by how much of the pixel it covers, and nothing of it
/// is the pen's: it looks the same whatever the pens are, and
/// `DRMD_INVERSVID` changes only the paper under it. All three lay the
/// paper first under `DRMD_JAM2`, and under `DRMD_COMPLEMENT` invert
/// where a pixel is half covered or more.
///
/// The styles are drawn rather than stored: **bold** is the glyph over
/// itself one pixel right (or as far as the font says), *italic* leans each row further right as it
/// goes up, and underlined is a run along the bottom of the whole string.
/// Bold and extended each widen a character by one.
///
/// **A glyph from a fallback font stands on the same line.** Its
/// baseline is put on the font's, and the rows of it above or below the
/// line's are cut, so a line is as tall as the RastPort's font whatever
/// it draws from. Where `RPTAG_InkOverflow` is set (since 0.68), the ink
/// a glyph of coverage or colour has above or below the line's rows - a
/// fallback's taller than the line, a mark its font puts under or over a
/// letter - is drawn there, as the ink of a letter that leans or kerns
/// is drawn past its advance, while the paper under `DRMD_JAM2` is the
/// line's rows alone; a glyph of one bit a pixel is cut to them even
/// so. A fallback's
/// glyph moves the point by its own advance, is drawn the way its own
/// font's pixels are (ink, coverage or colour) and gets the styles of
/// the line: the ones set and the ones the RastPort's font is drawn
/// with, less the ones the fallback is already drawn with. The
/// underline is the line's. Under `DRMD_JAM2` the paper of the glyphs
/// of one font is laid before their ink, so the part of a leaning or
/// kerned letter that reaches into a neighbour from another font is
/// covered by that one's paper.
///
/// **A font may hold more glyphs than its image.** A character the
/// image has no glyph for is asked of the font's hook (`TextFont.render`,
/// a font `AddFont` took) the first time it is drawn or measured, here,
/// on the caller's task; the glyph is kept with the font, and every text
/// after draws from what was kept. So the first text with a new
/// character takes the time its glyph takes to make. A glyph the hook
/// could not make this time - there was no memory - is drawn as a
/// character the font lacks, and asked for again by the next text.
///
/// **A font may shape its text.** A font with a shape hook
/// (`TextFont.shape`) is handed the text and answers the glyphs it is
/// drawn with, in the order drawn, each with its advance and where it
/// goes from the point: two letters closer than their advances put them
/// (a kerned pair), several characters as one glyph (a ligature), one
/// character as several, a mark put on its letter and moving the point
/// no further. What is drawn, and where the point ends, is that - not
/// the characters' glyphs side by side. `TextLength`, `TextExtent` and
/// `TextFit` count the same glyphs, and `TextOffsetToX` says where in
/// the text a character's place is.
///
/// The text is taken a cluster at a time - what a reader takes for one
/// character: a letter with its marks, consonants a virama joins and
/// their vowel sign, the two characters of a flag, pictographs a joiner
/// makes one (unicode.library's `ClusterEnd`) - and each cluster is drawn
/// whole by one font: the first of the RastPort's font and its
/// fallbacks that has every character of it, or else the first whose
/// hook has another form of it. Neighbouring clusters of one font are
/// shaped together, so nothing is kerned or joined across a change of
/// font. A cluster of several characters no font draws whole is drawn
/// by the RastPort's font where that one shapes, with the glyph of each
/// character it lacks, as Chrome draws it (since 0.70); any other
/// cluster no font draws whole is drawn a character at a time, as in a
/// font that does not shape. The bold and extended styles
/// widen each glyph that moves the point, and no other. Without memory
/// for the glyphs, or when the hook cannot shape this time, this one
/// text is drawn a glyph a character.
///
/// **Letter and word spacing** (`RPTAG_LetterSpacing`,
/// `RPTAG_WordSpacing`): what the RastPort puts after each cluster, and
/// after each word separator as well, in 64ths of a pixel, is added up
/// along the text, and each cluster moves the point on by the whole
/// pixels its share comes to - so half a pixel is a pixel after every
/// second letter, and the measuring calls count the same pixels. The
/// underline runs under the spacing too. A text with spacing is laid
/// out as a font that shapes lays one out, in any font: a glyph for each
/// character where the font has no hook. Without the memory to lay it
/// out, and for a text of more than a megabyte, the text is drawn
/// without its spacing, a glyph a character.
///
/// **A text laid out is kept.** A font on the list keeps the texts last
/// laid out in it, the ones used again the longest: a text drawn or
/// measured again is taken from there, and the hooks are not asked
/// again. So a window that measures and draws its labels at every step
/// of a sizing shapes each of them once. A text laid out while a hook
/// could not answer for lack of memory is not kept.
///
/// CONTEXT:
/// - Waits: yes, while another task holds the RastPort's lock
///   (`RPTAG_Lock`), if it has one, while another task makes a glyph of
///   the same font, and for a moment while one takes a laid-out text
///   from the font or keeps one with it.
/// - Interrupts: no. The work is unbounded, it may allocate, and it
///   hands the rows it wrote on to the display at the end.
/// - Locks: the RastPort's own, taken here; no spinlock may be held.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing the caller has to free: the string is only read. A glyph
/// made for the text is the library's, kept with the font. The glyphs a
/// text is shaped into are allocated and freed within the call; a font
/// on the list keeps a copy of them for the next call with the same
/// text (since 0.55).
///
/// NOTES:
/// - A font's hooks run on the caller's stack.
/// - A text of a font that shapes is drawn in one call where its
///   letters are to stand as they do in the whole: a piece drawn by
///   itself is shaped by itself.
/// - Without the memory to lay it out, and for a text of more than a
///   megabyte, a text read from right to left is drawn as its
///   characters come, from its left end.
/// - A text of more than a megabyte is not shaped - nor drawn at all in
///   a column (`GERR_NO_MEMORY`).
///
/// BUGS:
/// A mark its font puts above or below the line's rows is cut there,
/// as a fallback font's glyph is - but for a glyph of coverage or
/// colour under `RPTAG_InkOverflow`.
///
/// SEE ALSO:
/// `TextLength`, `TextOffsetToX`, `OpenFont`, `AddFont`,
/// `RPTAG_TextStyle`
///
/// EXAMPLES:
/// ```zig
/// gb.Move(rp, 10, 30);
/// gb.Text(rp, "Hello", 5);
/// ```
pub fn Text(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) void {
    const held = rastport.hold(gb, rp);
    defer rastport.letGo(gb, held);
    rp.last_error = graphics.GERR_OK;
    // Drawing nothing because nobody put a font on the RastPort is a
    // failure to do what was asked, not an answer. Opening a font does not
    // set it - RPTAG_Font does - and silence is what makes that easy to
    // get wrong.
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return;
    };
    if (count == 0) return;
    // A string is drawn in runs and bands of rows; it is handed on to the
    // board once, as the box it was drawn in, not once for each.
    BeginDraw(gb, rp);
    defer EndDraw(gb, rp);

    // In a column: laid out as the line it is turned from, and nothing
    // drawn when it cannot be.
    const way = _text.wayOf(rp);
    if (way.column()) {
        const laid = shaped.layOut(gb, font, string, count, way) orelse {
            rp.last_error = graphics.GERR_NO_MEMORY;
            return;
        };
        defer shaped.free(gb, laid);
        shaped.spaceOut(gb.unicode_base, laid.placed, string[0..count], _text.spacingOf(rp), way);
        const moved = drawColumn(gb, rp, font, laid.placed, way, rp.cp_x, rp.cp_y);
        if (way.fractional) {
            // Set from 64ths (since 0.67): the point exactly at the end.
            const exact = shaped.measure(font, rp.text_style, laid.placed).exact;
            const along: i64 = if (way.rtl) -@as(i64, exact) else exact;
            moveExactly(&rp.cp_y, &rp.text_fraction, if (way.orientation.upward()) -along else along);
            return;
        }
        rp.cp_y += if (way.orientation.upward()) -moved else moved;
        return;
    }

    const style = rp.text_style & softStyles(font);
    const image = font.image;
    const top = rp.cp_y - @as(i32, image.baseline);
    // Read from right to left, the point is the text's right end. Set
    // from 64ths, it is past the cursor by the RastPort's fraction, and
    // the glyphs land where their places from there round to (0.67).
    const rtl = _text.rightToLeft(rp);
    const point = rp.cp_x + way.lead();
    var start_x = point;
    var pen_x = start_x;
    // How far the point moves, in 64ths, where the text is set from them.
    var exact: ?i64 = null;

    var done: u32 = 0;
    // A font that shapes its text, a text with spacing or one read from
    // right to left: the glyphs its hook places, in runs of one font as
    // the characters below.
    const spacing = _text.spacingOf(rp);
    if (shaped.wanted(font) or spacing.any() or rtl) {
        if (shaped.layOut(gb, font, string, count, way)) |line| {
            defer shaped.free(gb, line);
            shaped.spaceOut(gb.unicode_base, line.placed, string[0..count], spacing, way);
            if (way.fractional) exact = shaped.measure(font, rp.text_style, line.placed).exact;
            if (rtl) {
                var wide: i32 = 0;
                var each: usize = 0;
                while (each < line.placed.len) {
                    const run = takePlaced(font, rp.text_style, line.placed[each..]);
                    wide += run.room.width;
                    each += run.count;
                }
                start_x = point - wide;
                pen_x = start_x;
            }
            var at: usize = 0;
            while (at < line.placed.len) {
                const run = takePlaced(font, rp.text_style, line.placed[at..]);
                const area = graphics.Rect{
                    .min_x = pen_x + run.room.min_x,
                    .min_y = top,
                    .max_x = pen_x + run.room.max_x,
                    .max_y = top + @as(i32, image.height),
                };
                const glyphs = line.placed[at..][0..run.count];
                if (run.look.font.image.kind == .mono1) {
                    stencilPlaced(gb, rp, glyphs, run, area);
                } else {
                    composePlaced(gb, rp, glyphs, run, area);
                }
                pen_x += run.room.width;
                at += run.count;
            }
            done = count;
        }
    }
    if (rtl and done < count) {
        // No memory to lay it out: its characters as they come, from its
        // left end.
        var wide: i32 = 0;
        var each: u32 = 0;
        while (each < count) {
            const run = takeRun(gb, font, rp.text_style, string + each, count - each);
            wide += run.room.width;
            each += run.count;
        }
        start_x = point - wide;
        pen_x = start_x;
    }
    while (done < count) {
        const run = takeRun(gb, font, rp.text_style, string + done, count - done);
        const area = graphics.Rect{
            .min_x = pen_x + run.room.min_x,
            .min_y = top,
            .max_x = pen_x + run.room.max_x,
            .max_y = top + @as(i32, image.height),
        };
        // Each run is of one font, drawn the way that font's pixels are.
        if (run.look.font.image.kind == .mono1) {
            stencilRun(gb, rp, string + done, run, area);
        } else {
            composeRun(gb, rp, string + done, run, area);
        }
        pen_x += run.room.width;
        done += run.count;
    }

    if (style & graphics.FSF_UNDERLINED != 0) {
        const y = top + @as(i32, image.height) - 1;
        var bound = graphics.Rect{};
        var any = false;
        drawing.fillSpan(rp, start_x, pen_x, y, &bound, &any);
        if (any) drawing.handOn(gb, rp, .{ .min_x = start_x, .min_y = y, .max_x = pen_x, .max_y = y + 1 });
    }

    // The point ends after the last letter, so one Text follows another:
    // read from right to left, at the text's left end. Set from 64ths,
    // exactly there: the cursor on the whole pixel at or before it, the
    // rest its fraction.
    if (way.fractional) {
        const moved: i64 = exact orelse @as(i64, pen_x - start_x) * 64;
        moveExactly(&rp.cp_x, &rp.text_fraction, if (rtl) -moved else moved);
        return;
    }
    rp.cp_x = if (rtl) start_x else pen_x;
}

/// A cursor and the 64ths its point stands past it (`RPTAG_TextFraction`)
/// moved on by `by` 64ths: the cursor to the whole pixel at or before the
/// point, the rest the fraction.
fn moveExactly(cursor: *i32, fraction: *i32, by: i64) void {
    const at = @as(i64, cursor.*) * 64 + fraction.* + by;
    cursor.* = @intCast(@divFloor(at, 64));
    fraction.* = @intCast(@mod(at, 64));
}

/// A laid-out text drawn in a column (`RPTAG_TextOrientation`), from
/// the point at `x`, `y`: each glyph a pixel at a time onto each piece of
/// the surface the clip leaves - turned a quarter with the line, or
/// standing upright -, the paper under the line's rows first under
/// `DRMD_JAM2`. What falls outside the line's rows turned - a fallback's
/// glyph taller than the line, or wider for one upright - is left out.
/// Answers how far along the column the point moves: down it, or up for
/// a column read up; less than 0 the other way.
fn drawColumn(gb: *GraphicsBase, rp: *RastPort, font: *const TextFont, placed: []const Placed, way: shaped.Way, x: i32, y: i32) i32 {
    const style = rp.text_style;
    const m = shaped.measure(font, style, placed);
    // Read from right to left, the text lies behind the point; set from
    // 64ths, the point is past the cursor by its fraction (0.67).
    const from: i32 = (if (way.rtl) -m.width else 0) + way.lead();
    const turn = Turn{ .x = x, .y = y, .up = way.orientation.upward(), .shift = way.baselineOf(font) };
    // The line's rows turned, along the whole text and its ink: what
    // `TextExtent` answers, and nothing is drawn outside it.
    const area = turn.box(way.across(font), from + m.min_x, from + m.max_x);
    const jam2 = rp.draw_mode & graphics.DRMD_JAM2 != 0;
    var it = drawing.visible(rp, area);
    var bound = graphics.Rect{};
    var any = false;
    while (it.next()) |piece| {
        const r = piece.rect;
        if (jam2) {
            const ground = blits.Stencil.of(rp, piece.surface).clear.?;
            var row: i32 = r.min_y;
            while (row < r.max_y) : (row += 1) ground.run(drawing.address(piece, r.min_x, row), ground.bytes, @intCast(r.width()));
        }
        var look = _text.lookOf(font, font, style);
        var pen = from;
        for (placed) |*entry| {
            if (entry.font != look.font) look = _text.lookOf(font, entry.font, style);
            if (entry.glyph) |glyph| turn.drawGlyph(rp, piece, look, entry, glyph, pen);
            pen += shaped.stepOf(entry, look);
        }
        drawing.grow(&bound, r.min_y, &any);
        drawing.grow(&bound, r.max_y - 1, &any);
    }
    if (any) drawing.handOn(gb, rp, drawing.written(area, bound));
    return if (way.rtl) -m.width else m.width;
}

/// How the line a column is turned from lies on the RastPort: a pixel
/// `a` columns along the line from the point and `b` rows below its
/// baseline is drawn `b` columns left of the turned baseline and `a`
/// rows down - or, turned the other way for a column read up, `b`
/// columns right of it and `a` rows up.
const Turn = struct {
    /// The point.
    x: i32,
    y: i32,
    /// The line turned counter-clockwise.
    up: bool,
    /// How far right of the point the turned baseline lies, left of it
    /// for a column read up.
    shift: i32,

    /// The pixel of the RastPort the line's pixel `a`, `b` is.
    fn at(turn: Turn, a: i32, b: i32) graphics.Point {
        if (turn.up) return .{ .x = turn.x - turn.shift + b, .y = turn.y - a - 1 };
        return .{ .x = turn.x + turn.shift - b - 1, .y = turn.y + a };
    }

    /// The RastPort's box the line's columns `a0` to `a1` take, between
    /// the columns `across` of the column.
    fn box(turn: Turn, across: shaped.Span, a0: i32, a1: i32) graphics.Rect {
        if (turn.up) return .{ .min_x = turn.x + across.min, .min_y = turn.y - a1, .max_x = turn.x + across.max, .max_y = turn.y - a0 };
        return .{ .min_x = turn.x + across.min, .min_y = turn.y + a0, .max_x = turn.x + across.max, .max_y = turn.y + a1 };
    }

    /// Where an upright glyph's origin is, on the RastPort.
    fn origin(turn: Turn, entry: *const Placed, pen: i32) graphics.Point {
        return .{ .x = turn.x + entry.y, .y = turn.y + pen + entry.x };
    }

    /// One glyph onto one piece, its pen at `pen` along the line: turned
    /// with the line, the rows of it outside the line's left out; or
    /// upright. Bold and italic in the glyph's own frame.
    fn drawGlyph(turn: Turn, rp: *RastPort, piece: Piece, look: Look, entry: *const Placed, glyph: *const Glyph, pen: i32) void {
        if (glyph.width == 0) return;
        const pixels = _text.pixelsOf(look.font, glyph);
        const r = piece.rect;
        const wide: i32 = @as(i32, glyph.width) + look.smear;
        const height: i32 = look.line.image.height;
        const base: i32 = look.line.image.baseline;
        const o = turn.origin(entry, pen);
        var row: u32 = 0;
        while (row < glyph.rows) : (row += 1) {
            const source = pixels + row * glyph.pitch;
            var col: i32 = 0;
            if (entry.upright) {
                // Rows from the glyph's own line's top: its font's.
                const line = @as(i32, glyph.top) + @as(i32, @intCast(row));
                const py = o.y - @as(i32, look.font.image.baseline) + line;
                if (py < r.min_y or py >= r.max_y) continue;
                const left = o.x + glyph.left + _text.slantOf(look.font, look.style, line);
                col = @max(0, r.min_x - left);
                const end = @min(wide, r.max_x - left);
                while (col < end) : (col += 1) ink(rp, piece, look, source, glyph.width, col, left + col, py);
                continue;
            }
            // Rows from the line's top, raised as the hook said.
            const line = look.drop - entry.y + @as(i32, glyph.top) + @as(i32, @intCast(row));
            if (line < 0 or line >= height) continue;
            const left = pen + entry.x + glyph.left + _text.slantOf(look.line, look.style, line);
            while (col < wide) : (col += 1) {
                const p = turn.at(left + col, line - base);
                if (p.x < r.min_x or p.x >= r.max_x or p.y < r.min_y or p.y >= r.max_y) continue;
                ink(rp, piece, look, source, glyph.width, col, p.x, p.y);
            }
        }
    }
};

/// The pixel `col` of a glyph's row `source`, bold drawn over it, laid
/// at `x`, `y` as its font's pixels are laid.
fn ink(rp: *RastPort, piece: Piece, look: Look, source: [*]const u8, width: u16, col: i32, x: i32, y: i32) void {
    const image = look.font.image;
    switch (image.kind) {
        .mono1 => {
            if (!bitAt(source, width, col) and (look.smear == 0 or !bitAt(source, width, col - look.smear))) return;
            if (rp.draw_mode & graphics.DRMD_INVERSVID != 0 and rp.draw_mode & graphics.DRMD_COMPLEMENT == 0) drawing.plotBack(rp, piece, x, y) else drawing.plot(rp, piece, x, y);
        },
        .rgba32 => {
            var colour = colourAt(source, width, col);
            if (look.smear != 0) {
                const behind = colourAt(source, width, col - look.smear);
                if (behind >> 24 > colour >> 24) colour = behind;
            }
            layPixel(rp, piece, x, y, colour);
        },
        else => {
            var value = sample(image.kind, source, width, col);
            if (look.smear != 0) {
                const behind = sample(image.kind, source, width, col - look.smear);
                value = if (image.kind == .alpha4) @max(value, behind) else if (value == 0) behind else value;
            }
            if (value != 0) inkPixel(rp, piece, image, x, y, value);
        },
    }
}

/// Whether the bit at `col` of a row of one-bit pixels is set; not
/// outside the row.
fn bitAt(source: [*]const u8, width: u16, col: i32) bool {
    if (col < 0 or col >= width) return false;
    const at: u32 = @intCast(col);
    return source[at / 8] >> @intCast(7 - at % 8) & 1 != 0;
}

/// As many characters as are drawn in one go, and the room they take.
const Run = struct {
    /// Their bytes - or, of a text its font shaped, their glyphs.
    count: u32,
    room: Measure,
    /// Whose glyphs they all are, and how those are put on the line.
    look: Look,
    /// The rows their ink takes, counted from the line's top: the
    /// line's own, and those a glyph has above or below them - a mark
    /// its font puts there, a fallback's glyph taller than the line.
    rows: Rows,
};

/// Rows from the line's top: from `min` to one before `max`.
const Rows = struct {
    min: i32,
    max: i32,

    /// The line's own rows.
    fn of(look: Look) Rows {
        return .{ .min = 0, .max = look.line.image.height };
    }

    /// `rows` grown by a glyph's, its top `drop` rows below the line's.
    fn grow(rows: Rows, glyph: *const Glyph, drop: i32) Rows {
        if (glyph.width == 0 or glyph.rows == 0) return rows;
        const first = drop + @as(i32, glyph.top);
        return .{ .min = @min(rows.min, first), .max = @max(rows.max, first + @as(i32, glyph.rows)) };
    }
};

/// The characters from `string` that fit one strip and are drawn from
/// one font, at least one.
///
/// A run ends where the next character would take the room past
/// `strip_bytes * 8` columns, so a long line is drawn in pieces rather
/// than refused, and where the next character's glyph is of another font
/// than the first one's - the font of the text or one of its fallbacks.
/// A join between two pieces costs only that the ink of two characters
/// either side of it is not ORed together, which only kerning and
/// italics can make overlap.
///
/// INPUTS:
/// - `gb` - the library.
/// - `line` - the font the text is in.
/// - `style` - the RastPort's style.
/// - `string` - the text, UTF-8.
/// - `left` - its length in bytes, not 0.
fn takeRun(gb: *GraphicsBase, line: *const TextFont, style: graphics.FontStyle, string: [*]const u8, left: u32) Run {
    const bytes = string[0..left];
    var look = _text.lookOf(line, line, style);
    var room = Measure{};
    var rows = Rows.of(look);
    var count: usize = 0;
    while (count < bytes.len) {
        var after = count;
        const found = glyphOf(gb, line, _text.nextChar(gb, line, bytes, &after));
        if (found.font != look.font) {
            if (count != 0) break;
            look = _text.lookOf(line, found.font, style);
        }
        const next = _text.grow(room, found.glyph, look.extra, look.smear, look.lean);
        if (count != 0 and next.max_x - next.min_x > strip_bytes * 8) break;
        room = next;
        rows = rows.grow(found.glyph, look.drop);
        count = after;
    }
    return .{ .count = @intCast(count), .room = room, .look = look, .rows = rows };
}

/// The placed glyphs from the first of `placed` on that fit one strip
/// and are of one font, at least one: `takeRun` for a text its font
/// shaped. A run of one font ends between two clusters, so a mark is
/// drawn in one piece with its letter, and the paper of one never lies
/// over the other.
///
/// INPUTS:
/// - `line` - the font the text is in.
/// - `style` - the RastPort's style.
/// - `placed` - the glyphs left to draw, not none.
fn takePlaced(line: *const TextFont, style: graphics.FontStyle, placed: []const Placed) Run {
    const look = _text.lookOf(line, placed[0].font, style);
    var room = Measure{};
    var rows = Rows.of(look);
    var count: usize = 0;
    while (count < placed.len) : (count += 1) {
        const entry = &placed[count];
        const next = shaped.grow(room, entry, look);
        if (count != 0) {
            if (entry.font != look.font) break;
            if (entry.cluster != placed[count - 1].cluster and next.max_x - next.min_x > strip_bytes * 8) break;
        }
        room = next;
        if (entry.glyph) |glyph| rows = rows.grow(glyph, look.drop - entry.y);
    }
    return .{ .count = @intCast(count), .room = room, .look = look, .rows = rows };
}

/// `look` for one placed glyph: the glyph raised by its rows.
fn raised(look: Look, entry: *const Placed) Look {
    var up = look;
    up.drop -= entry.y;
    return up;
}

/// `stencilRun` for a run of placed glyphs.
fn stencilPlaced(gb: *GraphicsBase, rp: *RastPort, placed: []const Placed, run: Run, area: graphics.Rect) void {
    const graphics_lib = gb.iface();
    const look = run.look;
    const height: i32 = look.line.image.height;
    var band: i32 = 0;
    while (band < height) : (band += strip_rows) {
        const band_rows = @min(strip_rows, height - band);
        var strip: [strip_rows][strip_bytes]u8 = @splat(@splat(0));
        var at: i32 = -run.room.min_x;
        for (placed) |*entry| {
            if (entry.glyph) |glyph| placeGlyph(&strip, raised(look, entry), glyph, at + entry.x, band, band_rows);
            at += shaped.stepOf(entry, look);
        }
        const piece = graphics.Rect{
            .min_x = area.min_x,
            .min_y = area.min_y + band,
            .max_x = area.max_x,
            .max_y = area.min_y + band + band_rows,
        };
        graphics_lib.BltTemplate(@ptrCast(rp), @ptrCast(&strip), strip_bytes, 0, 0, &piece);
    }
}

/// `composeRun` for a run of placed glyphs.
fn composePlaced(gb: *GraphicsBase, rp: *RastPort, placed: []const Placed, run: Run, area: graphics.Rect) void {
    const look = run.look;
    const top = area.min_y;
    const jam2 = rp.draw_mode & graphics.DRMD_JAM2 != 0;
    const inked = inkedArea(rp, run, area);
    var it = drawing.visible(rp, inked);
    var bound = graphics.Rect{};
    var any = false;
    while (it.next()) |piece| {
        const r = piece.rect;
        if (jam2) layPaper(rp, piece, area);
        var at: i32 = area.min_x - run.room.min_x;
        for (placed) |*entry| {
            if (entry.glyph) |glyph| composeGlyph(rp, piece, raised(look, entry), glyph, at + entry.x, top);
            at += shaped.stepOf(entry, look);
        }
        drawing.grow(&bound, r.min_y, &any);
        drawing.grow(&bound, r.max_y - 1, &any);
    }
    if (any) drawing.handOn(gb, rp, drawing.written(inked, bound));
}

/// The box a run of coverage or colour glyphs is drawn in: `area`, the
/// line's rows across the run - grown up and down to the rows of its
/// ink where `RPTAG_InkOverflow` is set.
fn inkedArea(rp: *const RastPort, run: Run, area: graphics.Rect) graphics.Rect {
    if (!rp.ink_overflow) return area;
    return .{
        .min_x = area.min_x,
        .min_y = area.min_y + run.rows.min,
        .max_x = area.max_x,
        .max_y = area.min_y + run.rows.max,
    };
}

/// The paper under `DRMD_JAM2` laid on the rows of `piece` that are the
/// line's, `area`'s: ink above or below the line lies on what is there.
fn layPaper(rp: *RastPort, piece: Piece, area: graphics.Rect) void {
    const r = piece.rect;
    // The ground under the letters: what a clear bit puts down.
    const ground = blits.Stencil.of(rp, piece.surface).clear.?;
    var y: i32 = @max(r.min_y, area.min_y);
    const end = @min(r.max_y, area.max_y);
    while (y < end) : (y += 1) ground.run(drawing.address(piece, r.min_x, y), ground.bytes, @intCast(r.width()));
}

/// A run of one-bit glyphs: assembled into a strip a band of rows at a
/// time, and each band stencilled with `BltTemplate`, which a board's
/// engine can take.
fn stencilRun(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, run: Run, area: graphics.Rect) void {
    const graphics_lib = gb.iface();
    const look = run.look;
    // The line's rows, not the glyphs' font's: what a fallback's glyph
    // has outside them is never put into the strip.
    const height: i32 = look.line.image.height;
    var band: i32 = 0;
    while (band < height) : (band += strip_rows) {
        const band_rows = @min(strip_rows, height - band);
        var strip: [strip_rows][strip_bytes]u8 = @splat(@splat(0));
        // Where the point is in the strip: the strip starts at the room's
        // left, which a kern back can put before the point.
        var at: i32 = -run.room.min_x;
        const bytes = string[0..run.count];
        var i: usize = 0;
        while (i < bytes.len) {
            const found = glyphOf(gb, look.line, _text.nextChar(gb, look.line, bytes, &i));
            const glyph = found.glyph;
            // A glyph that could not be made when the run was taken and
            // can be now is another font's than the run's: its pixels
            // are not the run's kind, and it is left out this once.
            if (found.font == look.font) placeGlyph(&strip, look, glyph, at, band, band_rows);
            at += glyph.advance + look.extra;
        }
        const piece = graphics.Rect{
            .min_x = area.min_x,
            .min_y = area.min_y + band,
            .max_x = area.max_x,
            .max_y = area.min_y + band + band_rows,
        };
        graphics_lib.BltTemplate(@ptrCast(rp), @ptrCast(&strip), strip_bytes, 0, 0, &piece);
    }
}

/// The rows of `glyph` that fall in the band from `band`, ORed into the
/// strip with the point at column `at`. An OR, so a lean or a kern that
/// reaches into the next cell joins what is there instead of erasing it.
/// A row is counted from the line's top, `look.drop` below the glyph's
/// own, so one above or below the line falls in no band.
fn placeGlyph(strip: *[strip_rows][strip_bytes]u8, look: Look, glyph: *const Glyph, at: i32, band: i32, band_rows: i32) void {
    if (glyph.width == 0) return;
    const pixels = _text.pixelsOf(look.font, glyph);
    var row: u32 = 0;
    while (row < glyph.rows) : (row += 1) {
        const line = look.drop + @as(i32, glyph.top) + @as(i32, @intCast(row));
        if (line < band or line >= band + band_rows) continue;
        const col = at + glyph.left + _text.slantOf(look.line, look.style, line);
        const source = pixels + row * glyph.pitch;
        const dest = &strip[@intCast(line - band)];
        orBits(dest, source, glyph.width, col);
        // Bold is the glyph over itself, moved right.
        if (look.smear != 0) orBits(dest, source, glyph.width, col + look.smear);
    }
}

/// `width` bits from `source` ORed into `dest` from bit `col` on. Bits
/// that would land outside it are left out.
fn orBits(dest: *[strip_bytes]u8, source: [*]const u8, width: u32, col: i32) void {
    if (col < 0) {
        var bit: u32 = 0;
        while (bit < width) : (bit += 1) {
            const x = col + @as(i32, @intCast(bit));
            if (x < 0 or x >= strip_bytes * 8) continue;
            if (source[bit / 8] >> @intCast(7 - bit % 8) & 1 == 0) continue;
            dest[@intCast(@divTrunc(x, 8))] |= @as(u8, 0x80) >> @intCast(@mod(x, 8));
        }
        return;
    }
    const shift: u3 = @intCast(@mod(col, 8));
    var to: usize = @intCast(@divTrunc(col, 8));
    const bytes = (width + 7) / 8;
    var from: u32 = 0;
    while (from < bytes and to < strip_bytes) : ({
        from += 1;
        to += 1;
    }) {
        var byte = source[from];
        // The last byte's bits past the width are not the glyph's.
        if (from == bytes - 1 and width % 8 != 0) byte &= @as(u8, 0xFF) << @intCast(8 - width % 8);
        dest[to] |= byte >> shift;
        if (shift != 0 and to + 1 < strip_bytes) dest[to + 1] |= byte << @intCast(@as(u4, 8) - shift);
    }
}

/// A run of coverage or colour glyphs, composed pixel by pixel onto each
/// piece of the surface the clip leaves: the paper first under JAM2,
/// then each glyph over it.
fn composeRun(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, run: Run, area: graphics.Rect) void {
    const look = run.look;
    const top = area.min_y;
    const jam2 = rp.draw_mode & graphics.DRMD_JAM2 != 0;
    const inked = inkedArea(rp, run, area);
    var it = drawing.visible(rp, inked);
    var bound = graphics.Rect{};
    var any = false;
    while (it.next()) |piece| {
        const r = piece.rect;
        if (jam2) layPaper(rp, piece, area);
        var at: i32 = area.min_x - run.room.min_x;
        const bytes = string[0..run.count];
        var i: usize = 0;
        while (i < bytes.len) {
            const found = glyphOf(gb, look.line, _text.nextChar(gb, look.line, bytes, &i));
            const glyph = found.glyph;
            // As in `stencilRun`: only the run's own font's glyphs.
            if (found.font == look.font) composeGlyph(rp, piece, look, glyph, at, top);
            at += glyph.advance + look.extra;
        }
        drawing.grow(&bound, r.min_y, &any);
        drawing.grow(&bound, r.max_y - 1, &any);
    }
    if (any) drawing.handOn(gb, rp, drawing.written(inked, bound));
}

/// One glyph of coverage or colour onto one piece, with the point at `at`
/// and the line's top at `top`: each of its rows the piece has, those
/// above or below the line's included.
fn composeGlyph(rp: *RastPort, piece: Piece, look: Look, glyph: *const Glyph, at: i32, top: i32) void {
    if (glyph.width == 0) return;
    const image = look.font.image;
    const pixels = _text.pixelsOf(look.font, glyph);
    const r = piece.rect;
    const wide: i32 = @as(i32, glyph.width) + look.smear;
    var row: u32 = 0;
    while (row < glyph.rows) : (row += 1) {
        const line = look.drop + @as(i32, glyph.top) + @as(i32, @intCast(row));
        const y = top + line;
        if (y < r.min_y or y >= r.max_y) continue;
        const left = at + glyph.left + _text.slantOf(look.line, look.style, line);
        const source = pixels + row * glyph.pitch;
        var col: i32 = @max(0, r.min_x - left);
        const end = @min(wide, r.max_x - left);
        while (col < end) : (col += 1) {
            if (image.kind == .rgba32) {
                var colour = colourAt(source, glyph.width, col);
                // Bold is the glyph over itself, moved right: where the
                // two meet, the one that covers more of the pixel.
                if (look.smear != 0) {
                    const behind = colourAt(source, glyph.width, col - look.smear);
                    if (behind >> 24 > colour >> 24) colour = behind;
                }
                layPixel(rp, piece, left + col, y, colour);
                continue;
            }
            var value = sample(image.kind, source, glyph.width, col);
            // Bold is the glyph over itself, moved right: the stronger of
            // the two where they meet.
            if (look.smear != 0) {
                const behind = sample(image.kind, source, glyph.width, col - look.smear);
                value = if (image.kind == .alpha4) @max(value, behind) else if (value == 0) behind else value;
            }
            if (value != 0) inkPixel(rp, piece, image, left + col, y, value);
        }
    }
}

/// The pixel at `col` of a row of 32-bit colour, as a pen: its colour
/// with its coverage as the alpha, transparent outside the row.
fn colourAt(source: [*]const u8, width: u16, col: i32) graphics.Pen {
    if (col < 0 or col >= width) return 0;
    const pixel = source + @as(u32, @intCast(col)) * 4;
    return graphics.penARGB(pixel[3], pixel[0], pixel[1], pixel[2]);
}

/// The pixel at `col` of a glyph's row of coverage or palette entries, 0
/// outside it.
fn sample(kind: fontimage.Kind, source: [*]const u8, width: u16, col: i32) u8 {
    if (col < 0 or col >= width) return 0;
    const at: u32 = @intCast(col);
    if (kind == .alpha4) {
        const byte = source[at / 2];
        return if (at % 2 == 0) byte >> 4 else byte & 0x0F;
    }
    return source[at];
}

/// One pixel of a glyph that is not ink alone: a coverage of 1 to 15, or
/// a palette entry other than 0.
fn inkPixel(rp: *RastPort, piece: Piece, image: *const fontimage.FontImage, x: i32, y: i32, value: u8) void {
    const pen = if (rp.draw_mode & graphics.DRMD_INVERSVID != 0) rp.bg_pen else rp.fg_pen;
    const colour: graphics.Pen = if (image.kind == .alpha4)
        withAlpha(pen, (pen >> 24) * value / 15)
    else blk: {
        const entry = fontimage.paletteOf(image)[value];
        if (value == image.pen_index) break :blk withAlpha(pen, (pen >> 24) * (entry >> 24) / 255);
        break :blk entry;
    };
    layPixel(rp, piece, x, y, colour);
}

/// One pixel of a glyph in `colour`, laid over what is there by the
/// colour's alpha, or under `DRMD_COMPLEMENT` inverting it.
fn layPixel(rp: *RastPort, piece: Piece, x: i32, y: i32, colour: graphics.Pen) void {
    // Inverting has no amount: a pixel half covered or more is the
    // letter, and is inverted.
    if (rp.draw_mode & graphics.DRMD_COMPLEMENT != 0) {
        if (colour >> 24 >= 0x80) drawing.plot(rp, piece, x, y);
        return;
    }
    drawing.plotOver(piece, x, y, colour);
}

/// `pen` with its alpha replaced.
fn withAlpha(pen: graphics.Pen, alpha: u32) graphics.Pen {
    return (pen & 0x00FF_FFFF) | (alpha << 24);
}

/// How wide one strip is, in bytes: a whole line of this machine's
/// display, 1024 pixels, in one go.
const strip_bytes = 128;

/// How many rows one strip holds. A taller font is drawn in bands of
/// this many.
const strip_rows = 16;
