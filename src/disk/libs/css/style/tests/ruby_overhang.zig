// SPDX-License-Identifier: MIT
//! Host tests of CSS Ruby 1's `ruby-overhang` (1.36) as Chrome 159 reads
//! it: `auto | spaces | none`, `none` read and written back as
//! `spaces` (Chrome's legacy alias), inherited, `auto` at first; and of
//! `lh` and `rlh` where `line-height` is `normal` (1.36): the font
//! hook's `line_spacing`, the face's ascent, descent and line gap each
//! rounded, as Chrome takes them (Noto Sans 32px 43, Liberation Sans 32px
//! 37), 1.2 times the size where the hook gives none.

const std = @import("std");
const css = @import("sdk").css;
const memory_module = @import("../memory.zig");
const test_memory = memory_module.test_memory;
const sheet_module = @import("../sheet.zig");
const cascade_module = @import("../cascade.zig");
const syntax = @import("../syntax.zig");
const grammar = @import("../grammar.zig");
const properties = @import("../properties.zig");
const serialize = @import("../serialize.zig");
const Cascade = cascade_module.Cascade;

const testing = std.testing;

const user_agent =
    \\html, div { display: block }
;

fn enter(cascade: *Cascade, class: ?[*:0]const u8, root: bool) !*const css.Style {
    const classes = [_][*:0]const u8{class orelse ""};
    const e = css.Element{
        .name = if (root) "html" else "div",
        .classes = &classes,
        .class_count = if (class != null) 1 else 0,
        .flags = .{ .root = root },
    };
    return (try cascade.enter(&e)).?;
}

/// `text` read as `name`'s value and written back as a specified value.
fn expectSpecified(name: []const u8, text: []const u8, expected: ?[]const u8) !void {
    var values = try syntax.read(test_memory, text, .{});
    defer values.deinit(test_memory);
    var store: grammar.Store = .{};
    defer store.deinit(test_memory);
    var out: memory_module.List(properties.Declaration) = .{};
    defer out.deinit(test_memory);
    const property = properties.lookup(name).?;
    const read = try properties.parse(test_memory, &values, &store, property, values.all(), false, &out);
    const want = expected orelse return testing.expect(!read);
    try testing.expect(read);
    var buffer: [128]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    const declaration = out.items()[0];
    try serialize.specified(&writer, test_memory, &values, &store, declaration.property, declaration.value);
    try testing.expectEqualStrings(want, writer.buffered());
}

test "ruby-overhang read and written back as Chrome 159 does (1.36): auto, spaces, none as spaces; nothing else" {
    try expectSpecified("ruby-overhang", "auto", "auto");
    try expectSpecified("ruby-overhang", "spaces", "spaces");
    try expectSpecified("ruby-overhang", "SPACES", "spaces");
    try expectSpecified("ruby-overhang", "none", "spaces");
    try expectSpecified("ruby-overhang", "start", null);
    try expectSpecified("ruby-overhang", "none spaces", null);
    try expectSpecified("ruby-overhang", "auto none", null);
    try testing.expect(properties.lookup("-webkit-ruby-overhang") == null);
}

test "ruby-overhang computed as Chrome 159 computes it (1.36): auto at first, inherited, none computed as spaces, an unread value dropped" {
    const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800 });
    defer cascade.deinit();
    const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
    defer sheet_module.dispose(system);
    const own = try sheet_module.parse(test_memory,
        \\.a { ruby-overhang: spaces }
        \\.b { ruby-overhang: none }
        \\.c { ruby-overhang: start }
        \\.d { ruby-overhang: auto }
        \\.e { ruby-overhang: initial }
    , .{ .origin = .author });
    defer sheet_module.dispose(own);
    try cascade.addSheet(system);
    try cascade.addSheet(own);
    const root = try enter(cascade, null, true);
    try testing.expectEqual(css.RubyOverhang.auto, root.text.ruby_overhang);
    {
        const a = try enter(cascade, "a", false);
        try testing.expectEqual(css.RubyOverhang.spaces, a.text.ruby_overhang);
        // Inherited, and not set again by a value not read.
        const c = try enter(cascade, "c", false);
        try testing.expectEqual(css.RubyOverhang.spaces, c.text.ruby_overhang);
        const d = try enter(cascade, "d", false);
        try testing.expectEqual(css.RubyOverhang.auto, d.text.ruby_overhang);
        cascade.leave();
        cascade.leave();
        const e = try enter(cascade, "e", false);
        try testing.expectEqual(css.RubyOverhang.auto, e.text.ruby_overhang);
        cascade.leave();
        cascade.leave();
    }
    {
        const b = try enter(cascade, "b", false);
        try testing.expectEqual(css.RubyOverhang.spaces, b.text.ruby_overhang);
        cascade.leave();
    }
    cascade.leave();
}

/// A font hook whose faces' normal line is 43/32 of their size, rounded
/// - Noto Sans's at 32px, 43 -, and whose other measures it cannot say.
const LineHook = struct {
    fn measures(_: *const css.FontHook, _: *const css.Font, size: f32, metrics: *css.FontMetrics) callconv(.c) bool {
        metrics.line_spacing = @round(size * 43 / 32);
        return true;
    }
};

test "lh and rlh where line-height is normal (1.36): the font hook's line_spacing, as Chrome 159 takes the face's normal line; the parent's for font-size and line-height; 1.2 times the size where it cannot say" {
    const hook = css.FontHook{ .function = LineHook.measures };
    for ([_]bool{ true, false }) |hooked| {
        const cascade = try Cascade.init(test_memory, .{ .width = 1200, .height = 800, .font_hook = if (hooked) &hook else null });
        defer cascade.deinit();
        const system = try sheet_module.parse(test_memory, user_agent, .{ .origin = .user_agent });
        defer sheet_module.dispose(system);
        const own = try sheet_module.parse(test_memory,
            \\html { font-size: 32px }
            \\.a { letter-spacing: 1lh }
            \\.b { line-height: 2; letter-spacing: 1lh }
            \\.c { font-size: 1lh; letter-spacing: 1rlh }
            \\.d { line-height: 1lh }
            \\.e { font-size: 16px; letter-spacing: 1lh }
        , .{ .origin = .author });
        defer sheet_module.dispose(own);
        try cascade.addSheet(system);
        try cascade.addSheet(own);
        _ = try enter(cascade, null, true);
        // The hook's 43 at 32px, 22 at 16px; 38.4 and 19.2 without.
        const at32: f32 = if (hooked) 43 else 38.4;
        const at16: f32 = if (hooked) 22 else 19.2;
        const a = try enter(cascade, "a", false);
        try testing.expectApproxEqAbs(at32, a.text.letter_spacing.value.px, 1e-3);
        cascade.leave();
        // Not normal: the line height's own.
        const b = try enter(cascade, "b", false);
        try testing.expectApproxEqAbs(@as(f32, 64), b.text.letter_spacing.value.px, 1e-3);
        cascade.leave();
        // font-size of the parent's lh; rlh the root's.
        const c = try enter(cascade, "c", false);
        try testing.expectApproxEqAbs(at32, c.font.size, 1e-3);
        try testing.expectApproxEqAbs(at32, c.text.letter_spacing.value.px, 1e-3);
        cascade.leave();
        // line-height of the parent's lh.
        const d = try enter(cascade, "d", false);
        try testing.expectEqual(css.LineHeightKind.length, d.font.line_height.kind);
        try testing.expectApproxEqAbs(at32, d.font.line_height.value, 1e-3);
        cascade.leave();
        // Its own font's.
        const e = try enter(cascade, "e", false);
        try testing.expectApproxEqAbs(at16, e.text.letter_spacing.value.px, 1e-3);
        cascade.leave();
        cascade.leave();
    }
}
