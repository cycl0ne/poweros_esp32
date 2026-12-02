// SPDX-License-Identifier: MIT
//! A page: a document styled, made into boxes, laid out for a viewport
//! and painted into a display list (the plan's §3.5) - what
//! html.library's page calls are made of.
//!
//! **Its style sheets**, in the cascade's order: the system's (the HTML
//! standard's rendering rules, `look.zig`, those for quirks mode where
//! the document is in it, and for a page with no look of its own the
//! system's look for documents where the program asks for it), the
//! user's, and the page's own - each `<style>`, and each `<link
//! rel="stylesheet">` the program's hook fetches - in the order of the
//! tree.
//!
//! **Its pictures**, each fetched and made once through the picture
//! seam - an `<img>`'s as its box is made, a background's as it is
//! painted -, and kept until the page is destroyed (`pictures.zig`). A
//! `url()` is read against the address of the sheet it is written in:
//! a `<link>`'s, where the fetch hook found it; the page's own, and its
//! `<base>`, for a `<style>`, a `style` attribute and a hint.
//!
//! **Laid out again** for another viewport: styled again first, since
//! media queries and the viewport's units may say something else; for
//! the same one, only laid out.

const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const Pool = memory_mod.Pool;
const tree = @import("../tree.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const build_mod = @import("build.zig");
const flow = @import("flow.zig");
const paint = @import("paint.zig");
const look = @import("look.zig");
const line = @import("line.zig");
const pictures_mod = @import("pictures.zig");

const Box = box_mod.Box;
const Node = tree.Node;

pub const Error = memory_mod.Error;

/// The system's look for documents (`Options.system`).
pub const System = look.System;

/// What fetches what a page names: a style sheet's bytes from its
/// address as the page writes it, read against the page's own and
/// against `base`, the page's `<base href>` where it has one; null where
/// they cannot be had. `release` gives the bytes back. `resolve` reads
/// an address as `fetch` does, into `into` with a NUL after it: where
/// the sheet is, which its `url()`s are read against; null where it
/// cannot be read or does not fit.
pub const Fetch = struct {
    context: *anyopaque,
    fetch: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8) ?[]const u8,
    release: *const fn (context: *anyopaque, bytes: []const u8) void,
    resolve: *const fn (context: *anyopaque, address: []const u8, base: ?[]const u8, into: []u8) ?[:0]const u8,
};

/// The longest address of a sheet a page keeps with it; a longer one's
/// `url()`s are read against the page's.
pub const most_address = 2048;

pub const Options = struct {
    styler: seam.Styler,
    fonts: seam.Fonts,
    /// The screen: its ground, DPI, `medium`, palette; the viewport is
    /// `layOut`'s.
    settings: seam.Settings = .{},
    /// A style sheet of the user's, between the system's and the page's.
    user_sheet: ?[]const u8 = null,
    /// The system's look for documents, for a page with no look of its
    /// own (decision B); null for the standard's defaults on every page.
    system: ?look.System = null,
    fetch: ?Fetch = null,
    /// What fetches and makes the pictures the page names; none, and
    /// every picture is missing.
    pictures: ?seam.Pictures = null,
};

pub const Page = struct {
    memory: Memory,
    document: *const sdk_html.Document,
    options: Options,
    cascade: ?*css.Cascade = null,
    sheets: List(*css.Sheet) = .{},
    /// The boxes: made again when the page is styled again.
    boxes: Pool,
    /// What layout leaves: given back before each layout.
    results: Pool,
    layout: flow.Layout,
    root: ?*Box = null,
    display: List(paint.Item) = .{},
    /// Whether the last layout was finished: false before the first, and
    /// after one that ran out of memory, whose boxes are not to be asked.
    laid: bool = false,
    /// Its size, in 64ths: the viewport's at least, and as far as its
    /// content reaches.
    width: i32 = 0,
    height: i32 = 0,
    /// The first `<base>`'s `href`: what its addresses are read against.
    base: ?[]const u8 = null,
    /// Shown in the system's look: its sheet read, and `medium` the
    /// system's document font's.
    in_system_look: bool = false,
    /// The pictures it names, kept for its life.
    pictures: pictures_mod.Pictures,

    pub fn create(memory: Memory, document: *const sdk_html.Document, options: Options) Error!*Page {
        const page = memory.create(Page) orelse return error.OutOfMemory;
        page.* = .{
            .memory = memory,
            .document = document,
            .options = options,
            .boxes = Pool.init(memory),
            .results = Pool.init(memory),
            .layout = undefined,
            .pictures = .{ .memory = memory, .seam = options.pictures },
        };
        page.layout = .{ .memory = memory, .pool = &page.results, .fonts = options.fonts, .styler = options.styler, .quirks = document.quirks == sdk_html.HTMLQ_QUIRKS };
        errdefer page.destroy();
        try page.readSheets();
        return page;
    }

    pub fn destroy(page: *Page) void {
        const s = page.options.styler;
        page.layout.deinit();
        page.display.deinit(page.memory);
        page.boxes.deinit();
        page.results.deinit();
        page.pictures.deinit();
        if (page.cascade) |c| s.vtable.disposeCascade(s.context, c);
        for (page.sheets.items()) |sheet| s.vtable.disposeSheet(s.context, sheet);
        page.sheets.deinit(page.memory);
        page.memory.destroy(Page, page);
    }

    /// A sheet read: `address` where it was fetched from, null for one
    /// whose `url()`s are read against the page's address and `<base>`.
    fn addSheet(page: *Page, bytes: []const u8, origin: css.Origin, address: ?[*:0]const u8, media: ?[]const u8) Error!void {
        const s = page.options.styler;
        const sheet = s.vtable.parseSheet(s.context, bytes, origin, address, media) orelse return error.OutOfMemory;
        page.sheets.append(page.memory, sheet) catch |e| {
            s.vtable.disposeSheet(s.context, sheet);
            return e;
        };
    }

    /// The system's sheets, the user's, and the page's in the order of
    /// its tree.
    fn readSheets(page: *Page) Error!void {
        try page.addSheet(look.standard, .user_agent, null, null);
        if (page.document.quirks == sdk_html.HTMLQ_QUIRKS) try page.addSheet(look.quirks, .user_agent, null, null);
        const top = page.document.node;
        var sheet_text: List(u8) = .{};
        defer sheet_text.deinit(page.memory);
        if (page.options.system) |system| {
            if (!look.ownLook(top)) {
                try look.writeSystem(page.memory, &sheet_text, system);
                try page.addSheet(sheet_text.items(), .user_agent, null, null);
                page.in_system_look = true;
            }
        }
        if (page.options.user_sheet) |user| try page.addSheet(user, .user, null, null);
        var at = top.first;
        while (at) |n| : (at = tree.nextInTree(n, top)) {
            if (tree.isHtml(n, .base) and page.base == null) page.base = tree.attributeValue(n, "href");
        }
        at = top.first;
        while (at) |n| : (at = tree.nextInTree(n, top)) {
            if (n.kind != tree.ELEMENT) continue;
            const is_style = tree.isHtml(n, .style) or tree.isNamed(n, tree.NS_SVG, "style");
            if (is_style) {
                if (tree.attributeValue(n, "type")) |t| {
                    if (t.len > 0 and !ascii.eqlIgnoreCase(t, "text/css")) continue;
                }
                sheet_text.clear();
                var child = n.first;
                while (child) |c| : (child = c.next) {
                    if (c.kind == tree.TEXT) try sheet_text.appendSlice(page.memory, c.text.?[0..c.length]);
                }
                try page.addSheet(sheet_text.items(), .author, null, tree.attributeValue(n, "media"));
            } else if (tree.isHtml(n, .link)) {
                try page.linkSheet(n);
            }
        }
    }

    /// A `<link rel="stylesheet">`'s sheet, through the fetch hook; one
    /// that cannot be fetched is passed over.
    fn linkSheet(page: *Page, n: *const Node) Error!void {
        const f = page.options.fetch orelse return;
        const rel = tree.attributeValue(n, "rel") orelse return;
        var stylesheet = false;
        var alternate = false;
        var words = mem.tokenizeAny(u8, rel, " \t\n\r\x0C");
        while (words.next()) |w| {
            if (ascii.eqlIgnoreCase(w, "stylesheet")) stylesheet = true;
            if (ascii.eqlIgnoreCase(w, "alternate")) alternate = true;
        }
        if (!stylesheet or alternate) return;
        if (tree.attributeValue(n, "type")) |t| {
            if (t.len > 0 and !ascii.eqlIgnoreCase(t, "text/css")) return;
        }
        const href = tree.attributeValue(n, "href") orelse return;
        if (href.len == 0) return;
        const bytes = f.fetch(f.context, href, page.base) orelse return;
        defer f.release(f.context, bytes);
        var room: [most_address]u8 = undefined;
        const address = f.resolve(f.context, href, page.base, &room);
        try page.addSheet(bytes, .author, if (address) |a| a.ptr else null, tree.attributeValue(n, "media"));
    }

    /// Styled for a viewport `width` by `height` pixels: the cascade
    /// made, or reset, and the boxes made again.
    fn style(page: *Page, width: u32, height: u32) Error!void {
        const s = page.options.styler;
        var settings = page.options.settings;
        settings.width = @floatFromInt(width);
        settings.height = @floatFromInt(height);
        settings.quirks = page.document.quirks == sdk_html.HTMLQ_QUIRKS;
        if (page.in_system_look) {
            const system = page.options.system.?;
            settings.font_size = system.font_size;
            settings.monospace_size = system.monospace_size;
        }
        // The fonts were opened for the styles about to be given back.
        page.layout.deinit();
        page.layout.faces = .{};
        page.layout.face_list = .{};
        page.root = null;
        page.boxes.deinit();
        page.results.deinit();
        if (page.cascade) |c| {
            s.vtable.reset(s.context, c, &settings);
        } else {
            const c = s.vtable.createCascade(s.context, &settings) orelse return error.OutOfMemory;
            page.cascade = c;
            for (page.sheets.items()) |sheet| {
                if (!s.vtable.addSheet(s.context, c, sheet)) return error.OutOfMemory;
            }
        }
        var b = build_mod.Builder.init(page.memory, &page.boxes, s, page.cascade.?, &settings, page.document.flags & sdk_html.HTMLDF_XML == 0);
        defer b.deinit();
        page.pictures.base = page.base;
        b.pictures = &page.pictures;
        page.root = try b.build(page.document.node);
    }

    /// Styled - the document may have changed since the last time -,
    /// laid out for a viewport `width` by `height` pixels, and painted.
    pub fn layOut(page: *Page, width: u32, height: u32) Error!void {
        page.laid = false;
        page.display.clear();
        errdefer page.display.clear();
        try page.style(width, height);
        const w = @as(i32, @intCast(@min(width, 1 << 20))) * seam.unit;
        const h = @as(i32, @intCast(@min(height, 1 << 20))) * seam.unit;
        page.width = w;
        page.height = h;
        const root = page.root orelse {
            page.laid = true;
            return;
        };
        try flow.layoutRoot(&page.layout, root, w, h);
        page.width = @max(w, root.x + root.width + root.margin[box_mod.right]);
        page.height = @max(h, root.y + root.height + root.margin[box_mod.bottom]);
        var p = paint.Painter{
            .memory = page.memory,
            .layout = &page.layout,
            .list = &page.display,
            .pictures = &page.pictures,
            .viewport_width = w,
            .viewport_height = h,
        };
        // Under the root's background, the canvas is its scheme's
        // `Canvas` (CSS Color Adjust 1): white where the page names no
        // scheme.
        const s = page.options.styler;
        const ground = if (page.cascade) |c| s.vtable.systemColour(s.context, c, root.style, .canvas) else 0xFFFFFFFF;
        try p.page(root, page.width, page.height, ground);
        for (page.display.items()) |item| {
            page.width = @max(page.width, item.x + item.width);
            page.height = @max(page.height, item.y + item.height);
        }
        page.laid = true;
    }

    /// What is at (`x`, `y`) on the page, in 64ths: the innermost
    /// element whose box holds it, the place in the text nearest it on
    /// its line, and the link it is in; null before the page is laid
    /// out.
    pub fn hit(page: *Page, x: i32, y: i32) ?sdk_html.Hit {
        if (!page.laid) return null;
        const root = page.root orelse return null;
        var h = Hitter{ .page = page, .x = x, .y = y };
        h.block(root, root.x, root.y, true);
        const node = h.node orelse return null;
        var out = sdk_html.Hit{ .node = node, .place = .{ .node = h.text, .offset = h.offset } };
        var at: ?*const Node = node;
        while (at) |n| : (at = n.parent) {
            if ((tree.isHtml(n, .a) or tree.isHtml(n, .area)) and tree.attributeValue(n, "href") != null) {
                out.link = n;
                break;
            }
        }
        return out;
    }

    /// The text of the page from `from` to `to` as it reads - its white
    /// space collapsed as it is laid out, a block a line, a `<br>` a
    /// line feed, generated content left out - into `out`. A place with
    /// no node is the page's start for `from` and its end for `to`; the
    /// two may come in either order.
    pub fn text(page: *Page, from: sdk_html.Place, to: sdk_html.Place, out: *List(u8)) Error!void {
        if (!page.laid) return;
        const root = page.root orelse return;
        var t = Texter{ .memory = page.memory, .out = out, .from = from, .to = to };
        if (from.node == null) t.start = 0;
        try t.block(root);
        // The line feed after the last block.
        while (out.len > 0 and out.items()[out.len - 1] == '\n') out.len -= 1;
        var start = t.start orelse t.start_after orelse return out.clear();
        var end = if (to.node == null) out.len else t.end orelse t.end_after orelse out.len;
        start = @min(start, out.len);
        end = @min(end, out.len);
        if (end < start) mem.swap(usize, &start, &end);
        const keep = end - start;
        mem.copyForwards(u8, out.items()[0..keep], out.items()[start..end]);
        out.len = keep;
    }

    /// Where `node` is on the page, as a browser's `getBoundingClientRect`
    /// has it: a block's or an inline block's border box; for an inline
    /// box, every part of it on every line joined, with the blocks that
    /// split it in between; null where it makes no box.
    pub fn nodeBox(page: *const Page, node: *const Node) ?Rect {
        if (!page.laid) return null;
        const root = page.root orelse return null;
        var f = Finder{ .node = node };
        f.visit(root, root.x, root.y);
        return f.found;
    }
};

/// A rectangle on the page, in 64ths.
pub const Rect = struct { x: i32, y: i32, width: i32, height: i32 };

const Finder = struct {
    node: *const Node,
    found: ?Rect = null,
    /// A box of the node's own was found: nothing more is looked for.
    done: bool = false,

    fn add(f: *Finder, r: Rect) void {
        f.found = if (f.found) |g| join(g, r) else r;
    }

    fn visit(f: *Finder, box: *const Box, x: i32, y: i32) void {
        if (f.done) return;
        if (box.pseudo == .none and !box.flags.anonymous and box.node == f.node and (box.kind == .block or box.kind == .inline_block)) {
            f.found = .{ .x = x, .y = y, .width = box.width, .height = box.height };
            f.done = true;
            return;
        }
        if (box.kind == .block and splits(box, f.node)) f.add(.{ .x = x, .y = y, .width = box.width, .height = box.height });
        if (box.lines) |ls| {
            const cx = x + box.border[box_mod.left] + box.padding[box_mod.left];
            const cy = y + box.border[box_mod.top] + box.padding[box_mod.top];
            for (ls.lines) |ln| {
                for (ls.fragments[ln.first..][0..ln.count]) |frag| {
                    const item = ls.items[frag.item];
                    const b = item.box;
                    switch (frag.kind) {
                        .atomic => f.visit(b, x + b.x, y + b.y),
                        .box => if (b.node == f.node and b.pseudo == .none) f.add(.{ .x = cx + frag.x, .y = cy + ln.top + frag.y, .width = frag.width, .height = frag.height }),
                        .text => {},
                    }
                    if (f.done) return;
                }
            }
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) f.visit(c, x + c.x, y + c.y);
            if (f.done) return;
        }
    }
};

/// The element a box is of: an anonymous one's parent's.
fn elementOf(box: *const Box) ?*const Node {
    var at: ?*const Box = box;
    while (at) |b| : (at = b.parent) {
        if (!b.flags.anonymous and b.pseudo == .none) {
            if (b.node) |n| {
                if (n.kind == tree.ELEMENT) return n;
            }
        }
    }
    return null;
}

const Hitter = struct {
    page: *Page,
    x: i32,
    y: i32,
    node: ?*const Node = null,
    text: ?*const Node = null,
    offset: u32 = 0,

    fn inside(h: *const Hitter, x: i32, y: i32, w: i32, height: i32) bool {
        return h.x >= x and h.x < x + w and h.y >= y and h.y < y + height;
    }

    fn block(h: *Hitter, box: *const Box, x: i32, y: i32, root: bool) void {
        if (!root and !h.inside(x, y, box.width, box.height)) return;
        if (elementOf(box)) |n| h.node = n;
        if (box.lines) |ls| return h.lines(box, ls, x, y);
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) h.block(c, x + c.x, y + c.y, false);
        }
    }

    fn lines(h: *Hitter, box: *const Box, ls: *const box_mod.Lines, x: i32, y: i32) void {
        if (ls.lines.len == 0) return;
        const cx = x + box.border[box_mod.left] + box.padding[box_mod.left];
        const cy = y + box.border[box_mod.top] + box.padding[box_mod.top];
        // The line the point is at, or the nearest.
        var ln = ls.lines[0];
        for (ls.lines) |l| {
            if (l.height == 0) continue;
            if (h.y >= cy + l.top) ln = l;
        }
        const frags = ls.fragments[ln.first..][0..ln.count];
        var nearest: ?box_mod.Fragment = null;
        var nearest_end = false;
        for (frags) |f| {
            const item = ls.items[f.item];
            const fx = cx + f.x;
            switch (f.kind) {
                .box => if (h.x >= fx and h.x < fx + f.width) {
                    if (elementOf(item.box)) |n| h.node = n;
                },
                .atomic => {
                    const b = item.box;
                    if (h.inside(x + b.x, y + b.y, b.width, b.height)) return h.block(b, x + b.x, y + b.y, false);
                },
                .text => {
                    if (item.box.pseudo != .none) continue;
                    if (h.x >= fx and h.x < fx + f.width) {
                        nearest = f;
                        nearest_end = false;
                        break;
                    }
                    if (nearest == null or h.x >= fx + f.width) {
                        nearest = f;
                        nearest_end = h.x >= fx + f.width;
                    }
                },
            }
        }
        const f = nearest orelse return;
        const item = ls.items[f.item];
        var at = f.end;
        if (!nearest_end) at = h.offsetIn(ls, item, f, h.x - (cx + f.x));
        h.text = item.box.node;
        h.offset = line.sourceOf(ls.anchors, &item, at);
    }

    /// The character boundary of a text fragment nearest `dx` from its
    /// left.
    fn offsetIn(h: *Hitter, ls: *const box_mod.Lines, item: box_mod.Item, f: box_mod.Fragment, dx: i32) u32 {
        if (dx <= 0) return f.start;
        // A tab: before it in its first half, after it in its second.
        if (f.tab) return if (dx * 2 < f.width) f.start else f.end;
        const fonts = h.page.layout.fonts;
        const face = item.face orelse return f.start;
        var spacing = paint.spacingOf(&h.page.layout, item.box.style);
        spacing.word += f.word_spacing;
        var before: i32 = 0;
        var at = f.start;
        while (at < f.end) {
            var next = at + 1;
            while (next < f.end and ls.text[next] & 0xC0 == 0x80) next += 1;
            const w = fonts.width(face.font, ls.text[f.start..next], spacing);
            if (dx < w) return if (dx - before < w - dx) at else next;
            before = w;
            at = next;
        }
        return f.end;
    }
};

const Texter = struct {
    memory: Memory,
    out: *List(u8),
    from: sdk_html.Place,
    to: sdk_html.Place,
    start: ?usize = null,
    end: ?usize = null,
    /// A place at the end of its node's text: where it is, should no
    /// later part of the node hold it.
    start_after: ?usize = null,
    end_after: ?usize = null,

    fn block(t: *Texter, box: *const Box) Error!void {
        if (box.lines) |ls| {
            for (ls.items) |item| {
                switch (item.kind) {
                    .text => try t.textItem(ls, item),
                    .line_break => if (item.box.pseudo == .none) try t.out.append(t.memory, '\n'),
                    .atomic => try t.block(item.box),
                    .open, .close => {},
                }
            }
            while (t.out.len > 0 and t.out.items()[t.out.len - 1] == ' ') t.out.len -= 1;
            if (box.kind == .block) try t.out.append(t.memory, '\n');
            return;
        }
        var child = box.first;
        while (child) |c| : (child = c.next) {
            if (c.kind == .block) try t.block(c);
        }
    }

    /// A text item's part of the text: as its source reads, its white
    /// space collapsed as it was laid out, its characters as they were
    /// before `text-transform` - which must not change what is copied.
    fn textItem(t: *Texter, ls: *const box_mod.Lines, item: box_mod.Item) Error!void {
        if (item.box.pseudo != .none) return;
        const node = item.box.node;
        const source_end = line.sourceOf(ls.anchors, &item, item.end);
        const from: ?usize = if (t.start == null and t.from.node != null and t.from.node == node and t.from.offset < source_end) @max(t.from.offset, item.source) else null;
        const to: ?usize = if (t.end == null and t.to.node != null and t.to.node == node and t.to.offset < source_end) @max(t.to.offset, item.source) else null;
        var w = line.Walk.of(ls.anchors, &item);
        while (true) {
            if (from) |f| {
                if (t.start == null and w.i >= f) t.start = t.out.len;
            }
            if (to) |e| {
                if (t.end == null and w.i >= e) t.end = t.out.len;
            }
            const step = w.next() orelse break;
            if (step.end == step.start) continue;
            // White space as it was collapsed; a character as its source
            // has it.
            const kept = if (step.space and !step.anchored) ls.text[step.start..step.end] else item.box.text[step.from..step.to];
            try t.out.appendSlice(t.memory, kept);
        }
        if (from != null and t.start == null) t.start = t.out.len;
        if (to != null and t.end == null) t.end = t.out.len;
        // A place at the very end of the node's text.
        if (t.start == null and t.from.node != null and t.from.node == node and t.from.offset >= source_end) t.start_after = t.out.len;
        if (t.end == null and t.to.node != null and t.to.node == node and t.to.offset >= source_end) t.end_after = t.out.len;
    }
};

/// Whether `block` is one that splits an inline box of `node`: one of
/// `node`'s descendants put beside the parts of `node`'s inline box.
fn splits(block: *const Box, node: *const Node) bool {
    const own = block.node orelse return false;
    if (own == node or !tree.isInclusiveAncestor(node, own)) return false;
    const parent = block.parent orelse return false;
    const container = parent.node orelse return false;
    return !tree.isInclusiveAncestor(node, container);
}

fn join(a: Rect, b: Rect) Rect {
    const x0 = @min(a.x, b.x);
    const y0 = @min(a.y, b.y);
    const x1 = @max(a.x + a.width, b.x + b.width);
    const y1 = @max(a.y + a.height, b.y + b.height);
    return .{ .x = x0, .y = y0, .width = x1 - x0, .height = y1 - y0 };
}
