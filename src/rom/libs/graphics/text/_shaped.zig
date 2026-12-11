// SPDX-License-Identifier: MPL-2.0
//! A text laid out by its fonts' `shape` hooks.
//!
//! A font whose builder knows more about its glyphs than a glyph for
//! each character (`TextFont.shape`) is asked which glyphs a text is
//! drawn with and where each goes: two letters moved together, a mark
//! set on its letter, several characters drawn as one glyph or one as
//! several. The text calls take this way when the RastPort's font or
//! one of its fallbacks has such a hook (`wanted`), and the way of a
//! glyph for each character otherwise.
//!
//! **Clusters.** The text is cut into its clusters, what a reader takes
//! for one character each (unicode.library's `ClusterEnd`): a letter with its
//! marks, consonants a virama joins with their vowel sign, the two
//! characters of a flag, pictographs a joiner makes one. One font draws
//! a cluster, a glyph is of the cluster its first character is in, and
//! no text is cut inside one.
//!
//! **A font for each cluster.** An emoji is drawn by the first font of
//! the chain that draws it in the form it asks for (`formOf`): as a
//! picture, with glyphs in their own colours, where it is one by
//! default or U+FE0F asks for it; in the pen where it is text by
//! default or U+FE0E asks for that. So `❤` is the text font's and
//! `❤️` the colour font's, whichever comes first in the chain. What
//! decides is the glyphs a font draws the cluster with, asked one by
//! one (`_text.ownColours`), not what kind of font it is. An emoji no
//! font draws in its form, and every other cluster, goes by the
//! chain's order: the first font of the chain that has a glyph for each
//! of the cluster's characters draws it. Where none has, and the
//! cluster is one a shaper may have another form of - a letter
//! with marks, in one character or several, a space of a set width, a
//! character that is not shown - it is the first font whose hook shapes
//! the cluster by itself without the glyph of a character it lacks. A
//! cluster no font draws is drawn a character at a time as `glyphOf`
//! finds them - by the base letter, or with the default character -
//! a letter and a mark that make one character as that one
//! (`_text.nextChar`): `e` and U+0301 as the `é` a font without layout
//! tables has.
//!
//! **Stretches.** The clusters one font draws, one after another, are
//! shaped together in one call of its hook, so what the font does
//! across them - kerning, ligatures - is done; a font with no hook
//! places a glyph for each character. Between two fonts nothing is
//! done.
//!
//! **The glyphs.** What comes of it is a list of placed glyphs
//! (`Placed`) in the order they are drawn: the glyph - one the font's
//! image holds or its `render` hook made, by character or by number -
//! its font, the byte its cluster starts at, its advance, and where it
//! is drawn from the point. The list lives in memory allocated for the
//! one call (`layOut`, `free`); with no memory for it, or a hook that
//! could not shape, the call takes the other way this once. A font on
//! the list keeps the texts last laid out in it (`_lines.zig`): a text
//! it has is copied out, and its hooks are not asked again.
//!
//! **Places in a text** (`xOf`, `offsetAt`). A cluster's width is the
//! advances of its glyphs, and the place between two clusters is where
//! the first one ends. What several clusters are drawn as together - a
//! ligature - is divided evenly among them, unless the font's hook
//! said how: it then answers the glyph with its first character's share
//! as its advance and a space of no glyph (`GLYPHREQ_SPACE`) for each
//! further character, and the places come out of the advances as they
//! do everywhere. A byte inside a cluster has
//! the place behind it.
//!
//! **What fits** (`fit`). A piece cut from a text is shaped without
//! what came after it, so it may be a little wider by itself than it
//! was in the text: the piece that fits is found in the whole, then
//! measured by itself and shortened a cluster at a time until it does.
//!
//! **The text around it** (`RPTAG_TextContext`, since 0.68). A text
//! given the text read before it and after it is laid out with them as
//! one text (`layOutAround`), so what its fonts do across the cut -
//! joining, kerning, a ligature - is done as in the whole, and of the
//! glyphs only those of its own clusters are kept: a glyph is of the
//! cluster its first character is in. What fits of it is counted as
//! the whole has it (`fitAround`).
//!
//! **Letter and word spacing** (`spaceOut`, since 0.58). What a RastPort
//! puts after each cluster, and after each word separator as well, is
//! given to the last glyph of the cluster - the letter spacing not to a
//! cluster of a cursive script (`letterSpaced`, since 0.68) -, as whole
//! pixels: the spacing
//! in 64ths of a pixel is added up from the text's start, and each glyph
//! moves the point on by what the sum comes to, rounded, less what it
//! came to before. Every way through a text - drawn, measured, fitted,
//! a place found - steps by the same glyphs (`stepOf`), so they agree.
//! A text with spacing is laid out this way in every font, one that
//! does not shape its text too: there a glyph is placed for each
//! character, as the other way draws it.
//!
//! **Advances finer than a pixel** (`RPTAG_FractionalText`, since 0.67).
//! A RastPort that sets text from its advances as the font has them
//! asks each hook for them in 64ths of a pixel (`SHAPEREQ_64THS`), and
//! keeps what it answers so beside each glyph (`Placed.fine`); a glyph
//! the hook answered in whole pixels, or one no hook placed, has its
//! whole pixels there. `spaceOut` then adds the advances and the
//! spacing up from the text's start unrounded and gives each glyph the
//! whole pixels by which the sum rounds to more after it than before
//! it, and its place the whole pixel the sum and its offset round to:
//! each glyph is drawn where its place rounds to, the text is as wide
//! as its advances come to, and every way through it steps by the same
//! whole pixels as before. A line laid out so is kept apart from one
//! laid out in whole pixels (`Way.key`).
//!
//! **Right to left** (since 0.61). A text read from right to left
//! (`RPTAG_TextDirection`) is laid out this way in every font as well:
//! each stretch shaped by its font's hook in that direction
//! (`ShapeRequest.direction`), or a glyph placed for each character of
//! it - a character Unicode mirrors as the one it mirrors to, where the
//! font has that (`MirrorChar`): `(` drawn as `)`. The glyphs are
//! put down first in the order the text is read, cluster by cluster,
//! then the clusters turned round (`reverseClusters`), so that the
//! line's glyphs are in the order they are drawn from the left, as a
//! line's always are, its first cluster at the right. A place in such a
//! text, and what fits of it, is counted from its right end: the line
//! is turned back to the order it is read in for that, and the clusters
//! go as they do from the left in a text read the other way.
//!
//! **In a column** (`RPTAG_TextOrientation`, since 0.65). A text set in
//! a column is laid out this way in every font too, as a line turned a
//! quarter - clockwise, read down, or counter-clockwise for
//! `TEXTORIENT_SIDEWAYS_LEFT`, read up -: the advances, the places and
//! what fits are counted along it as along a line. It is cut first into
//! the stretches that stand upright and those that are turned with the
//! line (`_column.zig`, which htmlcompare cuts its texts with as well),
//! then each by its fonts as above. A turned stretch is shaped across,
//! as a line is, its glyphs turned with it, and stands with the middle of
//! its line on the column's middle line where the column is not
//! sideways. An upright stretch is shaped by its font's hook down the
//! column (`TEXTDIR_TOP_TO_BOTTOM`), and in a font without a hook - or
//! one whose hook could not shape it this time - each character stands
//! in a cell as tall as its font (`_column.cell`). An upright glyph
//! keeps its place as the hook said it, from the middle line at the top
//! of its place, turned into the line's measures (`Placed.upright`); a
//! turned glyph's baseline is put off the middle line when it is drawn
//! (`Way.baselineOf`), not here. Read from right to left, a column is
//! read up from the point, its clusters put in order as a line's are.
//! A text in a column is always laid out: without the memory for it, it
//! is neither drawn nor measured.

const sdk = @import("sdk");
const graphics = sdk.graphics;
const exec = sdk.exec;
const utf8 = sdk.utility.utf8;
const GraphicsBase = @import("../graphics.zig").GraphicsBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const _text = @import("_text.zig");
const kept = @import("_kept.zig");
const _lines = @import("_lines.zig");
const _column = @import("_column.zig");
pub const Orientation = _column.Orientation;

const Glyph = graphics.fontimage.Glyph;
const TextFont = graphics.TextFont;
const PlacedGlyph = graphics.PlacedGlyph;
const Look = _text.Look;
const Measure = _text.Measure;

/// One glyph of a laid-out text.
pub const Placed = struct {
    /// The glyph, or null for one that could not be made this time: its
    /// advance is kept and nothing is drawn.
    glyph: ?*const Glyph,
    /// The font it is of.
    font: *const TextFont,
    /// The byte of the text its cluster starts at.
    cluster: u32,
    /// How far the point moves past it, before what a style adds: along
    /// the line - or the column, which is a line turned.
    advance: i32,
    /// Where it is drawn from the point: columns to the right,
    x: i32,
    /// and rows up. In a column these are the line's the column is
    /// turned from: `x` along the column; `y` up from the line's baseline
    /// for a glyph turned with the line - which lies off the column's
    /// middle line, `Way.baselineOf` -, and for an upright one the
    /// columns right of the middle line the font's hook said.
    y: i32,
    /// What the letter and word spacing move the point on past it, in
    /// whole pixels: none but on the last glyph of a cluster.
    spacing: i32 = 0,
    /// Laid out with `RPTAG_FractionalText` (`Way.fractional`): the
    /// advance, the places and the spacing as they are before they are
    /// rounded, in 64ths of a pixel - what `spaceOut` turns into the
    /// whole pixels above. All 0 otherwise.
    fine: Fine = .{},
    /// The glyph as the font names it: a code point - or, with
    /// `GLYPHREQ_NUMBER` among `flags`, its number in the font. With
    /// `GLYPHREQ_SPACE`, no glyph at all (`TextGlyphs`).
    which: u32 = 0,
    flags: u32 = 0,
    /// In a column: the glyph stands upright, turned a quarter
    /// counter-clockwise from the line the column is - its own right
    /// across the column, its rows down it. Every other glyph is turned
    /// with the line.
    upright: bool = false,
};

/// A glyph's measures before they are rounded to whole pixels, in 64ths
/// of a pixel (`Placed.fine`).
pub const Fine = struct {
    advance: i32 = 0,
    x: i32 = 0,
    y: i32 = 0,
    spacing: i32 = 0,
};

/// How a text is laid out: the way it reads, and whether it is set in a
/// column and how its glyphs stand there.
pub const Way = struct {
    /// Read from right to left: along a line from the point leftwards,
    /// in a column read down from the point upwards.
    rtl: bool = false,
    orientation: Orientation = .horizontal,
    /// From advances in 64ths of a pixel (`RPTAG_FractionalText`).
    fractional: bool = false,
    /// With `fractional`: the 64ths of a pixel the point stands past the
    /// cursor (`RPTAG_TextFraction`) - right of it along a line, below
    /// it in a column. Not part of `key`: a line is kept before it is
    /// set in whole pixels.
    fraction: i32 = 0,
    /// The text read before it and after it, which it is shaped with
    /// (`RPTAG_TextContext`, since 0.68; `layOut`). Not part of `key`:
    /// the whole is kept, under its own bytes.
    context: Context = .{},

    /// Whether the text is set in a column.
    pub fn column(way: Way) bool {
        return way.orientation.column();
    }

    /// Which way along the text the cursor's axis runs: 1 where the
    /// text is laid out rightwards or down from the point, -1 in a
    /// column read up (`Orientation.upward`).
    fn sign(way: Way) i32 {
        return if (way.column() and way.orientation.upward()) -1 else 1;
    }

    /// The whole pixels from the cursor to the point along the text, as
    /// its fraction rounds (`RPTAG_TextFraction`): 0, or 1 - or -1 in a
    /// column read up - from half a pixel on. What the glyphs are drawn
    /// from where `Text` would draw them from the cursor.
    pub fn lead(way: Way) i32 {
        if (!way.fractional) return 0;
        return wholePixels(@as(i64, way.sign()) * way.fraction);
    }

    /// `lead` the way the text reads: less than 0 behind the point for
    /// a text read from right to left. What a place told from the point
    /// the way the text reads (`TextOffsetToX`) is from the cursor more.
    pub fn leadRead(way: Way) i32 {
        return if (way.rtl) -way.lead() else way.lead();
    }

    /// What a line laid out this way is kept under, beside its text.
    pub fn key(way: Way) u32 {
        return @intFromBool(way.rtl) | @as(u32, @intFromEnum(way.orientation)) << 1 | @as(u32, @intFromBool(way.fractional)) << 4;
    }

    /// In a column, how far right of the point a turned glyph's baseline
    /// lies - left of it in a column read up -: the middle of the line's
    /// ascent and descent on the column's middle line in a column that
    /// is not sideways (`_column.rise`), the point itself in one that is.
    pub fn baselineOf(way: Way, line: *const TextFont) i32 {
        if (!way.orientation.centred()) return 0;
        const image = line.image;
        return -_column.rise(image.baseline, @as(i32, image.height) - image.baseline);
    }

    /// In a column, the columns of the RastPort its line takes from the
    /// point: from `min` to one before `max`, the line's rows turned.
    pub fn across(way: Way, line: *const TextFont) Span {
        const image = line.image;
        const shift = way.baselineOf(line);
        const height: i32 = image.height;
        const base: i32 = image.baseline;
        if (way.orientation.upward()) return .{ .min = -shift - base, .max = -shift + height - base };
        return .{ .min = shift - (height - base), .max = shift + base };
    }
};

/// The text before one laid out and after it, in the order they are
/// read (`RPTAG_TextContext`, since 0.68).
pub const Context = struct {
    before: []const u8 = &.{},
    after: []const u8 = &.{},

    /// Whether there is any.
    pub fn any(context: Context) bool {
        return context.before.len != 0 or context.after.len != 0;
    }
};

/// Columns from `min` to one before `max`.
pub const Span = struct {
    min: i32,
    max: i32,
};

/// What a RastPort puts after each cluster, and after each word
/// separator as well, in 64ths of a pixel.
pub const Spacing = struct {
    letter: i32 = 0,
    word: i32 = 0,

    /// Whether there is any.
    pub fn any(spacing: Spacing) bool {
        return spacing.letter != 0 or spacing.word != 0;
    }
};

/// The spacing put into a laid-out text: on the last glyph of each
/// cluster, the whole pixels by which the spacing added up to the end of
/// the cluster, rounded, is more than it was before - `word` too where
/// the cluster is a word separator. `bytes` is the text that was laid
/// out, `way` how. A text laid out from advances in 64ths
/// (`Way.fractional`) is set in whole pixels here: each glyph's
/// advance, places and spacing as the sum of the 64ths before and after
/// it round (`settle`).
pub fn spaceOut(ub: *UnicodeBase, placed: []Placed, bytes: []const u8, spacing: Spacing, way: Way) void {
    if (way.fractional) return settle(ub, placed, bytes, spacing, way);
    if (!spacing.any()) return;
    var total: i64 = 0;
    for (placed, 0..) |*entry, at| {
        if (at + 1 < placed.len and placed[at + 1].cluster == entry.cluster) continue;
        const before = wholePixels(total);
        total += spacingAfter(ub, bytes, entry.cluster, spacing);
        entry.spacing = wholePixels(total) - before;
    }
}

/// What the spacing puts after the cluster at byte `cluster` of `bytes`:
/// the letter spacing where it is put there (`letterSpaced`), and the
/// word spacing after a word separator.
fn spacingAfter(ub: *UnicodeBase, bytes: []const u8, cluster: u32, spacing: Spacing) i32 {
    var added: i32 = 0;
    if (spacing.letter != 0 and letterSpaced(ub, bytes, cluster)) added += spacing.letter;
    if (spacing.word != 0 and cluster < bytes.len and isWordSeparator(utf8.read(bytes[cluster..]).char)) added += spacing.word;
    return added;
}

/// The scripts whose letters CSS Text 3 calls cursive (its appendix E),
/// which take no letter spacing: Arabic, Hanifi Rohingya, Mandaic,
/// Mongolian, N'Ko, Phags Pa and Syriac, by their four letters.
const cursive_scripts = [_]u32{ 0x4172_6162, 0x526F_6867, 0x4D61_6E64, 0x4D6F_6E67, 0x4E6B_6F6F, 0x5068_6167, 0x5379_7263 };

/// How many characters a character of no script of its own looks past
/// for the script whose run it stands in (`letterSpaced`).
const most_looked = 32;

/// Whether the letter spacing is put after the cluster at byte `at` of
/// `bytes` (since 0.68), as CSS Text 3's 4.2 asks and Chrome puts it:
/// not after a cluster of a cursive script (`cursive_scripts`), whose
/// letters are joined; nor after one of no script of its own -
/// punctuation, a digit, a symbol, a mark (`Zyyy`, `Zinh`) - that stands
/// in such a script's run: the script of the nearest character before it
/// that has one, else of the nearest after it. A space and a no-break
/// space take it all the same, as in Chrome. Beyond the text, nothing
/// is looked at.
fn letterSpaced(ub: *UnicodeBase, bytes: []const u8, at: u32) bool {
    if (at >= bytes.len) return true;
    const char = utf8.read(bytes[at..]).char;
    if (char == ' ' or char == 0xA0 or char == '\t' or char == '\n') return true;
    const own = scriptOf(ub, char);
    if (own != sdk.unicode.SCRIPT_COMMON) return !cursive(own);
    // Of the run it stands in: the script before it, else after it.
    var back: usize = at;
    var looked: usize = 0;
    while (back > 0 and looked < most_looked) : (looked += 1) {
        const last = utf8.readLast(bytes[0..back]);
        back -= last.length;
        const script = scriptOf(ub, last.char);
        if (script != sdk.unicode.SCRIPT_COMMON) return !cursive(script);
    }
    var on: usize = at + utf8.read(bytes[at..]).length;
    looked = 0;
    while (on < bytes.len and looked < most_looked) : (looked += 1) {
        const script = scriptOf(ub, utf8.next(bytes, &on));
        if (script != sdk.unicode.SCRIPT_COMMON) return !cursive(script);
    }
    return true;
}

/// The script of `char` for `letterSpaced`: `Latn` for a letter of
/// ASCII, `Zyyy` for the rest of it and for a character of no script of
/// its own (`Zinh` too) - unicode.library asked only past ASCII.
fn scriptOf(ub: *UnicodeBase, char: u32) u32 {
    if (char < 0x80) return if ((char | 0x20) >= 'a' and (char | 0x20) <= 'z') 0x4C61_746E else sdk.unicode.SCRIPT_COMMON;
    const script = ub.CharScript(char, sdk.unicode.UNICODE_SCRIPT_NEIGHBOURS);
    return if (script == sdk.unicode.SCRIPT_INHERITED) sdk.unicode.SCRIPT_COMMON else script;
}

fn cursive(script: u32) bool {
    for (cursive_scripts) |one| {
        if (one == script) return true;
    }
    return false;
}

/// A text laid out from advances in 64ths set in whole pixels: the
/// advances and the spacing added up from its start, each glyph moved
/// on by the whole pixels the sum rounds to more after it than before
/// it - the advance, then the spacing after the last glyph of each
/// cluster -, and drawn from the whole pixel its place rounds to. The
/// sum starts where the text's first glyph in the order they are drawn
/// lies from the cursor (`Way.fraction`): the point's fraction, less
/// the whole text where it is read from right to left - behind the
/// point -, so each glyph lands on the whole pixel its place from the
/// cursor rounds to; the first glyph is then drawn from `Way.lead`, or
/// a text read from right to left from the point less its width.
fn settle(ub: *UnicodeBase, placed: []Placed, bytes: []const u8, spacing: Spacing, way: Way) void {
    var pen: i64 = @as(i64, way.sign()) * way.fraction;
    if (way.rtl) {
        var total: i64 = 0;
        for (placed, 0..) |*entry, at| {
            total += entry.fine.advance;
            if (at + 1 == placed.len or placed[at + 1].cluster != entry.cluster) total += spacingAfter(ub, bytes, entry.cluster, spacing);
        }
        pen -= total;
    }
    var whole = wholePixels(pen);
    for (placed, 0..) |*entry, at| {
        const start = whole;
        entry.x = wholePixels(pen + entry.fine.x) - start;
        entry.y = wholePixels(entry.fine.y);
        pen += entry.fine.advance;
        const moved = wholePixels(pen);
        entry.advance = moved - start;
        var spaced: i32 = 0;
        const last = at + 1 == placed.len or placed[at + 1].cluster != entry.cluster;
        if (last) spaced = spacingAfter(ub, bytes, entry.cluster, spacing);
        entry.fine.spacing = spaced;
        pen += spaced;
        whole = wholePixels(pen);
        entry.spacing = whole - moved;
    }
}

/// 64ths of a pixel as whole pixels, the half rounded up.
fn wholePixels(sixty_fourths: i64) i32 {
    return @intCast(@divFloor(sixty_fourths + 32, 64));
}

/// The word separators of CSS Text: the space, the no-break space, and
/// the word separators of Ethiopic, Aegean, Ugaritic and Phoenician.
fn isWordSeparator(char: u32) bool {
    return switch (char) {
        0x20, 0xA0, 0x1361, 0x10100, 0x10101, 0x1039F, 0x1091F => true,
        else => false,
    };
}

/// A laid-out text.
pub const Line = struct {
    /// Its glyphs in the order they are drawn, from left to right.
    placed: []Placed,
    /// The memory they are in.
    block: *anyopaque,
};

/// A laid-out text's clusters put in the other order, the glyphs of each
/// kept in theirs: from the order a text read from right to left is
/// read in to the order it is drawn in, and back.
pub fn reverseClusters(placed: []Placed) void {
    reverse(placed);
    var at: usize = 0;
    while (at < placed.len) {
        var end = at + 1;
        while (end < placed.len and placed[end].cluster == placed[at].cluster) end += 1;
        reverse(placed[at..end]);
        at = end;
    }
}

fn reverse(placed: []Placed) void {
    if (placed.len < 2) return;
    var low: usize = 0;
    var high: usize = placed.len - 1;
    while (low < high) : ({
        low += 1;
        high -= 1;
    }) {
        const held = placed[low];
        placed[low] = placed[high];
        placed[high] = held;
    }
}

/// The longest text that is laid out, in bytes, and the most glyphs one
/// may have. A longer one is drawn a character at a time.
const most_bytes = 1 << 20;
const most_glyphs = 1 << 21;

/// How many bytes `fit` lays out first; a text of which all of them fit
/// is tried with twice as many.
const first_take = 64;

/// Whether a text in `font` is laid out here: the font or one of its
/// fallbacks has a `shape` hook.
pub fn wanted(font: *const TextFont) bool {
    return font.shapes();
}

/// The glyphs the `count` bytes of `string` are drawn with in `font`:
/// a copy of the line the font keeps for the text, or the text laid
/// out now - and then kept, where the font has a store and no hook
/// missed an answer meanwhile. Null when they are not to be had this
/// time - no memory, a hook that could not shape, a text of no bytes or
/// of too many - and the caller takes the way of a glyph for each
/// character.
///
/// INPUTS:
/// - `gb` - the library.
/// - `font` - the font the text is in.
/// - `string` - the text, UTF-8.
/// - `count` - its length in bytes.
/// - `way` - how it reads: from right to left - shaped so, its clusters
///   drawn from the right, a font's mirrored characters as their mirror
///   images -, and in a column, its stretches standing as the
///   orientation has them; with a context, the text around it
///   (`layOutAround`) - in a font that shapes its text (`wanted`) alone:
///   any other lays it out the same with it as without.
///
/// OWNERSHIP:
/// The caller hands the line to `free`.
pub fn layOut(gb: *GraphicsBase, font: *const TextFont, string: [*]const u8, count: u32, way: Way) ?Line {
    if (count == 0 or count > most_bytes) return null;
    const bytes = string[0..count];
    if (way.context.any() and wanted(font)) return layOutAround(gb, font, bytes, way);
    const store = kept.storeOf(font);
    if (store) |held| {
        if (_lines.copyOf(gb, held, bytes, way.key())) |line| return line;
    }
    const misses = @atomicLoad(u32, &gb.misses, .acquire);
    const sys = gb.sys_base;
    // A glyph for each byte is more than most texts have; one that has
    // more says how many.
    var room: u32 = count + 8;
    var asked: u32 = 0;
    while (asked < 3) : (asked += 1) {
        const each: usize = @sizeOf(Placed) + @sizeOf(PlacedGlyph);
        const block = sys.AllocVec(room * each, exec.MEMF_ANY) orelse return null;
        const placed: [*]Placed = @ptrCast(@alignCast(block));
        const scratch: [*]PlacedGlyph = @ptrFromInt(@intFromPtr(block) + room * @sizeOf(Placed));
        switch (fill(gb, font, bytes, placed[0..room], scratch[0..room], way)) {
            .done => |made| {
                if (store) |held| {
                    if (@atomicLoad(u32, &gb.misses, .acquire) == misses) _lines.keep(gb, held, bytes, placed[0..made], way.key());
                }
                return .{ .placed = placed[0..made], .block = block };
            },
            .room => |need| {
                sys.FreeVec(block);
                if (need <= room or need > most_glyphs) return null;
                room = need;
            },
            .failed => {
                sys.FreeVec(block);
                return null;
            },
        }
    }
    return null;
}

/// `layOut` for a text with the text read before it and after it
/// (`Way.context`, `RPTAG_TextContext`, since 0.68): the three laid out
/// as one text - kept so, under the whole's bytes -, and of it the
/// glyphs of the text's own clusters, in the order they are drawn, each
/// cluster counted from the text's first byte. A glyph is of the
/// cluster its first character is in: a ligature of characters on both
/// sides is the side's its first character is on, and a text whose
/// characters are all drawn by such a glyph has none. A whole of too
/// many bytes is laid out without the context.
fn layOutAround(gb: *GraphicsBase, font: *const TextFont, bytes: []const u8, way: Way) ?Line {
    var alone = way;
    alone.context = .{};
    const before = way.context.before;
    const after = way.context.after;
    const length = before.len + bytes.len + after.len;
    if (length > most_bytes) return layOut(gb, font, bytes.ptr, @intCast(bytes.len), alone);
    const sys = gb.sys_base;
    const room = sys.AllocVec(@intCast(length), exec.MEMF_ANY) orelse return null;
    defer sys.FreeVec(room);
    const whole: [*]u8 = @ptrCast(room);
    @memcpy(whole[0..before.len], before);
    @memcpy(whole[before.len..][0..bytes.len], bytes);
    @memcpy(whole[before.len + bytes.len ..][0..after.len], after);
    const line = layOut(gb, font, whole, @intCast(length), alone) orelse return null;
    const from: u32 = @intCast(before.len);
    const to: u32 = @intCast(before.len + bytes.len);
    var kept_count: usize = 0;
    for (line.placed) |entry| {
        if (entry.cluster < from or entry.cluster >= to) continue;
        line.placed[kept_count] = entry;
        line.placed[kept_count].cluster -= from;
        kept_count += 1;
    }
    return .{ .placed = line.placed[0..kept_count], .block = line.block };
}

/// Gives back what `layOut` made.
pub fn free(gb: *GraphicsBase, line: Line) void {
    gb.sys_base.FreeVec(line.block);
}

/// What `fill` came to: the glyphs it made, how many it needs room for,
/// or nothing.
const Filled = union(enum) {
    done: u32,
    room: u32,
    failed,
};

/// Lays `bytes` out into `placed`, stretch by stretch. `scratch` is
/// where a hook writes its glyphs before they are looked up, as long as
/// `placed`. A text read from right to left (`way.rtl`) is put down in
/// the order it is read, then its clusters turned round. A text in a
/// column is cut into the stretches that stand upright and those turned
/// with the line first (`_column.cut`).
fn fill(gb: *GraphicsBase, line: *const TextFont, bytes: []const u8, placed: []Placed, scratch: []PlacedGlyph, way: Way) Filled {
    var made: u32 = 0;
    if (!way.column()) {
        if (fillPiece(gb, line, bytes, 0, bytes.len, placed, scratch, &made, .{ .rtl = way.rtl, .fractional = way.fractional })) |early| return early;
    } else {
        var forms = Forms{ .gb = gb, .line = line, .scratch = scratch };
        var stretches = _column.cut(gb.unicode_base, bytes, way.orientation, &forms);
        while (stretches.next()) |stretch| {
            const how = How{ .rtl = way.rtl, .upright = stretch.upright, .fractional = way.fractional };
            if (fillPiece(gb, line, bytes, stretch.start, stretch.end, placed, scratch, &made, how)) |early| return early;
        }
    }
    if (way.rtl) reverseClusters(placed[0..made]);
    return .{ .done = made };
}

/// How the clusters of a piece of a text stand.
const How = struct {
    /// Read from right to left: shaped so, mirrored where they are not
    /// upright.
    rtl: bool = false,
    /// Upright in a column: shaped down it, or a cell a cluster.
    upright: bool = false,
    /// From advances in 64ths of a pixel (`Way.fractional`).
    fractional: bool = false,
};

/// Whether the font that draws a cluster has a form of it for a column:
/// what `_column.cut` asks of a character whose vertical orientation is
/// Tr. The font's hook shapes the cluster down a column, and an answer
/// with a glyph other than the one its first character has - named by
/// number, as diskfont names a glyph `vert` put in - is the form. A
/// font without a hook has none.
const Forms = struct {
    gb: *GraphicsBase,
    line: *const TextFont,
    scratch: []PlacedGlyph,

    pub fn columnForm(forms: *Forms, cluster: []const u8) bool {
        const font = fontFor(forms.gb, forms.line, cluster, forms.scratch) orelse return false;
        const hook = font.shape orelse return false;
        var request = graphics.ShapeRequest{
            .text = cluster.ptr,
            .length = @intCast(cluster.len),
            .direction = graphics.TEXTDIR_TOP_TO_BOTTOM,
            .glyphs = forms.scratch.ptr,
            .room = @intCast(forms.scratch.len),
        };
        if (shapeIn(forms.gb, hook, font, &request) != graphics.SHAPE_OK) return false;
        if (request.count > forms.scratch.len) return false;
        for (forms.scratch[0..request.count]) |*glyph| {
            if (glyph.flags & graphics.GLYPHREQ_NUMBER != 0 and glyph.which != 0) return true;
        }
        return false;
    }
};

/// Lays the bytes from `from` to `to` of `bytes` - whole clusters - out
/// into `placed` from `made.*` on, in stretches of one font, and moves
/// `made` past them. Null once they are; what `fill` answers otherwise.
fn fillPiece(gb: *GraphicsBase, line: *const TextFont, bytes: []const u8, from: usize, to: usize, placed: []Placed, scratch: []PlacedGlyph, made: *u32, how: How) ?Filled {
    const rtl = how.rtl;
    var start: usize = from;
    var end = clusterTo(gb, bytes, from, to);
    var font = fontFor(gb, line, bytes[start..end], scratch);
    while (start < to) {
        // The stretch grows for as long as the next cluster is the same
        // font's.
        var next_end = end;
        var next_font: ?*const TextFont = null;
        while (end < to) {
            next_end = clusterTo(gb, bytes, end, to);
            next_font = fontFor(gb, line, bytes[end..next_end], scratch);
            if (next_font != font) break;
            end = next_end;
        }
        const stretch = bytes[start..end];
        // What is left behind the stretch has a glyph a byte at most,
        // or says so in its turn.
        const rest: u32 = @intCast(bytes.len - end);
        const shaper = if (font) |one| one.shape else null;
        var shaped_by: ?*const TextFont = null;
        var request: graphics.ShapeRequest = undefined;
        if (shaper) |hook| {
            const one = font.?;
            request = .{
                .text = stretch.ptr,
                .length = @intCast(stretch.len),
                .direction = if (how.upright) graphics.TEXTDIR_TOP_TO_BOTTOM else if (rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT,
                .glyphs = scratch.ptr,
                .room = @intCast(scratch.len),
                .flags = if (how.fractional) graphics.SHAPEREQ_64THS else 0,
            };
            switch (shapeIn(gb, hook, one, &request)) {
                graphics.SHAPE_OK => shaped_by = one,
                graphics.SHAPE_ROOM => {
                    // A text that fits and is said not to would be
                    // asked for without end.
                    if (request.count <= scratch.len) return .failed;
                    return .{ .room = made.* +| request.count +| rest +| 8 };
                },
                // A hook that cannot shape a column - one from before
                // it, or one without the memory this time - leaves the
                // stretch to cells, as a font without a hook; a line it
                // cannot shape is drawn the other way.
                else => if (!how.upright) return .failed,
            }
        }
        if (shaped_by) |one| {
            if (request.count > scratch.len) return .failed;
            if (request.count > placed.len - made.*) return .{ .room = made.* + request.count + rest + 8 };
            const first = made.*;
            // Shaped from right to left, the glyphs come from the
            // stretch's end: taken from its start. Shaped down a column,
            // they come in the order they are read.
            const backwards = rtl and !how.upright;
            // An answer in 64ths (since 0.67) is kept as it is and set
            // in whole pixels by `spaceOut`; one in whole pixels, asked
            // for 64ths, is kept as that many 64ths.
            const in_64ths = how.fractional and request.flags & graphics.SHAPEREQ_IN_64THS != 0;
            var cluster: u32 = 0;
            var k: usize = 0;
            while (k < request.count) : (k += 1) {
                const glyph = &scratch[if (backwards) request.count - 1 - k else k];
                // A cluster lies in the stretch, starts where the text's
                // does - a mark named by its own byte is its letter's -
                // and never goes back.
                const named = @min(glyph.cluster, @as(u32, @intCast(stretch.len - 1)));
                cluster = @max(cluster, @as(u32, @intCast(boundaryUpTo(gb, stretch, named))));
                placed[made.*] = .{
                    .glyph = if (glyph.flags & graphics.GLYPHREQ_SPACE != 0)
                        null
                    else if (glyph.flags & graphics.GLYPHREQ_NUMBER != 0)
                        _text.glyphByNumber(gb, one, glyph.which)
                    else
                        _text.glyphIn(gb, one, glyph.which),
                    .font = one,
                    .cluster = @as(u32, @intCast(start)) + cluster,
                    .advance = glyph.advance,
                    // Down a column the hook's right is the line's up,
                    // and its up the line's back.
                    .x = if (how.upright) -glyph.y else glyph.x,
                    .y = if (how.upright) glyph.x else glyph.y,
                    .which = glyph.which,
                    .flags = glyph.flags & (graphics.GLYPHREQ_NUMBER | graphics.GLYPHREQ_SPACE),
                    .upright = how.upright,
                };
                if (in_64ths) {
                    const entry = &placed[made.*];
                    entry.fine = .{ .advance = entry.advance, .x = entry.x, .y = entry.y };
                    entry.advance = wholePixels(entry.fine.advance);
                    entry.x = wholePixels(entry.fine.x);
                    entry.y = wholePixels(entry.fine.y);
                }
                made.* += 1;
            }
            // The glyphs of each cluster back in the order the hook
            // gave them.
            if (backwards) {
                var at = first;
                while (at < made.*) {
                    var past = at + 1;
                    while (past < made.* and placed[past].cluster == placed[at].cluster) past += 1;
                    reverse(placed[at..past]);
                    at = past;
                }
            }
            if (how.fractional and !in_64ths) wholeAsFine(placed[first..made.*]);
        } else {
            const first = made.*;
            var at: usize = 0;
            var cluster: usize = 0;
            var cluster_end: usize = 0;
            while (at < stretch.len) {
                const here = at;
                // Two characters that make one are that one where the
                // font has it, as the font was chosen by; what no font
                // draws is put together as the other way draws a text.
                const read = if (font) |one| _text.nextIn(gb, one, stretch, &at) else _text.nextChar(gb, line, stretch, &at);
                const code = if (rtl and !how.upright) mirroredIn(gb, font, line, read) else read;
                if (here >= cluster_end) {
                    cluster = here;
                    cluster_end = gb.unicode_base.ClusterEnd(stretch.ptr, stretch.len, here);
                }
                if (made.* == placed.len) return .{ .room = made.* + @as(u32, @intCast(stretch.len - here)) + rest + 8 };
                var entry = Placed{ .glyph = null, .font = line, .cluster = @intCast(start + cluster), .advance = 0, .x = 0, .y = 0, .which = code };
                if (font) |one| {
                    entry.font = one;
                    entry.glyph = _text.glyphIn(gb, one, code);
                } else {
                    const found = _text.glyphOf(gb, line, code);
                    entry.font = found.font;
                    entry.glyph = found.glyph;
                    entry.which = found.which;
                }
                if (entry.glyph) |glyph| entry.advance = glyph.advance;
                placed[made.*] = entry;
                made.* += 1;
            }
            if (how.upright) standInCells(placed[first..made.*]);
            if (how.fractional) wholeAsFine(placed[first..made.*]);
        }
        start = end;
        end = next_end;
        font = next_font;
    }
    return null;
}

/// Glyphs placed in whole pixels, in a text laid out from advances in
/// 64ths: their whole pixels as 64ths.
fn wholeAsFine(placed: []Placed) void {
    for (placed) |*entry| entry.fine = .{ .advance = entry.advance * 64, .x = entry.x * 64, .y = entry.y * 64 };
}

/// Where the cluster that starts at `at` ends, `to` at the latest.
fn clusterTo(gb: *GraphicsBase, bytes: []const u8, at: usize, to: usize) usize {
    return @min(@max(gb.unicode_base.ClusterEnd(bytes.ptr, bytes.len, at), at + 1), to);
}

/// Glyphs placed a character at a time, as across, stood upright in a
/// column: each cluster in a cell as tall as the line of its first
/// glyph's font, its glyphs side by side as across with the middle of
/// their advances on the column's middle line, their baseline as far
/// below the cell's top as the font's (`_column.cell`).
fn standInCells(placed: []Placed) void {
    var at: usize = 0;
    while (at < placed.len) {
        var past = at + 1;
        var wide: i32 = placed[at].advance;
        while (past < placed.len and placed[past].cluster == placed[at].cluster) : (past += 1) wide += placed[past].advance;
        const image = placed[at].font.image;
        const cell = _column.cell(wide, image.height, image.baseline);
        var across = cell.x;
        for (placed[at..past], at..) |*entry, index| {
            const advance = entry.advance;
            entry.x = -cell.y;
            entry.y = across;
            entry.advance = if (index + 1 == past) cell.advance else 0;
            entry.upright = true;
            across += advance;
        }
        at = past;
    }
}

/// The character `char` is drawn as in a text read from right to left:
/// the one it mirrors to, where `font`, the stretch's, has a glyph for
/// that - or, for a stretch no font draws whole, a font of the chain of
/// `line` -; else itself.
fn mirroredIn(gb: *GraphicsBase, font: ?*const TextFont, line: *const TextFont, char: u32) u32 {
    const mirror = gb.unicode_base.MirrorChar(char);
    if (mirror == 0) return char;
    if (font) |one| return if (_text.glyphIn(gb, one, mirror) != null) mirror else char;
    var at: ?*const TextFont = line;
    var left: u32 = graphics.FONT_FALLBACKS + 1;
    while (at) |one| : (at = one.fallback) {
        if (left == 0) break;
        left -= 1;
        if (_text.glyphIn(gb, one, mirror) != null) return mirror;
    }
    return char;
}

/// Where the last cluster of `bytes`, which is not empty, starts.
fn lastCluster(gb: *GraphicsBase, bytes: []const u8) usize {
    return gb.unicode_base.ClusterStart(bytes.ptr, bytes.len, bytes.len - 1);
}

/// The first place at or behind `at` where a cluster starts.
fn boundaryFrom(gb: *GraphicsBase, bytes: []const u8, at: usize) usize {
    const start = gb.unicode_base.ClusterStart(bytes.ptr, bytes.len, at);
    return if (start == at) at else gb.unicode_base.ClusterEnd(bytes.ptr, bytes.len, start);
}

/// The last place at or before `at` where a cluster starts.
fn boundaryUpTo(gb: *GraphicsBase, bytes: []const u8, at: usize) usize {
    return gb.unicode_base.ClusterStart(bytes.ptr, bytes.len, at);
}

/// What a cluster asks of the glyphs it is drawn with.
const Form = enum {
    /// Nothing.
    any,
    /// Their own colours: an emoji drawn as a picture.
    picture,
    /// The pen: an emoji in its text form.
    text,
};

/// The form `cluster` asks for. A cluster of one byte asks for none: a
/// digit or `#` by itself is text in any font.
fn formOf(gb: *GraphicsBase, cluster: []const u8) Form {
    if (cluster.len < 2) return .any;
    if (gb.unicode_base.IsPictured(cluster.ptr, cluster.len)) return .picture;
    return if (gb.unicode_base.CharEmoji(utf8.read(cluster).char) == .none) .any else .text;
}

/// How one font draws a cluster by itself.
const Drawn = enum {
    /// Not whole: it lacks a glyph.
    no,
    /// Every glyph in the pen.
    plain,
    /// A glyph of it in its own colours.
    coloured,
};

/// How `font` draws the emoji `cluster` by itself: the glyphs its hook
/// shapes it into, or with no hook a glyph for each character. A font
/// without a glyph for the first character has no form of it.
fn drawnBy(gb: *GraphicsBase, font: *const TextFont, cluster: []const u8, scratch: []PlacedGlyph) Drawn {
    if (_text.glyphIn(gb, font, utf8.read(cluster).char) == null) return .no;
    var coloured = false;
    if (font.shape) |hook| {
        var request = graphics.ShapeRequest{
            .text = cluster.ptr,
            .length = @intCast(cluster.len),
            .glyphs = scratch.ptr,
            .room = @intCast(scratch.len),
        };
        if (shapeIn(gb, hook, font, &request) != graphics.SHAPE_OK) return .no;
        if (request.count > scratch.len) return .no;
        for (scratch[0..request.count]) |*from| {
            const by_number = from.flags & graphics.GLYPHREQ_NUMBER != 0;
            if (by_number and from.which == 0) return .no;
            // One that could not be made this time says nothing.
            const glyph = (if (by_number) _text.glyphByNumber(gb, font, from.which) else _text.glyphIn(gb, font, from.which)) orelse continue;
            if (_text.ownColours(font, glyph)) coloured = true;
        }
    } else {
        var at: usize = 0;
        while (at < cluster.len) {
            const glyph = _text.glyphIn(gb, font, utf8.next(cluster, &at)) orelse return .no;
            if (_text.ownColours(font, glyph)) coloured = true;
        }
    }
    return if (coloured) .coloured else .plain;
}

/// A font's `shape` hook asked. An answer of `SHAPE_LATER` is counted
/// (`GraphicsBase.misses`): what is laid out meanwhile is laid out
/// otherwise once there is memory again, and is not kept.
fn shapeIn(gb: *GraphicsBase, hook: *sdk.utility.Hook, font: *const TextFont, request: *graphics.ShapeRequest) usize {
    const answer = gb.utility_base.CallHookPkt(hook, @constCast(font), request);
    if (answer == graphics.SHAPE_LATER) _ = @atomicRmw(u32, &gb.misses, .Add, 1, .monotonic);
    return answer;
}

/// The font that draws one cluster, or null for a cluster none of the
/// chain draws whole.
fn fontFor(gb: *GraphicsBase, line: *const TextFont, cluster: []const u8, scratch: []PlacedGlyph) ?*const TextFont {
    var at: ?*const TextFont = line;
    var left: u32 = graphics.FONT_FALLBACKS + 1;
    // An emoji: the first font that draws it in the form it asks for.
    const form = formOf(gb, cluster);
    if (form != .any) {
        const wanted_way: Drawn = if (form == .picture) .coloured else .plain;
        while (at) |one| : (at = one.fallback) {
            if (left == 0) break;
            left -= 1;
            if (drawnBy(gb, one, cluster, scratch) == wanted_way) return one;
        }
        at = line;
        left = graphics.FONT_FALLBACKS + 1;
    }
    while (at) |one| : (at = one.fallback) {
        if (left == 0) break;
        left -= 1;
        if (hasEach(gb, one, cluster)) return one;
    }
    if (!otherForms(gb, cluster)) return null;
    at = line;
    left = graphics.FONT_FALLBACKS + 1;
    while (at) |one| : (at = one.fallback) {
        if (left == 0) break;
        left -= 1;
        if (shapesAlone(gb, one, cluster, scratch)) return one;
    }
    return null;
}

/// Whether `font` has a glyph for each character of the cluster: its
/// image's, or one its hook makes. A letter and a mark that make one
/// character are that one where the font has it (`_text.nextIn`), so a
/// font with `é` draws `e` and U+0301 before a fallback that has the two.
fn hasEach(gb: *GraphicsBase, font: *const TextFont, cluster: []const u8) bool {
    var at: usize = 0;
    while (at < cluster.len) {
        if (_text.glyphIn(gb, font, _text.nextIn(gb, font, cluster, &at)) == null) return false;
    }
    return true;
}

/// Whether a font that lacks one of the cluster's characters may draw
/// it all the same: a letter and its marks can be one character or
/// several, a space of a set width is the space moved, and a character
/// that is not shown needs no glyph.
fn otherForms(gb: *GraphicsBase, cluster: []const u8) bool {
    const first = utf8.read(cluster);
    if (first.length < cluster.len) return true;
    if (gb.unicode_base.BaseLetter(first.char) != 0) return true;
    return switch (gb.unicode_base.CharClass(first.char)) {
        .space, .format => true,
        // The non-breaking hyphen is drawn with the hyphen.
        else => first.char == 0x2011,
    };
}

/// Whether `font`'s hook shapes the cluster by itself into glyphs the
/// font has: none of them number 0, the glyph of a character it lacks.
fn shapesAlone(gb: *GraphicsBase, font: *const TextFont, cluster: []const u8, scratch: []PlacedGlyph) bool {
    const hook = font.shape orelse return false;
    var request = graphics.ShapeRequest{
        .text = cluster.ptr,
        .length = @intCast(cluster.len),
        .glyphs = scratch.ptr,
        .room = @intCast(scratch.len),
    };
    if (shapeIn(gb, hook, font, &request) != graphics.SHAPE_OK) return false;
    if (request.count > scratch.len) return false;
    for (scratch[0..request.count]) |*glyph| {
        if (glyph.flags & graphics.GLYPHREQ_NUMBER != 0 and glyph.which == 0) return false;
    }
    return true;
}

/// How far the point moves past a glyph: its advance and what the style
/// adds to one, and the spacing after it. A glyph with no advance - a
/// mark on its letter - gets none from the style, and neither does one
/// upright in a column, which the style widens across it.
pub fn stepOf(entry: *const Placed, look: Look) i32 {
    const extra = if (entry.upright) 0 else look.extra;
    return (if (moves(entry)) entry.advance + extra else 0) + entry.spacing;
}

/// Whether a glyph has an advance - in 64ths where it was laid out in
/// them, which may round to no whole pixel.
fn moves(entry: *const Placed) bool {
    return entry.advance != 0 or entry.fine.advance != 0;
}

/// How far the point moves past a glyph in 64ths of a pixel, as
/// `stepOf` counts it before it is rounded: its advance, what the style
/// adds and the spacing, as they were laid out (`Placed.fine`) - or, in
/// a text laid out in whole pixels, those times 64.
fn fineStepOf(entry: *const Placed, look: Look) i32 {
    if (entry.fine.advance == 0 and entry.fine.spacing == 0) return stepOf(entry, look) * 64;
    const extra = if (entry.upright) 0 else look.extra;
    return (if (moves(entry)) entry.fine.advance + extra * 64 else 0) + entry.fine.spacing;
}

/// The room one more glyph takes after `m`: `m` grown by it, as
/// `_text.grow` grows it by a character's glyph. A glyph upright in a
/// column takes its rows along it, and its bold and lean go across.
///
/// INPUTS:
/// - `m` - what the text so far takes.
/// - `entry` - the next glyph.
/// - `look` - how its font's glyphs are put on the line.
pub fn grow(m: Measure, entry: *const Placed, look: Look) Measure {
    var next = m;
    const at = m.width;
    next.width = at + stepOf(entry, look);
    next.exact = m.exact + fineStepOf(entry, look);
    if (entry.upright) {
        next.max_x = @max(next.max_x, next.width);
        if (entry.glyph) |glyph| {
            if (glyph.width != 0 and glyph.rows != 0) {
                const ink_top = at + entry.x + @as(i32, glyph.top) - @as(i32, look.font.image.baseline);
                next.min_x = @min(next.min_x, ink_top);
                next.max_x = @max(next.max_x, ink_top + @as(i32, glyph.rows));
            }
        }
        return next;
    }
    next.max_x = @max(next.max_x, next.width + look.lean);
    if (entry.glyph) |glyph| {
        if (glyph.width != 0 and glyph.rows != 0) {
            const ink_left = at + entry.x + glyph.left;
            next.min_x = @min(next.min_x, ink_left);
            next.max_x = @max(next.max_x, ink_left + @as(i32, glyph.width) + look.smear + look.lean);
        }
    }
    return next;
}

/// What a laid-out text takes on the line of `line` with `style`.
pub fn measure(line: *const TextFont, style: graphics.FontStyle, placed: []const Placed) Measure {
    var look = _text.lookOf(line, line, style);
    var m = Measure{};
    for (placed) |*entry| {
        if (entry.font != look.font) look = _text.lookOf(line, entry.font, style);
        m = grow(m, entry, look);
    }
    return m;
}

/// One cluster of a laid-out text: the bytes it is and how wide its
/// glyphs are together.
const Cluster = struct {
    from: u32,
    to: u32,
    width: i32,
};

/// The clusters of a laid-out text, from left to right.
const Clusters = struct {
    line: *const TextFont,
    style: graphics.FontStyle,
    placed: []const Placed,
    /// The text's length in bytes.
    length: u32,
    look: Look,
    at: usize = 0,

    fn of(line: *const TextFont, style: graphics.FontStyle, placed: []const Placed, length: u32) Clusters {
        return .{ .line = line, .style = style, .placed = placed, .length = length, .look = _text.lookOf(line, line, style) };
    }

    fn next(self: *Clusters) ?Cluster {
        if (self.at >= self.placed.len) return null;
        const mark = self.placed[self.at].cluster;
        // Bytes before the first glyph's - characters that are not
        // shown - are the first cluster's.
        const from = if (self.at == 0) 0 else mark;
        var width: i32 = 0;
        while (self.at < self.placed.len and self.placed[self.at].cluster <= mark) : (self.at += 1) {
            const entry = &self.placed[self.at];
            if (entry.font != self.look.font) self.look = _text.lookOf(self.line, entry.font, self.style);
            width += stepOf(entry, self.look);
        }
        const to = if (self.at < self.placed.len) self.placed[self.at].cluster else self.length;
        return .{ .from = from, .to = @min(@max(to, from), self.length), .width = width };
    }
};

/// How many of the clusters in `text` - what some glyphs are drawn
/// for together - start before byte `limit`.
fn partsBefore(gb: *GraphicsBase, text: []const u8, limit: usize) u32 {
    var parts: u32 = 0;
    var at: usize = 0;
    while (at < text.len and at < limit) : (at = gb.unicode_base.ClusterEnd(text.ptr, text.len, at)) parts += 1;
    return parts;
}

/// The byte in `text` at which its cluster `which` starts.
fn partStart(gb: *GraphicsBase, text: []const u8, which: u32) u32 {
    var parts: u32 = 0;
    var at: usize = 0;
    while (at < text.len) : (at = gb.unicode_base.ClusterEnd(text.ptr, text.len, at)) {
        if (parts == which) return @intCast(at);
        parts += 1;
    }
    return @intCast(text.len);
}

/// How far from the text's start the place before byte `offset` is, in
/// columns: the width of the whole for an offset at or past its end.
///
/// INPUTS:
/// - `gb` - the library.
/// - `line` - the font the text is in.
/// - `style` - the RastPort's style.
/// - `placed` - the text laid out.
/// - `bytes` - the text.
/// - `offset` - the byte.
pub fn xOf(gb: *GraphicsBase, line: *const TextFont, style: graphics.FontStyle, placed: []const Placed, bytes: []const u8, offset: u32) i32 {
    var clusters = Clusters.of(line, style, placed, @intCast(bytes.len));
    var pen: i32 = 0;
    while (clusters.next()) |cluster| {
        if (offset <= cluster.from) return pen;
        if (offset < cluster.to) {
            const text = bytes[cluster.from..cluster.to];
            const parts: i32 = @intCast(partsBefore(gb, text, text.len));
            const before: i32 = @intCast(partsBefore(gb, text, offset - cluster.from));
            return pen + @divTrunc(cluster.width * before, @max(parts, 1));
        }
        pen += cluster.width;
    }
    return pen;
}

/// The byte whose place is nearest column `x` from the text's start:
/// one a cluster starts at, or the text's length.
///
/// INPUTS:
/// - as `xOf`, with `x` for the offset.
pub fn offsetAt(gb: *GraphicsBase, line: *const TextFont, style: graphics.FontStyle, placed: []const Placed, bytes: []const u8, x: i32) u32 {
    var clusters = Clusters.of(line, style, placed, @intCast(bytes.len));
    var pen: i32 = 0;
    while (clusters.next()) |cluster| {
        const text = bytes[cluster.from..cluster.to];
        const parts: i32 = @intCast(partsBefore(gb, text, text.len));
        var part: i32 = 0;
        while (part < parts) : (part += 1) {
            const left = pen + @divTrunc(cluster.width * part, parts);
            const right = pen + @divTrunc(cluster.width * (part + 1), parts);
            // Nearer the part's left edge than its right one.
            if (2 * x < left + right) return cluster.from + partStart(gb, text, @intCast(part));
        }
        pen += cluster.width;
    }
    return @intCast(bytes.len);
}

/// How many bytes of `bytes` - whole clusters from its start, or with
/// `backward` from its end - take no more than `room_w` columns drawn
/// by themselves, and in `room` what they take. Null when the text
/// could not be laid out.
///
/// INPUTS:
/// - `gb` - the library.
/// - `line` - the font the text is in.
/// - `style` - the RastPort's style.
/// - `bytes` - the text, not empty.
/// - `backward` - the piece is taken from the end.
/// - `room_w` - the columns there are; below 0 for any number.
/// - `room` - where the piece's measure goes.
/// - `spacing` - the RastPort's letter and word spacing, put into each
///   piece from its start.
/// - `way` - how the text reads and stands, as `layOut` takes it; with
///   a context, in a font that shapes its text (`wanted`), the pieces
///   are counted as the whole has them (`fitAround`).
pub fn fit(gb: *GraphicsBase, line: *const TextFont, style: graphics.FontStyle, bytes: []const u8, backward: bool, room_w: i32, room: *Measure, spacing: Spacing, way: Way) ?u32 {
    if (way.context.any() and wanted(line)) return fitAround(gb, line, style, bytes, backward, room_w, room, spacing, way);
    const rtl = way.rtl;
    var take: usize = if (room_w < 0) bytes.len else @min(bytes.len, first_take);
    while (true) {
        // A piece of the text that is more than fits, or all of it.
        take = if (backward) bytes.len - boundaryUpTo(gb, bytes, bytes.len - take) else boundaryFrom(gb, bytes, take);
        const piece = if (backward) bytes[bytes.len - take ..] else bytes[0..take];
        const laid = layOut(gb, line, piece.ptr, @intCast(piece.len), way) orelse return null;
        spaceOut(gb.unicode_base, laid.placed, piece, spacing, way);
        const whole = measure(line, style, laid.placed);
        if (room_w < 0 or whole.max_x - whole.min_x <= room_w) {
            free(gb, laid);
            if (take == bytes.len) {
                room.* = whole;
                return @intCast(take);
            }
            take = @min(bytes.len, take * 2);
            continue;
        }
        // Counted in the order the text is read.
        if (rtl) reverseClusters(laid.placed);
        var fits = fitting(line, style, laid.placed, @intCast(piece.len), backward, room_w);
        free(gb, laid);
        room.* = .{};
        while (fits != 0) {
            const part = if (backward) piece[piece.len - fits ..] else piece[0..fits];
            const alone = layOut(gb, line, part.ptr, @intCast(part.len), way) orelse return null;
            spaceOut(gb.unicode_base, alone.placed, part, spacing, way);
            const taken = measure(line, style, alone.placed);
            free(gb, alone);
            if (taken.max_x - taken.min_x <= room_w) {
                room.* = taken;
                break;
            }
            fits = if (backward) fits - @as(u32, @intCast(gb.unicode_base.ClusterEnd(part.ptr, part.len, 0))) else @intCast(lastCluster(gb, part));
        }
        return fits;
    }
}

/// `fit` for a text with the text read before it and after it
/// (`Way.context`, since 0.68): laid out with it once, and a piece of
/// it taken as the whole has it - its clusters as wide, with the
/// spacing, as they are there -, shortened a cluster at a time while
/// what its glyphs draw is wider than `room_w`.
fn fitAround(gb: *GraphicsBase, line: *const TextFont, style: graphics.FontStyle, bytes: []const u8, backward: bool, room_w: i32, room: *Measure, spacing: Spacing, way: Way) ?u32 {
    const laid = layOut(gb, line, bytes.ptr, @intCast(bytes.len), way) orelse return null;
    defer free(gb, laid);
    spaceOut(gb.unicode_base, laid.placed, bytes, spacing, way);
    const whole = measure(line, style, laid.placed);
    if (room_w < 0 or whole.max_x - whole.min_x <= room_w) {
        room.* = whole;
        return @intCast(bytes.len);
    }
    // Counted in the order the text is read.
    if (way.rtl) reverseClusters(laid.placed);
    var fits = fitting(line, style, laid.placed, @intCast(bytes.len), backward, room_w);
    room.* = .{};
    while (fits != 0) {
        const piece = pieceOf(laid.placed, @intCast(bytes.len), fits, backward);
        // Measured in the order it is drawn.
        if (way.rtl) reverseClusters(piece);
        const taken = measure(line, style, piece);
        if (way.rtl) reverseClusters(piece);
        if (taken.max_x - taken.min_x <= room_w) {
            room.* = taken;
            break;
        }
        const part = if (backward) bytes[bytes.len - fits ..] else bytes[0..fits];
        fits = if (backward) fits - @as(u32, @intCast(gb.unicode_base.ClusterEnd(part.ptr, part.len, 0))) else @intCast(lastCluster(gb, part));
    }
    return fits;
}

/// The glyphs of a laid-out text of `length` bytes, in the order it is
/// read, whose clusters are in its first `fits` bytes - with `backward`
/// its last.
fn pieceOf(placed: []Placed, length: u32, fits: u32, backward: bool) []Placed {
    var at: usize = 0;
    if (backward) {
        while (at < placed.len and placed[at].cluster < length - fits) at += 1;
        return placed[at..];
    }
    while (at < placed.len and placed[at].cluster < fits) at += 1;
    return placed[0..at];
}

/// How many bytes of a laid-out text, whole clusters from its start or
/// its end, have advances of no more than `room_w` columns together.
fn fitting(line: *const TextFont, style: graphics.FontStyle, placed: []const Placed, length: u32, backward: bool, room_w: i32) u32 {
    const total = measure(line, style, placed).width;
    var clusters = Clusters.of(line, style, placed, length);
    var pen: i32 = 0;
    var fits: u32 = 0;
    while (clusters.next()) |cluster| {
        if (backward) {
            if (total - pen <= room_w) return length - cluster.from;
            pen += cluster.width;
            continue;
        }
        pen += cluster.width;
        if (pen > room_w) break;
        fits = cluster.to;
    }
    return fits;
}
