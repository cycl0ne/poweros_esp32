// SPDX-License-Identifier: MIT
//! html.datatype 2: an HTML page as a browser shows it.
//!
//! A subclass of datatypesclass, no longer of text.datatype (the html
//! and css plan's §3.6): the page is html.library's. `OM_NEW` reads the
//! bytes - a file, memory, the clipboard - into a document with the
//! address they came from (`DTA_SourceAddress`), and makes the document
//! a page for the default public screen, with the program's hook to
//! fetch what it names (`DTA_FetchHook`): its style sheets then, its
//! pictures as it is laid out. A page fetches nothing without one.
//!
//! **Laid out on the layout process.** `GM_LAYOUT` is datatypesclass's,
//! which starts a process; there `DTM_ASYNCLAYOUT` lays the page out for
//! the object's box, on a stack of its own as large as a deep page
//! needs, so a long page takes as long as it takes and nothing waits on
//! it. `GM_RENDER` draws with `DrawPage`; while the page is being laid
//! out it draws only the ground, and the program, told the layout is
//! done (`DTA_Sync`), has it drawn again. `DTA_TopVert` and
//! `DTA_TopHoriz` count pixels, as text.datatype's do.
//!
//! **What a reader does.** Dragging the pointer over the page marks its
//! text (`MarkPage`), in the colours the page's `::selection` gives;
//! `DTM_COPY` puts what is marked on the clipboard, as the page reads
//! (`PageText`). A press let go on the link it was made on is told the
//! program as `DTA_Link` - the link's address as the page writes it,
//! which the program reads against `DTA_SourceAddress` - with the
//! object's `GA_RelVerify` gadget-up. `DTM_GOTO` scrolls to the element
//! whose `id` is the name, or to the `<a>` whose `name` is, and makes it
//! the page's target (`:target`, `SetNodeState`); an empty name goes to
//! the top and leaves no target.
//!
//! **Boxes that scroll.** A box in the page that scrolls (`overflow`)
//! is drawn with its own bars, as the page draws them (`DrawPage`), and
//! worked as a browser's are: the thumb dragged, a press on the track a
//! page towards it, the wheel over the box moving it as the view moves -
//! an eighth of what shows of it a notch, a line of 40 pixels at least -
//! until it goes no further, and the view after that (`GM_WHEEL`;
//! `HitPage`'s `scroller` and `part`, `NodeScroll`, `ScrollNode`). The
//! page's viewport is kept where the view is, so that a box fixed to it
//! is drawn and found there.
//!
//! The window's title is the page's `<title>`, its white space
//! collapsed; a page without one keeps the title it was made with. The
//! descriptor and the recognise call are 1.4's: a file named as a page
//! is one, bytes without a name are one when they start as a page does
//! (recognise.zig).
//!
//! **A program that wants more** reads the document and the page
//! (`HDTA_Document`, `HDTA_Page`) and goes on with html.library's
//! calls, between `DTA_Busy`'s ends - not while the page is laid out.
//!
//! It is on the 64-bit disks; the ESP32s' keep html.datatype 1.4, which
//! draws a page as text (html1/; the plan's decision D).

const std = @import("std");
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const classes = intuition.classes;
const classusr = intuition.classusr;
const gc = intuition.gadgetclass;
const screens = intuition.screens;
const ie = sdk.devices.inputevent;
const gadgets = sdk.gadgets;
const support = gadgets.support;
const iffparse = sdk.iffparse;
const datatypes = sdk.datatypes;
const subclass = datatypes.subclass;
const dtc = datatypes.datatypesclass;
const hdc = datatypes.htmlclass;
const html = sdk.html;
const recognise_mod = @import("recognise.zig");
const DosBase = sdk.interface.dos.DosBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const IFFParseBase = sdk.interface.iffparse.IFFParseBase;
const Class = classes.Class;
const Object = classes.Object;
const Base = gadgets.Base;
const TagItem = utility.TagItem;

/// The library the class is in; its ROM tag is `Library.resident_tag`.
/// Its one call, after the standard four, is the recognise function
/// datatypes.library asks.
///
/// datatypes.library is held because datatypesclass, the superclass, is
/// made when that library is first opened; html.library for the page,
/// iffparse.library because `DTM_COPY` writes an IFF form, dos.library
/// to read the file.
pub const Library = gadgets.ClassLibrary(.{
    .name = hdc.HTMLDTCLASS,
    .version = 2,
    .revision = 0,
    .date = "03.12.2026",
    .super = dtc.DATATYPESCLASS,
    .opens = &.{ datatypes.DATATYPESNAME, html.HTMLNAME, iffparse.IFFPARSENAME, dos.DOSNAME },
    .Instance = Data,
    .dispatch = dispatch,
    .functions = &.{exec.libraries.vec(recognise)},
});
comptime {
    _ = Library;
}

// The program's hook is handed to html.library as its own: the two are
// laid out alike.
comptime {
    if (@sizeOf(dtc.FetchHook) != @sizeOf(html.FetchHook) or
        @offsetOf(dtc.FetchHook, "fetch") != @offsetOf(html.FetchHook, "fetch") or
        @offsetOf(dtc.FetchHook, "release") != @offsetOf(html.FetchHook, "release") or
        @offsetOf(dtc.FetchHook, "data") != @offsetOf(html.FetchHook, "data"))
        @compileError("datatypes' FetchHook and html.library's are not laid out alike");
}

const opened_html = 1;
const opened_iffparse = 2;
const opened_dos = 3;

/// The first html.library with what a reader does (`SetNodeState`,
/// `MarkPage`).
const HTML_REVISION = 2;

/// The stack a page is laid out on: a page's boxes are laid out by
/// calls in calls, as deep as its elements are in each other.
const layout_stack = 512 * 1024;
/// The stack of what is asked on intuition's input task (`input_stack`).
const input_stack_size = 64 * 1024;

/// The longest link told, and the longest title.
const link_most = 1023;
const title_most = 255;

/// How large a window on a page looks right before it is laid out: a
/// page as a browser's window shows one.
const nominal_width = 800;
const nominal_height = 600;

/// How far the pointer goes from the press before it marks, in pixels:
/// a press that wobbles is still a press on a link.
const drag_slack = 3;

/// The view's place before the page's viewport is told it.
const unknown_view = std.math.minInt(i32);

/// A notch of the wheel moves a box in the page a line at least, in
/// pixels.
const wheel_line = 40;

/// html.datatype's part of an object.
pub const Data = extern struct {
    document: ?*html.Document = null,
    page: ?*html.Page = null,
    /// Kept by whatever lays the page out, changes it or asks it: held
    /// shared to draw and to ask what is where, alone to lay out, to
    /// mark and to go somewhere.
    lock: exec.SignalSemaphore = undefined,
    screen: html.Screen = .{},
    /// The viewport the page was laid out for, and how large it came
    /// out, in pixels; 0 before.
    laid_width: i32 = 0,
    laid_height: i32 = 0,
    width: i32 = 0,
    height: i32 = 0,
    /// The press: where it was in the page, the link it was on, and
    /// whether the pointer has gone far enough to mark.
    press_x: i32 = 0,
    press_y: i32 = 0,
    press: html.Place = .{},
    press_link: ?*const html.Node = null,
    dragging: bool = false,
    /// What is marked: from `press` to `now`.
    marked: bool = false,
    now: html.Place = .{},
    /// The element `DTM_GOTO` made the page's target; null for none.
    target: ?*const html.Node = null,
    /// Where the page's viewport was scrolled to (`ScrollNode` for no
    /// node), in pixels: the view's place when it was drawn last.
    view_x: i32 = unknown_view,
    view_y: i32 = 0,
    /// A box's thumb held: the box, along which side, where the pointer
    /// and the box were at the press, and how far the box goes for how
    /// far the thumb may.
    held: ?*const html.Node = null,
    held_vertical: bool = false,
    held_from: i32 = 0,
    held_at: i32 = 0,
    held_most: i32 = 0,
    held_travel: i32 = 0,
    /// The stack what is asked on intuition's input task runs on: a
    /// press's and a drag's `HitPage` and `MarkPage` walk the page's
    /// boxes as deep as they are in each other, and that task's own stack
    /// is small. One call at a time is on it: a hit is asked on the input
    /// task alone, holding the page shared, and a mark holds it alone.
    input_stack: ?*anyopaque = null,
    /// The link the press was let go on (`DTA_Link`); empty for none.
    link: [link_most + 1]u8 = @splat(0),
    title: [title_most + 1]u8 = @splat(0),
};

fn htmlOf(base: *Base) *HTMLBase {
    return @ptrCast(base.opened[opened_html].?);
}

/// datatypes.library's question, asked once the name has matched or when
/// there is none: whether the bytes are a page. 1.4's, as it was.
fn recognise(_: *Base, context: *datatypes.DTHookContext) callconv(.c) bool {
    const fib = context.fib orelse return false;
    if (fib.file_name[0] != 0) return true;
    const buffer = context.buffer orelse return false;
    return recognise_mod.looksLikePage(buffer[0..context.buffer_length]);
}

fn askSuper(base: *Base, cl: *Class, o: *Object, attr: utility.Tag) i32 {
    return @truncate(@as(isize, @bitCast(subclass.superAsk(base.intuition_base, cl, o, attr))));
}

// --- made and given back ------------------------------------------------------

/// The page read, made and titled. What went wrong, or 0.
fn make(base: *Base, cl: *Class, o: *Object, dl: *DosBase) i32 {
    const sys = base.sys_base;
    const ib = base.intuition_base;
    const hb = htmlOf(base);
    const own = classes.instData(Data, cl, o);
    if (hb.lib().revision < HTML_REVISION and hb.lib().version <= html.HTML_VERSION) return datatypes.DTERROR_INVALID_DATA;

    own.input_stack = sys.AllocVec(input_stack_size, exec.MEMF_ANY) orelse return dos.ERROR_NO_FREE_STORE;
    const bytes = switch (subclass.readSource(sys, dl, ib, cl, o)) {
        .got => |read| read,
        .too_large => return datatypes.DTERROR_TOO_LARGE,
        .no_file => return datatypes.DTERROR_COULDNT_OPEN,
    };
    defer sys.FreeVec(bytes.ptr);
    // Where it came from, which its addresses are read against: what the
    // program says, else the file's name.
    const address: ?[*:0]const u8 = @ptrFromInt(subclass.superAsk(ib, cl, o, dtc.DTA_SourceAddress));
    const document_tags = [_]TagItem{
        .{ .tag = if (address != null) html.HTMLA_Address else utility.TAG_IGNORE, .data = @intFromPtr(address) },
        .{},
    };
    const document = hb.ParseHTMLTagList(bytes.ptr, bytes.len, &document_tags) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;
    own.document = document;

    // The default public screen's ground says whether the user prefers
    // a dark page.
    if (ib.LockPubScreen(null)) |screen| {
        const draw_info = ib.GetScreenDrawInfo(screen);
        own.screen.ground = draw_info.pens[screens.BACKGROUNDPEN] | 0xFF00_0000;
        ib.FreeScreenDrawInfo(screen, draw_info);
        ib.UnlockPubScreen(null, screen);
    }
    const hook: ?*const dtc.FetchHook = @ptrFromInt(subclass.superAsk(ib, cl, o, dtc.DTA_FetchHook));
    const page_tags = [_]TagItem{
        .{ .tag = html.HPA_Screen, .data = @intFromPtr(&own.screen) },
        .{ .tag = if (hook != null) html.HPA_Fetch else utility.TAG_IGNORE, .data = @intFromPtr(hook) },
        .{},
    };
    own.page = hb.CreatePageTagList(document, &page_tags) orelse return datatypes.DTERROR_NOT_ENOUGH_DATA;

    // The page's name, and what a window it is shown in is titled.
    if (titleOf(hb, document, &own.title)) {
        subclass.superTell(ib, cl, o, &[_]TagItem{
            .{ .tag = dtc.DTA_ObjName, .data = @intFromPtr(&own.title) },
            .{ .tag = dtc.DTA_Title, .data = @intFromPtr(&own.title) },
            .{},
        });
    }
    subclass.superTell(ib, cl, o, &[_]TagItem{
        .{ .tag = dtc.DTA_NominalHoriz, .data = nominal_width },
        .{ .tag = dtc.DTA_NominalVert, .data = nominal_height },
        .{ .tag = dtc.DTA_HorizUnit, .data = 1 },
        .{ .tag = dtc.DTA_VertUnit, .data = 1 },
        .{},
    });
    return 0;
}

/// The page's `<title>`, its white space collapsed, into `into`; false
/// where it has none, or an empty one.
fn titleOf(hb: *HTMLBase, document: *html.Document, into: *[title_most + 1]u8) bool {
    const title = hb.QueryHTML(document.node, "title") orelse return false;
    var room: [title_most * 2 + 1]u8 = undefined;
    const length = @min(hb.HTMLText(title, &room, room.len), room.len - 1);
    var n: usize = 0;
    var space = false;
    for (room[0..length]) |c| {
        const blank = c == ' ' or c == '\t' or c == '\n' or c == '\r' or c == 0x0C;
        if (blank) {
            space = n > 0;
            continue;
        }
        if (space) {
            if (n + 1 >= title_most) break;
            into[n] = ' ';
            n += 1;
            space = false;
        }
        if (n >= title_most) break;
        into[n] = c;
        n += 1;
    }
    // Not in the middle of a character.
    if (n == title_most) {
        while (n > 0 and into[n] & 0xC0 == 0x80) n -= 1;
        if (n > 0 and into[n - 1] & 0xC0 == 0xC0) n -= 1;
    }
    into[n] = 0;
    return n > 0;
}

fn dispose(base: *Base, own: *Data) void {
    const sys = base.sys_base;
    const hb = htmlOf(base);
    // Nothing goes while the page is laid out.
    sys.ObtainSemaphore(&own.lock);
    defer sys.ReleaseSemaphore(&own.lock);
    hb.DisposePage(own.page);
    own.page = null;
    hb.DisposeHTMLDocument(own.document);
    own.document = null;
    if (own.input_stack) |stack| sys.FreeVec(stack);
    own.input_stack = null;
}

// --- laid out -----------------------------------------------------------------

/// What `layOutOn` is handed on its stack.
const LayoutJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    width: u32,
    height: u32,
};

fn layOutOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *LayoutJob = @ptrCast(@alignCast(arg.?));
    return job.hb.LayoutPage(job.page, job.width, job.height);
}

/// The page laid out for the object's box, on the layout process, and
/// the superclass told what came of it.
fn layOutFor(base: *Base, cl: *Class, o: *Object, info: *classusr.GadgetInfo) void {
    const sys = base.sys_base;
    const own = classes.instData(Data, cl, o);
    const box = gc.boxFor(gc.gadget(o), info);
    const width = @max(box.width, 1);
    const height = @max(box.height, 1);
    sys.ObtainSemaphore(&own.lock);
    const page = own.page orelse {
        sys.ReleaseSemaphore(&own.lock);
        return;
    };
    if (width != own.laid_width or height != own.laid_height) {
        var job = LayoutJob{ .hb = htmlOf(base), .page = page, .width = @intCast(width), .height = @intCast(height) };
        if (sys.NewStackRun(&layOutOn, &job, layout_stack) == html.HTML_OK) {
            own.laid_width = width;
            own.laid_height = height;
            own.view_x = unknown_view;
        } else {
            own.laid_width = 0;
            own.laid_height = 0;
        }
        var w: u32 = 0;
        var h: u32 = 0;
        htmlOf(base).PageSize(page, &w, &h);
        own.width = @intCast(@min(w, std.math.maxInt(i32)));
        own.height = @intCast(@min(h, std.math.maxInt(i32)));
    }
    const total_w = own.width;
    const total_h = own.height;
    sys.ReleaseSemaphore(&own.lock);
    tellSize(base, cl, o, box, total_w, total_h);
}

/// The superclass told how much there is and how much of it shows, the
/// view kept on the page.
fn tellSize(base: *Base, cl: *Class, o: *Object, box: gc.Box, total_w: i32, total_h: i32) void {
    const top_vert = @max(0, @min(askSuper(base, cl, o, dtc.DTA_TopVert), total_h - box.height));
    const top_horiz = @max(0, @min(askSuper(base, cl, o, dtc.DTA_TopHoriz), total_w - box.width));
    const tags = [_]TagItem{
        .{ .tag = dtc.DTA_TotalHoriz, .data = @bitCast(@as(isize, total_w)) },
        .{ .tag = dtc.DTA_TotalVert, .data = @bitCast(@as(isize, total_h)) },
        .{ .tag = dtc.DTA_VisibleHoriz, .data = @bitCast(@as(isize, @min(box.width, total_w))) },
        .{ .tag = dtc.DTA_VisibleVert, .data = @bitCast(@as(isize, @min(box.height, total_h))) },
        .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top_vert)) },
        .{ .tag = dtc.DTA_TopHoriz, .data = @bitCast(@as(isize, top_horiz)) },
        .{},
    };
    subclass.superTell(base.intuition_base, cl, o, &tags);
}

// --- drawn --------------------------------------------------------------------

fn draw(base: *Base, cl: *Class, o: *Object, r: *gc.GpRender) void {
    const info = r.gadget_info orelse return;
    const sys = base.sys_base;
    const gb = base.graphics_base;
    const own = classes.instData(Data, cl, o);
    const rp = r.rast_port;
    const box = gc.boxFor(gc.gadget(o), info);
    if (box.width <= 0 or box.height <= 0) return;
    const saved = support.Saved.of(gb, rp);
    defer saved.restore(gb, rp);
    // The ground first: where the page does not reach, and all of it
    // while the page is being laid out.
    support.fill(gb, rp, box, own.screen.ground);
    const top_horiz = askSuper(base, cl, o, dtc.DTA_TopHoriz);
    const top_vert = askSuper(base, cl, o, dtc.DTA_TopVert);
    if (top_horiz != own.view_x or top_vert != own.view_y) viewAt(base, own, top_horiz, top_vert);
    if (!sys.AttemptSemaphoreShared(&own.lock)) return;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return;
    if (own.laid_width == 0) return;
    // Within the box and nowhere else.
    var clip: graphics.Rect = .{};
    gb.GetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    const within = graphics.Rect{
        .min_x = @max(clip.min_x, box.left),
        .min_y = @max(clip.min_y, box.top),
        .max_x = @min(clip.max_x, box.left + box.width),
        .max_y = @min(clip.max_y, box.top + box.height),
    };
    if (within.max_x <= within.min_x or within.max_y <= within.min_y) return;
    gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&within) }, .{} });
    defer gb.SetRPAttrs(rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_ClipRect, .data = @intFromPtr(&clip) }, .{} });
    const area = graphics.Rect{
        .min_x = top_horiz,
        .min_y = top_vert,
        .max_x = top_horiz + box.width,
        .max_y = top_vert + box.height,
    };
    htmlOf(base).DrawPage(page, rp, box.left - top_horiz, box.top - top_vert, &area);
}

/// The page's viewport scrolled to where the view is (`ScrollNode` for
/// no node), so that a box fixed to it is drawn and found there: a
/// store, made on the caller's stack, holding the page alone - left for
/// the next drawing while anything else holds it.
fn viewAt(base: *Base, own: *Data, x: i32, y: i32) void {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return;
    if (own.laid_width == 0) return;
    var damage: graphics.Rect = .{};
    _ = htmlOf(base).ScrollNode(page, null, x, y, &damage);
    own.view_x = x;
    own.view_y = y;
}

// --- what a reader does -------------------------------------------------------

/// Where a pointer event fell on the page: the event says where it is in
/// the box, so what is left is how far the view has been scrolled.
fn placeIn(base: *Base, cl: *Class, o: *Object, where: graphics.Point) struct { x: i32, y: i32 } {
    return .{
        .x = where.x + askSuper(base, cl, o, dtc.DTA_TopHoriz),
        .y = where.y + askSuper(base, cl, o, dtc.DTA_TopVert),
    };
}

/// What `hitOn` is handed on the input stack.
const HitJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    x: i32,
    y: i32,
    hit: html.Hit = .{},
};

fn hitOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *HitJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.hb.HitPage(job.page, job.x, job.y, &job.hit));
}

/// The hit at (`x`, `y`) on the page, if the page is there to ask: not
/// while it is laid out. Asked on intuition's input task alone.
fn hitAt(base: *Base, own: *Data, x: i32, y: i32) ?html.Hit {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphoreShared(&own.lock)) return null;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return null;
    const stack = own.input_stack orelse return null;
    if (own.laid_width == 0) return null;
    var job = HitJob{ .hb = htmlOf(base), .page = page, .x = x, .y = y };
    if (sys.StackRun(&hitOn, &job, stack, input_stack_size) != 1) return null;
    return job.hit;
}

/// What `markOn` is handed on the input stack.
const MarkJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    from: ?*const html.Place,
    to: ?*const html.Place,
    damage: graphics.Rect = .{},
};

fn markOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *MarkJob = @ptrCast(@alignCast(arg.?));
    return @intFromBool(job.hb.MarkPage(job.page, job.from, job.to, &job.damage));
}

/// The mark set to run from the press to `to`, or taken away for null;
/// whether anything is to be drawn again.
fn markTo(base: *Base, own: *Data, to: ?html.Place) bool {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return false;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    const stack = own.input_stack orelse return false;
    var job = MarkJob{ .hb = htmlOf(base), .page = page, .from = null, .to = null };
    if (to) |place| {
        own.now = place;
        own.marked = true;
        job.from = &own.press;
        job.to = &own.now;
    } else {
        own.marked = false;
    }
    return sys.StackRun(&markOn, &job, stack, input_stack_size) == 1;
}

/// What `scrollOn` is handed on the input stack: a box that scrolls
/// asked where it is (`ask`), or scrolled.
const ScrollJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    node: *const html.Node,
    ask: bool = false,
    x: i32 = 0,
    y: i32 = 0,
    scroll: html.Scroll = .{},
    damage: graphics.Rect = .{},
};

fn scrollOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *ScrollJob = @ptrCast(@alignCast(arg.?));
    if (job.ask) return @intFromBool(job.hb.NodeScroll(job.page, job.node, &job.scroll));
    return @intFromBool(job.hb.ScrollNode(job.page, job.node, job.x, job.y, &job.damage));
}

/// Where `node`'s box that scrolls is, asked on intuition's input task
/// holding the page shared; null while it is laid out.
fn scrollOf(base: *Base, own: *Data, node: *const html.Node) ?html.Scroll {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphoreShared(&own.lock)) return null;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return null;
    const stack = own.input_stack orelse return null;
    if (own.laid_width == 0) return null;
    var job = ScrollJob{ .hb = htmlOf(base), .page = page, .node = node, .ask = true };
    if (sys.StackRun(&scrollOn, &job, stack, input_stack_size) != 1) return null;
    return job.scroll;
}

/// `node`'s box scrolled to (`x`, `y`) on the input task, holding the
/// page alone; whether it moved.
fn scrollTo(base: *Base, own: *Data, node: *const html.Node, x: i32, y: i32) bool {
    const sys = base.sys_base;
    if (!sys.AttemptSemaphore(&own.lock)) return false;
    defer sys.ReleaseSemaphore(&own.lock);
    const page = own.page orelse return false;
    const stack = own.input_stack orelse return false;
    if (own.laid_width == 0) return false;
    var job = ScrollJob{ .hb = htmlOf(base), .page = page, .node = node, .x = x, .y = y };
    return sys.StackRun(&scrollOn, &job, stack, input_stack_size) == 1;
}

/// A box's thumb along one of its bars, in pixels, as html.library
/// draws it: as long against the track - what shows of the box - as
/// what shows is against all it holds, 18 pixels at least, and as far
/// along it as the box is scrolled; how far it may go.
const Thumb = struct { at: i32, travel: i32 };

fn thumbOf(s: html.Scroll, vertical: bool) Thumb {
    const track: i64 = if (vertical) s.view_height else s.view_width;
    const whole: i64 = if (vertical) s.height else s.width;
    const most: i64 = if (vertical) s.most_y else s.most_x;
    const at: i64 = if (vertical) s.y else s.x;
    if (whole <= 0 or most <= 0 or track <= 0) return .{ .at = 0, .travel = 0 };
    const length = @max(@min(track, 18), @divTrunc(track * track, whole));
    const travel = track - length;
    return .{ .at = @intCast(@divTrunc(travel * std.math.clamp(at, 0, most), most)), .travel = @intCast(travel) };
}

/// A press on a scroll bar of a box in the page (`part`): its thumb
/// held, to be dragged; on its track a page towards the press, as a
/// browser's bar goes - seven eighths of what shows -; nothing on the
/// corner between two bars.
fn pressBar(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, hit: html.Hit, x: i32, y: i32) u32 {
    const scroller = hit.scroller orelse return gc.GMR_NOREUSE;
    if (hit.part == html.HTMLHP_CORNER) return gc.GMR_NOREUSE;
    const s = scrollOf(base, own, scroller) orelse return gc.GMR_NOREUSE;
    const vertical = hit.part == html.HTMLHP_THUMB_V or hit.part == html.HTMLHP_TRACK_V;
    const thumb = thumbOf(s, vertical);
    if (hit.part == html.HTMLHP_THUMB_V or hit.part == html.HTMLHP_THUMB_H) {
        own.held = scroller;
        own.held_vertical = vertical;
        own.held_from = if (vertical) y else x;
        own.held_at = if (vertical) s.y else s.x;
        own.held_most = if (vertical) s.most_y else s.most_x;
        own.held_travel = thumb.travel;
        return gc.GMR_MEACTIVE;
    }
    const seen: i32 = @intCast(if (vertical) s.view_height else s.view_width);
    const step: i32 = @max(@divTrunc(seen * 7, 8), 1);
    const start = if (vertical) s.view_y else s.view_x;
    const before = (if (vertical) y else x) < start + thumb.at;
    const by: i32 = if (before) -step else step;
    const moved = if (vertical) scrollTo(base, own, scroller, s.x, s.y + by) else scrollTo(base, own, scroller, s.x + by, s.y);
    if (moved) support.redraw(base.intuition_base, o, info);
    return gc.GMR_NOREUSE;
}

/// The thumb held dragged to where the pointer is: the box as far along
/// what it holds as the thumb is along its track.
fn dragThumb(base: *Base, o: *Object, own: *Data, info: *classusr.GadgetInfo, x: i32, y: i32) void {
    const held = own.held orelse return;
    if (own.held_travel <= 0) return;
    const moved_by = (if (own.held_vertical) y else x) - own.held_from;
    const to = own.held_at + @as(i32, @intCast(@divTrunc(@as(i64, moved_by) * own.held_most, own.held_travel)));
    const s = scrollOf(base, own, held) orelse return;
    const moved = if (own.held_vertical) scrollTo(base, own, held, s.x, to) else scrollTo(base, own, held, to, s.y);
    if (moved) support.redraw(base.intuition_base, o, info);
}

/// `GM_WHEEL`: a box in the page under the pointer that scrolls moved
/// as the view would be - an eighth of what shows of it a notch, a line
/// at least -, and the turn taken; where there is none, or it goes no
/// further that way, the view's (false).
fn wheel(base: *Base, cl: *Class, o: *Object, wh: *gc.GpWheel) bool {
    const own = classes.instData(Data, cl, o);
    const at = placeIn(base, cl, o, wh.mouse);
    const hit = hitAt(base, own, at.x, at.y) orelse return false;
    const scroller = hit.scroller orelse return false;
    const s = scrollOf(base, own, scroller) orelse return false;
    const x = wheeled(s.x, @intCast(s.view_width), s.most_x, wh.across);
    const y = wheeled(s.y, @intCast(s.view_height), s.most_y, wh.down);
    if (x == s.x and y == s.y) return false;
    if (scrollTo(base, own, scroller, x, y)) support.redraw(base.intuition_base, o, wh.gadget_info);
    return true;
}

fn wheeled(at: i32, seen: i32, most: i32, notches: i32) i32 {
    if (notches == 0 or most <= 0) return at;
    const per_notch: i64 = @max(@divTrunc(seen, 8), @min(wheel_line, @divTrunc(seen * 7, 8)), 1);
    return @intCast(std.math.clamp(@as(i64, at) + per_notch * notches, 0, most));
}

fn goActive(base: *Base, cl: *Class, o: *Object, input: *gc.GpInput) u32 {
    const info = input.gadget_info orelse return gc.GMR_NOREUSE;
    const own = classes.instData(Data, cl, o);
    const at = placeIn(base, cl, o, input.mouse);
    own.link[0] = 0;
    own.dragging = false;
    own.held = null;
    own.press_x = at.x;
    own.press_y = at.y;
    const hit = hitAt(base, own, at.x, at.y) orelse return gc.GMR_NOREUSE;
    if (hit.part != html.HTMLHP_CONTENT) return pressBar(base, o, own, info, hit, at.x, at.y);
    own.press = hit.place;
    own.press_link = hit.link;
    // A press takes away what was marked.
    if (own.marked and markTo(base, own, null)) support.redraw(base.intuition_base, o, info);
    return gc.GMR_MEACTIVE;
}

fn handleInput(base: *Base, cl: *Class, o: *Object, input: *gc.GpInput) u32 {
    const info = input.gadget_info orelse return gc.GMR_NOREUSE;
    const own = classes.instData(Data, cl, o);
    const event = input.event orelse return gc.GMR_MEACTIVE;
    const at = placeIn(base, cl, o, input.mouse);
    const pointer = event.class == ie.IECLASS_NEWPOINTERPOS or event.class == ie.IECLASS_RAWMOUSE;
    if (!pointer) return gc.GMR_MEACTIVE;
    // A thumb held: dragged until the button is let go.
    if (own.held != null) {
        if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
            own.held = null;
            input.termination.* = 0;
            return gc.GMR_NOREUSE;
        }
        dragThumb(base, o, own, info, at.x, at.y);
        return gc.GMR_MEACTIVE;
    }
    if (!own.dragging and (@abs(at.x - own.press_x) > drag_slack or @abs(at.y - own.press_y) > drag_slack)) own.dragging = true;

    // The button let go: on the link it was pressed on, that link is
    // told; else the mark stays as it is.
    if (event.code == ie.IECODE_LBUTTON | ie.IECODE_UP_PREFIX) {
        input.termination.* = 0;
        if (!own.dragging) {
            if (own.press_link) |link| {
                const hit = hitAt(base, own, at.x, at.y);
                if (hit != null and hit.?.link == link) {
                    if (tellLink(base, own, link)) return gc.GMR_NOREUSE | gc.GMR_VERIFY;
                }
            }
        }
        return gc.GMR_NOREUSE;
    }
    if (own.dragging) {
        if (hitAt(base, own, at.x, at.y)) |hit| {
            if (hit.place.node != null and own.press.node != null) {
                if (markTo(base, own, hit.place)) support.redraw(base.intuition_base, o, info);
            }
        }
    }
    return gc.GMR_MEACTIVE;
}

/// The link's address as the page writes it, kept to be told; false
/// for one with none, or one too long to keep.
fn tellLink(base: *Base, own: *Data, link: *const html.Node) bool {
    const href = htmlOf(base).GetHTMLAttribute(link, "href") orelse return false;
    const text = std.mem.span(href);
    const trimmed = std.mem.trim(u8, text, " \t\n\r\x0C");
    if (trimmed.len == 0 or trimmed.len > link_most) return false;
    @memcpy(own.link[0..trimmed.len], trimmed);
    own.link[trimmed.len] = 0;
    return true;
}

/// What `textOn` is handed on its stack: the text from one place to
/// another, measured for a null buffer.
const TextJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    from: *const html.Place,
    to: *const html.Place,
    buffer: ?[*]u8 = null,
    size: usize = 0,
    length: usize = 0,
};

fn textOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *TextJob = @ptrCast(@alignCast(arg.?));
    job.length = job.hb.PageText(job.page, job.from, job.to, job.buffer, job.size);
    return 0;
}

/// `DTM_COPY`: the text marked put on the clipboard, as the page reads.
/// The page's text is walked on a stack of its own, as deep as the page
/// is, which the caller's may not be.
fn copy(base: *Base, own: *Data) bool {
    const sys = base.sys_base;
    const ip: *IFFParseBase = @ptrCast(base.opened[opened_iffparse] orelse return false);
    sys.ObtainSemaphoreShared(&own.lock);
    defer sys.ReleaseSemaphore(&own.lock);
    if (!own.marked) return false;
    const page = own.page orelse return false;
    var job = TextJob{ .hb = htmlOf(base), .page = page, .from = &own.press, .to = &own.now };
    if (sys.NewStackRun(&textOn, &job, layout_stack) != 0 or job.length == 0) return false;
    const length = job.length;
    const memory: [*]u8 = @ptrCast(sys.AllocVec(length + 1, exec.MEMF_ANY) orelse return false);
    defer sys.FreeVec(memory);
    job.buffer = memory;
    job.size = length + 1;
    if (sys.NewStackRun(&textOn, &job, layout_stack) != 0) return false;
    return iffparse.clip.writeText(ip, memory[0..@min(job.length, length)]);
}

// --- gone to ------------------------------------------------------------------

/// What `targetOn` is handed on its stack: the target given, which lays
/// the page out again.
const TargetJob = struct {
    hb: *HTMLBase,
    page: *html.Page,
    node: *const html.Node,
    set: u32,
};

fn targetOn(arg: ?*anyopaque) callconv(.c) i32 {
    const job: *TargetJob = @ptrCast(@alignCast(arg.?));
    var damage: graphics.Rect = .{};
    return @intFromBool(job.hb.SetNodeState(job.page, job.node, html.HTMLSTATE_TARGET, job.set, &damage));
}

/// The element a place's name names, as the HTML standard finds a
/// page's indicated part: the first whose `id` it is, else the first
/// `<a>` whose `name` it is.
fn indicated(hb: *HTMLBase, document: *html.Document, name: [*:0]const u8) ?*const html.Node {
    if (hb.FindHTMLElement(document, name)) |found| return found;
    const wanted = std.mem.span(name);
    var at: ?*const html.Node = document.node.first;
    while (at) |n| {
        if (n.kind == html.HTML_ELEMENT and n.space == html.HTMLNS_HTML and n.tag == @intFromEnum(html.Tag.a)) {
            if (hb.GetHTMLAttribute(n, "name")) |value| {
                if (std.mem.eql(u8, std.mem.span(value), wanted)) return n;
            }
        }
        // The next in the order of the page.
        if (n.first) |child| {
            at = child;
            continue;
        }
        var up: ?*const html.Node = n;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u.next) |next| {
                at = next;
                break;
            }
        }
    }
    return null;
}

/// A place's name as an address writes it - `%20` for a space - read
/// back, into `into`; null where it has nothing to read back or is too
/// long.
fn decoded(name: [*:0]const u8, into: []u8) ?[*:0]const u8 {
    const text = std.mem.span(name);
    if (std.mem.indexOfScalar(u8, text, '%') == null) return null;
    var n: usize = 0;
    var i: usize = 0;
    while (i < text.len) {
        if (n + 1 >= into.len) return null;
        if (text[i] == '%' and i + 2 < text.len) {
            const hi = std.fmt.charToDigit(text[i + 1], 16) catch null;
            const lo = std.fmt.charToDigit(text[i + 2], 16) catch null;
            if (hi != null and lo != null) {
                into[n] = hi.? * 16 + lo.?;
                n += 1;
                i += 3;
                continue;
            }
        }
        into[n] = text[i];
        n += 1;
        i += 1;
    }
    into[n] = 0;
    return @ptrCast(into.ptr);
}

/// `DTM_GOTO`: the view scrolled to the element the message names, made
/// the page's target, as the object's own update - so that it is drawn,
/// where it has a window - and its target told the new top, so that its
/// bars follow. An empty name goes to the top and leaves no target.
fn goTo(base: *Base, cl: *Class, o: *Object, msg: *dtc.DtGoto) usize {
    const sys = base.sys_base;
    const ib = base.intuition_base;
    const hb = htmlOf(base);
    const own = classes.instData(Data, cl, o);
    const name = msg.node_name orelse return 0;
    var top: i32 = 0;
    {
        sys.ObtainSemaphore(&own.lock);
        defer sys.ReleaseSemaphore(&own.lock);
        const document = own.document orelse return 0;
        const page = own.page orelse return 0;
        var node: ?*const html.Node = null;
        if (name[0] != 0) {
            node = indicated(hb, document, name);
            if (node == null) {
                var room: [256]u8 = undefined;
                if (decoded(name, &room)) |plain| node = indicated(hb, document, plain);
            }
            if (node == null) return 0;
        }
        // The target given - or the last one taken away -, which lays
        // the page out again.
        const changes: ?*const html.Node = if (node) |n| (if (n != own.target) n else null) else own.target;
        if (changes) |t| {
            var job = TargetJob{ .hb = hb, .page = page, .node = t, .set = if (node != null) html.HTMLSTATE_TARGET else 0 };
            _ = sys.NewStackRun(&targetOn, &job, layout_stack);
            own.target = node;
            var w: u32 = 0;
            var h: u32 = 0;
            hb.PageSize(page, &w, &h);
            own.width = @intCast(@min(w, std.math.maxInt(i32)));
            own.height = @intCast(@min(h, std.math.maxInt(i32)));
        }
        if (node) |n| {
            var box: graphics.Rect = .{};
            if (!hb.NodeBox(page, n, &box)) return 0;
            top = box.min_y;
        }
    }
    const seen = askSuper(base, cl, o, dtc.DTA_VisibleVert);
    top = @max(0, @min(top, own.height - seen));
    const tags = [_]TagItem{
        .{ .tag = dtc.DTA_TotalVert, .data = @bitCast(@as(isize, own.height)) },
        .{ .tag = dtc.DTA_TotalHoriz, .data = @bitCast(@as(isize, own.width)) },
        .{ .tag = dtc.DTA_TopVert, .data = @bitCast(@as(isize, top)) },
        .{},
    };
    var update = classusr.OpUpdate{ .method_id = classusr.OM_UPDATE, .attr_list = &tags, .gadget_info = msg.gadget_info, .flags = 0 };
    _ = ib.SendMessage(o, @ptrCast(&update));
    support.notify(ib, o, msg.gadget_info, &tags, 0);
    support.redraw(ib, o, msg.gadget_info);
    return 1;
}

// --- the dispatcher -----------------------------------------------------------

fn getAttr(own: *Data, attr: utility.Tag, storage: *usize) bool {
    storage.* = switch (attr) {
        dtc.DTA_Link => @intFromPtr(&own.link),
        hdc.HDTA_Document => @intFromPtr(own.document),
        hdc.HDTA_Page => @intFromPtr(own.page),
        else => return false,
    };
    return true;
}

fn dispatch(hook: *utility.Hook, object: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const cl: *Class = @ptrCast(hook);
    const base = gadgets.baseOf(cl);
    const ib = base.intuition_base;
    const msg: *classusr.Msg = @ptrCast(@alignCast(message orelse return 0));
    const o: ?*Object = @ptrCast(object);

    switch (msg.method_id) {
        classusr.OM_NEW => {
            const made = ib.SendSuperMessage(cl, o, msg);
            if (made == 0) return 0;
            const obj: *Object = @ptrFromInt(made);
            const own = classes.instData(Data, cl, obj);
            own.* = .{};
            base.sys_base.InitSemaphore(&own.lock);
            const dl: *DosBase = @ptrCast(base.opened[opened_dos].?);
            const failure = make(base, cl, obj, dl);
            if (failure != 0) {
                _ = dl.SetIoErr(failure);
                ib.DisposeObject(obj);
                return 0;
            }
            return made;
        },
        classusr.OM_DISPOSE => {
            dispose(base, classes.instData(Data, cl, o orelse return 0));
            return ib.SendSuperMessage(cl, o, msg);
        },
        classusr.OM_GET => {
            const get: *classusr.OpGet = @ptrCast(@alignCast(msg));
            if (getAttr(classes.instData(Data, cl, o.?), get.attr_id, get.storage)) return 1;
            return ib.SendSuperMessage(cl, o, msg);
        },
        dtc.DTM_GOTO => return goTo(base, cl, o.?, @ptrCast(@alignCast(msg))),
        gc.GM_RENDER => {
            draw(base, cl, o.?, @ptrCast(@alignCast(msg)));
            return 0;
        },
        gc.GM_HITTEST => return gc.GMR_GADGETHIT,
        gc.GM_WHEEL => {
            if (wheel(base, cl, o.?, @ptrCast(@alignCast(msg)))) return gc.GMWR_TAKEN;
            return ib.SendSuperMessage(cl, o, msg);
        },
        gc.GM_GOACTIVE => return goActive(base, cl, o.?, @ptrCast(@alignCast(msg))),
        gc.GM_HANDLEINPUT => return handleInput(base, cl, o.?, @ptrCast(@alignCast(msg))),
        dtc.DTM_PROCLAYOUT, dtc.DTM_ASYNCLAYOUT => {
            const lay: *gc.GpLayout = @ptrCast(@alignCast(msg));
            const info = lay.gadget_info orelse return 0;
            layOutFor(base, cl, o.?, info);
            return 1;
        },
        dtc.DTM_FRAMEBOX => {
            const frame: *dtc.DtFrameBox = @ptrCast(@alignCast(msg));
            const own = classes.instData(Data, cl, o.?);
            frame.frame_info.* = frame.contents_info.*;
            frame.frame_info.width = @intCast(@max(if (own.width > 0) own.width else nominal_width, 0));
            frame.frame_info.height = @intCast(@max(if (own.height > 0) own.height else nominal_height, 0));
            frame.frame_info.flags = dtc.FIF_SCROLLABLE;
            return 1;
        },
        dtc.DTM_CLEARSELECTED => {
            const own = classes.instData(Data, cl, o.?);
            if (own.marked) _ = markTo(base, own, null);
            return 1;
        },
        dtc.DTM_COPY => return @intFromBool(copy(base, classes.instData(Data, cl, o.?))),
        else => return ib.SendSuperMessage(cl, o, msg),
    }
}
