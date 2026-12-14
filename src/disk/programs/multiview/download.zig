// SPDX-License-Identifier: MIT
//! A film or a sound saved - Download, in the menu of its controls
//! (since 1.17) - without MultiView waiting for it (since 1.18).
//!
//! **Where to.** The save requester is put up without waiting for it
//! (`ASLFR_ReplyPort`): MultiView's window, its films in picture in
//! picture and its pages' fetches go on while it is up, and its answer
//! comes on a port of this file's. The name the page suggests is in it,
//! in the drawer the last download went to.
//!
//! **Fetched on a process of its own** ("MultiView download"), through a
//! client of that process's own (fetch.zig's `Web`), so that it never
//! waits behind a page's fetches, nor they behind it - Chrome fetches a
//! download apart from the page too. It is written beside the file
//! chosen, its name with `.part` after it, and put in its place once it
//! is all there, as Chrome writes a `.crdownload`: one that fails or is
//! stopped is deleted, and a file it was to replace is left as it was. A
//! `data:` address's bytes are read from it there too.
//!
//! **Its window** is the PowerOS way of Chrome's download bubble: the
//! file's name, how far it has come ("1.2 of 3.4 MB"), a gauge and Stop,
//! in a small window of its own in the middle of the screen. Stop, or
//! its close gadget, stops it - Ctrl-C to its process, which breaks a
//! read that waits - and the window goes. Done, the window goes; failed,
//! it says why in Chrome's words ("Failed - Network error", "Failed - No
//! file", ...) until it is closed. The windows are MultiView's own task's, answered in its loop
//! with the rest. As MultiView ends, a requester still up is taken down
//! and a download still going is stopped, and both are waited for.

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const intuition = sdk.intuition;
const wn = intuition.windows;
const wc = intuition.windowclass;
const lg = intuition.layoutgclass;
const gc = intuition.gadgetclass;
const classusr = intuition.classusr;
const fg = sdk.gadgets.fuelgauge;
const tx = sdk.gadgets.text;
const asl = sdk.asl;
const links = sdk.http.address;
const fetch = @import("fetch.zig");
const films_mod = @import("films.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const AslBase = sdk.interface.asl.AslBase;
const Object = intuition.Object;
const TagItem = utility.TagItem;

/// The longest name a download is suggested.
pub const name_most = 255;

const process_name = "MultiView download";
/// http.library's TLS on the process's own stack.
const process_stack = 2 * dos.CLI_DEFAULT_STACK;
const ID_STOP = 1;

const TITLE = "Download";
const SAVE_TITLE = "Save the film as";
const WORD_STOP = "Stop";
const WORD_CLOSE = "Close";
const FAILED = "Failed - ";
const MSG_NOSAVE = "%s:\n%s";
const MSG_OK = "OK";
const WHY_FILE = "the file could not be written";
const WHY_DATA = "the address holds nothing to be read";
const WHY_MEMORY = "there is no memory for it";
const WHY_PROCESS = "it could not be started";

/// What Chrome's bubble says after "Failed - " (its
/// IDS_DOWNLOAD_INTERRUPTED_STATUS_* strings) for each kind of failure
/// (`fetch.Web.Failure`); "Download error" for one of the file and any
/// other.
pub fn failureWords(failure: fetch.Web.Failure) []const u8 {
    return switch (failure) {
        .network => "Network error",
        .timeout => "Network timeout",
        .incomplete => "File incomplete",
        .no_file => "No file",
        .unauthorized => "Needs authorization",
        .forbidden => "Forbidden",
        .server => "Server problem",
        .busy => "System busy",
        .disk_full => "Disk full",
        .denied => "Insufficient permissions",
        .none, .stopped, .file => "Download error",
    };
}

/// How much more a download of no length told has to have come before
/// the window is told again.
const told_step: u64 = 256 << 10;

/// The downloads of a MultiView: its own task's, but for what each one's
/// process writes under `lock`.
pub const Downloads = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    al: *AslBase,
    screen: *intuition.Screen,
    /// MultiView's task, and the signal a process wakes it with to show
    /// how far it has come.
    main: *exec.Task,
    wake: u32,
    lock: exec.SignalSemaphore = undefined,
    first: ?*Download = null,
    /// Where the save requesters' answers and the processes' ends come.
    asl_port: ?*exec.MsgPort = null,
    end_port: ?*exec.MsgPort = null,
    gauge_lib: ?*exec.Library = null,
    text_lib: ?*exec.Library = null,
    /// What a download's client calls itself to a server.
    agent: [*:0]const u8 = "PowerOS",
    /// The drawer the last download went to, the next one's first.
    drawer: [dos.path_max + 1]u8 = @splat(0),

    pub fn begin(ds: *Downloads, sys: *ExecBase, dl: *DosBase, ib: *IntuitionBase, al: *AslBase, screen: *intuition.Screen, wake: u32) void {
        ds.* = .{ .sys = sys, .dl = dl, .ib = ib, .al = al, .screen = screen, .main = sys.FindTask(null).?, .wake = wake };
        sys.InitSemaphore(&ds.lock);
        const drawer = "RAM:";
        @memcpy(ds.drawer[0..drawer.len], drawer);
    }

    /// Every requester taken down and every download stopped, waited for
    /// until they are; then everything given back.
    pub fn end(ds: *Downloads) void {
        const sys = ds.sys;
        var d = ds.first;
        while (d) |one| : (d = one.next) {
            switch (one.state) {
                .asking => ds.al.AbortAslRequest(one.request.?),
                .saving => ds.stop(one),
                .failed => {},
            }
        }
        while (ds.waiting()) {
            var mask: u32 = 0;
            if (ds.asl_port) |port| mask |= port.sigMask();
            if (ds.end_port) |port| mask |= port.sigMask();
            _ = sys.Wait(mask);
            ds.answers(true);
            ds.ends(true);
        }
        while (ds.first) |one| ds.remove(one);
        if (ds.asl_port) |port| sys.DeleteMsgPort(port);
        if (ds.end_port) |port| sys.DeleteMsgPort(port);
        ds.asl_port = null;
        ds.end_port = null;
        if (ds.gauge_lib) |lib| sys.CloseLibrary(lib);
        if (ds.text_lib) |lib| sys.CloseLibrary(lib);
        ds.gauge_lib = null;
        ds.text_lib = null;
    }

    /// A requester still up, or a process still going.
    fn waiting(ds: *const Downloads) bool {
        var d = ds.first;
        while (d) |one| : (d = one.next) {
            if (one.state == .asking or (one.state == .saving and !one.gone)) return true;
        }
        return false;
    }

    /// The signals MultiView waits for for them: the requesters'
    /// answers, the processes' ends, the windows.
    pub fn signals(ds: *const Downloads) u32 {
        var mask: u32 = 0;
        if (ds.asl_port) |port| mask |= port.sigMask();
        if (ds.end_port) |port| mask |= port.sigMask();
        var d = ds.first;
        while (d) |one| : (d = one.next) mask |= one.sig_mask;
        return mask;
    }

    /// A download asked for: `address` - or, longer than a location, a
    /// `data:` address's whole text in `data`, from `AllocVec`, which is
    /// this file's from here - and the name suggested. Where to is asked
    /// without waiting.
    pub fn start(ds: *Downloads, address: []const u8, data: ?[]u8, name: []const u8, agent: [*:0]const u8) void {
        const sys = ds.sys;
        ds.agent = agent;
        const memory = sys.AllocVec(@sizeOf(Download), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
            if (data) |bytes| sys.FreeVec(bytes.ptr);
            return;
        };
        const d: *Download = @ptrCast(@alignCast(memory));
        d.* = .{ .owner = ds };
        if (data) |bytes| {
            d.data = bytes.ptr;
            d.data_len = bytes.len;
        } else {
            const kept = @min(address.len, links.location_most);
            @memcpy(d.address[0..kept], address[0..kept]);
        }
        const kept = @min(name.len, name_most);
        @memcpy(d.name[0..kept], name[0..kept]);
        d.next = ds.first;
        ds.first = d;
        if (ds.asl_port == null) ds.asl_port = sys.CreateMsgPort();
        const port = ds.asl_port orelse return ds.remove(d);
        d.request = ds.al.AllocAslRequest(asl.ASL_FileRequest, &[_]TagItem{
            .{ .tag = asl.ASLFR_TitleText, .data = @intFromPtr(SAVE_TITLE) },
            .{ .tag = asl.ASLFR_Screen, .data = @intFromPtr(ds.screen) },
            .{ .tag = asl.ASLFR_InitialDrawer, .data = @intFromPtr(&ds.drawer) },
            .{ .tag = asl.ASLFR_InitialFile, .data = @intFromPtr(&d.name) },
            .{ .tag = asl.ASLFR_DoSaveMode, .data = 1 },
            .{},
        });
        const request = d.request orelse return ds.remove(d);
        if (!ds.al.AslRequest(request, &[_]TagItem{ .{ .tag = asl.ASLFR_ReplyPort, .data = @intFromPtr(port) }, .{} })) return ds.remove(d);
        d.state = .asking;
    }

    /// What the signals `got` bring: the requesters answered, the
    /// processes ended, the windows' input, and - woken by a process -
    /// how far each has come.
    pub fn handle(ds: *Downloads, got: u32) void {
        if (ds.asl_port) |port| {
            if (got & port.sigMask() != 0) ds.answers(false);
        }
        if (ds.end_port) |port| {
            if (got & port.sigMask() != 0) ds.ends(false);
        }
        var d = ds.first;
        while (d) |one| {
            d = one.next;
            if (got & one.sig_mask != 0) ds.input(one);
        }
        if (got & ds.wake != 0) {
            d = ds.first;
            while (d) |one| : (d = one.next) {
                if (one.state == .saving) ds.show(one);
            }
        }
    }

    // --- where to ------------------------------------------------------------------

    /// The requesters that were answered: for a name chosen, the window
    /// opened and the process started; else - or `closing` - given up.
    fn answers(ds: *Downloads, closing: bool) void {
        const sys = ds.sys;
        const port = ds.asl_port orelse return;
        while (sys.GetMsg(port)) |message| {
            const ended: *asl.AslMessage = @ptrCast(@alignCast(message));
            const d = ds.byRequest(ended.requester) orelse continue;
            const answered = ended.answered != 0 and !closing and ds.chosen(d);
            ds.al.FreeAslRequest(d.request);
            d.request = null;
            if (!answered) {
                ds.remove(d);
                continue;
            }
            d.state = .saving;
            ds.openWindow(d);
            ds.spawn(d);
        }
    }

    fn byRequest(ds: *const Downloads, request: ?*anyopaque) ?*Download {
        var d = ds.first;
        while (d) |one| : (d = one.next) {
            if (one.request != null and one.request == request) return one;
        }
        return null;
    }

    /// The whole name chosen, into `path`, its drawer the next one's
    /// first; false where none was.
    fn chosen(ds: *Downloads, d: *Download) bool {
        const file: *asl.FileRequester = @ptrCast(@alignCast(d.request.?));
        const name = file.file orelse return false;
        if (name[0] == 0) return false;
        d.path = @splat(0);
        if (file.drawer) |drawer| {
            var at: usize = 0;
            while (drawer[at] != 0 and at + 1 < d.path.len) : (at += 1) d.path[at] = drawer[at];
            ds.drawer = @splat(0);
            @memcpy(ds.drawer[0..at], d.path[0..at]);
        }
        return ds.dl.AddPart(@ptrCast(&d.path), name, d.path.len);
    }

    // --- the process ---------------------------------------------------------------

    fn spawn(ds: *Downloads, d: *Download) void {
        const sys = ds.sys;
        if (ds.end_port == null) ds.end_port = sys.CreateMsgPort();
        const port = ds.end_port orelse return ds.failed(d, .busy, WHY_PROCESS);
        d.ended = .{ .reply_port = port, .length = @sizeOf(exec.Message) };
        const tags = [_]TagItem{
            .{ .tag = dos.NP_Entry, .data = @intFromPtr(&saverEntry) },
            .{ .tag = dos.NP_Name, .data = @intFromPtr(process_name) },
            .{ .tag = dos.NP_UserData, .data = @intFromPtr(d) },
            .{ .tag = dos.NP_StackSize, .data = process_stack },
            .{ .tag = dos.NP_EndMsg, .data = @intFromPtr(&d.ended) },
            .{},
        };
        const process = ds.dl.CreateNewProc(&tags) orelse return ds.failed(d, .busy, WHY_PROCESS);
        sys.ObtainSemaphore(&ds.lock);
        if (!d.finished) d.process = &process.task;
        sys.ReleaseSemaphore(&ds.lock);
    }

    /// The processes that ended: done or stopped, their windows gone;
    /// failed, why said in theirs.
    fn ends(ds: *Downloads, closing: bool) void {
        const sys = ds.sys;
        const port = ds.end_port orelse return;
        while (sys.GetMsg(port)) |message| {
            const d = ds.byEnd(message) orelse continue;
            d.gone = true;
            if (closing or d.stopping or d.why[0] == 0) {
                ds.remove(d);
                continue;
            }
            ds.failed(d, d.failure, @ptrCast(&d.why));
        }
    }

    fn byEnd(ds: *const Downloads, message: *exec.Message) ?*Download {
        var d = ds.first;
        while (d) |one| : (d = one.next) {
            if (&one.ended == message) return one;
        }
        return null;
    }

    /// Stopped: its process sent Ctrl-C, which breaks a read that waits,
    /// once - and not after it has finished, when it may be gone.
    fn stop(ds: *Downloads, d: *Download) void {
        const sys = ds.sys;
        sys.ObtainSemaphore(&ds.lock);
        d.stopping = true;
        if (!d.finished) {
            if (d.process) |task| sys.Signal(task, exec.SIGBREAKF_CTRL_C);
        }
        sys.ReleaseSemaphore(&ds.lock);
    }

    // --- its window ----------------------------------------------------------------

    fn input(ds: *Downloads, d: *Download) void {
        const object = d.window_object orelse return;
        var code: u32 = 0;
        var handle_msg = wc.WmHandleInput{ .code = &code };
        var leave = false;
        while (true) {
            const word = ds.ib.SendMessage(object, @ptrCast(&handle_msg));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => leave = true,
                wc.WMHI_GADGETUP => if (word & wc.WMHI_GADGETMASK == ID_STOP) {
                    leave = true;
                },
                else => {},
            }
        }
        if (!leave) return;
        switch (d.state) {
            .saving => {
                if (d.gone) return ds.remove(d);
                ds.stop(d);
                ds.closeWindow(d);
            },
            else => ds.remove(d),
        }
    }

    /// Its window opened: the file's name, how far, the gauge, Stop.
    /// Without the gadgets' classes it is saved without one.
    fn openWindow(ds: *Downloads, d: *Download) void {
        const sys = ds.sys;
        const ib = ds.ib;
        if (ds.gauge_lib == null) ds.gauge_lib = sys.OpenLibrary(fg.GAUGE_LIBRARY, 0);
        if (ds.text_lib == null) ds.text_lib = sys.OpenLibrary(tx.TEXT_LIBRARY, 0);
        if (ds.gauge_lib == null or ds.text_lib == null) return;
        const shown = std.mem.span(ds.dl.FilePart(@ptrCast(&d.path)));
        const kept = @min(shown.len, d.label_text.len - 1);
        @memcpy(d.label_text[0..kept], shown[0..kept]);
        d.shown_percent = 101;
        d.shown_have = ~@as(u64, 0);
        d.label = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&d.label_text)), .{} });
        d.status = ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&d.status_text)), .{} });
        d.gauge = ib.NewObjectTagList(null, fg.GAUGE_CLASS, &[_]TagItem{
            pair(fg.GAUGE_Level, 0),
            pair(fg.GAUGE_Percent, 1),
            pair(fg.GAUGE_Format, @intFromPtr("%ld%%")),
            .{},
        });
        d.button = ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
            pair(gc.GA_Text, @intFromPtr(WORD_STOP)),
            pair(gc.GA_ID, ID_STOP),
            pair(gc.GA_RelVerify, 1),
            .{},
        });
        const layout = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
            pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
            pair(lg.LAYOUTA_Margin, 6),
            pair(lg.LAYOUTA_Spacing, 6),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(d.label)),
            pair(lg.CHILDA_MinWidth, 300),
            pair(lg.CHILDA_WeightHeight, 0),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(d.status)),
            pair(lg.CHILDA_WeightHeight, 0),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(d.gauge)),
            pair(lg.CHILDA_WeightHeight, 0),
            pair(lg.LAYOUTA_AddChild, @intFromPtr(d.button)),
            pair(lg.CHILDA_WeightHeight, 0),
            .{},
        }) orelse {
            // Saved without a window: the gadgets made given back.
            for ([_]?*Object{ d.label, d.status, d.gauge, d.button }) |made| {
                if (made) |object| ib.DisposeObject(object);
            }
            d.label = null;
            d.status = null;
            d.gauge = null;
            d.button = null;
            return;
        };
        d.window_object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
            pair(wn.WA_Title, @intFromPtr(TITLE)),
            pair(wn.WA_PubScreen, @intFromPtr(ds.screen)),
            pair(wn.WA_DragBar, 1),
            pair(wn.WA_DepthGadget, 1),
            pair(wn.WA_CloseGadget, 1),
            pair(wn.WA_Position, wn.WPOS_CENTERSCREEN),
            pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
            .{},
        }) orelse {
            ib.DisposeObject(layout);
            return;
        };
        var opening = wc.WmOpen{};
        if (ib.SendMessage(d.window_object, @ptrCast(&opening)) == 0) return ds.closeWindow(d);
        var window: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_Window, d.window_object.?, &window);
        d.window = @ptrFromInt(window);
        var mask: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_SigMask, d.window_object.?, &mask);
        d.sig_mask = @truncate(mask);
        ds.show(d);
    }

    fn closeWindow(ds: *Downloads, d: *Download) void {
        // The window object disposes of its layout, and the layout of
        // its gadgets.
        if (d.window_object) |object| ds.ib.DisposeObject(object);
        d.window_object = null;
        d.window = null;
        d.sig_mask = 0;
    }

    /// How far it has come, said where it has changed.
    fn show(ds: *Downloads, d: *Download) void {
        const window = d.window orelse return;
        const sys = ds.sys;
        sys.ObtainSemaphore(&ds.lock);
        const have = d.have;
        const total = d.total;
        sys.ReleaseSemaphore(&ds.lock);
        const percent: u32 = if (total == 0) 0 else @intCast(@min(100, have * 100 / total));
        const ib = ds.ib;
        if (percent != d.shown_percent) {
            d.shown_percent = percent;
            if (d.gauge) |gauge| _ = ib.SetGadgetAttrsTagList(gauge, window, &[_]TagItem{ pair(fg.GAUGE_Level, percent), .{} });
        }
        if (have == d.shown_have) return;
        d.shown_have = have;
        d.status_text = @splat(0);
        _ = progressText(&d.status_text, have, total);
        if (d.status) |line| _ = ib.SetGadgetAttrsTagList(line, window, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&d.status_text)), .{} });
    }

    /// It could not be saved: in its window - Stop become Close - as
    /// Chrome's bubble says it, "Failed - " and the kind of failure; why
    /// in words in a requester where it has no window.
    fn failed(ds: *Downloads, d: *Download, failure: fetch.Web.Failure, why: [*:0]const u8) void {
        d.state = .failed;
        const words = failureWords(failure);
        const window = d.window orelse {
            comptime exec.checkFormat(MSG_NOSAVE, struct { [*:0]const u8, [*:0]const u8 });
            const easy = intuition.requesters.EasyStruct{ .title = "MultiView", .text_format = MSG_NOSAVE, .gadget_format = MSG_OK };
            const args = [_]usize{ @intFromPtr(&d.path), @intFromPtr(why) };
            _ = ds.ib.EasyRequestArgs(null, &easy, null, &args);
            return ds.remove(d);
        };
        d.status_text = @splat(0);
        const room = d.status_text.len - 1;
        const head = @min(FAILED.len, room);
        @memcpy(d.status_text[0..head], FAILED[0..head]);
        const tail = @min(words.len, room - head);
        @memcpy(d.status_text[head..][0..tail], words[0..tail]);
        const ib = ds.ib;
        if (d.status) |line| _ = ib.SetGadgetAttrsTagList(line, window, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&d.status_text)), .{} });
        if (d.button) |button| {
            if (ib.SetGadgetAttrsTagList(button, window, &[_]TagItem{ pair(gc.GA_Text, @intFromPtr(WORD_CLOSE)), .{} }) != 0) ib.RefreshGList(button, window, 1);
        }
    }

    /// Out of the list, its window closed, its memory given back.
    fn remove(ds: *Downloads, d: *Download) void {
        var at = &ds.first;
        while (at.*) |one| : (at = &one.next) {
            if (one == d) {
                at.* = d.next;
                break;
            }
        }
        ds.closeWindow(d);
        if (d.request) |request| ds.al.FreeAslRequest(request);
        if (d.data) |bytes| ds.sys.FreeVec(bytes);
        ds.sys.FreeVec(d);
    }
};

/// One download: asked where, saving, or failed and saying why.
const Download = struct {
    next: ?*Download = null,
    owner: *Downloads,
    state: enum { asking, saving, failed } = .asking,
    request: ?*anyopaque = null,
    /// What to fetch: the address, or a long `data:` address's text.
    address: [links.location_most + 1]u8 = @splat(0),
    data: ?[*]u8 = null,
    data_len: usize = 0,
    /// The name suggested, then the whole name chosen.
    name: [name_most + 1]u8 = @splat(0),
    path: [dos.path_max + 1]u8 = @splat(0),

    // Its process: the message its end comes as; `gone` once it has.
    process: ?*exec.Task = null,
    ended: exec.Message = .{},
    gone: bool = false,
    /// Under the lock: Stop pressed; the process done with all but its
    /// end; how far it has come; why it failed, empty where it did not.
    stopping: bool = false,
    finished: bool = false,
    have: u64 = 0,
    total: u64 = 0,
    told_have: u64 = 0,
    told_percent: u32 = 101,
    why: fetch.Web.Why = @splat(0),
    failure: fetch.Web.Failure = .none,
    /// The process's own client.
    web: fetch.Web = undefined,

    // Its window, MultiView's task's.
    window_object: ?*Object = null,
    window: ?*intuition.Window = null,
    sig_mask: u32 = 0,
    label: ?*Object = null,
    status: ?*Object = null,
    gauge: ?*Object = null,
    button: ?*Object = null,
    label_text: [96]u8 = @splat(0),
    status_text: [160]u8 = @splat(0),
    shown_percent: u32 = 101,
    shown_have: u64 = 0,

    /// On its process: fetched and written, why not kept, and the
    /// process done.
    fn run(d: *Download) void {
        const ds = d.owner;
        const sys = ds.sys;
        d.web.begin(sys, ds.agent);
        d.web.progress = .{ .context = d, .told = told };
        const where: []const u8 = if (d.data) |bytes| bytes[0..d.data_len] else std.mem.sliceTo(&d.address, 0);
        const why = save(sys, ds.dl, where, @ptrCast(&d.path), &d.web);
        d.web.close();
        sys.ObtainSemaphore(&ds.lock);
        if (why) |said| {
            const words = std.mem.span(said);
            const kept = @min(words.len, d.why.len - 1);
            @memmove(d.why[0..kept], words[0..kept]);
            d.why[kept] = 0;
            d.failure = d.web.failure;
        }
        d.finished = true;
        sys.ReleaseSemaphore(&ds.lock);
    }

    /// How far it has come, kept for the window, which is woken when the
    /// gauge would move - or, with no length told, every `told_step`.
    fn told(context: *anyopaque, have: u64, total: u64) void {
        const d: *Download = @ptrCast(@alignCast(context));
        const ds = d.owner;
        const sys = ds.sys;
        sys.ObtainSemaphore(&ds.lock);
        d.have = have;
        d.total = total;
        const percent: u32 = if (total == 0) 0 else @intCast(@min(100, have * 100 / total));
        const wake = percent != d.told_percent or have -| d.told_have >= told_step or have == 0;
        if (wake) {
            d.told_percent = percent;
            d.told_have = have;
        }
        sys.ReleaseSemaphore(&ds.lock);
        if (wake) sys.Signal(ds.main, ds.wake);
    }
};

fn saverEntry(sys: *ExecBase) callconv(.c) void {
    const d: *Download = @ptrCast(@alignCast(sys.FindTask(null).?.user_data.?));
    d.run();
}

fn pair(tag: utility.Tag, data: usize) TagItem {
    return .{ .tag = tag, .data = data };
}

/// What `address` holds written to the file `name`: fetched from the
/// web as it comes, or read from a `data:` address. Written beside it
/// first, as `name` with `.part` after it - as Chrome writes a download
/// as a `.crdownload` -, and put in its place once it is all there, so
/// that a file of that name the user saves over is not lost to a
/// download that fails; straight into `name` where that name is too
/// long for it. Why it could not be - its kind in `web.failure` -, what
/// was written then deleted; null where it was.
fn save(sys: *ExecBase, dl: *DosBase, address: []const u8, name: [*:0]const u8, web: *fetch.Web) ?[*:0]const u8 {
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
        // A name the drawer cannot take with `.part` after it: the file
        // itself.
        if (into == name) return fileFailed(dl, web);
        into = name;
        break :file dl.Open(name, dos.MODE_NEWFILE) orelse return fileFailed(dl, web);
    };
    var why: ?[*:0]const u8 = null;
    if (films_mod.isData(address)) {
        why = saveData(sys, dl, address, file, web);
    } else {
        var where: links.Location = .{};
        if (!where.take(address)) {
            web.failure = .network;
            why = "the address is too long";
        } else if (!web.save(dl, &where, file)) {
            why = @ptrCast(&web.why);
        }
    }
    if (!dl.Close(file) and why == null) why = fileFailed(dl, web);
    if (why != null) {
        _ = dl.DeleteFile(into);
        return why;
    }
    if (into == name) return null;
    // All of it there: in its place, the file it saves over given up
    // only now.
    _ = dl.DeleteFile(name);
    if (!dl.Rename(into, name)) {
        const failed = fileFailed(dl, web);
        _ = dl.DeleteFile(into);
        return failed;
    }
    return null;
}

/// The file not written: why, its kind - from IoErr - in `web.failure`.
fn fileFailed(dl: *DosBase, web: *fetch.Web) [*:0]const u8 {
    web.failure = fetch.Web.fileFailure(dl);
    return WHY_FILE;
}

/// A `data:` address's bytes written to `file`; why not - its kind in
/// `web.failure`, an address that does not decode a failure of the
/// network as Chrome's invalid request is -, or null.
fn saveData(sys: *ExecBase, dl: *DosBase, address: []const u8, file: *dos.FileHandle, web: *fetch.Web) ?[*:0]const u8 {
    const room = @max(address.len, 1);
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(room, exec.MEMF_ANY) orelse {
        web.failure = .busy;
        return WHY_MEMORY;
    });
    defer sys.FreeVec(bytes);
    const data = films_mod.decodeData(address, bytes[0..room]) orelse {
        web.failure = .network;
        return WHY_DATA;
    };
    if (data.len == 0) return null;
    const wrote = dl.Write(file, data.ptr, @intCast(data.len));
    if (wrote < 0 or @as(usize, @intCast(wrote)) != data.len) return fileFailed(dl, web);
    return null;
}

/// How far a download has come, as Chrome's bubble says it: "1.2 of
/// 3.4 MB"; "640 KB" where no length was told. Written into `into`; its
/// length.
pub fn progressText(into: []u8, have: u64, total: u64) usize {
    var n: usize = 0;
    if (total == 0) return sizeText(into, have, unitOf(have));
    const unit = unitOf(total);
    n += numberIn(into[n..], have, unit);
    n += put(into[n..], " of ");
    n += sizeText(into[n..], total, unit);
    return n;
}

const Unit = enum { b, kb, mb, gb };

fn unitOf(bytes: u64) Unit {
    if (bytes < 1 << 10) return .b;
    if (bytes < 1 << 20) return .kb;
    if (bytes < 1 << 30) return .mb;
    return .gb;
}

fn sizeText(into: []u8, bytes: u64, unit: Unit) usize {
    var n = numberIn(into, bytes, unit);
    n += put(into[n..], switch (unit) {
        .b => " B",
        .kb => " KB",
        .mb => " MB",
        .gb => " GB",
    });
    return n;
}

/// `bytes` in `unit`: whole bytes and kilobytes, megabytes and
/// gigabytes to a tenth.
fn numberIn(into: []u8, bytes: u64, unit: Unit) usize {
    const shift: u6 = switch (unit) {
        .b => 0,
        .kb => 10,
        .mb => 20,
        .gb => 30,
    };
    if (unit == .b or unit == .kb) {
        const whole = bytes >> shift;
        return (std.fmt.bufPrint(into, "{d}", .{whole}) catch return 0).len;
    }
    const tenths = (bytes * 10 + (@as(u64, 1) << shift) / 2) >> shift;
    return (std.fmt.bufPrint(into, "{d}.{d}", .{ tenths / 10, tenths % 10 }) catch return 0).len;
}

fn put(into: []u8, words: []const u8) usize {
    const n = @min(words.len, into.len);
    @memcpy(into[0..n], words[0..n]);
    return n;
}
