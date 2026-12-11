// SPDX-License-Identifier: MPL-2.0
//! TextXToOffset: which byte of a drawn text a place is nearest to.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const shaped = @import("_shaped.zig");
const RastPort = rastport.RastPort;
const utf8 = sdk.utility.utf8;

/// Which byte of a drawn text the place nearest a column is before.
///
/// SYNOPSIS:
/// ```zig
/// fn TextXToOffset(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8,
///     count: u32, x: i32) u32
/// ```
///
/// SINCE: 0.42, letter and word spacing since 0.58: a cluster's room
/// takes in the spacing after it; a text read from right to left since
/// 0.61, a text in a column since 0.65, a text set from advances in
/// 64ths since 0.67. LVO -356.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, text direction and text
///   orientation decide the answer.
/// - `string` - the whole text as `Text` is given it, UTF-8.
/// - `count` - its length in bytes.
/// - `x` - the column, in pixels from the text's starting point the way
///   it reads: right of its left end, or left of its right end for a
///   text read from right to left (since 0.61); in a column, along it
///   from the point the way the text reads (since 0.65).
///
/// RESULT:
/// The byte a character starts at, or `count` for the place after the
/// text: the one whose place, as `TextOffsetToX` gives it, is nearest
/// `x`. Left of the text the answer is 0, right of it `count`. With no
/// font set the answer is 0 and the error is `GERR_NO_FONT`; for a text
/// in a column that could not be laid out, 0 and `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// The text is laid out as `Text` draws it, and the places between its
/// clusters - a letter with its marks, consonants a virama joins and
/// their vowel sign, pictographs a joiner makes one - are the ones to
/// choose from, with the places an even split puts between clusters
/// that are drawn as one glyph. A column in the left half of what is
/// between two places answers the left one, a column in the right half
/// the right one. A byte inside a cluster is not answered: no place is
/// between a letter and its mark, or inside a conjunct.
///
/// In a font that does not shape its text every character is a cluster
/// of its own, a mark too.
///
/// A text set from advances in 64ths (`RPTAG_FractionalText`, since
/// 0.67) is laid out as `Text` draws it from where its point stands,
/// and `x` is counted from the cursor, as `TextOffsetToX` tells a
/// place: past it the point stands by its fraction
/// (`RPTAG_TextFraction`).
///
/// CONTEXT:
/// - Waits: only for a font that makes glyphs or shapes its text: while
///   another task makes a glyph of the same font, and for a moment while
///   one takes a laid-out text from the font or keeps one with it.
/// - Interrupts: no. It reads the caller's RastPort, which an interrupt
///   does not share, and may allocate.
/// - Locks: none needed; no spinlock may be held with a font that makes
///   glyphs or shapes its text.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing the caller has to free. For a font that shapes its text the
/// laid-out glyphs are allocated and freed within the call; a font on
/// the list keeps a copy of them for the next call with the same text
/// (since 0.55).
///
/// NOTES:
/// - A click in a line of text is turned into a cursor's place with
///   this: the column is the click's, less where the text starts - or,
///   for a text read from right to left, its right end less the click's.
///   In a column (`RPTAG_TextOrientation`) it is the click's row less
///   the point's for a column read down, the point's less the click's
///   for one read up.
/// - Without memory for the glyphs the answer is the one of a font that
///   does not shape.
///
/// BUGS:
/// The places inside a ligature are an even split of its width, not the
/// ones its font may name.
///
/// SEE ALSO:
/// `TextOffsetToX`, `TextFit`, `Text`
///
/// EXAMPLES:
/// ```zig
/// // The cursor goes where the line drawn at `left` was clicked.
/// cursor = gb.TextXToOffset(rp, line.ptr, line.len, mouse_x - left);
/// ```
pub fn TextXToOffset(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, x: i32) u32 {
    rp.last_error = graphics.GERR_OK;
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return 0;
    };
    const bytes = string[0..count];
    const spacing = _text.spacingOf(rp);
    const way = _text.wayOf(rp);
    if (shaped.wanted(font) or spacing.any() or way.rtl or way.column()) {
        if (shaped.layOut(gb, font, string, count, way)) |line| {
            defer shaped.free(gb, line);
            shaped.spaceOut(gb.unicode_base, line.placed, bytes, spacing, way);
            // Counted in the order the text is read.
            if (way.rtl) shaped.reverseClusters(line.placed);
            return shaped.offsetAt(gb, font, rp.text_style, line.placed, bytes, x - way.leadRead());
        }
        if (way.column() and count != 0) {
            rp.last_error = graphics.GERR_NO_MEMORY;
            return 0;
        }
    }
    // Each character by itself: the first whose middle is right of the
    // column.
    var look = _text.lookOf(font, font, rp.text_style);
    var pen: i32 = way.leadRead();
    var at: usize = 0;
    while (at < bytes.len) {
        const here = at;
        const found = _text.glyphOf(gb, font, _text.nextChar(gb, font, bytes, &at));
        if (found.font != look.font) look = _text.lookOf(font, found.font, rp.text_style);
        const step = found.glyph.advance + look.extra;
        if (2 * x < 2 * pen + step) return @intCast(here);
        pen += step;
    }
    return count;
}
