// SPDX-License-Identifier: MIT
//! HTMLTime: how long html.library takes to read a page into a document,
//! and with PAGE to show it. Built against the SDK only.
//!
//!   HTMLTime FILE/M/A,ROUNDS/K/N,XML/S,PAGE/S,WIDTH/K/N,HEIGHT/K/N
//!
//! Each file is read into memory once, then read into a document ROUNDS
//! times (5 if not given) by `ParseHTMLTagList` - as XML with XML -, and
//! the fastest and the mean are printed with the page's size, how many
//! nodes its tree has, the encoding it was read in, its quirks mode, and
//! what the document keeps: the memory free before the last one was
//! made, less the memory free after. The file's own reading is timed
//! apart, so a page on a share or a slow disk times html.library alone.
//! The host's measure of the same pages is the plan's (docs/html-css-plan
//! row 3), made with the `html` module built as the disk builds it.
//!
//! **PAGE** (1.1) goes on to what a reader waits for, as the html and
//! css plan's row 12 measures it on each machine: the last document made
//! a page in the system's look (`CreatePageTagList`), its style sheets
//! and pictures read from the files beside it as HTMLView reads them,
//! on a stack of 512 KB as html.datatype lays a page out on;
//! laid out for a viewport of WIDTH by HEIGHT pixels (1280 by 720 unless
//! they say: the width the corpus is laid out at against Chrome); its
//! first view drawn off screen, into a bitmap of the default public
//! screen's format; then every view down to its end, as a reader
//! scrolling through it draws them; a scroll of a cursor key's 40 pixels
//! and a wheel notch's 120 drawn at eight places down it; the page laid
//! out again as it is, ROUNDS times, and once 200 pixels narrower; and
//! the first link hovered and left (`SetNodeState`); and (1.2) its first
//! thirty links hovered one after another, as a pointer goes over them -
//! with html.library 1.9 styled again where a state reaches, painted
//! again where only what is drawn changes, laid out again else: how many
//! changed nothing drawn (`damage` empty), how many were drawn again,
//! how long each took on average and at most. (1.3, with html.library
//! 1.15) A reader's wheel down the whole page, a notch of 120 pixels at
//! a time, each view drawn whole as html.datatype 2.5 draws it; then
//! as 2.6 does, put together from tiles 256 pixels high and as wide as
//! the page (2048 at most), kept as they come into view (`DrawPageTagList`'s `HDPL_PAGE`), what is bound
//! to the viewport drawn over them (`HDPL_VIEWPORT`): the mean and the
//! most of a notch, and how many tiles were drawn. (1.4, with
//! html.library 1.16) Of the thirty links, where each damaged - only
//! what changed, where only what is drawn changed -: how large that was
//! on average, how long it took to draw it again into the view, and how
//! long the view drawn whole there. (1.5, with html.library 1.20) A
//! page that moves: sixty frames of its animations (`AnimatePage`), and
//! where each damaged, drawn as html.datatype 2.9 drew it - the rows of
//! tiles it touches drawn again - and, where it moved only the boxes that
//! move (`MovedPart`), as 2.10 does: those (`HDPL_MOVING`) and what is
//! bound drawn over the tiles as they are; each view of the wheel put
//! together from tiles held against it drawn whole, pixel by pixel; and
//! each of the thirty links hovered again, the view before drawn whole
//! and where it damaged drawn again over it, held against the view after
//! drawn whole. (1.6) The views a page apart down the page, each put
//! together from tiles as html.datatype 2.11 puts them together after a
//! change and as the reader pages down - the first view's tiles all
//! drawn, the next's those that come into it -: one after another on the
//! task, and (with html.library 1.23) at once, a job for each tile but
//! one posted to the other cores (`PostWork`) on a stack of its own,
//! each job and the task drawing the next tile not yet taken; the first
//! view's time and a page down's, the tiles' part of each and the views
//! drawn whole, each view held against it drawn whole.
//! With each the time, and
//! what the page keeps:
//! the memory free before it was made less the memory free after - its
//! sheets, styles, boxes, display list, fonts and pictures - and,
//! once it is disposed of, what it did not give back.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const html = sdk.html;
const rtg = sdk.rtg;
const address = sdk.http.address;
const timer = sdk.devices.timer;
const screens = intuition.screens;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const TimerBase = timer.TimerBase;
const RastPort = graphics.RastPort;
const Location = address.Location;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "HTMLTime";
const VERSION_STRING = "\x00$VER: HTMLTime 1.6 (08.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FILE/M/A,ROUNDS/K/N,XML/S,PAGE/S,WIDTH/K/N,HEIGHT/K/N";
const arg_file = 0;
const arg_rounds = 1;
const arg_xml = 2;
const arg_page = 3;
const arg_width = 4;
const arg_height = 5;

const default_width = 1280;
const default_height = 720;
/// How far a cursor key scrolls, and a notch of the wheel, in pixels: as
/// far as a browser's, and HTMLView's.
const key_step = 40;
const wheel_step = 120;
/// How many places down the page a scroll is drawn at.
const scroll_places = 8;

const MSG_NOLIBRARY = "%s: no %s\n";
const MSG_NOFILE = "%s: not read - ";
const MSG_NOMEMORY = "%s: no memory for its %lu bytes\n";
const MSG_NOTMADE = "%s: no memory for its document\n";
const MSG_READ = "%s: %lu bytes from the file in %lu us\n";
const MSG_MADE = "  %lu nodes, %s, %s: read in %lu us (mean %lu of %lu), keeps %lu KB\n";
const MSG_XML = "  XML error %lu at line %lu, column %lu\n";
const MSG_TOOLONG = "%s: the name is too long\n";
const MSG_NOPAGE = "  no memory for its page\n";
const MSG_NOSTAGE = "  no room for a %lux%lu picture to draw it in\n";
const MSG_MADEPAGE = "  page made in %lu us: %lu files read, %lu bytes; keeps %lu KB\n";
const MSG_NOLAYOUT = "  no memory to lay it out for %lux%lu\n";
const MSG_LAID = "  laid out for %lux%lu in %lu us: %lux%lu pixels; the page keeps %lu KB\n";
const MSG_FIRST = "  first view drawn in %lu us: %lu us from the file\n";
const MSG_WHOLE = "  all %lu views drawn in %lu us: %lu us from the file; %lu files read in all, the page keeps %lu KB\n";
const MSG_SCROLL = "  a scroll drawn: %lu pixels in %lu us, %lu in %lu us (mean of %lu places)\n";
const MSG_AGAIN = "  laid out again in %lu us (mean %lu of %lu); %lu pixels narrower in %lu us\n";
const MSG_HOVER = "  a link hovered and left: in %lu and %lu us\n";
const MSG_LINKS = "  %lu links hovered one after another: %lu changed nothing drawn, %lu drawn again; %lu us on average, %lu at most\n";
const MSG_NOLINK = "  no link to hover\n";
const MSG_REDRAWN = "    where they damaged: %lu by %lu pixels on average, drawn again in %lu us; the view drawn whole there in %lu us\n";
const MSG_HOVER_UNLIKE = "    drawn again where they damaged against drawn whole: %lu pixels unlike, in %lu of %lu\n";
const MSG_WHEEL = "  the wheel down the page, %lu notches: drawn whole %lu us a notch, %lu at most\n";
const MSG_TILED = "    in tiles: %lu us a notch, %lu at most; %lu tiles drawn, %lu KB\n";
const MSG_UNLIKE = "    put together against drawn whole: %lu pixels unlike, in %lu of %lu views\n";
const MSG_NOTILES = "    not in tiles: the page may not be drawn in parts\n";
const MSG_NOTILEROOM = "    not in tiles: no room for them\n";
const MSG_GONE = "  disposed of: %lu KB not given back\n";
const MSG_PAGED = "  the views a page apart in tiles drawn anew, %lu views, %lu tiles: one after another the first in %lu us (its tiles %lu), a page down %lu us (its tiles %lu; %lu at most)\n";
const MSG_PAGED_AT_ONCE = "    at once on %lu cores: the first in %lu us (its tiles %lu), a page down %lu us (its tiles %lu; %lu at most)\n";
const MSG_PAGED_WHOLE = "    drawn whole: the first in %lu us, a page down %lu us\n";
const MSG_PAGED_UNLIKE = "    put together against drawn whole: %lu pixels unlike in %lu of %lu views one after another, %lu in %lu at once\n";
const MSG_FRAMES = "  its animations, %lu frames: %lu us a frame; %lu drew again, the rows of tiles they touch in %lu us; %lu moved only the boxes that move, those drawn over the tiles in %lu us\n";

/// Microseconds of timer.device's E-clock.
fn now(tb: *TimerBase) u64 {
    var ev: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&ev);
    return ev.toTicks() * 1_000_000 / rate;
}

/// The nodes of a document's tree, its own node among them: what a
/// template holds and a shadow root are counted too.
fn countNodes(top: *const html.Node) u64 {
    var count: u64 = 0;
    var at: ?*const html.Node = top;
    while (at) |n| {
        count += 1;
        if (n.content) |c| count += countNodes(c);
        if (n.shadow) |s| count += countNodes(s);
        if (n.first) |f| {
            at = f;
            continue;
        }
        var up: ?*const html.Node = n;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == top) break;
            if (u.next) |next| {
                at = next;
                break;
            }
        }
    }
    return count;
}

const quirks_names = [_][*:0]const u8{ "no quirks", "limited quirks", "quirks" };

/// The first thirty links of the page hovered one after another, as a
/// pointer goes over them, and the last left: how many changed nothing
/// drawn, how long each took.
fn hoverLinks(hb: *HTMLBase, dl: *DosBase, tb: *TimerBase, show: *const Show, stage: Stage, page: *html.Page, top: *const html.Node) void {
    const view: i32 = @intCast(show.height);
    const width: i32 = @intCast(show.width);
    var across: u64 = 0;
    var down: u64 = 0;
    var part_us: u64 = 0;
    var whole_us: u64 = 0;
    var links: [30]*html.Node = undefined;
    const count = hb.QueryHTMLAll(top, "a[href]", &links, links.len);
    if (count == 0) return;
    var nothing: u64 = 0;
    var total: u64 = 0;
    var most: u64 = 0;
    // Each hover again, untimed: the view before it drawn whole, the
    // damage drawn again over it, held against the view after it drawn
    // whole.
    const check = Stage.make(show.gb, show);
    defer if (check) |c| c.free(show.gb);
    var unlike: u64 = 0;
    var unlike_hovers: u64 = 0;
    for (links[0..@min(count, links.len)]) |link| {
        var damage: graphics.Rect = .{};
        const start = now(tb);
        _ = hb.SetNodeState(page, link, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, &damage);
        const took = now(tb) - start;
        total += took;
        most = @max(most, took);
        if (damage.width() <= 0 or damage.height() <= 0) {
            nothing += 1;
            continue;
        }
        // The view with the damage at its top drawn whole, then the
        // damage within it drawn again.
        const y: i32 = @max(damage.min_y, 0);
        var at = now(tb);
        drawView(hb, show, stage, page, y, 0, view);
        whole_us += now(tb) - at;
        const part = graphics.Rect{ .min_x = @max(damage.min_x, 0), .min_y = y, .max_x = @min(damage.max_x, width), .max_y = @min(damage.max_y, y + view) };
        at = now(tb);
        if (part.max_x > part.min_x and part.max_y > part.min_y) hb.DrawPage(page, stage.rp, 0, -y, &part);
        part_us += now(tb) - at;
        across += @intCast(damage.width());
        down += @intCast(damage.height());
        if (check) |c| {
            var again: graphics.Rect = .{};
            _ = hb.SetNodeState(page, link, html.HTMLSTATE_HOVER, 0, &again);
            drawView(hb, show, stage, page, y, 0, view);
            again = .{};
            _ = hb.SetNodeState(page, link, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, &again);
            const redo = graphics.Rect{ .min_x = @max(again.min_x, 0), .min_y = @max(again.min_y, y), .max_x = @min(again.max_x, width), .max_y = @min(again.max_y, y + view) };
            if (redo.max_x > redo.min_x and redo.max_y > redo.min_y) hb.DrawPage(page, stage.rp, 0, -y, &redo);
            drawView(hb, show, c, page, y, 0, view);
            const differ = unlikePixels(stage.surface, c.surface);
            unlike += differ;
            if (differ > 0) unlike_hovers += 1;
        }
    }
    var damage: graphics.Rect = .{};
    _ = hb.SetNodeState(page, links[@min(count, links.len) - 1], html.HTMLSTATE_HOVER, 0, &damage);
    const hovered: u64 = @min(count, links.len);
    _ = Printf(dl, MSG_LINKS, .{ hovered, nothing, hovered - nothing, total / hovered, most });
    const drawn = hovered - nothing;
    if (drawn > 0) _ = Printf(dl, MSG_REDRAWN, .{ across / drawn, down / drawn, part_us / drawn, whole_us / drawn });
    if (drawn > 0 and check != null) _ = Printf(dl, MSG_HOVER_UNLIKE, .{ unlike, unlike_hovers, drawn });
}

/// Whether html.library draws the boxes that move apart (1.20).
fn moves(hb: *HTMLBase) bool {
    return hb.lib().revision >= 20 or hb.lib().version > html.HTML_VERSION;
}

/// The page's animations, `frame_count` frames of them as html.datatype
/// shows them: each frame's time; where it damaged, the rows of tiles it
/// touches drawn again, as 2.9 drew them; and where it moved only the
/// boxes that move, those and what is bound drawn over the tiles as they
/// are, as 2.10 does. Nothing said of a page that does not move.
fn timeFrames(hb: *HTMLBase, dl: *DosBase, tb: *TimerBase, show: *const Show, stage: Stage, page: *html.Page) void {
    var damage: graphics.Rect = .{};
    if (hb.AnimatePage(page, &damage) == 0) return;
    const width: i32 = @intCast(show.width);
    var frames: u64 = 0;
    var frame_us: u64 = 0;
    var drawn: u64 = 0;
    var rows_us: u64 = 0;
    var moved: u64 = 0;
    var moving_us: u64 = 0;
    while (frames < frame_count) {
        damage = .{};
        var start = now(tb);
        const next = hb.AnimatePage(page, &damage);
        frame_us += now(tb) - start;
        frames += 1;
        if (next == 0) break;
        if (damage.width() <= 0 or damage.height() <= 0) continue;
        drawn += 1;
        const top: i32 = @divFloor(@max(damage.min_y, 0), tile_side) * tile_side;
        const bottom: i32 = (@divFloor(@max(damage.max_y - 1, 0), tile_side) + 1) * tile_side;
        const rows = graphics.Rect{ .min_y = top, .max_x = width, .max_y = bottom };
        start = now(tb);
        hb.DrawPage(page, stage.rp, 0, -top, &rows);
        rows_us += now(tb) - start;
        var part: graphics.Rect = .{};
        if (moves(hb) and hb.MovedPart(page, &part)) {
            moved += 1;
            start = now(tb);
            _ = hb.DrawPageTagList(page, stage.rp, 0, -part.min_y, &part, &moving_part);
            _ = hb.DrawPageTagList(page, stage.rp, 0, -part.min_y, &part, &viewport_part);
            moving_us += now(tb) - start;
        }
    }
    _ = Printf(dl, MSG_FRAMES, .{ frames, frame_us / frames, drawn, rows_us / @max(drawn, 1), moved, moving_us / @max(moved, 1) });
}

/// How many frames of a page's animations are timed.
const frame_count = 60;

/// The file's bytes in memory of their own, given back with FreeVec;
/// null, said why, where it cannot be read.
fn readFile(sys: *ExecBase, dl: *DosBase, name: [*:0]const u8, length: *usize) ?[*]u8 {
    const file = dl.Open(name, dos.MODE_OLDFILE) orelse {
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    };
    defer _ = dl.Close(file);
    // dos's Seek answers the old place: to the end, then back.
    _ = dl.Seek(file, 0, dos.OFFSET_END);
    const size = dl.Seek(file, 0, dos.OFFSET_BEGINNING);
    if (size < 0) {
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    }
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(@intCast(@max(size, 1)), exec.MEMF_ANY) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{ name, @as(u64, @intCast(size)) });
        return null;
    });
    const got = dl.Read(file, bytes, @intCast(size));
    if (got != size) {
        sys.FreeVec(bytes);
        _ = Printf(dl, MSG_NOFILE, .{name});
        _ = dl.PrintFault(dl.IoErr(), null);
        return null;
    }
    length.* = @intCast(size);
    return bytes;
}

/// What a page is measured with beyond the document: the libraries that
/// draw it, the screen whose format it is drawn in, and the viewport.
const Show = struct {
    gb: *GraphicsBase,
    friend: ?*RastPort,
    screen: html.Screen,
    width: u32,
    height: u32,
};

/// What the page names, read from the file it names: nothing from the
/// web. How many files and bytes are counted.
const Fetcher = struct {
    hook: html.FetchHook,
    sys: *ExecBase,
    dl: *DosBase,
    files: u64 = 0,
    bytes: u64 = 0,

    fn fetch(hook: *const html.FetchHook, name: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
        const f: *Fetcher = @ptrCast(@alignCast(hook.data.?));
        if (address.isWeb(std.mem.span(name))) return null;
        const file = f.dl.Open(name, dos.MODE_OLDFILE) orelse return null;
        defer _ = f.dl.Close(file);
        _ = f.dl.Seek(file, 0, dos.OFFSET_END);
        const size = f.dl.Seek(file, 0, dos.OFFSET_BEGINNING);
        if (size < 0) return null;
        const bytes: [*]u8 = @ptrCast(f.sys.AllocVec(@intCast(@max(size, 1)), exec.MEMF_ANY) orelse return null);
        if (f.dl.Read(file, bytes, @intCast(size)) != size) {
            f.sys.FreeVec(bytes);
            return null;
        }
        f.files += 1;
        f.bytes += @intCast(size);
        length.* = @intCast(size);
        return bytes;
    }

    fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
        _ = length;
        const f: *Fetcher = @ptrCast(@alignCast(hook.data.?));
        f.sys.FreeVec(@constCast(bytes));
    }
};

/// `name` as dos names it from its volume on - so that what the page
/// names is found beside it wherever the shell stands - into `into`; as
/// it is given where dos does not know it. False when it is too long.
fn wholeName(dl: *DosBase, name: []const u8, into: *Location) bool {
    var given: Location = .{};
    if (!given.take(name)) return false;
    if (dl.Lock(given.name(), dos.SHARED_LOCK)) |lock| {
        defer dl.UnLock(lock);
        var buffer: [address.location_most + 1]u8 = undefined;
        if (dl.NameFromLock(lock, &buffer, buffer.len)) return into.take(std.mem.sliceTo(&buffer, 0));
    }
    into.* = given;
    return true;
}

fn time(sys: *ExecBase, dl: *DosBase, hb: *HTMLBase, tb: *TimerBase, name: [*:0]const u8, rounds: u32, xml: bool, show: ?*const Show) void {
    var where: Location = .{};
    if (!wholeName(dl, std.mem.span(name), &where)) {
        _ = Printf(dl, MSG_TOOLONG, .{name});
        return;
    }
    const tags = [_]TagItem{
        .{ .tag = html.HTMLA_XML, .data = @intFromBool(xml) },
        .{ .tag = html.HTMLA_Address, .data = @intFromPtr(where.name()) },
        .{},
    };
    var length: usize = 0;
    const started = now(tb);
    const bytes = readFile(sys, dl, name, &length) orelse return;
    defer sys.FreeVec(bytes);
    const read_us = now(tb) - started;
    _ = Printf(dl, MSG_READ, .{ name, @as(u64, length), read_us });

    var best: u64 = ~@as(u64, 0);
    var total: u64 = 0;
    var last: u64 = 0;
    var kept: usize = 0;
    var document: ?*html.Document = null;
    var round: u32 = 0;
    while (round < rounds) : (round += 1) {
        if (document) |previous| hb.DisposeHTMLDocument(previous);
        const before = sys.AvailMem(exec.MEMF_ANY);
        const start = now(tb);
        document = hb.ParseHTMLTagList(bytes, length, &tags) orelse {
            _ = Printf(dl, MSG_NOTMADE, .{name});
            return;
        };
        const took = now(tb) - start;
        last = took;
        kept = before -| sys.AvailMem(exec.MEMF_ANY);
        best = @min(best, took);
        total += took;
    }
    const made = document.?;
    defer hb.DisposeHTMLDocument(made);
    _ = Printf(dl, MSG_MADE, .{
        countNodes(made.node),
        made.charset,
        quirks_names[@min(made.quirks, quirks_names.len - 1)],
        best,
        total / rounds,
        @as(u64, rounds),
        @as(u64, kept / 1024),
    });
    if (made.xml_error != html.HTMLXE_OK) {
        _ = Printf(dl, MSG_XML, .{ @as(u64, made.xml_error), @as(u64, made.error_line), @as(u64, made.error_column) });
    }
    if (show) |s| {
        var work: PageWork = .{ .sys = sys, .dl = dl, .hb = hb, .tb = tb, .document = made, .rounds = rounds, .show = s, .so_far = read_us + last };
        if (sys.NewStackRun(&PageWork.run, &work, page_stack) < 0) _ = Printf(dl, MSG_NOPAGE, .{});
    }
}

/// A page is laid out and drawn on a stack as large as html.datatype
/// lays one out on: its boxes are laid out by calls as deep as they are
/// in each other, deeper than a command's stack goes.
const page_stack = 512 * 1024;

const PageWork = struct {
    sys: *ExecBase,
    dl: *DosBase,
    hb: *HTMLBase,
    tb: *TimerBase,
    document: *html.Document,
    rounds: u32,
    show: *const Show,
    so_far: u64,

    fn run(arg: ?*anyopaque) callconv(.c) i32 {
        const w: *PageWork = @ptrCast(@alignCast(arg.?));
        timePage(w.sys, w.dl, w.hb, w.tb, w.document, w.rounds, w.show, w.so_far);
        return 0;
    }
};

/// A picture of the viewport's size, drawn into off screen.
const Stage = struct {
    surface: *rtg.Surface,
    rp: *RastPort,

    fn make(gb: *GraphicsBase, show: *const Show) ?Stage {
        const tags = [_]TagItem{
            .{ .tag = graphics.BMTAG_Width, .data = show.width },
            .{ .tag = graphics.BMTAG_Height, .data = show.height },
            if (show.friend) |f| .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(f) } else .{ .tag = graphics.BMTAG_Format, .data = @intFromEnum(rtg.PixelFormat.bgra32) },
            .{},
        };
        const surface = gb.AllocBitMapTagList(&tags) orelse return null;
        const on = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) }, .{} };
        const rp = gb.CreateRastPortTagList(&on) orelse {
            gb.FreeBitMap(surface);
            return null;
        };
        return .{ .surface = surface, .rp = rp };
    }

    fn free(stage: Stage, gb: *GraphicsBase) void {
        gb.FreeRastPort(stage.rp);
        gb.FreeBitMap(stage.surface);
    }
};

/// The view of the page from `y` down `height` pixels drawn on the stage
/// - the page's viewport moved there first, as a reader's scroll moves
/// it -, on the screen's ground.
fn drawView(hb: *HTMLBase, show: *const Show, stage: Stage, page: *html.Page, y: i32, from: i32, height: i32) void {
    const gb = show.gb;
    const ground = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = show.screen.ground }, .{} };
    gb.SetRPAttrs(stage.rp, &ground);
    gb.RectFill(stage.rp, &.{ .min_y = from, .max_x = @intCast(show.width), .max_y = from + height });
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, y, &damage);
    const area = graphics.Rect{ .min_y = y + from, .max_x = @intCast(show.width), .max_y = y + from + height };
    hb.DrawPage(page, stage.rp, 0, -y, &area);
}

/// A tile's height, and its most width, as html.datatype 2.6 keeps them:
/// as wide as the page up to that.
const tile_side = 256;
const most_width = 2048;
/// The most tiles across a view, and rows of them kept.
const most_across = 4;
const most_down = 12;

const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
const moving_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };

/// The wheel down the page, `wheel_step` pixels a notch: each view
/// drawn whole, then put together from tiles, as html.datatype 2.5 and
/// 2.6 draw them.
fn timeWheel(hb: *HTMLBase, dl: *DosBase, tb: *TimerBase, show: *const Show, stage: Stage, page: *html.Page, most: i32, page_w: i32) void {
    const gb = show.gb;
    const view: i32 = @intCast(show.height);
    const width: i32 = @intCast(show.width);
    var notches: u64 = 0;
    var total: u64 = 0;
    var longest: u64 = 0;
    var y: i32 = 0;
    while (true) : (y += wheel_step) {
        const at = @min(y, most);
        const start = now(tb);
        drawView(hb, show, stage, page, at, 0, view);
        const took = now(tb) - start;
        total += took;
        longest = @max(longest, took);
        notches += 1;
        if (at == most) break;
    }
    _ = Printf(dl, MSG_WHEEL, .{ notches, total / notches, longest });

    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, 0, &damage);
    const none: graphics.Rect = .{};
    if (!hb.DrawPageTagList(page, stage.rp, 0, 0, &none, &page_part)) {
        _ = Printf(dl, MSG_NOTILES, .{});
        return;
    }
    // A ring of rows of tiles, each as wide as the view: a row's place
    // in the ring is its number modulo the rows kept.
    const band = std.math.clamp(@divFloor(page_w + 63, 64) * 64, 64, most_width);
    const across: usize = @intCast(@divFloor(width + band - 1, band));
    const down: usize = @as(usize, @intCast(@divFloor(view + tile_side - 1, tile_side))) + 2;
    if (across > most_across or down > most_down) {
        _ = Printf(dl, MSG_NOTILEROOM, .{});
        return;
    }
    var tiles: [most_down][most_across]?Stage = @splat(@splat(null));
    var rows: [most_down]i32 = @splat(-1);
    defer for (&tiles) |*row| for (row) |t| if (t) |made| made.free(gb);
    const tile_show = Show{ .gb = gb, .screen = show.screen, .friend = show.friend, .width = @intCast(band), .height = tile_side };
    for (tiles[0..down]) |*row| for (row[0..across]) |*t| {
        t.* = Stage.make(gb, &tile_show) orelse {
            _ = Printf(dl, MSG_NOTILEROOM, .{});
            return;
        };
    };
    const ground = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = show.screen.ground }, .{} };
    // Each view put together held against it drawn whole, untimed.
    const check = Stage.make(gb, show);
    defer if (check) |c| c.free(gb);
    var unlike: u64 = 0;
    var unlike_views: u64 = 0;
    var drawn: u64 = 0;
    total = 0;
    longest = 0;
    y = 0;
    while (true) : (y += wheel_step) {
        const at = @min(y, most);
        const start = now(tb);
        _ = hb.ScrollNode(page, null, 0, at, &damage);
        gb.SetRPAttrs(stage.rp, &ground);
        gb.RectFill(stage.rp, &.{ .max_x = width, .max_y = view });
        var row: i32 = @divFloor(at, tile_side);
        while (row * tile_side < at + view) : (row += 1) {
            const slot: usize = @intCast(@mod(row, @as(i32, @intCast(down))));
            if (rows[slot] != row) {
                for (tiles[slot][0..across], 0..) |t, column| {
                    const tile = t.?;
                    const left: i32 = @as(i32, @intCast(column)) * band;
                    gb.SetRPAttrs(tile.rp, &ground);
                    gb.RectFill(tile.rp, &.{ .max_x = band, .max_y = tile_side });
                    const square = graphics.Rect{ .min_x = left, .min_y = row * tile_side, .max_x = left + band, .max_y = (row + 1) * tile_side };
                    _ = hb.DrawPageTagList(page, tile.rp, -square.min_x, -square.min_y, &square, &page_part);
                    drawn += 1;
                }
                rows[slot] = row;
            }
            const top = @max(row * tile_side, at);
            const bottom = @min((row + 1) * tile_side, at + view);
            for (tiles[slot][0..across], 0..) |t, column| {
                const left: i32 = @as(i32, @intCast(column)) * band;
                gb.BltBitMapRastPort(t.?.surface, 0, top - row * tile_side, stage.rp, left, top - at, @min(band, width - left), bottom - top);
            }
        }
        const area = graphics.Rect{ .min_y = at, .max_x = width, .max_y = at + view };
        if (moves(hb)) _ = hb.DrawPageTagList(page, stage.rp, 0, -at, &area, &moving_part);
        _ = hb.DrawPageTagList(page, stage.rp, 0, -at, &area, &viewport_part);
        const took = now(tb) - start;
        total += took;
        longest = @max(longest, took);
        if (check) |c| {
            drawView(hb, show, c, page, at, 0, view);
            const differ = unlikePixels(stage.surface, c.surface);
            unlike += differ;
            if (differ > 0) unlike_views += 1;
        }
        if (at == most) break;
    }
    const bytes: u64 = @as(u64, across * down) * @as(u64, @intCast(band)) * tile_side * 4;
    _ = Printf(dl, MSG_TILED, .{ total / notches, longest, drawn, bytes / 1024 });
    if (check != null) _ = Printf(dl, MSG_UNLIKE, .{ unlike, unlike_views, notches });
}

/// Whether several tasks may draw a page's pieces at once (1.23).
fn shares(hb: *HTMLBase) bool {
    return hb.lib().revision >= 23 or hb.lib().version > html.HTML_VERSION;
}

/// The most jobs posted for a view's tiles, beside the task.
const most_jobs = 15;
/// The stack each job draws on, as html.datatype 2.11 gives its jobs: a
/// page's drawing may go deeper than an exec worker's stack.
const job_stack = 64 * 1024;

/// A job that draws tiles of a view, on a stack of its own.
const TileJob = struct {
    work: exec.WorkJob,
    batch: *Batch,
    stack: ?*anyopaque,
};

/// The tiles a view needs drawn, taken one at a time - each the next not
/// yet taken - by the task and the jobs it posted, as html.datatype 2.11
/// takes them.
const Batch = struct {
    sys: *ExecBase,
    hb: *HTMLBase,
    gb: *GraphicsBase,
    page: *html.Page,
    ground: u32,
    band: i32,
    tiles: [most_down * most_across]Stage = undefined,
    squares: [most_down * most_across]graphics.Rect = undefined,
    count: u32 = 0,
    next: u32 = 0,

    fn drawAll(b: *Batch) void {
        const ground = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = b.ground }, .{} };
        while (true) {
            const i = @atomicRmw(u32, &b.next, .Add, 1, .monotonic);
            if (i >= b.count) return;
            const tile = b.tiles[i];
            const square = b.squares[i];
            b.gb.SetRPAttrs(tile.rp, &ground);
            b.gb.RectFill(tile.rp, &.{ .max_x = b.band, .max_y = tile_side });
            _ = b.hb.DrawPageTagList(b.page, tile.rp, -square.min_x, -square.min_y, &square, &page_part);
        }
    }

    fn job(work: *exec.WorkJob) callconv(.c) void {
        const t: *TileJob = @fieldParentPtr("work", work);
        if (t.stack) |stack| _ = t.batch.sys.StackRun(&drawAllOn, t.batch, stack, job_stack) else t.batch.drawAll();
    }

    fn drawAllOn(arg: ?*anyopaque) callconv(.c) i32 {
        const b: *Batch = @ptrCast(@alignCast(arg.?));
        b.drawAll();
        return 0;
    }

    /// Drawn: at once where `cores` is more than one and there is more
    /// than one tile, else one after another.
    fn draw(b: *Batch, sys: *ExecBase, cores: u32, jobs: []TileJob, stacks: []?*anyopaque) void {
        b.next = 0;
        var posted: u32 = 0;
        var port: ?*exec.MsgPort = null;
        if (cores > 1 and b.count > 1) {
            port = sys.CreateMsgPort();
            const others = @min(b.count - 1, cores - 1, jobs.len);
            if (port) |p| for (jobs[0..others], stacks[0..others]) |*t, *stack| {
                if (stack.* == null) stack.* = sys.AllocVec(job_stack, exec.MEMF_ANY);
                t.* = .{ .work = .{ .message = .{ .reply_port = p }, .work = &job }, .batch = b, .stack = stack.* };
                sys.PostWork(&t.work);
                posted += 1;
            };
        }
        b.drawAll();
        if (port) |p| {
            var back: u32 = 0;
            while (back < posted) {
                _ = sys.WaitPort(p);
                while (sys.GetMsg(p)) |_| back += 1;
            }
            sys.DeleteMsgPort(p);
        }
    }
};

/// The views a page apart down the page, each put together from tiles
/// as html.datatype 2.11 does after a change and as the reader pages
/// down: the first view's tiles all drawn, then those that come into
/// each view; `cores` drawing them at once, one after another for 1.
/// The first view's time and the page downs', the tiles' part of each,
/// the longest page down; how many tiles drawn, pixels unlike against
/// the views drawn whole, in how many views, and the time of the views
/// drawn whole.
const Paged = struct { first: u64 = 0, first_tiles: u64 = 0, total: u64 = 0, total_tiles: u64 = 0, longest: u64 = 0, whole_first: u64 = 0, whole_total: u64 = 0, views: u64 = 0, drawn: u64 = 0, unlike: u64 = 0, unlike_views: u64 = 0 };

fn pageDown(sys: *ExecBase, hb: *HTMLBase, tb: *TimerBase, show: *const Show, stage: Stage, check: ?Stage, page: *html.Page, most: i32, band: i32, across: usize, down: usize, tiles: *[most_down][most_across]?Stage, batch: *Batch, jobs: []TileJob, stacks: []?*anyopaque, cores: u32) Paged {
    const gb = show.gb;
    const view: i32 = @intCast(show.height);
    const width: i32 = @intCast(show.width);
    var rows: [most_down]i32 = @splat(-1);
    var out: Paged = .{};
    const ground = [_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = show.screen.ground }, .{} };
    var damage: graphics.Rect = .{};
    var y: i32 = 0;
    while (true) : (y += view) {
        const at = @min(y, most);
        const start = now(tb);
        _ = hb.ScrollNode(page, null, 0, at, &damage);
        gb.SetRPAttrs(stage.rp, &ground);
        gb.RectFill(stage.rp, &.{ .max_x = width, .max_y = view });
        // The rows that come into the view drawn, then the view put
        // together.
        batch.count = 0;
        var row: i32 = @divFloor(at, tile_side);
        while (row * tile_side < at + view) : (row += 1) {
            const slot: usize = @intCast(@mod(row, @as(i32, @intCast(down))));
            if (rows[slot] == row) continue;
            for (tiles[slot][0..across], 0..) |t, column| {
                const left: i32 = @as(i32, @intCast(column)) * band;
                batch.tiles[batch.count] = t.?;
                batch.squares[batch.count] = .{ .min_x = left, .min_y = row * tile_side, .max_x = left + band, .max_y = (row + 1) * tile_side };
                batch.count += 1;
            }
            rows[slot] = row;
        }
        const drawing = now(tb);
        batch.draw(sys, cores, jobs, stacks);
        const tiles_took = now(tb) - drawing;
        out.drawn += batch.count;
        row = @divFloor(at, tile_side);
        while (row * tile_side < at + view) : (row += 1) {
            const slot: usize = @intCast(@mod(row, @as(i32, @intCast(down))));
            const top = @max(row * tile_side, at);
            const bottom = @min((row + 1) * tile_side, at + view);
            for (tiles[slot][0..across], 0..) |t, column| {
                const left: i32 = @as(i32, @intCast(column)) * band;
                gb.BltBitMapRastPort(t.?.surface, 0, top - row * tile_side, stage.rp, left, top - at, @min(band, width - left), bottom - top);
            }
        }
        const area = graphics.Rect{ .min_y = at, .max_x = width, .max_y = at + view };
        if (moves(hb)) _ = hb.DrawPageTagList(page, stage.rp, 0, -at, &area, &moving_part);
        _ = hb.DrawPageTagList(page, stage.rp, 0, -at, &area, &viewport_part);
        const took = now(tb) - start;
        if (out.views == 0) {
            out.first = took;
            out.first_tiles = tiles_took;
        } else {
            out.total += took;
            out.total_tiles += tiles_took;
            out.longest = @max(out.longest, took);
        }
        out.views += 1;
        if (check) |c| {
            const whole = now(tb);
            drawView(hb, show, c, page, at, 0, view);
            const whole_took = now(tb) - whole;
            if (out.views == 1) out.whole_first = whole_took else out.whole_total += whole_took;
            const differ = unlikePixels(stage.surface, c.surface);
            out.unlike += differ;
            if (differ > 0) out.unlike_views += 1;
        }
        if (at == most) break;
    }
    return out;
}

/// The views a page apart, put together from tiles drawn anew one after
/// another and (with 1.23) at once, timed and held against the views
/// drawn whole.
fn timePaged(sys: *ExecBase, hb: *HTMLBase, dl: *DosBase, tb: *TimerBase, show: *const Show, stage: Stage, page: *html.Page, most: i32, page_w: i32) void {
    const gb = show.gb;
    const view: i32 = @intCast(show.height);
    const width: i32 = @intCast(show.width);
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, 0, &damage);
    const none: graphics.Rect = .{};
    if (!hb.DrawPageTagList(page, stage.rp, 0, 0, &none, &page_part)) return;
    const band = std.math.clamp(@divFloor(page_w + 63, 64) * 64, 64, most_width);
    const across: usize = @intCast(@divFloor(width + band - 1, band));
    const down: usize = @as(usize, @intCast(@divFloor(view + tile_side - 1, tile_side))) + 2;
    if (across > most_across or down > most_down) return;
    var tiles: [most_down][most_across]?Stage = @splat(@splat(null));
    defer for (&tiles) |*row| for (row) |t| if (t) |made| made.free(gb);
    const tile_show = Show{ .gb = gb, .screen = show.screen, .friend = show.friend, .width = @intCast(band), .height = tile_side };
    for (tiles[0..down]) |*row| for (row[0..across]) |*t| {
        t.* = Stage.make(gb, &tile_show) orelse return;
    };
    const check = Stage.make(gb, show);
    defer if (check) |c| c.free(gb);
    var batch = Batch{ .sys = sys, .hb = hb, .gb = gb, .page = page, .ground = show.screen.ground, .band = band };
    var jobs: [most_jobs]TileJob = undefined;
    var stacks: [most_jobs]?*anyopaque = @splat(null);
    defer for (stacks) |kept| if (kept) |stack| sys.FreeVec(stack);
    const alone = pageDown(sys, hb, tb, show, stage, check, page, most, band, across, down, &tiles, &batch, &jobs, &stacks, 1);
    const downs = @max(alone.views - 1, 1);
    _ = Printf(dl, MSG_PAGED, .{ alone.views, alone.drawn, alone.first, alone.first_tiles, alone.total / downs, alone.total_tiles / downs, alone.longest });
    var together: Paged = .{};
    const cores = sys.CoreCount();
    if (shares(hb) and cores > 1) {
        together = pageDown(sys, hb, tb, show, stage, check, page, most, band, across, down, &tiles, &batch, &jobs, &stacks, cores);
        _ = Printf(dl, MSG_PAGED_AT_ONCE, .{ @as(u64, cores), together.first, together.first_tiles, together.total / downs, together.total_tiles / downs, together.longest });
    }
    if (check != null) _ = Printf(dl, MSG_PAGED_WHOLE, .{ alone.whole_first, alone.whole_total / downs });
    if (check != null) _ = Printf(dl, MSG_PAGED_UNLIKE, .{ alone.unlike, alone.unlike_views, alone.views, together.unlike, together.unlike_views });
}

/// How many pixels two pictures of a size and a format differ in.
fn unlikePixels(a: *const rtg.Surface, b: *const rtg.Surface) u64 {
    const size: usize = switch (a.format) {
        .rgba32, .bgra32 => 4,
        .rgb24, .bgr24 => 3,
        .rgb565, .argb1555 => 2,
        else => 1,
    };
    var count: u64 = 0;
    for (0..a.height) |row| {
        const x = a.pixels.? + row * a.pitch;
        const z = b.pixels.? + row * b.pitch;
        for (0..a.width) |col| {
            if (!std.mem.eql(u8, x[col * size ..][0..size], z[col * size ..][0..size])) count += 1;
        }
    }
    return count;
}

fn kb(before: usize, after: usize) u64 {
    return @as(u64, before -| after) / 1024;
}

fn timePage(sys: *ExecBase, dl: *DosBase, hb: *HTMLBase, tb: *TimerBase, document: *html.Document, rounds: u32, show: *const Show, so_far: u64) void {
    var fetcher = Fetcher{ .hook = .{ .fetch = Fetcher.fetch, .release = Fetcher.release }, .sys = sys, .dl = dl };
    fetcher.hook.data = &fetcher;
    const page_tags = [_]TagItem{
        .{ .tag = html.HPA_Screen, .data = @intFromPtr(&show.screen) },
        .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&fetcher.hook) },
        .{ .tag = html.HPA_Look, .data = html.HTMLLOOK_SYSTEM },
        .{},
    };
    const free_before = sys.AvailMem(exec.MEMF_ANY);
    var start = now(tb);
    const page = hb.CreatePageTagList(document, &page_tags) orelse {
        _ = Printf(dl, MSG_NOPAGE, .{});
        return;
    };
    const made_us = now(tb) - start;
    _ = Printf(dl, MSG_MADEPAGE, .{ made_us, fetcher.files, fetcher.bytes, kb(free_before, sys.AvailMem(exec.MEMF_ANY)) });
    var disposed = false;
    defer if (!disposed) hb.DisposePage(page);

    const w = show.width;
    const h = show.height;
    start = now(tb);
    if (hb.LayoutPage(page, w, h) != html.HTML_OK) {
        _ = Printf(dl, MSG_NOLAYOUT, .{ @as(u64, w), @as(u64, h) });
        return;
    }
    const laid_us = now(tb) - start;
    var page_w: u32 = 0;
    var page_h: u32 = 0;
    hb.PageSize(page, &page_w, &page_h);
    _ = Printf(dl, MSG_LAID, .{ @as(u64, w), @as(u64, h), laid_us, @as(u64, page_w), @as(u64, page_h), kb(free_before, sys.AvailMem(exec.MEMF_ANY)) });

    const stage = Stage.make(show.gb, show) orelse {
        _ = Printf(dl, MSG_NOSTAGE, .{ @as(u64, w), @as(u64, h) });
        return;
    };
    // Given back before the page is disposed of, so what is not given
    // back is the page's alone.
    var staged = true;
    defer if (staged) stage.free(show.gb);
    const view: i32 = @intCast(h);
    start = now(tb);
    drawView(hb, show, stage, page, 0, 0, view);
    const first_us = now(tb) - start;
    const to_first = so_far + made_us + laid_us + first_us;
    _ = Printf(dl, MSG_FIRST, .{ first_us, to_first });

    // Every view after the first, down to the end.
    const most: i32 = @intCast(@max(page_h, h) - h);
    var views: u64 = 1;
    var y: i32 = view;
    start = now(tb);
    while (y < most + view) : (y += view) {
        drawView(hb, show, stage, page, @min(y, most), 0, view);
        views += 1;
    }
    const rest_us = now(tb) - start;
    _ = Printf(dl, MSG_WHOLE, .{ views, first_us + rest_us, to_first + rest_us, fetcher.files, kb(free_before, sys.AvailMem(exec.MEMF_ANY)) });

    // A scroll: the strip it uncovers at the bottom drawn, at places down
    // the page.
    var key_total: u64 = 0;
    var wheel_total: u64 = 0;
    var place: i32 = 0;
    while (place < scroll_places) : (place += 1) {
        const at = @divTrunc(most * place, scroll_places);
        start = now(tb);
        drawView(hb, show, stage, page, at, view - key_step, key_step);
        key_total += now(tb) - start;
        start = now(tb);
        drawView(hb, show, stage, page, at, view - wheel_step, wheel_step);
        wheel_total += now(tb) - start;
    }
    _ = Printf(dl, MSG_SCROLL, .{ @as(u64, key_step), key_total / scroll_places, @as(u64, wheel_step), wheel_total / scroll_places, @as(u64, scroll_places) });

    if (hb.lib().revision >= 15 or hb.lib().version > html.HTML_VERSION) {
        timeWheel(hb, dl, tb, show, stage, page, most, @intCast(page_w));
        timePaged(sys, hb, dl, tb, show, stage, page, most, @intCast(page_w));
        // The view where the scrolls left it, as 1.2 laid it out again.
        var damage: graphics.Rect = .{};
        _ = hb.ScrollNode(page, null, 0, @divTrunc(most * (scroll_places - 1), scroll_places), &damage);
    }

    // Laid out again: as it is, and narrower.
    var best: u64 = ~@as(u64, 0);
    var total: u64 = 0;
    var round: u32 = 0;
    while (round < rounds) : (round += 1) {
        start = now(tb);
        _ = hb.LayoutPage(page, w, h);
        const took = now(tb) - start;
        best = @min(best, took);
        total += took;
    }
    const narrower: u32 = @min(200, w / 2);
    start = now(tb);
    _ = hb.LayoutPage(page, w - narrower, h);
    const narrow_us = now(tb) - start;
    _ = hb.LayoutPage(page, w, h);
    _ = Printf(dl, MSG_AGAIN, .{ best, total / rounds, @as(u64, rounds), @as(u64, narrower), narrow_us });

    // A link hovered and left.
    if (hb.QueryHTML(document.node, "a[href]")) |link| {
        var damage: graphics.Rect = .{};
        start = now(tb);
        _ = hb.SetNodeState(page, link, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, &damage);
        const over_us = now(tb) - start;
        start = now(tb);
        _ = hb.SetNodeState(page, link, html.HTMLSTATE_HOVER, 0, &damage);
        _ = Printf(dl, MSG_HOVER, .{ over_us, now(tb) - start });
        hoverLinks(hb, dl, tb, show, stage, page, document.node);
    } else {
        _ = Printf(dl, MSG_NOLINK, .{});
    }
    if (hb.lib().revision >= 12 or hb.lib().version > html.HTML_VERSION) timeFrames(hb, dl, tb, show, stage, page);

    stage.free(show.gb);
    staged = false;
    hb.DisposePage(page);
    disposed = true;
    _ = Printf(dl, MSG_GONE, .{kb(free_before, sys.AvailMem(exec.MEMF_ANY))});
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(lib);
    const dl: *DosBase = @ptrCast(lib);
    var argv: [6]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const rounds: u32 = if (argv[arg_rounds] != 0) @intCast(@max(1, @as(*const i32, @ptrFromInt(argv[arg_rounds])).*)) else 5;

    const html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, html.HTMLNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(html_lib);
    const hb: *HTMLBase = @ptrCast(html_lib);

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) return dos.RETURN_FAIL;
    defer sys.CloseDevice(&timer_req.node);
    const tb: *TimerBase = @ptrCast(timer_req.node.device.?);

    // With PAGE, what a page is drawn with: graphics, and the default
    // public screen's format and ground where there is a screen.
    var show_room: Show = undefined;
    var show: ?*const Show = null;
    var gfx_lib: ?*exec.Library = null;
    defer if (gfx_lib) |l| sys.CloseLibrary(l);
    if (argv[arg_page] != 0) {
        gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, graphics.GRAPHICS_VERSION) orelse {
            _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, graphics.GRAPHICSNAME });
            return dos.RETURN_FAIL;
        };
        const want_w: i32 = if (argv[arg_width] != 0) @as(*const i32, @ptrFromInt(argv[arg_width])).* else default_width;
        const want_h: i32 = if (argv[arg_height] != 0) @as(*const i32, @ptrFromInt(argv[arg_height])).* else default_height;
        show_room = .{
            .gb = @ptrCast(gfx_lib.?),
            .friend = null,
            .screen = .{ .ground = 0xFFFFFFFF },
            .width = @intCast(std.math.clamp(want_w, 160, 8192)),
            .height = @intCast(std.math.clamp(want_h, 100, 8192)),
        };
        show = &show_room;
    }
    var int_lib: ?*exec.Library = null;
    defer if (int_lib) |l| sys.CloseLibrary(l);
    var public: ?*screens.Screen = null;
    if (show != null) {
        int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, intuition.INTUITION_VERSION);
        if (int_lib) |l| {
            const ib: *IntuitionBase = @ptrCast(l);
            public = ib.LockPubScreen(null);
            if (public) |screen| {
                var rp: usize = 0;
                const ask = [_]TagItem{ .{ .tag = screens.SA_RastPort, .data = @intFromPtr(&rp) }, .{} };
                ib.GetScreenAttrs(screen, &ask);
                show_room.friend = @ptrFromInt(rp);
                const draw_info = ib.GetScreenDrawInfo(screen);
                show_room.screen.ground = draw_info.pens[screens.BACKGROUNDPEN] | 0xFF00_0000;
                ib.FreeScreenDrawInfo(screen, draw_info);
            }
        }
    }
    defer if (public) |screen| @as(*IntuitionBase, @ptrCast(int_lib.?)).UnlockPubScreen(null, screen);

    const names: [*]const usize = @ptrFromInt(argv[arg_file]);
    var i: usize = 0;
    while (names[i] != 0) : (i += 1) {
        if (sys.SetSignal(0, exec.SIGBREAKF_CTRL_C) & exec.SIGBREAKF_CTRL_C != 0) break;
        time(sys, dl, hb, tb, @ptrFromInt(names[i]), rounds, argv[arg_xml] != 0, show);
    }
    return dos.RETURN_OK;
}
