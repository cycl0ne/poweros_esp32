// SPDX-License-Identifier: MIT
//! OpenOutlineFontTagList: a family's outline in the face nearest a
//! weight, a width and a slant, as a document asks for them.
//!
//! The faces are the outline entries of the family's contents file and
//! of its faces' - `sans-bold.font`, `sans-italic.font`,
//! `sans-bolditalic.font` beside `sans.font` - and one is chosen as CSS
//! chooses a face: the nearest width first, then the slant, then the
//! nearest weight, each by the order CSS gives (`_face.zig`). A
//! variable font is then moved on its axes to what was asked: `wght` to
//! the weight, `wdth` to the width, and on to the values the caller
//! names, which come last. The outline is the library's, as
//! `OpenOutlineFont`'s is (`_outline.openEntry`).

const sdk = @import("sdk");
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const utility = sdk.utility;
const _base = @import("../diskfont_base.zig");
const DiskfontBase = _base.DiskfontBase;
const _face = @import("_face.zig");

/// A family's outline in the face nearest the weight, width and slant
/// asked.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenOutlineFontTagList(dfb: *DiskfontBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*diskfont.OutlineFont
/// ```
///
/// SINCE: 1.16, the palette since 1.19. LVO -60.
///
/// INPUTS:
/// - `name` - the family, "sans.font", as `OpenOutlineFont` takes it.
/// - `tags` - what is asked, `DFA_` tags; null asks for regular:
///   - `DFA_Weight` (u32) - how heavy, 1 to 1000; default 400.
///   - `DFA_Stretch` (u32) - how wide, in tenths of a percent; default
///     1000.
///   - `DFA_Italic` (bool) - an italic face; default false.
///   - `DFA_Axes` (`[*]const truetype.AxisValue`) and `DFA_AxisCount`
///     (u32) - values on a variable font's axes; default none.
///   - `DFA_Palette` (u32) - the palette of the font's `CPAL` table its
///     glyphs in colour are painted in (truetype.library's
///     `GlyphPaints`): a number, or `truetype.PALETTE_LIGHT` or
///     `truetype.PALETTE_DARK`; default 0 (since 1.19).
///   - `DFA_PaletteColours` (`[*]const truetype.PaletteColour`) and
///     `DFA_PaletteColourCount` (u32) - colours of it replaced, at most
///     256; default none (since 1.19).
///
///   `DFA_Features` and `DFA_Language` are not read: an outline is
///   shaped by its caller.
///
/// RESULT:
/// The outline, for truetype.library's calls, given back with
/// `CloseOutlineFont`; null when the family has no outline, or its file
/// cannot be read or opened.
///
/// BEHAVIOR:
/// The faces looked at are the family's outline entries and those of
/// its faces' families, `name` with "-bold", "-italic" and
/// "-bolditalic" before its ".font". Each entry says how heavy and how
/// wide it is drawn (`NewFontContents`). Of them, as CSS chooses:
///
/// 1. the nearest width: the width asked, else for a width at or below
///    normal the nearest narrower one, then the nearest wider; for a
///    wider one the other way round;
/// 2. of those, an italic face for italic, a plain one for plain, the
///    other where there is none;
/// 3. of those, the nearest weight: for 400 to 500 the weight asked or
///    the nearest heavier up to 500, then the nearest lighter, then the
///    nearest heavier past 500; below 400 the nearest lighter, then the
///    nearest heavier; above 500 the nearest heavier, then the nearest
///    lighter.
///
/// A face that is a variable font is then opened where the asked
/// weight and width are on its `wght` and `wdth`, held to their
/// ranges, and then where `DFA_Axes` puts it - so a value it names wins
/// over the weight and the width, and the later of two for one axis
/// over the earlier. An axis the font has not is passed over.
///
/// The outline is opened in the palette asked, its colours replaced as
/// asked (truetype.library's `TTA_Palette` and `TTA_PaletteColours`):
/// an outline of the face in another palette, or with other colours, is
/// another outline of the one file in memory. One asked in the same -
/// the same colours in the same order - is the one answered.
///
/// The outline's `style` says it is bold when it is drawn at 600 or
/// heavier, and italic for an italic face or one leaned on its `slnt`
/// or `ital`; truetype.library's
/// `FontMetrics` says the weight and width it is drawn at. What was
/// asked and is not drawn a program draws itself, if it will.
///
/// CONTEXT:
/// - Waits: yes: for another task loading a font, and for the disk.
/// - Interrupts: no.
/// - Locks: no spinlock may be held.
/// - Process: a Process, since it reads files.
///
/// OWNERSHIP:
/// The outline is the library's, shared by everyone who opened it at
/// that place; the caller holds it until `CloseOutlineFont`. `tags` and
/// what they point to are the caller's, read during the call only.
///
/// NOTES:
/// diskfont.library opens truetype.library for the first outline it
/// opens. `OpenDiskFont` makes a size of the same face, asked by the same
/// tags in `TextAttr.tags` (since 1.17).
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// OpenOutlineFont, CloseOutlineFont, OpenDiskFont, FindFamily,
/// GenericFamily, truetype.library/FontMetrics
///
/// EXAMPLES:
/// ```zig
/// const tags = [_]utility.TagItem{
///     .{ .tag = diskfont.DFA_Weight, .data = 600 },
///     .{ .tag = diskfont.DFA_Italic, .data = 1 },
///     .{ .tag = utility.TAG_DONE, .data = 0 },
/// };
/// const font = dfb.OpenOutlineFontTagList("sans.font", &tags) orelse return;
/// defer dfb.CloseOutlineFont(font);
/// ```
pub fn OpenOutlineFontTagList(dfb: *DiskfontBase, name: [*:0]const u8, tags: ?[*]const utility.TagItem) ?*diskfont.OutlineFont {
    const asked = _face.askedOf(dfb.utility_base, tags, graphics.FS_NORMAL);
    const sys = dfb.sys_base;
    sys.ObtainSemaphore(&dfb.load_lock);
    defer sys.ReleaseSemaphore(&dfb.load_lock);
    return _face.openNearest(dfb, name, &asked);
}
