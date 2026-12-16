// SPDX-License-Identifier: MIT
//! A font diskfont.library holds, and what it does with it.
//!
//! **A font is one allocation**: a `DiskFont` record - the `TextFont`
//! first, then the link on the library's own list and the family's name
//! the TextFont is known by - and the image right after it, as it was
//! read from its size file or made by the scaler. Freeing the font is one
//! FreeVec, and because the TextFont comes first, FreeVec of the TextFont
//! is the same thing - which is how a caller frees what NewScaledDiskFont
//! gave it.
//!
//! Fonts nobody holds stay loaded, for the next OpenDiskFont to find in
//! memory, until memory runs short: the library's low-memory handler then
//! frees one at a time, for as long as the allocation that ran short
//! needs - and then the outlines nobody holds (`outline/_outline.zig`).
//!
//! **A font falls back to the families `font.prefs` names** under
//! FALLBACK: as a record is made, `fallbackOf` opens those families at
//! the record's height and sets the first that opens as the TextFont's
//! `fallback`, before graphics has the font. A family of the list is
//! given the families after it, so the fonts of one height are one chain
//! in the list's order and no font comes back to itself. A font that
//! another falls back to is kept for as long as that other is: `freeOne`
//! passes it by.
//!
//! **A size made from an outline holds more than its image** (since
//! 1.9). The image has the characters of `outline_ranges`, rendered as
//! the size is made. The record keeps the outline open - its TrueType
//! file in memory, shared by every size made from it - and gives the
//! TextFont a `render` hook, `makeGlyph`: graphics asks it for a glyph
//! the image lacks the first time one is drawn or measured, by its
//! character or by its number in the outline, and keeps what it
//! renders. The hook runs on the task that draws, so it takes no lock of
//! the library's and reads no file: the outline it renders from is the
//! record's for as long as graphics has the font.
//!
//! **A size made from an outline with layout tables shapes its text**
//! (since 1.10). Where the outline has a `GSUB`, `GPOS` or `kern` table
//! and truetypeshaping.library opens, the record gives the TextFont a
//! `shape` hook as well, `shapeText`: graphics hands it each text the
//! font draws or measures, and it answers the glyphs the library's
//! `ShapeText` makes of the text, their advances and offsets brought
//! from the outline's units to the size's pixels by the measure the
//! image's own advances were rounded with. It runs where `makeGlyph`
//! runs and under the same terms; the library it calls was opened as
//! the size was made, under the load lock. An outline without such
//! tables, and every outline while the library is not to be had, draws
//! a glyph for each character.
//!
//! **A face of a family is a size too** (since 1.17). Asked by its
//! weight, width and slant (`DFA_` tags), it is made from the outline of
//! the face CSS takes (`outline/_face.zig`), at whole rows or at an em,
//! and described by the same tags as it is drawn (`TextFont.tags`): the
//! record keeps them, and graphics weighs them, so `OpenFont` finds the
//! face by its description and no plain request is answered with it. Its
//! hooks render and shape at the size it was made at, and its fallbacks
//! are faces like it, at its size.
//!
//! **A size answers in 64ths of a pixel when asked** (since 1.22).
//! graphics.library 0.67 asks a hook for the measures of a text set
//! from advances finer than a pixel (`SHAPEREQ_64THS`,
//! `RPTAG_FractionalText`): `shapeText` then answers each advance and
//! each offset as the outline's units times the size's scale in 64ths,
//! not rounded to whole pixels, and says so (`SHAPEREQ_IN_64THS`). An
//! older graphics' request has no such field, and is answered in whole
//! pixels.
//!
//! **A size shapes a column as well** (since 1.20). graphics asks the
//! hook for a stretch set upright in a column of vertical text with
//! `TEXTDIR_TOP_TO_BOTTOM`, and the hook has truetypeshaping shape it
//! down the column: the font's forms for a column, the advances down
//! it, the places from its middle line.
//!
//! **A face is asked with how it shapes and paints** (since 1.19): the
//! features its texts are shaped with and their language, which its
//! `shape` hook passes on, and the palette its outline is opened in. The
//! features and the language are kept behind its image, in the record's
//! allocation, and a face is found again by them as they are - the
//! features in their order, the language by the four letters it comes
//! to -, by the outline for the palette. Its fallbacks are shaped with
//! the same features and language, in their own palettes.
//!
//! **A face renders nothing ahead** (since 1.18): its image holds its
//! missing glyph alone, and its hook makes each glyph the first time a
//! text wants it. A page asks for faces at many sizes and draws a few
//! dozen characters in each, and a face's fallbacks - one for each
//! family of the list, at each size - for what the face lacks, a few
//! characters if any: an image of `outline_ranges` is a thousand glyphs
//! made for each. Only a request by tags is answered with a face, and
//! such a request draws through graphics, which asks the hook; a plain
//! request - a program that reads a font's image itself - is given a
//! size of the family's own, its image whole.

const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const graphics = sdk.graphics;
const utility = sdk.utility;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const truetypeshaping = sdk.truetypeshaping;
const utf8 = utility.utf8;
const fontimage = graphics.fontimage;
const fontfile = sdk.diskfont.fontfile;
const TextFont = graphics.TextFont;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _outline = @import("../outline/_outline.zig");
const _face = @import("../outline/_face.zig");
const _data = @import("../data/_data.zig");
const opendiskfont = @import("opendiskfont.zig");
const _bolder = @import("_bolder.zig");
const _embolden = @import("_embolden.zig");
const font_prefs = sdk.prefs.font;

/// How long a family's name may be, ".font" and the NUL included.
pub const MAXFONTNAME = 32;

/// A font the library made: the TextFont, its link on the library's
/// list, the outline it was rendered from, its name. The image follows
/// the record.
pub const DiskFont = extern struct {
    font: TextFont,
    link: exec.Node = .{},
    /// The outline a size was rendered from, held for as long as the
    /// record is; null for a size read from its file or scaled.
    outline: ?*diskfont.OutlineFont = null,
    /// What `font.render` points at when there is an outline: graphics
    /// calls `makeGlyph` through it.
    hook: utility.Hook = .{},
    /// What `font.shape` points at when the outline has layout tables:
    /// graphics calls `shapeText` through it.
    shaper: utility.Hook = .{},
    /// What one of the outline's units is in pixels at the size, as
    /// truetype.library scaled the image. Set with `shaper`.
    scale: f32 = 0,
    /// The size the outline is rendered at, in the form truetype.library
    /// takes it: rows, or `TTSIZE_EM` and the em in 64ths of a pixel.
    /// 0 for a size read from its file or scaled.
    size: u32 = 0,
    /// A face drawn bolder than its outline (since 1.25,
    /// `DFA_Embolden`): how far each edge of a glyph moves out, in
    /// pixels - half Skia's pen at its em -, 0 for a size drawn as its
    /// outline is; where a glyph's points go at the size, as
    /// truetype.library puts them; and the most verbs and points a
    /// glyph's outline is read in - 0 for a font of pictures, drawn as it
    /// is (`_bolder.zig`).
    bolder: f32 = 0,
    fit: _embolden.Fit = .{},
    segment_room: [2]u32 = .{ 0, 0 },
    /// The weight a face's fallbacks are asked at, and the styles that
    /// may be made for them (since 1.26, `DFA_FallbackWeight` and
    /// `DFA_FallbackSynthesis`); 0 for a size that is no face.
    fallback_weight: u16 = 0,
    fallback_synthesis: graphics.FontStyle = _face.synthesis_all,
    /// A face's description, which `font.tags` points at (since 1.17):
    /// its weight, its width and its slant as drawn, its em, its place
    /// on a variable font's axes, its features, language and palette.
    face: [face_items]utility.TagItem = @splat(.{}),
    /// What a face's texts are shaped with (since 1.19): its features,
    /// `feature_count` of them and an entry of tag 0 after them, and its
    /// language as asked and as the four letters fonts list it under;
    /// both behind the image.
    features: ?[*]const truetypeshaping.Feature = null,
    feature_count: u32 = 0,
    language: u32 = truetypeshaping.TTS_LANGUAGE_DEFAULT,
    language_text: ?[*:0]const u8 = null,
    /// The family's name, "spleen.font"; `font.node.name` points here.
    name: [MAXFONTNAME]u8 = @splat(0),
};

/// How many tags describe a face, the last `TAG_DONE`.
const face_items = 17;

/// What a face is made as beyond its outline, its size and how it
/// shapes: drawn bolder than its outline (since 1.25), the styles it
/// says it is drawn in besides its entry's (`_face.marksOf`, since
/// 1.26), and how its fallbacks are asked (since 1.26).
pub const Made = struct {
    bolder: bool = false,
    marks: graphics.FontStyle = 0,
    fallback_weight: u16 = 0,
    fallback_synthesis: graphics.FontStyle = _face.synthesis_all,

    /// What a size of `held`, the face taken for `asked`, is made as.
    pub fn of(asked: *const _face.Asked, held: *const diskfont.OutlineFont) Made {
        const bolder = _face.bolderOf(asked, held);
        return .{
            .bolder = bolder,
            .marks = _face.marksOf(asked, bolder),
            .fallback_weight = asked.fallback_weight,
            .fallback_synthesis = asked.fallback_synthesis,
        };
    }
};

/// The most features a face keeps.
pub const most_features = 32;

/// How a face shapes its texts (since 1.19): the features, as a face
/// keeps them, and the language as it was asked.
pub const Shaping = struct {
    features: []const truetypeshaping.Feature = &.{},
    language: []const u8 = "",
};

/// The features of `asked` as a face keeps them, in `into`: of two for
/// one tag and the same characters the later, in the place of the
/// earlier; past `most_features` the rest passed over, and an entry of
/// tag 0 passed over too.
pub fn keptFeatures(asked: []const truetypeshaping.Feature, into: *[most_features]truetypeshaping.Feature) []const truetypeshaping.Feature {
    var count: usize = 0;
    for (asked) |feature| {
        if (feature.tag == 0) continue;
        const twice = for (into[0..count]) |*kept| {
            if (kept.tag == feature.tag and kept.first == feature.first and kept.last == feature.last) break kept;
        } else null;
        if (twice) |kept| {
            kept.value = feature.value;
        } else if (count < most_features) {
            into[count] = feature;
            count += 1;
        }
    }
    return into[0..count];
}

/// Whether a record shapes with `features`, the same ones in the same
/// order, in `language`'s four letters.
fn sameShaping(record: *const DiskFont, features: []const truetypeshaping.Feature, language: u32) bool {
    if (record.language != language or record.feature_count != features.len) return false;
    const own = record.features orelse return features.len == 0;
    for (own[0..record.feature_count], features) |a, b| {
        if (a.tag != b.tag or a.value != b.value or a.first != b.first or a.last != b.last) return false;
    }
    return true;
}

/// The record's features and language as `Shaping`, for a face like
/// it.
pub fn shapingOf(record: *const DiskFont) Shaping {
    var shaping: Shaping = .{};
    if (record.features) |features| shaping.features = features[0..record.feature_count];
    if (record.language_text) |text| {
        var length: usize = 0;
        while (text[length] != 0) length += 1;
        shaping.language = text[0..length];
    }
    return shaping;
}

comptime {
    // The image starts right after the record, and wants 4-byte alignment.
    if (@sizeOf(DiskFont) % 4 != 0) @compileError("DiskFont is not a whole number of longwords");
}

/// A record and room for an image of `size` bytes after it, the name set
/// and the TextFont pointed at the image; null without memory.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `name` - the family's name; cut to fit.
/// - `size` - the image's size.
pub fn newRecord(dfb: *DiskfontBase, name: [*:0]const u8, size: u32) ?*DiskFont {
    return newRecordWith(dfb, name, size, 0);
}

/// The same, with `extra` bytes behind the image, from `extraArea`.
fn newRecordWith(dfb: *DiskfontBase, name: [*:0]const u8, size: u32, extra: u32) ?*DiskFont {
    // The font is on the system's list until it is flushed: the system's, not
    // the task's that opened it first.
    const memory = dfb.sys_base.AllocVec(@sizeOf(DiskFont) + extraAt(size) + extra, exec.MEMF_ANY | exec.MEMF_SYSTEM) orelse return null;
    const record: *DiskFont = @ptrCast(@alignCast(memory));
    record.* = .{ .font = .{ .image = @ptrCast(imageArea(record)) } };
    var i: usize = 0;
    while (name[i] != 0 and i < MAXFONTNAME - 1) : (i += 1) record.name[i] = name[i];
    record.font.node.name = @ptrCast(&record.name);
    return record;
}

/// Where a record's image goes.
pub fn imageArea(record: *DiskFont) [*]align(4) u8 {
    const bytes: [*]align(4) u8 = @ptrCast(record);
    return bytes + @sizeOf(DiskFont);
}

/// How far past the image's start what follows an image of `size` bytes
/// goes.
fn extraAt(size: u32) u32 {
    return (size + 7) & ~@as(u32, 7);
}

/// Where what follows an image of `size` bytes goes.
fn extraArea(record: *DiskFont, size: u32) [*]align(8) u8 {
    return @alignCast(imageArea(record) + extraAt(size));
}

/// The record a TextFont of the library's is the start of.
pub fn recordOf(font: *TextFont) *DiskFont {
    return @fieldParentPtr("font", font);
}

/// A font's own description, as it is opened again: its name, height,
/// drawn styles, its flags with where it came from, and its tags.
pub fn attrOf(font: *const TextFont) graphics.TextAttr {
    return .{
        .name = font.node.name orelse "",
        .y_size = font.image.height,
        .style = font.image.style,
        .flags = font.image.flags | font.flags,
        .tags = font.tags,
    };
}

/// A record just made, put on graphics' list and the library's, and
/// opened for the caller. The caller holds the load lock.
///
/// RESULT:
/// The font, open; null if graphics refused it, and then the record is
/// freed.
pub fn addAndOpen(dfb: *DiskfontBase, record: *DiskFont) ?*TextFont {
    const gb = dfb.graphics_base;
    // Set before graphics has the font, and never again: whoever draws
    // with it reads the chain without a lock.
    const fallback = fallbackOf(dfb, record);
    record.font.fallback = fallback;
    if (!gb.AddFont(&record.font)) {
        if (fallback) |held| gb.CloseFont(held);
        freeRecord(dfb, record);
        return null;
    }
    dfb.sys_base.AddTail(&dfb.fonts, &record.link);
    // The record on the library's list keeps the font it falls back to
    // from here on, so the open that kept it until now is given back.
    if (fallback) |held| gb.CloseFont(held);
    // Its own description weighs perfectly against it, so this opens it -
    // or one exactly like it that was there first.
    const attr = attrOf(&record.font);
    return gb.OpenFont(&attr);
}

/// A record on no list, freed, and the outline it held given back. The
/// caller holds the load lock.
fn freeRecord(dfb: *DiskfontBase, record: *DiskFont) void {
    if (record.outline) |held| _outline.close(held);
    dfb.sys_base.FreeVec(record);
}

/// The font a record's font falls back to: of the families `font.prefs`
/// names under FALLBACK - those after the record's own family, if it is
/// one of them - the first that opens at the record's height as a font of
/// the library's. The caller holds the load lock.
///
/// The families are opened from the last to the first, so each is in
/// memory, with its own fallback set, by the time the one before it is
/// made and asks for it: making a family as a fallback goes one level
/// into this function, however many families there are. Only a family
/// scaled from a size of another height goes further, for that size's
/// own fallbacks.
///
/// A family that opens at another height (a scaler without memory), or
/// as a font a program added under the same name, is passed over: the
/// first would not sit on the line, and the second the library could not
/// keep. A font of the ROM's at the height is taken: graphics keeps it
/// for good. It falls back to nothing, so the chain ends with it,
/// whatever the list names after it.
///
/// A face's fallbacks are faces too (since 1.17): of each family the
/// face nearest the weight, the width and the slant the record is drawn
/// in, made at the record's size - at its em, whatever line the
/// family's own ascender and descender make there -, shaped with its
/// features and in its language (since 1.19), in its own first palette. A family of bitmaps
/// alone is opened at the record's height, as for any other font.
///
/// A face's fallbacks are asked at the weight its text was asked at
/// (since 1.26, `DFA_FallbackWeight`), as Chrome 159 falls back on Linux
/// (`FontCache::PlatformFallbackFontForCharacter`): of each family the
/// face nearest 400 - fontconfig is asked for the character alone, and
/// gives a family's regular face whatever the text's weight (since
/// 1.27) -, drawn bolder where the text's weight is 600 or more, bold
/// may be made (`DFA_FallbackSynthesis`) and the face taken is lighter
/// than 600: a bold Armenian, Devanagari or Arabic text is drawn in the
/// regular face made bold, its advances the regular's, not in the
/// family's bold face. They are asked the same way in their turn, and a
/// fallback says it is drawn in the styles it is asked in that may not
/// be made for it (`_face.marksOf`), so graphics draws no bold or
/// italic of the line's over it. In 1.26 the face taken was the one
/// nearest the text's weight; from 1.25 to 1.26 a face that stood for a
/// bold - drawn 600 or heavier, or drawn bolder - fell back to the faces
/// nearest the weight it was drawn at, 700 for one drawn bolder,
/// whatever `font-synthesis` said; before 1.25 to faces drawn as they
/// are.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `record` - the record, its name, image, size and tags set, on no
///   list yet.
///
/// RESULT:
/// The font, open: the caller closes it once the record is on the
/// library's list. Null when `font.prefs` names no family, or none of
/// them opens.
fn fallbackOf(dfb: *DiskfontBase, record: *const DiskFont) ?*TextFont {
    const gb = dfb.graphics_base;
    if (!dfb.fallbacks_read) readFallbacks(dfb);
    if (dfb.fallback_count == 0) return null;
    // A family is given the families after it, so the depth ends with
    // the list; this holds whatever a list turns out to be.
    if (dfb.fallback_depth >= graphics.FONT_FALLBACKS) return null;
    dfb.fallback_depth += 1;
    defer dfb.fallback_depth -= 1;

    const family: [*:0]const u8 = @ptrCast(&record.name);
    var first: u32 = 0;
    var index: u32 = 0;
    while (index < dfb.fallback_count) : (index += 1) {
        if (dfb.utility_base.Stricmp(family, fallbackName(dfb, index)) == 0) first = index + 1;
    }
    const height = record.font.image.height;
    const ub = dfb.utility_base;
    const described = record.font.tags;
    const shaping = shapingOf(record);
    const drawn: u16 = @intCast(@max(1, @min(1000, ub.GetTagData(diskfont.DFA_Weight, 400, described))));
    // The weight the text was asked at, where the record keeps it.
    const weight = if (record.fallback_weight != 0) record.fallback_weight else drawn;
    const synthesis = record.fallback_synthesis;
    const bold = weight >= 600 and synthesis & graphics.FSF_BOLD != 0;
    const like = _face.Asked{
        // Chrome asks fontconfig for the character alone, which gives
        // the family's regular face, and makes a bold of it.
        .weight = 400,
        .embolden = if (bold) .lighter else .no,
        .stretch = @intCast(@max(1, @min(65535, ub.GetTagData(diskfont.DFA_Stretch, 1000, described)))),
        .italic = ub.GetTagData(diskfont.DFA_Italic, 0, described) != 0,
        .features = shaping.features,
        .language = shaping.language,
        .fallback_weight = weight,
        .fallback_synthesis = synthesis,
        .fallback = true,
    };
    var next: ?*TextFont = null;
    index = dfb.fallback_count;
    while (index > first) {
        index -= 1;
        const want = graphics.TextAttr{ .name = fallbackName(dfb, index), .y_size = height };
        const opened = if (described != null)
            opendiskfont.openFamilyFace(dfb, want.name, &like, record.size, height)
        else
            opendiskfont.openFamily(dfb, &want, want.name);
        const font = opened orelse continue;
        // A face made at the record's size sits on the record's line,
        // whatever its own.
        const lined = font.image.height == height or (described != null and font.tags != null);
        if (!lined or !stays(dfb, font)) {
            gb.CloseFont(font);
            continue;
        }
        // The family just opened has the one held as its fallback, or
        // goes its own way: made before the list named it, or the ROM's.
        if (next) |held| gb.CloseFont(held);
        next = font;
    }
    return next;
}

/// The name of the fallback family at `index` of the list, read first
/// if it has not been since it was last marked to be; null past its end.
/// The caller holds the load lock.
pub fn fallbackFamily(dfb: *DiskfontBase, index: u32) ?[]const u8 {
    if (!dfb.fallbacks_read) readFallbacks(dfb);
    if (index >= dfb.fallback_count) return null;
    const name = &dfb.fallback_names[index];
    var length: usize = 0;
    while (length < name.len and name[length] != 0) length += 1;
    return name[0..length];
}

/// The name of the fallback family at `index` of the list.
fn fallbackName(dfb: *DiskfontBase, index: u32) [*:0]const u8 {
    return @ptrCast(&dfb.fallback_names[index]);
}

/// Whether a font is in memory for as long as a record that falls back
/// to it: a record of the library's, which `freeOne` keeps for that
/// long, or a font of the ROM's.
fn stays(dfb: *DiskfontBase, font: *const TextFont) bool {
    if (font.flags & graphics.FPF_ROMFONT != 0) return true;
    var at = dfb.fonts.first();
    while (at) |node| : (at = node.next()) {
        const record: *const DiskFont = @fieldParentPtr("link", node);
        if (&record.font == font) return true;
    }
    return false;
}

/// Whether a font of the library's is what another of them falls back
/// to.
fn fallenBackTo(dfb: *DiskfontBase, font: *const TextFont) bool {
    var at = dfb.fonts.first();
    while (at) |node| : (at = node.next()) {
        const record: *const DiskFont = @fieldParentPtr("link", node);
        if (record.font.fallback == font) return true;
    }
    return false;
}

/// The fallback families read from `ENV:Sys/font.prefs` into the base:
/// none when there is no file, its line is not a font line, or it names
/// none. A family whose name is too long for a record is left out: no
/// font of the library's has it.
fn readFallbacks(dfb: *DiskfontBase) void {
    const sys = dfb.sys_base;
    dfb.fallbacks_read = true;
    dfb.fallback_count = 0;
    const read = sdk.prefs.loadWhole(sys, dfb.dos_base, font_prefs.ENV_FILE) orelse return;
    defer sys.FreeVec(read.ptr);
    const words = sdk.prefs.firstLine(read) orelse return;
    // The line is most of a kilobyte, and this is deep in the stack of
    // whoever opens a font.
    const memory = sys.AllocVec(@sizeOf(font_prefs.Line), exec.MEMF_ANY) orelse return;
    defer sys.FreeVec(memory);
    const line: *font_prefs.Line = @ptrCast(@alignCast(memory));
    if (font_prefs.parse(dfb.utility_base, words, line) != null) return;
    var families = font_prefs.Families{ .text = line.fallbacks() orelse return };
    while (families.next()) |family| {
        if (family.len == 0 or family.len >= MAXFONTNAME) continue;
        const name = &dfb.fallback_names[dfb.fallback_count];
        @memset(name, 0);
        @memcpy(name[0..family.len], family);
        dfb.fallback_count += 1;
    }
}

/// A size of a family, read from `path` relative to the directory `dir`,
/// checked whole, added and opened. The caller holds the load lock.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `dir` - the directory the family's contents file is in.
/// - `path` - the size file, from there: "spleen/16".
/// - `name` - the family's name, "spleen.font".
///
/// RESULT:
/// The font, open, or null if the file cannot be read or is not a whole
/// font.
pub fn loadSize(dfb: *DiskfontBase, dir: ?*dos.FileLock, path: [*:0]const u8, name: [*:0]const u8) ?*TextFont {
    const dl = dfb.dos_base;
    const was = dl.CurrentDir(dir);
    defer _ = dl.CurrentDir(was);
    const fh = dl.Open(path, dos.MODE_OLDFILE) orelse return null;
    defer _ = dl.Close(fh);
    var fib: dos.FileInfoBlock = .{};
    if (!dl.ExamineFH(fh, &fib)) return null;
    if (fib.size > max_size_file) return null;
    const size: u32 = @intCast(fib.size);
    const record = newRecord(dfb, name, size) orelse return null;
    const image = imageArea(record);
    if (dl.Read(fh, image, @intCast(size)) != size or
        !fontimage.check(image, size) or !fontimage.sound(image, size))
    {
        dfb.sys_base.FreeVec(record);
        return null;
    }
    record.font.flags = graphics.FPF_DISKFONT;
    return addAndOpen(dfb, record);
}

/// What the image of a size made from an outline holds: the characters
/// the font has of Latin, Greek and Cyrillic - with IPA, the spacing
/// modifiers (`ˆ` `˜` `ˇ`) and the combining marks, which a letter
/// written apart from its mark is followed by - general punctuation,
/// currency, the letterlike symbols (`™`, `№`), box drawing and blocks,
/// and U+FFFD. Any other character the outline has is rendered when it
/// is first drawn (`makeGlyph`). A character the outline lacks is looked
/// for in the font's fallbacks; one they lack too is drawn as its base
/// letter if it is a Latin, Greek or Cyrillic letter, and as the font's
/// missing glyph if not. A face holds none of them (`renderHeld`).
const outline_ranges = [_]truetype.CodeRange{
    .{ .first = 0x0020, .last = 0x007E }, // ASCII
    .{ .first = 0x00A0, .last = 0x036F }, // Latin-1, Latin Extended-A and -B, IPA, spacing modifiers, combining marks
    .{ .first = 0x0370, .last = 0x052F }, // Greek, Cyrillic and its supplement
    .{ .first = 0x1E00, .last = 0x1FFF }, // Latin Extended Additional, Greek Extended
    .{ .first = 0x2000, .last = 0x206F }, // general punctuation
    .{ .first = 0x20A0, .last = 0x20CF }, // currency
    .{ .first = 0x2100, .last = 0x214F }, // letterlike symbols
    .{ .first = 0x2500, .last = 0x259F }, // box drawing, blocks
    .{ .first = 0xFFFD, .last = 0xFFFD }, // the replacement character
};

/// A size made from one of a family's outlines, `rows` tall: the outline
/// taken from the library's open ones (its font file read and opened by
/// truetype.library, at the entry's place on its axes, the first time)
/// and rendered (`renderHeld`). The caller holds the load lock.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `path` - the family's contents file, as `contentsPath` makes it.
/// - `contents` - what the file holds.
/// - `entry` - which of its outline entries.
/// - `name` - the family's name.
/// - `rows` - the height wanted.
///
/// RESULT:
/// The font, open, or null if the outline cannot be read or rendered.
pub fn renderOutline(dfb: *DiskfontBase, path: *const [256:0]u8, contents: *const Contents, entry: *const fontfile.FontContents, name: [*:0]const u8, rows: u32) ?*TextFont {
    const held = _outline.openEntry(dfb, path, contents, entry, &.{}) orelse return null;
    return renderHeld(dfb, held, name, rows, null, .{});
}

/// A size of a face (since 1.17), made from `held` at `size`: the one
/// made already, opened again, or `held` rendered and the size described
/// by its tags as it is drawn (`describe`). The caller holds the load
/// lock, and `held` once for this call: the size made keeps it, and one
/// found gives it back.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `held` - the face's outline, as `_face.openNearest` opened it.
/// - `name` - the family's name, which the size is called by.
/// - `size` - rows, or `TTSIZE_EM` and the em in 64ths of a pixel.
/// - `shaping` - the features and the language its texts are shaped
///   with, the caller's.
/// - `asked` - what was asked of the face: how it shapes, whether it is
///   drawn bolder than its outline (since 1.25, `DFA_Embolden`), how its
///   fallbacks are asked and the styles it says it is drawn in (since
///   1.26, `Made`).
///
/// RESULT:
/// The font, open, or null if the outline cannot be rendered at the
/// size.
pub fn faceAt(dfb: *DiskfontBase, held: *diskfont.OutlineFont, name: [*:0]const u8, size: u32, asked: *const _face.Asked) ?*TextFont {
    var kept: [most_features]truetypeshaping.Feature = undefined;
    const features = keptFeatures(asked.features, &kept);
    const language = truetypeshaping.languageOf(asked.language);
    const made = Made.of(asked, held);
    const styles = (held.style | made.marks) & opendiskfont.face_styles;
    var at = dfb.fonts.first();
    while (at) |node| : (at = node.next()) {
        const record: *DiskFont = @fieldParentPtr("link", node);
        if (record.outline != held or record.size != size or record.font.tags == null) continue;
        if (!calledSo(record, name) or !sameShaping(record, features, language)) continue;
        if ((record.bolder > 0) != made.bolder) continue;
        // Its fallbacks asked the same way, and the same styles said
        // (since 1.26).
        if (record.fallback_weight != made.fallback_weight or record.fallback_synthesis != made.fallback_synthesis) continue;
        if (record.font.image.style & opendiskfont.face_styles != styles) continue;
        _outline.close(held);
        // Its own description weighs perfectly against it.
        const attr = attrOf(&record.font);
        return dfb.graphics_base.OpenFont(&attr);
    }
    return renderHeld(dfb, held, name, size, &.{ .features = features, .language = asked.language }, made);
}

/// Whether a record is called `name`, as far as its name holds it.
fn calledSo(record: *const DiskFont, name: [*:0]const u8) bool {
    var i: usize = 0;
    while (i < MAXFONTNAME - 1) : (i += 1) {
        if (record.name[i] != name[i]) return false;
        if (name[i] == 0) return true;
    }
    return true;
}

/// A size made from `held`, an outline the caller holds once for it, at
/// `size`: the characters of `outline_ranges` rendered into the image -
/// none for a face, whose hook makes every glyph -, which is in the
/// styles the outline's entry says, the outline kept
/// with the record for the glyphs the image lacks and - where it has
/// layout tables and truetypeshaping.library opens - for shaping the
/// font's text, the size described as a face when `faced` says how it
/// shapes, and the font added and opened. The caller holds the load
/// lock.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `held` - the outline; given back if the size is not made.
/// - `name` - the family's name.
/// - `size` - rows, or `TTSIZE_EM` and the em in 64ths of a pixel.
/// - `faced` - for a face asked by its tags, the features - as a face
///   keeps them - and the language it shapes with; null for a size that
///   is no face.
/// - `made` - for a face, whether it is drawn bolder than its outline
///   (since 1.25), the styles it says it is drawn in besides its
///   entry's and how its fallbacks are asked (since 1.26).
///
/// RESULT:
/// The font, open, or null if the outline cannot be rendered.
fn renderHeld(dfb: *DiskfontBase, held: *diskfont.OutlineFont, name: [*:0]const u8, size: u32, faced: ?*const Shaping, made: Made) ?*TextFont {
    const sys = dfb.sys_base;
    // Open: the outline was opened through it.
    const tb = dfb.truetype_base.?;
    // A face makes nothing ahead: its hook makes what its texts want.
    const ahead: []const truetype.CodeRange = if (faced != null) &.{} else &outline_ranges;
    const image = tb.RenderFontImage(held.outline, size, ahead.ptr, @intCast(ahead.len)) orelse {
        _outline.close(held);
        return null;
    };
    defer sys.FreeVec(image);
    const image_bytes: [*]const u8 = @ptrCast(image);
    // A face's features, with the entry that ends them, and its
    // language follow the image.
    const shaping: Shaping = if (faced) |given| given.* else .{};
    const feature_bytes: u32 = if (shaping.features.len == 0) 0 else @intCast((shaping.features.len + 1) * @sizeOf(truetypeshaping.Feature));
    const language_bytes: u32 = if (shaping.language.len == 0) 0 else @intCast(shaping.language.len + 1);
    const record = newRecordWith(dfb, name, image.size, feature_bytes + language_bytes) orelse {
        _outline.close(held);
        return null;
    };
    @memcpy(imageArea(record)[0..image.size], image_bytes[0..image.size]);
    const extra = extraArea(record, image.size);
    if (feature_bytes != 0) {
        const features: [*]truetypeshaping.Feature = @ptrCast(extra);
        @memcpy(features[0..shaping.features.len], shaping.features);
        features[shaping.features.len] = .{ .tag = 0 };
        record.features = features;
        record.feature_count = @intCast(shaping.features.len);
    }
    if (language_bytes != 0) {
        const text = extra + feature_bytes;
        @memcpy(text[0..shaping.language.len], shaping.language);
        text[shaping.language.len] = 0;
        record.language_text = @ptrCast(text);
        record.language = truetypeshaping.languageOf(shaping.language);
    }
    // The image says what the file says of itself; a place on a
    // variable font's axes is bold or italic by its entry; a face drawn
    // bolder is bold, and a fallback is in the styles that may not be
    // made for it (since 1.26).
    const drawn: *fontimage.FontImage = @ptrCast(@alignCast(imageArea(record)));
    const marks = if (faced != null) made.marks else 0;
    const styled = (drawn.style & ~opendiskfont.face_styles) | held.style | marks;
    if (drawn.style != styled) {
        drawn.style = styled;
        drawn.checksum = fontimage.checksumOf(imageArea(record), image.size);
    }
    record.font.flags = graphics.FPF_DISKFONT;
    record.outline = held;
    record.size = size;
    // Its glyphs grown by half Skia's pen as its hook renders them
    // (since 1.25), every measure its outline's.
    if (made.bolder and faced != null) _bolder.setUp(tb, record, held.outline);
    if (faced != null) {
        record.fallback_weight = made.fallback_weight;
        record.fallback_synthesis = made.fallback_synthesis;
    }
    // Set before graphics has the font, and never again.
    if (faced != null) describe(record);
    record.hook = .{ .entry = &makeGlyph, .data = dfb };
    record.font.render = &record.hook;
    if (hasLayout(tb, held.outline) and shaper(dfb) != null) {
        var metrics = truetype.FontMetrics{};
        tb.FontMetrics(held.outline, &metrics);
        record.scale = scaleOf(&metrics, size);
        record.shaper = .{ .entry = &shapeText, .data = dfb };
        if (record.scale > 0) record.font.shape = &record.shaper;
    }
    return addAndOpen(dfb, record);
}

/// A size made of a face described by its tags as it is drawn: the
/// weight, the width and the slant of its outline's entry, its em when
/// it was made at one, and its place on a variable font's axes, which
/// the outline the record holds keeps for it; its features and its
/// language, which the record keeps, and its palette and the colours of
/// it replaced, which the outline's record keeps, and the font added
/// from memory it is of (since 1.19); that it is drawn bolder than
/// its outline, where it is (since 1.25); and the weight its fallbacks
/// are asked at where it is not the one it is drawn at, and the styles
/// that may be made for them where not bold and italic both (since
/// 1.26).
fn describe(record: *DiskFont) void {
    const held = record.outline.?;
    const entry = _outline.entryOf(held);
    const look = _outline.lookOf(held);
    const ignored = utility.TagItem{ .tag = utility.TAG_IGNORE, .data = 0 };
    const em = record.size & truetype.TTSIZE_EM != 0;
    const axes = entry.axis_count != 0;
    const features = record.feature_count != 0;
    const colours = look.colours.len != 0;
    const weight = fontfile.weightOf(entry);
    const fallback_weight = record.fallback_weight != 0 and record.fallback_weight != weight;
    const synthesis = record.fallback_synthesis != _face.synthesis_all;
    record.face = .{
        .{ .tag = diskfont.DFA_Weight, .data = weight },
        .{ .tag = diskfont.DFA_Stretch, .data = fontfile.stretchOf(entry) },
        .{ .tag = diskfont.DFA_Italic, .data = @intFromBool(held.style & graphics.FSF_ITALIC != 0) },
        if (em) utility.TagItem{ .tag = diskfont.DFA_Em, .data = record.size & ~truetype.TTSIZE_EM } else ignored,
        if (axes) utility.TagItem{ .tag = diskfont.DFA_Axes, .data = @intFromPtr(&entry.axes) } else ignored,
        if (axes) utility.TagItem{ .tag = diskfont.DFA_AxisCount, .data = entry.axis_count } else ignored,
        if (features) utility.TagItem{ .tag = diskfont.DFA_Features, .data = @intFromPtr(record.features) } else ignored,
        if (features) utility.TagItem{ .tag = diskfont.DFA_FeatureCount, .data = record.feature_count } else ignored,
        if (record.language_text) |text| utility.TagItem{ .tag = diskfont.DFA_Language, .data = @intFromPtr(text) } else ignored,
        if (look.palette != 0) utility.TagItem{ .tag = diskfont.DFA_Palette, .data = look.palette } else ignored,
        if (colours) utility.TagItem{ .tag = diskfont.DFA_PaletteColours, .data = @intFromPtr(look.colours.ptr) } else ignored,
        if (colours) utility.TagItem{ .tag = diskfont.DFA_PaletteColourCount, .data = look.colours.len } else ignored,
        if (_outline.dataOf(held)) |data| utility.TagItem{ .tag = diskfont.DFA_FontData, .data = @intFromPtr(data) } else ignored,
        if (record.bolder > 0) utility.TagItem{ .tag = diskfont.DFA_Embolden, .data = 1 } else ignored,
        if (fallback_weight) utility.TagItem{ .tag = diskfont.DFA_FallbackWeight, .data = record.fallback_weight } else ignored,
        if (synthesis) utility.TagItem{ .tag = diskfont.DFA_FallbackSynthesis, .data = record.fallback_synthesis } else ignored,
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    record.font.tags = &record.face;
}

/// What one of an outline's units is in pixels at `size`, as
/// truetype.library scales it: the em over the units of an em, or the
/// rows over the ascender less the descender; 0 for an outline that
/// says neither.
fn scaleOf(metrics: *const truetype.FontMetrics, size: u32) f32 {
    if (size & truetype.TTSIZE_EM != 0) {
        if (metrics.units_per_em == 0) return 0;
        const em: f32 = @floatFromInt(size & ~truetype.TTSIZE_EM);
        return em / (64 * @as(f32, @floatFromInt(metrics.units_per_em)));
    }
    const span = metrics.ascender - metrics.descender;
    if (span <= 0) return 0;
    return @as(f32, @floatFromInt(size)) / @as(f32, @floatFromInt(span));
}

/// Whether an outline has a table a text is shaped by: glyphs replaced
/// (`GSUB`), glyphs placed (`GPOS`), or pairs moved together (`kern`).
fn hasLayout(tb: *sdk.interface.truetype.TrueTypeBase, outline: *truetype.Outline) bool {
    for ([_]*const [4]u8{ "GSUB", "GPOS", "kern" }) |name| {
        var length: u32 = 0;
        if (tb.FontTable(outline, truetype.tableTag(name), &length) != null and length != 0) return true;
    }
    return false;
}

/// The `render` hook of a size made from an outline: one glyph the
/// image lacks, rendered at the size the image was made at - rows or an
/// em - into the room graphics gives.
///
/// It runs on whichever task draws or measures, under graphics' lock of
/// the font's kept glyphs, so it waits for nothing: no lock of the
/// library's, no file. The outline is the record's from before `AddFont`
/// to after `RemFont`, and truetype.library reads it without changing
/// it, so any number of sizes render from one outline at once.
///
/// INPUTS:
/// - `hook` - the record's hook; its data is the library.
/// - `object` - the TextFont, the start of the record.
/// - `message` - the `GlyphRequest`: a character, or with
///   `GLYPHREQ_NUMBER` a glyph's number in the outline.
///
/// RESULT:
/// `GLYPH_OK` with the glyph in the request - the space's for the line
/// and the paragraph separator (since 1.24) -; `GLYPH_NONE` for a
/// character the outline has no glyph for or a number it does not
/// have; `GLYPH_ROOM` with the bytes needed when the pixels did not fit;
/// `GLYPH_LATER` without the memory to render in.
fn makeGlyph(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const dfb: *DiskfontBase = @ptrCast(@alignCast(hook.data orelse return graphics.GLYPH_NONE));
    const font: *TextFont = @ptrCast(@alignCast(object orelse return graphics.GLYPH_NONE));
    const request: *graphics.GlyphRequest = @ptrCast(@alignCast(message orelse return graphics.GLYPH_NONE));
    const record = recordOf(font);
    const held = record.outline orelse return graphics.GLYPH_NONE;
    const tb = dfb.truetype_base orelse return graphics.GLYPH_NONE;

    var number = request.which;
    if (request.flags & graphics.GLYPHREQ_NUMBER == 0) {
        // Glyph 0 is the outline's own missing glyph: the character is
        // the fallbacks' to draw, not this font's. The line and the
        // paragraph separator are the font's space, as truetypeshaping
        // shapes them (since 1.24).
        const char = if (request.which == 0x2028 or request.which == 0x2029) ' ' else request.which;
        number = tb.GlyphIndex(held.outline, char);
        if (number == 0) return graphics.GLYPH_NONE;
    }
    // A face drawn bolder renders its outlines itself (since 1.25).
    if (record.bolder > 0 and record.segment_room[0] != 0) return _bolder.render(dfb.sys_base, tb, record, held.outline, number, request);
    var image = truetype.GlyphImage{ .pixels = request.pixels, .room = request.room };
    const answer = tb.RenderGlyph(held.outline, number, record.size, &image);
    request.size = image.size;
    request.kind = image.kind;
    request.glyph = image.glyph;
    return switch (answer) {
        truetype.TRUETYPE_OK => graphics.GLYPH_OK,
        truetype.TRUETYPEERR_ROOM => graphics.GLYPH_ROOM,
        truetype.TRUETYPEERR_NOMEM => graphics.GLYPH_LATER,
        else => graphics.GLYPH_NONE,
    };
}

comptime {
    // `shapeText` has the shaper write where its own answer goes.
    if (@sizeOf(truetypeshaping.ShapedGlyph) > @sizeOf(graphics.PlacedGlyph) or
        @alignOf(truetypeshaping.ShapedGlyph) > @alignOf(graphics.PlacedGlyph))
        @compileError("a shaped glyph does not fit in a placed one");
}

/// The `shape` hook of a size made from an outline with layout tables:
/// one text as the glyphs truetypeshaping.library's `ShapeText` makes
/// of it, in the default language with the features that are on by
/// themselves - a face's in its language with its features (since
/// 1.19) -, placed in pixels at the size the image was made at.
///
/// The shaper writes its glyphs into the request's own room - one of
/// its glyphs is no larger than one of the answer's - and they are
/// turned into the answer from the last one back, so nothing is
/// allocated here. An advance is the outline's, with what the shaping
/// added, times the size's scale and rounded as the image's advances
/// are: a glyph the shaping left alone moves the point as far as its
/// image says. A glyph is named by its character where it is the one
/// the outline has for the character its cluster starts with, so the
/// image's glyphs are the ones drawn; any other by its number, which
/// `makeGlyph` renders it by.
///
/// A stretch graphics sets upright in a column (`TEXTDIR_TOP_TO_BOTTOM`,
/// since 1.20) is shaped down it (`TTS_TOP_TO_BOTTOM`): each advance is
/// how far the glyph moves the point down the column, and its offsets
/// place its origin from the point on the column's middle line at the
/// top of its place, all in pixels rounded as across. A glyph the
/// column puts in the font's form for it (`vert`) is not the outline's
/// glyph of its character, and is named by its number. Without
/// truetype.library 1.17, which measures a glyph down a column, the
/// shaper refuses the column and the hook answers `SHAPE_LATER`.
///
/// It runs on whichever task draws or measures, several at once, and
/// waits for nothing: no lock of the library's, no file. Both libraries
/// read the outline without changing it.
///
/// INPUTS:
/// - `hook` - the record's hook; its data is the library.
/// - `object` - the TextFont, the start of the record.
/// - `message` - the `ShapeRequest`.
///
/// RESULT:
/// `SHAPE_OK` with the glyphs in the request; `SHAPE_ROOM` with how
/// many there are when they did not fit; `SHAPE_LATER` without the
/// memory to shape in.
fn shapeText(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const dfb: *DiskfontBase = @ptrCast(@alignCast(hook.data orelse return graphics.SHAPE_LATER));
    const font: *TextFont = @ptrCast(@alignCast(object orelse return graphics.SHAPE_LATER));
    const request: *graphics.ShapeRequest = @ptrCast(@alignCast(message orelse return graphics.SHAPE_LATER));
    const record = recordOf(font);
    const held = record.outline orelse return graphics.SHAPE_LATER;
    const tb = dfb.truetype_base orelse return graphics.SHAPE_LATER;
    const shaping = dfb.shaping_base orelse return graphics.SHAPE_LATER;

    var run = truetypeshaping.ShapedRun{ .glyphs = @ptrCast(request.glyphs), .room = request.room };
    // A stretch upright in a column (since 1.20): truetypeshaping's
    // column, whose measures come out of it as a line's do.
    const direction = switch (request.direction) {
        graphics.TEXTDIR_RIGHT_TO_LEFT => truetypeshaping.TTS_RIGHT_TO_LEFT,
        graphics.TEXTDIR_TOP_TO_BOTTOM => truetypeshaping.TTS_TOP_TO_BOTTOM,
        else => truetypeshaping.TTS_LEFT_TO_RIGHT,
    };
    // A face's features and language (since 1.19); a list the shaper
    // will not take - too many that hold for a part of the text - the
    // text shaped without it.
    const features: ?[*]const truetypeshaping.Feature = if (record.feature_count != 0) record.features else null;
    var answer = shaping.ShapeText(held.outline, request.text, request.length, direction, record.language, features, &run);
    if (answer == truetypeshaping.TTSERR_FEATURES) answer = shaping.ShapeText(held.outline, request.text, request.length, direction, record.language, null, &run);
    request.count = 0;
    if (answer == truetypeshaping.TTSERR_ROOM) {
        request.count = run.count;
        return graphics.SHAPE_ROOM;
    }
    if (answer != truetypeshaping.TTS_OK or run.count > request.room) return graphics.SHAPE_LATER;

    const scale = record.scale;
    // Asked for 64ths of a pixel (since 1.22), by a graphics whose
    // request has the field.
    const fine = asksFine(dfb, request);
    const unit: f32 = if (fine) 64 else 1;
    const text = request.text[0..request.length];
    // A glyph that stands for several characters, whose places between
    // them the font names, is answered with a space behind it for each
    // character after the first: how many more glyphs that makes. The
    // places are across a line read from left to right; a column has
    // none.
    const parted = direction == truetypeshaping.TTS_LEFT_TO_RIGHT;
    var spaces: u32 = 0;
    if (parted) {
        for (run.glyphs[0..run.count], 0..) |shaped, index| {
            const end: u32 = if (index + 1 < run.count) run.glyphs[index + 1].cluster else request.length;
            var carets: [most_carets]i32 = undefined;
            spaces += partsOf(shaping, held.outline, &shaped, text, end, &carets);
        }
        if (run.count + spaces > request.room) {
            request.count = run.count + spaces;
            return graphics.SHAPE_ROOM;
        }
    }
    const total = spaces;
    var left = run.count;
    var behind: u32 = request.length;
    while (left != 0) {
        left -= 1;
        // Read whole before the answer is written over it.
        const shaped = run.glyphs[left];
        var carets: [most_carets]i32 = undefined;
        const parts = if (parted) partsOf(shaping, held.outline, &shaped, text, behind, &carets) else 0;
        behind = shaped.cluster;
        spaces -= parts;
        const at = left + spaces;
        const whole = pixelsOf(shaped.advance, scale, unit);
        // The spaces, the last character's first: each from the place
        // before it to its own, the last to the glyph's end.
        var part = parts;
        var place: usize = shaped.cluster;
        var starts: [most_carets]u32 = undefined;
        for (starts[0..parts]) |*start| {
            _ = utf8.next(text, &place);
            start.* = @intCast(place);
        }
        while (part != 0) : (part -= 1) {
            const from = pixelsOf(carets[part - 1], scale, unit);
            const to = if (part == parts) whole else pixelsOf(carets[part], scale, unit);
            request.glyphs[at + part] = .{
                .which = 0,
                .flags = graphics.GLYPHREQ_SPACE,
                .cluster = starts[part - 1],
                .advance = to - from,
            };
        }
        var which = shaped.glyph;
        var flags: u32 = graphics.GLYPHREQ_NUMBER;
        if (shaped.glyph != 0 and shaped.cluster < text.len) {
            const code = utf8.read(text[shaped.cluster..]).char;
            if (tb.GlyphIndex(held.outline, code) == shaped.glyph) {
                which = code;
                flags = 0;
            }
        }
        request.glyphs[at] = .{
            .which = which,
            .flags = flags,
            .cluster = shaped.cluster,
            .advance = if (parts != 0) pixelsOf(carets[0], scale, unit) else whole,
            .x = pixelsOf(shaped.x_offset, scale, unit),
            .y = pixelsOf(shaped.y_offset, scale, unit),
        };
    }
    request.count = run.count + total;
    if (fine) request.flags |= graphics.SHAPEREQ_IN_64THS;
    return graphics.SHAPE_OK;
}

/// Whether graphics asks for a text's measures in 64ths of a pixel: a
/// graphics.library of 0.67 or later, whose request has `flags`, with
/// `SHAPEREQ_64THS` among them.
fn asksFine(dfb: *DiskfontBase, request: *const graphics.ShapeRequest) bool {
    const lib = dfb.graphics_base.lib();
    if (lib.version == 0 and lib.revision < 67) return false;
    return request.flags & graphics.SHAPEREQ_64THS != 0;
}

/// The most places inside one glyph that are taken from a font.
const most_carets = 8;

/// How many places inside the glyph `shaped`, which stands for the text
/// from its cluster to `end`, the font names - written to `carets` - or
/// 0 where it is not one place fewer than the glyph has characters, or
/// the places do not lie one behind the other inside the glyph.
fn partsOf(
    shaping: *sdk.interface.truetypeshaping.TrueTypeShapingBase,
    outline: *truetype.Outline,
    shaped: *const truetypeshaping.ShapedGlyph,
    text: []const u8,
    end: u32,
    carets: *[most_carets]i32,
) u32 {
    if (shaped.glyph == 0 or shaped.cluster >= end or end > text.len) return 0;
    var chars: u32 = 0;
    var at: usize = shaped.cluster;
    while (at < end) : (chars += 1) _ = utf8.next(text, &at);
    if (chars < 2 or chars - 1 > most_carets) return 0;
    if (shaping.LigatureCarets(outline, shaped.glyph, carets, most_carets) != chars - 1) return 0;
    var before: i32 = 0;
    for (carets[0 .. chars - 1]) |caret| {
        if (caret <= before or caret >= shaped.advance) return 0;
        before = caret;
    }
    return chars - 1;
}

/// A measure in an outline's units as pixels at `scale` - or, with a
/// `unit` of 64, as 64ths of a pixel -, rounded as truetype.library
/// rounds a rendered glyph's advance.
fn pixelsOf(units: i32, scale: f32, unit: f32) i32 {
    const most: f32 = 32767 * unit;
    const pixels = @floor(@as(f32, @floatFromInt(units)) * scale * unit + 0.5);
    return @intFromFloat(@max(-most, @min(most, pixels)));
}

/// truetypeshaping.library, opened the first time a size is made from
/// an outline with layout tables and kept until expunge; null if it
/// cannot be opened, which is asked again with the next such size.
fn shaper(dfb: *DiskfontBase) ?*sdk.interface.truetypeshaping.TrueTypeShapingBase {
    if (dfb.shaping_base) |shaping| return shaping;
    const lib = dfb.sys_base.OpenLibrary(truetypeshaping.TRUETYPESHAPINGNAME, truetypeshaping.TRUETYPESHAPING_VERSION) orelse return null;
    dfb.shaping_base = @ptrCast(lib);
    return dfb.shaping_base;
}

/// truetype.library, opened the first time it is needed and kept until
/// expunge; null if it cannot be opened.
pub fn trueType(dfb: *DiskfontBase) ?*sdk.interface.truetype.TrueTypeBase {
    if (dfb.truetype_base) |tb| return tb;
    const lib = dfb.sys_base.OpenLibrary(truetype.TRUETYPENAME, truetype.TRUETYPE_VERSION) orelse return null;
    dfb.truetype_base = @ptrCast(lib);
    return dfb.truetype_base;
}

/// The file at `path` relative to `dir`, read whole into memory of
/// `flags`, which the caller frees with FreeVec; null if it cannot be
/// read, is larger than a file of outlines may be, or there is no memory
/// for it.
pub fn readWhole(dfb: *DiskfontBase, dir: ?*dos.FileLock, path: [*:0]const u8, flags: u32) ?[]u8 {
    const sys = dfb.sys_base;
    const dl = dfb.dos_base;
    const was = dl.CurrentDir(dir);
    const fh = dl.Open(path, dos.MODE_OLDFILE);
    _ = dl.CurrentDir(was);
    const file = fh orelse return null;
    defer _ = dl.Close(file);
    var fib: dos.FileInfoBlock = .{};
    if (!dl.ExamineFH(file, &fib) or fib.size > max_outline_file) return null;
    const size: u32 = @intCast(fib.size);
    const bytes = sys.AllocVec(@max(size, 4), flags) orelse return null;
    const data: [*]u8 = @ptrCast(bytes);
    if (dl.Read(file, data, @intCast(size)) != size) {
        sys.FreeVec(bytes);
        return null;
    }
    return data[0..size];
}

/// The largest size file read: a font of hundreds of large glyphs in
/// colour is still far below it.
pub const max_size_file = 4 * 1024 * 1024;

/// The largest file of outlines read. It is read whole and stays in
/// memory for as long as a size of it is open, so what a machine can
/// open is a matter of its memory, and a file that does not fit there is
/// one that cannot be read. This only keeps a length within what is a
/// font: a font of every emoji as colour pictures has some 11 MiB, one
/// of every Chinese, Japanese and Korean character some 20.
pub const max_outline_file = 64 * 1024 * 1024;

/// A family's contents file, read whole, and the directory it is in.
pub const Contents = struct {
    block: ?[*]align(4) u8 = null,
    size: u32 = 0,
    /// A lock on the file's directory, where its sizes are.
    dir: ?*dos.FileLock = null,

    /// The entries; none if there was no file.
    pub fn entries(contents: *const Contents) []const fontfile.FontContents {
        const block = contents.block orelse return &.{};
        return fontfile.entriesOf(block);
    }

    /// Everything it holds given back.
    pub fn free(contents: *Contents, dfb: *DiskfontBase) void {
        if (contents.block) |block| dfb.sys_base.FreeVec(block);
        dfb.dos_base.UnLock(contents.dir);
        contents.* = .{};
    }
};

/// The contents file at `path`, if there is a sound one.
///
/// INPUTS:
/// - `dfb` - the library.
/// - `path` - "FONTS:spleen.font", or wherever the caller named.
pub fn readContents(dfb: *DiskfontBase, path: [*:0]const u8) Contents {
    const dl = dfb.dos_base;
    const fh = dl.Open(path, dos.MODE_OLDFILE) orelse return .{};
    defer _ = dl.Close(fh);
    var fib: dos.FileInfoBlock = .{};
    if (!dl.ExamineFH(fh, &fib) or fib.size > max_contents_file) return .{};
    const size: u32 = @intCast(fib.size);
    const memory = dfb.sys_base.AllocVec(@max(size, 4), exec.MEMF_ANY) orelse return .{};
    const block: [*]align(4) u8 = @ptrCast(@alignCast(memory));
    if (dl.Read(fh, block, @intCast(size)) != size or !fontfile.sound(block, size)) {
        dfb.sys_base.FreeVec(block);
        return .{};
    }
    const file_lock = dl.DupLockFromFH(fh);
    const dir = dl.ParentDir(file_lock);
    dl.UnLock(file_lock);
    return .{ .block = block, .size = size, .dir = dir };
}

/// A contents file lists at most this many sizes.
const max_contents_file = fontfile.contentsSize(1024);

/// The low-memory handler: one font nobody holds taken off graphics'
/// list and freed, per call.
///
/// It runs inside AllocMem, in whichever task ran short and whatever that
/// task holds, so it waits for nothing: a load under way (the load lock
/// held) or graphics' list in use means it does nothing this time.
///
/// INPUTS:
/// - `data` - what the allocation wanted; not looked at: a font is freed
///   whatever its size, and the allocation retried.
/// - `is_data` - the library's base.
///
/// RESULT:
/// `MEM_TRY_AGAIN` after freeing one, so AllocMem retries and calls again
/// if that was not enough; `MEM_DID_NOTHING` when there was none to free.
pub fn flushFonts(data: *const exec.MemHandlerData, is_data: ?*anyopaque) callconv(.c) i32 {
    _ = data;
    const dfb: *DiskfontBase = @ptrCast(@alignCast(is_data.?));
    const sys = dfb.sys_base;
    if (!sys.AttemptSemaphore(&dfb.load_lock)) return exec.MEM_DID_NOTHING;
    defer sys.ReleaseSemaphore(&dfb.load_lock);
    return if (freeOne(dfb)) exec.MEM_TRY_AGAIN else exec.MEM_DID_NOTHING;
}

/// Every size of the font added from memory `data` that nobody holds,
/// taken off graphics' list and freed. The caller holds the load lock.
pub fn freeOf(dfb: *DiskfontBase, data: *const _data.FontDataRecord) void {
    var at = dfb.fonts.first();
    while (at) |node| {
        at = node.next();
        const record: *DiskFont = @fieldParentPtr("link", node);
        const held = record.outline orelse continue;
        if (_outline.dataOf(held) != data or fallenBackTo(dfb, &record.font)) continue;
        if (!dfb.graphics_base.AttemptRemFont(&record.font)) continue;
        dfb.sys_base.Remove(&record.link);
        freeRecord(dfb, record);
    }
}

/// One of the library's fonts that nobody holds, freed. The caller holds
/// the load lock.
///
/// RESULT:
/// Whether one was.
pub fn freeOne(dfb: *DiskfontBase) bool {
    var at = dfb.fonts.first();
    while (at) |node| : (at = node.next()) {
        const record: *DiskFont = @fieldParentPtr("link", node);
        // One that another font draws from stays until that one has gone.
        if (fallenBackTo(dfb, &record.font)) continue;
        if (!dfb.graphics_base.AttemptRemFont(&record.font)) continue;
        dfb.sys_base.Remove(&record.link);
        freeRecord(dfb, record);
        return true;
    }
    // Then an outline nobody holds (since 1.4).
    return _outline.freeOne(dfb);
}
