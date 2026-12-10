// SPDX-License-Identifier: MIT
//! HTMLView: a page as html.library lays it out, in a window of its own.
//! Built against the SDK only.
//!
//!   HTMLView FILE/A,WIDTH/K/N,HEIGHT/K/N,STANDARD/S,USER/K
//!
//! The file is read into a document (`ReadHTMLFile`, its whole name as
//! its address), made a page (`CreatePageTagList`) for the default public
//! screen - whose ground says whether the user prefers dark -, laid out
//! for the inside of the window and drawn into it. WIDTH and HEIGHT are
//! the inside's size, 800 by 600 unless they say; the window may be
//! sized, and the page is laid out again for the new size. STANDARD shows
//! a page on the standard's defaults even when it brings no style of its
//! own (`HTMLLOOK_STANDARD`); USER names a style sheet of the user's,
//! which goes between the system's and the page's.
//!
//! What a page names - its style sheets, its pictures - is read from
//! the files it names, beside it; nothing comes from the web. A click on a link to a
//! file opens that file in the window, one to a place on the page
//! scrolls to it, and Backspace goes back the way the links came. The
//! cursor keys scroll by 40 pixels, Page Up, Page Down and the space bar
//! by the window's height, Home and End to the top and the bottom, the
//! wheel by 120 pixels a notch. Esc, the close gadget or Ctrl-C ends it.
//!
//! A box in the page that scrolls is worked as a browser's is: its thumb
//! dragged, a press on its track a page of it towards the press, the
//! wheel over it moving it - 120 pixels a notch, seven eighths of what
//! shows of it at most - until it goes no further, and the window after
//! that (`HitPage`'s `scroller` and `part`, `NodeScroll`, `ScrollNode`).
//! The page's viewport is scrolled with the window, so a box fixed to it
//! stays where it is in the window.
//!
//! How long each step took is printed on the shell: the document read
//! from the file, the page made, each layout, and each page's first
//! drawing.
//!
//! The page is drawn off the window, into a bitmap of the inside's size,
//! and put in the window in one BltBitMapRastPort, as Lines does: drawn
//! straight in, every scroll would show the canvas going down before the
//! text.

const std = @import("std");
const sdk = @import("sdk");
const dos = sdk.dos;
const exec = sdk.exec;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const html = sdk.html;
const address = sdk.http.address;
const rtg = sdk.rtg;
const timer = sdk.devices.timer;
const kb = sdk.devices.keyboard;
const ie = sdk.devices.inputevent;
const wn = intuition.windows;
const screens = intuition.screens;
const TagItem = sdk.utility.TagItem;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const LayersBase = sdk.interface.layers.LayersBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const UtilityBase = sdk.utility.UtilityBase;
const TimerBase = timer.TimerBase;
const RastPort = graphics.RastPort;
const Location = address.Location;
const Printf = dos.stdio.Printf;

pub const COMMAND_NAME = "HTMLView";
const VERSION_STRING = "\x00$VER: HTMLView 1.1 (03.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "FILE/A,WIDTH/K/N,HEIGHT/K/N,STANDARD/S,USER/K";
const arg_file = 0;
const arg_width = 1;
const arg_height = 2;
const arg_standard = 3;
const arg_user = 4;

const default_width = 800;
const default_height = 600;
const min_width = 160;
const min_height = 100;
/// How far a cursor key scrolls, and a notch of the wheel, in pixels: as
/// far as a browser's.
const key_step = 40;
const wheel_step = 120;
/// A box's thumb along one of its bars, in pixels: where it is on its
/// track and how far it may go - as html.library 1.49 tells it
/// (`Scroll.thumb_v` and the others, Chrome's bars with arrow buttons at
/// their ends) -; before, as it drew them: as long against the track -
/// what shows of the box, shorter by a resizer's corner beside a bar
/// alone (1.44's `track_v`, `track_h`) - as what shows is against all it
/// holds, 18 pixels at least, and as far along it as the box is
/// scrolled.
const Thumb = struct { at: i32, travel: i32 };

fn thumbOf(s: html.Scroll, vertical: bool, bars: bool) Thumb {
    const seen: i64 = if (vertical) s.view_height else s.view_width;
    const told: i64 = if (vertical) s.track_v else s.track_h;
    const track: i64 = if (told > 0) told else seen;
    if (bars) {
        const length: i64 = if (vertical) s.thumb_v else s.thumb_h;
        if (length == 0) return .{ .at = 0, .travel = 0 };
        const at: i64 = @as(i64, if (vertical) s.thumb_v_at else s.thumb_h_at) - @as(i64, if (vertical) s.track_v_at else s.track_h_at);
        return .{ .at = @intCast(at), .travel = @intCast(@max(0, track - length)) };
    }
    const whole: i64 = if (vertical) s.height else s.width;
    const most: i64 = if (vertical) s.most_y else s.most_x;
    const at: i64 = if (vertical) s.y else s.x;
    if (whole <= 0 or most <= 0 or track <= 0) return .{ .at = 0, .travel = 0 };
    const length = @max(@min(track, 18), @divTrunc(track * seen, whole));
    const travel = track - length;
    return .{ .at = @intCast(@divTrunc(travel * std.math.clamp(at, 0, most), most)), .travel = @intCast(travel) };
}

/// Chrome's bar held on an arrow or its track: a step at the press - a
/// line, 40 pixels, for an arrow -, the next after 250 milliseconds,
/// then one every 50.
const repeat_first_ms = 250;
const repeat_ms = 50;

/// How many pages Backspace goes back through.
const history_most = 8;
/// How much of a page's `<title>` the window's title shows, in bytes.
const title_most = 120;

const MSG_NOLIBRARY = "%s: no %s\n";
const MSG_OLDLIBRARY = "%s: html.library is %lu.%lu - pages are 1.1's\n";
const MSG_NOSCREEN = "%s: no default screen - no display, or it shows another screen\n";
const MSG_NOWINDOW = "%s: no window - the screen would not open one that size\n";
const MSG_NOMEMORY = "%s: no memory\n";
const MSG_NOSTAGE = "%s: no room for a %ldx%ld picture - %s\n";
const MSG_NOTREAD = "%s: not read - ";
const MSG_NOPAGE = "%s: no memory for its page\n";
const MSG_TOOLONG = "%s: the name is too long\n";
const MSG_OPENED = "%s: read in %lu us (%s, %s), its page made in %lu us\n";
const MSG_FETCHED = "  %s: %lu bytes\n";
const MSG_NOTFETCHED = "  %s: not read\n";
const MSG_WEB = "  %s: on the web - HTMLView reads files only\n";
const MSG_NOWHERE = "  %s leads nowhere HTMLView goes\n";
const MSG_LAID = "  laid out for %ldx%ld in %lu us: %lux%lu pixels\n";
const MSG_NOLAYOUT = "  no memory to lay it out for %ldx%ld\n";
const MSG_DRAWN = "  drawn in %lu us\n";

const quirks_names = [_][*:0]const u8{ "no quirks", "limited quirks", "quirks" };

/// Microseconds of timer.device's E-clock.
fn now(tb: *TimerBase) u64 {
    var ev: timer.EClockVal = .{};
    const rate = tb.ReadEClock(&ev);
    return ev.toTicks() * 1_000_000 / rate;
}

fn wattr(ib: *IntuitionBase, w: *intuition.Window, tag: sdk.utility.Tag) usize {
    var value: usize = 0;
    const ask = [_]TagItem{ .{ .tag = tag, .data = @intFromPtr(&value) }, .{} };
    ib.GetWindowAttrs(w, &ask);
    return value;
}

fn setPen(gb: *GraphicsBase, rp: *RastPort, colour: graphics.Pen) void {
    const tags = [_]TagItem{
        .{ .tag = graphics.RPTAG_APen, .data = colour },
        .{ .tag = graphics.RPTAG_DrMd, .data = graphics.DRMD_JAM1 },
        .{},
    };
    gb.SetRPAttrs(rp, &tags);
}

/// A file's bytes in memory of their own, a NUL after them, given back
/// with FreeVec; null where it cannot be read.
fn readFile(sys: *ExecBase, dl: *DosBase, name: [*:0]const u8, length: *usize) ?[*]u8 {
    const file = dl.Open(name, dos.MODE_OLDFILE) orelse return null;
    defer _ = dl.Close(file);
    // dos's Seek answers the old place: to the end, then back.
    _ = dl.Seek(file, 0, dos.OFFSET_END);
    const size = dl.Seek(file, 0, dos.OFFSET_BEGINNING);
    if (size < 0) return null;
    const bytes: [*]u8 = @ptrCast(sys.AllocVec(@intCast(size + 1), exec.MEMF_ANY) orelse return null);
    if (dl.Read(file, bytes, @intCast(size)) != size) {
        sys.FreeVec(bytes);
        return null;
    }
    bytes[@intCast(size)] = 0;
    length.* = @intCast(size);
    return bytes;
}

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

/// An attribute's value, in no namespace, on an element; null where it
/// has none.
fn attributeOf(n: *const html.Node, name: []const u8) ?[:0]const u8 {
    const list = n.attributes orelse return null;
    for (list[0..n.attribute_count]) |a| {
        if (a.space == html.HTMLNS_NONE and std.mem.eql(u8, std.mem.span(a.name), name)) return a.value[0..a.length :0];
    }
    return null;
}

fn isHtml(n: *const html.Node, name: []const u8) bool {
    const own = n.name orelse return false;
    return n.kind == html.HTML_ELEMENT and n.space == html.HTMLNS_HTML and std.mem.eql(u8, std.mem.span(own), name);
}

/// The node after `n` in the tree under `top`, in the page's order.
fn nextInTree(n: *const html.Node, top: *const html.Node) ?*const html.Node {
    if (n.first) |f| return f;
    var up: ?*const html.Node = n;
    while (up) |u| : (up = u.parent) {
        if (u == top) return null;
        if (u.next) |after| return after;
    }
    return null;
}

/// The element a link's `#place` leads to: the one with that `id`, or an
/// `<a>` of that `name`.
fn findPlace(top: *const html.Node, place: []const u8) ?*const html.Node {
    var at: ?*const html.Node = top.first;
    while (at) |n| : (at = nextInTree(n, top)) {
        if (n.kind != html.HTML_ELEMENT) continue;
        if (attributeOf(n, "id")) |id| {
            if (std.mem.eql(u8, id, place)) return n;
        }
        if (isHtml(n, "a")) {
            if (attributeOf(n, "name")) |named| {
                if (std.mem.eql(u8, named, place)) return n;
            }
        }
    }
    return null;
}

/// The text of the document's first `<title>`, its white space collapsed,
/// as much as `into` holds of it in whole characters; its length.
fn titleOf(d: *const html.Document, into: []u8) usize {
    var at: ?*const html.Node = d.node.first;
    const element = while (at) |n| : (at = nextInTree(n, d.node)) {
        if (isHtml(n, "title")) break n;
    } else return 0;
    var length: usize = 0;
    var space = false;
    var child = element.first;
    while (child) |c| : (child = c.next) {
        if (c.kind != html.HTML_TEXT) continue;
        const text = c.text orelse continue;
        for (text[0..c.length]) |byte| {
            if (byte == ' ' or byte == '\t' or byte == '\n' or byte == '\r' or byte == 0x0C) {
                space = length > 0;
                continue;
            }
            // A character's first byte: room for all of it, and for the
            // space before it.
            if (byte & 0xC0 != 0x80) {
                const size: usize = if (byte < 0x80) 1 else if (byte >= 0xF0) 4 else if (byte >= 0xE0) 3 else 2;
                if (length + size + @intFromBool(space) > into.len) return length;
                if (space) {
                    into[length] = ' ';
                    length += 1;
                }
                space = false;
            }
            if (length == into.len) return length;
            into[length] = byte;
            length += 1;
        }
    }
    return length;
}

/// The picture is drawn off the window: a bitmap of the inside's size and
/// a RastPort on it.
const Stage = struct {
    surface: *rtg.Surface,
    rp: *RastPort,
    w: i32,
    h: i32,

    fn make(gb: *GraphicsBase, friend: *RastPort, w: i32, h: i32, why: *i32) ?Stage {
        const tags = [_]TagItem{
            .{ .tag = graphics.BMTAG_Width, .data = @intCast(w) },
            .{ .tag = graphics.BMTAG_Height, .data = @intCast(h) },
            .{ .tag = graphics.BMTAG_Friend, .data = @intFromPtr(friend) },
            .{ .tag = graphics.BMTAG_ErrorPtr, .data = @intFromPtr(why) },
            .{},
        };
        const surface = gb.AllocBitMapTagList(&tags) orelse return null;
        const on = [_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(surface) }, .{} };
        const rp = gb.CreateRastPortTagList(&on) orelse {
            gb.FreeBitMap(surface);
            return null;
        };
        return .{ .surface = surface, .rp = rp, .w = w, .h = h };
    }

    fn free(stage: Stage, gb: *GraphicsBase) void {
        gb.FreeRastPort(stage.rp);
        gb.FreeBitMap(stage.surface);
    }
};

/// A page a link was followed from, and how far down it was.
const Visit = struct {
    where: Location,
    y: i32,
};

const View = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    lb: *LayersBase,
    hb: *HTMLBase,
    ub: *UtilityBase,
    tb: *TimerBase,
    window: *intuition.Window,
    rp: *RastPort,
    layer: *sdk.layers.Layer,
    stage: ?Stage = null,
    /// What every page is shown on, and how.
    screen: html.Screen = .{},
    look: u32 = html.HTMLLOOK_SYSTEM,
    user_sheet: ?[*]u8 = null,
    hook: html.FetchHook,
    /// The page shown, its document, and the file both came from.
    document: ?*html.Document = null,
    page: ?*html.Page = null,
    here: Location = .{},
    title: [title_most + 1:0]u8 = @splat(0),
    history: [history_most]Visit = undefined,
    history_len: usize = 0,
    /// The inside of the window, the page's size, and how far it is
    /// scrolled, in pixels.
    inner_w: i32 = 0,
    inner_h: i32 = 0,
    page_w: i32 = 0,
    page_h: i32 = 0,
    x: i32 = 0,
    y: i32 = 0,
    /// The page shown has not been drawn yet: its first drawing is timed.
    fresh: bool = false,
    /// html.library 1.49's bars: arrows, the thumbs it tells,
    /// `SetBarState`.
    bars: bool = false,
    /// A box's bar held: the box, the part, along which side, where the
    /// pointer and the box were at the press, and how far the box goes
    /// for how far the thumb may; an arrow's or a track's way, whether
    /// the pointer is on it, when it was pressed and how many steps it
    /// went again since.
    held: ?*const html.Node = null,
    held_part: u32 = 0,
    held_back: bool = false,
    held_over: bool = false,
    held_seconds: u32 = 0,
    held_micros: u32 = 0,
    held_steps: u32 = 0,
    held_vertical: bool = false,
    held_from: i32 = 0,
    held_at: i32 = 0,
    held_most: i32 = 0,
    held_travel: i32 = 0,

    /// The page in the file `name` read and made, in place of the one
    /// shown, and laid out; false, and the one shown kept, where it
    /// cannot be.
    fn open(v: *View, name: []const u8) bool {
        var where: Location = .{};
        if (!wholeName(v.dl, name, &where)) {
            _ = Printf(v.dl, MSG_TOOLONG, .{COMMAND_NAME});
            return false;
        }
        const read_at = now(v.tb);
        const document_tags = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr(where.name()) }, .{} };
        const document = v.hb.ReadHTMLFile(where.name(), &document_tags) orelse {
            _ = Printf(v.dl, MSG_NOTREAD, .{where.name()});
            _ = v.dl.PrintFault(v.dl.IoErr(), null);
            return false;
        };
        const read_us = now(v.tb) - read_at;
        const page_tags = [_]TagItem{
            .{ .tag = html.HPA_Screen, .data = @intFromPtr(&v.screen) },
            .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&v.hook) },
            .{ .tag = html.HPA_Look, .data = v.look },
            .{ .tag = if (v.user_sheet != null) html.HPA_UserSheet else sdk.utility.TAG_IGNORE, .data = @intFromPtr(v.user_sheet) },
            .{},
        };
        const made_at = now(v.tb);
        const made = v.hb.CreatePageTagList(document, &page_tags) orelse {
            v.hb.DisposeHTMLDocument(document);
            _ = Printf(v.dl, MSG_NOPAGE, .{where.name()});
            return false;
        };
        const made_us = now(v.tb) - made_at;
        v.close();
        v.document = document;
        v.page = made;
        v.here = where;
        v.x = 0;
        v.y = 0;
        v.fresh = true;
        _ = Printf(v.dl, MSG_OPENED, .{
            v.here.name(),
            read_us,
            document.charset,
            quirks_names[@min(document.quirks, quirks_names.len - 1)],
            made_us,
        });
        v.showTitle();
        v.layOut();
        return true;
    }

    fn close(v: *View) void {
        if (v.page) |p| v.hb.DisposePage(p);
        if (v.document) |d| v.hb.DisposeHTMLDocument(d);
        v.page = null;
        v.document = null;
    }

    /// The window's title: the page's `<title>`, its white space
    /// collapsed, or the file's name where it has none.
    fn showTitle(v: *View) void {
        var length: usize = 0;
        if (v.document) |d| length = titleOf(d, v.title[0..title_most]);
        if (length == 0) {
            const whole = v.here.slice();
            var start = whole.len;
            while (start > 0 and whole[start - 1] != '/' and whole[start - 1] != ':') start -= 1;
            length = @min(whole.len - start, title_most);
            @memcpy(v.title[0..length], whole[start..][0..length]);
        }
        v.title[length] = 0;
        v.ib.SetWindowTitles(v.window, &v.title, wn.TITLE_UNCHANGED);
    }

    fn layOut(v: *View) void {
        const p = v.page orelse return;
        const started = now(v.tb);
        const result = v.hb.LayoutPage(p, @intCast(v.inner_w), @intCast(v.inner_h));
        const took = now(v.tb) - started;
        var w: u32 = 0;
        var h: u32 = 0;
        v.hb.PageSize(p, &w, &h);
        v.page_w = @intCast(@min(w, std.math.maxInt(i32)));
        v.page_h = @intCast(@min(h, std.math.maxInt(i32)));
        if (result == html.HTML_OK) {
            _ = Printf(v.dl, MSG_LAID, .{ @as(i64, v.inner_w), @as(i64, v.inner_h), took, @as(u64, w), @as(u64, h) });
        } else {
            _ = Printf(v.dl, MSG_NOLAYOUT, .{ @as(i64, v.inner_w), @as(i64, v.inner_h) });
        }
        v.clamp();
    }

    fn clamp(v: *View) void {
        v.x = @max(0, @min(v.x, v.page_w - v.inner_w));
        v.y = @max(0, @min(v.y, v.page_h - v.inner_h));
    }

    /// The part of the page the window shows drawn on the stage, and the
    /// stage put in the window.
    fn draw(v: *View) void {
        const stage = v.stage orelse return;
        const started = now(v.tb);
        // The ground first: a page that could not be laid out draws
        // nothing.
        setPen(v.gb, stage.rp, v.screen.ground);
        v.gb.RectFill(stage.rp, &.{ .max_x = stage.w, .max_y = stage.h });
        if (v.page) |p| {
            // The page's viewport where the window is: a box fixed to it
            // is drawn, and found, there.
            var damage: graphics.Rect = .{};
            _ = v.hb.ScrollNode(p, null, v.x, v.y, &damage);
            const area = graphics.Rect{ .min_x = v.x, .min_y = v.y, .max_x = v.x + stage.w, .max_y = v.y + stage.h };
            v.hb.DrawPage(p, stage.rp, -v.x, -v.y, &area);
        }
        if (v.fresh) {
            _ = Printf(v.dl, MSG_DRAWN, .{now(v.tb) - started});
            v.fresh = false;
        }
        // A task drawing into a layer holds the layer's lock.
        const left: i32 = @intCast(wattr(v.ib, v.window, wn.WA_BorderLeft));
        const top: i32 = @intCast(wattr(v.ib, v.window, wn.WA_BorderTop));
        v.lb.LockLayer(v.layer);
        v.gb.BltBitMapRastPort(stage.surface, 0, 0, v.rp, left, top, stage.w, stage.h);
        v.lb.UnlockLayer(v.layer);
    }

    /// The window's inside as it is now: a stage of its size and the page
    /// laid out for it, when it changed. False without the room for it.
    fn resize(v: *View) bool {
        const w: i32 = @intCast(wattr(v.ib, v.window, wn.WA_InnerWidth));
        const h: i32 = @intCast(wattr(v.ib, v.window, wn.WA_InnerHeight));
        if (v.stage != null and w == v.inner_w and h == v.inner_h) return true;
        // The old picture let go first, so the two are never held at once.
        if (v.stage) |s| s.free(v.gb);
        v.stage = null;
        v.inner_w = w;
        v.inner_h = h;
        var why: i32 = 0;
        v.stage = Stage.make(v.gb, v.rp, w, h, &why) orelse {
            _ = Printf(v.dl, MSG_NOSTAGE, .{ COMMAND_NAME, @as(i64, w), @as(i64, h), v.gb.GraphicsErrorText(why) });
            return false;
        };
        v.layOut();
        return true;
    }

    fn scrollTo(v: *View, x: i32, y: i32) void {
        const was_x = v.x;
        const was_y = v.y;
        v.x = x;
        v.y = y;
        v.clamp();
        if (v.x != was_x or v.y != was_y) v.draw();
    }

    /// Where `#place` is on the page, from its top; null where it is not.
    fn placeOf(v: *View, place: []const u8) ?i32 {
        if (place.len == 0) return 0;
        const p = v.page orelse return null;
        const d = v.document orelse return null;
        const target = findPlace(d.node, place) orelse return null;
        var box: graphics.Rect = .{};
        if (!v.hb.NodeBox(p, target, &box)) return null;
        return box.min_y;
    }

    /// A link followed: a place on the page scrolled to, a file beside it
    /// opened, the page it was followed from remembered.
    fn follow(v: *View, href: [:0]const u8) void {
        var there: Location = .{};
        switch (address.resolve(v.ub, &v.here, href, &there)) {
            .here => |place| {
                if (v.placeOf(place)) |y| v.scrollTo(v.x, y);
            },
            .there => |place| {
                if (there.web) {
                    _ = Printf(v.dl, MSG_WEB, .{there.name()});
                    return;
                }
                v.remember();
                if (!v.open(there.slice())) {
                    v.history_len -= 1;
                    return;
                }
                if (v.placeOf(place)) |y| {
                    v.y = y;
                    v.clamp();
                }
                v.draw();
            },
            .nowhere => _ = Printf(v.dl, MSG_NOWHERE, .{href.ptr}),
        }
    }

    fn remember(v: *View) void {
        if (v.history_len == history_most) {
            var i: usize = 1;
            while (i < history_most) : (i += 1) v.history[i - 1] = v.history[i];
            v.history_len -= 1;
        }
        v.history[v.history_len] = .{ .where = v.here, .y = v.y };
        v.history_len += 1;
    }

    fn back(v: *View) void {
        if (v.history_len == 0) return;
        v.history_len -= 1;
        const visit = &v.history[v.history_len];
        if (!v.open(visit.where.slice())) return;
        v.y = visit.y;
        v.clamp();
        v.draw();
    }

    /// What is at (`mouse_x`, `mouse_y`) in the window, and where that
    /// is on the page; null outside the page.
    fn hitAt(v: *View, mouse_x: i32, mouse_y: i32) ?struct { hit: html.Hit, x: i32, y: i32 } {
        const p = v.page orelse return null;
        const x = mouse_x - @as(i32, @intCast(wattr(v.ib, v.window, wn.WA_BorderLeft)));
        const y = mouse_y - @as(i32, @intCast(wattr(v.ib, v.window, wn.WA_BorderTop)));
        if (x < 0 or y < 0 or x >= v.inner_w or y >= v.inner_h) return null;
        var hit: html.Hit = .{};
        if (!v.hb.HitPage(p, x + v.x, y + v.y, &hit)) return null;
        return .{ .hit = hit, .x = x + v.x, .y = y + v.y };
    }

    /// The button let go at (`mouse_x`, `mouse_y`): a bar's part held
    /// let go, or the link under it followed.
    fn click(v: *View, mouse_x: i32, mouse_y: i32) void {
        if (v.held) |held| {
            v.held = null;
            if (v.bars) {
                if (v.page) |p| {
                    var damage: graphics.Rect = .{};
                    if (v.hb.SetBarState(p, held, html.HTMLHP_CONTENT, html.HTMLBS_NONE, &damage)) v.draw();
                }
            }
            return;
        }
        const at = v.hitAt(mouse_x, mouse_y) orelse return;
        if (at.hit.part != html.HTMLHP_CONTENT) return;
        const link = at.hit.link orelse return;
        const href = attributeOf(link, "href") orelse return;
        v.follow(href);
    }

    /// The button pressed at (`mouse_x`, `mouse_y`) at `seconds` and
    /// `micros`: on a box's thumb, the thumb held; on an arrow (1.49), a
    /// line its way; on its track, the box a page of it towards the
    /// press, as a browser's bar goes - seven eighths of what shows -;
    /// an arrow or a track again while held (`tick`). The part held
    /// drawn pressed.
    fn press(v: *View, mouse_x: i32, mouse_y: i32, seconds: u32, micros: u32) void {
        v.held = null;
        const p = v.page orelse return;
        const at = v.hitAt(mouse_x, mouse_y) orelse return;
        const part = at.hit.part;
        // A resizer (html.library 1.44) is not this viewer's to drag.
        if (part == html.HTMLHP_CONTENT or part == html.HTMLHP_CORNER or part == html.HTMLHP_RESIZER) return;
        const scroller = at.hit.scroller orelse return;
        var s: html.Scroll = .{};
        if (!v.hb.NodeScroll(p, scroller, &s)) return;
        const vertical = switch (part) {
            html.HTMLHP_THUMB_V, html.HTMLHP_TRACK_V, html.HTMLHP_ARROW_UP, html.HTMLHP_ARROW_DOWN => true,
            else => false,
        };
        const thumb = thumbOf(s, vertical, v.bars);
        v.held = scroller;
        v.held_part = part;
        v.held_vertical = vertical;
        v.held_over = true;
        v.held_seconds = seconds;
        v.held_micros = micros;
        v.held_steps = 0;
        if (v.bars and part != html.HTMLHP_TRACK_V and part != html.HTMLHP_TRACK_H) {
            var damage: graphics.Rect = .{};
            _ = v.hb.SetBarState(p, scroller, part, html.HTMLBS_PRESSED, &damage);
        }
        if (part == html.HTMLHP_THUMB_V or part == html.HTMLHP_THUMB_H) {
            v.held_from = if (vertical) at.y else at.x;
            v.held_at = if (vertical) s.y else s.x;
            v.held_most = if (vertical) s.most_y else s.most_x;
            v.held_travel = thumb.travel;
            v.draw();
            return;
        }
        if (part == html.HTMLHP_TRACK_V or part == html.HTMLHP_TRACK_H) {
            const start = (if (vertical) s.view_y else s.view_x) + @as(i32, @intCast(if (vertical) s.track_v_at else s.track_h_at));
            v.held_back = (if (vertical) at.y else at.x) < start + thumb.at;
            v.held_from = if (vertical) at.y else at.x;
        } else {
            v.held_back = part == html.HTMLHP_ARROW_UP or part == html.HTMLHP_ARROW_LEFT;
        }
        _ = v.step();
        v.draw();
        if (!v.bars) v.held = null;
    }

    /// The arrow or the track held gone a step its way: a line for an
    /// arrow, a page for a track, which stops once its thumb is under the
    /// pointer. Whether the box moved.
    fn step(v: *View) bool {
        const held = v.held orelse return false;
        const p = v.page orelse return false;
        var s: html.Scroll = .{};
        if (!v.hb.NodeScroll(p, held, &s)) return false;
        const vertical = v.held_vertical;
        var by: i32 = key_step;
        if (v.held_part == html.HTMLHP_TRACK_V or v.held_part == html.HTMLHP_TRACK_H) {
            const seen: i32 = @intCast(if (vertical) s.view_height else s.view_width);
            by = @max(@divTrunc(seen * 7, 8), 1);
            if (v.bars and v.held_steps > 0) {
                const thumb = thumbOf(s, vertical, true);
                const start = (if (vertical) s.view_y else s.view_x) + @as(i32, @intCast(if (vertical) s.track_v_at else s.track_h_at));
                const length: i32 = @intCast(if (vertical) s.thumb_v else s.thumb_h);
                const before = v.held_from < start + thumb.at;
                const after = v.held_from >= start + thumb.at + length;
                if ((v.held_back and !before) or (!v.held_back and !after)) return false;
            }
        }
        if (v.held_back) by = -by;
        var damage: graphics.Rect = .{};
        return if (vertical) v.hb.ScrollNode(p, held, s.x, s.y + by, &damage) else v.hb.ScrollNode(p, held, s.x + by, s.y, &damage);
    }

    /// A tick at `seconds` and `micros` with an arrow or a track held and
    /// the pointer on it: the steps due since the press, after 250
    /// milliseconds one every 50, as Chrome's bar goes.
    fn tick(v: *View, seconds: u32, micros: u32) void {
        if (v.held == null or !v.held_over or !v.bars) return;
        if (v.held_part == html.HTMLHP_THUMB_V or v.held_part == html.HTMLHP_THUMB_H) return;
        const ms = (@as(i64, seconds) - v.held_seconds) * 1000 + @divTrunc(@as(i64, micros) - v.held_micros, 1000);
        if (ms < repeat_first_ms) return;
        const due: u32 = @intCast(@min(@divTrunc(ms - repeat_first_ms, repeat_ms) + 1, 1000));
        var moved = false;
        while (v.held_steps < due) : (v.held_steps += 1) {
            if (v.step()) moved = true;
        }
        if (moved) v.draw();
    }

    /// The pointer moved to (`mouse_x`, `mouse_y`) with a thumb held: the
    /// box as far along what it holds as the thumb is along its track;
    /// with an arrow or a track held, whether it is still on it.
    fn drag(v: *View, mouse_x: i32, mouse_y: i32) void {
        const held = v.held orelse return;
        const p = v.page orelse return;
        if (v.held_part != html.HTMLHP_THUMB_V and v.held_part != html.HTMLHP_THUMB_H) {
            const at = v.hitAt(mouse_x, mouse_y);
            v.held_over = at != null and at.?.hit.scroller == held and at.?.hit.part == v.held_part;
            if (v.held_over and (v.held_part == html.HTMLHP_TRACK_V or v.held_part == html.HTMLHP_TRACK_H)) v.held_from = if (v.held_vertical) at.?.y else at.?.x;
            return;
        }
        if (v.held_travel <= 0) return;
        const left: i32 = @intCast(wattr(v.ib, v.window, wn.WA_BorderLeft));
        const top: i32 = @intCast(wattr(v.ib, v.window, wn.WA_BorderTop));
        const along = if (v.held_vertical) mouse_y - top + v.y else mouse_x - left + v.x;
        const to = v.held_at + @as(i32, @intCast(@divTrunc(@as(i64, along - v.held_from) * v.held_most, v.held_travel)));
        var s: html.Scroll = .{};
        if (!v.hb.NodeScroll(p, held, &s)) return;
        var damage: graphics.Rect = .{};
        const moved = if (v.held_vertical) v.hb.ScrollNode(p, held, s.x, to, &damage) else v.hb.ScrollNode(p, held, to, s.y, &damage);
        if (moved) v.draw();
    }

    /// The wheel turned `notches` down (up negative) with the pointer at
    /// (`mouse_x`, `mouse_y`): a box under it that scrolls moved, as far
    /// as it goes; the window where there is none, or it goes no further.
    fn wheel(v: *View, mouse_x: i32, mouse_y: i32, notches: i32) void {
        if (v.page) |p| {
            if (v.hitAt(mouse_x, mouse_y)) |at| {
                if (at.hit.scroller) |scroller| {
                    var s: html.Scroll = .{};
                    if (v.hb.NodeScroll(p, scroller, &s) and s.most_y > 0) {
                        const seen: i32 = @intCast(s.view_height);
                        const per_notch = @max(@min(wheel_step, @divTrunc(seen * 7, 8)), 1);
                        const to = std.math.clamp(s.y + per_notch * notches, 0, s.most_y);
                        var damage: graphics.Rect = .{};
                        if (to != s.y and v.hb.ScrollNode(p, scroller, s.x, to, &damage)) {
                            v.draw();
                            return;
                        }
                    }
                }
            }
        }
        v.scrollTo(v.x, v.y + notches * wheel_step);
    }

    /// A key gone down; false for the one that ends it.
    fn key(v: *View, code: u32) bool {
        if (code & ie.IECODE_UP_PREFIX != 0) return true;
        const page_step = @max(v.inner_h - key_step, key_step);
        switch (code) {
            kb.RAWKEY_ESC => return false,
            kb.RAWKEY_UP => v.scrollTo(v.x, v.y - key_step),
            kb.RAWKEY_DOWN => v.scrollTo(v.x, v.y + key_step),
            kb.RAWKEY_LEFT => v.scrollTo(v.x - key_step, v.y),
            kb.RAWKEY_RIGHT => v.scrollTo(v.x + key_step, v.y),
            kb.RAWKEY_PAGEUP => v.scrollTo(v.x, v.y - page_step),
            kb.RAWKEY_PAGEDOWN, kb.RAWKEY_SPACE => v.scrollTo(v.x, v.y + page_step),
            kb.RAWKEY_HOME => v.scrollTo(v.x, 0),
            kb.RAWKEY_END => v.scrollTo(v.x, v.page_h),
            kb.RAWKEY_BACKSPACE => v.back(),
            else => {},
        }
        return true;
    }
};

/// What the page names, read from the file it names: nothing from the
/// web.
fn fetch(hook: *const html.FetchHook, name: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
    const v: *View = @ptrCast(@alignCast(hook.data.?));
    if (address.isWeb(std.mem.span(name))) {
        _ = Printf(v.dl, MSG_WEB, .{name});
        return null;
    }
    const bytes = readFile(v.sys, v.dl, name, length) orelse {
        _ = Printf(v.dl, MSG_NOTFETCHED, .{name});
        return null;
    };
    _ = Printf(v.dl, MSG_FETCHED, .{ name, @as(u64, length.*) });
    return bytes;
}

fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
    _ = length;
    const v: *View = @ptrCast(@alignCast(hook.data.?));
    v.sys.FreeVec(@constCast(bytes));
}

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [5]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_ERROR;
    };
    defer dl.FreeArgs(rda);
    const file: [*:0]const u8 = @ptrFromInt(argv[arg_file]);
    const want_w: i32 = if (argv[arg_width] != 0) @as(*const i32, @ptrFromInt(argv[arg_width])).* else default_width;
    const want_h: i32 = if (argv[arg_height] != 0) @as(*const i32, @ptrFromInt(argv[arg_height])).* else default_height;

    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, intuition.INTUITION_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, intuition.INTUITIONNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, graphics.GRAPHICS_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, graphics.GRAPHICSNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(gfx_lib);
    const lay_lib = sys.OpenLibrary(sdk.layers.LAYERSNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, sdk.layers.LAYERSNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(lay_lib);
    const util_lib = sys.OpenLibrary(sdk.utility.UTILITYNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, sdk.utility.UTILITYNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(util_lib);
    const html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, html.HTMLNAME });
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(html_lib);
    if (html_lib.version == html.HTML_VERSION and html_lib.revision < 1) {
        _ = Printf(dl, MSG_OLDLIBRARY, .{ COMMAND_NAME, @as(u64, html_lib.version), @as(u64, html_lib.revision) });
        return dos.RETURN_FAIL;
    }

    var timer_req: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &timer_req.node, 0) != 0) {
        _ = Printf(dl, MSG_NOLIBRARY, .{ COMMAND_NAME, sdk.interface.timer.NAME });
        return dos.RETURN_FAIL;
    }
    defer sys.CloseDevice(&timer_req.node);

    const ib: *IntuitionBase = @ptrCast(int_lib);
    const screen = ib.LockPubScreen(null) orelse {
        _ = Printf(dl, MSG_NOSCREEN, .{COMMAND_NAME});
        return dos.RETURN_WARN;
    };
    defer ib.UnlockPubScreen(null, screen);

    const window_tags = [_]TagItem{
        .{ .tag = wn.WA_PubScreen, .data = @intFromPtr(screen) },
        .{ .tag = wn.WA_Left, .data = 40 },
        .{ .tag = wn.WA_Top, .data = 40 },
        .{ .tag = wn.WA_InnerWidth, .data = @intCast(@max(min_width, want_w)) },
        .{ .tag = wn.WA_InnerHeight, .data = @intCast(@max(min_height, want_h)) },
        // Squeezed onto a screen smaller than the size asked for, and moved
        // to fit, rather than not opening at all.
        .{ .tag = wn.WA_AutoAdjust, .data = 1 },
        .{ .tag = wn.WA_MinWidth, .data = min_width },
        .{ .tag = wn.WA_MinHeight, .data = min_height },
        .{ .tag = wn.WA_Title, .data = @intFromPtr(COMMAND_NAME) },
        .{ .tag = wn.WA_CloseGadget, .data = 1 },
        .{ .tag = wn.WA_DepthGadget, .data = 1 },
        .{ .tag = wn.WA_SizeGadget, .data = 1 },
        .{ .tag = wn.WA_DragBar, .data = 1 },
        .{ .tag = wn.WA_Activate, .data = 1 },
        .{ .tag = wn.WA_IDCMP, .data = wn.IDCMP_CLOSEWINDOW | wn.IDCMP_NEWSIZE | wn.IDCMP_RAWKEY | wn.IDCMP_MOUSEWHEEL | wn.IDCMP_MOUSEBUTTONS | wn.IDCMP_MOUSEMOVE | wn.IDCMP_INTUITICKS },
        // The pointer's moves told, to drag a box's thumb.
        .{ .tag = wn.WA_ReportMouse, .data = 1 },
        .{},
    };
    const window = ib.OpenWindowTagList(&window_tags) orelse {
        _ = Printf(dl, MSG_NOWINDOW, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer ib.CloseWindow(window);

    // A View holds a page's address and those of the pages before it,
    // more than a command's stack is for.
    const memory = sys.AllocVec(@sizeOf(View), exec.MEMF_ANY) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{COMMAND_NAME});
        return dos.RETURN_FAIL;
    };
    defer sys.FreeVec(memory);
    // The window's title is the View's until then.
    defer ib.SetWindowTitles(window, COMMAND_NAME, wn.TITLE_UNCHANGED);
    const v: *View = @ptrCast(@alignCast(memory));
    v.* = .{
        .sys = sys,
        .dl = dl,
        .ib = ib,
        .gb = @ptrCast(gfx_lib),
        .lb = @ptrCast(lay_lib),
        .hb = @ptrCast(html_lib),
        .ub = @ptrCast(util_lib),
        .tb = @ptrCast(timer_req.node.device.?),
        .window = window,
        .rp = @ptrFromInt(wattr(ib, window, wn.WA_RastPort)),
        .layer = @ptrFromInt(wattr(ib, window, wn.WA_Layer)),
        .look = if (argv[arg_standard] != 0) html.HTMLLOOK_STANDARD else html.HTMLLOOK_SYSTEM,
        .hook = .{ .fetch = fetch, .release = release },
        .bars = html_lib.revision >= 49 or html_lib.version > html.HTML_VERSION,
    };
    v.hook.data = v;
    defer v.close();
    defer if (v.stage) |s| s.free(v.gb);
    defer if (v.user_sheet) |sheet| sys.FreeVec(sheet);

    // The screen's ground says whether the user prefers a dark page.
    const draw_info = ib.GetScreenDrawInfo(screen);
    v.screen.ground = draw_info.pens[screens.BACKGROUNDPEN] | 0xFF00_0000;
    ib.FreeScreenDrawInfo(screen, draw_info);

    if (argv[arg_user] != 0) {
        const name: [*:0]const u8 = @ptrFromInt(argv[arg_user]);
        var length: usize = 0;
        v.user_sheet = readFile(sys, dl, name, &length) orelse {
            _ = Printf(dl, MSG_NOTREAD, .{name});
            _ = dl.PrintFault(dl.IoErr(), null);
            return dos.RETURN_FAIL;
        };
    }

    if (!v.resize()) return dos.RETURN_FAIL;
    if (!v.open(std.mem.span(file))) return dos.RETURN_FAIL;
    v.draw();

    while (true) {
        const got = ib.WaitIMsg(window, exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_WARN;
        var sized = false;
        while (ib.GetIMsg(window)) |im| {
            const class = im.class;
            const code = im.code;
            const mouse_x = im.mouse_x;
            const mouse_y = im.mouse_y;
            const seconds = im.seconds;
            const micros = im.micros;
            ib.ReplyIMsg(im);
            switch (class) {
                wn.IDCMP_CLOSEWINDOW => return dos.RETURN_OK,
                wn.IDCMP_NEWSIZE => sized = true,
                wn.IDCMP_RAWKEY => if (!v.key(code)) return dos.RETURN_OK,
                wn.IDCMP_MOUSEWHEEL => v.wheel(mouse_x, mouse_y, wn.wheelDown(code)),
                wn.IDCMP_MOUSEBUTTONS => switch (code) {
                    wn.SELECTDOWN => v.press(mouse_x, mouse_y, seconds, micros),
                    wn.SELECTUP => v.click(mouse_x, mouse_y),
                    else => {},
                },
                wn.IDCMP_MOUSEMOVE => v.drag(mouse_x, mouse_y),
                wn.IDCMP_INTUITICKS => v.tick(seconds, micros),
                else => {},
            }
        }
        if (sized) {
            if (!v.resize()) return dos.RETURN_FAIL;
            v.draw();
        }
    }
}
