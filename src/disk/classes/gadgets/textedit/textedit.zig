// SPDX-License-Identifier: MIT
//! textedit.gadget: text of many lines, to read and to edit. What a
//! program sees is in sdk/libs/gadgets/textedit.zig; this is how it works.
//!
//! The text and its rows are text.zig's, undo is undo.zig's; this file
//! draws them, takes the keys and the pointer, and keeps the cursor, the
//! selection and the view. The gadget is a field frame of frameiclass's
//! with a scroller.gadget at its right, and one along its bottom when rows
//! do not wrap: both are its own and in no window's list, placed before
//! every message they are handed, their `ICA_TARGET` this gadget. The one
//! at the bottom tells its top as `TEXTEDIT_TopHoriz` (`ICA_MAP`), which
//! is how the two are told apart. Without them (`TEXTEDIT_Scrollers`
//! false) the field is the whole gadget, and scrollers in the window's
//! border reach the view through the same two tags.
//!
//! **What it tells** its target - the cursor's line and column, whether
//! the text changed, and the view - goes out only when one of them is
//! not what was told last (`Told`), so a scroller set from what it hears
//! and telling the gadget back ends there.
//!
//! **Positions.** The cursor and the anchor are positions in the text;
//! what lies between them is selected. A move with Shift held moves the
//! cursor alone, any other moves both. Moving up and down keeps to the
//! column the cursor was last put in by anything else (`goal_x`), so it
//! goes back there past short lines.
//!
//! **The text is UTF-8.** The cursor and the anchor stand where a
//! character starts: the cursor keys step over a cluster
//! (unicode.library's `ClusterEnd`) - a letter with its marks, a syllable
//! whose consonants a virama joins, a sequence a joiner holds together -
//! Delete takes a cluster out and Backspace one character, the one last
//! typed and not the cluster it belongs to. A key's character goes in as
//! its bytes, and a key that sends several characters has them all go in
//! as one edit; a character typed by no key (`IECLASS_CHARACTER`) goes in
//! as a key's does. A wrapped row is never broken inside a cluster, unless
//! the cluster alone is wider than the row.
//!
//! **Drawing** is always the whole gadget, which intuition does aside and
//! puts on in one copy (`support.redraw`), so a change never shows half
//! made. A row is drawn a piece at a time (text.zig), a piece in runs of
//! characters that share a pen, each placed where its piece puts it, so
//! the text, the cursor and the selection agree to the pixel. A mark is
//! drawn with its letter, in its letter's pen. Nothing is drawn past the
//! field: a letter that does not fit whole is left out, and a line feed
//! or a control character takes no room.
//!
//! **The cursor** is a block over the character it stands before and
//! that character's marks, in the
//! fill pen with the character in the fill's text pen, as a console's is,
//! and shows only while the gadget has the keyboard. That is what shows
//! the field is active: its frame is never drawn focused. While text is
//! selected the cursor is a bar two pixels wide in the text pen, at the
//! end of the selection that moves: the selection's ground is in the
//! block's pen, and a block at its end would read as one character more
//! selected than is, or one less. A wrapped row
//! keeps an `n`'s width free at its end, and the view across reaches that
//! far past the widest line, so the block after a row's last character
//! always fits.
//!
//! **The keyboard** is the gadget's from a press in it, or from
//! `ActivateGadget`, until a press elsewhere. The keys a program answers -
//! right Amiga with anything, Control-C, -X and -V, the menu button - end
//! it with `GMR_REUSE`, so the event goes on to the window as though the
//! gadget had not had it.
//!
//! **Line numbers** (`TEXTEDIT_LineNumbers`) stand in a column of their
//! own at the field's left, as wide as the last line's number and three
//! digits at least, so it widens seldom; a line that wraps is numbered on
//! its first row. The text starts after them and a line between, and the
//! rows wrap at what is left of the width.
//!
//! **Widths** come from the window's font, a character at a time
//! (`IntuiTextLength`): the first 256 measured once for each font, the
//! others as the text has them, the last 64 kept (`Wide`); a tab stops
//! every eight spaces. With a font that shapes its text, or falls back
//! to one that does (`TextFont.shapes`), where a position is in its
//! piece, and the position at a place, are asked of graphics for the
//! piece as it is drawn (`TextOffsetToX`, `TextXToOffset`), through a
//! RastPort of the gadget's own that has the font and draws nowhere;
//! the widths still break the rows.
//!
//! **Highlighting** (`TEXTEDIT_HighlightHook`): before a line's first row
//! is drawn its bytes are copied out of the gap buffer, the first
//! `TEHL_MOST` of them, and the hook labels them; the line's other rows
//! use the same labels, and each drawing asks afresh, as the text may
//! have changed in between. The copy and the labels are one block
//! (`Marks`), made when a hook is first given - on the program's task,
//! never while drawing - and kept until the gadget goes. A run of a row
//! then breaks where the pen changes, not only where the selection does.
//! The kinds' colours are two sets, one for a light field and one for a
//! dark, chosen by how bright the field's ground is.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const ic = intuition.imageclass;
const icc = intuition.icclass;
const pg = intuition.propgclass;
const sc = intuition.screens;
const ie = sdk.devices.inputevent;
const gadgets = sdk.gadgets;
const support = gadgets.support;
const sr = gadgets.scroller;
const te = gadgets.textedit;
const KeymapBase = sdk.interface.keymap.KeymapBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const utf8 = utility.utf8;
const Class = classes.Class;
const Object = classes.Object;
const TagItem = utility.TagItem;
const model = @import("text.zig");
const undo = @import("undo.zig");
const Text = model.Text;

/// The library the class is in; its ROM tag is `Library.resident_tag`.
pub const Library = gadgets.ClassLibrary(.{
    .name = te.TEXTEDIT_CLASS,
    .version = 1,
    // 1: the wheel, a third press, indent, line numbers. 2: a press
    // follows the one before by place and time (DoubleTap). 3:
    // highlighting (TEXTEDIT_HighlightHook). 4: TEXTEDIT_CanUndo and
    // TEXTEDIT_CanRedo. 5: the text is UTF-8. 6: a clip is pasted in
    // UTF-8 whatever it was copied in. 7: a mark is drawn with its
    // letter and stepped over with it, and with a font that shapes its
    // text the cursor, the selection and a press are where the letters
    // are drawn. 8: the cursor steps by Unicode's clusters, a row is not
    // broken inside one, a key that sends several characters types them
    // all, and the places in a piece are graphics' too when the font
    // only falls back to one that shapes. 9: the selection's ground and
    // the cursor's block are as wide and as high as their characters'
    // rows, no pixel short, and with text selected the cursor is a bar.
    // 10: a character typed by no key (IECLASS_CHARACTER) goes into the
    // text. 11: clusters and folded case asked of unicode.library.
    .revision = 11,
    .date = "08.12.2026",
    .super = classusr.GADGETCLASS,
    .Instance = Data,
    .dispatch = dispatch,
    .opens = &.{ sr.SCROLLER_LIBRARY, sdk.keymap.KEYMAPNAME },
});
comptime {
    _ = Library;
}

/// Room between the frame and the text at either side.
const text_margin = 3;
const scroll_size = 16;

/// The width of the character at `pos` with its marks, as its row shows
/// them; 0 at the text's end, and for a character that is not drawn or
/// takes no room.
fn clusterWidth(text: *const Text, pos: u32) u32 {
    if (pos >= text.length() or !model.isDrawn(text.charAt(pos).char)) return 0;
    const row = text.rowOf(pos);
    return text.xInRow(row, text.clusterEnd(pos, text.rowEnd(row))) -| text.xInRow(row, pos);
}

/// The cursor's width: a block over the character it stands before, as
/// wide as that character and its marks; before a line feed or a tab, at
/// the end, or before a character that takes no room, as wide as an `n` -
/// a space is too thin to read as a block.
fn cursorWidth(text: *const Text, pos: u32) u32 {
    const width = clusterWidth(text, pos);
    return if (width == 0) cursorRoom(text) else width;
}

/// What the layout asks of the font (`Layout.context`). The widths of
/// the characters past U+00FF, measured as the layout asks for them: the
/// last 64 kept, each with its character in one word - the character in
/// the low 21 bits, the width above - so a reader never sees one without
/// the other. And for a font that shapes its text a RastPort with that
/// font, on one pixel of its own: nothing is drawn through it, graphics
/// is asked the places in a piece with it.
const Wide = struct {
    ib: ?*IntuitionBase = null,
    font: ?*graphics.TextFont = null,
    kept: [64]u32 = @splat(0),
    gb: ?*GraphicsBase = null,
    port: ?*graphics.RastPort = null,
    pixel: u32 = 0,
    surface: sdk.rtg.bitmaps.Surface = undefined,

    const width_shift = 21;

    /// Everything kept forgotten, for the font `font`.
    fn reset(wide: *Wide, base: *gadgets.Base, font: *graphics.TextFont) void {
        const gb = base.graphics_base;
        wide.ib = base.intuition_base;
        wide.font = font;
        wide.kept = @splat(0);
        wide.close();
        if (!font.shapes()) return;
        wide.surface = .{
            .pixels = @ptrCast(&wide.pixel),
            .width = 1,
            .height = 1,
            .pitch = @sizeOf(u32),
            .size_bytes = @sizeOf(u32),
            .format = .rgba32,
        };
        wide.gb = gb;
        wide.port = gb.CreateRastPortTagList(&[_]TagItem{
            .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&wide.surface) },
            .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) },
            .{},
        });
    }

    /// The RastPort let go.
    fn close(wide: *Wide) void {
        if (wide.port) |port| wide.gb.?.FreeRastPort(port);
        wide.port = null;
    }
};

/// `Layout.place`: where in the piece `bytes`, drawn as one, the place
/// before its byte `offset` is.
fn placeShaped(context: ?*anyopaque, bytes: []const u8, offset: u32) u32 {
    const wide: *Wide = @ptrCast(@alignCast(context.?));
    const port = wide.port orelse return 0;
    return @intCast(@max(wide.gb.?.TextOffsetToX(port, bytes.ptr, @intCast(bytes.len), offset), 0));
}

/// `Layout.nearest`: the byte of the piece `bytes` whose place is nearest
/// `x`.
fn nearestShaped(context: ?*anyopaque, bytes: []const u8, x: i32) u32 {
    const wide: *Wide = @ptrCast(@alignCast(context.?));
    const port = wide.port orelse return 0;
    return wide.gb.?.TextXToOffset(port, bytes.ptr, @intCast(bytes.len), x);
}

/// `Layout.measure`: a character's width in the font, from what is kept
/// or measured now. 1 while there is no font yet, as the widths table
/// starts.
fn measureWide(context: ?*anyopaque, char: u32) u16 {
    const wide: *Wide = @ptrCast(@alignCast(context.?));
    const slot = (char *% 0x9E37_79B1) >> 26;
    const kept = wide.kept[slot];
    if (kept != 0 and kept & 0x1F_FFFF == char) return @intCast(kept >> Wide.width_shift);
    const ib = wide.ib orelse return 1;
    const font = wide.font orelse return 1;
    var one: [4:0]u8 = @splat(0);
    _ = utf8.encode(char, one[0..4]);
    const run = intuition.text.plainRun(&one, font);
    const width: u32 = @min(@as(u32, @intCast(@max(ib.IntuiTextLength(&run), 0))), 0x7FF);
    wide.kept[slot] = char | width << Wide.width_shift;
    return @intCast(width);
}

/// The room kept at a row's end, so the cursor after its last byte fits:
/// an `n`'s width.
fn cursorRoom(text: *const Text) u32 {
    return @max(text.layout.widths['n'], text.layout.widths[' '], 1);
}

/// The bottom scroller's top, as the view across.
const left_map = [_]TagItem{ .{ .tag = sr.SCROLLER_Top, .data = te.TEXTEDIT_TopHoriz }, .{} };

// The rawkeys this gadget answers itself.
const RAW_BACKSPACE = 0x41;
const RAW_TAB = 0x42;
const RAW_ENTER = 0x43;
const RAW_RETURN = 0x44;
const RAW_ESCAPE = 0x45;
const RAW_DELETE = 0x46;
const RAW_PAGEUP = 0x48;
const RAW_PAGEDOWN = 0x49;
const RAW_UP = 0x4C;
const RAW_DOWN = 0x4D;
const RAW_RIGHT = 0x4E;
const RAW_LEFT = 0x4F;
const RAW_HOME = 0x70;
const RAW_END = 0x71;

const SHIFT = ie.IEQUALIFIER_LSHIFT | ie.IEQUALIFIER_RSHIFT;
const COMMAND = ie.IEQUALIFIER_LCOMMAND | ie.IEQUALIFIER_RCOMMAND;

/// Which inner gadget has the input.
const Scrolling = enum(u8) { none, vertical, horizontal };

/// A line's bytes and the kinds its highlight hook gave them, kept for the
/// rest of that line's rows.
const Marks = struct {
    /// The line they are for; `no_line` until one is asked.
    line: u32 = no_line,
    length: u32 = 0,
    bytes: [te.TEHL_MOST]u8 = undefined,
    kinds: [te.TEHL_MOST]u8 = undefined,

    const no_line: u32 = 0xFFFF_FFFF;
};

/// What was told to the target last: whole words, no padding, so that
/// utility.library's CompareMem tells two of them apart exactly.
const Told = extern struct {
    line: u32 = 0xFFFF_FFFF,
    column: u32 = 0,
    changed: u32 = 0,
    top: u32 = 0,
    total: u32 = 0,
    visible: u32 = 0,
    left: u32 = 0,
    widest: u32 = 0,
    width: u32 = 0,
};

/// textedit.gadget's part of an object.
pub const Data = struct {
    text: Text = undefined,
    history: undo.History = undefined,
    /// The text and the history are made.
    ready: bool = false,
    cursor: u32 = 0,
    anchor: u32 = 0,
    /// The column up and down keep to.
    goal_x: ?u32 = null,
    /// The first row shown, and how far the view is scrolled sideways.
    top: u32 = 0,
    left: u32 = 0,
    wrap: bool = false,
    line_numbers: bool = false,
    read_only: bool = false,
    changed: bool = false,
    /// Scrollers of its own, rather than ones in the window's border.
    scrollers: bool = true,
    told: Told = .{},
    /// It has the keyboard.
    active: bool = false,
    /// A press in the text is held: the pointer selects.
    pressed: bool = false,
    scrolling: Scrolling = .none,
    vertical: ?*Object = null,
    horizontal: ?*Object = null,
    frame: ?*Object = null,
    /// The font the widths were measured in, and its line's height.
    font: ?*graphics.TextFont = null,
    line_height: i32 = 8,
    /// The widths of the characters past U+00FF, which the layout asks
    /// for (`Layout.measure`).
    wide: Wide = .{},
    /// The last press, when and where, for the ones that follow it; and
    /// the position the run of presses began at.
    last_tap: intuition.Tap = .{},
    last_press: u32 = 0xFFFF_FFFF,
    /// The presses in a row at one place, each in the double-click time
    /// of the one before: two select a word, three a line.
    presses: u8 = 0,
    highlight_hook: ?*utility.Hook = null,
    /// Made with the first hook; null before, or when there was no memory
    /// for it, and the text is drawn plain.
    marks: ?*Marks = null,
};

// --- memory -----------------------------------------------------------------

fn allocFor(context: ?*anyopaque, size: u32) ?[*]u8 {
    const base: *gadgets.Base = @ptrCast(@alignCast(context.?));
    return @ptrCast(base.sys_base.AllocVec(size, exec.MEMF_ANY) orelse return null);
}

fn freeFor(context: ?*anyopaque, memory: [*]u8) void {
    const base: *gadgets.Base = @ptrCast(@alignCast(context.?));
    base.sys_base.FreeVec(memory);
}

fn memoryOf(base: *gadgets.Base) model.Memory {
    return .{ .context = base, .alloc = allocFor, .free = freeFor };
}

// --- where things are -------------------------------------------------------

/// The parts of the gadget, relative to its box: the field's frame, the
/// line numbers' column and the text inside it, the two scrollers, and how
/// many rows the text shows. Without line numbers their column is empty,
/// where the text starts.
const Parts = struct {
    frame: gc.Box,
    numbers: gc.Box,
    area: gc.Box,
    vertical: gc.Box,
    horizontal: gc.Box,
    visible: u32,
};

fn partsOf(base: *gadgets.Base, own: *const Data, o: *Object, gi: ?*const classusr.GadgetInfo) Parts {
    const g = gc.gadget(o);
    const b = gc.boxFor(g, gi);
    const across: i32 = if (own.scrollers) @min(scroll_size, b.width) else 0;
    const down: i32 = if (own.wrap or !own.scrollers) 0 else @min(scroll_size, b.height);
    const frame = gc.Box{ .width = @max(b.width - across, 0), .height = @max(b.height - down, 0) };
    const dri = if (gi) |info| info.draw_info else g.draw_info;
    const inset = support.frameInset(base.intuition_base, own.frame.?, dri, gc.gadget(o).style);
    const digits = numbersWidth(own);
    // The numbers, a margin, a line and a margin before the text.
    const before: i32 = if (digits > 0) digits + 2 * text_margin + 1 else 0;
    const area = gc.Box{
        .left = inset.left + text_margin + before,
        .top = inset.top + 1,
        .width = @max(frame.width - inset.width - 2 * text_margin - before, 0),
        .height = @max(frame.height - inset.height - 2, 0),
    };
    return .{
        .frame = frame,
        .numbers = .{ .left = inset.left + text_margin, .top = area.top, .width = digits, .height = area.height },
        .area = area,
        .vertical = .{ .left = frame.width, .width = across, .height = frame.height },
        .horizontal = .{ .top = frame.height, .width = frame.width, .height = down },
        .visible = @intCast(@max(@divTrunc(area.height, @max(own.line_height, 1)), 1)),
    };
}

/// How wide the line numbers' digits stand: as many as the last line's
/// number has, three at least. 0 without them.
fn numbersWidth(own: *const Data) i32 {
    if (!own.line_numbers) return 0;
    var digits: u32 = 1;
    var count = own.text.lineCount();
    while (count >= 10) : (count /= 10) digits += 1;
    const shown: u32 = @max(digits, 3);
    return @intCast(shown * own.text.layout.widths['0']);
}

/// The widths of the font a byte at a time, the line's height, and the
/// rows laid out at the field's width: whenever the font or the width
/// they were made for is not the one there is.
fn syncLayout(base: *gadgets.Base, own: *Data, o: *Object, gi: ?*const classusr.GadgetInfo) void {
    const ib = base.intuition_base;
    const measure = support.Measure.of(ib, gc.gadget(o), gi);
    defer measure.done(ib);
    var again = false;
    if (measure.font) |font| {
        if (font != own.font) {
            own.font = font;
            own.wide.reset(base, font);
            // A font that shapes its text, or falls back to one that
            // does, places the letters of a piece itself.
            const shapes = own.wide.port != null;
            own.text.layout.place = if (shapes) placeShaped else null;
            own.text.layout.nearest = if (shapes) nearestShaped else null;
            var one: [4:0]u8 = @splat(0);
            for (&own.text.layout.widths, 0..) |*width, char| {
                if (char < 0x20 or (char >= 0x7F and char < 0xA0)) {
                    width.* = 0;
                    continue;
                }
                one = @splat(0);
                _ = utf8.encode(@intCast(char), one[0..4]);
                const run = intuition.text.plainRun(&one, font);
                width.* = @intCast(@max(ib.IntuiTextLength(&run), 0));
            }
            own.text.layout.tab_stop = @max(8 * @as(u32, own.text.layout.widths[' ']), 1);
            own.line_height = @max(measure.lineHeight(base.graphics_base), 1);
            again = true;
        }
    }
    // A wrapped row keeps the cursor's room free at its end.
    const wanted: u32 = if (own.wrap) @max(@as(u32, @intCast(@max(partsOf(base, own, o, gi).area.width, 1))) -| cursorRoom(&own.text), 1) else 0;
    if (wanted != own.text.layout.wrap_width) {
        own.text.layout.wrap_width = wanted;
        again = true;
    }
    if (again) _ = own.text.relayout();
}

/// The furthest the top goes: the last view that is full.
fn lastTop(own: *const Data, visible: u32) u32 {
    const rows = own.text.rowCount();
    return if (rows > visible) rows - visible else 0;
}

/// The view moved so that the cursor is in it.
fn showCursor(base: *gadgets.Base, own: *Data, o: *Object, gi: ?*const classusr.GadgetInfo) void {
    const parts = partsOf(base, own, o, gi);
    const row = own.text.rowOf(own.cursor);
    if (row < own.top) own.top = row;
    if (row >= own.top + parts.visible) own.top = row + 1 - parts.visible;
    own.top = @min(own.top, lastTop(own, parts.visible));
    if (own.wrap) {
        own.left = 0;
        return;
    }
    const width: u32 = @intCast(@max(parts.area.width, 1));
    const x = own.text.xOf(own.cursor);
    // Past either edge, the view goes a quarter of its width further, so
    // that typing on does not move it at every character.
    if (x < own.left) own.left = x -| width / 4;
    const block = cursorWidth(&own.text, own.cursor);
    if (x + block > own.left + width) own.left = x + block + width / 4 - width;
}

fn selection(own: *const Data) struct { from: u32, to: u32 } {
    return .{ .from = @min(own.cursor, own.anchor), .to = @max(own.cursor, own.anchor) };
}

// --- drawing ----------------------------------------------------------------

const Pens = struct {
    text: u32,
    ground: u32,
    fill: u32,
    fill_text: u32,
    /// A pen for each kind a highlight hook gives, `TEHL_TEXT`'s the text
    /// pen.
    kinds: [te.TEHL_COUNT]u32,

    fn ofKind(pens: Pens, kind: u8) u32 {
        return if (kind < te.TEHL_COUNT) pens.kinds[kind] else pens.text;
    }
};

/// The colours of the kinds after plain text - keyword, type, built-in,
/// string, number, comment - on a light field and on a dark one.
const light_kinds = [te.TEHL_COUNT - 1]u32{ 0xFF0033B3, 0xFF00737A, 0xFF8A4B00, 0xFFA31515, 0xFF098658, 0xFF7A7A7A };
const dark_kinds = [te.TEHL_COUNT - 1]u32{ 0xFF6CA8E0, 0xFF4EC9B0, 0xFFDCDCAA, 0xFFE09A7A, 0xFFB5CEA8, 0xFF8C8C8C };

/// Whether a ground is dark: its brightness, weighted as the eye weighs
/// red, green and blue, below half.
fn isDark(ground: u32) bool {
    const red = (ground >> 16) & 0xFF;
    const green = (ground >> 8) & 0xFF;
    const blue = ground & 0xFF;
    return red * 299 + green * 587 + blue * 114 < 128 * 1000;
}

/// The kinds of a line's bytes, from where the line starts.
const Labels = struct { start: u32, kinds: []const u8 };

/// The kinds the highlight hook gives `line`'s bytes: asked once for the
/// line, the same for its other rows. Null without a hook.
fn labelsOf(own: *Data, o: *Object, line: u32) ?Labels {
    const hook = own.highlight_hook orelse return null;
    const marks = own.marks orelse return null;
    const start = own.text.lineStart(line);
    if (marks.line != line) {
        const length = @min(own.text.lineEnd(line) - start, te.TEHL_MOST);
        own.text.copyOut(start, start + length, &marks.bytes);
        @memset(marks.kinds[0..length], te.TEHL_TEXT);
        var msg = te.TeHighlightMsg{ .text = &marks.bytes, .length = length, .kinds = &marks.kinds, .line = line };
        _ = hook.entry.?(hook, o, @ptrCast(&msg));
        marks.line = line;
        marks.length = length;
    }
    return .{ .start = start, .kinds = marks.kinds[0..marks.length] };
}

/// A run of a row's bytes drawn at `x` from the field's left.
fn drawRun(gb: *sdk.interface.graphics.GraphicsBase, rp: *graphics.RastPort, bytes: []const u8, left: i32, baseline: i32, pen: u32) void {
    if (bytes.len == 0) return;
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = pen },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{},
    };
    gb.SetRPAttrs(rp, &tags);
    gb.Move(rp, left, baseline);
    gb.Text(rp, bytes.ptr, @intCast(bytes.len));
}

/// The number of the line `row` starts, right-aligned in `numbers` (the
/// window's coordinates): none for a row that goes on with a wrapped line.
/// The cursor's line in the text pen, the others in the fill pen.
fn drawNumber(gb: *sdk.interface.graphics.GraphicsBase, own: *const Data, rp: *graphics.RastPort, numbers: gc.Box, baseline: i32, row: u32, pens: Pens) void {
    const start = own.text.rowStart(row);
    const line = own.text.lineOf(start);
    if (own.text.lineStart(line) != start) return;
    var digits: [10]u8 = undefined;
    var at: usize = digits.len;
    var left = line + 1;
    while (true) {
        at -= 1;
        digits[at] = '0' + @as(u8, @intCast(left % 10));
        left /= 10;
        if (left == 0) break;
    }
    var width: i32 = 0;
    for (digits[at..]) |digit| width += own.text.layout.widths[digit];
    const pen = if (line == own.text.lineOf(own.cursor)) pens.text else pens.fill;
    drawRun(gb, rp, digits[at..], numbers.left + numbers.width - width, baseline, pen);
}

/// One row of the text, at `top` in the window, inside `area` (the
/// window's coordinates), its bytes in the pens of their kinds when the
/// line has `labels`.
fn drawRow(base: *gadgets.Base, own: *const Data, rp: *graphics.RastPort, area: gc.Box, top: i32, baseline: i32, row: u32, pens: Pens, labels: ?Labels) void {
    const gb = base.graphics_base;
    const text = &own.text;
    const start = text.rowStart(row);
    const end = text.rowEnd(row);
    const sel = selection(own);
    const view_left: i64 = own.left;
    const view_right: i64 = view_left + area.width;

    // The selection's ground: from where it starts in the row to where it
    // ends, or on to the field's edge when it goes on past the row.
    if (sel.from != sel.to and sel.from <= end and sel.to > start) {
        const from_x: i64 = if (sel.from <= start) 0 else text.xInRow(row, sel.from);
        const goes_on = sel.to > end;
        const to_x: i64 = if (goes_on) view_right else text.xInRow(row, sel.to);
        const left = @max(from_x, view_left);
        const right = @min(to_x, view_right);
        if (right > left) support.fill(gb, rp, .{
            .left = area.left + @as(i32, @intCast(left - view_left)),
            .top = top,
            .width = @intCast(right - left),
            .height = own.line_height,
        }, pens.fill);
    }

    // The row's pieces, of each what is wholly in the field, in runs of
    // one pen: a run goes on while the letters are of the pen it began
    // with, and a mark stays with its letter.
    var row_pieces = text.pieces(row);
    while (row_pieces.next()) |piece| {
        if (@as(i64, piece.x) >= view_right) break;
        if (!piece.drawn) continue;
        const shown = text.within(piece, row_pieces.widthOf(), view_left, view_right);
        if (shown.from == shown.to) continue;
        var copy: [model.piece_room]u8 = undefined;
        const bytes = text.bytesOf(piece, &copy);
        var from = shown.from;
        while (from < shown.to) {
            const pen = penAt(own, pens, labels, from);
            var to = text.clusterEnd(from, shown.to);
            while (to < shown.to and penAt(own, pens, labels, to) == pen) to = text.clusterEnd(to, shown.to);
            const run_left: i64 = @as(i64, piece.x) + text.placeIn(piece, from);
            drawRun(gb, rp, bytes[from - piece.from .. to - piece.from], area.left + @as(i32, @intCast(run_left - view_left)), baseline, pen);
            from = to;
        }
    }

    // The cursor, while it has the keyboard. With text selected a bar in
    // the text pen at the selection's end that moves, over the pixel
    // either side of the place between two characters: a block there
    // would read as a character more selected than is, or one less.
    if (own.active and sel.from != sel.to and text.rowOf(own.cursor) == row) {
        const span = barSpan(@as(i64, text.xInRow(row, own.cursor)) - view_left, area.width);
        support.fill(gb, rp, .{
            .left = area.left + span.left,
            .top = top,
            .width = span.width,
            .height = own.line_height,
        }, pens.text);
        return;
    }

    // Without a selection a block over the character it stands before,
    // that character drawn on it with its marks: the fill pen as ground
    // and the text in the fill's text pen.
    if (own.active and text.rowOf(own.cursor) == row) {
        const cursor_x: i64 = @as(i64, text.xInRow(row, own.cursor)) - view_left;
        const under = clusterWidth(text, own.cursor);
        const block: i64 = if (under == 0) cursorRoom(text) else under;
        const left = @max(cursor_x, 0);
        const right = @min(cursor_x + block, @as(i64, area.width));
        if (right > left) {
            support.fill(gb, rp, .{
                .left = area.left + @as(i32, @intCast(left)),
                .top = top,
                .width = @intCast(right - left),
                .height = own.line_height,
            }, pens.fill);
            // The character itself, when it is one that is drawn and all
            // of it is in the field.
            const cluster = text.clusterEnd(own.cursor, end) -| own.cursor;
            var bytes: [64]u8 = undefined;
            if (under != 0 and cluster <= bytes.len and left == cursor_x and right == cursor_x + block) {
                text.copyOut(own.cursor, own.cursor + cluster, &bytes);
                drawRun(gb, rp, bytes[0..cluster], area.left + @as(i32, @intCast(cursor_x)), baseline, pens.fill_text);
            }
        }
    }
}

/// The cursor's bar at `x` from the field's left edge, in a field `width`
/// wide: the pixel before the place and the one after it, what of the two
/// is in the field. A width of 0 when neither is.
fn barSpan(x: i64, width: i32) struct { left: i32, width: i32 } {
    const left = @max(x - 1, 0);
    const right = @min(x + 1, @as(i64, width));
    if (right <= left) return .{ .left = 0, .width = 0 };
    return .{ .left = @intCast(left), .width = @intCast(right - left) };
}

/// The pen of the character at `pos`: the fill's text pen inside the
/// selection, else its kind's.
fn penAt(own: *const Data, pens: Pens, labels: ?Labels, pos: u32) u32 {
    const sel = selection(own);
    if (pos >= sel.from and pos < sel.to) return pens.fill_text;
    return pens.ofKind(kindAt(labels, pos));
}

/// The kind of the byte at `pos`: text past the bytes the hook was asked
/// about, or without labels.
fn kindAt(labels: ?Labels, pos: u32) u8 {
    const known = labels orelse return te.TEHL_TEXT;
    const index = pos - known.start;
    return if (index < known.kinds.len) known.kinds[index] else te.TEHL_TEXT;
}

fn render(base: *gadgets.Base, cl: *Class, o: *Object, r: *gc.GpRender) void {
    const info = r.gadget_info orelse return;
    const ib = base.intuition_base;
    const gb = base.graphics_base;
    const own = classes.instData(Data, cl, o);
    if (!own.ready) return;
    const rp = r.rast_port;
    const saved = support.Saved.of(gb, rp);
    defer saved.restore(gb, rp);
    syncLayout(base, own, o, info);
    const g = gc.gadget(o);
    const b = gc.boxFor(g, info);
    const parts = partsOf(base, own, o, info);
    own.top = @min(own.top, lastTop(own, parts.visible));

    // The field's frame, hovered while the pointer is over it. It is not
    // drawn focused: the cursor is what shows the field has the keyboard.
    var frame_draw = ic.ImpDraw{
        .method_id = ic.IM_DRAWFRAME,
        .rast_port = rp,
        .offset = .{ .x = b.left, .y = b.top },
        .state = ic.IDS_NORMAL,
        .draw_info = info.draw_info,
        .dimensions = .{ .width = parts.frame.width, .height = parts.frame.height },
        .style = g.style,
        .style_state = ib.GadgetStyleState(o, info.draw_info, ic.PART_FIELD, gc.styleStates(g.flags) & ~sdk.intuition.style.STATE_FOCUSED),
    };
    _ = ib.SendMessage(own.frame.?, @ptrCast(&frame_draw));
    const ground = support.background(ib, info.draw_info, g.style, ic.PART_FIELD);
    const area = gc.Box{ .left = b.left + parts.area.left, .top = b.top + parts.area.top, .width = parts.area.width, .height = parts.area.height };
    const numbers = gc.Box{ .left = b.left + parts.numbers.left, .top = area.top, .width = parts.numbers.width, .height = area.height };
    const inside = if (own.line_numbers) numbers.left - text_margin else area.left - text_margin;
    support.fill(gb, rp, .{ .left = inside, .top = area.top, .width = area.left + area.width + text_margin - inside, .height = area.height }, ground);

    const styled = support.pensFor(ib, info.draw_info, g.style, ic.PART_FIELD, sdk.intuition.style.PART_SELECTION);
    var pens = Pens{ .text = styled[sc.TEXTPEN], .ground = ground, .fill = styled[sc.FILLPEN], .fill_text = styled[sc.FILLTEXTPEN], .kinds = undefined };
    pens.kinds[te.TEHL_TEXT] = pens.text;
    @memcpy(pens.kinds[1..], if (isDark(ground)) &dark_kinds else &light_kinds);
    // The text may have changed since the last drawing: every line is
    // labelled afresh.
    if (own.marks) |marks| marks.line = Marks.no_line;
    if (own.font) |font| {
        const set = [_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} };
        gb.SetRPAttrs(rp, &set);
    }
    var baseline: u32 = 0;
    const ask = [_]TagItem{ .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) }, .{} };
    gb.GetRPAttrs(rp, &ask);

    var shown: u32 = 0;
    while (shown < parts.visible) : (shown += 1) {
        const row = own.top + shown;
        if (row >= own.text.rowCount()) break;
        const top = area.top + @as(i32, @intCast(shown)) * own.line_height;
        const labels = labelsOf(own, o, own.text.lineOf(own.text.rowStart(row)));
        drawRow(base, own, rp, area, top, top + @as(i32, @intCast(baseline)), row, pens, labels);
        if (own.line_numbers) drawNumber(gb, own, rp, numbers, top + @as(i32, @intCast(baseline)), row, pens);
    }
    if (own.line_numbers and area.height > 0) {
        // The line between the numbers and the text, in their pen.
        const x = numbers.left + numbers.width + text_margin;
        support.fill(gb, rp, .{ .left = x, .top = area.top, .width = 1, .height = area.height }, pens.fill);
    }

    putScrollers(base, own, o, null);
    if (own.vertical) |scroller| {
        place(base, scroller, b, parts.vertical);
        _ = ib.SendMessage(scroller, @ptrCast(r));
    }
    if (!own.wrap) if (own.horizontal) |scroller| {
        place(base, scroller, b, parts.horizontal);
        _ = ib.SendMessage(scroller, @ptrCast(r));
        // The corner the two leave between them.
        support.fill(gb, rp, .{ .left = b.left + parts.frame.width, .top = b.top + parts.frame.height, .width = parts.vertical.width, .height = parts.horizontal.height }, info.draw_info.pens[sc.BACKGROUNDPEN]);
    };
    if (g.flags & gc.GFLG_DISABLED != 0) support.ghost(gb, rp, b, info.block_pen);
}

/// An inner gadget put at its part of the box, in the window's coordinates.
fn place(base: *gadgets.Base, inner: *Object, b: gc.Box, at: gc.Box) void {
    support.place(base.intuition_base, inner, .{ .left = b.left + at.left, .top = b.top + at.top, .width = at.width, .height = at.height });
}

/// The scrollers told how much there is, how much shows, and where the view
/// is.
fn putScrollers(base: *gadgets.Base, own: *const Data, o: *Object, gi: ?*classusr.GadgetInfo) void {
    const ib = base.intuition_base;
    const parts = partsOf(base, own, o, gi);
    if (own.vertical) |scroller| {
        const tags = [_]TagItem{
            .{ .tag = sr.SCROLLER_Total, .data = own.text.rowCount() },
            .{ .tag = sr.SCROLLER_Visible, .data = parts.visible },
            .{ .tag = sr.SCROLLER_Top, .data = own.top },
            .{},
        };
        var set = classusr.OpSet{ .method_id = classusr.OM_SET, .attr_list = &tags, .gadget_info = gi };
        _ = ib.SendMessage(scroller, @ptrCast(&set));
    }
    if (own.horizontal) |scroller| {
        const width: u32 = @intCast(@max(parts.area.width, 1));
        const total = @max(own.text.widest + cursorRoom(&own.text), own.left + width);
        const tags = [_]TagItem{
            .{ .tag = sr.SCROLLER_Total, .data = total },
            .{ .tag = sr.SCROLLER_Visible, .data = width },
            .{ .tag = sr.SCROLLER_Top, .data = own.left },
            .{},
        };
        var set = classusr.OpSet{ .method_id = classusr.OM_SET, .attr_list = &tags, .gadget_info = gi };
        _ = ib.SendMessage(scroller, @ptrCast(&set));
    }
}

/// Drawn again, and the target told where the cursor is now.
fn refresh(base: *gadgets.Base, own: *Data, o: *Object, gi: ?*classusr.GadgetInfo) void {
    support.redraw(base.intuition_base, o, gi);
    tell(base, own, o, gi);
}

/// What there is to tell now.
fn nowTold(base: *gadgets.Base, own: *const Data, o: *Object, gi: ?*const classusr.GadgetInfo) Told {
    const parts = partsOf(base, own, o, gi);
    const line = own.text.lineOf(own.cursor);
    const width: u32 = @intCast(@max(parts.area.width, 1));
    return .{
        .line = line,
        .column = own.text.charsBetween(own.text.lineStart(line), own.cursor),
        .changed = @intFromBool(own.changed),
        .top = @min(own.top, lastTop(own, parts.visible)),
        .total = own.text.rowCount(),
        .visible = parts.visible,
        .left = own.left,
        .widest = if (own.wrap) width else @max(own.text.widest + cursorRoom(&own.text), own.left + width),
        .width = width,
    };
}

/// The target told the cursor, the change and the view - when any of them
/// is not what it was told last.
fn tell(base: *gadgets.Base, own: *Data, o: *Object, gi: ?*classusr.GadgetInfo) void {
    const now = nowTold(base, own, o, gi);
    if (base.utility_base.CompareMem(&now, &own.told, @sizeOf(Told)) == 0) return;
    own.told = now;
    const tags = [_]TagItem{
        .{ .tag = te.TEXTEDIT_CursorLine, .data = now.line },
        .{ .tag = te.TEXTEDIT_CursorColumn, .data = now.column },
        .{ .tag = te.TEXTEDIT_Changed, .data = now.changed },
        .{ .tag = te.TEXTEDIT_TopVert, .data = now.top },
        .{ .tag = te.TEXTEDIT_TotalVert, .data = now.total },
        .{ .tag = te.TEXTEDIT_VisibleVert, .data = now.visible },
        .{ .tag = te.TEXTEDIT_TopHoriz, .data = now.left },
        .{ .tag = te.TEXTEDIT_TotalHoriz, .data = now.widest },
        .{ .tag = te.TEXTEDIT_VisibleHoriz, .data = now.width },
        .{ .tag = gc.GA_ID, .data = gc.gadget(o).id },
        .{},
    };
    support.notify(base.intuition_base, o, gi, &tags, 0);
}

// --- editing ----------------------------------------------------------------

/// The text from `from` up to `to` replaced with `bytes`, kept for undo,
/// the cursor after it. False when it could not be: read-only, or no
/// memory.
fn replace(base: *gadgets.Base, own: *Data, from: u32, to: u32, bytes: []const u8, typing: bool) bool {
    if (own.read_only) return false;
    const sys = base.sys_base;
    const count = to - from;
    var held: [256]u8 = undefined;
    var taken: ?[*]u8 = null;
    defer if (taken) |memory| sys.FreeVec(memory);
    const removed: []u8 = if (count <= held.len) held[0..count] else blk: {
        const memory: [*]u8 = @ptrCast(sys.AllocVec(count, exec.MEMF_ANY) orelse return false);
        taken = memory;
        break :blk memory[0..count];
    };
    own.text.copyOut(from, to, removed.ptr);
    own.text.remove(from, to);
    if (!own.text.insert(from, bytes)) {
        // No room for what goes in: what came out goes back.
        _ = own.text.insert(from, removed);
        return false;
    }
    own.history.record(from, removed, bytes, own.cursor, own.anchor, typing);
    own.cursor = from + @as(u32, @intCast(bytes.len));
    own.anchor = own.cursor;
    own.goal_x = null;
    own.changed = true;
    return true;
}

/// What is selected replaced with `bytes`, or `bytes` put in at the
/// cursor.
fn typeIn(base: *gadgets.Base, own: *Data, bytes: []const u8, typing: bool) bool {
    const sel = selection(own);
    if (sel.from != sel.to and typing) own.history.seal();
    return replace(base, own, sel.from, sel.to, bytes, typing and sel.from == sel.to);
}

/// Return: a line feed, and the new line started with the spaces and tabs
/// the line it breaks starts with, as far as the cursor - an indented line
/// goes on indented. All one edit, so undo takes it back at once. An
/// indentation longer than `bytes` holds is cut to it.
fn newLine(base: *gadgets.Base, own: *Data) bool {
    const indent = own.text.indentOf(selection(own).from);
    var bytes: [256]u8 = undefined;
    bytes[0] = '\n';
    const count: u32 = @min(indent.to - indent.from, bytes.len - 1);
    own.text.copyOut(indent.from, indent.from + count, bytes[1..].ptr);
    return typeIn(base, own, bytes[0 .. count + 1], true);
}

fn undoLast(own: *Data) bool {
    const step = own.history.toUndo() orelse return false;
    own.text.remove(step.at, step.at + step.inserted_len);
    if (!own.text.insert(step.at, step.removed())) return false;
    own.cursor = step.cursor;
    own.anchor = step.anchor;
    own.history.undone();
    own.history.seal();
    own.goal_x = null;
    own.changed = true;
    return true;
}

fn redoNext(own: *Data) bool {
    const step = own.history.toRedo() orelse return false;
    own.text.remove(step.at, step.at + step.removed_len);
    if (!own.text.insert(step.at, step.inserted())) return false;
    own.cursor = step.at + step.inserted_len;
    own.anchor = own.cursor;
    own.history.redone();
    own.goal_x = null;
    own.changed = true;
    return true;
}

/// Every match of `needle` replaced with `with`, as one step of undo: the
/// whole text taken as the step's before and after. How many.
fn replaceAll(base: *gadgets.Base, own: *Data, needle: []const u8, with: []const u8, any_case: bool) u32 {
    if (own.read_only or needle.len == 0) return 0;
    const sys = base.sys_base;
    const length = own.text.length();
    const before: [*]u8 = @ptrCast(sys.AllocVec(@max(length, 1), exec.MEMF_ANY) orelse return 0);
    defer sys.FreeVec(before);
    own.text.copyOut(0, length, before);
    var count: u32 = 0;
    var at: u32 = 0;
    while (at < own.text.length()) {
        const end = own.text.matchAt(at, needle, any_case) orelse {
            at = own.text.charAfter(at);
            continue;
        };
        own.text.remove(at, end);
        if (!own.text.insert(at, with)) break;
        at += @intCast(with.len);
        count += 1;
    }
    if (count == 0) return 0;
    const after_length = own.text.length();
    const after: [*]u8 = @ptrCast(sys.AllocVec(@max(after_length, 1), exec.MEMF_ANY) orelse {
        own.history.deinit();
        own.history = undo.History.init(memoryOf(base));
        return count;
    });
    defer sys.FreeVec(after);
    own.text.copyOut(0, after_length, after);
    own.history.record(0, before[0..length], after[0..after_length], own.cursor, own.anchor, false);
    own.cursor = own.text.charStartOf(@min(own.cursor, after_length));
    own.anchor = own.cursor;
    own.changed = true;
    return count;
}

/// The next match selected, from the cursor on; whether there was one.
fn findNext(own: *Data, needle: []const u8, flags: u32) bool {
    const backwards = flags & te.TEFF_BACKWARDS != 0;
    const sel = selection(own);
    const from = if (backwards) sel.from else sel.to;
    const found = own.text.find(from, needle, backwards, flags & te.TEFF_ANYCASE != 0) orelse return false;
    own.anchor = found.from;
    own.cursor = found.to;
    own.goal_x = null;
    own.history.seal();
    return true;
}

// --- moving -----------------------------------------------------------------

/// The cursor moved to `pos`; the anchor too unless `extend`.
fn moveTo(own: *Data, pos: u32, extend: bool, keep_goal: bool) void {
    own.cursor = @min(pos, own.text.length());
    if (!extend) own.anchor = own.cursor;
    if (!keep_goal) own.goal_x = null;
    own.history.seal();
}

/// The cursor a row up or down, `count` of them, kept to its column.
fn moveRows(own: *Data, down: bool, count: u32, extend: bool) void {
    const text = &own.text;
    const goal = own.goal_x orelse text.xOf(own.cursor);
    const row = text.rowOf(own.cursor);
    const wanted: u32 = if (down) @min(row + count, text.rowCount() - 1) else row -| count;
    const pos = if (down and row == text.rowCount() - 1) text.length() else if (!down and row == 0) 0 else text.posAt(wanted, goal);
    moveTo(own, pos, extend, true);
    own.goal_x = goal;
}

/// What a key that moves the cursor does. True when it was one.
fn moveKey(own: *Data, code: u32, qualifier: u32, page: u32) bool {
    const text = &own.text;
    const extend = qualifier & SHIFT != 0;
    const control = qualifier & ie.IEQUALIFIER_CONTROL != 0;
    const sel = selection(own);
    switch (code) {
        RAW_LEFT => {
            if (sel.from != sel.to and !extend) moveTo(own, sel.from, false, false) else if (control) moveTo(own, text.wordBefore(own.cursor), extend, false) else moveTo(own, text.clusterBefore(own.cursor, 0), extend, false);
        },
        RAW_RIGHT => {
            if (sel.from != sel.to and !extend) moveTo(own, sel.to, false, false) else if (control) moveTo(own, text.wordAfter(own.cursor), extend, false) else moveTo(own, text.clusterEnd(own.cursor, text.length()), extend, false);
        },
        RAW_UP => if (control) moveTo(own, 0, extend, false) else moveRows(own, false, 1, extend),
        RAW_DOWN => if (control) moveTo(own, text.length(), extend, false) else moveRows(own, true, 1, extend),
        RAW_HOME => moveTo(own, if (control) 0 else text.rowStart(text.rowOf(own.cursor)), extend, false),
        RAW_END => moveTo(own, if (control) text.length() else text.rowEnd(text.rowOf(own.cursor)), extend, false),
        RAW_PAGEUP => {
            own.top -|= page;
            moveRows(own, false, page, extend);
        },
        RAW_PAGEDOWN => {
            own.top += page;
            moveRows(own, true, page, extend);
        },
        else => return false,
    }
    return true;
}

/// A key while the gadget has the keyboard: what it answers.
fn key(base: *gadgets.Base, own: *Data, o: *Object, in: *gc.GpInput, e: *const ie.InputEvent) usize {
    if (e.code & ie.IECODE_UP_PREFIX != 0) return gc.GMR_MEACTIVE;
    // A menu's shortcut is the window's.
    if (e.qualifier & COMMAND != 0) return giveBack(base, own, o, in.gadget_info);
    const parts = partsOf(base, own, o, in.gadget_info);
    const page = @max(parts.visible, 2) - 1;
    if (moveKey(own, e.code, e.qualifier, page)) {
        showCursor(base, own, o, in.gadget_info);
        refresh(base, own, o, in.gadget_info);
        return gc.GMR_MEACTIVE;
    }
    const sel = selection(own);
    var did = false;
    key: switch (e.code) {
        RAW_BACKSPACE => {
            if (sel.from != sel.to) {
                did = replace(base, own, sel.from, sel.to, "", false);
            } else if (own.cursor > 0) {
                const from = if (e.qualifier & ie.IEQUALIFIER_CONTROL != 0) own.text.wordBefore(own.cursor) else own.text.charBefore(own.cursor);
                did = replace(base, own, from, own.cursor, "", true);
            }
        },
        RAW_DELETE => {
            if (sel.from != sel.to) {
                did = replace(base, own, sel.from, sel.to, "", false);
            } else if (own.cursor < own.text.length()) {
                const to = if (e.qualifier & ie.IEQUALIFIER_CONTROL != 0) own.text.wordAfter(own.cursor) else own.text.clusterEnd(own.cursor, own.text.length());
                did = replace(base, own, own.cursor, to, "", true);
            }
        },
        RAW_RETURN, RAW_ENTER => did = newLine(base, own),
        RAW_TAB => did = typeIn(base, own, "\t", true),
        RAW_ESCAPE => {
            moveTo(own, own.cursor, false, false);
            did = sel.from != sel.to;
        },
        else => {
            const kb: *KeymapBase = @ptrCast(base.opened[1] orelse return gc.GMR_MEACTIVE);
            var mapped: [32]u8 = undefined;
            const count = kb.MapRawKey(e, &mapped, mapped.len, null);
            var char = sdk.keymap.character(&mapped, count) orelse {
                // A key that sends several characters - a syllable of a
                // script whose letters join: all of them, as one edit.
                const string = sdk.keymap.typed(&mapped, count) orelse return gc.GMR_MEACTIVE;
                if (e.qualifier & ie.IEQUALIFIER_CONTROL != 0) return gc.GMR_MEACTIVE;
                did = typeIn(base, own, string, true);
                break :key;
            };
            if (e.qualifier & ie.IEQUALIFIER_CONTROL != 0) {
                // Control with a letter, whatever the keymap made of it.
                if ((char | 0x20) >= 'a' and (char | 0x20) <= 'z') char = (char | 0x20) - 'a' + 1;
                switch (char) {
                    0x01 => {
                        own.anchor = 0;
                        own.cursor = own.text.length();
                        own.history.seal();
                        did = true;
                    },
                    0x1A => did = undoLast(own),
                    0x19 => did = redoNext(own),
                    // Copy, cut and paste: the program's.
                    0x03, 0x18, 0x16 => return giveBack(base, own, o, in.gadget_info),
                    else => return gc.GMR_MEACTIVE,
                }
            } else if (char >= 0x20 and char != 0x7F) {
                var bytes: [4]u8 = undefined;
                did = typeIn(base, own, bytes[0..utf8.encode(char, &bytes)], true);
            } else return gc.GMR_MEACTIVE;
        },
    }
    if (!did) {
        if (own.read_only) {
            if (in.gadget_info) |gi| base.intuition_base.DisplayBeep(gi.screen);
        }
        return gc.GMR_MEACTIVE;
    }
    showCursor(base, own, o, in.gadget_info);
    refresh(base, own, o, in.gadget_info);
    return gc.GMR_MEACTIVE;
}

/// A character typed by no key while the gadget has the keyboard: into
/// the text, as a key's goes.
fn character(base: *gadgets.Base, own: *Data, o: *Object, in: *gc.GpInput, e: *const ie.InputEvent) usize {
    const char = ie.character(e) orelse return gc.GMR_MEACTIVE;
    var bytes: [4]u8 = undefined;
    if (!typeIn(base, own, bytes[0..utf8.encode(char, &bytes)], true)) {
        if (own.read_only) {
            if (in.gadget_info) |gi| base.intuition_base.DisplayBeep(gi.screen);
        }
        return gc.GMR_MEACTIVE;
    }
    showCursor(base, own, o, in.gadget_info);
    refresh(base, own, o, in.gadget_info);
    return gc.GMR_MEACTIVE;
}

/// The keyboard handed back with the event, which goes on to the window.
fn giveBack(base: *gadgets.Base, own: *Data, o: *Object, gi: ?*classusr.GadgetInfo) usize {
    own.active = false;
    own.pressed = false;
    support.redraw(base.intuition_base, o, gi);
    return gc.GMR_REUSE;
}

/// The position under the pointer, `x` and `y` from the gadget's corner;
/// rows above and below the field are the first and last shown.
fn posUnder(own: *const Data, parts: Parts, x: i32, y: i32) u32 {
    const text = &own.text;
    const row_in = @divFloor(y - parts.area.top, @max(own.line_height, 1));
    const row_i64 = @as(i64, own.top) + row_in;
    const row: u32 = @intCast(@max(@min(row_i64, @as(i64, text.rowCount()) - 1), 0));
    return text.posAt(row, @as(i64, x - parts.area.left) + own.left);
}

/// A press in the text: the cursor there, the selection made to it with
/// Shift, a word with a second press and its line with a third. A fourth
/// starts again from one. A press follows the one before when it comes
/// within the double-click time and near it (`DoubleTap`), so a finger's
/// second tap a character off still selects the word the first was in.
fn pressAt(base: *gadgets.Base, own: *Data, o: *Object, in: *gc.GpInput, e: *const ie.InputEvent) void {
    const parts = partsOf(base, own, o, in.gadget_info);
    const pos = posUnder(own, parts, in.mouse.x, in.mouse.y);
    const now = intuition.Tap{ .seconds = e.time.secs, .micros = e.time.micro, .x = in.mouse.x, .y = in.mouse.y };
    const follows = own.last_press != 0xFFFF_FFFF and base.intuition_base.DoubleTap(&own.last_tap, &now);
    own.presses = if (follows and own.presses < 3) own.presses + 1 else 1;
    if (!follows) own.last_press = pos;
    own.last_tap = now;
    if (own.presses > 1) {
        const at = own.last_press;
        const span = if (own.presses == 2) own.text.wordAround(at) else own.text.lineAround(at);
        own.anchor = span.from;
        moveTo(own, span.to, true, false);
        own.pressed = false;
    } else {
        moveTo(own, pos, e.qualifier & SHIFT != 0, false);
        own.pressed = true;
    }
    refresh(base, own, o, in.gadget_info);
}

/// Which scroller a point in the gadget is on.
fn scrollerAt(own: *const Data, parts: Parts, x: i32, y: i32) Scrolling {
    if (x >= parts.vertical.left and y < parts.vertical.height) return .vertical;
    if (!own.wrap and y >= parts.horizontal.top and x < parts.horizontal.width) return .horizontal;
    return .none;
}

fn scrollerOf(own: *const Data, which: Scrolling) ?*Object {
    return switch (which) {
        .vertical => own.vertical,
        .horizontal => own.horizontal,
        .none => null,
    };
}

/// The input handed to a scroller, placed first.
fn toScroller(base: *gadgets.Base, own: *Data, o: *Object, in: *gc.GpInput, which: Scrolling) usize {
    const scroller = scrollerOf(own, which) orelse return gc.GMR_MEACTIVE;
    const b = gc.boxFor(gc.gadget(o), in.gadget_info);
    const parts = partsOf(base, own, o, in.gadget_info);
    const at = if (which == .vertical) parts.vertical else parts.horizontal;
    place(base, scroller, b, at);
    return support.handOnInput(base.intuition_base, scroller, in, at);
}

// --- attributes -------------------------------------------------------------

/// What a tag list asks of the text: a new text, wrap, line numbers,
/// read-only, changed, a highlight hook.
/// Whether it changes what is shown.
fn setAttrs(base: *gadgets.Base, own: *Data, tags: ?[*]const TagItem) bool {
    const ub = base.utility_base;
    var shows = false;
    if (ub.FindTagItem(te.TEXTEDIT_Text, tags)) |item| {
        const length: u32 = @truncate(ub.GetTagData(te.TEXTEDIT_TextLength, 0, tags));
        const bytes: [*]const u8 = if (item.data == 0) "" else @ptrFromInt(item.data);
        if (own.text.setAll(bytes[0..if (item.data == 0) 0 else length])) {
            own.history.deinit();
            own.history = undo.History.init(memoryOf(base));
            own.cursor = 0;
            own.anchor = 0;
            own.top = 0;
            own.left = 0;
            own.goal_x = null;
            own.changed = false;
            shows = true;
        }
    }
    if (ub.FindTagItem(te.TEXTEDIT_WordWrap, tags)) |item| {
        const wrap = item.data != 0;
        if (wrap != own.wrap) {
            own.wrap = wrap;
            own.left = 0;
            shows = true;
        }
    }
    if (ub.FindTagItem(te.TEXTEDIT_LineNumbers, tags)) |item| {
        const numbers = item.data != 0;
        if (numbers != own.line_numbers) {
            own.line_numbers = numbers;
            shows = true;
        }
    }
    if (ub.FindTagItem(te.TEXTEDIT_HighlightHook, tags)) |item| {
        const hook: ?*utility.Hook = @ptrFromInt(item.data);
        if (hook != own.highlight_hook) {
            own.highlight_hook = hook;
            if (hook != null and own.marks == null) {
                const memory: ?*Marks = @ptrCast(@alignCast(base.sys_base.AllocVec(@sizeOf(Marks), exec.MEMF_ANY)));
                if (memory) |marks| marks.* = .{};
                own.marks = memory;
            }
            shows = true;
        }
    }
    if (ub.FindTagItem(te.TEXTEDIT_ReadOnly, tags)) |item| own.read_only = item.data != 0;
    if (ub.FindTagItem(te.TEXTEDIT_Changed, tags)) |item| own.changed = item.data != 0;
    return shows;
}

fn domain(base: *gadgets.Base, own: *const Data, g: *const gc.Gadget, gi: ?*const classusr.GadgetInfo, which: u32) gc.Box {
    const ib = base.intuition_base;
    const measure = support.Measure.of(ib, g, gi);
    defer measure.done(ib);
    const line: i32 = @max(measure.lineHeight(base.graphics_base), 1);
    const em: i32 = @max(measure.width(ib, "M"), 1);
    const bar: i32 = if (own.scrollers) scroll_size else 0;
    const extra: i32 = bar + 2 * text_margin + 8;
    return switch (which) {
        gc.GDOMAIN_MINIMUM => .{ .width = 8 * em + extra, .height = 3 * line + bar + 8 },
        gc.GDOMAIN_MAXIMUM => .{ .width = gc.GDOMAIN_UNLIMITED, .height = gc.GDOMAIN_UNLIMITED },
        else => .{ .width = 60 * em + extra, .height = 20 * line + bar + 8 },
    };
}

// --- the dispatcher ---------------------------------------------------------

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const base = gadgets.baseOf(cl);
    const ib = base.intuition_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = ib.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const obj: *Object = @ptrFromInt(made);
            const new: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, obj);
            own.* = .{};
            const memory = memoryOf(base);
            own.history = undo.History.init(memory);
            if (Text.init(memory, base.unicode_base)) |text| {
                own.text = text;
                own.text.layout.measure = measureWide;
                own.text.layout.context = &own.wide;
                own.ready = true;
            }
            own.scrollers = base.utility_base.GetTagData(te.TEXTEDIT_Scrollers, 1, new.attr_list) != 0;
            const frame_tags = [_]TagItem{ .{ .tag = ic.IA_StylePart, .data = ic.PART_FIELD }, .{} };
            if (own.ready) own.frame = ib.NewObjectTagList(null, classusr.FRAMEICLASS, &frame_tags);
            const vertical_tags = [_]TagItem{
                .{ .tag = pg.PGA_Freedom, .data = pg.FREEVERT },
                .{ .tag = sr.SCROLLER_Arrows, .data = scroll_size },
                .{ .tag = icc.ICA_TARGET, .data = made },
                .{},
            };
            const horizontal_tags = [_]TagItem{
                .{ .tag = pg.PGA_Freedom, .data = pg.FREEHORIZ },
                .{ .tag = sr.SCROLLER_Arrows, .data = scroll_size },
                .{ .tag = icc.ICA_TARGET, .data = made },
                .{ .tag = icc.ICA_MAP, .data = @intFromPtr(&left_map) },
                .{},
            };
            if (own.frame != null and own.scrollers) {
                own.vertical = ib.NewObjectTagList(null, sr.SCROLLER_CLASS, &vertical_tags);
                own.horizontal = ib.NewObjectTagList(null, sr.SCROLLER_CLASS, &horizontal_tags);
            }
            if (own.frame == null or (own.scrollers and (own.vertical == null or own.horizontal == null))) {
                ib.DisposeObject(own.vertical);
                ib.DisposeObject(own.horizontal);
                ib.DisposeObject(own.frame);
                if (own.ready) {
                    own.text.deinit();
                    own.history.deinit();
                }
                var gone = classusr.Msg{ .method_id = classusr.OM_DISPOSE };
                _ = ib.SendSuperMessage(cl, obj, &gone);
                return 0;
            }
            _ = setAttrs(base, own, new.attr_list);
            const g = gc.gadget(obj);
            g.flags |= gc.GFLG_TYPING | gc.GFLG_TABCYCLE;
            // As big as it looks right, unless given a size.
            const ub = base.utility_base;
            const sized = ub.FindTagItem(gc.GA_Width, new.attr_list) != null or ub.FindTagItem(gc.GA_Height, new.attr_list) != null;
            if (!sized) {
                const size = domain(base, own, g, null, gc.GDOMAIN_NOMINAL);
                const tags = [_]TagItem{
                    .{ .tag = gc.GA_Width, .data = @intCast(size.width) },
                    .{ .tag = gc.GA_Height, .data = @intCast(size.height) },
                    .{},
                };
                var set = classusr.OpSet{ .method_id = classusr.OM_SET, .attr_list = &tags };
                _ = ib.SendSuperMessage(cl, obj, @ptrCast(&set));
            }
            syncLayout(base, own, obj, null);
            return made;
        },
        classusr.OM_DISPOSE => {
            const own = classes.instData(Data, cl, o orelse return 0);
            ib.DisposeObject(own.vertical);
            ib.DisposeObject(own.horizontal);
            ib.DisposeObject(own.frame);
            if (own.marks) |marks| base.sys_base.FreeVec(marks);
            own.marks = null;
            own.wide.close();
            if (own.ready) {
                own.text.deinit();
                own.history.deinit();
                own.ready = false;
            }
            return ib.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_SET, classusr.OM_UPDATE => {
            const set: *classusr.OpSet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const ub = base.utility_base;
            // A scroller moving - its own, or one in the window's border -
            // or a program setting the view: the view follows, and the
            // cursor stays where it is.
            var moved = false;
            if (msg.method_id == classusr.OM_UPDATE) if (ub.FindTagItem(sr.SCROLLER_Top, set.attr_list)) |item| {
                own.top = @truncate(item.data);
                moved = true;
            };
            if (ub.FindTagItem(te.TEXTEDIT_TopVert, set.attr_list)) |item| {
                own.top = @truncate(item.data);
                moved = true;
            }
            if (ub.FindTagItem(te.TEXTEDIT_TopHoriz, set.attr_list)) |item| {
                own.left = if (own.wrap) 0 else @truncate(item.data);
                moved = true;
            }
            if (moved) {
                own.top = @min(own.top, lastTop(own, partsOf(base, own, o.?, set.gadget_info).visible));
                support.redraw(ib, o.?, set.gadget_info);
                tell(base, own, o.?, set.gadget_info);
                if (msg.method_id == classusr.OM_UPDATE) return 0;
            }
            var shows = ib.SendSuperMessage(cl, o, msg) != 0;
            if (setAttrs(base, own, set.attr_list)) shows = true;
            if (shows and classes.objectClass(o.?) == cl and set.gadget_info != null) {
                syncLayout(base, own, o.?, set.gadget_info);
                showCursor(base, own, o.?, set.gadget_info);
                support.redraw(ib, o.?, set.gadget_info);
                tell(base, own, o.?, set.gadget_info);
                return 0;
            }
            return @intFromBool(shows or moved);
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const line = own.text.lineOf(own.cursor);
            get.storage.* = switch (get.attr_id) {
                te.TEXTEDIT_Length => own.text.length(),
                te.TEXTEDIT_WordWrap => @intFromBool(own.wrap),
                te.TEXTEDIT_LineNumbers => @intFromBool(own.line_numbers),
                te.TEXTEDIT_ReadOnly => @intFromBool(own.read_only),
                te.TEXTEDIT_Changed => @intFromBool(own.changed),
                te.TEXTEDIT_CursorLine => line,
                te.TEXTEDIT_CursorColumn => own.text.charsBetween(own.text.lineStart(line), own.cursor),
                te.TEXTEDIT_Lines => own.text.lineCount(),
                te.TEXTEDIT_TopVert => nowTold(base, own, o.?, null).top,
                te.TEXTEDIT_TotalVert => own.text.rowCount(),
                te.TEXTEDIT_VisibleVert => nowTold(base, own, o.?, null).visible,
                te.TEXTEDIT_TopHoriz => own.left,
                te.TEXTEDIT_TotalHoriz => nowTold(base, own, o.?, null).widest,
                te.TEXTEDIT_VisibleHoriz => nowTold(base, own, o.?, null).width,
                te.TEXTEDIT_Scrollers => @intFromBool(own.scrollers),
                te.TEXTEDIT_HighlightHook => @intFromPtr(own.highlight_hook),
                te.TEXTEDIT_CanUndo => @intFromBool(own.history.canUndo()),
                te.TEXTEDIT_CanRedo => @intFromBool(own.history.canRedo()),
                else => return ib.SendSuperMessage(cl, o, msg),
            };
            return 1;
        },
        gc.GM_DOMAIN => {
            const ask: *gc.GpDomain = @ptrCast(@alignCast(msg));
            ask.domain = domain(base, classes.instData(Data, cl, o.?), gc.gadget(o.?), ask.gadget_info, ask.which);
            return 1;
        },
        gc.GM_LAYOUT => {
            const layout: *gc.GpLayout = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            syncLayout(base, own, o.?, layout.gadget_info);
            showCursor(base, own, o.?, layout.gadget_info);
            tell(base, own, o.?, layout.gadget_info);
            return ib.SendSuperMessage(cl, o, msg);
        },
        gc.GM_HITTEST => {
            const ht: *gc.GpHitTest = @ptrCast(@alignCast(msg));
            const b = gc.boxFor(gc.gadget(o.?), ht.gadget_info);
            return if (support.inside(ht.mouse.x, ht.mouse.y, b.width, b.height)) gc.GMR_GADGETHIT else 0;
        },
        gc.GM_RENDER => {
            render(base, cl, o.?, @ptrCast(@alignCast(msg)));
            return 0;
        },
        // Three rows a notch down the text, an eighth of the field a notch
        // across it when rows do not wrap; the cursor stays where it is,
        // as when a scroller moves the view.
        gc.GM_WHEEL => {
            const wh: *gc.GpWheel = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            if (!own.ready) return 0;
            const parts = partsOf(base, own, o.?, wh.gadget_info);
            const was_top = own.top;
            const was_left = own.left;
            if (wh.down != 0) {
                const to = @as(i64, own.top) + 3 * @as(i64, wh.down);
                own.top = @intCast(@min(@max(to, 0), @as(i64, lastTop(own, parts.visible))));
            }
            if (wh.across != 0 and !own.wrap) {
                const width: i64 = @max(parts.area.width, 1);
                const widest: i64 = @as(i64, own.text.widest) + cursorRoom(&own.text);
                const per_notch: i64 = @max(@divTrunc(width, 8), 1);
                const to = @as(i64, own.left) + per_notch * wh.across;
                own.left = @intCast(@min(@max(to, 0), @max(widest - width, 0)));
            }
            if (own.top != was_top or own.left != was_left) {
                support.redraw(ib, o.?, wh.gadget_info);
                tell(base, own, o.?, wh.gadget_info);
            }
            return 1;
        },
        // The key that works it gives it the keyboard.
        gc.GM_KEY => {
            const k: *gc.GpKey = @ptrCast(@alignCast(msg));
            return if (gc.keyIsFor(o.?, k)) gc.GMKR_ACTIVATE else gc.GMKR_NOTHING;
        },
        gc.GM_GOACTIVE => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            if (!own.ready) return gc.GMR_NOREUSE;
            const e = in.event orelse {
                // Given the keyboard by the program or by Tab.
                own.active = true;
                refresh(base, own, o.?, in.gadget_info);
                return gc.GMR_MEACTIVE;
            };
            const parts = partsOf(base, own, o.?, in.gadget_info);
            const which = scrollerAt(own, parts, in.mouse.x, in.mouse.y);
            if (which != .none) {
                const result = toScroller(base, own, o.?, in, which);
                if (result == gc.GMR_MEACTIVE) own.scrolling = which;
                return result & ~gc.GMR_VERIFY;
            }
            own.active = true;
            pressAt(base, own, o.?, in, e);
            return gc.GMR_MEACTIVE;
        },
        gc.GM_HANDLEINPUT => {
            const in: *gc.GpInput = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            if (own.scrolling != .none) {
                const result = toScroller(base, own, o.?, in, own.scrolling);
                if (result == gc.GMR_MEACTIVE) return gc.GMR_MEACTIVE;
                own.scrolling = .none;
                // A scroller let go: the keyboard stays where it was.
                return if (own.active) gc.GMR_MEACTIVE else result & ~gc.GMR_VERIFY;
            }
            const e = in.event orelse return gc.GMR_MEACTIVE;
            switch (e.class) {
                ie.IECLASS_RAWKEY => return key(base, own, o.?, in, e),
                ie.IECLASS_CHARACTER => return character(base, own, o.?, in, e),
                ie.IECLASS_NEWPOINTERPOS => {
                    const b = gc.boxFor(gc.gadget(o.?), in.gadget_info);
                    const parts = partsOf(base, own, o.?, in.gadget_info);
                    switch (e.code) {
                        ie.IECODE_LBUTTON => {
                            if (!support.inside(in.mouse.x, in.mouse.y, b.width, b.height)) {
                                own.active = false;
                                own.pressed = false;
                                refresh(base, own, o.?, in.gadget_info);
                                return gc.GMR_REUSE;
                            }
                            const which = scrollerAt(own, parts, in.mouse.x, in.mouse.y);
                            if (which != .none) {
                                if (toScroller(base, own, o.?, in, which) == gc.GMR_MEACTIVE) own.scrolling = which;
                                return gc.GMR_MEACTIVE;
                            }
                            pressAt(base, own, o.?, in, e);
                        },
                        ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX => own.pressed = false,
                        // The menu button: the window's menus.
                        ie.IECODE_RBUTTON => return giveBack(base, own, o.?, in.gadget_info),
                        else => if (own.pressed) {
                            const pos = posUnder(own, parts, in.mouse.x, in.mouse.y);
                            if (pos != own.cursor) {
                                moveTo(own, pos, true, false);
                                showCursor(base, own, o.?, in.gadget_info);
                                refresh(base, own, o.?, in.gadget_info);
                            }
                        },
                    }
                },
                // Held past the top or the bottom: a row each tick.
                ie.IECLASS_TIMER => if (own.pressed) {
                    const parts = partsOf(base, own, o.?, in.gadget_info);
                    const above = in.mouse.y < parts.area.top;
                    const below = in.mouse.y >= parts.area.top + parts.area.height;
                    if (above or below) {
                        moveRows(own, below, 1, true);
                        showCursor(base, own, o.?, in.gadget_info);
                        refresh(base, own, o.?, in.gadget_info);
                    }
                },
                else => {},
            }
            return gc.GMR_MEACTIVE;
        },
        gc.GM_GOINACTIVE => {
            const gone: *gc.GpGoInactive = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            own.pressed = false;
            if (own.scrolling != .none) {
                const scroller = scrollerOf(own, own.scrolling).?;
                own.scrolling = .none;
                _ = ib.SendMessage(scroller, msg);
            }
            if (own.active) {
                own.active = false;
                support.redraw(ib, o.?, gone.gadget_info);
            }
            return 0;
        },
        te.TEM_GETTEXT, te.TEM_SELECTION => {
            const ask: *te.TepText = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const sel = selection(own);
            const from = if (msg.method_id == te.TEM_GETTEXT) 0 else sel.from;
            const to = if (msg.method_id == te.TEM_GETTEXT) own.text.length() else sel.to;
            if (ask.buffer) |buffer| own.text.copyOut(from, @min(to, from + ask.size), buffer);
            return to - from;
        },
        te.TEM_INSERT => {
            const in: *te.TepInsert = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const bytes: []const u8 = if (in.text) |text| text[0..in.length] else &.{};
            own.history.seal();
            const sel = selection(own);
            if (sel.from == sel.to and bytes.len == 0) return 0;
            if (!replace(base, own, sel.from, sel.to, bytes, false)) return 0;
            showCursor(base, own, o.?, in.gadget_info);
            refresh(base, own, o.?, in.gadget_info);
            return 1;
        },
        te.TEM_UNDO, te.TEM_REDO, te.TEM_SELECTALL => {
            const command: *te.TepCommand = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const did = switch (msg.method_id) {
                te.TEM_UNDO => !own.read_only and undoLast(own),
                te.TEM_REDO => !own.read_only and redoNext(own),
                else => blk: {
                    own.anchor = 0;
                    own.cursor = own.text.length();
                    own.history.seal();
                    break :blk true;
                },
            };
            if (!did) return 0;
            showCursor(base, own, o.?, command.gadget_info);
            refresh(base, own, o.?, command.gadget_info);
            return 1;
        },
        te.TEM_FIND, te.TEM_REPLACE, te.TEM_REPLACEALL => {
            const find: *te.TepFind = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            const needle = find.text[0..find.length];
            const with: []const u8 = if (find.with) |text| text[0..find.with_length] else &.{};
            const any_case = find.flags & te.TEFF_ANYCASE != 0;
            var answer: usize = 0;
            switch (msg.method_id) {
                te.TEM_FIND => answer = @intFromBool(findNext(own, needle, find.flags)),
                te.TEM_REPLACE => {
                    const sel = selection(own);
                    const end = own.text.matchAt(sel.from, needle, any_case);
                    if (end != null and end.? == sel.to) {
                        own.history.seal();
                        if (replace(base, own, sel.from, sel.to, with, false)) answer = 1;
                    }
                    _ = findNext(own, needle, find.flags);
                },
                else => {
                    own.history.seal();
                    answer = replaceAll(base, own, needle, with, any_case);
                },
            }
            showCursor(base, own, o.?, find.gadget_info);
            refresh(base, own, o.?, find.gadget_info);
            return answer;
        },
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}
