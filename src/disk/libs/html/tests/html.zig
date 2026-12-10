// SPDX-License-Identifier: MIT
//! Host tests of html.library: the library made from its ROM tag on the
//! ROM's exec and opened, every call made through its jump table - a
//! page read in the encoding it names, its elements found by id and by
//! selector through css.library, its text and its markup written into
//! buffers large and small, a tree built and changed where the DOM lets
//! it, XML and a fragment read - and nothing left behind. ReadHTMLFile is
//! tested on a RAM disk under the ROM's dos. The reading, the tree and
//! the writing themselves are tested in their module (engine/).

const std = @import("std");
const mem = std.mem;
const sdk = @import("sdk");
const exec = sdk.exec;
const dos = sdk.dos;
const css = sdk.css;
const html = sdk.html;
const utility = sdk.utility;
const host = @import("host_rom");
const kexec = host.exec;
const html_init = @import("../html_init.zig");
const css_init = @import("../../css/css_init.zig");

const testing = std.testing;
const HTMLBase = sdk.interface.html.HTMLBase;
const Node = html.Node;

test {
    _ = @import("../html_lvo.zig");
}

/// Memory lent to exec, for the documents, and the cascades and stacks
/// of css.library.
var lent: [2 * 1024 * 1024]u8 align(16) = undefined;

/// html.library made and opened, with css.library and utility.library,
/// which css.library sorts with, made for it to open; given back by
/// `close`.
const Rig = struct {
    region: *exec.MemHeader,
    library: *exec.Library,
    css_library: ?*exec.Library,
    utility_library: *exec.Library,
    hb: *HTMLBase,

    /// With css.library, or without it.
    fn open(with_css: bool) !Rig {
        try kexec.setUp();
        const sys = kexec.SysBase.iface();
        const region = sys.AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        _ = try host.unicode.makeForTests();
        const utility_made = kexec.InitResident(kexec.SysBase, &host.utility.utility_library_tag, null) orelse return error.NoUtility;
        const css_made = if (with_css) kexec.InitResident(kexec.SysBase, &css_init.css_library_tag, null) orelse return error.NoCss else null;
        const made = kexec.InitResident(kexec.SysBase, &html_init.html_library_tag, null) orelse return error.NoLibrary;
        const hb: *HTMLBase = @ptrCast(sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse return error.NoBase);
        return .{
            .region = region,
            .library = @ptrCast(@alignCast(made)),
            .css_library = if (css_made) |c| @ptrCast(@alignCast(c)) else null,
            .utility_library = @ptrCast(@alignCast(utility_made)),
            .hb = hb,
        };
    }

    fn close(rig: Rig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.hb.lib());
        _ = sys.RemLibrary(rig.library);
        try testing.expect(kexec.FindName(kexec.SysBase, &kexec.SysBase.lib_list, html.HTMLNAME) == null);
        // Every query closed css.library again.
        if (rig.css_library) |c| {
            try testing.expectEqual(@as(u16, 0), c.open_cnt);
            _ = sys.RemLibrary(c);
        }
        try testing.expectEqual(@as(u16, 0), rig.utility_library.open_cnt);
        host.utility.freeForTests(@ptrCast(@alignCast(rig.utility_library)));
        try kexec.expectNoLeaks();
        // Every document, and every cascade and selector, given back.
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys.Remove(&rig.region.node);
        kexec.deinit();
    }

    fn parse(rig: Rig, bytes: []const u8, tags: ?[*]const utility.TagItem) !*html.Document {
        return rig.hb.ParseHTMLTagList(bytes.ptr, bytes.len, tags) orelse error.NotRead;
    }
};

fn nameOf(node: *const Node) []const u8 {
    return mem.span(node.name.?);
}

/// An element's id, for what a query found.
fn idOf(hb: *HTMLBase, node: *const Node) []const u8 {
    return mem.span(hb.GetHTMLAttribute(node, "id") orelse return nameOf(node));
}

/// A node written out whole into room of the test's.
fn written(hb: *HTMLBase, node: ?*const Node, flags: u32, room: []u8) []const u8 {
    const length = hb.FormatHTML(node, room.ptr, room.len, flags);
    std.debug.assert(length < room.len);
    return room[0..length];
}

const page =
    "<!DOCTYPE html><html lang=de><head><meta charset=windows-1252><title>Gr\xFC\xDFe</title></head>" ++
    "<body><h1 id=top>Liste</h1><ul id=list class=Plain><li id=one>eins<li id=two class=done>zwei<li id=three class=done>drei</ul>" ++
    "<p id=para>Ein   Absatz<br>mit <a HREF=/next>Link</a>.</p><form><input id=box type=checkbox checked></form></body></html>";

test "html: a page read in the encoding it names, and its elements found by id and by selector" {
    const rig = try Rig.open(true);
    const hb = rig.hb;
    const document = try rig.parse(page, null);
    try testing.expectEqualStrings("windows-1252", mem.span(document.charset));
    try testing.expectEqual(html.HTMLCS_META, document.charset_source);
    try testing.expectEqual(html.HTMLQ_NONE, document.quirks);
    try testing.expectEqualStrings("html", nameOf(document.root.?));

    // By id: as written, the first of an id, none for none.
    const list = hb.FindHTMLElement(document, "list").?;
    try testing.expectEqualStrings("ul", nameOf(list));
    try testing.expect(hb.FindHTMLElement(document, "List") == null);
    try testing.expect(hb.FindHTMLElement(document, "") == null);
    try testing.expect(hb.FindHTMLElement(null, "list") == null);

    // Attributes: names in any case on an HTML element.
    const link = hb.QueryHTML(document.node, "p > a").?;
    try testing.expectEqualStrings("/next", mem.span(hb.GetHTMLAttribute(link, "href").?));
    try testing.expectEqualStrings("/next", mem.span(hb.GetHTMLAttribute(link, "HREF").?));
    try testing.expect(hb.GetHTMLAttribute(link, "title") == null);
    try testing.expect(hb.GetHTMLAttribute(link.first, "href") == null);

    // By selector, through css.library.
    try testing.expectEqualStrings("two", idOf(hb, hb.QueryHTML(document.node, "li:nth-child(2)").?));
    try testing.expectEqualStrings("two", idOf(hb, hb.QueryHTML(document.node, ".done").?));
    try testing.expectEqualStrings("three", idOf(hb, hb.QueryHTML(document.node, "li.done:last-child").?));
    try testing.expectEqualStrings("list", idOf(hb, hb.QueryHTML(document.node, "ul:has(> .done)").?));
    try testing.expectEqualStrings("box", idOf(hb, hb.QueryHTML(document.node, ":checked").?));
    try testing.expectEqualStrings("top", idOf(hb, hb.QueryHTML(document.node, ":lang(de) h1").?));
    try testing.expect(hb.QueryHTML(document.node, ".plain") == null);
    try testing.expect(hb.QueryHTML(document.node, "li >") == null);
    try testing.expect(hb.QueryHTML(null, "li") == null);
    // From an element: what is above it seen, only what is under it
    // found, :scope it.
    try testing.expectEqualStrings("one", idOf(hb, hb.QueryHTML(list, "body li").?));
    try testing.expect(hb.QueryHTML(list, "h1") == null);
    try testing.expectEqualStrings("list", idOf(hb, hb.QueryHTML(list, "ul").?));
    try testing.expectEqualStrings("two", idOf(hb, hb.QueryHTML(list, ":scope > :nth-child(2)").?));

    // All of them: counted, the first as many as there is room for.
    var into: [2]*Node = undefined;
    try testing.expectEqual(@as(u32, 3), hb.QueryHTMLAll(document.node, "li", &into, into.len));
    try testing.expectEqualStrings("one", idOf(hb, into[0]));
    try testing.expectEqualStrings("two", idOf(hb, into[1]));
    try testing.expectEqual(@as(u32, 3), hb.QueryHTMLAll(document.node, "li", null, 0));
    try testing.expectEqual(@as(u32, 2), hb.QueryHTMLAll(list, ".done", &into, into.len));
    try testing.expectEqualStrings("three", idOf(hb, into[1]));
    try testing.expectEqual(@as(u32, 0), hb.QueryHTMLAll(document.node, "table", &into, into.len));

    // The text as it reads, in UTF-8; measured, and cut with a NUL.
    var room: [64]u8 = undefined;
    const para = hb.FindHTMLElement(document, "para");
    const length = hb.HTMLText(para, &room, room.len);
    try testing.expectEqualStrings("Ein Absatz\nmit Link.", room[0..length]);
    try testing.expectEqual(length, hb.HTMLText(para, null, 0));
    try testing.expectEqual(length, hb.HTMLText(para, &room, 4));
    try testing.expectEqualStrings("Ein", mem.span(@as([*:0]u8, @ptrCast(&room))));
    try testing.expectEqualStrings("Gr\xC3\xBC\xC3\x9Fe", room[0..hb.HTMLText(hb.QueryHTML(document.node, "title"), &room, room.len)]);
    try testing.expectEqualStrings("eins\nzwei\ndrei", room[0..hb.HTMLText(list, &room, room.len)]);

    // Markup: the element, or what it holds.
    var markup: [512]u8 = undefined;
    try testing.expectEqualStrings("<a href=\"/next\">Link</a>", written(hb, link, 0, &markup));
    try testing.expectEqualStrings("Link", written(hb, link, html.HTMLFF_CHILDREN, &markup));
    const whole = hb.FormatHTML(document.node, null, 0, 0);
    try testing.expect(whole > page.len - 40);
    try testing.expectEqual(whole, hb.FormatHTML(document.node, &markup, 16, 0));
    try testing.expectEqualStrings("<!DOCTYPE html>", mem.span(@as([*:0]u8, @ptrCast(&markup))));
    try testing.expectEqual(@as(usize, 0), hb.FormatHTML(null, &markup, markup.len, 0));
    try testing.expectEqual(@as(u8, 0), markup[0]);

    hb.DisposeHTMLDocument(document);
    hb.DisposeHTMLDocument(null);
    try rig.close();
}

test "html: a tree built and changed where the DOM lets it, and written out" {
    const rig = try Rig.open(false);
    const hb = rig.hb;
    const document = try rig.parse("<ul id=list><li>a</ul>", null);
    const list = hb.FindHTMLElement(document, "list").?;

    // An element and text made, set, and put in.
    const item = hb.CreateHTMLElement(document, "LI").?;
    try testing.expectEqualStrings("li", nameOf(item));
    try testing.expect(item.parent == null);
    try testing.expect(hb.CreateHTMLElement(document, "no name") == null);
    try testing.expect(hb.CreateHTMLElement(document, "") == null);
    const text = "b < c";
    const words = hb.CreateHTMLText(document, text, text.len).?;
    try testing.expect(hb.CreateHTMLText(document, "\xFF", 1) == null);
    try testing.expect(hb.InsertHTMLNode(item, words, null));
    try testing.expect(hb.SetHTMLAttribute(item, "Class", "new"));
    try testing.expect(hb.SetHTMLAttribute(item, "title", "\"quoted\""));
    try testing.expect(!hb.SetHTMLAttribute(item, "a=b", "x"));
    try testing.expect(!hb.SetHTMLAttribute(words, "class", "x"));
    try testing.expect(hb.InsertHTMLNode(list, item, list.first));
    var markup: [256]u8 = undefined;
    try testing.expectEqualStrings("<ul id=\"list\"><li class=\"new\" title=\"&quot;quoted&quot;\">b &lt; c</li><li>a</li></ul>", written(hb, list, 0, &markup));

    // Set again in its place, and taken away.
    try testing.expect(hb.SetHTMLAttribute(item, "CLASS", "newer"));
    try testing.expect(hb.SetHTMLAttribute(item, "title", null));
    try testing.expect(hb.SetHTMLAttribute(item, "missing", null));
    try testing.expectEqualStrings("newer", mem.span(hb.GetHTMLAttribute(item, "class").?));
    try testing.expect(hb.GetHTMLAttribute(item, "title") == null);

    // What the DOM refuses changes nothing.
    try testing.expect(!hb.InsertHTMLNode(item, list, null));
    try testing.expect(!hb.InsertHTMLNode(item, item, null));
    try testing.expect(!hb.InsertHTMLNode(list, item, words));
    try testing.expect(!hb.InsertHTMLNode(document.node, hb.CreateHTMLText(document, "x", 1).?, null));
    try testing.expect(!hb.InsertHTMLNode(document.node, hb.CreateHTMLElement(document, "p").?, null));
    const other = try rig.parse("<p>", null);
    try testing.expect(!hb.InsertHTMLNode(list, other.root.?, null));
    hb.DisposeHTMLDocument(other);
    try testing.expectEqualStrings("<ul id=\"list\"><li class=\"newer\">b &lt; c</li><li>a</li></ul>", written(hb, list, 0, &markup));

    // Moved, and taken out.
    try testing.expect(hb.InsertHTMLNode(list, item, null));
    try testing.expectEqualStrings("<li>a</li><li class=\"newer\">b &lt; c</li>", written(hb, list, html.HTMLFF_CHILDREN, &markup));
    hb.RemoveHTMLNode(item);
    hb.RemoveHTMLNode(item);
    try testing.expect(item.parent == null);
    try testing.expectEqualStrings("<li>a</li>", written(hb, list, html.HTMLFF_CHILDREN, &markup));
    // The root element out, and back.
    const root = document.root.?;
    hb.RemoveHTMLNode(root);
    try testing.expect(document.root == null);
    try testing.expect(hb.InsertHTMLNode(document.node, root, null));
    try testing.expect(document.root == root);

    // Without css.library a selector finds nothing.
    try testing.expect(hb.QueryHTML(document.node, "li") == null);
    try testing.expectEqual(@as(u32, 0), hb.QueryHTMLAll(document.node, "li", null, 0));

    hb.DisposeHTMLDocument(document);
    try rig.close();
}

test "html: XML read with its names as written, a fragment in its context, and XML that breaks" {
    const rig = try Rig.open(true);
    const hb = rig.hb;
    const xml_tags = [_]utility.TagItem{ .{ .tag = html.HTMLA_XML, .data = 1 }, .{ .tag = utility.TAG_DONE, .data = 0 } };
    const book = try rig.parse(
        \\<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body><P id="a"/><p id="b" Class="x">&#x41;</p></body></html>
    , &xml_tags);
    try testing.expect(book.flags & html.HTMLDF_XML != 0);
    try testing.expectEqual(html.HTMLXE_OK, book.xml_error);
    try testing.expectEqualStrings("b", idOf(hb, hb.QueryHTML(book.node, "p").?));
    try testing.expectEqualStrings("a", idOf(hb, hb.QueryHTML(book.node, "P").?));
    const b = hb.FindHTMLElement(book, "b").?;
    try testing.expect(hb.GetHTMLAttribute(b, "class") == null);
    try testing.expectEqualStrings("x", mem.span(hb.GetHTMLAttribute(b, "Class").?));
    // Made in an XML document, a name is kept as given.
    try testing.expectEqualStrings("Mixed", nameOf(hb.CreateHTMLElement(book, "Mixed").?));

    // A fragment read inside one of the book's elements.
    const context_tags = [_]utility.TagItem{ .{ .tag = html.HTMLA_Context, .data = @intFromPtr(b) }, .{ .tag = utility.TAG_DONE, .data = 0 } };
    const fragment = try rig.parse("<td>cell</td><i>x", &context_tags);
    try testing.expect(fragment.flags & html.HTMLDF_FRAGMENT != 0);
    try testing.expect(fragment.root == null);
    var markup: [128]u8 = undefined;
    try testing.expectEqualStrings("cell<i>x</i>", written(hb, fragment.node, html.HTMLFF_CHILDREN, &markup));
    hb.DisposeHTMLDocument(fragment);
    hb.DisposeHTMLDocument(book);

    // XML that breaks: read up to there, and said where.
    const broken = try rig.parse("<a>\n  <b></a>", &xml_tags);
    try testing.expectEqual(html.HTMLXE_MISMATCH, broken.xml_error);
    try testing.expectEqual(@as(u32, 2), broken.error_line);
    hb.DisposeHTMLDocument(broken);

    // The encoding the caller names, and the address.
    const named = [_]utility.TagItem{
        .{ .tag = html.HTMLA_Charset, .data = @intFromPtr("ISO-8859-2") },
        .{ .tag = html.HTMLA_Address, .data = @intFromPtr("https://example.org/a") },
        .{ .tag = utility.TAG_DONE, .data = 0 },
    };
    const latin2 = try rig.parse("<p>\xB1", &named);
    try testing.expectEqualStrings("ISO-8859-2", mem.span(latin2.charset));
    try testing.expectEqual(html.HTMLCS_GIVEN, latin2.charset_source);
    try testing.expectEqualStrings("https://example.org/a", mem.span(latin2.address.?));
    try testing.expectEqualStrings("\xC4\x85", markup[0..hb.HTMLText(latin2.node, &markup, markup.len)]);
    hb.DisposeHTMLDocument(latin2);
    try rig.close();
}

// --- the files ----------------------------------------------------------------

const DosBase = sdk.interface.dos.DosBase;

/// The RAM disk behind WORK:, answering the test process's packets.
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

/// exec, utility and dos, a process with WORK: behind it, memory lent
/// for the file and the document - exec's own 80 KB hold neither -, and
/// html.library made and opened.
const FileRig = struct {
    db: *host.dos.DosBase,
    region: *exec.MemHeader = undefined,
    proc: dos.Process = .{},
    saved: ?*kexec.Task = null,
    library: *exec.Library = undefined,
    hb: *HTMLBase = undefined,

    fn init(rig: *FileRig) !void {
        rig.* = .{ .db = try host.dos.testSetUp() };
        rig.proc.task.node.name = "test process";
        host.dos_process.initMsgPort(&rig.proc);
        rig.saved = kexec.SysBase.cpu().this_task;
        kexec.SysBase.cpu().this_task = &rig.proc.task;
        const dl = host.dos.testBase(rig.db);
        Disk.dl = dl;
        Disk.port = .{ .flags = exec.PA_IGNORE };
        Disk.port.msg_list.init(.message);
        Disk.disk = try host.ram.RamDisk.init(rig.db.sys_base, dl, rig.db.utility_base, &Disk.port);
        const node = dl.MakeDosEntry("WORK", dos.DLT_DEVICE).?;
        node.task = &Disk.port;
        try testing.expect(dl.AddDosEntry(node));
        rig.proc.pkt_wait = &Disk.wait;
        // Lent after the disk is up: what dos keeps of it until the end
        // is in exec's own memory.
        rig.region = kexec.SysBase.iface().AddMemList(lent.len, exec.MEMF_ANY, 0, &lent, "lent").?;
        const made = kexec.InitResident(kexec.SysBase, &html_init.html_library_tag, null) orelse return error.NoLibrary;
        rig.library = @ptrCast(@alignCast(made));
        rig.hb = @ptrCast(kexec.SysBase.iface().OpenLibrary(html.HTMLNAME, html.HTML_VERSION) orelse return error.NoBase);
    }

    fn deinit(rig: *FileRig) !void {
        const sys = kexec.SysBase.iface();
        sys.CloseLibrary(rig.hb.lib());
        _ = sys.RemLibrary(rig.library);
        Disk.disk.deinit();
        // The file and every document given back.
        try testing.expectEqual(@intFromPtr(rig.region.upper) - @intFromPtr(rig.region.lower), rig.region.free);
        sys.Remove(&rig.region.node);
        kexec.SysBase.cpu().this_task = rig.saved.?;
        try host.dos.testTearDown(rig.db);
        kexec.deinit();
    }
};

test "html: a file read into a document, larger than the first room, and one that is not there" {
    var rig: FileRig = undefined;
    try rig.init();
    const hb = rig.hb;
    const dl = host.dos.testBase(rig.db);

    // A page of 40 KB: the room doubles twice.
    var bytes: std.ArrayList(u8) = .empty;
    defer bytes.deinit(testing.allocator);
    try bytes.appendSlice(testing.allocator, "<!DOCTYPE html><title>Lang</title><ol>");
    var i: usize = 0;
    while (bytes.items.len < 40 * 1024) : (i += 1) try bytes.print(testing.allocator, "<li id=i{d}>Punkt {d}</li>", .{ i, i });
    try bytes.appendSlice(testing.allocator, "</ol>");
    const fh = dl.Open("WORK:Lang.html", dos.MODE_NEWFILE) orelse return error.NoFile;
    try testing.expectEqual(@as(i32, @intCast(bytes.items.len)), dl.Write(fh, bytes.items.ptr, @intCast(bytes.items.len)));
    _ = dl.Close(fh);

    const document = hb.ReadHTMLFile("WORK:Lang.html", null) orelse return error.NotRead;
    var name: [16]u8 = undefined;
    const last = std.fmt.bufPrintZ(&name, "i{d}", .{i - 1}) catch unreachable;
    const item = hb.FindHTMLElement(document, last.ptr).?;
    var room: [32]u8 = undefined;
    const want = try std.fmt.bufPrint(&name, "Punkt {d}", .{i - 1});
    try testing.expectEqualStrings(want, room[0..hb.HTMLText(item, &room, room.len)]);
    try testing.expectEqual(html.HTMLQ_NONE, document.quirks);
    hb.DisposeHTMLDocument(document);

    try testing.expect(hb.ReadHTMLFile("WORK:Missing.html", null) == null);
    try testing.expectEqual(dos.ERROR_OBJECT_NOT_FOUND, dl.IoErr());
    try rig.deinit();
}
