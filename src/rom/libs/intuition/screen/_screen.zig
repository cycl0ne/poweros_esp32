// SPDX-License-Identifier: MPL-2.0
//! Screens: what the screen calls share - the structure behind the SDK's
//! opaque `Screen`, its title bar and its ground.
//!
//! A screen is a RastPort on a display, a LayerInfo over that RastPort for
//! the windows, and a title bar. The bar is a layer of its own - a smart
//! one at the back - so a window laid over it later clips it like any
//! other layer, and gets its pixels back when it moves away without the
//! bar having to be drawn again.
//!
//! Behind the bar is the **ground**: a simple-refresh layer the size of
//! the screen. It is what makes a part of the screen that a window leaves
//! show the background again: that part becomes the ground's damage, and a
//! layer's damage is backfilled - here in the background pen. The ground
//! keeps nothing and draws nothing else, so its damage is dropped after
//! every repair. On a composed screen it has no buffer of its own
//! (`LATAG_NoBuffer`): it is painted by its backfill wherever it is seen,
//! and costs no memory.
//!
//! **Buffers.** A screen draws in a buffer of its display's memory, the
//! display's size. The first screen of a display takes the buffer the
//! display was brought up showing - its *home* - and every further one is
//! given a buffer of its own. The base's list of screens is in depth order,
//! front first, and a display shows the buffer of its frontmost screen:
//! bringing a screen forward is showing its buffer, which the driver does
//! at a frame's start, so nothing is copied and nothing tears. When a
//! display's last screen closes, its home is shown again, black.
//!
//! **Displays.** Each board a screen is on is a display (`Display`), on
//! the base's list from the first screen opened or moved there to the last
//! that leaves: its board, its home, and whether it shows bands. A screen
//! knows its display; the list of screens holds every display's, and a
//! display's own are the ones on it in the list's order - so each display
//! has a front screen and bands of its own, and changes on one leave the
//! others as they are. For the pointer they stand side by side on a desk
//! (`_desk.zig`), laid again whenever one shows another front screen.
//!
//! **Position.** A screen's top edge may be further down its display than
//! line 0: pulled down by its bar, or moved by MoveScreen. The display then
//! shows it from that line, and above it the screen behind - from that
//! one's own top - and so on up, in bands (rtg's ShowBoard). What no
//! screen reaches is empty, in the background pen of the screen below it:
//! a band that repeats one row the screen keeps for that. Nothing is drawn
//! again or copied for a move: each screen keeps its buffer, only the
//! bands change. An
//! exclusive screen shows alone, at its top, and never behind another.
//!
//! The list of screens and every public screen's lock count are guarded by
//! one semaphore in the base, which nests, so LockPubScreen can open the
//! default screen while it holds it.

const sdk = @import("sdk");
const exec = sdk.exec;
const rtg = sdk.rtg;
const utility = sdk.utility;
const graphics = sdk.graphics;
const layers = sdk.layers;
const intuition = sdk.intuition;
const sc = intuition.screens;
const ic = intuition.imageclass;
const TagItem = utility.TagItem;
const Pen = graphics.Pen;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const Window = @import("../window/_window.zig").Window;
const menus = @import("../input/menus.zig");

/// What a screen is, behind the opaque `sdk.intuition.Screen`.
pub const Screen = extern struct {
    /// On the base's list of screens.
    node: exec.MinNode = .{},
    /// Over the whole screen, under no layer.
    rp: *graphics.RastPort,
    /// The buffer it draws in, as a surface.
    surface: usize,
    /// Its display, and the buffer it draws in. `own_bitmap` when the
    /// buffer was allocated for it, rather than being the display's home
    /// it took over.
    display: *Display,
    bitmap: *rtg.RtgBitMap,
    own_bitmap: bool = false,
    /// What it shows while it is in front: `bitmap`, or a buffer of its
    /// own that `ChangeScreenBuffer` made the one shown.
    shown: *rtg.RtgBitMap,
    /// Whether its bar is in front of its backdrop windows (`ShowTitle`).
    show_title: bool = true,
    /// The depth gadget at the bar's right end, how wide it is, and whether
    /// it is drawn pressed. None without a bar.
    depth_image: ?*intuition.Object = null,
    depth_width: i32 = 0,
    depth_pressed: bool = false,
    /// `SA_Type`: `CUSTOMSCREEN` or `PUBLICSCREEN`.
    screen_type: u32 = sc.CUSTOMSCREEN,
    /// Its windows' layers, and the bar's.
    layer_info: *layers.LayerInfo,
    /// The title bar, or null without one.
    bar: ?*layers.Layer = null,
    /// The whole screen at the very back: what a window leaves is its
    /// damage, backfilled in the background pen by `ground_fill`. Composed,
    /// it has no buffer and is painted by it wherever it is seen.
    ground: ?*layers.Layer = null,
    ground_fill: utility.Hook = .{},
    /// What paints the ground: `ground_fill`, or the caller's `SA_BackFill`.
    ground_hook: usize = 0,
    base: *IntuitionBase,
    font: *graphics.TextFont,
    /// Whether the font is the screen's own to close.
    own_font: bool = false,
    /// What the bar says now: the active window's screen title while one
    /// of this screen's windows is active, and `default_title` otherwise.
    title: ?[*:0]const u8 = null,
    /// What the bar says with none of its windows active: `SA_Title`.
    default_title: ?[*:0]const u8 = null,
    /// What of the active window's menus the bar shows (`WA_MenuBar`) -
    /// a fingerprint of their titles - or 0 while it shows the title.
    bar_titles: usize = 0,
    width: i32,
    height: i32,
    depth: u32,
    /// The bar and its trim line; 0 without a bar.
    bar_height: i32 = 0,
    pens: [sc.NUMDRIPENS]Pen,
    /// Its pens are its own (`SA_Pens` and the like, or `SetScreenPens`
    /// for it), not the system's.
    own_pens: bool = false,
    draw_info: sc.DrawInfo,
    /// What the gadgets of its windows that are not the active one are
    /// handed (`_gadget.drawInfoOf`): `draw_info` with `DRIF_INACTIVE`, its
    /// pens `inactive_pens` - the screen's, the fill in its grey. Made again
    /// by `syncInactive` whenever the two change.
    inactive_pens: [sc.NUMDRIPENS]Pen = undefined,
    inactive_draw_info: sc.DrawInfo = undefined,
    /// Nonzero for a public screen: its name is in `pub_name`, and
    /// `pub_node` is on the base's list of public screens.
    public: bool = false,
    pub_name: [sc.MAXPUBSCREENNAME + 1]u8 = @splat(0),
    /// Its entry on that list: whether it is private, and how many locks
    /// and visitor windows are outstanding - it cannot close until none.
    pub_node: sc.PubScreenNode,
    /// Its windows, oldest first. It cannot close while it has any.
    windows: exec.MinList = .{},
    /// The window that takes in this screen's hidden windows
    /// (`HideControl`) - the dock's own window, where there is a dock.
    /// While there is one, every other window of the screen that may have
    /// it carries a hide gadget, and the host closing brings every hidden
    /// window back. Null when nobody takes them: the gadget is then not
    /// there, since nothing would answer it.
    hide_host: ?*Window = null,
    /// How far down its display its top edge is.
    top: i32 = 0,
    /// The width of the display `top` is counted on: the display's when
    /// the top was set. Where the display is now another width - put in
    /// another mode under it, or another display - `top` is moved by the
    /// ratio of the two (`_follow.zig`). 0 until it is on a display in a
    /// mode.
    laid_width: u32 = 0,
    /// Whether its bar drags it and MoveScreen moves it (`SA_Draggable`).
    draggable: bool = true,
    /// Whether it never shares its display (`SA_Exclusive`).
    exclusive: bool = false,
    /// Whether it is intuition's own, on a monitor that had no other
    /// screen (`_plain.zig`): always behind every other screen of its
    /// display, and never closed or moved by a program.
    plain: bool = false,
    /// A row of its background pen, as wide as its display, and a
    /// RastPort over it: what shows above it, pulled down, where no
    /// screen is behind it (`blankOf`). Made the first time it is needed.
    blank: ?*rtg.RtgBitMap = null,
    blank_rp: ?*graphics.RastPort = null,
};

/// A display: a board screens are shown on, and what is the display's
/// rather than any one screen's. On the base's list while a screen is on
/// it, under the screens' lock.
pub const Display = extern struct {
    /// On the base's list of displays.
    node: exec.MinNode = .{},
    board: *rtg.RtgBoard,
    /// The buffer the display was brought up showing, which its first
    /// screen draws in: what it shows, black, once no screen is up.
    home: *rtg.RtgBitMap,
    /// Whether it shows its screens in bands - one pulled down - so
    /// showing the front one alone again is a change.
    banded: bool = false,
    /// The mode its board's settings line named when last looked at: a
    /// line that names another puts the display in that mode
    /// (`_mode.follow`).
    line: @import("_mode.zig").LineMode = .{},
};

/// The default pens: a grey ground, black text and edges, white shine and
/// a blue fill - the look the default screen has always had - and the dim
/// text mixed from the text and the ground. As given: a screen draws in
/// `drawnPens` of them.
pub const default_pens = blk: {
    var pens: [sc.NUMDRIPENS]Pen = undefined;
    const grey = graphics.penRGB(0xAA, 0xAA, 0xAA);
    const black = graphics.penRGB(0x00, 0x00, 0x00);
    const white = graphics.penRGB(0xFF, 0xFF, 0xFF);
    const blue = graphics.penRGB(0x66, 0x88, 0xBB);
    pens[sc.DETAILPEN] = grey;
    pens[sc.BLOCKPEN] = black;
    pens[sc.TEXTPEN] = black;
    pens[sc.SHINEPEN] = white;
    pens[sc.SHADOWPEN] = black;
    pens[sc.FILLPEN] = blue;
    pens[sc.FILLTEXTPEN] = black;
    pens[sc.BACKGROUNDPEN] = grey;
    pens[sc.HIGHLIGHTTEXTPEN] = white;
    pens[sc.BARDETAILPEN] = black;
    pens[sc.BARBLOCKPEN] = white;
    pens[sc.BARTRIMPEN] = black;
    pens[sc.DIMTEXTPEN] = 0;
    break :blk pens;
};

/// A set of pens as given made the set a screen draws in: a `DIMTEXTPEN`
/// of 0 mixed from its text and its background.
pub fn drawnPens(given: [sc.NUMDRIPENS]Pen) [sc.NUMDRIPENS]Pen {
    var pens = given;
    if (pens[sc.DIMTEXTPEN] == 0) pens[sc.DIMTEXTPEN] = sc.dimText(pens[sc.TEXTPEN], pens[sc.BACKGROUNDPEN]);
    return pens;
}

/// The screen's DrawInfo for the windows that are not the active one
/// (`inactive_draw_info`) made again from its pens and its DrawInfo: once
/// they are complete, and after either changes. A style put in the
/// DrawInfo goes into this one at the same time, under the look's lock
/// (`SetStyle`), since a lookup through either reads it.
pub fn syncInactive(s: *Screen) void {
    s.inactive_pens = s.pens;
    s.inactive_pens[sc.FILLPEN] = @import("../style/_style.zig").greyOf(s.pens[sc.FILLPEN]);
    s.inactive_draw_info = s.draw_info;
    s.inactive_draw_info.pens = &s.inactive_pens;
    s.inactive_draw_info.flags |= sc.DRIF_INACTIVE;
}

/// Left of the title text, and above and below it inside the bar.
pub const bar_left = 5;
pub const bar_border = 1;

pub fn nameLen(s: [*:0]const u8) usize {
    var n: usize = 0;
    while (s[n] != 0) n += 1;
    return n;
}

/// The height of the ROM's font intuition starts with, for a screen given
/// none and for `IntuiTextLength` without a font: 16, the size that reads
/// at full height on a panel whose pixels are square.
pub const default_font_height = 16;

pub fn lock(ib: *IntuitionBase) void {
    ib.sys_base.ObtainSemaphore(&ib.screen_lock);
}

pub fn unlock(ib: *IntuitionBase) void {
    ib.sys_base.ReleaseSemaphore(&ib.screen_lock);
}

/// The public screens held (`IntuitionBase.pub_lock`): after the screen
/// list when both are, and nothing waited for meanwhile that takes it.
pub fn pubLock(ib: *IntuitionBase) void {
    ib.sys_base.ObtainSemaphore(&ib.pub_lock);
}

pub fn pubUnlock(ib: *IntuitionBase) void {
    ib.sys_base.ReleaseSemaphore(&ib.pub_lock);
}

/// The public screen of that name, private or not, with the public
/// screens or the screen list held.
/// Names are told apart without regard to case.
pub fn findPublic(ib: *IntuitionBase, name: [*:0]const u8) ?*Screen {
    var node = ib.pub_screens.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const psn: *sc.PubScreenNode = @ptrCast(@alignCast(n));
        if (ib.utility_base.Stricmp(psn.node.name.?, name) == 0) return @ptrCast(@alignCast(psn.screen));
    }
    return null;
}

/// The same, only when it is open to visitors.
pub fn findVisitable(ib: *IntuitionBase, name: [*:0]const u8) ?*Screen {
    const s = findPublic(ib, name) orelse return null;
    return if (s.pub_node.flags & sc.PSNF_PRIVATE != 0) null else s;
}

/// One visitor more, with the public screens held.
pub fn visit(s: *Screen) void {
    s.pub_node.visitor_count += 1;
}

/// One visitor fewer, with the public screens held. The last to go tells the owner,
/// if it asked to be told, so it can try to close the screen again.
pub fn leave(ib: *IntuitionBase, s: *Screen) void {
    const psn = &s.pub_node;
    if (psn.visitor_count == 0) return;
    psn.visitor_count -= 1;
    if (psn.visitor_count != 0) return;
    const task = psn.sig_task orelse return;
    ib.sys_base.Signal(task, @as(u32, 1) << @as(u5, @truncate(psn.sig_bit)));
}

/// The screen in front of every other, or null while none is open: the
/// first of the list, which every screen brought to the front becomes.
pub fn frontmost(ib: *IntuitionBase) ?*Screen {
    const first = ib.screen_list.head orelse return null;
    if (first.succ == null) return null;
    return @ptrCast(@alignCast(first));
}

/// The frontmost screen of a display, or null when it has none.
pub fn frontOn(ib: *IntuitionBase, display: *const Display) ?*Screen {
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display == display) return s;
    }
    return null;
}

/// The display of a board, or null while no screen is on it. With the
/// screens' lock held.
pub fn displayOf(ib: *IntuitionBase, board: *const rtg.RtgBoard) ?*Display {
    var node = ib.displays.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const display: *Display = @ptrCast(@alignCast(n));
        if (display.board == board) return display;
    }
    return null;
}

/// A display for `board`, `home` the buffer it shows, put on the base's
/// list: the system's, so it outlives the task whose screen made it. Null
/// without memory for it. With the screens' lock held.
pub fn addDisplay(ib: *IntuitionBase, board: *rtg.RtgBoard, home: *rtg.RtgBitMap) ?*Display {
    const memory = ib.sys_base.AllocMem(@sizeOf(Display), exec.MEMF_SYSTEM | exec.MEMF_CLEAR) orelse return null;
    const display: *Display = @ptrCast(@alignCast(memory));
    display.* = .{ .board = board, .home = home, .line = @import("_mode.zig").lineOf(ib, board) };
    ib.sys_base.AddTail(@ptrCast(&ib.displays), @ptrCast(&display.node));
    // The first display on the machine's display: the board the screens
    // follow from (`_follow.zig`). From then on `follow` keeps it.
    if (ib.first_board == null) {
        if (ib.rtg_base) |rb| {
            if (rb.NextBoard(null) == board) ib.first_board = board;
        }
    }
    return display;
}

/// A display given back, once no screen is on it: one that still has a
/// screen stays. With the screens' lock held.
pub fn dropDisplay(ib: *IntuitionBase, display: *Display) void {
    if (frontOn(ib, display) != null) return;
    const board = display.board;
    ib.sys_base.Remove(@ptrCast(&display.node));
    ib.sys_base.FreeMem(display, @sizeOf(Display));
    // Off the desk; the pointer that was on it goes to one that is.
    @import("_desk.zig").changed(ib);
    if (ib.pointer.board == board) @import("../input/pointer.zig").update(ib);
}

/// Whether a screen draws in this buffer.
pub fn inUse(ib: *IntuitionBase, bitmap: *rtg.RtgBitMap) bool {
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.bitmap == bitmap) return true;
    }
    return false;
}

/// The bands a display shows, from the top down: each screen from its top
/// edge to the top of the one in front of it, front first; an exclusive
/// screen only in front, and then alone; above them all the topmost
/// one's blank row, repeated - or the home buffer, with no screen or no
/// memory for the row. Answers how many there are.
fn bandsOf(ib: *IntuitionBase, display: *const Display, into: *[rtg.RTG_MAX_BANDS]rtg.RtgBand) u32 {
    var reversed: [rtg.RTG_MAX_BANDS]rtg.RtgBand = undefined;
    var count: u32 = 0;
    // The line every screen further back is covered from.
    var covered: i32 = @intCast(display.board.info.height);
    var first = true;
    // The screen at the top of what is shown so far.
    var topmost: ?*Screen = null;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display != display) continue;
        const in_front = first;
        first = false;
        if (s.exclusive and !in_front) continue;
        const top: i32 = if (s.exclusive) 0 else s.top;
        if (top >= covered) continue;
        if (count == reversed.len - 1) break;
        reversed[count] = .{ .bitmap = s.shown, .line = @intCast(top), .origin = @intCast(top) };
        count += 1;
        covered = top;
        topmost = s;
        if (covered == 0 or s.exclusive) break;
    }
    if (covered > 0) {
        const blank = if (topmost) |s| blankOf(ib, s) else null;
        reversed[count] = if (blank) |row|
            .{ .bitmap = row, .flags = rtg.RTGBANDF_REPEAT }
        else
            .{ .bitmap = display.home, .line = 0, .origin = 0 };
        count += 1;
    }
    for (0..count) |i| into[i] = reversed[count - 1 - i];
    return count;
}

/// The screen's blank row, filled with its background pen - each time,
/// since its pens may have changed. Null without memory for it.
fn blankOf(ib: *IntuitionBase, s: *Screen) ?*rtg.RtgBitMap {
    const rb = ib.rtg_base orelse return null;
    if (s.blank == null) {
        const home = s.display.home;
        const row = rb.AllocBitMap(s.display.board, home.width, 1, @intFromEnum(home.format), rtg.bitmaps.RTGBMF_DISPLAYABLE) orelse return null;
        const on = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(row) }, .{} };
        s.blank_rp = ib.graphics_base.CreateRastPortTagList(&on) orelse {
            rb.FreeBitMap(row);
            return null;
        };
        s.blank = row;
    }
    setPen(ib, s.blank_rp.?, s.pens[sc.BACKGROUNDPEN]);
    ib.graphics_base.RectFill(s.blank_rp.?, &.{ .max_x = @intCast(s.display.home.width), .max_y = 1 });
    return s.blank;
}

/// The screen's blank row given back, once nothing shows it.
pub fn dropBlank(ib: *IntuitionBase, s: *Screen) void {
    if (s.blank_rp) |rp| ib.graphics_base.FreeRastPort(rp);
    if (s.blank) |row| if (ib.rtg_base) |rb| rb.FreeBitMap(row);
    s.blank_rp = null;
    s.blank = null;
}

/// The display shows its screens: the frontmost, and above it, where it
/// is pulled down, the ones behind - or its home when it has none.
/// Showing waits for the frame it starts on, so this is called with the
/// list held but never with a spinlock held. A board that shows one buffer only
/// shows the frontmost screen.
///
/// A show the board refuses changes nothing on it, so the display's
/// `banded` - set while it may be in bands - is written only by a show of
/// this function that answered RTGERR_OK: a display left in its bands is
/// asked again the next time this is called. The alert's and the beep's
/// own shows leave it as it is, which costs one show here and never
/// leaves bands standing.
pub fn showFront(ib: *IntuitionBase, display: *Display) void {
    // What a display shows in front is what the pointer reaches there.
    @import("_desk.zig").changed(ib);
    const rb = ib.rtg_base orelse return;
    const board = display.board;
    // An alert up keeps its display; it shows the front screen when it
    // comes down. The others go on.
    if (ib.alert.active and (ib.alert.board == null or ib.alert.board == board)) return;
    var bands: [rtg.RTG_MAX_BANDS]rtg.RtgBand = undefined;
    const count = bandsOf(ib, display, &bands);
    // A board in no mode has no lines to lay a screen on, and shows
    // nothing until it is put in one - which shows the display again.
    if (count == 0) return;
    if (count == 1) {
        if (board.showing == bands[0].bitmap and !display.banded) return;
        if (rb.ShowBitMap(board, bands[0].bitmap) == rtg.errors.RTGERR_OK) display.banded = false;
        return;
    }
    if (rb.ShowBoard(board, 0, &bands, count) == rtg.errors.RTGERR_OK) {
        display.banded = true;
        return;
    }
    // No bands on this board, or none this time: the front screen alone -
    // also where it is the last of bands that are still up.
    const front = bands[count - 1].bitmap;
    if (board.showing == front and !display.banded) return;
    if (rb.ShowBitMap(board, front) == rtg.errors.RTGERR_OK) display.banded = false;
}

/// The screen display line `y` shows, as `bandsOf` lays them: null for the
/// home buffer.
pub fn screenAtLine(ib: *IntuitionBase, display: *const Display, y: i32) ?*Screen {
    var first = true;
    var node = ib.screen_list.head;
    while (node) |n| : (node = n.succ) {
        if (n.succ == null) break;
        const s: *Screen = @ptrCast(@alignCast(n));
        if (s.display != display) continue;
        const in_front = first;
        first = false;
        if (s.exclusive) {
            if (in_front) return s;
            continue;
        }
        if (y >= s.top) return s;
    }
    return null;
}

/// The ratio a screen is shown at on its board's display. rtg.library
/// scales a band's buffer of another width than the mode to the mode's
/// width, both ways the same - a screen left in a mode its board was
/// moved out of, or moved to a board in another - so a place on the
/// display lies as much further across and down the screen as the
/// buffer is wider than the display.
pub const Shown = struct {
    /// The display's width and the buffer's: one to one on a board in no
    /// mode.
    glass: i64,
    buffer: i64,

    /// The screen's column or row under the middle of display column or
    /// line `at`, counted from the screen's edge: the one the library
    /// shows there where it mixes no pixels, and the one it gives the
    /// most of where it mixes two - so the pointer reaches the screen's
    /// first and last column at any ratio but a whole one smaller.
    pub fn toScreen(shown: Shown, at: i32) i32 {
        return @intCast(@divFloor((@as(i64, at) * 2 + 1) * shown.buffer, shown.glass * 2));
    }

    /// How many display columns or lines `length` of the screen's take:
    /// rounded up, so the last shows something of the screen.
    pub fn toGlass(shown: Shown, length: i32) i32 {
        return @intCast(@divFloor(@as(i64, length) * shown.glass + shown.buffer - 1, shown.buffer));
    }
};

/// The ratio screen `s` is shown at (`Shown`): its board's width over its
/// buffer's.
pub fn shownAt(s: *const Screen) Shown {
    const glass: i64 = s.display.board.info.width;
    const buffer: i64 = s.shown.width;
    if (glass == 0 or buffer == 0) return .{ .glass = 1, .buffer = 1 };
    return .{ .glass = glass, .buffer = buffer };
}

/// Where on screen `s` the display's place `x`, `y` is: as far across and
/// down the screen, from its top line, as the display shows it.
pub fn placeOn(s: *const Screen, x: i32, y: i32) struct { x: i32, y: i32 } {
    const shown = shownAt(s);
    return .{ .x = shown.toScreen(x), .y = shown.toScreen(y - s.top) };
}

/// How far down its display a screen may go: its bar stays on the glass,
/// so it can be pulled back up - a line of it without one, as many lines
/// as the display shows it in. An exclusive screen stays at the top.
pub fn lowestTop(s: *const Screen) i32 {
    if (s.exclusive) return 0;
    const height: i32 = @intCast(s.display.board.info.height);
    return @max(height - shownAt(s).toGlass(@max(s.bar_height, 1)), 0);
}

/// The screen's top edge at `top`, held to where it may be, and its
/// display shown again. With the list held.
pub fn moveTo(ib: *IntuitionBase, s: *Screen, top: i32) void {
    const held = @min(@max(top, 0), lowestTop(s));
    if (held == s.top) return;
    s.top = held;
    s.laid_width = s.display.board.info.width;
    showFront(ib, s.display);
}

/// A screen to the front of the list, or to the back, and its display
/// showing whichever is now its front. A display's plain screen stays
/// behind its others (`_plain.behind`): one brought to the front, or one
/// sent behind it, changes nothing that shows.
pub fn restack(ib: *IntuitionBase, s: *Screen, to_front: bool) void {
    const sys = ib.sys_base;
    sys.Remove(@ptrCast(&s.node));
    if (to_front) sys.AddHead(@ptrCast(&ib.screen_list), @ptrCast(&s.node)) else sys.AddTail(@ptrCast(&ib.screen_list), @ptrCast(&s.node));
    @import("_plain.zig").behind(ib);
    showFront(ib, s.display);
}

pub fn setPen(ib: *IntuitionBase, rp: *graphics.RastPort, pen: Pen) void {
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = pen },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{},
    };
    ib.graphics_base.SetRPAttrs(rp, &tags);
}

/// The title bar: its fill, the title, and the trim line under it.
/// A screen bar's colours, from the style: what the bar and the menu bar
/// it turns into are drawn in.
pub const BarLook = struct { ground: Pen, trim: Pen, writing: Pen };

pub fn barLook(ib: *IntuitionBase, s: *Screen) BarLook {
    const it = ib.iface();
    const st = sdk.intuition.style;
    const ask = struct {
        fn colour(face: anytype, dri: *const sc.DrawInfo, attr: sdk.utility.Tag) Pen {
            return @truncate(face.GetStyleAttr(dri, null, ic.PART_SCREEN_BAR, st.STATE_NORMAL, attr));
        }
    }.colour;
    return .{
        .ground = ask(it, &s.draw_info, st.STYLE_Background),
        .trim = ask(it, &s.draw_info, st.STYLE_BorderPen),
        .writing = ask(it, &s.draw_info, st.STYLE_TextPen),
    };
}

pub fn drawBar(ib: *IntuitionBase, s: *Screen) void {
    const bar = s.bar orelse return;
    const gb = ib.graphics_base;
    var where: usize = 0;
    const ask = [_]TagItem{ .{ .tag = layers.LATAG_GetRastPort, .data = @intFromPtr(&where) }, .{} };
    ib.layers_base.GetLayerAttrs(bar, &ask);
    if (where == 0) return;
    const rp: *graphics.RastPort = @ptrFromInt(where);
    // Held while it draws: a title changes while windows move about.
    ib.layers_base.LockLayer(bar);
    defer ib.layers_base.UnlockLayer(bar);

    // The bar is the style's `PART_SCREEN_BAR`: its ground, the line under
    // it in its border colour, its title in its text colour.
    const look = barLook(ib, s);
    setPen(ib, rp, look.ground);
    gb.RectFill(rp, &.{ .max_x = s.width, .max_y = s.bar_height - 1 });
    setPen(ib, rp, look.trim);
    gb.DrawHLine(rp, 0, s.bar_height - 1, s.width);

    defer drawDepthOn(ib, s, rp);
    // The active window's menu titles in place of the title, when it keeps
    // them there (`WA_MenuBar`).
    s.bar_titles = menus.fingerprint(ib, s);
    if (menus.barWindow(ib, s)) |w| return menus.drawTitles(ib, rp, s, w, look);
    const title = s.title orelse return;
    graphics.SetFont(gb, rp, s.font);
    var baseline: u32 = 0;
    const metric = [_]TagItem{ .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) }, .{} };
    gb.GetRPAttrs(rp, &metric);
    setPen(ib, rp, look.writing);
    gb.Move(rp, bar_left, bar_border + @as(i32, @intCast(baseline)));
    gb.Text(rp, title, @intCast(nameLen(title)));
}

/// The width of the depth gadget at the right end of a bar
/// `bar_height` rows tall. The gadget is as tall as the bar above its
/// trim line, and 17 columns wide for every 11 of those rows - 23 when
/// the bars' gadgets are `wide` (`IPREFS_WideGadgets`), the grid its
/// drawing is laid out on - rounded to the nearest.
pub fn depthWidth(bar_height: i32, wide: bool) i32 {
    const columns: i32 = if (wide) 23 else 17;
    return @divTrunc(columns * (bar_height - 1) + 5, 11);
}

/// The bar's depth gadget, pressed or not. Drawn after the title, so a
/// title that runs that far is covered by it.
fn drawDepthOn(ib: *IntuitionBase, s: *Screen, rp: *graphics.RastPort) void {
    const image = s.depth_image orelse return;
    const state: u32 = if (s.depth_pressed) ic.IDS_SELECTED else ic.IDS_NORMAL;
    ib.iface().DrawImageState(rp, image, s.width - s.depth_width, 0, state, &s.draw_info);
}

/// The depth gadget drawn again, pressed or let go.
pub fn drawDepth(ib: *IntuitionBase, s: *Screen, pressed: bool) void {
    const bar = s.bar orelse return;
    s.depth_pressed = pressed;
    var where: usize = 0;
    const ask = [_]TagItem{ .{ .tag = layers.LATAG_GetRastPort, .data = @intFromPtr(&where) }, .{} };
    ib.layers_base.GetLayerAttrs(bar, &ask);
    if (where == 0) return;
    ib.layers_base.LockLayer(bar);
    defer ib.layers_base.UnlockLayer(bar);
    drawDepthOn(ib, s, @ptrFromInt(where));
}

/// Whether (x, y) is on the bar's depth gadget where it shows - no window
/// in front of it there.
/// Whether (`x`, `y`) on the screen is its bar, where no window covers it.
pub fn onBar(ib: *IntuitionBase, s: *Screen, x: i32, y: i32) bool {
    const bar = s.bar orelse return false;
    if (x < 0 or x >= s.width or y < 0 or y >= s.bar_height) return false;
    return ib.layers_base.WhichLayer(s.layer_info, x, y) == bar;
}

pub fn onDepthGadget(ib: *IntuitionBase, s: *Screen, x: i32, y: i32) bool {
    const bar = s.bar orelse return false;
    if (s.depth_image == null) return false;
    if (x < s.width - s.depth_width or x >= s.width or y < 0 or y >= s.bar_height - 1) return false;
    return ib.layers_base.WhichLayer(s.layer_info, x, y) == bar;
}

/// The ground's backfill: the area in the background pen, through the
/// ground's RastPort, handed back as it was.
pub fn fillGround(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const s: *Screen = @ptrCast(@alignCast(hook.data.?));
    const rp: *graphics.RastPort = @ptrCast(object orelse return 0);
    const msg: *layers.BackFillMsg = @ptrCast(@alignCast(message orelse return 0));
    const gb = s.base.graphics_base;
    var apen: u32 = 0;
    var mode: u32 = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&apen) },
        .{ .tag = graphics.RPTAG_DrMd, .data = @intFromPtr(&mode) },
        .{},
    };
    gb.GetRPAttrs(rp, &ask);
    setPen(s.base, rp, s.pens[sc.BACKGROUNDPEN]);
    gb.RectFill(rp, &msg.area);
    const put = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = apen },
        .{ .tag = graphics.RPTAG_DrMd, .data = mode },
        .{},
    };
    gb.SetRPAttrs(rp, &put);
    return 0;
}

/// Drop the ground's damage: it has already been backfilled, and there is
/// nothing else to draw there.
pub fn settleGround(ib: *IntuitionBase, s: *Screen) void {
    const ground = s.ground orelse return;
    if (ib.layers_base.BeginUpdate(ground)) ib.layers_base.EndUpdate(ground, true);
}

test "a screen shown at another width: a display place as far across and down it, its lengths on the display rounded up" {
    const testing = @import("std").testing;
    // Twice the display's width: display column 10 shows the screen's 20
    // and 21, its middle between them - on 21.
    const half: Shown = .{ .glass = 32, .buffer = 64 };
    try testing.expectEqual(@as(i32, 21), half.toScreen(10));
    try testing.expectEqual(@as(i32, 63), half.toScreen(31));
    try testing.expectEqual(@as(i32, -1), half.toScreen(-1));
    try testing.expectEqual(@as(i32, 32), half.toGlass(64));
    try testing.expectEqual(@as(i32, 1), half.toGlass(1));
    // 1920 by 1080 on a display 1280 wide: the whole screen on the glass,
    // its first column and its last in reach.
    const smaller: Shown = .{ .glass = 1280, .buffer = 1920 };
    try testing.expectEqual(@as(i32, 0), smaller.toScreen(0));
    try testing.expectEqual(@as(i32, 900), smaller.toScreen(600));
    try testing.expectEqual(@as(i32, 1919), smaller.toScreen(1279));
    // A third of the display's width: each screen pixel three display
    // pixels wide, as the library shows it.
    const larger: Shown = .{ .glass = 1920, .buffer = 640 };
    try testing.expectEqual(@as(i32, 0), larger.toScreen(2));
    try testing.expectEqual(@as(i32, 1), larger.toScreen(3));
    try testing.expectEqual(@as(i32, 639), larger.toScreen(1919));
    try testing.expectEqual(@as(i32, 1920), larger.toGlass(640));
    try testing.expectEqual(@as(i32, 1280), smaller.toGlass(1920));
    try testing.expectEqual(@as(i32, 720), smaller.toGlass(1080));
    // One to one: every place where it is.
    const same: Shown = .{ .glass = 1, .buffer = 1 };
    try testing.expectEqual(@as(i32, 777), same.toScreen(777));
    try testing.expectEqual(@as(i32, 777), same.toGlass(777));
}
