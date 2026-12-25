// SPDX-License-Identifier: MIT
//! Round r36's review of the legacy row (css.library 1.44): Blink's
//! `-internal-quirk-inherit` in a user agent's sheet - a table's colour
//! in quirks mode the HTML body's, as Chrome 159.0.8154.112 computes it
//! (the Quirks standard's "tables inherit color from body" quirk) - and
//! the walk's builders kept off the stack.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const element = @import("../element.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, body, div, table { display: block }
    \\table { color: -internal-quirk-inherit }
;

fn argbOf(style: *const css.Style) u32 {
    return style.text.color.argb;
}

/// The colour of a table in a div of `div_colour` in a body of
/// `body_colour` (none: not given), in quirks mode or not.
fn tableColour(quirks: bool, body_colour: ?[]const u8, div_colour: []const u8) !u32 {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600, .quirks = quirks });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    var text: [128]u8 = undefined;
    const own_text = if (body_colour) |c|
        try std.fmt.bufPrint(&text, "body {{ color: {s} }} div {{ color: {s} }}", .{ c, div_colour })
    else
        try std.fmt.bufPrint(&text, "div {{ color: {s} }}", .{div_colour});
    const own = try sheet_module.parse(test_memory, own_text, .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&html)).?;
    defer cascade.leave();
    const body = css.Element{ .name = "body" };
    _ = (try cascade.enter(&body)).?;
    defer cascade.leave();
    const div = css.Element{ .name = "div" };
    _ = (try cascade.enter(&div)).?;
    defer cascade.leave();
    const table = css.Element{ .name = "table" };
    const st = (try cascade.enter(&table)).?;
    defer cascade.leave();
    return argbOf(st);
}

test "-internal-quirk-inherit: a table's colour the body's in quirks mode (r36)" {
    // Chrome 159: rgb(0, 128, 0) - the body's -, not the div's red.
    try testing.expectEqual(@as(u32, 0xFF008000), try tableColour(true, "green", "red"));
    // No colour of the body's: its own, black (inherited from the root).
    try testing.expectEqual(@as(u32, 0xFF000000), try tableColour(true, null, "red"));
    // In standards mode html.library gives no such rule; given anyway,
    // the body is not looked for: the initial colour.
    try testing.expectEqual(@as(u32, 0xFF000000), try tableColour(false, "green", "red"));
}

test "-internal-quirk-inherit: not read in an author's sheet (r36)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600, .quirks = true });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\html, body, div, table { display: block }
        \\body { color: green } div { color: red } table { color: -internal-quirk-inherit }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&html)).?;
    defer cascade.leave();
    const body = css.Element{ .name = "body" };
    _ = (try cascade.enter(&body)).?;
    defer cascade.leave();
    const div = css.Element{ .name = "div" };
    _ = (try cascade.enter(&div)).?;
    defer cascade.leave();
    const table = css.Element{ .name = "table" };
    const st = (try cascade.enter(&table)).?;
    defer cascade.leave();
    try testing.expectEqual(@as(u32, 0xFFFF0000), argbOf(st));
}

test "the walk's builders: given back, used again (r36)" {
    const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
    defer cascade.deinit();
    const own = try sheet_module.parse(test_memory,
        \\@property --w { syntax: "<length>"; inherits: false; initial-value: 3px; }
        \\div { display: block; border: var(--w) solid; font-size: 10px }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(own);
    const html = css.Element{ .name = "html", .flags = .{ .root = true } };
    _ = (try cascade.enter(&html)).?;
    defer cascade.leave();
    for (0..3) |_| {
        const div = css.Element{ .name = "div" };
        const st = (try cascade.enter(&div)).?;
        defer cascade.leave();
        // The registered property's initial value, worked out once in
        // a builder of the walk's beside the element's.
        try testing.expectEqual(@as(f32, 3), st.edges.border_width[0]);
    }
    const w = &cascade.walk;
    try testing.expectEqual(@as(usize, 0), w.builders_used);
    try testing.expect(w.builders.len >= 1 and w.builders.len <= 2);
}

comptime {
    _ = element;
}
