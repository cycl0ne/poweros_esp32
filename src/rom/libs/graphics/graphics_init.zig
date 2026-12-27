// SPDX-License-Identifier: MPL-2.0
//! graphics.library's ROM tag, and the init routine it names.
//!
//! The tag is a cold-start, auto-init resident; exec builds the library
//! from the InitTable - the jump table is graphics_lvo.zig's - and calls
//! `init`, which opens utility.library, rtg.library and unicode.library,
//! makes the region
//! pool, puts the ROM fonts on the list and brings the display up.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const graphics = sdk.graphics;
const rtg = sdk.rtg;
const ExecBase = sdk.interface.exec.ExecBase;
const graphics_lvo = @import("graphics_lvo.zig");
const _text = @import("text/_text.zig");
const _display = @import("display/_display.zig");
const GraphicsBase = @import("graphics_base.zig").GraphicsBase;

/// The version of utility.library the tag calls are taken from.
const UTILITY_VERSION = 1;

/// The version of unicode.library the calls on characters and clusters
/// are taken from.
const UNICODE_VERSION = 1;

/// The name it is opened by, and the name in its ROM tag and on exec's
/// library list. The SDK's, so that a caller and the library cannot
/// disagree about it.
pub const LIBRARY_NAME = graphics.GRAPHICSNAME;

/// What a caller passes to OpenLibrary to demand this much of the library.
/// It is 0 while there is nothing to demand: every drawing call raises it,
/// and a caller that needs one asks for the version that brought it.
pub const LIBRARY_VERSION = 0;

/// The build within the version. Set into the base by `init`, since exec
/// copies only the tag's name, version and ID string. 21 is the shapes a
/// gadget is made of: `FillRoundRect`, `DrawRoundRect`, `FillArc`,
/// `BltCoverBitMapRastPort`, `BlurCoverage` and `TextFitted`. 22 is
/// `RPTAG_FillStyle`: a shape filled with a gradient, linear or radial and
/// dithered on 16-bit surfaces, or with a tile. 23 is `RPTAG_LineWidth`:
/// outlines wider than a pixel. 24 is `RPTAG_Smooth`: curves with smooth
/// edges, and pictures scaled by sampling between their pixels. 25 is
/// `DrawRoundBevel`: a rounded outline as a bevel in two colours. 26
/// dithers a gradient on 16 bits scaled to the display's steps: a four by
/// four averages to the colour as shown, and a colour the surface holds
/// is not dithered. 27 hands on rectangles rather than rows: a drawing
/// tells the display the columns it wrote as well (`RefreshRect`), and a
/// batch gathers a rectangle. 28 is `RPTAG_Lock`: a RastPort carries a
/// lock that every drawing call through it holds while it draws. 29:
/// `Text` hands a string on once, however many runs and bands it is drawn
/// in. 30: a batch on a buffer handed on as rectangles weighs the pixels
/// between two pieces, not the rows, so the sides of a frame go each by
/// itself rather than as the whole window. 31: drawing in software goes
/// by runs, not by pixels - spans, straight lines, a line's walk, a
/// shape's and a pattern's rows with the pen and the mode decided once
/// (`Brush`, `Stencil`) - colours are mixed without dividing, a picture
/// is laid over a row at a time, AreaEnd walks only the edges a row
/// crosses, and rows are filled a machine word at a time and copied by
/// exec's copy. 32: `AreaEnd` takes `RPTAG_Smooth` - a shape's slanted
/// edges laid over by how much of each pixel they cover, its straight
/// ones as hard as before. 33: a smooth scale that makes a picture
/// smaller takes for each pixel the mean of all the source it covers,
/// each source pixel by how much of it is covered (`sampleOver`), rather
/// than the four round its place. 34: `BltRastPort` and `BltMaskRastPort`
/// read a layer's RastPort through its targets, each part from where it is
/// kept, rather than its surface at the layer's coordinates - the
/// display's corner where the layers share its buffer. 35: a smooth
/// rounded box tells what of it is surely in or out by its corners'
/// circles, not by samples, and runs through what is surely in without
/// asking each pixel; a fill's colour is made ready once a shape. 36:
/// `WriteYUVPixelArray` and `ScaleYUVPixelArray`, a video decoder's YUV
/// frames put down as colours. 38: text is UTF-8 - `Text` and the calls
/// that measure and fit it read characters, `TextFit` never stops inside
/// one, and a letter with marks a font lacks is drawn as its base letter;
/// the ROM fonts gain the punctuation, currency and letters of code page
/// 1252 past Latin-1. 39: a font of 32-bit colour (`rgba32`) is drawn,
/// each pixel's own colour laid over by its coverage. 40: a font names a
/// fallback (`TextFont.fallback`), and a character it has no glyph for
/// is drawn and measured from the first font of that chain that has
/// one, on the font's own line. 41: a font makes glyphs as they are
/// wanted (`TextFont.render`) - a character its image has no glyph for
/// is asked of the font's hook the first time it is drawn or measured,
/// and kept with the font until `RemFont`. 42: a font shapes its text
/// (`TextFont.shape`) - `Text` and the calls that measure and fit draw
/// and count the glyphs the font's hook lays a text out as, kerned,
/// with its ligatures and marks; `TextOffsetToX` and `TextXToOffset`
/// say where in such a text a byte's place is; a RastPort keeps a text
/// direction (`RPTAG_TextDirection`). 43: a shaped text is taken by
/// Unicode's clusters - a conjunct with its vowel sign, a flag, joined
/// pictographs are one each, drawn by one font, never cut by `TextFit`
/// and with no place inside. 44: in a shaped text an emoji is drawn by
/// the first font of the chain that draws it in the form it asks for:
/// with glyphs in their own colours where it is a picture by default
/// or U+FE0F asks for one, in the pen where it is text by default or
/// U+FE0E asks for that. 45: a letter and a mark written as two characters
/// are drawn as the one character they make, where no font shapes them:
/// `e` and U+0301 as the font's `é`, or as its `e`, not with the default
/// character. 46: a `shape` hook may answer a space of no glyph
/// (`GLYPHREQ_SPACE`), by which a font says where the characters of a
/// ligature part. 47: the machine's display is the first board
/// rtg.library has, once its drivers have taken the machine's displays
/// (`BindRtgDrivers`); the board has no name of this library's. 48: the
/// display is put in a mode by the mode's number, the one of the
/// machine's screen size or the board's default. 49: the display's mode
/// and its first picture are one step (`ShowBoard`). 50: what is drawn
/// is handed on as rectangles on every board (`RefreshRect`), and
/// gathered by the pixels between them. 52: what is drawn in software
/// is drawn by every core on the machines whose displays read their
/// picture out of RAM - a fill, a shape, a pattern, a move, a picture
/// laid over and a smooth scale of 32 bits a pixel go in bands of rows
/// to exec's workers - and a buffer with no drawing state has
/// `BltBitMapRects`, `BlendBitMapPixels` and `BlendBitMapRect`, each the
/// board's engine's where it takes the job. 53: a display that
/// shows nothing - one whose driver came from the disk, after this
/// library looked for a display - is given its first picture when the
/// display is first asked for. 55: a font on the list keeps the texts
/// last laid out in it, and a text it has is not shaped again. 56: a
/// smooth scale of an `rgba32` picture, or on to an `rgba32` surface, is
/// drawn by every core as one of `bgra32` is. 57: a smooth `BitMapScale`
/// a board's engine takes is stored by it (`RTGPIXF_STORE`), each pixel
/// replaced, as the library draws it. 58: letter and word spacing
/// (`RPTAG_LetterSpacing`, `RPTAG_WordSpacing`, in 64ths of a pixel), put
/// after each cluster and each word separator by `Text` and the calls
/// that measure, fit and find places in a text alike. 59: a font
/// describes itself by tags too (`TextFont.tags`), which `OpenFont`
/// weighs against a request's and `AskFont` answers, so the faces of a
/// family at one height are told apart. 60: a picture again and again
/// across a rectangle (`TilePixelArray`, LVO -372), its copies where a
/// `Tiling` in 64ths of a pixel puts them: those of a few pixels made
/// once at each size and laid by rows on every core, larger ones each
/// as `ScalePixelArray` puts one down. 61: a text read from right to
/// left (`RPTAG_TextDirection`) is shaped so and drawn from the point
/// leftwards, a character Unicode mirrors drawn as its mirror image in
/// a font that does not shape, and `TextLength`, `TextExtent`,
/// `TextFit`, `TextOffsetToX` and `TextXToOffset` count it from its
/// right end; a font keeps a text laid out each way apart. 62: a
/// RastPort is put on another buffer (`SetRPAttrs`' `RPTAG_BitMap`,
/// `RPTAG_Surface`), for a window's that follows its screen to another
/// display - main's 0.58, made beside the css branch's 0.58 to 0.61 and
/// joined with them. 63: a surface keeps its alpha (`PIXMAPF_ALPHA`,
/// made by `AllocBitMapTagList`'s `BMTAG_Alpha` cleared to nothing):
/// a pen, a glyph's edge or a picture laid on it lands as one layer over
/// another, the alpha `a + under * (1 - a)`, so a page's group with
/// opacity or a shadow is drawn on a layer of its own and laid over the
/// window afterwards. 64: the glyphs a text is drawn with told
/// (`TextGlyphs`, LVO -376) - each with the font of the chain it is of,
/// what it is in that font and where its origin is from the point -, so
/// a program draws them itself where `Text` puts them: their outlines
/// stroked. 65: text set in a column of vertical text
/// (`RPTAG_TextOrientation`, `TEXTORIENT_`): the line turned a quarter,
/// its stretches upright or turned by Unicode's vertical orientation or
/// all one way, an upright one shaped by its font's hook down the column
/// (`TEXTDIR_TOP_TO_BOTTOM`) or set in cells, a turned one with the
/// middle of its line on the column's; `Text` draws it and moves the
/// point along it, the calls that measure, fit, find places and tell
/// glyphs (`GLYPHREQ_TURNED_RIGHT`, `GLYPHREQ_TURNED_LEFT`) count along
/// it. 66: what a character is, a text's clusters, a letter put
/// together with its mark, the mirror of a bracket and how a character
/// stands in a column asked of unicode.library. 67: text set from its
/// advances in 64ths of a pixel (`RPTAG_FractionalText`): a font's hook
/// asked for them so (`SHAPEREQ_64THS`), the advances and the spacing
/// added up unrounded and each glyph drawn at the whole pixel its place
/// rounds to; the 64ths the point stands past the cursor
/// (`RPTAG_TextFraction`), drawn and measured from and left at the
/// text's end; `TextLength64`, how far a text moves the point in 64ths.
/// 68: `RPTAG_TextContext` (`TextContext`): a text shaped with the text
/// read before and after it as one run, only its own clusters drawn,
/// measured and fitted by Text, TextLength(64), TextExtent, TextFit,
/// TextOffsetToX, TextXToOffset and TextGlyphs, so kerning, joining and
/// ligatures carry across a cut; `RPTAG_InkOverflow`: where it is set,
/// Text draws the ink a glyph of coverage or colour has above or below
/// the line's rows - a kasra, a fallback's mark or taller glyph - and
/// TextExtent and TextFit count those rows in the extent's min_y and
/// max_y, the paper still the line's; a RastPort without it cuts the
/// ink to the line's rows as before; no letter spacing after
/// clusters of cursive scripts (Arabic, Syriac, N'Ko, Mongolian,
/// Mandaic, Phags Pa, Hanifi Rohingya), as CSS Text 3 asks and Chrome
/// draws. A font that shapes nothing sets its text with the context
/// exactly as without it.
/// 69: a Tr character in a mixed column stands upright whether or not
/// the font has a vertical form, as Blink sets it.
/// 70: a cluster of several characters - a letter and its marks - that no
/// font of the chain draws whole is drawn by the RastPort's font where it
/// shapes, with the glyph of each character it lacks, as Chrome 159 draws
/// it in its first font: the Armenian list marker of 10000, `ա` and
/// U+0302, as Liberation Serif's .notdef and circumflex.
/// 71: TilePixelArray mixes copies made larger that meet across their
/// seams, as Chrome 159 filters a repeated background: in 16ths of a
/// pixel where they meet both ways, not where copies are spaced, and
/// not along a side one copy covers.
/// The version stays 0 until there is something to demand of it.
pub const LIBRARY_REVISION = 71;

/// dd.mm.yyyy, the form every module's `$VER:` string uses so that
/// `Version` reads them all the same way.
const BUILD_DATE = "27.12.2026";

/// The `$VER:` string, NUL first so that a scan of the image finds it and
/// `id_string` can start one byte in as a plain C string.
const LIBRARY_VERSION_STRING =
    "\x00$VER: " ++ LIBRARY_NAME ++ " " ++
    std.fmt.comptimePrint("{d}.{d}", .{ LIBRARY_VERSION, LIBRARY_REVISION }) ++
    " (" ++ BUILD_DATE ++ ")\r\n";

/// The base a `*Library` is the front of.
///
/// INPUTS:
/// - `lib` - the Library header exec hands a vector, which is the first
///   field of a `GraphicsBase` that `CreateLibrary` allocated.
///
/// RESULT:
/// The whole base. It is a field offset, not a lookup, and cannot fail.
///
/// CONTEXT:
/// Any. It does not touch memory beyond the pointer arithmetic.
fn graphicsBase(lib: *exec.Library) *GraphicsBase {
    return @fieldParentPtr("lib", lib);
}

/// LibInit: fills in what exec's `CreateLibrary` left to the library, and
/// opens the two libraries it cannot work without.
///
/// INPUTS:
/// - `lib` - the new library, with the tag's name, version and ID string
///   already copied in and the jump table already built.
/// - `seg_list` - the segments the module was loaded from, null for one in
///   the ROM. Unused: nothing here is unloaded.
/// - `sys_base` - SysBase, kept in the base and used for every exec call
///   from now on.
///
/// RESULT:
/// The library, which tells exec to keep it and add it to the library
/// list. Null if either utility.library or rtg.library cannot be opened,
/// and exec then frees the base again; an `RTF_AUTOINIT` module that fails
/// is a dead-end Alert, which is the right answer, because a
/// graphics.library that cannot read a tag list or reach a buffer can do
/// nothing at all.
///
/// BEHAVIOR:
/// Both are open for the life of the machine, since this library never
/// expunges. Both are above it at cold start - utility at 103 and rtg at
/// 24, against this library's 20 - so both exist by the time this runs.
///
/// The last step brings the machine's display up (`display/_display.zig`):
/// the drivers are above this library at cold start (21 to 23), so they
/// are on rtg.library's list by now, and the panel's part comes from
/// expansion.library. A machine with no display still gets the library.
/// The View is found when it is used, and asked for again each time,
/// since a board can be deleted (`rastport/_rastport.zig`).
///
/// CONTEXT:
/// - Waits: yes, while a panel is held in reset.
/// - Interrupts: never called from one. exec calls it from `InitResident`.
/// - Locks: none held. Cold start runs on the exec task, with multitasking
///   started.
/// - Process: a Task will do. The exec task runs it, and that is not a
///   process.
/// How much memory the region pool takes at a time. A `RegionRect` is 24
/// bytes here, so this is room for about a hundred and sixty of them -
/// more than a screen full of windows ever needs at once, and small enough
/// that a machine which never draws a region has lost nothing.
const region_puddle = 4096;

/// Init: opens utility.library and rtg.library, makes the region pool,
/// puts the ROM fonts on the list and brings the display up.
///
/// INPUTS:
/// - `lib` - the library as exec made it.
/// - `seg_list` - unused; a ROM module has none.
/// - `sys_base` - exec, kept in the base.
///
/// RESULT:
/// The library, or null if a library could not be opened or there was no
/// memory, with whatever was taken given back.
///
/// CONTEXT:
/// Runs on the exec task at cold start, with multitasking started.
fn init(lib: *exec.Library, seg_list: ?*anyopaque, sys_base: *ExecBase) callconv(.c) ?*exec.Library {
    _ = seg_list;
    const gb = graphicsBase(lib);
    lib.revision = LIBRARY_REVISION;
    gb.sys_base = sys_base;
    sys_base.InitLock(&gb.draw_lock, "graphics batches", exec.LOCKORDER_DRIVER, 0);
    gb.view = null;
    gb.misses = 0;

    const utility_lib = sys_base.OpenLibrary(sdk.interface.utility.NAME, UTILITY_VERSION) orelse
        return null;
    const rtg_lib = sys_base.OpenLibrary(rtg.RTGNAME, rtg.RTG_VERSION) orelse {
        // The first one is given back rather than left open on a base
        // exec is about to free.
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    const unicode_lib = sys_base.OpenLibrary(sdk.interface.unicode.NAME, UNICODE_VERSION) orelse {
        sys_base.CloseLibrary(rtg_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    gb.region_pool = sys_base.CreatePool(exec.MEMF_ANY, region_puddle, 0) orelse {
        sys_base.CloseLibrary(unicode_lib);
        sys_base.CloseLibrary(rtg_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    };
    gb.utility_base = @ptrCast(utility_lib);
    gb.rtg_base = @ptrCast(rtg_lib);
    gb.unicode_base = @ptrCast(unicode_lib);
    if (!_text.initFonts(gb)) {
        sys_base.DeletePool(gb.region_pool);
        sys_base.CloseLibrary(unicode_lib);
        sys_base.CloseLibrary(rtg_lib);
        sys_base.CloseLibrary(utility_lib);
        return null;
    }
    _display.openDisplay(gb);
    return lib;
}

/// What `RTF_AUTOINIT` hands exec: how big the base is, the jump table to
/// put in front of it, and the routine to finish it with.
const init_table = exec.InitTable{
    .data_size = @sizeOf(GraphicsBase),
    .vectors = &graphics_lvo.vectors,
    .vector_count = graphics_lvo.vectors.len,
    .init = &init,
};

/// Cold start at 20: below rtg.library (24) and its drivers (23 to 21),
/// whose buffers this draws into and whose display it brings up, and
/// above everything that a program reaches it through.
pub export const graphics_library_tag: exec.Resident linksection(".resident") = .{
    .match_tag = &graphics_library_tag,
    .flags = exec.RTF_COLDSTART | exec.RTF_AUTOINIT,
    .version = LIBRARY_VERSION,
    .type = .library,
    .pri = 20,
    .name = LIBRARY_NAME,
    .id_string = LIBRARY_VERSION_STRING[1..], // past the NUL: a C string
    .init = &init_table,
};
