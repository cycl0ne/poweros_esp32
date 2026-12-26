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
        _ = try host.unicode.makeForTests();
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
        host.unicode.freeForTests();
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
    // The scrollport 35 pixels by 35 between bars of 15 (1.49, Chrome's
    // own): what it holds at its top; each bar shorter than two arrow
    // buttons of 18, each half of it, 17, the arrow 9 across and 5 down
    // from 6 pixels into it - the up one's point at the top -, in
    // #8B8B8B on #FCFCFC; the pixel of track between them the thumb's;
    // the corner in the track's colour.
    try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 5, 5));
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 32));
    try testing.expectEqual(@as(Pen, 0xFFFCFCFC), canvas.at(gb, 42, 5));
    try testing.expectEqual(@as(Pen, 0xFF8B8B8B), canvas.at(gb, 42, 6));
    try testing.expectEqual(@as(Pen, 0xFFFCFCFC), canvas.at(gb, 41, 6));
    try testing.expectEqual(@as(Pen, 0xFF8B8B8B), canvas.at(gb, 38, 10));
    try testing.expectEqual(@as(Pen, 0xFF8B8B8B), canvas.at(gb, 38, 24));
    try testing.expectEqual(@as(Pen, 0xFF8B8B8B), canvas.at(gb, 42, 28));
    try testing.expectEqual(@as(Pen, 0xFFFCFCFC), canvas.at(gb, 42, 30));
    try testing.expectEqual(@as(Pen, 0xFFFCFCFC), canvas.at(gb, 42, 42));
    const s = hb.FindHTMLElement(document, "s").?;
    var scroll: html.Scroll = undefined;
    try testing.expect(hb.NodeScroll(page, s, &scroll));
    try testing.expectEqual(html.Scroll{ .x = 0, .y = 0, .most_x = 0, .most_y = 55, .view_width = 35, .view_height = 35, .width = 35, .height = 90, .view_x = 0, .view_y = 0, .track_v = 1, .track_h = 1, .track_v_at = 17, .track_h_at = 17, .thumb_v_at = 17, .thumb_v = 1 }, scroll);
    var hit: html.Hit = undefined;
    try testing.expect(hb.HitPage(page, 5, 5, &hit));
    try testing.expectEqual(@as(?*const html.Node, hb.FindHTMLElement(document, "a")), hit.node);
    try testing.expectEqual(@as(?*const html.Node, s), hit.scroller);
    try testing.expectEqual(html.HTMLHP_CONTENT, hit.part);
    try testing.expect(hb.HitPage(page, 42, 5, &hit));
    try testing.expectEqual(html.HTMLHP_ARROW_UP, hit.part);
    try testing.expect(hb.HitPage(page, 36, 17, &hit));
    try testing.expectEqual(html.HTMLHP_THUMB_V, hit.part);
    try testing.expect(hb.HitPage(page, 42, 30, &hit));
    try testing.expectEqual(html.HTMLHP_ARROW_DOWN, hit.part);
    try testing.expect(hb.HitPage(page, 10, 42, &hit));
    try testing.expectEqual(html.HTMLHP_ARROW_LEFT, hit.part);
    try testing.expect(hb.HitPage(page, 17, 42, &hit));
    try testing.expectEqual(html.HTMLHP_TRACK_H, hit.part);
    try testing.expect(hb.HitPage(page, 42, 42, &hit));
    try testing.expectEqual(html.HTMLHP_CORNER, hit.part);

    // The down arrow pressed (SetBarState): the bar to be drawn again,
    // the arrow 7 across from its 7th row, #636363; let go, as it was;
    // the viewport's bars none of the page's.
    var damage: graphics.Rect = .{};
    try testing.expect(hb.SetBarState(page, s, html.HTMLHP_ARROW_DOWN, html.HTMLBS_PRESSED, &damage));
    try testing.expectEqual(graphics.Rect{ .min_x = 35, .min_y = 0, .max_x = 50, .max_y = 35 }, damage);
    try testing.expect(!hb.SetBarState(page, s, html.HTMLHP_ARROW_DOWN, html.HTMLBS_PRESSED, &damage));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF636363), canvas.at(gb, 42, 25));
    try testing.expectEqual(@as(Pen, 0xFFFCFCFC), canvas.at(gb, 38, 24));
    try testing.expect(hb.SetBarState(page, s, html.HTMLHP_CONTENT, html.HTMLBS_NONE, &damage));
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF8B8B8B), canvas.at(gb, 38, 24));
    try testing.expect(!hb.SetBarState(page, null, html.HTMLHP_THUMB_V, html.HTMLBS_PRESSED, &damage));

    // Scrolled down 40 pixels: the box and its bars to be drawn again;
    // the blue at the top, the green below it.
    try testing.expect(hb.ScrollNode(page, s, 0, 40, &damage));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 0, .max_x = 50, .max_y = 50 }, damage);
    hb.DrawPage(page, canvas.rp, 0, 0, &all);
    try testing.expectEqual(@as(Pen, 0xFF0000FF), canvas.at(gb, 5, 5));
    try testing.expectEqual(@as(Pen, 0xFF00FF00), canvas.at(gb, 5, 25));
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

/// What the hook of the test of a page's own fonts was asked for: the
/// font files of diskfont.library's tests, by their names.
const FontsFetched = struct {
    var woff2_asked: u32 = 0;
    var woff_asked: u32 = 0;
    var missed: u32 = 0;
    var out: u32 = 0;
    const woff2 = @embedFile("../../diskfont/tests/data/face.woff2");
    const woff = @embedFile("../../diskfont/tests/data/face.woff");

    fn fetch(hook: *const html.FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
        _ = hook;
        const text = mem.span(address);
        const bytes: []const u8 = if (mem.eql(u8, text, "http://example.com/dir/fonts/face.woff2")) b: {
            woff2_asked += 1;
            break :b woff2;
        } else if (mem.eql(u8, text, "http://example.com/dir/fonts/face.woff")) b: {
            woff_asked += 1;
            break :b woff;
        } else {
            missed += 1;
            return null;
        };
        out += 1;
        length.* = bytes.len;
        return bytes.ptr;
    }

    fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
        _ = hook;
        _ = bytes;
        _ = length;
        out -= 1;
    }
};

fn fontDatasHeld(rig: *Rig) usize {
    const real: *@import("../../diskfont/diskfont_base.zig").DiskfontBase = @ptrCast(@alignCast(rig.dfb));
    var n: usize = 0;
    var at = real.datas.first();
    while (at) |node| : (at = node.next()) n += 1;
    return n;
}

test "html: a page's own fonts (1.7): @font-face's faces fetched through the hook once each, matched, drawn by their ranges, sized and measured as their rules say, removed with the page" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // What diskfont.library unpacks WOFF and WOFF2 with.
    const compression_init = @import("../../compression/compression_init.zig");
    const packer = kexec.InitResident(kexec.SysBase, &compression_init.compression_library_tag, null) orelse return error.NoCompression;
    const compression_lib: *exec.Library = @ptrCast(@alignCast(packer));
    defer _ = Rig.sys().RemLibrary(compression_lib);

    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/dir/page.html") }, .{} };
    const hook = html.FetchHook{ .fetch = FontsFetched.fetch, .release = FontsFetched.release };
    const tags = [_]TagItem{ .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&hook) }, .{} };
    // The test's face: 'B' 1500 units, 'E' 900, of 1000; the disk's
    // serif 600 each. At 20 pixels: 30, 18 and 12.
    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\@font-face { font-family: Page Sans; src: url(fonts/face.woff2) format(woff2) }
        \\@font-face { font-family: Ranged; src: url(fonts/face.woff2); unicode-range: U+42 }
        \\@font-face { font-family: Missing; src: url(none.woff2), url(fonts/face.woff) format("woff") }
        \\@font-face { font-family: W; src: url(fonts/face.woff2); font-weight: 400 }
        \\@font-face { font-family: W; src: url(gone.woff2); font-weight: 700 }
        \\@font-face { font-family: Half; src: url(fonts/face.woff2); size-adjust: 50% }
        \\@font-face { font-family: Over; src: url(fonts/face.woff2); ascent-override: 150%; descent-override: 50%; line-gap-override: 0% }
        \\@font-face { font-family: Unused; src: url(fonts/unused.woff2) }
        \\body { margin: 0; font-size: 20px } span { display: inline-block } div { height: 30px }
        \\</style>
        \\<div><span id=page style="font-family: Page Sans">BE</span></div>
        \\<div><span id=ranged style="font-family: Ranged">BA</span></div>
        \\<div><span id=missing style="font-family: Missing, serif">B</span></div>
        \\<div><span id=normal style="font-family: W">BB</span></div>
        \\<div><span id=bold style="font-family: W; font-weight: 700">BB</span></div>
        \\<div><span id=half style="font-family: Half">BB</span></div>
        \\<div><span id=serif style="font-family: serif">BB</span></div>
        \\<p id=over style="font-family: Over; margin: 0">B</p>
    , &address);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
    // Nothing fetched before a text wants it.
    try testing.expectEqual(@as(u32, 0), FontsFetched.woff2_asked + FontsFetched.woff_asked + FontsFetched.missed);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 300));
    const widths = [_]struct { [*:0]const u8, i32 }{
        .{ "page", 30 + 18 },
        // 'B' in the face its range holds, 'A' in the serif after it.
        .{ "ranged", 30 + 12 },
        // The first source not had, the second taken.
        .{ "missing", 30 },
        // The face of the weight asked: the bold one is not had, and its
        // text is in the serif - not in the face of another weight -,
        // which has no bold: made bold as Chrome makes one, its outline
        // grown and no wider (1.63, diskfont.library's `DFA_Embolden`).
        .{ "normal", 30 + 30 },
        .{ "bold", 12 + 12 },
        // At half the em.
        .{ "half", 15 + 15 },
        .{ "serif", 12 + 12 },
    };
    var box: graphics.Rect = .{};
    for (widths) |w| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, w[0]).?, &box));
        testing.expectEqual(w[1], box.max_x - box.min_x) catch |err| {
            std.debug.print("{s}\n", .{mem.span(w[0])});
            return err;
        };
    }
    // The line as high as the face's overrides say: 30 pixels up, 10
    // down.
    try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "over").?, &box));
    try testing.expectEqual(@as(i32, 40), box.max_y - box.min_y);
    // Each file fetched once, whatever faces it is; given back at once;
    // the one no text wants not fetched.
    try testing.expectEqual(@as(u32, 1), FontsFetched.woff2_asked);
    try testing.expectEqual(@as(u32, 1), FontsFetched.woff_asked);
    try testing.expectEqual(@as(u32, 2), FontsFetched.missed);
    try testing.expectEqual(@as(u32, 0), FontsFetched.out);
    try testing.expectEqual(@as(usize, 2), fontDatasHeld(&rig));

    // Drawn: the 'A' of the ranged text the serif's square, 10 pixels by
    // 14, after the 30 of the 'B'.
    var canvas: Canvas(200, 300) = .{};
    try canvas.up(gb, 0xFFFFFFFF);
    defer canvas.down(gb);
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 200, .max_y = 300 });
    try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "ranged").?, &box));
    try testing.expectEqual(@as(u32, 10 * 14), canvas.count(gb, box.min_x + 30, box.min_y, box.min_x + 42, box.max_y, 0xFF000000));
    try testing.expect(canvas.count(gb, box.min_x, box.min_y, box.min_x + 30, box.max_y, 0xFF000000) > 20);

    // Laid out again: nothing fetched again.
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 150, 300));
    try testing.expectEqual(@as(u32, 1), FontsFetched.woff2_asked);
    hb.DisposePage(page);
    try testing.expectEqual(@as(usize, 0), fontDatasHeld(&rig));
}

test "html: a font's features (1.7): kerning switched off, small capitals made where the font has none, unless the page says not" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // What diskfont.library shapes a text with.
    const shaping_init = @import("../../truetypeshaping/truetypeshaping_init.zig");
    const shaper = kexec.InitResident(kexec.SysBase, &shaping_init.truetypeshaping_library_tag, null) orelse return error.NoShaping;
    const shaping_lib: *exec.Library = @ptrCast(@alignCast(shaper));
    defer _ = Rig.sys().RemLibrary(shaping_lib);

    // The serif's 'B' at 20 pixels and at 70% of them, as graphics
    // measures it: in 64ths, as the page is set (1.50).
    var canvas: Canvas(200, 200) = .{};
    try canvas.up(gb, 0xFFFFFFFF);
    defer canvas.down(gb);
    const small_em = [_]TagItem{ .{ .tag = diskfont.DFA_Em, .data = 14 * 64 }, .{} };
    const small = rig.dfb.OpenDiskFont(&.{ .name = "serif.font", .y_size = 14, .tags = &small_em }) orelse return error.NoFont;
    gb.SetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_Font, .data = @intFromPtr(small) }, .{ .tag = graphics.RPTAG_FractionalText, .data = 1 }, .{} });
    const small_b64: i32 = gb.TextLength64(canvas.rp, "B", 1);
    gb.SetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_FractionalText, .data = 0 }, .{} });
    gb.CloseFont(small);
    const small_b = @divFloor(small_b64 + 32, 64);
    const whole = struct {
        fn of(sixty_fourths: i32) i32 {
            return @divFloor(sixty_fourths + 32, 64);
        }
    }.of;

    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\body { margin: 0; font-size: 20px } span { display: inline-block } div { height: 30px }
        \\</style>
        \\<div><span id=kerned>AB</span></div>
        \\<div><span id=unkerned style="font-kerning: none">AB</span></div>
        \\<div><span id=caps style="font-variant-caps: small-caps">bB</span></div>
        \\<div><span id=all style="font-variant-caps: all-small-caps">bB</span></div>
        \\<div><span id=petite style="font-variant: petite-caps">bbB</span></div>
        \\<div><span id=plain style="font-variant-caps: small-caps; font-synthesis: none">BB</span></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 200));
    const widths = [_]struct { [*:0]const u8, i32 }{
        // 'A' then 'B' kerned 50 units closer: a pixel at 20.
        .{ "kerned", 12 + 12 - 1 },
        .{ "unkerned", 12 + 12 },
        // The small letter a capital at 14 pixels, its advance not
        // rounded.
        .{ "caps", whole(small_b64 + 12 * 64) },
        // Both.
        .{ "all", whole(small_b64 + small_b64) },
        // Petite ones made as small ones.
        .{ "petite", whole(small_b64 + small_b64 + 12 * 64) },
        // Capitals are capitals, made or not.
        .{ "plain", 12 + 12 },
    };
    var box: graphics.Rect = .{};
    for (widths) |w| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, w[0]).?, &box));
        testing.expectEqual(w[1], box.max_x - box.min_x) catch |err| {
            std.debug.print("{s}\n", .{mem.span(w[0])});
            return err;
        };
    }
    // Drawn: the made capital the serif's 'B' at 14 pixels, about half
    // the ink of the one at 20 after it.
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 200, .max_y = 200 });
    try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "caps").?, &box));
    const made = canvas.count(gb, box.min_x, box.min_y, box.min_x + small_b, box.max_y, 0xFF000000);
    const full = canvas.count(gb, box.min_x + small_b, box.min_y, box.max_x, box.max_y, 0xFF000000);
    try testing.expect(full >= 100);
    try testing.expect(made * 10 >= full * 4 and made * 10 <= full * 6);
    hb.DisposePage(page);
}

/// A font of glyphs in colour, made as truetype.library's tests make
/// theirs: 'A' glyph 1, a square 500 units wide and 700 tall, painted as
/// glyph 2, the same square, in colour 0 of the palette. Three palettes
/// in `CPAL`: orange first; black, marked for a dark ground; red, for a
/// light one.
const ColourFont = struct {
    const builder = @import("../../truetype/tests/builder.zig");
    var file: builder.File = .{};
    var asked: u32 = 0;

    fn make() void {
        var colr: builder.File = .{};
        colr.word(0);
        colr.word(1);
        colr.long(14);
        colr.long(20);
        colr.word(1);
        for ([_]u16{ 1, 0, 1 }) |value| colr.word(value);
        for ([_]u16{ 2, 0 }) |value| colr.word(value);
        var cpal: builder.File = .{};
        cpal.word(1);
        cpal.word(1); // entries
        cpal.word(3); // palettes
        cpal.word(3); // records
        const records_at: u32 = 12 + 3 * 2 + 12;
        cpal.long(records_at);
        for ([_]u16{ 0, 1, 2 }) |first| cpal.word(first);
        cpal.long(records_at + 3 * 4); // types
        cpal.long(0);
        cpal.long(0);
        // Blue, green, red and alpha.
        for ([_][4]u8{ .{ 0x00, 0x80, 0xFF, 0xFF }, .{ 0x00, 0x00, 0x00, 0xFF }, .{ 0x00, 0x00, 0xFF, 0xFF } }) |colour| cpal.text(&colour);
        for ([_]u32{ 0, 2, 1 }) |kind| cpal.long(kind);
        var cmap = builder.Cmap.init(1);
        cmap.begin(3, 1);
        cmap.segments(&.{ .{ .first = 'A', .last = 'A', .delta = 1 -% @as(u16, 'A') }, .{ .first = 0xFFFF, .last = 0xFFFF, .delta = 1 } });
        file = .{};
        _ = builder.font(&file, .{ .cmap = cmap.written(), .more = &.{ .{ .tag = "COLR", .bytes = colr.written() }, .{ .tag = "CPAL", .bytes = cpal.written() } } });
    }

    fn fetch(hook: *const html.FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
        _ = hook;
        if (!mem.eql(u8, mem.span(address), "http://example.com/colour.ttf")) return null;
        asked += 1;
        length.* = file.len;
        return &file.bytes;
    }

    fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
        _ = hook;
        _ = bytes;
        _ = length;
    }
};

test "html: a field's pattern (1.47) judged by regexp.library: the whole value matched with the v flag, :invalid and no form sent where it does not match, each address of an email field with multiple, nothing asked by a pattern that does not compile or of a textarea" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const regexp_init = @import("../../regexp/regexp_init.zig");
    const matcher = kexec.InitResident(kexec.SysBase, &regexp_init.regexp_library_tag, null) orelse return error.NoRegExp;
    const regexp_lib: *exec.Library = @ptrCast(@alignCast(matcher));
    defer _ = Rig.sys().RemLibrary(regexp_lib);

    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } input, textarea { display: block; height: 10px }
        \\div { height: 0 } :invalid + div { height: 10px }</style>
        \\<form><input id=digits pattern="[0-9]{3}" value="12a"><div id=a></div>
        \\<input id=whole pattern="[0-9]{3}" value="1234"><div id=b></div>
        \\<input id=fits pattern="[0-9]{3}" value="123"><div id=c></div>
        \\<input id=sets pattern="[[a-z]--[aeiou]]+" value="xyz"><div id=d></div>
        \\<input id=vowel pattern="[[a-z]--[aeiou]]+" value="xaz"><div id=e></div>
        \\<input id=broken pattern="(" value="x"><div id=f></div>
        \\<input id=empty pattern="[0-9]+" value=""><div id=g></div>
        \\<input id=mails type=email multiple pattern="[a-z]+@x[.]de" value="a@x.de, b@y.de"><div id=h></div>
        \\<input id=mail type=email multiple pattern="[a-z]+@x[.]de" value="a@x.de,b@x.de"><div id=i></div>
        \\<textarea id=area pattern="[0-9]+">abc</textarea><div id=j></div>
        \\<button id=go>Go</button></form>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 400));
    // Each div tall where the field before it is not valid.
    const cases = [_]struct { [*:0]const u8, i32 }{
        .{ "a", 10 }, // 12a: not three digits
        .{ "b", 10 }, // 1234: the whole value, not a part of it
        .{ "c", 0 },
        .{ "d", 0 }, // the v flag's difference of classes
        .{ "e", 10 },
        .{ "f", 0 }, // a pattern that does not compile asks nothing
        .{ "g", 0 }, // nor of an empty value
        .{ "h", 10 }, // the second address is not at x.de
        .{ "i", 0 },
        .{ "j", 0 }, // a textarea has no pattern
    };
    var box: graphics.Rect = .{};
    for (cases) |case| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, case[0]).?, &box));
        testing.expectEqual(case[1], box.max_y - box.min_y) catch |err| {
            std.debug.print("{s}\n", .{mem.span(case[0])});
            return err;
        };
    }
}

test "html: glyphs in colour (1.7) painted in the palette the page asks - the font's first, its light or dark one, a palette of a rule's with a colour replaced" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // What the glyphs are painted with.
    const vector_init = @import("../../vector/vector_init.zig");
    const painter = kexec.InitResident(kexec.SysBase, &vector_init.vector_library_tag, null) orelse return error.NoVector;
    const vector_lib: *exec.Library = @ptrCast(@alignCast(painter));
    defer _ = Rig.sys().RemLibrary(vector_lib);
    ColourFont.make();

    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/page.html") }, .{} };
    const hook = html.FetchHook{ .fetch = ColourFont.fetch, .release = ColourFont.release };
    const tags = [_]TagItem{ .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&hook) }, .{} };
    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\@font-face { font-family: Colour; src: url(colour.ttf) format(truetype) tech(color-COLRv0) }
        \\@font-palette-values --swap { font-family: Colour; base-palette: 2; override-colors: 0 rgb(0, 0, 255) }
        \\@font-palette-values --other { font-family: Other; base-palette: 2 }
        \\body { margin: 0; font: 20px Colour } span { display: inline-block } div { height: 30px }
        \\</style>
        \\<div><span id=first>A</span></div>
        \\<div><span id=light style="font-palette: light">A</span></div>
        \\<div><span id=dark style="font-palette: dark">A</span></div>
        \\<div><span id=swap style="font-palette: --swap">A</span></div>
        \\<div><span id=other style="font-palette: --other">A</span></div>
    , &address);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 160));
    var canvas: Canvas(100, 160) = .{};
    try canvas.up(gb, 0xFFFFFFFF);
    defer canvas.down(gb);
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 100, .max_y = 160 });
    try testing.expectEqual(@as(u32, 1), ColourFont.asked);
    const cases = [_]struct { [*:0]const u8, Pen }{
        .{ "first", 0xFFFF8000 },
        .{ "light", 0xFFFF0000 },
        .{ "dark", 0xFF000000 },
        .{ "swap", 0xFF0000FF },
        // A rule for another family: the font's first.
        .{ "other", 0xFFFF8000 },
    };
    var box: graphics.Rect = .{};
    for (cases) |c| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, c[0]).?, &box));
        // 'A' 600 units wide at 20 pixels; its square 10 by 14 in the
        // palette's colour.
        testing.expectEqual(@as(i32, 12), box.max_x - box.min_x) catch |err| {
            std.debug.print("{s}\n", .{mem.span(c[0])});
            return err;
        };
        testing.expectEqual(@as(u32, 10 * 14), canvas.count(gb, box.min_x, box.min_y, box.max_x, box.max_y, c[1])) catch |err| {
            std.debug.print("{s}\n", .{mem.span(c[0])});
            return err;
        };
    }
    hb.DisposePage(page);
}

test "html: glyphs in colour painted down a column (1.38): turned with the line where they are set sideways, standing where they are set upright, in the palette's colour" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const vector_init = @import("../../vector/vector_init.zig");
    const painter = kexec.InitResident(kexec.SysBase, &vector_init.vector_library_tag, null) orelse return error.NoVector;
    const vector_lib: *exec.Library = @ptrCast(@alignCast(painter));
    defer _ = Rig.sys().RemLibrary(vector_lib);
    ColourFont.make();
    ColourFont.asked = 0;

    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/page.html") }, .{} };
    const hook = html.FetchHook{ .fetch = ColourFont.fetch, .release = ColourFont.release };
    const tags = [_]TagItem{ .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&hook) }, .{} };
    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\@font-face { font-family: Colour; src: url(colour.ttf) format(truetype) tech(color-COLRv0) }
        \\html { writing-mode: vertical-rl } body { margin: 0; font: 20px Colour } span { display: inline-block } div { width: 30px }
        \\</style>
        \\<div><span id=turned>A</span></div>
        \\<div><span id=upright style="text-orientation: upright">A</span></div>
        \\<div><span id=lr style="writing-mode: vertical-lr">A</span></div>
    , &address);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 160, 100));
    var canvas: Canvas(160, 100) = .{};
    try canvas.up(gb, 0xFFFFFFFF);
    defer canvas.down(gb);
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 160, .max_y = 100 });
    try testing.expectEqual(@as(u32, 1), ColourFont.asked);
    var box: graphics.Rect = .{};
    for ([_][*:0]const u8{ "turned", "upright", "lr" }) |id| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, id).?, &box));
        // Its square 10 by 14 in the palette's first colour, orange -
        // 14 by 10 turned -, none of it in the pen.
        testing.expectEqual(@as(u32, 10 * 14), canvas.count(gb, box.min_x - 4, box.min_y - 4, box.max_x + 4, box.max_y + 4, 0xFFFF8000)) catch |err| {
            std.debug.print("{s}\n", .{mem.span(id)});
            return err;
        };
        try testing.expectEqual(@as(u32, 0), canvas.count(gb, box.min_x - 4, box.min_y - 4, box.max_x + 4, box.max_y + 4, 0xFF000000));
    }
    hb.DisposePage(page);
}

/// A variable font, made as truetype.library's tests make theirs: 'A'
/// glyph 1, 600 units wide, 50 wider at the most weight (900).
const VariableFont = struct {
    const builder = @import("../../truetype/tests/builder.zig");
    const variation = @import("../../truetype/tests/variation.zig");
    var file: builder.File = .{};
    var asked: u32 = 0;

    fn fetch(hook: *const html.FetchHook, address: [*:0]const u8, length: *usize) callconv(.c) ?[*]const u8 {
        _ = hook;
        if (!mem.eql(u8, mem.span(address), "http://example.com/variable.ttf")) return null;
        asked += 1;
        length.* = file.len;
        return &file.bytes;
    }

    fn release(hook: *const html.FetchHook, bytes: [*]const u8, length: usize) callconv(.c) void {
        _ = hook;
        _ = bytes;
        _ = length;
    }
};

test "html: a variable font's axes (1.7): its weight, then a rule's font-variation-settings, then the property's, the later winning" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    VariableFont.file = .{};
    VariableFont.variation.letteredFont(&VariableFont.file, 'A');

    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/page.html") }, .{} };
    const hook = html.FetchHook{ .fetch = VariableFont.fetch, .release = VariableFont.release };
    const tags = [_]TagItem{ .{ .tag = html.HPA_Fetch, .data = @intFromPtr(&hook) }, .{} };
    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\@font-face { font-family: Var; src: url(variable.ttf); font-weight: 100 900 }
        \\@font-face { font-family: Heavy; src: url(variable.ttf); font-weight: 100 900; font-variation-settings: 'wght' 900 }
        \\body { margin: 0; font: 100px Var } span { display: inline-block }
        \\</style>
        \\<div><span id=normal>AAAA</span></div>
        \\<div><span id=bold style="font-weight: 900">AAAA</span></div>
        \\<div><span id=property style="font-variation-settings: 'wght' 900">AAAA</span></div>
        \\<div><span id=over style="font-weight: 900; font-variation-settings: 'wght' 400">AAAA</span></div>
        \\<div><span id=rule style="font-family: Heavy">AAAA</span></div>
        \\<div><span id=both style="font-family: Heavy; font-variation-settings: 'wght' 400">AAAA</span></div>
    , &address);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 400, 800));
    try testing.expectEqual(@as(u32, 1), VariableFont.asked);
    // 'A' 60 pixels wide at 100, 65 at the most weight.
    const cases = [_]struct { [*:0]const u8, i32 }{
        .{ "normal", 4 * 60 },
        .{ "bold", 4 * 65 },
        .{ "property", 4 * 65 },
        // The property's axis after the weight's.
        .{ "over", 4 * 60 },
        .{ "rule", 4 * 65 },
        // The property's after the rule's.
        .{ "both", 4 * 60 },
    };
    var box: graphics.Rect = .{};
    for (cases) |c| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, c[0]).?, &box));
        testing.expectEqual(c[1], box.max_x - box.min_x) catch |err| {
            std.debug.print("{s}\n", .{mem.span(c[0])});
            return err;
        };
    }
    hb.DisposePage(page);
}

test {
    _ = @import("../page/_look.zig");
    _ = @import("../page/_runs.zig");
}

test "html: a bold and an italic made where the family has none (1.7): as Blink makes them, unless font-synthesis says not" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // The serif is one face, upright and of 400: 'B' 600 units of 1000,
    // 12 pixels at 20. A bold made is no wider - its outline grown as
    // Chrome grows it (1.63, diskfont.library's `DFA_Embolden`) -, nor
    // is an italic made.
    const document = try rig.parse(
        \\<!DOCTYPE html><style>
        \\body { margin: 0; font: 20px serif } span { display: inline-block } div { height: 30px }
        \\</style>
        \\<div><span id=plain>BB</span></div>
        \\<div><span id=semi style="font-weight: 600">BB</span></div>
        \\<div><span id=bold style="font-weight: 700">BB</span></div>
        \\<div><span id=italic style="font-style: italic">BB</span></div>
        \\<div><span id=both style="font-weight: bold; font-style: oblique">BB</span></div>
        \\<div><span id=none style="font-weight: bold; font-synthesis: none">BB</span></div>
        \\<div><span id=style style="font-weight: bold; font-synthesis: style">BB</span></div>
        \\<div><span id=upright style="font-style: italic; font-synthesis: weight">BB</span></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 300));
    const widths = [_]struct { [*:0]const u8, i32 }{
        .{ "plain", 12 + 12 },
        // Not more than 200 heavier than the face: as it is.
        .{ "semi", 12 + 12 },
        .{ "bold", 12 + 12 },
        .{ "italic", 12 + 12 },
        .{ "both", 12 + 12 },
        .{ "none", 12 + 12 },
        .{ "style", 12 + 12 },
        .{ "upright", 12 + 12 },
    };
    var box: graphics.Rect = .{};
    for (widths) |w| {
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, w[0]).?, &box));
        testing.expectEqual(w[1], box.max_x - box.min_x) catch |err| {
            std.debug.print("{s}\n", .{mem.span(w[0])});
            return err;
        };
    }

    // Drawn: the bold with more ink than the plain, the italic leaning
    // (its ink placed otherwise), the one font-synthesis forbids as the
    // plain; the RastPort's own style as it was.
    var canvas: Canvas(200, 300) = .{};
    try canvas.up(gb, 0xFFFFFFFF);
    defer canvas.down(gb);
    _ = gb.SetSoftStyle(canvas.rp, graphics.FSF_UNDERLINED, 0xFF);
    var before: u32 = 0;
    gb.GetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_TextStyle, .data = @intFromPtr(&before) }, .{} });
    hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 200, .max_y = 300 });
    var after: u32 = 0;
    gb.GetRPAttrs(canvas.rp, &[_]TagItem{ .{ .tag = graphics.RPTAG_TextStyle, .data = @intFromPtr(&after) }, .{} });
    try testing.expectEqual(before, after);
    const ink = struct {
        fn of(c: anytype, g: *GraphicsBase, p: *html.Page, d: *html.Document, b: *HTMLBase, id: [*:0]const u8) !u32 {
            var r: graphics.Rect = .{};
            try testing.expect(b.NodeBox(p, b.FindHTMLElement(d, id).?, &r));
            // Room for what a bold or a lean draws past the box.
            const all = (r.max_x + 4 - r.min_x) * (r.max_y - r.min_y);
            return @as(u32, @intCast(all)) - c.count(g, r.min_x, r.min_y, r.max_x + 4, r.max_y, 0xFFFFFFFF);
        }
    }.of;
    const plain = try ink(&canvas, gb, page, document, hb, "plain");
    try testing.expect(plain > 20);
    try testing.expect(try ink(&canvas, gb, page, document, hb, "bold") > plain);
    try testing.expectEqual(plain, try ink(&canvas, gb, page, document, hb, "none"));
    try testing.expectEqual(plain, try ink(&canvas, gb, page, document, hb, "upright"));
    // The italic leaning: the ink of its upper half starts further
    // right than the plain's.
    const left = struct {
        fn of(c: anytype, g: *GraphicsBase, p: *html.Page, d: *html.Document, b: *HTMLBase, id: [*:0]const u8) !i32 {
            var r: graphics.Rect = .{};
            try testing.expect(b.NodeBox(p, b.FindHTMLElement(d, id).?, &r));
            var x = r.min_x;
            while (x < r.max_x + 4) : (x += 1) {
                var y = r.min_y;
                while (y < r.min_y + @divTrunc(r.max_y - r.min_y, 2)) : (y += 1) {
                    if (c.at(g, x, y) != 0xFFFFFFFF) return x - r.min_x;
                }
            }
            return error.NoInk;
        }
    }.of;
    try testing.expect(try left(&canvas, gb, page, document, hb, "italic") > try left(&canvas, gb, page, document, hb, "plain"));
    try testing.expectEqual(try left(&canvas, gb, page, document, hb, "plain"), try left(&canvas, gb, page, document, hb, "upright"));
}

test "html: animations (1.12): AnimatePage asks for the next frame while one runs, none where the user wants less motion (HPA_ReducedMotion) and the page's rules stop it; a page not laid out none" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    // Without timer.device the time stands still at 0: the animation at
    // its start, running.
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes w { from { width: 100px } to { width: 200px } }
        \\#a { height: 10px; animation: w 1s linear infinite }
        \\@media (prefers-reduced-motion: reduce) { #a { animation: none; width: 50px } }
        \\</style><div id=a></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    var damage: graphics.Rect = .{};
    var box: graphics.Rect = .{};
    for ([_]bool{ false, true }) |reduce| {
        const tags = [_]TagItem{ .{ .tag = html.HPA_ReducedMotion, .data = @intFromBool(reduce) }, .{} };
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        defer hb.DisposePage(page);
        try testing.expectEqual(@as(u32, 0), hb.AnimatePage(page, &damage));
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 300, 100));
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "a").?, &box));
        try testing.expectEqual(@as(i32, if (reduce) 50 else 100), box.max_x - box.min_x);
        const next = hb.AnimatePage(page, &damage);
        try testing.expectEqual(@as(u32, if (reduce) 0 else 16_667), next);
        try testing.expect(hb.NodeBox(page, hb.FindHTMLElement(document, "a").?, &box));
        try testing.expectEqual(@as(i32, if (reduce) 50 else 100), box.max_x - box.min_x);
    }
}

/// Where two pictures of `count` pixels first differ, or null.
fn firstDifference(a: []const u32, b: []const u32) ?usize {
    for (a, b, 0..) |p, q, i| {
        if (p != q) return i;
    }
    return null;
}

test "html: a page drawn in parts (1.15): what scrolls with it in pieces, kept, and what is bound to the viewport over them make the page drawn whole, wherever it is scrolled" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } .s { height: 30px } #a { background: #FF0000 } #b { background: #0000FF }
        \\#c { background: #00FF00 } #r { position: relative; left: 5px; height: 20px; background: #800080 }
        \\#st { position: sticky; top: 20px; height: 10px; background: #00FFFF; z-index: 1 }
        \\#fix { position: fixed; left: 10px; top: 0; width: 60px; height: 15px; background: #FFFF00; z-index: 2 }</style>
        \\<div class=s id=a>ABCABC</div><div id=st>AB</div><div class=s id=b>CAB</div><div id=r>A</div>
        \\<div class=s id=c></div><div style="height: 200px">BBB</div><div id=fix>CC</div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(page, &width, &height);
    try testing.expectEqual(@as(u32, 320), height);
    var damage: graphics.Rect = .{};
    const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
    const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };

    // The page's part in pieces of 24 by 24, drawn with the viewport
    // scrolled somewhere, and kept.
    _ = hb.ScrollNode(page, null, 0, 50, &damage);
    var kept: Canvas(100, 320) = .{};
    try kept.up(gb, 0xFF000000);
    defer kept.down(gb);
    var piece: Canvas(24, 24) = .{};
    try piece.up(gb, 0xFF123456);
    defer piece.down(gb);
    var py: i32 = 0;
    while (py < 320) : (py += 24) {
        var px: i32 = 0;
        while (px < 100) : (px += 24) {
            piece.fill(gb, 0xFF123456);
            const area = graphics.Rect{ .min_x = px, .min_y = py, .max_x = px + 24, .max_y = py + 24 };
            try testing.expect(hb.DrawPageTagList(page, piece.rp, -px, -py, &area, &page_part));
            for (0..24) |row| {
                const y: usize = @as(usize, @intCast(py)) + row;
                if (y >= 320) break;
                for (0..24) |col| {
                    const x: usize = @as(usize, @intCast(px)) + col;
                    if (x >= 100) break;
                    kept.pixels[y * 100 + x] = piece.pixels[row * 24 + col];
                }
            }
        }
    }

    // Wherever the viewport is, the kept pieces and the viewport's part
    // over them are the page drawn whole: the header fixed at the top,
    // the strip stuck under it once it is reached.
    var view: Canvas(100, 100) = .{};
    try view.up(gb, 0xFF000000);
    defer view.down(gb);
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    for ([_]i32{ 0, 13, 37, 80, 220 }) |at| {
        _ = hb.ScrollNode(page, null, 0, at, &damage);
        const area = graphics.Rect{ .min_y = at, .max_x = 100, .max_y = at + 100 };
        hb.DrawPage(page, whole.rp, 0, -at, &area);
        const from: usize = @intCast(at);
        @memcpy(view.pixels[0..], kept.pixels[from * 100 ..][0 .. 100 * 100]);
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, -at, &area, &viewport_part));
        if (firstDifference(&whole.pixels, &view.pixels)) |i| {
            std.debug.print("scrolled {d}: pixel ({d}, {d}) is {x} drawn whole, {x} in parts\n", .{ at, i % 100, i / 100, whole.pixels[i], view.pixels[i] });
            return error.TestUnexpectedResult;
        }
        try testing.expectEqual(@as(Pen, 0xFFFFFF00), whole.at(gb, 65, 5));
    }
    // The strip stuck under the header: 20 pixels down, scrolled past.
    try testing.expectEqual(@as(Pen, 0xFF00FFFF), whole.at(gb, 90, 25));
    // With no tags, the whole page.
    whole.fill(gb, 0xFF000000);
    try testing.expect(hb.DrawPageTagList(page, whole.rp, 0, -220, &.{ .min_y = 220, .max_x = 100, .max_y = 320 }, null));
    try testing.expectEqual(@as(Pen, 0xFFFFFF00), whole.at(gb, 65, 5));

    // A box drawn after the sticky one and over it, as a box positioned
    // later with no z-index is: drawn over it in the viewport's part
    // (1.18), the page as whole.
    const after = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #st { position: sticky; top: 0; height: 10px; background: #00FFFF }
        \\#r { position: relative; height: 20px; background: #800080 }</style>
        \\<div id=st></div><div id=r></div><div style="height: 300px"></div>
    , null);
    defer hb.DisposeHTMLDocument(after);
    const after_page = hb.CreatePageTagList(after, null) orelse return error.NoPage;
    defer hb.DisposePage(after_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(after_page, 100, 100));
    try drawnInParts(&rig, after_page, 330, &.{ 0, 5, 15, 200, 230 });

    // The sticky box in a group of the page's that does something to it,
    // a transform: the page is not drawn in parts, and nothing is drawn
    // of it.
    const over = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #st { position: sticky; top: 0; height: 10px; background: #00FFFF }
        \\#r { position: relative; height: 20px; background: #800080 }</style>
        \\<div style="transform: translateX(1px)"><div id=st></div><div id=r></div><div style="height: 300px"></div></div>
    , null);
    defer hb.DisposeHTMLDocument(over);
    const over_page = hb.CreatePageTagList(over, null) orelse return error.NoPage;
    defer hb.DisposePage(over_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(over_page, 100, 100));
    whole.fill(gb, 0xFF000000);
    const top = graphics.Rect{ .max_x = 100, .max_y = 100 };
    try testing.expect(!hb.DrawPageTagList(over_page, whole.rp, 0, 0, &top, &page_part));
    try testing.expect(!hb.DrawPageTagList(over_page, whole.rp, 0, 0, &top, &viewport_part));
    try testing.expectEqual(@as(Pen, 0xFF000000), whole.at(gb, 50, 5));
    try testing.expect(hb.DrawPageTagList(over_page, whole.rp, 0, 0, &top, null));
    try testing.expectEqual(@as(Pen, 0xFF00FFFF), whole.at(gb, 50, 5));

    // Nothing bound: the page's part is the page, the viewport's nothing.
    const plain = try rig.parse(markup, null);
    defer hb.DisposeHTMLDocument(plain);
    const plain_page = hb.CreatePageTagList(plain, null) orelse return error.NoPage;
    defer hb.DisposePage(plain_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(plain_page, 100, 100));
    hb.DrawPage(plain_page, whole.rp, 0, 0, &top);
    view.fill(gb, 0xFF000000);
    try testing.expect(hb.DrawPageTagList(plain_page, view.rp, 0, 0, &top, &viewport_part));
    try testing.expectEqual(@as(Pen, 0xFF000000), view.at(gb, 50, 50));
    try testing.expect(hb.DrawPageTagList(plain_page, view.rp, 0, 0, &top, &page_part));
    try testing.expect(firstDifference(&whole.pixels, &view.pixels) == null);
}

/// Whether `page`, laid out 100 by 100 and `page_h` high, drawn in parts
/// - its page's part in bands of 100 by 64, kept, the viewport's part
/// over them - is drawn as whole at each of `places`.
fn drawnInParts(rig: *Rig, page: *html.Page, page_h: usize, places: []const i32) !void {
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
    const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, 17, &damage);
    var kept: Canvas(100, 600) = .{};
    try kept.up(gb, 0xFF000000);
    defer kept.down(gb);
    var band: Canvas(100, 64) = .{};
    try band.up(gb, 0xFF123456);
    defer band.down(gb);
    var py: usize = 0;
    while (py < page_h) : (py += 64) {
        band.fill(gb, 0xFF123456);
        const top: i32 = @intCast(py);
        const area = graphics.Rect{ .min_y = top, .max_x = 100, .max_y = top + 64 };
        try testing.expect(hb.DrawPageTagList(page, band.rp, 0, -top, &area, &page_part));
        const rows: usize = @min(64, page_h - py);
        @memcpy(kept.pixels[py * 100 ..][0 .. rows * 100], band.pixels[0 .. rows * 100]);
    }
    var view: Canvas(100, 100) = .{};
    try view.up(gb, 0xFF000000);
    defer view.down(gb);
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    for (places) |at| {
        _ = hb.ScrollNode(page, null, 0, at, &damage);
        const area = graphics.Rect{ .min_y = at, .max_x = 100, .max_y = at + 100 };
        hb.DrawPage(page, whole.rp, 0, -at, &area);
        const from: usize = @intCast(at);
        @memcpy(view.pixels[0..], kept.pixels[from * 100 ..][0 .. 100 * 100]);
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, -at, &area, &viewport_part));
        if (firstDifference(&whole.pixels, &view.pixels)) |i| {
            std.debug.print("scrolled {d}: pixel ({d}, {d}) is {x} drawn whole, {x} in parts\n", .{ at, i % 100, i / 100, whole.pixels[i], view.pixels[i] });
            return error.TestUnexpectedResult;
        }
    }
}

test "html: a page drawn in parts (1.15) where what is drawn after what is bound never reaches it: a sticky contents beside the text, drawn before it, as Wikipedia's is" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #side { position: absolute; left: 0; top: 0; width: 30px; height: 400px }
        \\#toc { position: sticky; top: 5px; height: 40px; background: #0000FF } #main { margin-left: 40px }
        \\.b { height: 50px; background: #FF0000 } .c { position: relative; left: 3px; height: 20px; background: #00FF00 }
        \\#fix { position: fixed; right: 0; bottom: 0; width: 20px; height: 10px; background: #FFFF00 }</style>
        \\<div id=side><div id=toc>A</div></div><div id=main><div class=b>ABC</div><div class=c>B</div><div class=b></div>
        \\<div class=c></div><div style="height: 300px">CC</div></div><div id=fix></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(page, &width, &height);
    try testing.expectEqual(@as(u32, 440), height);
    try drawnInParts(&rig, page, height, &.{ 0, 12, 45, 120, 300, 340 });
    // The contents stuck 5 pixels down, the box fixed at the corner.
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, 300, &damage);
    hb.DrawPage(page, whole.rp, 0, -300, &.{ .min_y = 300, .max_x = 100, .max_y = 400 });
    try testing.expectEqual(@as(Pen, 0xFF0000FF), whole.at(gb, 10, 20));
    try testing.expectEqual(@as(Pen, 0xFFFFFF00), whole.at(gb, 90, 95));

    // The text's relative box moved over the contents' column: drawn
    // after it, where it may be - drawn over it in the viewport's part
    // (1.18), the page as whole.
    const over = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #side { position: absolute; left: 0; top: 0; width: 30px; height: 400px }
        \\#toc { position: sticky; top: 5px; height: 40px; background: #0000FF } #main { margin-left: 40px }
        \\.c { position: relative; left: -30px; height: 20px; background: #00FF00 }</style>
        \\<div id=side><div id=toc></div></div><div id=main><div style="height: 200px"></div><div class=c></div><div style="height: 300px"></div></div>
    , null);
    defer hb.DisposeHTMLDocument(over);
    const over_page = hb.CreatePageTagList(over, null) orelse return error.NoPage;
    defer hb.DisposePage(over_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(over_page, 100, 100));
    hb.PageSize(over_page, &width, &height);
    try drawnInParts(&rig, over_page, @min(height, 600), &.{ 0, 150, 195, 205, 230 });
}

test "html: a page drawn in parts (1.15): a box fixed to the viewport moved by its own transform is where it is drawn, not where its box is - something drawn after it there is drawn over it with it (1.18); a turned and scaled group across the pieces' edges draws as the page drawn whole" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    // The header's box at 50 to 90 across, drawn at 20 to 60; the box
    // drawn after it at 0 to 40, 200 down, meets it scrolled there: drawn
    // over it in the viewport's part, as the page drawn whole. Were the
    // header taken where its box is, the box would be drawn under it.
    const moved = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #fix { position: fixed; left: 50px; top: 0; width: 40px; height: 15px; background: #FFFF00; transform: translateX(-30px) }
        \\#r { position: relative; margin-top: 200px; width: 40px; height: 20px; background: #800080 }</style>
        \\<div id=fix></div><div id=r></div><div style="height: 300px"></div>
    , null);
    defer hb.DisposeHTMLDocument(moved);
    const moved_page = hb.CreatePageTagList(moved, null) orelse return error.NoPage;
    defer hb.DisposePage(moved_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(moved_page, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(moved_page, &width, &height);
    try drawnInParts(&rig, moved_page, @min(height, 600), &.{ 0, 120, 190, 200, 210, 250 });

    // Nothing bound: a group turned and scaled, its gradient across the
    // edges of the 64-pixel pieces, drawn in them as whole.
    const turned = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } .t { margin: 30px 20px; width: 50px; height: 70px; transform: rotate(9deg) scale(1.7);
        \\background: linear-gradient(35deg, #FF0000, #00AA00 40%, #0000FF); border-radius: 6px; box-shadow: 0 0 7px #333; opacity: 0.8 }</style>
        \\<div class=t></div><div class=t style="filter: blur(2px)"></div><div class=t></div><div style="height: 100px"></div>
    , null);
    defer hb.DisposeHTMLDocument(turned);
    const turned_page = hb.CreatePageTagList(turned, null) orelse return error.NoPage;
    defer hb.DisposePage(turned_page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(turned_page, 100, 100));
    hb.PageSize(turned_page, &width, &height);
    try drawnInParts(&rig, turned_page, @min(height, 600), &.{ 0, 33, 100, 170 });
}

/// The page drawn whole at `at`, `node` given (or taken) `which`, only the
/// damage drawn again over it, against the page drawn whole afresh: the
/// same. The damage.
fn drawnWhereDamaged(rig: *Rig, page: *html.Page, node: *const html.Node, which: u32, set: u32, at: i32) !graphics.Rect {
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, at, &damage);
    const view = graphics.Rect{ .min_y = at, .max_x = 100, .max_y = at + 100 };
    var kept: Canvas(100, 100) = .{};
    try kept.up(gb, 0xFF000000);
    defer kept.down(gb);
    hb.DrawPage(page, kept.rp, 0, -at, &view);
    try testing.expect(hb.SetNodeState(page, node, which, set, &damage));
    const part = graphics.Rect{
        .min_x = @max(damage.min_x, view.min_x),
        .min_y = @max(damage.min_y, view.min_y),
        .max_x = @min(damage.max_x, view.max_x),
        .max_y = @min(damage.max_y, view.max_y),
    };
    if (part.max_x > part.min_x and part.max_y > part.min_y) hb.DrawPage(page, kept.rp, 0, -at, &part);
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    hb.DrawPage(page, whole.rp, 0, -at, &view);
    if (firstDifference(&whole.pixels, &kept.pixels)) |i| {
        std.debug.print("damage {d},{d} to {d},{d}: pixel ({d}, {d}) is {x} drawn whole, {x} drawn again where damaged\n", .{ damage.min_x, damage.min_y, damage.max_x, damage.max_y, i % 100, i / 100 + @as(usize, @intCast(at)), whole.pixels[i], kept.pixels[i] });
        return error.TestUnexpectedResult;
    }
    return damage;
}

test "html: a state that changes only what is drawn damages only where that changed (1.16): a colour, a shadow, an underline, an opacity, a turn, in a box fixed to the viewport - each drawn again where damaged is the page drawn whole; on a page that blends, what changed grown by where what blends lands, where what changed meets it (1.20; the whole page before)" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 20px } #c:hover { color: #FF0000; background: #FFFF00 }
        \\#s:hover { box-shadow: 0 0 6px 3px #000000 } #u:hover { text-decoration: underline }
        \\#o { opacity: 0.9; background: #0000FF } #o:hover { opacity: 0.4 }
        \\#t { transform: rotate(0deg); background: #00AA00; width: 40px; margin-left: 30px } #t:hover { transform: rotate(25deg) }
        \\#fix { position: fixed; right: 0; top: 0; width: 30px; height: 15px; background: #CCCCCC } #fix:hover { background: #FF00FF }</style>
        \\<div id=c>ABC</div><div id=s>CAB</div><div style="overflow: auto; height: 12px"><div style="height: 30px">B</div></div>
        \\<div id=u>BCA</div><div id=o>ABC</div><div id=t>CA</div><div style="height: 200px"></div><div id=fix>A</div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(page, &width, &height);
    const names = [_][:0]const u8{ "c", "s", "u", "o", "t", "fix" };
    for (names) |name| {
        const node = hb.FindHTMLElement(document, name.ptr) orelse return error.NoElement;
        for ([_]i32{ 0, 17 }) |at| {
            const on = try drawnWhereDamaged(&rig, page, node, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, at);
            const off = try drawnWhereDamaged(&rig, page, node, html.HTMLSTATE_HOVER, 0, at);
            // Each less than the page: a box's rows, its shadow, its turn.
            for ([_]graphics.Rect{ on, off }) |d| {
                testing.expect(d.max_y > d.min_y and d.max_y - d.min_y < @divTrunc(@as(i32, @intCast(height)), 2)) catch |e| {
                    std.debug.print("#{s} scrolled {d}: damage {d},{d} to {d},{d} of a page {d} by {d}\n", .{ name, at, d.min_x, d.min_y, d.max_x, d.max_y, width, height });
                    return e;
                };
            }
        }
    }
    // The pointer from one to the next, as over a page's links: two
    // places changed, a box that scrolls or one fixed between them.
    for (names) |name| {
        const node = hb.FindHTMLElement(document, name.ptr) orelse return error.NoElement;
        const d = try drawnWhereDamaged(&rig, page, node, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, 17);
        testing.expect(d.max_y > d.min_y and d.max_y - d.min_y < @divTrunc(@as(i32, @intCast(height)), 2)) catch |e| {
            std.debug.print("to #{s}: damage {d},{d} to {d},{d} of a page {d} by {d}\n", .{ name, d.min_x, d.min_y, d.max_x, d.max_y, width, height });
            return e;
        };
    }

    // What blends reads what is under it: what changed under it grows
    // the damage by where it lands (#k, under #m's top half); it itself
    // damages where it lands (#m); what changed away from it, only that
    // (#f). Each drawn again so as it is drawn whole.
    const blending = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 20px } #m { mix-blend-mode: multiply; background: #FF8800; margin-top: -10px; width: 50px }
        \\#m:hover { background: #88FF00 } #k:hover { color: #FF0000 } #f { margin-top: 30px } #f:hover { color: #FF0000 }</style>
        \\<div id=k>ABC</div><div id=m>BB</div><div id=f>F</div><div style="height: 200px"></div>
    , null);
    defer hb.DisposeHTMLDocument(blending);
    const blended = hb.CreatePageTagList(blending, null) orelse return error.NoPage;
    defer hb.DisposePage(blended);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(blended, 100, 100));
    const k = hb.FindHTMLElement(blending, "k") orelse return error.NoElement;
    const under = try drawnWhereDamaged(&rig, blended, k, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, 0);
    try testing.expect(under.min_y <= 0 and under.max_y >= 30 and under.max_y < 50);
    _ = try drawnWhereDamaged(&rig, blended, k, html.HTMLSTATE_HOVER, 0, 0);
    const m = hb.FindHTMLElement(blending, "m") orelse return error.NoElement;
    const own = try drawnWhereDamaged(&rig, blended, m, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, 0);
    try testing.expect(own.max_y <= 50);
    _ = try drawnWhereDamaged(&rig, blended, m, html.HTMLSTATE_HOVER, 0, 0);
    const f = hb.FindHTMLElement(blending, "f") orelse return error.NoElement;
    const away = try drawnWhereDamaged(&rig, blended, f, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, 0);
    testing.expect(away.min_y >= 40 and away.max_y <= 100) catch |e| {
        std.debug.print("#f: damage {d},{d} to {d},{d}\n", .{ away.min_x, away.min_y, away.max_x, away.max_y });
        return e;
    };
    _ = try drawnWhereDamaged(&rig, blended, f, html.HTMLSTATE_HOVER, 0, 0);
}

test "html: a layout stopped (1.17): AbortLayout stops every layout of the page at once while it is set, LayoutPage saying so and the page with nothing to ask of; let be again, the page is laid out as before" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } div { height: 10px }</style>
        \\<div id=a></div><div id=b></div><div id=c></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    const c = hb.FindHTMLElement(document, "c").?;
    var box: graphics.Rect = .{};

    // Laid out, then stopped: nothing laid out, nothing to ask of, and
    // so for each layout asked for while it is set.
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    try testing.expect(hb.NodeBox(page, c, &box));
    hb.AbortLayout(page, true);
    try testing.expectEqual(html.HTMLERR_ABORTED, hb.LayoutPage(page, 100, 50));
    try testing.expect(!hb.NodeBox(page, c, &box));
    try testing.expectEqual(html.HTMLERR_ABORTED, hb.LayoutPage(page, 100, 50));

    // Let be again: laid out as before.
    hb.AbortLayout(page, false);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 50));
    try testing.expect(hb.NodeBox(page, c, &box));
    try testing.expectEqual(graphics.Rect{ .min_x = 0, .min_y = 20, .max_x = 100, .max_y = 30 }, box);
}

test "html: a page drawn in parts (1.18): two sticky columns and a box drawn after them between them - apart; a page's own header drawn over a box fixed to the viewport, with a see-through box and a turned icon, and another fixed box over that header - drawn with what is bound, in the list's order; with a backdrop filter, drawn whole" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    // Each sticky column apart: the box between them, drawn after them,
    // meets neither.
    const columns = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0; display: flex } .side { width: 20px } .side div { position: sticky; top: 0; height: 30px; z-index: 1 }
        \\#l div { background: #0000FF } #r div { background: #00AA00 } main { width: 60px } .b { height: 60px; background: #FFDDDD }
        \\#foot { position: relative; z-index: 2; height: 20px; background: #800080 }</style>
        \\<div class=side id=l><div>A</div></div><main><div class=b>AB</div><div class=b></div><div class=b>C</div><div id=foot>B</div>
        \\<div style="height: 200px"></div></main><div class=side id=r><div>C</div></div>
    , null);
    defer hb.DisposeHTMLDocument(columns);
    const by_columns = hb.CreatePageTagList(columns, null) orelse return error.NoPage;
    defer hb.DisposePage(by_columns);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(by_columns, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(by_columns, &width, &height);
    try drawnInParts(&rig, by_columns, @min(height, 600), &.{ 0, 31, 100, 190, @intCast(height - 100) });

    // A header of the page's own over the box fixed to the viewport: with
    // it in the viewport's part; and what is drawn after it, where
    // neither may be, in the page's.
    const header = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #fix { position: fixed; left: 0; top: 5px; width: 20px; height: 40px; background: #FFFF00; z-index: 1 }
        \\#hdr { position: relative; z-index: 2; height: 30px; background: #0000FF; color: #FFFFFF }
        \\#glass { position: absolute; left: 30px; top: 5px; width: 30px; height: 15px; background: rgba(255,255,255,0.3) }
        \\#icon { position: absolute; left: 70px; top: 8px; width: 10px; height: 10px; background: #FF0000; transform: rotate(30deg) }
        \\#over { position: fixed; left: 10px; top: 20px; width: 30px; height: 10px; background: #00FFFF; z-index: 3 }
        \\#late { position: relative; z-index: 4; margin: 200px 0 0 40px; width: 50px; height: 20px; background: #808000 }</style>
        \\<div id=fix></div><div id=hdr>AB<div id=glass></div><div id=icon></div></div><div id=over></div><div id=late>C</div>
        \\<div style="height: 300px"></div>
    , null);
    defer hb.DisposeHTMLDocument(header);
    const by_header = hb.CreatePageTagList(header, null) orelse return error.NoPage;
    defer hb.DisposePage(by_header);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(by_header, 100, 100));
    hb.PageSize(by_header, &width, &height);
    try drawnInParts(&rig, by_header, @min(height, 600), &.{ 0, 12, 33, 150, 210, @intCast(height - 100) });

    // The see-through box filtering what is under it: in the viewport's
    // part it would read a layer of its own, not the pieces under it -
    // the page is drawn whole.
    const glass = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #fix { position: fixed; left: 0; top: 5px; width: 20px; height: 40px; background: #FFFF00; z-index: 1 }
        \\#hdr { position: relative; z-index: 2; height: 30px; background: #0000FF }
        \\#glass { position: absolute; left: 10px; top: 5px; width: 30px; height: 15px; backdrop-filter: blur(2px); background: rgba(255,255,255,0.3) }</style>
        \\<div id=fix></div><div id=hdr><div id=glass></div></div><div style="height: 300px"></div>
    , null);
    defer hb.DisposeHTMLDocument(glass);
    const by_glass = hb.CreatePageTagList(glass, null) orelse return error.NoPage;
    defer hb.DisposePage(by_glass);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(by_glass, 100, 100));
    const gb = rig.graphicsLib();
    var view: Canvas(100, 100) = .{};
    try view.up(gb, 0xFF000000);
    defer view.down(gb);
    const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
    try testing.expect(!hb.DrawPageTagList(by_glass, view.rp, 0, 0, &.{ .max_x = 100, .max_y = 100 }, &page_part));
}

test "html: a page painted again compares only what the boxes given new styles draw (1.19): a box turned that had no turn, with what it holds; a shadow on a box fixed to the viewport; a table's row; only the pointer, nothing - each drawn again where damaged is the page drawn whole; the caret gone with the focus, the body's background on the canvas, compared whole" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #bar { width: 90px; height: 6px; margin: 30px 5px; transform: rotate(0deg) } #bar:hover { transform: rotate(45deg) }
        \\#fx { position: fixed; left: 50px; top: 40px; width: 30px; height: 10px; background: #888888 } #fx:hover { box-shadow: 0 0 4px 2px #000000 }
        \\#row:hover { background: #FF0000 } table { border-spacing: 0 }
        \\#cur:hover { cursor: pointer } #f:focus { background: #EEEEEE }</style>
        \\<div id=bar><div style="height: 6px; background: #AA00AA"></div></div>
        \\<table><tr id=row><td>AB</td><td>C</td></tr></table>
        \\<div id=cur>BA</div><input id=f value=AB style="width: 40px"><div style="height: 200px"></div><div id=fx>A</div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var width: u32 = 0;
    var height: u32 = 0;
    hb.PageSize(page, &width, &height);
    for ([_][:0]const u8{ "bar", "fx", "row" }) |name| {
        const node = hb.FindHTMLElement(document, name.ptr) orelse return error.NoElement;
        for ([_]i32{ 0, 13 }) |at| {
            const on = try drawnWhereDamaged(&rig, page, node, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, at);
            const off = try drawnWhereDamaged(&rig, page, node, html.HTMLSTATE_HOVER, 0, at);
            for ([_]graphics.Rect{ on, off }) |d| {
                testing.expect(d.max_y > d.min_y and d.max_y - d.min_y < @divTrunc(@as(i32, @intCast(height)), 2)) catch |e| {
                    std.debug.print("#{s} scrolled {d}: damage {d},{d} to {d},{d} of a page {d} by {d}\n", .{ name, at, d.min_x, d.min_y, d.max_x, d.max_y, width, height });
                    return e;
                };
            }
        }
    }
    // Only the pointer: a style given, nothing drawn otherwise.
    const cur = hb.FindHTMLElement(document, "cur") orelse return error.NoElement;
    const pointed = try drawnWhereDamaged(&rig, page, cur, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, 0);
    try testing.expect(pointed.max_y <= pointed.min_y);
    _ = try drawnWhereDamaged(&rig, page, cur, html.HTMLSTATE_HOVER, 0, 0);

    // The field pressed: the focus and the caret in it, laid out again.
    // The focus taken away by a state: the caret goes, which no style
    // says - the lists compared whole.
    const field = hb.FindHTMLElement(document, "f") orelse return error.NoElement;
    var box: graphics.Rect = .{};
    try testing.expect(hb.NodeBox(page, field, &box));
    var damage: graphics.Rect = .{};
    _ = hb.ScrollNode(page, null, 0, 0, &damage);
    _ = hb.ActivateNode(page, field, @divTrunc(box.min_x + box.max_x, 2), @divTrunc(box.min_y + box.max_y, 2), &damage);
    _ = try drawnWhereDamaged(&rig, page, field, html.HTMLSTATE_FOCUS, 0, 0);
    _ = try drawnWhereDamaged(&rig, page, field, html.HTMLSTATE_FOCUS, html.HTMLSTATE_FOCUS, 0);

    // The body's background on the canvas, as the pointer comes into
    // the page: what the canvas draws, the root's, compared whole.
    const canvas = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0; background: #FFFFFF } body:hover { background: #00FF00 } div { height: 20px }</style>
        \\<div id=a>AB</div><div style="height: 200px"></div>
    , null);
    defer hb.DisposeHTMLDocument(canvas);
    const on_canvas = hb.CreatePageTagList(canvas, null) orelse return error.NoPage;
    defer hb.DisposePage(on_canvas);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(on_canvas, 100, 100));
    const a = hb.FindHTMLElement(canvas, "a") orelse return error.NoElement;
    for ([_]i32{ 0, 13 }) |at| {
        const on = try drawnWhereDamaged(&rig, on_canvas, a, html.HTMLSTATE_HOVER, html.HTMLSTATE_HOVER, at);
        try testing.expect(on.min_y <= at and on.max_y >= at + 100);
        _ = try drawnWhereDamaged(&rig, on_canvas, a, html.HTMLSTATE_HOVER, 0, at);
    }
}

test "html: the boxes that move drawn apart (1.20): what scrolls with the page, the boxes whose animations turn them (HDPL_MOVING) over it and what is bound over that make the page drawn whole; MovedPart false where nothing moved" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // Without timer.device the time stands still at 0: each box at its
    // animation's start, running.
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#s { width: 30px; height: 30px; margin: 20px; background: #0000FF; animation: spin 1s linear infinite }
        \\#over { position: relative; height: 10px; margin-top: -35px; background: #FF0000 } .s { height: 30px; background: #00FF00 }
        \\#fix { position: fixed; left: 10px; top: 0; width: 60px; height: 15px; background: #FFFF00; z-index: 2 }</style>
        \\<div id=s>AB</div><div id=over>C</div><div class=s>ABC</div><div style="height: 200px">BBB</div><div id=fix>CC</div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var damage: graphics.Rect = .{};
    var part: graphics.Rect = .{};
    try testing.expect(hb.AnimatePage(page, &damage) > 0);
    try testing.expect(!hb.MovedPart(page, &part));
    const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
    const moving_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
    const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
    var view: Canvas(100, 100) = .{};
    try view.up(gb, 0xFF000000);
    defer view.down(gb);
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    var alone: Canvas(100, 100) = .{};
    try alone.up(gb, 0xFF000000);
    defer alone.down(gb);
    for ([_]i32{ 0, 7, 30, 150 }) |at| {
        _ = hb.ScrollNode(page, null, 0, at, &damage);
        const area = graphics.Rect{ .min_y = at, .max_x = 100, .max_y = at + 100 };
        whole.fill(gb, 0xFF000000);
        hb.DrawPage(page, whole.rp, 0, -at, &area);
        view.fill(gb, 0xFF000000);
        alone.fill(gb, 0xFF000000);
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, -at, &area, &page_part));
        try testing.expect(hb.DrawPageTagList(page, alone.rp, 0, -at, &area, &page_part));
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, -at, &area, &moving_part));
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, -at, &area, &viewport_part));
        if (firstDifference(&whole.pixels, &view.pixels)) |i| {
            std.debug.print("scrolled {d}: pixel ({d}, {d}) is {x} drawn whole, {x} in parts\n", .{ at, i % 100, i / 100, whole.pixels[i], view.pixels[i] });
            return error.TestUnexpectedResult;
        }
        // The page's part alone has no blue: the box that turns is not
        // in it, nor the red strip drawn over it.
        if (at == 0) {
            try testing.expectEqual(@as(Pen, 0xFF0000FF), whole.at(gb, 46, 28));
            for (alone.pixels) |p| try testing.expect(p != 0xFF0000FF and p != 0xFFFF0000);
        }
    }
}

test "html: the boxes that move drawn apart in a box that scrolls: wherever it is scrolled, the page's part, the box that turns in it (HDPL_MOVING) over that and what is bound over that make the page drawn whole - what is drawn after it in the box over it where it is there, and after the box where the box is -; its pixels kept where the page reaches round it no further than it did" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // What draws the groups - the box turned, its layer kept.
    const vector_init = @import("../../vector/vector_init.zig");
    const painter = kexec.InitResident(kexec.SysBase, &vector_init.vector_library_tag, null) orelse return error.NoVector;
    const vector_lib: *exec.Library = @ptrCast(@alignCast(painter));
    defer _ = Rig.sys().RemLibrary(vector_lib);
    // The box that turns far down the box that scrolls: at its start more
    // than the page's height below the page's top, where what the page
    // draws round it is cut (`reachOf`); a red strip over its corner, a
    // badge after the box over its bottom, a bar fixed to the viewport.
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } @keyframes spin { from { transform: rotate(10deg) } to { transform: rotate(370deg) } }
        \\#box { margin: 10px 0 0 10px; width: 70px; height: 60px; overflow: auto; background: #FFFFFF }
        \\#s { width: 30px; height: 30px; margin: 185px 0 0 15px; background: #0000FF; animation: spin 1s linear infinite }
        \\#near { position: relative; height: 10px; margin-top: -20px; background: #FF0000 } .s { height: 200px; background: #00FF00 }
        \\#badge { position: relative; top: -25px; left: 50px; width: 40px; height: 10px; background: #FF00FF }
        \\#fix { position: fixed; left: 0; top: 0; width: 100px; height: 8px; background: #FFFF00; z-index: 2 }</style>
        \\<div id=box><div id=s>AB</div><div id=near>C</div><div class=s>ABC</div></div><div id=badge>D</div><div id=fix>CC</div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 100, 100));
    var damage: graphics.Rect = .{};
    try testing.expect(hb.AnimatePage(page, &damage) > 0);
    const box = hb.FindHTMLElement(document, "box").?;
    const page_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_PAGE }, .{} };
    const moving_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_MOVING }, .{} };
    const viewport_part = [_]TagItem{ .{ .tag = html.HDPA_Layer, .data = html.HDPL_VIEWPORT }, .{} };
    var view: Canvas(100, 100) = .{};
    try view.up(gb, 0xFF000000);
    defer view.down(gb);
    var whole: Canvas(100, 100) = .{};
    try whole.up(gb, 0xFF000000);
    defer whole.down(gb);
    var alone: Canvas(100, 100) = .{};
    try alone.up(gb, 0xFF000000);
    defer alone.down(gb);
    const area = graphics.Rect{ .max_x = 100, .max_y = 100 };
    for ([_]i32{ 0, 7, 170, 180, 200, 1000, 160 }) |at| {
        _ = hb.ScrollNode(page, box, 0, at, &damage);
        whole.fill(gb, 0xFF000000);
        hb.DrawPage(page, whole.rp, 0, 0, &area);
        view.fill(gb, 0xFF000000);
        alone.fill(gb, 0xFF000000);
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, 0, &area, &page_part));
        try testing.expect(hb.DrawPageTagList(page, alone.rp, 0, 0, &area, &page_part));
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, 0, &area, &moving_part));
        try testing.expect(hb.DrawPageTagList(page, view.rp, 0, 0, &area, &viewport_part));
        if (firstDifference(&whole.pixels, &view.pixels)) |i| {
            std.debug.print("the box scrolled {d}: pixel ({d}, {d}) is {x} drawn whole, {x} in parts\n", .{ at, i % 100, i / 100, whole.pixels[i], view.pixels[i] });
            return error.TestUnexpectedResult;
        }
        // Scrolled to it, the box that turns shows - drawn apart: the
        // page's part has no blue, nor the red strip over it, nor the
        // badge over the box.
        if (at == 170) {
            var blue: usize = 0;
            for (whole.pixels) |p| blue += @intFromBool(p == 0xFF0000FF);
            try testing.expect(blue > 400);
            for (alone.pixels) |p| try testing.expect(p != 0xFF0000FF and p != 0xFFFF0000 and p != 0xFFFF00FF);
        }
    }
}

test "html: 3D transforms (1.21): a box turned about y under its parent's perspective drawn where its plane is seen - its near edge taller than the box, its far edge shorter -; a card turned to its back with backface-visibility: hidden shows its back; planes in a 3D rendering context drawn as the eye sees them, not in the page's order - the nearer over the farther, two that cross each over the other where it is nearer" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    // What draws the planes.
    const vector_init = @import("../../vector/vector_init.zig");
    const painter = kexec.InitResident(kexec.SysBase, &vector_init.vector_library_tag, null) orelse return error.NoVector;
    const vector_lib: *exec.Library = @ptrCast(@alignCast(painter));
    defer _ = Rig.sys().RemLibrary(vector_lib);
    const pages = [_][]const u8{
        \\<!DOCTYPE html><style>body { margin: 30px } .scene { width: 100px; height: 100px; perspective: 200px }
        \\.box { width: 100px; height: 100px; background: #FF0000; transform: rotateY(40deg) }</style>
        \\<div class=scene><div class=box></div></div>
        ,
        \\<!DOCTYPE html><style>body { margin: 30px } .scene { width: 100px; height: 100px; perspective: 400px }
        \\.card { width: 100px; height: 100px; position: relative; transform-style: preserve-3d; transform: rotateY(160deg) }
        \\.face { position: absolute; inset: 0; backface-visibility: hidden } .front { background: #FF0000 } .back { background: #0000FF; transform: rotateY(180deg) }</style>
        \\<div class=scene><div class=card><div class="face front"></div><div class="face back"></div></div></div>
        ,
        \\<!DOCTYPE html><style>body { margin: 30px } .scene { width: 100px; height: 100px; perspective: 400px }
        \\.space { width: 100px; height: 100px; position: relative; transform-style: preserve-3d } .space div { position: absolute; inset: 0 }
        \\.near { background: #FF0000; transform: translateZ(30px) } .far { background: #0000FF; transform: translateZ(-30px) }</style>
        \\<div class=scene><div class=space><div class=near></div><div class=far></div></div></div>
        ,
        \\<!DOCTYPE html><style>body { margin: 30px } .scene { width: 100px; height: 100px; perspective: 400px }
        \\.space { width: 100px; height: 100px; position: relative; transform-style: preserve-3d } .space div { position: absolute; inset: 0 }
        \\.a { background: #FF0000; transform: rotateY(30deg) } .b { background: #0000FF; transform: rotateY(-30deg) }</style>
        \\<div class=scene><div class=space><div class=a></div><div class=b></div></div></div>
    };
    const red: Pen = 0xFFFF0000;
    const blue: Pen = 0xFF0000FF;
    const black: Pen = 0xFF000000;
    // Outside the planes: the page's white.
    const white: Pen = 0xFFFFFFFF;
    var view: Canvas(160, 160) = .{};
    try view.up(gb, black);
    defer view.down(gb);
    const area = graphics.Rect{ .max_x = 160, .max_y = 160 };
    for (pages, 0..) |text, n| {
        const document = try rig.parse(text, null);
        defer hb.DisposeHTMLDocument(document);
        const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
        defer hb.DisposePage(page);
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 160, 160));
        view.fill(gb, black);
        hb.DrawPage(page, view.rp, 0, 0, &area);
        switch (n) {
            0 => {
                // The near edge, at the left, from about (34, 20) to
                // (34, 140); the far one at about x = 113, from y = 37
                // to 123.
                try testing.expectEqual(red, view.at(gb, 80, 80));
                try testing.expectEqual(red, view.at(gb, 39, 26));
                try testing.expectEqual(red, view.at(gb, 39, 134));
                try testing.expectEqual(white, view.at(gb, 109, 31));
                try testing.expectEqual(white, view.at(gb, 109, 129));
                try testing.expectEqual(white, view.at(gb, 120, 80));
                try testing.expectEqual(white, view.at(gb, 30, 80));
            },
            1 => {
                // Its front turned away, not drawn; its back seen.
                try testing.expectEqual(blue, view.at(gb, 80, 80));
                try testing.expectEqual(@as(u32, 0), view.count(gb, 0, 0, 160, 160, red));
            },
            2 => {
                // The near plane first in the page, the far one over it
                // there: the near one seen, and larger, all round it.
                try testing.expectEqual(red, view.at(gb, 80, 80));
                try testing.expectEqual(@as(u32, 0), view.count(gb, 0, 0, 160, 160, blue));
                try testing.expectEqual(red, view.at(gb, 28, 80));
            },
            3 => {
                // Crossed at the middle: the first nearer on the left,
                // the second on the right.
                try testing.expectEqual(red, view.at(gb, 50, 80));
                try testing.expectEqual(blue, view.at(gb, 110, 80));
            },
            else => unreachable,
        }
    }
}

test "html: the element with the focus (1.41): none at first; Tab along the page's order and Shift-Tab back, a press on a label for a field, and the program's state each move it, FocusNode answering where it is" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } label { display: block; height: 20px }</style>
        \\<input id=a value=AB><a id=l href="x">L</a><textarea id=t>T</textarea><label id=for for=a>A</label>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const page = hb.CreatePageTagList(document, null) orelse return error.NoPage;
    defer hb.DisposePage(page);
    // Before anything gave it one, laid out or not: none.
    try testing.expectEqual(@as(?*const html.Node, null), hb.FocusNode(page));
    try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 200));
    try testing.expectEqual(@as(?*const html.Node, null), hb.FocusNode(page));
    const a = hb.FindHTMLElement(document, "a") orelse return error.NoElement;
    const l = hb.FindHTMLElement(document, "l") orelse return error.NoElement;
    const t = hb.FindHTMLElement(document, "t") orelse return error.NoElement;
    const label = hb.FindHTMLElement(document, "for") orelse return error.NoElement;
    var damage: graphics.Rect = .{};
    // Tab along the order, round to the start; Shift-Tab back.
    for ([_]*const html.Node{ a, l, t, a }) |next| {
        _ = hb.PageKey(page, html.HTMLKEY_TAB, &damage);
        try testing.expectEqual(@as(?*const html.Node, next), hb.FocusNode(page));
    }
    _ = hb.PageKey(page, html.HTMLKEY_TAB | html.HTMLKEYF_SHIFT, &damage);
    try testing.expectEqual(@as(?*const html.Node, t), hb.FocusNode(page));
    // A press on the label: the field it is for.
    var box: graphics.Rect = .{};
    try testing.expect(hb.NodeBox(page, label, &box));
    _ = hb.ActivateNode(page, label, @divTrunc(box.min_x + box.max_x, 2), @divTrunc(box.min_y + box.max_y, 2), &damage);
    try testing.expectEqual(@as(?*const html.Node, a), hb.FocusNode(page));
    // The program's: given to the link, then taken away.
    _ = hb.SetNodeState(page, l, html.HTMLSTATE_FOCUS, html.HTMLSTATE_FOCUS, &damage);
    try testing.expectEqual(@as(?*const html.Node, l), hb.FocusNode(page));
    _ = hb.SetNodeState(page, l, html.HTMLSTATE_FOCUS, 0, &damage);
    try testing.expectEqual(@as(?*const html.Node, null), hb.FocusNode(page));
}

test "html: scroll markers and buttons by their own part (1.78): HTMLHP_SCROLL_MARKER and HTMLHP_SCROLL_BUTTON_* on a page made with HPA_ScrollParts, HTMLHP_CONTENT without it" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } #s { width: 100px; height: 50px; overflow: hidden; display: flex; scroll-marker-group: after }
        \\#s > div { flex: none; width: 100px; height: 50px } #s > div::scroll-marker { content: ""; display: block; width: 10px; height: 10px }
        \\#s::scroll-marker-group { display: block } #s::scroll-button(inline-start), #s::scroll-button(inline-end) { content: ""; position: absolute; top: 200px; width: 20px; height: 20px }
        \\#s::scroll-button(inline-start) { left: 0 } #s::scroll-button(inline-end) { left: 40px }</style>
        \\<div id="s"><div></div><div></div></div>
    , null);
    defer hb.DisposeHTMLDocument(document);
    const s = hb.FindHTMLElement(document, "s") orelse return error.NoElement;
    var hit: html.Hit = .{};
    for ([_]bool{ false, true }) |parts| {
        const tags = [_]TagItem{ .{ .tag = html.HPA_ScrollParts, .data = @intFromBool(parts) }, .{} };
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        defer hb.DisposePage(page);
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 200, 300));
        // The page's content where no marker or button is.
        try testing.expect(hb.HitPage(page, 50, 25, &hit));
        try testing.expectEqual(html.HTMLHP_CONTENT, hit.part);
        // The first marker, below the scroller; the two buttons.
        try testing.expect(hb.HitPage(page, 5, 55, &hit));
        try testing.expectEqual(if (parts) html.HTMLHP_SCROLL_MARKER else html.HTMLHP_CONTENT, hit.part);
        try testing.expect(hb.HitPage(page, 10, 210, &hit));
        try testing.expectEqual(if (parts) html.HTMLHP_SCROLL_BUTTON_INLINE_START else html.HTMLHP_CONTENT, hit.part);
        try testing.expectEqual(@as(?*const html.Node, s), hit.node);
        try testing.expect(hb.HitPage(page, 50, 210, &hit));
        try testing.expectEqual(if (parts) html.HTMLHP_SCROLL_BUTTON_INLINE_END else html.HTMLHP_CONTENT, hit.part);
    }
}

/// The program's history for `HPA_Visited`: what ends in "/seen", and
/// the last address asked.
const History = struct {
    var asked: [256]u8 = undefined;
    var asked_len: usize = 0;
    var count: u32 = 0;

    fn visited(hook: *const html.VisitedHook, address: [*:0]const u8) callconv(.c) bool {
        _ = hook;
        const text = std.mem.span(address);
        @memcpy(asked[0..text.len], text);
        asked_len = text.len;
        count += 1;
        return std.mem.endsWith(u8, text, "/seen");
    }
};

test "html: a link the program's HPA_Visited hook says was visited takes its :visited colours, nothing else of them (1.78)" {
    var rig: Rig = undefined;
    try rig.init();
    defer rig.deinit() catch unreachable;
    const hb = rig.hb;
    const gb = rig.graphicsLib();
    const address = [_]TagItem{ .{ .tag = html.HTMLA_Address, .data = @intFromPtr("http://example.com/dir/page.html") }, .{} };
    const document = try rig.parse(
        \\<!DOCTYPE html><style>body { margin: 0 } a { display: block; width: 20px; height: 10px; background-color: #FF0000 }
        \\a:visited { background-color: #00FF00; width: 40px }</style>
        \\<a href="seen"></a><a href="new"></a>
    , &address);
    defer hb.DisposeHTMLDocument(document);
    const hook = html.VisitedHook{ .visited = History.visited };
    // With a css.library that knows the state (1.48); one before
    // matches `:visited` for none, and the hook is not asked.
    const knows = css_init.LIBRARY_REVISION >= 48;
    for ([_]bool{ false, true }) |given| {
        const with = given and knows;
        History.count = 0;
        const tags = [_]TagItem{ .{ .tag = if (given) html.HPA_Visited else utility.TAG_IGNORE, .data = @intFromPtr(&hook) }, .{} };
        const page = hb.CreatePageTagList(document, &tags) orelse return error.NoPage;
        defer hb.DisposePage(page);
        try testing.expectEqual(html.HTML_OK, hb.LayoutPage(page, 60, 30));
        var canvas: Canvas(60, 30) = .{};
        try canvas.up(gb, 0xFF0000FF);
        defer canvas.down(gb);
        hb.DrawPage(page, canvas.rp, 0, 0, &.{ .max_x = 60, .max_y = 30 });
        // The visited link green with the hook, red without; the other
        // red; the width `:visited` gives not taken: the page's ground
        // past 20.
        try testing.expectEqual(@as(Pen, if (with) 0xFF00FF00 else 0xFFFF0000), canvas.at(gb, 5, 5));
        try testing.expectEqual(@as(Pen, 0xFFFF0000), canvas.at(gb, 5, 15));
        try testing.expectEqual(canvas.at(gb, 55, 5), canvas.at(gb, 30, 5));
        // Asked of each link once, by its address read against the
        // page's.
        try testing.expectEqual(@as(u32, if (with) 2 else 0), History.count);
        if (with) try testing.expectEqualStrings("http://example.com/dir/new", History.asked[0..History.asked_len]);
    }
}
