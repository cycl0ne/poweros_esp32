// SPDX-License-Identifier: MIT
//! Round r41's scroll bar parts (css.library 1.49): `::-webkit-scrollbar`,
//! its button, track, track piece, thumb and corner and
//! `::-webkit-resizer` as `StylePseudo` answers them, with the part's
//! states the caller gives (`bar_*`, `hover`, `active`, `enabled`,
//! `disabled`), each value Chrome 159's.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const syntax = @import("../syntax.zig");
const selectors = @import("../selectors.zig");
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const Setup = struct {
    cascade: *Cascade,
    system: *sheet_module.Sheet,
    own: *sheet_module.Sheet,

    fn init(rules: []const u8, system_rules: []const u8) !Setup {
        const cascade = try Cascade.init(test_memory, .{ .width = 800, .height = 600 });
        errdefer cascade.deinit();
        const system = try sheet_module.parse(test_memory, system_rules, .{ .origin = .user_agent });
        const own = try sheet_module.parse(test_memory, rules, .{ .origin = .author });
        try cascade.addSheet(system);
        try cascade.addSheet(own);
        return .{ .cascade = cascade, .system = system, .own = own };
    }

    fn deinit(s: *Setup) void {
        s.cascade.deinit();
        sheet_module.dispose(s.own);
        sheet_module.dispose(s.system);
    }
};

const root = css.Element{ .name = "html", .flags = .{ .root = true } };

fn classed(comptime class: [*:0]const u8) css.Element {
    const classes = struct {
        const list = [_][*:0]const u8{class};
    };
    return .{ .name = "div", .classes = &classes.list, .class_count = 1 };
}

fn rgb(st: ?*const css.Style) u32 {
    const s = st orelse return 0xDEAD;
    return s.background.color.argb & 0xFF_FFFF;
}

fn writtenBack(text: []const u8, buffer: []u8) !?[]const u8 {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var list = (try selectors.parse(test_memory, &values, values.all(), .{})) orelse return null;
    defer list.deinit(test_memory);
    var writer = std.Io.Writer.fixed(buffer);
    try selectors.serialize(&writer, &list);
    return writer.buffered();
}

test "the scroll bar's parts and what may follow them, read as Chrome 159 (1.49)" {
    const cases = [_]struct { []const u8, ?[]const u8 }{
        .{ "::-WEBKIT-Scrollbar-Thumb", "::-webkit-scrollbar-thumb" },
        .{ "::-webkit-scrollbar-track-piece:start", "::-webkit-scrollbar-track-piece:start" },
        .{ "::-webkit-scrollbar:enabled", "::-webkit-scrollbar:enabled" },
        .{ "::-webkit-scrollbar-thumb:disabled", "::-webkit-scrollbar-thumb:disabled" },
        .{ "::-webkit-scrollbar:not(:hover)", "::-webkit-scrollbar:not(:hover)" },
        .{ "::-webkit-scrollbar:not(:hover, :active)", "::-webkit-scrollbar:not(:hover, :active)" },
        .{ "::-webkit-scrollbar:not(:horizontal):hover", "::-webkit-scrollbar:not(:horizontal):hover" },
        .{ "::-webkit-resizer:hover", "::-webkit-resizer:hover" },
        .{ "::-webkit-scrollbar-corner:window-inactive", "::-webkit-scrollbar-corner:window-inactive" },
        .{ "::-webkit-scrollbar:focus", null },
        .{ "::-webkit-scrollbar:focus-visible", null },
        .{ "::-webkit-scrollbar:focus-within", null },
        .{ "::-webkit-scrollbar:not(:focus)", null },
        .{ "::-webkit-scrollbar:not(.a)", null },
    };
    for (cases) |case| {
        var buffer: [128]u8 = undefined;
        const got = try writtenBack(case[0], &buffer);
        if (case[1]) |want| {
            testing.expect(got != null) catch |err| {
                std.debug.print("{s}: dropped\n", .{case[0]});
                return err;
            };
            try testing.expectEqualStrings(want, got.?);
        } else {
            testing.expect(got == null) catch |err| {
                std.debug.print("{s}: kept as {s}\n", .{ case[0], got.? });
                return err;
            };
        }
    }
}

test "a part is styled only where an author rule names it; the bar's own box by its element's rules (1.49)" {
    var s = try Setup.init(
        \\.s::-webkit-scrollbar { background: rgb(0, 0, 1); width: 12px }
        \\.s::-webkit-scrollbar-thumb { background: rgb(0, 0, 2); color: inherit }
        \\.s { color: rgb(9, 9, 9) }
        \\div.t::-webkit-scrollbar-thumb { background: rgb(0, 0, 3) }
    , "html, div { display: block } ::-webkit-scrollbar-track { background: red }");
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    // The root: no rule names its bar.
    try testing.expect((try c.stylePseudo(.webkit_scrollbar)) == null);
    var e = classed("s");
    _ = (try c.enter(&e)).?;
    defer c.leave();
    const bar = (try c.stylePseudo(.webkit_scrollbar)).?;
    try testing.expectEqual(@as(u32, 1), bar.background.color.argb & 0xFF_FFFF);
    try testing.expectEqual(css.SizeKind.length_percentage, bar.box.width.kind);
    try testing.expectEqual(@as(f32, 12), bar.box.width.value.px);
    const thumb = (try c.stylePseudo(.webkit_scrollbar_thumb)).?;
    try testing.expectEqual(@as(u32, 2), rgb(thumb));
    // It inherits from its element.
    try testing.expectEqual(@as(u32, 0xFF090909), thumb.text.color.argb);
    // The system's track rule alone makes no style.
    try testing.expect((try c.stylePseudo(.webkit_scrollbar_track)) == null);
    try testing.expect((try c.stylePseudo(.webkit_scrollbar_button)) == null);
    try testing.expect((try c.stylePseudo(.webkit_scrollbar_corner)) == null);
    try testing.expect((try c.stylePseudo(.webkit_resizer)) == null);
}

test "the part's states the caller gives are its pseudo-classes (1.49)" {
    var s = try Setup.init(
        \\.s::-webkit-scrollbar { width: 10px }
        \\.s::-webkit-scrollbar-thumb { background: rgb(0, 0, 1) }
        \\.s::-webkit-scrollbar-thumb:hover { background: rgb(0, 0, 2) }
        \\.s::-webkit-scrollbar-thumb:active { background: rgb(0, 0, 3) }
        \\.s::-webkit-scrollbar-thumb:horizontal:not(:hover) { background: rgb(0, 0, 4) }
        \\.s::-webkit-scrollbar-track-piece:decrement { background: rgb(0, 0, 5) }
        \\.s::-webkit-scrollbar-track-piece:increment:end { background: rgb(0, 0, 6) }
        \\.s::-webkit-scrollbar-button:single-button { background: rgb(0, 0, 7) }
        \\.s::-webkit-scrollbar-button:double-button { background: rgb(0, 0, 8) }
        \\.s::-webkit-scrollbar-button:vertical:corner-present { background: rgb(0, 0, 9) }
        \\.s::-webkit-scrollbar-track:disabled { background: rgb(0, 0, 10) }
        \\.s::-webkit-scrollbar-track:enabled { background: rgb(0, 0, 11) }
        \\.s::-webkit-scrollbar-corner:window-inactive { background: rgb(0, 0, 12) }
        \\.s::-webkit-scrollbar-corner { color: rgb(0, 0, 13) }
        \\.s:hover::-webkit-scrollbar-track-piece:start { color: rgb(0, 0, 14) }
    , "html, div { display: block }");
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    var e = classed("s");
    _ = (try c.enter(&e)).?;
    defer c.leave();
    e.state = .{ .bar_vertical = true };
    try testing.expectEqual(@as(u32, 1), rgb(try c.stylePseudo(.webkit_scrollbar_thumb)));
    e.state = .{ .bar_vertical = true, .hover = true };
    try testing.expectEqual(@as(u32, 2), rgb(try c.stylePseudo(.webkit_scrollbar_thumb)));
    e.state = .{ .bar_vertical = true, .hover = true, .active = true };
    try testing.expectEqual(@as(u32, 3), rgb(try c.stylePseudo(.webkit_scrollbar_thumb)));
    e.state = .{ .bar_horizontal = true };
    try testing.expectEqual(@as(u32, 4), rgb(try c.stylePseudo(.webkit_scrollbar_thumb)));
    e.state = .{ .bar_vertical = true, .bar_decrement = true, .bar_start = true };
    try testing.expectEqual(@as(u32, 5), rgb(try c.stylePseudo(.webkit_scrollbar_track_piece)));
    e.state = .{ .bar_vertical = true, .bar_increment = true, .bar_end = true };
    try testing.expectEqual(@as(u32, 6), rgb(try c.stylePseudo(.webkit_scrollbar_track_piece)));
    e.state = .{ .bar_vertical = true, .bar_decrement = true, .bar_start = true, .bar_single_button = true };
    try testing.expectEqual(@as(u32, 7), rgb(try c.stylePseudo(.webkit_scrollbar_button)));
    e.state = .{ .bar_vertical = true, .bar_double_button = true };
    try testing.expectEqual(@as(u32, 8), rgb(try c.stylePseudo(.webkit_scrollbar_button)));
    e.state = .{ .bar_vertical = true, .bar_corner_present = true };
    try testing.expectEqual(@as(u32, 9), rgb(try c.stylePseudo(.webkit_scrollbar_button)));
    e.state = .{ .bar_vertical = true, .disabled = true };
    try testing.expectEqual(@as(u32, 10), rgb(try c.stylePseudo(.webkit_scrollbar_track)));
    e.state = .{ .bar_vertical = true, .enabled = true };
    try testing.expectEqual(@as(u32, 11), rgb(try c.stylePseudo(.webkit_scrollbar_track)));
    // `:window-inactive` never: the corner takes only its colour.
    e.state = .{};
    const corner = (try c.stylePseudo(.webkit_scrollbar_corner)).?;
    try testing.expectEqual(@as(u32, 0), corner.background.color.argb & 0xFF00_0000);
    try testing.expectEqual(@as(u32, 0xFF00000D), corner.text.color.argb);
    // What comes before the part is the element's own state, kept from
    // when it was entered: not hovered, so the piece takes no colour.
    e.state = .{ .hover = true, .bar_vertical = true, .bar_decrement = true, .bar_start = true };
    try testing.expect((try c.stylePseudo(.webkit_scrollbar_track_piece)).?.text.color.argb != 0xFF00000E);
}

test "scrollbar-width or scrollbar-color not auto: no part is styled, the standard properties win (1.49)" {
    var s = try Setup.init(
        \\div::-webkit-scrollbar { width: 30px; background: rgb(0, 0, 1) }
        \\div::-webkit-scrollbar-thumb { background: rgb(0, 0, 2) }
        \\.thin { scrollbar-width: thin }
        \\.none { scrollbar-width: none }
        \\.coloured { scrollbar-color: red blue }
    , "html, div { display: block }");
    defer s.deinit();
    const c = s.cascade;
    _ = (try c.enter(&root)).?;
    defer c.leave();
    {
        const e = classed("plain");
        _ = (try c.enter(&e)).?;
        defer c.leave();
        try testing.expectEqual(@as(u32, 1), rgb(try c.stylePseudo(.webkit_scrollbar)));
        try testing.expectEqual(@as(u32, 2), rgb(try c.stylePseudo(.webkit_scrollbar_thumb)));
    }
    inline for (.{ "thin", "none", "coloured" }) |name| {
        const e = classed(name);
        _ = (try c.enter(&e)).?;
        defer c.leave();
        try testing.expect((try c.stylePseudo(.webkit_scrollbar)) == null);
        try testing.expect((try c.stylePseudo(.webkit_scrollbar_thumb)) == null);
    }
}
