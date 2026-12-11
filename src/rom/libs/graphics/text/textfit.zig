// SPDX-License-Identifier: MPL-2.0
//! TextFit: how much of a text fits in the room given.

const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const TagItem = sdk.utility.TagItem;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
const _text = @import("_text.zig");
const shaped = @import("_shaped.zig");
const RastPort = rastport.RastPort;
const utf8 = sdk.utility.utf8;

/// How much of a text fits in the room given.
///
/// SYNOPSIS:
/// ```zig
/// fn TextFit(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent, constraining: ?*const graphics.TextExtent, direction: i32, width: i32, height: i32) u32
/// ```
///
/// SINCE: 0.14, UTF-8 since 0.38, fallback fonts since 0.40, glyphs made
/// when wanted since 0.41, text a font shapes since 0.42, letter and
/// word spacing since 0.58 (a piece's own, from its start, as `Text`
/// would put it), text read from right to left since 0.61, text in a
/// column since 0.65, text set from advances in 64ths since 0.67.
/// LVO -172.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font, text style, text direction and text
///   orientation decide the answer.
/// - `string` - the text, UTF-8, as `Text` takes it; with
///   `TEXT_BACKWARD`, its **last** byte.
/// - `count` - its length in bytes.
/// - `out` - the room the part that fits takes, as `TextExtent` gives
///   it.
/// - `constraining` - a box to fit inside, or null.
/// - `direction` - `TEXT_FORWARD`, or `TEXT_BACKWARD`, which is how a line
///   is trimmed from its end.
/// - `width` - above 0, overrides the box's width: in a column, the
///   room along it.
/// - `height` - above 0, overrides the box's height: in a column, the
///   room across it.
///
/// RESULT:
/// How many bytes fit - whole characters, never part of one - and `out`
/// filled for those. 0 when the font is
/// taller than the room - a character cut off across the middle is not a
/// character that fits - and 0 with no font set, where the error is
/// `GERR_NO_FONT`; 0 too for a text in a column that could not be laid
/// out, and `GERR_NO_MEMORY`.
///
/// BEHAVIOR:
/// The text is walked a character at a time, from its start forward or
/// from its end back (a byte that is no UTF-8 a character of its own, as
/// `Text` draws it), and a character fits while everything up to it -
/// ink and paper, as `TextExtent` measures it - is no wider than the
/// room. Backward, what fits is the tail of the string, and `out` is the
/// extent of that tail. A character drawn from a fallback font takes the
/// room of that glyph. A glyph the font's hook makes (`TextFont.render`)
/// is made here when this is the first call to want it, as `Text` makes
/// it.
///
/// Of a text its font shapes (`TextFont.shape`) what fits is whole
/// clusters - a letter is not parted from its marks, a conjunct not
/// cut at its virama, a flag not between its two characters - and it
/// is the piece that fits **shaped by itself**, as a `Text` of just those
/// bytes draws it: a letter that is narrower before its neighbour in
/// the whole text counts at the width it has as the piece's last. The
/// text is laid out a part at a time, from the end the piece is taken
/// from, so a long text of which little fits costs little.
///
/// A text read from right to left (`RPTAG_TextDirection`) is fitted as
/// `Text` lays it out, in any font, from its start the way it reads -
/// its first character the rightmost -, and `out` is that piece's extent
/// as `TextExtent` gives it, from the piece's right end.
///
/// A text in a column (`RPTAG_TextOrientation`, since 0.65) is fitted
/// as `Text` sets it there, in any font: the room's width is along the
/// column and its height across, which the font's height - the
/// column's breadth - must fit in; what fits is whole clusters the way
/// the text reads, and `out` is the piece's extent as `TextExtent`
/// gives it for a column.
///
/// A text set from advances in 64ths (`RPTAG_FractionalText`, since
/// 0.67) is fitted as `Text` draws it from where its point stands -
/// the cursor and its fraction (`RPTAG_TextFraction`) -, and `out` is
/// the piece's extent as `TextExtent` gives it, from the cursor.
///
/// Under `RPTAG_InkOverflow` (since 0.68) `out`'s `min_y` and `max_y`
/// take in the rows the piece's ink of coverage or colour has above and
/// below the line's, as `TextExtent` gives them; what fits is still
/// what the line's height fits in.
///
/// This is what a label does when its box is too small for it: ask how
/// much fits, draw that, and put an ellipsis after it.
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
/// NOTES:
/// What is asked is how much of a text can be drawn in a room. Where
/// in a drawn text a column is - a click turned into a cursor's place -
/// is `TextXToOffset`'s to answer.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `TextExtent`, `TextXToOffset`, `Text`
///
/// EXAMPLES:
/// ```zig
/// var room: graphics.TextExtent = .{};
/// const fits = gb.TextFit(rp, label.ptr, label.len, &room, null, graphics.TEXT_FORWARD, box_width, 0);
/// gb.Text(rp, label.ptr, fits);
/// ```
pub fn TextFit(gb: *GraphicsBase, rp: *RastPort, string: [*]const u8, count: u32, out: *graphics.TextExtent, constraining: ?*const graphics.TextExtent, direction: i32, width: i32, height: i32) u32 {
    const graphics_lib = gb.iface();
    rp.last_error = graphics.GERR_OK;
    out.* = .{};
    const font = rp.font orelse {
        rp.last_error = graphics.GERR_NO_FONT;
        return 0;
    };

    // A box to fit inside, then either measurement given outright. Given
    // outright wins, which is what lets a caller reuse a box and narrow it.
    var room_w: i32 = -1;
    var room_h: i32 = -1;
    if (constraining) |box| {
        room_w = box.width;
        room_h = box.height;
    }
    if (width > 0) room_w = width;
    if (height > 0) room_h = height;

    // Too short for one line of it: nothing fits, not even part of a
    // character, because a character cut off across the middle is not a
    // character that fits.
    if (room_h >= 0 and font.image.height > room_h) return 0;

    // How the glyphs of the font the last character was drawn from are
    // put on the line: the RastPort's font until a fallback has one.
    var look = _text.lookOf(font, font, rp.text_style);
    const backward = direction < 0;
    if (count == 0) {
        graphics_lib.TextExtent(@ptrCast(rp), string, 0, out);
        return 0;
    }
    // Backward, the string points at the last byte and the walk goes down
    // from the end.
    const bytes = if (backward) (string - (count - 1))[0..count] else string[0..count];
    // A font that shapes its text, or a text with spacing: the piece
    // that fits is one that fits laid out by itself, as it will be drawn.
    const spacing = _text.spacingOf(rp);
    const way = _text.wayOf(rp);
    const rtl = way.rtl;
    if (shaped.wanted(font) or spacing.any() or rtl or way.column()) {
        var taken = _text.Measure{};
        if (shaped.fit(gb, font, rp.text_style, bytes, backward, room_w, &taken, spacing, way)) |fits| {
            if (way.column()) {
                out.* = _text.columnExtent(font, way, taken);
                return fits;
            }
            const line_height: i32 = font.image.height;
            const base: i32 = font.image.baseline;
            // Read from right to left, the point is the piece's right end;
            // set from 64ths, past the cursor by its fraction.
            const from: i32 = (if (rtl) taken.width else 0) - way.lead();
            // The piece's ink rows, as `TextExtent` counts them.
            const piece = if (backward) bytes[count - fits ..] else bytes[0..fits];
            const rows: [2]i32 = if (rp.ink_overflow) _text.inkRows(gb, font, rp.text_style, piece.ptr, fits, way) orelse .{ 0, line_height } else .{ 0, line_height };
            out.* = .{
                .width = taken.width,
                .height = line_height,
                .extent = .{ .min_x = taken.min_x - from, .min_y = rows[0] - base, .max_x = taken.max_x - from, .max_y = rows[1] - base },
            };
            return fits;
        }
        if (way.column()) {
            rp.last_error = graphics.GERR_NO_MEMORY;
            return 0;
        }
    }
    var room = _text.Measure{};
    var fits: u32 = 0;
    while (fits < count) {
        const char: utf8.Read = if (backward) _text.lastChar(gb, font, bytes[0 .. count - fits]) else forward: {
            var past: usize = fits;
            const read = _text.nextChar(gb, font, bytes, &past);
            break :forward .{ .char = read, .length = past - fits };
        };
        const found = _text.glyphOf(gb, font, char.char);
        if (found.font != look.font) look = _text.lookOf(font, found.font, rp.text_style);
        const next = if (backward)
            _text.growBack(room, found.glyph, look.extra, look.smear, look.lean)
        else
            _text.grow(room, found.glyph, look.extra, look.smear, look.lean);
        if (room_w >= 0 and next.max_x - next.min_x > room_w) break;
        room = next;
        fits += @intCast(char.length);
    }
    const first = if (backward) bytes.ptr + (count - fits) else string;
    graphics_lib.TextExtent(@ptrCast(rp), first, fits, out);
    return fits;
}
