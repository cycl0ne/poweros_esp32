// SPDX-License-Identifier: MIT
//! Displays: the monitors arranged and set up, in a window. Built against
//! the SDK only.
//!
//!   SYS:System/Displays [BOARD=<board>]
//!
//! BOARD picks that board's display as the window opens, named as `C:Rtg`
//! lists it; the main display is picked without it.
//!
//! **The desk** is drawn at the top (`desk.zig`, `picture.zig`): every
//! board with a monitor on it a box to scale, standing where the pointer
//! finds it, numbered - in rtg.library's order when the window opens, a
//! number kept while the window is open - and named by its monitor, or
//! by its output or board where the monitor says nothing. A display
//! dragged and let go is put flush against the nearest, since the
//! pointer goes from one display to the next only where their edges
//! meet, and the place of every display is in force at once: each
//! board's settings line says it (`RTGSET_PLACE`), and the main display
//! stands at 0,0. **Identify** shows each display's number on it, large,
//! for three seconds (rtg.library's overlay).
//!
//! **The display picked** - pressed on the desk - is set up below it: its
//! mode, from the modes its board has, whether it is the main display,
//! which the desktop goes to (`RTGSET_FIRST`), how its picture is
//! mirrored, the brightness of a display with a backlight, and the range
//! of the colours an output sends to a television. Each is in force at
//! once. A new mode is kept only when Keep is pressed within fifteen
//! seconds: without, the display goes back to the mode it had - a mode
//! the monitor cannot show leaves it dark until then. Displays that
//! stood against the right or bottom edge of a display put in another
//! mode move with that edge.
//!
//! **Save** writes the settings to ENV:Sys/display.prefs and
//! ENVARC:Sys/display.prefs, so they are kept over a restart; **Use** to
//! ENV:Sys alone; both end the program. **Cancel**, the close gadget and
//! Ctrl-C put every display's line back as it was when the window opened,
//! its mode and place with it. **Edit** has Last Saved - the settings in
//! ENVARC put in force - and Restore, which puts back what the window
//! found. A monitor that comes or goes, and a change made elsewhere,
//! `C:Rtg` say, are shown as they happen (`AddRtgNotify`).

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const locale = sdk.locale;
const rtg = sdk.rtg;
const utility = sdk.utility;
const diskfont = sdk.diskfont;
const timer = sdk.devices.timer;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const TagItem = utility.TagItem;
const Object = intuition.Object;
const gc = intuition.gadgetclass;
const icc = intuition.icclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const sc = intuition.screens;
const mn = intuition.menus;
const classusr = intuition.classusr;
const cv = sdk.gadgets.canvas;
const ch = sdk.gadgets.chooser;
const cb = sdk.gadgets.checkbox;
const sl = sdk.gadgets.slider;
const tx = sdk.gadgets.text;
const strings = @import("strings");
const Id = strings.Id;
const Text = locale.Strings(strings);
const desk = @import("desk.zig");
const picture = @import("picture.zig");

pub const COMMAND_NAME = "Displays";
const VERSION = "1.0";
const DATE = "02.12.2026";
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;
const ABOUT_VERSION = COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")";

const template = "BOARD/K";
const arg_board = 0;
const arg_count = 1;

/// How long the numbers stay on the displays, and how long a new mode
/// waits to be kept, in seconds.
const identify_seconds = 3;
const keep_seconds = 15;
/// The canvas's size as the window opens, the room round the desk on
/// it, and how near on it edges come before they are put in line.
const canvas_width = 560;
const canvas_height = 260;
const canvas_margin = 16;
const near_pixels = 10;
/// How far the pointer moves on the canvas before a press is a drag.
const drag_pixels = 3;
/// The most modes of a display listed.
const modes_most = 96;
/// The numbers' height on the canvas, and on the badges.
const number_rows = 28;
const badge_rows = 88;
/// The texts' room: a mode's label, a display's details, the status line
/// and the line of the window that asks for a mode to be kept.
const mode_text_size = 40;
const line_size = 160;

const ID_CANVAS = 1;
const ID_IDENTIFY = 2;
const ID_MODE = 3;
const ID_MAIN = 4;
const ID_MIRROR = 5;
const ID_BRIGHTNESS = 6;
const ID_RANGE = 7;
const ID_SAVE = 8;
const ID_USE = 9;
const ID_CANCEL = 10;
const ID_KEEP = 11;
const ID_GO_BACK = 12;

// --- the menus ------------------------------------------------------------------------

const MENU_PROJECT = 0;
const ITEM_ABOUT = 0;
const ITEM_QUIT = 2;
const MENU_EDIT = 1;
const ITEM_LAST_SAVED = 0;
const ITEM_RESTORE = 1;

const MenuEntry = struct { menu: mn.NewMenu, text: ?Id = null };

fn menuTitle(text: Id) MenuEntry {
    return .{ .menu = .{ .type = mn.NM_TITLE, .label = strings.builtin(text) }, .text = text };
}

fn menuItem(text: Id, key: ?[*:0]const u8) MenuEntry {
    return .{ .menu = .{ .type = mn.NM_ITEM, .label = strings.builtin(text), .comm_key = key }, .text = text };
}

const bar = MenuEntry{ .menu = .{ .type = mn.NM_ITEM, .label = mn.NM_BARLABEL } };

const menu_table = [_]MenuEntry{
    menuTitle(.MSG_MENU_PROJECT),
    menuItem(.MSG_MENU_ABOUT, null),
    bar,
    menuItem(.MSG_MENU_QUIT, "Q"),
    menuTitle(.MSG_MENU_EDIT),
    menuItem(.MSG_MENU_LAST_SAVED, null),
    menuItem(.MSG_MENU_RESTORE, null),
};

fn pair(tag: utility.Tag, data: usize) TagItem {
    return .{ .tag = tag, .data = data };
}

/// `text` copied into `into`, cut to fit and ended with a NUL; empty for
/// none.
fn copyText(into: []u8, text: ?[*:0]const u8) void {
    @memset(into, 0);
    const from = text orelse return;
    var at: usize = 0;
    while (at < into.len - 1 and from[at] != 0) : (at += 1) into[at] = from[at];
}

/// Whether two NUL-ended texts in buffers are the same.
fn sameText(one: []const u8, other: []const u8) bool {
    var at: usize = 0;
    while (at < one.len and at < other.len) : (at += 1) {
        if (one[at] != other[at]) return false;
        if (one[at] == 0) return true;
    }
    return true;
}

fn textOf(buffer: []const u8) [*:0]const u8 {
    return @ptrCast(buffer.ptr);
}

/// Whether two modes are listed as one: the same size and kind, and the
/// same refresh to the hundredth of a Hertz, as their labels say.
fn sameMode(one: *const rtg.RtgMode, other: *const rtg.RtgMode) bool {
    const kind = rtg.modes.RTGMF_INTERLACED;
    return one.width == other.width and one.height == other.height and
        one.flags & kind == other.flags & kind and
        (one.refresh_mhz + 5) / 10 == (other.refresh_mhz + 5) / 10;
}

/// Whether `one` is listed before `other`: the wider first, then the
/// taller, then the faster, a progressive one before an interlaced one.
fn before(one: *const rtg.RtgMode, other: *const rtg.RtgMode) bool {
    if (one.width != other.width) return one.width > other.width;
    if (one.height != other.height) return one.height > other.height;
    if (one.refresh_mhz != other.refresh_mhz) return one.refresh_mhz > other.refresh_mhz;
    const kind = rtg.modes.RTGMF_INTERLACED;
    return one.flags & kind < other.flags & kind;
}

/// Whether two settings lines say the same.
fn sameLine(one: *const rtg.RtgSettings, other: *const rtg.RtgSettings) bool {
    const one_bytes: [*]const u8 = @ptrCast(one);
    const other_bytes: [*]const u8 = @ptrCast(other);
    for (0..@sizeOf(rtg.RtgSettings)) |at| {
        if (one_bytes[at] != other_bytes[at]) return false;
    }
    return true;
}

// --- the program ----------------------------------------------------------------------

/// A display on the desk: its board, its number, its box, its settings
/// line as read, what its board can do, and what it is called.
const Shown = struct {
    board: *rtg.RtgBoard,
    number: u32 = 0,
    box: desk.Box = .{},
    line: rtg.RtgSettings = .{},
    caps: u32 = 0,
    brightness_steps: u32 = 0,
    brightness: u32 = 0,
    mirror_x: bool = false,
    mirror_y: bool = false,
    /// Its monitor's name, else its output's, else its board's.
    name: [32]u8 = @splat(0),
    /// Its monitor's name alone, empty where it says nothing.
    monitor: [32]u8 = @splat(0),
    board_name: [24]u8 = @splat(0),
    label: [24]u8 = @splat(0),
};

/// A board's settings line as it was.
const Kept = struct {
    board: *rtg.RtgBoard,
    line: rtg.RtgSettings,
};

/// A display being dragged on the canvas.
const Drag = struct {
    board: *rtg.RtgBoard,
    /// Where it was pressed on the canvas, its box then, and where it is
    /// now, not yet put against another.
    from_x: i32,
    from_y: i32,
    start: desk.Box,
    at: desk.Box,
    /// The desk as it was drawn when the drag began, kept for the drag.
    fit: desk.Fit,
    moved: bool = false,
};

/// A new mode waiting to be kept: every display's line as it was before,
/// to go back to, and the seconds left.
const Trial = struct {
    number: u32,
    width: u32,
    height: u32,
    old_width: u32,
    old_height: u32,
    lines: [desk.displays_most]Kept = undefined,
    count: usize = 0,
    seconds_left: u32 = keep_seconds,
};

const App = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    rb: *RtgBase,
    dfb: ?*DiskfontBase,
    words: *const Text,

    object: ?*Object = null,
    window: ?*intuition.Window = null,
    screen: ?*intuition.Screen = null,
    draw_info: ?*sc.DrawInfo = null,
    menu: ?*intuition.Menu = null,

    canvas: ?*Object = null,
    status: ?*Object = null,
    details: ?*Object = null,
    mode_chooser: ?*Object = null,
    main_box: ?*Object = null,
    mirror_chooser: ?*Object = null,
    brightness_slider: ?*Object = null,
    range_chooser: ?*Object = null,

    rp: ?*graphics.RastPort = null,
    canvas_w: i32 = 0,
    canvas_h: i32 = 0,
    pens: picture.Pens = .{},
    number_font: ?*graphics.TextFont = null,
    fit: desk.Fit = .{},

    shown: [desk.displays_most]Shown = undefined,
    count: usize = 0,
    picked: ?*rtg.RtgBoard = null,
    /// The board each number is given to: number 1 in the first.
    numbered: [desk.displays_most]?*rtg.RtgBoard = @splat(null),
    /// Every board's line as the window first found it, for Cancel.
    initial: [desk.displays_most]Kept = undefined,
    initial_count: usize = 0,
    /// The boards changed while a drag went on: read again at its end.
    stale: bool = false,

    /// The picked display's modes, as listed: one of each size, refresh
    /// and kind, the widest first, and their labels.
    modes: [modes_most]rtg.RtgMode = undefined,
    mode_count: usize = 0,
    modes_of: ?*rtg.RtgBoard = null,
    mode_texts: [modes_most][mode_text_size]u8 = undefined,
    mode_labels: [modes_most + 1:null]?[*:0]const u8 = @splat(null),
    mirror_labels: [4:null]?[*:0]const u8 = @splat(null),
    range_labels: [3:null]?[*:0]const u8 = @splat(null),

    details_text: [line_size]u8 = @splat(0),
    status_text: [line_size]u8 = @splat(0),

    drag: ?Drag = null,

    trial: ?Trial = null,
    keep_object: ?*Object = null,
    keep_window: ?*intuition.Window = null,
    keep_line: ?*Object = null,
    keep_text: [line_size]u8 = @splat(0),
    /// What holds the main window's input while the window that asks is
    /// up: an empty requester in its corner.
    blocker: intuition.Requester = .{},
    blocked: bool = false,

    /// Seconds the numbers stay on the displays, and the boards that show
    /// one.
    identify_left: u32 = 0,
    badged: [desk.displays_most]?*rtg.RtgBoard = @splat(null),

    timer_port: ?*exec.MsgPort = null,
    timer_req: timer.TimeRequest = .{},
    timer_open: bool = false,
    timer_out: bool = false,

    notify_bit: i8 = -1,
    notify: ?*rtg.RtgNotify = null,

    // --- the gadgets ------------------------------------------------------------------

    fn set(app: *App, object: ?*Object, tags: []const TagItem) void {
        _ = app.ib.SetGadgetAttrsTagList(object orelse return, app.window, tags.ptr);
    }

    fn enable(app: *App, object: ?*Object, on: bool) void {
        app.set(object, &.{ pair(gc.GA_Disabled, @intFromBool(!on)), .{} });
    }

    /// A message on the status line.
    fn say(app: *App, comptime id: Id, args: anytype) void {
        var text: [line_size]u8 = undefined;
        _ = app.words.format(&text, id, args);
        app.showStatus(&text);
    }

    fn showStatus(app: *App, text: []const u8) void {
        if (sameText(text, &app.status_text)) return;
        copyText(&app.status_text, textOf(text));
        app.set(app.status, &.{ pair(tx.TEXT_Text, @intFromPtr(&app.status_text)), .{} });
    }

    // --- the displays -----------------------------------------------------------------

    fn indexOf(app: *const App, board: *rtg.RtgBoard) ?usize {
        for (app.shown[0..app.count], 0..) |*one, index| {
            if (one.board == board) return index;
        }
        return null;
    }

    fn pickedIndex(app: *const App) ?usize {
        return app.indexOf(app.picked orelse return null);
    }

    /// Whether `board` is still on rtg.library's list: a board that went
    /// is not touched.
    fn alive(app: *App, board: *rtg.RtgBoard) bool {
        var one = app.rb.NextBoard(null);
        while (one) |listed| : (one = app.rb.NextBoard(listed)) {
            if (listed == board) return true;
        }
        return false;
    }

    /// The number of `board`: the one it was given, else the lowest free.
    fn numberOf(app: *App, board: *rtg.RtgBoard) u32 {
        for (app.numbered, 0..) |given, index| {
            if (given == board) return @intCast(index + 1);
        }
        for (&app.numbered, 0..) |*slot, index| {
            if (slot.* != null) continue;
            slot.* = board;
            return @intCast(index + 1);
        }
        return 0;
    }

    /// `board`'s line kept as the window first found it.
    fn remember(app: *App, board: *rtg.RtgBoard, line: *const rtg.RtgSettings) void {
        for (app.initial[0..app.initial_count]) |kept| {
            if (kept.board == board) return;
        }
        if (app.initial_count == app.initial.len) return;
        app.initial[app.initial_count] = .{ .board = board, .line = line.* };
        app.initial_count += 1;
    }

    /// The boxes of the displays, in `into`.
    fn boxes(app: *const App, into: *[desk.displays_most]desk.Box) []desk.Box {
        for (app.shown[0..app.count], 0..) |*one, index| into[index] = one.box;
        return into[0..app.count];
    }

    /// Every board with a monitor read again: its box, its line, what it
    /// can do and what it is called.
    fn read(app: *App) void {
        const rb = app.rb;
        const hidden = rtg.boards.RTGBF_GONE | rtg.boards.RTGBF_NO_DISPLAY;
        var count: usize = 0;
        var placed: desk.Set = 0;
        var board = rb.NextBoard(null);
        while (board) |one| : (board = rb.NextBoard(one)) {
            if (count == desk.displays_most) break;
            var info: rtg.RtgBoardInfo = .{};
            if (rb.GetBoardInfo(one, &info, @sizeOf(rtg.RtgBoardInfo)) == 0) continue;
            if (info.flags & hidden != 0) continue;
            const shown = &app.shown[count];
            shown.* = .{
                .board = one,
                .caps = info.caps,
                .brightness_steps = info.brightness_steps,
                .brightness = info.brightness,
                .mirror_x = info.mirror_x != 0,
                .mirror_y = info.mirror_y != 0,
            };
            copyText(&shown.board_name, info.name);
            copyText(&shown.label, info.label);
            var monitor: rtg.RtgMonitorInfo = .{};
            if (rb.GetBoardMonitor(one, &monitor, @sizeOf(rtg.RtgMonitorInfo)) != 0) copyText(&shown.monitor, @ptrCast(&monitor.name));
            const name: [*:0]const u8 = if (shown.monitor[0] != 0) textOf(&shown.monitor) else if (shown.label[0] != 0) textOf(&shown.label) else textOf(&shown.board_name);
            copyText(&shown.name, name);
            if (rb.GetBoardSettings(one, &shown.line, @sizeOf(rtg.RtgSettings)) != @sizeOf(rtg.RtgSettings)) shown.line = .{};
            app.remember(one, &shown.line);

            // Its size is the mode it is in; where it is in none yet, the
            // desk's or the one it comes up in.
            var place: sc.DeskPlace = .{};
            const on_desk = app.ib.GetDeskPlace(one, &place);
            var width: i32 = @intCast(info.width);
            var height: i32 = @intCast(info.height);
            if ((width == 0 or height == 0) and on_desk) {
                width = place.width;
                height = place.height;
            }
            if (width == 0 or height == 0) {
                var mode: rtg.RtgMode = .{};
                if (rb.BestBoardMode(one, rtg.RTG_ANY, rtg.RTG_ANY, rtg.RTG_ANY, rtg.RTG_ANY, &mode) != 0) {
                    width = @intCast(mode.width);
                    height = @intCast(mode.height);
                }
            }
            shown.box = .{ .width = @max(width, 1), .height = @max(height, 1) };
            // Where it stands: where its line places it, else where the
            // desk has it; with neither, beside the others below.
            if (shown.line.flags & rtg.RTGSET_PLACE != 0) {
                shown.box.x = shown.line.place_x;
                shown.box.y = shown.line.place_y;
                placed |= desk.bit(count);
            } else if (on_desk) {
                shown.box.x = place.left;
                shown.box.y = place.top;
                placed |= desk.bit(count);
            }
            count += 1;
        }
        app.count = count;
        // One the desk has not got yet stands where the desk will put
        // it: the first at 0,0, another beside the others.
        var held: [desk.displays_most]desk.Box = undefined;
        for (0..count) |index| {
            if (placed & desk.bit(index) != 0) continue;
            const shown = &app.shown[index];
            const among: desk.Set = if (index == 0) 0 else placed;
            shown.box = desk.beside(app.boxes(&held), among, shown.box.width, shown.box.height);
            placed |= desk.bit(index);
        }
        // A number given back by a board that went.
        for (&app.numbered) |*slot| {
            const given = slot.* orelse continue;
            if (app.indexOf(given) == null) slot.* = null;
        }
        for (app.shown[0..count]) |*shown| shown.number = app.numberOf(shown.board);
        if (app.pickedIndex() == null) app.picked = if (count > 0) app.shown[0].board else null;
    }

    /// `line` made `shown`'s board's settings line; false, said on the
    /// status line, where rtg.library refused it.
    fn writeLine(app: *App, shown: *Shown, line: *const rtg.RtgSettings) bool {
        if (sameLine(&shown.line, line)) return true;
        const result = app.rb.SetBoardSettings(shown.board, line);
        if (result != rtg.errors.RTGERR_OK) {
            app.say(.MSG_REFUSED, .{app.rb.RtgErrorText(result)});
            return false;
        }
        shown.line = line.*;
        return true;
    }

    /// Every display placed where `placed` has its box.
    fn writePlaces(app: *App, placed: []const desk.Box) void {
        for (app.shown[0..app.count], placed) |*shown, box| {
            var line = shown.line;
            line.flags |= rtg.RTGSET_PLACE;
            line.place_x = box.x;
            line.place_y = box.y;
            if (app.writeLine(shown, &line)) shown.box = box;
        }
    }

    /// Whether any display's line places it: the desk lays the others
    /// by itself.
    fn anyPlaced(app: *const App) bool {
        for (app.shown[0..app.count]) |*shown| {
            if (shown.line.flags & rtg.RTGSET_PLACE != 0) return true;
        }
        return false;
    }

    /// How near edges come, in desk pixels, before they are put in line.
    fn near(app: *const App) i32 {
        return app.fit.deskLength(near_pixels);
    }

    // --- the canvas -------------------------------------------------------------------

    /// The picture made as big as the canvas's box now, and the pens and
    /// the font taken from the screen.
    fn fitCanvas(app: *App) void {
        const canvas = app.canvas orelse return;
        _ = app.ib.SetGadgetAttrsTagList(canvas, app.window, &[_]TagItem{
            pair(cv.CANVAS_Width, 0),
            pair(cv.CANVAS_Height, 0),
            .{},
        });
        var value: usize = 0;
        _ = app.ib.GetAttr(cv.CANVAS_RastPort, canvas, &value);
        app.rp = @ptrFromInt(value);
        _ = app.ib.GetAttr(cv.CANVAS_Width, canvas, &value);
        app.canvas_w = @intCast(value);
        _ = app.ib.GetAttr(cv.CANVAS_Height, canvas, &value);
        app.canvas_h = @intCast(value);
    }

    fn takeLook(app: *App) void {
        const info = app.draw_info orelse return;
        app.pens = picture.Pens.of(info.pens);
    }

    /// The desk drawn on the canvas: fitted to it anew, except during a
    /// drag, which keeps the fit it began with.
    fn draw(app: *App) void {
        const rp = app.rp orelse return;
        if (app.canvas_w <= 0 or app.canvas_h <= 0) return;
        var drawn: [desk.displays_most]picture.Drawn = undefined;
        var held: ?usize = null;
        for (app.shown[0..app.count], 0..) |*shown, index| {
            drawn[index] = .{
                .box = shown.box,
                .number = shown.number,
                .name = textOf(&shown.name),
                .picked = shown.board == app.picked,
            };
            if (app.drag) |drag| if (drag.board == shown.board and drag.moved) {
                drawn[index].box = drag.at;
                held = index;
            };
        }
        if (app.drag == null) {
            var each: [desk.displays_most]desk.Box = undefined;
            app.fit = desk.Fit.of(app.boxes(&each), app.canvas_w, app.canvas_h, canvas_margin);
        }
        const painter = picture.Painter{
            .gb = app.gb,
            .rp = rp,
            .width = app.canvas_w,
            .height = app.canvas_h,
            .pens = app.pens,
            .number_font = app.number_font orelse if (app.draw_info) |info| info.font else null,
            .name_font = if (app.draw_info) |info| info.font else null,
        };
        painter.show(drawn[0..app.count], if (app.drag) |drag| drag.fit else app.fit, held);
        app.ib.QueueGadgetRefresh(app.canvas.?);
    }

    /// Where the pointer is on the canvas.
    fn pointer(app: *App) struct { x: i32, y: i32 } {
        var x: usize = 0;
        var y: usize = 0;
        _ = app.ib.GetAttr(cv.CANVAS_X, app.canvas.?, &x);
        _ = app.ib.GetAttr(cv.CANVAS_Y, app.canvas.?, &y);
        return .{ .x = @truncate(@as(isize, @bitCast(x))), .y = @truncate(@as(isize, @bitCast(y))) };
    }

    /// A press on the canvas: the display under it picked, and held.
    fn press(app: *App) void {
        const at = app.pointer();
        for (app.shown[0..app.count]) |*shown| {
            const box = shown.box;
            if (at.x < app.fit.x(box.x) or at.x >= app.fit.x(box.right())) continue;
            if (at.y < app.fit.y(box.y) or at.y >= app.fit.y(box.bottom())) continue;
            app.drag = .{ .board = shown.board, .from_x = at.x, .from_y = at.y, .start = box, .at = box, .fit = app.fit };
            if (app.picked != shown.board) {
                app.picked = shown.board;
                app.showPicked();
            }
            app.draw();
            return;
        }
    }

    /// The pointer moved with the press held: the display follows it.
    fn dragged(app: *App) void {
        const drag = &(app.drag orelse return);
        const at = app.pointer();
        const dx = at.x - drag.from_x;
        const dy = at.y - drag.from_y;
        if (!drag.moved and @abs(dx) < drag_pixels and @abs(dy) < drag_pixels) return;
        drag.moved = true;
        drag.at = drag.start;
        drag.at.x += drag.fit.deskLength(dx);
        drag.at.y += drag.fit.deskLength(dy);
        app.draw();
    }

    /// The press let go: a display dragged put against the nearest, every
    /// display's place in force.
    fn release(app: *App) void {
        app.dragged();
        const drag = app.drag orelse return;
        app.drag = null;
        if (drag.moved) {
            if (app.indexOf(drag.board)) |index| {
                var each: [desk.displays_most]desk.Box = undefined;
                const placed = app.boxes(&each);
                desk.letGo(placed, index, 0, drag.at.x, drag.at.y, drag.fit.deskLength(near_pixels));
                app.writePlaces(placed);
                app.say(.MSG_PLACED, .{});
            }
        }
        if (app.stale) {
            app.stale = false;
            app.read();
            app.showPicked();
        }
        app.draw();
    }

    // --- the display picked ---------------------------------------------------------

    /// The gadgets under the desk set to the picked display.
    fn showPicked(app: *App) void {
        const index = app.pickedIndex() orelse {
            app.say(.MSG_NO_DISPLAYS, .{});
            app.set(app.details, &.{ pair(tx.TEXT_Text, @intFromPtr("")), .{} });
            for ([_]?*Object{ app.mode_chooser, app.main_box, app.mirror_chooser, app.brightness_slider, app.range_chooser }) |object| app.enable(object, false);
            return;
        };
        const shown = &app.shown[index];
        var text: [line_size]u8 = undefined;
        const number: u64 = shown.number;
        if (shown.monitor[0] == 0 and shown.label[0] == 0) {
            _ = app.words.format(&text, .MSG_DETAILS_BOARD, .{ number, textOf(&shown.board_name) });
        } else if (shown.monitor[0] != 0 and shown.label[0] != 0) {
            _ = app.words.format(&text, .MSG_DETAILS_LABELLED, .{ number, textOf(&shown.monitor), textOf(&shown.board_name), textOf(&shown.label) });
        } else {
            _ = app.words.format(&text, .MSG_DETAILS, .{ number, textOf(&shown.name), textOf(&shown.board_name) });
        }
        if (!sameText(&text, &app.details_text)) {
            copyText(&app.details_text, textOf(&text));
            app.set(app.details, &.{ pair(tx.TEXT_Text, @intFromPtr(&app.details_text)), .{} });
        }

        app.showModes(shown);

        const first = index == 0;
        app.set(app.main_box, &.{ pair(cb.CHECKBOX_Checked, @intFromBool(first)), pair(gc.GA_Disabled, @intFromBool(first or app.count < 2)), .{} });

        const mirrors = shown.caps & (rtg.boards.RTGBC_MIRROR_X | rtg.boards.RTGBC_MIRROR_Y) != 0;
        const mirror: usize = @as(usize, @intFromBool(shown.mirror_x)) | @as(usize, @intFromBool(shown.mirror_y)) << 1;
        app.set(app.mirror_chooser, &.{ pair(ch.CHOOSER_Active, mirror), pair(gc.GA_Disabled, @intFromBool(!mirrors)), .{} });

        const lit = shown.brightness_steps > 1;
        app.set(app.brightness_slider, &.{ pair(sl.SLIDER_Level, if (lit) shown.brightness else 0), pair(gc.GA_Disabled, @intFromBool(!lit)), .{} });

        const ranged = shown.caps & rtg.boards.RTGBC_COLOR_RANGE != 0;
        const range: usize = if (shown.line.flags & rtg.RTGSET_RANGE == 0) 0 else if (shown.line.flags & rtg.RTGSET_LIMITED_RANGE != 0) 2 else 1;
        app.set(app.range_chooser, &.{ pair(ch.CHOOSER_Active, range), pair(gc.GA_Disabled, @intFromBool(!ranged)), .{} });
    }

    /// The picked display's modes in the chooser, the one it is in shown:
    /// listed anew only where the board or its modes are another.
    fn showModes(app: *App, shown: *const Shown) void {
        var found: [modes_most]rtg.RtgMode = undefined;
        const there: usize = @min(app.rb.GetBoardModes(shown.board, &found, modes_most), modes_most);
        // One of each label, the one the display is in where it is one of
        // them; sorted as they go in. What is written stays behind what
        // is read, the mode being read taken first.
        var count: usize = 0;
        for (found[0..there]) |mode| {
            const kept: ?usize = for (found[0..count], 0..) |other, index| {
                if (sameMode(&other, &mode)) break index;
            } else null;
            if (kept) |index| {
                if (mode.flags & rtg.modes.RTGMF_CURRENT != 0) found[index] = mode;
                continue;
            }
            var at = count;
            while (at > 0 and before(&mode, &found[at - 1])) : (at -= 1) found[at] = found[at - 1];
            found[at] = mode;
            count += 1;
        }
        var same = app.modes_of == shown.board and count == app.mode_count;
        if (same) {
            for (found[0..count], app.modes[0..count]) |one, other| {
                if (one.id != other.id) same = false;
            }
        }
        if (!same) {
            // The chooser let go of its labels while they are written.
            const none = [_:null]?[*:0]const u8{};
            app.set(app.mode_chooser, &.{ pair(ch.CHOOSER_Labels, @intFromPtr(&none)), .{} });
            app.modes_of = shown.board;
            app.mode_count = count;
            for (found[0..count], 0..) |mode, index| {
                app.modeLabel(&mode, &app.mode_texts[index]);
                app.mode_labels[index] = textOf(&app.mode_texts[index]);
            }
            app.mode_labels[count] = null;
        }
        // Which one it is in can change with the same modes.
        @memcpy(app.modes[0..count], found[0..count]);
        // The mode it is in, as its size and refresh to the Hertz say.
        var active: usize = 0;
        for (app.modes[0..app.mode_count], 0..) |mode, index| {
            if (mode.flags & rtg.modes.RTGMF_CURRENT != 0) active = index;
        }
        app.set(app.mode_chooser, &.{
            pair(ch.CHOOSER_Labels, @intFromPtr(&app.mode_labels)),
            pair(ch.CHOOSER_Active, active),
            pair(gc.GA_Disabled, @intFromBool(app.mode_count < 2)),
            .{},
        });
    }

    /// A mode in words: its size, an "i" for an interlaced one, and its
    /// refresh, with two places where it is not whole - none for a board
    /// that does not know it.
    fn modeLabel(app: *App, mode: *const rtg.RtgMode, into: *[mode_text_size]u8) void {
        const hundredths = (mode.refresh_mhz + 5) / 10;
        const whole: u64 = hundredths / 100;
        const part: u64 = hundredths % 100;
        const kind: [*:0]const u8 = if (mode.flags & rtg.modes.RTGMF_INTERLACED != 0) "i" else "";
        const width: u64 = mode.width;
        const height: u64 = mode.height;
        if (mode.refresh_mhz == 0) {
            _ = app.words.format(into, .MSG_MODE_SIZE, .{ width, height, kind });
        } else if (part == 0) {
            _ = app.words.format(into, .MSG_MODE_WHOLE, .{ width, height, kind, whole });
        } else {
            _ = app.words.format(into, .MSG_MODE_PART, .{ width, height, kind, whole, part });
        }
    }

    // --- the settings ---------------------------------------------------------------

    /// Every display's line as it is now, in `trial`.
    fn keepLines(app: *const App, trial: *Trial) void {
        for (app.shown[0..app.count], 0..) |*shown, index| {
            trial.lines[index] = .{ .board = shown.board, .line = shown.line };
        }
        trial.count = app.count;
    }

    /// The mode listed at `index` picked for the picked display: in force
    /// at once, the displays beyond its right and bottom edges moved with
    /// them, and kept only when Keep is pressed in time.
    fn pickMode(app: *App, index: usize) void {
        const at = app.pickedIndex() orelse return;
        if (index >= app.mode_count) return;
        const shown = &app.shown[at];
        const mode = app.modes[index];
        if (mode.flags & rtg.modes.RTGMF_CURRENT != 0) return;
        var trial = Trial{
            .number = shown.number,
            .width = mode.width,
            .height = mode.height,
            .old_width = @intCast(shown.box.width),
            .old_height = @intCast(shown.box.height),
        };
        app.keepLines(&trial);
        var line = shown.line;
        line.flags |= rtg.RTGSET_MODE;
        line.mode_width = mode.width;
        line.mode_height = mode.height;
        line.mode_refresh_mhz = mode.refresh_mhz;
        if (!app.writeLine(shown, &line)) {
            app.showPicked();
            return;
        }
        if (app.anyPlaced()) {
            var each: [desk.displays_most]desk.Box = undefined;
            const placed = app.boxes(&each);
            desk.resize(placed, at, 0, @intCast(mode.width), @intCast(mode.height), app.near());
            app.writePlaces(placed);
        }
        app.trial = trial;
        app.openKeep();
        app.startTimer();
    }

    /// The new mode kept.
    fn keep(app: *App) void {
        const trial = app.trial orelse return;
        app.trial = null;
        app.closeKeep();
        app.say(.MSG_KEPT, .{ @as(u64, trial.number), @as(u64, trial.width), @as(u64, trial.height) });
    }

    /// The new mode not kept: every display's line as it was before it.
    fn goBack(app: *App) void {
        const trial = app.trial orelse return;
        app.trial = null;
        app.closeKeep();
        app.putBack(trial.lines[0..trial.count]);
        app.say(.MSG_WENT_BACK, .{ @as(u64, trial.number), @as(u64, trial.old_width), @as(u64, trial.old_height) });
        app.read();
        app.showPicked();
        app.draw();
    }

    /// Each line of `lines` made its board's again, where the board is
    /// still there and its line says something else now.
    fn putBack(app: *App, lines: []const Kept) void {
        for (lines) |kept| {
            if (!app.alive(kept.board)) continue;
            var now: rtg.RtgSettings = .{};
            if (app.rb.GetBoardSettings(kept.board, &now, @sizeOf(rtg.RtgSettings)) != @sizeOf(rtg.RtgSettings)) now = .{};
            if (sameLine(&now, &kept.line)) continue;
            _ = app.rb.SetBoardSettings(kept.board, &kept.line);
        }
    }

    /// The picked display made the main display, every display staying
    /// where it stands: the places written with it at 0,0 first.
    fn makeMain(app: *App) void {
        const at = app.pickedIndex() orelse return;
        if (at == 0) return;
        var each: [desk.displays_most]desk.Box = undefined;
        const placed = app.boxes(&each);
        desk.normalize(placed, at);
        app.writePlaces(placed);
        const shown = &app.shown[at];
        var line = shown.line;
        line.flags |= rtg.RTGSET_FIRST;
        if (app.writeLine(shown, &line)) app.say(.MSG_MAIN_NOW, .{@as(u64, shown.number)});
    }

    fn setMirror(app: *App, which: u32) void {
        const shown = &app.shown[app.pickedIndex() orelse return];
        var line = shown.line;
        line.flags &= ~(rtg.RTGSET_MIRROR_X | rtg.RTGSET_MIRROR_Y);
        line.flags |= rtg.RTGSET_MIRROR;
        if (which & 1 != 0) line.flags |= rtg.RTGSET_MIRROR_X;
        if (which & 2 != 0) line.flags |= rtg.RTGSET_MIRROR_Y;
        _ = app.writeLine(shown, &line);
    }

    fn setBrightness(app: *App, level: u32) void {
        const shown = &app.shown[app.pickedIndex() orelse return];
        var line = shown.line;
        line.flags |= rtg.RTGSET_BRIGHTNESS;
        line.brightness = @min(level, 100);
        _ = app.writeLine(shown, &line);
    }

    fn setRange(app: *App, which: u32) void {
        const shown = &app.shown[app.pickedIndex() orelse return];
        var line = shown.line;
        line.flags &= ~(rtg.RTGSET_RANGE | rtg.RTGSET_LIMITED_RANGE);
        if (which >= 1) line.flags |= rtg.RTGSET_RANGE;
        if (which == 2) line.flags |= rtg.RTGSET_LIMITED_RANGE;
        _ = app.writeLine(shown, &line);
    }

    /// The settings written for the running system, and with `kept` for
    /// the next start as well; false, said, where they could not be.
    fn save(app: *App, kept: bool) bool {
        var result = app.rb.SaveBoardSettings(null);
        if (result == rtg.errors.RTGERR_OK and kept) result = app.rb.SaveBoardSettings(rtg.RTG_SETTINGS_ENVARC);
        if (result != rtg.errors.RTGERR_OK) {
            app.say(.MSG_SAVE_FAILED, .{app.rb.RtgErrorText(result)});
            return false;
        }
        return true;
    }

    /// Every display as the window found it.
    fn restore(app: *App) void {
        app.putBack(app.initial[0..app.initial_count]);
        app.read();
        app.showPicked();
        app.draw();
    }

    /// The settings last saved put in force.
    fn lastSaved(app: *App) void {
        const result = app.rb.LoadBoardSettings(rtg.RTG_SETTINGS_ENVARC);
        if (result == rtg.errors.RTGERR_OK or result == rtg.errors.RTGERR_BAD_ARG) {
            app.say(.MSG_LAST_SAVED, .{});
        } else {
            app.say(.MSG_NOTHING_SAVED, .{app.rb.RtgErrorText(result)});
        }
        app.read();
        app.showPicked();
        app.draw();
    }

    /// The boards changed: read again, at once or at the end of a drag.
    fn changed(app: *App) void {
        if (app.drag != null) {
            app.stale = true;
            return;
        }
        app.read();
        app.showPicked();
        app.draw();
    }

    // --- the numbers on the displays ------------------------------------------------

    /// Each display's number shown on it, in its middle, for a few
    /// seconds.
    fn identify(app: *App) void {
        app.unidentify();
        const size = picture.badge_size;
        const bytes = size * size * 4;
        const pixels = app.sys.AllocVec(bytes, exec.MEMF_ANY) orelse return;
        defer app.sys.FreeVec(pixels);
        const surface = rtg.Surface{
            .pixels = @ptrCast(pixels),
            .width = size,
            .height = size,
            .pitch = size * 4,
            .size_bytes = bytes,
            .format = .bgra32,
        };
        const font = app.badgeFont();
        defer if (font) |opened| app.gb.CloseFont(opened);
        const rim = app.pens.picked;
        for (app.shown[0..app.count], 0..) |*shown, index| {
            const memory: [*]u8 = @ptrCast(pixels);
            @memset(memory[0..bytes], 0);
            if (!picture.badge(app.gb, &surface, font, shown.number, rim)) break;
            if (app.rb.SetBoardOverlay(shown.board, &surface, 0, 0) != rtg.errors.RTGERR_OK) continue;
            const left = @divTrunc(shown.box.width - @as(i32, @intCast(size)), 2);
            const top = @divTrunc(shown.box.height - @as(i32, @intCast(size)), 2);
            app.rb.MoveBoardOverlay(shown.board, @max(left, 0), @max(top, 0));
            app.badged[index] = shown.board;
        }
        app.identify_left = identify_seconds;
        app.startTimer();
    }

    /// The numbers taken off the displays again.
    fn unidentify(app: *App) void {
        for (&app.badged) |*slot| {
            const board = slot.* orelse continue;
            slot.* = null;
            if (app.alive(board)) _ = app.rb.SetBoardOverlay(board, null, 0, 0);
        }
        app.identify_left = 0;
    }

    /// The screen's font, large and bold, for the badges; null without
    /// diskfont.library or the font.
    fn badgeFont(app: *App) ?*graphics.TextFont {
        const fonts = app.dfb orelse return null;
        const info = app.draw_info orelse return null;
        const font = info.font orelse return null;
        const name = font.node.name orelse return null;
        return fonts.OpenDiskFont(&.{ .name = name, .y_size = badge_rows, .style = graphics.FSF_BOLD });
    }

    // --- the window that asks for a mode to be kept --------------------------------

    /// The window that asks for the new mode to be kept, over the main
    /// one, which takes no input meanwhile.
    noinline fn openKeep(app: *App) void {
        app.closeKeep();
        const ib = app.ib;
        const words = app.words;
        app.keepSeconds();
        const question = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Text, @intFromPtr(words.get(.MSG_KEEP_QUESTION))),
            .{},
        });
        app.keep_line = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
            pair(tx.TEXT_Text, @intFromPtr(&app.keep_text)),
            pair(tx.TEXT_CopyText, 1),
            .{},
        });
        const keep_button = button(ib, words.get(.MSG_KEEP), ID_KEEP);
        const back_button = button(ib, words.get(.MSG_GO_BACK), ID_GO_BACK);
        const buttons: ?*Object = if (keep_button != null and back_button != null) ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
            pair(lg.LAYOUTA_Spacing, 8),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(keep_button)),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(back_button)),
            .{},
        }) else null;
        const layout: ?*Object = if (question != null and app.keep_line != null and buttons != null) ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
            pair(lg.LAYOUTA_Margin, 10),
            pair(lg.LAYOUTA_Spacing, 8),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(question)),
            pair(lg.CHILDA_WeightHeight, 0),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(app.keep_line)),
            pair(lg.CHILDA_WeightHeight, 0),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(buttons)),
            pair(lg.CHILDA_WeightHeight, 0),
            .{},
        }) else null;
        const made = layout orelse {
            ib.DisposeObject(question);
            ib.DisposeObject(app.keep_line);
            if (buttons != null) {
                ib.DisposeObject(buttons);
            } else {
                ib.DisposeObject(keep_button);
                ib.DisposeObject(back_button);
            }
            app.keep_line = null;
            return;
        };
        var left: usize = 0;
        var top: usize = 0;
        if (app.window) |window| ib.GetWindowAttrs(window, &[_]TagItem{
            pair(wn.WA_Left, @intFromPtr(&left)),
            pair(wn.WA_Top, @intFromPtr(&top)),
            .{},
        });
        app.keep_object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
            pair(wn.WA_Title, @intFromPtr(words.get(.MSG_KEEP_TITLE))),
            pair(wn.WA_ScreenTitle, @intFromPtr(SCREEN_TITLE)),
            pair(wn.WA_Left, left + 40),
            pair(wn.WA_Top, top + 40),
            pair(wn.WA_CloseGadget, 1),
            pair(wn.WA_DragBar, 1),
            pair(wn.WA_DepthGadget, 1),
            pair(wn.WA_Activate, 1),
            pair(wc.WINDOWA_Layout, @intFromPtr(made)),
            .{},
        }) orelse {
            ib.DisposeObject(made);
            app.keep_line = null;
            return;
        };
        var open = wc.WmOpen{};
        if (ib.SendMessage(app.keep_object.?, @ptrCast(&open)) == 0) {
            ib.DisposeObject(app.keep_object);
            app.keep_object = null;
            app.keep_line = null;
            return;
        }
        var at: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_Window, app.keep_object.?, &at);
        app.keep_window = @ptrFromInt(at);
        // The main window waits: its gadgets, menus and close gadget take
        // no input until the question is answered.
        if (app.window) |window| {
            ib.SetWindowPointerA(window, &[_]TagItem{ pair(wn.WA_BusyPointer, 1), .{} });
            ib.InitRequester(&app.blocker);
            app.blocker.width = 1;
            app.blocker.height = 1;
            app.blocker.flags = intuition.requesters.NOREQBACKFILL;
            app.blocked = ib.Request(&app.blocker, window);
        }
    }

    /// The seconds left said in the window's line.
    fn keepSeconds(app: *App) void {
        const trial = app.trial orelse return;
        var text: [line_size]u8 = undefined;
        _ = app.words.format(&text, .MSG_KEEP_SECONDS, .{@as(u64, trial.seconds_left)});
        if (sameText(&text, &app.keep_text)) return;
        copyText(&app.keep_text, textOf(&text));
        if (app.keep_window != null) {
            _ = app.ib.SetGadgetAttrsTagList(app.keep_line orelse return, app.keep_window, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&app.keep_text)), .{} });
        }
    }

    fn closeKeep(app: *App) void {
        const object = app.keep_object orelse return;
        app.ib.DisposeObject(object);
        app.keep_object = null;
        app.keep_window = null;
        app.keep_line = null;
        const window = app.window orelse return;
        if (app.blocked) app.ib.EndRequest(&app.blocker, window);
        app.blocked = false;
        app.ib.SetWindowPointerA(window, &[_]TagItem{ pair(wn.WA_BusyPointer, 0), .{} });
    }

    // --- the timer --------------------------------------------------------------------

    fn timerMask(app: *const App) u32 {
        const port = app.timer_port orelse return 0;
        return port.sigMask();
    }

    fn notifyMask(app: *const App) u32 {
        if (app.notify == null) return 0;
        return @as(u32, 1) << @intCast(app.notify_bit);
    }

    /// A second timed, while something counts down.
    fn startTimer(app: *App) void {
        if (!app.timer_open or app.timer_out) return;
        app.timer_req.node.command = timer.TR_ADDREQUEST;
        app.timer_req.time = timer.TimeVal.fromMicros(1_000_000);
        app.sys.SendIO(&app.timer_req.node);
        app.timer_out = true;
    }

    /// A second gone: the numbers taken off when their time is up, the
    /// new mode given up when its time is.
    fn ticked(app: *App) void {
        if (!app.timer_out or app.sys.CheckIO(&app.timer_req.node) == null) return;
        _ = app.sys.WaitIO(&app.timer_req.node);
        app.timer_out = false;
        if (app.identify_left > 0) {
            app.identify_left -= 1;
            if (app.identify_left == 0) app.unidentify();
        }
        if (app.trial) |*trial| {
            trial.seconds_left -|= 1;
            if (trial.seconds_left == 0) {
                app.goBack();
            } else {
                app.keepSeconds();
            }
        }
        if (app.identify_left > 0 or app.trial != null) app.startTimer();
    }

    fn stopTimer(app: *App) void {
        if (app.timer_out) {
            _ = app.sys.AbortIO(&app.timer_req.node);
            _ = app.sys.WaitIO(&app.timer_req.node);
            app.timer_out = false;
        }
        if (app.timer_open) app.sys.CloseDevice(&app.timer_req.node);
        app.timer_open = false;
        if (app.timer_port) |port| app.sys.DeleteMsgPort(port);
        app.timer_port = null;
    }

    // --- the menus --------------------------------------------------------------------

    fn makeMenus(app: *App) void {
        const screen = app.screen orelse return;
        const window = app.window orelse return;
        var table: [menu_table.len + 1]mn.NewMenu = undefined;
        for (menu_table, 0..) |entry, at| {
            table[at] = entry.menu;
            if (entry.text) |id| table[at].label = app.words.get(id);
        }
        table[menu_table.len] = .{};
        const made = app.ib.CreateMenusA(&table, null) orelse return;
        if (!app.ib.LayoutMenusA(made, screen, null) or !app.ib.SetMenuStrip(window, made)) {
            app.ib.FreeMenus(made);
            return;
        }
        app.menu = made;
    }

    fn dropMenus(app: *App) void {
        const made = app.menu orelse return;
        if (app.window) |window| app.ib.ClearMenuStrip(window);
        app.ib.FreeMenus(made);
        app.menu = null;
    }

    /// The items picked, one after another; false for Quit.
    fn chosen(app: *App, first: u32) bool {
        var number = first;
        while (number != mn.MENUNULL) {
            const item = app.ib.ItemAddress(app.menu, number) orelse break;
            switch (mn.MENUNUM(number)) {
                MENU_PROJECT => switch (mn.ITEMNUM(number)) {
                    ITEM_ABOUT => app.about(),
                    ITEM_QUIT => return false,
                    else => {},
                },
                MENU_EDIT => switch (mn.ITEMNUM(number)) {
                    ITEM_LAST_SAVED => app.lastSaved(),
                    ITEM_RESTORE => {
                        app.restore();
                        app.say(.MSG_RESTORED, .{});
                    },
                    else => {},
                },
                else => {},
            }
            number = item.next_select;
        }
        return true;
    }

    fn about(app: *App) void {
        const easy = intuition.EasyStruct{
            .title = app.words.get(.MSG_ABOUT_TITLE),
            .text_format = app.words.get(.MSG_ABOUT),
            .gadget_format = app.words.get(.MSG_OK),
        };
        comptime exec.checkFormat(strings.builtin(.MSG_ABOUT), @TypeOf(.{@as([*:0]const u8, ABOUT_VERSION)}));
        const stream = exec.fmtStream(.{@as([*:0]const u8, ABOUT_VERSION)});
        _ = app.ib.EasyRequestArgs(app.window, &easy, null, &stream);
    }

    // --- the window -------------------------------------------------------------------

    /// What the main window had to say. False to end, `use` and `kept`
    /// saying how.
    fn windowMessages(app: *App) Outcome {
        var code: u32 = 0;
        var input = wc.WmHandleInput{ .code = &code };
        while (true) {
            const word = app.ib.SendMessage(app.object.?, @ptrCast(&input));
            if (word == wc.WMHI_LASTMSG) return .going_on;
            var gadget: usize = wc.WINDOW_NOGADGET;
            _ = app.ib.GetAttr(wc.WINDOWA_GadgetID, app.object.?, &gadget);
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return .cancelled,
                wc.WMHI_GADGETDOWN => if (word & wc.WMHI_GADGETMASK == ID_CANVAS) app.press(),
                wc.WMHI_IDCMPUPDATE => if (gadget == ID_CANVAS) app.dragged(),
                wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                    ID_CANVAS => app.release(),
                    ID_IDENTIFY => app.identify(),
                    ID_MODE => app.pickMode(code),
                    ID_MAIN => app.makeMain(),
                    ID_MIRROR => app.setMirror(code),
                    ID_BRIGHTNESS => app.setBrightness(code),
                    ID_RANGE => app.setRange(code),
                    ID_SAVE => if (app.save(true)) return .done,
                    ID_USE => if (app.save(false)) return .done,
                    ID_CANCEL => return .cancelled,
                    else => {},
                },
                wc.WMHI_MENUPICK => if (!app.chosen(@intCast(word & wc.WMHI_MENUMASK))) return .cancelled,
                wc.WMHI_NEWSIZE => {
                    app.fitCanvas();
                    app.draw();
                },
                wc.WMHI_NEWPREFS => {
                    app.takeLook();
                    app.draw();
                },
                else => {},
            }
        }
    }

    /// What the window that asks for a mode to be kept had to say.
    fn keepMessages(app: *App) void {
        const object = app.keep_object orelse return;
        var code: u32 = 0;
        var input = wc.WmHandleInput{ .code = &code };
        while (true) {
            const word = app.ib.SendMessage(object, @ptrCast(&input));
            if (word == wc.WMHI_LASTMSG) return;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return app.goBack(),
                wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                    ID_KEEP => return app.keep(),
                    ID_GO_BACK => return app.goBack(),
                    else => {},
                },
                else => {},
            }
        }
    }
};

/// How the main window's messages left it.
const Outcome = enum { going_on, done, cancelled };

fn button(ib: *IntuitionBase, label: [*:0]const u8, id: usize) ?*Object {
    return ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        pair(gc.GA_Text, @intFromPtr(label)),
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        .{},
    });
}

fn chooser(ib: *IntuitionBase, id: usize, labels: [*:null]const ?[*:0]const u8) ?*Object {
    return ib.NewObjectTagList(null, ch.CHOOSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        pair(ch.CHOOSER_Labels, @intFromPtr(labels)),
        pair(ch.CHOOSER_MaxPanelLines, 16),
        .{},
    });
}

/// The main window's whole layout, or null when something could not be
/// made. A function of its own: its tag lists are a kilobyte of stack,
/// given back once the window is made.
noinline fn buildLayout(app: *App) ?*Object {
    const ib = app.ib;
    const words = app.words;
    app.mirror_labels = .{ words.get(.MSG_MIRROR_NONE), words.get(.MSG_MIRROR_ACROSS), words.get(.MSG_MIRROR_DOWN), words.get(.MSG_MIRROR_BOTH) };
    app.range_labels = .{ words.get(.MSG_RANGE_AUTO), words.get(.MSG_RANGE_FULL), words.get(.MSG_RANGE_LIMITED) };

    app.canvas = ib.NewObjectTagList(null, cv.CANVAS_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_CANVAS),
        pair(gc.GA_Immediate, 1),
        pair(gc.GA_RelVerify, 1),
        pair(cv.CANVAS_Width, canvas_width),
        pair(cv.CANVAS_Height, canvas_height),
        pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
        .{},
    }) orelse return null;
    app.status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&app.status_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    app.details = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_Text, @intFromPtr(&app.details_text)),
        pair(tx.TEXT_Clipped, 1),
        .{},
    }) orelse return null;
    const empty = [_:null]?[*:0]const u8{};
    app.mode_chooser = chooser(ib, ID_MODE, &empty) orelse return null;
    app.main_box = ib.NewObjectTagList(null, cb.CHECKBOX_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_MAIN),
        pair(gc.GA_RelVerify, 1),
        .{},
    }) orelse return null;
    app.mirror_chooser = chooser(ib, ID_MIRROR, &app.mirror_labels) orelse return null;
    app.brightness_slider = ib.NewObjectTagList(null, sl.SLIDER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_BRIGHTNESS),
        pair(gc.GA_RelVerify, 1),
        pair(sl.SLIDER_Min, 0),
        pair(sl.SLIDER_Max, 100),
        pair(sl.SLIDER_LevelFormat, @intFromPtr("%ld")),
        pair(sl.SLIDER_MaxLevelLen, 3),
        .{},
    }) orelse return null;
    app.range_chooser = chooser(ib, ID_RANGE, &app.range_labels) orelse return null;
    const identify_button = button(ib, words.get(.MSG_IDENTIFY), ID_IDENTIFY) orelse return null;
    const save_button = button(ib, words.get(.MSG_SAVE), ID_SAVE) orelse return null;
    const use_button = button(ib, words.get(.MSG_USE), ID_USE) orelse return null;
    const cancel_button = button(ib, words.get(.MSG_CANCEL), ID_CANCEL) orelse return null;

    const under = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.status)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(identify_button)),
        pair(lg.CHILDA_WeightWidth, 0),
        .{},
    }) orelse return null;
    const settings = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_FrameTitle, @intFromPtr(words.get(.MSG_DISPLAY))),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 4),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.details)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.mode_chooser)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_MODE))),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.main_box)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_MAIN))),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.mirror_chooser)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_MIRROR))),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.brightness_slider)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_BRIGHTNESS))),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.range_chooser)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_RANGE))),
        pair(lg.CHILDA_WeightHeight, 0),
        .{},
    }) orelse return null;
    const actions = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(save_button)),
        pair(lg.CHILDA_WeightWidth, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(use_button)),
        pair(lg.CHILDA_WeightWidth, 0),
        pair(lg.LAYOUTA_AddSpace, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(cancel_button)),
        pair(lg.CHILDA_WeightWidth, 0),
        .{},
    }) orelse return null;
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.canvas)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(under)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(settings)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(actions)),
        pair(lg.CHILDA_WeightHeight, 0),
        .{},
    });
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    var words = Text.open(sys);
    defer words.close();

    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    var libraries: [8]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    const wanted = [_][*:0]const u8{
        intuition.INTUITIONNAME, graphics.GRAPHICSNAME, rtg.RTGNAME,       cv.CANVAS_LIBRARY,
        ch.CHOOSER_LIBRARY,      cb.CHECKBOX_LIBRARY,   sl.SLIDER_LIBRARY, tx.TEXT_LIBRARY,
    };
    for (wanted, 0..) |name, at| {
        libraries[at] = sys.OpenLibrary(name, 0) orelse {
            _ = words.printf(dl, .MSG_NOLIBRARY, .{ @as([*:0]const u8, COMMAND_NAME), name });
            return dos.RETURN_FAIL;
        };
    }
    const ib: *IntuitionBase = @ptrCast(libraries[0].?);
    // The badges are drawn in the screen's font without it.
    const diskfont_lib = sys.OpenLibrary(diskfont.DISKFONTNAME, 0);
    defer if (diskfont_lib) |lib| sys.CloseLibrary(lib);

    const memory = sys.AllocVec(@sizeOf(App), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = words.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const app: *App = @ptrCast(@alignCast(memory));
    app.* = .{
        .sys = sys,
        .dl = dl,
        .ib = ib,
        .gb = @ptrCast(libraries[1].?),
        .rb = @ptrCast(libraries[2].?),
        .dfb = if (diskfont_lib) |lib| @ptrCast(lib) else null,
        .words = &words,
    };

    const screen = ib.LockPubScreen(null) orelse {
        _ = words.printf(dl, .MSG_NOWINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer ib.UnlockPubScreen(null, screen);
    app.screen = screen;
    app.draw_info = ib.GetScreenDrawInfo(screen);
    defer ib.FreeScreenDrawInfo(screen, app.draw_info);
    app.takeLook();
    if (app.dfb) |fonts| if (app.draw_info.?.font) |font| if (font.node.name) |name| {
        app.number_font = fonts.OpenDiskFont(&.{ .name = name, .y_size = number_rows, .style = graphics.FSF_BOLD });
    };
    defer if (app.number_font) |font| app.gb.CloseFont(font);

    // Told whenever a board changes.
    app.notify_bit = sys.AllocSignal(-1);
    if (app.notify_bit >= 0) {
        app.notify = app.rb.AddRtgNotify(sys.FindTask(null).?, @as(u32, 1) << @intCast(app.notify_bit));
    }
    defer {
        app.rb.RemRtgNotify(app.notify);
        if (app.notify_bit >= 0) sys.FreeSignal(app.notify_bit);
    }

    app.timer_port = sys.CreateMsgPort();
    if (app.timer_port) |port| {
        app.timer_req.node.message.reply_port = port;
        app.timer_req.node.message.length = @sizeOf(timer.TimeRequest);
        app.timer_open = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &app.timer_req.node, 0) == 0;
    }
    defer app.stopTimer();
    defer app.unidentify();

    app.read();
    if (argv[arg_board] != 0) {
        if (app.rb.FindBoard(@ptrFromInt(argv[arg_board]))) |board| {
            if (app.indexOf(board) != null) app.picked = board;
        }
    }

    const layout = buildLayout(app) orelse {
        _ = words.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    app.object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        pair(wn.WA_Title, @intFromPtr(words.get(.MSG_WINDOW_TITLE))),
        pair(wn.WA_ScreenTitle, @intFromPtr(SCREEN_TITLE)),
        pair(wn.WA_PubScreen, @intFromPtr(screen)),
        pair(wn.WA_CloseGadget, 1),
        pair(wn.WA_DragBar, 1),
        pair(wn.WA_DepthGadget, 1),
        pair(wn.WA_SizeGadget, 1),
        pair(wn.WA_Activate, 1),
        pair(wn.WA_IDCMP, wn.IDCMP_IDCMPUPDATE | wn.IDCMP_NEWSIZE | wn.IDCMP_NEWPREFS),
        pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = words.printf(dl, .MSG_NOWINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer {
        app.closeKeep();
        app.dropMenus();
        ib.DisposeObject(app.object);
    }
    var open = wc.WmOpen{};
    if (ib.SendMessage(app.object.?, @ptrCast(&open)) == 0) {
        _ = words.printf(dl, .MSG_NOWINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    }
    var at: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, app.object.?, &at);
    app.window = @ptrFromInt(at);
    app.makeMenus();

    app.fitCanvas();
    app.showPicked();
    app.say(.MSG_HINT, .{});
    app.draw();

    while (true) {
        var mask: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_SigMask, app.object.?, &mask);
        var keep_mask: usize = 0;
        if (app.keep_object) |object| _ = ib.GetAttr(wc.WINDOWA_SigMask, object, &keep_mask);
        const got = sys.Wait(@as(u32, @intCast(mask | keep_mask)) | app.notifyMask() | app.timerMask() | exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) {
            app.trial = null;
            app.restore();
            return dos.RETURN_OK;
        }
        if (got & app.notifyMask() != 0) app.changed();
        if (got & app.timerMask() != 0) app.ticked();
        app.keepMessages();
        switch (app.windowMessages()) {
            .going_on => {},
            .done => return dos.RETURN_OK,
            .cancelled => {
                app.trial = null;
                app.restore();
                return dos.RETURN_OK;
            },
        }
    }
}
