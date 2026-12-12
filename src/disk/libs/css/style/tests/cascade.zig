// SPDX-License-Identifier: MIT
//! Host tests of the cascade: trees walked through sheets of every
//! origin, and the values that win checked - origins and `!important`,
//! the style attribute and the hints, layers, scopes, specificity and
//! order, the `revert` keywords, inheritance, custom properties and
//! registrations, logical properties, nesting, media, imports,
//! pseudo-elements, and `:has()` over both walks.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;
const Settings = cascade_module.Settings;

const testing = std.testing;

/// An element of a test's tree.
const Node = struct {
    name: [:0]const u8 = "div",
    id: ?[*:0]const u8 = null,
    classes: []const [*:0]const u8 = &.{},
    attributes: []const css.Attribute = &.{},
    /// Its `style` attribute.
    style: ?[]const u8 = null,
    /// Its presentational hints.
    hints: ?[]const u8 = null,
    state: css.ElementState = .{},
    rtl: bool = false,
    /// Its content box as a size container, once laid out.
    container: ?[2]f32 = null,
    /// What the test calls it, to find its style by.
    label: []const u8 = "",
    children: []const Node = &.{},
};

const Sheet = struct {
    text: []const u8,
    origin: sheet_module.Origin = .author,
    media: ?[]const u8 = null,
    /// The address its `url()`s are read against.
    address: ?[]const u8 = null,
    /// Sheets for its imports, in order.
    imports: []const Sheet = &.{},
};

const Found = struct {
    label: []const u8,
    style: ?*const css.Style,
    before: ?*const css.Style = null,
    after: ?*const css.Style = null,
    marker: ?*const css.Style = null,
};

/// A page: its sheets, a cascade, and what a walk found.
const Page = struct {
    cascade: *Cascade,
    sheets: std.ArrayList(*sheet_module.Sheet) = .empty,
    blocks: std.ArrayList(*sheet_module.Declarations) = .empty,
    found: std.ArrayList(Found) = .empty,
    marks: []u32 = &.{},
    words: u32 = 0,
    count: usize = 0,
    /// Selector lists matched against each element styled, and the
    /// matches: "<label> <the list's number>".
    queries: []const *cascade_module.Standalone = &.{},
    matched: std.ArrayList([]const u8) = .empty,
    /// The element made `:scope` to the queries once entered.
    scope_label: []const u8 = "",

    fn init(sheets: []const Sheet, settings: Settings) !Page {
        var page = Page{ .cascade = try Cascade.init(test_memory, settings) };
        errdefer page.deinit();
        for (sheets) |s| {
            const made = try page.read(s);
            try page.cascade.addSheet(made);
        }
        return page;
    }

    fn read(page: *Page, s: Sheet) !*sheet_module.Sheet {
        const made = try sheet_module.parse(test_memory, s.text, .{ .origin = s.origin, .media = s.media, .address = s.address });
        try page.sheets.append(testing.allocator, made);
        for (s.imports, 0..) |imported, i| {
            const sub = try sheet_module.parse(test_memory, imported.text, .{ .origin = s.origin });
            if (!made.attach(@intCast(i), sub)) sheet_module.dispose(sub);
        }
        return made;
    }

    fn deinit(page: *Page) void {
        page.cascade.deinit();
        for (page.sheets.items) |s| sheet_module.dispose(s);
        page.sheets.deinit(testing.allocator);
        for (page.blocks.items) |b| sheet_module.disposeDeclarations(b);
        page.blocks.deinit(testing.allocator);
        page.found.deinit(testing.allocator);
        for (page.matched.items) |m| testing.allocator.free(m);
        page.matched.deinit(testing.allocator);
        testing.allocator.free(page.marks);
    }

    /// The tree walked: twice when the sheets look ahead, once marking.
    fn walk(page: *Page, roots: []const Node) !void {
        page.found.clearRetainingCapacity();
        if (try page.cascade.usesLookAhead()) {
            page.words = try page.cascade.markWords();
            const nodes = countNodes(roots);
            testing.allocator.free(page.marks);
            page.marks = try testing.allocator.alloc(u32, nodes * page.words);
            @memset(page.marks, 0);
            var settings = page.cascade.settings;
            settings.mark_walk = true;
            page.cascade.reset(settings);
            page.count = 0;
            try page.walkList(roots, true);
            settings.mark_walk = false;
            page.cascade.reset(settings);
        }
        page.count = 0;
        try page.walkList(roots, true);
    }

    fn walkList(page: *Page, nodes: []const Node, root: bool) !void {
        for (nodes, 0..) |*node, i| {
            var type_index: u32 = 1;
            var type_count: u32 = 0;
            for (nodes, 0..) |*other, k| {
                if (!std.mem.eql(u8, other.name, node.name)) continue;
                type_count += 1;
                if (k < i) type_index += 1;
            }
            var e = css.Element{
                .name = node.name,
                .id = node.id,
                .classes = node.classes.ptr,
                .class_count = @intCast(node.classes.len),
                .attributes = node.attributes.ptr,
                .attribute_count = @intCast(node.attributes.len),
                .state = node.state,
                .index = @intCast(i + 1),
                .count = @intCast(nodes.len),
                .type_index = type_index,
                .type_count = type_count,
                .flags = .{ .root = root, .empty = node.children.len == 0, .rtl = node.rtl, .container_laid = node.container != null },
            };
            if (node.container) |size| {
                e.container_width = size[0];
                e.container_height = size[1];
            }
            if (page.words > 0) e.marks = page.marks[page.count * page.words ..].ptr;
            page.count += 1;
            if (node.style) |text| {
                const block = try sheet_module.parseDeclarations(test_memory, text);
                try page.blocks.append(testing.allocator, block);
                e.style = @ptrCast(block);
            }
            if (node.hints) |text| {
                const block = try sheet_module.parseDeclarations(test_memory, text);
                try page.blocks.append(testing.allocator, block);
                e.hints = @ptrCast(block);
            }
            const got = try page.cascade.enter(&e);
            if (got != null) {
                try page.found.append(testing.allocator, .{
                    .label = node.label,
                    .style = got,
                    .before = try page.cascade.stylePseudo(.before),
                    .after = try page.cascade.stylePseudo(.after),
                    .marker = try page.cascade.stylePseudo(.marker),
                });
                if (page.scope_label.len > 0 and std.mem.eql(u8, node.label, page.scope_label)) page.cascade.scopeElement();
                for (page.queries, 0..) |query, n| {
                    if (try page.cascade.matchStandalone(query)) {
                        try page.matched.append(testing.allocator, try std.fmt.allocPrint(testing.allocator, "{s} {d}", .{ node.label, n }));
                    }
                }
            }
            try page.walkList(node.children, false);
            page.cascade.leave();
        }
    }

    fn of(page: *const Page, label: []const u8) *const Found {
        for (page.found.items) |*f| if (std.mem.eql(u8, f.label, label)) return f;
        std.debug.panic("no element labelled {s}", .{label});
    }

    fn style(page: *const Page, label: []const u8) *const css.Style {
        return page.of(label).style.?;
    }
};

fn countNodes(nodes: []const Node) usize {
    var n: usize = nodes.len;
    for (nodes) |node| n += countNodes(node.children);
    return n;
}

/// The colour `color` came to, as 0xAARRGGBB.
fn colourOf(page: *const Page, label: []const u8) u32 {
    return page.style(label).text.color.argb;
}

const red: u32 = 0xFFFF0000;
const green: u32 = 0xFF008000;
const blue: u32 = 0xFF0000FF;
const black: u32 = 0xFF000000;
const purple: u32 = 0xFF800080;

fn expectColour(page: *const Page, label: []const u8, expected: u32) !void {
    const got = colourOf(page, label);
    if (got != expected) {
        std.debug.print("{s}: colour 0x{X:0>8}, not 0x{X:0>8}\n", .{ label, got, expected });
        return error.TestExpectedEqual;
    }
}

/// One `<p>` in a `<div>`, the p labelled `p`, the div `div`.
fn onePage(sheets: []const Sheet, p: Node) !Page {
    var page = try Page.init(sheets, .{});
    errdefer page.deinit();
    var child = p;
    child.label = "p";
    if (child.name.len == 3 and std.mem.eql(u8, child.name, "div")) child.name = "p";
    const tree = [_]Node{.{ .label = "div", .children = &.{child} }};
    try page.walk(&tree);
    return page;
}

fn colourIn(sheets: []const Sheet, p: Node) !u32 {
    var page = try onePage(sheets, p);
    defer page.deinit();
    return colourOf(&page, "p");
}

fn expectColourIn(sheets: []const Sheet, p: Node, expected: u32) !void {
    const got = try colourIn(sheets, p);
    if (got != expected) {
        std.debug.print("colour 0x{X:0>8}, not 0x{X:0>8}, with:\n", .{ got, expected });
        for (sheets) |s| std.debug.print("  {s}: {s}\n", .{ @tagName(s.origin), s.text });
        return error.TestExpectedEqual;
    }
}

const p_node = Node{ .name = "p" };

test "origins and importance" {
    // The system's important declarations above all; the user's above
    // the page's when both are important.
    try expectColourIn(&.{
        .{ .origin = .user_agent, .text = "p { color: red !important }" },
        .{ .origin = .user, .text = "p { color: blue }" },
        .{ .text = "p { color: green !important }" },
    }, p_node, red);
    try expectColourIn(&.{
        .{ .origin = .user, .text = "p { color: blue !important }" },
        .{ .text = "p { color: green !important }" },
    }, p_node, blue);
    // Normal: the page's above the user's above the system's, whatever
    // the order they were added in.
    try expectColourIn(&.{
        .{ .text = "p { color: green }" },
        .{ .origin = .user, .text = "p { color: blue }" },
        .{ .origin = .user_agent, .text = "p { color: red }" },
    }, p_node, green);
    try expectColourIn(&.{
        .{ .origin = .user, .text = "p { color: blue }" },
        .{ .origin = .user_agent, .text = "p { color: red }" },
    }, p_node, blue);
    // Important over normal in one origin, whatever the specificity.
    try expectColourIn(&.{.{ .text = "p { color: green !important } #a { color: red }" }}, .{ .name = "p", .id = "a" }, green);
}

test "specificity, then order" {
    const p = Node{ .name = "p", .id = "a", .classes = &.{"x"} };
    try expectColourIn(&.{.{ .text = "#a { color: red } p.x { color: blue } p { color: green }" }}, p, red);
    try expectColourIn(&.{.{ .text = ".x { color: red } .x { color: blue }" }}, p, blue);
    try expectColourIn(&.{.{ .text = ".x { color: red } p { color: blue }" }}, p, red);
    // :where() counts nothing, :is() its most specific argument.
    try expectColourIn(&.{.{ .text = ":where(#a) { color: red } p { color: blue }" }}, p, blue);
    try expectColourIn(&.{.{ .text = ":is(#a, p) { color: red } p.x { color: blue }" }}, p, red);
    // A rule that matches by two of its selectors counts by the more
    // specific.
    try expectColourIn(&.{.{ .text = "p, #a { color: red } p.x { color: blue }" }}, p, red);
    // Later sheets after earlier ones.
    try expectColourIn(&.{ .{ .text = "p { color: red }" }, .{ .text = "p { color: blue }" } }, p, blue);
}

test "the style attribute and the hints" {
    const sheet = [_]Sheet{.{ .text = "#a { color: red; background-color: red !important }" }};
    var page = try onePage(&sheet, .{ .name = "p", .id = "a", .style = "color: blue; background-color: blue" });
    defer page.deinit();
    try expectColour(&page, "p", blue);
    try testing.expectEqual(red, page.style("p").background.color.argb);
    // The attribute's important declarations over the sheet's.
    try expectColourIn(&.{.{ .text = "#a { color: red !important }" }}, .{ .name = "p", .id = "a", .style = "color: green !important" }, green);
    // The hints below every rule of the page's, layered or not...
    try expectColourIn(&.{.{ .text = "@layer a { p { color: red } }" }}, .{ .name = "p", .hints = "color: blue" }, red);
    try expectColourIn(&.{.{ .text = "* { color: red }" }}, .{ .name = "p", .hints = "color: blue" }, red);
    // ... and over the user's and the system's.
    try expectColourIn(&.{.{ .origin = .user_agent, .text = "p { color: red }" }}, .{ .name = "p", .hints = "color: blue" }, blue);
}

test "a background's layers, its pictures with the address of the sheet they are in" {
    const sheets = [_]Sheet{.{
        .text = "p { background: url(dots.png) repeat-x, url(\"../pics/ground.jpg\") right 10px top 20px / cover }",
        .address = "styles/site.css",
    }};
    var page = try onePage(&sheets, p_node);
    defer page.deinit();
    const bg = page.style("p").background;
    try testing.expectEqual(@as(u32, 2), bg.image_count);
    try testing.expectEqualStrings("dots.png", std.mem.span(bg.images.?[0].url.?));
    try testing.expectEqualStrings("styles/site.css", std.mem.span(bg.images.?[0].base.?));
    try testing.expectEqualStrings("../pics/ground.jpg", std.mem.span(bg.images.?[1].url.?));
    // An item a layer in each list: what the first layer does not give
    // is initial.
    try testing.expectEqual(@as(u32, 2), bg.repeat_count);
    try testing.expectEqual(css.BackgroundRepeat{ .x = .repeat, .y = .no_repeat }, bg.repeats.?[0]);
    try testing.expectEqual(css.BackgroundRepeat{}, bg.repeats.?[1]);
    try testing.expectEqual(@as(u32, 2), bg.size_count);
    try testing.expectEqual(css.BackgroundSizeKind.size, bg.sizes.?[0].kind);
    try testing.expectEqual(css.SizeKind.auto, bg.sizes.?[0].width.kind);
    try testing.expectEqual(css.BackgroundSizeKind.cover, bg.sizes.?[1].kind);
    try testing.expectEqual(@as(u32, 2), bg.position_x_count);
    try testing.expectEqual(css.LengthPercentage{ .kind = .percentage }, bg.positions_x.?[0]);
    try testing.expectEqual(css.LengthPercentage{ .percent = 100, .px = -10, .kind = .both }, bg.positions_x.?[1]);
    try testing.expectEqual(css.LengthPercentage{ .px = 20, .kind = .length }, bg.positions_y.?[1]);
    try testing.expectEqual(@as(u32, 2), bg.origin_count);
    try testing.expectEqual(css.VisualBox.padding_box, bg.origins.?[1]);
    try testing.expectEqual(css.VisualBox.border_box, bg.clips.?[1]);
    // One layer: what it does not give is the initial value alone.
    var one = try onePage(&.{.{ .text = "p { background: url(a.png) content-box }" }}, p_node);
    defer one.deinit();
    const alone = one.style("p").background;
    try testing.expectEqual(@as(u32, 1), alone.image_count);
    try testing.expectEqual(@as(?[*:0]const u8, null), alone.images.?[0].base);
    try testing.expectEqual(@as(u32, 0), alone.repeat_count);
    try testing.expectEqual(css.VisualBox.content_box, alone.origins.?[0]);
    try testing.expectEqual(css.VisualBox.content_box, alone.clips.?[0]);
    // Written in a style attribute: read against the document's address.
    var own = try onePage(&.{}, .{ .name = "p", .style = "background-image: url(a.png), none" });
    defer own.deinit();
    const images = own.style("p").background.images.?;
    try testing.expectEqualStrings("a.png", std.mem.span(images[0].url.?));
    try testing.expectEqual(@as(?[*:0]const u8, null), images[0].base);
    try testing.expectEqual(@as(?[*:0]const u8, null), images[1].url);
}

test "layers" {
    // The later layer over the earlier, as first named.
    try expectColourIn(&.{.{ .text = "@layer a, b; @layer b { p { color: blue } } @layer a { p { color: red } }" }}, p_node, blue);
    // What is in no layer over every layer.
    try expectColourIn(&.{.{ .text = "p { color: green } @layer b { p { color: blue } }" }}, p_node, green);
    // Important: the earlier layer over the later, and both over what
    // is in none.
    try expectColourIn(&.{.{ .text = "@layer a { p { color: red !important } } @layer b { p { color: blue !important } } p { color: green !important }" }}, p_node, red);
    // A layer's own rules over its sublayers'.
    try expectColourIn(&.{.{ .text = "@layer a { @layer x { p { color: red } } p { color: blue } }" }}, p_node, blue);
    try expectColourIn(&.{.{ .text = "@layer a { p { color: blue } } @layer a.x { p { color: red } }" }}, p_node, blue);
    // Two anonymous layers are two, in order.
    try expectColourIn(&.{.{ .text = "@layer { p { color: red } } @layer { p { color: blue } }" }}, p_node, blue);
    // Layers of one name in two sheets are one, where first named.
    try expectColourIn(&.{
        .{ .text = "@layer a, b;" },
        .{ .text = "@layer b { p { color: blue } } @layer a { p { color: red } }" },
    }, p_node, blue);
    // Specificity counts only within a layer.
    try expectColourIn(&.{.{ .text = "@layer a, b; @layer a { #a { color: red } } @layer b { p { color: blue } }" }}, .{ .name = "p", .id = "a" }, blue);
}

test "scopes" {
    const tree = [_]Node{.{
        .classes = &.{"card"},
        .label = "card",
        .children = &.{.{
            .classes = &.{"inner"},
            .label = "inner",
            .children = &.{.{ .name = "p", .classes = &.{"x"}, .label = "p" }},
        }},
    }};
    const Case = struct { text: []const u8, label: []const u8, colour: u32 };
    const cases = [_]Case{
        // The nearer root wins at equal specificity, whatever the order.
        .{ .text = "@scope (.inner) { p { color: blue } } @scope (.card) { p { color: red } }", .label = "p", .colour = blue },
        // Specificity before nearness.
        .{ .text = "@scope (.card) { .x { color: red } } @scope (.inner) { p { color: blue } }", .label = "p", .colour = red },
        // A scoped rule over one in no scope at equal specificity.
        .{ .text = "@scope (.card) { p { color: red } } p { color: blue }", .label = "p", .colour = red },
        // The limit is out of the scope, and so is what is in it.
        .{ .text = "p { color: blue } @scope (.card) to (.inner) { p { color: red } }", .label = "p", .colour = blue },
        .{ .text = "div { color: blue } @scope (.card) to (.inner) { div { color: red } }", .label = "inner", .colour = blue },
        // :scope is the root.
        .{ .text = "@scope (.card) { :scope { color: red } }", .label = "card", .colour = red },
        // Declarations right in @scope are the root's.
        .{ .text = "@scope (.inner) { color: green }", .label = "inner", .colour = green },
        // A scope with no prelude in no rule is the document's.
        .{ .text = "@scope { p { color: green } }", .label = "p", .colour = green },
        // A scope's selector is not given the root's specificity.
        .{ .text = "@scope (#nothing, .card) { p { color: red } } .x { color: blue }", .label = "p", .colour = blue },
    };
    for (cases) |case| {
        var page = try Page.init(&.{.{ .text = case.text }}, .{});
        defer page.deinit();
        try page.walk(&tree);
        expectColour(&page, case.label, case.colour) catch |err| {
            std.debug.print("  with {s}\n", .{case.text});
            return err;
        };
    }
}

test "revert, revert-layer and revert-rule" {
    // revert: to the origin below.
    try expectColourIn(&.{
        .{ .origin = .user_agent, .text = "p { color: red }" },
        .{ .text = "p { color: blue } p { color: revert }" },
    }, p_node, red);
    try expectColourIn(&.{
        .{ .origin = .user_agent, .text = "p { color: red }" },
        .{ .origin = .user, .text = "p { color: green }" },
        .{ .text = "p { color: revert }" },
    }, p_node, green);
    // With nothing below, as unset: color inherits the div's.
    try expectColourIn(&.{.{ .text = "div { color: purple } p { color: revert }" }}, p_node, purple);
    // revert-layer: to the layer below.
    try expectColourIn(&.{.{ .text = "@layer a { p { color: red } } @layer b { p { color: blue } p { color: revert-layer } }" }}, p_node, red);
    // revert-rule: to the rule before, the declarations of its own rule
    // passed over too.
    try expectColourIn(&.{.{ .text = "p { color: red } p { color: blue; color: revert-rule }" }}, p_node, red);
    try expectColourIn(&.{.{ .text = "div { color: purple } p { color: revert-rule }" }}, p_node, purple);
}

test "inheritance and the explicit defaults" {
    const tree = [_]Node{.{
        .label = "div",
        .style = "color: red; border-left: 2px solid; margin-left: 7px",
        .children = &.{
            .{ .name = "p", .label = "p" },
            .{ .name = "p", .label = "inherit", .style = "margin-left: inherit; border-left-style: inherit" },
            .{ .name = "p", .label = "initial", .style = "color: initial" },
            .{ .name = "p", .label = "unset", .style = "color: unset; margin-left: unset" },
        },
    }};
    var page = try Page.init(&.{}, .{});
    defer page.deinit();
    try page.walk(&tree);
    try expectColour(&page, "p", red);
    const p = page.style("p");
    try testing.expectEqual(@as(f32, 0), p.edges.border_width[3]);
    try testing.expectEqual(css.BorderStyle.none, p.edges.border_style[3]);
    try testing.expectEqual(@as(f32, 0), p.edges.margin[3].value.px);
    const inherit = page.style("inherit");
    try testing.expectEqual(@as(f32, 7), inherit.edges.margin[3].value.px);
    try testing.expectEqual(css.BorderStyle.solid, inherit.edges.border_style[3]);
    // medium: 3px, now that the style is solid.
    try testing.expectEqual(@as(f32, 3), inherit.edges.border_width[3]);
    try expectColour(&page, "initial", black);
    try expectColour(&page, "unset", red);
    try testing.expectEqual(@as(f32, 0), page.style("unset").edges.margin[3].value.px);
    // The div's border is 2px.
    try testing.expectEqual(@as(f32, 2), page.style("div").edges.border_width[3]);
}

test "custom properties" {
    try expectColourIn(&.{.{ .text = "div { --c: red } p { color: var(--c) }" }}, p_node, red);
    try expectColourIn(&.{.{ .text = "p { color: var(--missing, blue) }" }}, p_node, blue);
    try expectColourIn(&.{.{ .text = "p { color: var(--missing, var(--also, green)) }" }}, p_node, green);
    // A cycle makes each property in it invalid.
    try expectColourIn(&.{.{ .text = "p { --a: var(--b); --b: var(--a); color: var(--a, green) }" }}, p_node, green);
    // Invalid at computed-value time: as unset, so color inherits.
    try expectColourIn(&.{.{ .text = "div { color: purple } p { --n: 10px; color: blue; color: var(--n) }" }}, p_node, purple);
    // Substituted into a shorthand.
    {
        var page = try onePage(&.{.{ .text = "p { --m: 1px 2px; margin: var(--m) }" }}, p_node);
        defer page.deinit();
        const edges = page.style("p").edges;
        try testing.expectEqual(@as(f32, 1), edges.margin[0].value.px);
        try testing.expectEqual(@as(f32, 2), edges.margin[1].value.px);
        try testing.expectEqual(@as(f32, 1), edges.margin[2].value.px);
        try testing.expectEqual(@as(f32, 2), edges.margin[3].value.px);
    }
    // Registered: a property that does not inherit starts again at its
    // initial value in each child.
    {
        const sheet =
            \\@property --len { syntax: "<length>"; inherits: false; initial-value: 5px }
            \\div { --len: 20px; margin-left: var(--len) }
            \\p { margin-left: var(--len) }
        ;
        var page = try onePage(&.{.{ .text = sheet }}, p_node);
        defer page.deinit();
        try testing.expectEqual(@as(f32, 20), page.style("div").edges.margin[3].value.px);
        try testing.expectEqual(@as(f32, 5), page.style("p").edges.margin[3].value.px);
    }
    // A value that does not fit the syntax: as unset - here inherited,
    // and the div has only the initial value.
    try expectColourIn(&.{.{ .text = "@property --col { syntax: '<color>'; inherits: true; initial-value: red } p { --col: 10px; color: var(--col) }" }}, p_node, red);
    // Registered colours are computed, so a child sees the colour.
    try expectColourIn(&.{.{ .text = "@property --col { syntax: '<color>'; inherits: true; initial-value: red } div { --col: blue } p { color: var(--col) }" }}, p_node, blue);
}

/// `p { --p<count>: green; --p<count-1>: <link to count>; ... --p0:
/// <link to 1>; color: var(--p0, red) }`: a chain of custom properties
/// `count` links long, each `link` with the next one's number in it. The
/// cascade works out a block's custom properties from the last declared
/// on, so this way round it starts at --p0 and goes down the whole chain
/// at once.
fn chainText(buffer: []u8, comptime link: []const u8, count: usize) []const u8 {
    var at: usize = 0;
    at += (std.fmt.bufPrint(buffer[at..], "p {{ --p{d}: green; ", .{count}) catch unreachable).len;
    var k = count;
    while (k > 0) {
        k -= 1;
        at += (std.fmt.bufPrint(buffer[at..], "--p{d}: " ++ link ++ "; ", .{ k, k + 1 }) catch unreachable).len;
    }
    at += (std.fmt.bufPrint(buffer[at..], "color: var(--p0, red) }}", .{}) catch unreachable).len;
    return buffer[0..at];
}

test "custom properties no deeper than 32 substitutions, references and fallbacks counted together" {
    var buffer: [48 * 40]u8 = undefined;
    // The value --p0 leads to stands as deep as the chain is long.
    try expectColourIn(&.{.{ .text = chainText(&buffer, "var(--p{d})", 32) }}, p_node, green);
    try expectColourIn(&.{.{ .text = chainText(&buffer, "var(--p{d})", 33) }}, p_node, red);
    // Each link in a fallback: two deeper for each.
    try expectColourIn(&.{.{ .text = chainText(&buffer, "var(--q, var(--p{d}))", 16) }}, p_node, green);
    try expectColourIn(&.{.{ .text = chainText(&buffer, "var(--q, var(--p{d}))", 17) }}, p_node, red);
}

test "custom properties that each name the one before twice: no longer than 1 MiB" {
    // --a0 is 10 bytes, --a<k> 11 * 2^k - 1: --a16 is 720895 bytes,
    // --a17 would be 1441791 and is invalid, so color takes the
    // fallback.
    var buffer: [64 * 20]u8 = undefined;
    var at: usize = 0;
    at += (std.fmt.bufPrint(buffer[at..], "p {{ --a0: xxxxxxxxxx; ", .{}) catch unreachable).len;
    for (1..18) |k| {
        at += (std.fmt.bufPrint(buffer[at..], "--a{d}: var(--a{d}) var(--a{d}); ", .{ k, k - 1, k - 1 }) catch unreachable).len;
    }
    const text = buffer[0..at];
    var full: [64 * 20 + 64]u8 = undefined;
    const invalid = std.fmt.bufPrint(&full, "{s}color: var(--a17, green) }}", .{text}) catch unreachable;
    try expectColourIn(&.{.{ .text = invalid }}, p_node, green);
    // --a16 fits: it is substituted, and is no colour - color is then
    // unset and inherits the initial one.
    const valid = std.fmt.bufPrint(&full, "{s}color: var(--a16, green) }}", .{text}) catch unreachable;
    try testing.expect(try colourIn(&.{.{ .text = valid }}, p_node) != green);
}

test "logical properties" {
    const Case = struct { text: []const u8, side: usize, rtl: bool = false };
    const cases = [_]Case{
        .{ .text = "margin-inline-start: 10px", .side = 3 },
        // The caller's rtl is for :dir(); the sides follow `direction`.
        .{ .text = "margin-inline-start: 10px", .side = 3, .rtl = true },
        .{ .text = "direction: rtl; margin-inline-start: 10px", .side = 1 },
        .{ .text = "direction: rtl; margin-inline-end: 10px", .side = 3 },
        .{ .text = "writing-mode: vertical-rl; margin-block-start: 10px", .side = 1 },
        .{ .text = "writing-mode: vertical-lr; margin-block-end: 10px", .side = 1 },
        .{ .text = "writing-mode: vertical-rl; margin-inline-start: 10px", .side = 0 },
        .{ .text = "writing-mode: vertical-rl; direction: rtl; margin-inline-start: 10px", .side = 2 },
        .{ .text = "margin-block: 10px 0", .side = 0 },
        // The later of a logical and a physical declaration wins.
        .{ .text = "margin-left: 1px; margin-inline-start: 10px", .side = 3 },
        .{ .text = "margin-inline-start: 1px; margin-left: 10px", .side = 3 },
    };
    for (cases) |case| {
        var page = try onePage(&.{}, .{ .name = "p", .style = case.text, .rtl = case.rtl });
        defer page.deinit();
        const margin = page.style("p").edges.margin;
        for (margin, 0..) |m, side| {
            const expected: f32 = if (side == case.side) 10 else 0;
            testing.expectEqual(expected, m.value.px) catch |err| {
                std.debug.print("side {d} with {s}\n", .{ side, case.text });
                return err;
            };
        }
    }
    // A direction inherited counts as the element's own.
    {
        var page = try onePage(&.{.{ .text = "div { direction: rtl } p { padding-inline-start: 4px }" }}, p_node);
        defer page.deinit();
        try testing.expectEqual(@as(f32, 4), page.style("p").edges.padding[1].px);
        try testing.expectEqual(@as(f32, 0), page.style("p").edges.padding[3].px);
    }
}

test "nesting" {
    const tree = [_]Node{.{
        .classes = &.{"a"},
        .label = "a",
        .children = &.{.{ .classes = &.{"b"}, .label = "b" }},
    }};
    const Case = struct { text: []const u8, a: u32, b: u32 };
    const cases = [_]Case{
        .{ .text = ".a { color: red; & .b { color: blue } }", .a = red, .b = blue },
        // Declarations after a nested rule are the parent's, after it.
        .{ .text = ".a { & .b { color: blue } color: red }", .a = red, .b = blue },
        .{ .text = ".a { .b { color: blue } }", .a = black, .b = blue },
        .{ .text = ".b { .a & { color: green } }", .a = black, .b = green },
        .{ .text = ".a { @media (min-width: 1px) { color: green } }", .a = green, .b = green },
        .{ .text = ".a { @media (min-width: 100000px) { color: green } }", .a = black, .b = black },
        // & has the specificity of its parent's list, as :is() does.
        .{ .text = ".a .b { color: red } #x, .a { & .b { color: blue } }", .a = black, .b = blue },
    };
    for (cases) |case| {
        var page = try Page.init(&.{.{ .text = case.text }}, .{});
        defer page.deinit();
        try page.walk(&tree);
        expectColour(&page, "a", case.a) catch |err| {
            std.debug.print("  with {s}\n", .{case.text});
            return err;
        };
        expectColour(&page, "b", case.b) catch |err| {
            std.debug.print("  with {s}\n", .{case.text});
            return err;
        };
    }
}

/// `before`, `open` `depth` times, `inner`, ` }` as often and `after`.
fn nestedText(buffer: []u8, before: []const u8, open: []const u8, depth: usize, inner: []const u8, after: []const u8) []const u8 {
    var w = std.Io.Writer.fixed(buffer);
    w.writeAll(before) catch unreachable;
    for (0..depth) |_| w.writeAll(open) catch unreachable;
    w.writeAll(inner) catch unreachable;
    for (0..depth) |_| w.writeAll(" }") catch unreachable;
    w.writeAll(after) catch unreachable;
    return w.buffered();
}

test "rules no deeper than 32 blocks in each other, deeper ones passed over" {
    const Case = struct {
        before: []const u8 = "",
        open: []const u8,
        inner: []const u8,
        after: []const u8 = "",
        /// The blocks the innermost rule is in besides those the opens
        /// make: `before`'s, less the open that is the rule itself.
        besides: i32 = 0,
        deepest: u32,
        deeper: u32,
    };
    const cases = [_]Case{
        // A rule in group rules.
        .{ .open = "@media all { ", .inner = "p { color: green }", .deepest = green, .deeper = black },
        .{ .open = "@supports (color: red) { ", .inner = "p { color: green }", .deepest = green, .deeper = black },
        .{ .open = "@layer { ", .inner = "p { color: green }", .deepest = green, .deeper = black },
        .{ .before = "@layer { ", .open = "@media all { ", .inner = "p { color: green }", .after = " }", .besides = 1, .deepest = green, .deeper = black },
        // A rule in style rules - the last `&` is the rule - the rules
        // that hold it read.
        .{ .before = "p { color: green; ", .open = "& { ", .inner = "color: red", .after = " }", .deepest = red, .deeper = green },
        // Declarations in group rules in a style rule: a rule of `&` in
        // the innermost.
        .{ .before = "p { color: green; ", .open = "@media all { ", .inner = "color: red", .after = " }", .besides = 1, .deepest = red, .deeper = green },
    };
    var buffer: [64 * 40]u8 = undefined;
    for (cases) |case| {
        const deepest_opens: usize = @intCast(32 - case.besides);
        const deepest = nestedText(&buffer, case.before, case.open, deepest_opens, case.inner, case.after);
        try expectColourIn(&.{.{ .text = deepest }}, p_node, case.deepest);
        const deeper = nestedText(&buffer, case.before, case.open, deepest_opens + 1, case.inner, case.after);
        try expectColourIn(&.{.{ .text = deeper }}, p_node, case.deeper);
    }
}

test "media, asked again when the cascade is reset" {
    const tree = [_]Node{.{ .name = "p", .label = "p" }};
    var page = try Page.init(&.{
        .{ .text = "p { color: blue } @media (min-width: 2000px) { p { color: red } }" },
        .{ .text = "p { background-color: green }", .media = "print" },
    }, .{});
    defer page.deinit();
    try page.walk(&tree);
    try expectColour(&page, "p", blue);
    try testing.expectEqual(@as(u32, 0), page.style("p").background.color.argb);
    var settings = page.cascade.settings;
    settings.width = 2500;
    page.cascade.reset(settings);
    try page.walk(&tree);
    try expectColour(&page, "p", red);
    settings.print = true;
    page.cascade.reset(settings);
    try page.walk(&tree);
    try testing.expectEqual(green, page.style("p").background.color.argb);
    // The dark scheme.
    var dark = try Page.init(&.{.{ .text = "@media (prefers-color-scheme: dark) { p { color: green } }" }}, .{ .dark = true });
    defer dark.deinit();
    try dark.walk(&tree);
    try expectColour(&dark, "p", green);
}

test "imports, where they stand" {
    // The imported sheet's rules before the sheet's own, in the layer
    // the import names.
    try expectColourIn(&.{.{ .text = "@import 'b.css' layer(x); p { color: blue }", .imports = &.{.{ .text = "p { color: red !important } div { color: green }" }} }}, p_node, red);
    try expectColourIn(&.{.{ .text = "@import 'b.css' layer(x); p { color: blue }", .imports = &.{.{ .text = "#nothing, p { color: red }" }} }}, p_node, blue);
    try expectColourIn(&.{.{ .text = "@import 'b.css'; p { color: blue }", .imports = &.{.{ .text = "p { color: red }" }} }}, p_node, blue);
    // An import's layer stands where the import does among the sheet's
    // layers.
    try expectColourIn(&.{.{ .text = "@layer first; @import 'b.css' layer(second); @layer first { p { color: blue } }", .imports = &.{.{ .text = "p { color: red }" }} }}, p_node, red);
    // Media of the import's.
    try expectColourIn(&.{.{ .text = "@import 'b.css' (min-width: 100000px); p { color: blue }", .imports = &.{.{ .text = "p { color: red !important }" }} }}, p_node, blue);
    // A sheet is never in itself.
    const sheet = try sheet_module.parse(test_memory, "@import 'a.css';", .{});
    defer sheet_module.dispose(sheet);
    try testing.expect(!sheet.attach(0, sheet));
    try testing.expect(!sheet.attach(1, sheet));
}

test "imports no deeper than 16, attached from the top down or from the bottom up" {
    const max = sheet_module.max_import_depth;
    try testing.expectEqual(16, max);
    var chain: [max + 2]*sheet_module.Sheet = undefined;
    for (&chain) |*one| one.* = try sheet_module.parse(test_memory, "@import 'next.css';", .{});
    // From the top down: the 16th import taken, the 17th not.
    for (1..max + 1) |i| try testing.expect(chain[i - 1].attach(0, chain[i]));
    try testing.expect(!chain[max].attach(0, chain[max + 1]));
    // A sheet that imports one of those is in itself.
    try testing.expect(!chain[max].attach(0, chain[0]));
    sheet_module.dispose(chain[0]);
    sheet_module.dispose(chain[max + 1]);
    // From the bottom up: 15 below the second, the first takes it, and
    // nothing takes the first.
    for (&chain) |*one| one.* = try sheet_module.parse(test_memory, "@import 'next.css';", .{});
    var i: usize = max;
    while (i > 1) : (i -= 1) try testing.expect(chain[i - 1].attach(0, chain[i]));
    try testing.expect(chain[0].attach(0, chain[1]));
    try testing.expect(!chain[max + 1].attach(0, chain[0]));
    sheet_module.dispose(chain[0]);
    sheet_module.dispose(chain[max + 1]);
}

test "scopes in scopes" {
    const tree = [_]Node{.{
        .name = "html",
        .children = &.{
            .{
                .classes = &.{"card"},
                .children = &.{
                    .{ .classes = &.{"inner"}, .children = &.{.{ .name = "p", .label = "p1" }} },
                    .{ .classes = &.{"limit"}, .children = &.{.{ .classes = &.{"inner"}, .children = &.{.{ .name = "p", .label = "p2" }} }} },
                    .{ .children = &.{.{ .classes = &.{"inner"}, .children = &.{.{ .name = "p", .label = "p3" }} }} },
                },
            },
            .{ .classes = &.{"inner"}, .children = &.{.{ .name = "p", .label = "p4" }} },
        },
    }};
    const Case = struct { text: []const u8, colours: [4]u32 };
    const cases = [_]Case{
        // The inner start is looked for in the outer scope.
        .{ .text = "@scope (.card) { @scope (.inner) { p { color: green } } }", .colours = .{ green, green, green, black } },
        // Not past the outer scope's limit.
        .{ .text = "@scope (.card) to (.limit) { @scope (.inner) { p { color: green } } }", .colours = .{ green, black, green, black } },
        // :scope in the inner start is the outer root.
        .{ .text = "@scope (.card) { @scope (:scope > .inner) { p { color: green } } }", .colours = .{ green, black, black, black } },
        // An inner scope with no start is the outer root's.
        .{ .text = "@scope (.card) { @scope { p { color: green } } }", .colours = .{ green, green, green, black } },
        // Three deep.
        .{ .text = "@scope (html) { @scope (.card) { @scope (.inner) { p { color: green } } } }", .colours = .{ green, green, green, black } },
        // The nearer root wins: the inner scope's, one generation up,
        // over html's, three or two up, though that rule comes later.
        .{ .text = "@scope (.card) { @scope (.inner) { p { color: green } } } @scope (html) { p { color: red } }", .colours = .{ green, green, green, red } },
    };
    const labels = [_][]const u8{ "p1", "p2", "p3", "p4" };
    for (cases) |case| {
        var page = try Page.init(&.{.{ .text = case.text }}, .{});
        defer page.deinit();
        try page.walk(&tree);
        for (labels, case.colours) |label, colour| {
            expectColour(&page, label, colour) catch |err| {
                std.debug.print("  {s} with {s}\n", .{ label, case.text });
                return err;
            };
        }
    }
}

/// `depth` divs in each other, labelled d0 down, the last with a p in it.
fn divChain(nodes: []Node, labels: [][4]u8, depth: usize) []const Node {
    nodes[depth] = .{ .name = "p", .label = "p" };
    var i = depth;
    while (i > 0) {
        i -= 1;
        const label = std.fmt.bufPrint(&labels[i], "d{d}", .{i}) catch unreachable;
        nodes[i] = .{ .label = label, .children = nodes[i + 1 .. i + 2] };
    }
    return nodes[0..1];
}

test "the time a sheet takes grows with the elements, not with every way through them" {
    const depth = 48;
    var nodes: [depth + 1]Node = undefined;
    var labels: [depth][4]u8 = undefined;
    const tree = divChain(&nodes, &labels, depth);
    var text_buffer: [512]u8 = undefined;
    // :has() of twelve compounds over 48 elements in each other: every
    // way through walked, 322 seconds. A div has it with eleven divs and
    // the p below it: those 36 deep or less (the others black, not the
    // colour they would inherit).
    {
        var page = try Page.init(&.{.{ .text = repeatedText(&text_buffer, "div { color: black } div:has(", "div ", 11, "p) { color: green }") }}, .{});
        defer page.deinit();
        try page.walk(tree);
        for (0..depth) |i| try expectColour(&page, nodes[i].label, if (i <= 36) green else black);
    }
    // Ten @scope (span) in each other over 32 elements, no span in
    // them: every way out tried, 17 seconds; here the 48.
    {
        var page = try Page.init(&.{.{ .text = nestedText(&text_buffer, "", "@scope (span) { ", 10, "p { color: green }", "") }}, .{});
        defer page.deinit();
        try page.walk(tree);
        try expectColour(&page, "p", black);
    }
    // And ten @scope (div), every div a root.
    {
        var page = try Page.init(&.{.{ .text = nestedText(&text_buffer, "", "@scope (div) { ", 10, "p { color: green }", "") }}, .{});
        defer page.deinit();
        try page.walk(tree);
        try expectColour(&page, "p", green);
    }
}

/// `before`, `part` `count` times, and `after`.
fn repeatedText(buffer: []u8, before: []const u8, part: []const u8, count: usize, after: []const u8) []const u8 {
    var w = std.Io.Writer.fixed(buffer);
    w.writeAll(before) catch unreachable;
    for (0..count) |_| w.writeAll(part) catch unreachable;
    w.writeAll(after) catch unreachable;
    return w.buffered();
}

test "layers no deeper than 32, whether nested or named a.b.c" {
    var buffer: [64 * 40]u8 = undefined;
    // `@layer l.l.l...` with 32 names, and with 33.
    try expectColourIn(&.{.{ .text = repeatedText(&buffer, "@layer l", ".l", 31, " { p { color: green } }") }}, p_node, green);
    try expectColourIn(&.{.{ .text = repeatedText(&buffer, "@layer l", ".l", 32, " { p { color: green } }") }}, p_node, black);
    // Names in nested layers count with them: 31 deep, then `a.b`.
    try expectColourIn(&.{.{ .text = nestedText(&buffer, "", "@layer { ", 30, "@layer a.b { p { color: green } }", "") }}, p_node, green);
    try expectColourIn(&.{.{ .text = nestedText(&buffer, "", "@layer { ", 31, "@layer a.b { p { color: green } }", "") }}, p_node, black);
    // A statement with a name too deep names none: `y` then comes after
    // `x`, and wins.
    const fits = repeatedText(&buffer, "@layer l", ".l", 31, ", y; @layer x { p { color: red } } @layer y { p { color: green } }");
    try expectColourIn(&.{.{ .text = fits }}, p_node, red);
    const too_deep = repeatedText(&buffer, "@layer l", ".l", 32, ", y; @layer x { p { color: red } } @layer y { p { color: green } }");
    try expectColourIn(&.{.{ .text = too_deep }}, p_node, green);
}

test "pseudo-elements" {
    const sheet = [_]Sheet{.{ .text =
        \\p::before { content: "x"; color: red }
        \\p::after { color: red }
        \\p { color: blue }
        \\li::marker { color: green }
    }};
    var page = try Page.init(&sheet, .{});
    defer page.deinit();
    const tree = [_]Node{ .{ .name = "p", .label = "p" }, .{ .name = "li", .label = "li", .style = "color: purple" } };
    try page.walk(&tree);
    const p = page.of("p");
    try testing.expectEqual(blue, p.style.?.text.color.argb);
    try testing.expectEqual(red, p.before.?.text.color.argb);
    // ::after with no content makes no box.
    try testing.expect(p.after == null);
    const li = page.of("li");
    try testing.expectEqual(green, li.marker.?.text.color.argb);
    try testing.expect(li.before == null);
    // A pseudo-element no rule names inherits from its element.
    try testing.expectEqual(blue, p.marker.?.text.color.argb);
}

test ":has() and the walk that looks ahead" {
    const sheet = [_]Sheet{.{ .text =
        \\div:has(> p.x) { color: red }
        \\div:has(.deep) { background-color: green }
        \\p:has(+ span) { color: blue }
        \\p:nth-last-child(1 of .x) { color: purple }
    }};
    const tree = [_]Node{
        .{ .label = "with", .children = &.{
            .{ .name = "p", .label = "first" },
            .{ .name = "span" },
            .{ .name = "p", .classes = &.{"x"}, .label = "x" },
            .{ .name = "p", .label = "last" },
        } },
        .{ .label = "without", .children = &.{.{ .children = &.{.{ .classes = &.{"deep"} }} }} },
    };
    var page = try Page.init(&sheet, .{});
    defer page.deinit();
    try testing.expect(try page.cascade.usesLookAhead());
    try page.walk(&tree);
    try expectColour(&page, "with", red);
    try expectColour(&page, "without", black);
    try testing.expectEqual(green, page.style("without").background.color.argb);
    try testing.expectEqual(@as(u32, 0), page.style("with").background.color.argb);
    try expectColour(&page, "first", blue);
    try expectColour(&page, "x", purple);
    try expectColour(&page, "last", red);
}

test "a selector on its own asks its :has() in the walk that looks ahead" {
    // No sheet looks ahead: the selectors added are what the first walk
    // answers. `.x` asks nothing ahead and is matched as it is.
    const tree = [_]Node{
        .{ .label = "with", .children = &.{
            .{ .name = "p", .label = "first" },
            .{ .name = "span" },
            .{ .name = "p", .classes = &.{"x"}, .label = "x" },
            .{ .name = "p", .label = "last" },
        } },
        .{ .label = "without", .children = &.{.{ .label = "inner", .children = &.{.{ .classes = &.{"deep"} }} }} },
    };
    const texts = [_][]const u8{ "div:has(> p.x)", "div:has(.deep)", "p:has(+ span), p:nth-last-child(1 of .x)", ".x" };
    var lists: [texts.len]*cascade_module.Standalone = undefined;
    for (texts, &lists) |text, *list| list.* = (try cascade_module.parseSelector(test_memory, text)).?;
    defer for (lists) |list| cascade_module.disposeSelector(list);
    var page = try Page.init(&.{.{ .text = "p { color: blue }" }}, .{});
    defer page.deinit();
    try testing.expect(!try page.cascade.usesLookAhead());
    for (lists) |list| try page.cascade.addSelector(list);
    try page.cascade.addSelector(lists[0]);
    try testing.expectEqual(@as(usize, 3), page.cascade.added.len);
    try testing.expect(try page.cascade.usesLookAhead());
    page.queries = &lists;
    try page.walk(&tree);
    const expected = [_][]const u8{ "with 0", "first 2", "x 2", "x 3", "without 1", "inner 1" };
    try testing.expectEqual(expected.len, page.matched.items.len);
    for (expected, page.matched.items) |want, got| try testing.expectEqualStrings(want, got);
}

test "a selector on its own reads :scope as the element made it, until it is left" {
    const tree = [_]Node{.{ .label = "outer", .children = &.{
        .{ .name = "p", .label = "p1" },
        .{ .label = "inner", .children = &.{
            .{ .name = "p", .label = "p2" },
            .{ .name = "section", .children = &.{.{ .name = "p", .label = "p3" }} },
        } },
        .{ .name = "p", .label = "p4" },
    } }};
    const texts = [_][]const u8{ ":scope > p", ":scope p", ":scope", "div :scope" };
    var lists: [texts.len]*cascade_module.Standalone = undefined;
    for (texts, &lists) |text, *list| list.* = (try cascade_module.parseSelector(test_memory, text)).?;
    defer for (lists) |list| cascade_module.disposeSelector(list);
    var page = try Page.init(&.{}, .{});
    defer page.deinit();
    page.queries = &lists;
    page.scope_label = "inner";
    try page.walk(&tree);
    // Before the scope and after it, `:scope` is the root.
    const expected = [_][]const u8{ "outer 2", "p1 0", "p1 1", "inner 2", "inner 3", "p2 0", "p2 1", "p3 1", "p4 0", "p4 1" };
    try testing.expectEqual(expected.len, page.matched.items.len);
    for (expected, page.matched.items) |want, got| try testing.expectEqualStrings(want, got);
}

test "styles shared by elements whose values are the same" {
    var nodes: [200]Node = undefined;
    for (&nodes, 0..) |*n, i| n.* = .{ .name = "p", .classes = if (i % 2 == 0) &.{"even"} else &.{} };
    const tree = [_]Node{.{ .children = &nodes }};
    var page = try Page.init(&.{.{ .text = ".even { color: red } p { margin: 1em }" }}, .{});
    defer page.deinit();
    try page.walk(&tree);
    const counts = page.cascade.counts();
    // The div - a block, as the root's box is (CSS Display 3 §2.7) -,
    // an even p, an odd one, the even ones' ::marker - red - and the odd
    // ones', the rest initial.
    try testing.expectEqual(@as(usize, 5), counts.styles);
    try testing.expect(page.of("").marker != null);
}

fn expectFeatures(expected: []const css.FeatureSetting, font: *const css.Font) !void {
    try expectFeatureList(expected, if (font.features) |list| list[0..font.feature_count] else &.{});
}

fn expectFeatureList(expected: []const css.FeatureSetting, got: []const css.FeatureSetting) !void {
    if (got.len == expected.len) {
        for (expected, got) |e, g| {
            if (!std.mem.eql(u8, &e.tag, &g.tag) or e.value != g.value or e.alternate != g.alternate) break;
        } else return;
    }
    std.debug.print("features:\n", .{});
    for (got) |g| std.debug.print("  {s} {d}{s}\n", .{ g.tag, g.value, if (g.alternate) " (alternate)" else "" });
    return error.TestExpectedEqual;
}

test "a page's own fonts (1.12): @font-face's faces in their order, each source the library answers for, their descriptors" {
    const sheets = [_]Sheet{.{
        .text =
        \\@font-face { font-family: "Page Sans"; src: local("Page Sans Bold"), url(fonts/a.woff2) format("woff2"),
        \\  url(a.eot) format(embedded-opentype), url(b.ttf) tech(color-COLRv1, palettes), url(c.otf) tech(features-aat),
        \\  url(d.ttf) format(xyzzy), url(not a url), url(e.woff) format(woff) tech(variations);
        \\  font-weight: 700 300; font-stretch: condensed expanded; font-style: oblique 20deg 10deg;
        \\  unicode-range: U+0-7F, U+4??; font-display: swap; font-feature-settings: "liga" off, "ss01", "liga" on;
        \\  font-variation-settings: "wght" 500, "opsz" 12; ascent-override: 90%; line-gap-override: normal; size-adjust: 110% }
        \\@font-face { font-family: Page  Serif; src: url(serif.woff) }
        \\@font-face { font-family: serif; src: url(x.ttf) }
        \\@font-face { font-family: No Source; src: url(x.svg) format(svg), local() }
        \\@media (max-width: 10px) { @font-face { font-family: Small; src: url(small.ttf) } }
        \\@media (min-width: 10px) { @font-face { font-family: Wide; src: url(wide.ttf); font-weight: bold !important; font-style: italic } }
        \\@supports (display: nonsense) { @font-face { font-family: Never; src: url(never.ttf) } }
        \\@font-face { font-family: "Bad Range"; src: url(r.ttf); unicode-range: U+100-50; font-weight: 0; font-display: never }
        ,
        .address = "styles/site.css",
    }};
    var page = try onePage(&sheets, p_node);
    defer page.deinit();
    const c = page.cascade;

    const sans = (try c.fontFace(0)).?;
    try testing.expectEqualStrings("Page Sans", std.mem.span(sans.family));
    try testing.expectEqualStrings("styles/site.css", std.mem.span(sans.base.?));
    // The local font, the WOFF2 file, the font of COLR 1 and palettes,
    // the WOFF file of variations: what the library does not answer for,
    // or what is no source, left out.
    const sources = sans.sources[0..sans.source_count];
    try testing.expectEqual(@as(usize, 4), sources.len);
    try testing.expectEqual(css.FontSourceKind.local, sources[0].kind);
    try testing.expectEqualStrings("Page Sans Bold", std.mem.span(sources[0].text));
    try testing.expectEqual(css.FontSourceKind.url, sources[1].kind);
    try testing.expectEqualStrings("fonts/a.woff2", std.mem.span(sources[1].text));
    try testing.expectEqual(css.FontFormat.woff2, sources[1].format);
    try testing.expectEqualStrings("b.ttf", std.mem.span(sources[2].text));
    try testing.expectEqual(css.FontFormat.none, sources[2].format);
    try testing.expectEqual(css.FontTechs{ .color_colrv1 = true, .palettes = true }, sources[2].techs);
    try testing.expectEqual(css.FontFormat.woff, sources[3].format);
    try testing.expectEqual(css.FontTechs{ .variations = true }, sources[3].techs);
    // The ranges in order.
    try testing.expectEqual([2]f32{ 300, 700 }, sans.weight);
    try testing.expectEqual([2]f32{ 75, 125 }, sans.width);
    try testing.expectEqual(css.FontStyleKind.oblique, sans.style);
    try testing.expectEqual([2]f32{ 10, 20 }, sans.angle);
    try testing.expectEqual(css.FontFaceAuto{ .weight = false, .width = false, .style = false }, sans.auto);
    try testing.expectEqual(css.FontDisplay.swap, sans.display);
    try testing.expectEqual(@as(u32, 2), sans.range_count);
    try testing.expectEqual(css.UnicodeRange{ .first = 0, .last = 0x7F }, sans.ranges.?[0]);
    try testing.expectEqual(css.UnicodeRange{ .first = 0x400, .last = 0x4FF }, sans.ranges.?[1]);
    try expectFeatureList(&.{ .{ .tag = "liga".* }, .{ .tag = "ss01".* } }, sans.features.?[0..sans.feature_count]);
    try testing.expectEqual(@as(u32, 2), sans.variation_count);
    try testing.expectEqual(css.AxisSetting{ .tag = "opsz".*, .value = 12 }, sans.variations.?[0]);
    try testing.expectEqual(css.AxisSetting{ .tag = "wght".*, .value = 500 }, sans.variations.?[1]);
    try testing.expectApproxEqAbs(@as(f32, 0.9), sans.ascent_override, 1e-6);
    try testing.expectEqual(@as(f32, -1), sans.descent_override);
    try testing.expectEqual(@as(f32, -1), sans.line_gap_override);
    try testing.expectApproxEqAbs(@as(f32, 1.1), sans.size_adjust, 1e-6);

    // Nothing but a family and a source: everything else as if `auto`.
    const serif = (try c.fontFace(1)).?;
    try testing.expectEqualStrings("Page Serif", std.mem.span(serif.family));
    try testing.expectEqual(@as(u32, 1), serif.source_count);
    try testing.expectEqualStrings("serif.woff", std.mem.span(serif.sources[0].text));
    try testing.expectEqual(css.FontFaceAuto{}, serif.auto);
    try testing.expectEqual([2]f32{ 400, 400 }, serif.weight);
    try testing.expectEqual(@as(u32, 0), serif.range_count);

    // A generic family is no family, a rule without a source no face; a
    // rule whose media or condition do not hold is none; `!important`
    // makes a descriptor none.
    const wide = (try c.fontFace(2)).?;
    try testing.expectEqualStrings("Wide", std.mem.span(wide.family));
    try testing.expect(wide.auto.weight);
    try testing.expect(!wide.auto.style);
    try testing.expectEqual(css.FontStyleKind.italic, wide.style);

    // A range backwards, a weight below 1 and a display there is not are
    // as if not written.
    const bad = (try c.fontFace(3)).?;
    try testing.expectEqualStrings("Bad Range", std.mem.span(bad.family));
    try testing.expectEqual(@as(u32, 0), bad.range_count);
    try testing.expect(bad.auto.weight);
    try testing.expectEqual(css.FontDisplay.auto, bad.display);
    try testing.expect(try c.fontFace(4) == null);

    // Read again for a screen the media of other rules hold for.
    var settings = c.settings;
    settings.width = 8;
    c.reset(settings);
    try testing.expectEqualStrings("Small", std.mem.span((try c.fontFace(2)).?.family));
    try testing.expectEqualStrings("Bad Range", std.mem.span((try c.fontFace(3)).?.family));
}

test "a font's features (1.12): font-feature-settings, the alternates through @font-feature-values for the families, the language and the palette" {
    const sheets = [_]Sheet{.{ .text =
        \\@font-feature-values Page Sans, "Other Face" {
        \\  @styleset { fancy: 2 4; } @swash { flowing: 3; } @character-variant { alpha: 5 2; beta: 7; wrong: 1 2 3 }
        \\  @styleset { fancy: 6 } @stylistic { many: 1 2 } }
        \\@font-feature-values Other Face { @styleset { fancy: 9 } }
        \\@font-palette-values --warm { font-family: "Page Sans", Other Face; base-palette: dark; override-colors: 1 red, 2 currentcolor }
        \\@font-palette-values --cool { font-family: Page Sans; base-palette: 1; override-colors: 0 red, 3 rgb(0 0 255 / 50%) }
        \\@font-palette-values --cool { font-family: Page Sans; base-palette: 2; override-colors: 0 blue }
        \\div { font-family: "Page Sans", serif; font-feature-settings: "swsh" 0, "kern"; font-language-override: "TRK ";
        \\  font-variant-alternates: styleset(fancy) swash(flowing) character-variant(alpha, beta, missing) stylistic(many) historical-forms;
        \\  font-palette: --cool }
        \\p { font-variant-alternates: normal; font-palette: --warm }
        \\span { font-family: Other Face; font-palette: --none; font-language-override: normal }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{.{ .label = "div", .children = &.{ .{ .name = "p", .label = "p" }, .{ .name = "span", .label = "span" } } }};
    try page.walk(&tree);

    // The settings' own, theirs winning (`swsh`), and the alternates' for
    // Page Sans: the last `fancy` of a block, both of `alpha`, `beta`'s
    // one; a name no block has, or one given numbers its alternate does
    // not take, is passed over.
    const div = page.style("div").font;
    try expectFeatures(&.{
        .{ .tag = "cswh".*, .value = 3, .alternate = true },
        .{ .tag = "cv05".*, .value = 2, .alternate = true },
        .{ .tag = "cv07".*, .value = 1, .alternate = true },
        .{ .tag = "hist".*, .value = 1, .alternate = true },
        .{ .tag = "kern".*, .value = 1 },
        .{ .tag = "ss06".*, .value = 1, .alternate = true },
        .{ .tag = "swsh".*, .value = 0 },
    }, div);
    try testing.expectEqualStrings("TRK", std.mem.span(div.language_override.?));
    // The last rule of a name.
    try testing.expectEqual(css.FontPaletteKind.custom, div.palette.kind);
    try testing.expectEqualStrings("--cool", std.mem.span(div.palette.name.?));
    try testing.expectEqual(css.PaletteBase.index, div.palette.base_kind);
    try testing.expectEqual(@as(u32, 2), div.palette.base);
    try testing.expectEqual(@as(u32, 1), div.palette.family_count);
    try testing.expectEqualStrings("Page Sans", std.mem.span(div.palette.families.?[0]));
    try testing.expectEqual(@as(u32, 1), div.palette.colour_count);
    try testing.expectEqual(@as(u32, 0), div.palette.colours.?[0].index);
    try testing.expectEqual(@as(u32, 0xFF0000FF), div.palette.colours.?[0].colour.argb);

    // `normal` takes the alternates away, the settings inherited stay; a
    // colour that needs an element is none, and so the colours with it.
    const p = page.style("p").font;
    try expectFeatures(&.{ .{ .tag = "kern".* }, .{ .tag = "swsh".*, .value = 0 } }, p);
    try testing.expectEqual(css.PaletteBase.dark, p.palette.base_kind);
    try testing.expectEqual(@as(u32, 2), p.palette.family_count);
    try testing.expectEqualStrings("Other Face", std.mem.span(p.palette.families.?[1]));
    try testing.expectEqual(@as(u32, 0), p.palette.colour_count);

    // Another family, its own blocks' numbers: Other Face's last
    // `fancy`, the first block's `flowing`.
    const span = page.style("span").font;
    try expectFeatures(&.{
        .{ .tag = "cswh".*, .value = 3, .alternate = true },
        .{ .tag = "cv05".*, .value = 2, .alternate = true },
        .{ .tag = "cv07".*, .value = 1, .alternate = true },
        .{ .tag = "hist".*, .value = 1, .alternate = true },
        .{ .tag = "kern".*, .value = 1 },
        .{ .tag = "ss09".*, .value = 1, .alternate = true },
        .{ .tag = "swsh".*, .value = 0 },
    }, span);
    try testing.expect(span.language_override == null);
    // A name no rule has: custom, of no family - the font's own palette.
    try testing.expectEqual(css.FontPaletteKind.custom, span.palette.kind);
    try testing.expectEqualStrings("--none", std.mem.span(span.palette.name.?));
    try testing.expectEqual(@as(u32, 0), span.palette.family_count);
}

test "container queries (1.15): sizes and names, style(), the cq units, and what asked them" {
    const sheets = [_]Sheet{.{ .text =
        \\.c { container: card / inline-size; --theme: dark }
        \\.s { container-type: size }
        \\@container card (width > 300px) { .t { color: red } .t::before { color: blue } }
        \\@container (height > 100px) { .h { color: blue } }
        \\@container style(--theme: dark) { .y { color: green } }
        \\@container nope (width > 0px), #bad { .n { color: red } }
        \\@container nope (width > 0px) { .n { color: red } }
        \\@container (min-inline-size: 500px) or card (orientation: portrait) { .o { color: red } }
        \\.t::before { content: "x" }
        \\.u { width: 50cqw; height: 10cqh }
    }};
    const leaves = [_]Node{
        .{ .classes = &.{"t"}, .label = "t" },
        .{ .classes = &.{"h"}, .label = "h" },
        .{ .classes = &.{"y"}, .label = "y" },
        .{ .classes = &.{"n"}, .label = "n" },
        .{ .classes = &.{"o"}, .label = "o" },
        .{ .classes = &.{"u"}, .label = "u" },
    };
    // Laid out: the size container 600 by 200, the inline-size one 400
    // wide.
    const laid = [_]Node{.{ .classes = &.{"s"}, .label = "s", .container = .{ 600, 200 }, .children = &.{.{ .classes = &.{"c"}, .label = "c", .container = .{ 400, 50 }, .children = &leaves }} }};
    var page = try onePage(&sheets, laid[0]);
    defer page.deinit();
    try expectColour(&page, "t", red);
    try testing.expectEqual(blue, page.of("t").before.?.text.color.argb);
    // `height` asks past the inline-size container.
    try expectColour(&page, "h", blue);
    try expectColour(&page, "y", green);
    try expectColour(&page, "n", black);
    // Neither the inline size of 500 nor a portrait card.
    try expectColour(&page, "o", black);
    try testing.expectEqual(@as(f32, 200), page.style("u").box.width.value.px);
    try testing.expectEqual(@as(f32, 20), page.style("u").box.height.value.px);
    try testing.expect(page.style("t").containment.queried);
    try testing.expect(page.style("h").containment.queried);
    try testing.expect(page.style("u").containment.queried);
    try testing.expect(!page.style("y").containment.queried);
    try testing.expect(!page.style("n").containment.queried);
    try testing.expectEqual(css.ContainerType.inline_size, page.style("c").containment.container_type);
    try testing.expectEqualStrings("card", std.mem.span(page.style("c").containment.container_names.?[0]));

    // Not yet laid out: what asks a size is unknown, a cq unit the small
    // viewport's, and each says it asked.
    const unlaid = [_]Node{.{ .classes = &.{"s"}, .label = "s", .children = &.{.{ .classes = &.{"c"}, .label = "c", .children = &leaves }} }};
    var first = try onePage(&sheets, unlaid[0]);
    defer first.deinit();
    try expectColour(&first, "t", black);
    try expectColour(&first, "h", black);
    try expectColour(&first, "y", green);
    try testing.expect(first.style("t").containment.queried);
    try testing.expect(first.style("u").containment.queried);
    try testing.expectEqual(@as(f32, @floatCast(first.cascade.settings.width / 2)), first.style("u").box.width.value.px);
}

/// An element on its own styled: entered and left.
fn styleAlone(cascade: *Cascade, e: *const css.Element) !*const css.Style {
    const got = (try cascade.enter(e)).?;
    cascade.leave();
    return got;
}

test "animations and transitions (1.17): keyframes at an animation's time, transitions between two styles, @starting-style" {
    const sheets = [_]Sheet{.{ .text =
        \\@keyframes fade { from { opacity: 0 } 50% { opacity: 1; animation-timing-function: steps(2) } to { opacity: 0.5 } }
        \\@keyframes grow { to { width: 100px; background-color: rgb(0 0 255) } }
        \\@keyframes slide { from { margin-left: 10px } }
        \\@keyframes slide { from { margin-left: 20px } }
        \\@layer base { @keyframes slide { from { margin-left: 30px } } }
        \\@media (width > 100000px) { @keyframes slide { from { margin-left: 40px } } }
        \\.a { animation: fade 2s linear, grow 1s linear both, slide 1s linear; width: 0px; background-color: rgb(255 0 0); margin-left: 0px }
        \\.t { transition: opacity 1s linear, visibility 1s; opacity: 1 }
        \\.t.off { opacity: 0; visibility: hidden }
        \\@starting-style { .t { opacity: 0 } }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const c = page.cascade;

    // Animations at their times.
    const a_classes = [_][*:0]const u8{"a"};
    var times = [_]f64{ 0.5, 0.5, 0.25 };
    var e = css.Element{ .name = "div", .classes = &a_classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    var s = try styleAlone(c, &e);
    // fade: a quarter of the way, half way from 0 to 1.
    try testing.expectApproxEqAbs(@as(f32, 0.5), s.box.opacity, 1e-5);
    // grow: half way from the value beneath to its end.
    try testing.expectApproxEqAbs(@as(f32, 50), s.box.width.value.px, 1e-3);
    try testing.expectEqual(@as(u32, 0xFF800080), s.background.color.argb);
    // slide: the last rule of the name not in a layer, at a quarter.
    try testing.expectApproxEqAbs(@as(f32, 15), s.edges.margin[3].value.px, 1e-3);
    c.restart();
    // fade past its 50% keyframe, eased by its steps(2); grow done and
    // kept (`both`); slide done, not kept.
    times = .{ 1.5, 5, 2 };
    s = try styleAlone(c, &e);
    try testing.expectApproxEqAbs(@as(f32, 0.75), s.box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 100), s.box.width.value.px, 1e-3);
    try testing.expectEqual(@as(u32, 0xFF0000FF), s.background.color.argb);
    try testing.expectApproxEqAbs(@as(f32, 0), s.edges.margin[3].value.px, 1e-3);
    // Before it began (a negative time) and without a time: not applied.
    c.restart();
    times = .{ -1, std.math.nan(f64), 0.5 };
    s = try styleAlone(c, &e);
    try testing.expectApproxEqAbs(@as(f32, 1), s.box.opacity, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0), s.box.width.value.px, 1e-3);

    // A transition from the starting style.
    c.restart();
    const t_classes = [_][*:0]const u8{"t"};
    var t = css.Element{ .name = "p", .classes = &t_classes, .class_count = 1, .flags = .{ .root = true, .starting_style = true } };
    const starting = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0), starting.box.opacity, 1e-5);
    c.restart();
    t.flags.starting_style = false;
    const first = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 1), first.box.opacity, 1e-5);
    try testing.expect(try c.startTransitions(&t, starting, first));
    try testing.expect(t.transitions != null);
    c.restart();
    t.time = 0.25;
    s = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0.25), s.box.opacity, 1e-5);
    c.restart();
    t.time = 0.5;
    const half = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0.5), half.box.opacity, 1e-5);
    // Going on: nothing new starts.
    try testing.expect(try c.startTransitions(&t, s, half));
    // Turned back half way: back from where it was, in half the time;
    // `visibility` goes over shown.
    c.restart();
    const off_classes = [_][*:0]const u8{ "t", "off" };
    t.classes = &off_classes;
    t.class_count = 2;
    const off = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0), off.box.opacity, 1e-5);
    try testing.expect(try c.startTransitions(&t, half, off));
    c.restart();
    t.time = 0.75;
    s = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0.25), s.box.opacity, 1e-5);
    try testing.expectEqual(css.Visibility.visible, s.text.visibility);
    // Done: the values the style has, the transitions given back.
    c.restart();
    t.time = 1.6;
    s = try styleAlone(c, &t);
    try testing.expectApproxEqAbs(@as(f32, 0), s.box.opacity, 1e-5);
    try testing.expectEqual(css.Visibility.hidden, s.text.visibility);
    try testing.expect(!try c.startTransitions(&t, s, s));
    try testing.expect(t.transitions == null);

    // One still running when the page is dropped.
    c.restart();
    t.classes = &t_classes;
    t.class_count = 1;
    const on = try styleAlone(c, &t);
    try testing.expect(try c.startTransitions(&t, s, on));
    c.freeTransitions(t.transitions);
}

test "animation-composition (1.17): keyframes added to the value beneath, or accumulated with it" {
    const sheets = [_]Sheet{.{ .text =
        \\@keyframes push { to { margin-left: 10px; transform: rotate(10deg) } }
        \\.c { margin-left: 5px; transform: rotate(20deg); animation: push 1s linear both }
        \\.add { animation-composition: add }
        \\.acc { animation-composition: accumulate }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const c = page.cascade;
    var times = [_]f64{2};
    const replaced = [_][*:0]const u8{"c"};
    var e = css.Element{ .name = "div", .classes = &replaced, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    var s = try styleAlone(c, &e);
    try testing.expectApproxEqAbs(@as(f32, 10), s.edges.margin[3].value.px, 1e-3);
    try testing.expectEqual(@as(u32, 1), s.box.transform_count);
    try testing.expectApproxEqAbs(@as(f32, 10), s.box.transforms.?[0].values[0], 1e-3);
    // Added: the lengths summed, the transforms one after the other.
    c.restart();
    const added = [_][*:0]const u8{ "c", "add" };
    e.classes = &added;
    e.class_count = 2;
    s = try styleAlone(c, &e);
    try testing.expectApproxEqAbs(@as(f32, 15), s.edges.margin[3].value.px, 1e-3);
    try testing.expectEqual(@as(u32, 2), s.box.transform_count);
    try testing.expectApproxEqAbs(@as(f32, 20), s.box.transforms.?[0].values[0], 1e-3);
    try testing.expectApproxEqAbs(@as(f32, 10), s.box.transforms.?[1].values[0], 1e-3);
    // Half way, between the value beneath and the sum.
    c.restart();
    times[0] = 0.5;
    s = try styleAlone(c, &e);
    try testing.expectApproxEqAbs(@as(f32, 10), s.edges.margin[3].value.px, 1e-3);
    // Accumulated: the rotations summed into one.
    c.restart();
    times[0] = 2;
    const accumulated = [_][*:0]const u8{ "c", "acc" };
    e.classes = &accumulated;
    s = try styleAlone(c, &e);
    try testing.expectEqual(@as(u32, 1), s.box.transform_count);
    try testing.expectApproxEqAbs(@as(f32, 30), s.box.transforms.?[0].values[0], 1e-3);
}

test "three dimensions (1.20): transform written back as getComputedStyle answers it - matrix3d() where it is not flat -, and the four properties" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.y { transform: rotateY(90deg) }
        \\.z { transform: rotateZ(90deg) translateZ(0) }
        \\.p { transform: perspective(10px) translate3d(1px, 2px, 3px) }
        \\.n { transform: perspective(none) scale3d(2, 3, 1) }
        \\.q { transform: translate3d(50%, 0, 0) }
        \\.s { perspective: 100px; perspective-origin: 10px 20px; transform-style: preserve-3d; backface-visibility: hidden }
        \\.t { perspective-origin: left }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    // Null: the layout's to answer.
    const Case = struct { class: [*:0]const u8, property: []const u8, text: ?[]const u8 };
    const cases = [_]Case{
        .{ .class = "y", .property = "transform", .text = "matrix3d(0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1)" },
        .{ .class = "z", .property = "transform", .text = "matrix(0, 1, -1, 0, 0, 0)" },
        .{ .class = "p", .property = "transform", .text = "matrix3d(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, -0.1, 1, 2, 3, 0.7)" },
        .{ .class = "n", .property = "transform", .text = "matrix(2, 0, 0, 3, 0, 0)" },
        .{ .class = "q", .property = "transform", .text = null },
        .{ .class = "s", .property = "perspective", .text = "100px" },
        .{ .class = "s", .property = "perspective-origin", .text = "10px 20px" },
        .{ .class = "s", .property = "transform-style", .text = "preserve-3d" },
        .{ .class = "s", .property = "backface-visibility", .text = "hidden" },
        .{ .class = "t", .property = "perspective", .text = "none" },
        .{ .class = "t", .property = "perspective-origin", .text = null },
        .{ .class = "t", .property = "transform-style", .text = "flat" },
        .{ .class = "t", .property = "backface-visibility", .text = "visible" },
    };
    for (cases) |case| {
        const classes = [_][*:0]const u8{case.class};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true } };
        const s = try styleAlone(page.cascade, &e);
        var buffer: [256]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        const written = try computed_text.write(&out, s, null, properties.lookup(case.property).?);
        if (case.text) |text| {
            try testing.expectEqual(computed_text.Written.written, written);
            try testing.expectEqualStrings(text, out.buffered());
        } else try testing.expectEqual(computed_text.Written.needs_layout, written);
        page.cascade.restart();
    }
}

test "East Asian text (1.21): the six properties as getComputedStyle answers them - inherited, `filled` and `open` alone by the element's own writing mode, `over right` as `over` -, and the -webkit- names" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.a { color: blue; text-combine-upright: all; ruby-position: under; ruby-align: center; text-emphasis: open; text-emphasis-position: left under }
        \\.r { color: red }
        \\.v { writing-mode: vertical-lr; text-emphasis-style: filled }
        \\.s { writing-mode: sideways-rl; text-emphasis-style: filled }
        \\.x { text-combine-upright: digits 2; ruby-position: alternate; text-emphasis-style: filled open }
        \\.w { -webkit-text-combine: horizontal; -webkit-ruby-position: after; -webkit-text-orientation: vertical-right; -webkit-writing-mode: vertical-rl; -webkit-text-emphasis: '*' green; -webkit-text-emphasis-position: over left }
        \\.o { text-orientation: sideways-right; -webkit-ruby-position: before; text-emphasis: dot red; text-emphasis-position: auto }
        \\.p { text-emphasis-position: right over; text-emphasis: open sesame black }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "a", .classes = &.{"a"}, .children = &.{
            .{ .label = "r", .classes = &.{"r"} },
            .{ .label = "v", .classes = &.{"v"} },
            .{ .label = "s", .classes = &.{"s"} },
            .{ .label = "x", .classes = &.{"x"} },
        } },
        .{ .label = "w", .classes = &.{"w"} },
        .{ .label = "o", .classes = &.{"o"} },
        .{ .label = "p", .classes = &.{"p"} },
        .{ .label = "plain" },
    };
    try page.walk(&tree);
    const Case = struct { label: []const u8, property: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .label = "a", .property = "text-combine-upright", .text = "all" },
        .{ .label = "a", .property = "ruby-position", .text = "under" },
        .{ .label = "a", .property = "ruby-align", .text = "center" },
        .{ .label = "a", .property = "text-emphasis-style", .text = "open circle" },
        .{ .label = "a", .property = "text-emphasis-color", .text = "rgb(0, 0, 255)" },
        .{ .label = "a", .property = "text-emphasis-position", .text = "under left" },
        // Inherited; `currentcolor` the element's own colour.
        .{ .label = "r", .property = "text-combine-upright", .text = "all" },
        .{ .label = "r", .property = "ruby-position", .text = "under" },
        .{ .label = "r", .property = "ruby-align", .text = "center" },
        .{ .label = "r", .property = "text-emphasis-style", .text = "open circle" },
        .{ .label = "r", .property = "text-emphasis-color", .text = "rgb(255, 0, 0)" },
        .{ .label = "r", .property = "text-emphasis-position", .text = "under left" },
        // `filled` alone: sesame in vertical-lr, a circle in sideways-rl,
        // which is set across.
        .{ .label = "v", .property = "text-emphasis-style", .text = "sesame" },
        .{ .label = "s", .property = "text-emphasis-style", .text = "circle" },
        // What is left out is not read.
        .{ .label = "x", .property = "text-combine-upright", .text = "all" },
        .{ .label = "x", .property = "ruby-position", .text = "under" },
        .{ .label = "x", .property = "text-emphasis-style", .text = "open circle" },
        // The -webkit- names.
        .{ .label = "w", .property = "text-combine-upright", .text = "all" },
        .{ .label = "w", .property = "ruby-position", .text = "under" },
        .{ .label = "w", .property = "text-orientation", .text = "mixed" },
        .{ .label = "w", .property = "writing-mode", .text = "vertical-rl" },
        .{ .label = "w", .property = "text-emphasis-style", .text = "\"*\"" },
        .{ .label = "w", .property = "text-emphasis-color", .text = "rgb(0, 128, 0)" },
        .{ .label = "w", .property = "text-emphasis-position", .text = "over left" },
        .{ .label = "o", .property = "text-orientation", .text = "sideways" },
        .{ .label = "o", .property = "ruby-position", .text = "over" },
        .{ .label = "o", .property = "text-emphasis-style", .text = "dot" },
        .{ .label = "o", .property = "text-emphasis-color", .text = "rgb(255, 0, 0)" },
        .{ .label = "o", .property = "text-emphasis-position", .text = "auto" },
        .{ .label = "p", .property = "text-emphasis-style", .text = "open sesame" },
        .{ .label = "p", .property = "text-emphasis-color", .text = "rgb(0, 0, 0)" },
        .{ .label = "p", .property = "text-emphasis-position", .text = "over" },
        // The initial values.
        .{ .label = "plain", .property = "text-combine-upright", .text = "none" },
        .{ .label = "plain", .property = "ruby-position", .text = "over" },
        .{ .label = "plain", .property = "ruby-align", .text = "space-around" },
        .{ .label = "plain", .property = "text-emphasis-style", .text = "none" },
        .{ .label = "plain", .property = "text-emphasis-position", .text = "over" },
    };
    for (cases) |case| {
        var buffer: [256]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&out, page.style(case.label), null, properties.lookup(case.property).?));
        testing.expectEqualStrings(case.text, out.buffered()) catch |err| {
            std.debug.print("{s}'s {s}\n", .{ case.label, case.property });
            return err;
        };
    }
}

test "font-size: math (1.26) never not a number: a font's scales of 0 or past a float's range taken as ones it cannot say, a size of 0 scaled many levels up kept 0" {
    const Hook = struct {
        fn measures(_: *const css.FontHook, _: *const css.Font, _: f32, metrics: *css.FontMetrics) callconv(.c) bool {
            metrics.script_scale_down = std.math.inf(f32);
            metrics.script_script_scale_down = 0;
            return true;
        }
    };
    const hook = css.FontHook{ .function = Hook.measures };
    const sheets = [_]Sheet{.{ .text =
        \\.z { font-size: 0 }
        \\.m { font-size: math; math-depth: 1 }
        \\.mm { font-size: math; math-depth: 2 }
        \\.down { font-size: math; math-depth: 32767 }
        \\.up { font-size: math; math-depth: -32768 }
    }};
    var page = try Page.init(&sheets, .{ .font_hook = &hook });
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "root", .children = &.{
            .{ .label = "m", .classes = &.{"m"} },
            .{ .label = "mm", .classes = &.{"mm"} },
            .{ .label = "down", .classes = &.{"down"}, .children = &.{
                .{ .label = "up", .classes = &.{"up"} },
            } },
            .{ .label = "z", .classes = &.{"z"}, .children = &.{
                .{ .label = "z down", .classes = &.{"down"}, .children = &.{
                    .{ .label = "z up", .classes = &.{"up"} },
                } },
            } },
        } },
    };
    try page.walk(&tree);
    // The font's scales not taken: 0.71 a level, and 0.71 squared for two.
    try testing.expectApproxEqRel(@as(f32, 16 * 0.71), page.style("m").font.size, 1e-5);
    try testing.expectApproxEqRel(@as(f32, 16 * 0.71 * 0.71), page.style("mm").font.size, 1e-5);
    for ([_][]const u8{ "down", "up", "z", "z down", "z up" }) |label| {
        const size = page.style(label).font.size;
        try testing.expect(!std.math.isNan(size) and size >= 0 and size <= 10000);
    }
    try testing.expectEqual(@as(f32, 0), page.style("down").font.size);
    try testing.expectEqual(@as(f32, 0), page.style("z up").font.size);
}

test "text-align's -webkit- values (1.26) as getComputedStyle answers them in Chrome 158: kept and inherited as they are, match-parent and -webkit-match-parent of them, -webkit-auto as start, an HTML table's set back to start, flipped half way" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.c { text-align: -webkit-center }
        \\.l { text-align: -WEBKIT-LEFT }
        \\.r { text-align: -webkit-right }
        \\.m { text-align: -webkit-match-parent }
        \\.wm { text-align: -webkit-match-parent }
        \\.no { text-align: right; text-align: match-parent; text-align-last: center; text-align-last: match-parent }
        \\.no-all { text-align: center; text-align: justify-all }
        \\.auto { text-align: -webkit-auto }
        \\.flip { animation: flip 1s linear }
        \\@keyframes flip { from { text-align: left } to { text-align: -webkit-center } }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "c", .classes = &.{"c"}, .children = &.{
            .{ .label = "c child" },
            .{ .label = "c match", .classes = &.{"m"}, .rtl = true },
            .{ .label = "c table", .name = "table", .children = &.{
                .{ .label = "c tbody", .name = "tbody" },
            } },
            .{ .label = "c table ruled", .name = "table", .classes = &.{"r"} },
            .{ .label = "c no", .classes = &.{"no"} },
            .{ .label = "c no all", .classes = &.{"no-all"} },
        } },
        .{ .label = "l", .classes = &.{"l"}, .rtl = true, .children = &.{
            .{ .label = "l match", .classes = &.{"wm"} },
        } },
        .{ .label = "r", .classes = &.{"r"} },
        .{ .label = "auto", .classes = &.{"auto"} },
        .{ .label = "td", .name = "td", .hints = "text-align: -webkit-center" },
    };
    try page.walk(&tree);
    const Case = struct { label: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .label = "c", .text = "-webkit-center" },
        .{ .label = "c child", .text = "-webkit-center" },
        .{ .label = "c match", .text = "-webkit-center" },
        // An HTML table's, its own or inherited, is start (Blink's style
        // adjuster); what is in it inherits that.
        .{ .label = "c table", .text = "start" },
        .{ .label = "c tbody", .text = "start" },
        .{ .label = "c table ruled", .text = "start" },
        // CSS Text 4's `match-parent` and `justify-all` not read, as
        // Chrome 158 takes neither (1.32): the declarations before them
        // stand.
        .{ .label = "c no", .text = "right" },
        .{ .label = "c no all", .text = "center" },
        .{ .label = "l", .text = "-webkit-left" },
        .{ .label = "l match", .text = "-webkit-left" },
        .{ .label = "r", .text = "-webkit-right" },
        .{ .label = "auto", .text = "start" },
        .{ .label = "td", .text = "-webkit-center" },
    };
    for (cases) |case| {
        var buffer: [64]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&out, page.style(case.label), null, properties.lookup("text-align").?));
        testing.expectEqualStrings(case.text, out.buffered()) catch |err| {
            std.debug.print("{s}\n", .{case.label});
            return err;
        };
    }
    try testing.expectEqual(css.TextAlign.webkit_center, page.style("c child").text.text_align);
    try testing.expectEqual(css.TextAlignLast.center, page.style("c no").text.text_align_last);

    // Discrete: the first value until half way, the second from there.
    const c = page.cascade;
    c.restart();
    const classes = [_][*:0]const u8{"flip"};
    var times = [_]f64{0.49};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    try testing.expectEqual(css.TextAlign.left, (try styleAlone(c, &e)).text.text_align);
    c.restart();
    times = .{0.5};
    try testing.expectEqual(css.TextAlign.webkit_center, (try styleAlone(c, &e)).text.text_align);
}

test "justify-self and justify-items (1.26) as getComputedStyle answers them in Chrome 158: flow-start and flow-end as they are (1.27), anchor-center a box's own alone and safe before it dropped, legacy with a position inherited, legacy alone the parent's legacy or normal" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.fs { justify-self: flow-start; justify-items: flow-end; align-self: flow-end; align-items: flow-start; justify-content: flow-end; align-content: flow-start }
        \\.sfs { justify-self: safe flow-start }
        \\.ac { justify-self: safe anchor-center; align-self: unsafe anchor-center; justify-items: anchor-center; align-items: anchor-center }
        \\.lc { justify-items: center legacy }
        \\.lg { justify-items: legacy }
        \\.c { justify-items: center }
        \\.bad { justify-self: left safe; justify-items: legacy start }
        \\.bad2 { justify-self: legacy center; justify-items: baseline last }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "fs", .classes = &.{"fs"} },
        .{ .label = "sfs", .classes = &.{"sfs"} },
        .{ .label = "ac", .classes = &.{"ac"} },
        .{ .label = "lc", .classes = &.{"lc"}, .children = &.{
            .{ .label = "lc child", .children = &.{
                .{ .label = "lc grandchild", .classes = &.{"lg"} },
            } },
            .{ .label = "lc c", .classes = &.{"c"}, .children = &.{
                .{ .label = "lc c child" },
            } },
        } },
        .{ .label = "lg", .classes = &.{"lg"} },
        .{ .label = "bad", .classes = &.{ "bad", "bad2" } },
    };
    try page.walk(&tree);
    const Case = struct { label: []const u8, property: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .label = "fs", .property = "justify-self", .text = "flow-start" },
        .{ .label = "fs", .property = "justify-items", .text = "flow-end" },
        .{ .label = "fs", .property = "align-self", .text = "flow-end" },
        .{ .label = "fs", .property = "align-items", .text = "flow-start" },
        .{ .label = "fs", .property = "justify-content", .text = "flow-end" },
        .{ .label = "fs", .property = "align-content", .text = "flow-start" },
        .{ .label = "sfs", .property = "justify-self", .text = "safe flow-start" },
        .{ .label = "ac", .property = "justify-self", .text = "anchor-center" },
        .{ .label = "ac", .property = "align-self", .text = "anchor-center" },
        .{ .label = "ac", .property = "justify-items", .text = "normal" },
        .{ .label = "ac", .property = "align-items", .text = "normal" },
        .{ .label = "lc", .property = "justify-items", .text = "legacy center" },
        .{ .label = "lc child", .property = "justify-items", .text = "legacy center" },
        .{ .label = "lc grandchild", .property = "justify-items", .text = "legacy center" },
        .{ .label = "lc c", .property = "justify-items", .text = "center" },
        .{ .label = "lc c child", .property = "justify-items", .text = "normal" },
        .{ .label = "lg", .property = "justify-items", .text = "normal" },
        .{ .label = "bad", .property = "justify-self", .text = "auto" },
        .{ .label = "bad", .property = "justify-items", .text = "normal" },
    };
    for (cases) |case| {
        var buffer: [64]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&out, page.style(case.label), null, properties.lookup(case.property).?));
        testing.expectEqualStrings(case.text, out.buffered()) catch |err| {
            std.debug.print("{s} {s}\n", .{ case.label, case.property });
            return err;
        };
    }
}

test "flow-start and flow-end (1.27) as Chrome 158 has them: kept apart from flex-start and flex-end, both written flow-start and flow-end by getComputedStyle, a transition from one to the other, flipped half way" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.flex { justify-content: flex-start; align-content: flex-end; align-items: safe flex-start; align-self: flex-end; justify-items: flex-start; justify-self: unsafe flex-end }
        \\.flow { justify-content: flow-start; align-content: FLOW-END; align-items: safe flow-start; align-self: Flow-End; justify-items: flow-start; justify-self: unsafe flow-end }
        \\.pc { place-content: flex-start flow-end }
        \\.pi { place-items: flow-end legacy }
        \\.ps { place-self: flow-start }
        \\.inherit { justify-content: inherit; align-content: inherit }
        \\.bad { justify-content: flow-start safe; justify-items: legacy flow-start; align-content: last baseline }
        \\.flip { animation: flip 1s linear }
        \\@keyframes flip { from { justify-content: start } to { justify-content: flow-end } }
        \\.t { transition: justify-content 1s linear allow-discrete; justify-content: flex-start }
        \\.t.flow { justify-content: flow-start }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "flex", .classes = &.{"flex"} },
        .{ .label = "flow", .classes = &.{"flow"}, .children = &.{
            .{ .label = "flow inherit", .classes = &.{"inherit"} },
        } },
        .{ .label = "pc", .classes = &.{"pc"} },
        .{ .label = "pi", .classes = &.{"pi"} },
        .{ .label = "ps", .classes = &.{"ps"} },
        .{ .label = "bad", .classes = &.{"bad"} },
    };
    try page.walk(&tree);

    // Kept as written.
    const flex = page.style("flex").layout;
    try testing.expectEqual(css.AlignKind.flex_start, flex.justify_content.kind);
    try testing.expectEqual(css.AlignContent.flex_end, page.style("flex").box.align_content);
    const flow = page.style("flow").layout;
    try testing.expectEqual(css.AlignKind.flow_start, flow.justify_content.kind);
    try testing.expectEqual(css.AlignContent.flow_end, page.style("flow").box.align_content);
    try testing.expectEqual(css.Alignment{ .kind = .flow_start, .overflow = .safe }, flow.align_items);
    try testing.expectEqual(css.AlignKind.flow_end, flow.align_self.kind);
    try testing.expectEqual(css.Alignment{ .kind = .flow_end, .overflow = .unsafe }, flow.justify_self);
    try testing.expectEqual(css.AlignKind.flow_start, page.style("flow inherit").layout.justify_content.kind);
    try testing.expectEqual(css.AlignContent.flow_end, page.style("flow inherit").box.align_content);
    // `place-items: flow-end legacy` is `align-items: flow-end;
    // justify-items: legacy`, which is `normal` without a parent's.
    try testing.expectEqual(css.AlignKind.flow_end, page.style("pi").layout.align_items.kind);

    const Case = struct { label: []const u8, property: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .label = "flex", .property = "justify-content", .text = "flow-start" },
        .{ .label = "flex", .property = "align-content", .text = "flow-end" },
        .{ .label = "flex", .property = "align-items", .text = "safe flow-start" },
        .{ .label = "flex", .property = "align-self", .text = "flow-end" },
        .{ .label = "flex", .property = "justify-items", .text = "flow-start" },
        .{ .label = "flex", .property = "justify-self", .text = "unsafe flow-end" },
        .{ .label = "flow", .property = "justify-content", .text = "flow-start" },
        .{ .label = "flow", .property = "align-content", .text = "flow-end" },
        .{ .label = "flow", .property = "align-items", .text = "safe flow-start" },
        .{ .label = "flow", .property = "align-self", .text = "flow-end" },
        .{ .label = "flow", .property = "justify-items", .text = "flow-start" },
        .{ .label = "flow", .property = "justify-self", .text = "unsafe flow-end" },
        .{ .label = "flow inherit", .property = "justify-content", .text = "flow-start" },
        .{ .label = "pc", .property = "align-content", .text = "flow-start" },
        .{ .label = "pc", .property = "justify-content", .text = "flow-end" },
        .{ .label = "pi", .property = "align-items", .text = "flow-end" },
        .{ .label = "pi", .property = "justify-items", .text = "normal" },
        .{ .label = "ps", .property = "align-self", .text = "flow-start" },
        .{ .label = "ps", .property = "justify-self", .text = "flow-start" },
        // Not read: the declarations are dropped.
        .{ .label = "bad", .property = "justify-content", .text = "normal" },
        .{ .label = "bad", .property = "justify-items", .text = "normal" },
        .{ .label = "bad", .property = "align-content", .text = "normal" },
    };
    for (cases) |case| {
        var buffer: [64]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&out, page.style(case.label), null, properties.lookup(case.property).?));
        testing.expectEqualStrings(case.text, out.buffered()) catch |err| {
            std.debug.print("{s} {s}\n", .{ case.label, case.property });
            return err;
        };
    }

    // Discrete: the first value until half way, the second from there.
    const c = page.cascade;
    c.restart();
    const flip_classes = [_][*:0]const u8{"flip"};
    var times = [_]f64{0.49};
    const e = css.Element{ .name = "div", .classes = &flip_classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    try testing.expectEqual(css.AlignKind.start, (try styleAlone(c, &e)).layout.justify_content.kind);
    c.restart();
    times = .{0.5};
    try testing.expectEqual(css.AlignKind.flow_end, (try styleAlone(c, &e)).layout.justify_content.kind);

    // `flex-start` to `flow-start` is a change: with `allow-discrete` a
    // transition runs, as in Chrome 158; to the same value, none.
    c.restart();
    const t_classes = [_][*:0]const u8{"t"};
    var t = css.Element{ .name = "p", .classes = &t_classes, .class_count = 1, .flags = .{ .root = true } };
    const before = try styleAlone(c, &t);
    try testing.expectEqual(css.AlignKind.flex_start, before.layout.justify_content.kind);
    c.restart();
    const same = try styleAlone(c, &t);
    try testing.expect(!try c.startTransitions(&t, before, same));
    c.restart();
    const to_classes = [_][*:0]const u8{ "t", "flow" };
    t.classes = &to_classes;
    t.class_count = 2;
    const after = try styleAlone(c, &t);
    try testing.expectEqual(css.AlignKind.flow_start, after.layout.justify_content.kind);
    try testing.expect(try c.startTransitions(&t, before, after));
    c.restart();
    t.time = 0.25;
    try testing.expectEqual(css.AlignKind.flex_start, (try styleAlone(c, &t)).layout.justify_content.kind);
    c.restart();
    t.time = 0.75;
    try testing.expectEqual(css.AlignKind.flow_start, (try styleAlone(c, &t)).layout.justify_content.kind);
    c.freeTransitions(t.transitions);
}

test "the legacy flex box's properties (1.28) as Chrome 158 has them: none inherited, a flex of any sign, an ordinal group from 1 to 4294967295, a -webkit-box's children not made blocks and without an automatic least size, flipped half way between keyframes, never transitioned" {
    const computed_text = @import("computed_text.zig");
    const properties = @import("../properties.zig");
    const sheets = [_]Sheet{.{ .text =
        \\.wb { display: -webkit-box; -webkit-box-direction: REVERSE; -webkit-box-pack: Justify; -webkit-box-align: baseline; -webkit-box-flex: -1.5; -webkit-box-ordinal-group: 4294967295 }
        \\.wib { display: -webkit-inline-box }
        \\.flex { display: flex }
        \\.clamp { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2 }
        \\.inl { display: inline }
        \\.ib { display: inline-block }
        \\.fl { display: inline; float: left }
        \\.inherit { -webkit-box-direction: inherit; -webkit-box-pack: inherit; -webkit-box-flex: inherit }
        \\.big { -webkit-box-ordinal-group: 99999999999; -webkit-box-flex: 1e39 }
        \\.half { -webkit-box-ordinal-group: 2147483648; -webkit-box-flex: calc(1 / 3) }
        \\.c15 { -webkit-box-ordinal-group: calc(1.5) }
        \\.c25 { -webkit-box-ordinal-group: calc(2.5) }
        \\.c0 { -webkit-box-ordinal-group: calc(-3); -webkit-box-flex: calc(-2) }
        \\.bad { -webkit-box-ordinal-group: 0; -webkit-box-pack: flex-end; -webkit-box-align: normal; -webkit-box-direction: row-reverse; -webkit-box-flex: 1px }
        \\.bad2 { -webkit-box-ordinal-group: 1.5; -webkit-box-align: last baseline }
        \\.flip { animation: flip 1s linear }
        \\@keyframes flip { from { -webkit-box-flex: 0; -webkit-box-ordinal-group: 1; -webkit-box-pack: start } to { -webkit-box-flex: 10; -webkit-box-ordinal-group: 11; -webkit-box-pack: end } }
        \\.t { transition: all 1s linear allow-discrete; -webkit-box-flex: 0; -webkit-box-orient: horizontal; -webkit-box-pack: start }
        \\.t.to { -webkit-box-flex: 10; -webkit-box-orient: vertical; -webkit-box-pack: end }
        \\.tn { transition: -webkit-box-flex 1s linear allow-discrete, -webkit-box-direction 1s allow-discrete; -webkit-box-flex: 0 }
        \\.tn.to { -webkit-box-flex: 10; -webkit-box-direction: reverse }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .label = "wb", .classes = &.{"wb"}, .children = &.{
            .{ .label = "wb div" },
            .{ .label = "wb inl", .classes = &.{"inl"} },
            .{ .label = "wb ib", .classes = &.{"ib"} },
            .{ .label = "wb fl", .classes = &.{"fl"} },
            .{ .label = "wb inherit", .classes = &.{"inherit"} },
        } },
        .{ .label = "wib", .classes = &.{"wib"}, .children = &.{
            .{ .label = "wib inl", .classes = &.{"inl"} },
        } },
        .{ .label = "flex", .classes = &.{"flex"}, .children = &.{
            .{ .label = "flex inl", .classes = &.{"inl"} },
        } },
        .{ .label = "clamp", .classes = &.{"clamp"}, .children = &.{
            .{ .label = "clamp inl", .classes = &.{"inl"} },
        } },
        .{ .label = "big", .classes = &.{"big"} },
        .{ .label = "half", .classes = &.{"half"} },
        .{ .label = "c15", .classes = &.{"c15"} },
        .{ .label = "c25", .classes = &.{"c25"} },
        .{ .label = "c0", .classes = &.{"c0"} },
        .{ .label = "bad", .classes = &.{ "bad", "bad2" } },
    };
    try page.walk(&tree);

    const wb = page.style("wb").layout;
    try testing.expect(wb.webkit_box and wb.webkit_box_reverse);
    try testing.expectEqual(css.Layout.WebkitBoxPack.justify, wb.webkit_box_pack);
    try testing.expectEqual(css.Layout.WebkitBoxAlign.baseline, wb.webkit_box_align);
    try testing.expectEqual(@as(f32, -1.5), wb.webkit_box_flex);
    try testing.expectEqual(@as(u32, 4294967295), wb.webkit_box_ordinal_group);
    // None inherited, `-webkit-box-direction` neither.
    const child = page.style("wb div").layout;
    try testing.expect(!child.webkit_box_reverse);
    try testing.expectEqual(css.Layout.WebkitBoxPack.start, child.webkit_box_pack);
    try testing.expectEqual(css.Layout.WebkitBoxAlign.stretch, child.webkit_box_align);
    try testing.expectEqual(@as(f32, 0), child.webkit_box_flex);
    try testing.expectEqual(@as(u32, 1), child.webkit_box_ordinal_group);
    const inherit = page.style("wb inherit").layout;
    try testing.expect(inherit.webkit_box_reverse);
    try testing.expectEqual(css.Layout.WebkitBoxPack.justify, inherit.webkit_box_pack);
    try testing.expectEqual(@as(f32, -1.5), inherit.webkit_box_flex);
    try testing.expectEqual(@as(u32, 4294967295), page.style("big").layout.webkit_box_ordinal_group);
    try testing.expectEqual(std.math.floatMax(f32), page.style("big").layout.webkit_box_flex);
    try testing.expectEqual(@as(u32, 2147483648), page.style("half").layout.webkit_box_ordinal_group);
    try testing.expectEqual(@as(u32, 2), page.style("c15").layout.webkit_box_ordinal_group);
    try testing.expectEqual(@as(u32, 3), page.style("c25").layout.webkit_box_ordinal_group);
    try testing.expectEqual(@as(u32, 1), page.style("c0").layout.webkit_box_ordinal_group);
    try testing.expectEqual(@as(f32, -2), page.style("c0").layout.webkit_box_flex);

    // A -webkit-box's children keep their display; a flex box's are blocks.
    const Display = struct { label: []const u8, outside: css.DisplayOutside, inside: css.DisplayInside };
    const displays = [_]Display{
        .{ .label = "wb inl", .outside = .@"inline", .inside = .flow },
        .{ .label = "wb ib", .outside = .@"inline", .inside = .flow_root },
        .{ .label = "wb fl", .outside = .block, .inside = .flow },
        .{ .label = "wib inl", .outside = .@"inline", .inside = .flow },
        .{ .label = "flex inl", .outside = .block, .inside = .flow },
        .{ .label = "clamp inl", .outside = .@"inline", .inside = .flow },
        .{ .label = "clamp", .outside = .block, .inside = .flow_root },
    };
    for (displays) |d| {
        const got = page.style(d.label).box.display;
        testing.expect(got.outside == d.outside and got.inside == d.inside) catch |err| {
            std.debug.print("{s}: {s} {s}\n", .{ d.label, @tagName(got.outside), @tagName(got.inside) });
            return err;
        };
    }

    const Case = struct { label: []const u8, parent: ?[]const u8 = null, property: []const u8, text: []const u8 };
    const cases = [_]Case{
        .{ .label = "wb", .property = "-webkit-box-direction", .text = "reverse" },
        .{ .label = "wb", .property = "-webkit-box-pack", .text = "justify" },
        .{ .label = "wb", .property = "-webkit-box-align", .text = "baseline" },
        .{ .label = "wb", .property = "-webkit-box-flex", .text = "-1.5" },
        .{ .label = "wb", .property = "-webkit-box-ordinal-group", .text = "4.29497e+09" },
        .{ .label = "wb div", .property = "-webkit-box-direction", .text = "normal" },
        .{ .label = "wb div", .property = "-webkit-box-pack", .text = "start" },
        .{ .label = "wb div", .property = "-webkit-box-align", .text = "stretch" },
        .{ .label = "wb div", .property = "-webkit-box-flex", .text = "0" },
        .{ .label = "wb div", .property = "-webkit-box-ordinal-group", .text = "1" },
        .{ .label = "big", .property = "-webkit-box-flex", .text = "3.40282e+38" },
        .{ .label = "half", .property = "-webkit-box-ordinal-group", .text = "2.14748e+09" },
        .{ .label = "half", .property = "-webkit-box-flex", .text = "0.333333" },
        .{ .label = "bad", .property = "-webkit-box-ordinal-group", .text = "1" },
        .{ .label = "bad", .property = "-webkit-box-pack", .text = "start" },
        .{ .label = "bad", .property = "-webkit-box-align", .text = "stretch" },
        .{ .label = "bad", .property = "-webkit-box-direction", .text = "normal" },
        .{ .label = "bad", .property = "-webkit-box-flex", .text = "0" },
        // No automatic least size in a -webkit-box: zero, as for a block.
        .{ .label = "wb div", .parent = "wb", .property = "min-width", .text = "0px" },
        .{ .label = "wb div", .parent = "wb", .property = "min-height", .text = "0px" },
        .{ .label = "flex inl", .parent = "flex", .property = "min-width", .text = "auto" },
    };
    for (cases) |case| {
        var buffer: [64]u8 = undefined;
        var out = std.Io.Writer.fixed(&buffer);
        const parent = if (case.parent) |p| page.style(p) else null;
        try testing.expectEqual(computed_text.Written.written, try computed_text.write(&out, page.style(case.label), parent, properties.lookup(case.property).?));
        testing.expectEqualStrings(case.text, out.buffered()) catch |err| {
            std.debug.print("{s} {s}\n", .{ case.label, case.property });
            return err;
        };
    }

    // Keyframes: flipped half way, the number and the integer too.
    const c = page.cascade;
    c.restart();
    const flip_classes = [_][*:0]const u8{"flip"};
    var times = [_]f64{0.25};
    const e = css.Element{ .name = "div", .classes = &flip_classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    var at = (try styleAlone(c, &e)).layout;
    try testing.expectEqual(@as(f32, 0), at.webkit_box_flex);
    try testing.expectEqual(@as(u32, 1), at.webkit_box_ordinal_group);
    c.restart();
    times = .{0.49};
    at = (try styleAlone(c, &e)).layout;
    try testing.expectEqual(@as(f32, 0), at.webkit_box_flex);
    try testing.expectEqual(css.Layout.WebkitBoxPack.start, at.webkit_box_pack);
    c.restart();
    times = .{0.5};
    at = (try styleAlone(c, &e)).layout;
    try testing.expectEqual(@as(f32, 10), at.webkit_box_flex);
    try testing.expectEqual(@as(u32, 11), at.webkit_box_ordinal_group);
    try testing.expectEqual(css.Layout.WebkitBoxPack.end, at.webkit_box_pack);

    // Never transitioned: not by `all`, not by name, not with
    // `allow-discrete`.
    for ([_][*:0]const u8{ "t", "tn" }) |name| {
        c.restart();
        const from_classes = [_][*:0]const u8{name};
        var t = css.Element{ .name = "p", .classes = &from_classes, .class_count = 1, .flags = .{ .root = true } };
        const before = try styleAlone(c, &t);
        c.restart();
        const to_classes = [_][*:0]const u8{ name, "to" };
        t.classes = &to_classes;
        t.class_count = 2;
        const after = try styleAlone(c, &t);
        try testing.expectEqual(@as(f32, 10), after.layout.webkit_box_flex);
        try testing.expect(!try c.startTransitions(&t, before, after));
        c.freeTransitions(t.transitions);
    }
}

test "colours made from currentcolor (1.29) as Chrome 158 has them: light-dark()'s branch of currentcolor is currentcolor; via_current where currentcolor is in it, border_three_d what #EEEEEE put in for it gives; a border's colour an animation shows neither" {
    const sheets = [_]Sheet{.{ .text =
        \\@keyframes same { from { border-color: currentcolor } to { border-color: currentcolor } }
        \\@keyframes mixed { from { border-color: currentcolor } to { border-color: red } }
        \\div { color: rgb(0 0 255); border: 4px outset }
        \\.ld { border-color: light-dark(currentcolor, red) }
        \\.ld2 { border-color: light-dark(red, currentcolor) }
        \\.dark { color-scheme: dark }
        \\.mix100 { border-color: color-mix(in srgb, currentcolor 100%, red 0%) }
        \\.mix50 { border-color: color-mix(in srgb, currentcolor 50%, red) }
        \\.swap { border-color: rgb(from currentcolor b g r) }
        \\.oklch { border-color: oklch(from currentcolor l c h) }
        \\.half { border-color: color(from currentcolor srgb r g b / 0.5) }
        \\.plain { border-color: color-mix(in srgb, blue 50%, red) }
        \\.text { color: light-dark(currentcolor, red) }
        \\.same { animation: same 1s linear }
        \\.mixed { animation: mixed 1s linear }
        \\.tr { color: red; border: 4px outset light-dark(currentcolor, green); transition: border-color 1s }
        \\.tr.blue { color: rgb(0 0 255) }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const Case = struct { []const u8, []const [*:0]const u8, u32, bool, bool, u32 };
    const grey: u32 = 0xFFEEEEEE;
    const cases = [_]Case{
        .{ "plain currentcolor", &.{}, blue, true, false, grey },
        .{ "light-dark, light", &.{"ld"}, blue, true, false, grey },
        .{ "light-dark, dark", &.{ "ld", "dark" }, red, false, false, red },
        .{ "light-dark's second, light", &.{"ld2"}, red, false, false, red },
        .{ "light-dark's second, dark", &.{ "ld2", "dark" }, blue, true, false, grey },
        .{ "color-mix of currentcolor alone", &.{"mix100"}, blue, false, true, grey },
        .{ "color-mix half and half", &.{"mix50"}, purple, false, true, grey_and_red },
        .{ "its channels the other way round", &.{"swap"}, red, false, true, grey },
        .{ "through oklch", &.{"oklch"}, blue, false, true, grey },
        .{ "half transparent", &.{"half"}, 0x800000FF, false, true, 0x80EEEEEE },
        .{ "no currentcolor", &.{"plain"}, purple, false, false, purple },
    };
    const c = page.cascade;
    for (cases) |case| {
        c.restart();
        const e = css.Element{ .name = "div", .classes = case[1].ptr, .class_count = @intCast(case[1].len), .flags = .{ .root = true } };
        const edges = (try styleAlone(c, &e)).edges;
        const got = edges.border_color[0];
        if (got.argb != case[2] or got.current != case[3] or got.via_current != case[4] or (got.made != 0) != case[4] or edges.border_three_d[0] != case[5]) {
            std.debug.print("{s}: 0x{X:0>8} current {} via_current {} made {} three_d 0x{X:0>8}\n", .{ case[0], got.argb, got.current, got.via_current, got.made, edges.border_three_d[0] });
            return error.TestExpectedEqual;
        }
    }

    // `color: light-dark(currentcolor, ...)` is the parent's colour.
    c.restart();
    const tree = [_]Node{.{ .label = "parent", .children = &.{.{ .label = "child", .style = "color: light-dark(currentcolor, red)" }} }};
    try page.walk(&tree);
    const text = page.style("child").text.color;
    try testing.expect(text.argb == blue and !text.current and !text.via_current);

    // Between two keyframes of currentcolor, or currentcolor and red: the
    // colour shown, painted as it is.
    for ([_][*:0]const u8{ "same", "mixed" }, [_]u32{ blue, purple }) |name, expected| {
        c.restart();
        const classes = [_][*:0]const u8{name};
        var times = [_]f64{0.5};
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
        const edges = (try styleAlone(c, &e)).edges;
        for (edges.border_color, edges.border_three_d) |side, three_d| try testing.expect(side.argb == expected and !side.current and !side.via_current and side.made == 0 and three_d == expected);
    }

    // A change of `color` alone: currentcolor is still currentcolor, and
    // no transition of the border's colour starts.
    c.restart();
    const tr_classes = [_][*:0]const u8{"tr"};
    var t = css.Element{ .name = "p", .classes = &tr_classes, .class_count = 1, .flags = .{ .root = true } };
    const before = try styleAlone(c, &t);
    c.restart();
    const blue_classes = [_][*:0]const u8{ "tr", "blue" };
    t.classes = &blue_classes;
    t.class_count = 2;
    const after = try styleAlone(c, &t);
    try testing.expect(before.edges.border_color[0].argb == red and after.edges.border_color[0].argb == blue);
    try testing.expect(!try c.startTransitions(&t, before, after));
    c.freeTransitions(t.transitions);
}

/// `color-mix(in srgb, #EEEEEE 50%, red)`.
const grey_and_red: u32 = 0xFFF77777;

test "colours made from currentcolor (1.29) inherited, or taken with inherit, worked out again with the element's colour as Chrome 158 works them out; two written alike one value, its number" {
    const sheets = [_]Sheet{.{ .text =
        \\.p { color: rgb(0 0 255); fill: color-mix(in srgb, currentcolor 50%, red); caret-color: rgb(from currentcolor b g r);
        \\  text-shadow: 1px 1px color-mix(in srgb, currentcolor 50%, red); border: 4px outset color-mix(in srgb, currentcolor 50%, red) }
        \\.c { color: rgb(255 128 0); border: inherit }
        \\.same { fill: color-mix(in srgb, currentColor, red 50%) }
        \\.q { fill: color-mix(in srgb, currentcolor 50%, red) }
        \\.lime { color: rgb(0 255 0) }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{
        .{ .classes = &.{"p"}, .label = "p", .children = &.{.{ .classes = &.{"c"}, .label = "c", .children = &.{.{ .label = "g" }} }} },
        .{ .classes = &.{"same"}, .label = "same" },
        .{ .classes = &.{"q"}, .label = "q1", .children = &.{ .{ .label = "q1a" }, .{ .label = "q1b" } } },
        .{ .classes = &.{ "q", "lime" }, .label = "q2", .children = &.{.{ .label = "q2a" }} },
    };
    try page.walk(&tree);
    const p = page.style("p");
    try testing.expect(p.painting.fill.colour.argb == purple and p.painting.fill.colour.via_current and p.painting.fill.colour.made != 0);
    try testing.expectEqual(red, p.ui.caret_color.argb);
    try testing.expectEqual(purple, p.effects.text_shadows.?[0].colour.argb);
    try testing.expect(p.edges.border_color[0].argb == purple and p.edges.border_three_d[0] == grey_and_red);
    // The child and its child: their own colour in them.
    const orange_and_red: u32 = 0xFFFF4000;
    for ([_][]const u8{ "c", "g" }) |label| {
        const st = page.style(label);
        try testing.expect(st.painting.fill.colour.argb == orange_and_red and st.painting.fill.colour.via_current);
        try testing.expectEqual(p.painting.fill.colour.made, st.painting.fill.colour.made);
        try testing.expectEqual(@as(u32, 0xFF0080FF), st.ui.caret_color.argb);
        try testing.expectEqual(orange_and_red, st.effects.text_shadows.?[0].colour.argb);
    }
    // `border: inherit`: the child's colour in it, and #EEEEEE.
    const c = page.style("c");
    try testing.expect(c.edges.border_color[0].argb == orange_and_red and c.edges.border_color[0].via_current);
    try testing.expectEqual(p.edges.border_color[0].made, c.edges.border_color[0].made);
    try testing.expectEqual(grey_and_red, c.edges.border_three_d[0]);
    // Written another way, the same computed value.
    const same = page.style("same").painting.fill.colour;
    try testing.expect(same.argb == 0xFF800000 and same.made == p.painting.fill.colour.made);
    // Children of the same rules shared under one parent, not under
    // parents of other colours: each worked out with its own.
    try testing.expectEqual(page.style("q1a"), page.style("q1b"));
    try testing.expect(page.style("q1a") != page.style("q2a"));
    const q1a = page.style("q1a").painting.fill.colour;
    const q2a = page.style("q2a").painting.fill.colour;
    try testing.expect(q1a.argb == 0xFF800000 and q2a.argb == 0xFF808000 and q1a.made == q2a.made and q1a.made == p.painting.fill.colour.made);
}

test "colours made from currentcolor (1.29): a change of color alone starts no transition of one, as in Chrome 158; one worked out with the colour an animation shows" {
    const sheets = [_]Sheet{.{ .text =
        \\@keyframes recolour { from { color: red } to { color: rgb(0 0 255) } }
        \\.tr { color: red; border: 4px outset color-mix(in srgb, currentcolor 50%, white); transition: border-color 1s }
        \\.tr.blue { color: rgb(0 0 255) }
        \\.anim { color: black; border: 4px outset color-mix(in srgb, currentcolor 50%, white); animation: recolour 1s linear }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const c = page.cascade;
    c.restart();
    const tr_classes = [_][*:0]const u8{"tr"};
    var t = css.Element{ .name = "p", .classes = &tr_classes, .class_count = 1, .flags = .{ .root = true } };
    const before = try styleAlone(c, &t);
    c.restart();
    const blue_classes = [_][*:0]const u8{ "tr", "blue" };
    t.classes = &blue_classes;
    t.class_count = 2;
    const after = try styleAlone(c, &t);
    try testing.expect(before.edges.border_color[0].argb == 0xFFFF8080 and after.edges.border_color[0].argb == 0xFF8080FF);
    try testing.expect(!try c.startTransitions(&t, before, after));
    c.freeTransitions(t.transitions);

    // Halfway from red to blue, the colour is purple: the border is
    // mixed of it, not of black.
    c.restart();
    const anim_classes = [_][*:0]const u8{"anim"};
    var times = [_]f64{0.5};
    const e = css.Element{ .name = "div", .classes = &anim_classes, .class_count = 1, .flags = .{ .root = true }, .animation_time_count = times.len, .animation_times = &times };
    const st = try styleAlone(c, &e);
    try testing.expectEqual(purple, st.text.color.argb);
    try testing.expect(st.edges.border_color[0].argb == 0xFFBF80BF and st.edges.border_color[0].via_current);
}

test "registered <color> properties (1.29) keep currentcolor and colours made from it as Chrome 158 computes them, an element that takes one by var() works it out with its own colour" {
    const cases = [_][2][]const u8{
        .{ "currentcolor", "currentcolor" },
        .{ "light-dark(currentcolor, red)", "currentcolor" },
        .{ "light-dark(red, currentcolor)", "rgb(255, 0, 0)" },
        .{ "color-mix(in srgb, currentcolor 50%, red)", "color-mix(in srgb, currentcolor, rgb(255, 0, 0))" },
        .{ "color-mix(in srgb, currentcolor 100%, red 0%)", "color-mix(in srgb, currentcolor 100%, rgb(255, 0, 0) 0%)" },
        .{ "color-mix(in oklab, red, currentcolor 30%)", "color-mix(rgb(255, 0, 0) 70%, currentcolor 30%)" },
        .{ "color-mix(in hsl longer hue, currentcolor 25%, red)", "color-mix(in hsl longer hue, currentcolor 25%, rgb(255, 0, 0) 75%)" },
        .{ "color-mix(in srgb, currentcolor, transparent)", "color-mix(in srgb, currentcolor, rgba(0, 0, 0, 0))" },
        .{ "color-mix(in srgb, color-mix(in srgb, currentcolor, red), blue)", "color-mix(in srgb, color-mix(in srgb, currentcolor, rgb(255, 0, 0)), rgb(0, 0, 255))" },
        .{ "rgb(from currentcolor r g b)", "rgb(from currentcolor r g b)" },
        .{ "hsl(from currentcolor h s l / 0.5)", "hsl(from currentcolor h s l / 0.5)" },
        .{ "color(from currentcolor srgb r g b / 0.5)", "color(from currentcolor srgb r g b / 0.5)" },
        .{ "contrast-color(currentcolor)", "contrast-color(currentcolor)" },
        .{ "alpha(from currentcolor / 0.5)", "alpha(from currentcolor / 0.5)" },
        .{ "color-mix(in srgb, red, blue)", "color(srgb 0.5 0 0.5)" },
    };
    var buffer: [512]u8 = undefined;
    for (cases) |case| {
        const text = std.fmt.bufPrint(&buffer,
            \\@property --c {{ syntax: "<color>"; inherits: true; initial-value: black }}
            \\.p {{ color: rgb(0 0 255); --c: {s} }}
            \\.k {{ color: rgb(0 255 0); border: 4px solid var(--c) }}
        , .{case[0]}) catch unreachable;
        const sheets = [_]Sheet{.{ .text = text }};
        var page = try Page.init(&sheets, .{});
        defer page.deinit();
        const tree = [_]Node{.{ .classes = &.{"p"}, .label = "p", .children = &.{.{ .classes = &.{"k"}, .label = "k" }} }};
        try page.walk(&tree);
        for ([_][]const u8{ "p", "k" }) |label| {
            const custom = page.style(label).custom;
            const got = std.mem.span(custom.properties.?[0].value);
            if (!std.mem.eql(u8, got, case[1])) {
                std.debug.print("{s} on {s}: {s}, not {s}\n", .{ case[0], label, got, case[1] });
                return error.TestExpectedEqual;
            }
        }
    }
    // Taken by var(), worked out with the element's colour: lime.
    const sheets = [_]Sheet{.{ .text =
        \\@property --c { syntax: "<color>"; inherits: true; initial-value: black }
        \\.p { color: rgb(0 0 255); --c: color-mix(in srgb, currentcolor 50%, red) }
        \\.k { color: rgb(0 255 0); border: 4px outset var(--c) }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const tree = [_]Node{.{ .classes = &.{"p"}, .label = "p", .children = &.{.{ .classes = &.{"k"}, .label = "k" }} }};
    try page.walk(&tree);
    const k = page.style("k").edges;
    try testing.expect(k.border_color[0].argb == 0xFF808000 and k.border_color[0].via_current and k.border_three_d[0] == grey_and_red);
}

test "styles shared by elements worked out of the same (1.29): by their parent's style and the rules that match them, not where sibling-index(), the style attribute or a state tells them apart" {
    const sheet = [_]Sheet{.{ .text =
        \\p { color: rgb(0 0 255) }
        \\p::before { content: "x" }
        \\.s { margin-left: calc(sibling-index() * 1px) }
        \\.h:hover { color: red }
        \\.r { color: red }
    }};
    const hovered = css.ElementState{ .hover = true };
    const tree = [_]Node{
        .{ .label = "div", .children = &.{
            .{ .name = "p", .label = "a" },
            .{ .name = "p", .label = "b" },
            .{ .name = "p", .classes = &.{"s"}, .label = "c" },
            .{ .name = "p", .classes = &.{"s"}, .label = "d" },
            .{ .name = "p", .style = "color: green", .label = "e" },
            .{ .name = "p", .classes = &.{"h"}, .state = hovered, .label = "f" },
            .{ .name = "p", .classes = &.{"h"}, .label = "g" },
        } },
        .{ .classes = &.{"r"}, .label = "red", .children = &.{.{ .name = "span", .label = "inside red" }} },
        .{ .label = "plain", .children = &.{.{ .name = "span", .label = "inside plain" }} },
    };
    var page = try Page.init(&sheet, .{});
    defer page.deinit();
    try page.walk(&tree);
    // The same rules under the same parent: one style, and one ::before.
    try testing.expectEqual(page.style("a"), page.style("b"));
    try testing.expectEqual(page.style("a"), page.style("g"));
    try testing.expectEqual(page.of("a").before.?, page.of("b").before.?);
    // sibling-index() is the element's own.
    try testing.expectEqual(@as(f32, 3), page.style("c").edges.margin[3].value.px);
    try testing.expectEqual(@as(f32, 4), page.style("d").edges.margin[3].value.px);
    try expectColour(&page, "e", green);
    try expectColour(&page, "f", red);
    try expectColour(&page, "g", blue);
    // Another parent's style: another style.
    try expectColour(&page, "inside red", red);
    try expectColour(&page, "inside plain", black);
}

test "custom properties shared with the parent's (1.29): an element that declares a few has those over its parent's, a value that is none takes the parent's off" {
    var buffer: [2048]u8 = undefined;
    var at: usize = 0;
    at += (std.fmt.bufPrint(buffer[at..], "@property --n {{ syntax: \"<length>\"; inherits: false; initial-value: 5px }}\n.root {{ --n: 20px; ", .{}) catch unreachable).len;
    for (0..40) |k| at += (std.fmt.bufPrint(buffer[at..], "--a{d}: {d}px; ", .{ k, k }) catch unreachable).len;
    at += (std.fmt.bufPrint(buffer[at..],
        \\}}
        \\.one {{ --a5: green; color: var(--a5) }}
        \\.deeper {{ --a6: 6px; color: var(--a5); margin-left: var(--a6, 1px); margin-right: var(--a7) }}
        \\.none {{ --a5: initial; color: var(--a5, rgb(0 0 255)) }}
        \\.many {{ --b0: 0; --b1: 1; --b2: 2; --b3: 3; --b4: 4; --b5: 5; --b6: 6; --b7: 7; --b8: 8; --b9: 9; --b10: 10; --b11: 11; --b12: 12; --b13: 13; --b14: 14; --b15: 15; --b16: 16; --b17: 17; --b18: 18; --b19: 19; --b20: 20; --b21: 21; --b22: 22; --b23: 23; --b24: 24; --b25: 25; --b26: 26; --b27: 27; --b28: 28; --b29: 29; --b30: 30; --b31: 31; --b32: 32; --a5: red; color: var(--a5) }}
        \\.len {{ margin-left: var(--n) }}
    , .{}) catch unreachable).len;
    const sheet = [_]Sheet{.{ .text = buffer[0..at] }};
    const tree = [_]Node{.{ .classes = &.{"root"}, .label = "root", .children = &.{
        .{ .classes = &.{"one"}, .label = "one", .children = &.{
            .{ .classes = &.{"deeper"}, .label = "deeper", .children = &.{.{ .classes = &.{"len"}, .label = "len" }} },
            .{ .classes = &.{"none"}, .label = "none" },
        } },
        .{ .classes = &.{"many"}, .label = "many" },
    } }};
    var page = try Page.init(&sheet, .{});
    defer page.deinit();
    try page.walk(&tree);
    try expectColour(&page, "one", green);
    try expectColour(&page, "deeper", green);
    try expectColour(&page, "none", blue);
    try expectColour(&page, "many", red);
    const deeper = page.style("deeper");
    try testing.expectEqual(@as(f32, 6), deeper.edges.margin[3].value.px);
    try testing.expectEqual(@as(f32, 7), deeper.edges.margin[1].value.px);
    // --n does not inherit: its initial value below the root.
    try testing.expectEqual(@as(f32, 5), page.style("len").edges.margin[3].value.px);
    // The groups the styles keep: every property, by name, the
    // element's own over its parent's; --n's initial value where it is
    // not declared.
    const expectGroup = struct {
        fn expect(style: *const css.Style, count: usize, name: []const u8, value: ?[]const u8) !void {
            const group = style.custom.properties.?[0..style.custom.count];
            try testing.expectEqual(count, group.len);
            for (group[1..], group[0 .. group.len - 1]) |one, before| try testing.expect(std.mem.lessThan(u8, std.mem.span(before.name), std.mem.span(one.name)));
            for (group) |p| if (std.mem.eql(u8, std.mem.span(p.name), name)) {
                return testing.expectEqualStrings(value orelse return error.TestUnexpectedResult, std.mem.span(p.value));
            };
            if (value != null) return error.TestExpectedEqual;
        }
    }.expect;
    try expectGroup(page.style("root"), 41, "--a5", "5px");
    try expectGroup(page.style("root"), 41, "--n", "20px");
    try expectGroup(page.style("one"), 41, "--a5", "green");
    try expectGroup(page.style("one"), 41, "--n", "5px");
    try expectGroup(deeper, 41, "--a6", "6px");
    try expectGroup(deeper, 41, "--a5", "green");
    try expectGroup(page.style("none"), 40, "--a5", null);
    try expectGroup(page.style("many"), 74, "--b32", "32");
    try expectGroup(page.style("many"), 74, "--a5", "red");
}

test ":has() tried only where its argument's subject may match (1.29): by the names, ids, classes and attributes it names, in any case, and the states it tests" {
    const sheet = [_]Sheet{.{ .text =
        \\div:has(.y:hover) { color: red }
        \\div:has(> [DATA-X]) { color: rgb(0 0 255) }
        \\div:has(P.z) { color: green }
        \\div:has(#Q) { color: purple }
    }};
    const hovered = css.ElementState{ .hover = true };
    const data = [_]css.Attribute{.{ .name = "data-x", .value = "" }};
    const tree = [_]Node{
        .{ .label = "hovered", .children = &.{.{ .name = "span", .classes = &.{"y"}, .state = hovered }} },
        .{ .label = "not hovered", .children = &.{.{ .name = "span", .classes = &.{"y"} }} },
        .{ .label = "attribute", .children = &.{.{ .name = "span", .attributes = &data }} },
        .{ .label = "name", .children = &.{.{ .children = &.{.{ .name = "p", .classes = &.{"z"} }} }} },
        .{ .label = "id in another case", .children = &.{.{ .name = "span", .id = "q" }} },
    };
    var page = try Page.init(&sheet, .{});
    defer page.deinit();
    try page.walk(&tree);
    try expectColour(&page, "hovered", red);
    try expectColour(&page, "not hovered", black);
    try expectColour(&page, "attribute", blue);
    try expectColour(&page, "name", green);
    try expectColour(&page, "id in another case", black);
}

test "colours made from currentcolor (1.29) kept at most 512 for a cascade, past its resets only while a transition runs: those past the most worked out as colours of their own" {
    const MadeColours = @import("../computed.zig").MadeColours;
    const sheets = [_]Sheet{.{ .text =
        \\.e { color: rgb(0 0 255); border: 2px outset color-mix(in srgb, currentcolor var(--p), red); transition: border-color 1s }
        \\.e.k { color: red }
    }};
    var page = try Page.init(&sheets, .{});
    defer page.deinit();
    const c = page.cascade;
    // A script that mixes by a percentage of its own each frame.
    var texts: [MadeColours.most + 40][24]u8 = undefined;
    var blocks: [texts.len]*sheet_module.Declarations = undefined;
    var made: usize = 0;
    defer for (blocks[0..made]) |b| sheet_module.disposeDeclarations(b);
    for (&texts, &blocks, 0..) |*text, *block, i| {
        block.* = try sheet_module.parseDeclarations(test_memory, try std.fmt.bufPrint(text, "--p: {d}.{d:0>2}%", .{ i * 15 / 100, i * 15 % 100 }));
        made += 1;
    }
    const classes = [_][*:0]const u8{"e"};
    var last: css.Colour = undefined;
    for (blocks) |block| {
        c.restart();
        const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .style = @ptrCast(block), .flags = .{ .root = true } };
        last = (try styleAlone(c, &e)).edges.border_color[0];
    }
    try testing.expectEqual(@as(usize, MadeColours.most), c.kept.made.count());
    // Past the most: its colour, worked out, but no number.
    try testing.expect(last.via_current and last.made == 0 and last.argb != blue);
    // A reset gives them back where no transition runs...
    c.reset(c.settings);
    try testing.expectEqual(@as(usize, 0), c.kept.made.count());
    // ... and keeps them where one does, whose values hold their numbers.
    var t = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .style = @ptrCast(blocks[0]), .flags = .{ .root = true } };
    const before = try styleAlone(c, &t);
    c.restart();
    const both = [_][*:0]const u8{ "e", "k" };
    t.classes = &both;
    t.class_count = 2;
    t.style = @ptrCast(blocks[1]);
    const after = try styleAlone(c, &t);
    try testing.expect(try c.startTransitions(&t, before, after));
    c.reset(c.settings);
    try testing.expectEqual(@as(usize, 2), c.kept.made.count());
    c.freeTransitions(t.transitions);
    c.reset(c.settings);
    try testing.expectEqual(@as(usize, 0), c.kept.made.count());
}
