// SPDX-License-Identifier: MIT
//! The screen mode requester: the modes of every board with a monitor on
//! it, a line each, and the one picked as the answer - the board and the
//! mode's number on it, which `OpenScreen` takes as `SA_Board` and
//! `SA_BoardMode`.
//!
//! What there is comes from rtg.library: the boards in the order
//! `NextBoard` gives them, each board's modes as `GetBoardModes` copies
//! them out, the largest first. A board with no monitor on it is passed
//! over, since a screen opened there is seen by nobody. A mode is listed
//! when its size, the bits a pixel of it takes and its flags are within
//! what the tags allow, and the program's hook takes it.
//!
//! A line says the board and the mode ("amd.1  2560x1440@60"). The line
//! under the list says what the picked one is: the monitor on the board
//! and its connector, the mode's refresh and colours, and whether the
//! board is in it. The requester starts on the mode it was answered with
//! the time before or the tags name, else on the mode the board of the
//! screen it opens on is in. A double press on a line, Return or the
//! positive button answers; the Control menu goes to the mode before or
//! after and back to the one it started on.

const sdk = @import("sdk");
const exec = sdk.exec;
const utility = sdk.utility;
const intuition = sdk.intuition;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wc = intuition.windowclass;
const wn = intuition.windows;
const sc = intuition.screens;
const menus = intuition.menus;
const asl = sdk.asl;
const rtg = sdk.rtg;
const lv = sdk.gadgets.listview;
const tx = sdk.gadgets.text;
const ExecBase = sdk.interface.exec.ExecBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const RtgBase = sdk.interface.rtg.RtgBase;
const Object = intuition.Object;
const TagItem = utility.TagItem;
const AslBase = @import("../asl_base.zig").AslBase;
const _request = @import("../request/_request.zig");
const Requester = _request.Requester;
const ModeLimits = _request.ModeLimits;

const ID_MODES = 1;
const ID_OK = 2;
const ID_CANCEL = 3;
const ID_ABOUT = 4;

/// The Control menu, in the order the table below has them.
const ITEM_LAST = 0;
const ITEM_NEXT = 1;
const ITEM_RESTORE = 2;
const ITEM_CANCEL = 4;
const ITEM_OK = 5;

/// The raw key codes of the cursor keys, which stand for no character.
const KEY_UP: u32 = 0x4C;
const KEY_DOWN: u32 = 0x4D;

/// The characters it answers to.
const CHAR_RETURN: u32 = 0x0D;
const CHAR_ESC: u32 = 0x1B;

/// One line of the list: its node, the board and the mode it shows, and
/// its text.
const Line = extern struct {
    node: exec.Node = .{},
    board: *rtg.RtgBoard,
    mode: rtg.RtgMode = .{},
    text: [48]u8 = @splat(0),
};

/// A screen mode requester while it is up.
const Session = struct {
    r: *Requester,
    sys: *ExecBase,
    ib: *IntuitionBase,
    ub: *UtilityBase,
    rb: *RtgBase = undefined,
    object: *Object = undefined,
    window: *intuition.Window = undefined,
    modes_gadget: *Object = undefined,
    about_gadget: *Object = undefined,
    /// The lines, in one block with the modes they were made from.
    lines: exec.List = .{},
    line_block: ?[*]Line = null,
    /// The line picked, and the one the requester started on, which
    /// Restore goes back to.
    picked: ?*Line = null,
    started: ?*Line = null,
    /// What the line under the list says.
    about: [160]u8 = @splat(0),
    /// The Control menu, while it is on the window.
    menu: ?*intuition.Menu = null,
    answered: bool = false,
};

// --- what a mode is ---------------------------------------------------------

/// The bits a pixel of `format` takes; 0 for a format this build does not
/// know.
pub fn depthOf(format: rtg.PixelFormat) u32 {
    return switch (format) {
        .rgba32, .bgra32 => 32,
        .rgb24, .bgr24 => 24,
        .rgb565, .argb1555 => 16,
        .indexed8, .gray8 => 8,
        .mono1 => 1,
        _ => 0,
    };
}

/// How many colours a pixel of `format` shows, as a person reads it.
pub fn coloursOf(format: rtg.PixelFormat) [*:0]const u8 {
    return switch (format) {
        .rgba32, .bgra32, .rgb24, .bgr24 => "16M colours",
        .rgb565 => "64K colours",
        .argb1555 => "32K colours",
        .indexed8 => "256 colours",
        .gray8 => "256 greys",
        .mono1 => "2 colours",
        _ => "colours not known",
    };
}

/// Whether the tags let a mode through: its size and depth between their
/// limits, and its flags, looked at through the mask, the flags asked
/// for. The program's hook is asked after this.
pub fn admits(limits: *const ModeLimits, mode: *const rtg.RtgMode) bool {
    if (mode.width < limits.min_width or mode.width > limits.max_width) return false;
    if (mode.height < limits.min_height or mode.height > limits.max_height) return false;
    const depth = depthOf(mode.format);
    if (depth < limits.min_depth or depth > limits.max_depth) return false;
    return mode.flags & limits.property_mask == limits.property_flags & limits.property_mask;
}

/// Whether a board is one a screen can be seen on: a monitor on it, and
/// not gone.
fn shows(info: *const rtg.RtgBoardInfo) bool {
    return info.flags & (rtg.boards.RTGBF_NO_DISPLAY | rtg.boards.RTGBF_GONE) == 0;
}

// --- writing a line ---------------------------------------------------------

/// A text being written into a buffer, cut where the buffer ends and
/// always ended by a NUL.
const Text = struct {
    buffer: []u8,
    used: usize = 0,

    fn put(c: u8, data: ?*anyopaque) callconv(.c) void {
        const text: *Text = @ptrCast(@alignCast(data.?));
        if (c == 0 or text.used + 1 >= text.buffer.len) return;
        text.buffer[text.used] = c;
        text.used += 1;
        text.buffer[text.used] = 0;
    }
};

/// `format` with `args`, as Printf writes them, added to `text`.
fn write(sys: *ExecBase, text: *Text, comptime format: [:0]const u8, args: anytype) void {
    comptime exec.checkFormat(format, @TypeOf(args));
    const stream = exec.fmtStream(args);
    _ = sys.RawDoFmt(format, &stream, &Text.put, text);
}

/// A line's text: the board's name and the mode's.
fn lineText(s: *Session, line: *Line, board_name: [*:0]const u8) void {
    var text: Text = .{ .buffer = &line.text };
    line.text[0] = 0;
    const mode_name: [*:0]const u8 = @ptrCast(&line.mode.name);
    if (mode_name[0] != 0) {
        write(s.sys, &text, "%s  %s", .{ board_name, mode_name });
    } else {
        write(s.sys, &text, "%s  %ux%u", .{ board_name, line.mode.width, line.mode.height });
    }
}

/// What the line under the list says about `line`, into `into`: the
/// monitor and its connector, the refresh, the colours, and whether the
/// board is in that mode now.
fn describe(s: *Session, line: *const Line, into: []u8) void {
    var text: Text = .{ .buffer = into };
    into[0] = 0;
    var monitor: rtg.RtgMonitorInfo = .{};
    const told = s.rb.GetBoardMonitor(line.board, &monitor, @sizeOf(rtg.RtgMonitorInfo));
    var info: rtg.RtgBoardInfo = .{};
    _ = s.rb.GetBoardInfo(line.board, &info, @sizeOf(rtg.RtgBoardInfo));
    const monitor_name: [*:0]const u8 = @ptrCast(&monitor.name);
    const named = told >= @offsetOf(rtg.RtgMonitorInfo, "name") + monitor.name.len and monitor_name[0] != 0;
    if (named) write(s.sys, &text, "%s", .{monitor_name});
    if (info.label) |label| {
        if (named) write(s.sys, &text, " on %s", .{label}) else write(s.sys, &text, "%s", .{label});
    }
    if (text.used != 0) write(s.sys, &text, ": ", .{});
    const mode = &line.mode;
    if (mode.refresh_mhz != 0) write(s.sys, &text, "%u.%03u Hz, ", .{ mode.refresh_mhz / 1000, mode.refresh_mhz % 1000 });
    write(s.sys, &text, "%s", .{coloursOf(mode.format)});
    if (mode.flags & rtg.modes.RTGMF_INTERLACED != 0) write(s.sys, &text, ", interlaced", .{});
    if (mode.flags & rtg.modes.RTGMF_CURRENT != 0) write(s.sys, &text, ", in use", .{});
}

// --- the list ---------------------------------------------------------------

/// The modes listed, the program's hook asked about each one the tags let
/// through. False without the memory for them.
fn readModes(s: *Session) bool {
    var total: u32 = 0;
    var board = s.rb.NextBoard(null);
    while (board) |one| : (board = s.rb.NextBoard(one)) {
        var info: rtg.RtgBoardInfo = .{};
        if (s.rb.GetBoardInfo(one, &info, @sizeOf(rtg.RtgBoardInfo)) == 0 or !shows(&info)) continue;
        total += s.rb.GetBoardModes(one, null, 0);
    }
    if (total == 0) return true;
    // The lines first, then every board's modes as rtg.library copies
    // them out, which the lines are made from.
    const lines_size = total * @sizeOf(Line);
    const block = s.sys.AllocVec(lines_size + total * @sizeOf(rtg.RtgMode), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return false;
    const lines: [*]Line = @ptrCast(@alignCast(block));
    s.line_block = lines;
    const modes: [*]rtg.RtgMode = @ptrCast(@alignCast(@as([*]u8, @ptrCast(block)) + lines_size));
    var used: u32 = 0;
    var made: u32 = 0;
    board = s.rb.NextBoard(null);
    while (board) |one| : (board = s.rb.NextBoard(one)) {
        if (used == total) break;
        var info: rtg.RtgBoardInfo = .{};
        if (s.rb.GetBoardInfo(one, &info, @sizeOf(rtg.RtgBoardInfo)) == 0 or !shows(&info)) continue;
        // A board that gained modes since they were counted gives what
        // there is room for.
        const room = total - used;
        const got = @min(s.rb.GetBoardModes(one, modes + used, room), room);
        for (modes[used .. used + got]) |*mode| {
            if (!admits(&s.r.mode_limits, mode)) continue;
            if (s.r.flags1 & asl.FRF_FILTERFUNC != 0) {
                if (s.r.filter_func) |hook| {
                    var asked: asl.DisplayMode = .{ .board = one, .mode = mode };
                    if (s.ub.CallHookPkt(hook, @ptrCast(s.r), @ptrCast(&asked)) == 0) continue;
                }
            }
            const line = &lines[made];
            line.* = .{ .board = one, .mode = mode.* };
            lineText(s, line, info.name orelse "?");
            line.node.name = @ptrCast(&line.text);
            s.sys.AddTail(&s.lines, &line.node);
            made += 1;
        }
        used += got;
    }
    return true;
}

fn lineAt(s: *Session, at: u32) ?*Line {
    const node = lv.nodeAt(&s.lines, at) orelse return null;
    return @fieldParentPtr("node", node);
}

/// Where `line` is in the list.
fn indexOf(s: *Session, line: *Line) u32 {
    var at: u32 = 0;
    var node = s.lines.first();
    while (node) |it| : (node = it.next()) {
        if (it == &line.node) return at;
        at += 1;
    }
    return lv.LISTVIEW_NONE;
}

/// The board the screen is on, null where it does not say.
fn boardOf(s: *Session, screen: *intuition.Screen) ?*rtg.RtgBoard {
    var at: usize = 0;
    const ask_board = [_]TagItem{ .{ .tag = sc.SA_Board, .data = @intFromPtr(&at) }, .{} };
    s.ib.GetScreenAttrs(screen, &ask_board);
    return if (at != 0) @ptrFromInt(at) else null;
}

/// The line the requester starts on: the mode it was answered with or the
/// tags name, on that board or else the board of its screen; else the
/// mode that board is in; else the first line.
fn startLine(s: *Session, screen: *intuition.Screen) ?*Line {
    const board = s.r.mode_board orelse boardOf(s, screen);
    var in_use: ?*Line = null;
    var node = s.lines.first();
    while (node) |it| : (node = it.next()) {
        const line: *Line = @fieldParentPtr("node", it);
        if (line.board != board) continue;
        if (s.r.mode_id != 0 and line.mode.id == s.r.mode_id) return line;
        if (line.mode.flags & rtg.modes.RTGMF_CURRENT != 0) in_use = line;
    }
    if (in_use) |line| return line;
    const first = s.lines.first() orelse return null;
    return @fieldParentPtr("node", first);
}

// --- the window -------------------------------------------------------------

fn makeButton(s: *Session, text: [*:0]const u8, id: usize) ?*Object {
    return s.ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        .{ .tag = gc.GA_Text, .data = @intFromPtr(text) },
        .{ .tag = gc.GA_ID, .data = id },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{},
    });
}

/// How wide the widest line and the widest thing the line under the list
/// says are, in the screen's font.
fn widestText(s: *Session, screen: *intuition.Screen) i32 {
    const dri = s.ib.GetScreenDrawInfo(screen);
    defer s.ib.FreeScreenDrawInfo(screen, dri);
    const font = dri.font orelse return 0;
    var widest: i32 = 0;
    var about: [160]u8 = undefined;
    var node = s.lines.first();
    while (node) |it| : (node = it.next()) {
        const line: *Line = @fieldParentPtr("node", it);
        const run = intuition.text.plainRun(@ptrCast(&line.text), font);
        widest = @max(widest, s.ib.IntuiTextLength(&run) + 24);
        describe(s, line, &about);
        const said = intuition.text.plainRun(@ptrCast(&about), font);
        widest = @max(widest, s.ib.IntuiTextLength(&said));
    }
    return widest;
}

/// The window object and everything in it. False with nothing made.
fn build(s: *Session, screen: *intuition.Screen) bool {
    const r = s.r;
    const ib = s.ib;
    const ignore = utility.TAG_IGNORE;
    const modes = ib.NewObjectTagList(null, lv.LISTVIEW_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_MODES },
        .{ .tag = lv.LISTVIEW_ShowSelected, .data = 1 },
        .{},
    });
    const about = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_ABOUT },
        .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&s.about) },
        .{ .tag = tx.TEXT_Clipped, .data = 1 },
        .{},
    });
    const ok = makeButton(s, r.words.positive orelse "_Ok", ID_OK);
    const cancel = makeButton(s, r.words.negative orelse "_Cancel", ID_CANCEL);
    const buttons = if (ok != null and cancel != null)
        ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_HORIZ },
            .{ .tag = lg.LAYOUTA_Spacing, .data = 6 },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(ok) },
            .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(cancel) },
            .{},
        })
    else
        null;
    const layout = if (modes != null and about != null and buttons != null) ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Margin, .data = 6 },
        .{ .tag = lg.LAYOUTA_Spacing, .data = 4 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(modes) },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(about) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(buttons) },
        .{ .tag = lg.CHILDA_WeightHeight, .data = 0 },
        .{},
    }) else null;
    const made = layout orelse {
        // A child a group took is that group's to dispose of.
        if (buttons) |group| ib.DisposeObject(group) else {
            for ([_]?*Object{ ok, cancel }) |part| ib.DisposeObject(part);
        }
        ib.DisposeObject(about);
        ib.DisposeObject(modes);
        return false;
    };

    var nominal = gc.GpDomain{ .which = gc.GDOMAIN_NOMINAL };
    _ = ib.SendMessage(made, @ptrCast(&nominal));
    // Wide enough for the widest line beside the list's scroller and for
    // what the line under it says, inside the margins; tall enough for a
    // dozen lines.
    const wide = @max(nominal.domain.width + 120, widestText(s, screen) + 48);
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr(r.words.title orelse "Pick a screen mode") },
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_InnerWidth, .data = @intCast(@max(if (r.box.width > 0) r.box.width else wide, 1)) },
        .{ .tag = wn.WA_InnerHeight, .data = @intCast(@max(if (r.box.height > 0) r.box.height else nominal.domain.height + 120, 1)) },
        .{ .tag = if (r.box.left >= 0) wn.WA_Left else ignore, .data = @intCast(@max(r.box.left, 0)) },
        .{ .tag = if (r.box.top >= 0) wn.WA_Top else ignore, .data = @intCast(@max(r.box.top, 0)) },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        // The cursor keys are the requester's own.
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_RAWKEY },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(made) },
        .{},
    }) orelse {
        ib.DisposeObject(made);
        return false;
    };
    s.object = object;
    s.modes_gadget = modes.?;
    s.about_gadget = about.?;
    return true;
}

// --- the Control menu -------------------------------------------------------

/// The Control menu: the mode before and after, the one it started on,
/// and what the buttons do.
const control_menu = [_]menus.NewMenu{
    .{ .type = menus.NM_TITLE, .label = "Control" },
    .{ .type = menus.NM_ITEM, .label = "Last Mode", .comm_key = "L" },
    .{ .type = menus.NM_ITEM, .label = "Next Mode", .comm_key = "N" },
    .{ .type = menus.NM_ITEM, .label = "Restore", .comm_key = "R" },
    .{ .type = menus.NM_ITEM, .label = menus.NM_BARLABEL },
    .{ .type = menus.NM_ITEM, .label = "Cancel" },
    .{ .type = menus.NM_ITEM, .label = "Ok" },
    .{ .type = menus.NM_END },
};

/// The menu made and put on the window. A requester without one is a
/// requester with fewer ways to do the same things, so a failure here is
/// not a failure of the request.
fn addMenu(s: *Session, screen: *intuition.Screen) void {
    const menu = s.ib.CreateMenusA(&control_menu, null) orelse return;
    if (!s.ib.LayoutMenusA(menu, screen, null)) {
        s.ib.FreeMenus(menu);
        return;
    }
    if (!s.ib.SetMenuStrip(s.window, menu)) {
        s.ib.FreeMenus(menu);
        return;
    }
    s.menu = menu;
}

fn dropMenu(s: *Session) void {
    const menu = s.menu orelse return;
    s.ib.ClearMenuStrip(s.window);
    s.ib.FreeMenus(menu);
    s.menu = null;
}

// --- the loop ---------------------------------------------------------------

/// `line` the one picked, and what the line under the list says.
fn pick(s: *Session, line: ?*Line) void {
    s.picked = line;
    if (line) |one| describe(s, one, &s.about) else s.about[0] = 0;
    const tags = [_]TagItem{ .{ .tag = tx.TEXT_Text, .data = @intFromPtr(&s.about) }, .{} };
    _ = s.ib.SetGadgetAttrsTagList(s.about_gadget, s.window, &tags);
}

/// `line` picked and shown in the list.
fn goTo(s: *Session, line: *Line) void {
    const at = indexOf(s, line);
    const tags = [_]TagItem{
        .{ .tag = lv.LISTVIEW_Selected, .data = at },
        .{ .tag = lv.LISTVIEW_MakeVisible, .data = at },
        .{},
    };
    _ = s.ib.SetGadgetAttrsTagList(s.modes_gadget, s.window, &tags);
    pick(s, line);
}

/// The node before `node` on its list, null for the first: the head
/// sentinel's own `pred` is null.
fn before(node: *exec.Node) ?*exec.Node {
    const pred = node.pred orelse return null;
    return if (pred.pred == null) null else pred;
}

/// The line before or after the one picked; from none, the last or the
/// first.
fn step(s: *Session, back: bool) void {
    const next = if (s.picked) |line|
        (if (back) before(&line.node) else line.node.next())
    else if (back) s.lines.last() else s.lines.first();
    const node = next orelse return;
    goTo(s, @fieldParentPtr("node", node));
}

/// The picked mode as the answer, if one is picked. True when it is.
fn answer(s: *Session) bool {
    if (s.picked == null) return false;
    s.answered = true;
    return true;
}

/// One word from the window acted on. False when the requester is done.
fn act(s: *Session, word: usize, code: u32) bool {
    switch (word & wc.WMHI_CLASSMASK) {
        wc.WMHI_CLOSEWINDOW => return false,
        wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
            ID_MODES => {
                pick(s, lineAt(s, code & ~lv.LISTVIEW_DOUBLE));
                // A second press on a line is the answer.
                if (code & lv.LISTVIEW_DOUBLE != 0 and answer(s)) return false;
            },
            ID_OK => if (answer(s)) return false,
            ID_CANCEL => return false,
            else => {},
        },
        wc.WMHI_MENUPICK => {
            const number: u32 = @truncate(word & wc.WMHI_MENUMASK);
            if (number == menus.MENUNULL) return true;
            switch (menus.ITEMNUM(number)) {
                ITEM_LAST => step(s, true),
                ITEM_NEXT => step(s, false),
                ITEM_RESTORE => if (s.started) |line| goTo(s, line),
                ITEM_CANCEL => return false,
                ITEM_OK => if (answer(s)) return false,
                else => {},
            }
        },
        wc.WMHI_RAWKEY => switch (word & wc.WMHI_KEYMASK) {
            KEY_UP => step(s, true),
            KEY_DOWN => step(s, false),
            else => {},
        },
        wc.WMHI_VANILLAKEY => switch (word & wc.WMHI_KEYMASK) {
            CHAR_RETURN => if (answer(s)) return false,
            CHAR_ESC => return false,
            else => {},
        },
        else => {},
    }
    return true;
}

// --- the whole thing --------------------------------------------------------

/// A screen mode requester put up and answered.
pub fn ask(ab: *AslBase, r: *Requester) bool {
    const block = ab.sys_base.AllocVec(@sizeOf(Session), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse return false;
    defer ab.sys_base.FreeVec(block);
    const s: *Session = @ptrCast(@alignCast(block));
    s.* = .{
        .r = r,
        .sys = ab.sys_base,
        .ib = ab.intuition_base,
        .ub = ab.utility_base,
    };
    s.lines.init(.unknown);
    const rtg_lib = s.sys.OpenLibrary(rtg.RTGNAME, rtg.RTG_VERSION) orelse return false;
    defer s.sys.CloseLibrary(rtg_lib);
    s.rb = @ptrCast(rtg_lib);
    defer if (s.line_block) |lines| s.sys.FreeVec(@ptrCast(lines));
    if (!readModes(s)) return false;

    const named: ?[*:0]const u8 = if (r.where.window != null or r.where.screen != null) null else r.where.pub_screen;
    const parent_screen: ?*intuition.Screen = if (r.where.window) |w| blk: {
        var at: usize = 0;
        const ask_screen = [_]TagItem{ .{ .tag = wn.WA_Screen, .data = @intFromPtr(&at) }, .{} };
        s.ib.GetWindowAttrs(w, &ask_screen);
        break :blk if (at != 0) @ptrFromInt(at) else null;
    } else null;
    const given: ?*intuition.Screen = parent_screen orelse r.where.screen;
    const screen: *intuition.Screen = given orelse
        (s.ib.LockPubScreen(named) orelse s.ib.LockPubScreen(null) orelse return false);
    defer if (given == null) s.ib.UnlockPubScreen(null, screen);

    s.started = startLine(s, screen);
    if (!build(s, screen)) return false;
    defer s.ib.DisposeObject(s.object);

    var open = wc.WmOpen{};
    if (s.ib.SendMessage(s.object, @ptrCast(&open)) == 0) return false;
    var window_at: usize = 0;
    _ = s.ib.GetAttr(wc.WINDOWA_Window, s.object, &window_at);
    s.window = @ptrFromInt(window_at);
    addMenu(s, screen);
    defer dropMenu(s);

    const parent = if (r.where.sleep != 0) r.where.window else null;
    if (parent) |w| {
        const busy = [_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} };
        s.ib.SetWindowPointerA(w, &busy);
    }
    defer if (parent) |w| {
        const awake = [_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 0 }, .{} };
        s.ib.SetWindowPointerA(w, &awake);
    };

    const attach = [_]TagItem{ .{ .tag = lv.LISTVIEW_Labels, .data = @intFromPtr(&s.lines) }, .{} };
    _ = s.ib.SetGadgetAttrsTagList(s.modes_gadget, s.window, &attach);
    if (s.started) |line| goTo(s, line);

    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    loop: while (true) {
        while (true) {
            const word = s.ib.SendMessage(s.object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            if (!act(s, word, code)) break :loop;
        }
        const got = s.ib.WaitIMsg(s.window, exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) break;
    }

    // Where it was left, and what it was answered with.
    var box: [4]usize = @splat(0);
    const ask_box = [_]TagItem{
        .{ .tag = wn.WA_Left, .data = @intFromPtr(&box[0]) },
        .{ .tag = wn.WA_Top, .data = @intFromPtr(&box[1]) },
        .{ .tag = wn.WA_Width, .data = @intFromPtr(&box[2]) },
        .{ .tag = wn.WA_Height, .data = @intFromPtr(&box[3]) },
        .{},
    };
    s.ib.GetWindowAttrs(s.window, &ask_box);
    r.box.left = @bitCast(@as(u32, @truncate(box[0])));
    r.box.top = @bitCast(@as(u32, @truncate(box[1])));
    r.box.width = @bitCast(@as(u32, @truncate(box[2])));
    r.box.height = @bitCast(@as(u32, @truncate(box[3])));
    r.public.mode.left_edge = r.box.left;
    r.public.mode.top_edge = r.box.top;
    r.public.mode.width = r.box.width;
    r.public.mode.height = r.box.height;
    if (s.answered) {
        const line = s.picked.?;
        r.mode_board = line.board;
        r.mode_id = line.mode.id;
        r.public.mode.board = line.board;
        r.public.mode.mode_id = line.mode.id;
        r.public.mode.display_width = line.mode.width;
        r.public.mode.display_height = line.mode.height;
        r.public.mode.display_depth = depthOf(line.mode.format);
    }
    const detach = [_]TagItem{ .{ .tag = lv.LISTVIEW_Labels, .data = lv.LISTVIEW_DETACH }, .{} };
    _ = s.ib.SetGadgetAttrsTagList(s.modes_gadget, s.window, &detach);
    return s.answered;
}
