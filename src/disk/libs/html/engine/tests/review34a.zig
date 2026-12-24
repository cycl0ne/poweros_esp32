// SPDX-License-Identifier: MIT
//! Host tests of html.library 1.72's kerning of a space with the text
//! after it across an inline box's edge (`Content.edgeKerning`) and
//! of a space after another script (`Content.spaceScriptDiffers`), with a
//! seam that shapes a piece with the text around it as HarfBuzz does: a
//! space at the end of a piece kerned with the letter after it once, as
//! Chrome 159 shapes the run whole - `Y<span>A </span>Y` 85.28 pixels
//! wide in 40 pixels of Liberation Sans, not 85.98 -, and a pair after
//! the edge not counted twice (`x <span>A</span> x`). Laid out with the
//! font of fixed advances (`seam.Fixed`): every character half the em
//! across, a space and an `A` beside it a pixel closer.

const std = @import("std");
const testing = std.testing;
const memory_mod = @import("../memory.zig");
const parse = @import("../parse.zig");
const seam = @import("../page/seam.zig");
const page_mod = @import("../page/page.zig");
const unicode_tests = @import("_unicode.zig");
const page_tests = @import("page.zig");

/// `seam.Fixed` with a space and an `A` beside it a pixel closer, and a
/// seam that shapes a text with what is after it (`VTable.around`): its
/// last character kerned with the first after it, as HarfBuzz puts a
/// pair's kerning on its first glyph.
const SpaceKerned = struct {
    fixed: seam.Fixed = .{ .kerning = seam.unit },
    vtable: seam.Fonts.VTable = undefined,

    var current: ?*SpaceKerned = null;
    /// How many texts were shaped with what is around them.
    var arounds: usize = 0;

    fn fonts(k: *SpaceKerned) seam.Fonts {
        const own = k.fixed.fonts();
        k.vtable = own.vtable.*;
        k.vtable.around = around;
        current = k;
        return .{ .context = own.context, .vtable = &k.vtable };
    }

    fn kerns(a: u8, b: u8) bool {
        return (a == ' ' and b == 'A') or (a == 'A' and b == ' ');
    }

    fn around(context: *anyopaque, font: *anyopaque, before: []const u8, text: []const u8, after: []const u8, spacing: seam.Spacing, rtl: bool, width: *i32) bool {
        _ = before;
        arounds += 1;
        const k = current.?;
        width.* = k.vtable.width(context, font, text, spacing, rtl);
        if (text.len > 0 and after.len > 0 and kerns(text[text.len - 1], after[0])) width.* -= k.fixed.kerning;
        return true;
    }
};

/// The widths of the text fragments of the first paragraph of `body`,
/// in 64ths, added up.
fn lineWidth(fonts: seam.Fonts, body: []const u8) !i32 {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\"><p>{s}</p>", .{body});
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
    var total: i32 = 0;
    for (lines.fragments) |f| {
        if (f.kind == .text) total += f.width;
    }
    return total;
}

test "a space at an inline box's end is kerned with the letter after the box once" {
    var kerned: SpaceKerned = .{};
    // `xx A`: four characters of 10 pixels, the space and the `A` a pixel
    // closer - the space in the span, the `A` after it.
    try testing.expectEqual(@as(i32, 39 * seam.unit), try lineWidth(kerned.fonts(), "x<span>x </span>A"));
    // A span of a space alone.
    try testing.expectEqual(@as(i32, 29 * seam.unit), try lineWidth(kerned.fonts(), "x<span> </span>A"));
    // As one text.
    try testing.expectEqual(@as(i32, 39 * seam.unit), try lineWidth(kerned.fonts(), "xx A"));
}

test "a pair after an inline box's start is not kerned twice" {
    var kerned: SpaceKerned = .{};
    // `x A x`: the space before the span's `A` and the `A` before the
    // space after it each a pixel closer, 48 pixels.
    try testing.expectEqual(@as(i32, 48 * seam.unit), try lineWidth(kerned.fonts(), "x <span>A</span> x"));
    try testing.expectEqual(@as(i32, 48 * seam.unit), try lineWidth(kerned.fonts(), "x A x"));
}

test "padding at an inline box's edge keeps the space beside it unkerned" {
    var kerned: SpaceKerned = .{};
    // Blink breaks the run there (`breaksShaping`): `xx A` 40 pixels and
    // the padding.
    try testing.expectEqual(@as(i32, 40 * seam.unit), try lineWidth(kerned.fonts(), "x<span style=\"padding-right: 1px\">x </span>A"));
}

/// The width of the first box floated in the first paragraph of `body`,
/// in 64ths: as wide as its text, measured as a line breaks it.
fn floatWidth(fonts: seam.Fonts, body: []const u8) !i32 {
    var room: [512]u8 = undefined;
    const html = try std.fmt.bufPrint(&room, "<!DOCTYPE html><body style=\"margin: 0; font-size: 20px\"><p><span style=\"float: left\">{s}</span></p>", .{body});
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
    const float = page.root.?.first.?.first.?.first orelse return error.TestUnexpectedResult;
    return float.width;
}

test "a space after Hebrew is not kerned with the Latin after it" {
    var kerned: SpaceKerned = .{};
    // `ם A` read from left to right: the space is of the level of the
    // `A` but of the script of the `ם` before it, as Blink gives it, and
    // shaped in that run - 30 pixels, not 29 as `x A` (Chrome 159: `ם T`
    // 62.69 pixels wide in 40 pixels of Liberation Sans, not 61.95).
    try testing.expectEqual(@as(i32, 30 * seam.unit), try lineWidth(kerned.fonts(), "\u{5DD} A"));
    try testing.expectEqual(@as(i32, 29 * seam.unit), try lineWidth(kerned.fonts(), "x A"));
    try testing.expectEqual(@as(i32, 30 * seam.unit), try floatWidth(kerned.fonts(), "\u{5DD} A"));
    try testing.expectEqual(@as(i32, 29 * seam.unit), try floatWidth(kerned.fonts(), "x A"));
    // A space after Latin keeps its kerning with the `A` after it.
    try testing.expectEqual(@as(i32, 39 * seam.unit), try lineWidth(kerned.fonts(), "\u{5DD}x A"));
}

test "a piece kerned with the one ASCII character after it is measured from widths alone" {
    var kerned: SpaceKerned = .{};
    // `x <span>A</span>`: the `x ` before the span as wide as alone with
    // the kerning of ` A`, the pair's widths kept, not shaped again with
    // the `A` after it (`line.pairKerned`) - the seam asked to shape
    // nothing with what is around it.
    SpaceKerned.arounds = 0;
    try testing.expectEqual(@as(i32, 29 * seam.unit), try lineWidth(kerned.fonts(), "x <span>A</span>"));
    try testing.expectEqual(@as(usize, 0), SpaceKerned.arounds);
}
