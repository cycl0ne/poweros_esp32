// SPDX-License-Identifier: MIT
//! Dashboard: the machine at a glance, in a window - its processor, the
//! machine itself, the load over time, the memory, the temperatures and
//! fans, the network and the drives, each on a card of its own.
//!
//!   Dashboard [INTERVAL <seconds>]
//!
//! **The figures** (`looks.zig`) are read again every INTERVAL seconds,
//! one by default, from what the system has: exec's time in tasks of
//! each core and its memory by who holds it, platform.resource's
//! processor, its speed and the energy it draws, thermal.resource's
//! sensors and fans, bsdsocket.library's interfaces, and the machine as
//! its firmware names it (expansion.library's system tags). The drives
//! are asked on a process of their own every tenth look (`drives.zig`),
//! so a handler that is slow to answer never holds the window.
//!
//! **The picture** (`view.zig`) is drawn anew at every look, and when a
//! sizing of the window ends; while the size gadget is held, the last
//! picture is shown stretched. A click on the line under the drives,
//! while not all of them have room, shows the next of them at once.
//!
//! The close gadget, Project/Quit or Ctrl-C end it.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const locale = sdk.locale;
const motion = sdk.motion;
const utility = sdk.utility;
const vector = sdk.vector;
const diskfont = sdk.diskfont;
const bsd = sdk.bsdsocket;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const UtilityBase = sdk.interface.utility.UtilityBase;
const VectorBase = sdk.interface.vector.VectorBase;
const MotionBase = sdk.interface.motion.MotionBase;
const TagItem = utility.TagItem;
const Object = intuition.Object;
const rdargs = dos.rdargs;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const sc = intuition.screens;
const mn = intuition.menus;
const classusr = intuition.classusr;
const ie = sdk.devices.inputevent;
const cv = sdk.gadgets.canvas;
const strings = @import("strings");
const Id = strings.Id;
const Text = locale.Strings(strings);
const looks_file = @import("looks.zig");
const drives_file = @import("drives.zig");
const view_file = @import("view.zig");
const Looks = looks_file.Looks;
const Drives = drives_file.Drives;
const Walker = drives_file.Walker;
const View = view_file.View;

pub const COMMAND_NAME = "Dashboard";
const VERSION = "1.1";
const DATE = "30.11.2026";
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;
const ABOUT_VERSION = COMMAND_NAME ++ " " ++ VERSION ++ " (" ++ DATE ++ ")";

const template = "INTERVAL/K/N";
const arg_interval = 0;
const arg_count = 1;

/// The seconds between looks, as INTERVAL may give them.
const interval_default = 1;
const interval_most = 60;
/// Every how many looks the drives are asked.
const drives_every = 10;

/// The picture's size as the window opens, when the screen has room.
const start_width = 1000;
const start_height = 660;

const ID_CANVAS = 1;

// --- the menus ------------------------------------------------------------------------

const MENU_PROJECT = 0;
const ITEM_ABOUT = 0;
const ITEM_QUIT = 2;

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
};

// --- the program ----------------------------------------------------------------------

const App = struct {
    sys: *ExecBase,
    ib: *IntuitionBase,
    text: *const Text,
    window: *intuition.Window,
    view: *View,
    walker: *Walker,
    menu: ?*intuition.Menu = null,
    looks: Looks,
    drives: Drives = .{},
    /// The size gadget is held: the picture is shown stretched, not drawn.
    sizing: bool = false,

    fn makeMenus(app: *App, screen: *intuition.Screen) void {
        var table: [menu_table.len + 1]mn.NewMenu = undefined;
        for (menu_table, 0..) |entry, at| {
            table[at] = entry.menu;
            if (entry.text) |id| table[at].label = app.text.get(id);
        }
        table[menu_table.len] = .{};
        const made = app.ib.CreateMenusA(&table, null) orelse return;
        if (!app.ib.LayoutMenusA(made, screen, null) or !app.ib.SetMenuStrip(app.window, made)) {
            app.ib.FreeMenus(made);
            return;
        }
        app.menu = made;
    }

    fn dropMenus(app: *App) void {
        const made = app.menu orelse return;
        app.ib.ClearMenuStrip(app.window);
        app.ib.FreeMenus(made);
        app.menu = null;
    }

    /// The items picked, one after another; false for Quit.
    fn chosen(app: *App, first: u32) bool {
        var number = first;
        while (number != mn.MENUNULL) {
            const item = app.ib.ItemAddress(app.menu, number) orelse break;
            if (mn.MENUNUM(number) == MENU_PROJECT) switch (mn.ITEMNUM(number)) {
                ITEM_ABOUT => app.about(),
                ITEM_QUIT => return false,
                else => {},
            };
            number = item.next_select;
        }
        return true;
    }

    fn about(app: *App) void {
        const easy = intuition.EasyStruct{
            .title = app.text.get(.MSG_ABOUT_TITLE),
            .text_format = app.text.get(.MSG_ABOUT),
            .gadget_format = app.text.get(.MSG_OK),
        };
        comptime exec.checkFormat(strings.builtin(.MSG_ABOUT), @TypeOf(.{@as([*:0]const u8, ABOUT_VERSION)}));
        const stream = exec.fmtStream(.{@as([*:0]const u8, ABOUT_VERSION)});
        _ = app.ib.EasyRequestArgs(app.window, &easy, null, &stream);
    }

    fn draw(app: *App) void {
        if (app.sizing) return;
        app.view.show(&app.looks, &app.drives);
    }
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);
    var text = Text.open(sys);
    defer text.close();

    var argv: [arg_count]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);
    var interval: u32 = interval_default;
    if (rdargs.number(argv[arg_interval])) |given| interval = @intCast(@min(@max(given, 1), interval_most));

    // What the window needs; diskfont.library and bsdsocket.library it
    // does without, writing in the screen's font and showing no network.
    var libraries: [6]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    const wanted = [_][*:0]const u8{ intuition.INTUITIONNAME, graphics.GRAPHICSNAME, utility.UTILITYNAME, vector.VECTORNAME, motion.MOTIONNAME, cv.CANVAS_LIBRARY };
    for (wanted, 0..) |name, at| {
        libraries[at] = sys.OpenLibrary(name, 0) orelse {
            _ = text.printf(dl, .MSG_NOLIBRARY, .{ @as([*:0]const u8, COMMAND_NAME), name });
            return dos.RETURN_FAIL;
        };
    }
    const ib: *IntuitionBase = @ptrCast(libraries[0].?);
    const gb: *GraphicsBase = @ptrCast(libraries[1].?);
    const ub: *UtilityBase = @ptrCast(libraries[2].?);
    const vb: *VectorBase = @ptrCast(libraries[3].?);
    const motion_base: *MotionBase = @ptrCast(libraries[4].?);
    const diskfont_lib = sys.OpenLibrary(diskfont.DISKFONTNAME, 0);
    defer if (diskfont_lib) |lib| sys.CloseLibrary(lib);
    const socket_lib = sys.OpenLibrary(bsd.SOCKETNAME, 1);
    defer if (socket_lib) |lib| sys.CloseLibrary(lib);

    const screen = ib.LockPubScreen(null) orelse {
        _ = text.printf(dl, .MSG_NOWINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer ib.UnlockPubScreen(null, screen);
    const draw_info = ib.GetScreenDrawInfo(screen);
    defer ib.FreeScreenDrawInfo(screen, draw_info);
    var screen_width: usize = 0;
    var screen_height: usize = 0;
    ib.GetScreenAttrs(screen, &[_]TagItem{
        .{ .tag = sc.SA_Width, .data = @intFromPtr(&screen_width) },
        .{ .tag = sc.SA_Height, .data = @intFromPtr(&screen_height) },
        .{},
    });
    // Room for the window's borders and the screen's bar.
    const picture_width: usize = @min(start_width, @max(screen_width, 400) - 24);
    const picture_height: usize = @min(start_height, @max(screen_height, 300) - 64);

    // --- the window -------------------------------------------------------
    const canvas = ib.NewObjectTagList(null, cv.CANVAS_CLASS, &[_]TagItem{
        .{ .tag = gc.GA_ID, .data = ID_CANVAS },
        .{ .tag = gc.GA_RelVerify, .data = 1 },
        .{ .tag = cv.CANVAS_Width, .data = picture_width },
        .{ .tag = cv.CANVAS_Height, .data = picture_height },
        .{},
    }) orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    const layout = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        .{ .tag = lg.LAYOUTA_Orientation, .data = lg.LORIENT_VERT },
        .{ .tag = lg.LAYOUTA_AddChild, .data = @intFromPtr(canvas) },
        .{},
    }) orelse {
        ib.DisposeObject(canvas);
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        .{ .tag = wn.WA_Title, .data = @intFromPtr(text.get(.MSG_WINDOW_TITLE)) },
        .{ .tag = wn.WA_ScreenTitle, .data = @intFromPtr(SCREEN_TITLE) },
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_AutoAdjust, .data = 1 },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_NEWSIZE | wn.IDCMP_MENUPICK },
        .{ .tag = wc.WINDOWA_Layout, .data = @intFromPtr(layout) },
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer ib.DisposeObject(object);

    // The program's state, the picture's and the drives' walker.
    const memory = sys.AllocVec(@sizeOf(App) + @sizeOf(View), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const walker = Walker.start(sys, dl) orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer walker.free();
    const path = vb.CreatePath() orelse {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };

    var open = wc.WmOpen{};
    if (ib.SendMessage(object, @ptrCast(&open)) == 0) {
        vb.DisposePath(path);
        _ = text.printf(dl, .MSG_NOWINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    }
    var window_pointer: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, object, &window_pointer);
    const window: *intuition.Window = @ptrFromInt(window_pointer);

    const bytes: [*]u8 = @ptrCast(memory);
    const view: *View = @ptrCast(@alignCast(bytes + @sizeOf(App)));
    view.* = .{
        .sys = sys,
        .gb = gb,
        .ib = ib,
        .vb = vb,
        .dfb = @ptrCast(diskfont_lib),
        .text = &text,
        .gadget = canvas,
        .window = window,
        .screen_font = draw_info.font,
        .path = path,
    };
    defer view.free();
    if (text.locale) |loc| {
        view.point = loc.decimal_point[0..lengthOf(loc.decimal_point)];
        view.fahrenheit = loc.measuring_system == locale.MS_AMERICAN;
    }
    const app: *App = @ptrCast(@alignCast(memory));
    app.* = .{
        .sys = sys,
        .ib = ib,
        .text = &text,
        .window = window,
        .view = view,
        .walker = walker,
        .looks = .{ .sys = sys, .ub = ub, .sb = @ptrCast(socket_lib) },
    };
    if (!app.looks.begin()) {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    }
    defer app.looks.free();
    app.makeMenus(screen);
    defer app.dropMenus();
    if (!view.fit()) {
        _ = text.printf(dl, .MSG_NOMEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    }
    walker.ask();
    app.draw();

    // A look every INTERVAL seconds.
    const bit = sys.AllocSignal(-1);
    if (bit < 0) return dos.RETURN_FAIL;
    defer sys.FreeSignal(bit);
    const tick = motion_base.CreateTimerTagList(&[_]TagItem{
        .{ .tag = motion.TIMER_Period, .data = interval * 1000 },
        .{ .tag = motion.TIMER_Repeat, .data = motion.TIMER_FOREVER },
        .{ .tag = motion.TIMER_Signal, .data = @intCast(bit) },
        .{},
    }) orelse return dos.RETURN_FAIL;
    defer motion_base.DeleteTimer(tick);
    motion_base.StartTimer(tick);
    const tick_mask = @as(u32, 1) << @intCast(bit);

    var code_word: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code_word };
    while (true) {
        var window_mask: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_SigMask, object, &window_mask);
        const got = sys.Wait(@as(u32, @intCast(window_mask)) | tick_mask | walker.signal() | exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_OK;
        var changed = false;
        if (got & walker.signal() != 0) {
            walker.take(&app.drives);
            changed = true;
        }
        if (got & tick_mask != 0) {
            app.looks.look();
            if (app.looks.looks % drives_every == 0) walker.ask();
            changed = true;
        }
        var sized = false;
        while (true) {
            const word = ib.SendMessage(object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
                wc.WMHI_NEWSIZE => {
                    sized = true;
                    // The steps of a sizing hold the button; its end not.
                    var qualifier: usize = 0;
                    _ = ib.GetAttr(wc.WINDOWA_Qualifier, object, &qualifier);
                    app.sizing = qualifier & ie.IEQUALIFIER_LEFTBUTTON != 0;
                },
                wc.WMHI_MENUPICK => {
                    const number: u32 = @truncate(word & wc.WMHI_MENUMASK);
                    if (number != mn.MENUNULL and !app.chosen(number)) return dos.RETURN_OK;
                },
                wc.WMHI_GADGETUP => {
                    if (word & wc.WMHI_GADGETMASK == ID_CANVAS and view.clicked(&app.drives)) changed = true;
                },
                else => {},
            }
        }
        // A sizing's steps show the last picture stretched; the picture
        // is made again once, at the end.
        if (sized and app.sizing) {
            view.stretch();
        } else if (sized) {
            if (!view.fit()) return dos.RETURN_FAIL;
            app.draw();
        } else if (changed) {
            app.draw();
        }
    }
}

fn lengthOf(text: [*:0]const u8) usize {
    var count: usize = 0;
    while (text[count] != 0) count += 1;
    return count;
}
