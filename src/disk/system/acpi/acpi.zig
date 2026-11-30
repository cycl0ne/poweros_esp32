// SPDX-License-Identifier: MIT
//! ACPI: the machine's firmware tables, the devices its code describes
//! and what each uses, the events it serves and the notifications it
//! sends, and any of its names read or its method run - in a window.
//! Built against the SDK only.
//!
//!   ACPI PAGE/K
//!
//! PAGE opens it on a page: TABLES, DEVICES, EVENTS or EVALUATE.
//!
//! **The line at the top** says who made the firmware's tables, how
//! many there are and whether their code is started (IsAcpiStarted), or
//! that the machine has none, or no acpi.resource to start them with;
//! once a start has been asked for, what it answered. **Start** starts
//! the firmware's code as `C:Acpi START` does - behind the file a start
//! under way leaves (ENVARC:Sys/acpi.trying), so that a start that stops
//! the machine is not tried again at the next boot - and as `C:Acpi
//! RETRY` does where that file says the last start did not come back; a
//! requester asks first, since the firmware's methods run and one may
//! stop the machine. Once the code is started, Start is dimmed: there is
//! nothing more to start.
//!
//! Four pages under tabs:
//!
//! - **Tables** (tables.zig): the firmware's tables in their list's
//!   order, the code and the control structure below the fixed
//!   description that points at them, each with what it is, its maker,
//!   its length, its address and whether its checksum holds.
//! - **Devices** (devices.zig): the devices the firmware's code describes
//!   that are there, as a tree, each with what it is, its identities, its
//!   address on its bus, its unit and its state; below them the resources
//!   of the one picked.
//! - **Events** (events.zig): the machine's events with their methods and
//!   how often each was raised, read again every second while the page
//!   is shown; below them the notifications the firmware's code sends,
//!   the newest first, gathered from the moment the window opens.
//! - **Evaluate** (evaluate.zig): a name read or its method run with the
//!   arguments typed, and what it answered.
//!
//! Devices and events are the firmware's code's: before the code is
//! started there are no events, and no devices but the two scopes every
//! namespace has, `\_SB` and `\_TZ`. Reading the devices runs their
//! methods (`_STA`, `_HID`, `_CRS`), so the page is read when it is
//! first shown, and again after a start and when the firmware says a
//! device came or went.

const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const intuition = sdk.intuition;
const graphics = sdk.graphics;
const acpi = sdk.resources.acpi;
const hw = sdk.hardware.acpi;
const timer = sdk.devices.timer;
const line_file = @import("line.zig");
const Line = line_file.Line;
const Rows = line_file.Rows;
const Text = line_file.Text;
const Id = line_file.Id;
const spanOf = line_file.spanOf;
const tables = @import("tables.zig");
const devices = @import("devices.zig");
const events = @import("events.zig");
const evaluate = @import("evaluate.zig");
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const AcpiBase = sdk.interface.acpi.AcpiBase;
const TagItem = sdk.utility.TagItem;
const Object = intuition.Object;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const classusr = intuition.classusr;
const lb = sdk.gadgets.listbrowser;
const st = sdk.gadgets.string;
const tx = sdk.gadgets.text;
const ct = sdk.gadgets.clicktab;
const pgc = sdk.gadgets.page;

pub const COMMAND_NAME = "ACPI";
const VERSION = "1.1";
const VERSION_STRING = "\x00$VER: " ++ COMMAND_NAME ++ " " ++ VERSION ++ " (30.11.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;
const SCREEN_TITLE = COMMAND_NAME ++ " " ++ VERSION;

const template = "PAGE/K";
const arg_page = 0;
const arg_count = 1;

/// The gadgets.
const ID_TABS = 1;
const ID_START = 2;
const ID_TABLES = 3;
const ID_DEVICES = 4;
const ID_RESOURCES = 5;
const ID_EVENTS = 6;
const ID_NOTICES = 7;
const ID_PATH = 8;
const ID_ARGS = 9;
const ID_RUN = 10;
const ID_ANSWER = 11;

/// The pages, in the tabs' order, and PAGE's words for them.
const page_tables = 0;
const page_devices = 1;
const page_events = 2;
const page_evaluate = 3;
const page_count = 4;
const page_words = [page_count][]const u8{ "TABLES", "DEVICES", "EVENTS", "EVALUATE" };
const tab_titles = [page_count]Id{ .MSG_TAB_TABLES, .MSG_TAB_DEVICES, .MSG_TAB_EVENTS, .MSG_TAB_EVALUATE };

/// The keys that end a field's typing with what was typed, Return and
/// Enter, as its GADGETUP's code.
const raw_return: u32 = 0x44;
const raw_enter: u32 = 0x43;

fn entered(code: u32) bool {
    return code == raw_return or code == raw_enter;
}

/// The events read again every tick while their page is shown.
const tick_us: u64 = 1_000_000;

/// The commands Start runs.
const start_command = "C:Acpi START";
const retry_command = "C:Acpi RETRY";

/// How many rows each list shows without being made taller, and how many
/// characters wide the window is at the least.
const rows_shown = 14;
const part_rows_shown = 7;
const window_columns: usize = 112;
/// The room the status line keeps, whatever it says.
const status_room = "x" ** 72;

fn pair(tag: sdk.utility.Tag, data: usize) TagItem {
    return .{ .tag = tag, .data = data };
}

/// Whether `typed` is `word`, in either case.
fn sameWord(typed: [*:0]const u8, word: []const u8) bool {
    const text = spanOf(typed);
    if (text.len != word.len) return false;
    for (text, word) |one, other| {
        const upper = if (one >= 'a' and one <= 'z') one - 32 else one;
        if (upper != other) return false;
    }
    return true;
}

/// Whether the file a start under way leaves is there: the last start of
/// the firmware's code did not come back.
fn held(dl: *DosBase) bool {
    const file = dl.Open("ENVARC:Sys/acpi.trying", dos.MODE_OLDFILE) orelse return false;
    _ = dl.Close(file);
    return true;
}

/// A list's columns, their titles in the catalog's language, ended by
/// one with no title.
fn Columns(comptime count: usize) type {
    return [count + 1]lb.Column;
}

fn fillColumns(words: *const Text, into: []lb.Column, titles: []const Id, weights: []const u16, flags: []const u16) void {
    for (titles, weights, flags, 0..) |title, weight, flag, index| into[index] = .{ .title = words.get(title), .weight = weight, .flags = flag };
    into[titles.len] = .{};
}

const App = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    /// acpi.resource; null on a machine without it.
    ab: ?*AcpiBase,
    words: *const Text,

    object: ?*Object = null,
    window: ?*intuition.Window = null,

    /// The firmware's tables, found and checked; null without them.
    root: ?hw.Root = null,
    /// The page shown, and whether the devices have been read since they
    /// last may have changed.
    page: usize = page_tables,
    devices_read: bool = false,

    /// What the status line says and what it shows.
    status: Line = .{},
    shown_status: Line = .{},
    /// The line over the resources: whose they are.
    resources_line: Line = .{},
    shown_resources_line: Line = .{},
    /// A row's texts while it is made, copied into the row.
    cells: [8]Line = @splat(.{}),

    tables_rows: Rows = .{},
    devices_rows: Rows = .{},
    resources_rows: Rows = .{},
    events_rows: Rows = .{},
    answer_rows: Rows = .{},
    /// The notifications' rows, the newest first, at most
    /// `events.notices_most` of them.
    notice_rows: exec.List = .{},
    notice_count: usize = 0,
    notice_number: usize = 0,

    /// The devices as the list was made from them, and the one picked.
    table: devices.Table = .{},
    picked: ?*acpi.AcpiNode = null,
    /// The events, as GetAcpiEvents answers them.
    event_list: [events.events_most]acpi.AcpiEvent = @splat(.{}),
    /// The arguments typed, as values.
    args: evaluate.Args = .{},

    tables_columns: Columns(tables.column_count) = @splat(.{}),
    devices_columns: Columns(devices.column_count) = @splat(.{}),
    resources_columns: Columns(devices.resource_column_count) = @splat(.{}),
    events_columns: Columns(events.column_count) = @splat(.{}),
    notices_columns: Columns(events.notice_column_count) = @splat(.{}),
    answer_columns: Columns(evaluate.column_count) = @splat(.{}),
    tab_labels: [page_count:null]?[*:0]const u8 = @splat(null),
    pages: [page_count:null]?*Object = @splat(null),

    /// Told of every notification the firmware's code sends.
    notify: ?*acpi.AcpiNotify = null,
    notify_bit: i8 = -1,

    /// The tick.
    timer_req: timer.TimeRequest = .{},
    timer_port: ?*exec.MsgPort = null,
    timer_open: bool = false,
    timer_out: bool = false,

    status_gadget: ?*Object = null,
    start_button: ?*Object = null,
    tabs: ?*Object = null,
    tables_list: ?*Object = null,
    devices_list: ?*Object = null,
    resources_gadget: ?*Object = null,
    resources_list: ?*Object = null,
    events_list: ?*Object = null,
    notices_list: ?*Object = null,
    path_field: ?*Object = null,
    args_field: ?*Object = null,
    run_button: ?*Object = null,
    answer_list: ?*Object = null,

    // --- the gadgets ------------------------------------------------------------

    /// The gadget set: drawn at once when it is in sight - on no page, or
    /// on the page shown - or kept to be drawn when its page is shown, as
    /// a gadget of a page out of sight would draw over the page in sight.
    fn set(app: *App, page: ?usize, object: ?*Object, tags: []const TagItem) void {
        const target = object orelse return;
        const window = app.window orelse {
            _ = app.ib.SetAttrsTagList(target, tags.ptr);
            return;
        };
        if (page) |wanted| {
            if (wanted != app.page) {
                _ = app.ib.SetAttrsTagList(target, tags.ptr);
                return;
            }
        }
        _ = app.ib.SetGadgetAttrsTagList(target, window, tags.ptr);
    }

    /// What a string gadget holds now.
    fn textOf(app: *App, object: ?*Object) [*:0]const u8 {
        var at: usize = 0;
        _ = app.ib.GetAttr(gc.STRINGA_TextVal, object orelse return "", &at);
        if (at == 0) return "";
        return @ptrFromInt(at);
    }

    /// The status line drawn, only when it says something else than it
    /// did.
    fn showStatus(app: *App) void {
        if (line_file.same(app.status.slice(), app.shown_status.slice())) return;
        app.shown_status = app.status;
        app.set(null, app.status_gadget, &.{ pair(tx.TEXT_Text, @intFromPtr(app.shown_status.ptr())), .{} });
    }

    /// The busy pointer in the window, or the window's own again: put up
    /// after a moment, so that work done at once never shows it.
    fn busy(app: *App, on: bool) void {
        const window = app.window orelse return;
        if (on) {
            app.ib.SetWindowPointerA(window, &[_]TagItem{ pair(wn.WA_BusyPointer, 1), pair(wn.WA_PointerDelay, 1), .{} });
        } else {
            app.ib.SetWindowPointerA(window, &[_]TagItem{.{}});
        }
    }

    /// The rows made next shown in `list` on `page`, where they show
    /// something else than the rows shown: the row picked kept picked.
    fn showRows(app: *App, page: usize, list: ?*Object, rows: *Rows) void {
        const sys = app.sys;
        if (!rows.changed()) {
            rows.begin(sys);
            return;
        }
        const object = list orelse {
            rows.takeFresh(sys);
            return;
        };
        var picked: ?usize = null;
        var at: usize = 0;
        _ = app.ib.GetAttr(lb.LISTBROWSER_SelectedRow, object, &at);
        if (at != 0) {
            const row: *const lb.Row = @ptrFromInt(at);
            picked = row.user_data;
        }
        // Taken away without a window, so that the gadget is drawn once,
        // as the list is given back, and not empty in between.
        _ = app.ib.SetAttrsTagList(object, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, lb.LISTBROWSER_DETACH), .{} });
        rows.takeFresh(sys);
        app.set(page, object, &.{
            pair(lb.LISTBROWSER_Rows, @intFromPtr(&rows.shown)),
            pair(lb.LISTBROWSER_Selected, rows.placeOf(picked)),
            .{},
        });
    }

    // --- the status line and the start -------------------------------------------

    /// Whether the firmware's code is started.
    fn codeStarted(app: *const App) bool {
        const ab = app.ab orelse return false;
        return ab.IsAcpiStarted();
    }

    /// The line as the window opens: what holds the firmware's code back,
    /// or whose its tables are and whether their code is started.
    fn sayFirmware(app: *App) void {
        const words = app.words;
        const line = &app.status;
        line.clear();
        if (app.ab == null) return line.word(words, .MSG_NO_RESOURCE);
        const root = app.root orelse return line.word(words, .MSG_NO_TABLES);
        const running = app.codeStarted();
        if (!running and held(app.dl)) return line.word(words, .MSG_HELD);
        var maker: Line = .{};
        tables.makerOf(&root, &maker);
        if (running) {
            line.say(words, .MSG_FIRMWARE_STARTED, .{ maker.ptr(), root.count });
        } else {
            line.say(words, .MSG_FIRMWARE_NOT_STARTED, .{ maker.ptr(), root.count });
        }
    }

    /// Start dimmed once the firmware's code is started: there is nothing
    /// more to start.
    fn dimStart(app: *App) void {
        if (!app.codeStarted()) return;
        app.set(null, app.start_button, &.{ pair(gc.GA_Disabled, 1), .{} });
    }

    /// Start: asked first, then `C:Acpi START` - or RETRY, where the last
    /// start did not come back - run with its output on NIL:, and what it
    /// answered said on the line.
    fn startPressed(app: *App) void {
        const dl = app.dl;
        const words = app.words;
        const again = held(dl);
        const easy = intuition.EasyStruct{
            .title = words.get(.MSG_WINDOW_TITLE),
            .text_format = words.get(if (again) .MSG_RETRY_ASK else .MSG_START_ASK),
            .gadget_format = words.get(.MSG_START_BUTTONS),
        };
        if (app.ib.EasyRequestArgs(app.window, &easy, null, null) != 1) return;
        app.status.clear();
        app.status.word(words, .MSG_STARTING);
        app.showStatus();
        app.busy(true);
        defer app.busy(false);
        const nil_in = dl.Open("NIL:", dos.MODE_OLDFILE);
        defer if (nil_in) |file| {
            _ = dl.Close(file);
        };
        const nil_out = dl.Open("NIL:", dos.MODE_NEWFILE);
        defer if (nil_out) |file| {
            _ = dl.Close(file);
        };
        const code = dl.SystemTagList(if (again) retry_command else start_command, &[_]TagItem{
            pair(if (nil_in != null) dos.SYS_Input else sdk.utility.TAG_IGNORE, @intFromPtr(nil_in)),
            pair(if (nil_out != null) dos.SYS_Output else sdk.utility.TAG_IGNORE, @intFromPtr(nil_out)),
            .{},
        });
        app.status.clear();
        app.status.word(words, switch (code) {
            dos.RETURN_OK => .MSG_STARTED,
            dos.RETURN_WARN => if (held(dl)) .MSG_HELD else .MSG_NO_CODE,
            dos.RETURN_ERROR => .MSG_NO_MODE,
            else => if (code < 0) .MSG_NO_COMMAND else .MSG_START_FAILED,
        });
        app.showStatus();
        app.dimStart();
        // A start made now has left its notification already: taken here,
        // it reads the devices and events once, and where none came - the
        // code was started already, or no notification is asked for -
        // they are read here.
        if (!app.noticesCame()) app.afterStart();
    }

    /// What the start brings read again: the devices, the events.
    fn afterStart(app: *App) void {
        app.devices_read = false;
        app.readPage();
    }

    // --- the pages -------------------------------------------------------------------

    /// The page now shown, as the tabs say, read where it needs to be.
    fn turned(app: *App) void {
        var shown: usize = 0;
        _ = app.ib.GetAttr(ct.CLICKTAB_Current, app.tabs, &shown);
        app.page = shown;
        app.readPage();
    }

    /// The page shown read where it needs to be: the devices once since
    /// they may have changed, the events each time.
    fn readPage(app: *App) void {
        switch (app.page) {
            page_devices => if (!app.devices_read) app.readDevices(),
            page_events => app.readEvents(),
            else => {},
        }
    }

    fn readTables(app: *App) void {
        const root = app.root orelse return;
        tables.read(app.sys, app.words, &root, &app.tables_rows, &app.cells);
        app.showRows(page_tables, app.tables_list, &app.tables_rows);
    }

    /// The devices read again, and the resources of the one picked where
    /// it is still there.
    fn readDevices(app: *App) void {
        const ab = app.ab orelse return;
        app.busy(true);
        defer app.busy(false);
        devices.read(app.sys, ab, app.words, &app.table, &app.devices_rows, &app.cells);
        app.devices_read = true;
        if (app.devices_rows.count == 0) {
            for (&app.cells) |*cell| cell.clear();
            app.cells[0].word(app.words, if (app.codeStarted()) .MSG_NO_DEVICES else .MSG_DEVICES_NOT_STARTED);
            _ = app.devices_rows.add(app.sys, &app.cells, 0, 0, 0);
            app.picked = null;
        }
        app.showRows(page_devices, app.devices_list, &app.devices_rows);
        if (app.picked) |node| {
            if (app.deviceIndex(node) == null) app.picked = null;
        }
        app.readResources();
    }

    fn deviceIndex(app: *App, node: *acpi.AcpiNode) ?usize {
        for (app.table.devices[0..app.table.count], 0..) |*device, index| {
            if (device.node == node) return index;
        }
        return null;
    }

    /// The row picked in the devices' list taken as the device picked.
    fn pickDevice(app: *App) void {
        var at: usize = 0;
        _ = app.ib.GetAttr(lb.LISTBROWSER_SelectedRow, app.devices_list, &at);
        if (at == 0) return;
        const row: *const lb.Row = @ptrFromInt(at);
        if (row.user_data >= app.table.count) return;
        const node = app.table.devices[row.user_data].node;
        if (app.picked == node) return;
        app.picked = node;
        app.busy(true);
        defer app.busy(false);
        app.readResources();
    }

    /// The resources of the device picked, and the line over them.
    fn readResources(app: *App) void {
        const sys = app.sys;
        const words = app.words;
        const line = &app.resources_line;
        line.clear();
        if (app.picked) |node| {
            const ab = app.ab orelse return;
            var path: [devices.path_room]u8 = @splat(0);
            _ = ab.GetAcpiPath(node, &path, devices.path_room);
            line.say(words, .MSG_RESOURCES_OF, .{@as([*:0]const u8, @ptrCast(&path))});
            devices.readResources(sys, ab, words, node, &app.resources_rows, &app.cells);
        } else {
            line.word(words, .MSG_PICK_DEVICE);
            app.resources_rows.begin(sys);
        }
        app.showRows(page_devices, app.resources_list, &app.resources_rows);
        if (line_file.same(line.slice(), app.shown_resources_line.slice())) return;
        app.shown_resources_line = line.*;
        app.set(page_devices, app.resources_gadget, &.{ pair(tx.TEXT_Text, @intFromPtr(app.shown_resources_line.ptr())), .{} });
    }

    fn readEvents(app: *App) void {
        const ab = app.ab orelse return;
        const total = events.read(app.sys, ab, app.words, &app.event_list, &app.events_rows, &app.cells);
        if (total == 0) {
            for (&app.cells) |*cell| cell.clear();
            app.cells[0].word(app.words, if (app.codeStarted()) .MSG_NO_EVENTS else .MSG_EVENTS_NOT_STARTED);
            _ = app.events_rows.add(app.sys, &app.cells, 0, 0, 0);
        }
        app.showRows(page_events, app.events_list, &app.events_rows);
    }

    /// The notifications that wait taken, each a row at the top of the
    /// list - the oldest going where there are more than it keeps - and
    /// what they bring read again: a start's devices and events, a
    /// device come or gone. True where a start's were read.
    fn noticesCame(app: *App) bool {
        const sys = app.sys;
        const ab = app.ab orelse return false;
        const notify = app.notify orelse return false;
        var notice: acpi.AcpiNotice = .{};
        var any = false;
        var devices_changed = false;
        var started = false;
        while (ab.NextAcpiNotify(notify, &notice)) {
            if (!any) {
                _ = app.ib.SetAttrsTagList(app.notices_list, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, lb.LISTBROWSER_DETACH), .{} });
                any = true;
            }
            if (notice.missed != 0) {
                for (&app.cells) |*cell| cell.clear();
                app.cells[3].say(app.words, .MSG_NOTICES_MISSED, .{notice.missed});
                app.addNoticeRow();
            }
            events.noticeCells(sys, app.dl, ab, app.words, &notice, &app.cells);
            app.addNoticeRow();
            switch (notice.value) {
                acpi.ACPI_NOTIFY_STARTED => started = true,
                acpi.ACPI_NOTIFY_BUS_CHECK, acpi.ACPI_NOTIFY_DEVICE_CHECK, acpi.ACPI_NOTIFY_EJECT_REQUEST => devices_changed = true,
                else => {},
            }
        }
        if (any) {
            app.set(page_events, app.notices_list, &.{
                pair(lb.LISTBROWSER_Rows, @intFromPtr(&app.notice_rows)),
                .{},
            });
        }
        if (started) {
            app.status.clear();
            app.status.word(app.words, .MSG_STARTED);
            app.showStatus();
            app.dimStart();
            app.afterStart();
        } else if (devices_changed) {
            app.devices_read = false;
            app.readPage();
        }
        return started;
    }

    /// The cells made a row at the top of the notifications, the oldest
    /// given back where there are more than the list keeps - its list
    /// taken from the gadget, by the caller.
    fn addNoticeRow(app: *App) void {
        const sys = app.sys;
        var texts: [events.notice_column_count][*:0]const u8 = undefined;
        for (&texts, app.cells[0..events.notice_column_count]) |*text, *cell| text.* = cell.ptr();
        const row = lb.allocRow(sys, &texts, 0) orelse return;
        row.user_data = app.notice_number;
        app.notice_number += 1;
        sys.AddHead(&app.notice_rows, &row.node);
        app.notice_count += 1;
        if (app.notice_count <= events.notices_most) return;
        const oldest = sys.RemTail(&app.notice_rows) orelse return;
        lb.freeRow(sys, @fieldParentPtr("node", oldest));
        app.notice_count -= 1;
    }

    /// The name in the field read, or its method run with the arguments
    /// typed, and what it answered shown.
    fn runEvaluate(app: *App) void {
        const ab = app.ab orelse return;
        const sys = app.sys;
        const words = app.words;
        const path = app.textOf(app.path_field);
        if (path[0] == 0) return;
        if (!evaluate.parse(app.textOf(app.args_field), &app.args)) {
            app.answer_rows.begin(sys);
            for (&app.cells) |*cell| cell.clear();
            app.cells[0].say(words, .MSG_EVAL_TOO_MANY, .{@as(u32, evaluate.args_most)});
            _ = app.answer_rows.add(sys, &app.cells, 0, 0, 0);
        } else {
            app.busy(true);
            defer app.busy(false);
            evaluate.run(sys, ab, words, path, &app.args, &app.answer_rows, &app.cells);
        }
        app.showRows(page_evaluate, app.answer_list, &app.answer_rows);
    }

    // --- the tick ---------------------------------------------------------------------

    fn timerMask(app: *const App) u32 {
        const port = app.timer_port orelse return 0;
        if (!app.timer_open) return 0;
        return @as(u32, 1) << @intCast(port.sig_bit);
    }

    fn notifyMask(app: *const App) u32 {
        if (app.notify == null or app.notify_bit < 0) return 0;
        return @as(u32, 1) << @intCast(app.notify_bit);
    }

    fn startTimer(app: *App) void {
        if (!app.timer_open or app.timer_out) return;
        app.timer_req.node.command = timer.TR_ADDREQUEST;
        app.timer_req.time = timer.TimeVal.fromMicros(tick_us);
        app.sys.SendIO(&app.timer_req.node);
        app.timer_out = true;
    }

    /// A tick, once its signal came: the events read again where their
    /// page is shown.
    fn ticked(app: *App) void {
        if (!app.timer_out or app.sys.CheckIO(&app.timer_req.node) == null) return;
        _ = app.sys.WaitIO(&app.timer_req.node);
        app.timer_out = false;
        app.startTimer();
        if (app.page == page_events) app.readEvents();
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

    /// Every row the window made given back, once its gadgets are gone.
    fn freeRows(app: *App) void {
        const sys = app.sys;
        app.tables_rows.free(sys);
        app.devices_rows.free(sys);
        app.resources_rows.free(sys);
        app.events_rows.free(sys);
        app.answer_rows.free(sys);
        lb.freeRows(sys, &app.notice_rows);
    }
};

fn button(ib: *IntuitionBase, label: [*:0]const u8, id: usize, usable: bool) ?*Object {
    return ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{
        pair(gc.GA_Text, @intFromPtr(label)),
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_Disabled, @intFromBool(!usable)),
        .{},
    });
}

fn listOf(ib: *IntuitionBase, id: usize, columns: []lb.Column, rows: *exec.List) ?*Object {
    return ib.NewObjectTagList(null, lb.LISTBROWSER_CLASS, &[_]TagItem{
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        pair(lb.LISTBROWSER_Columns, @intFromPtr(columns.ptr)),
        pair(lb.LISTBROWSER_Rows, @intFromPtr(rows)),
        .{},
    });
}

fn textGadget(ib: *IntuitionBase, text: [*:0]const u8) ?*Object {
    return ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{
        pair(tx.TEXT_RoomFor, @intFromPtr(status_room)),
        pair(tx.TEXT_Clipped, 1),
        pair(tx.TEXT_Text, @intFromPtr(text)),
        .{},
    });
}

fn field(ib: *IntuitionBase, id: usize, most: usize) ?*Object {
    return ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{
        pair(gc.GA_ID, id),
        pair(gc.GA_RelVerify, 1),
        pair(gc.GA_TabCycle, 1),
        pair(gc.STRINGA_MaxChars, most),
        .{},
    });
}

/// The window's whole layout, or null when something could not be made.
/// A function of its own: its tag lists are a kilobyte of stack, given
/// back once the window is made rather than held through the loop.
noinline fn buildLayout(app: *App) ?*Object {
    const ib = app.ib;
    const words = app.words;
    const row_height = fontHeight(app);
    const list_width = window_columns * fontWidth(app);
    const usable = app.ab != null and app.root != null and !app.codeStarted();

    app.status_gadget = textGadget(ib, app.shown_status.ptr());
    app.start_button = button(ib, words.get(.MSG_START), ID_START, usable);
    const top = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.status_gadget orelse return null)),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.start_button orelse return null)),
        pair(lg.CHILDA_WeightWidth, 0),
        .{},
    }) orelse return null;

    // The tables.
    app.tables_list = listOf(ib, ID_TABLES, &app.tables_columns, &app.tables_rows.shown);
    app.pages[page_tables] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.tables_list orelse return null)),
        pair(lg.CHILDA_MinHeight, (rows_shown + part_rows_shown) * row_height + 48),
        pair(lg.CHILDA_MinWidth, list_width),
        .{},
    }) orelse return null;

    // The devices and what the one picked uses.
    app.devices_list = listOf(ib, ID_DEVICES, &app.devices_columns, &app.devices_rows.shown);
    app.resources_gadget = textGadget(ib, app.shown_resources_line.ptr());
    app.resources_list = listOf(ib, ID_RESOURCES, &app.resources_columns, &app.resources_rows.shown);
    app.pages[page_devices] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 4),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.devices_list orelse return null)),
        pair(lg.CHILDA_MinHeight, rows_shown * row_height + 24),
        pair(lg.CHILDA_WeightHeight, 3),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.resources_gadget orelse return null)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.resources_list orelse return null)),
        pair(lg.CHILDA_MinHeight, part_rows_shown * row_height + 24),
        pair(lg.CHILDA_WeightHeight, 2),
        .{},
    }) orelse return null;

    // The events and the notifications.
    app.events_list = listOf(ib, ID_EVENTS, &app.events_columns, &app.events_rows.shown);
    app.notices_list = listOf(ib, ID_NOTICES, &app.notices_columns, &app.notice_rows);
    const notices_group = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_FrameTitle, @intFromPtr(words.get(.MSG_NOTICES))),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.notices_list orelse return null)),
        pair(lg.CHILDA_MinHeight, part_rows_shown * row_height + 24),
        .{},
    }) orelse return null;
    app.pages[page_events] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 4),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.events_list orelse return null)),
        pair(lg.CHILDA_MinHeight, rows_shown * row_height + 24),
        pair(lg.CHILDA_WeightHeight, 3),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(notices_group)),
        pair(lg.CHILDA_WeightHeight, 2),
        .{},
    }) orelse return null;

    // A name read or run.
    app.path_field = field(ib, ID_PATH, evaluate.path_most);
    app.args_field = field(ib, ID_ARGS, evaluate.args_text_most);
    app.run_button = button(ib, words.get(.MSG_RUN), ID_RUN, app.ab != null);
    app.answer_list = listOf(ib, ID_ANSWER, &app.answer_columns, &app.answer_rows.shown);
    const asked = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.path_field orelse return null)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_PATH))),
        pair(lg.CHILDA_WeightWidth, 2),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.args_field orelse return null)),
        pair(lg.CHILDA_Label, @intFromPtr(words.get(.MSG_ARGS))),
        pair(lg.CHILDA_WeightWidth, 3),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.run_button orelse return null)),
        pair(lg.CHILDA_WeightWidth, 0),
        .{},
    }) orelse return null;
    const warning = textGadget(ib, words.get(.MSG_EVAL_WARNING)) orelse return null;
    app.pages[page_evaluate] = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 4),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(asked)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(warning)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(app.answer_list orelse return null)),
        .{},
    }) orelse return null;

    app.tabs = ib.NewObjectTagList(null, ct.CLICKTAB_CLASS, &[_]TagItem{
        pair(gc.GA_ID, ID_TABS),
        pair(ct.CLICKTAB_Labels, @intFromPtr(&app.tab_labels)),
        .{},
    }) orelse return null;
    const book = ib.NewObjectTagList(null, pgc.PAGE_CLASS, &[_]TagItem{
        pair(pgc.PAGE_Pages, @intFromPtr(&app.pages)),
        pair(pgc.PAGE_Tabs, @intFromPtr(app.tabs)),
        pair(pgc.PAGE_Current, app.page),
        .{},
    }) orelse return null;

    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_VERT),
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 6),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(top)),
        pair(lg.CHILDA_WeightHeight, 0),
        pair(lg.LAYOUTA_AddChild, @intFromPtr(book)),
        .{},
    });
}

/// How wide a character of the screen's font is, which the lists are
/// measured in.
fn fontWidth(app: *App) usize {
    const screen = app.ib.LockPubScreen(null) orelse return 8;
    defer app.ib.UnlockPubScreen(null, screen);
    const info = app.ib.GetScreenDrawInfo(screen);
    defer app.ib.FreeScreenDrawInfo(screen, info);
    const font = info.font orelse return 8;
    var extent = graphics.FontExtent{};
    app.gb.FontExtent(font, &extent);
    return @max(@as(usize, @intCast(@max(extent.width, 6))), 6);
}

/// How tall a row of the screen's font is, which the lists' least
/// heights are measured in.
fn fontHeight(app: *App) usize {
    const screen = app.ib.LockPubScreen(null) orelse return 16;
    defer app.ib.UnlockPubScreen(null, screen);
    const info = app.ib.GetScreenDrawInfo(screen);
    defer app.ib.FreeScreenDrawInfo(screen, info);
    const font = info.font orelse return 16;
    var extent = graphics.FontExtent{};
    app.gb.FontExtent(font, &extent);
    return @max(@as(usize, @intCast(@max(extent.height, 8))), 8);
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
    var first_page: usize = page_tables;
    if (argv[arg_page] != 0) {
        const asked: [*:0]const u8 = @ptrFromInt(argv[arg_page]);
        first_page = for (page_words, 0..) |word, index| {
            if (sameWord(asked, word)) break index;
        } else {
            _ = words.printf(dl, .MSG_BAD_PAGE, .{@as([*:0]const u8, COMMAND_NAME)});
            return dos.RETURN_ERROR;
        };
    }

    var libraries: [7]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    const wanted = [_][*:0]const u8{
        intuition.INTUITIONNAME, graphics.GRAPHICSNAME, lb.LISTBROWSER_LIBRARY, st.STRING_LIBRARY,
        tx.TEXT_LIBRARY,         ct.CLICKTAB_LIBRARY,   pgc.PAGE_LIBRARY,
    };
    for (wanted, 0..) |name, index| {
        libraries[index] = sys.OpenLibrary(name, 0) orelse {
            _ = words.printf(dl, .MSG_NO_LIBRARY, .{ @as([*:0]const u8, COMMAND_NAME), name });
            return dos.RETURN_FAIL;
        };
    }
    const ib: *IntuitionBase = @ptrCast(libraries[0].?);

    const memory = sys.AllocVec(@sizeOf(App), exec.MEMF_ANY | exec.MEMF_CLEAR) orelse {
        _ = words.printf(dl, .MSG_NO_MEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    const app: *App = @ptrCast(@alignCast(memory));
    // A resource is never closed: OpenResource only finds it.
    app.* = .{
        .sys = sys,
        .dl = dl,
        .ib = ib,
        .gb = @ptrCast(libraries[1].?),
        .ab = @ptrCast(sys.OpenResource(acpi.ACPINAME)),
        .words = &words,
        .page = first_page,
    };
    app.tables_rows.init(tables.column_count);
    app.devices_rows.init(devices.column_count);
    app.resources_rows.init(devices.resource_column_count);
    app.events_rows.init(events.column_count);
    app.answer_rows.init(evaluate.column_count);
    app.notice_rows.init(.unknown);
    defer app.freeRows();
    fillColumns(&words, &app.tables_columns, &tables.column_titles, &tables.column_weights, &tables.column_flags);
    fillColumns(&words, &app.devices_columns, &devices.column_titles, &devices.column_weights, &devices.column_flags);
    fillColumns(&words, &app.resources_columns, &devices.resource_column_titles, &devices.resource_column_weights, &devices.resource_column_flags);
    fillColumns(&words, &app.events_columns, &events.column_titles, &events.column_weights, &events.column_flags);
    fillColumns(&words, &app.notices_columns, &events.notice_column_titles, &events.notice_column_weights, &events.notice_column_flags);
    fillColumns(&words, &app.answer_columns, &evaluate.column_titles, &evaluate.column_weights, &evaluate.column_flags);
    for (tab_titles, 0..) |title, index| app.tab_labels[index] = words.get(title);

    if (tables.rootOfBoard(sys)) |address| app.root = hw.rootAt(address);
    app.sayFirmware();
    app.shown_status = app.status;
    app.resources_line.word(&words, .MSG_PICK_DEVICE);
    app.shown_resources_line = app.resources_line;
    app.readTables();

    // Told of every notification, from now on.
    if (app.ab) |ab| {
        app.notify_bit = sys.AllocSignal(-1);
        if (app.notify_bit >= 0) {
            app.notify = ab.AddAcpiNotify(null, sys.FindTask(null).?, @as(u32, 1) << @intCast(app.notify_bit));
        }
    }
    defer {
        if (app.ab) |ab| ab.RemAcpiNotify(app.notify);
        if (app.notify_bit >= 0) sys.FreeSignal(app.notify_bit);
    }

    app.timer_port = sys.CreateMsgPort();
    if (app.timer_port) |port| {
        app.timer_req.node.message.reply_port = port;
        app.timer_req.node.message.length = @sizeOf(timer.TimeRequest);
        app.timer_open = sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &app.timer_req.node, 0) == 0;
    }
    defer app.stopTimer();

    const layout = buildLayout(app) orelse {
        _ = words.printf(dl, .MSG_NO_MEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    app.object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        pair(wn.WA_Title, @intFromPtr(words.get(.MSG_WINDOW_TITLE))),
        pair(wn.WA_ScreenTitle, @intFromPtr(SCREEN_TITLE)),
        pair(wn.WA_CloseGadget, 1),
        pair(wn.WA_DragBar, 1),
        pair(wn.WA_DepthGadget, 1),
        pair(wn.WA_SizeGadget, 1),
        pair(wn.WA_Activate, 1),
        pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = words.printf(dl, .MSG_NO_MEMORY, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    };
    defer ib.DisposeObject(app.object);
    var open = wc.WmOpen{};
    if (ib.SendMessage(app.object.?, @ptrCast(&open)) == 0) {
        _ = words.printf(dl, .MSG_NO_WINDOW, .{@as([*:0]const u8, COMMAND_NAME)});
        return dos.RETURN_FAIL;
    }
    var at: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, app.object.?, &at);
    app.window = @ptrFromInt(at);

    app.readPage();
    app.startTimer();

    var code_word: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code_word };
    while (true) {
        var mask: usize = 0;
        _ = ib.GetAttr(wc.WINDOWA_SigMask, app.object.?, &mask);
        const got = sys.Wait(@as(u32, @intCast(mask)) | app.notifyMask() | app.timerMask() | exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_OK;
        if (got & app.notifyMask() != 0) _ = app.noticesCame();
        if (got & app.timerMask() != 0) app.ticked();

        while (true) {
            const word = ib.SendMessage(app.object.?, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
                wc.WMHI_GADGETUP => switch (word & wc.WMHI_GADGETMASK) {
                    ID_TABS => app.turned(),
                    ID_START => app.startPressed(),
                    ID_DEVICES => app.pickDevice(),
                    ID_PATH, ID_ARGS => if (entered(code_word)) app.runEvaluate(),
                    ID_RUN => app.runEvaluate(),
                    else => {},
                },
                else => {},
            }
        }
    }
}
