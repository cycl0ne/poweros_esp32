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
//! fifths of it at the most, at its bottom right, 2% of what is left in
//! from the edges; it stays in front of the others and does not take the
//! keyboard. The film is drawn there with `DrawMediaFrame`, scaled with
//! its shape kept and black round it, again as often as that asks - at
//! the film's frame rate while it plays. The window is resized as any
//! is. Its close gadget leaves picture in picture - the page pauses the
//! film -, and the page asking it closed closes it: Exit
//! picture-in-picture, another film taking its place, the element gone,
//! the page given back. The film is drawn under a semaphore the hook
//! takes too, so that once the hook has returned from closing it
//! nothing is drawn of a page that may be gone.
//!
//! **Download.** The hook copies the film's address and the name the
//! page suggests and signals the task, which asks where to save it with
//! a file requester and fetches it there: from the web through the
//! session's client, as it comes, however large; a `data:` address's
//! bytes read from it. It is written beside the file chosen, its name
//! with `.part` after it, and put in its place once it is all there, as
//! Chrome writes a `.crdownload`: one that fails or is stopped is
//! deleted, and a file it was to replace is left as it was.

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
const name_most = 255;
/// Chrome's least picture in picture window (`kMinWindowSize`).
const least_width = 284;
const least_height = 160;

const TITLE = "Picture in picture";
const SAVE_TITLE = "Save the film as";
const MSG_NOSAVE = "%s:\n%s";
const MSG_OK = "OK";
const WHY_FILE = "the file could not be written";
const WHY_DATA = "the address holds nothing to be read";
const WHY_MEMORY = "there is no memory for it";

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
    clock: timer.TimeRequest = .{},
    clock_port: ?*exec.MsgPort = null,
    clock_out: bool = false,
    /// The drawer the last download went to, the next one's first.
    drawer: [dos.path_max + 1]u8 = @splat(0),

    /// Ready, on MultiView's own task: html.library and graphics.library
    /// opened where they are there to draw films with.
    pub fn begin(films: *Films, sys: *ExecBase, dl: *DosBase, ib: *IntuitionBase, al: *AslBase, screen: *intuition.Screen) void {
        films.* = .{ .sys = sys, .dl = dl, .ib = ib, .al = al, .screen = screen, .task = sys.FindTask(null).? };
        films.pip_hook.data = films;
        films.download_hook.data = films;
        sys.InitSemaphore(&films.lock);
        films.signal = sys.AllocSignal(-1);
        const drawer = "RAM:";
        @memcpy(films.drawer[0..drawer.len], drawer);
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
        films.close();
        if (films.data) |bytes| sys.FreeVec(bytes);
        films.data = null;
        if (films.clock_port) |port| {
            sys.CloseDevice(&films.clock.node);
            sys.DeleteMsgPort(port);
            films.clock_port = null;
        }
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

    /// The signals the task waits for for the films: the hooks', the
    /// film's window's messages, its clock.
    pub fn signals(films: *const Films) u32 {
        var mask = films.woken();
        if (films.window) |window| mask |= portOf(films.ib, window).sigMask();
        if (films.clock_out) mask |= films.clock_port.?.sigMask();
        return mask;
    }

    /// What the signals `got` say done, on the task: the film's window's
    /// messages, its next picture, what the hooks asked. `window` is
    /// MultiView's, a download's requester's; `web` the session's. Not
    /// inlined: a download's names are on its stack, not on that of
    /// MultiView's loop, which stays under 4 KiB.
    pub noinline fn handle(films: *Films, got: u32, window: *intuition.Window, web: *fetch.Web) void {
        if (films.window) |own| {
            if (got & portOf(films.ib, own).sigMask() != 0) films.messages();
        }
        if (films.clock_out and got & films.clock_port.?.sigMask() != 0) films.beat();
        if (got & films.woken() != 0) {
            films.follow();
            films.saveAsked(window, web);
        }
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
        films.sys.ReleaseSemaphore(&films.lock);
        films.sys.Signal(films.task, films.woken());
        return true;
    }

    /// The window as the page asks: opened for the element in picture in
    /// picture - again for another one -, closed for none.
    fn follow(films: *Films) void {
        films.sys.ObtainSemaphore(&films.lock);
        const node = films.node;
        films.sys.ReleaseSemaphore(&films.lock);
        const in = node orelse {
            films.close();
            return;
        };
        if (films.window != null and films.shown == in) return;
        films.close();
        if (!films.open()) {
            films.leave();
            return;
        }
        films.shown = in;
        films.draw(true);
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
        const box = placed(@intCast(@min(width, 1 << 16)), @as(i32, @intCast(@min(height, 1 << 16))) - top);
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
        // Its border known now, the whole window put where Chrome puts
        // its - which has none - and kept between its least and most.
        const outer_w = windowAttr(ib, window, wn.WA_Width);
        const outer_h = windowAttr(ib, window, wn.WA_Height);
        const extra_w = outer_w - box.width;
        const extra_h = outer_h - box.height;
        ib.ChangeWindowBox(window, @max(box.right - outer_w, 0), @max(top + box.bottom - outer_h, top), outer_w, outer_h);
        _ = ib.WindowLimits(window, least_width + extra_w, least_height + extra_h, box.most_width + extra_w, box.most_height + extra_h);
        films.window = window;
        return true;
    }

    /// The window closed, its clock stopped; nothing said to the page.
    fn close(films: *Films) void {
        films.stopClock();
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
        while (ib.GetIMsg(window)) |msg| {
            const class = msg.class;
            switch (class) {
                wn.IDCMP_CLOSEWINDOW => closed = true,
                wn.IDCMP_NEWSIZE => whole = true,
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
        if (whole) films.draw(true);
    }

    /// The film drawn in its window - all of it black first, `whole` -
    /// and its next picture waited for; the window closed where the page
    /// says the element is in picture in picture no more.
    fn draw(films: *Films, whole: bool) void {
        const window = films.window orelse return;
        const ib = films.ib;
        const rp: *graphics.RastPort = @ptrFromInt(windowWord(ib, window, wn.WA_RastPort));
        const width = windowAttr(ib, window, wn.WA_InnerWidth);
        const height = windowAttr(ib, window, wn.WA_InnerHeight);
        if (whole) {
            if (films.graphicsBase()) |gb| {
                gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = graphics.penRGB(0, 0, 0) }, .{} });
                gb.RectFill(rp, &.{ .min_x = 0, .min_y = 0, .max_x = width, .max_y = height });
            }
        }
        var next: u32 = 0;
        films.sys.ObtainSemaphore(&films.lock);
        if (films.page) |page| {
            if (films.node == films.shown) {
                if (films.htmlBase()) |hb| next = hb.DrawMediaFrame(page, films.node.?, rp, 0, 0, width, height);
            }
        }
        films.sys.ReleaseSemaphore(&films.lock);
        if (next == 0) {
            films.close();
            return;
        }
        films.wait(next);
    }

    /// The clock's beat: the film's next picture.
    fn beat(films: *Films) void {
        if (films.sys.CheckIO(&films.clock.node) == null) return;
        _ = films.sys.WaitIO(&films.clock.node);
        films.clock_out = false;
        films.draw(false);
    }

    /// The clock asked to beat in `micro` microseconds; timer.device
    /// opened for it the first time.
    fn wait(films: *Films, micro: u32) void {
        const sys = films.sys;
        films.stopClock();
        const port = films.clock_port orelse port: {
            const made = sys.CreateMsgPort() orelse return;
            films.clock = .{};
            films.clock.node.message.reply_port = made;
            films.clock.node.message.length = @sizeOf(timer.TimeRequest);
            if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &films.clock.node, 0) != 0) {
                sys.DeleteMsgPort(made);
                return;
            }
            films.clock_port = made;
            break :port made;
        };
        _ = sys.SetSignal(0, port.sigMask());
        films.clock.node.command = timer.TR_ADDREQUEST;
        films.clock.time = .{ .secs = micro / 1_000_000, .micro = micro % 1_000_000 };
        sys.SendIO(&films.clock.node);
        films.clock_out = true;
    }

    fn stopClock(films: *Films) void {
        if (!films.clock_out) return;
        const sys = films.sys;
        if (sys.CheckIO(&films.clock.node) == null) _ = sys.AbortIO(&films.clock.node);
        _ = sys.WaitIO(&films.clock.node);
        films.clock_out = false;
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

    /// A download asked for saved where the user says, said why in a
    /// requester where it could not be.
    fn saveAsked(films: *Films, window: *intuition.Window, web: *fetch.Web) void {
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
        defer if (data) |bytes| films.sys.FreeVec(bytes);
        if (!asked) return;
        var chosen: [dos.path_max + 1]u8 = @splat(0);
        if (!films.askSave(window, @ptrCast(&name), &chosen)) return;
        const ib = films.ib;
        ib.SetWindowPointerA(window, &[_]TagItem{ .{ .tag = wn.WA_BusyPointer, .data = 1 }, .{} });
        const where = if (data) |bytes| bytes[0..data_len] else std.mem.sliceTo(&address, 0);
        const why = films.save(where, @ptrCast(&chosen), web);
        ib.SetWindowPointerA(window, null);
        if (why) |said| films.tell(window, @ptrCast(&chosen), said);
    }

    /// Where to save it, asked with a save requester in the drawer the
    /// last went to, the name suggested in it: the whole name, written
    /// into `into`. False where none was chosen.
    fn askSave(films: *Films, window: *intuition.Window, name: [*:0]const u8, into: *[dos.path_max + 1]u8) bool {
        const al = films.al;
        const request = al.AllocAslRequest(asl.ASL_FileRequest, &[_]TagItem{
            .{ .tag = asl.ASLFR_TitleText, .data = @intFromPtr(SAVE_TITLE) },
            .{ .tag = asl.ASLFR_Window, .data = @intFromPtr(window) },
            .{ .tag = asl.ASLFR_SleepWindow, .data = 1 },
            .{ .tag = asl.ASLFR_InitialDrawer, .data = @intFromPtr(&films.drawer) },
            .{ .tag = asl.ASLFR_InitialFile, .data = @intFromPtr(name) },
            .{ .tag = asl.ASLFR_DoSaveMode, .data = 1 },
            .{},
        }) orelse return false;
        defer al.FreeAslRequest(request);
        if (!al.AslRequest(request, null)) return false;
        const file: *asl.FileRequester = @ptrCast(@alignCast(request));
        const chosen = file.file orelse return false;
        if (chosen[0] == 0) return false;
        into.* = @splat(0);
        if (file.drawer) |drawer| {
            var at: usize = 0;
            while (drawer[at] != 0 and at + 1 < into.len) : (at += 1) into[at] = drawer[at];
            films.drawer = @splat(0);
            @memcpy(films.drawer[0..at], into[0..at]);
        }
        return films.dl.AddPart(@ptrCast(into), chosen, into.len);
    }

    /// What `address` holds written to the file `name`: fetched from the
    /// web as it comes, or read from a `data:` address. Written beside it
    /// first, as `name` with `.part` after it - as Chrome writes a
    /// download as a `.crdownload` -, and put in its place once it is
    /// all there, so that a file of that name the user saves over is not
    /// lost to a download that fails; straight into `name` where that
    /// name is too long for it. Why it could not be, what was written
    /// then deleted; null where it was. Not inlined: the name beside it
    /// is on a frame of its own.
    noinline fn save(films: *Films, address: []const u8, name: [*:0]const u8, web: *fetch.Web) ?[*:0]const u8 {
        const dl = films.dl;
        const whole = std.mem.span(name);
        const suffix = ".part";
        var beside: [dos.path_max + 1]u8 = undefined;
        var into: [*:0]const u8 = name;
        if (whole.len + suffix.len < beside.len) {
            @memcpy(beside[0..whole.len], whole);
            @memcpy(beside[whole.len..][0..suffix.len], suffix);
            beside[whole.len + suffix.len] = 0;
            into = @ptrCast(&beside);
        }
        const file = dl.Open(into, dos.MODE_NEWFILE) orelse file: {
            // A name the drawer cannot take with `.part` after it: the
            // file itself.
            if (into == name) return WHY_FILE;
            into = name;
            break :file dl.Open(name, dos.MODE_NEWFILE) orelse return WHY_FILE;
        };
        var why: ?[*:0]const u8 = null;
        if (dataBody(address) != null) {
            why = films.saveData(address, file);
        } else {
            var where: links.Location = .{};
            if (!where.take(address)) {
                why = "the address is too long";
            } else if (!web.save(dl, &where, file)) {
                why = @ptrCast(&web.why);
            }
        }
        if (!dl.Close(file) and why == null) why = WHY_FILE;
        if (why != null) {
            _ = dl.DeleteFile(into);
            return why;
        }
        if (into == name) return null;
        // All of it there: in its place, the file it saves over given up
        // only now.
        _ = dl.DeleteFile(name);
        if (!dl.Rename(into, name)) {
            _ = dl.DeleteFile(into);
            return WHY_FILE;
        }
        return null;
    }

    /// A `data:` address's bytes written to `file`; why not, or null.
    fn saveData(films: *Films, address: []const u8, file: *dos.FileHandle) ?[*:0]const u8 {
        const sys = films.sys;
        const room = @max(address.len, 1);
        const bytes: [*]u8 = @ptrCast(sys.AllocVec(room, exec.MEMF_ANY) orelse return WHY_MEMORY);
        defer sys.FreeVec(bytes);
        const data = decodeData(address, bytes[0..room]) orelse return WHY_DATA;
        if (data.len == 0) return null;
        const wrote = films.dl.Write(file, data.ptr, @intCast(data.len));
        if (wrote < 0 or @as(usize, @intCast(wrote)) != data.len) return WHY_FILE;
        return null;
    }

    /// Where it was to be saved, and why it was not, in a requester on
    /// MultiView's window; it waits for OK.
    fn tell(films: *Films, window: *intuition.Window, name: [*:0]const u8, why: [*:0]const u8) void {
        comptime exec.checkFormat(MSG_NOSAVE, struct { [*:0]const u8, [*:0]const u8 });
        const easy = intuition.requesters.EasyStruct{ .title = "MultiView", .text_format = MSG_NOSAVE, .gadget_format = MSG_OK };
        const args = [_]usize{ @intFromPtr(name), @intFromPtr(why) };
        _ = films.ib.EasyRequestArgs(window, &easy, null, &args);
    }
};

/// Where Chrome 159 opens its picture in picture window on a screen
/// `width` by `height` (`VideoOverlayWindowViews`): a fifth of it each
/// way, no less than 284 by 160 and no more than four fifths of it, at
/// its bottom right, in from its edges by 2% of what it leaves of the
/// screen each way, on average. `right` and `bottom` are where the
/// window ends, `most_` how large it may be made.
pub const Placed = struct { width: i32, height: i32, right: i32, bottom: i32, most_width: i32, most_height: i32 };

pub fn placed(width: i32, height: i32) Placed {
    const most_w = @divTrunc(width * 8, 10);
    const most_h = @divTrunc(height * 8, 10);
    const w = @max(@min(@divTrunc(width, 5), most_w), least_width);
    const h = @max(@min(@divTrunc(height, 5), most_h), least_height);
    const left_over: f64 = @floatFromInt((width - w) + (height - h));
    const buffer: i32 = @intFromFloat(left_over / 2 * 0.02);
    return .{ .width = w, .height = h, .right = width - buffer, .bottom = height - buffer, .most_width = @max(most_w, least_width), .most_height = @max(most_h, least_height) };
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
    const big = placed(1920, 1080 - 21);
    try std.testing.expectEqual(@as(i32, 384), big.width);
    try std.testing.expectEqual(@as(i32, 211), big.height);
    // Chrome 159 headless on 800 by 600: 284 by 160 before the film's
    // shape is taken, 2% of 1-in-2 of (516 + 440) in.
    const small = placed(800, 600);
    try std.testing.expectEqual(@as(i32, 284), small.width);
    try std.testing.expectEqual(@as(i32, 160), small.height);
    try std.testing.expectEqual(@as(i32, 800 - 9), small.right);
    try std.testing.expectEqual(@as(i32, 600 - 9), small.bottom);
}

test "a data: address's bytes: escapes read, base64 forgiven its white space and its =s" {
    var room: [64]u8 = undefined;
    try std.testing.expectEqualStrings("a b", decodeData("data:,a%20b", &room).?);
    try std.testing.expectEqualStrings("film", decodeData("data:video/webm;base64,Zm lsbQ==", &room).?);
    try std.testing.expectEqualStrings("film", decodeData("data:video/webm;BASE64,ZmlsbQ", &room).?);
    try std.testing.expect(decodeData("data:;base64,Zml sbQ=x", &room) == null);
    try std.testing.expect(decodeData("http://h/film.webm", &room) == null);
}
