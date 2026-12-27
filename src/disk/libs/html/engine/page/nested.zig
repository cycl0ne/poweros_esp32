// SPDX-License-Identifier: MIT
//! Nested browsing contexts (HTML's §4.8.5 to §4.8.7, §15.6; since
//! 1.75): the documents an `<iframe>` - its `srcdoc`, else its `src` -,
//! an `<object>` or an `<embed>` of an HTML document, and a `<frame>`
//! show, each laid out as a page of its own at the size of its box's
//! content - its own viewport, its own initial containing block, its own
//! scrolling - and drawn there, as Chrome 159 draws them without script.
//!
//! **Fetched and made once**, as a picture is (`pictures.zig`): through
//! the page's fetch hook, the address read against the page's own and
//! its `<base>`, the document read as HTML - as XHTML where its address
//! ends `.xht`, `.xhtml` or `.xml` - and made a page with the page's
//! seams, laid out as the boxes that show it are; kept for the page's
//! life by the element it is of (`Frames`). Its addresses are read
//! against its own address, a `srcdoc` document's against the page's
//! `<base>` (`page.Options.address`). An `iframe` with `loading="lazy"`
//! is fetched once its box comes within Chrome's distance of the view
//! (`lazy_distance`). One that cannot be had shows nothing - an
//! `<object>` its fallback content -, one that names nothing
//! (`about:blank`) nothing either.
//!
//! **Chrome's limits**: no more than `most_frames` frames in a page and
//! all those in it, and an address taken no more than once by the
//! frames a frame is in (Blink's `HTMLFrameOwnerElement::IsURLAllowed`:
//! a page may show itself once, not on and on). Past `most_depth`
//! frames in each other - deeper than Chrome draws on real pages, kept
//! for the 32 KB stacks the library runs on - a frame shows nothing.
//!
//! **Laid out after its page** (`layOutAll`): each frame of a page
//! laid out at the size its box's content has once the page is laid
//! out, the frames in those after them, breadth first - no layout inside
//! another on the stack.
//!
//! **Drawn in its page's display list** (`splice`): where a frame's box
//! draws its content the painter leaves a mark (`paint.FramePending`);
//! once the page is painted, each frame's page is painted into the list
//! there - its items within a clip to the box's content and a group that
//! moves them as far along as the content is, less as far as the frame
//! is scrolled, a 2D translate by whole pixels each drawer draws
//! straight (`fx.drawnStraight`) -, the frames in it after it. Its
//! effects go into the page's own store, so nothing is numbered again.
//! What a frame's page keeps to its viewport (`fixed`) is kept to the
//! frame. Its canvas is transparent - the page under it seen through
//! where it paints nothing -, but where the used colour scheme of the
//! frame's element and of the frame's root are not the same, the root's
//! `Canvas` (CSS Color Adjust 1's §3.2), as Chrome 159 does; its page
//! prefers the scheme its element uses (`light dark` there is dark in a
//! dark element).

const std = @import("std");
const mem = std.mem;
const ascii = std.ascii;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const Memory = memory_mod.Memory;
const List = memory_mod.List;
const tree = @import("../tree.zig");
const scrolling = @import("scrolling.zig");
const flow = @import("flow.zig");
const parse_mod = @import("../parse.zig");
const seam = @import("seam.zig");
const box_mod = @import("box.zig");
const paint = @import("paint.zig");
const fx_mod = @import("fx.zig");
const page_mod = @import("page.zig");
const refresh_mod = @import("refresh.zig");

const Node = tree.Node;
const Box = box_mod.Box;
const Page = page_mod.Page;
const Error = memory_mod.PageError;

/// Blink's `Page::kMaxNumberOfFrames`: the most frames a page and the
/// frames in it hold; past them, a frame shows nothing.
pub const most_frames = 1000;

/// The most frames in each other a frame is shown in; deeper, it shows
/// nothing. Chrome has no such limit but its frames' memory; this one
/// keeps a page's layouts and paintings, which go no deeper on the
/// stack for it, within the 32 KB stack of a program.
pub const most_depth = 16;

/// How near the view, in pixels, a lazy frame's box comes before it is
/// fetched: Chrome 159's `kLazyLoadingDistanceThreshold` for frames on a
/// fast connection.
pub const lazy_distance = 4000;

/// What element a frame is of.
pub const Kind = enum(u8) { iframe, frame, object, embed };

/// Where a frame's document is: none named (`about:blank`), none yet
/// (`lazy`), had, or not to be had.
pub const State = enum(u8) { blank, lazy, loaded, failed };

/// A nested browsing context: its element, and the page its document is
/// made into.
pub const Frame = struct {
    node: *const Node,
    kind: Kind,
    state: State = .blank,
    /// The page it is in.
    owner: *Page,
    /// How many frames it is in, its own page's 1 for a frame of the
    /// page a program made.
    depth: u32,
    doc: ?*tree.Doc = null,
    page: ?*Page = null,
    /// Its address read against its page's - `about:srcdoc` for a
    /// `srcdoc` document -, kept to be read against; empty for none.
    address: []u8 = &.{},
    /// The size of its box's content, in pixels, as the page was last
    /// laid out, less its scroll bars; null where it had no box. And
    /// that box.
    size: ?[2]u32 = null,
    box: ?*Box = null,
    /// Where that content was put on its page, in 64ths, as it was last
    /// painted (`splice`): what a point on it is found in its page by.
    corner: [2]i32 = .{ 0, 0 },
    /// The effects of the page it was last painted into that move it:
    /// the group that moves its page into its box, and those that keep
    /// what is fixed in its page where it is (`splice`) - set again as
    /// it is scrolled (`scrolled`).
    group: ?u32 = null,
    fixed: [2]u32 = .{ 0, 0 },
    /// The page it was last painted into, whose effects those are.
    painted_in: ?*Page = null,
    /// Its document lets the page it is in size it by its content
    /// (`<meta name="responsive-embedded-sizing">`, CSS Sizing 4's
    /// `frame-sizing`).
    responsive: bool = false,
    /// Its natural width and height, in 64ths, where its box's
    /// `frame-sizing` takes them from its content (`measure`); null
    /// along a side it does not. And the size, in pixels, its page was
    /// measured at: its box's initial containing block, the side it is
    /// sized along its default (300 by 150).
    natural: [2]?i32 = .{ null, null },
    measured_at: ?[2]u32 = null,
    /// Where a link followed in it, or in a frame that targets it, went
    /// (`navigate`): shown instead of what its element names; empty
    /// for none. And whether its page is to be scrolled to the place it
    /// names once laid out.
    navigated: []u8 = &.{},
    to_place: bool = false,
    /// Its document's `<meta http-equiv=refresh>` (`refresh.of`): the
    /// page's time it is due at, null for none; and where it goes - read
    /// against its document's address -, empty for its document again.
    refresh_at: ?f64 = null,
    refresh_to: []u8 = &.{},
    /// Whether its element's used colour scheme was dark as its page was
    /// last laid out (`sizeFrames`): the scheme its page prefers; null
    /// before.
    prefers_dark: ?bool = null,
};

/// The frames a page holds, by their elements, for its life.
pub const Frames = struct {
    list: List(*Frame) = .{},
    /// Of a page a program made: how many frames it and every frame in it
    /// hold (`most_frames`).
    total: u32 = 0,
    /// Of a page a program made: the documents its frames showed that
    /// held an element the program gave `:hover`, `:active` or the focus
    /// as they went elsewhere - kept, not their pages, so that the
    /// element the program still holds is there to be asked of (and
    /// found none of its pages': `pageOf`) -, given back with the page.
    retired: List(*tree.Doc) = .{},
    /// It is being given back: its frames' documents with it.
    closing: bool = false,

    pub fn of(fs: *const Frames, node: *const Node) ?*Frame {
        for (fs.list.items()) |f| {
            if (f.node == node) return f;
        }
        return null;
    }

    pub fn deinit(fs: *Frames, memory: Memory) void {
        fs.closing = true;
        for (fs.list.items()) |f| forget(memory, f);
        for (fs.list.items()) |f| {
            // No longer among those its page a program made holds
            // (`most_frames`): a frame that goes elsewhere again and
            // again makes no more of them.
            const top = topOf(f.owner);
            top.nested.total -|= 1;
            memory.free(u8, f.navigated);
            memory.destroy(Frame, f);
        }
        fs.list.deinit(memory);
        for (fs.retired.items()) |d| d.destroy();
        fs.retired.deinit(memory);
        fs.* = .{};
    }
};

/// What a frame holds given back: its page and its document - the
/// document kept by the page a program made where the program may still
/// hold one of its elements (`held`), till that page goes.
fn forget(memory: Memory, f: *Frame) void {
    var keep = false;
    if (f.page) |p| {
        const top = topOf(f.owner);
        keep = !top.nested.closing and held(p);
        p.destroy();
    }
    f.page = null;
    if (f.doc) |d| {
        const top = topOf(f.owner);
        if (keep) top.nested.retired.append(memory, d) catch {
            keep = false;
        };
        if (!keep) d.destroy();
    }
    f.doc = null;
    memory.free(u8, f.address);
    f.address = &.{};
    memory.free(u8, f.refresh_to);
    f.refresh_to = &.{};
    f.refresh_at = null;
    f.size = null;
    f.box = null;
    f.group = null;
    f.painted_in = null;
}

/// Whether the program may hold an element of `page`'s document or of
/// its frames': one it gave `:hover`, `:active` or the focus.
fn held(page: *const Page) bool {
    const u = page.user;
    if (u.hover != null or u.active != null or u.focus != null) return true;
    for (page.nested.list.items()) |f| {
        if (f.page) |inner| if (held(inner)) return true;
    }
    return false;
}

/// The page a program made that `page` is in, itself for one of its
/// own.
pub fn topOf(page: *Page) *Page {
    var p = page;
    while (p.holder) |f| p = f.owner;
    return p;
}

/// The element's frame, made the first time it is asked - its document
/// fetched now, unless it waits to come near the view (`loading=lazy`) -;
/// null where it is none: an `<object>` or an `<embed>` that names no
/// HTML document, a frame in too many others.
pub fn obtain(owner: *Page, node: *const Node, kind: Kind) Error!?*Frame {
    if (owner.nested.of(node)) |f| return f;
    const depth: u32 = if (owner.holder) |h| h.depth + 1 else 1;
    const top = topOf(owner);
    if (depth > most_depth or top.nested.total >= most_frames) return null;
    const memory = owner.memory;
    const f = memory.create(Frame) orelse return error.OutOfMemory;
    f.* = .{ .node = node, .kind = kind, .owner = owner, .depth = depth };
    owner.nested.list.append(memory, f) catch |e| {
        memory.destroy(Frame, f);
        return e;
    };
    top.nested.total += 1;
    if (kind == .iframe and lazyAsked(node)) {
        f.state = .lazy;
        return f;
    }
    try load(f);
    return f;
}

/// Whether an iframe waits to come near the view (`loading="lazy"`); a
/// `srcdoc` one too, as Chrome waits.
fn lazyAsked(node: *const Node) bool {
    const v = tree.attributeValue(node, "loading") orelse return false;
    return ascii.eqlIgnoreCase(v, "lazy");
}

/// What a frame's element names: its `srcdoc`'s text for an iframe with
/// one, else the address of its `src` (`data` for an object), trimmed;
/// null for none.
const Source = union(enum) { text: []const u8, address: []const u8 };

fn sourceOf(f: *const Frame) ?Source {
    if (f.navigated.len > 0) return .{ .address = f.navigated };
    if (f.kind == .iframe) if (tree.attributeValue(f.node, "srcdoc")) |t| return .{ .text = t };
    const given = tree.attributeValue(f.node, if (f.kind == .object) "data" else "src") orelse return null;
    const address = mem.trim(u8, given, " \t\n\r\x0C");
    if (address.len == 0) return null;
    if (ascii.eqlIgnoreCase(address, "about:blank")) return null;
    return .{ .address = address };
}

/// Whether the address names an XHTML document, by its extension.
fn isXml(address: []const u8) bool {
    var end = address.len;
    if (mem.indexOfAny(u8, address, "?#")) |i| end = i;
    const path = address[0..end];
    for ([_][]const u8{ ".xht", ".xhtml", ".xml" }) |ext| {
        if (path.len >= ext.len and ascii.eqlIgnoreCase(path[path.len - ext.len ..], ext)) return true;
    }
    return false;
}

/// The address without its fragment.
fn withoutFragment(address: []const u8) []const u8 {
    return if (mem.indexOfScalar(u8, address, '#')) |i| address[0..i] else address;
}

/// Whether a frame of `owner` may show `address` (Blink's
/// `IsURLAllowed`): the frames it is in, and the page they are in, show
/// it once at most.
fn allowed(owner: *Page, address: []const u8) bool {
    const want = withoutFragment(address);
    var seen: u32 = 0;
    var p: ?*Page = owner;
    while (p) |at| {
        const own: []const u8 = if (at.holder) |h| h.address else if (at.document.address) |a| mem.span(a) else "";
        if (own.len > 0 and mem.eql(u8, withoutFragment(own), want)) {
            seen += 1;
            if (seen > 1) return false;
        }
        p = if (at.holder) |h| h.owner else null;
    }
    return true;
}

/// A frame's document fetched, read and made a page; `failed` where it
/// cannot be had, `blank` where it names none.
pub fn load(f: *Frame) Error!void {
    const owner = f.owner;
    const memory = owner.memory;
    forget(memory, f);
    f.state = .blank;
    const source = sourceOf(f) orelse return;
    f.state = .failed;
    var bytes: []const u8 = undefined;
    var owned: ?[]const u8 = null;
    const fetch = owner.options.fetch;
    defer if (owned) |o| fetch.?.release(fetch.?.context, o);
    var xml = false;
    switch (source) {
        .text => |t| {
            bytes = t;
            f.address = memory.alloc(u8, "about:srcdoc".len) orelse return error.OutOfMemory;
            @memcpy(f.address, "about:srcdoc");
        },
        .address => |a| {
            const fe = fetch orelse return;
            var room: [page_mod.most_address]u8 = undefined;
            const resolved = fe.resolve(fe.context, a, owner.base, &room) orelse return;
            if (!allowed(owner, resolved)) return;
            const had = fe.fetch(fe.context, a, owner.base) orelse return;
            owned = had;
            bytes = had;
            // Its place kept where the hook's reading leaves it out.
            const place: []const u8 = if (mem.indexOfScalar(u8, resolved, '#') == null) (if (mem.indexOfScalar(u8, a, '#')) |hash| a[hash..] else "") else "";
            f.address = memory.alloc(u8, resolved.len + place.len) orelse return error.OutOfMemory;
            @memcpy(f.address[0..resolved.len], resolved);
            @memcpy(f.address[resolved.len..], place);
            xml = isXml(resolved) or typeIsXml(f.node);
            // Scrolled to the place it names once laid out.
            f.to_place = mem.indexOfScalar(u8, f.address, '#') != null;
        },
    }
    // A picture or a text shown as Chrome shows one in a frame: in a
    // document it makes of it (`madeOf`).
    var made: List(u8) = .{};
    defer made.deinit(memory);
    var picture = false;
    switch (source) {
        .address => switch (sniff(f.address, bytes, f.node)) {
            .image => {
                try madeOf(memory, &made, .image, f.address);
                bytes = made.items();
                xml = false;
                picture = true;
            },
            .text => {
                try madeOf(memory, &made, .text, bytes);
                bytes = made.items();
                xml = false;
            },
            .document => {},
        },
        .text => {},
    }
    // A `srcdoc` document never in quirks mode.
    const parsed = parse_mod.parse(memory, bytes, .{ .address = f.address, .xml = xml, .srcdoc = source == .text }) catch return error.OutOfMemory;
    f.doc = parsed.doc;
    var options = owner.options;
    // A `srcdoc` document's addresses are read against its page's
    // `<base>` - none, the page's own address -; any other's against its
    // own.
    options.address = switch (source) {
        .text => owner.base,
        .address => f.address,
    };
    // The scheme its element uses preferred, where its box is known
    // (`sizeFrames` sets it again as its page is laid out).
    if (f.prefers_dark) |dark| options.settings.dark = dark;
    // A picture's document: its SVG document fetches what it names in
    // other files, as Chrome 159's in a frame (since 1.79); a frame's
    // page's own pictures never do.
    options.picture_document = picture;
    // The system's sheets of HTML and SVG its page a program made read,
    // not read again: they are the same for each frame.
    const top = topOf(owner);
    if (top.sheets.len >= 2 and top.borrowed_sheets == 0) options.ua_sheets = .{ top.sheets.items()[0], top.sheets.items()[1] };
    // Its films and sounds are not played: posters and controls standing.
    options.media = null;
    options.media_hooks = null;
    // The system's look for a page with none only where its page is in
    // it: in a page with a look of its own, the standard's defaults, as a
    // browser shows it.
    if (!owner.in_system_look) options.system = null;
    const page = try Page.create(memory, &parsed.doc.public, options);
    page.holder = f;
    f.page = page;
    f.responsive = responsiveAsked(parsed.doc.public.node, originOf(holderAddress(f.owner)));
    f.state = .loaded;
    try scheduleRefresh(f, page, parsed.doc.public.node);
}

/// A frame's document's `<meta http-equiv=refresh>` (`refresh.of`) made
/// due at the page's time it asks, as Chrome 159 follows one in a frame:
/// the frame shows its document again, or where it names - read against
/// the document's address and `<base>` -, that many seconds from when it
/// is loaded (`refreshDue`). None in a sandboxed iframe that does not
/// allow scripts (HTML's sandboxed automatic features flag), none that
/// names an address that cannot be read, none where the page tells no
/// time (`page.Options.seconds`).
fn scheduleRefresh(f: *Frame, page: *Page, top_node: *const Node) Error!void {
    const owner = f.owner;
    if (owner.options.seconds == null) return;
    if (f.kind == .iframe) if (tree.attributeValue(f.node, "sandbox")) |tokens| {
        var it = mem.tokenizeAny(u8, tokens, " \t\n\r\x0C");
        const scripts = while (it.next()) |t| {
            if (ascii.eqlIgnoreCase(t, "allow-scripts")) break true;
        } else false;
        if (!scripts) return;
    };
    const asked = refresh_mod.of(top_node) orelse return;
    const memory = owner.memory;
    if (asked.address) |a| {
        const fe = owner.options.fetch orelse return;
        // Not on the stack, with `load`'s own: room for the address read.
        const room = memory.alloc(u8, page_mod.most_address) orelse return error.OutOfMemory;
        defer memory.free(u8, room);
        // Against its `<base>`, read against its own address, else that
        // address; a `srcdoc` document's against its page's `<base>`.
        const base: ?[]const u8 = page.base orelse page.options.address;
        const resolved = fe.resolve(fe.context, a, base, room) orelse return;
        const kept = memory.alloc(u8, resolved.len) orelse return error.OutOfMemory;
        @memcpy(kept, resolved);
        f.refresh_to = kept;
    }
    f.refresh_at = topOf(owner).clockNow() + @as(f64, @floatFromInt(asked.seconds));
}

/// The frames of `top` and of the frames in it whose refresh is due at
/// `now` shown anew (`scheduleRefresh`): their documents again, or where
/// they name. Whether any was; and in `wait` the page's time till the
/// next is due, null for none.
pub fn refreshDue(top: *Page, now: f64, wait: *?f64) Error!bool {
    var any = false;
    // One at a time, each found from the top again: showing one gives
    // back the frames in it.
    var rounds: u32 = 0;
    while (rounds < 64) : (rounds += 1) {
        const f = dueIn(top, now) orelse break;
        f.refresh_at = null;
        const to = f.refresh_to;
        f.refresh_to = &.{};
        defer top.memory.free(u8, to);
        top.display.clear();
        top.fx.clear();
        if (to.len == 0) try load(f) else try navigate(top, f, to);
        any = true;
    }
    wait.* = soonest(top, now);
    return any;
}

/// The first frame of `top`'s, or of a frame in it, whose refresh is due
/// at `now`; null for none.
fn dueIn(top: *Page, now: f64) ?*Frame {
    var stack: [most_depth + 1]*Page = undefined;
    var iters: [most_depth + 1]usize = @splat(0);
    var n: usize = 1;
    stack[0] = top;
    while (n > 0) {
        const p = stack[n - 1];
        const at = iters[n - 1];
        if (at >= p.nested.list.len) {
            n -= 1;
            continue;
        }
        iters[n - 1] += 1;
        const f = p.nested.list.items()[at];
        if (f.refresh_at) |t| if (t <= now) return f;
        const inner = f.page orelse continue;
        if (n < stack.len) {
            stack[n] = inner;
            iters[n] = 0;
            n += 1;
        }
    }
    return null;
}

/// How long from `now` till the next refresh of a frame of `top`'s is
/// due; null for none.
fn soonest(top: *Page, now: f64) ?f64 {
    var best: ?f64 = null;
    var stack: [most_depth + 1]*Page = undefined;
    var iters: [most_depth + 1]usize = @splat(0);
    var n: usize = 1;
    stack[0] = top;
    while (n > 0) {
        const p = stack[n - 1];
        const at = iters[n - 1];
        if (at >= p.nested.list.len) {
            n -= 1;
            continue;
        }
        iters[n - 1] += 1;
        const f = p.nested.list.items()[at];
        if (f.refresh_at) |t| {
            const d = @max(0, t - now);
            if (best == null or d < best.?) best = d;
        }
        const inner = f.page orelse continue;
        if (n < stack.len) {
            stack[n] = inner;
            iters[n] = 0;
            n += 1;
        }
    }
    return best;
}

/// What a frame's bytes are: a picture - by their first bytes, or an SVG
/// file's address -, a text - by the address's extension -, else a
/// document.
const Sniffed = enum { document, image, text };

fn sniff(address: []const u8, bytes: []const u8, node: *const Node) Sniffed {
    _ = node;
    const sigs = [_][]const u8{ "\xFF\xD8\xFF", "\x89PNG", "GIF87a", "GIF89a", "BM", "\x00\x00\x01\x00" };
    for (sigs) |sig| if (mem.startsWith(u8, bytes, sig)) return .image;
    if (bytes.len >= 12 and mem.eql(u8, bytes[0..4], "RIFF") and mem.eql(u8, bytes[8..12], "WEBP")) return .image;
    if (bytes.len >= 12 and mem.eql(u8, bytes[4..8], "ftyp") and (mem.eql(u8, bytes[8..12], "avif") or mem.eql(u8, bytes[8..12], "avis"))) return .image;
    var end = address.len;
    if (mem.indexOfAny(u8, address, "?#")) |i| end = i;
    const path = address[0..end];
    const dot = mem.lastIndexOfScalar(u8, path, '.') orelse return .document;
    if (mem.indexOfScalar(u8, path[dot..], '/') != null) return .document;
    const ext = path[dot + 1 ..];
    for ([_][]const u8{ "svg", "svgz" }) |e| if (ascii.eqlIgnoreCase(ext, e)) return .image;
    for ([_][]const u8{ "txt", "text", "log", "csv", "css", "js", "mjs", "json", "md" }) |e| if (ascii.eqlIgnoreCase(ext, e)) return .text;
    return .document;
}

/// The document Chrome 159 makes of a picture shown in a frame (its
/// `ImageDocument` of a frame not the main one: the picture at its top
/// left, standing as its Exif says, the page without margins) or of a
/// text (its `TextDocument`: the text as it is in a `<pre>` whose lines
/// wrap - monospace of 13 pixels, the page's margins -, in the light or
/// the dark scheme as its frame's element prefers, by a `<meta
/// name=color-scheme>` of `light dark`, in no quirks mode).
fn madeOf(memory: Memory, out: *List(u8), kind: Sniffed, what: []const u8) Error!void {
    switch (kind) {
        .image => {
            try out.appendSlice(memory, "<!DOCTYPE html><html style=\"height: 100%;\"><head><meta name=\"viewport\" content=\"width=device-width, minimum-scale=0.1\"></head><body style=\"margin: 0px; height: 100%;\"><img style=\"display: block;-webkit-user-select: none;\" src=\"");
            try escaped(memory, out, what);
            try out.appendSlice(memory, "\"></body></html>");
        },
        .text => {
            try out.appendSlice(memory, "<!DOCTYPE html><html><head><meta name=\"color-scheme\" content=\"light dark\"></head><body><pre style=\"word-wrap: break-word; white-space: pre-wrap;\">");
            try escaped(memory, out, what);
            try out.appendSlice(memory, "</pre></body></html>");
        },
        .document => {},
    }
}

/// `text` written into HTML: its `&`, `<`, `>` and `"` as references.
fn escaped(memory: Memory, out: *List(u8), text: []const u8) Error!void {
    for (text) |c| switch (c) {
        '&' => try out.appendSlice(memory, "&amp;"),
        '<' => try out.appendSlice(memory, "&lt;"),
        '>' => try out.appendSlice(memory, "&gt;"),
        '"' => try out.appendSlice(memory, "&quot;"),
        else => try out.append(memory, c),
    };
}

/// Whether an `<object>`'s or an `<embed>`'s `type` names XHTML.
fn typeIsXml(node: *const Node) bool {
    const t = tree.attributeValue(node, "type") orelse return false;
    return ascii.eqlIgnoreCase(mem.trim(u8, t, " \t"), "application/xhtml+xml");
}

/// Whether a `type` names an HTML document, which an `<object>` or an
/// `<embed>` shows in a frame.
pub fn isDocumentType(t: []const u8) bool {
    const bare = mem.trim(u8, if (mem.indexOfScalar(u8, t, ';')) |i| t[0..i] else t, " \t\n\r\x0C");
    return ascii.eqlIgnoreCase(bare, "text/html") or ascii.eqlIgnoreCase(bare, "application/xhtml+xml");
}

/// Whether an address names an HTML document by its extension: an
/// `<object>` or `<embed>` with no `type` whose picture cannot be had
/// shows it in a frame.
pub fn looksLikeDocument(address: []const u8) bool {
    var end = address.len;
    if (mem.indexOfAny(u8, address, "?#")) |i| end = i;
    const path = address[0..end];
    for ([_][]const u8{ ".html", ".htm", ".xht", ".xhtml", ".shtml", ".php", ".asp", ".aspx", ".jsp" }) |ext| {
        if (path.len >= ext.len and ascii.eqlIgnoreCase(path[path.len - ext.len ..], ext)) return true;
    }
    return false;
}

/// Whether a document lets the page it is in size it by its content: a
/// `<meta name="responsive-embedded-sizing">` in its `<head>` as it was
/// parsed whose `content` allows the page's origin - `allow-origins=`
/// `*` or that origin among those it lists -, as Chrome 159 reads it
/// (CSS Sizing 4's responsive iframes): one in its body does not.
fn responsiveAsked(top: *const Node, origin: []const u8) bool {
    const html = childNamed(top, .html) orelse return false;
    const head = childNamed(html, .head) orelse return false;
    var at = head.first;
    while (at) |n| : (at = n.next) {
        if (!tree.isHtml(n, .meta)) continue;
        const name = tree.attributeValue(n, "name") orelse continue;
        if (!ascii.eqlIgnoreCase(mem.trim(u8, name, " \t\n\r\x0C"), "responsive-embedded-sizing")) continue;
        const content = tree.attributeValue(n, "content") orelse continue;
        var parts = mem.tokenizeAny(u8, content, ",;");
        while (parts.next()) |part| {
            const p = mem.trim(u8, part, " \t\n\r\x0C");
            const eq = mem.indexOfScalar(u8, p, '=') orelse continue;
            if (!ascii.eqlIgnoreCase(mem.trim(u8, p[0..eq], " \t"), "allow-origins")) continue;
            var origins = mem.tokenizeAny(u8, p[eq + 1 ..], " \t\n\r\x0C");
            while (origins.next()) |o| {
                const one = mem.trim(u8, o, "\"'");
                if (mem.eql(u8, one, "*") or (origin.len > 0 and ascii.eqlIgnoreCase(mem.trimEnd(u8, one, "/"), origin))) return true;
            }
        }
    }
    return false;
}

/// `node`'s first child that is HTML's element `tag`.
fn childNamed(node: *const Node, tag: tree.Tag) ?*const Node {
    var at = node.first;
    while (at) |n| : (at = n.next) {
        if (tree.isHtml(n, tag)) return n;
    }
    return null;
}

/// The address of the page a frame of `owner` is in: its own frame's,
/// else its document's; empty for none.
fn holderAddress(owner: *const Page) []const u8 {
    if (owner.holder) |h| return h.address;
    return owner.options.address orelse "";
}

/// An address's origin as written: its scheme, host and port, up to
/// the first `/` past its `//`; empty for one without.
fn originOf(address: []const u8) []const u8 {
    const sep = mem.indexOf(u8, address, "://") orelse return "";
    const rest = address[sep + 3 ..];
    const end = mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    return address[0 .. sep + 3 + end];
}

// --- laid out ----------------------------------------------------------------------------

/// The frames of `page` and of every frame in it laid out, breadth
/// first, each at the size of its box's content as its page was laid
/// out (`sizeOf`); a page whose frames' sizes did not change is not
/// laid out again. A lazy frame's document is fetched here once its box
/// comes near the view (`splice` finds where it is).
pub fn layOutAll(page: *Page) Error!bool {
    if (page.nested.list.len == 0) return false;
    var top_changed = false;
    const memory = page.memory;
    var queue: List(*Page) = .{};
    defer queue.deinit(memory);
    try queue.append(memory, page);
    var i: usize = 0;
    while (i < queue.len) : (i += 1) {
        const p = queue.items()[i];
        if (p.nested.list.len == 0) continue;
        for (p.nested.list.items()) |f| {
            f.size = null;
            f.box = null;
        }
        if (p.root) |root| sizeFrames(p, root);
        var changed = false;
        for (p.nested.list.items()) |f| {
            if (f.size == null) continue;
            const inner = f.page orelse continue;
            if (try measure(p, f, inner)) changed = true;
        }
        // A frame sized by its content whose natural size is new: its
        // page laid out again - the page a program made by the caller -,
        // its frames sized again.
        if (changed and p != page) {
            if (p.viewport) |v| try p.layOut(v[0], v[1]);
            for (p.nested.list.items()) |f| {
                f.size = null;
                f.box = null;
            }
            if (p.root) |root| sizeFrames(p, root);
        } else if (changed) top_changed = true;
        for (p.nested.list.items()) |f| {
            if (f.size == null) continue;
            const inner = f.page orelse continue;
            try layOutFrame(p, f, inner);
            try queue.append(memory, inner);
        }
    }
    return top_changed;
}

/// A frame's natural size where its box's `frame-sizing` takes a side
/// from its content - an `<iframe>`'s whose document allows it
/// (`responsiveAsked`), where the page's css.library keeps the property
/// (`page.Options.frame_sizing`): its page laid out in its initial
/// containing block - its box's content, but 300 by 150 along the side
/// it is sized along (CSS Sizing 4's responsive iframes) - and measured
/// there, as far as its content reaches that way; once for each such
/// size. Whether it changed.
fn measure(owner: *Page, f: *Frame, inner: *Page) Error!bool {
    var sides = [2]bool{ false, false };
    if (f.box) |box| if (f.kind == .iframe and f.responsive and owner.options.frame_sizing) {
        const vertical = box_mod.Frame.of(box.style.text.writing_mode).vertical();
        switch (box.style.layout.frame_sizing) {
            .auto => {},
            .content_width => sides[0] = true,
            .content_height => sides[1] = true,
            .content_block_size => sides[if (vertical) 0 else 1] = true,
            .content_inline_size => sides[if (vertical) 1 else 0] = true,
        }
    };
    if (!sides[0] and !sides[1]) {
        const had = f.natural[0] != null or f.natural[1] != null;
        f.natural = .{ null, null };
        f.measured_at = null;
        return had;
    }
    const whole = f.size.?;
    const at = [2]u32{ if (sides[0]) 300 else whole[0], if (sides[1]) 150 else whole[1] };
    if (f.measured_at) |m| if (m[0] == at[0] and m[1] == at[1]) return false;
    try layOutAt(inner, at);
    // As far as what it holds reaches, less the viewport it is at least.
    var reach = [2]i32{ inner.width, inner.height };
    if (inner.root) |r| {
        if (reach[0] <= @as(i32, @intCast(at[0])) * seam.unit) reach[0] = r.x +| r.width +| r.margin[box_mod.right];
        if (reach[1] <= @as(i32, @intCast(at[1])) * seam.unit) reach[1] = r.y +| r.height +| r.margin[box_mod.bottom];
    }
    const was = f.natural;
    f.natural = .{ if (sides[0]) reach[0] else null, if (sides[1]) reach[1] else null };
    f.measured_at = at;
    return !std.meta.eql(was, f.natural);
}

/// The size of the content of each frame's box in `box` and what it
/// holds, in whole pixels, kept in its frame.
fn sizeFrames(page: *Page, root: *const Box) void {
    var at: ?*const Box = root;
    while (at) |b| {
        if (b.nested) |f| if (f.owner == page) {
            f.size = .{ pixelsOf(b.contentWidth()), pixelsOf(b.contentHeight()) };
            f.box = @constCast(b);
            // Its page prefers the scheme its element uses, as Chrome's
            // frames do: styled again where that changed.
            const dark = usedDark(b.style, page.options.settings.dark);
            f.prefers_dark = dark;
            if (f.page) |inner| if (inner.options.settings.dark != dark) {
                inner.options.settings.dark = dark;
                inner.laid = false;
            };
        };
        // The next box in the tree's order: its first child, else the
        // next of it or of the nearest box it is in that has one.
        if (b.first != null and !b.flags.skipped) {
            at = b.first;
            continue;
        }
        var up: ?*const Box = b;
        at = null;
        while (up) |u| : (up = u.parent) {
            if (u == root) break;
            if (u.next) |n| {
                at = n;
                break;
            }
        }
    }
}

/// Chrome's scroll bars' thickness, in pixels, a frame's as any box's.
const bar = 15;

/// A frame's page laid out in its box's content: at all of it, then -
/// where what it holds goes past that and its frame scrolls - less a
/// vertical bar, and less a horizontal one where it still goes past that
/// way, as Blink lays out a frame whose viewport's bars come with its
/// content (`overflow: auto`); its box then given the bars as a scroll
/// container's (`Box.scroll`): drawn, found by a point and scrolled as
/// one's, how far as far as its page is.
fn layOutFrame(owner: *Page, f: *Frame, inner: *Page) Error!void {
    try layOutFrameAt(owner, f, inner);
    // Shown at a place a link named: scrolled there once laid out.
    if (f.to_place and inner.laid) {
        f.to_place = false;
        if (mem.indexOfScalar(u8, f.address, '#')) |hash| try toPlace(f, inner, f.address[hash + 1 ..]);
    }
}

fn layOutFrameAt(owner: *Page, f: *Frame, inner: *Page) Error!void {
    const whole = f.size.?;
    var size = whole;
    // Its page styled and laid out first: what its viewport's `overflow`
    // is - its root's or its body's - is known then.
    if (!inner.laid) try layOutAt(inner, size);
    const laid = try barsLaidOut(inner, size, scrollsAlong(f, inner));
    size = laid.size;
    const thick = laid.thick[0];
    const thick_h = laid.thick[1];
    const bars = laid.bars;
    f.size = size;
    const box = f.box orelse return;
    if (!bars[0] and !bars[1]) {
        box.scroll = null;
        return;
    }
    const s = owner.results.create(box_mod.Scroll) orelse return error.OutOfMemory;
    s.* = .{
        .x = inner.view[0],
        .y = inner.view[1],
        .width = inner.width,
        .height = inner.height,
        .bar_v = if (bars[1]) @as(i32, @intCast(thick)) * seam.unit else 0,
        .bar_h = if (bars[0]) @as(i32, @intCast(thick_h)) * seam.unit else 0,
        .along_x = bars[0],
        .along_y = bars[1],
    };
    box.scroll = s;
}

/// A page laid out in a viewport with bars (`barsLaidOut`): the size it
/// was laid out at, in pixels; whether it has a horizontal bar [0] and
/// a vertical one [1]; how thick the vertical one is [0] and the
/// horizontal one [1].
pub const Bars = struct { size: [2]u32, bars: [2]bool, thick: [2]u32 };

/// A page laid out by itself in a viewport `width` by `height` pixels
/// as Chrome lays out its top page - as a frame's page is
/// (`barsLaidOut`) -, less the viewport's bars its `overflow: scroll`
/// gives it; none for more than it holds (`auto`): what web-platform
/// tests' screenshots have (r41's review: for htmlcompare, which draws
/// them).
pub fn layOutTop(page: *Page, width: u32, height: u32) Error!Bars {
    try page.layOut(width, height);
    const none = Bars{ .size = .{ width, height }, .bars = .{ false, false }, .thick = .{ bar, bar } };
    const root = page.root orelse return none;
    const st = viewportStyle(root);
    if (st.box.overflow_x != .scroll and st.box.overflow_y != .scroll) return none;
    return barsLaidOut(page, .{ width, height }, .{ false, false });
}

/// A frame's page, laid out at `whole`, laid out again less its bars
/// where it has them: those its viewport's `overflow: scroll` gives it,
/// and - where it scrolls that way (`scrolls`) - those what it holds
/// needs once it is laid out less the others.
fn barsLaidOut(inner: *Page, whole: [2]u32, scrolls: [2]bool) Error!Bars {
    var size = whole;
    // Its bars as thick as its root's `scrollbar-width` makes the
    // viewport's: Chrome's 15 pixels, 10 thin, none - as its bars'
    // parts' styles make them where it has them, each its own
    // (`custom_bars`, since 1.79): none where they are not shown, the
    // page still scrolled.
    const thick: u32 = if (inner.root) |r| @intCast(@divTrunc(flow.barThicknessOf(r, true), seam.unit)) else bar;
    const thick_h: u32 = if (inner.root) |r| @intCast(@divTrunc(flow.barThicknessOf(r, false), seam.unit)) else bar;
    // `overflow: scroll`: the bar whether or not there is more.
    const always = if (inner.root) |r| [2]bool{ viewportStyle(r).box.overflow_x == .scroll, viewportStyle(r).box.overflow_y == .scroll } else [2]bool{ false, false };
    if (always[1] and size[0] > thick) size[0] -= thick;
    if (always[0] and size[1] > thick_h) size[1] -= thick_h;
    try layOutAt(inner, size);
    var bars = always;
    if (scrolls[1] and !bars[1] and inner.height > @as(i32, @intCast(size[1])) * seam.unit and size[0] > thick) {
        bars[1] = true;
        size[0] -= thick;
        try layOutAt(inner, size);
    }
    if (scrolls[0] and !bars[0] and inner.width > @as(i32, @intCast(size[0])) * seam.unit and size[1] > thick_h) {
        bars[0] = true;
        size[1] -= thick_h;
        try layOutAt(inner, size);
        if (scrolls[1] and !bars[1] and inner.height > @as(i32, @intCast(size[1])) * seam.unit and size[0] > thick) {
            bars[1] = true;
            size[0] -= thick;
            try layOutAt(inner, size);
        }
    }
    return .{ .size = size, .bars = bars, .thick = .{ thick, thick_h } };
}

fn layOutAt(inner: *Page, size: [2]u32) Error!void {
    const same = if (inner.viewport) |v| v[0] == size[0] and v[1] == size[1] else false;
    // A link of it visited since (`Page.visitedAgain`, 1.78) too.
    if (!same or !inner.laid or inner.visited_changed) {
        try inner.layOut(size[0], size[1]);
        widen(inner);
    }
}

/// A frame's page as large as what its boxes reach - which a page drawn
/// alone takes from its display list, and a frame's is drawn in its
/// holder's -: what its frame scrolls over.
fn widen(inner: *Page) void {
    const root = inner.root orelse return;
    const reach = flow.overflowOf(root, 0);
    inner.width = @max(inner.width, root.x +| root.border[box_mod.left] +| reach[0]);
    inner.height = @max(inner.height, root.y +| root.border[box_mod.top] +| reach[1]);
}

/// Whether a frame scrolls across and down: not where its element says
/// it does not (`scrolling="no"`, HTML's §16 for `iframe` and `frame`),
/// nor where its page's viewport's `overflow` - its root's, else its
/// body's - is `hidden` or `clip` that way.
fn scrollsAlong(f: *const Frame, inner: *const Page) [2]bool {
    if (f.kind == .iframe or f.kind == .frame) if (tree.attributeValue(f.node, "scrolling")) |v| {
        if (ascii.eqlIgnoreCase(v, "no") or ascii.eqlIgnoreCase(v, "off") or ascii.eqlIgnoreCase(v, "noscroll")) return .{ false, false };
    };
    const root = inner.root orelse return .{ true, true };
    const st = viewportStyle(root);
    return .{ hiddenNot(st.box.overflow_x), hiddenNot(st.box.overflow_y) };
}

/// The style the viewport's `overflow` is taken from: the root's, else
/// its body's where the root's is `visible` (CSS Overflow 3's 3.3).
fn viewportStyle(root: *const Box) *const css.Style {
    var st = root.style;
    // Not the body's where the root or the body is contained: CSS
    // Containment 2 §3, as Blink's `ShouldApplyAnyContainment` stops
    // it (r41's review).
    if (st.box.overflow_x == .visible and st.box.overflow_y == .visible and box_mod.containOf(root) == 0) {
        var c = root.first;
        while (c) |child| : (c = child.next) {
            if (child.node) |n| if (tree.isHtml(n, .body)) {
                if (box_mod.containOf(child) == 0) st = child.style;
                break;
            };
        }
    }
    return st;
}

fn hiddenNot(o: css.Overflow) bool {
    return o != .hidden and o != .clip;
}

fn pixelsOf(v: i32) u32 {
    return @intCast(@max(0, @divFloor(v + seam.unit / 2, seam.unit)));
}

/// Whether a lazy frame of `page` that has not been fetched came near
/// the view at the place it was last painted: the page is then laid out
/// again (`Page.stale`), which fetches it.
pub fn lazyNear(page: *Page) bool {
    const v = page.viewportRect();
    for (page.nested.list.items()) |f| {
        if (f.state != .lazy) continue;
        if (near(f.corner, v)) return true;
    }
    return false;
}

fn near(at: [2]i32, v: [4]i32) bool {
    const d = lazy_distance * seam.unit;
    return at[1] >= v[1] -| d and at[1] <= v[1] +| v[3] +| d and at[0] >= v[0] -| d and at[0] <= v[0] +| v[2] +| d;
}

// --- painted -----------------------------------------------------------------------------

/// The frames the painter came upon in `page`'s display list painted
/// into it where it found them (`pending`, in the order painted), and
/// those in them after them - the last first, so the places of those
/// before do not move.
pub fn splice(page: *Page, pending: *List(paint.FramePending)) Error!void {
    if (pending.len == 0) return;
    const memory = page.memory;
    var temp: List(paint.Item) = .{};
    defer temp.deinit(memory);
    var more: List(paint.FramePending) = .{};
    defer more.deinit(memory);
    while (pending.pop()) |fp| {
        const f = fp.box.nested orelse continue;
        const corner = [2]i32{ paint.snapped(fp.x), paint.snapped(fp.y) };
        f.corner = corner;
        if (f.state == .lazy) {
            const holder_page = f.owner;
            if (!near(corner, holder_page.viewportRect())) continue;
            try load(f);
            const inner = f.page orelse continue;
            f.size = .{ pixelsOf(fp.box.contentWidth()), pixelsOf(fp.box.contentHeight()) };
            f.box = @constCast(fp.box);
            try layOutFrame(holder_page, f, inner);
            _ = try layOutAll(inner);
        }
        const inner = f.page orelse continue;
        if (!inner.laid or inner.root == null) continue;
        temp.clear();
        more.clear();
        try framed(page, fp, f, inner, corner, &temp, &more);
        try insertAt(&page.display, memory, fp.at, temp.items());
        for (more.items()) |*m| m.at += fp.at;
        try pending.appendSlice(memory, more.items());
    }
}

/// `items` put into `list` at `at`, those from there moved after them.
fn insertAt(list: *List(paint.Item), memory: Memory, at: usize, items: []const paint.Item) Error!void {
    if (items.len == 0) return;
    try list.reserve(memory, items.len);
    const all = list.room;
    const tail = list.len - at;
    mem.copyBackwards(paint.Item, all[at + items.len ..][0..tail], all[at..][0..tail]);
    @memcpy(all[at..][0..items.len], items);
    list.len += items.len;
}

/// A frame's page painted into `temp` as its box shows it: within a
/// clip to the box's content (`corner`, its size), moved there less as
/// far as it is scrolled by a group of the page's effects; what it keeps
/// to its viewport kept to the frame; the frames in it marked in `more`.
fn framed(page: *Page, fp: paint.FramePending, f: *Frame, inner: *Page, corner: [2]i32, temp: *List(paint.Item), more: *List(paint.FramePending)) Error!void {
    const memory = page.memory;
    const size = f.size orelse [2]u32{ pixelsOf(fp.box.contentWidth()), pixelsOf(fp.box.contentHeight()) };
    const w: i32 = @intCast(@min(size[0], 1 << 20));
    const h: i32 = @intCast(@min(size[1], 1 << 20));
    const cx = @divFloor(corner[0], seam.unit);
    const cy = @divFloor(corner[1], seam.unit);
    const vx = @divFloor(inner.view[0], seam.unit);
    const vy = @divFloor(inner.view[1], seam.unit);
    try temp.append(memory, .{ .kind = .clip, .box = fp.box, .x = corner[0], .y = corner[1], .width = w * seam.unit, .height = h * seam.unit });
    const group = try page.fx.add(memory, .{ .group = .{ .matrix = .{ .e = @floatFromInt(cx - vx), .f = @floatFromInt(cy - vy) } } });
    try temp.append(memory, .{ .kind = .group, .box = fp.box, .x = corner[0], .y = corner[1], .width = w * seam.unit, .height = h * seam.unit, .effect = group });
    f.group = group;
    f.painted_in = page;
    // Transparent, but in the root's `Canvas` where the frame's element
    // and its root are of other colour schemes.
    const ground = groundOf(page, fp.box, inner);
    const from = temp.len;
    try inner.paintAsFrame(temp, &page.fx, more, ground);
    // What it keeps to its viewport kept to the frame: each `fixed` a
    // group moved as far as the frame is scrolled, its `unshift` the
    // group's end.
    const fixed_from: u32 = @intCast(page.fx.effects.len);
    var shifts: [paint.most_shifts]bool = undefined;
    var depth: usize = 0;
    for (temp.items()[from..]) |*item| switch (item.kind) {
        .scroll, .sticky => {
            if (depth < shifts.len) shifts[depth] = false;
            depth += 1;
        },
        .fixed => {
            const e = try page.fx.add(memory, .{ .group = .{ .matrix = if (vx != 0 or vy != 0) .{ .e = @floatFromInt(vx), .f = @floatFromInt(vy) } else null } });
            item.* = .{ .kind = .group, .box = item.box, .x = 0, .y = 0, .width = inner.width, .height = inner.height, .effect = e };
            if (depth < shifts.len) shifts[depth] = true;
            depth += 1;
        },
        .unshift => if (depth > 0) {
            depth -= 1;
            if (depth < shifts.len and shifts[depth]) item.* = .{ .kind = .ungroup, .box = item.box, .x = 0, .y = 0 };
        },
        else => {},
    };
    f.fixed = .{ fixed_from, @intCast(page.fx.effects.len) };
    try temp.append(memory, .{ .kind = .ungroup, .box = fp.box, .x = 0, .y = 0 });
    try temp.append(memory, .{ .kind = .unclip, .box = fp.box, .x = 0, .y = 0 });
}

/// The ground a frame's page is painted on: none, but its root's
/// `Canvas` where the colour schemes the frame's element and its root
/// use are not the same - the root's with the scheme its page prefers,
/// the element's (`sizeFrames`) -, as Chrome 159 holds them against each
/// other: a root of `light dark` in an element of `normal` on none, one
/// of `normal` in an element of `dark` on white.
fn groundOf(page: *Page, frame_box: *const Box, inner: *Page) u32 {
    const root = inner.root orelse return 0;
    const holder_page = if (frame_box.nested) |f| f.owner else page;
    if (usedDark(frame_box.style, holder_page.options.settings.dark) == usedDark(root.style, inner.options.settings.dark)) return 0;
    return inner.canvasOf(root.style) orelse 0;
}

/// Whether a style's used colour scheme is dark, its page preferring
/// dark or not (`paint/widgets.usedDark`).
fn usedDark(st: *const css.Style, prefers_dark: bool) bool {
    const scheme = st.text.color_scheme;
    return scheme.dark and (!scheme.light or prefers_dark);
}

/// A frame scrolled: the effects that move its page in the list it was
/// painted into set to where it is now. False where it was not painted
/// there (it is then painted again).
pub fn scrolled(f: *Frame) bool {
    const into = f.painted_in orelse return false;
    const inner = f.page orelse return false;
    const g = f.group orelse return false;
    const effects = into.fx.effects.items();
    if (g >= effects.len) return false;
    const cx = @divFloor(f.corner[0], seam.unit);
    const cy = @divFloor(f.corner[1], seam.unit);
    const vx = @divFloor(inner.view[0], seam.unit);
    const vy = @divFloor(inner.view[1], seam.unit);
    switch (effects[g]) {
        .group => |*gr| gr.matrix = .{ .e = @floatFromInt(cx - vx), .f = @floatFromInt(cy - vy) },
        else => return false,
    }
    var i = f.fixed[0];
    while (i < f.fixed[1] and i < effects.len) : (i += 1) switch (effects[i]) {
        .group => |*gr| gr.matrix = if (vx != 0 or vy != 0) .{ .e = @floatFromInt(vx), .f = @floatFromInt(vy) } else null,
        else => {},
    };
    return true;
}

// --- followed ------------------------------------------------------------------------------

/// A link followed in a frame's page `inner` (its `pending`), where its
/// target - the link's `target`, else its document's `<base target>` -
/// says, as HTML's rules for choosing a navigable have it: none and
/// `_self` the frame itself, `_parent` the frame it is in, a name the
/// frame of that name - an `iframe`'s or a `frame`'s `name` - among
/// those of the page a program made, `top`. Whether a frame follows it;
/// the program follows the others (`_top`, `_blank`, `_parent` of a frame
/// of its page, a name no frame has: a new one).
pub fn follow(top: *Page, inner: *Page) Error!bool {
    const link = inner.pending.node orelse return false;
    const address = mem.sliceTo(inner.pending.address.items(), 0);
    if (address.len == 0) return false;
    const target = targetOf(inner, link);
    const frame: ?*Frame = if (target.len == 0 or ascii.eqlIgnoreCase(target, "_self"))
        inner.holder
    else if (ascii.eqlIgnoreCase(target, "_parent"))
        (if (inner.holder) |h| h.owner.holder else null)
    else if (ascii.eqlIgnoreCase(target, "_top") or ascii.eqlIgnoreCase(target, "_blank"))
        null
    else
        named(top, target);
    const f = frame orelse return false;
    try navigate(top, f, address);
    return true;
}

/// A link's target: its `target`, else that of the first `<base>` with
/// one in its document; empty for none.
fn targetOf(inner: *Page, link: *const Node) []const u8 {
    if (tree.attributeValue(link, "target")) |t| return mem.trim(u8, t, " \t\n\r\x0C");
    const top = inner.document.node;
    var at = top.first;
    while (at) |n| : (at = tree.nextInTree(n, top)) {
        if (!tree.isHtml(n, .base)) continue;
        if (tree.attributeValue(n, "target")) |t| return mem.trim(u8, t, " \t\n\r\x0C");
    }
    return "";
}

/// The frame named `name` among those of `top` and the frames in it,
/// depth first; null for none.
fn named(top: *Page, name: []const u8) ?*Frame {
    var stack: [most_depth + 1]*Page = undefined;
    var iters: [most_depth + 1]usize = @splat(0);
    var n: usize = 1;
    stack[0] = top;
    while (n > 0) {
        const p = stack[n - 1];
        const at = iters[n - 1];
        if (at >= p.nested.list.len) {
            n -= 1;
            continue;
        }
        iters[n - 1] += 1;
        const f = p.nested.list.items()[at];
        if ((f.kind == .iframe or f.kind == .frame) and f.node.kind == tree.ELEMENT) {
            if (tree.attributeValue(f.node, "name")) |v| if (mem.eql(u8, v, name)) return f;
        }
        const inner = f.page orelse continue;
        if (n < stack.len) {
            stack[n] = inner;
            iters[n] = 0;
            n += 1;
        }
    }
    return null;
}

/// A frame of `top`'s, or of a frame in it, shown at `address`: its
/// page scrolled to the place it names where it is its document's with
/// a place, else fetched and made anew, scrolled to its place once laid
/// out (`to_place`).
pub fn navigate(top: *Page, f: *Frame, address: []const u8) Error!void {
    const memory = f.owner.memory;
    if (f.page) |inner| if (mem.indexOfScalar(u8, address, '#')) |hash| {
        if (f.address.len > 0 and mem.eql(u8, withoutFragment(f.address), address[0..hash])) {
            try toPlace(f, inner, address[hash + 1 ..]);
            return;
        }
    };
    const kept = memory.alloc(u8, address.len) orelse return error.OutOfMemory;
    @memcpy(kept, address);
    memory.free(u8, f.navigated);
    f.navigated = kept;
    // What the page drew of the frame's page before goes with it.
    top.display.clear();
    top.fx.clear();
    try load(f);
    f.to_place = mem.indexOfScalar(u8, address, '#') != null;
}

/// A frame's page scrolled to the element of its document that the
/// place `name` names - its `id`, else an `<a>`'s `name` -, that
/// element made its target (`:target`).
fn toPlace(f: *Frame, inner: *Page, name: []const u8) Error!void {
    if (name.len == 0) return;
    const top = inner.document.node;
    const node: *const Node = tree.findId(top, name) orelse found: {
        var at = top.first;
        while (at) |n| : (at = tree.nextInTree(n, top)) {
            if (tree.isHtml(n, .a)) if (tree.attributeValue(n, "name")) |v| if (mem.eql(u8, v, name)) break :found n;
        }
        return;
    };
    _ = try inner.setState(node, sdk_html.HTMLSTATE_TARGET, sdk_html.HTMLSTATE_TARGET);
    // As `scrollIntoView` puts it - its `scroll-margin`, its
    // `scroll-snap-align` -, the boxes in the page that scroll it with
    // it; at its corner where only those are.
    const v = inner.viewportRect();
    const to: [2]i32 = if (try scrolling.reveal(inner, node)) |t| (if (t.node == null) .{ t.x, t.y } else inner.view) else blk: {
        const r = inner.nodeBox(node) orelse return;
        break :blk .{ std.math.clamp(r.x, 0, @max(0, inner.width - v[2])), std.math.clamp(r.y, 0, @max(0, inner.height - v[3])) };
    };
    inner.view = to;
    if (f.box) |b| if (b.scroll) |s| {
        s.x = to[0];
        s.y = to[1];
    };
}

// --- found ---------------------------------------------------------------------------------

/// The page of `top`'s, or of a frame in it, whose document holds
/// `node`; null for none.
pub fn pageOf(top: *Page, node: *const Node) ?*Page {
    const doc = node.document orelse return null;
    if (doc == @constCast(top.document)) return top;
    var stack: [most_depth + 1]*Page = undefined;
    var n: usize = 1;
    stack[0] = top;
    // Depth first, each page's frames in turn.
    var iters: [most_depth + 1]usize = @splat(0);
    while (n > 0) {
        const p = stack[n - 1];
        const at = iters[n - 1];
        if (at >= p.nested.list.len) {
            n -= 1;
            continue;
        }
        iters[n - 1] += 1;
        const inner = p.nested.list.items()[at].page orelse continue;
        if (@constCast(inner.document) == doc) return inner;
        if (n < stack.len) {
            stack[n] = inner;
            iters[n] = 0;
            n += 1;
        }
    }
    return null;
}

/// A rectangle on a frame's page put on the page `top` it is in,
/// through each frame it is in: moved as far along as each frame's
/// content is, less as far as it is scrolled.
pub fn onTop(page: *Page, top: *Page, r: page_mod.Rect) page_mod.Rect {
    var out = r;
    var p = page;
    while (p != top) {
        const f = p.holder orelse break;
        out.x = out.x - p.view[0] + f.corner[0];
        out.y = out.y - p.view[1] + f.corner[1];
        p = f.owner;
    }
    return out;
}
