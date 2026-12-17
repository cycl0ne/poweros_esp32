// SPDX-License-Identifier: MIT
//! Prefs: the system's settings in one window - the style every gadget,
//! window and menu is drawn in, the system's fonts, and intuition's own
//! settings, the colours of the screens, and the sound - changed, and
//! saved. Built against the SDK only.
//!
//!   SYS:Programs/Prefs [PAGE=<name>]
//!
//! PAGE opens it on a page, named as its tab is - PAGE=DOCK, say - which
//! is how the dock's menu opens it on the dock's page.
//!
//! Eleven pages under tabs:
//!
//! - **Style**: the looks there are to pick from - a style file each in
//!   SYS:Prefs/Presets/Styles, its first comment saying what it is - and a
//!   few gadgets drawn in the one picked. Picking one makes it the style
//!   being edited, which the other pages may then change.
//! - **Advanced**: a part and a state chosen at the top, and that part's look
//!   in that state below - its border and the way a bevel's corners meet,
//!   its colours, its border's thickness, its
//!   corners' radius, its padding, a ridge's gap, its opacity and the
//!   milliseconds a change into the state takes. A field left empty is the
//!   system's default. A value that means nothing is refused, and the line
//!   at the bottom says why. The gadgets beside are drawn in the style as
//!   it is being edited. Beside each colour a chooser picks the default,
//!   one of the screen's pens, or a colour of its own on a colour wheel;
//!   the field beside it takes the same typed - a pen's name, `#RRGGBB`,
//!   `#AARRGGBB`, or for the background two colours `#top..#bottom`.
//! - **Colours**: the system's twelve pens, which every screen without
//!   pens of its own draws in - each typed as `#RRGGBB` or picked on the
//!   colour wheel, its button showing it - and a button for the built-in
//!   ones.
//! - **Fonts**: the screens', the windows', the consoles' and the
//!   desktop icons' fonts.
//! - **Desktop**: the desktop's ground - a colour, or two shaded from top
//!   to bottom, typed or picked on the colour wheel - a picture over it
//!   and how it is placed, how large icons are shown, whether an icon
//!   that is moved snaps to the grid, whether a drawer's icons are laid
//!   out again as its window is sized, how a drawer with no view of its
//!   own is shown, whether a drawer opens in a window of its own or in
//!   its parent's, and whether a drawer's window has a ribbon.
//! - **System**: the double-click time, the height of a screen's font when
//!   it is given none, when the keyboard on the screen comes up, whether
//!   a window may be moved partly past the screen's edges, and whether the
//!   gadgets in the title bars are wide.
//! - **Region**: the country - its dates, numbers and money - the
//!   languages wanted, the preferred first, picked from those in
//!   LOCALE:Languages and English, each one on the preferred list moved
//!   up or down it or taken off - each country and language by the name
//!   its file gives it, a language no program is translated into marked
//!   as giving its dates alone -, and the time zone, by the places that
//!   keep it (`sdk.dos.timezone.places`) or as a POSIX TZ rule typed; the
//!   keymap the keyboard types by, from keymap.library's and the files
//!   of DEVS:Keymaps, kept with the country in locale.prefs; and
//!   a date, a time, a number and an amount of money as the page has them,
//!   from a locale made of its settings.
//! - **Sound**: the output preferred - played through whenever it is
//!   there, headphones that are plugged in taking the sound over - and
//!   how loud each output plays, those on the machine now and those the
//!   settings remember, which are marked as not there; and each output's
//!   equalizer - the output picked from those, a slider for each of its
//!   ten bands from -12 to +12 dB with the dB above and the frequency
//!   below, a curve picked by name (`audiocontrol.presets`), and Flat.
//!   All of it is heard at once, and Cancel puts it back. And the beep: whether the display
//!   flashes, and what is heard - nothing, a tone of a pitch, a loudness
//!   and a length, or a sound file - with a button that plays it as the
//!   page has it.
//! - **Dock**: the edge of the screen the dock lies along, the most pixels
//!   its pictures are shown at, when an entry's name is shown, whether
//!   the dock goes when the pointer leaves it, and whether the windows
//!   open are listed on it after its entries. On the 64-bit machines also
//!   whether - and to how many pixels - the entry under the
//!   pointer grows, and whether the dock starts with the desktop: it and
//!   its icon are moved into SYS:WBStartup, or out of it into
//!   SYS:Programs, which Save does and Use does not. Its entries are not
//!   here: they are changed on the dock itself.
//! - **Update**: where this machine looks for a newer system - a release
//!   package: a path, or an http address; empty, the one it was installed
//!   from - whether it looks once at every start, whether what is found
//!   is written without being asked for, and whether the files the
//!   firmware reads are written with it. What the page writes is
//!   `update.prefs`, which `C:Update AUTO` reads from the start's own
//!   shell; the page itself looks nowhere and writes nothing but that
//!   file.
//! - **Captions**: how the captions and subtitles over a page's films
//!   are shown, over what the page gives them, as Chrome's caption
//!   settings are - their text's size in percent (25 to 400, 100 the
//!   page's own), their family, their text's colour and its opacity,
//!   their edge (none, raised, depressed, uniform, a drop shadow), the
//!   colour behind their lines and the colour behind the whole of a
//!   caption, each with its opacity; each colour typed as `#RRGGBB`, or
//!   picked on the colour wheel, empty for the page's own -, and Chrome's
//!   preview: its sentence in those colours over a film's grey, in the
//!   family - a generic one as font.prefs names it, another found by
//!   diskfont.library (`FindFamily`), sans-serif, as Chrome's cues are,
//!   where none is given - with the edge's shadows as a page draws them
//!   (blurred where Chrome's are, `BlurCoverage`). What the
//!   page writes is `captions.prefs`, which html.library reads as it
//!   makes a page; MultiView's list of a film's captions opens this page
//!   (PAGE=CAPTIONS), and Use and Save tell the windows open
//!   (`IDCMP_NEWPREFS`), so a page shown in MultiView shows its captions
//!   in them at once.
//!
//! **Save** writes the files to ENV:Sys and ENVARC:Sys, **Use** to
//! ENV:Sys alone - in force until the machine starts again - and both then
//! hand them to the system as S:Startup-Sequence does at boot, running
//! C:SetPrefs and, for the time zone, C:SetClock ZONE: every window open
//! takes the
//! style, the colours and the title bars' gadgets at once; fonts are taken
//! by what opens from then on. The colours' file is written only when a colour was changed. **Cancel**
//! leaves everything as it was. The files' forms are `sdk.prefs`'s, and
//! the style file keeps its explanation and the default written out.
//!
//! The colour wheel is a window of its own, over the editor: the wheel and
//! its brightness beside it, the colour shown on a button and typed in a
//! field, and OK and Cancel. Until it is closed the editor takes no input.
//!
//! Lines of the style file that name several states at once, which the
//! page does not choose, are kept as they were read and written back.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const prefs = sdk.prefs;
const style_file = prefs.style;
const font_file = prefs.font;
const intuition_file = prefs.intuition;
const palette_file = prefs.palette;
const anvil_file = prefs.anvil;
const dock_file = prefs.dock;
const update_file = prefs.update;
const captions_file = prefs.captions;
const locale_file = prefs.locale;
const timezone = dos.timezone;
const locale = sdk.locale;
const keymap = sdk.keymap;
const KeymapBase = sdk.interface.keymap.KeymapBase;
const LocaleBase = sdk.interface.locale.LocaleBase;
const sound_file = prefs.sound;
const audio_file = prefs.audio;
const audio = sdk.devices.audio;
const audiocontrol = sdk.devices.audiocontrol;
const datatypes = sdk.datatypes;
const dtc = datatypes.datatypesclass;
const sdt = datatypes.soundclass;
const DataTypesBase = sdk.interface.datatypes.DataTypesBase;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const ColorWheelBase = sdk.interface.colorwheel.ColorWheelBase;
const Object = intuition.Object;
const TagItem = utility.TagItem;
const Printf = dos.stdio.Printf;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const icc = intuition.icclass;
const classusr = intuition.classusr;
const ct = sdk.gadgets.clicktab;
const pgc = sdk.gadgets.page;
const ch = sdk.gadgets.chooser;
const st = sdk.gadgets.string;
const ig = sdk.gadgets.integer;
const tx = sdk.gadgets.text;
const gfo = sdk.gadgets.getfont;
const cv = sdk.gadgets.canvas;
const diskfont = sdk.diskfont;
const rtg = sdk.rtg;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const gf = sdk.gadgets.getfile;
const cb = sdk.gadgets.checkbox;
const sl = sdk.gadgets.slider;
const lv = sdk.gadgets.listview;
const cw = sdk.gadgets.colorwheel;
const gs = sdk.gadgets.gradientslider;
const pg = intuition.propgclass;
const sc = intuition.screens;
const looks = intuition.style;
const Pen = graphics.Pen;

pub const COMMAND_NAME = "Prefs";
const VERSION = "1.36";
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (17.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
/// What the screen's bar says while one of its windows is active.
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;

const MSG_NOLIBRARY = "No %s\n";
const MSG_NOMEMORY = "No memory for the settings\n";
const MSG_NOWINDOW = "No window\n";
const MSG_NOTSAVED = "%s could not be written\n";
const MSG_NOTMOVED = "The dock could not be moved to %s\n";
const MSG_BADPAGE = "%s: PAGE is STYLE, ADVANCED, COLOURS, FONTS, DESKTOP, SYSTEM, REGION, SOUND, DOCK, UPDATE or CAPTIONS\n";

const template = "PAGE/K";
const arg_page = 0;

// --- the gadgets' IDs ----------------------------------------------------------------

const ID_TABS = 1;
const ID_PART = 2;
const ID_STATE = 3;
const ID_BORDER = 4;
const ID_JOINS = 5;
/// A style field's ID: this and its key's number.
const ID_FIELD = 16;
const ID_SAVE = 40;
const ID_USE = 41;
const ID_CANCEL = 42;
/// The system page's window looks.
const ID_CORNERS = 52;
const ID_SHADOW = 53;
const ID_FADE = 54;
const ID_DOUBLE = 56;
const ID_HEIGHT = 57;
const ID_KEYBOARD = 58;
const ID_PRESET = 59;
const ID_BUILTIN = 60;
const ID_OFFSCREEN = 61;
const ID_WIDE = 62;
/// A colour field's chooser's ID: this and its key's number.
const ID_PEN_CHOICE = 64;
/// A system pen's field's ID, and its button's: these and the pen.
const ID_PEN_FIELD = 96;
const ID_PEN_PICK = 112;
/// The desktop page's.
const ID_GROUND = 128;
const ID_GROUND_PICK = 129;
/// The sound page's: the preferred output, an output's volume (this and
/// its row), the beep's.
const ID_PREFER = 130;
const ID_OUT_VOLUME = 136;
const ID_BEEP_SOUND = 145;
const ID_TEST = 150;
/// A font field's ID: this and which.
const ID_FONT = 152;
/// The field of the fallback families.
const ID_FALLBACK = 158;
/// A generic family's field: this and which (`font_file.Generic`).
const ID_GENERIC = 186;
comptime {
    // Each generic family's ID below the preferred list's.
    if (ID_GENERIC + font_file.generic_names.len > ID_PICKED) @compileError("the generic families' IDs run into ID_PICKED");
}
/// The equalizer's: the output it shows, Flat, the presets, and a band's
/// slider (this and the band).
const ID_EQ_OUTPUT = 160;
const ID_EQ_FLAT = 161;
const ID_EQ_PRESET = 162;
const ID_BAND = 164;
/// The region page's.
const ID_COUNTRY = 180;
const ID_LANGUAGE = 181;
const ID_CLEAR = 182;
const ID_ZONE = 183;
const ID_ZONE_RULE = 184;
const ID_KEYMAP = 185;
/// The preferred list, and the buttons that move the language picked on
/// it up or down or take it off.
const ID_PICKED = 192;
const ID_PICKED_UP = 193;
const ID_PICKED_DOWN = 194;
const ID_PICKED_REMOVE = 195;
/// The captions page's: its size, family and edge; a colour's field, its
/// button and its opacity - this and which (`caption_colours`).
const ID_CAP_SIZE = 200;
const ID_CAP_FONT = 201;
const ID_CAP_EDGE = 202;
const ID_CAP_COLOUR = 204;
const ID_CAP_PICK = 208;
const ID_CAP_OPACITY = 212;

const band_count = audio.AUDIO_EQ_BANDS;

/// The colour wheel's window's gadgets.
const ID_WHEEL = 1;
const ID_BRIGHTNESS = 2;
const ID_HEX = 3;
const ID_OK = 4;
const ID_NOT = 5;

// --- the style's model -----------------------------------------------------------------

/// The most lines the style file may have.
const max_lines = 96;

/// The style as the file has it: its lines, which the page edits.
const Model = struct {
    lines: [max_lines]style_file.Line = undefined,
    count: usize = 0,
    /// Lines the file had that could not be read.
    skipped: u32 = 0,

    fn load(m: *Model, ub: *UtilityBase, text: []const u8) void {
        var lines = prefs.Lines{ .text = text };
        while (lines.next()) |l| {
            if (!style_file.hasWords(l.text)) continue;
            if (m.count == max_lines) break;
            if (style_file.parse(ub, l.text, &m.lines[m.count]) == null) m.count += 1 else m.skipped += 1;
        }
    }

    /// The line for one part in one state alone, if the file has one.
    fn find(m: *Model, part: []const u8, state: []const u8) ?*style_file.Line {
        for (m.lines[0..m.count]) |*line| {
            const p = line.get(.part) orelse continue;
            if (!style_file.same(p, part)) continue;
            const s = line.get(.state) orelse "NORMAL";
            if (style_file.same(s, state)) return line;
        }
        return null;
    }

    /// That line, made when there is none; null when there is no room.
    fn need(m: *Model, part: []const u8, state: []const u8) ?*style_file.Line {
        if (m.find(part, state)) |line| return line;
        if (m.count == max_lines) return null;
        const line = &m.lines[m.count];
        line.* = .{};
        _ = line.set(.part, part);
        if (!style_file.same(state, "NORMAL")) _ = line.set(.state, state);
        m.count += 1;
        return line;
    }

    /// The whole style as tags, into `tags`, shaded backgrounds' fills
    /// into `fills`: standing alone on the default, as the file does once
    /// it is the system's style - not on whatever style is in force now.
    fn toTags(m: *const Model, tags: []TagItem, fills: []graphics.FillStyle) void {
        tags[0] = .{ .tag = looks.STYLE_Alone, .data = 1 };
        var n: usize = 1;
        var f: usize = 0;
        for (m.lines[0..m.count]) |*line| {
            if (line.empty()) continue;
            n += style_file.toTags(line, tags[n .. n + style_file.tags_per_line], &fills[f]);
            if (style_file.shaded(line)) f += 1;
        }
        tags[n] = .{};
    }

    /// The file as it is written: the explanation, then a line for each
    /// part and state that says something. Its length.
    fn write(m: *const Model, into: []u8) usize {
        var n = style_file.header.len;
        @memcpy(into[0..n], style_file.header);
        for (m.lines[0..m.count]) |*line| {
            if (line.empty()) continue;
            if (n + style_file.max_line + 1 > into.len) break;
            n += style_file.write(line, into[n..]);
            into[n] = '\n';
            n += 1;
        }
        return n;
    }
};

// --- the choices' labels -------------------------------------------------------------

const part_labels = labels: {
    var made: [style_file.parts.len:null]?[*:0]const u8 = undefined;
    for (style_file.parts, 0..) |p, i| made[i] = @ptrCast(p.name.ptr);
    break :labels made;
};
const state_labels = labels: {
    var made: [style_file.states.len:null]?[*:0]const u8 = undefined;
    for (style_file.states, 0..) |s, i| made[i] = @ptrCast(s.name.ptr);
    break :labels made;
};
/// The first of each is "the default": the key left out.
const border_labels = [_:null]?[*:0]const u8{ "Default", "None", "Flat", "Raised", "Recessed", "Ridge", "Groove" };
const joins_labels = [_:null]?[*:0]const u8{ "Default", "None", "Angled" };
const keyboard_labels = [_:null]?[*:0]const u8{ "When the board has none", "Always", "Never" };
const place_labels = [_:null]?[*:0]const u8{ "Tiled", "Centred", "Scaled to cover" };
const view_labels = [_:null]?[*:0]const u8{ "Icons", "Names", "Dates", "Sizes" };
const tab_names = [_:null]?[*:0]const u8{ "Style", "Advanced", "Colours", "Fonts", "Desktop", "System", "Region", "Sound", "Dock", "Update", "Captions" };
const page_style = 0;
const page_advanced = 1;
const page_colours = 2;
const page_fonts = 3;
const page_desktop = 4;
const page_system = 5;
const page_region = 6;
const page_sound = 7;
const page_dock = 8;
const page_update = 9;
const page_captions = 10;

/// The captions' edges, as `captions_file.Edge` has them.
const caption_edge_labels = [_:null]?[*:0]const u8{ "None", "Raised", "Depressed", "Uniform", "Drop shadow" };
/// The captions' colours - their text's, their background's, their
/// window's - and each one's button where the page's own is left: as
/// Chrome shows a cue, white on black, no window.
const caption_colours = 3;
const caption_defaults = [caption_colours]Pen{ 0xFFFFFF, 0x000000, 0x000000 };
/// The colour of a film behind the preview, and the most rows its
/// sentence is shown in: 400%.
const caption_film: Pen = 0x404850;
const caption_preview_rows = 64;
/// The preview's sentence, Chrome's; and how wide the preview asks to
/// be before the window has given it its box.
const caption_sentence = "The quick brown fox jumps over the lazy dog";
const caption_preview_width = 320;
/// Chrome's edges (`captions_file.Edge`), as its cues are drawn with them
/// - each a shadow's offset, blur and black at an opacity in 255ths, the
/// first drawn over the rest, as CSS draws `text-shadow` -, and html.library's
/// sheet of the settings writes them.
const CaptionShadow = struct { dx: i32, dy: i32, blur: u32, alpha: u8 };
const caption_shadows = [_][]const CaptionShadow{
    &.{},
    &.{.{ .dx = -2, .dy = -2, .blur = 4, .alpha = 128 }},
    &.{.{ .dx = 2, .dy = 2, .blur = 4, .alpha = 128 }},
    &.{ .{ .dx = -1, .dy = 0, .blur = 0, .alpha = 255 }, .{ .dx = 0, .dy = -1, .blur = 0, .alpha = 255 }, .{ .dx = 1, .dy = 0, .blur = 0, .alpha = 255 }, .{ .dx = 0, .dy = 1, .blur = 0, .alpha = 255 } },
    &.{ .{ .dx = 0, .dy = 0, .blur = 2, .alpha = 128 }, .{ .dx = 2, .dy = 2, .blur = 2, .alpha = 255 } },
};

const edge_labels = [_:null]?[*:0]const u8{ "Bottom", "Left", "Right", "Top" };
const dock_label_labels = [_:null]?[*:0]const u8{ "Never", "Under the pointer", "Always" };
/// The dock's checkboxes for growing under the pointer and starting with
/// the desktop: on the 64-bit machines alone, whose screens are composed -
/// the ESP32s' are not, and small.
const dock_big_machine = @sizeOf(usize) == 8;
/// The dock and its icon where they start with the desktop, and where
/// they rest when they do not.
const dock_places = [2][2][*:0]const u8{
    .{ "SYS:Programs/Dock", "SYS:Programs/Dock.info" },
    .{ "SYS:WBStartup/Dock", "SYS:WBStartup/Dock.info" },
};
/// What a beep sounds like, in `sound_file.SOUND_`'s order.
const beep_sound_labels = [_:null]?[*:0]const u8{ "Nothing", "A tone", "A sound file" };

/// The most outputs the sound page shows a volume for.
const max_rows = 6;

/// The screen pens' names as the pages show them, in the pens' order.
const pen_labels = [sc.NUMDRIPENS]?[*:0]const u8{
    "Detail",    "Block",      "Text",           "Shine",      "Shadow",    "Fill",
    "Fill text", "Background", "Highlight text", "Bar detail", "Bar block", "Bar trim",
    "Dim text",
};
/// A colour field's chooser: the default, a pen, or a colour of its own.
const pen_choice_labels = labels: {
    var made: [sc.NUMDRIPENS + 2:null]?[*:0]const u8 = undefined;
    made[0] = "Default";
    for (pen_labels, 0..) |label, i| made[i + 1] = label;
    made[sc.NUMDRIPENS + 1] = "Own colour...";
    break :labels made;
};
const pen_choice_own = sc.NUMDRIPENS + 1;

/// Where the looks to pick from are.
const presets_dir = "SYS:Prefs/Presets/Styles";
const presets_suffix = ".prefs";
/// The most looks listed.
const max_presets = 32;

/// A look to pick, on the list the list view shows.
const Preset = struct {
    node: exec.Node = .{},
    name: [32:0]u8 = @splat(0),
};

/// A country or a language, on the list a list view shows: its file's
/// name, and what the list shows - the name the file gives it (`NAME`),
/// else the file's, and for a language no program is translated into,
/// that it gives its dates alone.
const ListEntry = struct {
    node: exec.Node = .{},
    name: [locale_file.name_len:0]u8 = @splat(0),
    label: [label_len:0]u8 = @splat(0),
    dates_only: bool = false,
};
/// The longest label a list shows, in bytes of UTF-8.
const label_len = 63;
/// A list's name with no file behind it, and what the list shows for it:
/// English, which every program has built in.
const Builtin = struct { name: []const u8, label: []const u8 };
const builtin_language = Builtin{ .name = "english", .label = "English" };
/// What follows the name of a language no program is translated into,
/// and what the page says when it is picked.
const dates_only_mark = ": dates only";
const dates_only_note = "Dates only: programs' texts come from the languages after it, else English";
/// The most countries and languages the region page lists: LOCALE: has
/// 47 countries, and 33 languages besides English. Should a drawer hold
/// more, the names that sort last are left out.
const max_countries = 64;
const max_languages = 64;
/// The most keymaps its chooser lists, and what stands before them: no
/// keymap named, so the one in use stays - the machine's own after a
/// start, or one `C:SetMap` set.
const max_keymaps = 32;
const keymap_none = "None kept: stays as it is";
/// The zone's chooser: the places that keep one, and a rule of one's own.
const zone_labels = labels: {
    var made: [timezone.places.len + 1:null]?[*:0]const u8 = undefined;
    for (timezone.places, 0..) |place, i| made[i] = place.name;
    made[timezone.places.len] = "Another: the rule typed";
    break :labels made;
};
const zone_own = timezone.places.len;
/// What the region page makes a locale of to show how it looks: its
/// settings, written as the file.
const sample_file = "T:Prefs-region.prefs";
/// The style's fields: a key each, its label, and its group.
const Field = struct { key: style_file.Key, label: [*:0]const u8 };
const colour_fields = [_]Field{
    .{ .key = .background, .label = "Background" },
    .{ .key = .border_colour, .label = "Border colour" },
    .{ .key = .shine, .label = "Shine" },
    .{ .key = .shadow, .label = "Shadow" },
    .{ .key = .text, .label = "Text" },
};
const shape_fields = [_]Field{
    .{ .key = .border_x, .label = "Border across" },
    .{ .key = .border_y, .label = "Border down" },
    .{ .key = .radius, .label = "Radius" },
    .{ .key = .padding_x, .label = "Padding across" },
    .{ .key = .padding_y, .label = "Padding down" },
    .{ .key = .gap, .label = "Ridge gap" },
    .{ .key = .opacity, .label = "Opacity" },
    .{ .key = .transition, .label = "Transition ms" },
};

/// Everything the window holds that the program reads or sets.
const Editor = struct {
    ib: *IntuitionBase,
    dl: *DosBase,
    ub: *UtilityBase,
    sys: *ExecBase,
    model: Model = .{},
    part: usize = 0,
    state: usize = 0,
    part_chooser: *Object = undefined,
    state_chooser: *Object = undefined,
    border: *Object = undefined,
    joins: *Object = undefined,
    fields: [style_file.key_count]?*Object = @splat(null),
    /// Beside each colour field, its chooser.
    pen_choosers: [style_file.key_count]?*Object = @splat(null),
    status: *Object = undefined,
    /// The gadgets drawn in the style being edited: four on each of the
    /// two style pages.
    preview: [8]*Object = undefined,
    /// The looks to pick from, and what the one picked is.
    presets: exec.List = .{},
    preset_nodes: [max_presets]Preset = @splat(.{}),
    preset_count: usize = 0,
    preset_list: *Object = undefined,
    about: *Object = undefined,
    about_text: [120:0]u8 = @splat(0),
    fonts: [font_file.which_names.len]*Object = undefined,
    double: *Object = undefined,
    height: *Object = undefined,
    keyboard: *Object = undefined,
    off_screen: *Object = undefined,
    wide_gadgets: *Object = undefined,
    /// A window's corners, shadow and fade, on or off; and what each is
    /// when on - intuition's own value as the page opened, or the
    /// system's where that was off.
    corners: *Object = undefined,
    shadow: *Object = undefined,
    fade: *Object = undefined,
    looks: [3]u32 = .{ 6, 12, 160 },
    /// The system's pens as the colours page has them, and whether one
    /// was changed.
    pens: [sc.NUMDRIPENS]Pen = palette_file.defaults,
    pens_changed: bool = false,
    pen_fields: [sc.NUMDRIPENS]*Object = undefined,
    /// The buttons that open the colour wheel, each in its pen's colour.
    pen_buttons: [sc.NUMDRIPENS]*Object = undefined,
    pen_looks: [sc.NUMDRIPENS][4]TagItem = undefined,
    window: ?*intuition.Window = null,
    object: *Object = undefined,
    tabs: *Object = undefined,
    /// The page shown first: PAGE's, else the first.
    page: usize = 0,
    wheel_base: *ColorWheelBase = undefined,
    /// The fonts as the file had them, and whether each was picked anew.
    font_line: font_file.Line = .{},
    font_picked: [font_file.which_names.len]bool = @splat(false),
    /// The field of the fallback families and its text, and the fonts
    /// page's line for what is wrong with a list typed.
    fallback_field: *Object = undefined,
    fallback_text: [font_file.fallback_len:0]u8 = @splat(0),
    /// The generic families' fields and their text.
    generic_fields: [font_file.generic_names.len]*Object = undefined,
    generic_text: [font_file.generic_names.len][font_file.value_len:0]u8 = @splat(@splat(0)),
    fonts_status: *Object = undefined,
    fonts_status_text: [80:0]u8 = @splat(0),
    /// The desktop's settings as the file had them, the ground as the
    /// page has it, and the page's gadgets.
    desktop: anvil_file.Settings = .{},
    ground_field: *Object = undefined,
    ground_button: *Object = undefined,
    ground_looks: [4]TagItem = undefined,
    picture: *Object = undefined,
    place: *Object = undefined,
    icon_size: *Object = undefined,
    snap: *Object = undefined,
    new_window: *Object = undefined,
    ribbon: *Object = undefined,
    arrange: *Object = undefined,
    view: *Object = undefined,
    /// The sound page: audio.device, when the machine has one; the
    /// outputs as the page has them, and as they were when it opened, for
    /// Cancel; a row each for up to `max_rows` of them - those on the
    /// machine first - with its label and its slider.
    control: ?audiocontrol.Control = null,
    audio: audio_file.Settings = .{},
    audio_before: audio_file.Settings = .{},
    rows: [max_rows]usize = undefined,
    row_count: usize = 0,
    row_labels: [max_rows][audio.AUDIO_NAME_LEN + 16:0]u8 = @splat(@splat(0)),
    volume_sliders: [max_rows]*Object = undefined,
    /// The preferred output's chooser: "the first there is", then the
    /// rows' outputs.
    prefer: *Object = undefined,
    prefer_labels: [max_rows + 1:null]?[*:0]const u8 = @splat(null),
    /// The equalizer: the row whose output it shows - the one played
    /// through, at first - its chooser and labels, a slider and a value
    /// for each band, the values' text, the presets' chooser and the one
    /// it shows, and Flat.
    eq_row: usize = 0,
    eq_output: *Object = undefined,
    eq_labels: [max_rows:null]?[*:0]const u8 = @splat(null),
    band_sliders: [band_count]*Object = undefined,
    band_values: [band_count]*Object = undefined,
    value_texts: [band_count][4:0]u8 = @splat(@splat(0)),
    eq_preset: *Object = undefined,
    preset_shown: usize = 0,
    eq_flat: *Object = undefined,
    /// The beep as the file had it, and the page's gadgets for it.
    beep: sound_file.Settings = .{},
    flash: *Object = undefined,
    beep_sound: *Object = undefined,
    beep_volume: *Object = undefined,
    tone: *Object = undefined,
    duration: *Object = undefined,
    sample: *Object = undefined,
    sound_status: *Object = undefined,
    sound_status_text: [80:0]u8 = @splat(0),
    /// The dock's settings as the file had them - KEEPCLEAR, which the
    /// page does not show, kept as it was - and the page's gadgets: the
    /// magnified size's beside the checkbox that turns it on.
    dock: dock_file.Settings = .{},
    dock_edge: *Object = undefined,
    dock_size: *Object = undefined,
    dock_labels: *Object = undefined,
    dock_hide: *Object = undefined,
    dock_windows: *Object = undefined,
    dock_magnify: ?*Object = null,
    dock_grow: ?*Object = null,
    /// Whether the dock is in SYS:WBStartup, as the page opened or Save
    /// last moved it, and its checkbox, where there is one.
    dock_starts: bool = false,
    dock_start: ?*Object = null,
    dock_status: *Object = undefined,
    dock_status_text: [80:0]u8 = @splat(0),
    /// The update page: where the machine looks for a newer system and
    /// what it does about one, as `update.prefs` had them and as the
    /// page has them.
    update: update_file.Settings = .{},
    update_source: *Object = undefined,
    update_source_text: [update_file.source_len + 1:0]u8 = @splat(0),
    update_at_start: *Object = undefined,
    update_apply: *Object = undefined,
    update_boot: *Object = undefined,
    /// The captions page: how captions are shown, as `captions.prefs` had
    /// it and as the page has it - its colours as their fields last took
    /// them, the rest in its gadgets -, and its preview.
    captions: captions_file.Settings = .{},
    cap_size: *Object = undefined,
    cap_font: *Object = undefined,
    cap_font_text: [captions_file.font_len + 1:0]u8 = @splat(0),
    cap_fields: [caption_colours]*Object = undefined,
    cap_buttons: [caption_colours]*Object = undefined,
    cap_looks: [caption_colours][4]TagItem = undefined,
    cap_opacity: [caption_colours]*Object = undefined,
    cap_edge: *Object = undefined,
    /// The preview, a canvas drawn with graphics.library; the font its
    /// sentence was last drawn in - diskfont.library's, where there is
    /// one -, and the family and the rows it was opened for.
    cap_preview: *Object = undefined,
    gb: ?*GraphicsBase = null,
    df: ?*DiskfontBase = null,
    cap_font_open: ?*graphics.TextFont = null,
    cap_font_asked: [captions_file.font_len + 1]u8 = @splat(0),
    cap_font_rows: u32 = 0,
    /// The region page: the country and the languages as ENV: had them
    /// and as the page has them, the countries and the languages to pick
    /// from, those picked as their list shows them, the zone's rule, a
    /// date, a time, a number and money as they look, and locale.library,
    /// when there is one, to make them.
    region: locale_file.Settings = .{},
    /// The keymaps to choose from, by name: keymap.library's, then the
    /// files of DEVS:Keymaps nobody has loaded. `keymap_labels[0]` is
    /// for none named.
    keymap_names: [max_keymaps][locale_file.name_len:0]u8 = @splat(@splat(0)),
    keymap_labels: [max_keymaps + 1:null]?[*:0]const u8 = @splat(null),
    keymap_count: usize = 0,
    keymap_chooser: *Object = undefined,
    countries: exec.List = .{},
    country_nodes: [max_countries]ListEntry = @splat(.{}),
    country_count: usize = 0,
    languages: exec.List = .{},
    language_nodes: [max_languages]ListEntry = @splat(.{}),
    language_count: usize = 0,
    picked: exec.List = .{},
    picked_nodes: [locale_file.max_languages]ListEntry = @splat(.{}),
    /// The line picked on the preferred list, which Up, Down and Remove
    /// act on; none after Clear or Remove.
    picked_line: ?usize = null,
    country_list: *Object = undefined,
    language_list: *Object = undefined,
    picked_list: *Object = undefined,
    picked_up: *Object = undefined,
    picked_down: *Object = undefined,
    picked_remove: *Object = undefined,
    clear_languages: *Object = undefined,
    zone_rule: [96:0]u8 = @splat(0),
    zone_chooser: *Object = undefined,
    zone_field: *Object = undefined,
    samples: [4]*Object = undefined,
    sample_texts: [4][80:0]u8 = @splat(@splat(0)),
    region_status: *Object = undefined,
    region_status_text: [80:0]u8 = @splat(0),
    locale_base: ?*LocaleBase = null,
    /// The pages, to turn to the one a problem is on.
    book: *Object = undefined,
    /// What Test plays: a tone on a request of its own, sent, and its
    /// samples; or a sound file's object. datatypes.library once a file
    /// was played.
    test_io: ?*audio.IOAudio = null,
    test_sent: bool = false,
    test_samples: ?*anyopaque = null,
    test_object: ?*Object = null,
    dt_lib: ?*exec.Library = null,
    /// The tags the preview is drawn with, and the fills they point to.
    tags: [max_lines * style_file.tags_per_line + 2]TagItem = undefined,
    fills: [max_lines]graphics.FillStyle = undefined,
    status_text: [80:0]u8 = @splat(0),

    /// The looks in the directory, sorted by name, onto `presets`.
    fn readPresets(e: *Editor) void {
        e.presets.init(.unknown);
        const dl = e.dl;
        const lock = dl.Lock(presets_dir, dos.SHARED_LOCK) orelse return;
        defer dl.UnLock(lock);
        var fib: dos.FileInfoBlock = .{};
        if (!dl.Examine(lock, &fib)) return;
        while (dl.ExNext(lock, &fib)) {
            if (dos.isDirectory(fib.dir_entry_type) or e.preset_count == max_presets) continue;
            var len: usize = 0;
            while (fib.file_name[len] != 0) len += 1;
            if (len <= presets_suffix.len) continue;
            const stem = len - presets_suffix.len;
            if (!style_file.same(fib.file_name[stem..len], ".PREFS")) continue;
            const preset = &e.preset_nodes[e.preset_count];
            const n = @min(stem, preset.name.len);
            @memcpy(preset.name[0..n], fib.file_name[0..n]);
            preset.name[n] = 0;
            e.preset_count += 1;
        }
        // In order of their names.
        const all = e.preset_nodes[0..e.preset_count];
        var i: usize = 1;
        while (i < all.len) : (i += 1) {
            var j = i;
            while (j > 0 and sortsBefore(&all[j].name, &all[j - 1].name)) : (j -= 1) {
                const swap = all[j];
                all[j] = all[j - 1];
                all[j - 1] = swap;
            }
        }
        for (all) |*preset| {
            preset.node.name = @ptrCast(&preset.name);
            e.sys.AddTail(&e.presets, &preset.node);
        }
    }

    /// The look `index` made the style being edited, and said what it is.
    fn pickPreset(e: *Editor, index: usize) void {
        if (index >= e.preset_count) return;
        var path: [96:0]u8 = @splat(0);
        var n: usize = 0;
        for ([_][]const u8{ presets_dir, "/", std_span(&e.preset_nodes[index].name), presets_suffix }) |piece| {
            @memcpy(path[n..][0..piece.len], piece);
            n += piece.len;
        }
        const text = prefs.loadWhole(e.sys, e.dl, &path) orelse {
            e.say("The look could not be read");
            return;
        };
        defer e.sys.FreeVec(text.ptr);
        e.model = .{};
        e.model.load(e.ub, text);
        // What it is: its first comment.
        var said: []const u8 = "";
        var lines = prefs.Lines{ .text = text };
        while (lines.next()) |l| {
            if (l.text.len > 2 and l.text[0] == '#') {
                said = l.text[2..];
                break;
            }
        }
        const k = @min(said.len, e.about_text.len);
        @memcpy(e.about_text[0..k], said[0..k]);
        e.about_text[k] = 0;
        e.set(page_style, e.about, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.about_text) }, .{} });
        e.showLine();
        e.showPreview();
    }

    /// A gadget on page `page` set: drawn at once when that page is the
    /// one shown, kept to be drawn when it is shown otherwise - a gadget
    /// of a page out of sight would draw over the page in sight.
    fn set(e: *Editor, page: usize, o: *Object, tags: []const TagItem) void {
        const w = e.window orelse {
            _ = e.ib.SetAttrsTagList(o, tags.ptr);
            return;
        };
        var shown: usize = 0;
        _ = e.ib.GetAttr(ct.CLICKTAB_Current, e.tabs, &shown);
        if (shown == page) {
            _ = e.ib.SetGadgetAttrsTagList(o, w, tags.ptr);
        } else _ = e.ib.SetAttrsTagList(o, tags.ptr);
    }

    fn say(e: *Editor, text: []const u8) void {
        const n = @min(text.len, e.status_text.len);
        @memcpy(e.status_text[0..n], text[0..n]);
        e.status_text[n] = 0;
        e.set(page_advanced, e.status, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.status_text) }, .{} });
    }

    fn partName(e: *const Editor) []const u8 {
        return style_file.parts[e.part].name;
    }

    fn stateName(e: *const Editor) []const u8 {
        return style_file.states[e.state].name;
    }

    /// The page's fields filled from the chosen part's line in the chosen
    /// state.
    fn showLine(e: *Editor) void {
        const line = e.model.find(e.partName(), e.stateName());
        for (e.fields, 0..) |field, k| {
            const o = field orelse continue;
            var text: [style_file.value_len + 1:0]u8 = @splat(0);
            const value = if (line) |l| l.get(@enumFromInt(k)) else null;
            if (value) |v| @memcpy(text[0..v.len], v);
            e.set(page_advanced, o, &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(&text) }, .{} });
            e.showChoice(@enumFromInt(k), value);
        }
        const border = if (line) |l| l.get(.border) else null;
        const joins = if (line) |l| l.get(.joins) else null;
        e.set(page_advanced, e.border, &.{ .{ .tag = ch.CHOOSER_Active, .data = choiceOf(&style_file.borders, border) }, .{} });
        e.set(page_advanced, e.joins, &.{ .{ .tag = ch.CHOOSER_Active, .data = choiceOf(&style_file.joins, joins) }, .{} });
    }

    /// The preview drawn in the style as it is now.
    fn showPreview(e: *Editor) void {
        e.model.toTags(&e.tags, &e.fills);
        // The first four are on the advanced page, the rest on the style
        // page.
        for (e.preview, 0..) |o, i| e.set(if (i < 4) page_advanced else page_style, o, &.{ .{ .tag = gc.GA_Style, .data = @intFromPtr(&e.tags) }, .{} });
    }

    /// A field's new text taken, or refused with the reason.
    fn takeField(e: *Editor, key: style_file.Key) void {
        const o = e.fields[@intFromEnum(key)] orelse return;
        const text = e.fieldText(o);
        if (text.len > 0) {
            if (style_file.check(key, text)) |wrong| {
                var said: [80]u8 = undefined;
                const n = joinSaid(&said, style_file.key_names[@intFromEnum(key)], std_span(wrong));
                e.say(said[0..n]);
                e.showLine();
                return;
            }
        }
        const line = e.model.need(e.partName(), e.stateName()) orelse {
            e.say("No room for another line");
            return;
        };
        if (!line.set(key, text)) {
            e.say("Too long");
            e.showLine();
            return;
        }
        e.say("");
        e.showChoice(key, text);
        e.showPreview();
    }

    /// What a string gadget holds, without the blanks round it.
    fn fieldText(e: *Editor, o: *Object) []const u8 {
        var got: usize = 0;
        _ = e.ib.GetAttr(gc.STRINGA_TextVal, o, &got);
        const given: [*:0]const u8 = if (got != 0) @ptrFromInt(got) else "";
        var len: usize = 0;
        while (given[len] != 0) len += 1;
        var from: usize = 0;
        while (from < len and given[from] == ' ') from += 1;
        var to = len;
        while (to > from and given[to - 1] == ' ') to -= 1;
        return given[from..to];
    }

    /// A colour field's chooser set to what the field says.
    fn showChoice(e: *Editor, key: style_file.Key, value: ?[]const u8) void {
        const o = e.pen_choosers[@intFromEnum(key)] orelse return;
        const text = value orelse "";
        const choice: usize = if (text.len == 0)
            0
        else if (style_file.lookUp(&style_file.pens, text)) |pen| pen + 1 else pen_choice_own;
        e.set(page_advanced, o, &.{ .{ .tag = ch.CHOOSER_Active, .data = choice }, .{} });
    }

    /// A colour field's chooser's choice taken: the field emptied, a pen's
    /// name put in it, or a colour picked on the wheel.
    fn takePenChoice(e: *Editor, key: style_file.Key, choice: usize) void {
        const o = e.fields[@intFromEnum(key)] orelse return;
        var text: [style_file.value_len + 1:0]u8 = @splat(0);
        if (choice >= 1 and choice <= sc.NUMDRIPENS) {
            const name = style_file.pens[choice - 1].name;
            @memcpy(text[0..name.len], name);
        } else if (choice == pen_choice_own) {
            const picked = e.pickColour(e.colourOf(e.fieldText(o))) orelse {
                e.showLine();
                return;
            };
            _ = colourText(&text, picked);
        }
        e.set(page_advanced, o, &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(&text) }, .{} });
        e.takeField(key);
    }

    /// The colour a field's text is, as near as one colour says it: a
    /// pen's own, a blend of the pens as the page has them, the first of
    /// two, or the background's when it is none.
    fn colourOf(e: *const Editor, text: []const u8) Pen {
        if (style_file.lookUp(&style_file.pens, text)) |pen| return e.penColour(pen);
        if (style_file.blendOf(text)) |blended| {
            var shown: [sc.NUMDRIPENS]Pen = undefined;
            for (&shown, 0..) |*colour, pen| colour.* = e.penColour(pen);
            return looks.blendColour(blended, &shown, sc.NUMDRIPENS);
        }
        const first = if (text.len >= 7) text[0..7] else text;
        return style_file.rgb(text) orelse style_file.rgb(first) orelse e.pens[sc.BACKGROUNDPEN];
    }

    /// A system pen shown: its field, and its button in its colour.
    fn showPen(e: *Editor, pen: usize) void {
        var text: [8:0]u8 = @splat(0);
        _ = e.penText(pen, &text);
        e.set(page_colours, e.pen_fields[pen], &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(&text) }, .{} });
        e.pen_looks[pen] = buttonLooks(e.penColour(pen));
        e.set(page_colours, e.pen_buttons[pen], &.{ .{ .tag = gc.GA_Style, .data = @intFromPtr(&e.pen_looks[pen]) }, .{} });
    }

    /// A system pen's colour as a screen shows it: the dim text, while it
    /// is mixed, mixed from the text and the ground on the page.
    fn penColour(e: *const Editor, pen: usize) Pen {
        if (e.pens[pen] == 0) return sc.dimText(e.pens[sc.TEXTPEN], e.pens[sc.BACKGROUNDPEN]);
        return e.pens[pen];
    }

    /// A system pen's field text: `#RRGGBB`, or nothing for the dim text
    /// while it is mixed.
    fn penText(e: *const Editor, pen: usize, into: []u8) usize {
        if (e.pens[pen] == 0) return 0;
        return colourText(into, e.pens[pen]);
    }

    /// A system pen's field taken; what is not `#RRGGBB` is put back. The
    /// dim text's field emptied mixes it again.
    fn takePen(e: *Editor, pen: usize) void {
        const text = e.fieldText(e.pen_fields[pen]);
        if (text.len == 7) if (style_file.rgb(text)) |colour| {
            e.pens[pen] = colour;
            e.pens_changed = true;
        };
        if (text.len == 0 and pen == sc.DIMTEXTPEN and e.pens[pen] != 0) {
            e.pens[pen] = 0;
            e.pens_changed = true;
        }
        e.showPen(pen);
    }

    /// A system pen picked on the wheel.
    fn pickPen(e: *Editor, pen: usize) void {
        const picked = e.pickColour(e.penColour(pen)) orelse return;
        e.pens[pen] = picked;
        e.pens_changed = true;
        e.showPen(pen);
    }

    /// The built-in pens back on the colours page.
    fn builtInPens(e: *Editor) void {
        e.pens = palette_file.defaults;
        e.pens_changed = true;
        for (0..sc.NUMDRIPENS) |pen| e.showPen(pen);
    }

    /// A colour picked on the colour wheel, in a window of its own over
    /// the editor, starting at `start`: null when it was called off.
    fn pickColour(e: *Editor, start: Pen) ?Pen {
        const ib = e.ib;
        const main = e.window orelse return null;
        var picker = Picker{ .colour = start | 0xFF00_0000, .wheel_base = e.wheel_base };
        const layout = picker.build(ib) orelse return null;
        const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
            pair(wn.WA_Title, @intFromPtr("A colour")),
            pair(wn.WA_ScreenTitle, @intFromPtr(SCREEN_TITLE)),
            pair(wn.WA_CloseGadget, 1),
            pair(wn.WA_DragBar, 1),
            pair(wn.WA_DepthGadget, 1),
            pair(wn.WA_Activate, 1),
            pair(wn.WA_Position, wn.WPOS_CENTERMOUSE),
            pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
            .{},
        }) orelse {
            ib.DisposeObject(layout);
            return null;
        };
        defer ib.DisposeObject(object);
        var open = wc.WmOpen{};
        if (ib.SendMessage(object, @ptrCast(&open)) == 0) return null;
        var window_ptr: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_Window, object, &window_ptr);
        const window: *intuition.Window = @ptrFromInt(window_ptr);
        picker.window = window;
        ib.SetWindowPointerA(main, &[_]TagItem{ pair(wn.WA_BusyPointer, 1), .{} });
        defer {
            ib.SetWindowPointerA(main, null);
            e.drain();
        }

        var code: u32 = 0;
        var handle = wc.WmHandleInput{ .code = &code };
        while (true) {
            const got = ib.WaitIMsg(window, exec.SIGBREAKF_CTRL_C);
            if (got & exec.SIGBREAKF_CTRL_C != 0) return null;
            while (true) {
                const word = ib.SendMessage(object, @ptrCast(&handle));
                if (word == wc.WMHI_LASTMSG) break;
                switch (word & wc.WMHI_CLASSMASK) {
                    wc.WMHI_CLOSEWINDOW => return null,
                    wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                        ID_OK => return picker.colour,
                        ID_NOT => return null,
                        ID_WHEEL, ID_BRIGHTNESS => picker.fromWheel(ib),
                        ID_HEX => picker.fromField(ib),
                        else => {},
                    },
                    else => {},
                }
            }
        }
    }

    /// What reached the editor's window while the wheel was up, let go.
    fn drain(e: *Editor) void {
        var code: u32 = 0;
        var handle = wc.WmHandleInput{ .code = &code };
        while (e.ib.SendMessage(e.object, @ptrCast(&handle)) != wc.WMHI_LASTMSG) {}
    }

    /// A chooser's choice taken: the default takes the key out.
    fn takeChoice(e: *Editor, key: style_file.Key, table: []const style_file.Name, choice: usize) void {
        const line = e.model.need(e.partName(), e.stateName()) orelse return;
        _ = line.set(key, if (choice == 0) "" else table[choice - 1].name);
        e.showPreview();
    }

    /// A font as the page shows it: as the file has it or, left out, the
    /// one that stands in for it, so that a font not picked is not
    /// written as anything.
    fn fontShown(e: *const Editor, which: font_file.Which) ?[]const u8 {
        if (e.font_line.get(which)) |text| return text;
        return e.font_line.get(font_file.standIn(which) orelse return null);
    }

    /// The fonts' line as it is to be written: each font as the file had
    /// it unless another was picked.
    fn fontLine(e: *Editor) font_file.Line {
        var line = e.font_line;
        for (e.fonts, 0..) |o, i| {
            if (!e.font_picked[i]) continue;
            var name: usize = 0;
            var size: usize = 0;
            _ = e.ib.GetAttr(gfo.GETFONT_Name, o, &name);
            _ = e.ib.GetAttr(gfo.GETFONT_Size, o, &size);
            if (name == 0 or size == 0) continue;
            var text: [font_file.value_len]u8 = undefined;
            const n = fontText(&text, @ptrFromInt(name), @intCast(size));
            _ = line.set(@enumFromInt(i), text[0..n]);
        }
        return line;
    }

    fn sayFonts(e: *Editor, text: []const u8) void {
        const n = @min(text.len, e.fonts_status_text.len);
        @memcpy(e.fonts_status_text[0..n], text[0..n]);
        e.fonts_status_text[n] = 0;
        e.set(page_fonts, e.fonts_status, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.fonts_status_text) }, .{} });
    }

    /// The field's text made the fallback families of the fonts' line.
    fn fallbackText(e: *Editor) void {
        e.fallback_text = @splat(0);
        if (e.font_line.fallbacks()) |families| @memcpy(e.fallback_text[0..families.len], families);
    }

    /// The fallback families typed taken into the fonts' line, and shown
    /// as the line writes them: false, with the text left as it was typed
    /// and the page's line saying why, for a list that is none.
    fn takeFallbacks(e: *Editor) bool {
        var got: usize = 0;
        _ = e.ib.GetAttr(gc.STRINGA_TextVal, e.fallback_field, &got);
        const typed = if (got != 0) trimmed(std_span(@ptrFromInt(got))) else "";
        if (e.font_line.setFallbacks(typed)) |why| {
            e.sayFonts(std_span(why));
            return false;
        }
        e.fallbackText();
        e.set(page_fonts, e.fallback_field, &.{ pair(gc.STRINGA_TextVal, @intFromPtr(&e.fallback_text)), .{} });
        e.sayFonts("");
        return true;
    }

    /// The fields' text made the generic families of the fonts' line.
    fn genericText(e: *Editor) void {
        for (&e.generic_text, 0..) |*text, which| {
            text.* = @splat(0);
            if (e.font_line.generic(@enumFromInt(which))) |family| @memcpy(text[0..family.len], family);
        }
    }

    /// A generic family typed taken into the fonts' line: false, with
    /// the text left as it was typed and the page's line saying why, for
    /// one that is no family's name.
    fn takeGeneric(e: *Editor, which: font_file.Generic) bool {
        const index = @intFromEnum(which);
        var got: usize = 0;
        _ = e.ib.GetAttr(gc.STRINGA_TextVal, e.generic_fields[index], &got);
        const typed = if (got != 0) trimmed(std_span(@ptrFromInt(got))) else "";
        if (e.font_line.setGeneric(which, typed)) |why| {
            e.sayFonts(std_span(why));
            return false;
        }
        e.genericText();
        e.set(page_fonts, e.generic_fields[index], &.{ pair(gc.STRINGA_TextVal, @intFromPtr(&e.generic_text[index])), .{} });
        e.sayFonts("");
        return true;
    }

    /// Every generic family's field taken: false at the first that is
    /// not.
    fn takeGenerics(e: *Editor) bool {
        for (0..font_file.generic_names.len) |which| {
            if (!e.takeGeneric(@enumFromInt(which))) return false;
        }
        return true;
    }

    /// intuition's settings as the page has them.
    fn systemPrefs(e: *Editor) intuition_file.Settings {
        var p: intuition_file.Settings = .{};
        var value: usize = 0;
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.double, &value);
        p.double_click = @intCast(@max(@as(isize, @bitCast(value)), 1));
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.height, &value);
        p.screen_font = @intCast(@max(@as(isize, @bitCast(value)), 1));
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.keyboard, &value);
        p.keyboard = @intCast(@min(value, 2));
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.off_screen, &value);
        p.off_screen = @intFromBool(value != 0);
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.wide_gadgets, &value);
        p.wide_gadgets = @intFromBool(value != 0);
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.corners, &value);
        p.corners = if (value != 0) e.looks[0] else 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.shadow, &value);
        p.shadow = if (value != 0) e.looks[1] else 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.fade, &value);
        p.fade = if (value != 0) e.looks[2] else 0;
        return p;
    }

    /// The colour the ground's button shows: its top, or the screen's
    /// background when the ground is left to it.
    fn groundColour(e: *const Editor) Pen {
        return if (e.desktop.ground_given) e.desktop.top else e.pens[sc.BACKGROUNDPEN];
    }

    /// The ground as typed: `#RRGGBB`, `#top..#bottom`, or nothing for
    /// the screen's background. Its length.
    fn groundText(e: *const Editor, into: []u8) usize {
        if (!e.desktop.ground_given) return 0;
        var n = colourText(into, e.desktop.top);
        if (e.desktop.top != e.desktop.bottom) {
            @memcpy(into[n..][0..2], "..");
            n += 2;
            n += colourText(into[n..], e.desktop.bottom);
        }
        return n;
    }

    /// The ground shown: its field, and its button in its colour.
    fn showGround(e: *Editor) void {
        var text: [20:0]u8 = @splat(0);
        _ = e.groundText(&text);
        e.set(page_desktop, e.ground_field, &.{ .{ .tag = gc.STRINGA_TextVal, .data = @intFromPtr(&text) }, .{} });
        e.ground_looks = buttonLooks(e.groundColour());
        e.set(page_desktop, e.ground_button, &.{ .{ .tag = gc.GA_Style, .data = @intFromPtr(&e.ground_looks) }, .{} });
    }

    /// The ground's field taken: empty is the screen's background; what
    /// is neither a colour nor two is put back.
    fn takeGround(e: *Editor) void {
        const text = e.fieldText(e.ground_field);
        if (text.len == 0) {
            e.desktop.ground_given = false;
        } else if (anvil_file.groundOf(text)) |colours| {
            e.desktop.top = colours[0];
            e.desktop.bottom = colours[1];
            e.desktop.ground_given = true;
        }
        e.showGround();
    }

    /// The ground picked on the wheel: one colour.
    fn pickGround(e: *Editor) void {
        const picked = e.pickColour(e.groundColour()) orelse return;
        e.desktop.top = picked;
        e.desktop.bottom = picked;
        e.desktop.ground_given = true;
        e.showGround();
    }

    /// The desktop's settings as the page has them.
    fn desktopPrefs(e: *Editor) anvil_file.Settings {
        var p = e.desktop;
        var value: usize = 0;
        _ = e.ib.GetAttr(gf.GETFILE_FullFile, e.picture, &value);
        const name: []const u8 = if (value != 0) std_span(@ptrFromInt(value)) else "";
        if (!p.setPicture(name)) p.picture = e.desktop.picture;
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.place, &value);
        p.place = @enumFromInt(@min(value, anvil_file.place_names.len - 1));
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.icon_size, &value);
        p.icon_size = @intCast(@min(@max(@as(isize, @bitCast(value)), anvil_file.icon_size_min), anvil_file.icon_size_max));
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.snap, &value);
        p.snap = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.new_window, &value);
        p.new_window = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.ribbon, &value);
        p.ribbon = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.arrange, &value);
        p.arrange = value != 0;
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.view, &value);
        p.view = @enumFromInt(@min(value, anvil_file.view_names.len - 1));
        return p;
    }

    // --- the sound page ---------------------------------------------------

    /// The outputs: the settings file's, then audio.device's over them -
    /// what plays now; the rows, those on the machine first.
    fn readAudio(e: *Editor) void {
        if (prefs.loadWhole(e.sys, e.dl, audio_file.ENV_FILE)) |read| {
            defer e.sys.FreeVec(read.ptr);
            _ = e.audio.load(e.ub, read);
        }
        const control = if (e.control) |*opened| opened else return;
        audio_file.gather(control, &e.audio);
        e.audio_before = e.audio;
        var outputs: audiocontrol.Outputs = .{};
        outputs.read(control);
        for (outputs.infos[0..outputs.count]) |*info| e.addRow(info.id, true);
        for (e.audio.outputs[0..e.audio.count]) |*output| {
            if (outputs.indexOf(output.id) == null) e.addRow(output.id, false);
        }
        e.prefer_labels[0] = "The first there is";
        for (0..e.row_count) |row_at| e.prefer_labels[row_at + 1] = &e.row_labels[row_at];
        for (0..e.row_count) |row_at| e.eq_labels[row_at] = &e.row_labels[row_at];
        if (outputs.currentIndex()) |at| {
            for (e.rows[0..e.row_count], 0..) |place, row_at| {
                if (e.audio.outputs[place].id == outputs.infos[at].id) e.eq_row = row_at;
            }
        }
    }

    /// A row for the output of that number: its name, or its number, and
    /// whether it is there.
    fn addRow(e: *Editor, id: u32, here: bool) void {
        if (e.row_count == max_rows) return;
        const output = e.audio.find(id) orelse return;
        var at: usize = 0;
        for (e.audio.outputs[0..e.audio.count], 0..) |*each, place| {
            if (each.id == id) at = place;
        }
        const label = &e.row_labels[e.row_count];
        var n: usize = 0;
        const name = output.nameText();
        if (name.len != 0) {
            @memcpy(label[0..name.len], name);
            n = name.len;
        } else {
            audio_file.hexText(label[0..8], id);
            n = 8;
        }
        if (!here) {
            const gone = " (not here)";
            @memcpy(label[n..][0..gone.len], gone);
            n += gone.len;
        }
        label[n] = 0;
        e.rows[e.row_count] = at;
        e.row_count += 1;
    }

    /// The preferred output as the chooser's place: 0 for none.
    fn preferChoice(e: *Editor) usize {
        const preferred = e.audio.preferred() orelse return 0;
        for (e.rows[0..e.row_count], 0..) |at, row_at| {
            if (e.audio.outputs[at].id == preferred.id) return row_at + 1;
        }
        return 0;
    }

    /// The chooser's choice made the preferred output, heard at once.
    fn takePrefer(e: *Editor, choice: usize) void {
        const id: u32 = if (choice >= 1 and choice <= e.row_count) e.audio.outputs[e.rows[choice - 1]].id else 0;
        e.audio.prefer(id);
        if (e.control) |*control| _ = control.prefer(id);
    }

    /// A row's slider at `level`: its output's volume, heard at once.
    fn takeVolume(e: *Editor, row_at: usize, level: usize) void {
        if (row_at >= e.row_count) return;
        const output = &e.audio.outputs[e.rows[row_at]];
        output.volume = @intCast(@min(level, 100));
        if (e.control) |*control| control.setVolume(output.id, output.volume);
    }

    /// The output the equalizer shows.
    fn eqOutput(e: *Editor) *audio_file.Output {
        return &e.audio.outputs[e.rows[e.eq_row]];
    }

    /// The equalizer's chooser at `choice`: that row's output's bands
    /// shown.
    fn takeEqRow(e: *Editor, choice: usize) void {
        if (choice >= e.row_count) return;
        e.eq_row = choice;
        e.showBands();
    }

    /// Every band's slider and value as the output shown has them, and
    /// the preset they are.
    fn showBands(e: *Editor) void {
        const bands = &e.eqOutput().bands;
        for (0..band_count) |band| {
            e.set(page_sound, e.band_sliders[band], &.{ pair(sl.SLIDER_Level, @bitCast(@as(isize, bands[band]))), .{} });
            e.showValue(band);
        }
        e.showPreset();
    }

    /// The preset the bands shown are, or Custom, on its chooser.
    fn showPreset(e: *Editor) void {
        const shown = audiocontrol.presetOf(&e.eqOutput().bands);
        if (shown == e.preset_shown) return;
        e.preset_shown = shown;
        e.set(page_sound, e.eq_preset, &.{ pair(ch.CHOOSER_Active, shown), .{} });
    }

    /// A preset picked: its bands on the output shown, heard at once.
    /// Custom changes nothing and goes back to what the bands are.
    fn takePreset(e: *Editor, choice: usize) void {
        e.preset_shown = choice;
        if (choice < audiocontrol.presets.len) {
            const output = e.eqOutput();
            output.bands = audiocontrol.presets[choice].bands;
            if (e.control) |*control| _ = control.setEqualizer(output.id, &output.bands);
        }
        e.showBands();
    }

    /// A band's dB, above its slider.
    fn showValue(e: *Editor, band: usize) void {
        dbText(&e.value_texts[band], e.eqOutput().bands[band]);
        e.set(page_sound, e.band_values[band], &.{ pair(tx.TEXT_Text, @intFromPtr(&e.value_texts[band])), .{} });
    }

    /// A band's slider as it stands now: the output shown heard with it at
    /// once.
    fn readBand(e: *Editor, band: usize) void {
        var level: usize = 0;
        _ = e.ib.GetAttr(sl.SLIDER_Level, e.band_sliders[band], &level);
        const wide: isize = @bitCast(level);
        const db: i8 = @intCast(@max(@min(wide, audio.AUDIO_EQ_RANGE), -audio.AUDIO_EQ_RANGE));
        const output = e.eqOutput();
        if (output.bands[band] == db) return;
        output.bands[band] = db;
        if (e.control) |*control| _ = control.setEqualizer(output.id, &output.bands);
        e.showValue(band);
        e.showPreset();
    }

    /// Flat: every band of the output shown at 0.
    fn flattenBands(e: *Editor) void {
        const output = e.eqOutput();
        output.bands = @splat(0);
        if (e.control) |*control| _ = control.setEqualizer(output.id, &output.bands);
        e.showBands();
    }

    /// The volumes, the equalizers and the preferred output as they were
    /// when the window opened.
    fn restoreAudio(e: *Editor) void {
        if (e.control) |*control| audio_file.apply(control, &e.audio_before);
    }

    fn saySound(e: *Editor, text: []const u8) void {
        const n = @min(text.len, e.sound_status_text.len);
        @memcpy(e.sound_status_text[0..n], text[0..n]);
        e.sound_status_text[n] = 0;
        e.set(page_sound, e.sound_status, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.sound_status_text) }, .{} });
    }

    /// The beep as the page has it.
    fn beepPrefs(e: *Editor) sound_file.Settings {
        var p = e.beep;
        var value: usize = 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.flash, &value);
        p.flash = @intFromBool(value != 0);
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.beep_sound, &value);
        p.sound = @intCast(@min(value, sound_file.SOUND_SAMPLE));
        _ = e.ib.GetAttr(sl.SLIDER_Level, e.beep_volume, &value);
        p.volume = @intCast(@min(@max(@as(isize, @bitCast(value)), 1), 100));
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.tone, &value);
        p.tone = @intCast(@min(@max(@as(isize, @bitCast(value)), 100), 8000));
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.duration, &value);
        p.duration = @intCast(@min(@max(@as(isize, @bitCast(value)), 10), 1000));
        _ = e.ib.GetAttr(gf.GETFILE_FullFile, e.sample, &value);
        const name: []const u8 = if (value != 0) std_span(@ptrFromInt(value)) else "";
        if (name.len <= sound_file.sample_len) {
            p.sample = @splat(0);
            @memcpy(p.sample[0..name.len], name);
        }
        return p;
    }

    /// The beep as the page has it played - not waited for: the tone as a
    /// trigger of audio.device's, a sound file through its sound
    /// datatype. The one before is stopped first.
    fn testBeep(e: *Editor) void {
        e.endTest();
        const settings = e.beepPrefs();
        switch (settings.sound) {
            sound_file.SOUND_BEEP => {
                const control = if (e.control) |*opened| opened else return e.saySound("This machine has no sound");
                const sys = e.sys;
                const io = e.test_io orelse made: {
                    const request = sys.CreateIORequest(control.port, @sizeOf(audio.IOAudio)) orelse return;
                    const fresh: *audio.IOAudio = @ptrCast(@alignCast(request));
                    fresh.* = control.io.*;
                    e.test_io = fresh;
                    break :made fresh;
                };
                const frames = sound_file.beepFrames(&settings);
                const memory = sys.AllocVec(frames * @sizeOf(i16), exec.MEMF_ANY) orelse return;
                e.test_samples = memory;
                const samples: [*]i16 = @ptrCast(@alignCast(memory));
                const beep = sound_file.makeBeep(&settings, samples[0..frames]);
                io.std.req.command = audio.AUDIOCMD_TRIGGER;
                io.std.req.flags = 0;
                io.std.data = memory;
                io.std.length = @as(usize, frames) * @sizeOf(i16);
                io.format = audio.AUDIO_S16;
                io.channels = 1;
                io.rate = beep.rate;
                io.volume = beep.volume;
                io.pan = 0;
                io.loops = 1;
                sys.SendIO(&io.std.req);
                e.test_sent = true;
                e.saySound("");
            },
            sound_file.SOUND_SAMPLE => {
                if (settings.sample[0] == 0) return e.saySound("Pick the sound file first");
                const lib = e.dt_lib orelse e.sys.OpenLibrary(datatypes.DATATYPESNAME, 0) orelse return e.saySound("No datatypes.library");
                e.dt_lib = lib;
                const dt: *DataTypesBase = @ptrCast(lib);
                const object = dt.NewDTObjectA(&settings.sample, &[_]TagItem{
                    pair(dtc.DTA_GroupID, datatypes.GID_SOUND),
                    pair(sdt.SDTA_Volume, sound_file.volumeOf(&settings)),
                    .{},
                }) orelse return e.saySound("The sound file cannot be read as a sound");
                e.test_object = object;
                var play = dtc.DtTrigger{ .function = dtc.STM_PLAY };
                _ = dt.DoDTMethodA(object, null, null, @ptrCast(&play));
                e.saySound("");
            },
            else => {},
        }
    }

    /// What Test played stopped and given back.
    fn endTest(e: *Editor) void {
        const sys = e.sys;
        if (e.test_sent) {
            const io = e.test_io.?;
            _ = sys.AbortIO(&io.std.req);
            _ = sys.WaitIO(&io.std.req);
            e.test_sent = false;
        }
        if (e.test_samples) |memory| sys.FreeVec(memory);
        e.test_samples = null;
        if (e.test_object) |object| {
            const dt: *DataTypesBase = @ptrCast(e.dt_lib.?);
            dt.DisposeDTObject(object);
        }
        e.test_object = null;
    }

    /// Everything the sound page holds given back: what Test plays, its
    /// request, datatypes.library, audio.device.
    fn closeSound(e: *Editor) void {
        e.endTest();
        if (e.test_io) |io| e.sys.DeleteIORequest(&io.std.req);
        e.test_io = null;
        if (e.dt_lib) |lib| e.sys.CloseLibrary(lib);
        e.dt_lib = null;
        if (e.control) |*control| control.close();
        e.control = null;
    }

    // --- the dock page ----------------------------------------------------

    fn sayDock(e: *Editor, text: []const u8) void {
        const n = @min(text.len, e.dock_status_text.len);
        @memcpy(e.dock_status_text[0..n], text[0..n]);
        e.dock_status_text[n] = 0;
        e.set(page_dock, e.dock_status, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.dock_status_text) }, .{} });
    }

    /// The dock's settings as the page has them.
    fn dockPrefs(e: *Editor) dock_file.Settings {
        var d = e.dock;
        var value: usize = 0;
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.dock_edge, &value);
        d.edge = @enumFromInt(@min(value, dock_file.edge_names.len - 1));
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.dock_size, &value);
        d.icon_size = @intCast(@min(@max(@as(isize, @bitCast(value)), dock_file.icon_size_min), dock_file.icon_size_max));
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.dock_labels, &value);
        d.labels = @enumFromInt(@min(value, dock_file.label_names.len - 1));
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.dock_windows, &value);
        d.windows = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.dock_hide, &value);
        d.hide = value != 0;
        const magnify = e.dock_magnify orelse return d;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, magnify, &value);
        d.magnify = 0;
        if (value != 0) {
            _ = e.ib.GetAttr(ig.INTEGER_Number, e.dock_grow.?, &value);
            d.magnify = @intCast(@min(@max(@as(isize, @bitCast(value)), 0), dock_file.icon_size_max));
        }
        return d;
    }

    // --- the update page --------------------------------------------------

    /// What the update page has, as the file takes it.
    fn updatePrefs(e: *Editor) update_file.Settings {
        var u = e.update;
        var value: usize = 0;
        _ = e.ib.GetAttr(gc.STRINGA_TextVal, e.update_source, &value);
        const typed: [*:0]const u8 = @ptrFromInt(value);
        const source = trimmed(std_span(typed));
        u.source = @splat(0);
        const room = @min(source.len, u.source.len);
        @memcpy(u.source[0..room], source[0..room]);
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.update_at_start, &value);
        u.at_start = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.update_apply, &value);
        u.apply = value != 0;
        _ = e.ib.GetAttr(cb.CHECKBOX_Checked, e.update_boot, &value);
        u.boot = value != 0;
        return u;
    }

    // --- the captions page ------------------------------------------------

    /// A colour of the captions' - their text's, their background's,
    /// their window's -; null for the page's own.
    fn capColour(e: *const Editor, which: usize) ?u32 {
        return switch (which) {
            0 => e.captions.text,
            1 => e.captions.background,
            else => e.captions.window,
        };
    }

    fn setCapColour(e: *Editor, which: usize, colour: ?u32) void {
        switch (which) {
            0 => e.captions.text = colour,
            1 => e.captions.background = colour,
            else => e.captions.window = colour,
        }
    }

    /// A colour shown: its field `#RRGGBB`, or empty for the page's own,
    /// its button in it - in Chrome's where it is the page's -, and the
    /// preview.
    fn showCapColour(e: *Editor, which: usize) void {
        var text: [8:0]u8 = @splat(0);
        const colour = e.capColour(which);
        if (colour) |c| _ = colourText(&text, c);
        e.set(page_captions, e.cap_fields[which], &.{ pair(gc.STRINGA_TextVal, @intFromPtr(&text)), .{} });
        e.cap_looks[which] = buttonLooks(colour orelse caption_defaults[which]);
        e.set(page_captions, e.cap_buttons[which], &.{ pair(gc.GA_Style, @intFromPtr(&e.cap_looks[which])), .{} });
        e.showCaptionPreview();
    }

    /// A colour's field taken: empty is the page's own; what is not
    /// `#RRGGBB` is put back.
    fn takeCapColour(e: *Editor, which: usize) void {
        const text = e.fieldText(e.cap_fields[which]);
        if (text.len == 0) {
            e.setCapColour(which, null);
        } else if (text.len == 7) {
            if (style_file.rgb(text)) |c| e.setCapColour(which, c & 0xFF_FFFF);
        }
        e.showCapColour(which);
    }

    /// A colour picked on the wheel.
    fn pickCapColour(e: *Editor, which: usize) void {
        const picked = e.pickColour(e.capColour(which) orelse caption_defaults[which]) orelse return;
        e.setCapColour(which, picked & 0xFF_FFFF);
        e.showCapColour(which);
    }

    /// What the captions page has, as the file takes it: a size of 100%
    /// the page's own, as the file reads it.
    fn captionPrefs(e: *Editor) captions_file.Settings {
        var c = e.captions;
        var value: usize = 0;
        _ = e.ib.GetAttr(ig.INTEGER_Number, e.cap_size, &value);
        const size: u32 = @intCast(@min(@max(@as(isize, @bitCast(value)), captions_file.size_min), captions_file.size_max));
        c.size = if (size == 100) 0 else size;
        const family = e.fieldText(e.cap_font);
        const n = @min(family.len, captions_file.font_len);
        c.font = @splat(0);
        @memcpy(c.font[0..n], family[0..n]);
        const opacities = [caption_colours]*u32{ &c.text_opacity, &c.background_opacity, &c.window_opacity };
        for (e.cap_opacity, opacities) |o, into| {
            _ = e.ib.GetAttr(ig.INTEGER_Number, o, &value);
            into.* = @intCast(@min(@max(@as(isize, @bitCast(value)), 0), 100));
        }
        _ = e.ib.GetAttr(ch.CHOOSER_Active, e.cap_edge, &value);
        c.edge = @enumFromInt(@min(value, captions_file.edge_names.len - 1));
        return c;
    }

    /// The preview as the page has it, as Chrome's settings page shows
    /// its own: over a film's grey, its sentence at the size - a line of
    /// 16 rows its 100% -, in the family, with the edge's shadows, the
    /// text's colour over the background's behind the sentence, over the
    /// window's across the line - each the page's own where it is left,
    /// as Chrome shows a cue: white on black at 80%, no window, in
    /// sans-serif.
    fn showCaptionPreview(e: *Editor) void {
        const gb = e.gb orelse return;
        const c = e.captionPrefs();
        var value: usize = 0;
        _ = e.ib.GetAttr(cv.CANVAS_RastPort, e.cap_preview, &value);
        const rp: *graphics.RastPort = @ptrFromInt(if (value != 0) value else return);
        _ = e.ib.GetAttr(cv.CANVAS_Width, e.cap_preview, &value);
        const width: i32 = @intCast(@max(value, 1));
        _ = e.ib.GetAttr(cv.CANVAS_Height, e.cap_preview, &value);
        const height: i32 = @intCast(@max(value, 1));

        const window = if (c.window) |w| mixed(w, caption_film, c.window_opacity) else caption_film;
        const back = if (c.background) |b| mixed(b, window, c.background_opacity) else mixed(0, window, 80);
        const text = if (c.text) |t| mixed(t, back, c.text_opacity) else mixed(caption_defaults[0], back, 100);
        const size: u32 = if (c.size == 0) 100 else c.size;
        const rows = @min(@max((16 * size + 50) / 100, 4), caption_preview_rows);

        penOn(gb, rp, caption_film);
        gb.RectFill(rp, &.{ .max_x = width, .max_y = height });
        if (e.captionFont(c.fontName(), rows)) |font| gb.SetRPAttrs(rp, &[_]TagItem{ pair(graphics.RPTAG_Font, @intFromPtr(font)), .{} });
        var tall: u32 = 0;
        var baseline: u32 = 0;
        gb.GetRPAttrs(rp, &[_]TagItem{ pair(graphics.RPTAG_FontHeight, @intFromPtr(&tall)), pair(graphics.RPTAG_FontBaseline, @intFromPtr(&baseline)), .{} });
        const across = gb.TextLength(rp, caption_sentence, caption_sentence.len);
        const x = @divTrunc(width - across, 2);
        const top = @divTrunc(height - @as(i32, @intCast(tall)), 2);
        const bottom = top + @as(i32, @intCast(tall));
        // The window across the cue's line, the background behind its
        // text, half a row's padding to each side as a cue has.
        if (c.window != null) {
            penOn(gb, rp, window);
            gb.RectFill(rp, &.{ .min_y = top, .max_x = width, .max_y = bottom });
        }
        const pad: i32 = @intCast(@max(rows / 4, 1));
        penOn(gb, rp, back);
        gb.RectFill(rp, &.{ .min_x = x - pad, .min_y = top, .max_x = x + across + pad, .max_y = bottom });
        const base_y = top + @as(i32, @intCast(baseline));
        const shadows = caption_shadows[@intFromEnum(c.edge)];
        var i = shadows.len;
        while (i > 0) {
            i -= 1;
            captionShadow(gb, rp, shadows[i], x, base_y, width, height);
        }
        penOn(gb, rp, text);
        gb.Move(rp, x, base_y);
        gb.Text(rp, caption_sentence, caption_sentence.len);
        if (e.window != null and e.shownPage() == page_captions) e.ib.QueueGadgetRefresh(e.cap_preview);
    }

    /// The preview made as large as its box, once the window has given
    /// it one, and drawn.
    fn fitCaptionPreview(e: *Editor) void {
        e.set(page_captions, e.cap_preview, &.{ pair(cv.CANVAS_Width, 0), pair(cv.CANVAS_Height, 0), .{} });
        e.showCaptionPreview();
    }

    /// The page the window shows.
    fn shownPage(e: *Editor) usize {
        var shown: usize = 0;
        _ = e.ib.GetAttr(ct.CLICKTAB_Current, e.tabs, &shown);
        return shown;
    }

    /// The font of the family the captions page has, `rows` tall: the
    /// first of a list of families, a generic one as font.prefs names it,
    /// another as diskfont.library finds it by name - sans-serif where it
    /// finds none, or none is given, as Chrome's cues are; null without
    /// diskfont.library. Kept open till the family or the size changes
    /// and another is opened; where none can be, the one open still.
    fn captionFont(e: *Editor, family: []const u8, rows: u32) ?*graphics.TextFont {
        const df = e.df orelse return null;
        var asked: [captions_file.font_len + 1]u8 = @splat(0);
        const name = firstFamily(family, asked[0..captions_file.font_len]);
        if (e.cap_font_open != null and rows == e.cap_font_rows and sameText(&asked, &e.cap_font_asked)) return e.cap_font_open;
        var file: [128]u8 = undefined;
        const found = if (genericFamily(name)) |g|
            df.GenericFamily(g, &file, file.len)
        else
            name.len != 0 and df.FindFamily(@ptrCast(&asked), &file, file.len);
        // One that cannot be opened leaves the font the preview's
        // RastPort has open: it is closed only once another is in its
        // place.
        if (!found and !df.GenericFamily(diskfont.GENERIC_SANS, &file, file.len)) return e.cap_font_open;
        const opened = df.OpenDiskFont(&.{ .name = @ptrCast(&file), .y_size = @intCast(rows) }) orelse return e.cap_font_open;
        if (e.cap_font_open) |font| e.gb.?.CloseFont(font);
        e.cap_font_open = opened;
        e.cap_font_asked = asked;
        e.cap_font_rows = rows;
        return opened;
    }

    // --- the region page --------------------------------------------------

    fn sayRegion(e: *Editor, text: []const u8) void {
        const n = @min(text.len, e.region_status_text.len);
        @memcpy(e.region_status_text[0..n], text[0..n]);
        e.region_status_text[n] = 0;
        e.set(page_region, e.region_status, &.{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&e.region_status_text) }, .{} });
    }

    /// The names of the files in `dir` that end in `suffix` (in capitals),
    /// without it, and `builtin` when given - a name with no file - onto
    /// `list` from `nodes`, in order of their names, each labelled with the
    /// name its file gives it and `builtin` with its own; how many. Each name
    /// read goes in its place among those sorted so far; on a full list
    /// the one that sorts last makes room for it, or it stays out, so the
    /// names left out are the same whatever order the drawer gives them
    /// in.
    fn readNames(e: *Editor, dir: [*:0]const u8, suffix: []const u8, builtin: ?Builtin, nodes: []ListEntry, list: *exec.List) usize {
        list.init(.unknown);
        var count: usize = 0;
        if (builtin) |given| {
            @memcpy(nodes[0].name[0..given.name.len], given.name);
            count = 1;
        }
        const dl = e.dl;
        if (dl.Lock(dir, dos.SHARED_LOCK)) |lock| {
            defer dl.UnLock(lock);
            var fib: dos.FileInfoBlock = .{};
            if (dl.Examine(lock, &fib)) {
                while (dl.ExNext(lock, &fib)) {
                    if (dos.isDirectory(fib.dir_entry_type)) continue;
                    var len: usize = 0;
                    while (fib.file_name[len] != 0) len += 1;
                    if (len <= suffix.len or len - suffix.len > locale_file.name_len) continue;
                    const stem = len - suffix.len;
                    if (!style_file.same(fib.file_name[stem..len], suffix)) continue;
                    if (builtin) |given| if (sameText(fib.file_name[0..stem], given.name)) continue;
                    var found: ListEntry = .{};
                    @memcpy(found.name[0..stem], fib.file_name[0..stem]);
                    if (count == nodes.len) {
                        if (!sortsBefore(&found.name, &nodes[count - 1].name)) continue;
                        count -= 1;
                    }
                    var slot = count;
                    while (slot > 0 and sortsBefore(&found.name, &nodes[slot - 1].name)) : (slot -= 1) nodes[slot] = nodes[slot - 1];
                    nodes[slot] = found;
                    count += 1;
                }
            }
        }
        const all = nodes[0..count];
        for (all) |*entry| {
            if (builtin != null and sameText(std_span(&entry.name), builtin.?.name)) {
                setLabel(entry, builtin.?.label);
            } else {
                e.readLabel(dir, suffix, entry);
            }
            entry.node.name = @ptrCast(&entry.label);
            e.sys.AddTail(list, &entry.node);
        }
        return count;
    }

    /// `entry`'s label from its file in `dir`: the `NAME` the file gives,
    /// else the file's own name.
    fn readLabel(e: *Editor, dir: [*:0]const u8, suffix: []const u8, entry: *ListEntry) void {
        const name = std_span(&entry.name);
        setLabel(entry, name);
        const drawer = std_span(dir);
        var path: [96:0]u8 = @splat(0);
        if (drawer.len + 1 + name.len + suffix.len > path.len) return;
        @memcpy(path[0..drawer.len], drawer);
        path[drawer.len] = '/';
        @memcpy(path[drawer.len + 1 ..][0..name.len], name);
        @memcpy(path[drawer.len + 1 + name.len ..][0..suffix.len], suffix);
        const text = prefs.loadWhole(e.sys, e.dl, &path) orelse return;
        defer e.sys.FreeVec(text.ptr);
        var lines = prefs.Lines{ .text = text };
        while (lines.next()) |line| {
            if (!style_file.hasWords(line.text)) continue;
            var settings = prefs.Pairs.init(e.ub, line.text);
            while (settings.next() catch null) |setting| {
                if (style_file.same(setting.key, "NAME") and setting.value.len != 0) {
                    setLabel(entry, setting.value);
                    return;
                }
            }
        }
    }

    /// The languages no program is translated into - those with no
    /// drawer in LOCALE:Catalogs - marked as giving their dates alone;
    /// English is built into every program.
    fn markDatesOnly(e: *Editor) void {
        const drawer = locale.catalogs_dir;
        for (e.language_nodes[0..e.language_count]) |*entry| {
            const name = std_span(&entry.name);
            if (sameText(name, builtin_language.name)) continue;
            var path: [64:0]u8 = @splat(0);
            if (drawer.len + 1 + name.len > path.len) continue;
            @memcpy(path[0..drawer.len], drawer);
            path[drawer.len] = '/';
            @memcpy(path[drawer.len + 1 ..][0..name.len], name);
            if (e.dl.Lock(&path, dos.SHARED_LOCK)) |lock| {
                e.dl.UnLock(lock);
                continue;
            }
            entry.dates_only = true;
            const shown = std_span(&entry.label).len;
            if (shown + dates_only_mark.len > label_len) continue;
            @memcpy(entry.label[shown..][0..dates_only_mark.len], dates_only_mark);
            entry.label[shown + dates_only_mark.len] = 0;
        }
    }

    /// What the list of languages shows for `name`: its label there, or
    /// the name itself for a language the list does not hold.
    fn languageLabel(e: *const Editor, name: *const [locale_file.name_len:0]u8) []const u8 {
        for (e.language_nodes[0..e.language_count]) |*entry| {
            if (sameWord(&entry.name, name)) return std_span(&entry.label);
        }
        return std_span(name);
    }

    /// The country's place on its list; LISTVIEW_NONE for none there.
    fn countryIndex(e: *const Editor) u32 {
        const name = e.region.countryName();
        for (e.country_nodes[0..e.country_count], 0..) |*entry, i| {
            if (sameWord(&entry.name, &e.region.country) and name.len != 0) return @intCast(i);
        }
        return lv.LISTVIEW_NONE;
    }

    /// One more keymap on the chooser's list, unless it is there or the
    /// list is full.
    fn addKeymap(e: *Editor, name: []const u8) void {
        if (name.len == 0 or name.len > locale_file.name_len or e.keymap_count == max_keymaps) return;
        for (e.keymap_names[0..e.keymap_count]) |*have| {
            if (sameText(std_span(have), name)) return;
        }
        const into = &e.keymap_names[e.keymap_count];
        @memcpy(into[0..name.len], name);
        e.keymap_count += 1;
        e.keymap_labels[e.keymap_count] = into;
    }

    /// The keymaps there are: the ones keymap.library has on its list,
    /// the files of DEVS:Keymaps, and the one the settings name, should
    /// it be neither.
    fn readKeymaps(e: *Editor) void {
        e.keymap_labels[0] = keymap_none;
        if (e.sys.OpenLibrary(keymap.KEYMAPNAME, keymap.KEYMAP_VERSION)) |library| {
            defer e.sys.CloseLibrary(library);
            const kb: *KeymapBase = @ptrCast(library);
            var map = kb.NextKeyMap(null);
            while (map) |one| : (map = kb.NextKeyMap(one)) {
                if (kb.KeyMapName(one)) |name| e.addKeymap(std_span(name));
            }
        }
        const dl = e.dl;
        if (dl.Lock(keymap.KEYMAP_DRAWER, dos.SHARED_LOCK)) |lock| {
            defer dl.UnLock(lock);
            var fib: dos.FileInfoBlock = .{};
            if (dl.Examine(lock, &fib)) {
                while (dl.ExNext(lock, &fib)) {
                    if (dos.isDirectory(fib.dir_entry_type)) continue;
                    const name = std_span(@ptrCast(&fib.file_name));
                    // An icon beside a keymap is no keymap.
                    if (name.len > 5 and sameText(name[name.len - 5 ..], ".info")) continue;
                    e.addKeymap(name);
                }
            }
        }
        e.addKeymap(e.region.keymapName());
    }

    /// The settings' keymap's place in the chooser: 0 for none named.
    fn keymapChoice(e: *const Editor) usize {
        const name = e.region.keymapName();
        if (name.len == 0) return 0;
        for (e.keymap_names[0..e.keymap_count], 0..) |*have, i| {
            if (sameText(std_span(have), name)) return i + 1;
        }
        return 0;
    }

    fn takeKeymap(e: *Editor, choice: usize) void {
        if (choice > e.keymap_count) return;
        _ = e.region.setKeymap(if (choice == 0) "" else std_span(&e.keymap_names[choice - 1]));
        e.sayRegion("");
    }

    fn takeCountry(e: *Editor, index: usize) void {
        if (index >= e.country_count) return;
        _ = e.region.setCountry(std_span(&e.country_nodes[index].name));
        e.showSample();
    }

    /// The language at `index` of those there are added after the ones
    /// picked.
    fn takeLanguage(e: *Editor, index: usize) void {
        if (index >= e.language_count) return;
        if (e.region.language_count == locale_file.max_languages) {
            e.sayRegion("Ten languages at most: remove one first");
            return;
        }
        if (!e.region.addLanguage(std_span(&e.language_nodes[index].name))) {
            e.sayRegion("That language is picked already");
            return;
        }
        e.sayRegion("");
        e.showPicked();
        e.showSample();
        // Unless the sample said a file could not be read.
        if (e.language_nodes[index].dates_only and e.region_status_text[0] == 0) e.sayRegion(dates_only_note);
    }

    fn clearLanguages(e: *Editor) void {
        e.region.clearLanguages();
        e.picked_line = null;
        e.showPicked();
        e.showSample();
    }

    /// The line picked on the preferred list: what Up, Down and Remove
    /// act on.
    fn takePicked(e: *Editor, line: usize) void {
        e.picked_line = if (line < e.region.language_count) line else null;
        e.showPickedButtons();
    }

    /// The language picked on the preferred list moved a place up or
    /// down, the one there taking its place, and still picked.
    fn movePicked(e: *Editor, up: bool) void {
        const from = e.picked_line orelse return;
        if (if (up) from == 0 else from + 1 >= e.region.language_count) return;
        const into = if (up) from - 1 else from + 1;
        const moved = e.region.languages[into];
        e.region.languages[into] = e.region.languages[from];
        e.region.languages[from] = moved;
        e.picked_line = into;
        e.showPicked();
        e.showSample();
    }

    /// The language picked on the preferred list taken off it, those
    /// after it moving up a place.
    fn removePicked(e: *Editor) void {
        const from = e.picked_line orelse return;
        const count = e.region.language_count;
        if (from >= count) return;
        for (from..count - 1) |i| e.region.languages[i] = e.region.languages[i + 1];
        e.region.languages[count - 1] = @splat(0);
        e.region.language_count = count - 1;
        e.picked_line = null;
        e.sayRegion("");
        e.showPicked();
        e.showSample();
    }

    /// The languages picked onto their list, the list given to its view
    /// anew with the line picked still picked, and the buttons under it.
    fn showPicked(e: *Editor) void {
        e.set(page_region, e.picked_list, &.{ pair(lv.LISTVIEW_Labels, lv.LISTVIEW_DETACH), .{} });
        e.fillPicked();
        const line: usize = e.picked_line orelse lv.LISTVIEW_NONE;
        e.set(page_region, e.picked_list, &.{ pair(lv.LISTVIEW_Labels, @intFromPtr(&e.picked)), pair(lv.LISTVIEW_Selected, line), .{} });
        e.showPickedButtons();
    }

    /// Up, Down and Remove ghosted where they cannot act on the line
    /// picked, or with none picked; Clear while the list is empty.
    fn showPickedButtons(e: *Editor) void {
        const count = e.region.language_count;
        const line = e.picked_line;
        e.set(page_region, e.picked_up, &.{ pair(gc.GA_Disabled, @intFromBool(line == null or line.? == 0)), .{} });
        e.set(page_region, e.picked_down, &.{ pair(gc.GA_Disabled, @intFromBool(line == null or line.? + 1 >= count)), .{} });
        e.set(page_region, e.picked_remove, &.{ pair(gc.GA_Disabled, @intFromBool(line == null)), .{} });
        e.set(page_region, e.clear_languages, &.{ pair(gc.GA_Disabled, @intFromBool(count == 0)), .{} });
    }

    fn fillPicked(e: *Editor) void {
        e.picked.init(.unknown);
        for (0..e.region.language_count) |i| {
            const entry = &e.picked_nodes[i];
            entry.name = e.region.languages[i];
            setLabel(entry, e.languageLabel(&entry.name));
            entry.node.name = @ptrCast(&entry.label);
            e.sys.AddTail(&e.picked, &entry.node);
        }
    }

    /// The zone the page's rule is: the place that keeps it, UTC for no
    /// rule, else a rule of its own.
    fn zoneChoice(e: *const Editor) usize {
        const rule = std_span(&e.zone_rule);
        if (rule.len == 0) return 0;
        for (timezone.places, 0..) |place, i| {
            if (sameText(rule, place.rule)) return i;
        }
        return zone_own;
    }

    /// The zone of the place picked, its rule shown in the field; for a
    /// rule of one's own, the field is where it is typed.
    fn takeZone(e: *Editor, choice: usize) void {
        if (choice >= timezone.places.len) return;
        const rule = timezone.places[choice].rule;
        e.zone_rule = @splat(0);
        @memcpy(e.zone_rule[0..rule.len], rule);
        e.set(page_region, e.zone_field, &.{ pair(gc.STRINGA_TextVal, @intFromPtr(&e.zone_rule)), .{} });
        e.sayRegion("");
    }

    /// The rule typed taken, and the place that keeps it shown: false,
    /// with the rule as it was put back and the line saying why, for one
    /// that is no rule or that SetClock ZONE could not keep.
    fn takeZoneRule(e: *Editor) bool {
        var got: usize = 0;
        _ = e.ib.GetAttr(gc.STRINGA_TextVal, e.zone_field, &got);
        const typed = if (got != 0) trimmed(std_span(@ptrFromInt(got))) else "";
        const refused: ?[]const u8 = if (typed.len == 0) null else if (timezone.parse(typed)) |zone|
            (if (timezone.pack(&zone) == null) "That rule's offsets or changes are not whole quarter hours" else null)
        else
            "That is no time zone rule: the one before is put back";
        if (refused) |why| {
            e.sayRegion(why);
            e.set(page_region, e.zone_field, &.{ pair(gc.STRINGA_TextVal, @intFromPtr(&e.zone_rule)), .{} });
            return false;
        }
        if (typed.len < e.zone_rule.len) {
            e.zone_rule = @splat(0);
            @memcpy(e.zone_rule[0..typed.len], typed);
        }
        e.set(page_region, e.zone_chooser, &.{ pair(ch.CHOOSER_Active, e.zoneChoice()), .{} });
        e.sayRegion("");
        return true;
    }

    /// The page's country and languages as the file has them, after its
    /// explanation; how many bytes (`locale_file.header` and 400 will do).
    fn regionText(e: *const Editor, into: []u8) usize {
        var n = locale_file.header.len;
        @memcpy(into[0..n], locale_file.header);
        n += locale_file.write(&e.region, into[n..]);
        into[n] = '\n';
        return n + 1;
    }

    /// A date, a time, a number and an amount of money, as the page's
    /// settings write them: a locale made of them, from the file they
    /// make in T:.
    fn showSample(e: *Editor) void {
        const lb = e.locale_base orelse {
            e.sayRegion("No locale.library: how it looks is not shown");
            return;
        };
        var text: [locale_file.header.len + 400]u8 = undefined;
        const length = e.regionText(&text);
        if (!prefs.save(e.dl, sample_file, text[0..length])) return;
        defer _ = e.dl.DeleteFile(sample_file);
        for (&e.sample_texts) |*sample| sample[0] = 0;
        if (lb.OpenLocale(sample_file)) |loc| {
            defer lb.CloseLocale(loc);
            var now: dos.DateStamp = .{};
            _ = e.dl.DateStamp(&now);
            var date = locale.BufferHook.init(&e.sample_texts[0]);
            lb.FormatDate(loc, loc.date_format, &now, &date.hook);
            var time = locale.BufferHook.init(&e.sample_texts[1]);
            lb.FormatDate(loc, loc.time_format, &now, &time.hook);
            sampleNumber(loc, &e.sample_texts[2]);
            sampleMoney(loc, &e.sample_texts[3]);
            e.sayRegion("");
        } else e.sayRegion("The country's or a language's file could not be read");
        for (e.samples, 0..) |o, i| e.set(page_region, o, &.{ pair(tx.TEXT_Text, @intFromPtr(&e.sample_texts[i])), .{} });
    }

    /// The page shown turned to `page`.
    fn turnTo(e: *Editor, page: usize) void {
        const w = e.window orelse return;
        _ = e.ib.SetGadgetAttrsTagList(e.book, w, &[_]TagItem{ pair(pgc.PAGE_Current, page), .{} });
    }

    /// The files written to ENV:, and to ENVARC: too when kept, and
    /// handed to the system. Whether all were written.
    fn apply(e: *Editor, keep: bool) bool {
        const sys = e.sys;
        const room: usize = style_file.header.len + max_lines * (style_file.max_line + 1);
        const memory = sys.AllocVec(@intCast(room), exec.MEMF_ANY) orelse return false;
        defer sys.FreeVec(memory);
        const text: [*]u8 = @ptrCast(memory);
        var ok = true;

        const style_len = e.model.write(text[0..room]);
        ok = e.saveBoth(style_file.ENV_FILE, style_file.ENVARC_FILE, text[0..style_len], keep) and ok;

        var n = font_file.header.len;
        @memcpy(text[0..n], font_file.header);
        const fonts = e.fontLine();
        n += font_file.write(&fonts, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(font_file.ENV_FILE, font_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = intuition_file.header.len;
        @memcpy(text[0..n], intuition_file.header);
        const system = e.systemPrefs();
        n += intuition_file.write(&system, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(intuition_file.ENV_FILE, intuition_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = anvil_file.header.len;
        @memcpy(text[0..n], anvil_file.header);
        const desktop = e.desktopPrefs();
        n += anvil_file.write(&desktop, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(anvil_file.ENV_FILE, anvil_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = sound_file.header.len;
        @memcpy(text[0..n], sound_file.header);
        const beep = e.beepPrefs();
        n += sound_file.write(&beep, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(sound_file.ENV_FILE, sound_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = dock_file.header.len;
        @memcpy(text[0..n], dock_file.header);
        const dock = e.dockPrefs();
        n += dock_file.write(&dock, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(dock_file.ENV_FILE, dock_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = update_file.header.len;
        @memcpy(text[0..n], update_file.header);
        const newer = e.updatePrefs();
        n += update_file.write(&newer, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(update_file.ENV_FILE, update_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = captions_file.header.len;
        @memcpy(text[0..n], captions_file.header);
        const captions = e.captionPrefs();
        n += captions_file.write(&captions, text[n..room]);
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(captions_file.ENV_FILE, captions_file.ENVARC_FILE, text[0..n], keep) and ok;
        // Where the dock is is kept on the disk: Save moves it, Use not.
        if (keep) if (e.dock_start) |o| {
            var value: usize = 0;
            _ = e.ib.GetAttr(cb.CHECKBOX_Checked, o, &value);
            const start = value != 0;
            if (start != e.dock_starts) {
                if (moveDock(e.dl, start)) {
                    e.dock_starts = start;
                } else {
                    _ = Printf(e.dl, MSG_NOTMOVED, .{dock_places[@intFromBool(start)][0]});
                    ok = false;
                }
            }
        };

        if (e.control != null) {
            n = audio_file.write(&e.audio, text[0..room]);
            ok = e.saveBoth(audio_file.ENV_FILE, audio_file.ENVARC_FILE, text[0..n], keep) and ok;
        }

        if (e.pens_changed) {
            n = palette_file.header.len;
            @memcpy(text[0..n], palette_file.header);
            n += palette_file.write(&e.pens, text[n..room]);
            text[n] = '\n';
            n += 1;
            ok = e.saveBoth(palette_file.ENV_FILE, palette_file.ENVARC_FILE, text[0..n], keep) and ok;
        }

        n = e.regionText(text[0..room]);
        ok = e.saveBoth(locale_file.ENV_FILE, locale_file.ENVARC_FILE, text[0..n], keep) and ok;

        n = timezone.header.len;
        @memcpy(text[0..n], timezone.header);
        const rule = std_span(&e.zone_rule);
        @memcpy(text[n..][0..rule.len], rule);
        n += rule.len;
        text[n] = '\n';
        n += 1;
        ok = e.saveBoth(timezone.zone_file, timezone.kept_zone_file, text[0..n], keep) and ok;

        // Handed to the system as the boot does.
        _ = e.dl.SystemTagList("C:SetPrefs >NIL:", null);
        _ = e.dl.SystemTagList("C:SetClock >NIL: ZONE", null);
        return ok;
    }

    fn saveBoth(e: *Editor, env: [*:0]const u8, envarc: [*:0]const u8, text: []const u8, keep: bool) bool {
        var ok = prefs.save(e.dl, env, text);
        if (!ok) _ = Printf(e.dl, MSG_NOTSAVED, .{env});
        if (keep) {
            if (!prefs.save(e.dl, envarc, text)) {
                _ = Printf(e.dl, MSG_NOTSAVED, .{envarc});
                ok = false;
            }
        }
        return ok;
    }
};

/// Whether there is a file of that name.
fn exists(dl: *DosBase, name: [*:0]const u8) bool {
    const lock = dl.Lock(name, dos.ACCESS_READ) orelse return false;
    dl.UnLock(lock);
    return true;
}

/// The dock and its icon moved into SYS:WBStartup when it is to start
/// with the desktop, else out of it into SYS:Programs: the program first,
/// and moved back when its icon could not follow. Whether it was moved.
fn moveDock(dl: *DosBase, start: bool) bool {
    const from = dock_places[@intFromBool(!start)];
    const to = dock_places[@intFromBool(start)];
    if (!dl.Rename(from[0], to[0])) return false;
    if (exists(dl, from[1]) and !dl.Rename(from[1], to[1])) {
        _ = dl.Rename(to[0], from[0]);
        return false;
    }
    return true;
}

/// A table's entry for a value given as text, as a chooser's place: 0 for
/// the default, the entry's place after it otherwise.
fn choiceOf(table: []const style_file.Name, text: ?[]const u8) usize {
    const given = text orelse return 0;
    for (table, 0..) |entry, i| {
        if (style_file.same(given, entry.name)) return i + 1;
    }
    return 0;
}

/// The colour wheel's window: the wheel, its brightness, the colour on a
/// button and in a field, OK and Cancel.
const Picker = struct {
    colour: Pen,
    wheel_base: *ColorWheelBase,
    window: ?*intuition.Window = null,
    wheel: *Object = undefined,
    brightness: *Object = undefined,
    field: *Object = undefined,
    shown: *Object = undefined,
    /// The brightness slider's colours: the colour at its brightest down
    /// to black.
    shades: [3]Pen = .{ 0xFFFF_FFFF, 0xFF00_0000, gs.GRAD_PEN_END },
    shown_looks: [4]TagItem = undefined,
    text: [8:0]u8 = @splat(0),

    fn build(p: *Picker, ib: *IntuitionBase) ?*Object {
        _ = colourText(&p.text, p.colour);
        p.shown_looks = buttonLooks(p.colour);
        p.brightShade();
        const rgb = wheelRGB(p.colour);
        p.brightness = ib.NewObjectTagList(null, gs.GRAD_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_BRIGHTNESS),
            pair(pg.PGA_Freedom, pg.FREEVERT),
            pair(gc.GA_Width, 18),
            pair(gc.GA_Height, 140),
            pair(gs.GRAD_PenArray, @intFromPtr(&p.shades)),
            pair(gs.GRAD_KnobPixels, 7),
            .{},
        }) orelse return null;
        p.wheel = ib.NewObjectTagList(null, cw.WHEEL_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_WHEEL),
            pair(gc.GA_Width, 140),
            pair(gc.GA_Height, 140),
            pair(cw.WHEEL_RGB, @intFromPtr(&rgb)),
            pair(cw.WHEEL_GradientSlider, @intFromPtr(p.brightness)),
            .{},
        }) orelse {
            ib.DisposeObject(p.brightness);
            return null;
        };
        p.shown = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr(&p.text)),
            pair(gc.GA_Style, @intFromPtr(&p.shown_looks)),
            .{},
        }) orelse return null;
        p.field = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_HEX),
            pair(gc.GA_RelVerify, 1),
            pair(gc.STRINGA_TextVal, @intFromPtr(&p.text)),
            pair(gc.STRINGA_MaxChars, 8),
            .{},
        }) orelse return null;
        const wheels = row(ib, &.{ p.wheel, p.brightness }) orelse return null;
        const typed = column(ib, null, &.{p.field}, &.{"_#RRGGBB"}) orelse return null;
        const buttons = row(ib, &.{ button(ib, "_OK", ID_OK), button(ib, "Ca_ncel", ID_NOT) }) orelse return null;
        return column(ib, null, &.{ wheels, p.shown, typed, buttons }, &.{});
    }

    /// The colour the wheel says taken.
    fn fromWheel(p: *Picker, ib: *IntuitionBase) void {
        var rgb: cw.ColorWheelRGB align(@alignOf(usize)) = .{};
        _ = ib.GetAttr(cw.WHEEL_RGB, p.wheel, @ptrCast(&rgb));
        p.colour = 0xFF00_0000 | (rgb.red >> 24) << 16 | (rgb.green >> 24) << 8 | rgb.blue >> 24;
        p.show(ib, false);
    }

    /// The colour typed taken; what is not `#RRGGBB` is put back.
    fn fromField(p: *Picker, ib: *IntuitionBase) void {
        var got: usize = 0;
        _ = ib.GetAttr(gc.STRINGA_TextVal, p.field, &got);
        if (got != 0) {
            const typed = std_span(@ptrFromInt(got));
            if (typed.len == 7) if (style_file.rgb(typed)) |colour| {
                p.colour = colour;
            };
        }
        p.show(ib, true);
    }

    /// The colour shown on the button, in the field, as the slider's top
    /// shade - and on the wheel when it did not come from there.
    fn show(p: *Picker, ib: *IntuitionBase, wheel_too: bool) void {
        const window = p.window orelse return;
        _ = colourText(&p.text, p.colour);
        p.shown_looks = buttonLooks(p.colour);
        _ = ib.SetGadgetAttrsTagList(p.shown, window, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr(&p.text)),
            pair(gc.GA_Style, @intFromPtr(&p.shown_looks)),
            .{},
        });
        _ = ib.SetGadgetAttrsTagList(p.field, window, &[_]TagItem{ pair(gc.STRINGA_TextVal, @intFromPtr(&p.text)), .{} });
        if (wheel_too) {
            const rgb = wheelRGB(p.colour);
            _ = ib.SetGadgetAttrsTagList(p.wheel, window, &[_]TagItem{ pair(cw.WHEEL_RGB, @intFromPtr(&rgb)), .{} });
        }
        p.brightShade();
        _ = ib.SetGadgetAttrsTagList(p.brightness, window, &[_]TagItem{ pair(gs.GRAD_PenArray, @intFromPtr(&p.shades)), .{} });
    }

    /// The slider's top shade: the colour at its brightest.
    fn brightShade(p: *Picker) void {
        var hsb: cw.ColorWheelHSB = .{};
        p.wheel_base.ConvertRGBToHSB(&wheelRGB(p.colour), &hsb);
        hsb.brightness = 0xFFFF_FFFF;
        var full: cw.ColorWheelRGB = .{};
        p.wheel_base.ConvertHSBToRGB(&hsb, &full);
        p.shades[0] = 0xFF00_0000 | (full.red >> 24) << 16 | (full.green >> 24) << 8 | full.blue >> 24;
    }
};

/// A colour as the wheel takes it: each part a 32-bit fraction.
fn wheelRGB(colour: Pen) cw.ColorWheelRGB {
    return .{
        .red = (colour >> 16 & 0xFF) * 0x0101_0101,
        .green = (colour >> 8 & 0xFF) * 0x0101_0101,
        .blue = (colour & 0xFF) * 0x0101_0101,
    };
}

/// `#RRGGBB` into `into`; its length.
fn colourText(into: []u8, colour: Pen) usize {
    const digits = "0123456789ABCDEF";
    into[0] = '#';
    var shift: u5 = 20;
    for (into[1..7]) |*c| {
        c.* = digits[(colour >> shift) & 0xF];
        shift -%= 4;
    }
    return 7;
}

/// A button's look in a colour, its text black or white, whichever reads.
fn buttonLooks(colour: Pen) [4]TagItem {
    const red = colour >> 16 & 0xFF;
    const green = colour >> 8 & 0xFF;
    const blue = colour & 0xFF;
    const light = red * 299 + green * 587 + blue * 114 > 140_000;
    return .{
        pair(looks.STYLE_Part, looks.PART_MAIN),
        pair(looks.STYLE_BackgroundRGB, 0xFF00_0000 | colour),
        pair(looks.STYLE_TextRGB, if (light) 0xFF00_0000 else 0xFFFF_FFFF),
        .{},
    };
}

/// `colour` at `opacity` percent over `under`, both `0xRRGGBB`.
///
/// Kept out of line: inlined into `showCaptionPreview`, whose colours are
/// constants, its channels fold into a load of 0xFFFFFF that the S3's
/// compiler cannot select, and the build stops there.
noinline fn mixed(colour: Pen, under: Pen, opacity: u32) Pen {
    const a = @min(opacity, 100);
    var out: Pen = 0;
    var shift: u5 = 0;
    while (true) : (shift += 8) {
        const top = colour >> shift & 0xFF;
        const bottom = under >> shift & 0xFF;
        out |= ((top * a + bottom * (100 - a) + 50) / 100) << shift;
        if (shift == 16) break;
    }
    return out;
}

/// `rp`'s pen the colour `rgb` (`0xRRGGBB`), whole.
fn penOn(gb: *GraphicsBase, rp: *graphics.RastPort, rgb: Pen) void {
    gb.SetRPAttrs(rp, &[_]TagItem{ pair(graphics.RPTAG_APen, 0xFF00_0000 | rgb), .{} });
}

/// One of a caption edge's shadows under the preview's sentence, its
/// baseline at `x`, `y` in `rp`, `width` by `height`: black at the
/// shadow's opacity, blurred as a page blurs one - a coverage of the
/// sentence in the same font (`gray8`), softened with three box blurs
/// as near a Gaussian of half the blur as they come (`BlurCoverage`) and
/// laid down through it (`BltCoverBitMapRastPort`). Sharp, and whole,
/// the sentence drawn in black where it is not blurred; nothing where
/// the memory for it is not there.
fn captionShadow(gb: *GraphicsBase, rp: *graphics.RastPort, shadow: CaptionShadow, x: i32, y: i32, width: i32, height: i32) void {
    if (shadow.blur == 0 and shadow.alpha == 255) {
        penOn(gb, rp, 0);
        gb.Move(rp, x + shadow.dx, y + shadow.dy);
        gb.Text(rp, caption_sentence, caption_sentence.len);
        return;
    }
    var font: usize = 0;
    gb.GetRPAttrs(rp, &[_]TagItem{ pair(graphics.RPTAG_Font, @intFromPtr(&font)), .{} });
    const area = graphics.Rect{ .max_x = width, .max_y = height };
    const cover = gb.AllocBitMapTagList(&[_]TagItem{
        pair(graphics.BMTAG_Width, @intCast(width)),
        pair(graphics.BMTAG_Height, @intCast(height)),
        pair(graphics.BMTAG_Format, @intFromEnum(rtg.PixelFormat.gray8)),
        pair(graphics.BMTAG_Clear, 1),
        .{},
    }) orelse return;
    defer gb.FreeBitMap(cover);
    const ink = gb.AllocBitMapTagList(&[_]TagItem{
        pair(graphics.BMTAG_Width, @intCast(width)),
        pair(graphics.BMTAG_Height, @intCast(height)),
        pair(graphics.BMTAG_Friend, @intFromPtr(rp)),
        .{},
    }) orelse return;
    defer gb.FreeBitMap(ink);
    {
        const black = gb.CreateRastPortTagList(&[_]TagItem{ pair(graphics.RPTAG_Surface, @intFromPtr(ink)), .{} }) orelse return;
        defer gb.FreeRastPort(black);
        penOn(gb, black, 0);
        gb.RectFill(black, &area);
    }
    const on = gb.CreateRastPortTagList(&[_]TagItem{ pair(graphics.RPTAG_Surface, @intFromPtr(cover)), .{} }) orelse return;
    defer gb.FreeRastPort(on);
    // A coverage's pen is how much lands: white is all of it.
    gb.SetRPAttrs(on, &[_]TagItem{ pair(graphics.RPTAG_Font, font), pair(graphics.RPTAG_APen, 0xFFFF_FFFF), .{} });
    gb.Move(on, x + shadow.dx, y + shadow.dy);
    gb.Text(on, caption_sentence, caption_sentence.len);
    // A blur of B pixels is a Gaussian of B / 2; three boxes of 2r + 1
    // are one of about r.
    if (shadow.blur != 0) gb.BlurCoverage(cover, &area, @max((shadow.blur * 47 + 50) / 100, 1));
    gb.BltCoverBitMapRastPort(ink, &area, rp, 0, 0, &.{ .bits = cover.pixels.?, .pitch = cover.pitch, .alpha = shadow.alpha });
}

/// The first family of a list of them, `family` - `"Noto Sans", serif` -
/// without its quotes and blanks, into `into` with a NUL after it where
/// it fits.
fn firstFamily(family: []const u8, into: []u8) []const u8 {
    var end: usize = 0;
    while (end < family.len and family[end] != ',') end += 1;
    var name = trimmed(family[0..end]);
    if (name.len >= 2 and (name[0] == '"' or name[0] == '\'') and name[name.len - 1] == name[0]) name = name[1 .. name.len - 1];
    const n = append(into, name);
    if (n < into.len) into[n] = 0;
    return into[0..n];
}

/// The generic family diskfont.library numbers for CSS's keyword `name`,
/// as html.library takes them; null for a family's own name.
fn genericFamily(name: []const u8) ?u32 {
    const generics = [_]struct { []const u8, u32 }{
        .{ "serif", diskfont.GENERIC_SERIF },       .{ "ui-serif", diskfont.GENERIC_SERIF },
        .{ "fangsong", diskfont.GENERIC_SERIF },    .{ "sans-serif", diskfont.GENERIC_SANS },
        .{ "system-ui", diskfont.GENERIC_SANS },    .{ "ui-sans-serif", diskfont.GENERIC_SANS },
        .{ "ui-rounded", diskfont.GENERIC_SANS },   .{ "monospace", diskfont.GENERIC_MONO },
        .{ "ui-monospace", diskfont.GENERIC_MONO }, .{ "cursive", diskfont.GENERIC_CURSIVE },
        .{ "fantasy", diskfont.GENERIC_FANTASY },
    };
    for (generics) |g| {
        if (g[0].len != name.len) continue;
        var same = true;
        for (g[0], name) |a, b| {
            if (a != (if (b >= 'A' and b <= 'Z') b + 32 else b)) same = false;
        }
        if (same) return g[1];
    }
    return null;
}

fn std_span(text: [*:0]const u8) []const u8 {
    var n: usize = 0;
    while (text[n] != 0) n += 1;
    return text[0..n];
}

/// `text` without the blanks, tabs and returns at its ends.
fn trimmed(text: []const u8) []const u8 {
    var from: usize = 0;
    var to = text.len;
    while (from < to and (text[from] == ' ' or text[from] == '\t')) from += 1;
    while (to > from and (text[to - 1] == ' ' or text[to - 1] == '\t' or text[to - 1] == '\r')) to -= 1;
    return text[from..to];
}

/// `text` copied to `into` where it fits; how many bytes.
fn append(into: []u8, text: []const u8) usize {
    const n = @min(text.len, into.len);
    @memcpy(into[0..n], text[0..n]);
    return n;
}

/// `value`'s digits into `into`, `separator` between their groups as
/// `grouping` sizes them from the right - a 0 repeats the size before it
/// for the rest, GROUPING_NONE ends the groups; how many bytes.
fn grouped(into: []u8, value: u32, separator: [*:0]const u8, grouping: [*]const u8) usize {
    var digits: [10]u8 = undefined;
    var count: usize = 0;
    var left = value;
    while (true) {
        digits[count] = '0' + @as(u8, @intCast(left % 10));
        count += 1;
        left /= 10;
        if (left == 0) break;
    }
    // Written from the right, then turned round.
    const between = std_span(separator);
    var backwards: [64]u8 = undefined;
    var n: usize = 0;
    var group: usize = 0;
    var size: usize = if (grouping[0] == 0) locale.GROUPING_NONE else grouping[0];
    var in_group: usize = 0;
    for (digits[0..count]) |digit| {
        if (size != locale.GROUPING_NONE and in_group == size and n + between.len < backwards.len) {
            var k = between.len;
            while (k > 0) {
                k -= 1;
                backwards[n] = between[k];
                n += 1;
            }
            in_group = 0;
            if (grouping[group] != 0) {
                group += 1;
                if (grouping[group] != 0) size = grouping[group];
            }
        }
        if (n == backwards.len) break;
        backwards[n] = digit;
        n += 1;
        in_group += 1;
    }
    const written = @min(n, into.len);
    for (0..written) |i| into[i] = backwards[n - 1 - i];
    return written;
}

/// 1234567.89 as the locale writes a number.
fn sampleNumber(loc: *const locale.Locale, into: *[80:0]u8) void {
    var n = grouped(into, 1234567, loc.group_separator, loc.grouping);
    n += append(into[n..], std_span(loc.decimal_point));
    n += append(into[n..], "89");
    into[n] = 0;
}

/// 1234.56 as the locale writes an amount of money: its symbol, and the
/// sign of an amount above zero, where it puts them.
fn sampleMoney(loc: *const locale.Locale, into: *[80:0]u8) void {
    var amount: [40]u8 = undefined;
    var a = grouped(&amount, 1234, loc.mon_group_separator, loc.mon_grouping);
    if (loc.mon_frac_digits > 0) {
        a += append(amount[a..], std_span(loc.mon_decimal_point));
        a += append(amount[a..], "5600"[0..@min(loc.mon_frac_digits, 4)]);
    }
    const at = loc.mon_positive_sign_pos;
    const sign = std_span(loc.mon_positive_sign);
    var symbol: [24]u8 = undefined;
    var s: usize = 0;
    if (at == locale.SP_PREC_CURR) s += append(symbol[s..], sign);
    s += append(symbol[s..], std_span(loc.mon_cs));
    if (at == locale.SP_SUCC_CURR) s += append(symbol[s..], sign);
    const space: []const u8 = if (loc.mon_positive_space_sep == locale.SS_SPACE) " " else "";
    const pieces: [3][]const u8 = if (loc.mon_positive_cs_pos == locale.CSP_PRECEDES)
        .{ symbol[0..s], space, amount[0..a] }
    else
        .{ amount[0..a], space, symbol[0..s] };
    var n: usize = 0;
    if (at == locale.SP_PARENS) n += append(into[n..], "(");
    if (at == locale.SP_PREC_ALL) n += append(into[n..], sign);
    for (pieces) |piece| n += append(into[n..], piece);
    if (at == locale.SP_SUCC_ALL) n += append(into[n..], sign);
    if (at == locale.SP_PARENS) n += append(into[n..], ")");
    into[n] = 0;
}

fn sameText(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| if (x != y) return false;
    return true;
}

/// `text` as `entry`'s label, cut where it is too long at the start of a
/// character.
fn setLabel(entry: *ListEntry, text: []const u8) void {
    var len = @min(text.len, label_len);
    while (len > 0 and len < text.len and (text[len] & 0xC0) == 0x80) len -= 1;
    @memcpy(entry.label[0..len], text[0..len]);
    entry.label[len] = 0;
}

/// Whether `a` is `b`, letters' case aside.
fn sameWord(a: [*:0]const u8, b: [*:0]const u8) bool {
    var i: usize = 0;
    while (style_file.upper(a[i]) == style_file.upper(b[i])) : (i += 1) {
        if (a[i] == 0) return true;
    }
    return false;
}

/// Whether `a` comes before `b`, letters' case aside.
fn sortsBefore(a: [*:0]const u8, b: [*:0]const u8) bool {
    var i: usize = 0;
    while (true) : (i += 1) {
        const x = style_file.upper(a[i]);
        const y = style_file.upper(b[i]);
        if (x != y) return x < y;
        if (x == 0) return false;
    }
}

/// "KEY: what" into `into`.
fn joinSaid(into: []u8, key: []const u8, what: []const u8) usize {
    var n: usize = 0;
    for ([_][]const u8{ key, ": ", what }) |piece| {
        const take = @min(piece.len, into.len - n);
        @memcpy(into[n..][0..take], piece[0..take]);
        n += take;
    }
    return n;
}

/// "name/size" into `into`.
fn fontText(into: []u8, name: [*:0]const u8, size: u32) usize {
    var n: usize = 0;
    while (name[n] != 0 and n + 6 < into.len) : (n += 1) into[n] = name[n];
    into[n] = '/';
    n += 1;
    var digits: [4]u8 = undefined;
    var count: usize = 0;
    var left = size;
    while (true) {
        digits[count] = '0' + @as(u8, @intCast(left % 10));
        count += 1;
        left /= 10;
        if (left == 0 or count == digits.len) break;
    }
    for (0..count) |i| into[n + i] = digits[count - 1 - i];
    return n + count;
}

fn pair(t: utility.Tag, data: usize) TagItem {
    return .{ .tag = t, .data = data };
}

/// A layout of `children` - each a gadget and its label, or none - one
/// under the other, framed with `title` when it has one.
fn column(ib: *IntuitionBase, title: ?[*:0]const u8, children: []const ?*Object, labels: []const ?[*:0]const u8) ?*Object {
    var tags: [64]TagItem = undefined;
    var n: usize = 0;
    tags[n] = pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT);
    n += 1;
    tags[n] = pair(lg.LAYOUTA_Spacing, 3);
    n += 1;
    if (title) |t| {
        tags[n] = pair(lg.LAYOUTA_FrameTitle, @intFromPtr(t));
        n += 1;
        tags[n] = pair(lg.LAYOUTA_Margin, 6);
        n += 1;
    }
    for (children, 0..) |child, i| {
        tags[n] = pair(lg.LAYOUTA_AddChild, @intFromPtr(child));
        n += 1;
        if (i < labels.len) if (labels[i]) |label| {
            tags[n] = pair(lg.CHILDA_Label, @intFromPtr(label));
            n += 1;
        };
        tags[n] = pair(lg.CHILDA_WeightHeight, 0);
        n += 1;
    }
    tags[n] = .{};
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &tags);
}

fn row(ib: *IntuitionBase, children: []const ?*Object) ?*Object {
    var tags: [16]TagItem = undefined;
    var n: usize = 0;
    tags[n] = pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ);
    n += 1;
    tags[n] = pair(lg.LAYOUTA_Spacing, 6);
    n += 1;
    for (children) |child| {
        tags[n] = pair(lg.LAYOUTA_AddChild, @intFromPtr(child));
        n += 1;
    }
    tags[n] = .{};
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &tags);
}

/// The pages, which the page gadget keeps a pointer to.
var pages: [tab_names.len:null]?*Object = @splat(null);

/// The window's whole layout, the editor's gadgets kept in it; null when
/// something could not be made. Never inlined: every tag list it hands
/// over has a place of its own in its frame - near 8 KiB on AArch64 -
/// which must be given back before the window is laid out, or the two
/// together run past the end of a 16 KiB stack.
noinline fn build(e: *Editor) ?*Object {
    const ib = e.ib;
    // The style page.
    e.part_chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_PART),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&part_labels)),
        pair(ch.CHOOSER_MaxPanelLines, 10),
        .{},
    }) orelse return null;
    e.state_chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_STATE),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&state_labels)),
        .{},
    }) orelse return null;
    e.border = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_BORDER),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&border_labels)),
        .{},
    }) orelse return null;
    e.joins = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_JOINS),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&joins_labels)),
        .{},
    }) orelse return null;
    var colour_gadgets: [colour_fields.len]?*Object = undefined;
    var colour_labels: [colour_fields.len]?[*:0]const u8 = undefined;
    for (colour_fields, 0..) |f, i| {
        const field = stringField(ib, f.key) orelse return null;
        e.fields[@intFromEnum(f.key)] = field;
        const chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_PEN_CHOICE + @intFromEnum(f.key)),
            pair(gc.GA_RelVerify, 1),
            pair(ch.CHOOSER_Labels, @intFromPtr(&pen_choice_labels)),
            pair(ch.CHOOSER_MaxPanelLines, pen_choice_labels.len),
            .{},
        }) orelse return null;
        e.pen_choosers[@intFromEnum(f.key)] = chooser;
        colour_gadgets[i] = row(ib, &.{ chooser, field });
        colour_labels[i] = f.label;
    }
    var shape_gadgets: [shape_fields.len + 2]?*Object = undefined;
    var shape_labels: [shape_fields.len + 2]?[*:0]const u8 = undefined;
    shape_gadgets[0] = e.border;
    shape_labels[0] = "Border";
    shape_gadgets[1] = e.joins;
    shape_labels[1] = "Corners";
    for (shape_fields, 0..) |f, i| {
        shape_gadgets[i + 2] = stringField(ib, f.key);
        e.fields[@intFromEnum(f.key)] = shape_gadgets[i + 2];
        shape_labels[i + 2] = f.label;
    }
    e.status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&e.status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    e.preview[0] = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{ pair(gc.GA_Text, @intFromPtr("A button")), .{} }) orelse return null;
    e.preview[1] = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_Selected, 1), .{} }) orelse return null;
    e.preview[2] = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{ pair(gc.STRINGA_TextVal, @intFromPtr("A field")), pair(gc.STRINGA_MaxChars, 32), .{} }) orelse return null;
    e.preview[3] = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{ pair(sl.SLIDER_Level, 40), pair(sl.SLIDER_Max, 100), .{} }) orelse return null;

    const choose = column(ib, null, &.{ e.part_chooser, e.state_chooser }, &.{ "_Part", "S_tate" }) orelse return null;
    const colours = column(ib, "Colours", &colour_gadgets, &colour_labels) orelse return null;
    const shape = column(ib, "Shape", &shape_gadgets, &shape_labels) orelse return null;
    const preview = column(ib, "Looks like", &.{ e.preview[0], e.preview[1], e.preview[2], e.preview[3] }, &.{ null, "A box", null, null }) orelse return null;
    const left = column(ib, null, &.{ choose, colours, preview }, &.{}) orelse return null;
    const fields = row(ib, &.{ left, shape }) orelse return null;
    pages[page_advanced] = column(ib, null, &.{ fields, e.status }, &.{}) orelse return null;

    // The style page: the looks, what the one picked is, and how it looks.
    e.preview[4] = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{ pair(gc.GA_Text, @intFromPtr("A button")), .{} }) orelse return null;
    e.preview[5] = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_Selected, 1), .{} }) orelse return null;
    e.preview[6] = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{ pair(gc.STRINGA_TextVal, @intFromPtr("A field")), pair(gc.STRINGA_MaxChars, 32), .{} }) orelse return null;
    e.preview[7] = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{ pair(sl.SLIDER_Level, 40), pair(sl.SLIDER_Max, 100), .{} }) orelse return null;
    e.preset_list = ib.NewObjectTagList(null, lv.LISTVIEW_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_PRESET),
        pair(gc.GA_RelVerify, 1),
        pair(lv.LISTVIEW_Labels, @intFromPtr(&e.presets)),
        pair(lv.LISTVIEW_ShowSelected, 1),
        .{},
    }) orelse return null;
    e.about = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Markup, 1),
        pair(tx.TEXT_Wrap, 1),
        pair(gc.GA_Width, 220),
        pair(tx.TEXT_Text, @intFromPtr("Pick a look from the list. Until you pick one, the look in use now stays as it is.")),
        .{},
    }) orelse return null;
    const shown = column(ib, "Looks like", &.{ e.preview[4], e.preview[5], e.preview[6], e.preview[7] }, &.{ null, "A box", null, null }) orelse return null;
    const right = column(ib, null, &.{ e.about, shown }, &.{}) orelse return null;
    pages[page_style] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 8),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(e.preset_list)),
        pair(lg.CHILDA_MinWidth, 160),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(right)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.CHILDA_Align, lg.CALIGN_TOP),
        .{},
    }) orelse return null;

    // The colours page: a field and a button for each pen, in two groups.
    var pen_rows: [sc.NUMDRIPENS]?*Object = undefined;
    for (0..sc.NUMDRIPENS) |pen| {
        var text: [8:0]u8 = @splat(0);
        _ = e.penText(pen, &text);
        e.pen_looks[pen] = buttonLooks(e.penColour(pen));
        e.pen_fields[pen] = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_PEN_FIELD + pen),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Width, 80),
            pair(gc.STRINGA_TextVal, @intFromPtr(&text)),
            pair(gc.STRINGA_MaxChars, 8),
            .{},
        }) orelse return null;
        e.pen_buttons[pen] = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr("Pick...")),
            pair(gc.GA_ID, ID_PEN_PICK + pen),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Style, @intFromPtr(&e.pen_looks[pen])),
            .{},
        }) orelse return null;
        pen_rows[pen] = row(ib, &.{ e.pen_fields[pen], e.pen_buttons[pen] });
    }
    const half = sc.NUMDRIPENS / 2;
    const drawing = column(ib, "Lines and fills", pen_rows[0..half], pen_labels[0..half]) orelse return null;
    const ground = column(ib, "Text, ground and bar", pen_rows[half..], pen_labels[half..]) orelse return null;
    const groups = row(ib, &.{ drawing, ground }) orelse return null;
    const note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("Every screen without colours of its own draws in these. Dim text left empty is mixed from Text and Background. Save or Use puts them in force.")),
        .{},
    }) orelse return null;
    const builtin = row(ib, &.{button(ib, "_Built-in colours", ID_BUILTIN)}) orelse return null;
    pages[page_colours] = column(ib, null, &.{ groups, note, builtin }, &.{}) orelse return null;

    // The fonts page.
    const font_titles = [font_file.which_names.len][*:0]const u8{
        "Font of screens' bars and menus",
        "Font of windows and gadgets",
        "Font of consoles (fixed-width)",
        "Font of the desktop's icons",
        "Font of documents (Markdown)",
        "Font of code in documents and of plain text",
    };
    for (&e.fonts, 0..) |*o, i| {
        var name: [font_file.value_len:0]u8 = undefined;
        const attr = if (e.fontShown(@enumFromInt(i))) |text| font_file.attrOf(text, &name) else null;
        o.* = ib.NewObjectTagList(null, gfo.GETFONT_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_FONT + i),
            pair(gfo.GETFONT_TitleText, @intFromPtr(font_titles[i])),
            pair(gfo.GETFONT_Name, if (attr) |a| @intFromPtr(a.name) else @intFromPtr(graphics.POSPAZNAME)),
            pair(gfo.GETFONT_Size, if (attr) |a| a.y_size else 16),
            pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
            .{},
        }) orelse return null;
    }
    const system_fonts = column(ib, "The system's fonts", &.{ e.fonts[0], e.fonts[1], e.fonts[2], e.fonts[3] }, &.{ "Sc_reen", "_Windows", "Conso_les", "Ic_ons" }) orelse return null;
    const document_fonts = column(ib, "Documents", &.{ e.fonts[4], e.fonts[5] }, &.{ "_Text", "Co_de" }) orelse return null;
    e.fallbackText();
    e.fallback_field = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_FALLBACK),
        pair(gc.GA_RelVerify, 1),
        pair(gc.STRINGA_TextVal, @intFromPtr(&e.fallback_text)),
        pair(gc.STRINGA_MaxChars, e.fallback_text.len - 1),
        .{},
    }) orelse return null;
    const fallback_fonts = column(ib, "Fallback fonts", &.{e.fallback_field}, &.{"_Families"}) orelse return null;
    e.genericText();
    for (&e.generic_fields, 0..) |*field, which| {
        field.* = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_GENERIC + which),
            pair(gc.GA_RelVerify, 1),
            pair(gc.STRINGA_TextVal, @intFromPtr(&e.generic_text[which])),
            pair(gc.STRINGA_MaxChars, font_file.value_len - 1),
            .{},
        }) orelse return null;
    }
    const generic_fonts = column(ib, "Families a document names", &.{ e.generic_fields[0], e.generic_fields[1], e.generic_fields[2], e.generic_fields[3], e.generic_fields[4], e.generic_fields[5] }, &.{ "_Serif", "Sa_ns-serif", "_Monospace", "C_ursive", "F_antasy", "Mat_hematics" }) orelse return null;
    const generic_note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Markup, 1),
        pair(tx.TEXT_Wrap, 1),
        pair(gc.GA_Width, 220),
        pair(tx.TEXT_Text, @intFromPtr("A document that asks for a serif, a handwriting or another kind of font - an SVG picture's text, a web page's mathematics - is drawn in the family named for it here: serif.font. Left empty, the first three are serif.font, sans.font and mono.font, Mathematics is math.font, and Cursive and Fantasy are none.")),
        .{},
    }) orelse return null;
    const fallback_note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Markup, 1),
        pair(tx.TEXT_Wrap, 1),
        pair(gc.GA_Width, 220),
        pair(tx.TEXT_Text, @intFromPtr("A character the font of a text has no glyph for is looked for in these families, in this order, commas between: sans.font,mono.font. Fonts opened from now on have them; a font in use keeps its own until the system starts again.")),
        .{},
    }) orelse return null;
    e.fonts_status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&e.fonts_status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    pages[page_fonts] = column(ib, null, &.{ system_fonts, document_fonts, fallback_fonts, fallback_note, generic_fonts, generic_note, e.fonts_status }, &.{}) orelse return null;

    // The desktop page.
    var ground_text: [20:0]u8 = @splat(0);
    _ = e.groundText(&ground_text);
    e.ground_looks = buttonLooks(e.groundColour());
    e.ground_field = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_GROUND),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Width, field_width),
        pair(gc.STRINGA_TextVal, @intFromPtr(&ground_text)),
        pair(gc.STRINGA_MaxChars, 17),
        .{},
    }) orelse return null;
    e.ground_button = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        pair(gc.GA_Text, @intFromPtr("Pick...")),
        pair(gc.GA_ID, ID_GROUND_PICK),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Style, @intFromPtr(&e.ground_looks)),
        .{},
    }) orelse return null;
    const ground_row = row(ib, &.{ e.ground_field, e.ground_button }) orelse return null;
    // The picture's name as the field shows it: its drawer and its own.
    var drawer: [anvil_file.picture_max + 1]u8 = @splat(0);
    var own: [anvil_file.picture_max + 1]u8 = @splat(0);
    if (e.desktop.pictureName()) |name| {
        var cut: usize = 0;
        for (name, 0..) |c, i| if (c == '/' or c == ':') {
            cut = i + 1;
        };
        @memcpy(drawer[0..cut], name[0..cut]);
        if (cut > 0 and drawer[cut - 1] == '/') drawer[cut - 1] = 0;
        @memcpy(own[0 .. name.len - cut], name[cut..]);
    }
    e.picture = ib.NewObjectTagList(null, gf.GETFILE_CLASS, &[_]TagItem{
        pair(gf.GETFILE_TitleText, @intFromPtr("The desktop's picture")),
        pair(gf.GETFILE_Drawer, @intFromPtr(&drawer)),
        pair(gf.GETFILE_File, @intFromPtr(&own)),
        .{},
    }) orelse return null;
    e.place = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(ch.CHOOSER_Labels, @intFromPtr(&place_labels)),
        pair(ch.CHOOSER_Active, @intFromEnum(e.desktop.place)),
        .{},
    }) orelse return null;
    e.icon_size = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(ig.INTEGER_Min, anvil_file.icon_size_min),
        pair(ig.INTEGER_Max, anvil_file.icon_size_max),
        pair(ig.INTEGER_Step, 8),
        pair(ig.INTEGER_Number, e.desktop.icon_size),
        .{},
    }) orelse return null;
    e.snap = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.desktop.snap)),
        .{},
    }) orelse return null;
    e.view = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(ch.CHOOSER_Labels, @intFromPtr(&view_labels)),
        pair(ch.CHOOSER_Active, @intFromEnum(e.desktop.view)),
        .{},
    }) orelse return null;
    e.new_window = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.desktop.new_window)),
        .{},
    }) orelse return null;
    e.ribbon = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.desktop.ribbon)),
        .{},
    }) orelse return null;
    e.arrange = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.desktop.arrange)),
        .{},
    }) orelse return null;
    const ground_note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("A colour #RRGGBB, or two #top..#bottom shaded down the desktop; empty for the screen's background.")),
        .{},
    }) orelse return null;
    const ground_group = column(ib, "Ground", &.{ ground_row, ground_note, e.picture, e.place }, &.{ "_Ground", null, "P_icture", "Pl_ace" }) orelse return null;
    const icons_group = column(ib, "Icons", &.{ e.icon_size, e.snap, e.arrange, e.view, e.new_window, e.ribbon }, &.{ "Icon si_ze", "Snap _to grid", "Arrange icons as a _drawer is sized", "Drawers' _view", "A _window per drawer", "A _ribbon in each drawer" }) orelse return null;
    pages[page_desktop] = column(ib, null, &.{ ground_group, icons_group }, &.{}) orelse return null;

    // The system page.
    var now: intuition_file.Settings = .{};
    _ = ib.GetPrefs(&[_]TagItem{
        pair(intuition.IPREFS_DoubleClick, @intFromPtr(&now.double_click)),
        pair(intuition.IPREFS_ScreenFontHeight, @intFromPtr(&now.screen_font)),
        pair(intuition.IPREFS_Keyboard, @intFromPtr(&now.keyboard)),
        pair(intuition.IPREFS_OffScreen, @intFromPtr(&now.off_screen)),
        pair(intuition.IPREFS_WideGadgets, @intFromPtr(&now.wide_gadgets)),
        pair(intuition.IPREFS_WindowCorners, @intFromPtr(&now.corners)),
        pair(intuition.IPREFS_WindowShadow, @intFromPtr(&now.shadow)),
        pair(intuition.IPREFS_WindowFade, @intFromPtr(&now.fade)),
        .{},
    });
    // A look switched off is switched on again at the system's own value.
    const born: intuition_file.Settings = .{};
    e.looks = .{
        if (now.corners != 0) now.corners else born.corners,
        if (now.shadow != 0) now.shadow else born.shadow,
        if (now.fade != 0) now.fade else born.fade,
    };
    e.double = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_DOUBLE),
        pair(ig.INTEGER_Min, 100),
        pair(ig.INTEGER_Max, 5000),
        pair(ig.INTEGER_Step, 100),
        pair(ig.INTEGER_Number, now.double_click),
        .{},
    }) orelse return null;
    e.height = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_HEIGHT),
        pair(ig.INTEGER_Min, 6),
        pair(ig.INTEGER_Max, 64),
        pair(ig.INTEGER_Number, now.screen_font),
        .{},
    }) orelse return null;
    e.keyboard = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_KEYBOARD),
        pair(ch.CHOOSER_Labels, @intFromPtr(&keyboard_labels)),
        pair(ch.CHOOSER_Active, @min(now.keyboard, 2)),
        .{},
    }) orelse return null;
    e.off_screen = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_OFFSCREEN),
        pair(cb.CHECKBOX_Checked, now.off_screen),
        .{},
    }) orelse return null;
    e.wide_gadgets = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_WIDE),
        pair(cb.CHECKBOX_Checked, now.wide_gadgets),
        .{},
    }) orelse return null;
    e.corners = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_CORNERS),
        pair(cb.CHECKBOX_Checked, @intFromBool(now.corners != 0)),
        .{},
    }) orelse return null;
    e.shadow = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_SHADOW),
        pair(cb.CHECKBOX_Checked, @intFromBool(now.shadow != 0)),
        .{},
    }) orelse return null;
    e.fade = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_FADE),
        pair(cb.CHECKBOX_Checked, @intFromBool(now.fade != 0)),
        .{},
    }) orelse return null;
    pages[page_system] = column(ib, "intuition", &.{ e.double, e.height, e.keyboard, e.off_screen, e.wide_gadgets, e.corners, e.shadow, e.fade }, &.{ "_Double-click ms", "Screen _font rows", "_Keyboard on screen", "Windows past _edges", "Wide title bar gadgets", "Round window co_rners", "Window _shadows", "Windows fade _in and out" }) orelse return null;

    // The sound page: the outputs beside the beep.
    var output_gadgets: [max_rows + 1]?*Object = undefined;
    var output_labels: [max_rows + 1]?[*:0]const u8 = undefined;
    var output_count: usize = 0;
    if (e.control == null or e.row_count == 0) {
        output_gadgets[0] = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Wrap, 1),
            pair(gc.GA_Width, 160),
            pair(tx.TEXT_Text, @intFromPtr(@as([*:0]const u8, if (e.control == null) "This machine has no sound." else "No output is plugged in."))),
            .{},
        }) orelse return null;
        output_labels[0] = null;
        output_count = 1;
    } else {
        e.prefer = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_PREFER),
            pair(gc.GA_RelVerify, 1),
            pair(ch.CHOOSER_Labels, @intFromPtr(&e.prefer_labels)),
            pair(ch.CHOOSER_Active, e.preferChoice()),
            .{},
        }) orelse return null;
        output_gadgets[0] = e.prefer;
        output_labels[0] = "Preferred";
        output_count = 1;
        for (0..e.row_count) |row_at| {
            e.volume_sliders[row_at] = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
                pair(gc.GA_ID, ID_OUT_VOLUME + row_at),
                pair(gc.GA_RelVerify, 1),
                pair(sl.SLIDER_Max, 100),
                pair(sl.SLIDER_Level, e.audio.outputs[e.rows[row_at]].volume),
                pair(sl.SLIDER_LevelFormat, @intFromPtr("%ld%%")),
                pair(sl.SLIDER_MaxLevelLen, 4),
                pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
                pair(gc.GA_Width, 100),
                .{},
            }) orelse return null;
            output_gadgets[output_count] = e.volume_sliders[row_at];
            output_labels[output_count] = &e.row_labels[row_at];
            output_count += 1;
        }
    }
    const volumes_group = column(ib, "Outputs and their volumes", output_gadgets[0..output_count], output_labels[0..output_count]) orelse return null;
    // The equalizer under the volumes, when there is an output to show.
    const outputs_group = if (e.control != null and e.row_count != 0) group: {
        const equalizer = buildEqualizer(e) orelse return null;
        break :group column(ib, null, &.{ volumes_group, equalizer }, &.{}) orelse return null;
    } else volumes_group;
    e.flash = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, e.beep.flash),
        .{},
    }) orelse return null;
    e.beep_sound = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_BEEP_SOUND),
        pair(ch.CHOOSER_Labels, @intFromPtr(&beep_sound_labels)),
        pair(ch.CHOOSER_Active, @min(e.beep.sound, sound_file.SOUND_SAMPLE)),
        .{},
    }) orelse return null;
    e.beep_volume = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
        pair(sl.SLIDER_Min, 1),
        pair(sl.SLIDER_Max, 100),
        pair(sl.SLIDER_Level, e.beep.volume),
        pair(sl.SLIDER_LevelFormat, @intFromPtr("%ld%%")),
        pair(sl.SLIDER_MaxLevelLen, 4),
        pair(gc.GA_Width, 100),
        .{},
    }) orelse return null;
    e.tone = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(ig.INTEGER_Min, 100),
        pair(ig.INTEGER_Max, 8000),
        pair(ig.INTEGER_Step, 10),
        pair(ig.INTEGER_Number, e.beep.tone),
        .{},
    }) orelse return null;
    e.duration = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(ig.INTEGER_Min, 10),
        pair(ig.INTEGER_Max, 1000),
        pair(ig.INTEGER_Step, 10),
        pair(ig.INTEGER_Number, e.beep.duration),
        .{},
    }) orelse return null;
    // The sound file's name as the field shows it: its drawer and its own.
    var sample_drawer: [sound_file.sample_len + 1]u8 = @splat(0);
    var sample_own: [sound_file.sample_len + 1]u8 = @splat(0);
    const sample_name = std_span(&e.beep.sample);
    var sample_cut: usize = 0;
    for (sample_name, 0..) |c, i| if (c == '/' or c == ':') {
        sample_cut = i + 1;
    };
    @memcpy(sample_drawer[0..sample_cut], sample_name[0..sample_cut]);
    if (sample_cut > 0 and sample_drawer[sample_cut - 1] == '/') sample_drawer[sample_cut - 1] = 0;
    @memcpy(sample_own[0 .. sample_name.len - sample_cut], sample_name[sample_cut..]);
    e.sample = ib.NewObjectTagList(null, gf.GETFILE_CLASS, &[_]TagItem{
        pair(gf.GETFILE_TitleText, @intFromPtr("The beep's sound")),
        pair(gf.GETFILE_Drawer, @intFromPtr(@as([*]const u8, if (sample_drawer[0] != 0) &sample_drawer else "SYS:"))),
        pair(gf.GETFILE_File, @intFromPtr(&sample_own)),
        .{},
    }) orelse return null;
    const test_row = row(ib, &.{button(ib, "Test", ID_TEST)}) orelse return null;
    const beep_group = column(ib, "Beep", &.{ e.flash, e.beep_sound, e.beep_volume, e.tone, e.duration, e.sample, test_row }, &.{ "Flash the display", "Sound", "Volume", "Tone Hz", "Length ms", "Sound file", null }) orelse return null;
    e.sound_status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&e.sound_status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    const sound_groups = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(outputs_group)),
        pair(lg.CHILDA_Align, lg.CALIGN_TOP),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(beep_group)),
        pair(lg.CHILDA_Align, lg.CALIGN_TOP),
        .{},
    }) orelse return null;
    pages[page_sound] = column(ib, null, &.{ sound_groups, e.sound_status }, &.{}) orelse return null;
    pages[page_region] = buildRegion(e) orelse return null;
    pages[page_dock] = buildDock(e) orelse return null;
    pages[page_update] = buildUpdate(e) orelse return null;
    pages[page_captions] = buildCaptions(e) orelse return null;

    e.tabs = ib.NewObjectTagList(null, ct.CLICKTAB_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_TABS),
        pair(ct.CLICKTAB_Labels, @intFromPtr(&tab_names)),
        .{},
    }) orelse return null;
    const book = ib.NewObjectTagList(null, pgc.PAGE_CLASS, &[_]TagItem{
        pair(pgc.PAGE_Pages, @intFromPtr(&pages)),
        pair(pgc.PAGE_Tabs, @intFromPtr(e.tabs)),
        pair(pgc.PAGE_Current, e.page),
        .{},
    }) orelse return null;
    e.book = book;
    const buttons = row(ib, &.{
        button(ib, "_Save", ID_SAVE),
        button(ib, "_Use", ID_USE),
        button(ib, "_Cancel", ID_CANCEL),
    }) orelse return null;
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(book)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(buttons)),
        pair(lg.CHILDA_WeightHeight, 0),
        .{},
    });
}

/// The dock page, apart from `build` so that its tag lists take a frame
/// of their own.
noinline fn buildDock(e: *Editor) ?*Object {
    const ib = e.ib;
    e.dock_edge = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(ch.CHOOSER_Labels, @intFromPtr(&edge_labels)),
        pair(ch.CHOOSER_Active, @intFromEnum(e.dock.edge)),
        .{},
    }) orelse return null;
    e.dock_size = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(ig.INTEGER_Min, dock_file.icon_size_min),
        pair(ig.INTEGER_Max, dock_file.icon_size_max),
        pair(ig.INTEGER_Step, 8),
        pair(ig.INTEGER_Number, e.dock.icon_size),
        .{},
    }) orelse return null;
    e.dock_labels = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(ch.CHOOSER_Labels, @intFromPtr(&dock_label_labels)),
        pair(ch.CHOOSER_Active, @intFromEnum(e.dock.labels)),
        .{},
    }) orelse return null;
    e.dock_hide = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.dock.hide)),
        .{},
    }) orelse return null;
    e.dock_windows = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.dock.windows)),
        .{},
    }) orelse return null;
    var gadgets: [8]?*Object = .{ e.dock_edge, e.dock_size, e.dock_labels, e.dock_hide, e.dock_windows, null, null, null };
    var labels: [8]?[*:0]const u8 = .{ "_Edge", "Icon si_ze", "_Names", "_Hide when the pointer leaves", "Show the open _windows", null, null, null };
    var count: usize = 5;
    if (dock_big_machine) {
        e.dock_magnify = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
            pair(cb.CHECKBOX_Checked, @intFromBool(e.dock.magnify != 0)),
            .{},
        }) orelse return null;
        // Not magnified, the size offered is half as much again.
        const grow = if (e.dock.magnify != 0) e.dock.magnify else @min(e.dock.icon_size * 3 / 2, dock_file.icon_size_max);
        e.dock_grow = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
            pair(ig.INTEGER_Min, dock_file.icon_size_min),
            pair(ig.INTEGER_Max, dock_file.icon_size_max),
            pair(ig.INTEGER_Step, 8),
            pair(ig.INTEGER_Number, grow),
            .{},
        }) orelse return null;
        e.dock_start = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
            pair(cb.CHECKBOX_Checked, @intFromBool(e.dock_starts)),
            .{},
        }) orelse return null;
        gadgets[5..8].* = .{ e.dock_magnify, e.dock_grow, e.dock_start };
        labels[5..8].* = .{ "_Magnify under the pointer", "Magnified _to", "Start with the des_ktop" };
        count = 8;
    }
    const group = column(ib, "Dock", gadgets[0..count], labels[0..count]) orelse return null;
    const note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("Its entries are changed on the dock itself: an icon let go on it is put in, an entry dragged off it taken off.")),
        .{},
    }) orelse return null;
    e.dock_status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&e.dock_status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    return column(ib, null, &.{ group, note, e.dock_status }, &.{});
}

/// The update page, apart from `build` as the dock's is: where a newer
/// system is looked for, and what is done about one.
noinline fn buildUpdate(e: *Editor) ?*Object {
    const ib = e.ib;
    const source = update_file.sourceText(&e.update);
    @memcpy(e.update_source_text[0..source.len], source);
    e.update_source_text[source.len] = 0;
    e.update_source = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.STRINGA_TextVal, @intFromPtr(&e.update_source_text)),
        pair(gc.STRINGA_MaxChars, e.update_source_text.len - 1),
        .{},
    }) orelse return null;
    e.update_at_start = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.update.at_start)),
        .{},
    }) orelse return null;
    e.update_apply = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.update.apply)),
        .{},
    }) orelse return null;
    e.update_boot = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(cb.CHECKBOX_Checked, @intFromBool(e.update.boot)),
        .{},
    }) orelse return null;
    const group = column(ib, "A newer system", &.{
        e.update_source,
        e.update_at_start,
        e.update_apply,
        e.update_boot,
    }, &.{
        "_Where to look",
        "_Look at every start",
        "Write what is found without _asking",
        "The _kernel with it",
    }) orelse return null;
    const note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("Where to look is a release package: a path - a stick, a share, a second disk - or an http address. Empty, the one this system was installed from is used. What is found is said on the desktop; C:Update is what does the work, and what it takes from a package is only what differs.")),
        .{},
    }) orelse return null;
    return column(ib, null, &.{ group, note }, &.{});
}

/// The captions page, apart from `build` as the dock's is: the size,
/// the family, the colours each with its opacity, the edge; a preview
/// of the colours, and what it does.
noinline fn buildCaptions(e: *Editor) ?*Object {
    const ib = e.ib;
    const c = &e.captions;
    e.cap_size = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_CAP_SIZE),
        pair(gc.GA_RelVerify, 1),
        pair(ig.INTEGER_Min, captions_file.size_min),
        pair(ig.INTEGER_Max, captions_file.size_max),
        pair(ig.INTEGER_Step, 25),
        pair(ig.INTEGER_Number, if (c.size == 0) 100 else c.size),
        .{},
    }) orelse return null;
    const family = c.fontName();
    @memcpy(e.cap_font_text[0..family.len], family);
    e.cap_font = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_CAP_FONT),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Width, field_width),
        pair(gc.STRINGA_TextVal, @intFromPtr(&e.cap_font_text)),
        pair(gc.STRINGA_MaxChars, captions_file.font_len + 1),
        .{},
    }) orelse return null;
    const opacities = [caption_colours]u32{ c.text_opacity, c.background_opacity, c.window_opacity };
    var rows: [caption_colours]*Object = undefined;
    for (0..caption_colours) |which| {
        var text: [8:0]u8 = @splat(0);
        const colour = e.capColour(which);
        if (colour) |v| _ = colourText(&text, v);
        e.cap_looks[which] = buttonLooks(colour orelse caption_defaults[which]);
        e.cap_fields[which] = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_CAP_COLOUR + which),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Width, field_width),
            pair(gc.STRINGA_TextVal, @intFromPtr(&text)),
            pair(gc.STRINGA_MaxChars, 8),
            .{},
        }) orelse return null;
        e.cap_buttons[which] = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr("Pick...")),
            pair(gc.GA_ID, ID_CAP_PICK + which),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Style, @intFromPtr(&e.cap_looks[which])),
            .{},
        }) orelse return null;
        rows[which] = row(ib, &.{ e.cap_fields[which], e.cap_buttons[which] }) orelse return null;
        e.cap_opacity[which] = ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_CAP_OPACITY + which),
            pair(gc.GA_RelVerify, 1),
            pair(ig.INTEGER_Min, 0),
            pair(ig.INTEGER_Max, 100),
            pair(ig.INTEGER_Step, 10),
            pair(ig.INTEGER_Number, @min(opacities[which], 100)),
            .{},
        }) orelse return null;
    }
    e.cap_edge = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_CAP_EDGE),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&caption_edge_labels)),
        pair(ch.CHOOSER_Active, @intFromEnum(c.edge)),
        .{},
    }) orelse return null;
    const group = column(ib, "Captions and subtitles", &.{
        e.cap_size,
        e.cap_font,
        rows[0],
        e.cap_opacity[0],
        e.cap_edge,
        rows[1],
        e.cap_opacity[1],
        rows[2],
        e.cap_opacity[2],
    }, &.{
        "Text si_ze (%)",
        "_Font",
        "_Text colour",
        "Text _opacity (%)",
        "_Edge",
        "_Background",
        "Background o_pacity (%)",
        "_Window",
        "Window opac_ity (%)",
    }) orelse return null;
    // Chrome's preview: its sentence at the size, in the colours, the
    // family and the edge, in a box that holds it at the largest - made
    // as large as the box once the window gives it one.
    e.cap_preview = ib.NewObjectTagList(null, cv.CANVAS_CLASS, &[_]TagItem{
        pair(cv.CANVAS_Width, caption_preview_width),
        pair(cv.CANVAS_Height, caption_preview_rows + 16),
        .{},
    }) orelse return null;
    e.showCaptionPreview();
    const preview = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(e.cap_preview)),
        pair(lg.CHILDA_MinHeight, caption_preview_rows + 16),
        .{},
    }) orelse return null;
    const note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("Over what a page gives the captions and subtitles of its films, as a browser's caption settings are. A field left empty, and a size of 100%, leave the page's own; an opacity counts with its colour alone. Pages shown now change at once, and pages opened from then on show them.")),
        .{},
    }) orelse return null;
    return column(ib, null, &.{ group, preview, note }, &.{});
}

/// The region page, apart from `build` as the dock's is: the countries,
/// the languages there are and those picked, a list each; the zone; how
/// it looks; and the line that says what was refused.
noinline fn buildRegion(e: *Editor) ?*Object {
    const ib = e.ib;
    const country_at = e.countryIndex();
    e.country_list = ib.NewObjectTagList(null, lv.LISTVIEW_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_COUNTRY),
        pair(gc.GA_RelVerify, 1),
        pair(lv.LISTVIEW_Labels, @intFromPtr(&e.countries)),
        pair(lv.LISTVIEW_ShowSelected, 1),
        pair(lv.LISTVIEW_Selected, country_at),
        pair(lv.LISTVIEW_MakeVisible, if (country_at == lv.LISTVIEW_NONE) 0 else country_at),
        .{},
    }) orelse return null;
    e.language_list = ib.NewObjectTagList(null, lv.LISTVIEW_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_LANGUAGE),
        pair(gc.GA_RelVerify, 1),
        pair(lv.LISTVIEW_Labels, @intFromPtr(&e.languages)),
        .{},
    }) orelse return null;
    e.fillPicked();
    e.picked_list = ib.NewObjectTagList(null, lv.LISTVIEW_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_PICKED),
        pair(gc.GA_RelVerify, 1),
        pair(lv.LISTVIEW_Labels, @intFromPtr(&e.picked)),
        pair(lv.LISTVIEW_ShowSelected, 1),
        .{},
    }) orelse return null;
    // Under it what is done with the line picked, none at first, and
    // Clear.
    const picked_buttons = [_]struct { made: **Object, label: [*:0]const u8, id: u32, ghosted: bool }{
        .{ .made = &e.picked_up, .label = "U_p", .id = ID_PICKED_UP, .ghosted = true },
        .{ .made = &e.picked_down, .label = "_Down", .id = ID_PICKED_DOWN, .ghosted = true },
        .{ .made = &e.picked_remove, .label = "Re_move", .id = ID_PICKED_REMOVE, .ghosted = true },
        .{ .made = &e.clear_languages, .label = "C_lear", .id = ID_CLEAR, .ghosted = e.region.language_count == 0 },
    };
    var buttons: [picked_buttons.len]?*Object = undefined;
    for (picked_buttons, 0..) |spec, i| {
        spec.made.* = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr(spec.label)),
            pair(gc.GA_ID, spec.id),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Disabled, @intFromBool(spec.ghosted)),
            .{},
        }) orelse return null;
        buttons[i] = spec.made.*;
    }
    const button_row = row(ib, &buttons) orelse return null;
    var lists: [3]?*Object = undefined;
    const titles = [3][*:0]const u8{ "Country", "Languages", "Preferred, in order" };
    const views = [3]*Object{ e.country_list, e.language_list, e.picked_list };
    for (views, titles, 0..) |view, title, i| {
        lists[i] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
            pair(lg.LAYOUTA_FrameTitle, @intFromPtr(title)),
            pair(lg.LAYOUTA_Margin, 6),
            pair(lg.LAYOUTA_Spacing, 3),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(view)),
            pair(lg.CHILDA_MinWidth, 130),
            pair(lg.CHILDA_MinHeight, 110),
            if (i == 2) pair(lg.LAYOUTA_AddChild, @intFromPtr(button_row)) else .{},
            if (i == 2) pair(lg.CHILDA_WeightHeight, 0) else .{},
            .{},
        }) orelse return null;
    }
    const all_lists = row(ib, &lists) orelse return null;
    const note = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Wrap, 1),
        pair(tx.TEXT_Text, @intFromPtr("A language picked goes on the preferred list, after those on it: texts are in the first that has them, and with none there in the country's own. Up, Down and Remove act on the one picked on that list.")),
        .{},
    }) orelse return null;

    e.zone_chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_ZONE),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&zone_labels)),
        pair(ch.CHOOSER_Active, e.zoneChoice()),
        .{},
    }) orelse return null;
    e.zone_field = ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_ZONE_RULE),
        pair(gc.GA_RelVerify, 1),
        pair(gc.STRINGA_TextVal, @intFromPtr(&e.zone_rule)),
        pair(gc.STRINGA_MaxChars, e.zone_rule.len - 1),
        .{},
    }) orelse return null;
    e.keymap_chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_KEYMAP),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&e.keymap_labels)),
        pair(ch.CHOOSER_Active, e.keymapChoice()),
        .{},
    }) orelse return null;
    const zone_group = column(ib, "Time zone and keyboard", &.{ e.zone_chooser, e.zone_field, e.keymap_chooser }, &.{ "_Zone", "_Rule", "_Keymap" }) orelse return null;
    for (&e.samples, 0..) |*sample, i| {
        sample.* = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Text, @intFromPtr(&e.sample_texts[i])),
            pair(tx.TEXT_Clipped, 1),
            pair(gc.GA_Width, 220),
            .{},
        }) orelse return null;
    }
    const sample_group = column(ib, "Looks like", &.{ e.samples[0], e.samples[1], e.samples[2], e.samples[3] }, &.{ "Date", "Time", "Number", "Money" }) orelse return null;
    const lower = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(zone_group)),
        pair(lg.CHILDA_Align, lg.CALIGN_TOP),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(sample_group)),
        pair(lg.CHILDA_Align, lg.CALIGN_TOP),
        .{},
    }) orelse return null;
    e.region_status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&e.region_status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    e.showSample();
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Spacing, 3),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(all_lists)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(note)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(lower)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(e.region_status)),
        pair(lg.CHILDA_WeightHeight, 0),
        .{},
    });
}

fn stringField(ib: *IntuitionBase, key: style_file.Key) ?*Object {
    return ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_FIELD + @intFromEnum(key)),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Width, field_width),
        pair(gc.STRINGA_MaxChars, style_file.value_len - 1),
        .{},
    });
}

/// How wide a style field is: room for `#FAFBFC..#D8DCE2`.
const field_width = 150;

/// A band's dB as its value shows it: +4, 0, -12.
fn dbText(into: *[4:0]u8, db: i8) void {
    var n: usize = 0;
    if (db != 0) {
        into[0] = if (db > 0) '+' else '-';
        n = 1;
    }
    const size: u8 = @abs(db);
    if (size >= 10) {
        into[n] = '0' + size / 10;
        n += 1;
    }
    into[n] = '0' + size % 10;
    into[n + 1] = 0;
}

/// The sound page's equalizer: the output it shows, for each band its dB,
/// its slider and its frequency - a column each in a grid - and the
/// presets and Flat;
/// null, with nothing of it left made, when something could not be. A
/// device without an equalizer has it ghosted. Never inlined, as `build`.
noinline fn buildEqualizer(e: *Editor) ?*Object {
    const ib = e.ib;
    const ghosted = if (e.control) |*control| !control.hasEqualizer() else true;
    const bands = &e.eqOutput().bands;
    var cells: [3 * band_count]?*Object = @splat(null);
    for (0..band_count) |band| {
        dbText(&e.value_texts[band], bands[band]);
        cells[band] = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Text, @intFromPtr(&e.value_texts[band])),
            pair(tx.TEXT_Justification, tx.TEXT_JUSTIFY_CENTER),
            .{},
        });
        cells[band_count + band] = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_BAND + band),
            pair(gc.GA_RelVerify, 1),
            pair(gc.GA_Disabled, @intFromBool(ghosted)),
            pair(pg.PGA_Freedom, pg.FREEVERT),
            pair(sl.SLIDER_Min, @bitCast(@as(isize, -audio.AUDIO_EQ_RANGE))),
            pair(sl.SLIDER_Max, audio.AUDIO_EQ_RANGE),
            pair(sl.SLIDER_Level, @bitCast(@as(isize, bands[band]))),
            pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
            .{},
        });
        cells[2 * band_count + band] = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Text, @intFromPtr(audiocontrol.band_labels[band])),
            pair(tx.TEXT_Justification, tx.TEXT_JUSTIFY_CENTER),
            .{},
        });
    }
    const chooser = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_EQ_OUTPUT),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(&e.eq_labels)),
        pair(ch.CHOOSER_Active, e.eq_row),
        .{},
    });
    const preset = ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_EQ_PRESET),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Disabled, @intFromBool(ghosted)),
        pair(ch.CHOOSER_Labels, @intFromPtr(&audiocontrol.preset_labels)),
        pair(ch.CHOOSER_Active, audiocontrol.presetOf(bands)),
        .{},
    });
    const flat = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        pair(gc.GA_Text, @intFromPtr("Flat")),
        pair(gc.GA_ID, ID_EQ_FLAT),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Disabled, @intFromBool(ghosted)),
        .{},
    });
    const whole = for (cells) |cell| {
        if (cell == null) break false;
    } else chooser != null and preset != null and flat != null;
    if (!whole) {
        for (cells) |cell| if (cell) |made| ib.DisposeObject(made);
        if (chooser) |made| ib.DisposeObject(made);
        if (preset) |made| ib.DisposeObject(made);
        if (flat) |made| ib.DisposeObject(made);
        return null;
    }
    // The presets and Flat in a row under the bands.
    const bottom = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(preset.?)),
        pair(lg.CHILDA_Label, @intFromPtr("Preset")),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(flat.?)),
        pair(lg.CHILDA_WeightWidth, 0),
        pair(lg.CHILDA_MinWidth, 64),
        .{},
    }) orelse {
        for (cells) |cell| ib.DisposeObject(cell.?);
        ib.DisposeObject(chooser.?);
        ib.DisposeObject(preset.?);
        ib.DisposeObject(flat.?);
        return null;
    };
    var tags: [3 * band_count + 4]TagItem = undefined;
    tags[0] = pair(lg.LAYOUTA_Orientation, lg.LORIENT_GRID);
    tags[1] = pair(lg.LAYOUTA_Columns, band_count);
    tags[2] = pair(lg.LAYOUTA_Spacing, 4);
    for (cells, 3..) |cell, at| tags[at] = pair(lg.LAYOUTA_AddChild, @intFromPtr(cell.?));
    tags[tags.len - 1] = .{};
    const grid = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &tags) orelse {
        for (cells) |cell| ib.DisposeObject(cell.?);
        ib.DisposeObject(chooser.?);
        ib.DisposeObject(bottom);
        return null;
    };
    const group = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_FrameTitle, @intFromPtr("Equalizer")),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 4),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(chooser.?)),
        pair(lg.CHILDA_Label, @intFromPtr("Output")),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(grid)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(bottom)),
        pair(lg.CHILDA_WeightHeight, 0),
        .{},
    }) orelse {
        ib.DisposeObject(grid);
        ib.DisposeObject(chooser.?);
        ib.DisposeObject(bottom);
        return null;
    };
    for (0..band_count) |band| {
        e.band_values[band] = cells[band].?;
        e.band_sliders[band] = cells[band_count + band].?;
    }
    e.eq_output = chooser.?;
    e.eq_preset = preset.?;
    e.preset_shown = audiocontrol.presetOf(bands);
    e.eq_flat = flat.?;
    return group;
}

fn button(ib: *IntuitionBase, label: [*:0]const u8, id: usize) ?*Object {
    return ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        pair(gc.GA_Text, @intFromPtr(label)),
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        .{},
    });
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [1]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    var first_page: usize = 0;
    if (argv[arg_page] != 0) {
        const name: [*:0]const u8 = @ptrFromInt(argv[arg_page]);
        first_page = for (tab_names, 0..) |tab, i| {
            if (sameWord(name, tab.?)) break i;
        } else {
            _ = Printf(dl, MSG_BADPAGE, .{COMMAND_NAME});
            return dos.RETURN_ERROR;
        };
    }
    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{intuition.INTUITIONNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const ib: *IntuitionBase = @ptrCast(int_lib);
    const util_lib = sys.OpenLibrary(sdk.utility.UTILITYNAME, 1) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{sdk.utility.UTILITYNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(util_lib);

    const wanted = [_][*:0]const u8{
        ct.CLICKTAB_LIBRARY, pgc.PAGE_LIBRARY,  ch.CHOOSER_LIBRARY,  st.STRING_LIBRARY,
        ig.INTEGER_LIBRARY,  tx.TEXT_LIBRARY,   gfo.GETFONT_LIBRARY, gf.GETFILE_LIBRARY,
        cb.CHECKBOX_LIBRARY, sl.SLIDER_LIBRARY, lv.LISTVIEW_LIBRARY, gs.GRAD_LIBRARY,
        cv.CANVAS_LIBRARY,   cw.WHEEL_LIBRARY,
    };
    var libraries: [wanted.len]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    for (wanted, 0..) |name, i| {
        libraries[i] = sys.OpenLibrary(name, 0) orelse {
            _ = Printf(dl, MSG_NOLIBRARY, .{name});
            return dos.RETURN_FAIL;
        };
    }

    const memory = sys.AllocVec(@sizeOf(Editor), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const e: *Editor = @ptrCast(@alignCast(memory));
    // The wheel's library, last, is also where its conversions are.
    e.* = .{ .ib = ib, .dl = dl, .ub = @ptrCast(util_lib), .sys = sys, .wheel_base = @ptrCast(libraries[wanted.len - 1]), .page = first_page };
    // The captions' preview is drawn with graphics.library, in a font
    // diskfont.library opens where there is one.
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0);
    defer sys.CloseLibrary(gfx_lib);
    const font_lib = sys.OpenLibrary(diskfont.DISKFONTNAME, 0);
    defer sys.CloseLibrary(font_lib);
    e.gb = @ptrCast(gfx_lib);
    e.df = @ptrCast(font_lib);
    defer if (e.cap_font_open) |font| e.gb.?.CloseFont(font);

    // What is in force now: the files in ENV:, each read whole.
    if (prefs.loadWhole(sys, dl, style_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        e.model.load(e.ub, text);
    }
    if (prefs.loadWhole(sys, dl, font_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        if (prefs.firstLine(text)) |line| _ = font_file.parse(e.ub, line, &e.font_line);
    }
    if (prefs.loadWhole(sys, dl, anvil_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var desktop: anvil_file.Settings = .{};
        if (prefs.firstLine(text)) |line| if (anvil_file.parse(e.ub, line, &desktop) == null) {
            e.desktop = desktop;
        };
    }

    if (prefs.loadWhole(sys, dl, dock_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var dock: dock_file.Settings = .{};
        if (prefs.firstLine(text)) |line| if (dock_file.parse(e.ub, line, &dock) == null) {
            e.dock = dock;
        };
    }
    e.dock_starts = dock_big_machine and exists(dl, dock_places[1][0]);

    if (prefs.loadWhole(sys, dl, update_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var newer: update_file.Settings = .{};
        if (prefs.firstLine(text)) |line| if (update_file.parse(e.ub, line, &newer) == null) {
            e.update = newer;
        };
    }

    if (prefs.loadWhole(sys, dl, captions_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var captions: captions_file.Settings = .{};
        if (prefs.firstLine(text)) |line| if (captions_file.parse(e.ub, line, &captions) == null) {
            e.captions = captions;
        };
    }

    // The system's pens: as intuition has them - the dim text 0 while it
    // is mixed - and as the file says.
    _ = ib.GetPrefs(&[_]TagItem{ pair(intuition.IPREFS_Pens, @intFromPtr(&e.pens)), .{} });
    if (prefs.loadWhole(sys, dl, palette_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var palette = palette_file.Palette{ .pens = e.pens };
        if (prefs.firstLine(text)) |line| if (palette_file.parse(e.ub, line, &palette) == null) {
            e.pens = palette.pens;
        };
    }

    if (prefs.loadWhole(sys, dl, sound_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var beep: sound_file.Settings = .{};
        if (prefs.firstLine(text)) |line| if (sound_file.parse(e.ub, line, &beep) == null) {
            e.beep = beep;
        };
    }
    e.control = audiocontrol.Control.open(sys);
    defer e.closeSound();
    e.readAudio();

    // The region: the country and the languages, the zone, and what
    // there is to pick from.
    if (prefs.loadWhole(sys, dl, locale_file.ENV_FILE)) |text| {
        defer sys.FreeVec(text.ptr);
        var region: locale_file.Settings = .{};
        if (locale_file.parse(e.ub, text, &region) == null) e.region = region;
    }
    if (prefs.loadWhole(sys, dl, timezone.zone_file)) |text| {
        defer sys.FreeVec(text.ptr);
        if (prefs.firstLine(text)) |line| {
            const rule = trimmed(line);
            if (rule.len < e.zone_rule.len) @memcpy(e.zone_rule[0..rule.len], rule);
        }
    }
    e.readKeymaps();
    e.country_count = e.readNames(locale.countries_dir, ".COUNTRY", null, &e.country_nodes, &e.countries);
    e.language_count = e.readNames(locale.languages_dir, ".LANGUAGE", builtin_language, &e.language_nodes, &e.languages);
    e.markDatesOnly();
    const locale_lib = sys.OpenLibrary(locale.LOCALENAME, 1);
    defer if (locale_lib) |lib| sys.CloseLibrary(lib);
    e.locale_base = @ptrCast(locale_lib);

    e.readPresets();
    const layout = build(e) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        pair(wn.WA_Title, @intFromPtr("Preferences")),
        pair(wn.WA_ScreenTitle, @intFromPtr(SCREEN_TITLE)),
        pair(wn.WA_CloseGadget, 1),
        pair(wn.WA_DragBar, 1),
        pair(wn.WA_DepthGadget, 1),
        pair(wn.WA_Activate, 1),
        pair(wn.WA_IDCMP, wn.IDCMP_IDCMPUPDATE),
        pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    defer ib.DisposeObject(object);
    e.object = object;
    e.showLine();
    e.showPreview();
    if (e.model.skipped != 0) e.say("Some lines of the style file could not be read: they are not kept");

    var open = wc.WmOpen{};
    if (ib.SendMessage(object, @ptrCast(&open)) == 0) {
        _ = Printf(dl, MSG_NOWINDOW, .{});
        return dos.RETURN_FAIL;
    }
    var window_ptr: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, object, &window_ptr);
    const window: *intuition.Window = @ptrFromInt(window_ptr);
    e.window = window;
    e.fitCaptionPreview();

    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    while (true) {
        const got = ib.WaitIMsg(window, exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_WARN;
        while (true) {
            const word = ib.SendMessage(object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => {
                    e.restoreAudio();
                    return dos.RETURN_OK;
                },
                wc.WMHI_GADGETUP => {
                    const id = word & wc.WMHI_GADGETMASK;
                    switch (id) {
                        ID_PART => {
                            e.part = @min(code, style_file.parts.len - 1);
                            e.showLine();
                        },
                        ID_STATE => {
                            e.state = @min(code, style_file.states.len - 1);
                            e.showLine();
                        },
                        ID_BORDER => e.takeChoice(.border, &style_file.borders, code),
                        ID_JOINS => e.takeChoice(.joins, &style_file.joins, code),
                        ID_SAVE, ID_USE => {
                            if (!e.takeZoneRule()) {
                                e.turnTo(page_region);
                                continue;
                            }
                            if (!e.takeFallbacks() or !e.takeGenerics()) {
                                e.turnTo(page_fonts);
                                continue;
                            }
                            const beep = e.beepPrefs();
                            if (beep.sound == sound_file.SOUND_SAMPLE and beep.sample[0] == 0) {
                                e.saySound("A sound file for the beep: pick one, or another sound");
                                continue;
                            }
                            const dock = e.dockPrefs();
                            if (dock.magnify != 0 and dock.magnify <= dock.icon_size) {
                                e.turnTo(page_dock);
                                e.sayDock("Magnified to more pixels than the icon size, or not magnified");
                                continue;
                            }
                            if (e.apply(id == ID_SAVE)) return dos.RETURN_OK;
                            e.say("A file could not be written: see the shell");
                        },
                        ID_CANCEL => {
                            e.restoreAudio();
                            return dos.RETURN_OK;
                        },
                        ID_PREFER => e.takePrefer(code),
                        ID_EQ_OUTPUT => e.takeEqRow(code),
                        ID_EQ_FLAT => e.flattenBands(),
                        ID_EQ_PRESET => e.takePreset(code),
                        ID_TEST => e.testBeep(),
                        ID_PRESET => e.pickPreset(code & ~lv.LISTVIEW_DOUBLE),
                        ID_BUILTIN => e.builtInPens(),
                        ID_GROUND => e.takeGround(),
                        ID_GROUND_PICK => e.pickGround(),
                        ID_COUNTRY => e.takeCountry(code & ~lv.LISTVIEW_DOUBLE),
                        ID_LANGUAGE => e.takeLanguage(code & ~lv.LISTVIEW_DOUBLE),
                        ID_PICKED => e.takePicked(code & ~lv.LISTVIEW_DOUBLE),
                        ID_PICKED_UP => e.movePicked(true),
                        ID_PICKED_DOWN => e.movePicked(false),
                        ID_PICKED_REMOVE => e.removePicked(),
                        ID_CLEAR => e.clearLanguages(),
                        ID_ZONE => e.takeZone(code),
                        ID_ZONE_RULE => _ = e.takeZoneRule(),
                        ID_KEYMAP => e.takeKeymap(code),
                        ID_FALLBACK => _ = e.takeFallbacks(),
                        ID_CAP_SIZE, ID_CAP_FONT, ID_CAP_EDGE => e.showCaptionPreview(),
                        else => if (id >= ID_FIELD and id < ID_FIELD + style_file.key_count) {
                            e.takeField(@enumFromInt(id - ID_FIELD));
                        } else if (id >= ID_PEN_CHOICE and id < ID_PEN_CHOICE + style_file.key_count) {
                            e.takePenChoice(@enumFromInt(id - ID_PEN_CHOICE), code);
                        } else if (id >= ID_PEN_FIELD and id < ID_PEN_FIELD + sc.NUMDRIPENS) {
                            e.takePen(id - ID_PEN_FIELD);
                        } else if (id >= ID_PEN_PICK and id < ID_PEN_PICK + sc.NUMDRIPENS) {
                            e.pickPen(id - ID_PEN_PICK);
                        } else if (id >= ID_OUT_VOLUME and id < ID_OUT_VOLUME + max_rows) {
                            e.takeVolume(id - ID_OUT_VOLUME, code);
                        } else if (id >= ID_BAND and id < ID_BAND + band_count) {
                            e.readBand(id - ID_BAND);
                        } else if (id >= ID_GENERIC and id < ID_GENERIC + font_file.generic_names.len) {
                            _ = e.takeGeneric(@enumFromInt(id - ID_GENERIC));
                        } else if (id >= ID_CAP_COLOUR and id < ID_CAP_COLOUR + caption_colours) {
                            e.takeCapColour(id - ID_CAP_COLOUR);
                        } else if (id >= ID_CAP_PICK and id < ID_CAP_PICK + caption_colours) {
                            e.pickCapColour(id - ID_CAP_PICK);
                        } else if (id >= ID_CAP_OPACITY and id < ID_CAP_OPACITY + caption_colours) {
                            e.showCaptionPreview();
                        },
                    }
                },
                // An output's volume or a band moved, or a font picked in
                // its requester.
                wc.WMHI_IDCMPUPDATE => {
                    var updated: usize = 0;
                    _ = ib.GetAttr(wc.WINDOWA_GadgetID, object, &updated);
                    if (updated >= ID_OUT_VOLUME and updated < ID_OUT_VOLUME + max_rows) {
                        var level: usize = 0;
                        _ = ib.GetAttr(sl.SLIDER_Level, e.volume_sliders[updated - ID_OUT_VOLUME], &level);
                        e.takeVolume(updated - ID_OUT_VOLUME, level);
                        continue;
                    }
                    if (updated >= ID_BAND and updated < ID_BAND + band_count) {
                        e.readBand(updated - ID_BAND);
                        continue;
                    }
                    if (updated == ID_CAP_SIZE or (updated >= ID_CAP_OPACITY and updated < ID_CAP_OPACITY + caption_colours)) {
                        e.showCaptionPreview();
                        continue;
                    }
                    for (e.fonts, 0..) |o, i| {
                        var name: usize = 0;
                        _ = ib.GetAttr(gfo.GETFONT_Name, o, &name);
                        var size: usize = 0;
                        _ = ib.GetAttr(gfo.GETFONT_Size, o, &size);
                        var was: [font_file.value_len:0]u8 = undefined;
                        const before = if (e.fontShown(@enumFromInt(i))) |text| font_file.attrOf(text, &was) else null;
                        const same_font = if (before) |b| name != 0 and sameText(std_span(@ptrFromInt(name)), std_span(b.name)) and b.y_size == size else false;
                        if (!same_font) e.font_picked[i] = true;
                    }
                },
                else => {},
            }
        }
    }
}
