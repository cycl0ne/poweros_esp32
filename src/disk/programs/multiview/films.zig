// SPDX-License-Identifier: MIT
//! What a page's films ask of MultiView (since 1.17, with html.library
//! 1.65): picture in picture and Download, from the menu of a video's
//! controls.
//!
//! **Picture in picture.** The page calls the program's hook on the
//! process that lays it out; the hook only notes the element and
//! signals MultiView's own task, which opens a window of its own for the
//! film - the window's messages are that task's - as Chrome 159 opens
//! its: a fifth of the screen each way, 284 by 160 at the least and four
//! fifths of it at the most, in the film's shape (since 1.18, its size
//! from `MediaFrameSize`: as wide, and as high as the shape makes it -
//! a 4:3 film on 1920 by 1080 384 by 288), at its bottom right, 2% of
//! what is left in from the edges - the film's box where Chrome's
//! frameless window is, its border round it -; it stays in front of the
//! others and does not take the keyboard. The film is drawn there with
//! `DrawMediaFrame`, scaled with its shape kept and black round it, again
//! as often as that asks - at the film's frame rate while it plays -, by
//! a process of its own (since 1.18), as Chrome's compositor puts a
//! film's pictures into its window apart from the page's main thread:
//! drawn by the task between the page's own work, a picture waited
//! while the task drew the page - a second and more on a machine slow
//! at that - and a window could still show the eighth second of a film
//! that had played out. The window's messages stay the task's. The
//! window is resized as any is, and kept in the film's shape as Chrome
//! keeps its (since 1.18): the side the user drew out the more sets the
//! other. Its close gadget leaves picture in picture - the page pauses
//! the film -, and the page asking it closed closes it: Exit
//! picture-in-picture, another film taking its place, the element gone,
//! the page given back. The film is drawn under a semaphore the hook
//! takes too, so that once the hook has returned from closing it
//! nothing is drawn of a page that may be gone.
//!
//! **Download.** The hook copies the film's address and the name the
//! page suggests and signals the task, which has it saved without
//! waiting for it (download.zig, since 1.18): asked where with a save
//! requester that does not hold the task, fetched on a process of its
//! own with a window that shows how far it has come and stops it.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const intuition = sdk.intuition;
const wn = intuition.windows;
const graphics = sdk.graphics;
const html = sdk.html;
const asl = sdk.asl;
const timer = sdk.devices.timer;
const links = sdk.http.address;
const fetch = @import("fetch.zig");
const download = @import("download.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const AslBase = sdk.interface.asl.AslBase;
const TagItem = utility.TagItem;

/// html.library's revision with picture in picture and Download.
const HTML_REVISION = 65;
/// The longest name a download is suggested.
const name_most = download.name_most;
/// Chrome's least picture in picture window (`kMinWindowSize`).
const least_width = 284;
const least_height = 160;

const TITLE = "Picture in picture";
/// The process that draws the film in its window (since 1.18).
const PAINTER_NAME = "MultiView picture in picture";
/// What drawing a picture into a window takes: the film's object
/// scaling it, as on MultiView's own task.
const painter_stack = 2 * dos.CLI_DEFAULT_STACK;

fn painterEntry(sys: *ExecBase) callconv(.c) void {
    const films: *Films = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    films.paint();
}

pub const Films = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    al: *AslBase,
    screen: *intuition.Screen,
    task: *exec.Task,
    html_lib: ?*exec.Library = null,
    graphics_lib: ?*exec.Library = null,
    /// The signal the hooks wake the task with; -1 for none, and then
    /// no hooks are given.
    signal: i8 = -1,
    /// Held by the hooks as they change what is asked, and by the task
    /// as it draws.
    lock: exec.SignalSemaphore = undefined,
    pip_hook: html.PictureInPictureHook = .{ .function = pictureAsked },
    download_hook: html.DownloadHook = .{ .function = downloadAsked },

    // What the hooks ask, under `lock`.

    /// The page and the video in picture in picture; null for none.
    page: ?*html.Page = null,
    node: ?*const html.Node = null,
    /// How many times the hook has been called: what the painter found
    /// gone is forgotten only where nothing has been asked since.
    picture_asks: u32 = 0,
    /// A download asked for, its address and the name suggested; a
    /// `data:` address longer than a location is copied apart (`data`,
    /// from `AllocVec`, its length in `data_len`), however long.
    asked: bool = false,
    address: [links.location_most + 1]u8 = @splat(0),
    name: [name_most + 1]u8 = @splat(0),
    data: ?[*]u8 = null,
    data_len: usize = 0,

    // The task's own.

    /// The film's window, and the element it was opened for.
    window: ?*intuition.Window = null,
    shown: ?*const html.Node = null,
    /// The process drawing the film in the window (since 1.18) while it
    /// is open, and the port it says it has ended to.
    painter: ?*exec.Task = null,
    painter_port: ?*exec.MsgPort = null,
    painter_ended: exec.Message = .{},
    // Between the task and the painter, under `lock`.
    /// The painter told to end.
    painter_quit: bool = false,
    /// All of the window to be drawn: black first.
    painter_whole: bool = false,
    /// The page said the element is no longer in picture in picture,
    /// with the hook called `painter_gone_at` times then.
    painter_gone: bool = false,
    painter_gone_at: u32 = 0,
    /// The film's shape the window keeps (`MediaFrameSize`, since 1.18):
    /// its natural size, null where it is not known; the film's box as
    /// the window last had it, and whether this task has just resized it
    /// to that shape.
    shape: ?[2]u32 = null,
    inner: [2]i32 = .{ 0, 0 },
    reshaped: bool = false,
    /// The downloads, asked where, saving, or saying why they failed.
    downloads: download.Downloads = undefined,

    /// Ready, on MultiView's own task: html.library and graphics.library
    /// opened where they are there to draw films with.
    pub fn begin(films: *Films, sys: *ExecBase, dl: *DosBase, ib: *IntuitionBase, al: *AslBase, screen: *intuition.Screen) void {
        films.* = .{ .sys = sys, .dl = dl, .ib = ib, .al = al, .screen = screen, .task = sys.FindTask(null).? };
        films.pip_hook.data = films;
        films.download_hook.data = films;
        sys.InitSemaphore(&films.lock);
        films.signal = sys.AllocSignal(-1);
        films.downloads.begin(sys, dl, ib, al, screen, films.woken());
        films.html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION);
        if (films.html_lib) |lib| {
            if (lib.revision < HTML_REVISION and lib.version <= html.HTML_VERSION) {
                sys.CloseLibrary(lib);
                films.html_lib = null;
            }
        }
        films.graphics_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0);
    }

    /// Everything given back, once no page is left to call the hooks.
    pub fn end(films: *Films) void {
        const sys = films.sys;
        films.downloads.end();
        films.close();
        if (films.data) |bytes| sys.FreeVec(bytes);
        films.data = null;
        if (films.painter_port) |port| sys.DeleteMsgPort(port);
        films.painter_port = null;
        if (films.signal >= 0) sys.FreeSignal(films.signal);
        films.signal = -1;
        if (films.html_lib) |lib| sys.CloseLibrary(lib);
        if (films.graphics_lib) |lib| sys.CloseLibrary(lib);
        films.html_lib = null;
        films.graphics_lib = null;
    }

    /// The tags an object is made with for its page's films: the hooks
    /// for picture in picture - where films can be drawn - and Download.
    pub fn tags(films: *Films) [2]TagItem {
        const wakes = films.signal >= 0;
        const draws = wakes and films.html_lib != null and films.graphics_lib != null;
        return .{
            .{ .tag = if (draws) html.HPA_PictureInPicture else utility.TAG_IGNORE, .data = @intFromPtr(&films.pip_hook) },
            .{ .tag = if (wakes) html.HPA_Download else utility.TAG_IGNORE, .data = @intFromPtr(&films.download_hook) },
        };
    }

    fn woken(films: *const Films) u32 {
        return if (films.signal >= 0) @as(u32, 1) << @intCast(films.signal) else 0;
    }

    /// The signals the task waits for for the films: the hooks' - and
    /// the painter's -, the film's window's messages, the downloads'.
    pub fn signals(films: *const Films) u32 {
        var mask = films.woken() | films.downloads.signals();
        if (films.window) |window| mask |= portOf(films.ib, window).sigMask();
        return mask;
    }

    /// What the signals `got` say done, on the task: the film's window's
    /// messages, what the hooks and the painter asked, the downloads'
    /// news. `window` is MultiView's; `web` the session's, whose name for
    /// the program a download's client gives. Not inlined: a download's
    /// names are on its stack, not on that of MultiView's loop, which
    /// stays under 4 KiB.
    pub noinline fn handle(films: *Films, got: u32, window: *intuition.Window, web: *fetch.Web) void {
        _ = window;
        if (films.window) |own| {
            if (got & portOf(films.ib, own).sigMask() != 0) films.messages();
        }
        if (got & films.woken() != 0) {
            films.follow();
            films.takeAsked(web);
        }
        films.downloads.handle(got);
    }

    // --- picture in picture ----------------------------------------------------

    /// The page's hook: the element noted - or, closed, forgotten - and
    /// the task woken to open or close the window. Once it has returned
    /// from closing, nothing more is drawn of the page.
    fn pictureAsked(hook: *const html.PictureInPictureHook, page: *html.Page, node: *const html.Node, opened: bool) callconv(.c) bool {
        const films: *Films = @ptrCast(@alignCast(hook.data.?));
        films.sys.ObtainSemaphore(&films.lock);
        if (opened) {
            films.page = page;
            films.node = node;
        } else if (films.page == page and films.node == node) {
            films.page = null;
            films.node = null;
        }
        films.picture_asks +%= 1;
        films.sys.ReleaseSemaphore(&films.lock);
        films.sys.Signal(films.task, films.woken());
        return true;
    }

    /// The window as the page asks: opened for the element in picture in
    /// picture - again for another one -, closed for none.
    fn follow(films: *Films) void {
        films.sys.ObtainSemaphore(&films.lock);
        // The painter found the element out of picture in picture: it is
        // forgotten, and its window closed - unless the page has asked
        // again since, as it does to leave one element for another, or to
        // leave and enter again: then what it asked holds.
        var asked_since = false;
        if (films.painter_gone) {
            films.painter_gone = false;
            if (films.painter_gone_at == films.picture_asks) {
                films.page = null;
                films.node = null;
            } else asked_since = true;
        }
        const node = films.node;
        films.sys.ReleaseSemaphore(&films.lock);
        const in = node orelse {
            films.close();
            return;
        };
        if (films.window != null and films.shown == in) {
            // The painter, which stopped on what it found, set going again.
            if (asked_since) films.repaint();
            return;
        }
        films.close();
        if (!films.open()) {
            films.leave();
            return;
        }
        films.shown = in;
        if (!films.startPainter()) {
            films.leave();
            films.close();
        }
    }

    /// The film's window opened as Chrome opens its; false where it
    /// could not be.
    fn open(films: *Films) bool {
        const ib = films.ib;
        var width: usize = 0;
        var height: usize = 0;
        var bar: usize = 0;
        ib.GetScreenAttrs(films.screen, &[_]TagItem{
            .{ .tag = intuition.screens.SA_Width, .data = @intFromPtr(&width) },
            .{ .tag = intuition.screens.SA_Height, .data = @intFromPtr(&height) },
            .{ .tag = intuition.screens.SA_BarHeight, .data = @intFromPtr(&bar) },
            .{},
        });
        // The screen below its title bar is what windows have.
        const top: i32 = @intCast(@min(bar + 1, height));
        const screen_w: i32 = @intCast(@min(width, 1 << 16));
        const screen_h: i32 = @intCast(@min(height, 1 << 16));
        films.shape = films.naturalSize();
        const box = placed(screen_w, screen_h, top, films.shape);
        const window = ib.OpenWindowTagList(&[_]TagItem{
            .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(films.screen) },
            .{ .tag = wn.WA_Title, .data = @intFromPtr(TITLE) },
            .{ .tag = wn.WA_InnerWidth, .data = @intCast(box.width) },
            .{ .tag = wn.WA_InnerHeight, .data = @intCast(box.height) },
            .{ .tag = wn.WA_GimmeZeroZero, .data = 1 },
            .{ .tag = wn.WA_CloseGadget, .data = 1 },
            .{ .tag = wn.WA_DragBar, .data = 1 },
            .{ .tag = wn.WA_DepthGadget, .data = 1 },
            .{ .tag = wn.WA_SizeGadget, .data = 1 },
            .{ .tag = wn.WA_StayInFront, .data = 1 },
            .{ .tag = wn.WA_AutoAdjust, .data = 1 },
            .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW | wn.IDCMP_NEWSIZE | wn.IDCMP_REFRESHWINDOW },
            .{},
        }) orelse return false;
        // Its border known now, the film's box put where Chrome puts
        // its window - which has none -, the border round it, and kept
        // between its least and most.
        const outer_w = windowAttr(ib, window, wn.WA_Width);
        const outer_h = windowAttr(ib, window, wn.WA_Height);
        const extra_w = outer_w - box.width;
        const extra_h = outer_h - box.height;
        const left = std.math.clamp(box.left - windowAttr(ib, window, wn.WA_BorderLeft), 0, @max(screen_w - outer_w, 0));
        const upper = std.math.clamp(box.top - windowAttr(ib, window, wn.WA_BorderTop), top, @max(screen_h - outer_h, top));
        ib.ChangeWindowBox(window, left, upper, outer_w, outer_h);
        _ = ib.WindowLimits(window, least_width + extra_w, least_height + extra_h, box.most_width + extra_w, box.most_height + extra_h);
        films.window = window;
        films.inner = .{ box.width, box.height };
        films.reshaped = false;
        return true;
    }

    /// The natural size of the film in picture in picture, where
    /// html.library says it (`MediaFrameSize`, 1.66).
    fn naturalSize(films: *Films) ?[2]u32 {
        const hb = films.htmlBase() orelse return null;
        const lib = films.html_lib.?;
        if (@as(isize, lib.neg_size) < -sdk.interface.html.LVO.MediaFrameSize) return null;
        var size: ?[2]u32 = null;
        films.sys.ObtainSemaphore(&films.lock);
        if (films.page) |page| {
            var w: u32 = 0;
            var h: u32 = 0;
            if (hb.MediaFrameSize(page, films.node.?, &w, &h)) size = .{ w, h };
        }
        films.sys.ReleaseSemaphore(&films.lock);
        return size;
    }

    /// The window resized by the user put back into the film's shape, as
    /// Chrome keeps its (`SizeRectToAspectRatio`): the side drawn out the
    /// more - for the bigger part of what it was - sets the other, its
    /// top left where it is. Once: the size this task asked for, or what
    /// intuition made of it, is taken as it comes.
    fn keepShape(films: *Films, window: *intuition.Window) void {
        const ib = films.ib;
        const w = windowAttr(ib, window, wn.WA_InnerWidth);
        const h = windowAttr(ib, window, wn.WA_InnerHeight);
        const was = films.inner;
        films.inner = .{ w, h };
        if (films.reshaped) {
            films.reshaped = false;
            return;
        }
        const shape = films.shape orelse return;
        const limits = limitsOf(ib, films.screen);
        const sized = shaped(widthLeads(was, .{ w, h }), aspectOf(shape), w, h, limits);
        if (sized[0] == w and sized[1] == h) return;
        const outer_w = windowAttr(ib, window, wn.WA_Width) - w + sized[0];
        const outer_h = windowAttr(ib, window, wn.WA_Height) - h + sized[1];
        const left = windowAttr(ib, window, wn.WA_Left);
        const upper = windowAttr(ib, window, wn.WA_Top);
        films.reshaped = true;
        ib.ChangeWindowBox(window, @max(@min(left, limits.screen_w - outer_w), 0), @max(@min(upper, limits.screen_h - outer_h), limits.top), outer_w, outer_h);
    }

    /// The window closed, its painter ended first; nothing said to the
    /// page.
    fn close(films: *Films) void {
        films.stopPainter();
        const window = films.window orelse return;
        while (films.ib.GetIMsg(window)) |msg| films.ib.ReplyIMsg(msg);
        films.ib.CloseWindow(window);
        films.window = null;
        films.shown = null;
    }

    /// Picture in picture left by MultiView - its window closed, or not
    /// opened -: the page told, which pauses the film.
    fn leave(films: *Films) void {
        films.sys.ObtainSemaphore(&films.lock);
        if (films.page) |page| {
            if (films.htmlBase()) |hb| _ = hb.DrawMediaFrame(page, films.node.?, null, 0, 0, 0, 0);
        }
        films.page = null;
        films.node = null;
        films.sys.ReleaseSemaphore(&films.lock);
    }

    /// The film's window's messages: closed, it leaves picture in
    /// picture; resized or uncovered, it is drawn again.
    fn messages(films: *Films) void {
        const ib = films.ib;
        const window = films.window orelse return;
        var closed = false;
        var whole = false;
        var resized = false;
        while (ib.GetIMsg(window)) |msg| {
            const class = msg.class;
            switch (class) {
                wn.IDCMP_CLOSEWINDOW => closed = true,
                wn.IDCMP_NEWSIZE => {
                    whole = true;
                    resized = true;
                },
                wn.IDCMP_REFRESHWINDOW => {
                    ib.BeginRefresh(window);
                    ib.EndRefresh(window, true);
                    whole = true;
                },
                else => {},
            }
            ib.ReplyIMsg(msg);
        }
        if (closed) {
            films.leave();
            films.close();
            return;
        }
        if (resized) films.keepShape(window);
        if (whole) films.repaint();
    }

    /// The painter asked to draw all of the window, at once.
    fn repaint(films: *Films) void {
        const sys = films.sys;
        sys.ObtainSemaphore(&films.lock);
        films.painter_whole = true;
        if (films.painter) |task| sys.Signal(task, exec.SIGBREAKF_CTRL_F);
        sys.ReleaseSemaphore(&films.lock);
    }

    // --- the painter -----------------------------------------------------------

    /// The painter started for the window just opened: it draws all of
    /// it first. False where it could not be.
    fn startPainter(films: *Films) bool {
        const sys = films.sys;
        const port = films.painter_port orelse made: {
            const made = sys.CreateMsgPort() orelse return false;
            films.painter_port = made;
            break :made made;
        };
        sys.ObtainSemaphore(&films.lock);
        films.painter_quit = false;
        films.painter_whole = true;
        films.painter_gone = false;
        sys.ReleaseSemaphore(&films.lock);
        films.painter_ended = .{ .reply_port = port, .length = @sizeOf(exec.Message) };
        const made = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&painterEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr(PAINTER_NAME) },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(films) },
            .{ .tag = dos.NP_StackSize, .data = painter_stack },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&films.painter_ended) },
            .{},
        };
        const process = films.dl.CreateNewProc(&made) orelse return false;
        films.painter = &process.task;
        return true;
    }

    /// The painter told to end, and waited for: it draws nothing more
    /// once told - it is told under the lock it draws under - and is
    /// signalled under it too, as it cannot have ended before it has
    /// seen that.
    fn stopPainter(films: *Films) void {
        const sys = films.sys;
        const task = films.painter orelse return;
        sys.ObtainSemaphore(&films.lock);
        films.painter_quit = true;
        sys.Signal(task, exec.SIGBREAKF_CTRL_C);
        sys.ReleaseSemaphore(&films.lock);
        const port = films.painter_port.?;
        ended: while (true) {
            _ = sys.WaitPort(port);
            while (sys.GetMsg(port)) |message| {
                if (message == &films.painter_ended) break :ended;
            }
        }
        films.painter = null;
    }

    /// The painter's round: the film drawn, then drawn again when
    /// `DrawMediaFrame` says - or at once, all of it, when the task asks
    /// (Ctrl-F) - until the task says stop (Ctrl-C). Without a clock it
    /// draws only when asked.
    fn paint(films: *Films) void {
        const sys = films.sys;
        const asked = exec.SIGBREAKF_CTRL_C | exec.SIGBREAKF_CTRL_F;
        var clock: timer.TimeRequest = .{};
        const port = sys.CreateMsgPort();
        defer if (port) |own| sys.DeleteMsgPort(own);
        var timed = false;
        if (port) |own| {
            clock.node.message.reply_port = own;
            clock.node.message.length = @sizeOf(timer.TimeRequest);
            timed = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &clock.node, 0) == 0;
        }
        defer if (timed) sys.CloseDevice(&clock.node);
        while (true) {
            const next = films.drawNow() orelse return;
            if (next == 0 or !timed) {
                _ = sys.Wait(asked);
                continue;
            }
            const due = port.?.sigMask();
            _ = sys.SetSignal(0, due);
            clock.node.command = timer.TR_ADDREQUEST;
            clock.time = .{ .secs = next / 1_000_000, .micro = next % 1_000_000 };
            sys.SendIO(&clock.node);
            _ = sys.Wait(due | asked);
            if (sys.CheckIO(&clock.node) == null) _ = sys.AbortIO(&clock.node);
            _ = sys.WaitIO(&clock.node);
        }
    }

    /// The film drawn once, on the painter - all of the window black
    /// first where the task asked for that -, under the lock the hook
    /// takes: the microseconds to its next picture; 0 where the page
    /// says the element is in picture in picture no more, the task
    /// woken to close the window; null once the task has said stop.
    fn drawNow(films: *Films) ?u32 {
        const sys = films.sys;
        sys.ObtainSemaphore(&films.lock);
        defer sys.ReleaseSemaphore(&films.lock);
        if (films.painter_quit) return null;
        // The task closes the window only once this process has ended.
        const window = films.window orelse return 0;
        const ib = films.ib;
        const rp: *graphics.RastPort = @ptrFromInt(windowWord(ib, window, wn.WA_RastPort));
        const width = windowAttr(ib, window, wn.WA_InnerWidth);
        const height = windowAttr(ib, window, wn.WA_InnerHeight);
        if (films.painter_whole) {
            films.painter_whole = false;
            if (films.graphicsBase()) |gb| {
                gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 0) }, .{} });
                gb.RectFill(rp, &.{ .min_x = 0, .min_y = 0, .max_x = width, .max_y = height });
            }
        }
        var next: u32 = 0;
        if (films.page) |page| {
            if (films.node == films.shown) {
                if (films.htmlBase()) |hb| next = hb.DrawMediaFrame(page, films.node.?, rp, 0, 0, width, height);
            }
        }
        if (next == 0 and !films.painter_gone) {
            films.painter_gone = true;
            films.painter_gone_at = films.picture_asks;
            sys.Signal(films.task, films.woken());
        }
        return next;
    }

    fn htmlBase(films: *const Films) ?*HTMLBase {
        return @ptrCast(films.html_lib);
    }

    fn graphicsBase(films: *const Films) ?*GraphicsBase {
        return @ptrCast(films.graphics_lib);
    }

    // --- Download --------------------------------------------------------------

    /// The page's hook: the address and the name copied, the task woken
    /// to ask where it goes. A `data:` address is copied however long it
    /// is; another too long to be fetched is passed by.
    fn downloadAsked(hook: *const html.DownloadHook, address: [*:0]const u8, name: [*:0]const u8) callconv(.c) void {
        const films: *Films = @ptrCast(@alignCast(hook.data.?));
        const sys = films.sys;
        const where = std.mem.span(address);
        var long: ?[*]u8 = null;
        if (where.len > links.location_most) {
            if (dataBody(where) == null) return;
            long = @ptrCast(sys.AllocVec(where.len, exec.MEMF_ANY) orelse return);
            @memcpy(long.?[0..where.len], where);
        }
        const called = std.mem.span(name);
        sys.ObtainSemaphore(&films.lock);
        if (films.data) |old| sys.FreeVec(old);
        films.data = long;
        films.data_len = if (long != null) where.len else 0;
        if (long == null) @memcpy(films.address[0..where.len], where);
        films.address[if (long == null) where.len else 0] = 0;
        const kept = @min(called.len, name_most);
        @memcpy(films.name[0..kept], called[0..kept]);
        films.name[kept] = 0;
        films.asked = true;
        films.sys.ReleaseSemaphore(&films.lock);
        films.sys.Signal(films.task, films.woken());
    }

    /// A download asked for handed to the downloads, which ask where it
    /// goes and save it without the task waiting for either.
    fn takeAsked(films: *Films, web: *const fetch.Web) void {
        var address: [links.location_most + 1]u8 = undefined;
        var name: [name_most + 1]u8 = undefined;
        films.sys.ObtainSemaphore(&films.lock);
        const asked = films.asked;
        films.asked = false;
        address = films.address;
        name = films.name;
        const data = films.data;
        const data_len = films.data_len;
        films.data = null;
        films.data_len = 0;
        films.sys.ReleaseSemaphore(&films.lock);
        if (!asked) {
            if (data) |bytes| films.sys.FreeVec(bytes);
            return;
        }
        const long: ?[]u8 = if (data) |bytes| bytes[0..data_len] else null;
        films.downloads.start(std.mem.sliceTo(&address, 0), long, std.mem.sliceTo(&name, 0), web.agent);
    }
};

/// Where Chrome 159 opens its picture in picture window on a screen
/// `screen_w` by `screen_h` whose windows have it below `top`, its title
/// bar (`VideoOverlayWindowViews::CalculateAndUpdateWindowBounds`): a
/// fifth of what windows have each way, no less than 284 by 160 and no
/// more than four fifths of it, in the shape of a film of natural size
/// `film` - as wide, and as high as its shape makes it, the edge Chrome
/// sizes from its top left -, at the screen's bottom right, in from its
/// edges by 2% of what it leaves of the screen each way, on average.
/// `left` and `top` are where it begins, `most_` how large it may be
/// made.
pub const Placed = struct { left: i32, top: i32, width: i32, height: i32, most_width: i32, most_height: i32 };

pub fn placed(screen_w: i32, screen_h: i32, top: i32, film: ?[2]u32) Placed {
    const limits = Limits.of(screen_w, screen_h, top);
    var w = std.math.clamp(@divTrunc(screen_w, 5), least_width, limits.most_w);
    var h = std.math.clamp(@divTrunc(screen_h - top, 5), least_height, limits.most_h);
    if (film) |size| {
        const sized = shaped(true, aspectOf(size), w, h, limits);
        w = sized[0];
        h = sized[1];
    }
    // As Chrome works it out: the halving in whole pixels, the 2% of
    // that cut down to whole ones.
    const diff_w = screen_w - w;
    const diff_h = screen_h - h;
    const buffer: i32 = @intFromFloat(@as(f64, @floatFromInt(@divTrunc(diff_w + diff_h, 2))) * 0.02);
    return .{ .left = diff_w - buffer, .top = diff_h - buffer, .width = w, .height = h, .most_width = limits.most_w, .most_height = limits.most_h };
}

/// How large Chrome lets its window be on a screen whose windows have it
/// below `top`: 284 by 160 at the least, four fifths of it at the most
/// (`UpdateMaxSize`).
pub const Limits = struct {
    screen_w: i32,
    screen_h: i32,
    top: i32,
    most_w: i32,
    most_h: i32,

    pub fn of(screen_w: i32, screen_h: i32, top: i32) Limits {
        const work_h = screen_h - top;
        return .{
            .screen_w = screen_w,
            .screen_h = screen_h,
            .top = top,
            .most_w = @max(@as(i32, @intFromFloat(@as(f64, @floatFromInt(screen_w)) * 0.8)), least_width),
            .most_h = @max(@as(i32, @intFromFloat(@as(f64, @floatFromInt(work_h)) * 0.8)), least_height),
        };
    }
};

fn limitsOf(ib: *IntuitionBase, screen: *intuition.Screen) Limits {
    var width: usize = 0;
    var height: usize = 0;
    var bar: usize = 0;
    ib.GetScreenAttrs(screen, &[_]TagItem{
        .{ .tag = intuition.screens.SA_Width, .data = @intFromPtr(&width) },
        .{ .tag = intuition.screens.SA_Height, .data = @intFromPtr(&height) },
        .{ .tag = intuition.screens.SA_BarHeight, .data = @intFromPtr(&bar) },
        .{},
    });
    return Limits.of(@intCast(@min(width, 1 << 16)), @intCast(@min(height, 1 << 16)), @intCast(@min(bar + 1, height)));
}

/// A film's shape, as Chrome takes it: a float's width over height.
pub fn aspectOf(size: [2]u32) f32 {
    if (size[0] == 0 or size[1] == 0) return 1;
    return @as(f32, @floatFromInt(size[0])) / @as(f32, @floatFromInt(size[1]));
}

/// `w` by `h` put into the shape `aspect` as Chrome's
/// `gfx::SizeRectToAspectRatio` does: the width setting the height
/// (`width_leads`, an edge drawn sideways) or the height the width, the
/// one set held between the least and the most and the other set again
/// from it where it is not, both held there at the end.
pub fn shaped(width_leads: bool, aspect: f32, w: i32, h: i32, limits: Limits) [2]i32 {
    var nw = w;
    var nh = h;
    if (width_leads) {
        nh = rounded(@as(f32, @floatFromInt(nw)) / aspect);
        if (nh < least_height or nh > limits.most_h) {
            nh = std.math.clamp(nh, least_height, limits.most_h);
            nw = rounded(@as(f32, @floatFromInt(nh)) * aspect);
        }
    } else {
        nw = rounded(@as(f32, @floatFromInt(nh)) * aspect);
        if (nw < least_width or nw > limits.most_w) {
            nw = std.math.clamp(nw, least_width, limits.most_w);
            nh = rounded(@as(f32, @floatFromInt(nw)) / aspect);
        }
    }
    nw = std.math.clamp(nw, least_width, limits.most_w);
    nh = std.math.clamp(nh, least_height, limits.most_h);
    return .{ nw, nh };
}

/// Whether the user drew the window out more sideways than up or down,
/// each for the part it is of what it was: its width then sets its
/// height.
pub fn widthLeads(was: [2]i32, now: [2]i32) bool {
    const dw: i64 = @abs(now[0] - was[0]);
    const dh: i64 = @abs(now[1] - was[1]);
    return dw * @max(was[1], 1) >= dh * @max(was[0], 1);
}

/// Chrome's `base::ClampRound`: halves away from 0.
fn rounded(x: f32) i32 {
    return @intFromFloat(std.math.clamp(@round(x), -2147483648.0, 2147483520.0));
}

/// What the window says of `attr`, as it says it.
fn windowWord(ib: *IntuitionBase, window: *intuition.Window, attr: utility.Tag) usize {
    var value: usize = 0;
    ib.GetWindowAttrs(window, &[_]TagItem{ .{ .tag = attr, .data = @intFromPtr(&value) }, .{} });
    return value;
}

/// One of the window's numbers.
fn windowAttr(ib: *IntuitionBase, window: *intuition.Window, attr: utility.Tag) i32 {
    return @truncate(@as(isize, @bitCast(windowWord(ib, window, attr))));
}

fn portOf(ib: *IntuitionBase, window: *intuition.Window) *exec.MsgPort {
    return @ptrFromInt(windowWord(ib, window, wn.WA_UserPort));
}

// --- data: addresses -----------------------------------------------------------

const white = " \t\n\r\x0C";

/// Whether `address` is a `data:` address.
pub fn isData(address: []const u8) bool {
    return dataBody(address) != null;
}

/// What follows a `data:` address's first comma, and whether what is
/// before it ends in `;base64`; null for no `data:` address.
fn dataBody(address: []const u8) ?struct { body: []const u8, base64: bool } {
    const trimmed = std.mem.trim(u8, address, white);
    if (trimmed.len < 5 or !std.ascii.eqlIgnoreCase(trimmed[0..5], "data:")) return null;
    const comma = std.mem.indexOfScalarPos(u8, trimmed, 5, ',') orelse return null;
    const head = std.mem.trimEnd(u8, trimmed[5..comma], white);
    const marked = head.len >= 7 and std.ascii.eqlIgnoreCase(head[head.len - 7 ..], ";base64");
    return .{ .body = trimmed[comma + 1 ..], .base64 = marked };
}

/// A `data:` address's bytes, as the Fetch standard reads them - its
/// body's `%` escapes read, then, where it says `;base64`, read as
/// forgiving base64 -, into `into`, as long as the address at the most.
/// Null where it is none or does not read.
pub fn decodeData(address: []const u8, into: []u8) ?[]u8 {
    const parts = dataBody(address) orelse return null;
    var n: usize = 0;
    var k: usize = 0;
    const body = parts.body;
    while (k < body.len) : (k += 1) {
        if (n == into.len) return null;
        if (body[k] == '%' and k + 2 < body.len) {
            const hi = std.fmt.charToDigit(body[k + 1], 16) catch null;
            const lo = std.fmt.charToDigit(body[k + 2], 16) catch null;
            if (hi != null and lo != null) {
                into[n] = hi.? * 16 + lo.?;
                n += 1;
                k += 2;
                continue;
            }
        }
        into[n] = body[k];
        n += 1;
    }
    if (!parts.base64) return into[0..n];
    // Forgiving base64: white space passed over, the `=`s at the end of
    // a whole length taken off, a length of one past four refused.
    var m: usize = 0;
    for (into[0..n]) |byte| {
        if (std.mem.indexOfScalar(u8, white, byte) != null) continue;
        into[m] = byte;
        m += 1;
    }
    if (m % 4 == 0) {
        if (m > 0 and into[m - 1] == '=') m -= 1;
        if (m > 0 and into[m - 1] == '=') m -= 1;
    }
    if (m % 4 == 1) return null;
    const decoder = std.base64.standard_no_pad.Decoder;
    const size = decoder.calcSizeForSlice(into[0..m]) catch return null;
    // Decoded over itself, front to back: each 4 read before the 3
    // written.
    var out: [3]u8 = undefined;
    var read: usize = 0;
    var wrote: usize = 0;
    while (read < m) {
        const take = @min(4, m - read);
        const piece = into[read .. read + take];
        const got = decoder.calcSizeForSlice(piece) catch return null;
        decoder.decode(out[0..got], piece) catch return null;
        @memcpy(into[wrote .. wrote + got], out[0..got]);
        read += take;
        wrote += got;
    }
    std.debug.assert(wrote == size);
    return into[0..wrote];
}

test "Chrome's picture in picture window: a fifth of the screen, 284 by 160 at the least, at its bottom right" {
    const big = placed(1920, 1080, 21, null);
    try std.testing.expectEqual(@as(i32, 384), big.width);
    try std.testing.expectEqual(@as(i32, 211), big.height);
    // Chrome 159 headless on 800 by 600: 284 by 160 before the film's
    // shape is taken, 2% of 1-in-2 of (516 + 440) in.
    const small = placed(800, 600, 0, null);
    try std.testing.expectEqual(@as(i32, 284), small.width);
    try std.testing.expectEqual(@as(i32, 160), small.height);
    try std.testing.expectEqual(@as(i32, 800 - 9 - 284), small.left);
    try std.testing.expectEqual(@as(i32, 600 - 9 - 160), small.top);
}

test "a data: address's bytes: escapes read, base64 forgiven its white space and its =s" {
    var room: [64]u8 = undefined;
    try std.testing.expectEqualStrings("a b", decodeData("data:,a%20b", &room).?);
    try std.testing.expectEqualStrings("film", decodeData("data:video/webm;base64,Zm lsbQ==", &room).?);
    try std.testing.expectEqualStrings("film", decodeData("data:video/webm;BASE64,ZmlsbQ", &room).?);
    try std.testing.expect(decodeData("data:;base64,Zml sbQ=x", &room) == null);
    try std.testing.expect(decodeData("http://h/film.webm", &room) == null);
}
