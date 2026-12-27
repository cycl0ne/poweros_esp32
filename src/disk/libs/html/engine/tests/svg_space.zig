// SPDX-License-Identifier: MIT
//! An inline `<svg>` that holds `<foreignObject>`s (html.library 1.59):
//! which of them are drawn, the file written around them in slices
//! (`inline_svg.Svg`), and where each is placed (`svg_space.place`),
//! with Chrome 158's numbers.
//!
//! The walk that the builder makes is played by `walkUnder`, the
//! cascade by `Kit`: each element's style one of a few made here, by
//! its `class` - `half` (opacity 0.5), `none` and `contents` (its
//! display), `multiply`, `isolate`.

const std = @import("std");
const mem = std.mem;
const testing = std.testing;
const sdk = @import("sdk");
const css = sdk.css;
const vector = sdk.vector;
const memory_mod = @import("../memory.zig");
const tree = @import("../tree.zig");
const parse = @import("../parse.zig");
const box_mod = @import("../page/box.zig");
const inline_svg = @import("../page/inline_svg.zig");
const svg_space = @import("../page/svg_space.zig");

const Node = tree.Node;
const Svg = inline_svg.Svg;
const memory = memory_mod.test_memory;

const families = [_]css.Family{.{ .name = "serif", .generic = .serif }};

/// The groups every style made here shares but its box's and effects'.
const Kit = struct {
    font: css.Font = .{ .families = &families, .family_count = 1 },
    text: css.Text = .{},
    list: css.List = .{ .list_style_type = .{ .name = "disc" } },
    painting: css.Painting = .{},
    edges: css.Edges = .{},
    position: css.Position = .{},
    background: css.Background = .{},
    shape: css.Shape = .{},
    generated: css.Generated = .{},
    custom: css.Custom = .{},
    layout: css.Layout = .{},
    /// Each element's style, kept for the walk's length.
    styles: [64]css.Style = undefined,
    boxes: [64]css.Box = undefined,
    effects: [64]css.Effects = undefined,
    fonts: [64]css.Font = undefined,
    count: usize = 0,

    /// An SVG element's box group as the UA sheet makes it: turned
    /// about its own 0 0.
    const plain_box = css.Box{ .transform_origin = .{ .x = .{}, .y = .{} } };

    fn with(k: *Kit, box: css.Box) *const css.Style {
        k.boxes[k.count] = box;
        k.styles[k.count] = .{
            .font = &k.font,
            .text = &k.text,
            .list = &k.list,
            .painting = &k.painting,
            .box = &k.boxes[k.count],
            .edges = &k.edges,
            .position = &k.position,
            .background = &k.background,
            .shape = &k.shape,
            .generated = &k.generated,
            .custom = &k.custom,
            .layout = &k.layout,
        };
        k.count += 1;
        return &k.styles[k.count - 1];
    }

    /// A style of its own effects, and a font `size` pixels big.
    fn withAll(k: *Kit, box: css.Box, effects: css.Effects, size: f32) *const css.Style {
        const style = k.with(box);
        const i = k.count - 1;
        k.effects[i] = effects;
        k.fonts[i] = k.font;
        k.fonts[i].size = size;
        k.styles[i].effects = &k.effects[i];
        k.styles[i].font = &k.fonts[i];
        return style;
    }

    /// `node`'s style, by its class.
    fn of(k: *Kit, node: *const Node) *const css.Style {
        var box = plain_box;
        const class = tree.attributeValue(node, "class") orelse "";
        if (mem.eql(u8, class, "half")) box.opacity = 0.5;
        if (mem.eql(u8, class, "none")) box.display.box = .none;
        if (mem.eql(u8, class, "contents")) box.display.box = .contents;
        if (mem.eql(u8, class, "multiply")) box.mix_blend_mode = .multiply;
        if (mem.eql(u8, class, "isolate")) box.isolation = .isolate;
        return k.with(box);
    }
};

/// What a walk found: the ids of the foreignObjects drawn, in order, and
/// the ids of the ancestors `ancestors` gave for the first.
const Found = struct {
    foreign: [16][]const u8 = undefined,
    count: usize = 0,
    chain: [8][]const u8 = undefined,
    chain_count: usize = 0,
};

/// The builder's walk of what `node` holds: each element `admits` lets
/// in styled and entered, what a drawn foreignObject holds passed over.
fn walkUnder(svg: *Svg, kit: *Kit, node: *const Node, style: *const css.Style, found: *Found) !void {
    var at = node.first;
    while (at) |n| : (at = n.next) {
        if (n.kind == tree.TEXT) {
            try svg.text(n);
            continue;
        }
        if (n.kind != tree.ELEMENT or !svg.admits(n)) continue;
        const own = kit.of(n);
        switch (try svg.enter(n, own, style)) {
            .foreign => {
                if (found.count == 0) {
                    for (svg.ancestors()) |a| {
                        found.chain[found.chain_count] = tree.attributeValue(a.node, "id") orelse "?";
                        found.chain_count += 1;
                    }
                }
                found.foreign[found.count] = tree.attributeValue(n, "id") orelse "?";
                found.count += 1;
            },
            .written => try walkUnder(svg, kit, n, own, found),
        }
        try svg.leave(n);
    }
}

/// A page read, its `<svg id=s>` written as the builder writes it.
const Written = struct {
    doc: *tree.Doc,
    kit: Kit = .{},
    svg: Svg = undefined,
    found: Found = .{},
    out: Svg.Written = undefined,
    /// The files of the slices and of the whole, decoded.
    files: [16][]u8 = undefined,
    file_count: usize = 0,

    fn init(w: *Written, html: []const u8, languages: []const u8) !void {
        w.* = .{ .doc = (try parse.parse(memory, html, .{})).doc };
        errdefer w.doc.destroy();
        const root = inline_svg.byId(w.doc.public.node, "s").?;
        const style = w.kit.with(Kit.plain_box);
        w.svg = try Svg.init(memory, root, style, languages, 1);
        errdefer w.svg.deinit();
        try walkUnder(&w.svg, &w.kit, root, style, &w.found);
        w.out = try w.svg.finish();
    }

    fn deinit(w: *Written) void {
        for (w.files[0..w.file_count]) |f| testing.allocator.free(f);
        w.svg.deinit();
        w.doc.destroy();
    }

    /// A `data:` address's file.
    fn file(w: *Written, address: []const u8) ![]const u8 {
        const head = "data:image/svg+xml;base64,";
        try testing.expect(mem.startsWith(u8, address, head));
        const decoder = std.base64.standard.Decoder;
        const body = address[head.len..];
        const out = try testing.allocator.alloc(u8, try decoder.calcSizeForSlice(body));
        try decoder.decode(out, body);
        w.files[w.file_count] = out;
        w.file_count += 1;
        return out;
    }

    /// The items as a line: `S` a slice, `F0` a foreignObject, `(` and
    /// `)` a group's open and close.
    fn shape(w: *const Written, into: []u8) []const u8 {
        var n: usize = 0;
        for (w.out.items) |item| {
            const part: []const u8 = switch (item) {
                .slice => "S",
                .foreign => |i| ([_][]const u8{ "F0", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9" })[i],
                .open => "(",
                .close => ")",
            };
            @memcpy(into[n..][0..part.len], part);
            n += part.len;
        }
        return into[0..n];
    }
};

fn expectHas(text: []const u8, part: []const u8) !void {
    if (mem.indexOf(u8, text, part) == null) {
        std.debug.print("not in the file: {s}\n{s}\n", .{ part, text });
        return error.TestUnexpectedResult;
    }
}

fn expectHasNot(text: []const u8, part: []const u8) !void {
    if (mem.indexOf(u8, text, part) != null) {
        std.debug.print("in the file: {s}\n{s}\n", .{ part, text });
        return error.TestUnexpectedResult;
    }
}

test "an svg with no foreignObject drawn written byte for byte as before 1.59, no items: a switch, a use, a foreignObject in a pattern and one not displayed" {
    const html =
        \\<svg id=s width=50 height=30 viewBox="0 0 10 10"><g id=g><rect width=1 height=2 /><use href="#p"/></g>
        \\<switch><rect requiredExtensions="http://example.com/x" width=3 height=3 /><circle r=2 /><foreignObject width=5 height=5><p>x</p></foreignObject></switch>
        \\<pattern id=p><foreignObject width=5 height=5><p>x</p></foreignObject></pattern><text>a&lt;b</text>
        \\<foreignObject class=none width=5 height=5><p>x</p></foreignObject><style>rect { fill: red }</style></svg>
    ;
    var w: Written = undefined;
    try w.init(html, "en");
    defer w.deinit();
    try testing.expectEqual(@as(usize, 0), w.out.items.len);
    try testing.expectEqual(@as(usize, 0), w.found.count);
    // What `inline_svg.Out` wrote alone, as the builder before 1.59.
    var kit = Kit{};
    const root = inline_svg.byId(w.doc.public.node, "s").?;
    var out = inline_svg.Out{ .memory = memory };
    defer out.deinit();
    const style = kit.with(Kit.plain_box);
    try out.open(root, style, null, true);
    const Before = struct {
        fn under(o: *inline_svg.Out, k: *Kit, node: *const Node, parent: *const css.Style) !void {
            var at = node.first;
            while (at) |n| : (at = n.next) {
                if (n.kind == tree.TEXT) {
                    if (inline_svg.holdsWritten(n.parent.?)) try o.characters(n);
                    continue;
                }
                if (n.kind != tree.ELEMENT) continue;
                if (!inline_svg.isWritten(n) or !inline_svg.holdsWritten(n.parent.?)) continue;
                const own = k.of(n);
                try o.open(n, own, parent, false);
                try under(o, k, n, own);
                try o.close(n);
            }
        }
    };
    try Before.under(&out, &kit, root, style);
    try out.referenced(null, inline_svg.topOf(root));
    try out.close(root);
    const before = try out.address();
    defer memory.free(u8, before);
    try testing.expectEqualStrings(before, w.out.whole);
}

test "slices: a rect, a foreignObject, a circle - the rect's slice with the circle wrapped not displayed, the foreignObject, the circle's slice with the rect wrapped; the whole file every graphic, the foreignObject empty" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200><rect width=100 height=100 /><foreignObject id=f x=50 width=100 height=100><div>in</div></foreignObject><circle r=5 /></svg>
    , "en");
    defer w.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("SF0S", w.shape(&room));
    try testing.expectEqual(@as(usize, 1), w.found.count);
    try testing.expectEqual(@as(usize, 0), w.found.chain_count);
    const whole = try w.file(w.out.whole);
    try expectHas(whole, "<rect width=\"100\" height=\"100\"></rect><foreignObject id=\"f\" x=\"50\" width=\"100\" height=\"100\"></foreignObject><circle r=\"5\"></circle></svg>");
    const first = try w.file(w.out.items[0].slice);
    try expectHas(first, "<rect width=\"100\" height=\"100\"></rect><foreignObject id=\"f\" x=\"50\" width=\"100\" height=\"100\"></foreignObject><g style=\"display:none\"><circle r=\"5\"></circle></g></svg>");
    const second = try w.file(w.out.items[2].slice);
    try expectHas(second, "<g style=\"display:none\"><rect width=\"100\" height=\"100\"></rect></g><foreignObject id=\"f\" x=\"50\" width=\"100\" height=\"100\"></foreignObject><circle r=\"5\"></circle></svg>");
}

test "slices: no slice for a stretch without graphics - a foreignObject first, two after each other, a defs and a title between them; what a group holds goes with it" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200><foreignObject id=a width=10 height=10>a</foreignObject><defs><rect id=r width=1 height=1 /></defs><title>t</title><foreignObject id=b width=10 height=10>b</foreignObject><g><rect width=2 height=2 /><circle r=1 /></g></svg>
    , "en");
    defer w.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("F0F1S", w.shape(&room));
    const last = try w.file(w.out.items[2].slice);
    // The defs not wrapped, the group as one.
    try expectHas(last, "<defs><rect id=\"r\" width=\"1\" height=\"1\"></rect></defs><title>t</title>");
    try expectHas(last, "<g><rect width=\"2\" height=\"2\"></rect><circle r=\"1\"></circle></g></svg>");
    try expectHasNot(last, "display:none");
}

test "which foreignObjects are drawn (Chrome 158, rule 22): in g, a, a nested svg and a switch; not in defs, symbol, pattern, mask, clipPath, marker, text, a shape, title, desc, metadata, view, nor under display:none, nor display:none or contents itself" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200>
        \\<g id=g1><a id=a1 href="#x"><svg id=n1 x=5 y=5 width=50 height=50><foreignObject id=yes1 width=1 height=1>x</foreignObject></svg></a></g>
        \\<defs><foreignObject id=no1 width=1 height=1>x</foreignObject></defs>
        \\<symbol id=sy><foreignObject id=no2 width=1 height=1>x</foreignObject></symbol>
        \\<pattern id=pa><foreignObject id=no3 width=1 height=1>x</foreignObject></pattern>
        \\<mask id=ma><foreignObject id=no4 width=1 height=1>x</foreignObject></mask>
        \\<clipPath id=cp><foreignObject id=no5 width=1 height=1>x</foreignObject></clipPath>
        \\<marker id=mk><foreignObject id=no6 width=1 height=1>x</foreignObject></marker>
        \\<text><foreignObject id=no7 width=1 height=1>x</foreignObject></text>
        \\<rect><foreignObject id=no8 width=1 height=1>x</foreignObject></rect>
        \\<title><foreignObject id=no9 width=1 height=1>x</foreignObject></title>
        \\<desc><foreignObject id=no10 width=1 height=1>x</foreignObject></desc>
        \\<metadata><foreignObject id=no11 width=1 height=1>x</foreignObject></metadata>
        \\<view><foreignObject id=no12 width=1 height=1>x</foreignObject></view>
        \\<g class=none><foreignObject id=no13 width=1 height=1>x</foreignObject></g>
        \\<foreignObject id=no14 class=none width=1 height=1>x</foreignObject>
        \\<foreignObject id=no15 class=contents width=1 height=1>x</foreignObject>
        \\<switch><foreignObject id=yes2 width=1 height=1>x</foreignObject><rect width=1 height=1 /></switch>
        \\<g class=contents><foreignObject id=yes3 width=1 height=1>x</foreignObject></g>
        \\</svg>
    , "en");
    defer w.deinit();
    try testing.expectEqual(@as(usize, 3), w.found.count);
    try testing.expectEqualStrings("yes1", w.found.foreign[0]);
    try testing.expectEqualStrings("yes2", w.found.foreign[1]);
    try testing.expectEqualStrings("yes3", w.found.foreign[2]);
    // The first's ancestors, outermost first, itself not among them.
    try testing.expectEqual(@as(usize, 3), w.found.chain_count);
    try testing.expectEqualStrings("g1", w.found.chain[0]);
    try testing.expectEqualStrings("a1", w.found.chain[1]);
    try testing.expectEqualStrings("n1", w.found.chain[2]);
}

test "conditional processing (Chrome 158, rule 23): requiredExtensions only of XHTML's and MathML's namespaces, exactly; systemLanguage by primary subtag against the user's languages, in any case; requiredFeatures ignored" {
    const doc = (try parse.parse(memory,
        \\<svg>
        \\<rect id=t1 requiredExtensions="http://www.w3.org/1999/xhtml" /><rect id=t2 requiredExtensions="http://www.w3.org/1998/Math/MathML" />
        \\<rect id=t3 requiredExtensions="  http://www.w3.org/1999/xhtml   http://www.w3.org/1998/Math/MathML " /><rect id=t4 />
        \\<rect id=t5 requiredFeatures="" /><rect id=t6 requiredFeatures="bogus" />
        \\<rect id=f1 requiredExtensions="http://example.com/unknown" /><rect id=f2 requiredExtensions="" /><rect id=f3 requiredExtensions=" " />
        \\<rect id=f4 requiredExtensions="http://www.w3.org/1999/xhtml http://example.com/x" /><rect id=f5 requiredExtensions="HTTP://WWW.W3.ORG/1999/XHTML" />
        \\<rect id=f6 requiredExtensions="http://www.w3.org/2000/svg" /><rect id=f7 requiredExtensions="http://www.w3.org/1999/xhtml,http://www.w3.org/1998/Math/MathML" />
        \\<rect id=l1 systemLanguage="en" /><rect id=l2 systemLanguage="en-GB" /><rect id=l3 systemLanguage="de-AT" /><rect id=l4 systemLanguage="EN" />
        \\<rect id=l5 systemLanguage="fr, de" /><rect id=l6 systemLanguage="fr,de" /><rect id=l7 systemLanguage=" de " /><rect id=l8 systemLanguage="en-us" />
        \\<rect id=m1 systemLanguage="fr" /><rect id=m2 systemLanguage="ja" /><rect id=m3 systemLanguage="fr de" /><rect id=m4 systemLanguage="" />
        \\<rect id=m5 systemLanguage="*" /><rect id=m6 systemLanguage="deu" /><rect id=m7 systemLanguage="e" /><rect id=m8 systemLanguage="x" />
        \\</svg>
    , .{})).doc;
    defer doc.destroy();
    const languages = "de-DE,de,en-US,en";
    const top = doc.public.node;
    for ([_][]const u8{ "t1", "t2", "t3", "t4", "t5", "t6", "l1", "l2", "l3", "l4", "l5", "l6", "l7", "l8" }) |id| {
        if (!inline_svg.conditionsHold(inline_svg.byId(top, id).?, languages)) {
            std.debug.print("{s} does not hold\n", .{id});
            return error.TestUnexpectedResult;
        }
    }
    for ([_][]const u8{ "f1", "f2", "f3", "f4", "f5", "f6", "f7", "m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8" }) |id| {
        if (inline_svg.conditionsHold(inline_svg.byId(top, id).?, languages)) {
            std.debug.print("{s} holds\n", .{id});
            return error.TestUnexpectedResult;
        }
    }
    // English alone, as on the host: German does not hold.
    try testing.expect(!inline_svg.conditionsHold(inline_svg.byId(top, "l3").?, "en"));
    try testing.expect(inline_svg.conditionsHold(inline_svg.byId(top, "l2").?, "en"));
}

test "a switch whose choice holds a foreignObject decided as Chrome 158 decides it and written as a <g> with its choice alone, without its conditions: the first child of SVG's that holds, text and a failing rect passed over; one that chooses a rect written as before; one that chooses a <math> or a <title>, which svg.datatype would pass over, decided too (rule 23: nothing drawn)" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200>
        \\<switch id=w1> text <rect requiredExtensions="http://example.com/x" width=1 height=1 /><foreignObject id=f1 requiredExtensions="http://www.w3.org/1999/xhtml" systemLanguage="en" width=10 height=10>a</foreignObject><rect id=fallback width=2 height=2 /></switch>
        \\<switch id=w2><rect id=first width=3 height=3 /><foreignObject id=f2 width=10 height=10>b</foreignObject></switch>
        \\<switch id=w3><foreignObject id=f3 class=none width=10 height=10>c</foreignObject><rect id=fallback3 width=4 height=4 /></switch>
        \\<switch id=w4><g id=g4><foreignObject id=f4 requiredExtensions="http://example.com/x" width=10 height=10>d</foreignObject></g><rect id=fallback4 width=5 height=5 /></switch>
        \\<switch id=w5><math><mi>x</mi></math><rect id=fallback5 width=6 height=6 /></switch>
        \\<switch id=w6><title>t</title><rect id=fallback6 width=7 height=7 /></switch>
        \\</svg>
    , "en");
    defer w.deinit();
    try testing.expectEqual(@as(usize, 1), w.found.count);
    try testing.expectEqualStrings("f1", w.found.foreign[0]);
    const whole = try w.file(w.out.whole);
    try expectHas(whole, "<g id=\"w1\"> text <foreignObject id=\"f1\" width=\"10\" height=\"10\"></foreignObject></g>");
    try expectHasNot(whole, "fallback\"");
    // A switch that chooses a rect: as before 1.59.
    try expectHas(whole, "<switch id=\"w2\"><rect id=\"first\" width=\"3\" height=\"3\"></rect><foreignObject id=\"f2\" width=\"10\" height=\"10\"></foreignObject></switch>");
    // Its choice not displayed: chosen, nothing drawn.
    try expectHas(whole, "<g id=\"w3\"><foreignObject id=\"f3\" class=\"none\" width=\"10\" height=\"10\" style=\"display:none\"></foreignObject></g>");
    // A group chosen, the foreignObject in it failing.
    try expectHas(whole, "<g id=\"w4\"><g id=\"g4\"><foreignObject id=\"f4\" requiredExtensions=\"http://example.com/x\" width=\"10\" height=\"10\"></foreignObject></g></g>");
    try expectHasNot(whole, "fallback4");
    // An element of SVG's the HTML parser made of a <math>, and a
    // <title>: chosen, nothing drawn.
    try expectHas(whole, "<g id=\"w5\"><math><mi>x</mi></math></g>");
    try expectHas(whole, "<g id=\"w6\"><title>t</title></g>");
    try expectHasNot(whole, "fallback5");
    try expectHasNot(whole, "fallback6");
}

test "the groups around a foreignObject less opaque, blended or isolated: drawn by the page as open and close around their slices and the foreignObject, their effects undone in every slice; a group that holds none keeps its own" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200><rect id=r0 width=1 height=1 />
        \\<g id=o class=half><rect id=r1 width=1 height=1 /><g id=b class=multiply><foreignObject id=f width=10 height=10>a</foreignObject></g><rect id=r2 width=1 height=1 /></g>
        \\<g id=k class=half><rect id=r3 width=1 height=1 /></g></svg>
    , "en");
    defer w.deinit();
    var room: [32]u8 = undefined;
    try testing.expectEqualStrings("S(S(F0)S)S", w.shape(&room));
    try testing.expectEqual(@as(f32, 0.5), w.out.items[1].open.style.box.opacity);
    try testing.expectEqual(css.BlendMode.multiply, w.out.items[3].open.style.box.mix_blend_mode);
    for ([_]usize{ 0, 2, 6, 8 }, 0..) |i, n| {
        const one = try w.file(w.out.items[i].slice);
        try expectHas(one, "<g id=\"o\" class=\"half\" style=\"opacity:0.5;opacity:1!important\">");
        try expectHas(one, "<g id=\"b\" class=\"multiply\" style=\"mix-blend-mode:multiply;mix-blend-mode:normal!important\">");
        // The group that holds no foreignObject keeps its opacity.
        try expectHas(one, "<g id=\"k\" class=\"half\" style=\"opacity:0.5\">");
        // Each slice its own graphic alone.
        const ids = [_][]const u8{ "r0", "r1", "r2", "k" };
        for (ids, 0..) |id, m| {
            var tag: [64]u8 = undefined;
            const start = try std.fmt.bufPrint(&tag, "<g style=\"display:none\"><{s} id=\"{s}\"", .{ if (m == 3) "g" else "rect", id });
            if (m == n) try expectHasNot(one, start) else try expectHas(one, start);
        }
    }
    // The whole file as before: every effect its own.
    const whole = try w.file(w.out.whole);
    try expectHas(whole, "<g id=\"o\" class=\"half\" style=\"opacity:0.5\">");
}

test "past max_slices slices: all graphics in one slice, the whole file, first; then every foreignObject in its groups" {
    var w: Written = undefined;
    try w.init(
        \\<svg id=s width=300 height=200><rect /><foreignObject width=1 height=1>0</foreignObject><rect /><foreignObject width=1 height=1>1</foreignObject>
        \\<rect /><foreignObject width=1 height=1>2</foreignObject><rect /><foreignObject width=1 height=1>3</foreignObject>
        \\<rect /><foreignObject width=1 height=1>4</foreignObject><rect /><g class=half><foreignObject width=1 height=1>5</foreignObject><rect /><foreignObject width=1 height=1>6</foreignObject></g>
        \\<rect /><foreignObject width=1 height=1>7</foreignObject><rect /></svg>
    , "en");
    defer w.deinit();
    var room: [64]u8 = undefined;
    try testing.expectEqualStrings("SF0F1F2F3F4(F5F6)F7", w.shape(&room));
    try testing.expectEqual(w.out.whole.ptr, w.out.items[0].slice.ptr);
}

// --- where a foreignObject is placed (svg_space.place) --------------------------------------

/// A style for one element of a scene, by its id: the UA sheet's box
/// group but for what is given.
const Look = struct {
    id: []const u8,
    box: css.Box = Kit.plain_box,
    effects: css.Effects = .{},
    font_size: f32 = 16,
};

/// A foreignObject's box group of `width` by `height` pixels, as its
/// attributes' hints compute.
fn sized(width: f32, height: f32) css.Box {
    var box = Kit.plain_box;
    box.width = .{ .kind = .length_percentage, .value = .{ .px = width } };
    box.height = .{ .kind = .length_percentage, .value = .{ .px = height } };
    return box;
}

fn percentSized(width: f32, height: f32) css.Box {
    var box = Kit.plain_box;
    box.width = .{ .kind = .length_percentage, .value = .{ .percent = width, .kind = .percentage } };
    box.height = .{ .kind = .length_percentage, .value = .{ .percent = height, .kind = .percentage } };
    return box;
}

/// `<foreignObject id=f>` of `<svg id=s>` in `html`, its svg's content
/// box `content`, placed: what `place` gives and the bounding box of
/// its border box drawn through its matrix - as Chrome 158's
/// getBoundingClientRect has it, the svg at 0, 0.
const Scene = struct {
    placed: svg_space.Placed,
    clips: [svg_space.max_clips]box_mod.SvgClip,
    rect: [4]f32,

    fn of(html: []const u8, content: [2]f32, looks: []const Look) !Scene {
        const doc = (try parse.parse(memory, html, .{})).doc;
        defer doc.destroy();
        const top = doc.public.node;
        const root = inline_svg.byId(top, "s").?;
        const fo = inline_svg.byId(top, "f").?;
        var kit: Kit = .{};
        const styleOf = struct {
            fn of(k: *Kit, node: *const Node, given: []const Look) *const css.Style {
                const id = tree.attributeValue(node, "id") orelse "";
                for (given) |l| {
                    if (mem.eql(u8, l.id, id)) return k.withAll(l.box, l.effects, l.font_size);
                }
                return k.withAll(Kit.plain_box, .{}, 16);
            }
        }.of;
        // The SVG elements between the root and it, outermost first.
        var chain: [16]box_mod.SvgAncestor = undefined;
        var count: usize = 0;
        var up = fo.parent.?;
        while (up != root) : (up = up.parent.?) count += 1;
        up = fo.parent.?;
        var i = count;
        while (up != root) : (up = up.parent.?) {
            i -= 1;
            chain[i] = .{ .node = up, .style = styleOf(&kit, up, looks) };
        }
        var scene: Scene = undefined;
        scene.placed = svg_space.place(root, chain[0..count], fo, styleOf(&kit, fo, looks), content, 1, &scene.clips, false);
        const m = scene.placed.matrix;
        const w = scene.placed.width;
        const h = scene.placed.height;
        var low = [2]f32{ std.math.inf(f32), std.math.inf(f32) };
        var high = [2]f32{ -std.math.inf(f32), -std.math.inf(f32) };
        for ([_][2]f32{ .{ 0, 0 }, .{ w, 0 }, .{ 0, h }, .{ w, h } }) |corner| {
            const p = m.apply(.{ .x = corner[0], .y = corner[1] });
            low = .{ @min(low[0], p.x), @min(low[1], p.y) };
            high = .{ @max(high[0], p.x), @max(high[1], p.y) };
        }
        scene.rect = .{ low[0], low[1], high[0] - low[0], high[1] - low[1] };
        return scene;
    }

    fn expectRect(scene: *const Scene, want: [4]f32) !void {
        for (scene.rect, want) |got, w| {
            if (@abs(got - w) > 0.05) {
                std.debug.print("rect {d},{d},{d},{d}, Chrome {d},{d},{d},{d}\n", .{ scene.rect[0], scene.rect[1], scene.rect[2], scene.rect[3], want[0], want[1], want[2], want[3] });
                return error.TestUnexpectedResult;
            }
        }
    }
};

fn turn(kind: css.TransformKind, values: []const f32) css.Transform {
    var t = css.Transform{ .kind = kind };
    for (values, 0..) |v, i| t.values[i] = v;
    return t;
}

test "placed as Chrome 158 places it (table 1): its border box its x, y, width and height in user units" {
    const s = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=20 y=30 width=100 height=50><div>Hello</div></foreignObject></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try s.expectRect(.{ 20, 30, 100, 50 });
    try testing.expectEqual(@as(f32, 100), s.placed.width);
    try testing.expectEqual(@as(f32, 50), s.placed.height);
    try testing.expectEqual(@as(u32, 0), s.placed.clip_count);
}

test "a viewBox and every preserveAspectRatio (table 3): 2x; meet, none, xMinYMin slice, xMaxYMax meet, xMidYMid slice; a viewBox not at 0 0" {
    const two = try Scene.of(
        \\<svg id=s width=400 height=200 viewBox="0 0 200 100"><foreignObject id=f x=10 y=10 width=100 height=50 /></svg>
    , .{ 400, 200 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try two.expectRect(.{ 20, 20, 200, 100 });
    // Laid out in user units: the size before the matrix.
    try testing.expectEqual(@as(f32, 100), two.placed.width);
    const cases = [_]struct { par: []const u8, want: [4]f32 }{
        .{ .par = "", .want = .{ 120, 20, 100, 100 } },
        .{ .par = "none", .want = .{ 40, 20, 200, 100 } },
        .{ .par = "xMinYMin slice", .want = .{ 40, 40, 200, 200 } },
        .{ .par = "xMaxYMax meet", .want = .{ 220, 20, 100, 100 } },
        .{ .par = "xMidYMid slice", .want = .{ 40, -60, 200, 200 } },
    };
    for (cases) |c| {
        var html: [256]u8 = undefined;
        const text = try std.fmt.bufPrint(&html, "<svg id=s width=400 height=200 viewBox=\"0 0 100 100\" preserveAspectRatio=\"{s}\"><foreignObject id=f x=10 y=10 width=50 height=50 /></svg>", .{c.par});
        const s = try Scene.of(text, .{ 400, 200 }, &.{.{ .id = "f", .box = sized(50, 50) }});
        try s.expectRect(c.want);
    }
    const moved = try Scene.of(
        \\<svg id=s width=400 height=200 viewBox="-50 -20 200 100"><foreignObject id=f width=100 height=50 /></svg>
    , .{ 400, 200 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try moved.expectRect(.{ 100, 40, 200, 100 });
}

test "transforms (table 4): a group's attribute, turned; the foreignObject's own attribute before its x and y; skewX; rotate about a point" {
    const g = try Scene.of(
        \\<svg id=s width=400 height=300><g transform="translate(50,20) rotate(30)"><foreignObject id=f width=100 height=50 /></g></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try g.expectRect(.{ 25, 20, 111.6, 93.3 });
    const gxy = try Scene.of(
        \\<svg id=s width=400 height=300><g transform="translate(50,20) rotate(30)"><foreignObject id=f x=20 y=10 width=100 height=50 /></g></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try gxy.expectRect(.{ 37.32, 38.66, 111.6, 93.3 });
    const own = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=10 y=10 width=100 height=50 transform="translate(30,10) scale(1.5)" /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try own.expectRect(.{ 45, 25, 150, 75 });
    const turned = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=10 y=10 width=100 height=50 transform="rotate(30)" /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try turned.expectRect(.{ -21.34, 13.66, 111.6, 93.3 });
    const skewed = try Scene.of(
        \\<svg id=s width=400 height=300><g transform="skewX(30)"><foreignObject id=f width=100 height=50 /></g></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try skewed.expectRect(.{ 0, 0, 128.87, 50 });
    // Table 14: about 100 100, commas and spaces.
    const about = try Scene.of(
        \\<svg id=s width=400 height=400><g transform=" rotate( 90, 100 100 ) "><foreignObject id=f x=50 y=50 width=200 height=100 /></g></svg>
    , .{ 400, 400 }, &.{.{ .id = "f", .box = sized(200, 100) }});
    try about.expectRect(.{ 50, 50, 100, 200 });
    // An attribute in error is none.
    const wrong = try Scene.of(
        \\<svg id=s width=400 height=300><g transform="rotate(30deg)"><foreignObject id=f x=10 y=10 width=100 height=50 /></g></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try wrong.expectRect(.{ 10, 10, 100, 50 });
}

test "CSS transforms on the foreignObject (table 4, rule 15): in the attribute's place, about 0 0 of the view box; fill-box about its centre; 50% 50% of the view box; translate and scale" {
    const rotate = [_]css.Transform{turn(.rotate, &.{30})};
    var box = sized(100, 50);
    box.transforms = &rotate;
    box.transform_count = 1;
    const css_turned = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=50 y=50 width=100 height=50 /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = box }});
    try css_turned.expectRect(.{ -6.7, 68.3, 111.6, 93.3 });
    var centred = box;
    centred.transform_origin = .{ .x = .{ .percent = 50, .kind = .percentage }, .y = .{ .percent = 50, .kind = .percentage } };
    const fill = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=50 y=50 width=100 height=50 /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = centred, .effects = .{ .transform_box = .fill_box } }});
    try fill.expectRect(.{ 44.2, 28.35, 111.6, 93.3 });
    const view = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=50 y=50 width=100 height=50 /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = centred }});
    try view.expectRect(.{ 95.1, -11.6, 111.6, 93.3 });
    // The attribute's translate(100,0) replaced by CSS's.
    const down = [_]css.Transform{.{ .kind = .translate, .x = .{}, .y = .{ .px = 100 } }};
    var replaced = sized(100, 50);
    replaced.transforms = &down;
    replaced.transform_count = 1;
    const both = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=50 y=50 width=100 height=50 transform="translate(100,0)" /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = replaced }});
    try both.expectRect(.{ 50, 150, 100, 50 });
    const moved_scaled = [_]css.Transform{ .{ .kind = .translate, .x = .{ .px = 10 }, .y = .{ .px = 20 } }, turn(.scale, &.{ 2, 2 }) };
    var twice = sized(100, 50);
    twice.transforms = &moved_scaled;
    twice.transform_count = 2;
    const scaled = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=50 y=50 width=100 height=50 /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = twice }});
    try scaled.expectRect(.{ 110, 120, 200, 100 });
    // CSS's `translate` and `rotate` before the attribute.
    const props = try Scene.of(
        \\<svg id=s width=400 height=300><foreignObject id=f x=10 y=10 width=100 height=50 transform="scale(1.5)" /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50), .effects = .{ .translate = .{ .none = false, .x = .{ .px = 30 }, .y = .{ .px = 10 } } } }});
    try props.expectRect(.{ 45, 25, 150, 75 });
}

test "nested svg viewports (table 4, rule 16): placed by x and y, scaled by a viewBox, cutting the foreignObject off at their viewport unless their overflow is visible; one of no size draws nothing" {
    var hidden = Kit.plain_box;
    hidden.overflow_x = .hidden;
    hidden.overflow_y = .hidden;
    const nested = try Scene.of(
        \\<svg id=s width=400 height=300><svg id=n x=40 y=50 width=200 height=100><foreignObject id=f x=10 y=10 width=100 height=50 /></svg></svg>
    , .{ 400, 300 }, &.{ .{ .id = "f", .box = sized(100, 50) }, .{ .id = "n", .box = hidden } });
    try nested.expectRect(.{ 50, 60, 100, 50 });
    try testing.expectEqual(@as(u32, 1), nested.placed.clip_count);
    try testing.expectEqual([4]f32{ 40, 50, 200, 100 }, nested.clips[0].rect);
    try testing.expect(nested.clips[0].matrix.isIdentity());
    const boxed = try Scene.of(
        \\<svg id=s width=400 height=300><svg id=n x=40 y=50 width=200 height=100 viewBox="0 0 100 50"><foreignObject id=f x=10 y=10 width=100 height=50 /></svg></svg>
    , .{ 400, 300 }, &.{ .{ .id = "f", .box = sized(100, 50) }, .{ .id = "n", .box = hidden } });
    try boxed.expectRect(.{ 60, 70, 200, 100 });
    try testing.expectEqual([4]f32{ 40, 50, 200, 100 }, boxed.clips[0].rect);
    // In a group turned: the clip in the group's units.
    const turned = try Scene.of(
        \\<svg id=s width=400 height=300><g transform="translate(5,6)"><svg id=n x=40 y=50 width=60 height=30><foreignObject id=f x=10 y=10 width=100 height=50 /></svg></g></svg>
    , .{ 400, 300 }, &.{ .{ .id = "f", .box = sized(100, 50) }, .{ .id = "n", .box = hidden } });
    try turned.expectRect(.{ 55, 66, 100, 50 });
    try testing.expectEqual([4]f32{ 40, 50, 60, 30 }, turned.clips[0].rect);
    try testing.expectEqual(@as(f32, 5), turned.clips[0].matrix.e);
    // Overflow visible (and auto): not cut off.
    const shown = try Scene.of(
        \\<svg id=s width=400 height=300><svg id=n x=40 y=50 width=60 height=30><foreignObject id=f x=10 y=10 width=100 height=50 /></svg></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try testing.expectEqual(@as(u32, 0), shown.placed.clip_count);
    // Of no size, or a viewBox of none: an empty clip.
    const flat = try Scene.of(
        \\<svg id=s width=400 height=300><svg id=n x=40 y=50 width=0 height=30><foreignObject id=f width=100 height=50 /></svg></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try testing.expectEqual(@as(u32, 1), flat.placed.clip_count);
    try testing.expectEqual([4]f32{ 0, 0, 0, 0 }, flat.clips[0].rect);
    const none = try Scene.of(
        \\<svg id=s width=400 height=300 viewBox="0 0 0 10"><foreignObject id=f width=100 height=50 /></svg>
    , .{ 400, 300 }, &.{.{ .id = "f", .box = sized(100, 50) }});
    try testing.expectEqual(@as(u32, 1), none.placed.clip_count);
}

test "percentages and units (table 5, rule 9): of the nearest viewport in user units - the svg's, its viewBox's, a nested svg's; in, cm, em of the foreignObject's font, rem" {
    const plain = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=10% y=10% width=50% height=50% /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = percentSized(50, 50) }});
    try plain.expectRect(.{ 30, 20, 150, 100 });
    const viewbox = try Scene.of(
        \\<svg id=s width=300 height=200 viewBox="0 0 600 400"><foreignObject id=f x=10% y=10% width=50% height=50% /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = percentSized(50, 50) }});
    try viewbox.expectRect(.{ 30, 20, 150, 100 });
    try testing.expectEqual(@as(f32, 300), viewbox.placed.width);
    const narrow = try Scene.of(
        \\<svg id=s width=300 height=200 viewBox="0 0 100 400"><foreignObject id=f x=10% y=10% width=50% height=50% /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = percentSized(50, 50) }});
    try narrow.expectRect(.{ 130, 20, 25, 100 });
    const nested = try Scene.of(
        \\<svg id=s width=300 height=200><svg x=50 y=50 width=100 height=80><foreignObject id=f x=10% y=10% width=50% height=50% /></svg></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = percentSized(50, 50) }});
    try nested.expectRect(.{ 60, 58, 50, 40 });
    // calc(50% + 10px).
    var sum = Kit.plain_box;
    sum.width = .{ .kind = .length_percentage, .value = .{ .px = 10, .percent = 50, .kind = .both } };
    sum.height = .{ .kind = .length_percentage, .value = .{ .px = 50 } };
    const calc = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=20 y=30 /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sum }});
    try calc.expectRect(.{ 20, 30, 160, 50 });
    const units = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=1in y=1cm /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(160, 22.03) }});
    try units.expectRect(.{ 96, 37.8, 160, 22.03 });
    const em = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=1em y=1em /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(200, 60), .font_size = 20 }});
    try em.expectRect(.{ 20, 20, 200, 60 });
    const own = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=1em y=1em /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(100, 30), .font_size = 10 }});
    try own.expectRect(.{ 10, 10, 100, 30 });
    const rem = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=1rem y="1REM " /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(80, 48), .font_size = 10 }});
    try rem.expectRect(.{ 16, 16, 80, 48 });
}

test "no size (table 5, rule 7): auto, missing and negative are 0; x and y not lengths are 0" {
    const auto = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=20 y=30 /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f" }});
    try auto.expectRect(.{ 20, 30, 0, 0 });
    try testing.expectEqual(@as(f32, 0), auto.placed.width);
    const negative = try Scene.of(
        \\<svg id=s width=300 height=200><foreignObject id=f x=abc y=30 /></svg>
    , .{ 300, 200 }, &.{.{ .id = "f", .box = sized(-10, 50) }});
    try negative.expectRect(.{ 0, 30, 0, 50 });
}

test "presentation hints (1.59): a foreignObject's width, height and text-overflow, as Blink maps them, and its x and y (1.79, geometry properties); pointer-events; an <svg> straight in a foreignObject outermost, its width and height hints; a nested one's not" {
    const doc = (try parse.parse(memory,
        \\<svg width=300 height=200><foreignObject id=f x=3 y=4 width=100 height=50% text-overflow=ellipsis overflow=visible transform="scale(2)" pointer-events=none><svg id=in width=10 height=20></svg></foreignObject><svg id=nested width=7 height=8 /></svg>
    , .{})).doc;
    defer doc.destroy();
    const top = doc.public.node;
    const Names = struct {
        fn of(node: *const Node, into: *[8][]const u8) []const []const u8 {
            var room: [inline_svg.max_hints]css.Hint = undefined;
            const n = inline_svg.hintsOf(node, &room);
            for (room[0..n], 0..) |h, i| into[i] = mem.span(h.name);
            return into[0..n];
        }
    };
    var names: [8][]const u8 = undefined;
    const fo = Names.of(inline_svg.byId(top, "f").?, &names);
    try testing.expectEqual(@as(usize, 7), fo.len);
    try testing.expectEqualStrings("x", fo[0]);
    try testing.expectEqualStrings("y", fo[1]);
    try testing.expectEqualStrings("width", fo[2]);
    try testing.expectEqualStrings("height", fo[3]);
    try testing.expectEqualStrings("text-overflow", fo[4]);
    try testing.expectEqualStrings("overflow", fo[5]);
    try testing.expectEqualStrings("pointer-events", fo[6]);
    const inner = Names.of(inline_svg.byId(top, "in").?, &names);
    try testing.expectEqual(@as(usize, 2), inner.len);
    try testing.expectEqualStrings("width", inner[0]);
    try testing.expectEqual(@as(usize, 0), Names.of(inline_svg.byId(top, "nested").?, &names).len);
}
