// SPDX-License-Identifier: MPL-2.0
//! OpenScreenTagList: opens a screen.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const graphics = sdk.graphics;
const layers = sdk.layers;
const rtg = sdk.rtg;
const intuition = sdk.intuition;
const sc = intuition.screens;
const ic = intuition.imageclass;
const TagItem = utility.TagItem;
const Pen = graphics.Pen;
const IntuitionBase = @import("../intuition.zig").IntuitionBase;
const _screen = @import("_screen.zig");
const Screen = _screen.Screen;
const bar_border = _screen.bar_border;
const default_pens = _screen.default_pens;
const Display = _screen.Display;
const displayOf = _screen.displayOf;
const addDisplay = _screen.addDisplay;
const dropDisplay = _screen.dropDisplay;
const RtgBase = sdk.interface.rtg.RtgBase;
const inUse = _screen.inUse;
const showFront = _screen.showFront;
const drawBar = _screen.drawBar;
const _font = @import("../font/_font.zig");
const _style = @import("../style/_style.zig");

/// The font a screen given none opens for itself: the Workbench's, for a
/// screen like it; else the system font asked for.
fn ownFont(ib: *IntuitionBase, like: ?*Screen, which: u32) ?*graphics.TextFont {
    if (like) |wb| {
        if (_font.reopen(ib, wb.font)) |font| return font;
    }
    return ib.iface().OpenSystemFont(which);
}
const fillGround = _screen.fillGround;
const findPublic = _screen.findPublic;
const lock = _screen.lock;
const nameLen = _screen.nameLen;
const setPen = _screen.setPen;
const unlock = _screen.unlock;

/// Opens a screen.
///
/// SYNOPSIS:
/// ```zig
/// fn OpenScreenTagList(ib: *IntuitionBase,
///     tags: ?[*]const TagItem) ?*Screen
/// ```
///
/// SINCE: 0.4. LVO -96.
///
/// INPUTS:
/// - `tags` - the `SA_` names: `SA_Title` (not copied; a public screen
///   without one is called by its public name, since 1.121), `SA_Font` (a
///   TextFont the caller keeps open while the screen is), `SA_PubName`
///   (copied; makes it public), `SA_ShowTitle` (true by default),
///   `SA_Pens` (a `*const [NUMDRIPENS]Pen`, copied; a `DIMTEXTPEN` of 0
///   mixed from its text and background), `SA_Board` or `SA_BoardName`
///   (the board it opens on, since 1.112), `SA_BoardMode` (the mode the
///   board is put in, since 1.112), and `SA_ErrorCode`, a `*u32` for the
///   reason when it fails. May be null.
///
/// RESULT:
/// The screen, or null: `OSERR_NOMONITOR` (no display, or the board
/// named is not there or has gone), `OSERR_UNKNOWNMODE` (the board has
/// no such mode), `OSERR_NOTAVAILABLE` (the display's memory has no room
/// for another screen), `OSERR_PUBNOTUNIQUE`, `OSERR_BADNAME` (a public
/// name too long), `OSERR_NOMEM`.
///
/// BEHAVIOR:
/// It opens on the board `SA_Board` or `SA_BoardName` names, else on
/// the display the pointer is on, else on the first board rtg.library
/// lists: the whole of it, in its own buffer and format. The first
/// screen on a board puts it in the mode `SA_BoardMode` asks for, else
/// the one its settings line names, else it keeps the mode it is in -
/// a board that shows nothing yet is lit in the mode its monitor
/// prefers. A board with screens on it stays in its mode: every screen
/// there is its size, whatever mode it asks for. A monitor that shows
/// only intuition's plain screen - the one it keeps on a monitor that
/// has no other - counts as one with no screen for a screen asking for
/// another mode: the plain screen goes, and comes back once the monitor
/// is left with none. Without `SA_BoardMode`, a screen opens in front of
/// it, in the board's mode.
///
/// The display is painted in `BACKGROUNDPEN`, and the title bar -
/// `BARBLOCKPEN`, the title in `BARDETAILPEN`, a `BARTRIMPEN` line under
/// it - is a layer at the back, so windows will cover it the way they
/// cover each other. Nothing else is drawn.
///
/// CONTEXT:
/// - Waits: for the screen list's semaphore.
/// - Interrupts: no; it allocates.
/// - Locks: none needed.
/// - Process: a Task will do.
///
/// OWNERSHIP:
/// The caller's until `CloseScreen`. A public one may also be locked by
/// others, and cannot close while it is.
///
/// NOTES:
/// - A display holds as many screens as its memory has room for; the one
///   in front is shown, and `ScreenToFront` and `ScreenToBack` change
///   which.
/// - Without memory for its title bar it opens with none.
///
/// BUGS:
/// None known.
///
/// SEE ALSO:
/// `CloseScreen`, `GetScreenAttrs`, `LockPubScreen`
///
/// EXAMPLES:
/// ```zig
/// var why: u32 = 0;
/// const tags = [_]TagItem{
///     .{ .tag = SA_Title, .data = @intFromPtr("My Screen") },
///     .{ .tag = SA_ErrorCode, .data = @intFromPtr(&why) },
///     .{},
/// };
/// const screen = ib.OpenScreenTagList(&tags) orelse return why;
/// ```
pub fn OpenScreenTagList(ib: *IntuitionBase, tags: ?[*]const TagItem) ?*Screen {
    const ub = ib.utility_base;
    const gb = ib.graphics_base;
    const lb = ib.layers_base;
    const code_ptr: ?*u32 = @ptrFromInt(ub.GetTagData(sc.SA_ErrorCode, 0, tags));
    // A name makes a screen public, unless it says it is a custom one.
    const screen_type: u32 = @truncate(ub.GetTagData(sc.SA_Type, sc.PUBLICSCREEN, tags));
    const pub_name: ?[*:0]const u8 = if (screen_type == sc.CUSTOMSCREEN) null else @ptrFromInt(ub.GetTagData(sc.SA_PubName, 0, tags));
    if (pub_name) |name| {
        if (nameLen(name) > sc.MAXPUBSCREENNAME) return fail(code_ptr, sc.OSERR_BADNAME);
    }

    // Held throughout, so no other screen can take the name or the display
    // between the checks and this one going on the list.
    lock(ib);
    defer unlock(ib);
    if (pub_name) |name| {
        if (findPublic(ib, name) != null) return fail(code_ptr, sc.OSERR_PUBNOTUNIQUE);
    }

    const place = findPlace(ib, tags) catch |why| return fail(code_ptr, switch (why) {
        error.NoMonitor => sc.OSERR_NOMONITOR,
        error.UnknownMode => sc.OSERR_UNKNOWNMODE,
        error.NotAvailable => sc.OSERR_NOTAVAILABLE,
        error.NoMem => sc.OSERR_NOMEM,
    });
    const rp = place.rp;
    var bounds: graphics.Rect = .{};
    var surface: usize = 0;
    var format: u32 = 0;
    const ask = [_]TagItem{
        .{ .tag = graphics.RPTAG_Bounds, .data = @intFromPtr(&bounds) },
        .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&surface) },
        .{ .tag = graphics.RPTAG_Format, .data = @intFromPtr(&format) },
        .{},
    };
    gb.GetRPAttrs(rp, &ask);

    const memory = ib.sys_base.AllocMem(@sizeOf(Screen), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        dropPlace(ib, place);
        return fail(code_ptr, sc.OSERR_NOMEM);
    };
    const s: *Screen = @ptrCast(@alignCast(memory));

    // Like the Workbench screen, when it is open: its pens, and its font.
    // Tags given as well have the last word.
    const like: ?*Screen = if (ub.GetTagData(sc.SA_LikeWorkbench, 0, tags) != 0) findPublic(ib, sc.WBENCHNAME) else null;
    // A system font asked for is that, whatever SA_Font says; with
    // neither, the system's screen font.
    const sys_font = ub.FindTagItem(sc.SA_SysFont, tags);
    const given_font: ?*graphics.TextFont = if (sys_font != null or like != null)
        null
    else
        @ptrFromInt(ub.GetTagData(sc.SA_Font, 0, tags));
    const which: u32 = if (sys_font) |item| (if (item.data == sc.SYSFONT_DEFAULT) sc.SYSFONT_DEFAULT else sc.SYSFONT_SCREEN) else sc.SYSFONT_SCREEN;
    const font = given_font orelse ownFont(ib, like, which) orelse {
        ib.sys_base.FreeMem(memory, @sizeOf(Screen));
        dropPlace(ib, place);
        return fail(code_ptr, sc.OSERR_NOMEM);
    };
    // A board that says so has its screens' windows composed, each in a
    // buffer of its own (RTGA_Compose).
    const composed = [_]TagItem{
        .{ .tag = layers.LATAG_Compose, .data = @intFromBool(place.display.board.info.flags & rtg.boards.RTGBF_COMPOSE != 0) },
        .{},
    };
    const info = lb.NewLayerInfoTagList(rp, &composed) orelse {
        if (given_font == null) gb.CloseFont(font);
        ib.sys_base.FreeMem(memory, @sizeOf(Screen));
        dropPlace(ib, place);
        return fail(code_ptr, sc.OSERR_NOMEM);
    };

    s.* = .{
        .base = ib,
        .rp = rp,
        .surface = surface,
        .display = place.display,
        .bitmap = place.bitmap,
        .shown = place.bitmap,
        .own_bitmap = place.own,
        .layer_info = info,
        .font = font,
        .own_font = given_font == null,
        .title = @ptrFromInt(ub.GetTagData(sc.SA_Title, 0, tags)),
        .default_title = @ptrFromInt(ub.GetTagData(sc.SA_Title, 0, tags)),
        .width = bounds.width(),
        .height = bounds.height(),
        .depth = if (ib.rtg_base) |rtg_lib| rtg_lib.RtgFormatBits(format) else 0,
        .pens = _screen.drawnPens(ib.system_pens),
        .draw_info = undefined,
        .pub_node = .{ .screen = @ptrCast(s) },
        .screen_type = if (pub_name != null) sc.PUBLICSCREEN else sc.CUSTOMSCREEN,
    };
    if (like) |wb| s.pens = wb.pens;
    if (ub.FindTagItem(sc.SA_DetailPen, tags)) |item| {
        s.pens[sc.DETAILPEN] = @truncate(item.data);
        s.own_pens = true;
    }
    if (ub.FindTagItem(sc.SA_BlockPen, tags)) |item| {
        s.pens[sc.BLOCKPEN] = @truncate(item.data);
        s.own_pens = true;
    }
    if (ub.FindTagItem(sc.SA_Pens, tags)) |item| {
        s.pens = _screen.drawnPens(@as(*const [sc.NUMDRIPENS]Pen, @ptrFromInt(item.data)).*);
        s.own_pens = true;
    }
    s.draw_info = .{ .pens = &s.pens, .font = font, .depth = s.depth };
    // Read now and kept, so the caller's list may go; none, or no memory
    // for it, is the default alone.
    s.draw_info.style = _style.keep(ib, @ptrFromInt(ub.GetTagData(sc.SA_Style, 0, tags)));
    if (ub.GetTagData(sc.SA_Animate, 1, tags) == 0) s.draw_info.flags |= sc.DRIF_STILL;
    if (pub_name) |name| {
        s.public = true;
        for (0..nameLen(name)) |i| s.pub_name[i] = name[i];
        s.pub_node.node.name = @ptrCast(&s.pub_name);
        // One with no title of its own is called by its name in its bar:
        // the name lives as long as the screen does.
        if (s.default_title == null) {
            s.default_title = @ptrCast(&s.pub_name);
            s.title = s.default_title;
        }
        if (ub.FindTagItem(sc.SA_PubSig, tags)) |item| {
            s.pub_node.sig_bit = @truncate(item.data);
            s.pub_node.sig_task = @ptrFromInt(ub.GetTagData(sc.SA_PubTask, 0, tags));
            if (s.pub_node.sig_task == null) s.pub_node.sig_task = ib.sys_base.FindTask(null);
        }
    }

    // The bar, then the ground. A new backdrop layer goes behind every
    // other, so made in this order the ground is at the very back and the
    // bar in front of it. The ground's hook paints it as it is made;
    // without memory for it the display is painted directly, and a window
    // leaving a part of it leaves it as it was. Composed, the ground has
    // no buffer: it is its hook, painted wherever it is seen, and a
    // screen's worth of memory is not spent on one colour.
    graphics.SetFont(gb, rp, font);
    menuImages(ib, s);
    _screen.syncInactive(s);
    if (ub.GetTagData(sc.SA_ShowTitle, 1, tags) != 0 and ub.GetTagData(sc.SA_Quiet, 0, tags) == 0) {
        var font_height: u32 = 0;
        const metric = [_]TagItem{ .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&font_height) }, .{} };
        gb.GetRPAttrs(rp, &metric);
        s.bar_height = @as(i32, @intCast(font_height)) + 2 * bar_border + 1;
        const bar_bounds = graphics.Rect{ .max_x = s.width, .max_y = s.bar_height };
        const bar_tags = [_]TagItem{
            .{ .tag = layers.LATAG_Bounds, .data = @intFromPtr(&bar_bounds) },
            .{ .tag = layers.LATAG_Refresh, .data = layers.LAYERSMART },
            .{ .tag = layers.LATAG_Backdrop, .data = 1 },
            .{ .tag = layers.LATAG_BackFill, .data = layers.LAYERS_NOBACKFILL },
            .{},
        };
        // Without memory for the bar the screen still opens; it has no bar.
        s.bar = lb.CreateLayerTagList(info, &bar_tags);
        if (s.bar == null) s.bar_height = 0;
        // The depth gadget at its right end, the bar's height above the
        // trim line and as wide as that height makes its shape, narrow or
        // wide; without memory for it, the bar has none.
        if (s.bar != null) {
            const h = s.bar_height - 1;
            s.depth_width = _screen.depthWidth(s.bar_height, ib.wide_gadgets != 0);
            const image_tags = [_]TagItem{
                .{ .tag = ic.SYSIA_Which, .data = ic.SDEPTHIMAGE },
                .{ .tag = ic.SYSIA_DrawInfo, .data = @intFromPtr(&s.draw_info) },
                .{ .tag = ic.IA_Width, .data = @intCast(s.depth_width) },
                .{ .tag = ic.IA_Height, .data = @intCast(h) },
                .{},
            };
            s.depth_image = ib.iface().NewObjectTagList(ib.sys_class, null, &image_tags);
        }
    }
    s.ground_fill = .{ .entry = &fillGround, .data = s };
    s.ground_hook = ub.GetTagData(sc.SA_BackFill, @intFromPtr(&s.ground_fill), tags);
    const ground_tags = [_]TagItem{
        .{ .tag = layers.LATAG_Bounds, .data = @intFromPtr(&bounds) },
        .{ .tag = layers.LATAG_Refresh, .data = layers.LAYERSIMPLE },
        .{ .tag = layers.LATAG_Backdrop, .data = 1 },
        .{ .tag = layers.LATAG_BackFill, .data = s.ground_hook },
        .{ .tag = layers.LATAG_NoBuffer, .data = 1 },
        .{},
    };
    s.ground = lb.CreateLayerTagList(info, &ground_tags);
    if (s.ground == null) {
        setPen(ib, rp, s.pens[sc.BACKGROUNDPEN]);
        gb.RectFill(rp, &bounds);
    }
    drawBar(ib, s);
    // Where on its display it is: down from the top, as far as it may go.
    s.draggable = ub.GetTagData(sc.SA_Draggable, 1, tags) != 0;
    s.exclusive = ub.GetTagData(sc.SA_Exclusive, 0, tags) != 0;
    const asked_top: i32 = @truncate(@as(isize, @bitCast(ub.GetTagData(sc.SA_Top, 0, tags))));
    s.top = @min(@max(asked_top, 0), _screen.lowestTop(s));
    s.laid_width = s.display.board.info.width;

    s.windows.init();
    // In front of the display's other screens, and shown, unless it was
    // asked to open behind them.
    if (ub.GetTagData(sc.SA_Behind, 0, tags) != 0) {
        ib.sys_base.AddTail(@ptrCast(&ib.screen_list), @ptrCast(&s.node));
        // Still in front of a plain screen there.
        @import("_plain.zig").behind(ib);
    } else {
        ib.sys_base.AddHead(@ptrCast(&ib.screen_list), @ptrCast(&s.node));
    }
    showFront(ib, s.display);
    // On the public list, private until its owner says otherwise: with
    // the public screens held too, as `LockPubScreen` reads it under them
    // alone.
    if (s.public) {
        _screen.pubLock(ib);
        defer _screen.pubUnlock(ib);
        ib.sys_base.AddTail(&ib.pub_screens, &s.pub_node.node);
    }
    // The first screen puts intuition on input.device's chain.
    @import("../input/_input.zig").start(ib);
    return s;
}

/// The images a menu item shows, in the DrawInfo, sized to the screen's
/// font: the tick an em and a little wide, the Amiga key two ems, both as
/// tall as the font's baseline and never under 8 rows for each 8 the font
/// has. The 16-row font is the 8-row one with every row drawn twice, and
/// the images are drawn twice as tall with it, so they keep the shape they
/// have beside the 8-row font. Without memory for them the screen still
/// opens, and its menus show neither.
fn menuImages(ib: *IntuitionBase, s: *Screen) void {
    const gb = ib.graphics_base;
    const em = gb.TextLength(s.rp, "m", 1);
    var baseline: u32 = 0;
    var font_height: u32 = 0;
    const metric = [_]TagItem{
        .{ .tag = graphics.RPTAG_FontBaseline, .data = @intFromPtr(&baseline) },
        .{ .tag = graphics.RPTAG_FontHeight, .data = @intFromPtr(&font_height) },
        .{},
    };
    gb.GetRPAttrs(s.rp, &metric);
    const least: i32 = 8 * @max(1, @as(i32, @intCast(font_height / 8)));
    const height = @max(least, @as(i32, @intCast(baseline)));
    s.draw_info.check_mark = menuImage(ib, s, ic.MENUCHECK, em + 7, height);
    s.draw_info.amiga_key = menuImage(ib, s, ic.AMIGAKEY, 2 * em + 7, height);
}

fn menuImage(ib: *IntuitionBase, s: *Screen, which: u32, width: i32, height: i32) ?*intuition.Object {
    const tags = [_]TagItem{
        .{ .tag = ic.SYSIA_Which, .data = which },
        .{ .tag = ic.SYSIA_DrawInfo, .data = @intFromPtr(&s.draw_info) },
        .{ .tag = ic.IA_Width, .data = @intCast(width) },
        .{ .tag = ic.IA_Height, .data = @intCast(height) },
        .{},
    };
    return ib.iface().NewObjectTagList(ib.sys_class, null, &tags);
}

/// Where a new screen goes: its display, the buffer it draws in, and a
/// RastPort over that buffer.
const Place = struct {
    rp: *graphics.RastPort,
    display: *Display,
    bitmap: *rtg.RtgBitMap,
    own: bool,
    /// The display was made for this screen, and goes if it cannot open.
    made: bool = false,
};

/// Where a screen opens, from its tags: the board (`boardFor`), and a
/// buffer of it for one more screen - the display's home when no screen
/// draws there, else a new one. A board no screen is on is made a
/// display, on the picture it starts with (`firstPicture`), which is its
/// home from then on.
///
/// A mode `SA_BoardMode` asks for is one the board must have, and it is
/// the board's mode only where no screen is on it: a display with screens
/// keeps the mode it is in. One whose only screen is its plain one gives
/// it up for another mode (`_plain.giveWay`).
fn findPlace(ib: *IntuitionBase, tags: ?[*]const TagItem) error{ NoMonitor, UnknownMode, NotAvailable, NoMem }!Place {
    const gb = ib.graphics_base;
    const rb = ib.rtg_base orelse return error.NoMonitor;
    const board = try boardFor(ib, rb, tags);
    var asked_mode: rtg.RtgMode = .{};
    const asked: ?*const rtg.RtgMode = if (ib.utility_base.FindTagItem(sc.SA_BoardMode, tags)) |item| mode: {
        asked_mode = try modeOf(ib, rb, board, @truncate(item.data));
        break :mode &asked_mode;
    } else null;
    if (asked) |mode| {
        if (displayOf(ib, board)) |shown| {
            if (mode.id != board.info.mode_id) _ = @import("_plain.zig").giveWay(ib, shown);
        }
    }

    const display = displayOf(ib, board) orelse {
        const picture = try firstPicture(ib, board, asked);
        const made = addDisplay(ib, board, picture) orelse return error.NoMem;
        const on = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(picture) }, .{} };
        const rp = gb.CreateRastPortTagList(&on) orelse {
            dropDisplay(ib, made);
            return error.NoMem;
        };
        return .{ .rp = rp, .display = made, .bitmap = picture, .own = false, .made = true };
    };
    const home = display.home;

    if (!inUse(ib, home)) {
        const on = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(home) }, .{} };
        const rp = gb.CreateRastPortTagList(&on) orelse return error.NoMem;
        return .{ .rp = rp, .display = display, .bitmap = home, .own = false };
    }
    const bitmap = rb.AllocBitMap(board, home.width, home.height, @intFromEnum(home.format), rtg.bitmaps.RTGBMF_DISPLAYABLE | rtg.bitmaps.PIXMAPF_SCREEN) orelse
        return error.NotAvailable;
    const on = [_]TagItem{ .{ .tag = graphics.RPTAG_BitMap, .data = @intFromPtr(bitmap) }, .{} };
    const rp = gb.CreateRastPortTagList(&on) orelse {
        rb.FreeBitMap(bitmap);
        return error.NoMem;
    };
    return .{ .rp = rp, .display = display, .bitmap = bitmap, .own = true };
}

/// The board a screen opens on: `SA_Board`, else the one `SA_BoardName`
/// names - either one rtg.library has and that has not gone - else the
/// board the pointer is on, else the first board. The pointer is on the
/// display of the screen in front of all: the input goes to that one.
fn boardFor(ib: *IntuitionBase, rb: *RtgBase, tags: ?[*]const TagItem) error{NoMonitor}!*rtg.RtgBoard {
    const ub = ib.utility_base;
    const given = ub.GetTagData(sc.SA_Board, 0, tags);
    if (given != 0) {
        const asked: *rtg.RtgBoard = @ptrFromInt(given);
        // Only a board on the library's walk: one that has gone is off it.
        var each = rb.NextBoard(null);
        while (each) |board| : (each = rb.NextBoard(board)) {
            if (board == asked) return board;
        }
        return error.NoMonitor;
    }
    const name = ub.GetTagData(sc.SA_BoardName, 0, tags);
    if (name != 0) {
        const board = rb.FindBoard(@ptrFromInt(name)) orelse return error.NoMonitor;
        if (board.info.flags & rtg.boards.RTGBF_GONE != 0) return error.NoMonitor;
        return board;
    }
    if (@import("_desk.zig").pointerDisplay(ib)) |display| {
        const board = display.board;
        if (board.info.flags & rtg.boards.RTGBF_GONE == 0) return board;
    }
    // No board at all is no display, and nothing else that follows can
    // tell the difference.
    return rb.NextBoard(null) orelse error.NoMonitor;
}

/// The mode of `board` whose number is `id`, as `GetBoardModes` lists
/// it.
fn modeOf(ib: *IntuitionBase, rb: *RtgBase, board: *rtg.RtgBoard, id: u32) error{ UnknownMode, NoMem }!rtg.RtgMode {
    const sys = ib.sys_base;
    const count = rb.GetBoardModes(board, null, 0);
    if (count == 0) return error.UnknownMode;
    const memory = sys.AllocVec(count * @sizeOf(rtg.RtgMode), exec.MEMF_ANY) orelse return error.NoMem;
    defer sys.FreeVec(memory);
    const modes: [*]rtg.RtgMode = @ptrCast(@alignCast(memory));
    // As many as were copied: the board may have lost one meanwhile.
    const listed = @min(count, rb.GetBoardModes(board, modes, count));
    for (modes[0..listed]) |mode| {
        if (mode.id == id) return mode;
    }
    return error.UnknownMode;
}

/// The picture a board no screen is on starts with, in the mode asked
/// for, else the one its settings line names (`settingsMode`): the
/// picture it shows, put in that mode (`inMode`), or a new one where it
/// shows none. A board that shows nothing and is asked for no mode is lit
/// in the mode its monitor prefers - the first board by
/// graphics.library, which lights the machine's own display the way its
/// screen runs.
pub fn firstPicture(ib: *IntuitionBase, board: *rtg.RtgBoard, asked: ?*const rtg.RtgMode) error{ NoMonitor, NotAvailable }!*rtg.RtgBitMap {
    const rb = ib.rtg_base.?;
    var line_mode: rtg.RtgMode = .{};
    const wanted: ?*const rtg.RtgMode = asked orelse if (settingsMode(ib, board, &line_mode)) &line_mode else null;
    if (rb.BoardDisplayBitMap(board)) |showing| {
        const mode = wanted orelse return showing;
        return inMode(ib, board, showing, mode) orelse error.NotAvailable;
    }
    if (wanted) |mode| return pictureIn(rb, board, mode) orelse error.NoMonitor;
    if (board == rb.NextBoard(null)) {
        const gb = ib.graphics_base;
        const probe = gb.CreateRastPortTagList(null) orelse return error.NoMonitor;
        gb.FreeRastPort(probe);
        return rb.BoardDisplayBitMap(board) orelse error.NoMonitor;
    }
    const any = rtg.RTG_ANY;
    var preferred: rtg.RtgMode = .{};
    if (rb.BestBoardMode(board, any, any, any, any, &preferred) == 0) return error.NoMonitor;
    return pictureIn(rb, board, &preferred) orelse error.NoMonitor;
}

/// A buffer of a mode's size, black, shown in that mode. Null without
/// room for it, and where the board refuses the show.
fn pictureIn(rb: *RtgBase, board: *rtg.RtgBoard, mode: *const rtg.RtgMode) ?*rtg.RtgBitMap {
    const picture = rb.AllocBitMap(board, mode.width, mode.height, @intFromEnum(mode.format), rtg.bitmaps.RTGBMF_DISPLAYABLE | rtg.bitmaps.PIXMAPF_SCREEN) orelse
        return null;
    if (picture.pixels) |memory| {
        const pixels: [*]u8 = @ptrCast(memory);
        @memset(pixels[0 .. @as(usize, picture.pitch) * picture.height], 0);
    }
    _ = rb.RefreshRect(picture, null);
    const whole = [_]rtg.RtgBand{.{ .bitmap = picture }};
    if (rb.ShowBoard(board, mode.id, &whole, whole.len) != rtg.errors.RTGERR_OK) {
        rb.FreeBitMap(picture);
        return null;
    }
    return picture;
}

/// The mode a board's settings line names, copied into `mode`: false
/// where the line names none, or one the board has not got. The mode a
/// line names is the board's default (`SetBoardSettings`), which is how
/// it is found.
fn settingsMode(ib: *IntuitionBase, board: *rtg.RtgBoard, mode: *rtg.RtgMode) bool {
    const rb = ib.rtg_base.?;
    const any = rtg.RTG_ANY;
    var line: rtg.RtgSettings = .{};
    if (rb.GetBoardSettings(board, &line, @sizeOf(rtg.RtgSettings)) != @sizeOf(rtg.RtgSettings)) return false;
    if (line.flags & rtg.RTGSET_MODE == 0) return false;
    if (rb.BestBoardMode(board, any, any, any, any, mode) == 0) return false;
    // A mode the board has not got leaves its default its own.
    return mode.width == line.mode_width and mode.height == line.mode_height;
}

/// A display no screen is on, put in `wanted`: the buffer it shows then.
/// That is `showing` where the display is in that mode already, and where
/// it cannot be put in it - the picture it has stays. Else a new buffer
/// of the mode's size, black, and `showing` is given back.
///
/// A display with room for one picture goes dark for the change: its
/// picture is given back before the new one is made, and made again in
/// the mode it was in where the new one cannot be. Null where not even a
/// buffer of the old size can be had again: the display shows nothing.
fn inMode(ib: *IntuitionBase, board: *rtg.RtgBoard, showing: *rtg.RtgBitMap, wanted: *const rtg.RtgMode) ?*rtg.RtgBitMap {
    const rb = ib.rtg_base.?;
    var info: rtg.RtgBoardInfo = .{};
    _ = rb.GetBoardInfo(board, &info, @sizeOf(rtg.RtgBoardInfo));
    if (wanted.id == info.mode_id) return showing;

    if (pictureIn(rb, board, wanted)) |picture| {
        rb.FreeBitMap(showing);
        return picture;
    }
    // No room for both: the old picture first. What it was is kept, to
    // make it again.
    const before: rtg.RtgMode = .{ .id = info.mode_id, .width = showing.width, .height = showing.height, .format = showing.format };
    if (rb.ShowBitMap(board, null) != rtg.errors.RTGERR_OK) return showing;
    rb.FreeBitMap(showing);
    if (pictureIn(rb, board, wanted)) |picture| return picture;
    if (pictureIn(rb, board, &before)) |picture| return picture;
    // Nothing shown and nothing to show: the screen opens on a buffer of
    // the old size, which the display is asked to show with the screen.
    return rb.AllocBitMap(board, before.width, before.height, @intFromEnum(before.format), rtg.bitmaps.RTGBMF_DISPLAYABLE | rtg.bitmaps.PIXMAPF_SCREEN);
}

/// What `findPlace` took, given back.
fn dropPlace(ib: *IntuitionBase, place: Place) void {
    ib.graphics_base.FreeRastPort(place.rp);
    if (place.own) ib.rtg_base.?.FreeBitMap(place.bitmap);
    if (place.made) dropDisplay(ib, place.display);
}

/// No screen, with the reason where the caller asked for it.
fn fail(code_ptr: ?*u32, code: u32) ?*Screen {
    if (code_ptr) |p| p.* = code;
    return null;
}
