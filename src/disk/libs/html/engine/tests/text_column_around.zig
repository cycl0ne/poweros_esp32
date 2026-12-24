// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.69's text down a column shaped with the
//! text around it, as Chrome 159 sets vertical text: a piece is shaped
//! with the letters beside it in the texts of its run as across
//! (`Fragment.around_before`, `around_after`), measured by the seam's
//! column (`seam.Fonts.VTable.column_around`) - a fullwidth colon in a
//! span of its own shaped after the ideograph before it, Mongolian
//! letters joined across a span (`Fragment.join_before`) -; texts set
//! in other orientations are shaped apart. And across or down, a text of
//! no script is shaped after the ideograph before it with nothing but
//! fullwidth punctuation between, across the texts in other faces
//! (`Content.hanBefore`). Laid out with the font of fixed advances
//! (`seam.Fixed`): every character half the em across and down. And
//! `text-spacing-trim` drops nothing where the font's own settings space
//! the punctuation (`trim.spacedByFeatures`).

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");
const css = @import("sdk").css;
const trim = @import("../page/trim.zig");

/// `seam.Fixed` with a column (`VTable.column`) and a column shaped
/// with the text around it (`VTable.column_around`), which says what it
/// was asked: the length of a text with the text around it a pixel
/// shorter, so a fragment measured so is told by its length.
const Down = struct {
    fixed: seam.Fixed = .{},
    vtable: seam.Fonts.VTable = undefined,
    /// How often `column_around` was asked.
    asked: usize = 0,

    var current: ?*Down = null;

    fn fonts(d: *Down) seam.Fonts {
        const own = d.fixed.fonts();
        d.vtable = own.vtable.*;
        d.vtable.column = column;
        d.vtable.column_around = columnAround;
        current = d;
        return .{ .context = own.context, .vtable = &d.vtable };
    }

    fn column(context: *anyopaque, font: *anyopaque, text: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool) i32 {
        _ = orientation;
        return current.?.vtable.width(context, font, text, spacing, rtl);
    }

    fn columnAround(context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, orientation: seam.Orientation, rtl: bool, length: *i32) bool {
        _ = before;
        _ = after;
        const d = current.?;
        d.asked += 1;
        length.* = column(context, font, text, spacing, orientation, rtl) - seam.unit;
        return true;
    }
};

/// A text fragment's sides (`Fragment`): the bytes it is shaped with
/// before and after it, whether it joins before and after, its length
/// in pixels.
const Sides = struct { around: [2]u8, joins: [2]bool, length: i32 };

/// The text fragments of the first paragraph of `body` in `mode`, in the
/// order of the text, laid out with `fonts`, into `out`: how many.
fn sidesOf(fonts: seam.Fonts, mode: []const u8, body: []const u8, out: []Sides) !usize {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px; writing-mode: {s}\"><p>{s}</p>", .{ mode, body });
    var styler: page_tests.HostStyler = .{};
    const doc = (try parse.parse(memory_mod.test_memory, html, .{})).doc;
    defer doc.destroy();
    const page = try page_mod.Page.create(memory_mod.test_memory, &doc.public, .{
        .styler = styler.styler(),
        .fonts = fonts,
        .unicode_base = unicode_tests.base(),
    });
    defer page.destroy();
    try page.layOut(400, 300);
    const p = page.root.?.first.?.first.?;
    const lines = p.lines orelse return error.TestUnexpectedResult;
    var starts: [8]u32 = undefined;
    var n: usize = 0;
    for (lines.fragments) |f| {
        if (f.kind != .text or f.end == f.start) continue;
        if (n == out.len or n == starts.len) break;
        var at = n;
        while (at > 0 and starts[at - 1] > f.start) : (at -= 1) {
            starts[at] = starts[at - 1];
            out[at] = out[at - 1];
        }
        starts[at] = f.start;
        // Down a column a fragment's length along it is its height.
        const along = if (std.mem.eql(u8, mode, "horizontal-tb")) f.width else f.height;
        out[at] = .{ .around = .{ f.around_before, f.around_after }, .joins = .{ f.join_before, f.join_after }, .length = @divTrunc(along, seam.unit) };
        n += 1;
    }
    return n;
}

test "down a column a colon in a span of its own is shaped after the ideograph before it, measured so" {
    var down: Down = .{};
    var out: [8]Sides = undefined;
    // 国 in the paragraph's face, the colon in a bolder one: of no
    // script, it is shaped after the 国, three bytes, and measured by
    // the column with it - a pixel shorter than its 10.
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "vertical-rl", "\u{56FD}<b>\u{FF1A}</b>\u{56FD}", &out));
    try testing.expectEqualSlices(u8, &.{ 3, 3 }, &out[1].around);
    try testing.expect(down.asked > 0);
    try testing.expectEqual(@as(i32, 9), out[1].length);
    // The ideographs are not of no script: shaped by themselves.
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &out[0].around);
    try testing.expectEqual(@as(i32, 10), out[0].length);
}

test "down a column the texts of one face are shaped together, those of another orientation apart" {
    var down: Down = .{};
    var out: [8]Sides = undefined;
    // Turned sideways, together, as across.
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "sideways-rl", "AV<span>A</span>VA", &out));
    try testing.expectEqualSlices(u8, &.{ 0, 3 }, &out[0].around);
    try testing.expectEqualSlices(u8, &.{ 2, 2 }, &out[1].around);
    try testing.expectEqualSlices(u8, &.{ 3, 0 }, &out[2].around);
    // Of `text-orientation: mixed`, each by itself, as Chrome 159 shapes
    // each inline box's text there (`Content.shapedAlone`, 1.72).
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "vertical-rl", "AV<span>A</span>VA", &out));
    for (out[0..3]) |s| try testing.expectEqualSlices(u8, &.{ 0, 0 }, &s.around);
    // Set upright, the span's text is of another orientation.
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "vertical-rl", "AV<span style=\"text-orientation: upright\">A</span>VA", &out));
    for (out[0..3]) |s| try testing.expectEqualSlices(u8, &.{ 0, 0 }, &s.around);
}

test "down a column Mongolian letters join across a span in another face" {
    var down: Down = .{};
    var out: [8]Sides = undefined;
    // ᠨ, joining both ways, the middle one in italics: joined with a
    // zero width joiner on each side, as across.
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "vertical-lr", "\u{1828}<i>\u{1828}</i>\u{1828}", &out));
    try testing.expectEqualSlices(bool, &.{ false, true }, &out[0].joins);
    try testing.expectEqualSlices(bool, &.{ true, true }, &out[1].joins);
    try testing.expectEqualSlices(bool, &.{ true, false }, &out[2].joins);
    for (out[0..3]) |s| try testing.expectEqualSlices(u8, &.{ 0, 0 }, &s.around);
    // In one face the same down a column of `text-orientation: mixed`,
    // shaped by itself (`Content.shapedAlone`, 1.72); turned sideways,
    // shaped with the letters around it.
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "vertical-lr", "\u{1828}<span>\u{1828}</span>\u{1828}", &out));
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &out[1].around);
    try testing.expectEqualSlices(bool, &.{ true, true }, &out[1].joins);
    try testing.expectEqual(@as(usize, 3), try sidesOf(down.fonts(), "sideways-lr", "\u{1828}<span>\u{1828}</span>\u{1828}", &out));
    try testing.expectEqualSlices(u8, &.{ 3, 3 }, &out[1].around);
}

test "a text of no script is shaped after the ideograph before it across fullwidth punctuation in other faces" {
    var fixed: seam.Fixed = .{};
    var out: [8]Sides = undefined;
    // The quotation mark between a bold bracket and an italic one: after
    // `国）`, six bytes, and before `（国`.
    try testing.expectEqual(@as(usize, 5), try sidesOf(fixed.fonts(), "horizontal-tb", "\u{56FD}<b>\u{FF09}</b>\u{2019}<i>\u{FF08}</i>\u{56FD}", &out));
    try testing.expectEqualSlices(u8, &.{ 6, 6 }, &out[2].around);
    // The bracket: after `国`, before `’（国`.
    try testing.expectEqualSlices(u8, &.{ 3, 9 }, &out[1].around);
    // A letter between ends it: none.
    try testing.expectEqual(@as(usize, 3), try sidesOf(fixed.fonts(), "horizontal-tb", "\u{56FD}a<b>\u{FF09}</b>\u{2019}", &out));
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, &out[2].around);
}

test "text-spacing-trim: nothing dropped where the font's own settings turn on halt, vhal, palt or vpal" {
    const families = [_]css.Family{.{ .name = "serif", .generic = .serif }};
    var font: css.Font = .{ .families = &families, .family_count = 1 };
    try testing.expect(!trim.spacedByFeatures(&font));
    // Each of the four on - `palt` at 2 too - spaces them; off, or
    // `chws`, `kern`, an alternate, not.
    for ([_]*const [4]u8{ "halt", "vhal", "palt", "vpal" }) |tag| {
        const on = [_]css.FeatureSetting{ .{ .tag = "kern".* }, .{ .tag = tag.*, .value = 2 } };
        font.features = &on;
        font.feature_count = on.len;
        try testing.expect(trim.spacedByFeatures(&font));
    }
    const off = [_]css.FeatureSetting{ .{ .tag = "chws".* }, .{ .tag = "halt".*, .value = 0 }, .{ .tag = "palt".*, .alternate = true } };
    font.features = &off;
    font.feature_count = off.len;
    try testing.expect(!trim.spacedByFeatures(&font));
}
