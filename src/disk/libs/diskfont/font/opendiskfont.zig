// SPDX-License-Identifier: MIT
//! OpenDiskFont: the nearest font to what is asked for, loaded or scaled
//! as needed.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const utility = sdk.utility;
const fontfile = sdk.diskfont.fontfile;
const TextFont = graphics.TextFont;
const TextAttr = graphics.TextAttr;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _font = @import("_font.zig");
const _face = @import("../outline/_face.zig");
const Contents = _font.Contents;

/// The nearest font to what is asked for, loaded or scaled as needed.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenDiskFont(dfb: *DiskfontBase, text_attr: *const TextAttr) ?*TextFont
/// ```
///
/// SINCE: 1.0, fallback fonts since 1.8, an outline's glyphs made when
/// wanted since 1.9, a variable font's own bold and italic since 1.13,
/// a face by its tags and a size at an em since 1.17, a face's glyphs
/// all made when wanted since 1.18, its features, language and palette
/// since 1.19, a face drawn bolder than its outline since 1.25, its
/// fallbacks asked at the weight and with the synthesis asked since
/// 1.26. LVO -20.
///
/// INPUTS:
/// - `text_attr` - the font's name ("spleen.font", or a path to its
///   contents file), height - in rows, or in points with `FPF_POINTS` -
///   style and flags. A height of 0 is 1. Its `tags` may ask for a face
///   (since 1.17):
///   - `DFA_Weight`, `DFA_Stretch`, `DFA_Italic`, `DFA_Axes` and
///     `DFA_AxisCount` - the face, as `OpenOutlineFontTagList` takes
///     them; the weight is 700 where it is not given and `FSF_BOLD` is
///     asked, italic where `FSF_ITALIC` is;
///   - `DFA_Em` (u32) - the size as the em in 64ths of a pixel, in
///     place of the height;
///   - `DFA_Features` (`[*]const truetypeshaping.Feature`) and
///     `DFA_FeatureCount` (u32) - features its texts are shaped with
///     (since 1.19);
///   - `DFA_Language` (`[*:0]const u8`) - the language they are shaped
///     in, as BCP 47 writes it (since 1.19);
///   - `DFA_Palette` (u32), `DFA_PaletteColours` and
///     `DFA_PaletteColourCount` - the palette its outline is opened in,
///     as `OpenOutlineFontTagList` takes them (since 1.19);
///   - `DFA_Embolden` (bool) - the face drawn bolder than its outline,
///     as Chrome makes a bold the family has no face for (since 1.25);
///   - `DFA_FallbackWeight` (u32) and `DFA_FallbackSynthesis` (u32) -
///     the weight its fallbacks are asked at, `DFA_Weight`'s where it is
///     not given, and the styles (`FSF_BOLD`, `FSF_ITALIC`) that may be
///     made for them, both where it is not given (since 1.26).
///
/// RESULT:
/// The font, open: close it with graphics' `CloseFont`. Null if there is
/// no font of the name, or none that will do - `FPF_DESIGNED` asked for
/// and no size drawn.
///
/// BEHAVIOR:
/// **A face asked by its tags** - any of the `DFA_` tags - is the face
/// `OpenOutlineFontTagList` takes for them: of the outline entries of
/// the family and of its faces' families, the nearest width, then the
/// slant, then the nearest weight, a variable font moved on its axes.
/// It is made at the height in rows, or with `DFA_Em` at that em: the
/// outline rendered so that its em is that many pixels, its ascender
/// and its descender each rounded to whole pixels and the line the two
/// together, as a browser lays out text, so the font's height is the
/// line and not the em. A face made already at that size is the one
/// answered. The font is called by the family's name and described by
/// the `DFA_` tags as it is drawn - its weight, width and slant, its
/// em, its place on its axes, its features, language and palette
/// (`TextFont.tags`), which `AskFont` answers and which open it again,
/// here and with graphics' `OpenFont`. What
/// was asked and is not drawn - a bold the family has no face for - a
/// program draws itself with the soft styles, if it will. A face's
/// image holds no glyph but its missing one (since 1.18): every glyph
/// is made the first time a text draws or measures it, and kept with
/// the face (`TextFont.render`) - a page asks for faces at many sizes
/// and draws a few dozen characters in each. A face's texts are shaped
/// with its features and in its language where its outline has layout
/// tables (since 1.19): its `shape` hook passes them to
/// truetypeshaping.library's `ShapeText`, the features as a face keeps
/// them - of two for one tag and the same characters the later, at most
/// 32 - and the language as the four letters fonts list it under
/// (`languageOf`), so "de" and "de-AT" ask for the one face. A face
/// asked again with features, a language or a palette is the one made
/// with the same ones: the features in the same order with the same
/// values, the palette's colours too. A face asked with `DFA_Embolden`
/// (since 1.25) has each glyph's outline grown outward by half the
/// width of Skia's fake-bold pen at its em - a 24th of the em at 9
/// pixels or less, a 32nd at 36 or more, in between the share between
/// the two -, mitred, as its glyphs are made, and filled as
/// truetype.library fills one: its advances, its line and its measures
/// are the face's own. It is a face of its own, described by the tag
/// and found again only by a request with it, and its image says it is
/// bold (since 1.26); a font of pictures is drawn as it is. A face falls
/// back to the families' regular faces - those nearest 400, as
/// fontconfig gives Chrome a family's face for a character (since
/// 1.27; the faces nearest the weight asked in 1.26) -, each drawn
/// bolder where the weight its text was asked at (`DFA_FallbackWeight`,
/// since 1.26) is 600 or more, bold may be made (`DFA_FallbackSynthesis`)
/// and the face taken is lighter than 600, as Chrome falls back; a fallback says
/// it is drawn in the styles it is asked in that may not be made for it,
/// so graphics draws neither bold nor italic of the line's over it. A
/// face asked with a fallback weight or synthesis is described by them
/// where they are not the defaults, and found again only by a request
/// that asks the same. graphics' text calls draw
/// a face like any font; a program that reads a font's image itself
/// asks without tags, and is given a size whose image is whole. A
/// family with no outline at all is opened as below, its bold and
/// italic asked as styles - a weight of 600 or more is bold - and at
/// the em's whole pixels in rows, and drawn as it is where it is asked
/// bolder. Other tags are not read.
///
/// **A font in memory that matches perfectly is answered at once**,
/// unless it is a face made by its tags: a request without them is never
/// answered with one.
///
/// **Bold and italic are the family's own faces where it has them.**
/// Asked for `FSF_BOLD` or `FSF_ITALIC`, the faces installed beside the
/// family - `go-bolditalic.font`, `go-bold.font`, `go-italic.font` beside
/// `go.font`, each only for styles asked - are tried first, the one
/// drawing the most of them first, and opened as the families they are.
/// A face is drawn in its styles, so graphics' soft styles draw only what
/// it lacks: bold-italic asked of a family with only a bold face is that
/// face, leaned.
///
/// Otherwise the family's contents file is read - `FONTS:<name>`, or the
/// name as given when it has a ':' - and:
///
/// - **A family with an outline** (a TrueType or OpenType file) takes a
///   size drawn at exactly the height and style asked when it has one,
///   then a size
///   of the outline already in memory at that height, and otherwise has
///   truetype.library render the outline at that height - at any height,
///   and with `FPF_DESIGNED` too, since it is drawn and not scaled. Of
///   several outline entries - a variable font is listed once for each
///   style it has, each a place on its axes, and a directory may hold a
///   file a style - the one nearest the bold and italic asked is taken:
///   one drawn in no style that was not asked, then the one drawn in the
///   most of what was. A size rendered is in the styles its entry says,
///   so the soft styles draw only what the entry lacks: bold asked of a
///   variable font is the font at its bold weight, not the regular one
///   thickened. Its image holds Latin, Greek, Cyrillic, punctuation, currency,
///   the letterlike symbols and box drawing; any other character the
///   outline has a glyph for is rendered the first time it is drawn or
///   measured, and kept with the size (`TextFont.render`).
/// - **Without `FPF_DESIGNED`**, a source is looked for at the height
///   asked, then twice it, then half it (when even), in memory first and
///   then among the family's sizes, the style asked for or one with
///   underline, then bold, then italic let go, since the soft styles can
///   draw those. Failing all of that, the nearest size by `WeighTAMatch`.
///   A source of another height is scaled to the height asked
///   (`NewScaledDiskFont`), and the scaled font kept like a loaded one.
/// - **With `FPF_DESIGNED`**, the nearest size drawn, by `WeighTAMatch`,
///   whether in memory or on the disk: never a scaled one.
///
/// A size read from the disk must be a whole font file (checked and
/// sound); one that is not is passed over for the next best. Fonts are
/// loaded one at a time, whoever asks.
///
/// **A font made here is given its fallback fonts** (`TextFont.fallback`):
/// the families `ENV:Sys/font.prefs` names under `FALLBACK`, each opened
/// at the font's own height as this call opens a family without
/// `FPF_DESIGNED` - loaded, rendered or scaled - and chained in the
/// order written, so graphics' text calls take a character the font has
/// no glyph for from the first of them that has one. A family of the
/// list is itself given the families after it. A face's fallbacks are
/// faces at its size, with its features and language. A family that is not
/// installed, cannot be had at the height, or is in memory as a font a
/// program added, is passed over; a font of the ROM's at the height is
/// taken as it is, and ends the chain. The file is read at each call
/// that makes a font, and a font in memory keeps the chain it was made
/// with: a changed list is seen in fonts made after it.
///
/// CONTEXT:
/// - Waits: yes: for the disk, and for another task loading.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Process, since it reads files.
///
/// OWNERSHIP:
/// The font is the library's; the caller holds it open until
/// `CloseFont`. Once nobody holds it, it stays loaded for the next caller
/// until memory runs short. A font another one falls back to stays
/// loaded for as long as that one, opened by anybody or not. A size
/// rendered from an outline keeps the outline open - its font file
/// in memory, one for all the sizes made from it and for every style
/// of a variable font - for as long as the size is loaded. The tags are
/// read during the call only; the font's own are the library's, for as
/// long as the font is open.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `graphics.library/OpenFont`, `graphics.library/WeighTAMatch`,
/// `graphics.library/Text`, `AvailFonts`, `NewScaledDiskFont`
///
/// EXAMPLES:
/// ```zig
/// const want = sdk.graphics.TextAttr{ .name = "spleen.font", .y_size = 16 };
/// const font = dfb.OpenDiskFont(&want) orelse return error.NoFont;
/// defer gb.CloseFont(font);
/// ```
pub fn OpenDiskFont(dfb: *DiskfontBase, text_attr: *const TextAttr) ?*TextFont {
    const gb = dfb.graphics_base;
    const dl = dfb.dos_base;
    const sys = dfb.sys_base;
    const ub = dfb.utility_base;

    var want = text_attr.*;
    // In rows from here on: every size found, loaded or scaled is rows.
    want.y_size = @intCast(gb.FontRows(text_attr));
    want.flags &= ~graphics.FPF_POINTS;
    want.name = dl.FilePart(text_attr.name);
    // The tags are read here and nowhere else: what is weighed from here
    // on has none, as a size from the disk has none.
    want.tags = null;
    if (want.y_size == 0) want.y_size = 1;

    sys.ObtainSemaphore(&dfb.load_lock);
    defer sys.ReleaseSemaphore(&dfb.load_lock);
    // The fallback families are read again by the first font this call
    // makes: font.prefs may have changed since the last.
    dfb.fallbacks_read = false;

    const tags = text_attr.tags;
    if (asksFace(ub, tags)) {
        const asked = _face.askedOf(ub, tags, text_attr.style);
        const em: u32 = @intCast(@min(ub.GetTagData(diskfont.DFA_Em, 0, tags), ~truetype.TTSIZE_EM));
        const size = if (em != 0) truetype.TTSIZE_EM | em else want.y_size;
        if (_face.openNearest(dfb, text_attr.name, &asked)) |held| return _font.faceAt(dfb, held, want.name, size, &asked);
        // A font added from memory is that font or none.
        if (asked.data != null) return null;
        // A family of bitmaps alone: the face's bold and italic are
        // styles, and the em whole pixels.
        if (asked.weight >= 600) want.style |= graphics.FSF_BOLD;
        if (asked.italic) want.style |= graphics.FSF_ITALIC;
        if (em != 0) want.y_size = @intCast(@max(1, @min(0xFFFF, (em + 32) / 64)));
    }

    if (want.style & face_styles != 0) {
        if (openPlain(dfb, &want)) |font| {
            if (weightOf(dfb, &want, font) == graphics.MAXFONTMATCHWEIGHT) return font;
            gb.CloseFont(font);
        }
        if (openFace(dfb, &want, text_attr.name)) |font| return font;
    }
    return openFamily(dfb, &want, text_attr.name);
}

/// Whether `tags` ask for a face: a weight, a width, a slant, values on
/// axes, features, a language, a palette, a font added from memory, a
/// face drawn bolder (since 1.25), or a size at an em.
fn asksFace(ub: *sdk.interface.utility.UtilityBase, tags: ?[*]const utility.TagItem) bool {
    if (tags == null) return false;
    for (_face.face_tags) |tag| {
        if (ub.FindTagItem(tag, tags) != null) return true;
    }
    return ub.FindTagItem(diskfont.DFA_Em, tags) != null;
}

/// The family `name` as a face like `asked`, at `size` - rows, or
/// `TTSIZE_EM` and an em - as `OpenDiskFont` makes one; a family of
/// bitmaps alone at `rows`, as `openFamily` opens it. The caller holds
/// the load lock.
pub fn openFamilyFace(dfb: *DiskfontBase, name: [*:0]const u8, asked: *const _face.Asked, size: u32, rows: u16) ?*TextFont {
    const family = dfb.dos_base.FilePart(name);
    if (_face.openNearest(dfb, name, asked)) |held| return _font.faceAt(dfb, held, family, size, asked);
    const want = TextAttr{ .name = family, .y_size = rows };
    return openFamily(dfb, &want, name);
}

/// What graphics' `OpenFont` finds for `want`, a request of a name, a
/// height and styles, unless it is a face made by its tags: such a font
/// is weighed with the rest, and stands in for none of them.
fn openPlain(dfb: *DiskfontBase, want: *const TextAttr) ?*TextFont {
    const gb = dfb.graphics_base;
    const font = gb.OpenFont(want) orelse return null;
    if (font.tags == null) return font;
    gb.CloseFont(font);
    return null;
}

/// The styles a family may have faces of its own for.
pub const face_styles = graphics.FSF_BOLD | graphics.FSF_ITALIC;

/// A face of a family: what its name has after the family's, and the
/// styles it is drawn in. The one drawing the most styles first.
pub const Face = struct { suffix: []const u8, style: graphics.FontStyle };
pub const faces = [_]Face{
    .{ .suffix = "-bolditalic", .style = graphics.FSF_BOLD | graphics.FSF_ITALIC },
    .{ .suffix = "-bold", .style = graphics.FSF_BOLD },
    .{ .suffix = "-italic", .style = graphics.FSF_ITALIC },
};

/// The family's own face for the styles `want` asks, opened as the family
/// it is; null when none is installed. `name` is the family's as given.
fn openFace(dfb: *DiskfontBase, want: *const TextAttr, name: [*:0]const u8) ?*TextFont {
    for (faces) |face| {
        if (want.style & face.style != face.style) continue;
        var face_name: [256:0]u8 = @splat(0);
        if (!faceName(name, face.suffix, &face_name)) continue;
        var ask = want.*;
        ask.name = dfb.dos_base.FilePart(&face_name);
        if (openFamily(dfb, &ask, &face_name)) |font| return font;
    }
    return null;
}

/// `name` with `suffix` before its ".font": "FONTS:go.font" and "-bold"
/// make "FONTS:go-bold.font". False when it does not end in ".font" or
/// the result does not fit.
pub fn faceName(name: [*:0]const u8, suffix: []const u8, into: *[256:0]u8) bool {
    const ending = ".font";
    var len: usize = 0;
    while (name[len] != 0) len += 1;
    if (len < ending.len or len + suffix.len >= into.len) return false;
    const stem = len - ending.len;
    for (name[stem..len], ending) |have, expected| {
        if (have | 0x20 != expected) return false;
    }
    @memcpy(into[0..stem], name[0..stem]);
    @memcpy(into[stem..][0..suffix.len], suffix);
    @memcpy(into[stem + suffix.len ..][0..ending.len], name[stem..len]);
    into[len + suffix.len] = 0;
    return true;
}

/// The nearest font to `want` of the family whose name, as given, is
/// `name`: from memory, its drawn sizes, its outline, or scaled. The
/// caller holds the load lock.
pub fn openFamily(dfb: *DiskfontBase, want: *const TextAttr, name: [*:0]const u8) ?*TextFont {
    const gb = dfb.graphics_base;

    var ram = openPlain(dfb, want);
    var ram_weight = weightOf(dfb, want, ram);
    if (ram_weight == graphics.MAXFONTMATCHWEIGHT) return ram;

    var path: [256:0]u8 = @splat(0);
    contentsPath(dfb, name, &path);
    var contents = _font.readContents(dfb, &path);
    defer contents.free(dfb);

    // A family with an outline: a size drawn at exactly this height and
    // style as drawn; a size of the outline in memory at this height,
    // which rendering again would only make twice; any other made from
    // the outline at this height. Of several outlines, the one nearest
    // the style asked.
    if (outlineOf(&contents, want.style)) |outline| {
        if (openExactOnDisk(dfb, want, &contents)) |font| {
            if (ram) |held| gb.CloseFont(held);
            return font;
        }
        if (ram) |held| {
            if (held.image.height == want.y_size and held.image.style & drawn_styles == outline.style & drawn_styles) return held;
        }
        if (_font.renderOutline(dfb, &path, &contents, outline, want.name, want.y_size)) |font| {
            if (ram) |held| gb.CloseFont(held);
            return font;
        }
    }

    if (want.flags & graphics.FPF_DESIGNED != 0) {
        return openWeighed(dfb, want, &contents, ram, ram_weight);
    }

    if (ram) |font| gb.CloseFont(font);
    const source = scaleSource(dfb, want, &contents) orelse blk: {
        var designed = want.*;
        designed.flags |= graphics.FPF_DESIGNED;
        ram = openPlain(dfb, &designed);
        ram_weight = weightOf(dfb, &designed, ram);
        break :blk openWeighed(dfb, &designed, &contents, ram, ram_weight);
    } orelse return null;
    if (source.image.height == want.y_size) return source;

    const scaled = _base.iface(dfb).NewScaledDiskFont(source, want) orelse return source;
    gb.CloseFont(source);
    return _font.addAndOpen(dfb, _font.recordOf(scaled));
}

/// How well an open font matches, 0 for none.
fn weightOf(dfb: *DiskfontBase, want: *const TextAttr, font: ?*TextFont) i32 {
    const found = font orelse return 0;
    const attr = _font.attrOf(found);
    return dfb.graphics_base.WeighTAMatch(want, &attr, attr.tags);
}

/// "FONTS:<name>", or the name itself when it names a place.
pub fn contentsPath(dfb: *DiskfontBase, name: [*:0]const u8, path: *[256:0]u8) void {
    var i: usize = 0;
    var placed = false;
    while (name[i] != 0) : (i += 1) {
        if (name[i] == ':') placed = true;
    }
    if (placed) {
        copy(path, name);
        return;
    }
    copy(path, sdk.diskfont.FONTSNAME);
    _ = dfb.dos_base.AddPart(path, name, path.len);
}

fn copy(to: *[256:0]u8, from: [*:0]const u8) void {
    var i: usize = 0;
    while (from[i] != 0 and i < to.len) : (i += 1) to[i] = from[i];
    to[i] = 0;
}

/// The styles that must agree for a font to stand in exactly: the ones
/// the font is drawn with.
const drawn_styles = graphics.FSF_UNDERLINED | graphics.FSF_BOLD | graphics.FSF_ITALIC;

/// A font at exactly `want`'s height and drawn styles: in memory, then
/// among the family's sizes. `scale_ok` lets a scaled font in memory
/// count.
fn openExact(dfb: *DiskfontBase, want: *const TextAttr, contents: *Contents, scale_ok: bool) ?*TextFont {
    const gb = dfb.graphics_base;
    var ask = want.*;
    if (!scale_ok) ask.flags |= graphics.FPF_DESIGNED;
    if (openPlain(dfb, &ask)) |font| {
        if (font.image.height == want.y_size and font.image.style & drawn_styles == want.style & drawn_styles) return font;
        gb.CloseFont(font);
    }
    for (contents.entries()) |*entry| {
        if (entry.y_size != want.y_size) continue;
        if (entry.style & drawn_styles != want.style & drawn_styles) continue;
        if (loadEntry(dfb, contents, entry, want.name)) |font| return font;
    }
    return null;
}

/// The family's outline entry nearest the bold and italic of `style`,
/// if it has one: an entry drawn in no style that is not asked before
/// one that is, then the one drawn in the most of what is asked, so
/// that the soft styles only ever add. Of two alike, the first.
pub fn outlineOf(contents: *const Contents, style: graphics.FontStyle) ?*const fontfile.FontContents {
    const asked = style & face_styles;
    var best: ?*const fontfile.FontContents = null;
    var best_extra: u32 = 0;
    var best_drawn: u32 = 0;
    for (contents.entries()) |*entry| {
        if (entry.outline == 0) continue;
        const has = entry.style & face_styles;
        const extra: u32 = @popCount(has & ~asked);
        const drawn: u32 = @popCount(has & asked);
        if (best != null and (extra > best_extra or (extra == best_extra and drawn <= best_drawn))) continue;
        best = entry;
        best_extra = extra;
        best_drawn = drawn;
    }
    return best;
}

/// A size on the disk at exactly `want`'s height and drawn styles.
fn openExactOnDisk(dfb: *DiskfontBase, want: *const TextAttr, contents: *Contents) ?*TextFont {
    for (contents.entries()) |*entry| {
        if (entry.outline != 0 or entry.y_size != want.y_size) continue;
        if (entry.style & drawn_styles != want.style & drawn_styles) continue;
        if (loadEntry(dfb, contents, entry, want.name)) |font| return font;
    }
    return null;
}

/// A source to scale from: the height asked, twice it, half it, each
/// with the styles asked and then fewer.
fn scaleSource(dfb: *DiskfontBase, want: *const TextAttr, contents: *Contents) ?*TextFont {
    var ask = want.*;
    while (true) {
        ask.y_size = want.y_size;
        if (openExact(dfb, &ask, contents, true)) |font| return font;
        ask.y_size = want.y_size *| 2;
        if (openExact(dfb, &ask, contents, false)) |font| return font;
        if (want.y_size % 2 == 0) {
            ask.y_size = want.y_size / 2;
            if (openExact(dfb, &ask, contents, false)) |font| return font;
        }
        // A style the soft styles can draw is let go, one at a time.
        if (ask.style & graphics.FSF_UNDERLINED != 0) {
            ask.style &= ~graphics.FSF_UNDERLINED;
        } else if (ask.style & graphics.FSF_BOLD != 0) {
            ask.style &= ~graphics.FSF_BOLD;
        } else if (ask.style & graphics.FSF_ITALIC != 0) {
            ask.style &= ~graphics.FSF_ITALIC;
        } else {
            return null;
        }
    }
}

/// The heaviest of `ram` and the family's sizes against `want`; a size
/// heavier than the font in memory is loaded, and one that will not load
/// passed over for the next.
fn openWeighed(dfb: *DiskfontBase, want: *const TextAttr, contents: *Contents, ram: ?*TextFont, ram_weight: i32) ?*TextFont {
    const gb = dfb.graphics_base;
    const entries = contents.entries();
    var failed: [64]bool = @splat(false);
    while (true) {
        var best: ?usize = null;
        var best_weight = ram_weight;
        for (entries, 0..) |*entry, i| {
            if (i < failed.len and failed[i]) continue;
            const attr = TextAttr{
                .name = want.name,
                .y_size = entry.y_size,
                .style = entry.style,
                .flags = entry.flags | graphics.FPF_DISKFONT,
            };
            const weight = gb.WeighTAMatch(want, &attr, null);
            if (weight > best_weight) {
                best = i;
                best_weight = weight;
            }
        }
        const i = best orelse return ram;
        if (loadEntry(dfb, contents, &entries[i], want.name)) |font| {
            if (ram) |held| gb.CloseFont(held);
            return font;
        }
        if (i >= failed.len) return ram;
        failed[i] = true;
    }
}

/// An entry of the contents file, loaded.
fn loadEntry(dfb: *DiskfontBase, contents: *Contents, entry: *const fontfile.FontContents, name: [*:0]const u8) ?*TextFont {
    return _font.loadSize(dfb, contents.dir, @ptrCast(&entry.path), name);
}
