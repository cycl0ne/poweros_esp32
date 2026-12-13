// SPDX-License-Identifier: MIT
//! Host tests of Blink's `text-align: -internal-center` (1.32): a header
//! cell's in a user agent's sheet, `center` where the parent's alignment
//! is `start` and the parent's otherwise, as getComputedStyle answers it
//! in Chrome 158; read in no other sheet, nor in a `style` attribute,
//! nor in `@supports`.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

/// The part of Chrome's sheet that a header cell's alignment is of.
const user_agent =
    \\table { display: table }
    \\tr { display: table-row }
    \\td, th { display: table-cell }
    \\th { font-weight: bold; text-align: -internal-center }
    \\center { display: block; text-align: -webkit-center }
;

/// A cascade of the system's sheet and an author's.
const Page = struct {
    cascade: *Cascade,
    sheets: [2]*sheet_module.Sheet,

    fn init(author: []const u8) !Page {
        const cascade = try Cascade.init(test_memory, .{});
        errdefer cascade.deinit();
        const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
        errdefer sheet_module.dispose(system);
        const own = try sheet_module.parse(test_memory, author, .{ .origin = .author });
        errdefer sheet_module.dispose(own);
        try cascade.addSheet(system);
        try cascade.addSheet(own);
        return .{ .cascade = cascade, .sheets = .{ system, own } };
    }

    fn deinit(page: *Page) void {
        page.cascade.deinit();
        for (page.sheets) |s| sheet_module.dispose(s);
    }

    /// An HTML element entered, with a class and a `style` attribute
    /// where given.
    fn enter(page: *Page, name: [*:0]const u8, class: ?[*:0]const u8, style: ?*sheet_module.Declarations, root: bool) !*const css.Style {
        const classes = [_][*:0]const u8{class orelse ""};
        const e = css.Element{
            .name = name,
            .classes = &classes,
            .class_count = if (class != null) 1 else 0,
            .style = if (style) |d| @ptrCast(d) else null,
            .flags = .{ .root = root },
        };
        return (try page.cascade.enter(&e)).?;
    }
};

/// A header cell's alignment in a table in a `<div>` of class
/// `parent_class`, and that of a `<div>` in the cell.
fn cellIn(author: []const u8, parent_class: ?[*:0]const u8, cell_class: ?[*:0]const u8) ![2]css.TextAlign {
    var page = try Page.init(author);
    defer page.deinit();
    _ = try page.enter("html", null, null, true);
    _ = try page.enter("div", parent_class, null, false);
    _ = try page.enter("table", null, null, false);
    _ = try page.enter("tr", null, null, false);
    const cell = try page.enter("th", cell_class, null, false);
    const inner = try page.enter("div", null, null, false);
    return .{ cell.text.text_align, inner.text.text_align };
}

test "a header cell centred where what it is in starts its lines, else aligned as that is, as in Chrome 158 (1.32)" {
    const author =
        \\.left { text-align: left }
        \\.right { text-align: right }
        \\.end { text-align: end }
        \\.start { text-align: start }
        \\.justify { text-align: justify }
        \\.wcenter { text-align: -webkit-center }
        \\.wright { text-align: -webkit-right }
        \\.revert { text-align: revert }
        \\.all { all: revert }
        \\.inherit { text-align: inherit }
        \\.initial { text-align: initial }
        \\.unset { text-align: unset }
        \\.internal { text-align: -internal-center }
    ;
    const Case = struct { parent: ?[*:0]const u8 = null, cell: ?[*:0]const u8 = null, aligned: css.TextAlign, inner: css.TextAlign };
    const cases = [_]Case{
        .{ .aligned = .center, .inner = .center },
        .{ .parent = "start", .aligned = .center, .inner = .center },
        .{ .parent = "left", .aligned = .left, .inner = .left },
        .{ .parent = "right", .aligned = .right, .inner = .right },
        .{ .parent = "end", .aligned = .end, .inner = .end },
        .{ .parent = "justify", .aligned = .justify, .inner = .justify },
        // An HTML table sets Blink's own values back to start.
        .{ .parent = "wcenter", .aligned = .center, .inner = .center },
        .{ .parent = "wright", .aligned = .center, .inner = .center },
        // Back to the system's sheet: its rule again.
        .{ .parent = "right", .cell = "revert", .aligned = .right, .inner = .right },
        .{ .cell = "revert", .aligned = .center, .inner = .center },
        .{ .parent = "right", .cell = "all", .aligned = .right, .inner = .right },
        .{ .cell = "inherit", .aligned = .start, .inner = .start },
        .{ .cell = "initial", .aligned = .start, .inner = .start },
        .{ .cell = "unset", .aligned = .start, .inner = .start },
        // An author's is none: the system's rule stands.
        .{ .parent = "left", .cell = "internal", .aligned = .left, .inner = .left },
    };
    for (cases) |case| {
        const got = try cellIn(author, case.parent, case.cell);
        testing.expectEqual([2]css.TextAlign{ case.aligned, case.inner }, got) catch |err| {
            std.debug.print("parent {s}, cell {s}\n", .{ case.parent orelse "-", case.cell orelse "-" });
            return err;
        };
    }
}

test "-internal-center read in a user agent's sheet alone: not an author's, a style attribute's, nor @supports' (1.32)" {
    var page = try Page.init(
        \\.a { text-align: right }
        \\.a { text-align: -internal-center }
        \\@supports (text-align: -internal-center) { .s { text-align: right } }
        \\@supports not (text-align: -internal-center) { .n { text-align: left } }
    );
    defer page.deinit();
    _ = try page.enter("html", null, null, true);
    try testing.expectEqual(css.TextAlign.right, (try page.enter("p", "a", null, false)).text.text_align);
    page.cascade.leave();
    try testing.expectEqual(css.TextAlign.start, (try page.enter("p", "s", null, false)).text.text_align);
    page.cascade.leave();
    try testing.expectEqual(css.TextAlign.left, (try page.enter("p", "n", null, false)).text.text_align);
    page.cascade.leave();
    const declared = try sheet_module.parseDeclarations(test_memory, "text-align: -internal-center");
    defer sheet_module.disposeDeclarations(declared);
    try testing.expectEqual(css.TextAlign.start, (try page.enter("p", null, declared, false)).text.text_align);
    page.cascade.leave();
    // A header cell's style attribute saying it: the system's rule.
    try testing.expectEqual(css.TextAlign.center, (try page.enter("th", null, declared, false)).text.text_align);
    page.cascade.leave();
}
