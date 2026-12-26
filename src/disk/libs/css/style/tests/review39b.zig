// SPDX-License-Identifier: MIT
//! Round r39's review of the customizable select: `attr()` outside
//! `content` (CSS Values 5's 7.7, css.library 1.47), put in at
//! computed-value time like `var()`: a string where it names no type,
//! the syntax `type()` names, a number in a unit; its fallback where the
//! attribute is missing or not of its type. Chrome 159 reads
//! `block-size: calc(max(24px, 1lh) * attr(size type(<integer>), 4))`
//! in the listbox tests' style sheet so.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const custom = @import("../custom.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

fn enter(cascade: *Cascade, class: [*:0]const u8, attributes: []const css.Attribute) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = "div", .classes = &classes, .class_count = 1, .attributes = attributes.ptr, .attribute_count = @intCast(attributes.len) };
    return (try cascade.enter(&e)).?;
}

fn heightOf(cascade: *Cascade, class: [*:0]const u8, attributes: []const css.Attribute) !?f32 {
    const st = try enter(cascade, class, attributes);
    defer cascade.leave();
    if (st.box.height.kind != .length_percentage) return null;
    return st.box.height.value.px;
}

test "review39b: typed attr() in a property's value" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\div { display: block }
        \\.n { height: calc(10px * attr(size type(<integer>), 4)) }
        \\.u { height: attr(data-h px) }
        \\.p { height: attr(data-h type(<length>), 7px) }
        \\.none { height: 5px; height: attr(data-h type(<length>)) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    const three = [_]css.Attribute{.{ .name = "size", .value = "3" }};
    const word = [_]css.Attribute{.{ .name = "size", .value = "x" }};
    const half = [_]css.Attribute{.{ .name = "size", .value = "2.5" }};
    const twelve = [_]css.Attribute{.{ .name = "data-h", .value = " 12 " }};
    const length = [_]css.Attribute{.{ .name = "data-h", .value = "2em" }};
    const bad = [_]css.Attribute{.{ .name = "data-h", .value = "red" }};
    // The attribute as an integer; siblings with the same rules each
    // their own (not shared).
    try testing.expectEqual(@as(?f32, 30), try heightOf(cascade, "n", &three));
    try testing.expectEqual(@as(?f32, 40), try heightOf(cascade, "n", &.{}));
    try testing.expectEqual(@as(?f32, 30), try heightOf(cascade, "n", &three));
    // Not an integer: the fallback.
    try testing.expectEqual(@as(?f32, 40), try heightOf(cascade, "n", &word));
    try testing.expectEqual(@as(?f32, 40), try heightOf(cascade, "n", &half));
    // A number in a unit.
    try testing.expectEqual(@as(?f32, 12), try heightOf(cascade, "u", &twelve));
    try testing.expectEqual(@as(?f32, null), try heightOf(cascade, "u", &length));
    // A length, else the fallback.
    try testing.expectEqual(@as(?f32, 32), try heightOf(cascade, "p", &length));
    try testing.expectEqual(@as(?f32, 7), try heightOf(cascade, "p", &bad));
    // No fallback: invalid at computed-value time, so `auto` - not the
    // 5px before it, as it is not dropped when read.
    try testing.expectEqual(@as(?f32, null), try heightOf(cascade, "none", &bad));
}

test "review39b: attr() stays as written in content" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\div { display: block }
        \\.c::before { content: attr(title) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    const title = [_]css.Attribute{.{ .name = "title", .value = "hi" }};
    _ = try enter(cascade, "c", &title);
    defer cascade.leave();
    const before = (try cascade.stylePseudo(.before)).?;
    try testing.expectEqual(@as(u32, 1), before.generated.content_count);
    try testing.expectEqual(css.ContentKind.attr, before.generated.content_items.?[0].kind);
}

const Attributes = struct {
    fn variable(context: *anyopaque, name: []const u8, depth: u32) custom.Error!?custom.Value {
        _ = .{ context, name, depth };
        return null;
    }
    fn attribute(context: *anyopaque, name: []const u8) ?[]const u8 {
        _ = context;
        if (std.mem.eql(u8, name, "t")) return "a\"b\\c";
        if (std.mem.eql(u8, name, "n")) return "1e1";
        return null;
    }
};

test "review39b: what attr() puts in" {
    var none: u8 = 0;
    const resolver = custom.Resolver{ .context = &none, .variable = Attributes.variable, .attribute = Attributes.attribute };
    for ([_]struct { []const u8, ?[]const u8 }{
        .{ "attr(t)", "\"a\\\"b\\\\c\"" },
        .{ "attr(t raw-string)", "\"a\\\"b\\\\c\"" },
        .{ "attr(missing)", "\"\"" },
        .{ "attr(missing, 3px)", "3px" },
        .{ "attr(n %)", "1e1%" },
        .{ "attr(n px)", "1e1px" },
        .{ "attr(n type(<number>))", "1e1" },
        .{ "attr(t type(<number>))", null },
        .{ "attr(missing type(<number>))", null },
        .{ "attr(n type(<number>)) attr(n em)", "1e1 1e1em" },
        .{ "attr(n bogus)", null },
        .{ "attr(\"t\")", null },
    }) |case| {
        var out: memory_module.List(u8) = .{};
        defer out.deinit(test_memory);
        const ok = try custom.substitute(test_memory, case[0], resolver, &out, 0);
        if (case[1]) |want| {
            try testing.expect(ok);
            try testing.expectEqualStrings(want, out.items());
        } else try testing.expect(!ok);
    }
    // With no element (no `attribute`): left as written.
    var out: memory_module.List(u8) = .{};
    defer out.deinit(test_memory);
    try testing.expect(try custom.substitute(test_memory, "attr(t)", .{ .context = &none, .variable = Attributes.variable }, &out, 0));
    try testing.expectEqualStrings("attr(t)", out.items());
}

test "review39b: attr() in a custom property, the element's own" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\@property --r { syntax: "<length>"; inherits: false; initial-value: 3px }
        \\div { display: block }
        \\.v { --h: attr(data-h px, 9px); height: var(--h) }
        \\.in { height: var(--h) }
        \\.r { --r: attr(data-h type(<length>)); height: var(--r) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    const twelve = [_]css.Attribute{.{ .name = "data-h", .value = "12" }};
    const twenty = [_]css.Attribute{.{ .name = "data-h", .value = "20" }};
    const length = [_]css.Attribute{.{ .name = "data-h", .value = "6px" }};
    const bad = [_]css.Attribute{.{ .name = "data-h", .value = "red" }};
    // Siblings with the same declarations: each its attribute's, not
    // the map worked out for the one before.
    try testing.expectEqual(@as(?f32, 12), try heightOf(cascade, "v", &twelve));
    try testing.expectEqual(@as(?f32, 20), try heightOf(cascade, "v", &twenty));
    try testing.expectEqual(@as(?f32, 9), try heightOf(cascade, "v", &.{}));
    try testing.expectEqual(@as(?f32, 12), try heightOf(cascade, "v", &twelve));
    // Inherited as the element that declares it resolved it: a child
    // without the attribute has its parent's value.
    {
        _ = try enter(cascade, "v", &twenty);
        defer cascade.leave();
        try testing.expectEqual(@as(?f32, 20), try heightOf(cascade, "in", &twelve));
    }
    // A registered property: the attribute of its syntax, else invalid
    // at computed-value time - its initial value.
    try testing.expectEqual(@as(?f32, 6), try heightOf(cascade, "r", &length));
    try testing.expectEqual(@as(?f32, 3), try heightOf(cascade, "r", &bad));
    try testing.expectEqual(@as(?f32, 6), try heightOf(cascade, "r", &length));
}

test "review39b: an attribute changed, the element styled again reads it" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\div { display: block }
        \\.v { --h: attr(data-h px); height: var(--h) }
        \\.u { height: attr(data-h px) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const twelve = [_]css.Attribute{.{ .name = "data-h", .value = "12" }};
    const twenty = [_]css.Attribute{.{ .name = "data-h", .value = "20" }};
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    for ([_][]const css.Attribute{ &twelve, &twenty, &twelve }) |attributes| {
        // Styled again as a state's restyle styles it: the walk begun
        // again, the styles and maps before kept.
        cascade.restart();
        _ = (try cascade.enter(&root)).?;
        defer cascade.leave();
        const want: ?f32 = std.fmt.parseFloat(f32, std.mem.span(attributes[0].value)) catch unreachable;
        try testing.expectEqual(want, try heightOf(cascade, "v", attributes));
        try testing.expectEqual(want, try heightOf(cascade, "u", attributes));
    }
}
