// SPDX-License-Identifier: MIT
//! Inspector: a style sheet and a document side by side, and the
//! computed style of each element - css.library's cascade to watch at
//! work and to try things on. Built against the SDK only.
//!
//!   Inspector [SHEET <file>] [DOCUMENT <file>]
//!
//! The window holds:
//!
//! - **Sheet** and **Document**: each a file field above an editor. A
//!   file picked or typed is read into its editor; SHEET and DOCUMENT name
//!   the first ones (SYS:Tests/css/Sample.css and Sample.outline unless
//!   given). A sheet's `@import`s are read from beside it. The document
//!   is a page when its text begins with `<` - read by html.library, as
//!   XML when its name ends in `.xhtml`, `.xml` or `.svg` (page.zig) -,
//!   else an outline: one element a line, indented under its parent and
//!   written as a compound selector (outline.zig). A page's `style`
//!   attributes are read, its `<style>` sheets are not, and its quirks
//!   mode is Quirks' too.
//! - **Elements**: the document's tree, each element with its display,
//!   colour, background and font, and under it its `::before`, `::after`
//!   and `::marker` - every pseudo-element with **All pseudo-elements**.
//!   The elements the selector picks are marked.
//! - **Computed**: the chosen element's computed style, group by group as
//!   css.Style holds them, each group with how many elements share it. A
//!   length only a calculation holds is worked out with `CalcValue`
//!   against the viewport's width.
//! - The viewport the media queries ask about - **Width**, **Height**,
//!   **Font size** -, the **Language** an element without `lang` is in,
//!   **Dark** for the dark colour scheme, **Quirks** for quirks mode, and
//!   **HTML defaults**: a short sheet of HTML's rendering under the
//!   page's, as the system's sheet.
//! - **Selector**: a selector list (`ParseSelector`), matched against each
//!   element as it is styled (`MatchSelector`).
//! - **Colour**: a colour as CSS writes it, read by `ParseColour` and
//!   shown, over a chequered ground where it lets it through.
//!
//! **Apply**, Return in a field, or a setting changed reads both again
//! and walks the tree: twice when the sheets ask what only a look ahead
//! tells (`:has()`, `MarkElement`), once otherwise. The line at the bottom
//! says how long each part took and how many styles the elements share,
//! or what could not be read.
//!
//! The close gadget or Ctrl-C end it.

const std = @import("std");
const sdk = @import("sdk");
const outline = @import("outline.zig");
const page = @import("page.zig");
const describe = @import("describe.zig");
const highlight = @import("highlight.zig");
const dos = sdk.dos;
const exec = sdk.exec;
const css = sdk.css;
const html = sdk.html;
const utility = sdk.utility;
const graphics = sdk.graphics;
const intuition = sdk.intuition;
const timer = sdk.devices.timer;
const gc = intuition.gadgetclass;
const lg = intuition.layoutgclass;
const wn = intuition.windows;
const wc = intuition.windowclass;
const icc = intuition.icclass;
const classusr = intuition.classusr;
const lb = sdk.gadgets.listbrowser;
const te = sdk.gadgets.textedit;
const st = sdk.gadgets.string;
const ig = sdk.gadgets.integer;
const ck = sdk.gadgets.checkbox;
const gf = sdk.gadgets.getfile;
const tx = sdk.gadgets.text;
const cv = sdk.gadgets.canvas;
const sr = sdk.gadgets.scroller;
const ExecBase = sdk.interface.exec.ExecBase;
const DosBase = sdk.interface.dos.DosBase;
const IntuitionBase = sdk.interface.intuition.IntuitionBase;
const GraphicsBase = sdk.interface.graphics.GraphicsBase;
const TimerBase = sdk.interface.timer.TimerBase;
const CSSBase = sdk.interface.css.CSSBase;
const HTMLBase = sdk.interface.html.HTMLBase;
const Object = intuition.Object;
const TagItem = utility.TagItem;
const Printf = dos.stdio.Printf;
const Node = outline.Node;

pub const COMMAND_NAME = "Inspector";
const VERSION_STRING = "\x00$VER: Inspector 1.1 (01.12.2026)\r\n";
export const version_tag: [VERSION_STRING.len:0]u8 linksection(".version") = VERSION_STRING.*;

const template = "SHEET,DOCUMENT";
const arg_sheet = 0;
const arg_document = 1;

const MSG_NOLIBRARY = "No %s\n";
const MSG_NOMEMORY = "No memory for the gadgets\n";
const MSG_NOWINDOW = "No window\n";
const MSG_NOTIMER = "No timer.device\n";
const MSG_HELLO = "Edit the sheet and the document, then Apply. The close gadget or Ctrl-C end it\n";

const default_drawer = "SYS:Tests/css";
const default_sheet = "Sample.css";
const default_document = "Sample.outline";

const ID_SHEET_FILE = 1;
const ID_DOCUMENT_FILE = 2;
const ID_ELEMENTS = 3;
const ID_COMPUTED = 4;
const ID_WIDTH = 5;
const ID_HEIGHT = 6;
const ID_FONT_SIZE = 7;
const ID_LANGUAGE = 8;
const ID_DARK = 9;
const ID_QUIRKS = 10;
const ID_DEFAULTS = 11;
const ID_PSEUDO = 12;
const ID_SELECTOR = 13;
const ID_COLOUR = 14;
const ID_APPLY = 15;

/// The swatch the colour is shown in.
const swatch_width = 64;
const swatch_height = 20;

/// The most `@import`s deep a sheet is followed.
const deepest_import = 8;

/// HTML's rendering in short (the HTML standard's §15): what makes a
/// page of HTML elements look like one, as the system's sheet.
const html_defaults =
    \\html, address, blockquote, body, center, dialog, div, figure, figcaption,
    \\footer, form, header, hr, legend, listing, main, p, plaintext, pre, search,
    \\xmp, article, aside, h1, h2, h3, h4, h5, h6, hgroup, nav, section, dir, dd,
    \\dl, dt, menu, ol, ul, details, summary { display: block; }
    \\area, base, basefont, datalist, head, link, meta, noembed, noframes, param,
    \\rp, script, style, template, title, [hidden] { display: none; }
    \\li { display: list-item; }
    \\table { display: table; }
    \\caption { display: table-caption; text-align: center; }
    \\colgroup { display: table-column-group; }
    \\col { display: table-column; }
    \\thead { display: table-header-group; }
    \\tbody { display: table-row-group; }
    \\tfoot { display: table-footer-group; }
    \\tr { display: table-row; }
    \\td, th { display: table-cell; padding: 1px; }
    \\th { font-weight: bold; text-align: center; }
    \\ruby { display: ruby; }
    \\rt { display: ruby-text; }
    \\html { color: CanvasText; background-color: Canvas; }
    \\body { margin: 8px; }
    \\p, blockquote, figure, listing, plaintext, pre, xmp, dl, ol, ul, menu, dir {
    \\  margin-block: 1em;
    \\}
    \\blockquote, figure { margin-inline: 40px; }
    \\dd { margin-inline-start: 40px; }
    \\ol, ul, menu, dir { padding-inline-start: 40px; }
    \\ul, menu, dir { list-style-type: disc; }
    \\ol { list-style-type: decimal; }
    \\:is(ul, ol, menu, dir) :is(ul, menu, dir) { list-style-type: circle; }
    \\:is(ul, ol, menu, dir) :is(ul, ol, menu, dir) :is(ul, menu, dir) {
    \\  list-style-type: square;
    \\}
    \\:is(ol, ul, menu, dir) :is(ol, ul, menu, dir) { margin-block: 0; }
    \\h1 { font-size: 2em; margin-block: 0.67em; }
    \\h2 { font-size: 1.5em; margin-block: 0.83em; }
    \\h3 { font-size: 1.17em; margin-block: 1em; }
    \\h4 { margin-block: 1.33em; }
    \\h5 { font-size: 0.83em; margin-block: 1.67em; }
    \\h6 { font-size: 0.67em; margin-block: 2.33em; }
    \\h1, h2, h3, h4, h5, h6, b, strong { font-weight: bold; }
    \\i, em, cite, var, dfn, address { font-style: italic; }
    \\code, kbd, samp, tt, pre, listing, plaintext, xmp { font-family: monospace; }
    \\pre, listing, plaintext, xmp { white-space: pre; }
    \\u, ins { text-decoration: underline; }
    \\s, del, strike { text-decoration: line-through; }
    \\small { font-size: smaller; }
    \\big { font-size: larger; }
    \\sub { vertical-align: sub; font-size: smaller; }
    \\sup { vertical-align: super; font-size: smaller; }
    \\center { text-align: center; }
    \\mark { background-color: Mark; color: MarkText; }
    \\:link { color: LinkText; text-decoration: underline; }
    \\hr {
    \\  color: gray; border-style: inset; border-width: 1px;
    \\  margin-block: 0.5em; margin-inline: auto; overflow: hidden;
    \\}
    \\[dir=rtl i] { direction: rtl; }
    \\[dir=ltr i] { direction: ltr; }
;

/// The editors' highlight hooks: the sheet's as CSS, the document's as
/// an outline. Called while an editor draws, on whichever task draws it.
var sheet_hook = utility.Hook{ .entry = highlightSheet };
var outline_hook = utility.Hook{ .entry = highlightOutline };

fn highlightSheet(_: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const line: *te.TeHighlightMsg = @ptrCast(@alignCast(message orelse return 0));
    highlight.css(line.text[0..line.length], line.kinds[0..line.length]);
    return 0;
}

fn highlightOutline(_: *utility.Hook, _: ?*anyopaque, message: ?*anyopaque) callconv(.c) usize {
    const line: *te.TeHighlightMsg = @ptrCast(@alignCast(message orelse return 0));
    highlight.outline(line.text[0..line.length], line.kinds[0..line.length]);
    return 0;
}

fn pair(t: utility.Tag, data: usize) TagItem {
    return .{ .tag = t, .data = data };
}

fn cString(bytes: []const u8, into: []u8) [*:0]const u8 {
    const n = @min(bytes.len, into.len - 1);
    @memcpy(into[0..n], bytes[0..n]);
    into[n] = 0;
    return @ptrCast(into.ptr);
}

const Inspector = struct {
    sys: *ExecBase,
    dl: *DosBase,
    ib: *IntuitionBase,
    gb: *GraphicsBase,
    cb: *CSSBase,
    tb: *TimerBase,
    /// html.library, where there is one: without it a page is not read.
    hb: ?*HTMLBase = null,
    window: *intuition.Window = undefined,

    sheet_file: *Object = undefined,
    document_file: *Object = undefined,
    sheet_editor: *Object = undefined,
    document_editor: *Object = undefined,
    elements: *Object = undefined,
    computed: *Object = undefined,
    width: *Object = undefined,
    height: *Object = undefined,
    font_size: *Object = undefined,
    language: *Object = undefined,
    dark: *Object = undefined,
    quirks: *Object = undefined,
    defaults: *Object = undefined,
    every_pseudo: *Object = undefined,
    selector_field: *Object = undefined,
    colour_field: *Object = undefined,
    swatch: *Object = undefined,
    status: *Object = undefined,

    // What a run made, given back by the next one and at the end.
    arena: ?[*]u8 = null,
    document: outline.Document = .{ .nodes = &.{} },
    /// The page the document's nodes point into, where it is one.
    page: ?*html.Document = null,
    sheets: [2]?*css.Sheet = .{ null, null },
    cascade: ?*css.Cascade = null,
    marks: ?[*]u32 = null,
    selector: ?*css.Selector = null,
    element_rows: exec.List = .{},
    computed_rows: exec.List = .{},
    /// The row chosen, as its `user_data`: the node's place times 16,
    /// and the pseudo-element's number and one, or 0 for the element.
    chosen: ?usize = 0,
    /// The viewport's width the last run had, for `CalcValue`.
    basis: f32 = 0,

    /// The language as the cascade is given it: it lasts as long.
    language_text: [64:0]u8 = @splat(0),
    sheet_path: [256:0]u8 = @splat(0),
    document_path: [256:0]u8 = @splat(0),
    status_text: [512:0]u8 = @splat(0),

    // --- what the gadgets hold -------------------------------------------

    fn number(in: *Inspector, object: *Object, attr: utility.Tag) usize {
        var value: usize = 0;
        _ = in.ib.GetAttr(attr, object, &value);
        return value;
    }

    fn checked(in: *Inspector, box: *Object) bool {
        return in.number(box, ck.CHECKBOX_Checked) != 0;
    }

    fn fieldText(in: *Inspector, field: *Object) []const u8 {
        const address = in.number(field, gc.STRINGA_TextVal);
        if (address == 0) return "";
        return std.mem.span(@as([*:0]const u8, @ptrFromInt(address)));
    }

    /// An editor's text, the caller's to give back with FreeVec; null
    /// without the memory.
    fn editorText(in: *Inspector, editor: *Object) ?[]u8 {
        const length = in.number(editor, te.TEXTEDIT_Length);
        const memory: [*]u8 = @ptrCast(in.sys.AllocVec(@intCast(length + 1), exec.MEMF_ANY) orelse return null);
        var take = te.TepText{ .method_id = te.TEM_GETTEXT, .buffer = memory, .size = @intCast(length) };
        _ = in.ib.DoGadgetMethodA(editor, in.window, null, @ptrCast(&take));
        return memory[0..length];
    }

    /// A file read whole, the caller's to give back with FreeVec; null
    /// when it cannot be.
    fn readFile(in: *Inspector, name: [*:0]const u8) ?[]u8 {
        const file = in.dl.Open(name, dos.MODE_OLDFILE) orelse return null;
        defer _ = in.dl.Close(file);
        var fib: dos.FileInfoBlock = .{};
        if (!in.dl.ExamineFH(file, &fib) or fib.size > 16 << 20) return null;
        const size: u32 = @intCast(fib.size);
        const memory: [*]u8 = @ptrCast(in.sys.AllocVec(@max(size, 1), exec.MEMF_ANY) orelse return null);
        if (in.dl.Read(file, memory, @intCast(size)) != size) {
            in.sys.FreeVec(memory);
            return null;
        }
        return memory[0..size];
    }

    /// The status line set to `text`.
    fn say(in: *Inspector, text: []const u8) void {
        _ = cString(text, &in.status_text);
        _ = in.ib.SetGadgetAttrsTagList(in.status, in.window, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&in.status_text)), .{} });
    }

    // --- the files --------------------------------------------------------

    /// A file read into an editor, its name kept; false when it cannot
    /// be read.
    fn load(in: *Inspector, editor: *Object, name: [*:0]const u8, kept: *[256:0]u8) bool {
        const bytes = in.readFile(name) orelse return false;
        defer in.sys.FreeVec(bytes.ptr);
        _ = in.ib.SetGadgetAttrsTagList(editor, in.window, &[_]TagItem{
            pair(te.TEXTEDIT_Text, @intFromPtr(bytes.ptr)),
            pair(te.TEXTEDIT_TextLength, bytes.len),
            .{},
        });
        _ = cString(std.mem.span(name), kept);
        return true;
    }

    /// The file fields asked again: a file picked or typed that is not
    /// the one read is read now, and the tree walked again.
    fn filesPicked(in: *Inspector) void {
        var changed = false;
        const fields = [_]struct { *Object, *Object, *[256:0]u8 }{
            .{ in.sheet_file, in.sheet_editor, &in.sheet_path },
            .{ in.document_file, in.document_editor, &in.document_path },
        };
        for (fields) |one| {
            const address = in.number(one[0], gf.GETFILE_FullFile);
            if (address == 0) continue;
            const name: [*:0]const u8 = @ptrFromInt(address);
            if (std.mem.eql(u8, std.mem.span(name), std.mem.span(@as([*:0]const u8, one[2])))) continue;
            var copy: [256:0]u8 = @splat(0);
            const kept = cString(std.mem.span(name), &copy);
            if (!in.load(one[1], kept, one[2])) {
                var t = describe.Text{};
                t.add(std.mem.span(kept));
                t.add(": cannot be read");
                return in.say(t.slice());
            }
            changed = true;
        }
        if (changed) in.run();
    }

    /// The imports of `sheet`, read from beside it (`drawer`), each with
    /// its own, handed in; how many were.
    fn importAll(in: *Inspector, sheet: *css.Sheet, drawer: []const u8, depth: u32) u32 {
        if (depth >= deepest_import) return 0;
        var count: u32 = 0;
        var index: u32 = 0;
        while (in.cb.SheetImport(sheet, index)) |address| : (index += 1) {
            const written = std.mem.span(address);
            var path: [256:0]u8 = @splat(0);
            if (std.mem.indexOfScalar(u8, written, ':') != null or drawer.len == 0) {
                _ = cString(written, &path);
            } else {
                _ = cString(drawer, &path);
                if (!in.dl.AddPart(&path, address, path.len)) continue;
            }
            const bytes = in.readFile(&path) orelse continue;
            const imported = in.cb.ParseSheetTagList(bytes.ptr, bytes.len, &[_]TagItem{
                pair(css.CSSA_Origin, @intFromEnum(css.Origin.author)),
                pair(css.CSSA_Address, @intFromPtr(&path)),
                .{},
            });
            in.sys.FreeVec(bytes.ptr);
            const got = imported orelse continue;
            const span = std.mem.span(@as([*:0]const u8, &path));
            const end = @intFromPtr(in.dl.PathPart(&path)) - @intFromPtr(&path);
            count += 1 + in.importAll(got, span[0..end], depth + 1);
            if (!in.cb.ImportSheet(sheet, index, got)) in.cb.DisposeSheet(got);
        }
        return count;
    }

    // --- a run ------------------------------------------------------------

    fn now(in: *Inspector) u64 {
        var value: timer.EClockVal = .{};
        const rate = in.tb.ReadEClock(&value);
        return value.toTicks() * 1_000_000 / rate;
    }

    /// What the last run made given back: the lists taken from their
    /// gadgets first.
    fn clear(in: *Inspector) void {
        _ = in.ib.SetGadgetAttrsTagList(in.elements, in.window, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, lb.LISTBROWSER_DETACH), .{} });
        _ = in.ib.SetGadgetAttrsTagList(in.computed, in.window, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, lb.LISTBROWSER_DETACH), .{} });
        in.release();
    }

    /// What the last run made given back, the gadgets gone or the lists
    /// taken from them.
    fn release(in: *Inspector) void {
        lb.freeRows(in.sys, &in.element_rows);
        lb.freeRows(in.sys, &in.computed_rows);
        in.cb.DisposeCascade(in.cascade);
        in.cascade = null;
        for (&in.sheets) |*sheet| {
            in.cb.DisposeSheet(sheet.*);
            sheet.* = null;
        }
        for (in.document.nodes) |*node| {
            in.cb.DisposeDeclarations(@constCast(node.element.style));
        }
        in.document = .{ .nodes = &.{} };
        if (in.page) |p| in.hb.?.DisposeHTMLDocument(p);
        in.page = null;
        if (in.marks) |marks| in.sys.FreeVec(marks);
        in.marks = null;
        if (in.arena) |arena| in.sys.FreeVec(arena);
        in.arena = null;
    }

    fn sheetTags(origin: css.Origin, address: [*:0]const u8) [3]TagItem {
        return .{ pair(css.CSSA_Origin, @intFromEnum(origin)), pair(css.CSSA_Address, @intFromPtr(address)), .{} };
    }

    /// The sheets and the document read again from the editors, and the
    /// tree walked.
    fn run(in: *Inspector) void {
        in.clear();
        const started = in.now();

        // The sheets: HTML's defaults as the system's, the editor's as
        // the page's, with its imports.
        if (in.checked(in.defaults)) {
            const tags = sheetTags(.user_agent, "html-defaults.css");
            in.sheets[0] = in.cb.ParseSheetTagList(html_defaults.ptr, html_defaults.len, &tags);
        }
        var imports: u32 = 0;
        if (in.editorText(in.sheet_editor)) |text| {
            defer in.sys.FreeVec(text.ptr);
            const address: [*:0]const u8 = if (in.sheet_path[0] != 0) &in.sheet_path else "SYS:Tests/css/";
            const tags = sheetTags(.author, address);
            in.sheets[1] = in.cb.ParseSheetTagList(text.ptr, text.len, &tags);
            if (in.sheets[1]) |sheet| {
                const span = std.mem.span(address);
                const end = @intFromPtr(in.dl.PathPart(address)) - @intFromPtr(address);
                imports = in.importAll(sheet, span[0..end], 0);
            }
        }
        if (in.sheets[1] == null) return in.say("No memory for the sheet");
        const sheets_read = in.now();

        // The document: a page, or an outline.
        const text = in.editorText(in.document_editor) orelse return in.say("No memory for the document");
        defer in.sys.FreeVec(text.ptr);
        if (page.isPage(text)) {
            if (!in.readPage(text)) return;
        } else if (!in.readOutline(text)) return;
        var declarations: u32 = 0;
        for (in.document.nodes) |*node| {
            if (node.style_text.len == 0) continue;
            node.element.style = in.cb.ParseDeclarations(node.style_text.ptr, node.style_text.len);
            declarations += 1;
        }
        const document_read = in.now();
        const page_quirks = if (in.page) |p| p.quirks == html.HTMLQ_QUIRKS else false;

        // The cascade, and the walk that looks ahead when it is needed.
        in.basis = @floatFromInt(in.number(in.width, ig.INTEGER_Number));
        _ = cString(in.fieldText(in.language), &in.language_text);
        const cascade = in.cb.CreateCascadeTagList(&[_]TagItem{
            pair(css.CSSA_Width, in.number(in.width, ig.INTEGER_Number)),
            pair(css.CSSA_Height, in.number(in.height, ig.INTEGER_Number)),
            pair(css.CSSA_FontSize, in.number(in.font_size, ig.INTEGER_Number)),
            pair(css.CSSA_Scheme, @intFromEnum(if (in.checked(in.dark)) css.Scheme.dark else css.Scheme.light)),
            pair(css.CSSA_Quirks, @intFromBool(in.checked(in.quirks) or page_quirks)),
            pair(css.CSSA_Language, @intFromPtr(&in.language_text)),
            .{},
        }) orelse return in.say("No memory for the cascade");
        in.cascade = cascade;
        for (in.sheets) |sheet| {
            if (sheet) |s| _ = in.cb.AddSheet(cascade, s);
        }
        const looks_ahead = in.cb.CascadeUsesHas(cascade);
        var words: u32 = 0;
        if (looks_ahead) {
            words = in.cb.CascadeMarkWords(cascade);
            const count = in.document.nodes.len * words;
            if (count > 0) {
                const marks: [*]u32 = @ptrCast(@alignCast(in.sys.AllocVec(@intCast(count * 4), exec.MEMF_CLEAR) orelse return in.say("No memory for the marks")));
                in.marks = marks;
                for (in.document.nodes, 0..) |*node, i| node.element.marks = marks + i * words;
            }
            var top = in.document.first();
            while (top) |node| : (top = node.next) in.markTree(cascade, node);
            in.cb.ResetCascade(cascade, null);
        }
        const looked = in.now();

        // The walk that styles.
        const pseudo = in.checked(in.every_pseudo);
        var top = in.document.first();
        while (top) |node| : (top = node.next) in.styleTree(cascade, node, pseudo);
        const styled = in.now();

        in.showElements();
        in.tell(.{
            .sheet = sheets_read - started,
            .document = document_read - sheets_read,
            .ahead = if (looks_ahead) looked - document_read else null,
            .styling = styled - looked,
            .imports = imports,
            .declarations = declarations,
            .words = words,
        });
    }

    /// An outline read into the document's nodes; false, said why,
    /// where it cannot be.
    fn readOutline(in: *Inspector, text: []const u8) bool {
        var lines: usize = 1;
        for (text) |c| {
            if (c == '\n') lines += 1;
        }
        const size = lines * @sizeOf(Node) + text.len * 24 + 4096;
        const arena: [*]u8 = @ptrCast(in.sys.AllocVec(@intCast(size), exec.MEMF_ANY) orelse {
            in.say("No memory for the document");
            return false;
        });
        in.arena = arena;
        var fixed = std.heap.FixedBufferAllocator.init(arena[0..size]);
        var problem = outline.Problem{};
        in.document = outline.read(fixed.allocator(), text, &problem) catch |err| {
            if (err != error.Syntax) {
                in.say("No memory for the document");
                return false;
            }
            var t = describe.Text{};
            t.add("Document, line ");
            t.int(problem.line);
            t.add(", column ");
            t.int(problem.column);
            t.add(": ");
            t.add(problem.what);
            in.say(t.slice());
            return false;
        };
        return true;
    }

    /// A page read by html.library, and its elements made the
    /// document's nodes; false, said why, where it cannot be.
    fn readPage(in: *Inspector, text: []const u8) bool {
        const hb = in.hb orelse {
            in.say("A page is read by html.library, and there is none");
            return false;
        };
        const name = std.mem.span(@as([*:0]const u8, &in.document_path));
        const tags = [_]TagItem{ pair(html.HTMLA_XML, @intFromBool(page.isXml(name, text))), .{} };
        const document = hb.ParseHTMLTagList(text.ptr, text.len, &tags) orelse {
            in.say("No memory for the page");
            return false;
        };
        in.page = document;
        const size = page.measure(document);
        const bytes = size.elements * @sizeOf(Node) + size.bytes + 4096;
        const arena: [*]u8 = @ptrCast(in.sys.AllocVec(@intCast(bytes), exec.MEMF_ANY) orelse {
            in.say("No memory for the document");
            return false;
        });
        in.arena = arena;
        var fixed = std.heap.FixedBufferAllocator.init(arena[0..bytes]);
        in.document = page.read(fixed.allocator(), document) catch {
            in.say("No memory for the document");
            return false;
        };
        if (document.xml_error != html.HTMLXE_OK) {
            var t = describe.Text{};
            t.add("The page's XML breaks at line ");
            t.int(document.error_line);
            t.add(", column ");
            t.int(document.error_column);
            t.add(": what comes before is shown");
            in.say(t.slice());
        }
        return true;
    }

    fn markTree(in: *Inspector, cascade: *css.Cascade, node: *Node) void {
        _ = in.cb.MarkElement(cascade, &node.element);
        var next = node.first;
        while (next) |c| : (next = c.next) in.markTree(cascade, c);
        in.cb.LeaveElement(cascade);
    }

    fn styleTree(in: *Inspector, cascade: *css.Cascade, node: *Node, every_pseudo: bool) void {
        node.style = in.cb.StyleElement(cascade, &node.element);
        node.pseudo = @splat(null);
        if (node.style) |s| {
            for (0..outline.pseudo_count) |p| {
                const kind: css.Pseudo = @enumFromInt(p);
                const wanted = every_pseudo or switch (kind) {
                    .before, .after => true,
                    .marker => s.box.display.list_item,
                    else => false,
                };
                if (wanted) node.pseudo[p] = in.cb.StylePseudo(cascade, @intCast(p));
            }
        }
        node.matched = if (in.selector) |selector| in.cb.MatchSelector(cascade, selector) else false;
        var next = node.first;
        while (next) |c| : (next = c.next) in.styleTree(cascade, c, every_pseudo);
        in.cb.LeaveElement(cascade);
    }

    const Times = struct {
        sheet: u64,
        document: u64,
        ahead: ?u64,
        styling: u64,
        imports: u32,
        declarations: u32,
        words: u32,
    };

    /// The status line after a run: the times, and how much is shared.
    fn tell(in: *Inspector, times: Times) void {
        var t = describe.Text{};
        t.add("Sheet ");
        t.int(@intCast(times.sheet));
        t.add(" us (");
        t.int(times.imports);
        t.add(" imports), document ");
        t.int(@intCast(times.document));
        t.add(" us (");
        t.int(times.declarations);
        t.add(" style attributes), ");
        if (times.ahead) |us| {
            t.add("look-ahead ");
            t.int(@intCast(us));
            t.add(" us (");
            t.int(times.words);
            t.add(" words), ");
        }
        t.add("styling ");
        t.int(@intCast(times.styling));
        t.add(" us: ");
        t.int(@intCast(in.document.nodes.len));
        t.add(" elements, ");
        t.int(@intCast(in.distinct("style")));
        t.add(" styles, ");
        t.int(@intCast(in.distinct("font")));
        t.add(" fonts, ");
        t.int(@intCast(in.distinct("box")));
        t.add(" boxes, ");
        t.int(@intCast(in.distinct("edges")));
        t.add(" edges");
        if (in.selector != null) {
            var matched: i64 = 0;
            for (in.document.nodes) |node| {
                if (node.matched) matched += 1;
            }
            t.add("; the selector matches ");
            t.int(matched);
        }
        in.say(t.slice());
    }

    /// How many different `field`s the elements' styles have: the
    /// styles themselves for "style".
    fn distinct(in: *Inspector, comptime field: []const u8) usize {
        const nodes = in.document.nodes;
        if (nodes.len == 0) return 0;
        const memory: [*]usize = @ptrCast(@alignCast(in.sys.AllocVec(@intCast(nodes.len * @sizeOf(usize)), exec.MEMF_ANY) orelse return 0));
        defer in.sys.FreeVec(memory);
        var n: usize = 0;
        for (nodes) |node| {
            const s = node.style orelse continue;
            memory[n] = if (comptime std.mem.eql(u8, field, "style")) @intFromPtr(s) else @intFromPtr(@field(s, field));
            n += 1;
        }
        const all = memory[0..n];
        std.sort.heap(usize, all, {}, std.sort.asc(usize));
        var count: usize = 0;
        for (all, 0..) |a, i| {
            if (i == 0 or a != all[i - 1]) count += 1;
        }
        return count;
    }

    // --- the lists --------------------------------------------------------

    /// A row of `cells`, `depth` deep, at the end of `rows`; false
    /// without the memory.
    fn addRow(in: *Inspector, rows: *exec.List, cells: []const []const u8, depth: u16, flags: u16, user_data: usize) bool {
        var copies: [5][160:0]u8 = undefined;
        var texts: [5][*:0]const u8 = undefined;
        for (cells, 0..) |cell, i| texts[i] = cString(cell, &copies[i]);
        const row = lb.allocRow(in.sys, texts[0..cells.len], depth) orelse return false;
        row.flags = flags;
        row.user_data = user_data;
        in.sys.AddTail(rows, &row.node);
        return true;
    }

    fn pseudoName(p: usize, into: *describe.Text) void {
        into.add("::");
        into.keyword(@as(css.Pseudo, @enumFromInt(p)));
    }

    /// The cells of an element's or a pseudo-element's row.
    fn elementRow(in: *Inspector, title: []const u8, style: ?*const css.Style, depth: u16, flags: u16, user_data: usize) void {
        var display = describe.Text{};
        var colour = describe.Text{};
        var ground = describe.Text{};
        var font = describe.Text{};
        if (style) |s| {
            describe.displayOf(s.box.display, &display);
            colour.add("#");
            colour.hex(s.text.color.argb & 0xFFFFFF, 6);
            const back = s.background.color.argb;
            if (back >> 24 == 0) ground.add("transparent") else {
                ground.add("#");
                ground.hex((back << 8) | (back >> 24), 8);
            }
            font.number(s.font.size);
            font.add("px ");
            font.number(s.font.weight);
            if (s.font.family_count > 0) {
                font.add(" ");
                font.add(std.mem.span(s.font.families[0].name));
            }
        } else display.add("(no style)");
        _ = in.addRow(&in.element_rows, &.{ title, display.slice(), colour.slice(), ground.slice(), font.slice() }, depth, flags, user_data);
    }

    /// The tree in the list of elements, the chosen row chosen again.
    fn showElements(in: *Inspector) void {
        var chosen_place: ?usize = null;
        var place: usize = 0;
        for (in.document.nodes, 0..) |*node, i| {
            var title = describe.Text{};
            title.add(node.label);
            if (node.text.len > 0) {
                title.add("  \"");
                title.add(node.text[0..@min(node.text.len, 40)]);
                title.add(if (node.text.len > 40) "...\"" else "\"");
            }
            var has_pseudo = false;
            for (node.pseudo) |p| {
                if (p != null) has_pseudo = true;
            }
            var flags: u16 = 0;
            if (node.first != null or has_pseudo) flags |= lb.ROW_OPEN;
            if (node.matched) flags |= lb.ROW_MARKED;
            if (in.chosen == i * 16) chosen_place = place;
            in.elementRow(title.slice(), node.style, node.depth, flags, i * 16);
            place += 1;
            for (node.pseudo, 0..) |p, n| {
                const s = p orelse continue;
                var name = describe.Text{};
                pseudoName(n, &name);
                if (in.chosen == i * 16 + n + 1) chosen_place = place;
                in.elementRow(name.slice(), s, node.depth + 1, 0, i * 16 + n + 1);
                place += 1;
            }
        }
        _ = in.ib.SetGadgetAttrsTagList(in.elements, in.window, &[_]TagItem{
            pair(lb.LISTBROWSER_Rows, @intFromPtr(&in.element_rows)),
            pair(lb.LISTBROWSER_Selected, chosen_place orelse lb.LISTBROWSER_NONE),
            .{},
        });
        if (chosen_place == null) in.chosen = null;
        in.showComputed();
    }

    /// The chosen row's style, group by group, in the list of computed
    /// values.
    fn showComputed(in: *Inspector) void {
        _ = in.ib.SetGadgetAttrsTagList(in.computed, in.window, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, lb.LISTBROWSER_DETACH), .{} });
        lb.freeRows(in.sys, &in.computed_rows);
        if (in.chosen) |code| {
            const node = &in.document.nodes[code / 16];
            const pseudo = code % 16;
            const style = if (pseudo == 0) node.style else node.pseudo[pseudo - 1];
            if (style) |s| {
                var sink = Sink{ .in = in };
                describe.describe(s, in.basis, &sink);
            }
        }
        _ = in.ib.SetGadgetAttrsTagList(in.computed, in.window, &[_]TagItem{ pair(lb.LISTBROWSER_Rows, @intFromPtr(&in.computed_rows)), .{} });
    }

    /// How many elements' styles hold the group at `address`.
    fn sharing(in: *Inspector, address: *const anyopaque) u32 {
        var count: u32 = 0;
        for (in.document.nodes) |node| {
            const s = node.style orelse continue;
            inline for (@typeInfo(css.Style).@"struct".fields) |field| {
                if (@intFromPtr(@field(s, field.name)) == @intFromPtr(address)) {
                    count += 1;
                    break;
                }
            }
        }
        return count;
    }

    const Sink = struct {
        in: *Inspector,

        pub fn group(s: *Sink, name: []const u8, address: *const anyopaque) void {
            var shared = describe.Text{};
            shared.add("shared by ");
            shared.int(s.in.sharing(address));
            shared.add(" of ");
            shared.int(@intCast(s.in.document.nodes.len));
            shared.add(" elements");
            _ = s.in.addRow(&s.in.computed_rows, &.{ name, shared.slice() }, 0, lb.ROW_OPEN, 0);
        }

        pub fn row(s: *Sink, name: []const u8, value: []const u8) void {
            _ = s.in.addRow(&s.in.computed_rows, &.{ name, value }, 1, 0, 0);
        }

        pub fn calc(s: *Sink, expression: *const css.Calc, basis: f32) f32 {
            return s.in.cb.CalcValue(expression, basis);
        }
    };

    /// A row of the list of elements chosen.
    fn choose(in: *Inspector) void {
        var address: usize = 0;
        _ = in.ib.GetAttr(lb.LISTBROWSER_SelectedRow, in.elements, &address);
        if (address == 0) return;
        const row: *lb.Row = @ptrFromInt(address);
        in.chosen = row.user_data;
        in.showComputed();
    }

    // --- the fields -------------------------------------------------------

    fn takeSelector(in: *Inspector) void {
        in.cb.DisposeSelector(in.selector);
        in.selector = null;
        const text = in.fieldText(in.selector_field);
        if (std.mem.trim(u8, text, " \t").len == 0) return in.run();
        in.selector = in.cb.ParseSelector(text.ptr, text.len);
        if (in.selector == null) return in.say("Selector: not one CSS reads");
        in.run();
    }

    /// The colour field's colour read and shown in the swatch: the left
    /// half as it is, the right half over a chequered ground.
    fn showColour(in: *Inspector) void {
        const text = in.fieldText(in.colour_field);
        var argb: u32 = 0;
        if (!in.cb.ParseColour(text.ptr, text.len, &argb)) {
            return in.say("Colour: not one CSS reads");
        }
        var rp_address: usize = 0;
        _ = in.ib.GetAttr(cv.CANVAS_RastPort, in.swatch, &rp_address);
        if (rp_address == 0) return;
        const rp: *graphics.RastPort = @ptrFromInt(rp_address);
        const alpha = argb >> 24;
        const channel = struct {
            fn of(colour: u32, shift: u5) u32 {
                return (colour >> shift) & 0xFF;
            }
            fn over(colour: u32, ground: u32, a: u32) u8 {
                return @intCast((colour * a + ground * (255 - a)) / 255);
            }
        };
        const half = swatch_width / 2;
        in.fill(rp, .{ .max_x = half, .max_y = swatch_height }, @intCast(channel.of(argb, 16)), @intCast(channel.of(argb, 8)), @intCast(channel.of(argb, 0)));
        var y: i32 = 0;
        while (y < swatch_height) : (y += 5) {
            var x: i32 = half;
            while (x < swatch_width) : (x += 5) {
                const ground: u32 = if (@mod(@divTrunc(x - half, 5) + @divTrunc(y, 5), 2) == 0) 255 else 170;
                in.fill(rp, .{ .min_x = x, .min_y = y, .max_x = @min(x + 5, swatch_width), .max_y = @min(y + 5, swatch_height) }, channel.over(channel.of(argb, 16), ground, alpha), channel.over(channel.of(argb, 8), ground, alpha), channel.over(channel.of(argb, 0), ground, alpha));
            }
        }
        in.ib.QueueGadgetRefresh(in.swatch);
        var t = describe.Text{};
        t.add("Colour: #");
        t.hex(argb & 0xFFFFFF, 6);
        t.add(", alpha ");
        t.int(alpha);
        t.add(" of 255 (0x");
        t.hex(argb, 8);
        t.add(" as ARGB)");
        in.say(t.slice());
    }

    fn fill(in: *Inspector, rp: *graphics.RastPort, area: graphics.Rect, red: u8, green: u8, blue: u8) void {
        in.gb.SetRPAttrs(rp, &[_]TagItem{ pair(graphics.RPTAG_APen, graphics.penRGB(red, green, blue)), .{} });
        in.gb.RectFill(rp, &area);
    }

    fn gadgetUp(in: *Inspector, id: usize) void {
        switch (id) {
            ID_ELEMENTS => in.choose(),
            ID_SELECTOR => in.takeSelector(),
            ID_COLOUR => in.showColour(),
            ID_SHEET_FILE, ID_DOCUMENT_FILE => in.filesPicked(),
            ID_WIDTH, ID_HEIGHT, ID_FONT_SIZE, ID_LANGUAGE, ID_DARK, ID_QUIRKS, ID_DEFAULTS, ID_PSEUDO, ID_APPLY => in.run(),
            else => {},
        }
    }
};

/// A group of children in a frame with a title, down or across.
fn group(ib: *IntuitionBase, title: [*:0]const u8, across: bool, children: []const TagItem) ?*Object {
    var tags: [24]TagItem = undefined;
    var n: usize = 0;
    tags[n] = pair(lg.LAYOUTA_Orientation, if (across) lg.LORIENT_HORIZ else lg.LORIENT_VERT);
    n += 1;
    tags[n] = pair(lg.LAYOUTA_FrameTitle, @intFromPtr(title));
    n += 1;
    tags[n] = pair(lg.LAYOUTA_Margin, 4);
    n += 1;
    tags[n] = pair(lg.LAYOUTA_Spacing, 6);
    n += 1;
    for (children) |child| {
        tags[n] = child;
        n += 1;
    }
    tags[n] = .{};
    return ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &tags);
}

fn member(object: ?*Object) TagItem {
    return pair(lg.LAYOUTA_AddChild, @intFromPtr(object));
}

fn labelled(text: [*:0]const u8) TagItem {
    return pair(lg.CHILDA_Label, @intFromPtr(text));
}

const no_weight = TagItem{ .tag = lg.CHILDA_WeightWidth, .data = 0 };
const no_height = TagItem{ .tag = lg.CHILDA_WeightHeight, .data = 0 };

const element_columns = [_]lb.Column{
    .{ .title = "Element", .weight = 4 },
    .{ .title = "display", .weight = 2 },
    .{ .title = "color", .weight = 2 },
    .{ .title = "background", .weight = 2 },
    .{ .title = "font", .weight = 3 },
    .{},
};

const computed_columns = [_]lb.Column{
    .{ .title = "Property", .weight = 2, .flags = lb.COLUMN_NOSORT },
    .{ .title = "Value", .weight = 3, .flags = lb.COLUMN_NOSORT },
    .{},
};

export fn _program_entry(sys: *ExecBase, args: [*]const u8, len: usize) callconv(.c) i32 {
    _ = args;
    _ = len;
    const dos_lib = sys.OpenLibrary(dos.DOSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(dos_lib);
    const dl: *DosBase = @ptrCast(dos_lib);

    var argv: [2]usize = @splat(0);
    const rda = dl.ReadArgs(template, &argv, null) orelse {
        _ = dl.PrintFault(dl.IoErr(), COMMAND_NAME);
        return dos.RETURN_FAIL;
    };
    defer dl.FreeArgs(rda);

    const int_lib = sys.OpenLibrary(intuition.INTUITIONNAME, 0) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{intuition.INTUITIONNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(int_lib);
    const gfx_lib = sys.OpenLibrary(graphics.GRAPHICSNAME, 0) orelse return dos.RETURN_FAIL;
    defer sys.CloseLibrary(gfx_lib);
    const css_lib = sys.OpenLibrary(css.CSSNAME, css.CSS_VERSION) orelse {
        _ = Printf(dl, MSG_NOLIBRARY, .{css.CSSNAME});
        return dos.RETURN_FAIL;
    };
    defer sys.CloseLibrary(css_lib);
    // html.library, for a page: without it only an outline is read.
    const html_lib = sys.OpenLibrary(html.HTMLNAME, html.HTML_VERSION);
    defer sys.CloseLibrary(html_lib);

    // The class libraries, open until the window object is gone.
    const wanted = [_][*:0]const u8{
        lb.LISTBROWSER_LIBRARY, te.TEXTEDIT_LIBRARY, st.STRING_LIBRARY, ig.INTEGER_LIBRARY,
        ck.CHECKBOX_LIBRARY,    gf.GETFILE_LIBRARY,  tx.TEXT_LIBRARY,   cv.CANVAS_LIBRARY,
        sr.SCROLLER_LIBRARY,
    };
    var libraries: [wanted.len]?*exec.Library = @splat(null);
    defer for (libraries) |lib| sys.CloseLibrary(lib);
    for (wanted, 0..) |name, i| {
        libraries[i] = sys.OpenLibrary(name, 0) orelse {
            _ = Printf(dl, MSG_NOLIBRARY, .{name});
            return dos.RETURN_FAIL;
        };
    }

    var clock: timer.TimeRequest = .{};
    if (sys.OpenDevice(sdk.interface.timer.NAME, timer.UNIT_MICROHZ, &clock.node, 0) != 0) {
        _ = Printf(dl, MSG_NOTIMER, .{});
        return dos.RETURN_FAIL;
    }
    defer sys.CloseDevice(&clock.node);

    var in = Inspector{
        .sys = sys,
        .dl = dl,
        .ib = @ptrCast(int_lib),
        .gb = @ptrCast(gfx_lib),
        .cb = @ptrCast(css_lib),
        .tb = @ptrCast(clock.node.device.?),
        .hb = if (html_lib) |l| @ptrCast(l) else null,
    };
    in.element_rows.init(.unknown);
    in.computed_rows.init(.unknown);
    const ib = in.ib;

    // The first files: those named, else the samples.
    var first_sheet: [256:0]u8 = @splat(0);
    var first_document: [256:0]u8 = @splat(0);
    _ = cString(if (dos.rdargs.string(argv[arg_sheet])) |s| std.mem.span(s) else default_drawer ++ "/" ++ default_sheet, &first_sheet);
    _ = cString(if (dos.rdargs.string(argv[arg_document])) |s| std.mem.span(s) else default_drawer ++ "/" ++ default_document, &first_document);

    const made = [_]?*Object{
        ib.NewObjectTagList(null, gf.GETFILE_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_SHEET_FILE),
            pair(gf.GETFILE_TitleText, @intFromPtr("Which style sheet?")),
            pair(gf.GETFILE_File, @intFromPtr(&first_sheet)),
            pair(gf.GETFILE_Pattern, @intFromPtr("#?.css")),
            pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
            .{},
        }),
        ib.NewObjectTagList(null, gf.GETFILE_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_DOCUMENT_FILE),
            pair(gf.GETFILE_TitleText, @intFromPtr("Which document?")),
            pair(gf.GETFILE_File, @intFromPtr(&first_document)),
            pair(gf.GETFILE_Pattern, @intFromPtr("#?.outline")),
            pair(icc.ICA_TARGET, icc.ICTARGET_IDCMP),
            .{},
        }),
        ib.NewObjectTagList(null, te.TEXTEDIT_CLASS, &[_]TagItem{ pair(te.TEXTEDIT_LineNumbers, 1), pair(te.TEXTEDIT_HighlightHook, @intFromPtr(&sheet_hook)), .{} }),
        ib.NewObjectTagList(null, te.TEXTEDIT_CLASS, &[_]TagItem{ pair(te.TEXTEDIT_LineNumbers, 1), pair(te.TEXTEDIT_HighlightHook, @intFromPtr(&outline_hook)), .{} }),
        ib.NewObjectTagList(null, lb.LISTBROWSER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_ELEMENTS),
            pair(lb.LISTBROWSER_Columns, @intFromPtr(&element_columns)),
            pair(lb.LISTBROWSER_Rows, @intFromPtr(&in.element_rows)),
            .{},
        }),
        ib.NewObjectTagList(null, lb.LISTBROWSER_CLASS, &[_]TagItem{
            pair(gc.GA_ID, ID_COMPUTED),
            pair(lb.LISTBROWSER_Columns, @intFromPtr(&computed_columns)),
            pair(lb.LISTBROWSER_Rows, @intFromPtr(&in.computed_rows)),
            .{},
        }),
        ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_WIDTH), pair(ig.INTEGER_Min, 1), pair(ig.INTEGER_Max, 100000), pair(ig.INTEGER_Number, 1024), .{} }),
        ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_HEIGHT), pair(ig.INTEGER_Min, 1), pair(ig.INTEGER_Max, 100000), pair(ig.INTEGER_Number, 768), .{} }),
        ib.NewObjectTagList(null, ig.INTEGER_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_FONT_SIZE), pair(ig.INTEGER_Min, 1), pair(ig.INTEGER_Max, 1000), pair(ig.INTEGER_Number, 16), .{} }),
        ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_LANGUAGE), pair(gc.STRINGA_MaxChars, 63), pair(gc.STRINGA_TextVal, @intFromPtr("en")), .{} }),
        ib.NewObjectTagList(null, ck.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_DARK), .{} }),
        ib.NewObjectTagList(null, ck.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_QUIRKS), .{} }),
        ib.NewObjectTagList(null, ck.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_DEFAULTS), pair(ck.CHECKBOX_Checked, 1), .{} }),
        ib.NewObjectTagList(null, ck.CHECKBOX_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_PSEUDO), .{} }),
        ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_SELECTOR), pair(gc.STRINGA_MaxChars, 255), .{} }),
        ib.NewObjectTagList(null, st.STRING_CLASS, &[_]TagItem{ pair(gc.GA_ID, ID_COLOUR), pair(gc.STRINGA_MaxChars, 255), pair(gc.STRINGA_TextVal, @intFromPtr("oklch(70% 0.15 200 / 60%)")), .{} }),
        ib.NewObjectTagList(null, cv.CANVAS_CLASS, &[_]TagItem{ pair(cv.CANVAS_Width, swatch_width), pair(cv.CANVAS_Height, swatch_height), .{} }),
        ib.NewObjectTagList(null, tx.TEXT_CLASS, &[_]TagItem{ pair(tx.TEXT_Text, @intFromPtr(&in.status_text)), pair(tx.TEXT_Clipped, 1), .{} }),
        ib.NewObjectTagList(null, classusr.FRBUTTONCLASS, &[_]TagItem{ pair(gc.GA_ID, ID_APPLY), pair(gc.GA_RelVerify, 1), pair(gc.GA_Text, @intFromPtr("_Apply")), .{} }),
    };
    for (made) |one| if (one == null) {
        for (made) |m| ib.DisposeObject(m);
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    in.sheet_file = made[0].?;
    in.document_file = made[1].?;
    in.sheet_editor = made[2].?;
    in.document_editor = made[3].?;
    in.elements = made[4].?;
    in.computed = made[5].?;
    in.width = made[6].?;
    in.height = made[7].?;
    in.font_size = made[8].?;
    in.language = made[9].?;
    in.dark = made[10].?;
    in.quirks = made[11].?;
    in.defaults = made[12].?;
    in.every_pseudo = made[13].?;
    in.selector_field = made[14].?;
    in.colour_field = made[15].?;
    in.swatch = made[16].?;
    in.status = made[17].?;
    const apply = made[18].?;

    const texts = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        member(group(ib, "Sheet", false, &.{ member(in.sheet_file), no_height, member(in.sheet_editor) })),
        member(group(ib, "Document", false, &.{ member(in.document_file), no_height, member(in.document_editor) })),
        .{},
    });
    const lists = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Orientation, lg.LORIENT_HORIZ),
        pair(lg.LAYOUTA_Spacing, 6),
        member(group(ib, "Elements", false, &.{member(in.elements)})),
        member(group(ib, "Computed", false, &.{member(in.computed)})),
        .{},
    });
    const viewport = group(ib, "Viewport", true, &.{
        member(in.width),     labelled("_Width"),     no_weight,
        member(in.height),    labelled("_Height"),    no_weight,
        member(in.font_size), labelled("_Font size"), no_weight,
        member(in.language),  labelled("_Language"),  member(in.dark),
        labelled("_Dark"),    no_weight,              member(in.quirks),
        labelled("_Quirks"),  no_weight,
    });
    const trying = group(ib, "Try", true, &.{
        member(in.defaults),       labelled("H_TML defaults"),       no_weight,
        member(in.every_pseudo),   labelled("All _pseudo-elements"), no_weight,
        member(in.selector_field), labelled("_Selector"),            member(in.colour_field),
        labelled("C_olour"),       member(in.swatch),                no_weight,
        member(apply),             no_weight,
    });
    const layout = ib.NewObjectTagList(null, classusr.LAYOUTGCLASS, &[_]TagItem{
        pair(lg.LAYOUTA_Margin, 6),
        pair(lg.LAYOUTA_Spacing, 6),
        member(texts),
        member(lists),
        member(viewport),
        no_height,
        member(trying),
        no_height,
        member(in.status),
        no_height,
        .{},
    }) orelse {
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    const object = ib.NewObjectTagList(null, classusr.WINDOWCLASS, &[_]TagItem{
        pair(wn.WA_Title, @intFromPtr("Inspector - css.library")),
        pair(wn.WA_CloseGadget, 1),
        pair(wn.WA_DragBar, 1),
        pair(wn.WA_DepthGadget, 1),
        pair(wn.WA_SizeGadget, 1),
        pair(wn.WA_Activate, 1),
        pair(wn.WA_InnerWidth, 1000),
        pair(wn.WA_InnerHeight, 680),
        pair(wn.WA_IDCMP, wn.IDCMP_IDCMPUPDATE),
        pair(wc.WINDOWA_Layout, @intFromPtr(layout)),
        .{},
    }) orelse {
        ib.DisposeObject(layout);
        _ = Printf(dl, MSG_NOMEMORY, .{});
        return dos.RETURN_FAIL;
    };
    // The window and its gadgets go first, then what the lists held and
    // what the last run made.
    defer {
        ib.DisposeObject(object);
        in.cb.DisposeSelector(in.selector);
        in.release();
    }

    var open = wc.WmOpen{};
    if (ib.SendMessage(object, @ptrCast(&open)) == 0) {
        _ = Printf(dl, MSG_NOWINDOW, .{});
        return dos.RETURN_FAIL;
    }
    var window_address: usize = 0;
    _ = ib.GetAttr(wc.WINDOWA_Window, object, &window_address);
    in.window = @ptrFromInt(window_address);
    _ = Printf(dl, MSG_HELLO, .{});

    // The first files read, and the first walk.
    if (!in.load(in.sheet_editor, &first_sheet, &in.sheet_path)) _ = Printf(dl, "%s: cannot be read\n", .{@as([*:0]const u8, &first_sheet)});
    if (!in.load(in.document_editor, &first_document, &in.document_path)) _ = Printf(dl, "%s: cannot be read\n", .{@as([*:0]const u8, &first_document)});
    // The swatch first: the status line then shows the walk's times.
    in.showColour();
    in.run();

    var code: u32 = 0;
    var handle = wc.WmHandleInput{ .code = &code };
    while (true) {
        const got = ib.WaitIMsg(in.window, exec.SIGBREAKF_CTRL_C);
        if (got & exec.SIGBREAKF_CTRL_C != 0) return dos.RETURN_WARN;
        while (true) {
            const word = ib.SendMessage(object, @ptrCast(&handle));
            if (word == wc.WMHI_LASTMSG) break;
            switch (word & wc.WMHI_CLASSMASK) {
                wc.WMHI_CLOSEWINDOW => return dos.RETURN_OK,
                wc.WMHI_GADGETUP => in.gadgetUp(word & wc.WMHI_GADGETMASK),
                wc.WMHI_IDCMPUPDATE => in.filesPicked(),
                else => {},
            }
        }
    }
}

test {
    _ = outline;
    _ = describe;
    _ = highlight;
}
