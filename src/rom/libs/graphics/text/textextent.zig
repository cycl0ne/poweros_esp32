// SPDX-License-Identifier: MPL-2.0
//! TextExtent: how much room some text would take.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const RastPort = _text.RastPort;
const _text = @import("_text.zig");

/// How much room some text would take.
///
/// SYNOPSIS:
/// ```zig
/// fn TextExtent(_: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent) void
/// ```
///
/// SINCE: 0.14, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
/// when wanted since 0.41, text a font shapes since 0.42, letter and
/// word spacing since 0.58 (counted as `Text` puts it), text read from
/// right to left since 0.61, text in a column since 0.65, text set from
/// advances in 64ths since 0.67. LVO -168.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, text direction and text
///   orientation decide the answer.
/// - `string` - the text, UTF-8, as `Text` takes it.
/// - `count` - its length in bytes.
/// - `out` - where the answer goes. All zeroes with no font set, and the
///   error is then `GERR_NO_FONT`; all zeroes too for a text in a column
///   that could not be laid out, and `GERR_NO_MEMORY`.
///
/// RESULT:
/// Nothing; the answer is in `out`.
///
/// BEHAVIOR:
/// `width` is how far `Text` would move the point - the same number
/// `TextLength` answers - and `extent` is where the ink lands **relative
/// to the current point**: above the line by the font's baseline and below
/// it by what is left, and across from the leftmost to past the rightmost
/// column the text touches: a character that kerns back starts it left of
/// the point, and bold or italic can carry it past `width`. So a caller
/// that wants to clear behind a line of text moves the extent to where
/// the text will go and fills that.
///
/// A character drawn from a fallback font is measured as that glyph
/// across, and not at all up and down: its rows outside the line are not
/// drawn, so the extent is as tall as the RastPort's font whatever the
/// text holds. Where `RPTAG_InkOverflow` is set (since 0.68), `Text`
/// draws the ink a glyph of coverage or colour has above or below the
/// line's rows - a fallback's taller than the line, a mark under or
/// over a letter -, and the extent's `min_y` and `max_y` take those rows
/// in; `height` stays the font's. A glyph the font's hook makes
/// (`TextFont.render`) is made here when this is the first call to want
/// it, as `Text` makes it.
///
/// A text its font shapes (`TextFont.shape`) is laid out as `Text` lays
/// it out and measured as those glyphs, each where the font put it: a
/// mark counts across where it stands on its letter.
///
/// A text read from right to left (`RPTAG_TextDirection`) is laid out
/// as `Text` draws it, and its point is its right end: the extent lies
/// left of the point, from `-width` on, and `width` is how far the
/// point moves to the left.
///
/// A text in a column (`RPTAG_TextOrientation`, since 0.65) is laid out
/// as `Text` sets it there. `width` is how far the point moves along
/// the column - what `TextLength` answers -, `height` the font's height,
/// which is how broad the column is, and `extent` the box `Text` draws
/// in, from the point in the RastPort's own directions: across, the
/// line's rows turned - from half the line left of the middle line to
/// half right for `TEXTORIENT_MIXED` and `TEXTORIENT_UPRIGHT`, the
/// ascent right of the point for `TEXTORIENT_SIDEWAYS` and left of it
/// for `TEXTORIENT_SIDEWAYS_LEFT` -; along, the advances and the ink,
/// below the point or, for a text read up the column, above it. A glyph
/// of a fallback taller than the line, or upright and wider than it, is
/// cut to that box as `Text` cuts it.
///
/// A text set from advances in 64ths (`RPTAG_FractionalText`, since
/// 0.67) is measured as `Text` draws it from where its point stands:
/// `width` the whole pixels from the column its start rounds to to the
/// one its end rounds to, and `extent` from the cursor, past which the
/// point stands by its fraction (`RPTAG_TextFraction`).
///
/// Half-open like every rectangle here, so the height is `max_y - min_y`
/// and there is no `+ 1` anywhere.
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
/// None known.
///
/// SEE ALSO:
/// `TextFit`, `TextLength`, `Text`
///
/// EXAMPLES:
/// ```zig
/// // Clear the ground a line of text is about to go on.
/// var room: sdk.graphics.TextExtent = .{};
/// gb.TextExtent(rp, msg.ptr, msg.len, &room);
/// gb.RectFill(rp, &.{
///     .min_x = x + room.extent.min_x, .min_y = y + room.extent.min_y,
///     .max_x = x + room.extent.max_x, .max_y = y + room.extent.max_y,
/// });
/// gb.Move(rp, x, y);
/// gb.Text(rp, msg.ptr, msg.len);
/// ```
pub fn TextExtent(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent) void {
    rp.last_error = graphics.GERR_OK;
    const font = rp.font orelse {
        out.* = .{};
        rp.last_error = graphics.GERR_NO_FONT;
        return;
    };
    const way = _text.wayOf(rp);
    const rtl = way.rtl;
    const room = _text.measure(gb, font, rp.text_style, string, count, _text.spacingOf(rp), way) orelse {
        out.* = .{};
        rp.last_error = graphics.GERR_NO_MEMORY;
        return;
    };
    if (way.column()) {
        out.* = _text.columnExtent(font, way, room);
        return;
    }
    const height: i32 = font.image.height;
    const base: i32 = font.image.baseline;
    // Read from right to left, the point is the text's right end. Set
    // from 64ths, it lies past the cursor by its fraction.
    const from: i32 = (if (rtl) room.width else 0) - way.lead();
    // The rows the ink takes: the line's, or under `RPTAG_InkOverflow`
    // those of its glyphs above and below them too.
    const rows: [2]i32 = if (rp.ink_overflow) _text.inkRows(gb, font, rp.text_style, string, count, way) orelse .{ 0, height } else .{ 0, height };
    out.* = .{
        .width = room.width,
        .height = height,
        // Where the ink lands from the point: up by the baseline, down by
        // what is left. Half-open, so the height is a subtraction.
        .extent = .{ .min_x = room.min_x - from, .min_y = rows[0] - base, .max_x = room.max_x - from, .max_y = rows[1] - base },
    };
}
