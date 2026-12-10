// SPDX-License-Identifier: MPL-2.0
//! TextLength: how wide some text would be, without drawing it.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const RastPort = rastport.RastPort;
const softStyles = _text.softStyles;

/// How wide some text would be, without drawing it.
///
/// SYNOPSIS:
/// ```zig
/// fn TextLength(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32
/// ```
///
/// SINCE: 0.11, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
/// when wanted since 0.41, text a font shapes since 0.42, letter and
/// word spacing since 0.58 (counted as `Text` puts it), text read from
/// right to left since 0.61, text in a column since 0.65, text set from
/// advances in 64ths since 0.67. LVO -136.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, text direction and text
///   orientation decide the answer.
/// - `string` - the text, UTF-8, as `Text` takes it.
/// - `count` - its length in bytes.
///
/// RESULT:
/// The pixels `Text` would move the point along. The style counts: bold
/// and extended each widen a character. With no font set the answer is 0
/// and the error is `GERR_NO_FONT`; for a text in a column that could
/// not be laid out, 0 and `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// The characters' advances added up, each as its glyph gives it, so a
/// proportional font measures as it draws. A character the font has no
/// glyph for counts as the glyph it is drawn as: a fallback font's, with
/// that font's advance and the line's styles, its base letter's or the
/// default character's. Ink a kern
/// or a lean puts outside that is not counted: `TextExtent` says where
/// the ink goes.
///
/// A glyph the font's hook makes (`TextFont.render`) is made here, the
/// first time a character is measured, as `Text` makes it when it is
/// the first to want it: the text is measured as it will be drawn.
///
/// A text its font shapes (`TextFont.shape`) is laid out as `Text` lays
/// it out, and the answer is the advances of those glyphs: a kerned
/// pair is narrower than its two letters measured apart, a mark adds
/// nothing. So the lengths of a text's pieces do not add up to the
/// length of the text; `TextOffsetToX` says where in it a piece starts.
///
/// A text read from right to left (`RPTAG_TextDirection`) is laid out
/// as `Text` draws it - shaped so, its mirrored characters as their
/// mirror images - and the answer is how far the point moves to the
/// left.
///
/// A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
/// as `Text` sets it there, and the answer is how far the point moves
/// along the column: down it, or up it for a text read from right to
/// left or `TEXTORIENT_SIDEWAYS_LEFT`. An upright glyph counts its
/// advance down the column, and bold and extended widen it across, not
/// along.
///
/// A text set from advances in 64ths (`RPTAG_FractionalText`, since
/// 0.67) is as wide as `Text` draws it from where its point stands: the
/// whole pixels from the column its start rounds to to the one its end
/// rounds to, which with the point's fraction (`RPTAG_TextFraction`) may
/// be one more or less than the same text from a whole pixel.
/// `TextLength64` answers how far the point moves, exactly.
///
/// CONTEXT:
/// - Waits: only for a font that makes glyphs or shapes its text: while
///   another task makes a glyph of the same font, and for a moment while
///   one takes a laid-out text from the font or keeps one with it.
/// - Interrupts: no. It reads the caller's RastPort, which an interrupt does
///   not share, and allocates for a font that shapes its text.
/// - Locks: none needed; no spinlock may be held with a font that makes
///   glyphs or shapes its text.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// Nothing the caller has to free. A glyph made for the measuring is
/// the library's, kept with the font. The glyphs a text is shaped into
/// are allocated and freed within the call; a font on the list keeps a
/// copy of them for the next call with the same text (since 0.55).
///
/// BUGS:
/// A text in a column of more than a megabyte, which is not laid out,
/// is measured as 0 (`GERR_NO_MEMORY`).
///
/// SEE ALSO:
/// `TextExtent`, `TextFit`, `TextOffsetToX`, `Text`
///
/// EXAMPLES:
/// ```zig
/// const w = gb.TextLength(rp, label.ptr, label.len);
/// ```
pub fn TextLength(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32) i32 {
    rp.last_error = graphics.GERR_OK;
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return 0;
    };
    const room = _text.measure(gb, font, rp.text_style, string, count, _text.spacingOf(rp), _text.wayOf(rp)) orelse {
        rp.last_error = graphics.GERR_NO_MEMORY;
        return 0;
    };
    return room.width;
}
