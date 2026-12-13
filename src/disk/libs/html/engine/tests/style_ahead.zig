// SPDX-License-Identifier: MIT
//! A page styled ahead (html.library 1.57): its elements gathered and
//! handed to the cascade by their places, then the walk that makes
//! boxes answered from what was styled ahead - laid out and drawn as
//! the page styled in the walk alone is. The cascade's side is played by
//! `AheadStyler`: it keeps a copy of each element gathered, as
//! css.library 1.30 does, and answers an element handed by its place by
//! styling that copy in the walk, on one task; what it takes, and
//! whether it answers, is the test's to choose. Styled ahead, gathered
//! and none answered, and none taken, a page comes out the same, its
//! declarations parsed once; so does a restyle of many elements.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const css = @import("sdk").css;
const sdk_html = @import("sdk").html;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const build_mod = @import("../page/build.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

const Node = tree.Node;

/// What the styler does with what it is handed.
const Take = enum {
    /// As the walk styles each element: nothing gathered (one task).
    plain,
    /// No element taken (`GatherElement` false at once): the walk that
    /// gathers broken, as css.library's is without the memory - no
    /// style made until the cascade is begun again.
    none,
    /// Every element taken, none styled ahead (`StyleAheadTagList` 0).
    unanswered,
    /// Every element taken and answered by its place.
    ahead,
};

/// The `css` module's styler (`page_tests.HostStyler`), with the calls
/// that style ahead as css.library 1.30 makes them.
const AheadStyler = struct {
    take: Take,
    host: page_tests.HostStyler = .{},
    vtable: seam.Styler.VTable = undefined,
    inner: *const seam.Styler.VTable = undefined,
    arena: std.heap.ArenaAllocator = std.heap.ArenaAllocator.init(testing.allocator),
    /// The elements gathered, each a copy of its own, by their places.
    copies: std.AutoHashMapUnmanaged(u32, *css.Element) = .empty,
    /// A walk that gathers is open; the elements gathered are answered.
    gathering: bool = false,
    answering: bool = false,
    /// Declarations and hints parsed; elements gathered, answered by
    /// their places, and styled in the walk while it answered; an
    /// element handed by its place with other declarations than it was
    /// gathered with.
    parsed: usize = 0,
    gathered: usize = 0,
    answered: usize = 0,
    in_walk: usize = 0,
    mismatched: usize = 0,

    fn styler(a: *AheadStyler) seam.Styler {
        // The host's calls take no context of their own: handed this
        // one, they answer as they would.
        a.inner = a.host.styler().vtable;
        a.vtable = a.inner.*;
        a.vtable.parseDeclarations = parseDeclarations;
        a.vtable.parseHints = parseHints;
        a.vtable.mark = mark;
        a.vtable.style = style;
        a.vtable.leave = leave;
        a.vtable.enterShadowTree = enterShadowTree;
        a.vtable.leaveShadowTree = leaveShadowTree;
        a.vtable.reset = reset;
        a.vtable.restart = restart;
        if (a.take != .plain) {
            a.vtable.gather = gather;
            a.vtable.styleAhead = styleAhead;
        }
        return .{ .context = a, .vtable = &a.vtable };
    }

    fn deinit(a: *AheadStyler) void {
        a.copies.deinit(testing.allocator);
        a.arena.deinit();
    }

    fn of(context: *anyopaque) *AheadStyler {
        return @ptrCast(@alignCast(context));
    }

    /// The copies given back, the cascade's walk ended first.
    fn forget(a: *AheadStyler) void {
        a.copies.clearRetainingCapacity();
        _ = a.arena.reset(.retain_capacity);
        a.gathering = false;
        a.answering = false;
    }

    /// A copy of `e` kept by its place: its classes and its attributes'
    /// list are the describer's, made again for the next element.
    fn keepCopy(a: *AheadStyler, e: *const css.Element) bool {
        const al = a.arena.allocator();
        const copy = al.create(css.Element) catch return false;
        copy.* = e.*;
        if (e.classes) |classes| {
            const list = al.alloc([*:0]const u8, e.class_count) catch return false;
            for (list, classes[0..e.class_count]) |*to, from| to.* = (al.dupeZ(u8, mem.span(from)) catch return false).ptr;
            copy.classes = list.ptr;
        }
        if (e.attributes) |attributes| copy.attributes = (al.dupe(css.Attribute, attributes[0..e.attribute_count]) catch return false).ptr;
        a.copies.put(testing.allocator, e.order, copy) catch return false;
        a.gathered += 1;
        return true;
    }

    fn parseDeclarations(context: *anyopaque, text: []const u8) ?*css.Declarations {
        const a = of(context);
        a.parsed += 1;
        return a.inner.parseDeclarations(context, text);
    }
    fn parseHints(context: *anyopaque, hints: []const css.Hint) ?*css.Declarations {
        const a = of(context);
        a.parsed += 1;
        return a.inner.parseHints(context, hints);
    }
    /// The walk that looks ahead gathers as well.
    fn mark(context: *anyopaque, c: *css.Cascade, e: *const css.Element) bool {
        const a = of(context);
        if (e.flags.ordered and a.take != .none and !a.keepCopy(e)) return false;
        return a.inner.mark(context, c, e);
    }
    fn gather(context: *anyopaque, _: *css.Cascade, e: *const css.Element) bool {
        const a = of(context);
        testing.expect(e.flags.ordered) catch return false;
        a.gathering = true;
        if (a.take == .none) return false;
        return a.keepCopy(e);
    }
    /// Answered: the walk begun again, as `RestartCascade` begins it -
    /// the walk that looked ahead closed.
    fn styleAhead(context: *anyopaque, c: *css.Cascade, pseudos: u32) u32 {
        const a = of(context);
        testing.expectEqual(build_mod.ahead_pseudos, pseudos) catch return 0;
        a.gathering = false;
        if (a.take != .ahead) return 0;
        a.inner.restart.?(context, c);
        a.answering = true;
        return @intCast(a.copies.count());
    }
    /// An element handed by its place: its copy styled, with what the
    /// walk hands it - its flags, its times and transitions.
    fn style(context: *anyopaque, c: *css.Cascade, e: *const css.Element) ?*const css.Style {
        const a = of(context);
        // A walk that gathers makes no style, as css.library's answers
        // null in it.
        if (a.gathering) return null;
        if (a.answering and e.flags.ordered) {
            if (a.copies.get(e.order)) |copy| {
                if (copy.style != e.style or copy.hints != e.hints) a.mismatched += 1;
                copy.flags = e.flags;
                copy.marks = e.marks;
                copy.time = e.time;
                copy.animation_time_count = e.animation_time_count;
                copy.animation_times = e.animation_times;
                copy.transitions = e.transitions;
                a.answered += 1;
                return a.inner.style(context, c, copy);
            }
        }
        if (a.answering) a.in_walk += 1;
        return a.inner.style(context, c, e);
    }
    fn leave(context: *anyopaque, c: *css.Cascade) void {
        const a = of(context);
        if (!a.gathering) a.inner.leave(context, c);
    }
    fn enterShadowTree(context: *anyopaque, c: *css.Cascade) bool {
        const a = of(context);
        return a.gathering or a.inner.enterShadowTree(context, c);
    }
    fn leaveShadowTree(context: *anyopaque, c: *css.Cascade) void {
        const a = of(context);
        if (!a.gathering) a.inner.leaveShadowTree(context, c);
    }
    fn reset(context: *anyopaque, c: *css.Cascade, settings: *const seam.Settings) void {
        const a = of(context);
        a.inner.reset(context, c, settings);
        a.forget();
    }
    fn restart(context: *anyopaque, c: *css.Cascade) void {
        const a = of(context);
        a.inner.restart.?(context, c);
        a.forget();
    }
};

/// A page read and laid out by `take`'s styler, on four workers.
const Styled = struct {
    doc: *tree.Doc,
    page: *page_mod.Page,
    styler: AheadStyler,
    fixed: seam.Fixed = .{},
    pictures: page_tests.HostPictures = .{},

    fn init(s: *Styled, html: []const u8, take: Take) !void {
        s.* = .{ .doc = undefined, .page = undefined, .styler = .{ .take = take } };
        s.doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
        errdefer s.doc.destroy();
        s.page = try page_mod.Page.create(memory_mod.test_memory, &s.doc.public, .{
            .styler = s.styler.styler(),
            .fonts = s.fixed.fonts(),
            .unicode_base = unicode_tests.base(),
            .settings = .{ .workers = 4 },
            .pictures = s.pictures.pictures(),
        });
        errdefer s.page.destroy();
        try s.page.layOut(800, 600);
    }

    fn deinit(s: *Styled) void {
        s.page.destroy();
        s.doc.destroy();
        s.styler.deinit();
    }
};

/// Two pages read from the same text drawn alike: the same items in
/// the same places, of the same colours and texts, every element's box
/// where the other's is, and the last inline `<svg>` written alike.
fn expectSame(a: *Styled, b: *Styled) !void {
    const x = a.page.display.items();
    const y = b.page.display.items();
    try testing.expectEqual(x.len, y.len);
    for (x, y) |i, j| {
        try testing.expectEqual(i.kind, j.kind);
        try testing.expectEqual([4]i32{ i.x, i.y, i.width, i.height }, [4]i32{ j.x, j.y, j.width, j.height });
        try testing.expectEqual(i.colour, j.colour);
        try testing.expectEqualStrings(i.text, j.text);
    }
    var p: ?*const Node = a.doc.public.node;
    var q: ?*const Node = b.doc.public.node;
    while (p) |n| : ({
        p = tree.nextInTree(n, a.doc.public.node);
        q = tree.nextInTree(q.?, b.doc.public.node);
    }) {
        const m = q.?;
        if (n.kind != tree.ELEMENT) continue;
        const r = a.page.nodeBox(n);
        const s = b.page.nodeBox(m);
        try testing.expectEqual(r == null, s == null);
        if (r) |rr| try testing.expectEqual([4]i32{ rr.x, rr.y, rr.width, rr.height }, [4]i32{ s.?.x, s.?.y, s.?.width, s.?.height });
    }
    try testing.expectEqualStrings(a.pictures.file[0..a.pictures.file_len], b.pictures.file[0..b.pictures.file_len]);
}

/// A page of more than `build.ahead_least` elements: header cells, one
/// in a table aligned left - until 1.61 its hints made again in the
/// walk, now the system sheet's `-internal-center` -, an
/// inline `<svg>` whose siblings are matched, a shadow tree with a slot,
/// generated content, a first line, a list of items with declarations;
/// `has` asks `:has()` too.
fn pageText(has: bool) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(testing.allocator);
    const a = testing.allocator;
    try out.appendSlice(a,
        \\<!DOCTYPE html><html><head><style>
        \\body { margin: 0; font: 16px/1 serif }
        \\table.l { text-align: left }
        \\th { color: rgb(0, 0, 255) }
        \\.b::before { content: "[" } .b::after { content: "]" }
        \\p::first-line { color: rgb(255, 0, 0) }
        \\li:nth-child(2n) { color: rgb(0, 128, 0) }
        \\rect + circle { fill: rgb(255, 0, 0) }
        \\ul:hover li { color: rgb(9, 9, 9) }
        \\
    );
    if (has) try out.appendSlice(a, "div:has(> span) { color: rgb(1, 2, 3) }\n");
    try out.appendSlice(a,
        \\</style></head><body>
        \\<table class=l><tr><th id=th1 style="width: 200px">left <b id=b1>bold</b></th><td>x</td></tr></table>
        \\<table><tr><th id=th2 style="width: 200px">centred <b id=b2>bold</b></th><td>x</td></tr></table>
        \\<svg width=40 height=20><rect width=5 height=5></rect><style>circle { stroke: blue }</style><circle r=3></circle></svg>
        \\<div id=h><template shadowrootmode=open><p>shadow <slot></slot></p></template><span>slotted</span></div>
        \\<p>a first line</p><ul id=list>
    );
    for (0..640) |i| try out.print(a, "<li class=b style=\"padding-left: {d}px\" align=center>item {d}</li>", .{ i % 7, i });
    try out.appendSlice(a, "</ul></body></html>");
    return out.toOwnedSlice(a);
}

fn expectAsPlain(html: []const u8, take: Take) !struct { gathered: usize, answered: usize, in_walk: usize, parsed: usize, plain_parsed: usize } {
    var plain: Styled = undefined;
    try plain.init(html, .plain);
    defer plain.deinit();
    var other: Styled = undefined;
    try other.init(html, take);
    defer other.deinit();
    try expectSame(&plain, &other);
    try testing.expectEqual(@as(usize, 0), other.styler.mismatched);
    return .{ .gathered = other.styler.gathered, .answered = other.styler.answered, .in_walk = other.styler.in_walk, .parsed = other.styler.parsed, .plain_parsed = plain.styler.parsed };
}

test "a page styled ahead, gathered and none answered, none taken: drawn as one styled in the walk, its declarations parsed once" {
    for ([_]bool{ false, true }) |has| {
        const html = try pageText(has);
        defer testing.allocator.free(html);
        // Parsed once: the header cell in the table aligned left too,
        // whose hints were made again in the walk until 1.61.
        const again: usize = 0;
        const ahead = try expectAsPlain(html, .ahead);
        // Every element gathered, but what the `<svg>` holds where
        // nothing looks ahead; all answered but what the `<svg>` holds -
        // styled in the walk (until 1.61 that header cell and what it
        // holds as well).
        try testing.expect(ahead.gathered > build_mod.ahead_least);
        try testing.expect(ahead.answered > build_mod.ahead_least);
        try testing.expectEqual(@as(usize, 2), ahead.in_walk);
        try testing.expectEqual(ahead.plain_parsed + again, ahead.parsed);
        const unanswered = try expectAsPlain(html, .unanswered);
        try testing.expectEqual(@as(usize, 0), unanswered.answered);
        try testing.expectEqual(unanswered.plain_parsed + again, unanswered.parsed);
        // Taken none - the first element answered false, the walk that
        // gathers broken -: where nothing looks ahead the first element
        // alone was described before, the cascade begun again after it.
        const none = try expectAsPlain(html, .none);
        try testing.expectEqual(@as(usize, 0), none.gathered);
        try testing.expectEqual(none.plain_parsed + if (has) again else 0, none.parsed);
    }
}

test "a small page is not gathered" {
    const html = "<!DOCTYPE html><p style=\"color: red\">a <b>b</b></p>";
    const r = try expectAsPlain(html, .ahead);
    try testing.expectEqual(@as(usize, 0), r.gathered);
    try testing.expectEqual(r.plain_parsed, r.parsed);
}

test "a restyle of many elements styled ahead: drawn as one styled in the walk; where the cascade takes not even the first, styled in the walk, painted again still" {
    const html = try pageText(false);
    defer testing.allocator.free(html);
    var plain: Styled = undefined;
    try plain.init(html, .plain);
    defer plain.deinit();
    var ahead: Styled = undefined;
    try ahead.init(html, .ahead);
    defer ahead.deinit();
    var none: Styled = undefined;
    try none.init(html, .none);
    defer none.deinit();
    const before = ahead.styler.answered;
    for ([_]*Styled{ &plain, &ahead, &none }) |s| {
        const list = tree.findId(s.doc.public.node, "list").?;
        try testing.expect(try s.page.setState(list, sdk_html.HTMLSTATE_HOVER, sdk_html.HTMLSTATE_HOVER));
        try testing.expectEqual(page_mod.Redrawn.painted, s.page.redrawn);
    }
    // The list and its items answered by their places.
    try testing.expect(ahead.styler.answered - before > 640);
    try expectSame(&plain, &ahead);
    try testing.expectEqual(@as(usize, 0), none.styler.gathered);
    try expectSame(&plain, &none);
    // The items' new colour.
    var colours: usize = 0;
    for (ahead.page.display.items()) |item| {
        if (item.kind == .text and item.colour == 0xFF090909) colours += 1;
    }
    try testing.expect(colours > 600);
}
