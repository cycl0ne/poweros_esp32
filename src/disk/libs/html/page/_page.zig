// SPDX-License-Identifier: MIT
//! What the page calls share: a page as the library holds it - the
//! module's page (`engine/page/`), the libraries it was made with, open
//! for as long as it lives, and the two seams over them: css.library's
//! calls for its styles, and diskfont.library's fonts, measured and
//! drawn by graphics.library, for its text. unicode.library, open with
//! them, says what each character is and where a text breaks.
//!
//! **A font** is the one a style's `font-family` list asks for, found as
//! svg.datatype finds it: CSS's generic families as font.prefs names
//! them (`GenericFamily`), any other by its fonts' own name or its
//! contents file's (`FindFamily`), and Arial, Helvetica, Times New Roman
//! and Courier New - and their stand-ins' names - as the generic family
//! the disk's fonts are drawn to the widths of, where the disk has no
//! family of the name. When the list names nothing the disk has, the
//! page's text is in the serif family, as a browser's is. It is opened
//! as a TextFont at the size the style asks, to the 64th of a pixel,
//! in the face its weight, width and slant ask (`OpenDiskFont` with
//! `DFA_Em`), and every width is graphics' own, so what is laid out is
//! what is drawn. The gap between lines, the heights of an x and a
//! capital and the lines a text is decorated with are its outline's,
//! from truetype.library; a font whose `OS/2` table asks to be set by
//! its typographic measures (`USE_TYPO_METRICS`) has its line's ascent,
//! descent and gap from those, as Chrome sets it (1.53). Where the disk
//! has no font for a text at all, not even a serif, it is in the ROM's
//! font, at 8 or 16 rows.
//!
//! **Bidirectional text**: the levels of a block's text are
//! truetypeshaping.library's (`BidiLevels`, 1.11), opened the first
//! time a page has text that is not all read from left to right; a run
//! read from right to left is measured and drawn so by graphics
//! (`RPTAG_TextDirection`, 0.61). Without truetypeshaping.library a
//! page's text is read from left to right.
//!
//! **Hyphenation**: text whose style asks for it (`hyphens: auto`) is
//! hyphenated by its language's patterns, as locale.library's
//! `Hyphenate` (1.10) finds them in LOCALE:Hyphenation; the library is
//! opened the first time a page asks it (1.51). Without it, or before
//! 1.10, no text is hyphenated so, and where a language has no
//! patterns, its text is not.

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const css = sdk.css;
const html = sdk.html;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const truetype = sdk.truetype;
const utility = sdk.utility;
const http = sdk.http;
const exec = sdk.exec;
const rtg = sdk.rtg;
const CSSBase = sdk.interface.css.CSSBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const TrueTypeBase = sdk.interface.truetype.TrueTypeBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const UnicodeBase = sdk.interface.unicode.UnicodeBase;
const DosBase = sdk.interface.dos.DosBase;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const TrueTypeShapingBase = sdk.interface.truetypeshaping.TrueTypeShapingBase;
const VectorBase = sdk.interface.vector.VectorBase;
const RegExpBase = sdk.interface.regexp.RegExpBase;
const regexp = sdk.regexp;
const LocaleBase = sdk.interface.locale.LocaleBase;
const locale = sdk.locale;
const TimerBase = sdk.interface.timer.TimerBase;
const timer = sdk.devices.timer;
const vector = sdk.vector;
const truetypeshaping = sdk.truetypeshaping;
const datatypes = sdk.datatypes;
const dtc = datatypes.datatypesclass;
const pic = datatypes.pictureclass;
const intuition = sdk.intuition;
const dos = sdk.dos;
const font_prefs = sdk.prefs.font;
const caption_prefs = sdk.prefs.captions;
const engine = @import("html");
pub const seam = engine.page_seam;
const _base = @import("../html_base.zig");
const HTMLBase = _base.HTMLBase;
const _webfont = @import("_webfont.zig");
const _runs = @import("_runs.zig");
const _measures = @import("_measures.zig");
const heap_mod = @import("heap");
const _look = @import("_look.zig");

/// The first revisions with what a page takes: css.library's MathML -
/// `math-depth`, `math-style`, `font-size: math` scaled by what the font
/// hook says (`css.FontMetrics.script_scale_down`, 1.26) -, its shadow
/// trees of a page's own (`CSSA_Tree`, `css.Element.shadow_tree` and
/// `slotted`, 1.25), its
/// `hyphenate-limit-chars` at the end of `css.Text` (1.24), its room for
/// `0` set upright (`css.FontMetrics.zero_upright`, filled by the font
/// hook, 1.22), its text of
/// East Asia at the end of `css.Text` (`text_combine_upright`, the ruby's
/// and the emphasis marks' properties, 1.21 - a restyle compares the whole
/// group), its transforms
/// in three dimensions (`css.Effects`' `perspective`, `transform_style`,
/// `backface_visibility`, read by html.library 1.21: 1.20), its states
/// that reach (`StateEffects`) and its walks begun again
/// (`RestartCascade`, 1.14), its own fonts of a page (`FontFace`, 1.12)
/// and diskfont.library's fonts added from memory (`AddFontData`, 1.19);
/// css.library's fields, pointer and scrolling (`css.UI`, 1.11), its grids (`css.Grid`, 1.10),
/// its effects (1.9), `align-content: safe` and the display before a box
/// was made a block (1.8), diskfont.library's faces at an em (1.17),
/// graphics.library's text read from right to left (0.61), with its
/// pictures again and again (`TilePixelArray`, 0.60) and its fonts
/// described by tags (0.59).
pub const CSS_REVISION = 26;
/// The first css.library that runs animations and transitions: the
/// cascade reads `css.Element`'s times, and starts transitions.
pub const TRANSITIONS_REVISION = 17;
/// The first css.library that styles on several cores: a page's
/// elements gathered (`GatherElement`) and styled ahead on its workers
/// (`StyleAheadTagList`, `CSSA_Workers`); on one before it every element
/// is styled in the walk.
pub const AHEAD_REVISION = 30;
/// The first css.library that styles WebVTT cues: `::cue` and
/// `::cue()` (`CSSPE_CUE`, `StyleCue`, 1.31); with one before it a
/// cue's text is drawn in the system's look for cues alone.
pub const CUE_REVISION = 31;
/// The first css.library that cascades a track's own sheets with the
/// page's (`AttachCueSheets`, 1.33); with one before it they are passed
/// over.
pub const CUE_SHEETS_REVISION = 33;
/// The first css.library whose font hook's metrics hold the face's
/// normal line (`css.FontMetrics.line_spacing`, 1.36), for `lh` and
/// `rlh` where `line-height` is `normal`; one before has no room for it.
pub const LINE_SPACING_REVISION = 36;
/// The first css.library whose font hook's metrics end with the script
/// of the language they are asked in (`css.FontMetrics.script`, 1.37),
/// and whose styles keep their effective zoom (`css.Box.effective_
/// zoom`) and `text-spacing-trim`; one before has no room for them.
pub const SCRIPT_REVISION = 37;
/// The first css.library whose font groups keep the script of their
/// element's language (`css.Font.script`, 1.38), the language their
/// text is shaped in; one before leaves its struct's padding there.
pub const FONT_SCRIPT_REVISION = 38;
/// The first css.library whose styles keep `text-justify`
/// (`css.Text.text_justify`, 1.39); one before leaves its struct's
/// padding there, and every justified line widens as `auto` has it.
pub const TEXT_JUSTIFY_REVISION = 39;
/// The first css.library that answers counter styles (`CounterStyle`,
/// 1.41): `@counter-style` rules, `symbols()`, the predefined styles;
/// with one before it a marker knows the styles counters.zig has its
/// own.
pub const COUNTER_STYLE_REVISION = 41;
/// The first css.library whose styles keep `text-box-trim` and
/// `text-box-edge` (`css.Layout.text_box_trim`, `css.Text.text_box_edge`,
/// 1.41); one before ends its structs before them, and no line is
/// trimmed.
pub const TEXT_BOX_REVISION = 41;
/// The first css.library whose styles keep `baseline-source`
/// (`css.Layout.baseline_source`, 1.41); one before ends its struct
/// before it, and an inline block is aligned by the baseline `auto`
/// gives it.
pub const BASELINE_SOURCE_REVISION = 41;
/// The first css.library whose styles keep `initial-letter`
/// (`css.Layout.initial_letter`, 1.42); one before ends its struct
/// before it, and a `::first-letter` is an inline box.
pub const INITIAL_LETTER_REVISION = 42;
/// The first css.library that positions by anchors (1.42): the anchor
/// fields of `css.Position`, `CalcValueWith`, `StylePositionTry`; one
/// before ends its struct before them, and nothing is placed by an
/// anchor.
pub const ANCHOR_REVISION = 42;
/// The first css.library whose styles keep `clip` (`css.Effects.clip`,
/// 1.42); one before ends its struct before it, and no box is clipped by
/// one.
pub const CLIP_RECT_REVISION = 42;
/// The first css.library whose styles keep gap decorations
/// (`css.Style.gaps`, 1.42); one before has `css.Columns`' one column
/// rule, for multi-column containers only.
pub const GAPS_REVISION = 42;
/// The first css.library whose styles keep `margin-trim`
/// (`css.Layout.margin_trim`, 1.43); one before ends its struct before
/// it, and no margin is trimmed.
pub const MARGIN_TRIM_REVISION = 43;
/// The first css.library whose styles keep `corner-shape`
/// (`css.Edges.corner_shape`, 1.43); one before ends its struct before
/// it, and every corner is round.
pub const CORNER_SHAPE_REVISION = 43;
/// The first css.library whose styles keep `text-decoration-inset`
/// (`css.Box.text_decoration_inset`, 1.43); one before ends its struct
/// before it, and no decoration line is inset.
pub const DECORATION_INSET_REVISION = 43;
/// The first css.library whose styles keep `text-autospace`
/// (`css.Text.text_autospace`, 1.43); one before ends its struct before
/// it, and no space is put between ideographs and letters.
pub const TEXT_AUTOSPACE_REVISION = 43;
/// The first css.library whose styles keep `text-fit`
/// (`css.Text.text_fit`, 1.43); one before ends its struct before it.
pub const TEXT_FIT_REVISION = 43;
/// The first css.library whose styles keep `border-shape`
/// (`css.Effects.border_shape`, 1.43); one before ends its struct before
/// it, and no border is shaped.
pub const BORDER_SHAPE_REVISION = 43;
/// The first css.library whose `background-clip` reads `border-area`
/// (`css.BackgroundClip.border_area`, 1.43); one before has no such
/// value, and no background is clipped to its border's area.
pub const BORDER_AREA_REVISION = 43;
/// The first css.library whose styles keep `flex-wrap: balance` and
/// `flex-line-count` (`css.Layout.flex_wrap_balance`, 1.43); one before
/// ends its struct before them, and every flex line is filled greedily.
pub const FLEX_BALANCE_REVISION = 43;
/// The first css.library that reads Blink's `__qem` in a user agent's
/// sheet and keeps which margins are quirky (`css.Layout.margin_quirk`,
/// 1.44); one before ends its struct before it, and no margin is
/// passed over.
pub const MARGIN_QUIRK_REVISION = 44;
/// The first css.library whose styles keep `-webkit-text-security`
/// (`css.Text.text_security`, 1.44); one before ends its struct before
/// it, and no text is masked.
pub const TEXT_SECURITY_REVISION = 44;
/// The first css.library whose styles keep `-webkit-box-reflect`
/// (`css.Effects.box_reflect`, 1.44); one before ends its struct before
/// it, and no box is reflected.
pub const BOX_REFLECT_REVISION = 44;
/// The first css.library whose styles keep `frame-sizing`
/// (`css.Layout.frame_sizing`, 1.45); one before ends its struct before
/// it, and no frame is sized by its content.
pub const FRAME_SIZING_REVISION = 45;
/// The first css.library that keeps both pictures of a
/// `-webkit-cross-fade()` (`css.ImageKind.cross_fade`, 1.45); one before
/// keeps the picture it shows more of.
pub const CROSS_FADE_REVISION = 45;
/// The first css.library with scroll markers and buttons
/// (`css.Pseudo.scroll_marker` and the rest, `ElementState.target_current`,
/// `css.UI.scroll_marker_group`, 1.47); one before ends its enum and
/// structs before them, and no scroll container gets markers or buttons.
pub const SCROLL_MARKERS_REVISION = 47;
/// The first css.library that styles a `<select>` with `appearance:
/// base-select` (`css.Pseudo.picker_select`, `picker_icon`, `checkmark`,
/// 1.47); one before draws every `<select>` as auto.
pub const BASE_SELECT_REVISION = 47;
/// The first css.library with `::permission-icon`
/// (`css.Pseudo.permission_icon`, 1.47); one before draws a permission
/// element's icon as its UA style says.
pub const PERMISSION_ICON_REVISION = 47;
/// The first css.library whose styles keep `object-view-box`
/// (`css.Effects.object_view_box`, 1.47); one before ends its struct
/// before it, and every picture shows whole.
pub const OBJECT_VIEW_BOX_REVISION = 47;
/// The first css.library with `::before::marker` and `::after::marker`
/// (`css.Pseudo.before_marker`, `after_marker`, 1.48); one before ends
/// its enum before them, and such a marker is styled by the system's
/// `::marker` rule alone.
pub const NESTED_MARKER_REVISION = 48;
/// The first css.library that matches `:visited` for a link the page
/// says was visited (`css.ElementState.visited`, 1.48); one before
/// matches it for none.
pub const VISITED_REVISION = 48;
/// The first css.library whose styles keep SVG 2's geometry properties
/// (`css.Shape.x` ... `d`, 1.49); one before ends its struct before
/// them, and an inline svg's shapes are drawn by their attributes alone.
pub const SVG_GEOMETRY_REVISION = 49;
/// The first css.library with the scroll bars' parts' pseudo-elements
/// (`css.Pseudo.webkit_scrollbar` ... `webkit_resizer`, `ElementState.
/// bar_horizontal` ..., 1.49); one before ends its enums before them,
/// and every bar is drawn as the system's.
pub const SCROLLBAR_PARTS_REVISION = 49;
/// The first css.library whose filters keep the address of the sheet
/// each was written in (`css.Filter.base`, 1.49), and a box's
/// `clip-path` too (`css.Box.clip_path_base`); one before ends the
/// structs before them - its lists' filters 64 bytes apart -, and such
/// an address is read against the page's.
pub const FILTER_BASE_REVISION = 49;
/// The first exec that tells how many cores it runs on (`CoreCount`).
pub const EXEC_CORES_REVISION = 33;
pub const DISKFONT_REVISION = 19;
pub const GRAPHICS_REVISION = 61;
/// A picture made from the bytes the hook fetched (`DTST_MEMORY`).
pub const DATATYPES_REVISION = 2;
/// The levels of bidirectional text (`BidiLevels`).
pub const TRUETYPESHAPING_REVISION = 11;
/// A gradient's colours mixed as CSS mixes them (`PAINTF_SPACE`).
pub const VECTOR_REVISION = 6;
/// An image painted where a plane with depth is seen
/// (`PAINTF_PROJECTIVE`): a 3D transform drawn as it is; before it, by its
/// 2D part.
pub const VECTOR_PROJECTIVE_REVISION = 7;
/// A layer that keeps its alpha (`BMTAG_Alpha`), for a page's effects;
/// a page is drawn without them on graphics before it.
pub const GRAPHICS_ALPHA_REVISION = 63;
/// The glyphs a text is drawn with told (`TextGlyphs`), for a page's
/// text stroked (`-webkit-text-stroke`); drawn without its stroke on
/// graphics before it.
pub const GRAPHICS_GLYPHS_REVISION = 64;
/// Text set from its advances in 64ths of a pixel
/// (`RPTAG_FractionalText`, `TextLength64`), measured and drawn as a
/// browser sets it (1.50); in whole pixels on graphics before it.
pub const GRAPHICS_FRACTIONAL_REVISION = 67;
/// Words hyphenated by their language (`Hyphenate`), for `hyphens:
/// auto`; none before it.
pub const LOCALE_REVISION = 10;

/// Whether graphics sets text from advances in 64ths of a pixel.
pub fn fractional(gb: *GraphicsBase) bool {
    const gfx = gb.lib();
    return gfx.version != graphics.GRAPHICS_VERSION or gfx.revision >= GRAPHICS_FRACTIONAL_REVISION;
}

/// How far `text` moves the point on `rp`, in 64ths of a pixel: its
/// advances unrounded where graphics sets them so (`TextLength64`),
/// else its whole pixels.
pub fn lengthOf(gb: *GraphicsBase, rp: *graphics.RastPort, text: []const u8) i32 {
    if (text.len == 0) return 0;
    if (fractional(gb)) return gb.TextLength64(rp, text.ptr, @intCast(text.len));
    return gb.TextLength(rp, text.ptr, @intCast(text.len)) * seam.unit;
}

/// The whole pixel a RastPort's cursor goes to for a text drawn from
/// `at`, in 64ths of a pixel: the one at or before it where graphics
/// sets text from 64ths - the rest is the point's fraction past it
/// (`placeFraction`) -, else the one `at` rounds to.
pub fn cursorOf(gb: *GraphicsBase, at: i32) i32 {
    return if (fractional(gb)) @divFloor(at, seam.unit) else pixels(at);
}

/// The 64ths of a pixel `rp`'s point stands past its cursor (`cursorOf`)
/// for a text drawn from `at`, set (`RPTAG_TextFraction`, graphics 0.67):
/// each glyph then lands on the pixel its place on the page rounds to,
/// as a browser draws it (1.50). After `Move`, which sets it to 0;
/// nothing on a graphics before 0.67.
pub fn placeFraction(gb: *GraphicsBase, rp: *graphics.RastPort, at: i32) void {
    if (!fractional(gb)) return;
    gb.SetRPAttrs(rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextFraction, .data = @intCast(@mod(at, seam.unit)) }, .{} });
}

/// `rp`'s point put `at` 64ths of a pixel along a line, on the row
/// `baseline` (`cursorOf`, `placeFraction`).
pub fn moveAlong(gb: *GraphicsBase, rp: *graphics.RastPort, at: i32, baseline: i32) void {
    gb.Move(rp, cursorOf(gb, at), baseline);
    placeFraction(gb, rp, at);
}

/// `rp`'s point put in the column `x`, `at` 64ths of a pixel down it
/// (`cursorOf`, `placeFraction`).
pub fn moveDown(gb: *GraphicsBase, rp: *graphics.RastPort, x: i32, at: i32) void {
    gb.Move(rp, x, cursorOf(gb, at));
    placeFraction(gb, rp, at);
}

/// A page as the library holds it.
pub const Held = struct {
    hb: *HTMLBase,
    document: *const html.Document,
    page: *engine.page.Page,
    cb: *CSSBase,
    gb: *GraphicsBase,
    db: *DiskfontBase,
    /// For the measures only an outline has; null without truetype.library.
    tb: ?*TrueTypeBase,
    ub: *UtilityBase,
    unicode_base: *UnicodeBase,
    /// What text is measured on: a RastPort on a pixel of its own.
    rp: *graphics.RastPort,
    pixel: u32 = 0,
    surface: rtg.Surface = .{},
    screen: html.Screen = .{},
    fetch: ?*const html.FetchHook = null,
    /// How a picture of another origin is fetched in CORS mode
    /// (`HPA_CorsFetch`, since 1.74).
    cors_fetch: ?*const html.CorsFetchHook = null,
    /// What the program does with the page's `<meta http-equiv=refresh>`
    /// (`HPA_Refresh`, since 1.75), and whether it was told
    /// (`tellRefresh`).
    refresh_hook: ?*const html.RefreshHook = null,
    refresh_told: bool = false,
    /// Which links the user visited (`HPA_Visited`, since 1.78).
    visited_hook: ?*const html.VisitedHook = null,
    /// Scroll markers and buttons told by their own `Hit.part`
    /// (`HPA_ScrollParts`, since 1.78).
    scroll_parts: bool = false,
    /// The bytes of `data:` addresses fetched and not yet released,
    /// decoded here and not by the hook.
    decoded: [4]?[]u8 = @splat(null),
    look: u32 = html.HTMLLOOK_SYSTEM,
    /// The user's sheet, copied.
    user_sheet: ?[]u8 = null,
    /// The families of the system's look, as font.prefs names them.
    document_family: [font_prefs.value_len:0]u8 = @splat(0),
    code_family: [font_prefs.value_len:0]u8 = @splat(0),
    /// What the page found on FONTS: and the faces it opened, kept for
    /// its other fonts.
    found: Found = .{},
    /// The files of its own fonts, fetched (`_webfont.zig`, 1.7).
    web: _webfont.Fonts = .{},
    font_hook: css.FontHook = .{ .function = fontHook },
    /// datatypes.library, opened for the first picture the page names;
    /// null before, and where it cannot be.
    dt: ?*DataTypesBase = null,
    dt_tried: bool = false,
    /// truetypeshaping.library, opened for the first text not all read
    /// from left to right; null before, and where it cannot be.
    tsb: ?*TrueTypeShapingBase = null,
    tsb_tried: bool = false,
    /// vector.library, opened for the first page drawn with effects -
    /// rounded corners, gradients, shadows, groups -; null before, and
    /// where it cannot be.
    vb: ?*VectorBase = null,
    vb_tried: bool = false,
    /// regexp.library, opened for the first field with a `pattern`;
    /// null before, and where it cannot be. Its patterns compiled, the
    /// last few, kept with their sources, one that does not compile too;
    /// both under `lazy`.
    rb: ?*RegExpBase = null,
    rb_tried: bool = false,
    patterns: [most_patterns]Pattern = @splat(.{}),
    patterns_next: u32 = 0,
    /// locale.library, opened for the first word to be hyphenated by its
    /// language (1.51) - since 1.59 as the page is made, for the user's
    /// languages, where they are asked for (`languages`) -; null before,
    /// and where it cannot be. Opened under `lazy`.
    lb: ?*LocaleBase = null,
    lb_tried: bool = false,
    /// The user's languages, by commas, as `languages` found them
    /// (since 1.59).
    languages: [most_languages]u8 = undefined,
    /// Held a moment while what a drawing makes the first time it needs
    /// it is made - vector.library opened, a picture turned (1.23):
    /// several tasks may draw the page at once.
    lazy: exec.SignalSemaphore = undefined,
    /// The outlines of the fonts the page's stroked text and its text in
    /// colour are drawn from, opened as it is painted (1.23).
    outlines: Outlines = .{},
    /// The outlines of the fonts its formulas are laid out by - their
    /// MATH tables, their glyphs by number (`seam.Fonts.table`, 1.53) -,
    /// opened as the page is laid out, on the task that lays it out: one
    /// stays open as long as its font.
    math_outlines: Outlines = .{},
    /// The layers of the groups that move, kept as drawn (`HDPL_MOVING`).
    kept: [engine.page_paint.Layers.most_moving]Kept = @splat(.{}),
    /// What its texts measured in the faces it keeps (`measure`).
    measures: _measures.Measures = .{},
    /// The fonts other than their faces' own its texts are drawn in, in
    /// the faces it keeps (`fallbacksIn`, since 1.57).
    fallbacks: _measures.Fallbacks = .{},
    /// Where its texts' glyphs cross the bands of the lines that skip
    /// their ink, in the faces it keeps (`interceptsIn`, since 1.73).
    crossed: engine.page_ink.Cuts = .{},
    /// The memory of its page in the engine: all it holds, given back
    /// with it (1.8).
    heap: heap_mod.Heap = undefined,
    /// timer.device, for the page's time - its animations' and
    /// transitions' (1.12) -: the E-clock, in microseconds since the
    /// page was made. Not open, and the time stands still at 0, as in
    /// the host tests.
    clock: timer.TimeRequest = .{},
    clock_open: bool = false,
    clock_start: u64 = 0,
    /// The user wants less motion (`HPA_ReducedMotion`).
    reduced_motion: bool = false,
    /// Its faces at the sizes its layers drawn at a scale draw them
    /// (`_zoom.zig`, since 1.62).
    zoomed: @import("_zoom.zig").Zoomed = .{},
    /// The page plays its films and sounds (`HPA_Media`, since 1.58).
    media: bool = false,
    /// The program's hooks for what a film's controls ask of it - picture
    /// in picture, a download, the settings of captions (since 1.65).
    pip_hook: ?*const html.PictureInPictureHook = null,
    download_hook: ?*const html.DownloadHook = null,
    captions_hook: ?*const html.CaptionSettingsHook = null,
};

/// The E-clock now, in microseconds; 0 without timer.device.
fn eclock(h: *const Held) u64 {
    if (!h.clock_open) return 0;
    const tb: *TimerBase = @ptrCast(@alignCast(h.clock.node.device.?));
    var value: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&value);
    if (rate == 0) return 0;
    const ticks = value.toTicks();
    return ticks / rate * 1_000_000 + ticks % rate * 1_000_000 / rate;
}

/// timer.device opened for the page's time; where it cannot be, the time
/// stands still.
pub fn openClock(h: *Held) void {
    const sys = h.hb.sys_base;
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &h.clock.node, 0) != 0) return;
    h.clock_open = true;
    h.clock_start = eclock(h);
}

pub fn closeClock(h: *Held) void {
    if (!h.clock_open) return;
    h.hb.sys_base.CloseDevice(&h.clock.node);
    h.clock_open = false;
}

/// What tells the engine's page its time, in seconds.
pub fn seconds(h: *Held) seam.Seconds {
    return .{ .context = h, .now = secondsNow };
}

fn secondsNow(context: ?*anyopaque) f64 {
    const h: *Held = @ptrCast(@alignCast(context.?));
    if (!h.clock_open) return 0;
    return @as(f64, @floatFromInt(eclock(h) -% h.clock_start)) / 1_000_000;
}

/// The memory of the page in the engine: its heap (1.8).
pub fn pageMemoryOf(h: *Held) engine.memory.Memory {
    return .{ .context = &h.heap, .allocFn = heap_mod.Heap.alloc, .freeFn = heap_mod.Heap.free };
}

/// Whether `node` is of `h`'s document, or of the document of a frame's
/// page in it (`nested.zig`, since 1.75): what the calls that take a
/// node ask of it.
pub fn ownsNode(h: *const Held, node: *const html.Node) bool {
    if (engine.tree.rootOf(node) == h.document.node) return true;
    return engine.page.nested.pageOf(h.page, node) != null;
}

pub fn heldOf(page: *html.Page) *Held {
    return @ptrCast(@alignCast(page));
}

pub fn heldOfConst(page: *const html.Page) *const Held {
    return @ptrCast(@alignCast(page));
}

/// The libraries a page takes opened, each at the revision it needs;
/// false, with none left open, where one cannot be.
pub fn openLibraries(h: *Held) bool {
    const sys = h.hb.sys_base;
    const css_lib = sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse return false;
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, graphics.GRAPHICS_VERSION) orelse {
        sys.CloseLibrary(css_lib);
        return false;
    };
    const df_lib = sys.OpenLibrary(diskfont.DISKFONTNAME, diskfont.DISKFONT_VERSION) orelse {
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    };
    const ut_lib = sys.OpenLibrary(utility.UTILITYNAME, 0) orelse {
        sys.CloseLibrary(df_lib);
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    };
    const unicode_lib = sys.OpenLibrary(sdk.unicode.UNICODENAME, 1) orelse {
        sys.CloseLibrary(ut_lib);
        sys.CloseLibrary(df_lib);
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    };
    const too_old = (css_lib.version == css.CSS_VERSION and css_lib.revision < CSS_REVISION) or
        (gfx_lib.version == graphics.GRAPHICS_VERSION and gfx_lib.revision < GRAPHICS_REVISION) or
        (df_lib.version == diskfont.DISKFONT_VERSION and df_lib.revision < DISKFONT_REVISION);
    if (too_old) {
        sys.CloseLibrary(unicode_lib);
        sys.CloseLibrary(ut_lib);
        sys.CloseLibrary(df_lib);
        sys.CloseLibrary(gfx_lib);
        sys.CloseLibrary(css_lib);
        return false;
    }
    h.cb = @ptrCast(css_lib);
    h.gb = @ptrCast(gfx_lib);
    h.db = @ptrCast(df_lib);
    h.ub = @ptrCast(ut_lib);
    h.unicode_base = @ptrCast(unicode_lib);
    h.tb = if (sys.OpenLibrary(truetype.TRUETYPENAME, truetype.TRUETYPE_VERSION)) |l| @ptrCast(l) else null;
    return true;
}

pub fn closeLibraries(h: *Held) void {
    const sys = h.hb.sys_base;
    for (&h.patterns) |*kept| forgetPattern(h, kept);
    if (h.rb) |rb| sys.CloseLibrary(rb.lib());
    if (h.lb) |lb| sys.CloseLibrary(lb.lib());
    if (h.vb) |vb| sys.CloseLibrary(@ptrCast(@alignCast(vb)));
    if (h.tsb) |tsb| sys.CloseLibrary(@ptrCast(@alignCast(tsb)));
    if (h.dt) |dt| sys.CloseLibrary(@ptrCast(@alignCast(dt)));
    if (h.tb) |tb| sys.CloseLibrary(@ptrCast(@alignCast(tb)));
    sys.CloseLibrary(h.unicode_base.lib());
    sys.CloseLibrary(@ptrCast(@alignCast(h.ub)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.db)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.gb)));
    sys.CloseLibrary(@ptrCast(@alignCast(h.cb)));
}

/// The RastPort text is measured on: a pixel of the Held's own, its
/// text set from advances in 64ths (graphics.library 0.67, 1.50).
pub fn makeMeasurer(h: *Held) bool {
    h.surface = .{ .pixels = @ptrCast(&h.pixel), .width = 1, .height = 1, .pitch = 4, .size_bytes = 4, .format = .bgra32 };
    const tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&h.surface) },
        .{ .tag = graphics.RPTAG_FractionalText, .data = 1 },
        .{},
    };
    h.rp = h.gb.CreateRastPortTagList(&tags) orelse return false;
    return true;
}

// --- the styling seam ----------------------------------------------------------

pub fn styler(h: *Held) seam.Styler {
    return .{ .context = h, .vtable = &styler_vtable };
}

const styler_vtable = seam.Styler.VTable{
    .parseSheet = parseSheet,
    .disposeSheet = disposeSheet,
    .parseDeclarations = parseDeclarations,
    .parseHints = parseHints,
    .disposeDeclarations = disposeDeclarations,
    .createCascade = createCascade,
    .disposeCascade = disposeCascade,
    .addSheet = addSheet,
    .usesHas = usesHas,
    .markWords = markWords,
    .mark = mark,
    .style = style,
    .stylePseudo = stylePseudo,
    .styleOver = styleOver,
    .leave = leave,
    .enterShadowTree = enterShadowTree,
    .leaveShadowTree = leaveShadowTree,
    .reset = reset,
    .calc = calc,
    .systemColour = systemColour,
    .matchMedia = matchMedia,
    .sourceSize = sourceSize,
    .stateEffects = stateEffects,
    .restart = restart,
    .startTransitions = startTransitions,
    .freeTransitions = freeTransitions,
    .gather = gather,
    .styleAhead = styleAhead,
    .styleCue = styleCue,
    .attachCueSheets = attachCueSheets,
    .counterStyle = counterStyle,
    .calcWith = calcWith,
    .stylePositionTry = stylePositionTry,
};

/// How many tasks may style a page's cascade at once (`CSSA_Workers`):
/// as many as the machine has cores, where css.library styles ahead on
/// them and exec tells how many; else one, and nothing is gathered
/// (`seam.Settings.workers`, since 1.57).
pub fn workers(h: *const Held) u32 {
    const sys = h.hb.sys_base;
    const cb = h.cb;
    if (cb.lib().version == css.CSS_VERSION and cb.lib().revision < AHEAD_REVISION) return 1;
    if (sys.lib().version == 1 and sys.lib().revision < EXEC_CORES_REVISION) return 1;
    return @max(sys.CoreCount(), 1);
}

fn cssOf(context: *anyopaque) *CSSBase {
    const h: *Held = @ptrCast(@alignCast(context));
    return h.cb;
}

fn parseSheet(context: *anyopaque, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8, tree: u32) ?*css.Sheet {
    var media_z: [256:0]u8 = undefined;
    var tags: [5]utility.TagItem = undefined;
    var n: usize = 0;
    tags[n] = .{ .tag = css.CSSA_Origin, .data = @intFromEnum(origin) };
    n += 1;
    if (tree != 0) {
        tags[n] = .{ .tag = css.CSSA_Tree, .data = tree };
        n += 1;
    }
    if (address) |a| {
        tags[n] = .{ .tag = css.CSSA_Address, .data = @intFromPtr(a) };
        n += 1;
    }
    if (media) |m| {
        // A list too long for the room is taken as one for every medium.
        if (m.len < media_z.len) {
            @memcpy(media_z[0..m.len], m);
            media_z[m.len] = 0;
            tags[n] = .{ .tag = css.CSSA_Media, .data = @intFromPtr(&media_z) };
            n += 1;
        }
    }
    tags[n] = .{};
    return cssOf(context).ParseSheetTagList(bytes.ptr, bytes.len, &tags);
}
fn disposeSheet(context: *anyopaque, sheet: *css.Sheet) void {
    cssOf(context).DisposeSheet(sheet);
}
fn parseDeclarations(context: *anyopaque, text: []const u8) ?*css.Declarations {
    return cssOf(context).ParseDeclarations(text.ptr, text.len);
}
fn parseHints(context: *anyopaque, hints: []const css.Hint) ?*css.Declarations {
    return cssOf(context).ParseHints(hints.ptr, @intCast(hints.len));
}
fn disposeDeclarations(context: *anyopaque, d: *css.Declarations) void {
    cssOf(context).DisposeDeclarations(d);
}

/// A cascade's tags from what the page is styled for.
fn cascadeTags(settings: *const seam.Settings, tags: *[13]utility.TagItem) void {
    tags.* = .{
        .{ .tag = css.CSSA_Width, .data = @intFromFloat(@max(0, settings.width)) },
        .{ .tag = css.CSSA_Height, .data = @intFromFloat(@max(0, settings.height)) },
        .{ .tag = css.CSSA_Scheme, .data = @intFromEnum(if (settings.dark) css.Scheme.dark else css.Scheme.light) },
        .{ .tag = css.CSSA_Dpi, .data = @intFromFloat(@max(1, settings.dpi)) },
        .{ .tag = css.CSSA_FontSize, .data = @intFromFloat(@max(1, settings.font_size)) },
        .{ .tag = css.CSSA_MonospaceSize, .data = @intFromFloat(@max(1, settings.monospace_size)) },
        .{ .tag = css.CSSA_Quirks, .data = @intFromBool(settings.quirks) },
        if (settings.palette) |p| .{ .tag = css.CSSA_Palette, .data = @intFromPtr(p) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        if (settings.font_hook) |f| .{ .tag = css.CSSA_FontHook, .data = @intFromPtr(f) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{ .tag = css.CSSA_ReducedMotion, .data = @intFromBool(settings.reduced_motion) },
        if (settings.workers > 1) .{ .tag = css.CSSA_Workers, .data = settings.workers } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        // The document's language (since 1.66).
        if (settings.document_language) |l| .{ .tag = css.CSSA_Language, .data = @intFromPtr(l) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{},
    };
}

fn createCascade(context: *anyopaque, settings: *const seam.Settings) ?*css.Cascade {
    var tags: [13]utility.TagItem = undefined;
    cascadeTags(settings, &tags);
    return cssOf(context).CreateCascadeTagList(&tags);
}
fn disposeCascade(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).DisposeCascade(c);
}
fn addSheet(context: *anyopaque, c: *css.Cascade, sheet: *css.Sheet) bool {
    return cssOf(context).AddSheet(c, sheet);
}
fn usesHas(context: *anyopaque, c: *css.Cascade) bool {
    return cssOf(context).CascadeUsesHas(c);
}
fn markWords(context: *anyopaque, c: *css.Cascade) u32 {
    return cssOf(context).CascadeMarkWords(c);
}
fn mark(context: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
    return cssOf(context).MarkElement(c, e);
}
fn style(context: *anyopaque, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
    return cssOf(context).StyleElement(c, e);
}
fn stylePseudo(context: *anyopaque, c: *css.Cascade, pseudo: css.Pseudo) ?*const css.Style {
    return cssOf(context).StylePseudo(c, @intFromEnum(pseudo));
}
fn styleOver(context: *anyopaque, c: *css.Cascade, pseudo: ?css.Pseudo, up: u32, parent: *const css.Style) ?*const css.Style {
    const cb = cssOf(context);
    if (pseudo == .cue and !cuesStyled(cb)) return null;
    return cb.StyleOver(c, if (pseudo) |p| @intFromEnum(p) else css.CSSPE_NONE, up, parent);
}
/// css.library 1.31's: an older one knows no `::cue`.
fn styleCue(context: *anyopaque, c: *css.Cascade, node: *const css.Element, parent: *const css.Style) ?*const css.Style {
    const cb = cssOf(context);
    if (!cuesStyled(cb)) return null;
    return cb.StyleCue(c, node, parent);
}
fn cuesStyled(cb: *CSSBase) bool {
    return !(cb.lib().version == css.CSS_VERSION and cb.lib().revision < CUE_REVISION);
}
/// css.library 1.33's: with an older one a track's own sheets are passed
/// over.
fn attachCueSheets(context: *anyopaque, c: *css.Cascade, sheets: []const *css.Sheet) bool {
    const cb = cssOf(context);
    if (cb.lib().version == css.CSS_VERSION and cb.lib().revision < CUE_SHEETS_REVISION) return false;
    return cb.AttachCueSheets(c, sheets.ptr, @intCast(sheets.len));
}
fn counterStyle(context: *anyopaque, c: *css.Cascade, name: [*:0]const u8, found: *?*const css.CounterStyle) bool {
    const cb = cssOf(context);
    if (cb.lib().version == css.CSS_VERSION and cb.lib().revision < COUNTER_STYLE_REVISION) return false;
    found.* = cb.CounterStyle(c, name);
    return true;
}
/// css.library 1.42's: an older one has no anchors (`ANCHOR_REVISION`).
fn calcWith(context: *anyopaque, e: *const css.Calc, basis: f32, query: *const css.AnchorQuery) f32 {
    const cb = cssOf(context);
    if (!anchorsKept(cb)) return std.math.nan(f32);
    return cb.CalcValueWith(e, basis, query);
}
fn stylePositionTry(context: *anyopaque, c: *css.Cascade, own: *const css.Style, index: u32) ?*const css.Style {
    const cb = cssOf(context);
    if (!anchorsKept(cb)) return null;
    return cb.StylePositionTry(c, own, index);
}
fn anchorsKept(cb: *CSSBase) bool {
    return !(cb.lib().version == css.CSS_VERSION and cb.lib().revision < ANCHOR_REVISION);
}
fn leave(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).LeaveElement(c);
}
fn enterShadowTree(context: *anyopaque, c: *css.Cascade) bool {
    return cssOf(context).EnterShadowTree(c, null);
}
fn leaveShadowTree(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).LeaveShadowTree(c);
}
fn reset(context: *anyopaque, c: *css.Cascade, settings: *const seam.Settings) void {
    var tags: [13]utility.TagItem = undefined;
    cascadeTags(settings, &tags);
    cssOf(context).ResetCascade(c, &tags);
}
fn calc(context: *anyopaque, e: *const css.Calc, basis: f32) f32 {
    return cssOf(context).CalcValue(e, basis);
}
fn systemColour(context: *anyopaque, c: *css.Cascade, element: *const css.Style, colour: css.SystemColour) u32 {
    return cssOf(context).SystemColour(c, element, @intFromEnum(colour));
}
/// An attribute's words ended by a NUL, for a call that takes a C
/// string; null for one longer than `room`.
fn terminated(text: []const u8, room: []u8) ?[*:0]const u8 {
    if (text.len >= room.len) return null;
    @memcpy(room[0..text.len], text);
    room[text.len] = 0;
    return @ptrCast(room.ptr);
}
fn matchMedia(context: *anyopaque, c: *css.Cascade, query: []const u8) ?bool {
    var room: [512]u8 = undefined;
    return cssOf(context).MatchMediaA(c, terminated(query, &room) orelse return null);
}
fn sourceSize(context: *anyopaque, c: *css.Cascade, sizes: []const u8) ?f32 {
    var room: [512]u8 = undefined;
    const width = cssOf(context).SourceSizeA(c, terminated(sizes, &room) orelse return null);
    return if (width >= 0) width else null;
}
fn stateEffects(context: *anyopaque, c: *css.Cascade, element: *const css.Element, states: css.ElementState) u32 {
    return cssOf(context).StateEffects(c, element, &states);
}
fn restart(context: *anyopaque, c: *css.Cascade) void {
    cssOf(context).RestartCascade(c);
}
/// css.library 1.17's: an older one transitions nothing.
fn startTransitions(context: *anyopaque, c: *css.Cascade, e: *css.Element, before: *const css.Style, after: *const css.Style) bool {
    const cb = cssOf(context);
    if (cb.lib().version == css.CSS_VERSION and cb.lib().revision < TRANSITIONS_REVISION) return false;
    return cb.StartTransitions(c, e, before, after);
}
fn freeTransitions(context: *anyopaque, c: *css.Cascade, t: *css.Transitions) void {
    cssOf(context).FreeTransitions(c, t);
}
/// css.library 1.30's: called only where `workers` gave more than one.
fn gather(context: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
    return cssOf(context).GatherElement(c, e);
}
fn styleAhead(context: *anyopaque, c: *css.Cascade, pseudos: u32) u32 {
    const tags = [_]utility.TagItem{
        .{ .tag = css.CSSA_Pseudos, .data = pseudos },
        .{},
    };
    return cssOf(context).StyleAheadTagList(c, &tags);
}

// --- the user's captions ------------------------------------------------------------

/// The user's settings of captions, ENV:Sys/captions.prefs (since
/// 1.66): null where it cannot be read, or its line is not one.
pub fn captionSettings(h: *Held) ?caption_prefs.Settings {
    const sys = h.hb.sys_base;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return null;
    defer sys.CloseLibrary(dos_lib);
    const read = sdk.prefs.loadWhole(sys, @ptrCast(dos_lib), caption_prefs.ENV_FILE) orelse return null;
    defer sys.FreeVec(read.ptr);
    const line = sdk.prefs.firstLine(read) orelse return null;
    var settings: caption_prefs.Settings = .{};
    if (caption_prefs.parse(h.ub, line, &settings) != null) return null;
    return settings;
}

// --- the system's look -------------------------------------------------------------

/// The system's look for documents (decision B): font.prefs' DOCUMENT
/// and CODE fonts - DEFAULT's and FIXED's where it names neither -, each
/// the family CSS names and its em in pixels. Where font.prefs cannot be
/// read or names none, the generic families at the standard's sizes.
pub fn systemLook(h: *Held) engine.page.System {
    var system = engine.page.System{};
    const sys = h.hb.sys_base;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return system;
    defer sys.CloseLibrary(dos_lib);
    const read = sdk.prefs.loadWhole(sys, @ptrCast(dos_lib), font_prefs.ENV_FILE) orelse return system;
    defer sys.FreeVec(read.ptr);
    var line: font_prefs.Line = .{};
    const words = sdk.prefs.firstLine(read) orelse return system;
    if (font_prefs.parse(h.ub, words, &line) != null) return system;
    if (systemFont(h, &line, .document, &h.document_family)) |f| {
        system.document = f.family;
        system.font_size = f.em;
    }
    if (systemFont(h, &line, .code, &h.code_family)) |f| {
        system.code = f.family;
        system.monospace_size = f.em;
    }
    return system;
}

const SystemFont = struct { family: []const u8, em: f32 };

/// One of font.prefs' fonts: its family - the contents file's name
/// without ".font", which `FindFamily` finds - and its em, whole pixels.
/// An outline's rows are its ascender to its descender, so its em is
/// that share of them; a bitmap font's rows are its em.
fn systemFont(h: *Held, line: *const font_prefs.Line, which: font_prefs.Which, name: *[font_prefs.value_len:0]u8) ?SystemFont {
    const text = line.get(which) orelse if (font_prefs.standIn(which)) |other| line.get(other) orelse return null else return null;
    const attr = font_prefs.attrOf(text, name) orelse return null;
    const rows: f32 = @floatFromInt(h.gb.FontRows(&attr));
    var em = rows;
    if (h.tb) |tb| {
        if (h.db.OpenOutlineFontTagList(name, null)) |outline| {
            defer h.db.CloseOutlineFont(outline);
            var fm: truetype.FontMetrics = .{};
            tb.FontMetrics(outline.outline, &fm);
            const tall = fm.ascender - fm.descender;
            if (fm.units_per_em > 0 and tall > 0) em = rows * @as(f32, @floatFromInt(fm.units_per_em)) / @as(f32, @floatFromInt(tall));
        }
    }
    const full = mem.span(@as([*:0]const u8, name));
    const family = if (std.ascii.endsWithIgnoreCase(full, ".font")) full[0 .. full.len - ".font".len] else full;
    if (family.len == 0) return null;
    return .{ .family = family, .em = @max(1, @round(em)) };
}

// --- the text seam ---------------------------------------------------------------

pub fn fonts(h: *Held) seam.Fonts {
    return .{ .context = h, .vtable = &fonts_vtable };
}

const fonts_vtable = seam.Fonts.VTable{
    .open = openFont,
    .close = closeFont,
    .width = widthOf,
    .around = widthAround,
    .column_around = columnAround,
    .levels = levelsOf,
    .painted = painted,
    .column = columnOf,
    .table = tableIn,
    .glyph = glyphOf,
    .glyphBox = glyphBoxOf,
    .ink = inkIn,
    .fallbacks = fallbacksIn,
    .along = alongOf,
    .intercepts = interceptsIn,
};

/// The outline a formula in `face` is laid out by (1.53): its font's,
/// the face's first font - a page's own font's part that holds a space,
/// the face of small capitals' own -, opened the first time; null for a
/// font of bitmaps, or without truetype.library.
fn mathOutline(h: *Held, face: *const Face) ?Outlines.Outline {
    if (face.none or h.tb == null) return null;
    if (h.math_outlines.of(face.font)) |o| return o;
    h.math_outlines.open(h, face.font, face.font);
    return h.math_outlines.of(face.font);
}

/// The bytes of a table of a face's outline (`seam.Fonts.table`).
fn tableIn(context: *anyopaque, font: *anyopaque, tag: u32) ?[]const u8 {
    return tableOf(@ptrCast(@alignCast(context)), @ptrCast(@alignCast(font)), tag);
}

/// The bytes of a table of `face`'s outline; null for a font of bitmaps,
/// or without the table.
pub fn tableOf(h: *Held, face: *const Face, tag: u32) ?[]const u8 {
    const o = mathOutline(h, face) orelse return null;
    var length: u32 = 0;
    const bytes = h.tb.?.FontTable(o.held.?.outline, tag, &length) orelse return null;
    return bytes[0..length];
}

/// The glyph of a character in a face's outline (`seam.Fonts.glyph`).
fn glyphOf(context: *anyopaque, font: *anyopaque, char: u32) u32 {
    const h: *Held = @ptrCast(@alignCast(context));
    const o = mathOutline(h, @ptrCast(@alignCast(font))) orelse return 0;
    return h.tb.?.GlyphIndex(o.held.?.outline, char);
}

/// A glyph's advance and box in a face's outline, scaled to its em
/// (`seam.Fonts.glyphBox`): the advance the fraction below a 64th
/// dropped, as Blink takes a glyph's width, the box's sides each on the
/// nearest 64th (`scaledBox`).
fn glyphBoxOf(context: *anyopaque, font: *anyopaque, glyph: u32, box: *seam.Fonts.GlyphBox) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const o = mathOutline(h, @ptrCast(@alignCast(font))) orelse return false;
    var m: truetype.GlyphMetrics = .{};
    if (!h.tb.?.GlyphMetrics(o.held.?.outline, glyph, &m)) return false;
    box.* = scaledBox(m, o.em, o.units_per_em);
    return true;
}

/// The glyph a character is drawn as in a face and where its ink lies
/// along the line (`seam.Fonts.along`, 1.67), as Blink's `HanKerning`
/// shapes the characters `text-spacing-trim` sorts: laid out by
/// `TextGlyphs` in the run of the face that draws it, after an
/// ideograph of its font (`seam.Fonts.han_before`), unless `alone` -
/// shaped by its font
/// in the face's language as Han, its `locl` forms -, down a column
/// (`down`) standing upright (`TEXTORIENT_UPRIGHT`), its forms for a
/// column; measured in the glyph's outline at its em, across from the
/// point (`GlyphMetrics`), down from the top of its place in a column
/// (`GlyphVerticalMetrics`), each side on the nearest 64th
/// (`scaledBox`). In the font of the chain that draws it: its own, or
/// since 1.70 the fallback that has the character the face's font lacks
/// - shaped with the face's features, as diskfont shapes its fallbacks -,
/// as Blink's `HanKerning` sorts the characters of a run by the font
/// that draws it. False where it is laid out as more than one glyph, in
/// a font of bitmaps, or without truetype.library.
fn alongOf(context: *anyopaque, font: *anyopaque, char: u32, down: bool, alone: bool, out: *seam.Fonts.Along) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    if (face.none or char > 0x10FFFF) return false;
    const tb = h.tb orelse return false;
    var bytes: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(@intCast(char), &bytes) catch return false;
    var it = _runs.runs(h, face, bytes[0..n]);
    const run = it.next() orelse return false;
    if (run.text.len != n) return false;
    const tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = 0 },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = 0 },
        .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{},
    };
    h.gb.SetRPAttrs(h.rp, &tags);
    if (down) h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = @intFromEnum(seam.Orientation.upright) }, .{} });
    defer if (down) h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL }, .{} });
    var room: [8]graphics.TextGlyph = undefined;
    // The font of the chain that draws it, laid out alone.
    const alone_count = h.gb.TextGlyphs(h.rp, &bytes, @intCast(n), &room, room.len);
    if (alone_count != 1) return false;
    const drawn = room[0].font;
    // After an ideograph of that font, so it is shaped as Han
    // (`seam.Fonts.han_before`).
    h.math_outlines.open(h, drawn, run.font);
    var han: ?u21 = null;
    if (!alone) if (h.math_outlines.of(drawn)) |own| {
        for (seam.Fonts.han_before) |c| {
            if (tb.GlyphIndex(own.held.?.outline, c) == 0) continue;
            han = c;
            break;
        }
    };
    var text_room: [8]u8 = undefined;
    const text = seam.Fonts.afterHan(&text_room, han, bytes[0..n]);
    const at: u32 = @intCast(text.len - n);
    const count = h.gb.TextGlyphs(h.rp, text.ptr, @intCast(text.len), &room, room.len);
    if (count > room.len) return false;
    var g: graphics.TextGlyph = undefined;
    var found: u32 = 0;
    for (room[0..count]) |one| {
        if (one.cluster != at) continue;
        g = one;
        found += 1;
    }
    if (found != 1) return false;
    if (g.font != drawn or g.flags & (graphics.GLYPHREQ_TURNED_RIGHT | graphics.GLYPHREQ_TURNED_LEFT) != 0) return false;
    h.math_outlines.open(h, g.font, run.font);
    const o = h.math_outlines.of(g.font) orelse return false;
    const outline = o.held.?.outline;
    const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else tb.GlyphIndex(outline, g.which);
    if (number == 0) return false;
    var m: truetype.GlyphMetrics = .{};
    if (!tb.GlyphMetrics(outline, number, &m)) return false;
    const inked = m.x_max > m.x_min and m.y_max > m.y_min;
    if (!down) {
        const b = scaledBox(m, o.em, o.units_per_em);
        out.* = .{ .glyph = number, .advance = b.advance, .start = if (inked) b.x_min else 0, .end = if (inked) b.x_max else 0 };
        return true;
    }
    var v: truetype.VerticalMetrics = .{};
    if (!tb.GlyphVerticalMetrics(outline, number, &v)) return false;
    // Down from the top of its place: its box turned to the column's
    // way, scaled as a box across is.
    const b = scaledBox(.{ .advance = v.advance, .x_min = if (inked) v.origin_y - m.y_max else 0, .x_max = if (inked) v.origin_y - m.y_min else 0 }, o.em, o.units_per_em);
    out.* = .{ .glyph = number, .advance = b.advance, .start = b.x_min, .end = b.x_max };
    return true;
}

/// Where the ink of a text drawn in a face crosses a band below its
/// baseline (`seam.Fonts.intercepts`, 1.73, for
/// `text-decoration-skip-ink`): its glyphs laid out as `Text` draws
/// them from the text's left - each run of a page's own font from where
/// the one before it ended, the point's fraction kept, each glyph in the
/// font that draws it, as `drawpage.zig`'s outlined text lays them -,
/// each glyph's outline at that font's em crossing the band as Skia's
/// `getIntercepts` finds it (`seam.Fonts.interceptOf`) - once for a
/// glyph against a band, kept (`Outlines.crossings`). None in a font of
/// bitmaps, or without truetype.library. In a face the page keeps, what
/// a text found kept (`Held.crossed`): its glyphs laid out once, not on
/// every layout - a layout after the styles were made again finds them
/// there, as it finds its measures (`Held.measures`).
fn interceptsIn(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []seam.Fonts.Span) usize {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    if (face.none or text.len == 0 or text.len > std.math.maxInt(u32)) return 0;
    if (!face.kept) return interceptsFound(h, face, text, spacing, rtl, fraction, top, bottom, out);
    const key = engine.page_ink.keyOf(face, false, text, spacing, rtl, top, bottom, 0, fraction, null);
    if (h.crossed.find(key, text.len)) |kept| {
        const n = @min(kept.len, out.len);
        for (out[0..n], kept[0..n]) |*o, k| o.* = .{ .from = k[0], .to = k[1] };
        return n;
    }
    const n = interceptsFound(h, face, text, spacing, rtl, fraction, top, bottom, out);
    var room: [128][2]i32 = undefined;
    if (n <= room.len) {
        for (room[0..n], out[0..n]) |*r, o| r.* = .{ o.from, o.to };
        h.crossed.keep(_base.memoryOf(h.hb), key, text.len, room[0..n]);
    }
    return n;
}

/// `interceptsIn` found anew.
fn interceptsFound(h: *Held, face: *const Face, text: []const u8, spacing: seam.Spacing, rtl: bool, fraction: i32, top: i32, bottom: i32, out: []seam.Fonts.Span) usize {
    const tb = h.tb orelse return 0;
    const memory = _base.memoryOf(h.hb);
    var verbs: []u8 = &.{};
    var points: []vector.Point = &.{};
    defer if (verbs.len > 0) memory.free(u8, verbs);
    defer if (points.len > 0) memory.free(vector.Point, points);
    var room: [64]graphics.TextGlyph = undefined;
    const high: f32 = @as(f32, @floatFromInt(top)) / seam.unit;
    const low: f32 = @as(f32, @floatFromInt(bottom)) / seam.unit;
    const base = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(face.font) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = face.soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{},
    };
    // The point: the text's left, its right read from right to left.
    const point: i32 = fraction + if (rtl) measure(h, face, text, spacing, true) else 0;
    h.gb.SetRPAttrs(h.rp, &base);
    var moved: i32 = 0;
    var n: usize = 0;
    // A face of one font draws the text in one run, whose length no run
    // after it needs.
    const one_run = !_runs.split(face);
    var it = _runs.drawn(h, face, text);
    while (it.next()) |run| {
        if (run.text.len == 0) continue;
        h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) }, .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft }, .{} });
        const from = if (rtl) point - moved else point + moved;
        if (!one_run) moved += lengthOf(h.gb, h.rp, run.text);
        placeFraction(h.gb, h.rp, from);
        const count: u32 = @intCast(run.text.len);
        const got = h.gb.TextGlyphs(h.rp, run.text.ptr, count, &room, room.len);
        var glyphs: []graphics.TextGlyph = room[0..@min(got, room.len)];
        var held: ?[]graphics.TextGlyph = null;
        defer if (held) |more| memory.free(graphics.TextGlyph, more);
        if (got > room.len) {
            if (memory.alloc(graphics.TextGlyph, got)) |more| {
                held = more;
                glyphs = more[0..@min(h.gb.TextGlyphs(h.rp, run.text.ptr, count, more.ptr, got), got)];
            }
        }
        const run_x: f32 = @floatFromInt(cursorOf(h.gb, from));
        for (glyphs) |g| {
            if (n == out.len) return n;
            const by_number = g.flags & graphics.GLYPHREQ_NUMBER != 0;
            // Where this glyph crossed this band before: its outline not
            // read again (the span moves with the glyph's origin).
            const kept = h.outlines.crossingAt(h, g.font, g.which, by_number, top, bottom, g.y);
            const local: [2]f32 = if (kept != null and kept.?.font == g.font and kept.?.glyph == g.which and kept.?.number == by_number and
                kept.?.top == top and kept.?.bottom == bottom and kept.?.up == g.y)
                (if (kept.?.crosses) kept.?.span else continue)
            else found: {
                h.outlines.open(h, g.font, run.font);
                const o = h.outlines.of(g.font) orelse continue;
                const outline = o.held.?.outline;
                const number = if (by_number) g.which else tb.GlyphIndex(outline, g.which);
                const segments = segmentsIn(tb, memory, outline, number, &verbs, &points) orelse continue;
                const span = seam.Fonts.interceptOf(segments.verbs[0..segments.verb_count], segments.points[0..segments.point_count], o.scale, 0, @floatFromInt(g.y), high, low);
                if (kept) |c| c.* = .{ .font = g.font, .glyph = g.which, .number = by_number, .top = top, .bottom = bottom, .up = g.y, .crosses = span != null, .span = span orelse .{ 0, 0 } };
                break :found span orelse continue;
            };
            const gx = run_x + @as(f32, @floatFromInt(g.x));
            out[n] = .{ .from = @as(i32, @intFromFloat(@floor((gx + local[0]) * seam.unit))) - fraction, .to = @as(i32, @intFromFloat(@ceil((gx + local[1]) * seam.unit))) - fraction };
            n += 1;
        }
    }
    return n;
}

/// A glyph's outline (`GlyphSegments`) in `verbs` and `points`, grown
/// for it (`interceptsIn`).
fn segmentsIn(tb: *TrueTypeBase, memory: anytype, outline: *truetype.Outline, glyph: u32, verbs: *[]u8, points: *[]vector.Point) ?truetype.Segments {
    var tries: u32 = 0;
    while (tries < 2) : (tries += 1) {
        var segments = truetype.Segments{
            .verbs = if (verbs.len > 0) verbs.ptr else undefined,
            .points = if (points.len > 0) points.ptr else undefined,
            .verb_room = @intCast(verbs.len),
            .point_room = @intCast(points.len),
        };
        const result = tb.GlyphSegments(outline, glyph, &segments);
        if (result == truetype.TRUETYPE_OK) return segments;
        if (result != truetype.TRUETYPEERR_ROOM) return null;
        if (segments.verb_count > verbs.len) {
            if (verbs.len > 0) memory.free(u8, verbs.*);
            verbs.* = memory.alloc(u8, @max(segments.verb_count, 256)) orelse {
                verbs.* = &.{};
                return null;
            };
        }
        if (segments.point_count > points.len) {
            if (points.len > 0) memory.free(vector.Point, points.*);
            points.* = memory.alloc(vector.Point, @max(segments.point_count, 512)) orelse {
                points.* = &.{};
                return null;
            };
        }
    }
    return null;
}

/// How far the ink of a text reaches as it is drawn in a face
/// (`seam.Fonts.ink`, 1.53): its glyphs as `Text` lays them out
/// (`TextGlyphs`) - each run of a page's own font in its font, each
/// glyph in the font of the chain it is of, a fallback's where the
/// font lacks the character, mirrored where it is read from right to
/// left -, each glyph's box in that font's outline at its em, its sides
/// on the nearest 64th (`scaledBox`), where it is laid. False for a text of no ink, in a
/// font of bitmaps, or without truetype.library.
fn inkIn(context: *anyopaque, font: *anyopaque, text: []const u8, rtl: bool, reach: *seam.Fonts.Ink) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    if (face.none or text.len == 0 or text.len > std.math.maxInt(u32)) return false;
    const tb = h.tb orelse return false;
    const memory = _base.memoryOf(h.hb);
    var room: [64]graphics.TextGlyph = undefined;
    var found = false;
    var it = _runs.runs(h, face, text);
    while (it.next()) |run| {
        if (run.text.len == 0) continue;
        const tags = [_]utility.TagItem{
            .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) },
            .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft },
            .{ .tag = graphics.RPTAG_LetterSpacing, .data = 0 },
            .{ .tag = graphics.RPTAG_WordSpacing, .data = 0 },
            .{ .tag = graphics.RPTAG_TextDirection, .data = if (rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
            .{},
        };
        h.gb.SetRPAttrs(h.rp, &tags);
        const count: u32 = @intCast(run.text.len);
        const n = h.gb.TextGlyphs(h.rp, run.text.ptr, count, &room, room.len);
        var glyphs: []graphics.TextGlyph = room[0..@min(n, room.len)];
        var held: ?[]graphics.TextGlyph = null;
        defer if (held) |more| memory.free(graphics.TextGlyph, more);
        if (n > room.len) {
            if (memory.alloc(graphics.TextGlyph, n)) |more| {
                held = more;
                glyphs = more[0..@min(h.gb.TextGlyphs(h.rp, run.text.ptr, count, more.ptr, n), n)];
            }
        }
        for (glyphs) |g| {
            h.math_outlines.open(h, g.font, run.font);
            const o = h.math_outlines.of(g.font) orelse continue;
            const outline = o.held.?.outline;
            const number = if (g.flags & graphics.GLYPHREQ_NUMBER != 0) g.which else tb.GlyphIndex(outline, g.which);
            var m: truetype.GlyphMetrics = .{};
            if (!tb.GlyphMetrics(outline, number, &m)) continue;
            const b = scaledBox(m, o.em, o.units_per_em);
            if (b.x_max <= b.x_min or b.y_max <= b.y_min) continue;
            const ascent = b.y_max + g.y * seam.unit;
            const descent = -(b.y_min + g.y * seam.unit);
            if (found) {
                reach.ascent = @max(reach.ascent, ascent);
                reach.descent = @max(reach.descent, descent);
            } else reach.* = .{ .ascent = ascent, .descent = descent };
            found = true;
        }
    }
    return found;
}

/// The fonts other than `font`'s own that `text` is drawn in, each
/// one's line into `lines` (`seam.Fonts.VTable.fallbacks`, since 1.57):
/// the font of each glyph `TextGlyphs` lays out for each run of it
/// (`_runs.runs`) that is not the face's first font - the fallback
/// graphics.library draws a cluster that font lacks in -, its ascent and
/// descent the whole pixels its bitmaps' baseline and height make, as
/// `openFace` measures a face's own font, and its outline's gap between
/// lines; its `OS/2`'s line where that asks to be set so (`typoLine`).
/// In a face the page keeps, what a text found kept (`Held.fallbacks`):
/// asked of graphics once for each text, not on every layout.
fn fallbacksIn(context: *anyopaque, font: *anyopaque, given: []const u8, lines: []seam.Fonts.Line) usize {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    if (face.none or given.len == 0 or given.len > std.math.maxInt(u32)) return 0;
    // ASCII a system's face draws itself; a page's font may draw it in
    // another of its parts, whose line counts too (since 1.78).
    if (face.web == null and asciiOnly(given)) return 0;
    // A tab or other control character is shaped as a space, as Blink
    // shapes it: no other font's line for a glyph it never draws.
    var spaced: [256]u8 = undefined;
    var long: ?[]u8 = null;
    defer if (long) |more| _base.memoryOf(h.hb).free(u8, more);
    const text = if (face.web == null) given else if (given.len <= spaced.len) spacedOut(given, &spaced) else longer: {
        if (!hasControls(given)) break :longer given;
        long = _base.memoryOf(h.hb).alloc(u8, given.len) orelse return 0;
        break :longer spacedOut(given, long.?);
    };
    // A page's font that draws every character of ASCII in its own
    // font, asked once (`Composite.ascii_own`): none other for a text
    // of ASCII, as found for each character on its own - not laid out
    // again for every text of every layout.
    if (face.web) |c| if (asciiOnly(text)) {
        if (c.ascii_own == .unknown) {
            var probe: [95]u8 = undefined;
            for (&probe, 0..) |*byte, i| byte.* = @intCast(0x20 + i);
            var one: [1]seam.Fonts.Line = undefined;
            c.ascii_own = if (fallbacksFound(h, face, &probe, &one) == 0) .yes else .no;
        }
        if (c.ascii_own == .yes) return 0;
    };
    const keyed = face.kept and text.len <= _measures.most_bytes;
    if (keyed) {
        if (h.fallbacks.get(face, text, .{}, 0)) |found| {
            const n = @min(found.count, lines.len);
            @memcpy(lines[0..n], found.lines[0..n]);
            return n;
        }
    }
    const count = fallbacksFound(h, face, text, lines);
    if (keyed and count <= _measures.Found.most and count < lines.len) {
        var found = _measures.Found{ .count = @intCast(count) };
        @memcpy(found.lines[0..count], lines[0..count]);
        h.fallbacks.put(_base.memoryOf(h.hb), face, text, .{}, 0, found);
    }
    return count;
}

/// Whether `text` has a C0 control or DEL in it.
fn hasControls(text: []const u8) bool {
    for (text) |byte| {
        if (byte < 0x20 or byte == 0x7F) return true;
    }
    return false;
}

/// Whether `text` is all ASCII.
fn asciiOnly(text: []const u8) bool {
    for (text) |byte| {
        if (byte >= 0x80) return false;
    }
    return true;
}

/// `text` with its C0 controls and DEL as spaces in `room`, as long as
/// it, or `text` itself where it has none.
fn spacedOut(text: []const u8, room: []u8) []const u8 {
    if (!hasControls(text)) return text;
    for (text, 0..) |byte, i| room[i] = if (byte < 0x20 or byte == 0x7F) ' ' else byte;
    return room[0..text.len];
}

/// `fallbacksIn` asked of graphics: each run's glyphs laid out.
fn fallbacksFound(h: *Held, face: *const Face, text: []const u8, lines: []seam.Fonts.Line) usize {
    const tb = h.tb orelse return 0;
    const memory = _base.memoryOf(h.hb);
    var room: [64]graphics.TextGlyph = undefined;
    var seen: [8]*const graphics.TextFont = undefined;
    var count: usize = 0;
    var it = _runs.runs(h, face, text);
    while (it.next()) |run| {
        if (run.text.len == 0) continue;
        const tags = [_]utility.TagItem{
            .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(run.font) },
            .{ .tag = graphics.RPTAG_TextStyle, .data = run.soft },
            .{ .tag = graphics.RPTAG_LetterSpacing, .data = 0 },
            .{ .tag = graphics.RPTAG_WordSpacing, .data = 0 },
            .{ .tag = graphics.RPTAG_TextDirection, .data = graphics.TEXTDIR_LEFT_TO_RIGHT },
            .{},
        };
        h.gb.SetRPAttrs(h.rp, &tags);
        const length: u32 = @intCast(run.text.len);
        const n = h.gb.TextGlyphs(h.rp, run.text.ptr, length, &room, room.len);
        var glyphs: []graphics.TextGlyph = room[0..@min(n, room.len)];
        var held: ?[]graphics.TextGlyph = null;
        defer if (held) |more| memory.free(graphics.TextGlyph, more);
        if (n > room.len) {
            if (memory.alloc(graphics.TextGlyph, n)) |more| {
                held = more;
                glyphs = more[0..@min(h.gb.TextGlyphs(h.rp, run.text.ptr, length, more.ptr, n), n)];
            }
        }
        each: for (glyphs) |g| {
            if (g.font == face.font or count == lines.len or count == seen.len) continue;
            for (seen[0..count]) |one| {
                if (one == g.font) continue :each;
            }
            seen[count] = g.font;
            const image = g.font.image;
            var line = seam.Fonts.Line{
                .ascent = @as(i32, image.baseline) * seam.unit,
                .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
            };
            h.math_outlines.open(h, g.font, run.font);
            if (h.math_outlines.of(g.font)) |o| {
                var fm = truetype.FontMetrics{};
                tb.FontMetrics(o.held.?.outline, &fm);
                var metrics = seam.Metrics{ .ascent = line.ascent, .descent = line.descent };
                const em: i32 = @intCast(o.em);
                outlineMeasures(fm, em, &metrics);
                if (typoLine(tb, o.held.?.outline)) |typo| typoMeasures(typo, fm.units_per_em, em, &metrics);
                const em_line = emLine(tb, o.held.?.outline);
                line = .{ .ascent = metrics.ascent, .descent = metrics.descent, .line_gap = metrics.line_gap, .em_ascent = seam.emAscentOf(em_line[0], em_line[1], em) };
            }
            lines[count] = line;
            count += 1;
        }
    }
    return count;
}

/// A glyph's measures in its font's units as 64ths, at an em of `em`
/// 64ths in a font of `units_per_em` units to its em, worked out
/// exactly: the advance truncated, each side of the box on the nearest
/// 64th, the half away from 0 - as FreeType scales an outline's points
/// (`FT_MulFix`) for Chrome, whose glyph boxes are those rounded out to
/// whole pixels: STIX Two Math's circumflex at 11.2 pixels (716 64ths)
/// rises from 6, not 5.984.
pub fn scaledBox(m: truetype.GlyphMetrics, em: u32, units_per_em: u32) seam.Fonts.GlyphBox {
    const of = struct {
        fn of(v: i32, by: u32, per: u32, comptime how: enum { trunc, nearest }) i32 {
            if (per == 0) return 0;
            const n = @as(i64, v) * by;
            const d: i64 = per;
            const r = switch (how) {
                .trunc => @divTrunc(n, d),
                .nearest => if (n < 0) -@divTrunc(-n + @divTrunc(d, 2), d) else @divTrunc(n + @divTrunc(d, 2), d),
            };
            return @intCast(std.math.clamp(r, -1_000_000_000, 1_000_000_000));
        }
    }.of;
    return .{
        .advance = of(m.advance, em, units_per_em, .trunc),
        .x_min = of(m.x_min, em, units_per_em, .nearest),
        .y_min = of(m.y_min, em, units_per_em, .nearest),
        .x_max = of(m.x_max, em, units_per_em, .nearest),
        .y_max = of(m.y_max, em, units_per_em, .nearest),
    };
}

/// The page painted: what drawing it takes made ready (`DrawPage`'s
/// `ready`).
fn painted(context: *anyopaque) void {
    const h: *Held = @ptrCast(@alignCast(context));
    @import("drawpage.zig").ready(h);
}

/// The generic families diskfont.library's `GenericFamily` numbers, by
/// CSS's: `system-ui` and the `ui-` ones as the nearest of them.
fn genericOf(g: css.Generic) ?u32 {
    return switch (g) {
        .none, .emoji => null,
        .serif, .ui_serif, .fangsong => diskfont.GENERIC_SERIF,
        // The mathematics font font.prefs names (`MATH`, 1.53).
        .math => diskfont.GENERIC_MATH,
        .sans_serif, .system_ui, .ui_sans_serif, .ui_rounded => diskfont.GENERIC_SANS,
        .monospace, .ui_monospace => diskfont.GENERIC_MONO,
        .cursive => diskfont.GENERIC_CURSIVE,
        .fantasy => diskfont.GENERIC_FANTASY,
    };
}

/// The names the disk's generic families are drawn to the widths of, as
/// svg.datatype takes them.
const stand_ins = [_]struct { []const u8, u32 }{
    .{ "arial", diskfont.GENERIC_SANS },
    .{ "arialmt", diskfont.GENERIC_SANS },
    .{ "helvetica", diskfont.GENERIC_SANS },
    .{ "helvetica neue", diskfont.GENERIC_SANS },
    .{ "arimo", diskfont.GENERIC_SANS },
    .{ "times", diskfont.GENERIC_SERIF },
    .{ "times new roman", diskfont.GENERIC_SERIF },
    .{ "timesnewromanpsmt", diskfont.GENERIC_SERIF },
    .{ "tinos", diskfont.GENERIC_SERIF },
    .{ "courier", diskfont.GENERIC_MONO },
    .{ "courier new", diskfont.GENERIC_MONO },
    .{ "couriernewpsmt", diskfont.GENERIC_MONO },
    .{ "cousine", diskfont.GENERIC_MONO },
};

pub fn standInOf(name: []const u8) ?u32 {
    for (stand_ins) |s| {
        if (std.ascii.eqlIgnoreCase(s[0], name)) return s[1];
    }
    return null;
}

/// The contents file of the family `font` asks for, and a NUL, into
/// `into`; false where the disk has not even a serif. `math` set where it
/// is the mathematics font's.
fn familyOf(h: *Held, font: *const css.Font, into: []u8, taken: *?[]const u8, math: *bool) bool {
    for (font.families[0..font.family_count]) |f| {
        if (genericOf(f.generic)) |g| {
            // A mathematics font the disk could not open once is not
            // tried again (`Found.no_math`).
            const missing = f.generic == .math and h.found.no_math;
            if (!missing and h.found.family(h, null, g, into)) {
                math.* = f.generic == .math;
                return true;
            }
            // No mathematics font - a diskfont.library before 1.23 -: the
            // serif, as Chrome takes its standard font for `math` where
            // the system has none (1.53).
            if (f.generic == .math and h.found.family(h, null, diskfont.GENERIC_SERIF, into)) return true;
            continue;
        }
        if (f.generic != .none) continue;
        taken.* = mem.span(f.name);
        if (h.found.family(h, f.name, 0, into)) return true;
        if (standInOf(mem.span(f.name))) |g| {
            if (h.found.family(h, null, g, into)) return true;
        }
        taken.* = null;
    }
    return h.found.family(h, null, diskfont.GENERIC_SERIF, into);
}

/// What a page found on FONTS:, kept for its other fonts: `FindFamily`
/// reads the header of every contents file at each call, `GenericFamily`
/// reads font.prefs, an outline is opened for a face's measures, and
/// `OpenDiskFont` reads its font each time. A page's fonts are a few
/// families in a few faces, each asked for again by every element whose
/// lengths are in a font's units (`ex`, `ch` ...), by every group of
/// styles and by every layout; a family the disk does not have is kept
/// too, as one it does not have. The faces stay open until the page is
/// disposed of (`closeFaces`).
pub const Found = struct {
    families: [most]Family = undefined,
    family_count: usize = 0,
    outlines: [most]Outline = undefined,
    outline_count: usize = 0,
    faces: [face_most]*Face = undefined,
    face_count: usize = 0,
    /// The mathematics font font.prefs names could not be opened (1.53):
    /// a disk without it - the ESP32 boards' - has the page's formulas in
    /// the serif without asking for it again.
    no_math: bool = false,

    const most = 24;
    const face_most = 64;
    const name_most = 64;
    const file_most = 128;

    /// A family by the name a page gives it, or a generic family, and
    /// the contents file's name it is, empty for none.
    const Family = struct {
        named: bool,
        name: [name_most]u8,
        name_len: usize,
        generic: u32,
        file: [file_most]u8,
        file_len: usize,
    };

    /// An outline's measures, in its units, at a weight, a width and a
    /// slant; `has` false for a face that is no outline.
    const Outline = struct {
        file: [file_most]u8,
        file_len: usize,
        weight: usize,
        stretch: usize,
        italic: usize,
        has: bool,
        metrics: truetype.FontMetrics,
        /// Its average advance and its box's width (`outlineWidths`).
        widths: [2]i32,
        /// It has glyphs in colour (`COLR`).
        colour: bool,
        /// Its line as its `OS/2` sets it, where it asks to be set so
        /// (`typoLine`).
        typo: ?[3]i32,
        /// What `font-size: math` scales by in it (`Face.scales`).
        scales: [2]f32,
        /// Its typographic ascender and descender (`seam.typoSplit`):
        /// what its em box is split by (since 1.62).
        em_line: [2]i32 = .{ 0, 0 },
    };

    /// The contents file's name of the family `name` gives, or of the
    /// generic family `g` where `name` is null, into `into`, a NUL after
    /// it; false for none.
    pub fn family(found: *Found, h: *Held, name: ?[*:0]const u8, g: u32, into: []u8) bool {
        const asked: []const u8 = if (name) |n| mem.span(n) else "";
        for (found.families[0..found.family_count]) |*f| {
            const same = if (name != null)
                f.named and std.ascii.eqlIgnoreCase(f.name[0..f.name_len], asked)
            else
                !f.named and f.generic == g;
            if (!same) continue;
            if (f.file_len == 0 or f.file_len >= into.len) return false;
            @memcpy(into[0..f.file_len], f.file[0..f.file_len]);
            into[f.file_len] = 0;
            return true;
        }
        const room: u32 = @intCast(into.len);
        const ok = if (name) |n| h.db.FindFamily(n, into.ptr, room) else h.db.GenericFamily(g, into.ptr, room);
        // Kept where there is room; one too long to keep is asked again.
        if (found.family_count == most or asked.len > name_most) return ok;
        const file_len = if (ok) mem.indexOfScalar(u8, into, 0) orelse into.len else 0;
        if (file_len > file_most) return ok;
        const f = &found.families[found.family_count];
        f.named = name != null;
        f.generic = g;
        f.name_len = asked.len;
        @memcpy(f.name[0..asked.len], asked);
        f.file_len = file_len;
        @memcpy(f.file[0..file_len], into[0..file_len]);
        found.family_count += 1;
        return ok;
    }

    /// The measures of the outline `file` names at `tags`' weight, width
    /// and slant (given again as the key they are kept under); null for
    /// a face that is no outline.
    fn outline(found: *Found, h: *Held, file: [*:0]const u8, tags: [*]const utility.TagItem, weight: usize, stretch: usize, italic: usize, colour: *bool, widths: *[2]i32, typo: *?[3]i32, scales: *[2]f32, em_line: *[2]i32) ?truetype.FontMetrics {
        colour.* = false;
        widths.* = .{ 0, 0 };
        typo.* = null;
        scales.* = .{ 0, 0 };
        em_line.* = .{ 0, 0 };
        const tb = h.tb orelse return null;
        const name = mem.span(file);
        for (found.outlines[0..found.outline_count]) |*o| {
            if (o.weight == weight and o.stretch == stretch and o.italic == italic and mem.eql(u8, o.file[0..o.file_len], name)) {
                colour.* = o.colour;
                widths.* = o.widths;
                typo.* = o.typo;
                scales.* = o.scales;
                em_line.* = o.em_line;
                return if (o.has) o.metrics else null;
            }
        }
        var fm: truetype.FontMetrics = .{};
        var has = false;
        if (h.db.OpenOutlineFontTagList(file, tags)) |opened| {
            defer h.db.CloseOutlineFont(opened);
            tb.FontMetrics(opened.outline, &fm);
            letterHeights(tb, opened.outline, &fm);
            colour.* = hasColour(tb, opened.outline);
            widths.* = outlineWidths(tb, opened.outline);
            typo.* = typoLine(tb, opened.outline);
            scales.* = outlineScales(tb, opened.outline);
            em_line.* = emLine(tb, opened.outline);
            has = true;
        }
        if (found.outline_count < most and name.len <= file_most) {
            const o = &found.outlines[found.outline_count];
            o.file_len = name.len;
            @memcpy(o.file[0..name.len], name);
            o.weight = weight;
            o.stretch = stretch;
            o.italic = italic;
            o.has = has;
            o.metrics = fm;
            o.widths = widths.*;
            o.colour = colour.*;
            o.typo = typo.*;
            o.scales = scales.*;
            o.em_line = em_line.*;
            found.outline_count += 1;
        }
        return if (has) fm else null;
    }

    /// The face kept as `key` asks; null for one not kept.
    fn faceOf(found: *const Found, key: Face.Key) ?*Face {
        for (found.faces[0..found.face_count]) |f| {
            if (f.key.em == key.em and f.key.none == key.none and f.key.weight == key.weight and
                f.key.stretch == key.stretch and f.key.italic == key.italic and f.key.look == key.look and
                f.key.synthesis == key.synthesis and
                mem.eql(u8, f.file[0..f.file_len], key.file)) return f;
        }
        return null;
    }

    /// `opened`, opened as `key` asks and measured as `metrics`, kept for
    /// the page's other fonts where there is room; one that is not is
    /// closed when the layout lets it go.
    fn keep(found: *Found, opened: *Face, key: Face.Key, metrics: seam.Metrics) void {
        if (found.face_count == face_most or key.file.len > file_most) return;
        opened.kept = true;
        opened.key = key;
        @memcpy(opened.file[0..key.file.len], key.file);
        opened.file_len = key.file.len;
        opened.key.file = opened.file[0..key.file.len];
        opened.metrics = metrics;
        found.faces[found.face_count] = opened;
        found.face_count += 1;
    }
};

/// The files of the page's own fonts removed from diskfont.library:
/// when it is disposed of, after its faces were closed.
pub fn freeWebFonts(h: *Held) void {
    _webfont.freeAll(h);
}

/// The faces the page kept closed: when it is disposed of, after its
/// layout has let them go.
pub fn closeFaces(h: *Held) void {
    const memory = _base.memoryOf(h.hb);
    // Those at other sizes first (1.62).
    @import("_zoom.zig").closeAll(h);
    h.outlines.closeAll(h);
    h.math_outlines.closeAll(h);
    h.measures.deinit(memory);
    h.fallbacks.deinit(memory);
    h.crossed.deinit(memory);
    for (h.found.faces[0..h.found.face_count]) |f| {
        h.gb.CloseFont(f.font);
        if (f.look) |l| memory.destroy(_look.Look, l);
        memory.destroy(Face, f);
    }
    h.found.face_count = 0;
}

/// A font the page opened: diskfont's, and whether it is drawn at all
/// (a size below a 64th of a pixel is not).
pub const Face = struct {
    font: *graphics.TextFont,
    none: bool = false,
    /// Kept by the page (`Found`) until it is disposed of; one that is
    /// not is closed when the layout lets it go.
    kept: bool = false,
    /// What a kept face was opened as, and its measures.
    key: Key = .{},
    file: [Found.file_most]u8 = undefined,
    file_len: usize = 0,
    metrics: seam.Metrics = .{ .ascent = 0, .descent = 0 },
    /// A page's own font (`@font-face`, 1.7): its faces and the face of
    /// the rest of its list, `font` the first that holds a space; null
    /// for the system's.
    web: ?*_webfont.Composite = null,
    /// Small capitals made (1.7): the face and the one of its capitals,
    /// `font` the first's; null where the font draws its own or none
    /// are asked.
    caps: ?*_runs.Caps = null,
    /// Its font has glyphs in colour (`COLR`, 1.7), which `DrawPage`
    /// paints.
    colour: bool = false,
    /// The bold and the italic graphics draws over its font (1.7), where
    /// the family has no face as heavy or as slanted as asked and
    /// `font-synthesis` lets them be made (`softOf`).
    soft: graphics.FontStyle = 0,
    /// What `font-size: math` scales by in it (1.53): its outline's
    /// MATH table's `scriptPercentScaleDown` and
    /// `scriptScriptPercentScaleDown` over 100 (`scaleDowns`), read once
    /// as the face is opened; 0 for a font that has none.
    scales: [2]f32 = .{ 0, 0 },
    /// Its look where it asks diskfont for more than the face's own -
    /// features, a language, a palette, axes -, the face's: kept to open
    /// it again at another size (`_zoom.zig`, since 1.62). Its `key` and
    /// `file` say the rest, kept or not.
    look: ?*_look.Look = null,

    /// A face as `openFace` asks for it: the contents file, the em in
    /// 64ths, and the weight, width and slant diskfont is given.
    const Key = struct {
        file: []const u8 = "",
        em: u32 = 0,
        none: bool = false,
        weight: usize = 0,
        stretch: usize = 0,
        italic: usize = 0,
        /// Its features, language, palette and axes (`_look.Look.key`).
        look: u64 = 0,
        /// What `font-synthesis` lets be made (`synthesisOf`).
        synthesis: graphics.FontStyle = 0,
    };
};

fn openFont(context: *anyopaque, font: *const css.Font, metrics: *seam.Metrics) ?*anyopaque {
    const h: *Held = @ptrCast(@alignCast(context));
    return openCapsFace(h, font, metrics);
}

/// `font` opened as `openFace` opens it, its small capitals made where
/// they are asked for and the font has none (`_runs.zig`).
fn openCapsFace(h: *Held, font: *const css.Font, metrics: *seam.Metrics) ?*Face {
    const caps = font.variant_caps;
    const all = caps == .all_small_caps or caps == .all_petite_caps;
    const petite = caps == .petite_caps or caps == .all_petite_caps;
    if (!(all or petite or caps == .small_caps) or font.synthesis_small_caps == .none) return openFace(h, font, font.size, metrics);
    const t = truetype.tableTag;
    const small_tags: []const u32 = if (all) &.{ t("smcp"), t("c2sc") } else &.{t("smcp")};
    const petite_tags: []const u32 = if (all) &.{ t("pcap"), t("c2pc") } else &.{t("pcap")};
    const base = openFace(h, font, font.size, metrics) orelse return null;
    if (base.none) return base;
    if (_runs.hasFeatures(h, base.font, if (petite) petite_tags else small_tags)) return base;
    var plain = font.*;
    if (petite and _runs.hasFeatures(h, base.font, small_tags)) {
        // Small capitals stand in for petite ones.
        plain.variant_caps = if (all) .all_small_caps else .small_caps;
        const small = openFace(h, &plain, font.size, metrics) orelse return base;
        closeFace(h, base);
        return small;
    }
    plain.variant_caps = .normal;
    var small_metrics: seam.Metrics = undefined;
    // Seven tenths of the size to the nearest pixel, as Blink makes
    // the face (`CreateScaledFontData`, since 1.62).
    const small = openFace(h, &plain, @round(font.size * _runs.small_scale), &small_metrics) orelse return base;
    const memory = _base.memoryOf(h.hb);
    const split_caps = memory.create(_runs.Caps) orelse {
        closeFace(h, small);
        return base;
    };
    const face = memory.create(Face) orelse {
        memory.destroy(_runs.Caps, split_caps);
        closeFace(h, small);
        return base;
    };
    split_caps.* = .{ .base = base, .small = small, .all = all, .unicode_base = h.unicode_base };
    face.* = .{ .font = base.font, .caps = split_caps, .scales = base.scales };
    return face;
}

/// The list of the serif alone, a formula's where the disk has no
/// mathematics font.
const serif_family = [_]css.Family{.{ .name = "serif", .generic = .serif }};

/// Whether the styles of `h`'s css.library keep `text-justify`
/// (`TEXT_JUSTIFY_REVISION`).
pub fn textJustify(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < TEXT_JUSTIFY_REVISION);
}

/// Whether the styles of `h`'s css.library keep `text-box-trim` and
/// `text-box-edge` (`TEXT_BOX_REVISION`).
pub fn textBox(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < TEXT_BOX_REVISION);
}

/// Whether the styles of `h`'s css.library keep `baseline-source`
/// (`BASELINE_SOURCE_REVISION`).
pub fn baselineSource(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < BASELINE_SOURCE_REVISION);
}

/// Whether the styles of `h`'s css.library keep anchor positioning
/// (`ANCHOR_REVISION`).
pub fn anchors(h: *const Held) bool {
    return anchorsKept(h.cb);
}

/// Whether the styles of `h`'s css.library keep `clip`
/// (`CLIP_RECT_REVISION`).
pub fn clipRect(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < CLIP_RECT_REVISION);
}

/// Whether the styles of `h`'s css.library keep gap decorations
/// (`GAPS_REVISION`).
pub fn gaps(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < GAPS_REVISION);
}

/// Whether the styles of `h`'s css.library keep `margin-trim`
/// (`MARGIN_TRIM_REVISION`).
pub fn marginTrim(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < MARGIN_TRIM_REVISION);
}

/// Whether the styles of `h`'s css.library keep `corner-shape`
/// (`CORNER_SHAPE_REVISION`).
pub fn cornerShape(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < CORNER_SHAPE_REVISION);
}

/// Whether the styles of `h`'s css.library keep `border-shape`
/// (`BORDER_SHAPE_REVISION`).
pub fn borderShape(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < BORDER_SHAPE_REVISION);
}

/// Whether the styles of `h`'s css.library read `background-clip:
/// border-area` (`BORDER_AREA_REVISION`).
pub fn borderArea(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < BORDER_AREA_REVISION);
}

/// Whether the styles of `h`'s css.library keep the quirky margins
/// (`MARGIN_QUIRK_REVISION`).
pub fn marginQuirk(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < MARGIN_QUIRK_REVISION);
}

/// Whether the styles of `h`'s css.library keep `-webkit-text-security`
/// (`TEXT_SECURITY_REVISION`).
pub fn textSecurity(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < TEXT_SECURITY_REVISION);
}

/// Whether the styles of `h`'s css.library keep `-webkit-box-reflect`
/// (`BOX_REFLECT_REVISION`).
pub fn boxReflect(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < BOX_REFLECT_REVISION);
}

/// Whether the styles of `h`'s css.library keep `object-view-box`
/// (`OBJECT_VIEW_BOX_REVISION`).
pub fn objectViewBox(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < OBJECT_VIEW_BOX_REVISION);
}

/// Whether `h`'s css.library knows `appearance: base-select`'s pseudo-
/// elements (`BASE_SELECT_REVISION`).
pub fn baseSelect(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < BASE_SELECT_REVISION);
}

/// Whether `h`'s css.library knows the scroll markers and buttons
/// (`SCROLL_MARKERS_REVISION`).
pub fn scrollMarkers(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < SCROLL_MARKERS_REVISION);
}

/// Whether `h`'s css.library knows `::permission-icon`
/// (`PERMISSION_ICON_REVISION`).
pub fn permissionIcon(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < PERMISSION_ICON_REVISION);
}

/// Whether `h`'s css.library knows `::before::marker` and
/// `::after::marker` (`NESTED_MARKER_REVISION`).
pub fn nestedMarker(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < NESTED_MARKER_REVISION);
}

/// Whether the styles of `h`'s css.library keep the geometry properties
/// (`SVG_GEOMETRY_REVISION`).
pub fn svgGeometry(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < SVG_GEOMETRY_REVISION);
}

/// Whether `h`'s css.library knows the scroll bars' parts
/// (`SCROLLBAR_PARTS_REVISION`).
pub fn scrollbarParts(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < SCROLLBAR_PARTS_REVISION);
}

/// Whether `h`'s css.library's filters keep their sheets' addresses
/// (`FILTER_BASE_REVISION`).
pub fn filterBase(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < FILTER_BASE_REVISION);
}

/// How the page asks the program's `HPA_Visited` hook which links were
/// visited; null without the hook, or with a css.library before
/// `VISITED_REVISION`, which matches `:visited` for none - an empty
/// `href` is visited all the same, which only such a library sees.
pub fn visitedAsk(h: *Held) ?engine.page.VisitedAsk {
    if (h.visited_hook == null) return null;
    const cb = h.cb.lib();
    if (cb.version == css.CSS_VERSION and cb.revision < VISITED_REVISION) return null;
    return .{ .context = h, .visited = askVisited };
}

/// A link's address read as `locate` reads it and handed to the
/// program's `HPA_Visited` hook; not visited where it cannot be read.
fn askVisited(context: *anyopaque, address: []const u8, base: ?[]const u8) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const hook = h.visited_hook orelse return false;
    var into: http.address.Location = .{};
    if (!locate(h, address, base orelse h.page.base, &into)) return false;
    return hook.visited(hook, into.name());
}

/// Whether the styles of `h`'s css.library keep `frame-sizing`
/// (`FRAME_SIZING_REVISION`).
pub fn frameSizing(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < FRAME_SIZING_REVISION);
}

/// Whether `h`'s css.library keeps both pictures of a
/// `-webkit-cross-fade()` (`CROSS_FADE_REVISION`).
pub fn crossFade(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < CROSS_FADE_REVISION);
}

/// Whether the styles of `h`'s css.library keep `flex-wrap: balance`
/// (`FLEX_BALANCE_REVISION`).
pub fn flexBalance(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < FLEX_BALANCE_REVISION);
}

/// Whether the styles of `h`'s css.library keep `text-autospace`
/// (`TEXT_AUTOSPACE_REVISION`).
pub fn textAutospace(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < TEXT_AUTOSPACE_REVISION);
}

/// Whether the styles of `h`'s css.library keep `text-fit`
/// (`TEXT_FIT_REVISION`).
pub fn textFit(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < TEXT_FIT_REVISION);
}

/// Whether the styles of `h`'s css.library keep `text-decoration-inset`
/// (`DECORATION_INSET_REVISION`).
pub fn decorationInset(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < DECORATION_INSET_REVISION);
}

/// Whether the styles of `h`'s css.library keep `initial-letter`
/// (`INITIAL_LETTER_REVISION`).
pub fn initialLetter(h: *const Held) bool {
    const cb = h.cb.lib();
    return !(cb.version == css.CSS_VERSION and cb.revision < INITIAL_LETTER_REVISION);
}

/// The script of the language `font`'s text is shaped in
/// (`css.Font.script`), as css.library 1.38 and later keep it; none
/// from an older one (`FONT_SCRIPT_REVISION`), whose struct has its
/// padding there (since 1.67).
pub fn fontScript(h: *const Held, font: *const css.Font) css.FontScript {
    const cb = h.cb.lib();
    if (cb.version == css.CSS_VERSION and cb.revision < FONT_SCRIPT_REVISION) return .none;
    return font.script;
}

/// `font` at `size` pixels opened, and its measures into `metrics`: a
/// page's own font where the first family of its list that is had is
/// (`_webfont.zig`), else the system's.
pub fn openFace(h: *Held, font: *const css.Font, size: f32, metrics: *seam.Metrics) ?*Face {
    if (_webfont.open(h, font, size, metrics)) |face| return face;
    const memory = _base.memoryOf(h.hb);
    var name: [128]u8 = undefined;
    const em = seam.fromPx(size);
    const none = em <= 0;
    const used: u32 = @intCast(if (none) seam.unit else em);
    var taken: ?[]const u8 = null;
    var math = false;
    if (!familyOf(h, font, &name, &taken, &math)) return romFace(h, used, none, metrics);
    // Its features, language, palette and axes (`_look.zig`).
    const look = _look.of(font, taken, &.{}, &.{}, fontScript(h, font));
    // Room for `DFA_Embolden` too (`bolderFace`).
    var dfa: [face_tags + _look.Look.most_tags]utility.TagItem = undefined;
    const synthesis = synthesisOf(font);
    const asked = faceTags(&dfa, @intFromFloat(std.math.clamp(font.weight, 1, 1000)), @intFromFloat(std.math.clamp(font.width * 10, 500, 2000)), @intFromBool(font.style.kind != .normal), used, synthesis);
    const extra = look.tags(dfa[asked..]);
    dfa[asked + extra.len] = .{};
    const key = Face.Key{
        .file = mem.sliceTo(&name, 0),
        .em = used,
        .none = none,
        .weight = dfa[0].data,
        .stretch = dfa[1].data,
        .italic = dfa[2].data,
        .look = look.key(),
        .synthesis = synthesis,
    };
    if (h.found.faceOf(key)) |kept| {
        metrics.* = kept.metrics;
        return kept;
    }
    const attr = graphics.TextAttr{
        .name = @ptrCast(&name),
        .y_size = @intCast(std.math.clamp((used + 32) / 64, 1, std.math.maxInt(u16))),
        .tags = &dfa,
    };
    const tf = h.db.OpenDiskFont(&attr) orelse {
        // A disk without the mathematics font font.prefs names - the
        // 64-bit disks' is STIX Two Math -: the serif (1.53), from now on
        // without trying it again.
        if (math) {
            h.found.no_math = true;
            var serif = font.*;
            serif.families = &serif_family;
            serif.family_count = serif_family.len;
            return openFace(h, &serif, size, metrics);
        }
        return romFace(h, used, none, metrics);
    };
    var soft = softOf(h, tf, key.synthesis, dfa[0].data, dfa[2].data != 0);
    const drawn = bolderFace(h, attr, &dfa, asked + extra.len, tf, &soft);
    const face = memory.create(Face) orelse {
        h.gb.CloseFont(drawn);
        return null;
    };
    face.* = .{ .font = drawn, .none = none, .soft = soft };
    // What it was opened as, to open it again at another size (1.62).
    if (key.file.len <= Found.file_most) {
        @memcpy(face.file[0..key.file.len], key.file);
        face.file_len = key.file.len;
        face.key = key;
        face.key.file = face.file[0..key.file.len];
        if (!look.plain()) {
            if (memory.create(_look.Look)) |kept| {
                kept.* = look;
                face.look = kept;
            }
        }
    }
    const image = drawn.image;
    metrics.* = .{
        .ascent = @as(i32, image.baseline) * seam.unit,
        .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
    };
    if (none) {
        metrics.* = .{ .ascent = 0, .descent = 0 };
        h.found.keep(face, key, metrics.*);
        return face;
    }
    // The outline's measures, at the em.
    var colour = false;
    var widths: [2]i32 = undefined;
    var typo: ?[3]i32 = null;
    var scales: [2]f32 = .{ 0, 0 };
    var em_line: [2]i32 = .{ 0, 0 };
    if (h.found.outline(h, @ptrCast(&name), &dfa, dfa[0].data, dfa[1].data, dfa[2].data, &colour, &widths, &typo, &scales, &em_line)) |fm| {
        outlineMeasures(fm, em, metrics);
        widthMeasures(fm, widths, metrics);
        if (typo) |line| typoMeasures(line, fm.units_per_em, em, metrics);
        metrics.em_ascent = seam.emAscentOf(em_line[0], em_line[1], em);
    }
    face.colour = colour;
    face.scales = scales;
    metrics.kerned = fractional(h.gb);
    metrics.space = measure(h, face, " ", .{}, false);
    metrics.zero = measure(h, face, "0", .{}, false);
    metrics.ideograph = measure(h, face, "\u{6C34}", .{}, false);
    h.found.keep(face, key, metrics.*);
    return face;
}

/// How many tags `faceTags` writes at most, and the end and
/// `DFA_Embolden` after them (`bolderFace`).
pub const face_tags = 7;

/// The tags a system's face is asked for by (`openFace`, `_zoom.zig`):
/// its weight, width, slant and em, and the styles that may be made
/// for its fallbacks where not both (diskfont.library 1.26's
/// `DFA_FallbackSynthesis`): `font-synthesis`, which Chrome's fallback
/// keeps to (`PlatformFallbackFontForCharacter`). Its fallbacks are asked
/// at its weight as asked, `DFA_FallbackWeight`'s default. How many
/// were written.
pub fn faceTags(dfa: []utility.TagItem, weight: usize, stretch: usize, italic: usize, em: u32, synthesis: graphics.FontStyle) usize {
    dfa[0..4].* = .{
        .{ .tag = diskfont.DFA_Weight, .data = weight },
        .{ .tag = diskfont.DFA_Stretch, .data = stretch },
        .{ .tag = diskfont.DFA_Italic, .data = italic },
        .{ .tag = diskfont.DFA_Em, .data = em },
    };
    if (synthesis == all_synthesis) return 4;
    dfa[4] = .{ .tag = diskfont.DFA_FallbackSynthesis, .data = synthesis };
    return 5;
}

/// What `font-synthesis: weight style` lets be made.
pub const all_synthesis = graphics.FSF_BOLD | graphics.FSF_ITALIC;

/// What `font-synthesis` lets be made of `font`: `FSF_BOLD` where
/// `font-synthesis-weight` is `auto`, `FSF_ITALIC` where
/// `font-synthesis-style` is.
pub fn synthesisOf(font: *const css.Font) graphics.FontStyle {
    var allowed: graphics.FontStyle = 0;
    if (font.synthesis_weight == .auto) allowed |= graphics.FSF_BOLD;
    if (font.synthesis_style == .auto) allowed |= graphics.FSF_ITALIC;
    return allowed;
}

/// The bold and the italic to draw over `tf`, a face asked `weight`
/// heavy and `italic` or not, of the styles `allowed`: as Blink makes
/// them for a system's font - a bold where the face drawn is more than
/// 200 lighter than asked, an italic where it is upright and a slant is
/// asked (`font_cache_skia.cc`). The face drawn is what its tags say
/// (`TextFont.tags`, diskfont.library 1.17).
pub fn softOf(h: *Held, tf: *const graphics.TextFont, allowed: graphics.FontStyle, weight: usize, italic: bool) graphics.FontStyle {
    const tags = tf.tags orelse return 0;
    var soft: graphics.FontStyle = 0;
    if (weight > h.ub.GetTagData(diskfont.DFA_Weight, weight, tags) + 200) soft |= graphics.FSF_BOLD;
    if (italic and h.ub.GetTagData(diskfont.DFA_Italic, 1, tags) == 0) soft |= graphics.FSF_ITALIC;
    return soft & allowed;
}

/// `tf`, opened by `attr` - whose tags end at `tags[end]` with room for
/// one more after it -, opened again drawn bolder by diskfont.library
/// where `soft` asks graphics' soft styles for a bold (since 1.63): the
/// bold Chrome makes where the family has no face as heavy as asked
/// (Skia's fake bold), each glyph's outline grown by half its pen and
/// every advance the face's own, in place of graphics' soft bold, which
/// moves the point a pixel further after every glyph, spaces and all.
/// The bold then leaves `soft`, and `tf` is closed. Where the font had
/// says no `DFA_Embolden` - diskfont.library older than 1.25, which
/// knows no such tag, or a family of bitmaps -, it is closed again and
/// `tf` stays as it is, soft bold and all. `tags` are as they were
/// after it.
pub fn bolderFace(h: *Held, attr: graphics.TextAttr, tags: []utility.TagItem, end: usize, tf: *graphics.TextFont, soft: *graphics.FontStyle) *graphics.TextFont {
    if (soft.* & graphics.FSF_BOLD == 0 or end + 1 >= tags.len) return tf;
    tags[end] = .{ .tag = diskfont.DFA_Embolden, .data = 1 };
    tags[end + 1] = .{};
    defer tags[end] = .{};
    var bolder_attr = attr;
    bolder_attr.tags = tags.ptr;
    const bolder = h.db.OpenDiskFont(&bolder_attr) orelse return tf;
    const bolder_made = if (bolder.tags) |own| h.ub.GetTagData(diskfont.DFA_Embolden, 0, own) != 0 else false;
    if (!bolder_made) {
        h.gb.CloseFont(bolder);
        return tf;
    }
    h.gb.CloseFont(tf);
    soft.* &= ~graphics.FSF_BOLD;
    return bolder;
}

/// Whether an outline has glyphs of colour layers (`COLR`).
pub fn hasColour(tb: *TrueTypeBase, outline: *truetype.Outline) bool {
    var length: u32 = 0;
    return tb.FontTable(outline, truetype.tableTag("COLR"), &length) != null and length != 0;
}

/// An outline's x height and cap height in `fm` where its `OS/2` gives
/// none - a table before version 2, or a 0 there -: the top of the box of
/// its `x`, of its `H`, as Skia takes them then (`SkScalerContext_FreeType`'s
/// `getCBoxForLetter`), for Chrome 159's `ex`, `cap` and `text-box-edge`
/// (1.71's review) - Chrome's on the rows its hinting fits the letter to,
/// at most a pixel apart. Left 0 for a font without the letter.
pub fn letterHeights(tb: *TrueTypeBase, outline: *truetype.Outline, fm: *truetype.FontMetrics) void {
    if (fm.x_height <= 0) fm.x_height = letterTop(tb, outline, 'x');
    if (fm.cap_height <= 0) fm.cap_height = letterTop(tb, outline, 'H');
}

/// The top of the box of the glyph of `code`, in the outline's units; 0
/// where it has none.
fn letterTop(tb: *TrueTypeBase, outline: *truetype.Outline, code: u32) i32 {
    const glyph = tb.GlyphIndex(outline, code);
    if (glyph == 0) return 0;
    var gm: truetype.GlyphMetrics = .{};
    if (!tb.GlyphMetrics(outline, glyph, &gm)) return 0;
    return @max(gm.y_max, 0);
}

/// What an outline's `OS/2` and `head` say of its widths, in its units:
/// its average advance and its box's width (`seam.tableWidths`).
pub fn outlineWidths(tb: *TrueTypeBase, outline: *truetype.Outline) [2]i32 {
    var os2_length: u32 = 0;
    var head_length: u32 = 0;
    const os2 = tb.FontTable(outline, truetype.tableTag("OS/2"), &os2_length);
    const head = tb.FontTable(outline, truetype.tableTag("head"), &head_length);
    return seam.tableWidths(if (os2) |t| t[0..os2_length] else &.{}, if (head) |t| t[0..head_length] else &.{});
}

/// An outline's line as its `OS/2` table sets it, where the font asks to
/// be set so (`USE_TYPO_METRICS`, bit 7 of `fsSelection`): its
/// typographic ascender, descender (negative) and line gap, in its
/// units, as Skia reads a font for Chrome in place of `hhea`'s (since
/// 1.53); null where it does not ask, or has no such table.
pub fn typoLine(tb: *TrueTypeBase, outline: *truetype.Outline) ?[3]i32 {
    var length: u32 = 0;
    const os2 = tb.FontTable(outline, truetype.tableTag("OS/2"), &length) orelse return null;
    return typoOf(os2[0..length]);
}

/// An outline's typographic ascender and descender, whatever it asks
/// its line to be set by (`seam.typoSplit`): what its em box is split by
/// (`seam.Metrics.em_ascent`, since 1.62); 0s where it has no `OS/2`.
pub fn emLine(tb: *TrueTypeBase, outline: *truetype.Outline) [2]i32 {
    var length: u32 = 0;
    const os2 = tb.FontTable(outline, truetype.tableTag("OS/2"), &length) orelse return .{ 0, 0 };
    return seam.typoSplit(os2[0..length]);
}

/// `typoLine` of an `OS/2` table's bytes.
pub fn typoOf(os2: []const u8) ?[3]i32 {
    if (os2.len < 74) return null;
    if (mem.readInt(u16, os2[62..64], .big) & 0x80 == 0) return null;
    return .{
        mem.readInt(i16, os2[68..70], .big),
        mem.readInt(i16, os2[70..72], .big),
        mem.readInt(i16, os2[72..74], .big),
    };
}

/// A line set by an outline's `OS/2` (`typoLine`) into `metrics`, at an
/// em of `em` 64ths: its ascent and its descent each the nearest whole
/// number of pixels, the half up - as truetype.library sets `hhea`'s at
/// an em (`TTSIZE_EM`) -, its gap between lines.
pub fn typoMeasures(line: [3]i32, units_per_em: u32, em: i32, metrics: *seam.Metrics) void {
    if (units_per_em == 0 or em <= 0) return;
    const per: i64 = 64 * @as(i64, units_per_em);
    const above = @divFloor(@as(i64, line[0]) * em + @divFloor(per, 2), per);
    const below = @divFloor(-@as(i64, line[1]) * em + @divFloor(per, 2), per);
    metrics.ascent = @intCast(std.math.clamp(above * seam.unit, 0, std.math.maxInt(i32) / 2));
    metrics.descent = @intCast(std.math.clamp(below * seam.unit, 0, std.math.maxInt(i32) / 2));
    metrics.line_gap = @intCast(std.math.clamp(@divTrunc(@as(i64, line[2]) * em, units_per_em), std.math.minInt(i32) / 2, std.math.maxInt(i32) / 2));
}

/// An outline's widths (`outlineWidths`) into `metrics`, with the units
/// of its em: what a field's `size` and `cols` count in (since 1.35).
pub fn widthMeasures(fm: truetype.FontMetrics, widths: [2]i32, metrics: *seam.Metrics) void {
    metrics.average = widths[0];
    metrics.widest = widths[1];
    metrics.units_per_em = @intCast(@min(fm.units_per_em, std.math.maxInt(i32)));
}

/// An outline's measures at an em of `em` 64ths into `metrics`: the gap
/// between lines, the heights of an x and a capital, the lines a text is
/// decorated with.
pub fn outlineMeasures(fm: truetype.FontMetrics, em: i32, metrics: *seam.Metrics) void {
    if (fm.units_per_em == 0) return;
    const scale = struct {
        fn of(v: i32, e: i32, upem: u32) i32 {
            return @intCast(@divTrunc(@as(i64, v) * e, upem));
        }
    }.of;
    metrics.line_gap = scale(fm.line_gap, em, fm.units_per_em);
    metrics.x_height = scale(fm.x_height, em, fm.units_per_em);
    metrics.cap_height = scale(fm.cap_height, em, fm.units_per_em);
    // On the nearest 64th, for `text-box-edge` (since 1.71).
    const upem: i32 = @intCast(@min(fm.units_per_em, std.math.maxInt(i32)));
    metrics.ex_edge = seam.edgeOf(fm.x_height, em, upem);
    metrics.cap_edge = seam.edgeOf(fm.cap_height, em, upem);
    metrics.underline_offset = -scale(fm.underline_position, em, fm.units_per_em);
    metrics.underline_thickness = scale(fm.underline_thickness, em, fm.units_per_em);
    metrics.strikeout_offset = scale(fm.strikeout_position, em, fm.units_per_em);
    metrics.strikeout_thickness = scale(fm.strikeout_thickness, em, fm.units_per_em);
}

/// The ROM's font, at its size nearest the em, where the disk has no
/// font at all for a text: a page is read in it rather than not at all.
fn romFace(h: *Held, em: u32, none: bool, metrics: *seam.Metrics) ?*Face {
    const rows: u16 = if (em >= 12 * seam.unit) 16 else 8;
    const tf = h.gb.OpenFont(&.{ .name = graphics.POSPAZNAME, .y_size = rows }) orelse return null;
    const face = _base.memoryOf(h.hb).create(Face) orelse {
        h.gb.CloseFont(tf);
        return null;
    };
    face.* = .{ .font = tf, .none = none };
    const image = tf.image;
    metrics.* = .{
        .ascent = @as(i32, image.baseline) * seam.unit,
        .descent = (@as(i32, image.height) - @as(i32, image.baseline)) * seam.unit,
    };
    if (none) {
        metrics.* = .{ .ascent = 0, .descent = 0 };
        return face;
    }
    metrics.space = measure(h, face, " ", .{}, false);
    metrics.zero = measure(h, face, "0", .{}, false);
    return face;
}

fn closeFont(context: *anyopaque, font: *anyopaque) void {
    const h: *Held = @ptrCast(@alignCast(context));
    closeFace(h, @ptrCast(@alignCast(font)));
}

/// A face the layout let go closed, unless the page keeps it: a page's
/// own font with its parts and the rest of its list.
pub fn closeFace(h: *Held, face: *Face) void {
    if (face.kept) return;
    if (face.look) |l| _base.memoryOf(h.hb).destroy(_look.Look, l);
    if (face.caps) |c| {
        closeFace(h, c.base);
        closeFace(h, c.small);
        _base.memoryOf(h.hb).destroy(_runs.Caps, c);
    } else if (face.web) |c| {
        _webfont.close(h, c);
    } else {
        h.outlines.forget(h, face.font);
        h.math_outlines.forget(h, face.font);
        h.gb.CloseFont(face.font);
    }
    _base.memoryOf(h.hb).destroy(Face, face);
}

fn widthOf(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    const h: *Held = @ptrCast(@alignCast(context));
    return measure(h, @ptrCast(@alignCast(font)), text, spacing, rtl);
}

/// How far `text` moves the point in `face` shaped with the text
/// `before` and `after` it (`seam.Fonts.VTable.around`, since 1.57): as
/// `measureIn`, with graphics.library 0.68's `RPTAG_TextContext` set on
/// the page's RastPort while it is measured - in a page's own font, in
/// the part that draws it and the text around it (1.67). Kept in a face
/// the page keeps by the text with what is around it (`aroundKey`,
/// 1.72). False - the seam joins it - in a face graphics cannot
/// shape so (`_runs.aroundRun`).
fn widthAround(context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, rtl: bool, width: *i32) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    var room: [_measures.most_bytes]u8 = undefined;
    const key = if (face.kept) aroundKey(&room, before, text, after) else null;
    const how = _measures.way(rtl, 0) | around_way;
    if (key) |k| if (h.measures.get(face, k, spacing, how)) |kept| {
        width.* = kept;
        return true;
    };
    const run = _runs.aroundRun(h, face, before, text, after, false) orelse return false;
    if (before.len > std.math.maxInt(u32) or after.len > std.math.maxInt(u32)) return false;
    const around = graphics.TextContext{
        .before = before.ptr,
        .before_len = @intCast(before.len),
        .after = after.ptr,
        .after_len = @intCast(after.len),
    };
    h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) }, .{} });
    defer h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextContext, .data = 0 }, .{} });
    width.* = measureIn(h, run.font, run.soft, text, spacing, rtl);
    if (key) |k| h.measures.put(_base.memoryOf(h.hb), face, k, spacing, how, width.*);
    return true;
}

/// The bit of a measure's way (`_measures.way`) that says it was shaped
/// with the text around it (`widthAround`, `columnAround`; since 1.72).
const around_way: u8 = 0x80;

/// What a measure shaped with the text around it is kept by in a kept
/// face (`widthAround`, since 1.72): `before`, `text` and `after` in
/// `room` with 0xFF, a byte no UTF-8 has, between them. A piece beside
/// an inline box's edge, shaped with what is beside it, is measured
/// once, not on each layout of the page again; null where it is longer
/// than is kept.
fn aroundKey(room: []u8, before: []const u8, text: []const u8, after: []const u8) ?[]const u8 {
    const length = before.len + text.len + after.len + 2;
    if (length > room.len) return null;
    @memcpy(room[0..before.len], before);
    room[before.len] = 0xFF;
    @memcpy(room[before.len + 1 ..][0..text.len], text);
    room[before.len + 1 + text.len] = 0xFF;
    @memcpy(room[before.len + text.len + 2 ..][0..after.len], after);
    return room[0..length];
}

/// `widthAround` down a column of vertical text set as `orientation`
/// says (`seam.Fonts.VTable.column_around`, since 1.69): graphics.library
/// 0.68's `RPTAG_TextContext` and 0.65's `RPTAG_TextOrientation` set on
/// the page's RastPort together while it is measured, as `measureColumn`
/// sets the one - graphics lays the text and the text around it out as
/// one, cut into the stretches that stand upright and those turned, and
/// keeps the text's own clusters. Kept as `widthAround`'s. False where
/// graphics cannot shape it so (`_runs.aroundRun`).
fn columnAround(context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool, length: *i32) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const face: *const Face = @ptrCast(@alignCast(font));
    var room: [_measures.most_bytes]u8 = undefined;
    const key = if (face.kept) aroundKey(&room, before, text, after) else null;
    const how = _measures.way(rtl, @intFromEnum(orientation)) | around_way;
    if (key) |k| if (h.measures.get(face, k, spacing, how)) |kept| {
        length.* = kept;
        return true;
    };
    const run = _runs.aroundRun(h, face, before, text, after, false) orelse return false;
    if (before.len > std.math.maxInt(u32) or after.len > std.math.maxInt(u32)) return false;
    const around = graphics.TextContext{
        .before = before.ptr,
        .before_len = @intCast(before.len),
        .after = after.ptr,
        .after_len = @intCast(after.len),
    };
    h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_TextContext, .data = @intFromPtr(&around) },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = @intFromEnum(orientation) },
        .{},
    });
    defer h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{
        .{ .tag = graphics.RPTAG_TextContext, .data = 0 },
        .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL },
        .{},
    });
    length.* = measureIn(h, run.font, run.soft, text, spacing, rtl);
    if (key) |k| h.measures.put(_base.memoryOf(h.hb), face, k, spacing, how, length.*);
    return true;
}

/// How far `text` moves the point in `face`, in 64ths: as graphics sets
/// it - its advances in 64ths on graphics.library 0.67 (1.50), whole
/// pixels before -, read from right to left where `rtl`; in a page's own
/// font, each piece in its face.
pub fn measure(h: *Held, face: *const Face, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (face.none or text.len == 0) return 0;
    // Measured before in a face the page keeps: as it was (1.8).
    const keyed = face.kept and text.len <= _measures.most_bytes;
    if (keyed) {
        if (h.measures.get(face, text, spacing, _measures.way(rtl, 0))) |width| return width;
    }
    const width = if (_runs.split(face)) _runs.measure(h, face, text, spacing, rtl) else measureIn(h, face.font, face.soft, text, spacing, rtl);
    if (keyed) h.measures.put(_base.memoryOf(h.hb), face, text, spacing, _measures.way(rtl, 0), width);
    return width;
}

fn columnOf(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool) i32 {
    const h: *Held = @ptrCast(@alignCast(context));
    return measureColumn(h, @ptrCast(@alignCast(font)), text, spacing, orientation, rtl);
}

/// How far `text` moves the point down a column of vertical text set as
/// `orientation` says, in `face` (row 17's part C2, since 1.29): as
/// `measure`, with graphics.library 0.65's `RPTAG_TextOrientation` set
/// on the page's RastPort while it is measured. On graphics before it
/// the tag is not taken, and the text is measured as across.
pub fn measureColumn(h: *Held, face: *const Face, text: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool) i32 {
    if (face.none or text.len == 0) return 0;
    const how = _measures.way(rtl, @intFromEnum(orientation));
    const keyed = face.kept and text.len <= _measures.most_bytes;
    if (keyed) {
        if (h.measures.get(face, text, spacing, how)) |width| return width;
    }
    h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = @intFromEnum(orientation) }, .{} });
    defer h.gb.SetRPAttrs(h.rp, &[_]utility.TagItem{ .{ .tag = graphics.RPTAG_TextOrientation, .data = graphics.TEXTORIENT_HORIZONTAL }, .{} });
    const width = if (_runs.split(face)) _runs.measure(h, face, text, spacing, rtl) else measureIn(h, face.font, face.soft, text, spacing, rtl);
    if (keyed) h.measures.put(_base.memoryOf(h.hb), face, text, spacing, how, width);
    return width;
}

/// How far `text` moves the point in the font `tf` with the bold and
/// italic `soft` drawn over it, in 64ths.
pub fn measureIn(h: *Held, tf: *graphics.TextFont, soft: graphics.FontStyle, text: []const u8, spacing: seam.Spacing, rtl: bool) i32 {
    if (text.len == 0) return 0;
    const tags = [_]utility.TagItem{
        .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(tf) },
        .{ .tag = graphics.RPTAG_TextStyle, .data = soft },
        .{ .tag = graphics.RPTAG_LetterSpacing, .data = @bitCast(@as(isize, spacing.letter)) },
        .{ .tag = graphics.RPTAG_WordSpacing, .data = @bitCast(@as(isize, spacing.word)) },
        .{ .tag = graphics.RPTAG_TextDirection, .data = if (rtl) graphics.TEXTDIR_RIGHT_TO_LEFT else graphics.TEXTDIR_LEFT_TO_RIGHT },
        .{},
    };
    h.gb.SetRPAttrs(h.rp, &tags);
    return lengthOf(h.gb, h.rp, text);
}

/// The bidirectional levels of `text` by truetypeshaping.library.
fn levelsOf(context: *anyopaque, text: []const u8, base: seam.Base, levels: []u8) bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const tsb = shapingOf(h) orelse return false;
    if (text.len > std.math.maxInt(u32)) return false;
    const direction: u32 = switch (base) {
        .left_to_right => truetypeshaping.TTS_LEFT_TO_RIGHT,
        .right_to_left => truetypeshaping.TTS_RIGHT_TO_LEFT,
        .first_strong => truetypeshaping.TTS_FIRST_STRONG,
    };
    return tsb.BidiLevels(text.ptr, @intCast(text.len), direction, levels.ptr) == truetypeshaping.TTS_OK;
}

/// vector.library, opened the first time a page draws an effect, at
/// the revision that mixes gradients as CSS does; null where it cannot
/// be, or graphics.library keeps no layer's alpha.
///
/// Opened as the page is painted where its drawing needs it (`ready`,
/// 1.23); else under `lazy`, once, by the first of the tasks that draw
/// it.
pub fn vectorOf(h: *Held) ?*VectorBase {
    if (@atomicLoad(bool, &h.vb_tried, .acquire)) return h.vb;
    const sys = h.hb.sys_base;
    sys.ObtainSemaphore(&h.lazy);
    defer sys.ReleaseSemaphore(&h.lazy);
    if (h.vb_tried) return h.vb;
    defer @atomicStore(bool, &h.vb_tried, true, .release);
    const gfx = h.gb.lib();
    if (gfx.version == graphics.GRAPHICS_VERSION and gfx.revision < GRAPHICS_ALPHA_REVISION) return null;
    const lib = sys.OpenLibrary(vector.VECTORNAME, vector.VECTOR_VERSION) orelse return null;
    if (lib.version == vector.VECTOR_VERSION and lib.revision < VECTOR_REVISION) {
        sys.CloseLibrary(lib);
        return null;
    }
    h.vb = @ptrCast(lib);
    return h.vb;
}

/// The outlines the page's stroked text and its text in colour are drawn
/// from, by the font of each glyph (`TextGlyphs`' `font`, which may be a
/// fallback's): opened as the page is painted (`ready`, 1.23), on the
/// task that paints it, and only read as it is drawn - a drawing opens
/// no outline, which reads files, so several tasks may draw at once. One
/// stays open till the page closes the font it was opened through - the
/// glyph's own, or the one it fell back from -, or is disposed of; the
/// next painting opens it again where it is still drawn.
pub const Outlines = struct {
    at: []Outline = &.{},
    count: usize = 0,
    /// Where glyphs crossed the bands of the lines that skip their ink
    /// (`interceptsIn`, since 1.73): kept as the page is painted again,
    /// so a glyph's outline is read once for a band, not each time the
    /// glyph is under a line; forgotten with the outlines.
    crossings: []Crossing = &.{},

    /// A glyph of a font - by its number, or by its character - against
    /// a band `top` to `bottom` below the baseline (64ths), standing
    /// `up` pixels above it: the span across its outline crosses the
    /// band in, in pixels from its origin; none for `crosses` false.
    pub const Crossing = struct {
        font: ?*const graphics.TextFont = null,
        glyph: u32 = 0,
        number: bool = false,
        top: i32 = 0,
        bottom: i32 = 0,
        up: i32 = 0,
        crosses: bool = false,
        span: [2]f32 = .{ 0, 0 },
    };

    /// How many crossings are kept: one in each place, the last that
    /// came there.
    const most_crossings = 1024;

    /// The place of a glyph's crossing (`crossings`): kept there where
    /// it is that glyph's against that band (`Crossing.font` not null
    /// and its keys alike), else to be filled; null without memory.
    pub fn crossingAt(o: *Outlines, h: *Held, font: *const graphics.TextFont, glyph: u32, number: bool, top: i32, bottom: i32, up: i32) ?*Crossing {
        if (o.crossings.len == 0) {
            const room = _base.memoryOf(h.hb).alloc(Crossing, most_crossings) orelse return null;
            @memset(room, .{});
            o.crossings = room;
        }
        var key: u64 = @intFromPtr(font);
        key = key *% 0x9E3779B97F4A7C15 +% glyph;
        key = key *% 0x9E3779B97F4A7C15 +% @as(u32, @bitCast(top));
        key = key *% 0x9E3779B97F4A7C15 +% @as(u32, @bitCast(bottom));
        key = key *% 0x9E3779B97F4A7C15 +% @as(u32, @bitCast(up)) +% @intFromBool(number);
        key ^= key >> 29;
        return &o.crossings[@intCast(key % most_crossings)];
    }

    /// A font's outline, and how many pixels a unit of it is; none for
    /// a font made of no outline at an em - a font of bitmaps.
    pub const Outline = struct {
        font: *const graphics.TextFont,
        /// The page's font the glyph was asked of: `font`, or the one
        /// it fell back from.
        via: *const graphics.TextFont,
        held: ?*diskfont.OutlineFont,
        scale: f32 = 0,
        /// Its em in 64ths of a pixel and its font's units to an em:
        /// `scale` exactly (`scaledBox`).
        em: u32 = 0,
        units_per_em: u32 = 0,
        /// It has glyphs in colour (`COLR`, 1.7).
        colour: bool = false,
    };

    /// `font`'s outline, where it was opened and it has one.
    pub fn of(o: *const Outlines, font: *const graphics.TextFont) ?Outline {
        for (o.at[0..o.count]) |one| {
            if (one.font == font) return if (one.held != null) one else null;
        }
        return null;
    }

    /// `font`'s outline opened, where it is not yet: the face it was made
    /// of, by its name and its tags, at the em they tell; asked of the
    /// page's font `via`. A font of no outline is kept as one, so it is
    /// not asked again; without memory for it, a font is drawn as one of
    /// bitmaps.
    pub fn open(o: *Outlines, h: *Held, font: *const graphics.TextFont, via: *const graphics.TextFont) void {
        for (o.at[0..o.count]) |one| {
            if (one.font == font) return;
        }
        const tb = h.tb orelse return;
        if (o.count == o.at.len) {
            const memory = _base.memoryOf(h.hb);
            const more = memory.alloc(Outline, @max(8, o.at.len * 2)) orelse return;
            @memcpy(more[0..o.count], o.at[0..o.count]);
            if (o.at.len > 0) memory.free(Outline, o.at);
            o.at = more;
        }
        var entry = Outline{ .font = font, .via = via, .held = null };
        const em = h.ub.GetTagData(diskfont.DFA_Em, 0, font.tags);
        const name = font.node.name;
        if (font.tags != null and em != 0 and name != null) {
            if (h.db.OpenOutlineFontTagList(name.?, font.tags)) |held| {
                var metrics = truetype.FontMetrics{};
                tb.FontMetrics(held.outline, &metrics);
                if (metrics.units_per_em != 0) {
                    entry.held = held;
                    entry.scale = @as(f32, @floatFromInt(em)) / seam.unit / @as(f32, @floatFromInt(metrics.units_per_em));
                    entry.em = @intCast(em);
                    entry.units_per_em = metrics.units_per_em;
                    entry.colour = hasColour(tb, held.outline);
                } else h.db.CloseOutlineFont(held);
            }
        }
        o.at[o.count] = entry;
        o.count += 1;
    }

    /// The outlines opened through `font` given back, as the page closes
    /// it: another font may be made where it was, or where a font it
    /// fell back to was.
    pub fn forget(o: *Outlines, h: *Held, font: *const graphics.TextFont) void {
        // Another font may be made where it was: no crossing is known.
        for (o.crossings) |*c| c.font = null;
        var i: usize = 0;
        while (i < o.count) {
            if (o.at[i].font != font and o.at[i].via != font) {
                i += 1;
                continue;
            }
            if (o.at[i].held) |held| h.db.CloseOutlineFont(held);
            o.count -= 1;
            o.at[i] = o.at[o.count];
        }
    }

    pub fn closeAll(o: *Outlines, h: *Held) void {
        for (o.at[0..o.count]) |one| {
            if (one.held) |held| h.db.CloseOutlineFont(held);
        }
        if (o.at.len > 0) _base.memoryOf(h.hb).free(Outline, o.at);
        if (o.crossings.len > 0) _base.memoryOf(h.hb).free(Crossing, o.crossings);
        o.* = .{};
    }
};

/// truetypeshaping.library, opened the first time it is wanted, at the
/// revision with `BidiLevels`; null where it cannot be.
fn shapingOf(h: *Held) ?*TrueTypeShapingBase {
    if (h.tsb_tried) return h.tsb;
    h.tsb_tried = true;
    const sys = h.hb.sys_base;
    const lib = sys.OpenLibrary(truetypeshaping.TRUETYPESHAPINGNAME, truetypeshaping.TRUETYPESHAPING_VERSION) orelse return null;
    if (lib.version == truetypeshaping.TRUETYPESHAPING_VERSION and lib.revision < TRUETYPESHAPING_REVISION) {
        sys.CloseLibrary(lib);
        return null;
    }
    h.tsb = @ptrCast(lib);
    return h.tsb;
}

/// The cascade's hook for the units of a font (`ex`, `cap`, `ch`, `ic`):
/// since 1.66 measured in the families of the language's script it is
/// asked in (`css.FontMetrics.script`, css.library 1.37), as Chrome 159
/// measures them on a page in Japanese, Korean or Chinese - `ex` of
/// `sans-serif` at 20px 10.86 in `lang=ja`, Noto Sans CJK JP's, 10.566
/// else.
fn fontHook(hook: *const css.FontHook, font: *const css.Font, size: f32, out: *css.FontMetrics) callconv(.c) bool {
    const h: *Held = @fieldParentPtr("font_hook", @constCast(hook));
    const cb = h.cb.lib();
    const scripted = !(cb.version == css.CSS_VERSION and cb.revision < SCRIPT_REVISION);
    var own: css.Font = undefined;
    var families: [scripted_families]css.Family = undefined;
    const asked = if (scripted) scriptedFont(font, out.script, &own, &families) else font;
    var metrics: seam.Metrics = undefined;
    const face = openFace(h, asked, size, &metrics) orelse return false;
    defer closeFont(h, face);
    const px = struct {
        fn of(v: i32) f32 {
            return @as(f32, @floatFromInt(v)) / seam.unit;
        }
    }.of;
    // Field by field: the struct of the css.library that calls is no
    // longer than its revision has it.
    out.x_height = px(metrics.x_height);
    out.cap_height = px(metrics.cap_height);
    out.zero_advance = px(metrics.zero);
    out.ideograph_advance = px(metrics.ideograph);
    // `0` set upright down a column, for `ch` there (since 1.30;
    // css.library 1.22, `CSS_REVISION`, has room for it).
    out.zero_upright = px(measureColumn(h, face, "0", .{}, .upright, false));
    // What `font-size: math` scales by, as the font's MATH table says
    // (since 1.53; css.library 1.26, `CSS_REVISION`, has room for it):
    // read as the face was opened, not asked again.
    out.script_scale_down = face.scales[0];
    out.script_script_scale_down = face.scales[1];
    // The face's normal line, its ascent, descent and line gap each
    // rounded as Chrome takes them, for `lh` and `rlh` where
    // `line-height` is `normal` (since 1.65; css.library 1.36,
    // `LINE_SPACING_REVISION`, has room for it).
    if (!(cb.version == css.CSS_VERSION and cb.revision < LINE_SPACING_REVISION)) out.line_spacing = px(metrics.normalLineHeight());
    // Of the font at the size its `font-size-adjust` draws it at
    // (`seam.adjustedSize`), as Chrome 159 takes `ex` and `ch` of it
    // (since 1.76): scaled, not measured again.
    if (font.size_adjust.kind == .number and size > 0) {
        var at = font.*;
        at.size = size;
        const scale = seam.adjustedSize(&at, &metrics) / size;
        if (scale != 1) {
            out.x_height *= scale;
            out.cap_height *= scale;
            out.zero_advance *= scale;
            out.ideograph_advance *= scale;
            out.zero_upright *= scale;
            if (!(cb.version == css.CSS_VERSION and cb.revision < LINE_SPACING_REVISION)) out.line_spacing *= scale;
        }
    }
    return true;
}

/// The most families a font measured for a script is given: twice a
/// list's and one more (`langfont.familiesFor`).
const scripted_families = 33;

/// `font` as it is drawn in a language of `script`: its families those
/// Chrome tries for the script (`langfont.familiesFor`), in `own` and
/// `families`; `font` itself for none, a script a later css.library
/// adds, or a list too long for the room.
fn scriptedFont(font: *const css.Font, script: css.FontScript, own: *css.Font, families: *[scripted_families]css.Family) *const css.Font {
    const langfont = engine.page_langfont;
    const which: langfont.Script = switch (script) {
        .ja => .japanese,
        .ko => .korean,
        .zh_hans => .simplified,
        .zh_hant => .traditional,
        else => return font,
    };
    const list = font.families[0..font.family_count];
    if (list.len * 2 + 1 > families.len) return font;
    const n = langfont.familiesFor(list, which, families);
    own.* = font.*;
    own.families = families;
    own.family_count = @intCast(n);
    return own;
}

/// What `font-size: math` scales by in an outline (`Face.scales`): its
/// MATH table's two percentages over 100; 0 for one that has none.
pub fn outlineScales(tb: *TrueTypeBase, outline: *truetype.Outline) [2]f32 {
    var length: u32 = 0;
    const math = tb.FontTable(outline, truetype.tableTag("MATH"), &length) orelse return .{ 0, 0 };
    return scaleDowns(math[0..length]) orelse .{ 0, 0 };
}

/// A MATH table's `scriptPercentScaleDown` and
/// `scriptScriptPercentScaleDown` as fractions; null for a table that
/// does not hold them.
pub fn scaleDowns(math: []const u8) ?[2]f32 {
    if (math.len < 6 or std.mem.readInt(u16, math[0..2], .big) != 1) return null;
    // In a usize: an offset near 64 KiB plus 2 must not overflow a u16.
    const at: usize = std.mem.readInt(u16, math[4..6], .big);
    if (at == 0 or math.len < at + 4) return null;
    const script = std.mem.readInt(i16, math[at..][0..2], .big);
    const script_script = std.mem.readInt(i16, math[at + 2 ..][0..2], .big);
    return .{ @as(f32, @floatFromInt(script)) / 100, @as(f32, @floatFromInt(script_script)) / 100 };
}

// --- fetching ---------------------------------------------------------------------

/// A layer of a group that moves, kept as it was drawn (`HDPL_MOVING`):
/// of the group at `index` of the display list as the page drew at
/// `drawing` (`Page.drawing`), its pixels `source` from its corner;
/// none where `surface` is null.
pub const Kept = struct {
    index: u32 = 0,
    drawing: u32 = 0,
    surface: ?*rtg.Surface = null,
    canvas: ?*vector.Canvas = null,
    source: [4]i32 = .{ 0, 0, 0, 0 },
};

/// The whole page laid out, in pixels: what must be drawn again where
/// it was laid out again.
pub fn whole(h: *const Held) graphics.Rect {
    return .{
        .min_x = 0,
        .min_y = 0,
        .max_x = pixelsUp(h.page.width),
        .max_y = pixelsUp(h.page.height),
    };
}

/// What the last change drew otherwise, in pixels, as `redrawn` says:
/// nothing, where only what is drawn changed what of it changed (since
/// 1.16), else the whole page.
pub fn redrawnPart(h: *const Held) graphics.Rect {
    const all = whole(h);
    switch (h.page.redrawn) {
        .nothing => return .{},
        .laid_out => return all,
        .painted => switch (h.page.changed) {
            .nothing => return .{},
            .all => return all,
            .part => |s| {
                const r = graphics.Rect{
                    .min_x = @max(s[0], 0),
                    .min_y = @max(s[1], 0),
                    .max_x = @min(s[2], all.max_x),
                    .max_y = @min(s[3], all.max_y),
                };
                if (r.max_x <= r.min_x or r.max_y <= r.min_y) return .{};
                return r;
            },
        },
    }
}

/// What reads the files a file field holds for a form sent as
/// `multipart/form-data`: dos.library's `ReadFile`, the whole of each.
pub fn files(h: *Held) engine.page.Files {
    return .{ .context = h, .read = readFile, .release = releaseFile };
}

fn readFile(context: *anyopaque, name: [:0]const u8) ?[]const u8 {
    const h: *Held = @ptrCast(@alignCast(context));
    const sys = h.hb.sys_base;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return null;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    var length: usize = 0;
    const bytes = dl.ReadFile(name.ptr, ~@as(usize, 0), exec.MEMF_ANY, &length) orelse return null;
    return bytes[0..length];
}

fn releaseFile(context: *anyopaque, bytes: []const u8) void {
    const h: *Held = @ptrCast(@alignCast(context));
    h.hb.sys_base.FreeVec(@ptrCast(@constCast(bytes.ptr)));
}

pub fn fetcher(h: *Held) ?engine.page.Fetch {
    if (h.fetch == null) return null;
    return .{ .context = h, .fetch = fetch, .release = release, .resolve = resolve };
}

/// `address` read against `base` - the page's `<base>`, or the address
/// of the sheet a `url()` is in -, itself read against the page's own
/// address, into `into`; false where it cannot be read.
fn locate(h: *Held, address: []const u8, base: ?[]const u8, into: *http.address.Location) bool {
    var from: http.address.Location = .{};
    if (h.document.address) |a| {
        if (!from.take(mem.span(a))) return false;
    }
    if (base) |b| {
        var based: http.address.Location = .{};
        switch (http.address.resolve(h.ub, &from, b, &based)) {
            .there => from = based,
            else => {},
        }
    }
    return switch (http.address.resolve(h.ub, &from, address, into)) {
        .there => true,
        else => false,
    };
}

/// `fetch` for the page's own fonts (`_webfont.zig`); `releaseBytes`
/// gives the bytes back.
pub fn fetchBytes(h: *Held, address: []const u8, base: ?[]const u8) ?[]const u8 {
    return fetch(h, address, base);
}

pub fn releaseBytes(h: *Held, bytes: []const u8) void {
    release(h, bytes);
}

/// `address` read against `base` (the document's for null) into `room`.
pub fn resolveAddress(h: *Held, address: []const u8, base: ?[]const u8, room: []u8) ?[]const u8 {
    return resolve(h, address, base, room);
}

/// `address` read as `locate` reads it and fetched through the
/// program's hook; a `data:` address's bytes decoded here, with no hook
/// asked (`engine.data`).
fn fetch(context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8 {
    const h: *Held = @ptrCast(@alignCast(context));
    if (engine.data.room(address)) |room| return decodedOf(h, address, room);
    const hook = h.fetch orelse return null;
    var into: http.address.Location = .{};
    if (!locate(h, address, base, &into)) return null;
    var length: usize = 0;
    const bytes = hook.fetch(hook, into.name(), &length) orelse return null;
    return bytes[0..length];
}

/// Whether `address`, read as `locate` reads it, is of another origin
/// than the page: a scheme, host or port of its own - a file and a page
/// on the web each of another; a `data:` address none. Apart from
/// `openPicture`, whose frame does not hold its addresses.
noinline fn crossOrigin(h: *Held, address: []const u8, base: ?[]const u8) bool {
    if (engine.data.room(address) != null) return false;
    var into: http.address.Location = .{};
    if (!locate(h, address, base, &into)) return false;
    const page = if (h.document.address) |a| mem.span(a) else "";
    var own_room: [256]u8 = undefined;
    var its_room: [256]u8 = undefined;
    const own = originOf(page, &own_room);
    const its = originOf(into.slice(), &its_room);
    if (own == null and its == null) return false;
    if (own == null or its == null) return true;
    return !mem.eql(u8, own.?, its.?);
}

/// An address's origin as a browser writes it (`Origin:`): its scheme,
/// `://` and host in small letters, the port where it is not the
/// scheme's own, no user; null for a file's name and a `file:` address,
/// whose origin a browser writes `null`, and one too long for `into`.
fn originOf(address: []const u8, into: *[256]u8) ?[]const u8 {
    const marker = mem.indexOf(u8, address, "://") orelse return null;
    const scheme = address[0..marker];
    if (std.ascii.eqlIgnoreCase(scheme, "file")) return null;
    const from = marker + 3;
    const end = mem.indexOfAnyPos(u8, address, from, "/?#") orelse address.len;
    var host = address[from..end];
    if (mem.lastIndexOfScalar(u8, host, '@')) |at| host = host[at + 1 ..];
    var port: []const u8 = "";
    if (mem.lastIndexOfScalar(u8, host, ':')) |colon| if (mem.indexOfScalarPos(u8, host, colon, ']') == null) {
        port = host[colon + 1 ..];
        host = host[0..colon];
    };
    const own_port = if (std.ascii.eqlIgnoreCase(scheme, "http") or std.ascii.eqlIgnoreCase(scheme, "ws")) "80" else if (std.ascii.eqlIgnoreCase(scheme, "https") or std.ascii.eqlIgnoreCase(scheme, "wss")) "443" else "";
    if (mem.eql(u8, port, own_port)) port = "";
    if (scheme.len + 3 + host.len + 1 + port.len > into.len) return null;
    var at: usize = 0;
    for (scheme) |b| {
        into[at] = std.ascii.toLower(b);
        at += 1;
    }
    @memcpy(into[at..][0..3], "://");
    at += 3;
    for (host) |b| {
        into[at] = std.ascii.toLower(b);
        at += 1;
    }
    if (port.len > 0) {
        into[at] = ':';
        @memcpy(into[at + 1 ..][0..port.len], port);
        at += 1 + port.len;
    }
    return into[0..at];
}

/// The page's `<meta http-equiv=refresh>` handed to the program's hook
/// (`HPA_Refresh`, since 1.75), once, after it is first laid out: its
/// address read against the page's and its `<base>`; nothing where it
/// cannot be read.
pub noinline fn tellRefresh(h: *Held) void {
    if (h.refresh_told) return;
    h.refresh_told = true;
    const hook = h.refresh_hook orelse return;
    const asked = engine.page.refresh.of(h.document.node) orelse return;
    const address = asked.address orelse {
        hook.refresh(hook, null, asked.seconds);
        return;
    };
    var into: http.address.Location = .{};
    if (!locate(h, address, h.page.base, &into)) return;
    hook.refresh(hook, into.name(), asked.seconds);
}

/// The bytes at `address` of another origin, fetched in CORS mode
/// through the program's hook (`HPA_CorsFetch`) with the page's origin;
/// null without the hook, or where its server does not allow it.
noinline fn fetchCors(h: *Held, address: []const u8, base: ?[]const u8) ?[]const u8 {
    const hook = h.cors_fetch orelse return null;
    var into: http.address.Location = .{};
    if (!locate(h, address, base, &into)) return null;
    var own_room: [256]u8 = undefined;
    const own = originOf(if (h.document.address) |a| mem.span(a) else "", &own_room) orelse "null";
    var origin: [257]u8 = undefined;
    if (own.len >= origin.len) return null;
    @memcpy(origin[0..own.len], own);
    origin[own.len] = 0;
    var length: usize = 0;
    const bytes = hook.fetchCors(hook, into.name(), origin[0..own.len :0], &length) orelse return null;
    return bytes[0..length];
}

fn releaseCors(h: *Held, bytes: []const u8) void {
    const hook = h.cors_fetch orelse return;
    hook.release(hook, bytes.ptr, bytes.len);
}

/// `address` read as `locate` reads it, into `room` with a NUL after it:
/// the address a `<link>`'s sheet has, which its `url()`s are read
/// against.
fn resolve(context: *anyopaque, address: []const u8, base: ?[]const u8, room: []u8) ?[:0]const u8 {
    const h: *Held = @ptrCast(@alignCast(context));
    var into: http.address.Location = .{};
    if (!locate(h, address, base, &into)) return null;
    const name = into.slice();
    if (name.len >= room.len) return null;
    @memcpy(room[0..name.len], name);
    room[name.len] = 0;
    return room[0..name.len :0];
}

/// A `data:` address's bytes, in memory of the library's kept in a slot
/// of `decoded`; null where it cannot be read or every slot is taken.
fn decodedOf(h: *Held, address: []const u8, room: usize) ?[]const u8 {
    const slot = for (&h.decoded) |*one| {
        if (one.* == null) break one;
    } else return null;
    const memory = _base.memoryOf(h.hb);
    const into = memory.alloc(u8, @max(room, 1)) orelse return null;
    const bytes = engine.data.decode(address, into) orelse {
        memory.free(u8, into);
        return null;
    };
    slot.* = into;
    return bytes;
}

fn release(context: *anyopaque, bytes: []const u8) void {
    const h: *Held = @ptrCast(@alignCast(context));
    for (&h.decoded) |*one| {
        const kept = one.* orelse continue;
        if (kept.ptr != bytes.ptr) continue;
        _base.memoryOf(h.hb).free(u8, kept);
        one.* = null;
        return;
    }
    const hook = h.fetch orelse return;
    hook.release(hook, bytes.ptr, bytes.len);
}

// --- pictures --------------------------------------------------------------------

/// A picture a page names, as the page keeps it: the object
/// datatypes.library made of it, and its pixels, which are good while
/// the object lives.
pub const Picture = struct {
    object: *intuition.Object,
    /// Rows of `pitch` bytes, each pixel a `graphics.Pen`: `bgra32`.
    pixels: [*]const u8,
    pitch: u32,
    /// Its size as kept, in pixels: smaller than the file's where
    /// datatypes.library shrank it to fit memory.
    width: u32,
    height: u32,
    /// How datatypes.library turned its pixels from the file's to stand
    /// up (`PDTA_Orientation`, Exif's 1 to 8).
    orientation: u8 = 1,
    /// Copies turned by Exif's 2 to 8, each made the first time it is
    /// drawn so (`image-orientation: none`, since 1.4) and kept till the
    /// picture goes (1.23): a task may draw from one while another task
    /// makes another.
    turned: [7]?[*]u32 = @splat(null),
    /// A drawn picture's file, kept to make it again at the sizes it is
    /// shown at (`openPictureIn`, since 1.4); null for the picture made
    /// at a size, and for one of pixels.
    bytes: ?[]u8 = null,
    /// Its texts drawn as their glyphs' cells, at every size it is made
    /// at (svg.datatype 1.21's `PDTA_HitBoxes`, since 1.65).
    hit_boxes: bool = false,
    /// Drawn as in a dark colour scheme, at every size it is made at
    /// (svg.datatype 1.26's `PDTA_Dark`, since 1.74).
    dark: bool = false,
    /// The address of the picture of a frame's document, which fetches
    /// what it names in other files through the program's hook, at
    /// every size it is made at (`seam.Pictures.Size.fetches`, svg.
    /// datatype 1.28's `DTA_FetchHook`, since 1.79), or of one whose
    /// address names an element after its `#` (`x.svg#id`, whose
    /// element svg.datatype 1.28 has match `:target`, since 1.79); null
    /// for the rest.
    source: ?[:0]u8 = null,
    /// `source` also fetches through the program's hook: a frame's
    /// document's picture (since 1.79).
    fetches: bool = false,

    pub const View = struct { pixels: [*]const u8, pitch: u32, width: u32, height: u32 };

    /// Its pixels turned by Exif's `turn`: as kept for 1, otherwise the
    /// turned copy, made now where it is not yet - under the page's
    /// `lazy`, by the first of the tasks that draw it; null without the
    /// memory for it.
    pub fn viewAs(p: *Picture, h: *Held, turn: u8) ?View {
        if (turn <= 1 or turn > 8) return .{ .pixels = p.pixels, .pitch = p.pitch, .width = p.width, .height = p.height };
        const across = if (turn >= 5) p.height else p.width;
        const down = if (turn >= 5) p.width else p.height;
        const slot = &p.turned[turn - 2];
        const copy = @atomicLoad(?[*]u32, slot, .acquire) orelse made: {
            const sys = h.hb.sys_base;
            sys.ObtainSemaphore(&h.lazy);
            defer sys.ReleaseSemaphore(&h.lazy);
            if (slot.*) |other| break :made other;
            const room = _base.memoryOf(h.hb).alloc(u32, @as(usize, across) * down) orelse return null;
            const from: [*]const u32 = @ptrCast(@alignCast(p.pixels));
            const row = p.pitch / 4;
            for (0..down) |y| {
                for (0..across) |x| {
                    const at = seam.turnedFrom(turn, p.width, p.height, @intCast(x), @intCast(y));
                    room[y * across + x] = from[@as(usize, at[1]) * row + at[0]];
                }
            }
            @atomicStore(?[*]u32, slot, room.ptr, .release);
            break :made room.ptr;
        };
        return .{ .pixels = @ptrCast(copy), .pitch = across * 4, .width = across, .height = down };
    }
};

/// The picture seam: a picture the page names fetched through the
/// program's hook and made by datatypes.library. Without a hook a
/// `data:` address's is still made (since 1.59) - an inline `svg`'s
/// drawing, which the page names so, among them -, as `fetch` reads one
/// without asking it; any other is not had.
pub fn pictures(h: *Held) ?seam.Pictures {
    return .{ .context = h, .vtable = &pictures_vtable };
}

const pictures_vtable = seam.Pictures.VTable{ .open = openPicture, .close = closePicture, .openIn = openPictureIn, .alphaAt = pictureAlphaAt, .pixelAt = picturePixelAt };

/// The paths boxes are moved along, measured by vector.library: none
/// where it cannot be opened.
pub fn paths(h: *Held) seam.Paths {
    return .{ .context = h, .vtable = &paths_vtable };
}

const paths_vtable = seam.Paths.VTable{ .measure = measurePath };

fn measurePath(context: *anyopaque, data: []const u8, distance: f32, share: bool, closed: bool) ?seam.Paths.Place {
    const h: *Held = @ptrCast(@alignCast(context));
    const vb = vectorOf(h) orelse return null;
    return seam.measureWith(vb, data, distance, share, closed);
}

/// The fields' `pattern`s, judged by regexp.library: none where it
/// cannot be opened.
pub fn patterns(h: *Held) seam.Patterns {
    return .{ .context = h, .vtable = &patterns_vtable };
}

const patterns_vtable = seam.Patterns.VTable{ .matches = matchPattern };

/// The patterns a page keeps compiled: a form's fields are judged again
/// each time it is styled.
pub const most_patterns = 8;

/// A field's pattern compiled, with the source it was compiled from;
/// `re` null for one that does not compile.
pub const Pattern = struct {
    source: ?[]u8 = null,
    length: usize = 0,
    re: ?*regexp.RegExp = null,
};

/// Whether the whole of `text` matches `pattern`, compiled as a field's
/// is: with the `v` flag, as `^(?:pattern)$`. Null where it does not
/// compile, or regexp.library cannot be opened.
fn matchPattern(context: *anyopaque, pattern: []const u8, text: []const u8) ?bool {
    const h: *Held = @ptrCast(@alignCast(context));
    const sys = h.hb.sys_base;
    sys.ObtainSemaphore(&h.lazy);
    defer sys.ReleaseSemaphore(&h.lazy);
    const rb = regexpOf(h) orelse return null;
    const re = compiledPattern(h, rb, pattern) orelse return null;
    const answer = rb.MatchRegExp(re, text.ptr, text.len, 0, null, 0);
    if (answer < 0) return null;
    return answer == 1;
}

/// regexp.library, opened the first time a field's pattern is judged.
fn regexpOf(h: *Held) ?*RegExpBase {
    if (h.rb_tried) return h.rb;
    h.rb_tried = true;
    const lib = h.hb.sys_base.OpenLibrary(regexp.REGEXPNAME, 1) orelse return null;
    h.rb = @ptrCast(lib);
    return h.rb;
}

/// `pattern` compiled: one the page keeps, or compiled now and kept in
/// place of the one kept longest. Null where it does not compile. Sticky
/// as well, which `^` makes no other: the match is tried at the start
/// alone.
fn compiledPattern(h: *Held, rb: *RegExpBase, pattern: []const u8) ?*regexp.RegExp {
    for (&h.patterns) |*kept| {
        if (kept.source) |source| if (mem.eql(u8, source[0..kept.length], pattern)) return kept.re;
    }
    const memory = _base.memoryOf(h.hb);
    const open = "^(?:";
    const close = ")$";
    const wrapped = memory.alloc(u8, open.len + pattern.len + close.len) orelse return null;
    defer memory.free(u8, wrapped);
    @memcpy(wrapped[0..open.len], open);
    @memcpy(wrapped[open.len..][0..pattern.len], pattern);
    @memcpy(wrapped[open.len + pattern.len ..], close);
    // The source kept with a byte more, so that an empty one is kept too.
    const source = memory.alloc(u8, pattern.len + 1) orelse return null;
    @memcpy(source[0..pattern.len], pattern);
    const re = rb.CompileRegExp(wrapped.ptr, wrapped.len, regexp.REGEXPF_UNICODESETS | regexp.REGEXPF_STICKY, null);
    const slot = &h.patterns[h.patterns_next];
    h.patterns_next = (h.patterns_next + 1) % most_patterns;
    forgetPattern(h, slot);
    slot.* = .{ .source = source, .length = pattern.len, .re = re };
    return re;
}

fn forgetPattern(h: *Held, kept: *Pattern) void {
    if (kept.re) |re| h.rb.?.FreeRegExp(re);
    if (kept.source) |source| _base.memoryOf(h.hb).free(u8, source);
    kept.* = .{};
}

/// Words hyphenated by their language, by locale.library's `Hyphenate`:
/// none where it cannot be opened (1.51).
pub fn hyphenation(h: *Held) seam.Hyphenation {
    return .{ .context = h, .vtable = &hyphenation_vtable };
}

const hyphenation_vtable = seam.Hyphenation.VTable{ .hyphenate = hyphenate };

/// The longest language tag a word is hyphenated in: BCP 47's are far
/// shorter.
const most_language = 63;

/// `Hyphenate` of `word` in `language`, the tag ended with a 0 for it;
/// 0 where locale.library is not there, or the tag is longer than any.
fn hyphenate(context: *anyopaque, language: []const u8, word: []const u8, points: []u8, before: u32, after: u32) u32 {
    const h: *Held = @ptrCast(@alignCast(context));
    const lb = localeOf(h) orelse return 0;
    if (language.len > most_language or word.len > points.len) return 0;
    var tag: [most_language + 1]u8 = undefined;
    @memcpy(tag[0..language.len], language);
    tag[language.len] = 0;
    return lb.Hyphenate(tag[0..language.len :0].ptr, word.ptr, @intCast(word.len), points.ptr, before, after);
}

/// The room for the user's languages, by commas: ten codes of a few
/// letters each.
const most_languages = 64;

/// The user's languages, most wanted first, by commas, which SVG's
/// `systemLanguage` is held against (`seam.Settings.languages`, since
/// 1.59): the ISO 639-1 codes of locale.library's preferred languages
/// - its own language's where it prefers none -, as svg.datatype's
/// `UserLanguage` reads them; English alone where locale.library is not
/// there. Kept in `h`.
pub fn languages(h: *Held) []const u8 {
    const lb = localeOf(h) orelse return "en";
    const loc = lb.OpenLocale(null) orelse return "en";
    defer lb.CloseLocale(loc);
    var n: usize = 0;
    for (loc.pref_languages) |entry| {
        const name = entry orelse break;
        n = addLanguage(&h.languages, n, lb.LanguageCode(name));
    }
    if (n == 0) n = addLanguage(&h.languages, n, lb.LanguageCode(loc.language_name));
    return if (n == 0) "en" else h.languages[0..n];
}

/// `code` put after the `n` bytes of `room`, a comma between; how many
/// it holds then. One that does not fit, or none, is left out.
fn addLanguage(room: *[most_languages]u8, n: usize, code: ?[*:0]const u8) usize {
    const text = mem.span(code orelse return n);
    const comma: usize = @intFromBool(n > 0);
    if (text.len == 0 or n + comma + text.len > room.len) return n;
    if (comma == 1) room[n] = ',';
    @memcpy(room[n + comma ..][0..text.len], text);
    return n + comma + text.len;
}

/// locale.library, opened the first time a word is hyphenated or the
/// user's languages are asked for: one before `LOCALE_REVISION` closed
/// again, as none.
fn localeOf(h: *Held) ?*LocaleBase {
    if (@atomicLoad(bool, &h.lb_tried, .acquire)) return h.lb;
    const sys = h.hb.sys_base;
    sys.ObtainSemaphore(&h.lazy);
    defer sys.ReleaseSemaphore(&h.lazy);
    if (h.lb_tried) return h.lb;
    defer @atomicStore(bool, &h.lb_tried, true, .release);
    const lib = sys.OpenLibrary(locale.LOCALENAME, 1) orelse return null;
    if (lib.version == 1 and lib.revision < LOCALE_REVISION) {
        sys.CloseLibrary(lib);
        return null;
    }
    h.lb = @ptrCast(lib);
    return h.lb;
}

/// datatypes.library, opened the first time a page wants it.
pub fn datatypesOf(h: *Held) ?*DataTypesBase {
    if (h.dt_tried) return h.dt;
    h.dt_tried = true;
    const sys = h.hb.sys_base;
    const lib = sys.OpenLibrary(datatypes.DATATYPESNAME, 1) orelse return null;
    if (lib.version == 1 and lib.revision < DATATYPES_REVISION) {
        sys.CloseLibrary(lib);
        return null;
    }
    h.dt = @ptrCast(lib);
    return h.dt;
}

fn openPicture(context: *anyopaque, address: []const u8, base: ?[]const u8, size: *seam.Pictures.Size) ?*anyopaque {
    const h: *Held = @ptrCast(@alignCast(context));
    // Nothing fetched without datatypes.library to make it.
    _ = datatypesOf(h) orelse return null;
    // In CORS mode, one of another origin through the program's hook
    // (since 1.74).
    const cors = size.cors and crossOrigin(h, address, base);
    const bytes = (if (cors) fetchCors(h, address, base) else fetch(context, address, base)) orelse return null;
    defer if (cors) releaseCors(h, bytes) else release(context, bytes);
    if (bytes.len == 0) return null;
    // A frame's document's picture: what it names in other files read
    // against its own address (since 1.79).
    // One whose address names an element - `x.svg#id` -, read with it:
    // that element matches `:target`, as in Chrome 159 (since 1.79).
    var source: ?[:0]u8 = null;
    const fetches = size.fetches and h.fetch != null and !cors;
    const named = mem.indexOfScalar(u8, address, '#') != null;
    if ((fetches or named) and engine.data.room(address) == null) {
        var into: http.address.Location = .{};
        if (locate(h, address, base, &into)) {
            if (_base.memoryOf(h.hb).alloc(u8, into.len + 1)) |copy| {
                @memcpy(copy, into.text[0 .. into.len + 1]);
                source = copy[0..into.len :0];
            }
        }
    }
    const picture = made(h, bytes, null, .{ .hit_boxes = size.hit_boxes, .dark = size.dark, .source = source, .fetches = fetches }) orelse {
        if (source) |kept| _base.memoryOf(h.hb).free(u8, kept[0 .. kept.len + 1]);
        return null;
    };
    picture.source = source;
    picture.fetches = fetches;
    // A drawn picture's natural size and ratio are the class's to say
    // (svg.datatype 1.10's PDTA_NaturalWidth ...); a picture of pixels
    // has the file's, a CSS pixel for each of its own.
    var natural_width: usize = 0;
    var natural_height: usize = 0;
    var natural_ratio: usize = 0;
    const natural_tags = [_]utility.TagItem{
        .{ .tag = pic.PDTA_NaturalWidth, .data = @intFromPtr(&natural_width) },
        .{ .tag = pic.PDTA_NaturalHeight, .data = @intFromPtr(&natural_height) },
        .{ .tag = pic.PDTA_NaturalRatio, .data = @intFromPtr(&natural_ratio) },
        .{},
    };
    // Answered, all three, by a class that draws its pictures.
    if (h.dt.?.GetDTAttrsA(picture.object, &natural_tags) == 3) {
        // In 16.16 pixels: to 64ths.
        size.* = .{
            .width = @intCast(@min(natural_width >> 10, 1 << 26)),
            .height = @intCast(@min(natural_height >> 10, 1 << 26)),
            .ratio = @intCast(@min(natural_ratio, std.math.maxInt(u32))),
            .drawn = true,
        };
        // Kept to make it again at the sizes it is shown at.
        const memory = _base.memoryOf(h.hb);
        if (memory.alloc(u8, bytes.len)) |copy| {
            @memcpy(copy, bytes);
            picture.bytes = copy;
        }
        return picture;
    }
    var source_width: usize = 0;
    var source_height: usize = 0;
    const source_tags = [_]utility.TagItem{
        .{ .tag = pic.PDTA_SourceWidth, .data = @intFromPtr(&source_width) },
        .{ .tag = pic.PDTA_SourceHeight, .data = @intFromPtr(&source_height) },
        .{},
    };
    _ = h.dt.?.GetDTAttrsA(picture.object, &source_tags);
    const w: i32 = @intCast(@min(if (source_width != 0) source_width else picture.width, 1 << 20));
    const ht: i32 = @intCast(@min(if (source_height != 0) source_height else picture.height, 1 << 20));
    size.* = .{ .width = w * seam.unit, .height = ht * seam.unit, .orientation = picture.orientation };
    return picture;
}

/// A drawn picture `openPicture` made, made again from its file drawn
/// into a box `width` by `height`, in 64ths of a pixel (svg.datatype
/// 1.10's PDTA_ViewportWidth and -Height, in 16.16).
fn openPictureIn(context: *anyopaque, handle: *anyopaque, width: i32, height: i32) ?*anyopaque {
    const h: *Held = @ptrCast(@alignCast(context));
    const from: *Picture = @ptrCast(@alignCast(handle));
    const bytes = from.bytes orelse return null;
    if (width <= 0 or height <= 0) return null;
    return made(h, bytes, .{ @as(u32, @intCast(width)) << 10, @as(u32, @intCast(height)) << 10 }, .{ .hit_boxes = from.hit_boxes, .dark = from.dark, .source = from.source, .fetches = from.fetches });
}

/// How `made` makes a picture: its texts as their glyphs' cells with
/// `hit_boxes` (`PDTA_HitBoxes`, which a class that draws no text passes
/// by), as in a dark colour scheme with `dark` (`PDTA_Dark`, which a
/// class whose pictures have none passes by), fetching what it names in
/// other files through the program's hook, read against `source`, with
/// one (`DTA_SourceAddress`) and `fetches` (`DTA_FetchHook`: a frame's
/// document's picture; since 1.79). A `source` alone says the element
/// its `#` names (`:target`).
const MadeAs = struct { hit_boxes: bool = false, dark: bool = false, source: ?[:0]const u8 = null, fetches: bool = false };

/// The picture datatypes.library makes of a file's `bytes`, as a page's
/// picture is made (`PDTA_AsImage`: an SVG file reads no file it names);
/// drawn into a box `box` pixels, 16.16, where given; as `as` says; null
/// where it cannot.
fn made(h: *Held, bytes: []const u8, box: ?[2]u32, as: MadeAs) ?*Picture {
    const dt = datatypesOf(h) orelse return null;
    // datatypes.library copies the bytes as it makes the object.
    const made_tags = [_]utility.TagItem{
        .{ .tag = dtc.DTA_SourceType, .data = dtc.DTST_MEMORY },
        .{ .tag = dtc.DTA_Handle, .data = @intFromPtr(bytes.ptr) },
        .{ .tag = dtc.DTA_SourceSize, .data = bytes.len },
        .{ .tag = dtc.DTA_GroupID, .data = datatypes.GID_PICTURE },
        .{ .tag = pic.PDTA_AsImage, .data = 1 },
        if (box) |b| .{ .tag = pic.PDTA_ViewportWidth, .data = b[0] } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        if (box) |b| .{ .tag = pic.PDTA_ViewportHeight, .data = b[1] } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{ .tag = if (as.hit_boxes) pic.PDTA_HitBoxes else utility.TAG_IGNORE, .data = 1 },
        .{ .tag = if (as.dark) pic.PDTA_Dark else utility.TAG_IGNORE, .data = 1 },
        if (as.source) |s| .{ .tag = dtc.DTA_SourceAddress, .data = @intFromPtr(s.ptr) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        if (as.source != null and as.fetches and h.fetch != null) .{ .tag = dtc.DTA_FetchHook, .data = @intFromPtr(h.fetch.?) } else .{ .tag = utility.TAG_IGNORE, .data = 0 },
        .{},
    };
    const object = dt.NewDTObjectA(null, &made_tags) orelse return null;
    var header: usize = 0;
    var pixels_at: usize = 0;
    var pitch: usize = 0;
    var orientation: usize = 1;
    const get_tags = [_]utility.TagItem{
        .{ .tag = pic.PDTA_Orientation, .data = @intFromPtr(&orientation) },
        .{ .tag = pic.PDTA_BitMapHeader, .data = @intFromPtr(&header) },
        .{ .tag = pic.PDTA_Pixels, .data = @intFromPtr(&pixels_at) },
        .{ .tag = pic.PDTA_BytesPerRow, .data = @intFromPtr(&pitch) },
        .{},
    };
    _ = dt.GetDTAttrsA(object, &get_tags);
    return made: {
        if (header == 0 or pixels_at == 0) break :made null;
        const kept: *const pic.BitMapHeader = @ptrFromInt(header);
        if (kept.width == 0 or kept.height == 0) break :made null;
        const p = _base.memoryOf(h.hb).create(Picture) orelse break :made null;
        p.* = .{
            .object = object,
            .pixels = @ptrFromInt(pixels_at),
            .pitch = @intCast(pitch),
            .width = kept.width,
            .height = kept.height,
            .orientation = if (orientation >= 1 and orientation <= 8) @intCast(orientation) else 1,
            .hit_boxes = as.hit_boxes,
            .dark = as.dark,
        };
        break :made p;
    } orelse {
        dt.DisposeDTObject(object);
        return null;
    };
}

/// A picture's alpha at (`x`, `y`) of it shown `width` by `height`, in
/// 64ths of a pixel: the pixel of its own there, as kept (since 1.61).
fn pictureAlphaAt(context: *anyopaque, handle: *anyopaque, width: i32, height: i32, x: i32, y: i32) u8 {
    _ = context;
    const picture: *const Picture = @ptrCast(@alignCast(handle));
    if (width <= 0 or height <= 0 or x < 0 or y < 0 or x >= width or y >= height) return 0;
    if (picture.width == 0 or picture.height == 0) return 0;
    const px: u32 = @intCast(@divFloor(@as(i64, x) * picture.width, width));
    const py: u32 = @intCast(@divFloor(@as(i64, y) * picture.height, height));
    const at = @as(usize, @min(py, picture.height - 1)) * picture.pitch + @as(usize, @min(px, picture.width - 1)) * 4;
    // `bgra32`: its alpha the fourth byte.
    return picture.pixels[at + 3];
}

/// A picture's pixel at (`x`, `y`) of it shown `width` by `height`, in
/// 64ths, as `pictureAlphaAt` finds it: alpha, red, green and blue, from
/// the top byte down, as kept - not premultiplied (since 1.62).
fn picturePixelAt(context: *anyopaque, handle: *anyopaque, width: i32, height: i32, x: i32, y: i32) u32 {
    _ = context;
    const picture: *const Picture = @ptrCast(@alignCast(handle));
    if (width <= 0 or height <= 0 or x < 0 or y < 0 or x >= width or y >= height) return 0;
    if (picture.width == 0 or picture.height == 0) return 0;
    const px: u32 = @intCast(@divFloor(@as(i64, x) * picture.width, width));
    const py: u32 = @intCast(@divFloor(@as(i64, y) * picture.height, height));
    const at = @as(usize, @min(py, picture.height - 1)) * picture.pitch + @as(usize, @min(px, picture.width - 1)) * 4;
    // `bgra32`.
    const b: u32 = picture.pixels[at];
    const g: u32 = picture.pixels[at + 1];
    const r: u32 = picture.pixels[at + 2];
    const a: u32 = picture.pixels[at + 3];
    return a << 24 | r << 16 | g << 8 | b;
}

fn closePicture(context: *anyopaque, handle: *anyopaque) void {
    const h: *Held = @ptrCast(@alignCast(context));
    const picture: *Picture = @ptrCast(@alignCast(handle));
    if (h.dt) |dt| dt.DisposeDTObject(picture.object);
    for (picture.turned) |kept| {
        const copy = kept orelse continue;
        _base.memoryOf(h.hb).free(u32, copy[0 .. @as(usize, picture.width) * picture.height]);
    }
    if (picture.bytes) |copy| _base.memoryOf(h.hb).free(u8, copy);
    if (picture.source) |kept| _base.memoryOf(h.hb).free(u8, kept[0 .. kept.len + 1]);
    _base.memoryOf(h.hb).destroy(Picture, picture);
}

/// 64ths of a pixel to whole pixels, the half up, as a browser snaps
/// what it draws.
pub fn pixels(v: i32) i32 {
    return @divFloor(v + seam.unit / 2, seam.unit);
}

/// 64ths of a pixel to the whole pixel past them: the end of a part of
/// the page that must be drawn again, so that all of it is.
pub fn pixelsUp(v: i32) i32 {
    return @divFloor(v + seam.unit - 1, seam.unit);
}
