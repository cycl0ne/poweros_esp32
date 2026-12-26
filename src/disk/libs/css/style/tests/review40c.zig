// SPDX-License-Identifier: MIT
//! Round r40's third review (css.library 1.48): `::before::marker` and
//! `::after::marker` are read, as Chrome 159 reads them, but style
//! nothing until `StylePseudo` can ask for them (no `css.Pseudo` of
//! theirs yet): neither the `::before` or `::after` they follow nor the
//! element's own `::marker`.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

fn rgb(st: ?*const css.Style) u32 {
    return (st orelse return 0xFFFFFFFF).text.color.argb & 0xFFFFFF;
}

test "::before::marker and ::after::marker style neither the pseudo-element they follow nor the element's ::marker (1.48)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, "html, li { display: block } li { display: list-item }", .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\li::before, li::after { content: "x"; display: list-item; color: #000001 }
        \\li::marker { color: #000002 }
        \\li::before::marker { color: #0000ff }
        \\li::after::marker { color: #00ff00 }
        \\li::marker::before { color: #ff0000 }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&root)).?;
    defer cascade.leave();
    const li = css.Element{ .name = "li" };
    _ = (try cascade.enter(&li)).?;
    defer cascade.leave();
    try testing.expectEqual(@as(u32, 1), rgb(try cascade.stylePseudo(.before)));
    try testing.expectEqual(@as(u32, 1), rgb(try cascade.stylePseudo(.after)));
    try testing.expectEqual(@as(u32, 2), rgb(try cascade.stylePseudo(.marker)));
}
