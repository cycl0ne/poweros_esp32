// SPDX-License-Identifier: MPL-2.0
//! Fonts and text.
//!
//! A font here is a name, a count of who has it open, and a `FontImage`
//! (`sdk.graphics.fontimage`): one block holding the measures, the
//! character ranges, a box and an advance for each glyph, and the
//! pixels. Nothing in the block is a pointer, so the same bytes serve in
//! the ROM and read from a file.
//!
//! Characters are found through the ranges, so a font may start and stop
//! anywhere and leave gaps; a code it has no glyph for is drawn as its
//! base letter, when it is a letter with marks the font has the letter
//! of, and otherwise as its default character. A letter and a mark
//! written as two characters are drawn as the one character they make
//! (`nextChar`, unicode.library's `ComposeChars`), where the font has
//! that one or lacks the mark: `e` and U+0301 as `é`, and as `e` in a
//! font without `é`. Text arrives as UTF-8, read with the SDK's `utf8`, so a byte that is no UTF-8 is drawn as
//! the character it reads as; counts are bytes.
//!
//! **A font may name a fallback** (`TextFont.fallback`), and that one the
//! next: a character the font has no glyph of its own for is looked for
//! in each of them in turn, and so is its base letter, before the
//! default (`glyphOf`). A glyph from a fallback is drawn on the line of
//! the font the text is in: the two baselines are put together, the rows
//! that would reach past the line are cut, and the line's styles are
//! drawn on it - the ones the fallback is not already drawn with. So a
//! line is as tall as its font whatever it draws from, and `TextLength`,
//! `TextExtent` and `TextFit` measure the same glyphs `Text` draws
//! (`Look`, `lookOf`).
//!
//! **A font may make glyphs as they are wanted** (`TextFont.render`): a
//! character its image has no glyph for is asked of the font's hook the
//! first time a text wants it, and kept with the font from then on
//! (`_kept.zig`). The image is looked in first and the hook asked
//! second, for the font and for each fallback in turn, so a font draws
//! every character it has before one is taken from a fallback.
//!
//! **A font may shape its text** (`TextFont.shape`): which glyphs a
//! text is drawn with and where each one goes is then the font's hook's
//! to say - letters moved together, a mark set on its letter, several
//! characters drawn as one glyph - and the text calls draw and measure
//! the glyphs it places (`_shaped.zig`). A font with no such hook, and
//! none among its fallbacks, draws a glyph for each character, one
//! after the other.
//!
//! **Each character has its own width.** The point moves by the glyph's
//! advance, and its ink is drawn `left` columns from the point - less
//! than zero reaches back under the character before - and `top` rows
//! down from the top of the line. A fixed-width font is the case where
//! every advance is the same.
//!
//! Two fonts are in the ROM, both called `pospaz.font` and told apart by
//! height (`fonts/_fonts.zig` builds their images):
//!
//! | height | width | baseline |
//! |--------|-------|----------|
//! | 8      | 8     | 6        |
//! | 16     | 8     | 13       |
//!
//! Sixteen is eight with every row drawn twice, for a panel whose pixels
//! are square; the columns stay the same.
//!
//! **A glyph's pixels are ink, coverage or colour.** Ink (`mono1`) is
//! assembled into a one-bit strip and stencilled, so it goes through
//! `BltTemplate` and a board's engine can take it, and the draw modes are
//! the draw modes: `DRMD_JAM1` leaves the paper alone, `DRMD_JAM2` lays
//! the background pen down behind the letters, and `DRMD_COMPLEMENT`
//! inverts them into whatever is there. Coverage (`alpha4`) is the pen
//! laid over what is there by how much of each pixel the letter covers.
//! Colour is each pixel's own laid over: a palette entry (`indexed8`),
//! with the one entry the font names drawn in the pen instead, or four
//! bytes of red, green, blue and coverage (`rgba32`), of which nothing
//! is the pen's. All three are composed here, pixel by pixel, after the
//! paper when there is any.
//!
//! The styles are drawn rather than stored: bold is the glyph drawn over
//! itself the font's `bold_smear` to the right, italic is each row moved
//! right as it goes up, underlined is a line along the bottom.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const exec = sdk.exec;
const Rect = graphics.Rect;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const rastport = @import("../rastport/_rastport.zig");
pub const RastPort = rastport.RastPort;
const drawing = @import("../draw/_draw.zig");
const blits = @import("../blit/_blit.zig");
const utf8 = sdk.utility.utf8;

const fontimage = graphics.fontimage;
pub const FontImage = fontimage.FontImage;
pub const Glyph = fontimage.Glyph;
const rom = @import("../fonts/_fonts.zig");
const kept = @import("_kept.zig");
const shaped = @import("_shaped.zig");

/// A font: a name on the list and an image. The SDK's, since a font
/// built outside the library is handed to `AddFont` as one.
pub const TextFont = graphics.TextFont;

/// The two in this ROM, as they start. `initFonts` copies them into
/// memory of the library's own, since opening one counts and the image
/// cannot be written.
const rom_fonts = [_]TextFont{
    .{ .node = .{ .type = .font, .name = graphics.POSPAZNAME }, .image = @ptrCast(&rom.pospaz8_image), .flags = graphics.FPF_ROMFONT },
    .{ .node = .{ .type = .font, .name = graphics.POSPAZNAME }, .image = @ptrCast(&rom.pospaz16_image), .flags = graphics.FPF_ROMFONT },
};

/// Put the two in this ROM on the library's list. Called by the init,
/// once, before anything can ask for a font.
///
/// INPUTS:
/// - `gb` - the library, whose font list and base it fills.
///
/// RESULT:
/// False without memory for the fonts.
pub fn initFonts(gb: *GraphicsBase) bool {
    gb.screen_dpi = screenDpi(gb);
    gb.sys_base.NewList(&gb.fonts);
    gb.sys_base.InitSemaphore(&gb.font_lock);
    const block = gb.sys_base.AllocVec(@sizeOf(@TypeOf(rom_fonts)), exec.MEMF_ANY) orelse return false;
    const own: *[rom_fonts.len]TextFont = @ptrCast(@alignCast(block));
    own.* = rom_fonts;
    for (own) |*font| gb.sys_base.AddTail(&gb.fonts, &font.node);
    gb.rom_fonts = block;
    return true;
}

/// The screen's dots per inch, as the board's system tags say; 72 where
/// they say nothing, or there is no expansion.library to ask.
fn screenDpi(gb: *GraphicsBase) u32 {
    const sys = gb.sys_base;
    const expansion_lib = sys.OpenLibrary(sdk.expansion.EXPANSIONNAME, 1) orelse return points_per_inch;
    defer sys.CloseLibrary(expansion_lib);
    const eb: *sdk.interface.expansion.ExpansionBase = @ptrCast(expansion_lib);
    const dpi: u32 = @truncate(gb.utility_base.GetTagData(sdk.expansion.systemtags.SYSTAG_ScreenDPI, points_per_inch, eb.SystemTags()));
    return if (dpi == 0) points_per_inch else dpi;
}

/// Points in an inch.
pub const points_per_inch = 72;

/// A request in rows: a size in points turned into rows by the screen's
/// DPI, and the points mark taken off.
///
/// INPUTS:
/// - `gb` - the library, for the DPI.
/// - `text_attr` - the request.
pub fn inRows(gb: *GraphicsBase, text_attr: *const graphics.TextAttr) graphics.TextAttr {
    var rows = text_attr.*;
    rows.y_size = @intCast(gb.iface().FontRows(text_attr));
    rows.flags &= ~graphics.FPF_POINTS;
    return rows;
}

/// A font off the list, unless something has it open. The caller holds
/// the font list's lock.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font; not being on the list is no error.
///
/// RESULT:
/// False while it is open; true once it is off the list.
pub fn takeOff(gb: *GraphicsBase, font: *TextFont) bool {
    if (font.open_count != 0) return false;
    var at = gb.fonts.first();
    while (at) |node| : (at = node.next()) {
        if (node == &font.node) {
            gb.sys_base.Remove(&font.node);
            // Nothing has it open and nothing can open it now: the
            // glyphs made for it go with it.
            kept.free(gb, font);
            break;
        }
    }
    return true;
}

/// A glyph and the font it is of.
pub const Found = struct {
    glyph: *const Glyph,
    /// The font the text is in, or the fallback of it the glyph was
    /// found in.
    font: *const TextFont,
    /// The character the glyph is the font's glyph of: the one asked
    /// for, the letter under its marks, or the font's default.
    which: u32,
};

/// The glyph a character is drawn with, and whose it is: the font's own,
/// or the first of its fallbacks' that has one; for a letter with marks
/// that none of them has, its base letter's, the first of the letters it
/// is written on that one of them has (`Ǻ`, then `Å`, then `A`), each
/// looked for in the font and then in its fallbacks; or the font's
/// default.
///
/// A glyph a font makes when it is wanted is made here, the first time,
/// by the font's hook, and a glyph that could not be made this time is
/// passed over like one the font does not have: asked for twice, a
/// character may be answered with two glyphs.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font the text is in.
/// - `code` - the character, a code point.
pub fn glyphOf(gb: *GraphicsBase, font: *const TextFont, code: u32) Found {
    if (ownGlyph(gb, font, code)) |found| return found;
    var letter = gb.unicode_base.BaseLetter(code);
    while (letter != 0) : (letter = gb.unicode_base.BaseLetter(letter)) {
        if (ownGlyph(gb, font, letter)) |found| return found;
    }
    return .{ .glyph = fontimage.find(font.image, font.image.default_char).?, .font = font, .which = font.image.default_char };
}

/// The character at `at` in `bytes`, `at` moved past it - and past each
/// character behind it that the two are put together with into one
/// (`ComposeChars`): a letter and its mark as the letter with the
/// mark. They are put together where the font or a fallback has a glyph
/// for the one they make, or has none for the second - it is then drawn
/// by its base letter instead of with the default character; a font
/// that has the mark and not the whole draws the two.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font the text is in.
/// - `bytes` - the text, UTF-8.
/// - `at` - where to read, moved past what was read.
pub fn nextChar(gb: *GraphicsBase, font: *const TextFont, bytes: []const u8, at: *usize) u32 {
    var char = utf8.next(bytes, at);
    while (at.* < bytes.len) {
        var after = at.*;
        const second = utf8.next(bytes, &after);
        const whole = gb.unicode_base.ComposeChars(char, second);
        if (whole == 0) break;
        if (ownGlyph(gb, font, whole) == null and ownGlyph(gb, font, second) != null) break;
        char = whole;
        at.* = after;
    }
    return char;
}

/// The same for one font by itself: two characters are put together
/// only where this font has a glyph for the one they make.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font asked, without its fallbacks.
/// - `bytes` - the text, UTF-8.
/// - `at` - where to read, moved past what was read.
pub fn nextIn(gb: *GraphicsBase, font: *const TextFont, bytes: []const u8, at: *usize) u32 {
    var char = utf8.next(bytes, at);
    while (at.* < bytes.len) {
        var after = at.*;
        const whole = gb.unicode_base.ComposeChars(char, utf8.next(bytes, &after));
        if (whole == 0) break;
        if (glyphIn(gb, font, whole) == null) break;
        char = whole;
        at.* = after;
    }
    return char;
}

/// The character `bytes` end with as `nextChar` reads it, and the bytes
/// it takes: a letter and the marks put together with it are one.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font the text is in.
/// - `bytes` - the text, UTF-8, not empty.
pub fn lastChar(gb: *GraphicsBase, font: *const TextFont, bytes: []const u8) utf8.Read {
    const last = utf8.readLast(bytes);
    if (last.char < 0x300) return last;
    // Back over the marks to the character they are written on, and
    // from there forward: the whole is the end only when it reaches it.
    var start = bytes.len - last.length;
    var marks: u32 = 0;
    while (start > 0 and marks < 4) : (marks += 1) {
        const before = utf8.readLast(bytes[0..start]);
        start -= before.length;
        if (gb.unicode_base.CharWidth(before.char) != 0) break;
    }
    var at = start;
    const char = nextChar(gb, font, bytes, &at);
    return if (at == bytes.len) .{ .char = char, .length = bytes.len - start } else last;
}

/// The glyph a font has under a number of its own, made by its hook the
/// first time it is wanted. Null for a font that makes no glyphs, a
/// number the font has no glyph for, and a glyph that could not be made
/// this time.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font.
/// - `number` - the glyph's number in the font, below 0x8000_0000.
pub fn glyphByNumber(gb: *GraphicsBase, font: *const TextFont, number: u32) ?*const Glyph {
    if (number & kept.by_number != 0) return null;
    return kept.glyphFor(gb, font, kept.by_number | number);
}

/// Whether `glyph` is drawn in its own colours and none of the pen's: a
/// picture. A glyph is of its font image's kind, so the image answers;
/// it is asked glyph by glyph, of the glyph a text is drawn with, and
/// never of a font as a whole.
///
/// INPUTS:
/// - `font` - the font the glyph is of.
/// - `glyph` - the glyph.
pub fn ownColours(font: *const TextFont, glyph: *const Glyph) bool {
    _ = glyph;
    return font.image.kind == .rgba32;
}

/// Where a glyph's first row starts.
///
/// INPUTS:
/// - `font` - the font the glyph is of, as `glyphOf` named it.
/// - `glyph` - the glyph.
pub fn pixelsOf(font: *const TextFont, glyph: *const Glyph) [*]const u8 {
    return kept.pixelsOf(font, glyph);
}

/// The glyph one of the fonts has for exactly `code`: the font's, or the
/// first of its fallbacks' that has one. Null when none has.
///
/// The fallbacks are walked for at most `FONT_FALLBACKS` fonts, so a
/// chain that was closed into a ring by mistake ends the search rather
/// than the task.
fn ownGlyph(gb: *GraphicsBase, font: *const TextFont, code: u32) ?Found {
    if (glyphIn(gb, font, code)) |own| return .{ .glyph = own, .font = font, .which = code };
    var at = font.fallback;
    var left: u32 = graphics.FONT_FALLBACKS;
    while (at) |fallback| : (at = fallback.fallback) {
        if (left == 0) break;
        left -= 1;
        if (glyphIn(gb, fallback, code)) |theirs| return .{ .glyph = theirs, .font = fallback, .which = code };
    }
    return null;
}

/// The glyph one font has for exactly `code`: its image's, or the one
/// its hook makes.
pub fn glyphIn(gb: *GraphicsBase, font: *const TextFont, code: u32) ?*const Glyph {
    if (fontimage.find(font.image, code)) |held| return held;
    return kept.glyphFor(gb, font, code);
}

/// How the glyphs of one font are put on a line: whose they are, whose
/// the line is, and what the styles make of them.
pub const Look = struct {
    /// The font the glyphs are of: the text's, or a fallback of it.
    font: *const TextFont,
    /// The font the text is in. Its height is the line's, its baseline
    /// where every glyph stands, and italic leans by its rows.
    line: *const TextFont,
    /// The styles drawn on the glyphs: the ones asked for and the ones
    /// the line's font is drawn with, less the ones `font` already is.
    style: graphics.FontStyle,
    /// What the styles add to each advance.
    extra: i32,
    /// How far right bold draws a glyph again.
    smear: i32,
    /// How far italic leans the line's top row.
    lean: i32,
    /// How many rows below the line's top the glyphs' own top is: the
    /// two baselines apart, less than zero for a font that stands taller
    /// over its baseline than the line does.
    drop: i32,
};

/// How the glyphs of `font` are put on the line of `line`.
///
/// INPUTS:
/// - `line` - the font the text is in.
/// - `font` - the font the glyphs are of: `line`, or a fallback of it.
/// - `style` - the RastPort's style.
pub fn lookOf(line: *const TextFont, font: *const TextFont, style: graphics.FontStyle) Look {
    // A fallback under a line of a bold face is drawn bold too, unless
    // it is a bold face itself.
    const drawn = (style | line.image.style) & softStyles(font);
    return .{
        .font = font,
        .line = line,
        .style = drawn,
        .extra = extraAdvance(drawn),
        .smear = smearOf(font, drawn),
        .lean = leanOf(line, drawn),
        .drop = @as(i32, line.image.baseline) - @as(i32, font.image.baseline),
    };
}

/// What the styles add to every character's advance: bold and extended
/// each a pixel. `style` is what is left after `softStyles`.
///
/// INPUTS:
/// - `style` - the styles that are drawn.
pub fn extraAdvance(style: graphics.FontStyle) i32 {
    var extra: i32 = 0;
    // Bold is the glyph drawn again to the right, so it needs the room.
    if (style & graphics.FSF_BOLD != 0) extra += 1;
    if (style & graphics.FSF_EXTENDED != 0) extra += 1;
    return extra;
}

/// How far bold draws the glyph again to the right, 0 when not bold.
///
/// INPUTS:
/// - `font` - the font.
/// - `style` - the styles that are drawn.
pub fn smearOf(font: *const TextFont, style: graphics.FontStyle) i32 {
    return if (style & graphics.FSF_BOLD != 0) font.image.bold_smear else 0;
}

/// How far right the top row of an italic leans, 0 when not italic.
///
/// INPUTS:
/// - `font` - the font.
/// - `style` - the styles that are drawn.
pub fn leanOf(font: *const TextFont, style: graphics.FontStyle) i32 {
    if (style & graphics.FSF_ITALIC == 0) return 0;
    return @divTrunc(@as(i32, font.image.height) - 1, 4);
}

/// How far right the row `line` of the line leans under italic.
///
/// INPUTS:
/// - `font` - the font.
/// - `style` - the styles that are drawn.
/// - `line` - the row, from the top of the line.
pub fn slantOf(font: *const TextFont, style: graphics.FontStyle, line: i32) i32 {
    if (style & graphics.FSF_ITALIC == 0) return 0;
    return @divTrunc(@as(i32, font.image.height) - 1 - line, 4);
}

/// Where some text goes, measured from the point it starts at.
pub const Measure = struct {
    /// How far the point moves: the advances added up.
    width: i32 = 0,
    /// The same in 64ths of a pixel before it is rounded: for a text
    /// laid out from advances in 64ths (`RPTAG_FractionalText`) what
    /// they come to, else `width` times 64 (`TextLength64`).
    exact: i32 = 0,
    /// The leftmost and one past the rightmost column the text touches,
    /// ink or paper: the paper is the advances, the ink can reach back
    /// by a negative `left` and on past the end by bold and a lean.
    min_x: i32 = 0,
    max_x: i32 = 0,
};

/// The room one more character takes after `m`: `m` grown by it.
///
/// INPUTS:
/// - `m` - what the text so far takes.
/// - `glyph` - the next character's glyph.
/// - `extra` - what the styles add to its advance.
/// - `smear` - how far bold draws it again.
/// - `lean` - how far italic leans its top row.
pub fn grow(m: Measure, glyph: *const Glyph, extra: i32, smear: i32, lean: i32) Measure {
    var next = m;
    const at = m.width;
    next.width = at + glyph.advance + extra;
    next.exact = m.exact + (glyph.advance + extra) * 64;
    next.max_x = @max(next.max_x, next.width + lean);
    if (glyph.width != 0 and glyph.rows != 0) {
        const ink_left = at + glyph.left;
        next.min_x = @min(next.min_x, ink_left);
        next.max_x = @max(next.max_x, ink_left + @as(i32, glyph.width) + smear + lean);
    }
    return next;
}

/// The room one more character takes before `m`: `m` moved right by its
/// advance and it put in front. How a string is measured from its end.
///
/// INPUTS:
/// - as `grow`.
pub fn growBack(m: Measure, glyph: *const Glyph, extra: i32, smear: i32, lean: i32) Measure {
    const first = grow(.{}, glyph, extra, smear, lean);
    return .{
        .width = first.width + m.width,
        .exact = first.exact + m.exact,
        .min_x = @min(first.min_x, m.min_x + first.width),
        .max_x = @max(first.max_x, m.max_x + first.width),
    };
}

/// What the `count` bytes of `string` take in `font` with `style`: the
/// glyphs the font's hook shapes the text into, or each character
/// measured as the glyph it is drawn with, a fallback's included. In a
/// column, along it; null there when the text could not be laid out -
/// no memory, or more than a megabyte of it.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font the text is in.
/// - `style` - the RastPort's style; what a font already is is left out.
/// - `string` - the text, UTF-8.
/// - `count` - its length in bytes.
/// - `spacing` - the RastPort's letter and word spacing (`spacingOf`).
/// - `way` - how the text reads and stands (`wayOf`): read from right
///   to left, laid out so and measured from its left end as it is
///   drawn; in a column, laid out as `Text` sets it there.
pub fn measure(gb: *GraphicsBase, font: *const TextFont, style: graphics.FontStyle, string: [*]const u8, count: u32, spacing: shaped.Spacing, way: shaped.Way) ?Measure {
    if (shaped.wanted(font) or spacing.any() or way.rtl or way.column()) {
        if (shaped.layOut(gb, font, string, count, way)) |line| {
            defer shaped.free(gb, line);
            shaped.spaceOut(gb.unicode_base, line.placed, string[0..count], spacing, way);
            return shaped.measure(font, style, line.placed);
        }
        if (way.column()) return if (count == 0) .{} else null;
    }
    var look = lookOf(font, font, style);
    var m = Measure{};
    const bytes = string[0..count];
    var at: usize = 0;
    while (at < bytes.len) {
        const found = glyphOf(gb, font, nextChar(gb, font, bytes, &at));
        if (found.font != look.font) look = lookOf(font, found.font, style);
        m = grow(m, found.glyph, look.extra, look.smear, look.lean);
    }
    return m;
}

/// The rows the ink of `string` takes along a line, counted from the
/// line's top, one past the last: the line's own, `0` to its height,
/// grown by the rows a glyph of coverage or colour has above or below
/// them - a mark under or over a letter, a fallback's glyph taller than
/// the line -, which `Text` draws under `RPTAG_InkOverflow` (since
/// 0.68). A glyph of one bit a pixel is cut to the line's rows, and
/// counts none. Laid out as `measure` lays it out; null where it
/// cannot be.
pub fn inkRows(gb: *GraphicsBase, font: *const TextFont, style: graphics.FontStyle, string: [*]const u8, count: u32, way: shaped.Way) ?[2]i32 {
    var rows = [2]i32{ 0, font.image.height };
    if (shaped.wanted(font) or way.rtl) {
        if (shaped.layOut(gb, font, string, count, way)) |line| {
            defer shaped.free(gb, line);
            for (line.placed) |*entry| {
                const glyph = entry.glyph orelse continue;
                growRows(&rows, lookOf(font, entry.font, style), glyph, -entry.y);
            }
            return rows;
        }
        if (count > 0 and shaped.wanted(font)) return null;
    }
    const bytes = string[0..count];
    var at: usize = 0;
    while (at < bytes.len) {
        const found = glyphOf(gb, font, nextChar(gb, font, bytes, &at));
        growRows(&rows, lookOf(font, found.font, style), found.glyph, 0);
    }
    return rows;
}

/// `rows` grown by those of `glyph`'s ink, drawn as `look` puts it on
/// the line and `raise` rows further down: a glyph of coverage or
/// colour only.
fn growRows(rows: *[2]i32, look: Look, glyph: *const Glyph, raise: i32) void {
    if (look.font.image.kind == .mono1 or glyph.width == 0 or glyph.rows == 0) return;
    const first = look.drop + raise + @as(i32, glyph.top);
    rows[0] = @min(rows[0], first);
    rows[1] = @max(rows[1], first + @as(i32, glyph.rows));
}

/// The letter and word spacing a RastPort puts into its text.
pub fn spacingOf(rp: *const RastPort) shaped.Spacing {
    return .{ .letter = rp.letter_spacing, .word = rp.word_spacing };
}

/// Whether a RastPort's text is read from right to left
/// (`RPTAG_TextDirection`).
pub fn rightToLeft(rp: *const RastPort) bool {
    return rp.text_direction == graphics.TEXTDIR_RIGHT_TO_LEFT;
}

/// How a RastPort's text reads and stands: `RPTAG_TextDirection` and
/// `RPTAG_TextOrientation` - whether it is set from advances in 64ths,
/// `RPTAG_FractionalText`, and the text around it it is shaped with,
/// `RPTAG_TextContext`.
pub fn wayOf(rp: *const RastPort) shaped.Way {
    return .{
        .rtl = rightToLeft(rp),
        .orientation = shaped.Orientation.of(rp.text_orientation) orelse .horizontal,
        .fractional = rp.fractional_text,
        .fraction = if (rp.fractional_text) rp.text_fraction else 0,
        .context = contextOf(rp),
    };
}

/// The text around the one drawn through `rp` (`RPTAG_TextContext`,
/// since 0.68), as `shaped.Way` has it.
fn contextOf(rp: *const RastPort) shaped.Context {
    const given = rp.text_context;
    return .{
        .before = if (given.before) |text| text[0..given.before_len] else &.{},
        .after = if (given.after) |text| text[0..given.after_len] else &.{},
    };
}

/// What `TextExtent` answers for a text in a column that takes `room`
/// along it in `font`: `room.width` along, the line's height across,
/// and the box the text is drawn in - the line's rows turned, along the
/// text and its ink - from the cursor in the RastPort's own directions.
pub fn columnExtent(font: *const TextFont, way: shaped.Way, room: Measure) graphics.TextExtent {
    // Read from right to left, the text lies behind the point; set from
    // 64ths, the point lies past the cursor by its fraction.
    const from: i32 = (if (way.rtl) -room.width else 0) + way.lead();
    const across = way.across(font);
    const near = from + room.min_x;
    const far = from + room.max_x;
    const up = way.orientation.upward();
    return .{
        .width = room.width,
        .height = font.image.height,
        .extent = .{
            .min_x = across.min,
            .min_y = if (up) -far else near,
            .max_x = across.max,
            .max_y = if (up) -near else far,
        },
    };
}

/// Which styles can still be asked for: the ones the font was not already
/// drawn with. Asking a wide font to be extended again would widen it
/// twice, which is the sort of thing nobody notices until a column of text
/// does not line up.
///
/// INPUTS:
/// - `font` - the font.
pub fn softStyles(font: *const TextFont) graphics.FontStyle {
    const all = graphics.FSF_BOLD | graphics.FSF_ITALIC |
        graphics.FSF_UNDERLINED | graphics.FSF_EXTENDED;
    return all & ~font.image.style;
}

/// A font's own description, as `WeighTAMatch` compares it: its name,
/// height and drawn styles, its image's flags with where it came from,
/// and its tags.
///
/// INPUTS:
/// - `font` - the font.
pub fn attrOf(font: *const TextFont) graphics.TextAttr {
    return .{
        .name = font.node.name orelse "",
        .y_size = font.image.height,
        .style = font.image.style,
        .flags = font.image.flags | font.flags,
        .tags = font.tags,
    };
}

/// What a RastPort answers about the font it has, for GetRPAttrs.
///
/// INPUTS:
/// - `rp` - the RastPort. Its font is asked about.
/// - `which` - the `RPTAG_` of the measurement.
pub fn metric(rp: *const RastPort, which: u32) u32 {
    const font = rp.font orelse return 0;
    const image = font.image;
    return switch (which) {
        graphics.RPTAG_FontHeight => image.height,
        graphics.RPTAG_FontBaseline => image.baseline,
        graphics.RPTAG_FontProportional => @intFromBool(image.flags & graphics.FPF_PROPORTIONAL != 0),
        else => @intCast(image.x_size + extraAdvance(rp.text_style & softStyles(font))),
    };
}
