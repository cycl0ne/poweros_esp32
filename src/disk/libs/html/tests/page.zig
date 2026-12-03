// SPDX-License-Identifier: MIT
//! Host tests of html.library's pages (1.1): the library made from its
//! ROM tag on the ROM's exec, utility and dos, with rtg, graphics,
//! css.library, truetype.library and diskfont.library, and a RAM disk as
//! FONTS: with truetype's test font as the serif family; a page made,
//! laid out, drawn into memory, asked what is where and what its text
//! is, through the jump table, and nothing left behind. The layout
//! itself is tested in its module (engine/tests/page.zig).

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const html = sdk.html;
const graphics = sdk.graphics;
const diskfont = sdk.diskfont;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const html_init = @import("../html_init.zig");
const css_init = @import("../../css/css_init.zig");
const truetype_init = @import("../../truetype/truetype_init.zig");
const diskfont_init = @import("../../diskfont/diskfont_init.zig");
const tt = @import("../../truetype/tests/truetype.zig");
const fontfile = diskfont.fontfile;

const testing = std.testing;
const HTMLBase = sdk.interface.html.HTMLBase;
const DiskfontBase = sdk.interface.diskfont.DiskfontBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const DosBase = sdk.interface.dos.DosBase;
const TagItem = utility.TagItem;
const Pen = graphics.Pen;

/// Memory lent to exec: the page's boxes and lines, css.library's
/// cascade and stacks, the fonts, the disk.
var lent: [8 * 1024 * 1024]u8 align(16) = undefined;

/// The RAM disk behind FONTS:, answering the test process's packets.
const Disk = struct {
    var port: exec.MsgPort = undefined;
    var disk: host.ram.RamDisk = undefined;
    var dl: *DosBase = undefined;

    fn wait(proc: *dos.Process, sys: *sdk.interface.exec.ExecBase) callconv(.c) *exec.Message {
        const pkt = dos.DosPacket.fromMessage(sys.GetMsg(&port).?);
        const reply = disk.answer(pkt);
        dl.ReplyPkt(pkt, reply.res1, reply.res2);
        return sys.GetMsg(&proc.msg_port).?;
    }
};

/// exec, utility, dos, rtg and graphics; a process with FONTS: behind
/// it; css.library, truetype.library, diskfont.library and html.library
/// made, and html.library opened.
const Rig = struct {
    db: *host.dos.DosBase,
    gb: *host.graphics.GraphicsBase,
    proc: dos.Process = .{},
    saved: ?*kexec.Task = null,
    region: *exec.MemHeader = undefined,
    css_library: *exec.Library = undefined,
    truetype_library: *exec.Library = undefined,
    diskfont_library: *exec.Library = undefined,
    html_library: *exec.Library = undefined,
    dfb: *DiskfontBase = undefined,
    hb: *HTMLBase = undefined,

    fn init(rig: *Rig) !void {
        rig.* = .{ .db = try host.dos.testSetUp(), .gb = undefined };
        rig.region = sys().AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent") orelse return error.NoRegion;
        _ = kexec.InitResident(kexec.SysBase, &host.rtg.rtg_library_tag, null) orelse return error.NoRtg;
        const made = kexec.InitResident(kexec.SysBase, &host.graphics.graphics_library_tag, null) orelse return error.NoGraphics;
        rig.gb = @fieldParentPtr("lib", @as(*exec.Library, @ptrCast(@alignCast(made))));

        rig.proc.task.node.name = "test process";
        host.dos_process.initMsgPort(&rig.proc);
        rig.saved = kexec.SysBase.cpu().this_task;
        kexec.SysBase.cpu().this_task = &rig.proc.task;

        const dos_lib = rig.dosLib();
        Disk.dl = dos_lib;
        Disk.port = .{ .flags = exec.PA_IGNORE };
        Disk.port.msg_list.init(.message);
        Disk.disk = try host.ram.RamDisk.init(rig.db.sys_base, dos_lib, rig.db.utility_base, &Disk.port);
        const node = dos_lib.MakeDosEntry("FONTS", dos.DLT_DEVICE).?;
        node.task = &Disk.port;
        try testing.expect(dos_lib.AddDosEntry(node));
        rig.proc.pkt_wait = &Disk.wait;

        rig.css_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &css_init.css_library_tag, null) orelse return error.NoCss));
        rig.truetype_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &truetype_init.truetype_library_tag, null) orelse return error.NoTrueType));
        rig.diskfont_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &diskfont_init.diskfont_library_tag, null) orelse return error.NoDiskfont));
        rig.dfb = @ptrCast(sys().OpenLibrary(diskfont.DISKFONTNAME, diskfont.DISKFONT_VERSION) orelse return error.NoDiskfontBase);
        try rig.writeSerif();
        rig.html_library = @ptrCast(@alignCast(kexec.InitResident(kexec.SysBase, &html_init.html_library_tag, null) orelse return error.NoHtml));
        rig.hb = @ptrCast(sys().OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse return error.NoHtmlBase);
    }

    fn sys() *sdk.interface.exec.ExecBase {
        return kexec.SysBase.iface();
    }

    fn dosLib(rig: *Rig) *DosBase {
        return host.dos.testBase(rig.db);
    }

    fn graphicsLib(rig: *Rig) *GraphicsBase {
        return @ptrCast(rig.gb);
    }

    /// Every library closed by what opened it and expunged, the disk and
    /// the rest taken down, and nothing left behind.
    fn deinit(rig: *Rig) !void {
        sys().CloseLibrary(rig.hb.lib());
        _ = sys().RemLibrary(rig.html_library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, html.HTMLNAME) == null);
        // What a page opened, it closed again.
        try testing.expectEqual(@as(u16, 0), rig.css_library.open_cnt);
        try testing.expectEqual(@as(u16, 1), rig.diskfont_library.open_cnt);
        sys().CloseLibrary(rig.dfb.lib());
        _ = sys().RemLibrary(rig.diskfont_library);
        _ = sys().RemLibrary(rig.css_library);
        try testing.expectEqual(@as(u16, 0), rig.truetype_library.open_cnt);
        _ = sys().RemLibrary(rig.truetype_library);
        Disk.disk.deinit();
        kexec.SysBase.cpu().this_task = rig.saved.?;

        const gb = rig.gb;
        const rb: *host.rtg.RtgBase = @ptrCast(@alignCast(gb.rtg_base));
        const ub: *exec.Library = @ptrCast(@alignCast(gb.utility_base));
        host.graphics.freeOwnedForTests(gb);
        kexec.CloseLibrary(kexec.SysBase, &rb.lib);
        kexec.CloseLibrary(kexec.SysBase, ub);
        kexec.Remove(kexec.SysBase, &gb.lib.node);
        kexec.freeLibraryMemory(kexec.SysBase, &gb.lib);
        kexec.CloseLibrary(kexec.SysBase, ub);
        kexec.Remove(kexec.SysBase, &rb.lib.node);
        kexec.freeLibraryMemory(kexec.SysBase, &rb.lib);
        try host.dos.testTearDown(rig.db);
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys().Remove(&rig.region.node);
        kexec.deinit();
    }

    /// A file on FONTS:.
    fn write(rig: *Rig, name: [*:0]const u8, bytes: []const u8) !void {
        const fh = rig.dosLib().Open(name, dos.MODE_NEWFILE) orelse return error.NoFile;
        try testing.expectEqual(@as(isize, @intCast(bytes.len)), rig.dosLib().Write(fh, bytes.ptr, @intCast(bytes.len)));
        try testing.expect(rig.dosLib().Close(fh));
    }

    /// truetype's test font as serif.font - 1000 units, ascender 800,
    /// descender 200, A to C squares 600 wide -, which a page's text is
    /// in when it names no family the disk has.
    fn writeSerif(rig: *Rig) !void {
        var out: tt.Out = .{};
        tt.buildFont(&out);
        const made = rig.dosLib().CreateDir("FONTS:serif") orelse return error.NoDir;
        rig.dosLib().UnLock(made);
        try rig.write("FONTS:serif/serif.ttf", out.bytes[0..out.len]);
        const fonts = rig.dosLib().Lock("FONTS:", dos.SHARED_LOCK).?;
        defer rig.dosLib().UnLock(fonts);
        const contents = rig.dfb.NewFontContents(fonts, "serif.font") orelse return error.NoContents;
        defer rig.dfb.DisposeFontContents(contents);
        const block: [*]align(4) u8 = @ptrCast(contents);
        try rig.write("FONTS:serif.font", block[0..fontfile.contentsSize(contents.count)]);
    }

    fn parse(rig: *Rig, bytes: []const u8, tags: ?[*]const TagItem) !*html.Document {
        return rig.hb.ParseHTMLTagList(bytes.ptr, bytes.len, tags) orelse error.NotRead;
    }
};

/// A picture in memory to draw a page into, filled with `ground`.
fn Canvas(comptime width: u32, comptime height: u32) type {
    return struct {
        pixels: [width * height]u32 = undefined,
        surface: sdk.rtg.Surface = undefined,
        rp: *graphics.RastPort = undefined,

        const Self = @This();

        fn up(c: *Self, gb: *GraphicsBase, ground: Pen) !void {
            c.surface = .{ .pixels = @ptrCast(&c.pixels), .width = width, .height = height, .pitch = width * 4, .size_bytes = width * height * 4, .format = .rgba32 };
            c.rp = gb.CreateRastPortTagList(&[_]TagItem{ .{ .tag = graphics.RPTAG_Surface, .data = @intFromPtr(&c.surface) }, .{} }) orelse return error.NoRastPort;
            c.fill(gb, ground);
        }

        fn fill(c: *Self, gb: *GraphicsBase, ground: Pen) void {
            gb.SetRPAttrs(c.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = ground }, .{} });
            gb.RectFill(c.rp, &.{ .max_x = width, .max_y = height });
        }

        fn at(c: *Self, gb: *GraphicsBase, x: i32, y: i32) Pen {
            var out: Pen = 0;
            _ = gb.ReadPixel(c.rp, x, y, &out);
            return out;
        }

        /// How many pixels from (`x0`, `y0`) up to (`x1`, `y1`) are
        /// `pen`: where a letter's edges are smoothed, a pixel is the two
        /// colours mixed, so what is drawn is counted rather than looked
        /// at in one place.
        fn count(c: *Self, gb: *GraphicsBase, x0: i32, y0: i32, x1: i32, y1: i32, pen: Pen) u32 {
            var n: u32 = 0;
            var y = y0;
            while (y < y1) : (y += 1) {
                var x = x0;
                while (x < x1) : (x += 1) {
                    if (c.at(gb, x, y) == pen) n += 1;
                }
            }
            return n;
        }

        fn down(c: *Self, gb: *GraphicsBase) void {
            gb.FreeRastPort(c.rp);
        }
    };
}

/// What the test's hook was asked for, and what it handed out.
const Fetched = struct {
    var asked: [256]u8 = undefined;
    var asked_len: usize = 0;
    var out: u32 = 0;
    const sheet = "#p { margin-top: 5px }";

    fn fetch(hook: *const html.FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
        _ = hook;
        const text = mem.span(address);
        asked_len = @min(text.len, asked.len);
        @memcpy(asked[0..asked_len], text[0..asked_len]);
        if (!mem.endsWith(u8, text, "/s.css")) return null;
        out += 1;
        length.* = sheet.len;
        return sheet.ptr;
    }

    fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
        _ = hook;
        std.debug.assert(bytes == sheet.ptr and length == sheet.len);
        out -= 1;
    }
};

const markup =
    \\<!DOCTYPE html><style>body { margin: 0 } p { margin: 0 }</style>
    \\<p id=p>AAA</p><div id=d style="height: 10px; background-color: #FF0000"></div>
;

test "html: a page laid out in the disk's fonts, drawn, and asked what is where (1.1)" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    try testing.expect(hb.lib().revision >= 1);

    // The font the page's text is in, as the page opens it: the serif
    // family at 16 pixels.
    const em = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 16 * 64 }, .{} };
    const font = rig.dfb.OpenDiskFont(&.{ .name = "serif.font", .y_size = 16, .tags = &em }) orelse return error.NoFont;
    const line: i32 = font.image.height;
    const baseline: i32 = font.image.baseline;
    gb.CloseFont(font);

    const document = try rig.parse(markup, null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    // Nothing laid out, nothing there.
    var width: u32 = 7;
    var height: u32 = 7;
    hb.PageSize(page, &width, &height);
    try testing.expectEqual(@as(u32, 0), width);
    var hit: html.Hit = undefined;
    try testing.expect(!hb.HitPage(page, 1, 1, &hit));
    try testing.expect(hit.node == null);

    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 100));
    hb.PageSize(page, &width, &height);
    try testing.expectEqual(@as(u32, 200), width);
    try testing.expectEqual(@as(u32, 100), height);

    // The paragraph one line of the font high, the block under it.
    const p = hb.FindHTMLElement(document, "p").?;
    const d = hb.FindHTMLElement(document, "d").?;
    var box: graphics.Rect = .{};
    try testing.expect(hb.NodeBox(page, p, &box));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 200, .max_y = line }, box);
    try testing.expect(hb.NodeBox(page, d, &box));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = line, .max_x = 200, .max_y = line + 10 }, box);
    try testing.expect(!hb.NodeBox(page, hb.QueryHTML(document.node, "style").?, &box));

    // Drawn: the canvas white over the whole viewport, the block red,
    // the A a black square on the baseline.
    var canvas: Canvas(200, 100) = .{};
    try canvas.up(gb, 0xFF00FF00);
    defer canvas.down(gb);
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 200, .max_y = 100 });
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), canvas.at(gb, 150, 60));
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 100, line + 5));
    try testing.expectEqual(@as(Pen, 0xFF000000), canvas.at(gb, 4, baseline - 5));
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), canvas.at(gb, 100, baseline - 5));
    // A part of it, scrolled: only the part, where the program put it.
    canvas.fill(gb, 0xFF00FF00);
    hb.DrawPage(page, canvas.rp, 10, 20 - line, &.{ .min_x = 0, .min_y = line, .max_x = 50, .max_y = line + 10 });
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 10, 20));
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 59, 29));
    try testing.expectEqual(@as(Pen, 0xFF00FF00), canvas.at(gb, 60, 25));
    try testing.expectEqual(@as(Pen, 0xFF00FF00), canvas.at(gb, 30, 30));
    try testing.expectEqual(@as(Pen, 0xFF00FF00), canvas.at(gb, 30, 19));
    // The RastPort as it was.
    var pen: Pen = 0;
    gb.GetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_APen, .data = @intFromPtr(&pen) }, .{} });
    try testing.expectEqual(@as(Pen, 0xFF00FF00), pen);

    // What is where: the A's a tenth of an em and more wide, the place
    // nearer the start of the second or its end.
    const text = p.first.?;
    try testing.expect(hb.HitPage(page, 11, 4, &hit));
    try testing.expectEqual(@as(?*const html.Node, p), hit.node);
    try testing.expectEqual(html.Place{ .node = text, .offset = 1 }, hit.place);
    try testing.expect(hit.link == null);
    try testing.expect(hb.HitPage(page, 17, 4, &hit));
    try testing.expectEqual(html.Place{ .node = text, .offset = 2 }, hit.place);
    try testing.expect(hb.HitPage(page, 100, line + 2, &hit));
    try testing.expectEqual(@as(?*const html.Node, d), hit.node);

    // The text: all of it, measured, and cut with a NUL.
    const all = html.Place{};
    var room: [8]u8 = undefined;
    try testing.expectEqual(@as(usize, 3), hb.PageText(page, &all, &all, null, 0));
    try testing.expectEqual(@as(usize, 3), hb.PageText(page, &all, &all, &room, room.len));
    try testing.expectEqualStrings("AAA", mem.span(@as([*:0]u8, @ptrCast(&room))));
    try testing.expectEqual(@as(usize, 3), hb.PageText(page, &all, &all, &room, 3));
    try testing.expectEqualStrings("AA", mem.span(@as([*:0]u8, @ptrCast(&room))));
    const from = html.Place{ .node = text, .offset = 1 };
    try testing.expectEqual(@as(usize, 2), hb.PageText(page, &from, &all, &room, room.len));
    try testing.expectEqualStrings("AA", mem.span(@as([*:0]u8, @ptrCast(&room))));

    // Another viewport: laid out again, as wide.
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 120, 40));
    try testing.expect(hb.NodeBox(page, d, &box));
    try testing.expectEqual(@as(i32, 120), box.max_x);
    hb.PageSize(page, &width, &height);
    try testing.expectEqual(@as(u32, 120), width);
    try testing.expectEqual(@as(u32, 40), height);

    hb.DisposePage(page);
    hb.DisposePage(null);
}

test "html: an element made the target and text marked, as a reader does (1.2)" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    try testing.expect(hb.lib().revision >= 2);
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 10px; background: #0000FF }
        \\div:target { background: #FF0000 } body:target-within { background: #FFFF00 }
        \\p { margin: 0 } .own::selection { background-color: #00FF00; color: #FF00FF }</style>
        \\<div id="a"></div><p id="t">AAA</p><p class="own">AAA</p>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 60, 60));
    var canvas: Canvas(60, 60) = .{};
    try canvas.up(gb, 0xFF00FF00);
    defer canvas.down(gb);
    const all = graphics.Rect{ .max_x = 60, .max_y = 60 };
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 5));

    // The div the target: drawn as :target says, the body as
    // :target-within does; the whole page to be drawn again.
    const a = hb.FindHTMLElement(document, "a").?;
    var damage: graphics.Rect = .{};
    try testing.expect(hb.SetNodeState(page, a, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 60, .max_y = 60 }, damage);
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 5, 5));
    try testing.expectEqual(@as(Pen, 0xFFFFFF00), canvas.at(gb, 50, 55));
    // Again: nothing changes. Not an element: nothing.
    try testing.expect(!hb.SetNodeState(page, a, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage));
    const t = hb.FindHTMLElement(document, "t").?;
    try testing.expect(!hb.SetNodeState(page, t.first.?, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage));
    // Another element the target: the div is no more.
    try testing.expect(hb.SetNodeState(page, t, html.HTMLSTATE_TARGET, html.HTMLSTATE_TARGET, &damage));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 5));
    try testing.expect(hb.SetNodeState(page, t, html.HTMLSTATE_TARGET, 0, &damage));
    try testing.expect(!hb.SetNodeState(page, t, html.HTMLSTATE_TARGET, 0, &damage));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), canvas.at(gb, 50, 55));

    // The second and third A of the first paragraph marked, the places
    // in either order: on the system's Highlight, in HighlightText, and
    // only those two letters - and the line they are on - to be drawn
    // again. The first A as it was.
    const em = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 16 * 64 }, .{} };
    const font = rig.dfb.OpenDiskFont(&.{ .name = "serif.font", .y_size = 16, .tags = &em }) orelse return error.NoFont;
    const line: i32 = font.image.height;
    // How far one A and three reach, as the font draws them; the page
    // keeps its widths to a 64th, so a pixel either way.
    gb.SetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(font) }, .{} });
    const one = gb.TextLength(canvas.rp, "A", 1);
    const three = gb.TextLength(canvas.rp, "AAA", 3);
    gb.CloseFont(font);
    const text = t.first.?;
    const from = html.Place{ .node = text, .offset = 1 };
    const to = html.Place{ .node = text, .offset = 3 };
    try testing.expect(hb.MarkPage(page, &to, &from, &damage));
    try testing.expectEqual(@as(i32, 10), damage.min_y);
    try testing.expectEqual(@as(i32, 10 + line), damage.max_y);
    try testing.expect(damage.min_x >= one - 1 and damage.min_x <= one + 1);
    try testing.expect(damage.max_x >= three - 1 and damage.max_x <= three + 1);
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    // The two letters on the ground, in its ink, nothing of them black;
    // the first as it was, on white.
    const first = 10;
    // The test's font draws a letter as a block: the ground shows
    // round it, a line's height of it at least.
    try testing.expect(canvas.count(gb, one + 1, first, three - 1, first + line, 0xFF3399FF) >= @as(u32, @intCast(line)));
    try testing.expect(canvas.count(gb, one + 1, first, three - 1, first + line, 0xFFFFFFFF) > 0);
    try testing.expectEqual(@as(u32, 0), canvas.count(gb, one + 1, first, three - 1, first + line, 0xFF000000));
    try testing.expect(canvas.count(gb, 0, first, one - 1, first + line, 0xFF000000) > 0);
    try testing.expectEqual(@as(u32, 0), canvas.count(gb, 0, first, one - 1, first + line, 0xFF3399FF));
    try testing.expectEqual(@as(Pen, 0xFFFFFFFF), canvas.at(gb, 1, first + line - 1));
    // What is copied is what is marked.
    var room: [8]u8 = undefined;
    try testing.expectEqual(@as(usize, 2), hb.PageText(page, &from, &to, &room, room.len));
    try testing.expectEqualStrings("AA", mem.span(@as([*:0]u8, @ptrCast(&room))));

    // The whole of the second paragraph, from its start: in the colours
    // its ::selection gives; the first one's mark gone with it.
    const own = hb.QueryHTML(document.node, ".own").?.first.?;
    const start = html.Place{ .node = own, .offset = 0 };
    const end = html.Place{ .node = own, .offset = 3 };
    try testing.expect(hb.MarkPage(page, &start, &end, &damage));
    try testing.expectEqual(@as(i32, 10), damage.min_y);
    try testing.expectEqual(@as(i32, 10 + 2 * line), damage.max_y);
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    const second = first + line;
    try testing.expect(canvas.count(gb, 1, second, three - 1, second + line, 0xFF00FF00) >= @as(u32, @intCast(line)));
    try testing.expect(canvas.count(gb, 1, second, three - 1, second + line, 0xFFFF00FF) > 0);
    try testing.expectEqual(@as(u32, 0), canvas.count(gb, 1, second, three - 1, second + line, 0xFF000000));
    try testing.expectEqual(@as(u32, 0), canvas.count(gb, 0, first, 60, second, 0xFF3399FF));
    // Laid out again: still marked.
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 60, 60));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expect(canvas.count(gb, 1, second, three - 1, second + line, 0xFF00FF00) >= @as(u32, @intCast(line)));

    // Nothing marked: what was to be drawn again, then nothing.
    try testing.expect(hb.MarkPage(page, null, null, &damage));
    try testing.expectEqual(@as(i32, 10 + line), damage.min_y);
    try testing.expect(!hb.MarkPage(page, null, &end, &damage));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(u32, 0), canvas.count(gb, 0, second, 60, second + line, 0xFF00FF00));
}

test "html: a box that scrolls and the viewport scrolled, drawn with their bars and found (1.2)" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #s { width: 50px; height: 50px; overflow: scroll }
        \\#s div { height: 30px } #a { background: #FF0000 } #b { background: #0000FF } #c { background: #00FF00 }
        \\#tall { height: 200px } #fix { position: fixed; left: 80px; top: 0; width: 10px; height: 10px; background: #FFFF00 }</style>
        \\<div id="s"><div id="a"></div><div id="b"></div><div id="c"></div></div><div id="tall"></div><div id="fix"></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var canvas: Canvas(100, 100) = .{};
    try canvas.up(gb, 0xFF000000);
    defer canvas.down(gb);
    const all = graphics.Rect{ .max_x = 100, .max_y = 100 };
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    // The scrollport 35 pixels by 35 between bars of 15: what it holds
    // at its top, the track and the thumb - 18 pixels, the least - at
    // the top of the bar, the corner in the track's colour.
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 5, 5));
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 32));
    try testing.expectEqual(@as(Pen, 0xFFC1C1C1), canvas.at(gb, 42, 5));
    try testing.expectEqual(@as(Pen, 0xFFF1F1F1), canvas.at(gb, 42, 30));
    try testing.expectEqual(@as(Pen, 0xFFF1F1F1), canvas.at(gb, 42, 42));
    const s = hb.FindHTMLElement(document, "s").?;
    var scroll: html.Scroll = undefined;
    try testing.expect(hb.NodeScroll(page, s, &scroll));
    try testing.expectEqual(html.Scroll{ .x = 0, .y = 0, .most_x = 0, .most_y = 55, .view_width = 35, .view_height = 35, .width = 35, .height = 90, .view_x = 0, .view_y = 0 }, scroll);
    var hit: html.Hit = undefined;
    try testing.expect(hb.HitPage(page, 5, 5, &hit));
    try testing.expectEqual(@as(?*const html.Node, hb.FindHTMLElement(document, "a")), hit.node);
    try testing.expectEqual(@as(?*const html.Node, s), hit.scroller);
    try testing.expectEqual(html.HTMLHP_CONTENT, hit.part);
    try testing.expect(hb.HitPage(page, 42, 5, &hit));
    try testing.expectEqual(html.HTMLHP_THUMB_V, hit.part);
    try testing.expect(hb.HitPage(page, 42, 30, &hit));
    try testing.expectEqual(html.HTMLHP_TRACK_V, hit.part);
    try testing.expect(hb.HitPage(page, 42, 42, &hit));
    try testing.expectEqual(html.HTMLHP_CORNER, hit.part);

    // Scrolled down 40 pixels: the box and its bars to be drawn again;
    // the blue at the top, the green below it, the thumb moved down.
    var damage: graphics.Rect = .{};
    try testing.expect(hb.ScrollNode(page, s, 0, 40, &damage));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 50, .max_y = 50 }, damage);
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 5));
    try testing.expectEqual(@as(Pen, 0xFF00FF00), canvas.at(gb, 5, 25));
    try testing.expectEqual(@as(Pen, 0xFFF1F1F1), canvas.at(gb, 42, 5));
    try testing.expectEqual(@as(Pen, 0xFFC1C1C1), canvas.at(gb, 42, 20));
    try testing.expect(hb.HitPage(page, 5, 5, &hit));
    try testing.expectEqual(@as(?*const html.Node, hb.FindHTMLElement(document, "b")), hit.node);
    // As far as it goes, and no further; not again where it is.
    try testing.expect(hb.ScrollNode(page, s, 0, 1000, &damage));
    try testing.expect(hb.NodeScroll(page, s, &scroll));
    try testing.expectEqual(@as(i32, 55), scroll.y);
    try testing.expect(!hb.ScrollNode(page, s, 0, 55, &damage));
    // Not a box that scrolls, not an element: nothing.
    const tall = hb.FindHTMLElement(document, "tall").?;
    try testing.expect(!hb.ScrollNode(page, tall, 0, 10, &damage));
    try testing.expect(!hb.NodeScroll(page, tall, &scroll));
    try testing.expect(!hb.NodeScroll(page, document.node, &scroll));
    // Laid out again, it stays where it is.
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    try testing.expect(hb.NodeScroll(page, s, &scroll));
    try testing.expectEqual(@as(i32, 55), scroll.y);

    // The viewport scrolled down 30 pixels: the whole of it to be drawn
    // again, the fixed box drawn and found where the viewport is.
    try testing.expect(hb.NodeScroll(page, null, &scroll));
    try testing.expectEqual(@as(i32, 150), scroll.most_y);
    try testing.expect(hb.ScrollNode(page, null, 0, 30, &damage));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 30, .max_x = 100, .max_y = 130 }, damage);
    const view = graphics.Rect{ .min_y = 30, .max_x = 100, .max_y = 130 };
    hb.DrawPage(page, canvas.rp, 0, -30, &view);
    try testing.expectEqual(@as(Pen, 0xFFFFFF00), canvas.at(gb, 85, 5));
    try testing.expect(hb.HitPage(page, 85, 35, &hit));
    try testing.expectEqual(@as(?*const html.Node, hb.FindHTMLElement(document, "fix")), hit.node);
    try testing.expect(hb.HitPage(page, 85, 5, &hit));
    try testing.expect(hit.node != @as(?*const html.Node, hb.FindHTMLElement(document, "fix")));
}

test "html: a colour that is not opaque laid over what is drawn beneath it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0; background: #0000FF } div { height: 10px }</style>
        \\<div style="background-color: rgba(255, 0, 0, 0.5)"></div><div style="border-top: 4px solid rgba(255, 255, 255, 0.25)"></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 40, 30));
    var canvas: Canvas(40, 30) = .{};
    try canvas.up(gb, 0xFF00FF00);
    defer canvas.down(gb);
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 40, .max_y = 30 });
    const near = struct {
        fn of(pen: Pen, red: i32, green: i32, blue: i32) bool {
            const r: i32 = @intCast(pen >> 16 & 0xFF);
            const g: i32 = @intCast(pen >> 8 & 0xFF);
            const b: i32 = @intCast(pen & 0xFF);
            return @abs(r - red) <= 1 and @abs(g - green) <= 1 and @abs(b - blue) <= 1;
        }
    }.of;
    // Half red over the blue canvas; a quarter white over it in the
    // border; the canvas itself as it is.
    try testing.expect(near(canvas.at(gb, 20, 5), 128, 0, 127));
    try testing.expect(near(canvas.at(gb, 20, 12), 64, 64, 255));
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 20, 25));
}

test "html: a page's style sheets fetched through the program's hook, read against its address and its base" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;

    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/dir/page.html") }, .{} };
    const hook = html.FetchHook{ .fetch = Fetched.fetch, .release = Fetched.release };
    const screen = html.Screen{ .ground = 0xFF202020 };
    const tags = [_]TagItem{
        .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&hook) },
        .{ .tag = html.HPA_Screen, .data = @intFromPtr(&screen) },
        .{ .tag = html.HPA_UserSheet, .data = @intFromPtr("#q { height: 3px }") },
        .{},
    };

    // The sheet the link names, at the address beside the page's.
    {
        const document = try rig.parse(
            \\<!DOCTYPE html><link rel=stylesheet href=s.css><style>body { margin: 0 }</style>
            \\<div id=q></div><p id=p style="height: 1px"></p>
        , &address);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        try testing.expectEqualStrings("http://example.com/dir/s.css", Fetched.asked[0..Fetched.asked_len]);
        try testing.expectEqual(@as(u32, 0), Fetched.out);
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 50));
        var box: graphics.Rect = .{};
        // The user's sheet: 3 pixels; the fetched one: 5 more.
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "p").?, &box));
        try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 8, .max_x = 100, .max_y = 9 }, box);
        // The ground dark, the page white: it names no colour scheme,
        // and its canvas is a light scheme's `Canvas`.
        var canvas: Canvas(100, 50) = .{};
        try canvas.up(rig.graphicsLib(), 0xFF00FF00);
        defer canvas.down(rig.graphicsLib());
        hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 100, .max_y = 50 });
        try testing.expectEqual(@as(Pen, 0xFFFFFFFF), canvas.at(rig.graphicsLib(), 50, 40));
        hb.DisposePage(page);
    }
    // A page that allows a dark scheme is drawn dark for a user who
    // prefers one: css.library's dark `Canvas`.
    {
        const document = try rig.parse(
            \\<!DOCTYPE html><style>:root { color-scheme: light dark }</style><p>
        , &address);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 50));
        var canvas: Canvas(100, 50) = .{};
        try canvas.up(rig.graphicsLib(), 0xFF00FF00);
        defer canvas.down(rig.graphicsLib());
        hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 100, .max_y = 50 });
        try testing.expectEqual(@as(Pen, 0xFF121212), canvas.at(rig.graphicsLib(), 50, 40));
        hb.DisposePage(page);
    }
    // The base the page names: read against the page's address first.
    {
        const document = try rig.parse(
            \\<!DOCTYPE html><base href="/other/"><link rel=stylesheet href=s.css>
        , &address);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        try testing.expectEqualStrings("http://example.com/other/s.css", Fetched.asked[0..Fetched.asked_len]);
        hb.DisposePage(page);
    }
    // Not a style sheet, or one the hook has not: not fetched, or nothing.
    {
        Fetched.asked_len = 0;
        const document = try rig.parse(
            \\<!DOCTYPE html><link rel="alternate stylesheet" href=s.css><link rel=stylesheet href=t.css><p>
        , &address);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        try testing.expectEqualStrings("http://example.com/dir/t.css", Fetched.asked[0..Fetched.asked_len]);
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 50));
        hb.DisposePage(page);
    }
    // A picture, with no datatypes.library to make it here: not fetched,
    // its alt text in its place.
    {
        Fetched.asked_len = 0;
        const document = try rig.parse(
            \\<!DOCTYPE html><style>body { margin: 0 }</style><p><img id=i src=a.png alt=xy>
        , &address);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 50));
        try testing.expectEqual(@as(usize, 0), Fetched.asked_len);
        var box: graphics.Rect = .{};
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "i").?, &box));
        try testing.expect(box.max_x > box.min_x);
        hb.DisposePage(page);
    }
    try testing.expectEqual(@as(u32, 0), Fetched.out);
}
