// SPDX-License-Identifier: MIT
//! Round r39's customizable select and permission element pseudos
//! (css.library 1.47): `::picker(select)`, `::picker-icon`,
//! `::checkmark` and `::permission-icon` read, and the system's own
//! `:-internal-base-select`, matched for a select whose `appearance`
//! computes to `base-select` - cascaded a second time, as Chrome 159
//! does - and for what is in it.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div, select, option { display: block }
    \\select:-internal-base-select { display: inline-flex; color: rgb(0, 128, 0) }
    \\select:-internal-base-select option { color: rgb(0, 0, 255) }
    \\select:-internal-base-select::picker(select) { color: rgb(1, 2, 3) }
;

fn enter(cascade: *Cascade, name: [*:0]const u8, class: [*:0]const u8) !*const css.Style {
    const classes = [_][*:0]const u8{class};
    const e = css.Element{ .name = name, .classes = &classes, .class_count = 1 };
    return (try cascade.enter(&e)).?;
}

fn rgb(st: *const css.Style) u32 {
    return st.text.color.argb & 0xFFFFFF;
}

test "base-select: the system's :-internal-base-select and the 1.47 pseudos" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    // An author's `:-internal-base-select` is no selector: the rule is
    // dropped; the pseudo-elements are read.
    const own = try sheet_module.parse(test_memory,
        \\.b { appearance: base-select }
        \\:-internal-base-select { color: rgb(255, 0, 0) }
        \\.b::picker-icon { color: rgb(4, 5, 6) }
        \\.b::checkmark { color: rgb(7, 8, 9) }
        \\.b::permission-icon { color: rgb(10, 11, 12) }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    {
        // A select of `appearance: auto`: none of it.
        const st = try enter(cascade, "select", "a");
        defer cascade.leave();
        try testing.expectEqual(css.DisplayOutside.block, st.box.display.outside);
        try testing.expectEqual(@as(u32, 0), rgb(st));
        const option = try enter(cascade, "option", "x");
        defer cascade.leave();
        try testing.expectEqual(@as(u32, 0), rgb(option));
    }
    {
        const st = try enter(cascade, "select", "b");
        defer cascade.leave();
        try testing.expectEqual(css.DisplayInside.flex, st.box.display.inside);
        try testing.expectEqual(@as(u32, 0x008000), rgb(st));
        const picker = (try cascade.stylePseudo(.picker_select)).?;
        try testing.expectEqual(@as(u32, 0x010203), rgb(picker));
        try testing.expectEqual(@as(u32, 0x040506), rgb((try cascade.stylePseudo(.picker_icon)).?));
        try testing.expectEqual(@as(u32, 0x070809), rgb((try cascade.stylePseudo(.checkmark)).?));
        try testing.expectEqual(@as(u32, 0x0A0B0C), rgb((try cascade.stylePseudo(.permission_icon)).?));
        const option = try enter(cascade, "option", "x");
        defer cascade.leave();
        try testing.expectEqual(@as(u32, 0x0000FF), rgb(option));
    }
}
